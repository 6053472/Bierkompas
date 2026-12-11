-- ============================================================
-- locatietype_wijzigen (fase 1, december 2026)
-- ============================================================
-- Laat een beheerder het type van een bestaande locatie wijzigen vanuit het
-- beheerpaneel (Locaties toevoegen -> knop "Type wijzigen").
--
-- Locatietypen en waar ze staan:
--   fixed_brewery      vaste brouwerij       public.breweries            favoriet: ('brewery', id)
--   submitted_brewery  aangemelde brouwerij  public.brewery_submissions  favoriet: ('brewery', 900000 + id)
--   horeca             horeca                public.horeca_submissions   favoriet: ('horeca', 900000 + id)
--   stay               overnachting          public.brewery_stays        (geen favorieten/badges)
--
-- Een typewijziging verplaatst de rij naar een andere tabel en krijgt daar
-- een nieuw id. De functie doet alles in één transactie:
--   1. leest de bronrij (vergrendeld),
--   2. zet de gegevens om naar de doeltabel; wat geen eigen kolom heeft
--      (bijv. openingstijden, oprichtingsjaar) komt als tekstregel in de
--      omschrijving/weetjes, zodat niets verloren gaat,
--   3. verhuist favorieten (dubbele favoriet van dezelfde gebruiker wordt
--      samengevoegd), locatie-badges en feed-verwijzingen naar het nieuwe id,
--   4. verwijdert de bronrij,
--   5. bewaart de volledige oude en nieuwe rij in het logboek
--      public.location_type_changes.
-- Met p_dry_run = true (standaard) wordt niets gewijzigd: de functie geeft
-- alleen terug wat er zou gebeuren (voorbeeld in het beheerpaneel).
--
-- Bewust geblokkeerd: naar "overnachting" zetten terwijl gebruikers de
-- locatie als favoriet hebben of er badges aan hangen (overnachtingen kennen
-- die niet; dat zou gebruikersgegevens laten verdwijnen).
--
-- Ook geblokkeerd: een aanmelding die nog niet is goedgekeurd naar "vaste
-- brouwerij" of "overnachting" zetten (die zijn direct openbaar zichtbaar).
--
-- Wijzigt geen bestaande tabellen, kolommen of policies. Voegt toe:
-- tabel location_type_changes (+ RLS: alleen beheerders lezen) en functie
-- admin_change_location_type. Opnieuw uitvoeren is veilig.
--
-- Herzien na de beveiligingscontrole (december 2026):
--   * search_path = '' (alle objecten staan volledig gekwalificeerd);
--   * p_dry_run = null telt als proefrun (nooit per ongeluk echt uitvoeren);
--   * niet-goedgekeurde aanmeldingen kunnen niet naar vast/overnachting;
--   * nieuw id voor een vaste brouwerij hergebruikt nooit een id waar nog
--     favorieten, badges, feedberichten of logboekregels naar verwijzen;
--   * created_at, rejection_reason en provincie blijven behouden;
--   * waarschuwing als een horecalocatie uit een import komt (bron/bron_id);
--   * logboektabel: anon/authenticated kunnen er technisch niet in schrijven;
--   * alles in één transactie: bij een fout wordt niets aangemaakt.

begin;

create table if not exists public.location_type_changes (
    id bigint generated always as identity primary key,
    changed_at timestamptz not null default now(),
    changed_by uuid,
    from_type text not null,
    from_id bigint not null,
    to_type text not null,
    to_id bigint not null,
    old_row jsonb not null,
    new_row jsonb not null,
    favorites_moved integer not null default 0,
    favorites_merged integer not null default 0,
    badge_tags_moved integer not null default 0,
    feed_items_relinked integer not null default 0,
    feed_items_unlinked integer not null default 0
);

alter table public.location_type_changes enable row level security;

-- Alleen lezen via de API (en RLS beperkt dat tot beheerders). Schrijven gebeurt
-- uitsluitend in de functie hieronder.
revoke all on table public.location_type_changes from public, anon, authenticated;
grant select on table public.location_type_changes to authenticated;

drop policy if exists "Locatietype-wijzigingen: beheerders lezen" on public.location_type_changes;
create policy "Locatietype-wijzigingen: beheerders lezen" on public.location_type_changes
    for select to authenticated using (public.is_admin());

