-- ============================================================
-- Controle: verborgen testaccounts (ALLEEN LEZEN, wijzigt niets)
-- ============================================================
-- Doet zich voor als een gewone ingelogde gebruiker en controleert:
--   1. zoeken op de naam van elk verborgen account toont dat account niet;
--   2. vriendensuggesties bevatten geen verborgen account;
--   3. andere gebruikers met dezelfde naam blijven vindbaar;
--   4. gebruikers kunnen hidden_from_discovery niet zelf wijzigen.
--
-- De SQL-editor toont alleen het resultaat van de laatste opdracht. Daarom
-- verschijnt de uitkomst als (rode) foutmelding "CONTROLE-UITKOMST ...".
-- Dat is GEEN echte fout: door die melding wordt alles automatisch
-- teruggedraaid, er wordt niets opgeslagen.

do $$
declare
    v_ids   uuid[];
    v_names text[];
    v_user  uuid;
    r       record;
    v_ok    boolean;
begin
    -- Als beheerder: verborgen accounts en een gewone testgebruiker kiezen.
    select coalesce(array_agg(id), '{}'), coalesce(array_agg(name), '{}')
      into v_ids, v_names
      from public.profiles where hidden_from_discovery;

    select id into v_user
      from public.profiles
     where not hidden_from_discovery and not coalesce(is_admin, false)
     order by created_at
     limit 1;

    if v_user is null then
        raise exception 'CONTROLE-UITKOMST: geen gewone gebruiker gevonden om mee te testen.';
    end if;

    -- Vanaf hier als die gewone gebruiker.
    perform set_config('request.jwt.claims',
        json_build_object('sub', v_user::text, 'role', 'authenticated')::text, true);
    -- Ook de oudere vorm, zodat auth.uid() de testgebruiker in elke versie herkent.
    perform set_config('request.jwt.claim.sub', v_user::text, true);
    set local role authenticated;

    select
        cardinality(v_ids) as verborgen,
        (select count(*) from unnest(v_names) n cross join lateral public.search_profiles(n) s
          where s.id = any(v_ids)) as zoeken_verborgen,
        (select count(*) from unnest(v_names) n cross join lateral public.search_profiles(n) s
          where not (s.id = any(v_ids))) as naamgenoten,
        (select count(*) from public.suggest_friends(100000) s where s.id = any(v_ids)) as sugg_verborgen,
        (select count(*) from public.suggest_friends(100000)) as sugg_totaal,
        has_column_privilege('authenticated', 'public.profiles', 'hidden_from_discovery', 'UPDATE') as gebruiker_kan,
        has_column_privilege('anon', 'public.profiles', 'hidden_from_discovery', 'UPDATE') as anoniem_kan
      into r;

    v_ok := r.verborgen = 3 and r.zoeken_verborgen = 0 and r.sugg_verborgen = 0
            and not r.gebruiker_kan and not r.anoniem_kan;

    raise exception 'CONTROLE-UITKOMST (geen echte fout, niets opgeslagen): % | verborgen accounts: % (moet 3) | zoeken toont verborgen: % (moet 0) | naamgenoten vindbaar: % | suggesties met verborgen: % (moet 0) van % | gebruiker kan wijzigen: % (moet false) | anoniem kan wijzigen: % (moet false)',
        case when v_ok then 'ALLES IN ORDE' else 'NIET IN ORDE' end,
        r.verborgen, r.zoeken_verborgen, r.naamgenoten, r.sugg_verborgen, r.sugg_totaal,
        r.gebruiker_kan, r.anoniem_kan;
end
$$;
