# Pushmeldingen BierKompas: stappenplan

Status: **voorbereid, nog niets in productie.** Geen SQL uitgevoerd, geen Edge Function
gedeployd, geen secrets gezet, geen build 23. Zolang de stappen hieronder niet zijn gedaan,
werkt de app precies zoals nu.

## Hoe het werkt

```
Bram stuurt een bericht / proost / deelt iets
        │
        ▼
Supabase: rij in messages of cheers
        │  trigger push_notify (alleen apparaten van de ONTVANGER,
        │  maximaal één keer per bericht/proost via push_deliveries)
        ▼
Edge Function "push-meldingen"  ──►  Firebase Cloud Messaging  ──►  telefoon / browser van Anna
   (controleert geheim,                (Google)                     melding met geluid:
    ruimt dode tokens op)                                           Chat / Proost / Gedeeld
```

- **App open en in beeld:** Android en de browser tonen geen melding; de app speelt het eigen
  geluid (zoals nu).
- **App op de achtergrond of dicht:** de melding speelt het geluid van het kanaal; de app zelf
  zwijgt en stopt een geluid dat nog klinkt. Zo hoor je nooit twee geluiden.
- **Afzender:** krijgt nooit een melding (de trigger stuurt alleen de tokens van de ontvanger mee).
- **Nooit dubbel:** één trigger-aanroep per rij, logboek `push_deliveries`, geen automatische
  herhaalpogingen, en elke melding heeft een vaste tag (`message-<id>` / `cheer-<id>`): komt hij
  toch twee keer aan, dan vervangt de tweede de eerste.

## Android-meldingskanalen

| Kanaal-id | Naam (zichtbaar in Android) | Geluid (`res/raw`) | Bron |
|---|---|---|---|
| `bk_chat_1` | Chat | `bk_chat.wav` (2 s, fade-out) | begin van `chat_receive.mp3` |
| `bk_proost_1` | Proost | `bk_proost.wav` (3,4 s) | `cheer.mp3` zonder stilte vooraf |
| `bk_gedeeld_1` | Gedeeld | `bk_gedeeld.wav` (0,9 s) | `share_receive.wav` |

Gebruikers kunnen per kanaal het geluid of de melding uitzetten via Android-instellingen > Apps >
BierKompas > Meldingen. Een ander geluid in een nieuwe versie = nieuw kanaal-id (`bk_chat_2`), in
`MainActivity.kt` én in de Edge Function (`CHANNELS`).

---

## Deel 1: wat Huub moet aanmaken (Firebase)

> Doorsturen aan Huub. Kosten: geen (gratis Spark-abonnement is genoeg).

1. Ga naar <https://console.firebase.google.com> en log in met het **Google-account van
   BierKompas** (niet een persoonlijk account; het project moet van BierKompas blijven).
2. **Project toevoegen** > naam `BierKompas` > Google Analytics **uitzetten** (niet nodig) >
   Project maken.
3. **Android-app toevoegen** (Android-icoon op de projectpagina):
   - Android-pakketnaam: `com.bierkompas.bierkompas` (precies zo)
   - Bijnaam: `BierKompas Android`; SHA-1 mag leeg blijven
   - Download **`google-services.json`**. De overige stappen van de wizard (Gradle) zijn al
     gedaan; die kun je overslaan.
4. **Web-app toevoegen** (`</>`-icoon):
   - Bijnaam: `BierKompas website`; Firebase Hosting **niet** aanvinken
   - Kopieer het blokje `firebaseConfig` (apiKey, authDomain, projectId, storageBucket,
     messagingSenderId, appId).
5. **Web-pushsleutel:** Projectinstellingen (tandwiel) > **Cloud Messaging** > Web configuration >
   Web Push certificates > **Generate key pair**. Kopieer de sleutel (lange tekst, begint vaak
   met `B`).
6. Controleer op hetzelfde tabblad dat **Firebase Cloud Messaging API (V1)** op *Enabled* staat.
7. **Serviceaccount voor de server** (dit is het enige echte geheim):
   - Aanbevolen (minste rechten): Google Cloud Console > IAM en beheer > Serviceaccounts >
     project BierKompas > **Serviceaccount maken** > naam `bierkompas-push` > rol
     **Firebase Cloud Messaging API Admin** > Klaar > open het account > Sleutels >
     Sleutel toevoegen > **JSON**.
   - Alternatief: Firebase Projectinstellingen > Serviceaccounts > *Nieuwe privésleutel genereren*
     (heeft meer rechten dan nodig).
   - Dit JSON-bestand **niet mailen en niet in git zetten**. Het gaat alleen rechtstreeks in
     Supabase (zie deel 3, stap 4).
