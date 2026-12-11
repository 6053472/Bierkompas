-- ============================================================
-- profiles_rechten_anon (december 2026)
-- ============================================================
-- Aanleiding: controle 8 in controle_voor_uitvoeren.sql gaf
--   anon: true, authenticated: false   (verwacht: beide false)
--
-- Wat controle 8 meet: of de rol mag UPDATEN op de KOLOM
-- public.profiles.is_admin (de beheerdersvlag). Het gaat dus niet om de
-- functie public.is_admin(); die kan alleen de eigenaar (postgres) wijzigen.
--
-- Oorzaak: Supabase geeft nieuwe tabellen in schema public standaard ALLE
-- rechten aan anon en authenticated; de beveiliging komt dan alleen van RLS.
-- In setup_alles_in_een.sql (punt 4, "Profielen") is dit voor authenticated
-- dichtgezet:
--     revoke update on public.profiles from authenticated;
--     grant update (name, email, avatar_url, city) on public.profiles to authenticated;
-- maar anon is daar vergeten. anon (niet ingelogd, alleen de publishable
-- key) heeft daardoor nog insert/update/delete/truncate op de hele tabel.
--
-- Is het nu misbruikt te worden? Zolang RLS op profiles aan staat en er geen
-- update/insert/delete-policy voor anon of "public" bestaat, niet: alle
-- policies op profiles in de repo zijn "to authenticated". Maar dan hangt de
-- beheerdersvlag af van één laag. Deze fix haalt de rechten zelf weg.
--
-- Wat dit script doet:
--   * anon: insert, update, delete, truncate, references en trigger op
--     public.profiles intrekken. SELECT blijft zoals het is (RLS laat anon
--     toch geen rijen zien; niets aan het leesgedrag verandert).
--   * authenticated: update op kolom is_admin expliciet intrekken (staat nu
--     al uit; dit maakt het script ook veilig als iemand het ooit opnieuw
--     toekent). De vier kolommen die de app gebruikt blijven bewerkbaar.
--   * Controleert binnen dezelfde transactie dat het resultaat klopt en dat
--     de app nog werkt; anders wordt alles teruggedraaid.
--
-- Wat het NIET doet: geen tabellen, kolommen, gegevens, RLS-policies,
-- functies of default privileges wijzigen.
--
-- Invloed op de app (gecontroleerd in de code, december 2026):
--   * De app werkt profielen alleen bij als ingelogde gebruiker
--     (auth_service.dart: name, city, avatar_url) -> rol authenticated.
--   * Een nieuw profiel wordt gemaakt door trigger handle_new_user
--     (security definer, eigenaar postgres) -> trekt zich niets aan van
--     anon-rechten.
--   * Streaks, tellers en presence lopen via security-definer-functies.
--   * Het beheerpaneel leest alleen is_admin, als ingelogde gebruiker.
--   * Er zijn geen edge functions die profiles gebruiken.
--   Conclusie: geen enkele bestaande functie gebruikt schrijfrechten van anon
--   op profiles.
--
-- Opnieuw uitvoeren is veilig. Mogelijk ziet u bij de tweede regel een
-- WARNING "no privileges could be revoked"; dat is normaal en betekent
-- alleen dat authenticated het recht al niet had.
--
-- UITVOEREN: SQL-editor in Supabase, als postgres, in twee stappen:
--   STAP 1 (alleen lezen) -> resultaat bekijken
--   STAP 2 (de wijziging) -> eindigt met "COMMIT" als alles klopt
-- Daarna controle_voor_uitvoeren.sql opnieuw draaien: regel 8 moet
-- in_orde = true geven.


-- ============================================================
-- STAP 1: ALLEEN LEZEN - wie heeft welke rechten op profiles?
-- ============================================================
-- Verwacht vóór de fix: bij anon o.a. INSERT, UPDATE, DELETE, TRUNCATE;
-- bij authenticated op tabelniveau geen UPDATE, wel UPDATE op de kolommen
-- name, email, avatar_url, city. Staat er een regel met grantee = PUBLIC en
-- een schrijfrecht: NIET verder gaan, eerst melden (dan komt het recht niet
-- van anon zelf en lost stap 2 het niet op).

