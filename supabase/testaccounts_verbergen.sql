-- ============================================================
-- Testaccounts verbergen bij Biervrienden (zoeken en "Snel toevoegen")
-- ============================================================
-- NIET zomaar uitvoeren: eerst stap 1, dan de id's controleren en invullen
-- in stap 3. Er wordt geen account en geen gegevens verwijderd.
--
-- Wat het doet:
--   * profiles krijgt een vlag hidden_from_discovery (standaard false).
--   * search_profiles (zoeken op naam) en suggest_friends ("Snel
--     toevoegen") slaan profielen met die vlag over.
--   * Alleen de beheerder (SQL-editor) kan de vlag zetten; gebruikers
--     kunnen hem niet zelf aanpassen (geen kolomrecht voor authenticated).
--
-- Wat het NIET doet:
--   * Bestaande vriendschappen blijven gewoon zichtbaar (list_friends
--     verandert niet): wie al bevriend is met een testaccount, ziet dat nog.
--   * De testaccounts zelf kunnen de app normaal blijven gebruiken.
--   * Een QR-code van een testaccount scannen werkt nog (get_profile_by_id).
--
-- Waarom op id en niet op naam: namen kiest iedereen zelf en zijn niet
-- uniek. Een filter op "Kirubel" of "tester" kan een echte gebruiker met
-- die naam verbergen. Een vlag op de exacte account-id kan dat niet.


-- ------------------------------------------------------------
-- STAP 1 (alleen lezen): testaccounts opzoeken
-- ------------------------------------------------------------
-- Controleer in de uitkomst welke rijen echt de testaccounts zijn
-- ("Bierkompad admins", "Kirubel", "Googleplay tester"). Kopieer hun id.
select id, name, email, is_admin, created_at
from public.profiles
where name ilike any (array['%admin%', '%kirub%', '%tester%', '%google%', '%bierkompa%'])
order by created_at;


-- ------------------------------------------------------------
-- STAP 2: vlag + aangepaste zoek- en suggestiefuncties
-- ------------------------------------------------------------
-- Kan veilig opnieuw uitgevoerd worden. Alles of niets (transactie).
begin;

alter table public.profiles
    add column if not exists hidden_from_discovery boolean not null default false;

create or replace function public.search_profiles(p_query text)
returns table(id uuid, name text, avatar_url text)
language sql
security definer set search_path = public
stable
as $$
    select p.id, p.name, p.avatar_url
    from public.profiles p
    where p.id <> auth.uid()
      and not p.hidden_from_discovery
      and p.name ilike '%' || p_query || '%'
    order by p.name
    limit 20;
$$;

grant execute on function public.search_profiles(text) to authenticated;

create or replace function public.suggest_friends(p_limit int default 12)
returns table(id uuid, name text, avatar_url text)
language sql
security definer set search_path = public
stable
as $$
    select p.id, p.name, p.avatar_url
    from public.profiles p
    where p.id <> auth.uid()
      and not p.hidden_from_discovery
      and not exists (
          select 1 from public.friend_requests fr
          where (fr.requester_id = auth.uid() and fr.addressee_id = p.id)
             or (fr.requester_id = p.id and fr.addressee_id = auth.uid())
      )
    order by random()
    limit p_limit;
$$;

grant execute on function public.suggest_friends(int) to authenticated;

do $$
begin
    if has_column_privilege('anon', 'public.profiles', 'hidden_from_discovery', 'UPDATE')
       or has_column_privilege('authenticated', 'public.profiles', 'hidden_from_discovery', 'UPDATE') then
        raise exception 'anon of authenticated zou hidden_from_discovery zelf kunnen wijzigen (UPDATE-recht op de hele tabel?). Niets gewijzigd.';
    end if;
    raise notice 'In orde: vlag toegevoegd; zoeken en suggesties slaan verborgen profielen over.';
end
$$;

commit;


-- ------------------------------------------------------------
-- STAP 3: de testaccounts verbergen (id's uit stap 1 invullen)
-- ------------------------------------------------------------
-- Vervang de drie voorbeeldwaarden door de echte id's. Zolang er nog
-- 'VUL-ID-IN' staat, stopt dit met een foutmelding en verandert er niets.
-- Klopt het aantal gevonden profielen niet, dan wordt alles teruggedraaid.
begin;

do $$
declare
    ids uuid[] := array[
        'VUL-ID-IN-bierkompad-admins',
        'VUL-ID-IN-kirubel',
        'VUL-ID-IN-googleplay-tester'
    ]::uuid[];
    n int;
begin
    update public.profiles set hidden_from_discovery = true where id = any(ids);
    get diagnostics n = row_count;
    if n <> array_length(ids, 1) then
        raise exception '% van % profielen gevonden; controleer de id''s. Niets gewijzigd.', n, array_length(ids, 1);
    end if;
    raise notice '% testaccounts verborgen bij zoeken en suggesties.', n;
end
$$;

commit;

-- Controle achteraf (alleen lezen):
-- select id, name, hidden_from_discovery from public.profiles where hidden_from_discovery;

-- Terugdraaien voor één account (zichtbaar maken):
-- update public.profiles set hidden_from_discovery = false where id = '...';