8. Voeg de ontwikkelaar toe als projectlid (Projectinstellingen > Gebruikers en rechten), zodat
   problemen te onderzoeken zijn zonder het account van Huub.

**Huub levert aan:**

| Wat | Geheim? | Naar |
|---|---|---|
| `google-services.json` | nee (wel binnen het team houden) | ontwikkelaar |
| `firebaseConfig`-blokje (6 waarden) | nee | ontwikkelaar |
| Web-pushsleutel (VAPID, publiek deel) | nee | ontwikkelaar |
| Serviceaccount-JSON | **ja** | alleen degene die Supabase-secrets zet |

## Deel 2: wat de ontwikkelaar daarna doet (geen productie)

1. `google-services.json` in `APP/BierKompas_Foundation_v0.1/android/app/` zetten. De gradle-
   instelling pakt hem automatisch op; zonder dat bestand bouwt de app zoals nu.
2. `web/firebase-config.js` invullen met het `firebaseConfig`-blokje en `vapidKey`.
   Daarna controleren met `node scripts/controleer-firebase-config.mjs` (vanuit `bierkompas_app`):
   controleert pakketnaam, zelfde project op Android en web, web-app-id, de web-pushsleutel,
   de Firebase-versie van de service worker, en dat er geen serviceaccount in staat. Toont
   sleutels nooit volledig.
3. Aanbevolen: in Google Cloud Console > API's en services > Inloggegevens de **browser**-sleutel
   beperken tot websites `https://bierkompas.app/*`. De Android-sleutel alleen beperken met de
   juiste SHA-1's (upload-sleutel én Play-app-ondertekening), anders werkt Android niet meer.
4. Test-build maken (pas na toestemming voor build 23) en testen volgens deel 5.

## Deel 3: Supabase (alleen met toestemming, in deze volgorde)

1. **SQL Editor:** `supabase/pushmeldingen.sql` draaien. De laatste query moet overal `true`
   geven, behalve `geheimen_ingevuld` (= `false`). Er gaan nog geen meldingen uit.
2. **Edge Function deployen**, met één van deze twee manieren:
   - CLI: `npx supabase login` en dan
     `npx supabase functions deploy push-meldingen --project-ref <project-ref> --no-verify-jwt`
     (vanuit de map `bierkompas_app`, waar `supabase/functions/push-meldingen/index.ts` staat).
   - Dashboard: Edge Functions > Deploy a new function > Via editor > naam `push-meldingen` >
     inhoud van `index.ts` plakken > deployen > bij de functie-instellingen **Verify JWT
     uitzetten** (de functie controleert zelf het geheim).
3. **Geheim maken:** in de SQL Editor alleen stap A van `supabase/pushmeldingen_geheimen.sql`
   draaien en de 64 tekens kopiëren.
4. **Edge Function-secrets** (Edge Functions > Secrets):
   - `PUSH_WEBHOOK_SECRET` = de 64 tekens uit stap 3
   - `FIREBASE_SERVICE_ACCOUNT` = de volledige inhoud van het serviceaccount-JSON-bestand
5. **Vault:** in `pushmeldingen_geheimen.sql` stap B de URL van de functie
   (`https://<project-ref>.supabase.co/functions/v1/push-meldingen`) en hetzelfde geheim
   invullen, en draaien. **Vanaf nu gaan er meldingen uit.** Stap C controleert dat beide
   geheimen er zijn (zonder ze te tonen).
6. Controle: Edge Functions > push-meldingen > Logs. Bij een bericht verschijnt een aanroep met
   status 200. `401` = geheimen komen niet overeen; `500` = serviceaccount ontbreekt; `502` =
   serviceaccount ongeldig.

**Noodstop:** in de SQL Editor
`drop trigger if exists push_notify_messages on public.messages; drop trigger if exists push_notify_cheers on public.cheers;`
(chat en proosten blijven gewoon werken). Helemaal weghalen: `supabase/pushmeldingen_terugdraaien.sql`.

## Deel 4: website en Google Play

- **Website:** na de nieuwe web-build de hele build uploaden, inclusief `firebase-config.js` en
  `firebase-messaging-sw.js` in de hoofdmap van bierkompas.app. Op de website zet een gebruiker
  meldingen aan via **Instellingen > Pushmeldingen** (browsers vragen pas toestemming na een klik).
- **Android:** na inloggen vraagt de app op Android 13+ één keer om toestemming voor meldingen.
  Later aan/uit via Instellingen > Pushmeldingen.
