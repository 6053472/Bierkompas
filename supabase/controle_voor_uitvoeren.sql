-- ============================================================
-- controle_voor_uitvoeren (december 2026)
-- ============================================================
-- ALLEEN LEZEN. Wijzigt niets: één select op de systeemcatalogus.
-- Draai dit in de Supabase SQL-editor VOORDAT je
--   supabase/locatietype_wijzigen.sql en supabase/muziek_afspelen.sql
-- uitvoert. Elke regel toont een controle, de uitkomst, wat verwacht wordt en
-- of het in orde is. Staat ergens in_orde = false: niet uitvoeren, eerst
-- melden. (De regels met "info" zijn alleen ter informatie.)

with
t(naam) as (values ('breweries'), ('brewery_submissions'), ('horeca_submissions'), ('brewery_stays'),
                   ('favorites'), ('location_badge_tags'), ('feed_items'), ('music_tracks'), ('profiles')),
kolommen(tabel, kolom) as (values
    ('breweries', 'id'), ('breweries', 'title'), ('breweries', 'location'), ('breweries', 'about'),
    ('breweries', 'tags'), ('breweries', 'facts'), ('breweries', 'founded'), ('breweries', 'latitude'),
    ('breweries', 'longitude'), ('breweries', 'image_url'), ('breweries', 'created_at'),
    ('brewery_stays', 'id'), ('brewery_stays', 'naam'), ('brewery_stays', 'plaats'), ('brewery_stays', 'provincie'),
    ('brewery_stays', 'land'), ('brewery_stays', 'straat'), ('brewery_stays', 'postcode'), ('brewery_stays', 'website'),
    ('brewery_stays', 'latitude'), ('brewery_stays', 'longitude'), ('brewery_stays', 'beschrijving'),
    ('brewery_stays', 'verblijf_bevestigd'), ('brewery_stays', 'image_url'), ('brewery_stays', 'created_at'),
    ('brewery_submissions', 'user_id'), ('brewery_submissions', 'province'), ('brewery_submissions', 'website'),
    ('brewery_submissions', 'rejection_reason'), ('brewery_submissions', 'approved_by'),
    ('horeca_submissions', 'user_id'), ('horeca_submissions', 'province'), ('horeca_submissions', 'website'),
    ('horeca_submissions', 'rejection_reason'), ('horeca_submissions', 'bron'), ('horeca_submissions', 'bron_id'),
    ('favorites', 'item_type'), ('favorites', 'item_id'), ('location_badge_tags', 'item_id'),
    ('location_badge_tags', 'tag'), ('feed_items', 'brewery_id'), ('profiles', 'is_admin')),
