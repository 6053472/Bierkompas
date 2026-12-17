-- =====================================================================
-- BierKompas - Pushmeldingen (chat, proost en gedeeld)
-- =====================================================================
-- NIET UITVOEREN ZONDER TOESTEMMING. Zie docs/pushmeldingen-stappenplan.md
-- voor de volgorde (Firebase -> Edge Function -> dit script -> geheimen).
--
-- Wat dit script doet:
--   1. zet de extensie pg_net aan (de database kan dan een HTTP-verzoek
--      sturen naar de Edge Function);
--   2. maakt tabel push_tokens: welke apparaten (telefoon of browser) van
--      welke gebruiker meldingen willen krijgen;
--   3. maakt tabel push_deliveries: logboek waarmee elk bericht en elke
--      proost hoogstens één keer een melding oplevert;
--   4. maakt de functies register_push_token en unregister_push_token die
--      de app aanroept;
--   5. maakt de trigger push_notify op messages en cheers: na een nieuw
--      bericht of een nieuwe proost roept die de Edge Function aan, alleen
--      voor de apparaten van de ONTVANGER.
--
-- Wat dit script NIET doet:
--   - geen bestaande tabel, kolom, policy of gegevens wijzigen of verwijderen;
--   - niets versturen zolang de geheimen (pushmeldingen_geheimen.sql) niet
--     zijn ingevuld: tot dan doet de trigger niets;
--   - een fout bij het versturen blokkeert nooit het chatbericht of de proost.
--
-- Alles staat in één transactie: gaat er iets mis, dan wordt niets opgeslagen.
-- Veilig om nogmaals te draaien. Terugdraaien: pushmeldingen_terugdraaien.sql.
-- =====================================================================

begin;

-- 1. pg_net ------------------------------------------------------------
-- Supabase zet de functies zelf in schema "net" (net.http_post). Het verzoek
-- wordt pas verstuurd als de transactie van het bericht is opgeslagen.
create extension if not exists pg_net with schema extensions;