- **Inhoud van meldingen:** `SHOW_MESSAGE_PREVIEW = false` (besluit december 2026, privacy
  gaat voor). Een melding toont alleen de afzender en het soort: "Nieuw bericht", "📷 Foto",
  "🍺 Een bier", "📅 Een evenement", "📍 Een locatie", "Bram proost met je!". De tekst van
  berichten en de namen van gedeelde items gaan niet via Google.
- **Privacybeleid en Google Play-formulier:** verplicht vóór publicatie van versie 23, zie deel 6.

## Deel 5: testplan (twee accounts, Android en web)

| # | Situatie bij ontvanger Anna | Actie Bram | Verwacht bij Anna | Bij Bram |
|---|---|---|---|---|
| 1 | App open, in beeld | chatbericht | alleen app-geluid (inschenken), geen melding | niets |
| 2 | App op achtergrond | chatbericht | melding "Bram – Nieuw bericht" (geen tekst), kanaalgeluid Chat, geen app-geluid | niets |
| 3 | App helemaal dicht (weggeveegd) | chatbericht | melding met geluid Chat | niets |
| 4 | App dicht | proost | melding "Proost! 🍻", geluid Proost; bij openen proost in beeld **zonder** tweede geluid | niets |
| 5 | App dicht | bier/evenement/locatie delen | melding "Bram deelde iets met je" – "🍺 Een bier" / "📅 Een evenement" / "📍 Een locatie", geluid Gedeeld | niets |
| 6 | Melding aantikken (2, 3 of 5) | — | app opent de chat met Bram | — |
| 7 | Uitgelogd op toestel | chatbericht | géén melding meer | — |
| 8 | Telefoon in vliegtuigmodus, 2 berichten, dan weer online | 2 berichten | 2 meldingen, niet meer | — |
| 9 | Website in ander tabblad, meldingen aan | chatbericht | browsermelding (standaardgeluid van het systeem) | — |
| 10 | Website in beeld | chatbericht | alleen app-geluid, geen browsermelding | — |
| 11 | Instellingen > Pushmeldingen uit | chatbericht | geen melding; app-geluid wel als de app open is | — |

## Deel 6: privacybeleid en Google Play (vóór publicatie van versie 23)

**Toegepast (december 2026, goedgekeurd):**

- Privacybeleid in de app bijgewerkt (`lib/features/legal/legal_page.dart`): aanvullingen in
  secties 2, 3, 5, 6 en 8 over pushmeldingen, de meldingscode en Google Firebase Cloud
  Messaging (zonder berichtinhoud). Bestaande tekst is ongewijzigd, op één aanvulling na: in
  sectie 6 is "en de meldingscodes van je apparaten" aan de opsomming toegevoegd.
- `privacyVersion` is `'1.1'` (`termsVersion` blijft `'1.0'`). Bij de volgende start ziet elke
  bestaande gebruiker het akkoordscherm met de titel "Privacybeleid bijgewerkt" en een korte
  uitleg. Na bevestigen komt er een nieuwe rij (`1.0` / `1.1`) in `user_consents`. Het oude
  akkoord blijft als historie staan. Profiel, vrienden, chats, instellingen (locatie delen,
  telefoonnummer, geluid) en alle andere gegevens worden niet aangeraakt: het akkoordscherm
  schrijft alleen in `user_consents`.
- Openbare pagina `web/privacybeleid.html` (dezelfde tekst als in de app, gemaakt met
  `python scripts/maak-privacybeleid-html.py`; `test/legal_privacy_test.dart` bewaakt dat de
  tekst gelijk blijft). Na upload: **https://bierkompas.app/privacybeleid.html**. Dit adres is
  nodig in Google Play (App-content > Privacybeleid) en op de winkelpagina.

**Controle vooraf in de live database (alleen lezen, door jou te draaien):** bevestig dat
`user_consents` geen versiecontrole heeft die `1.1` zou weigeren.

```sql
select conname, pg_get_constraintdef(oid) as definitie
from pg_constraint where conrelid = 'public.user_consents'::regclass;

select policyname, cmd, roles, qual, with_check
from pg_policies where schemaname = 'public' and tablename = 'user_consents';
```

Verwacht: primaire sleutel, verwijzing naar `auth.users`, `unique (user_id, terms_version,
privacy_version)` en geen `check` op de versies; policies "Consents: select/insert/update own"
met `auth.uid() = user_id`. Wijkt dit af, dan **niet** publiceren en eerst melden: gebruikers
zouden dan niet meer voorbij het akkoordscherm komen.

**Google Play Console > App-content > Gegevensveiligheid** (concept voor de hele app, op basis
van het privacybeleid 1.1; vergelijk met wat er nu staat voordat je indient):

