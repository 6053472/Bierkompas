-- ============================================================
-- muziek_afspelen (fase 2, december 2026)
-- ============================================================
-- Brouwers Beats: nummers in de app zelf afspelen in plaats van een externe
-- link te openen. Een beheerder uploadt het audiobestand in het beheerpaneel
-- (Muziek) en bevestigt dat BierKompas de afspeelrechten heeft.
--
-- Wat dit script wijzigt:
--   1. public.music_tracks krijgt twee kolommen:
--        audio_url               link naar het audiobestand (leeg = geen audio)
--        audio_rights_confirmed  true pas als de beheerder de rechten bevestigt
--      De app speelt een nummer alleen af als BEIDE ingevuld zijn; anders
--      blijft de bestaande externe luisterlink werken. Bestaande rijen krijgen
--      audio_url = null en audio_rights_confirmed = false: er verandert voor
--      de huidige (commerciële) nummers dus niets.
--      Twee controles in de database zelf:
--        - rechten bevestigd kan alleen als er ook een audiobestand is;
--        - audio_url moet met http:// of https:// beginnen.
--   2. Nieuwe openbare Storage-bucket "music": max. 25 MB per bestand, alleen
--      audioformaten. Afspelen gaat via de openbare link en heeft geen policy
--      nodig. Policies (alleen voor bucket "music"):
--        - beheerders mogen uploaden, verwijderen en de bestandenlijst zien;
--        - niemand anders mag uploaden, verwijderen of de lijst opvragen
--          (zo zijn ook nog niet vrijgegeven uploads niet op te sommen);
--        - overschrijven is niet toegestaan (geen update-policy).
-- Geen bestaande gegevens, tabellen of policies worden gewijzigd of verwijderd.
-- Alles in één transactie; opnieuw uitvoeren is veilig.
--
-- Herzien na de beveiligingscontrole (december 2026): bucket-instellingen
-- worden afgedwongen ook als de bucket al bestaat, geen openbare
-- bestandenlijst meer, controles op de nieuwe kolommen, policies alleen voor
-- ingelogde beheerders via public.is_admin().

begin;

alter table public.music_tracks add column if not exists audio_url text;
alter table public.music_tracks add column if not exists audio_rights_confirmed boolean not null default false;

alter table public.music_tracks drop constraint if exists music_tracks_audio_rights_check;
alter table public.music_tracks add constraint music_tracks_audio_rights_check
    check (not audio_rights_confirmed or nullif(btrim(audio_url), '') is not null);

alter table public.music_tracks drop constraint if exists music_tracks_audio_url_check;
alter table public.music_tracks add constraint music_tracks_audio_url_check
    check (audio_url is null or audio_url ~* '^https?://');

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('music', 'music', true, 26214400,
        array['audio/mpeg', 'audio/mp4', 'audio/x-m4a', 'audio/aac', 'audio/ogg', 'audio/wav', 'audio/x-wav', 'audio/webm'])
on conflict (id) do update
    set public = true,
        file_size_limit = 26214400,
        allowed_mime_types = array['audio/mpeg', 'audio/mp4', 'audio/x-m4a', 'audio/aac', 'audio/ogg', 'audio/wav', 'audio/x-wav', 'audio/webm'];

-- Naam uit de eerste versie van dit script (gaf iedereen de bestandenlijst).
drop policy if exists "Muziek storage: iedereen mag lezen" on storage.objects;

drop policy if exists "Muziek storage: beheerders mogen lezen" on storage.objects;
create policy "Muziek storage: beheerders mogen lezen" on storage.objects
    for select to authenticated
    using (bucket_id = 'music' and public.is_admin());

drop policy if exists "Muziek storage: beheerders mogen uploaden" on storage.objects;
create policy "Muziek storage: beheerders mogen uploaden" on storage.objects
    for insert to authenticated
    with check (bucket_id = 'music' and public.is_admin());

drop policy if exists "Muziek storage: beheerders mogen verwijderen" on storage.objects;
create policy "Muziek storage: beheerders mogen verwijderen" on storage.objects
    for delete to authenticated
    using (bucket_id = 'music' and public.is_admin());

NOTIFY pgrst, 'reload schema';

commit;