-- 2. push_tokens -------------------------------------------------------
-- Eén rij per apparaat. Het token is van Firebase (geheim per apparaat).
-- Meldt een ander account zich op hetzelfde apparaat aan, dan verhuist het
-- token naar dat account: een apparaat krijgt nooit meldingen van twee
-- accounts tegelijk.
create table if not exists public.push_tokens (
    token text primary key check (char_length(token) between 20 and 4096),
    user_id uuid not null references public.profiles(id) on delete cascade,
    platform text not null check (platform in ('android', 'web')),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists push_tokens_user_idx on public.push_tokens (user_id);

-- Geen policies: de app komt er alleen via de functies hieronder bij, de
-- Edge Function via service_role (om verlopen tokens op te ruimen).
alter table public.push_tokens enable row level security;
revoke all on public.push_tokens from public, anon, authenticated;
grant select, delete on public.push_tokens to service_role;


-- 3. push_deliveries ---------------------------------------------------
-- Logboek: per bericht (kind 'message') en per proost (kind 'cheer') één
-- rij. Bestaat de rij al, dan gaat er geen tweede melding uit.
create table if not exists public.push_deliveries (
    kind text not null check (kind in ('message', 'cheer')),
    source_id bigint not null,
    created_at timestamptz not null default now(),
    primary key (kind, source_id)
);

create index if not exists push_deliveries_created_idx on public.push_deliveries (created_at);

alter table public.push_deliveries enable row level security;
revoke all on public.push_deliveries from public, anon, authenticated;


-- 4. Functies voor de app ----------------------------------------------

-- Meldt dit apparaat aan voor de ingelogde gebruiker (of werkt het bij).
-- Per gebruiker blijven de 10 meest recente apparaten bewaard.
create or replace function public.register_push_token(p_token text, p_platform text)
returns void
language plpgsql
security definer set search_path = public
as $$
declare
    v_user uuid := auth.uid();
begin
    if v_user is null then
        raise exception 'Je bent niet ingelogd';
    end if;
    if p_token is null or char_length(p_token) not between 20 and 4096 then
        raise exception 'Ongeldig apparaat-token';
    end if;
    if p_platform is null or p_platform not in ('android', 'web') then
        raise exception 'Ongeldig platform';
    end if;

    insert into public.push_tokens (token, user_id, platform)
    values (p_token, v_user, p_platform)
    on conflict (token) do update
        set user_id = excluded.user_id,
            platform = excluded.platform,
            updated_at = now();

    delete from public.push_tokens
    where user_id = v_user
      and token in (
          select token from public.push_tokens
          where user_id = v_user
          order by updated_at desc
          offset 10
      );
end;
$$;

-- Meldt dit apparaat af (bij uitloggen of als de gebruiker meldingen uitzet).
-- Je kunt alleen je eigen apparaat afmelden.
create or replace function public.unregister_push_token(p_token text)
returns void
language sql
security definer set search_path = public
as $$
    delete from public.push_tokens
    where token = p_token
      and user_id = auth.uid();
$$;

revoke all on function public.register_push_token(text, text) from public, anon;
revoke all on function public.unregister_push_token(text) from public, anon;
grant execute on function public.register_push_token(text, text) to authenticated;
grant execute on function public.unregister_push_token(text) to authenticated;


-- 5. Trigger: melding naar de ontvanger ----------------------------------
-- Draait na elk nieuw bericht en elke nieuwe proost. Stuurt de gegevens
-- voor de melding plus de apparaten van de ontvanger naar de Edge Function
-- "push-meldingen". De afzender krijgt nooit een melding.
create or replace function public.push_notify()
returns trigger
language plpgsql
security definer set search_path = public
as $$
declare
    v_url text;
    v_secret text;
    v_tokens jsonb;
    v_source text := case tg_table_name when 'messages' then 'message' else 'cheer' end;
    v_kind text;
    v_sender_name text;
    v_message_type text;
    v_preview text;
    v_is_reply boolean := false;
begin
    begin
        -- Zonder geheimen (nog niet ingericht): niets doen.
        select decrypted_secret into v_url
            from vault.decrypted_secrets where name = 'push_function_url';
        select decrypted_secret into v_secret
            from vault.decrypted_secrets where name = 'push_webhook_secret';
        if coalesce(v_url, '') = '' or coalesce(v_secret, '') = '' then
            return new;
        end if;

        if new.receiver_id is null or new.receiver_id = new.sender_id then
            return new;
        end if;

        -- Alleen de apparaten van de ontvanger.
        select coalesce(jsonb_agg(jsonb_build_object('token', t.token, 'platform', t.platform)), '[]'::jsonb)
            into v_tokens
            from public.push_tokens t
            where t.user_id = new.receiver_id;
        if jsonb_array_length(v_tokens) = 0 then
            return new;
        end if;

        -- Nooit dubbel: bestaat er al een melding voor dit bericht of deze
        -- proost, dan stoppen we hier.
        insert into public.push_deliveries (kind, source_id)
        values (v_source, new.id)
        on conflict do nothing;
        if not found then
            return new;
        end if;

        -- Af en toe het logboek opschonen (ouder dan 30 dagen).
        if random() < 0.01 then
            delete from public.push_deliveries where created_at < now() - interval '30 days';
        end if;

        select coalesce(nullif(trim(p.name), ''), 'Een Biervriend')
            into v_sender_name
            from public.profiles p
            where p.id = new.sender_id;
        v_sender_name := coalesce(v_sender_name, 'Een Biervriend');

        if v_source = 'message' then
            v_message_type := coalesce(new.message_type, 'text');
            if v_message_type in ('beer_share', 'event_invite')
               or coalesce(new.metadata ? 'shared', false) then
                v_kind := 'share';
            else
                v_kind := 'chat';
            end if;
            v_preview := case v_message_type
                when 'beer_share' then coalesce(new.metadata ->> 'name', '')
                when 'event_invite' then coalesce(new.metadata ->> 'name', '')
                when 'image' then ''
                else left(coalesce(new.body, ''), 200)
            end;
        else
            v_kind := 'cheer';
            v_is_reply := new.reply_to_id is not null;
        end if;

        perform net.http_post(
            url := v_url,
            body := jsonb_build_object(
                'kind', v_kind,
                'source', v_source,
                'source_id', new.id,
                'sender_id', new.sender_id,
                'receiver_id', new.receiver_id,
                'sender_name', v_sender_name,
                'message_type', v_message_type,
                'preview', v_preview,
                'is_reply', v_is_reply,
                'tokens', v_tokens
            ),
            headers := jsonb_build_object(
                'Content-Type', 'application/json',
                'x-push-secret', v_secret
            ),
            -- Ruim: na een tijd zonder meldingen moet de Edge Function eerst
            -- opstarten en bij Google inloggen (gemeten: meer dan 5 s). pg_net
            -- verstuurt op de achtergrond, dus dit vertraagt het bericht niet.
            timeout_milliseconds := 15000
        );
    exception when others then
        -- Een melding mag een bericht of proost nooit tegenhouden.
        raise warning 'push_notify (%): % [%]', tg_table_name, sqlerrm, sqlstate;
    end;
    return new;
end;
$$;

revoke all on function public.push_notify() from public, anon, authenticated;

drop trigger if exists push_notify_messages on public.messages;
create trigger push_notify_messages
    after insert on public.messages
    for each row execute function public.push_notify();

drop trigger if exists push_notify_cheers on public.cheers;
create trigger push_notify_cheers
    after insert on public.cheers
    for each row execute function public.push_notify();

commit;


-- 6. Controle (alleen lezen) ---------------------------------------------
-- Verwacht: alles true; geheimen_ingevuld is false tot je
-- pushmeldingen_geheimen.sql hebt gedraaid.
select
    exists (select 1 from pg_extension where extname = 'pg_net') as pg_net_aan,
    exists (select 1 from pg_extension where extname = 'supabase_vault') as vault_aan,
    (select relrowsecurity from pg_class where oid = 'public.push_tokens'::regclass) as push_tokens_rls,
    (select relrowsecurity from pg_class where oid = 'public.push_deliveries'::regclass) as push_deliveries_rls,
    not has_table_privilege('authenticated', 'public.push_tokens', 'select') as app_kan_tokens_niet_lezen,
    not has_table_privilege('anon', 'public.push_tokens', 'select') as anoniem_kan_tokens_niet_lezen,
    has_function_privilege('authenticated', 'public.register_push_token(text, text)', 'execute') as app_kan_aanmelden,
    not has_function_privilege('anon', 'public.register_push_token(text, text)', 'execute') as anoniem_kan_niet_aanmelden,
    exists (select 1 from pg_trigger where tgname = 'push_notify_messages' and not tgisinternal) as trigger_berichten,
    exists (select 1 from pg_trigger where tgname = 'push_notify_cheers' and not tgisinternal) as trigger_proosten,
    (select count(*) = 2 from vault.decrypted_secrets
        where name in ('push_function_url', 'push_webhook_secret')) as geheimen_ingevuld;
