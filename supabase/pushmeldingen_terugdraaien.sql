-- =====================================================================
-- BierKompas - Pushmeldingen terugdraaien
-- =====================================================================
-- ALLEEN GEBRUIKEN als je de pushmeldingen weer helemaal wilt weghalen.
-- NIET UITVOEREN ZONDER TOESTEMMING.
--
-- Verwijdert uitsluitend wat pushmeldingen.sql en
-- pushmeldingen_geheimen.sql hebben aangemaakt: de twee triggers, de
-- functies, de tabellen push_tokens (apparaat-tokens) en push_deliveries
-- (logboek) en de twee Vault-geheimen. Chatberichten, proosts, profielen en
-- alle andere gegevens blijven onaangeroerd. pg_net blijft aan (andere
-- onderdelen kunnen die gebruiken).
--
-- Snelle noodstop zonder iets te verwijderen: alleen de twee
-- "drop trigger"-regels draaien. Dan gaan er geen meldingen meer uit.
-- =====================================================================

begin;

drop trigger if exists push_notify_messages on public.messages;
drop trigger if exists push_notify_cheers on public.cheers;

drop function if exists public.push_notify();
drop function if exists public.register_push_token(text, text);
drop function if exists public.unregister_push_token(text);

drop table if exists public.push_deliveries;
drop table if exists public.push_tokens;

delete from vault.secrets where name in ('push_function_url', 'push_webhook_secret');

commit;
