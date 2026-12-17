-- =====================================================================
-- BierKompas - Pushmeldingen: geheimen in Supabase Vault zetten
-- =====================================================================
-- NIET UITVOEREN ZONDER TOESTEMMING. Pas draaien NA:
--   1. pushmeldingen.sql, en
--   2. het deployen van de Edge Function "push-meldingen" met het secret
--      PUSH_WEBHOOK_SECRET (zie docs/pushmeldingen-stappenplan.md).
-- Vanaf het moment dat dit script klaar is, gaan er echt meldingen uit.
--
-- Stap A (alleen lezen) maakt een nieuw willekeurig geheim. Kopieer de
-- uitkomst en gebruik precies dezelfde waarde:
--   - als Edge Function-secret PUSH_WEBHOOK_SECRET, en
--   - hieronder in stap B bij v_secret.
-- Deel dit geheim met niemand en zet het nergens anders neer.
-- =====================================================================

-- Stap A: nieuw geheim (draai alleen deze regel, slaat niets op)
select encode(extensions.gen_random_bytes(32), 'hex') as nieuw_geheim;


-- Stap B: vul beide waarden in en draai dan het hele blok hieronder.
do $$
declare
    -- Projectinstellingen > Edge Functions > push-meldingen > URL
    v_url text := 'VUL-IN-https://<project-ref>.supabase.co/functions/v1/push-meldingen';
    -- De uitkomst van stap A
    v_secret text := 'VUL-IN-geheim-uit-stap-A';
    v_id uuid;
begin
    if v_url like 'VUL-IN%' or v_secret like 'VUL-IN%' then
        raise exception 'Vul eerst v_url en v_secret in (niets opgeslagen).';
    end if;
    if v_url !~ '^https://[a-z0-9]+\.supabase\.co/functions/v1/push-meldingen$' then
        raise exception 'v_url ziet er niet uit als https://<project-ref>.supabase.co/functions/v1/push-meldingen (niets opgeslagen).';
    end if;
    if v_secret !~ '^[0-9a-f]{64}$' then
        raise exception 'v_secret moet de 64 tekens uit stap A zijn (niets opgeslagen).';
    end if;

    select id into v_id from vault.secrets where name = 'push_function_url';
    if v_id is null then
        perform vault.create_secret(v_url, 'push_function_url', 'BierKompas: URL van Edge Function push-meldingen');
    else
        perform vault.update_secret(v_id, v_url);
    end if;

    v_id := null;
    select id into v_id from vault.secrets where name = 'push_webhook_secret';
    if v_id is null then
        perform vault.create_secret(v_secret, 'push_webhook_secret', 'BierKompas: gedeeld geheim met Edge Function push-meldingen');
    else
        perform vault.update_secret(v_id, v_secret);
    end if;

    raise notice 'Geheimen opgeslagen. Pushmeldingen staan nu aan.';
end;
$$;


-- Stap C: controle (alleen lezen; toont het geheim zelf NIET)
select name, created_at, updated_at
from vault.secrets
where name in ('push_function_url', 'push_webhook_secret')
order by name;