create or replace function public.admin_change_location_type(
    p_from_type text,
    p_from_id bigint,
    p_to_type text,
    p_dry_run boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_types constant text[] := array['fixed_brewery', 'submitted_brewery', 'horeca', 'stay'];
    v_old jsonb;
    v_new jsonb;
    v_to_id bigint;

    -- Gemeenschappelijke velden.
    v_name text;
    v_about text;
    v_street text := '';
    v_house text := '';
    v_postal text := '';
    v_city text := '';
    v_province text;
    v_country text;
    v_website text;
    v_image text;
    v_lat double precision;
    v_lon double precision;
    v_taproom boolean := false;
    v_extra text[] := '{}';
    v_owner uuid;
    v_status text := 'approved';
    v_approved_at timestamptz := now();
    v_approved_by uuid := auth.uid();
    v_created_at timestamptz;
    v_rejection text;

    v_address text;
    v_fact text;
    v_parts text[];
    v_left text;
    v_right text;

    v_old_fav_type text;
    v_old_fav_id bigint;
    v_old_tag_ids bigint[];
    v_new_fav_type text;
    v_new_fav_id bigint;

    v_fav_total integer := 0;
    v_fav_merged integer := 0;
    v_fav_moved integer := 0;
    v_tag_total integer := 0;
    v_tag_moved integer := 0;
    v_feed_total integer := 0;
    v_feed_relinked integer := 0;
    v_feed_unlinked integer := 0;
    v_warnings text[] := '{}';
    v_full_about text;
begin
    if not public.is_admin() then
        raise exception 'Alleen beheerders mogen het locatietype wijzigen.';
    end if;
    if not (p_from_type = any (v_types)) or not (p_to_type = any (v_types)) then
        raise exception 'Onbekend locatietype (toegestaan: %).', array_to_string(v_types, ', ');
    end if;
    if p_from_type = p_to_type then
        raise exception 'Kies een ander type dan het huidige.';
    end if;

    -- 1. Bronrij lezen en vergrendelen.
    if p_from_type = 'fixed_brewery' then
        select to_jsonb(b) into v_old from public.breweries b where b.id = p_from_id for update;
    elsif p_from_type = 'submitted_brewery' then
        select to_jsonb(s) into v_old from public.brewery_submissions s where s.id = p_from_id for update;
    elsif p_from_type = 'horeca' then
        select to_jsonb(h) into v_old from public.horeca_submissions h where h.id = p_from_id for update;
    else
        select to_jsonb(s) into v_old from public.brewery_stays s where s.id = p_from_id for update;
    end if;
    if v_old is null then
        raise exception 'Locatie niet gevonden (% %).', p_from_type, p_from_id;
    end if;

    -- 2. Omzetten naar gemeenschappelijke velden.
    v_lat := (v_old ->> 'latitude')::double precision;
    v_lon := (v_old ->> 'longitude')::double precision;
    v_created_at := (v_old ->> 'created_at')::timestamptz;

    if p_from_type = 'fixed_brewery' then
        v_name := v_old ->> 'title';
        v_city := coalesce(v_old ->> 'location', '');
        v_about := coalesce(v_old ->> 'about', '');
        v_image := nullif(v_old ->> 'image_url', '');
        v_taproom := (v_old -> 'tags') ? 'PROEFLOKAAL';
        if (v_old -> 'tags') ? 'NEDERLAND' then v_country := 'NL';
        elsif (v_old -> 'tags') ? 'BELGIË' then v_country := 'BE';
        end if;
        for v_fact in select jsonb_array_elements_text(coalesce(v_old -> 'facts', '[]'::jsonb)) loop
            if v_fact ilike 'Adres:%' and v_address is null then
                v_address := btrim(substr(v_fact, 7));
            elsif v_fact ilike 'Website:%' and v_website is null then
                v_website := nullif(btrim(substr(v_fact, 9)), '');
            elsif v_fact ilike 'Provincie:%' and v_province is null then
                v_province := nullif(btrim(substr(v_fact, 11)), '');
            else
                v_extra := array_append(v_extra, v_fact);
            end if;
        end loop;
        if coalesce(v_old ->> 'founded', '') <> '' then
            v_extra := array_append(v_extra, ('Opgericht: ' || (v_old ->> 'founded')));
        end if;
        -- Vormen in de live gegevens: "Straat 12, Plaats", "Straat 12, 1234 AB Plaats",
        -- "Straat 12, 1234 AB, Plaats" en "Straat 1 – 3F  1234 AB" (zonder komma).
        if v_address is not null then
            v_left := btrim(split_part(v_address, ',', 1));
            -- Postcode achter de straat zonder komma ervoor.
            v_parts := regexp_match(v_left, '^(.*?)\s+(\d{4}\s?[A-Za-z]{2})$');
            if v_parts is not null then
                v_left := btrim(v_parts[1]);
                v_postal := v_parts[2];
            end if;
            v_parts := regexp_match(v_left, '^(.*?)\s+(\d+\S*(?:\s*[-/–]\s*\S+)?)$');
            if v_parts is not null then
                v_street := v_parts[1];
                v_house := v_parts[2];
            else
                v_street := v_left;
            end if;
            -- Overige delen: postcode (eventueel met plaats) of plaats.
            for v_right in
                select btrim(x) from unnest((string_to_array(v_address, ','))[2:]) as x where btrim(x) <> ''
            loop
                v_parts := regexp_match(v_right, '^(\d{4}\s?[A-Za-z]{2}|\d{4})(?:\s+(.+))?$');
                if v_parts is not null then
                    if v_postal = '' then v_postal := v_parts[1]; end if;
                    if v_city = '' and v_parts[2] is not null then v_city := v_parts[2]; end if;
                elsif v_city = '' then
                    v_city := v_right;
                end if;
            end loop;
        end if;
    elsif p_from_type in ('submitted_brewery', 'horeca') then
        v_name := v_old ->> 'naam';
        v_about := coalesce(v_old ->> 'beschrijving', '');
        v_street := coalesce(v_old ->> 'street', '');
        v_house := coalesce(v_old ->> 'house_number', '');
        v_postal := coalesce(v_old ->> 'postal_code', '');
        v_city := coalesce(v_old ->> 'city', '');
        v_province := nullif(v_old ->> 'province', '');
        v_website := nullif(v_old ->> 'website', '');
        v_image := nullif(v_old ->> 'photo_url', '');
        v_owner := (v_old ->> 'user_id')::uuid;
        v_status := coalesce(v_old ->> 'status', 'approved');
        v_approved_at := (v_old ->> 'approved_at')::timestamptz;
        v_approved_by := (v_old ->> 'approved_by')::uuid;
        v_rejection := nullif(v_old ->> 'rejection_reason', '');
        if v_status <> 'approved' and p_to_type in ('fixed_brewery', 'stay') then
            raise exception 'Deze aanmelding is nog niet goedgekeurd (status: %). Keur hem eerst goed: een vaste brouwerij of overnachting is direct voor iedereen zichtbaar.', v_status;
        end if;
        if p_from_type = 'horeca' and coalesce(v_old ->> 'bron', '') <> '' then
            v_warnings := array_append(v_warnings, format('Deze horeca komt uit een import (bron "%s"). Draai je die import later opnieuw, dan komt hij opnieuw als horeca terug.', v_old ->> 'bron'));
        end if;
    else
        v_name := v_old ->> 'naam';
        v_about := coalesce(v_old ->> 'beschrijving', '');
        v_city := coalesce(v_old ->> 'plaats', '');
        v_province := nullif(v_old ->> 'provincie', '');
        v_country := v_old ->> 'land';
        v_postal := coalesce(v_old ->> 'postcode', '');
        v_website := nullif(v_old ->> 'website', '');
        v_image := nullif(v_old ->> 'image_url', '');
        v_parts := regexp_match(coalesce(v_old ->> 'straat', ''), '^(.*?)\s+(\d+\S*(?:\s*[-/]\s*\S+)?)$');
        if v_parts is not null then
            v_street := v_parts[1];
            v_house := v_parts[2];
        else
            v_street := coalesce(v_old ->> 'straat', '');
        end if;
    end if;

    if v_country is null then
        if v_postal ~ '^\d{4}\s?[A-Za-z]{2}$' then v_country := 'NL';
        elsif v_postal ~ '^\d{4}$' then v_country := 'BE';
        end if;
    end if;
    v_postal := regexp_replace(v_postal, '^(\d{4})\s?([A-Za-z]{2})$', '\1 \2');

    if p_to_type in ('fixed_brewery', 'stay') and (v_lat is null or v_lon is null) then
        raise exception 'Deze locatie heeft geen coördinaten; % vereist een positie op de kaart.', p_to_type;
    end if;
    if p_to_type = 'stay' and v_country is null then
        raise exception 'Land (NL of BE) is niet te bepalen uit postcode of gegevens; vul eerst een postcode in.';
    end if;
    if p_to_type in ('submitted_brewery', 'horeca') and (v_street = '' or v_house = '' or v_city = '') then
        v_warnings := array_append(v_warnings, 'Straat, huisnummer of plaats ontbreekt en blijft leeg; vul die na de wijziging aan.');
    end if;
    -- Proeflokaal-markering heeft alleen bij vaste brouwerijen een eigen veld.
    if v_taproom and p_to_type <> 'fixed_brewery' then
        v_extra := array_append(v_extra, 'Proeflokaal/restaurant: ja');
    end if;
    -- Provincie heeft bij vaste brouwerijen geen eigen veld.
    if v_province is not null and p_to_type = 'fixed_brewery' then
        v_extra := array_append(v_extra, 'Provincie: ' || v_province);
    end if;

    v_full_about := btrim(concat_ws(E'\n\n', nullif(btrim(v_about), ''),
                                    nullif(array_to_string(v_extra, E'\n'), '')));

    -- Favorieten-/badgesleutels.
    v_old_fav_type := case p_from_type when 'horeca' then 'horeca' when 'stay' then null else 'brewery' end;
    v_old_fav_id := case p_from_type
        when 'fixed_brewery' then p_from_id
        when 'stay' then null
        else 900000 + p_from_id end;
    -- Het beheerpaneel bewaarde horeca-badges tot nu toe met het kale id.
    v_old_tag_ids := case p_from_type
        when 'horeca' then array[p_from_id, 900000 + p_from_id]
        when 'stay' then array[]::bigint[]
        else array[v_old_fav_id] end;

    if v_old_fav_type is not null then
        select count(*) into v_fav_total from public.favorites
            where item_type = v_old_fav_type and item_id = v_old_fav_id;
        select count(*) into v_tag_total from public.location_badge_tags
            where item_type = v_old_fav_type and item_id = any (v_old_tag_ids);
        if v_old_fav_type = 'brewery' then
            select count(*) into v_feed_total from public.feed_items where brewery_id = v_old_fav_id;
        end if;
    end if;

    if p_to_type = 'stay' and (v_fav_total > 0 or v_tag_total > 0) then
        raise exception 'Niet mogelijk: % gebruiker(s) hebben deze locatie als favoriet en/of er hangen % badge(s) aan. Overnachtingen hebben geen favorieten of badges, dus die gegevens zouden verdwijnen.', v_fav_total, v_tag_total;
    end if;
    if v_feed_total > 0 and p_to_type not in ('fixed_brewery', 'submitted_brewery') then
        v_warnings := array_append(v_warnings, format('%s feedbericht(en) verwijzen naar deze brouwerij; die verwijzing vervalt (de tekst van het bericht blijft).', v_feed_total));
    end if;

    -- Voorbeeld van de nieuwe rij (zonder id).
    v_new := case p_to_type
        when 'fixed_brewery' then jsonb_build_object(
            'title', v_name,
            'location', v_city,
            'about', v_about,
            'tags', to_jsonb(array_remove(array[
                case v_country when 'NL' then 'NEDERLAND' when 'BE' then 'BELGIË' end,
                case when v_taproom then 'PROEFLOKAAL' end], null)),
            'facts', to_jsonb(array_remove(array[
                case when v_street <> '' then 'Adres: ' || btrim(v_street || ' ' || v_house)
                    || case when v_postal <> '' or v_city <> '' then ', ' || btrim(v_postal || ' ' || v_city) else '' end end,
                case when v_website is not null then 'Website: ' || v_website end], null) || v_extra),
            'latitude', v_lat, 'longitude', v_lon, 'image_url', v_image)
        when 'stay' then jsonb_build_object(
            'naam', v_name, 'plaats', v_city, 'provincie', v_province, 'land', v_country,
            'straat', nullif(btrim(v_street || ' ' || v_house), ''), 'postcode', nullif(v_postal, ''),
            'website', v_website, 'latitude', v_lat, 'longitude', v_lon,
            'beschrijving', nullif(v_full_about, ''), 'verblijf_bevestigd', true, 'image_url', v_image)
        else jsonb_build_object(
            'naam', v_name, 'beschrijving', nullif(v_full_about, ''),
            'street', v_street, 'house_number', v_house, 'postal_code', v_postal, 'city', v_city,
            'province', v_province, 'latitude', v_lat, 'longitude', v_lon,
            'photo_url', v_image, 'website', v_website, 'status', v_status,
            'rejection_reason', v_rejection)
        end;

    -- null telt als proefrun: echt wijzigen alleen met p_dry_run = false.
    if coalesce(p_dry_run, true) then
        return jsonb_build_object(
            'dry_run', true,
            'from_type', p_from_type, 'from_id', p_from_id, 'to_type', p_to_type,
            'old_row', v_old, 'new_row', v_new,
            'favorites', v_fav_total, 'badge_tags', v_tag_total, 'feed_items', v_feed_total,
            'warnings', to_jsonb(v_warnings));
    end if;

    -- 3. Nieuwe rij aanmaken.
    if p_to_type = 'fixed_brewery' then
        lock table public.breweries in share row exclusive mode;
        -- Nooit een id hergebruiken waar nog iets naar verwijst (favorieten,
        -- badges en feedberichten hebben geen foreign key): anders zou de nieuwe
        -- brouwerij de favorieten van een eerder verwijderde brouwerij erven.
        select greatest(
                   (select coalesce(max(id), 0) from public.breweries),
                   (select coalesce(max(item_id), 0) from public.favorites
                        where item_type = 'brewery' and item_id < 900000),
                   (select coalesce(max(item_id), 0) from public.location_badge_tags
                        where item_type = 'brewery' and item_id < 900000),
                   (select coalesce(max(brewery_id), 0) from public.feed_items
                        where brewery_id < 900000),
                   (select coalesce(max(from_id), 0) from public.location_type_changes
                        where from_type = 'fixed_brewery')
               ) + 1
            into v_to_id;
        if v_to_id >= 900000 then
            raise exception 'Geen vrij id onder 900000 voor een vaste brouwerij.';
        end if;
        insert into public.breweries (id, title, location, about, tags, facts, latitude, longitude, image_url, created_at)
        values (v_to_id, v_new ->> 'title', v_new ->> 'location', v_new ->> 'about',
                array(select jsonb_array_elements_text(v_new -> 'tags')),
                array(select jsonb_array_elements_text(v_new -> 'facts')),
                v_lat, v_lon, v_image, coalesce(v_created_at, now()));
    elsif p_to_type = 'stay' then
        lock table public.brewery_stays in share row exclusive mode;
        select coalesce(max(id), 0) + 1 into v_to_id from public.brewery_stays;
        insert into public.brewery_stays (id, naam, plaats, provincie, land, straat, postcode, website,
                                          latitude, longitude, beschrijving, verblijf_bevestigd, image_url, created_at)
        values (v_to_id, v_name, v_city, v_province, v_country, v_new ->> 'straat', v_new ->> 'postcode', v_website,
                v_lat, v_lon, v_new ->> 'beschrijving', true, v_image, coalesce(v_created_at, now()));
    elsif p_to_type = 'submitted_brewery' then
        insert into public.brewery_submissions (user_id, naam, beschrijving, street, house_number, postal_code, city,
                                                province, latitude, longitude, photo_url, website,
                                                status, approved_at, approved_by, created_at, rejection_reason)
        values (coalesce(v_owner, auth.uid()), v_name, nullif(v_full_about, ''), v_street, v_house, v_postal, v_city,
                v_province, v_lat, v_lon, v_image, v_website,
                v_status, v_approved_at, v_approved_by, coalesce(v_created_at, now()), v_rejection)
        returning id into v_to_id;
    else
        insert into public.horeca_submissions (user_id, naam, beschrijving, street, house_number, postal_code, city,
                                               province, latitude, longitude, photo_url, website,
                                               status, approved_at, approved_by, created_at, rejection_reason)
        values (coalesce(v_owner, auth.uid()), v_name, nullif(v_full_about, ''), v_street, v_house, v_postal, v_city,
                v_province, v_lat, v_lon, v_image, v_website,
                v_status, v_approved_at, v_approved_by, coalesce(v_created_at, now()), v_rejection)
        returning id into v_to_id;
    end if;
    v_new := v_new || jsonb_build_object('id', v_to_id);

    -- 4. Favorieten, badges en feedverwijzingen verhuizen.
    v_new_fav_type := case p_to_type when 'horeca' then 'horeca' when 'stay' then null else 'brewery' end;
    v_new_fav_id := case p_to_type when 'fixed_brewery' then v_to_id when 'stay' then null else 900000 + v_to_id end;

    if v_old_fav_type is not null and v_new_fav_type is not null then
        delete from public.favorites f
            where f.item_type = v_old_fav_type and f.item_id = v_old_fav_id
              and exists (select 1 from public.favorites g
                          where g.user_id = f.user_id and g.item_type = v_new_fav_type and g.item_id = v_new_fav_id);
        get diagnostics v_fav_merged = row_count;
        update public.favorites set item_type = v_new_fav_type, item_id = v_new_fav_id
            where item_type = v_old_fav_type and item_id = v_old_fav_id;
        get diagnostics v_fav_moved = row_count;

        -- Dezelfde badge onder beide id-vormen (kaal en 900000 + id): één houden.
        delete from public.location_badge_tags t
            where t.item_type = v_old_fav_type and t.item_id = any (v_old_tag_ids)
              and exists (select 1 from public.location_badge_tags u
                          where u.item_type = t.item_type and u.item_id = any (v_old_tag_ids)
                            and u.tag = t.tag and u.id < t.id);
        delete from public.location_badge_tags t
            where t.item_type = v_old_fav_type and t.item_id = any (v_old_tag_ids)
              and exists (select 1 from public.location_badge_tags u
                          where u.item_type = v_new_fav_type and u.item_id = v_new_fav_id and u.tag = t.tag);
        update public.location_badge_tags set item_type = v_new_fav_type, item_id = v_new_fav_id
            where item_type = v_old_fav_type and item_id = any (v_old_tag_ids);
        get diagnostics v_tag_moved = row_count;
    end if;

    if v_old_fav_type = 'brewery' then
        if v_new_fav_type = 'brewery' then
            update public.feed_items set brewery_id = v_new_fav_id where brewery_id = v_old_fav_id;
            get diagnostics v_feed_relinked = row_count;
        else
            update public.feed_items set brewery_id = null where brewery_id = v_old_fav_id;
            get diagnostics v_feed_unlinked = row_count;
        end if;
    end if;

    -- 5. Bronrij verwijderen en vastleggen in het logboek.
    if p_from_type = 'fixed_brewery' then
        delete from public.breweries where id = p_from_id;
    elsif p_from_type = 'submitted_brewery' then
        delete from public.brewery_submissions where id = p_from_id;
    elsif p_from_type = 'horeca' then
        delete from public.horeca_submissions where id = p_from_id;
    else
        delete from public.brewery_stays where id = p_from_id;
    end if;

    insert into public.location_type_changes (changed_by, from_type, from_id, to_type, to_id, old_row, new_row,
                                              favorites_moved, favorites_merged, badge_tags_moved,
                                              feed_items_relinked, feed_items_unlinked)
    values (auth.uid(), p_from_type, p_from_id, p_to_type, v_to_id, v_old, v_new,
            v_fav_moved, v_fav_merged, v_tag_moved, v_feed_relinked, v_feed_unlinked);

    return jsonb_build_object(
        'dry_run', false,
        'from_type', p_from_type, 'from_id', p_from_id, 'to_type', p_to_type, 'to_id', v_to_id,
        'new_row', v_new,
        'favorites_moved', v_fav_moved, 'favorites_merged', v_fav_merged,
        'badge_tags_moved', v_tag_moved,
        'feed_items_relinked', v_feed_relinked, 'feed_items_unlinked', v_feed_unlinked,
        'warnings', to_jsonb(v_warnings));
end;
$$;

revoke all on function public.admin_change_location_type(text, bigint, text, boolean) from public, anon;
grant execute on function public.admin_change_location_type(text, bigint, text, boolean) to authenticated;

NOTIFY pgrst, 'reload schema';

commit;