| Categorie (Play) | Gegevenstype | Verzameld | Gedeeld | Verplicht/optioneel | Doelen |
|---|---|---|---|---|---|
| Persoonlijke info | Naam | ja | nee | verplicht | App-functionaliteit, Accountbeheer |
| Persoonlijke info | E-mailadres | ja | nee | verplicht | Accountbeheer, App-functionaliteit |
| Persoonlijke info | Gebruikers-ID's (account-id) | ja | nee | verplicht | Accountbeheer, App-functionaliteit, Fraudepreventie/beveiliging |
| Persoonlijke info | Telefoonnummer | ja | nee | optioneel | App-functionaliteit (bellen door vrienden, alleen als je dat aanzet) |
| Persoonlijke info | Adres (alleen woonplaats) | ja | nee | optioneel | App-functionaliteit (berichten gericht op woonplaats) |
| Locatie | Precieze locatie | ja | nee | optioneel | App-functionaliteit (alleen opgeslagen bij "Deel mijn locatie met vrienden"; voor afstanden op de kaart alleen tijdelijk verwerkt) |
| Berichten | Andere berichten in de app (chat) | ja | nee | optioneel | App-functionaliteit |
| Foto's en video's | Foto's (profiel, bier, chat, inzendingen) | ja | nee | optioneel | App-functionaliteit |
| App-activiteit | App-interacties (gelogde bieren, favorieten, badges, streak, laatst actief) | ja | nee | verplicht | App-functionaliteit |
| App-activiteit | Andere door gebruikers gegenereerde content (posts, reacties, proefnotities, inzendingen) | ja | nee | optioneel | App-functionaliteit |
| Apparaat- of andere ID's | Push-token (meldingscode) | ja | nee | optioneel | App-functionaliteit |

- **Niet verzameld:** financiële info, gezondheid, contacten, agenda, audio, bestanden,
  webgeschiedenis, crashlogs/diagnostiek, advertentie-ID.
- **"Gedeeld: nee":** Supabase en Google Firebase verwerken gegevens namens BierKompas
  (dienstverleners); wat gebruikers zelf aan vrienden laten zien, telt bij Google Play niet als
  delen.
- **Beveiliging:** gegevens worden versleuteld verzonden: ja. Gebruikers kunnen verwijdering
  aanvragen: ja, in de app (Profiel > Instellingen > Account verwijderen) en via
  https://bierkompas.app/account-verwijderen.html.
- De toestemming `POST_NOTIFICATIONS` vraagt geen apart formulier in Play Console.

## Beperkingen

- **Web:** browsers staan geen eigen meldingsgeluid toe (standaardgeluid van het systeem).
  Op een computer komen meldingen alleen binnen als de browser draait. iPhone: alleen als de
  site op het beginscherm staat (iOS is uitgesteld).
- **Niet storen / stille modus** van de telefoon gaan altijd voor.
- Gebruikers kunnen per kanaal het geluid wijzigen of uitzetten in Android-instellingen.

## Overzicht van de bestanden

| Bestand | Wat |
|---|---|
| `supabase/pushmeldingen.sql` | tabellen, RLS, functies, trigger |
| `supabase/pushmeldingen_geheimen.sql` | geheim maken + Vault vullen (laatste stap) |
| `supabase/pushmeldingen_terugdraaien.sql` | alles weer weghalen |
| `supabase/functions/push-meldingen/index.ts` | Edge Function (FCM HTTP v1) |
| `APP/.../lib/shared/push/push_service.dart` | aanmelden, toestemming, aantikken |
| `APP/.../lib/shared/push/firebase_web_config*.dart` | leest `web/firebase-config.js` |
| `APP/.../lib/shared/sound_effects.dart` | app-geluid zwijgt als push het overneemt |
| `APP/.../lib/features/home/home_page.dart` | push starten, melding openen, proost stil tonen |
| `APP/.../lib/features/profile/settings_page.dart` | schakelaar Pushmeldingen |
| `APP/.../lib/features/auth/auth_storage.dart` | apparaat afmelden bij uitloggen |
| `APP/.../android/app/src/main/kotlin/.../MainActivity.kt` | de drie kanalen |
| `APP/.../android/app/src/main/res/raw/` | meldingsgeluiden + `keep.xml` |
| `APP/.../android/app/src/main/res/drawable/ic_notification.xml` | meldingsicoon |
| `APP/.../android/app/src/main/AndroidManifest.xml` | toestemming, standaardkanaal/icoon |
| `APP/.../android/settings.gradle.kts`, `app/build.gradle.kts` | google-services (alleen met json) |
| `APP/.../web/firebase-config.js`, `web/firebase-messaging-sw.js`, `web/index.html` | webpush |