checks(nr, controle, uitkomst, verwacht, in_orde) as (
    select 1, 'Uitgevoerd als', current_user::text, 'postgres (wordt eigenaar van de nieuwe functie)',
           current_user = 'postgres'
    union all
    select 2, 'Ontbrekende kolommen',
           coalesce((select string_agg(k.tabel || '.' || k.kolom, ', ') from kolommen k
                     where not exists (select 1 from information_schema.columns c
                                       where c.table_schema = 'public' and c.table_name = k.tabel
                                         and c.column_name = k.kolom)), 'geen'),
           'geen', not exists (select 1 from kolommen k
                               where not exists (select 1 from information_schema.columns c
                                                 where c.table_schema = 'public' and c.table_name = k.tabel
                                                   and c.column_name = k.kolom))
    union all
    select 3, 'Eigen triggers op betrokken tabellen',
           coalesce((select string_agg(c.relname || '.' || tg.tgname, ', ')
                     from pg_trigger tg join pg_class c on c.oid = tg.tgrelid
                     where c.relnamespace = 'public'::regnamespace and not tg.tgisinternal
                       and c.relname in (select naam from t)), 'geen'),
           'geen (anders eerst bekijken wat ze doen)',
           not exists (select 1 from pg_trigger tg join pg_class c on c.oid = tg.tgrelid
                       where c.relnamespace = 'public'::regnamespace and not tg.tgisinternal
                         and c.relname in (select naam from t))
    union all
    select 4, 'Foreign keys naar locatietabellen',
           coalesce((select string_agg(conrelid::regclass::text || ' -> ' || confrelid::regclass::text, ', ')
                     from pg_constraint where contype = 'f'
                       and confrelid in (select oid from pg_class where relnamespace = 'public'::regnamespace
                                          and relname in ('breweries', 'brewery_submissions', 'horeca_submissions', 'brewery_stays'))), 'geen'),
           'geen (anders kan verwijderen van de bronrij cascaderen)',
           not exists (select 1 from pg_constraint where contype = 'f'
                         and confrelid in (select oid from pg_class where relnamespace = 'public'::regnamespace
                                            and relname in ('breweries', 'brewery_submissions', 'horeca_submissions', 'brewery_stays')))
    union all
    select 5, 'Eigenaar / FORCE RLS betrokken tabellen',
           (select string_agg(relname || '=' || pg_get_userbyid(relowner)
                              || case when relforcerowsecurity then ' (FORCE)' else '' end, ', ' order by relname)
            from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and relname in (select naam from t)),
           'alle eigenaar postgres, geen FORCE',
           not exists (select 1 from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r'
                         and relname in (select naam from t)
                         and (pg_get_userbyid(relowner) <> 'postgres' or relforcerowsecurity))
    union all
    select 6, 'Unieke sleutels favorieten en badges',
           (select string_agg(conname, ', ' order by conname) from pg_constraint
            where conname in ('unique_favorite', 'unique_location_tag')),
           'unique_favorite, unique_location_tag',
           (select count(*) from pg_constraint where conname in ('unique_favorite', 'unique_location_tag')) = 2
    union all
    select 7, 'is_admin(): security definer + search_path',
           coalesce((select prosecdef::text || ' / ' || coalesce(array_to_string(proconfig, ','), 'geen search_path')
                     from pg_proc where oid = to_regprocedure('public.is_admin()')), 'ONTBREEKT'),
           'true / search_path=public',
           coalesce((select prosecdef and array_to_string(proconfig, ',') like '%search_path%'
                     from pg_proc where oid = to_regprocedure('public.is_admin()')), false)
    union all
    select 8, 'Gebruikers kunnen is_admin niet zelf aanpassen',
           'anon: ' || has_column_privilege('anon', 'public.profiles', 'is_admin', 'UPDATE')::text
           || ', authenticated: ' || has_column_privilege('authenticated', 'public.profiles', 'is_admin', 'UPDATE')::text,
           'anon: false, authenticated: false',
           not has_column_privilege('anon', 'public.profiles', 'is_admin', 'UPDATE')
           and not has_column_privilege('authenticated', 'public.profiles', 'is_admin', 'UPDATE')
    union all
    select 9, 'Gebruikers kunnen geen objecten in schema public maken',
           'anon: ' || has_schema_privilege('anon', 'public', 'CREATE')::text
           || ', authenticated: ' || has_schema_privilege('authenticated', 'public', 'CREATE')::text,
           'anon: false, authenticated: false',
           not has_schema_privilege('anon', 'public', 'CREATE')
           and not has_schema_privilege('authenticated', 'public', 'CREATE')
    union all
    select 10, 'Storage-policies zonder bucket-filter (zouden ook voor "music" gelden)',
           coalesce((select string_agg(policyname || ' (' || cmd || ')', ', ') from pg_policies
                     where schemaname = 'storage' and tablename = 'objects'
                       and coalesce(qual, '') || coalesce(with_check, '') not like '%bucket_id%'), 'geen'),
           'geen',
           not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects'
                         and coalesce(qual, '') || coalesce(with_check, '') not like '%bucket_id%')
    union all
    select 11, 'Bucket "music" bestaat al',
           (select count(*)::text from storage.buckets where id = 'music'),
           '0 (het script maakt hem aan)', (select count(*) from storage.buckets where id = 'music') = 0
    union all
    select 12, 'Bestaande storage-policies die "music" noemen',
           coalesce((select string_agg(policyname, ', ') from pg_policies
                     where schemaname = 'storage' and tablename = 'objects'
                       and (coalesce(qual, '') || coalesce(with_check, '')) like '%music%'), 'geen'),
           'geen', not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects'
                                 and (coalesce(qual, '') || coalesce(with_check, '')) like '%music%')
    union all
    select 13, 'Naamconflicten (tabel/functie/constraints)',
           concat_ws(', ',
               case when to_regclass('public.location_type_changes') is not null then 'tabel location_type_changes bestaat' end,
               case when exists (select 1 from pg_proc where proname = 'admin_change_location_type') then 'functie bestaat' end,
               case when exists (select 1 from pg_constraint where conname like 'music_tracks_audio_%') then 'constraints bestaan' end,
               case when exists (select 1 from information_schema.columns where table_schema = 'public'
                                   and table_name = 'music_tracks' and column_name in ('audio_url', 'audio_rights_confirmed'))
                    then 'audiokolommen bestaan' end),
           'leeg (nog niets aanwezig)',
           to_regclass('public.location_type_changes') is null
           and not exists (select 1 from pg_proc where proname = 'admin_change_location_type')
           and not exists (select 1 from pg_constraint where conname like 'music_tracks_audio_%')
    union all
    select 14, 'info: aantal beheerders', (select count(*)::text from public.profiles where is_admin), '1 of meer', null
    union all
    select 15, 'info: hoogste id vaste brouwerij / volgende id bij typewijziging',
           (select coalesce(max(id), 0)::text from public.breweries) || ' / ' ||
           (greatest((select coalesce(max(id), 0) from public.breweries),
                     (select coalesce(max(item_id), 0) from public.favorites where item_type = 'brewery' and item_id < 900000),
                     (select coalesce(max(item_id), 0) from public.location_badge_tags where item_type = 'brewery' and item_id < 900000),
                     (select coalesce(max(brewery_id), 0) from public.feed_items where brewery_id < 900000)) + 1)::text,
           'ver onder 900000', null
)
select nr, controle, uitkomst, verwacht, in_orde from checks order by nr;