select 'tabel' as niveau,
       case when a.grantee = 0 then 'PUBLIC' else a.grantee::regrole::text end as grantee,
       null::text as kolom,
       a.privilege_type
from pg_class c
cross join lateral aclexplode(c.relacl) a
where c.oid = 'public.profiles'::regclass
  and (a.grantee = 0 or a.grantee in ('anon'::regrole, 'authenticated'::regrole))
union all
select 'kolom',
       case when a.grantee = 0 then 'PUBLIC' else a.grantee::regrole::text end,
       att.attname::text,
       a.privilege_type
from pg_attribute att
cross join lateral aclexplode(att.attacl) a
where att.attrelid = 'public.profiles'::regclass
  and att.attnum > 0 and not att.attisdropped
  and (a.grantee = 0 or a.grantee in ('anon'::regrole, 'authenticated'::regrole))
order by 1 desc, 2, 3 nulls first, 4;

-- Ter informatie: RLS staat aan op profiles? (verwacht: true)
select relrowsecurity as rls_aan from pg_class where oid = 'public.profiles'::regclass;


-- ============================================================
-- STAP 2: DE WIJZIGING (één transactie)
-- ============================================================

begin;

-- anon (niet ingelogd) mag niets schrijven in profiles.
-- Intrekken op tabelniveau trekt ook eventuele kolomrechten in.
revoke insert, update, delete, truncate, references, trigger
    on table public.profiles from anon;

-- authenticated mag de beheerdersvlag nooit zelf zetten.
revoke update (is_admin) on public.profiles from authenticated;

-- Controle: klopt het resultaat en werkt de app nog? Zo niet: alles terug.
do $$
begin
    if has_column_privilege('anon', 'public.profiles', 'is_admin', 'UPDATE')
       or has_column_privilege('authenticated', 'public.profiles', 'is_admin', 'UPDATE') then
        raise exception 'anon of authenticated kan is_admin nog wijzigen (via PUBLIC of een andere rol?). Niets gewijzigd.';
    end if;

    if has_table_privilege('anon', 'public.profiles', 'INSERT')
       or has_table_privilege('anon', 'public.profiles', 'UPDATE')
       or has_table_privilege('anon', 'public.profiles', 'DELETE')
       or has_table_privilege('anon', 'public.profiles', 'TRUNCATE') then
        raise exception 'anon heeft nog schrijfrechten op profiles (via PUBLIC of een andere rol?). Niets gewijzigd.';
    end if;

    -- De app moet deze vier kolommen blijven kunnen bijwerken.
    if not (has_column_privilege('authenticated', 'public.profiles', 'name', 'UPDATE')
            and has_column_privilege('authenticated', 'public.profiles', 'email', 'UPDATE')
            and has_column_privilege('authenticated', 'public.profiles', 'avatar_url', 'UPDATE')
            and has_column_privilege('authenticated', 'public.profiles', 'city', 'UPDATE')) then
        raise exception 'authenticated mist update op name/email/avatar_url/city; de app zou breken. Niets gewijzigd.';
    end if;

    -- Lezen moet ongewijzigd blijven.
    if not has_table_privilege('authenticated', 'public.profiles', 'SELECT') then
        raise exception 'authenticated mist select op profiles. Niets gewijzigd.';
    end if;

    raise notice 'In orde: anon en authenticated kunnen is_admin niet wijzigen; de app-rechten zijn intact.';
end
$$;

commit;


-- ============================================================
-- TERUGDRAAIEN (alleen als het echt nodig is)
-- ============================================================
-- Zet de oude toestand van anon terug. Niet nodig voor de app.
--   grant insert, update, delete, truncate, references, trigger
--       on table public.profiles to anon;
