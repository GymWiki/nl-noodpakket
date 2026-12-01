# NL-Noodpakket

Rustige, offline-first app waarmee Nederlandse huishoudens stap voor stap een persoonlijk noodpakket samenstellen en onderhouden. Gebaseerd op de campagne [denkvooruit.nl](https://www.denkvooruit.nl/). **De app is niet van de overheid** en dat staat zichtbaar in de app (Info, Onboarding, Instellingen).

- Android `applicationId` / iOS bundle ID: `com.mycompany.mijnnoodpakket`
- Versie: `2.0.2+22` (2.0.1 is al goedgekeurd door Apple; bouwnummer 22), zie `pubspec.yaml`. iOS krijgt als bouwnummer `21.<run-nummer>`, Android `versionName 2.0.0` en `versionCode 20` rechtstreeks uit pubspec.
- Geen backend, account, analytics of tracking. Alle data blijft op het toestel.

## Stack en keuzes

| Onderdeel | Keuze |
|---|---|
| UI | Flutter, Material 3, alleen nl-NL |
| State | Riverpod |
| Navigatie | go_router (bottom navigation via `StatefulShellRoute`) |
| Opslag | **Drift (SQLite)**, zie onder |
| Notificaties | flutter_local_notifications + timezone (Europe/Amsterdam) |
| Back-up | JSON via share_plus (export) en file_picker (import) |

**Waarom Drift en niet Isar?** Isar wordt niet meer actief onderhouden. Drift is actief onderhouden, heeft getypeerde queries, reactieve streams (`watch()`) en een uitgewerkt migratiemodel (`schemaVersion` + `onUpgrade`), en SQLite is voor dit kleine, relationele datamodel ruim voldoende. Migraties staan vanaf dag 1 klaar in `lib/data/db/database.dart` (nu `schemaVersion = 1`).

### Versiebeperkingen (bewust gepind)

- `drift`/`drift_dev` `2.30.x` + `sqlite3_flutter_libs 0.5.x`: nieuwere drift-versies botsen met de `meta`-versie van de Flutter SDK en gebruiken sqlite3 v3 (andere native-setup).
- `image 4.8.0` (`dependency_overrides`): `image 4.11` past niet bij `archive 4.0.9` (dat vastzit via `flutter_launcher_icons`) en breekt `flutter test` zodra `pdf`/`printing` erbij komen.
- `build_runner 2.10.4`: nieuwere versies falen met "dart compile does not support build hooks" zodra de dependency-boom pakketten met build hooks bevat.

## Mappenstructuur

```
lib/
  main.dart, app.dart        opstart, router, thema, herplannen van herinneringen
  core/                      l10n/strings.dart, thema, providers, notificatieservice, formatters
  domain/                    modellen, hoeveelheidsberekening, houdbaarheidslogica (puur Dart)
  data/                      db (Drift), seed (standaardlijst), repositories
  features/
    checklist/ items/ expiry/ settings/ info/ onboarding/
test/                        unit-, repository- en widget-tests
```

Domeinmodellen (`lib/domain`) zijn los van de database-modellen (`lib/data/db`); de repositories assembleren `Item`s uit seed-data + opgeslagen staat + huishouden.

### Datamodel

- `ItemRows`: één rij per aangepast standaarditem (afgevinkt, verborgen, hoeveelheden, datums, notities) en per eigen item (`isCustom`, naam, categorie, eenheid, uitleg). Standaarditems zonder rij hebben de standaardstaat, dus verborgen/gewijzigd is altijd herstelbaar en de seed wordt nooit "gewist".
- `SettingRows`: sleutel/waarde (huishouden, herinneringen, thema, onboarding).
- Seed: `lib/data/seed/seed_items.dart`. Per item: categorie, uitleg, houdbaarheidsadvies, eenheid en per-persoon-factoren.

### Hoeveelheden

`aanbevolen = base + Σ(factor × aantal)` per persoonstype, naar boven afgerond, minimaal 1 (`lib/domain/quantity.dart`). Items voor baby's, kinderen, huisdieren en medicatie verschijnen alleen als het huishouden die heeft. De gebruiker kan de doelhoeveelheid per item overschrijven.

Richtlijnen uit de seed, gecontroleerd tegen denkvooruit.nl (gelezen 2026-11-10): 72 uur overbruggen, 3 liter water p.p.p.d., contant geld €70 per volwassene en €30 per kind, controle elk half jaar, buiten koken, waterdichte tas, huisdieren 50 ml water per kg per dag. Jodiumtabletten stonden op de gelezen pagina's niet vermeld; het item blijft er als puur informatief item in (neem ze alleen op instructie van de overheid). Controleer de PDF's op denkvooruit.nl nog eens voor je publiceert.

### Herinneringen

- Per item: houdbaarheidsdatum of controle-interval (laatste controle + maanden).
- Standaard 30 dagen vooraf (instelbaar), 09:00 lokale tijd; optioneel een halfjaarlijkse "check je noodpakket"-melding.
- Bij elke app-start en elke relevante wijziging worden alle meldingen opnieuw gepland (`NoodpakketApp._reschedule`); daarnaast herplant de boot-receiver na een herstart.
- Inexact gepland: **geen** exact-alarm-permissie nodig.
- Toestemming wordt pas gevraagd bij het eerste item met datum/interval of bij het aanzetten van de halfjaarlijkse herinnering, niet bij de eerste start.

## Bouwen en testen

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # alleen na wijzigingen in database.dart
flutter analyze
flutter test
flutter run
```

## Release

1. **Versie**: verhoog `version: X.Y.Z+N` in `pubspec.yaml`; het buildnummer `N` moet hoger zijn dan wat live staat (nu 13 > 12).
2. **Android-signing**: maak `android/key.properties` (staat in `.gitignore`):

   ```
   storeFile=../upload-keystore.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```

   Gebruik de upload-sleutel die bij de bestaande Play-listing hoort. Zonder dit bestand wordt met de debug-sleutel getekend (alleen voor lokaal testen, Play weigert dat).
   **AAB via GitHub**: Actions > "Android AAB" > Run workflow (of push een tag `v2.0.1`). Het gesigneerde bestand staat daarna onder "Artifacts" (`nl-noodpakket-aab`, 30 dagen, alleen te downloaden met een GitHub-account met toegang tot de repo). Voeg eenmalig vier secrets toe (Settings > Secrets and variables > Actions): `ANDROID_KEYSTORE_BASE64` (de upload-keystore als base64, bijvoorbeeld `base64 -w0 upload-keystore.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` en `ANDROID_KEY_PASSWORD`. Zonder secrets stopt de workflow met een duidelijke fout. Zet de keystore nooit in de repo.
   **IPA via GitHub (iOS)**: Actions > "iOS IPA" > Run workflow (of push een tag `v2.0.1`). Het gesigneerde bestand staat daarna onder "Artifacts" (`nl-noodpakket-ipa`, 30 dagen). Optioneel veld "Buildnummer": leeg wordt het `<pubspec-bouwnummer>.<run-nummer>` (bijvoorbeeld `21.7`), dus elke run is hoger dan de vorige; vul zelf iets in als App Store Connect al een hoger nummer voor deze versie heeft. De workflow draait op een Mac-image van GitHub (`macos-26`, Xcode 26 zoals Apple sinds 28 april 2026 eist), dus een eigen Mac is niet nodig om te bouwen.

   **Versie voor release**: `store/last_released_version.txt` bevat de laatst vrijgegeven versie (nu `2.0.1`). Werk dit bestand bij na elke release. De iOS- en Android-workflow starten met `tool/check_version.py` en falen met een duidelijke melding als de versie in `pubspec.yaml` niet hoger is (dat voorkomt App Store Connect-fouten 90062 en 90186). Tests: `python3 tool/test_version_check.py`.
   Minimale iOS-versie van de app: **15.0** (Apple eist dit voor uploads vanaf april 2027; het hoogste plugin-minimum is nu 14.0, `file_picker_darwin`). Dit sluit vrijwel geen toestellen uit: iOS 15 draait op dezelfde toestellen als iOS 14 (iPhone 6s en nieuwer, iPad Air 2 en nieuwer). `ios/Podfile`, `project.pbxproj` en `AppFrameworkInfo.plist` moeten gelijk blijven; `tool/ios_preflight.dart` controleert dat, plus de gebruiksteksten, het privacymanifest en een app-icoon zonder alfakanaal. Daarna valideert `tool/ios_profile_check.py` het profile en het certificaat (bundle-id, team, verloop, App Store-profile, certificaat in het profile) en controleert `tool/ios_ipa_verify.py` de gebouwde IPA. De scripts hebben tests: `python3 tool/test_ios_scripts.py`.

   Eenmalig voor de IPA, drie secrets (Settings > Secrets and variables > Actions):
   - `IOS_CERTIFICATE_P12_BASE64`: je **Apple Distribution**-certificaat als .p12, base64 (`base64 -w0 certificaat.p12`).
   - `IOS_CERTIFICATE_PASSWORD`: het wachtwoord van die .p12.
   - `IOS_PROVISIONING_PROFILE_BASE64`: een **App Store**-provisioning profile voor `com.mycompany.mijnnoodpakket`, base64. De workflow controleert dat het profile bij deze app hoort en leest team en naam er zelf uit.

   Zo kom je eraan (Apple Developer Program, betaald lidmaatschap, vereist):
   1. Maak in [App Store Connect](https://appstoreconnect.apple.com) de app aan met bundle-id `com.mycompany.mijnnoodpakket` (staat je app er al, sla dit over).
   2. Certificaat: maak lokaal een sleutel en aanvraag met `openssl genrsa -out dist.key 2048` en `openssl req -new -key dist.key -out dist.csr -subj "/CN=Naam/C=NL"`. Upload `dist.csr` bij developer.apple.com > Certificates > Apple Distribution en download het `.cer`. Zet het om: `openssl x509 -inform DER -in distribution.cer -out distribution.pem` en `openssl pkcs12 -export -inkey dist.key -in distribution.pem -out certificaat.p12`. Bewaar `dist.key` en de .p12 veilig, buiten de repo.
   3. Profile: developer.apple.com > Profiles > nieuw "App Store Connect" voor dit bundle-id, kies je certificaat, download het `.mobileprovision`.
   4. Uploaden: met Transporter (alleen Mac) of laat de workflow het doen: start hem met "Na het bouwen ook uploaden naar App Store Connect" aan. Daarvoor maak je een API-sleutel (App Store Connect > Gebruikers en toegang > Integraties > App Store Connect API; maak een **Team-sleutel**, met de rol **App Manager** of Admin: Apple noemt de minimale rol voor uploaden niet expliciet, controleer het bij een foutmelding). De .p8 kun je maar één keer downloaden; bewaar hem veilig. Zet daarna drie secrets, uit die pagina: `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID` en `APP_STORE_CONNECT_API_KEY_BASE64` (de .p8 als base64). De build verschijnt dan in TestFlight; indienen voor review doe je in App Store Connect.

   Zonder de drie secrets stopt de workflow met een duidelijke fout. Sleutels staan nooit in de repo; de tijdelijke keychain en het profile worden na de build verwijderd. Niet getest op GitHub: de eerste run kan een aanpassing vragen (bijvoorbeeld het image of de Xcode-versie).
3. `flutter build appbundle --release` (Android), `flutter build ipa --release` (iOS, op een Mac met de juiste provisioning voor `com.mycompany.mijnnoodpakket`).
4. **Store-listing**: de bestaande screenshots (map `NL_Noodpakket 1.0/Store`) tonen de oude app en moeten worden vervangen. Werk ook beschrijving, privacy-/datasafety-formulier (geen data verzameld, geen tracking) en de "niet van de overheid"-vermelding bij.

**TODO vóór april 2027: bouwen met Xcode 27 of nieuwer.** Apple eist dat uploads vanaf dan met Xcode 27 (iOS 27 SDK) of nieuwer zijn gebouwd; `altool validate` waarschuwt hier nu al voor (SDK 26.5). Controleer vooraf of GitHub een `macos`-image met Xcode 27 heeft (github.com/actions/runner-images), pas dan `runs-on` en de stap "Xcode kiezen" aan in `.github/workflows/ios-ipa.yml` en `store-screenshots-ios.yml` (daar staat `Xcode_26*`), en test een build. Nu staat het bewust nog op Xcode 26.

## Store-screenshots maken

Reproduceerbare screenshots voor Google Play en de App Store, uit dezelfde integratietests met verzonnen demodata ("Familie De Vries", voorbeeldnummers, documenten met "(voorbeeld)" in de titel). Vaste staat: nl-NL, licht thema, tekstschaal 1.0, vaste tijd (17 november 2026, 12:00), Pro uit (screenshot 8 toont de Pro-aanduiding, zoals App Review 2.3.2 vraagt), geen meldingen, geen toetsenbord. Er zit geen testcode of demodata in `lib/`; `integration_test` en `flutter_driver` staan alleen onder `dev_dependencies`. `test/store_screenshots_guard_test.dart` bewaakt dat, en `tool/screenshots/check_release.dart` controleert een gebouwde APK of AAB.

De acht schermen (bestandsnamen `01` t/m `08`): Start met Paraatheid, Pakket, Wat nu? met stappenplan Stroomstoring, Mijn noodplan, Delen via QR (niet-werkende voorbeeld-QR: de sessie bindt aan loopback, dus geen ander toestel kan verbinden), Documentenkluis (alleen titels), Rampenzender en Noodhacks (Pro).

**Android (op je Windows-machine)**
1. Vanuit de projectmap: `powershell -ExecutionPolicy Bypass -File tool/screenshots/android.ps1`. Het script maakt de AVD `NL_Store_1080x1920` (Pixel 2, 1080x1920) als die er niet is, start de emulator, zet de demo-modus aan (klok 12:00, batterij 100, wifi vol, geen meldingen) en animaties uit, draait `flutter drive`, en zet alles daarna altijd terug. De eerste start van een nieuwe AVD kan tientallen minuten duren.
2. Staat `adb` niet in je PATH? Zet `$env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk"` (het script zoekt ook zelf daar). Staat er al een emulator van 1080x1920 aan, dan gebruikt het die (`-NoStartEmulator`).
3. De ruwe PNG's staan daarna in `store/raw/android/` (1080x1920, zonder systeembalken: de tests tekenen alleen de app).
4. Marketinglaag (bijschriften, afgeronde hoeken, geen apparaatframe), uitvoer 24-bit PNG zonder alfa:
   ```
   $env:COMPOSE_RAW='store/raw/android'; $env:COMPOSE_OUT='store/out/play/phone'; $env:COMPOSE_SIZE='1080x1920'; $env:COMPOSE_STYLE='play'
   flutter test tool/screenshots/compose/compose_test.dart
   $env:COMPOSE_MODE='feature'; $env:COMPOSE_OUT='store/out/play/feature-graphic'; flutter test tool/screenshots/compose/compose_test.dart
   $env:COMPOSE_MODE='icon'; $env:COMPOSE_OUT='store/out/play/icon'; flutter test tool/screenshots/compose/compose_test.dart
   ```
5. Valideren: `dart run tool/screenshots/validate.dart` (afmetingen, kleurmodus, alfa, aantal, alle acht aanwezig; faalt bij een afwijking).

**iOS (GitHub Actions, geen Mac nodig)**
1. Actions, "Store-screenshots iOS", Run workflow (laat "iPad" aan: de app ondersteunt iPad, dus App Store Connect vraagt de 13-inch-set).
2. De workflow kiest een iPhone Pro Max-simulator (opname 1320x2868) en een iPad Pro 13-inch-simulator (echte iPad-opnames, geen iPhone-beelden in een iPad-frame), zet de statusbalk op 9:41 met volle batterij, draait dezelfde tests, controleert de afmetingen van de ruwe opnames, maakt per set uit de **ruwe opname** (nooit uit een al samengestelde afbeelding) een bewerkt beeld op het canvas van de exacte doelmaat (de opname wordt zonder vervorming geschaald, het bijschrift wordt op de doelmaat getekend), draait de tests en valideert.
3. Download de artifacts `store-ios-ruw` (ruwe PNG's in `store/raw/ios` en `store/raw/ipad`) en `store-ios-appstore` (`iphone-6.3`, `iphone-6.1` en `ipad-13`, 14 dagen bewaard).

**Waar upload je ze**
- Google Play Console: je app, Grow, Store presence, Main store listing, Graphics: telefoon-screenshots (`store/out/play/phone`, 2 tot 8), feature graphic (`store/out/play/feature-graphic/feature-graphic.png`, 1024x500) en app-icoon (`store/out/play/icon/icon-512.png`).
- App Store Connect: je app, de versiepagina, bij "Schermafbeeldingen": voor het slot "iPhone with Dynamic Island (medium display)" upload je `store/out/appstore/iphone-6.3` (1206x2622); wordt dat geweigerd, gebruik dan `iphone-6.1` (1179x2556). Voor iPad 13" upload je `store/out/appstore/ipad-13` (2064x2752).

**Aanpassen**
- Screenshotmaten per winkel: `tool/screenshots/store_sizes.json` (één bestand voor compose en validatie). Vraagt App Store Connect later een ander slot, bijvoorbeeld 1320x2868? Zet bij `iphone-6.9` `"enabled": true` (of kopieer een blok en pas `out`, `size` en `accept` aan) en draai de workflow opnieuw. Lokaal opnieuw samenstellen uit ruwe opnames: `COMPOSE_SET=alle flutter test tool/screenshots/compose/compose_test.dart` of `COMPOSE_SET=iphone-6.3`.
- Bijschriften en kleuren: `tool/screenshots/captions.json` (verwijder of maak een bijschrift leeg om die screenshot over te slaan, bijvoorbeeld voor een onderdeel dat niet in een build zit).
- Demodata en de toestand van de app: `integration_test/store/demo_data.dart` en `integration_test/store/fixture.dart` (Pro aan met `storeOverrides(pro: true)`).
- Schermen en navigatie: `integration_test/store_screenshots_test.dart`.

**Regels waaraan getoetst is** (gelezen op 17 november 2026)
- Google Play: telefoon-screenshots JPEG of 24-bit PNG zonder alfa, 2 tot 8, kortste zijde minstens 320 px en langste hooguit 3840 px (niet meer dan 2x de korte zijde); tekst-overlay maximaal 20% van het beeld; geen prijs- of actiewoorden zoals "Best", "#1", "Download now"; geen badge van een winkel; apparaatframes afgeraden. Feature graphic 1024x500 zonder alfa. App-icoon 512x512, 32-bit PNG met alfa, maximaal 1024 KB.
- Apple (pagina "Screenshot specifications", opgehaald op 20 november 2026): 1 tot 10 screenshots per formaat, JPEG of PNG zonder alfakanaal of transparantie; "iPhone with Dynamic Island (medium display)" 1179x2556 of 1206x2622 (portret; liggend 2556x1179 of 2622x1206); "(large display)" 1260x2736, 1290x2796 of 1320x2868; iPad 13-inch 2064x2752 of 2048x2732. De pagina noemt geen kleurruimte, dpi of bestandsgrootte; wij leveren 8-bit RGB, sRGB en 72 dpi en precies 8 bestanden (eigen, strengere eis). De 2:1-verhoudingsregel geldt alleen voor Google Play, niet voor de App Store (1320x2868 is ruim 2,17:1 en toegestaan). `tool/screenshots/validate.dart` past de regels per winkel toe; de bronnen staan bovenaan dat bestand. App Review 2.3.3 (de app in gebruik tonen), 2.3.2 (betaalde functies melden: bijschrift 8 en de zichtbare Pro-aanduiding), 2.3.10 (geen verwijzing naar andere platformen).

**Inhoud controleren** (20 november 2026)
- Rampenzender: de titel stond twee keer op het scherm (app-balk en kop); dat was een fout en is in de app opgelost (`test/rampenzender_test.dart`).
- De getoonde Rampenzender-waarden (Den Haag: 89.3 MHz, DAB+ kanaal 5B) komen uit `assets/radio/rampenzenders.json`; de dataset markeert ze als "meerdere bronnen" (gecontroleerd op 12 november 2026) en `test/store_screenshots_guard_test.dart` legt de waarden vast. Een controle tegen de live pagina van Omroep West is op 20 november niet gelukt (host niet bereikbaar vanuit de ontwikkelomgeving): **controleer 89.3 MHz en kanaal 5B zelf op omroepwest.nl/ontvangst voordat je uploadt, of laat het bijschrift van screenshot 07 en de waarde vervallen.**
- iOS-set: de opnames komen van een iOS-simulator en tonen alleen de app (geen Android-systeembalk of -navigatiebalk). Documenten hebben "(voorbeeld)" in de titel; `test/store_screenshots_guard_test.dart` bewaakt dat.

## Reviewscreenshot voor de aankoop

De screenshot onder de in-app aankoop `pro_unlock` in App Store Connect (bij **App Review Information**). Hij is **alleen voor de review**: hij verschijnt niet in de winkel en niet bij gebruikers.

**Waar vind je de bestanden.** Start in GitHub Actions de workflow "Store-screenshots iOS" (`include_iap_review` staat standaard aan). Download daarna het artifact **`store-ios-iap-review`**:
- `store/out/iap-review/pro_unlock_640x920.png`, `pro_unlock_1242x2208.png`, `pro_unlock_1290x2796.png` en `pro_unlock_1320x2868.png`;
- `store/raw/iap-review/pro_unlock_review.png`: de ruwe opname waar ze uit gemaakt zijn.
De map `store/` staat niet in git (zie `.gitignore`); de bestanden bestaan dus alleen als artifact of lokaal na een run.

**Welke maat eerst.** Probeer de maten in deze volgorde en ga naar de volgende als App Store Connect de vorige weigert: **640x920, 1242x2208, 1290x2796, 1320x2868**. Zie hieronder wat Apple zelf zegt: de twee grootste maten zijn de enige die in Apples documentatie voorkomen.

**Wat het is.** Een echte opname van de paywall (variant Noodhacks) op de iOS-simulator, niet uit een widget- of golden-test: `integration_test/iap_review_test.dart` loopt de route van een reviewer (tab "Wat nu?", "Extra hulp", "Noodhacks", een hack met de Pro-aanduiding) met demodata (de store-mock levert de prijs, geen persoonsgegevens). Er is niets aan de UI aangepast, en er staat geen tekst of apparaatframe op. Voordat de opname wordt gemaakt, controleert de test dat Material Icons en Roboto echt gerenderd worden (`test/font_check.dart`); anders mislukt hij, zodat er geen lege vierkantjes in een screenshot komen.

**Hoe de vier bestanden ontstaan.** `dart run tool/screenshots/iap_review.dart` schaalt de opname zonder te rekken (verhouding blijft), zet hem gecentreerd op een canvas in de effen achtergrondkleur van de app (`#F4F7FA`, geen transparantie) en schrijft PNG's in 8-bit RGB zonder alfakanaal op 72 dpi. De hoofdtekst (16 pt, 48 px op de opname) blijft ook op 640x920 ruim boven de 14 px (ca. 15 px); zakt hij eronder, dan stopt het script en gebruik je alleen de sheet. `python3 tool/iap_review_validate.py` controleert de afmetingen, RGB zonder alfa, 72 dpi (pHYs) en een bestandsgrootte onder 5 MB, en faalt bij elke afwijking (tests: `python3 tool/test_iap_review.py`, `test/iap_review_compose_test.dart`).

**Lokaal maken** (macOS, iPhone Pro Max-simulator, 1320x2868):

```bash
STORE_RAW_DIR=store/raw/iap-review flutter drive --driver=test_driver/integration_test.dart --target=integration_test/iap_review_test.dart -d <simulator-id>
dart run tool/screenshots/iap_review.dart
python3 tool/iap_review_validate.py store/out/iap-review
```

**Review Notes** voor Apple (Engels): `store/iap-review-notes.txt`, ook in `App Review Information` plakken. Het pad naar de paywall is gecontroleerd in de huidige app; controleer na een wijziging van de navigatie of de aantallen in `store/iap-review-notes.txt` (aantal hacks en wat gratis blijft) nog kloppen.

**Wat Apple zegt** (App Store Connect Help, "In-app purchase information", developer.apple.com/help/app-store-connect/reference/in-app-purchase-information/, opgehaald op 2026-11-19; het deel over de reviewscreenshot kwam als samenvatting binnen, niet woordelijk):
- De screenshot "clearly shows the item or service being offered", is "used for review only and isn't displayed on the App Store", en moet "meet any of the screenshot specifications your app supports". Eenmaal geüpload kun je hem vervangen maar niet verwijderen.
- **Afwijking:** de pagina noemt voor deze screenshot **geen pixelafmetingen, geen bestandsformaat, geen kleurruimte, geen resolutie en geen maximale grootte**. Dat betekent: (a) 1290x2796 en 1320x2868 zijn de maten die volgens de documentatie het meest waarschijnlijk werken, want dat zijn de iPhone 6.9"-specificaties van de app (zie "Screenshot specifications"); (b) **640x920 en 1242x2208 komen niet in de documentatie voor die ik kon lezen**. Ze zijn toegevoegd omdat jij ze vroeg en omdat oudere schermformaten soms nog geaccepteerd worden; ze kunnen geweigerd worden; (c) "geen alfa", "RGB" en "72 dpi" zijn jouw eisen en de eis uit de app-screenshotspecificatie ("Images can't include alpha channels or transparencies"); de vermelding "72 dpi, RGB, flattened" die ik op Apples pagina vond hoort volgens de samenvatting bij de *promotional image* (1024x1024), niet bij de reviewscreenshot; (d) "onder 5 MB" is jouw grens; Apple noemt voor deze screenshot geen limiet.
- Twee pagina's over het indienen van een aankoop (`.../manage-in-app-purchases/overview-for-configuring-in-app-purchases/` en `.../submit-an-in-app-purchase/`) gaven "Page Not Found"; daar staan misschien meer details. Lees de actuele eisen ook in App Store Connect zelf (het uploadveld toont de toegestane maten).

## Beoordelingsverzoek (subtiel) en handmatige route

De app vraagt hooguit zelden, op een rustig moment, om een beoordeling. Dat is **altijd de systeemprompt van de winkel** (iOS: StoreKit `requestReview`; Android: Google Play In-App Review API, via het pakket `in_app_review` 2.0.12). Er is geen eigen dialoog, geen vraag vooraf ("Vind je de app leuk?"), geen filter op tevredenheid, geen beloning en geen knop die de systeem-API aanroept. Geen analytics.

**Drempels** (alle tegelijk; aan te passen op één plek, `lib/features/review/review_config.dart`): de app is minstens **5 dagen** geleden voor het eerst gestart; minstens **4 sessies** (koude starts); een succesmoment is **net** voorgekomen (binnen 30 minuten, alleen in het geheugen); minstens **120 dagen** sinds het vorige verzoek; **minder dan 2** verzoeken in de laatste **365 dagen**; voor de huidige **appversie** (zonder buildnummer) is nog niet gevraagd; de systeem-API is beschikbaar (`isAvailable`, op Android dus Play Store en Play-services); en de gebruiker zit niet in een uitgesloten context. Het beleid zelf is pure Dart: `review_policy.dart`.

**Succesmomenten** (alleen deze drie): de Paraatheid haalt voor het eerst **3 dagen of meer**; het **noodplan is volledig ingevuld**; het **noodplan is gedeeld** (pdf, tekst, bestand of QR; afdrukken telt niet). Een moment is een echte **overgang** na het laden van de app: wie het doel al had bij het openen, krijgt daar geen verzoek voor. Een moment telt maar **één keer als aanleiding**: zodra het een verzoek heeft veroorzaakt, kan het dat nooit meer. Een moment dat voorkomt terwijl het beleid nog blokkeert (bijvoorbeeld op dag 2) wordt standaard **niet** verbruikt; anders zou iemand die snel succes had nooit een verzoek krijgen. Wil je het strenger, zet dan `spendMomentWhenBlocked: true` in de config.

**Timing**: na een succesmoment wacht de app tot de gebruiker op een **rustig scherm** is, namelijk het dashboard (`/start`), zonder dialoog, blad of menu erbovenop, met de app op de **voorgrond**, en dan nog **4 seconden**. Verlaat de gebruiker dat scherm of gaat de app naar de achtergrond, dan stopt de teller. Dat doet `review_host.dart`; het beslist alleen *wanneer*, de controller beslist *of*. Het verzoek wordt eerst lokaal geregistreerd en dan gevraagd, **ook als het systeem niets toont** (het systeem beslist en meldt niet terug). Er komt nooit een foutmelding.

**Nooit in**: de noodmodus (bestaat nog niet als scherm, maar is al uitgesloten), een noodgeval-stappenplan of de stap-voor-stap modus, de wiki, de Eerste-uur kaart, de kluis (toevoegen, bekijken, delen), de paywall of het bevestigingsscherm van een aankoop (dat zijn bottom sheets, dus onderbrekend), en elk ander scherm dan het dashboard. Tests: `test/review_policy_test.dart` (route naar context en alle voorwaarden), `test/review_host_test.dart` (tijd, voorgrond, uitgesloten routes, overgangen), `test/review_controller_test.dart` en `test/review_guard_test.dart` (statisch: de systeem-API alleen via de controller en de host, geen eigen dialoog, geen vraag vooraf, niets in de uitgesloten mappen). De Pro-regels, de paywall en `test/pro_protection_test.dart` zijn niet aangeraakt.

**Wat wordt lokaal bewaard** (instellingentabel, sleutel `review_history`, Drift): de datum van de eerste start, het aantal sessies, de tijdstippen van eerdere verzoeken, de appversies waarvoor is gevraagd, en welke succesmomenten al een verzoek veroorzaakten. Verder niets. Het staat **niet** in de JSON-back-up en een import wist het niet (`deviceLocalSettingKeys` in `item_repository.dart`).

**Handmatige route**: Meer > Informatie > **Beoordeel NL-Noodpakket** ("Je beoordeling helpt andere mensen de app te vinden."), een gewone link, geen systeemprompt. iOS opent `https://apps.apple.com/nl/app/nl-noodpakket/id6757681584?action=write-review`; Android opent de Play Store-pagina `https://play.google.com/store/apps/details?id=com.mycompany.mijnnoodpakket`. De URL's staan in `lib/core/config/store_urls.dart` (naast `site_urls.dart`, omdat `tool/check_site_urls.py` dat bestand leest en alleen website-URL's verwacht). Zonder internet (een DNS-controle van de winkelnaam, er wordt niets verstuurd) volgt een rustige melding.

**Open TODO's**
- Play: de Play-pagina bestaat nog niet (de app staat nog niet in Google Play). Controleer de URL zodra de app live is.
- iOS: controleer op een echt toestel dat de URL met `action=write-review` de App Store opent op "Schrijf een beoordeling". Vanuit de bouwomgeving was `apps.apple.com` niet te bereiken, dus dit is niet getest.
- Privacybeleid (`docs/privacy.html` en de website): de lokale teller staat nog niet letterlijk in de lijst van lokale gegevens. Voorstel voor het kopje "Instellingen": "...en een kleine teller voor het beoordelingsverzoek (de datum van de eerste start, hoe vaak je de app opende en wanneer de winkel is gevraagd om je om een beoordeling te vragen)". Dat is aan jou (juridische tekst).

**Hoe controleer je het gedrag?** Er zijn bewust geen zichtbare testknoppen, ook niet in debug-builds.
- *Unit- en widget-tests*: `flutter test test/review_policy_test.dart test/review_controller_test.dart test/review_host_test.dart test/review_row_test.dart test/review_guard_test.dart`. Dat dekt alle voorwaarden, de drie succesmomenten, de beperking tot één aanleiding en alle uitgesloten contexten.
- *TestFlight*: de systeemprompt verschijnt daar **nooit** (`requestReview()` doet niets in TestFlight; bron: README van `in_app_review` op pub.dev). Je ziet er dus niets, ook niet als alles klopt.
- *Ontwikkeling*: in een debug-build op de iOS-simulator of een toestel verschijnt de prompt volgens Apple's documentatie telkens opnieuw (die pagina's waren vanuit de bouwomgeving niet te lezen, dus dit is niet geverifieerd); de verzendknop is dan uitgeschakeld. Om het in ontwikkeling te zien, verlaag je tijdelijk `minDaysSinceFirstLaunch` en `minSessions` in `review_config.dart` en voer je een succesmoment uit; zet ze daarna terug.
- *Android*: de prompt is alleen te testen na uploaden naar Google Play. Op de **interne testtrack** geldt het quotum niet (bron: developer.android.com, "Test Google Play In-App Review"); met internal app sharing kun je geen beoordeling versturen.
- *De eerste echte release*: er is geen telemetrie. Kijk na een paar weken in App Store Connect (Ratings and Reviews) en Play Console (Ratings and reviews) of het aantal beoordelingen stijgt, en of de systeemprompt in gebruik niet te vaak of onhandig verschijnt. Het systeem beslist (Apple: hooguit drie keer per 365 dagen; Google: een tijdgebonden quotum dat zij zonder bericht kunnen wijzigen), dus een verzoek betekent niet dat iedereen de prompt ziet.

## Icoon en splash

`assets/icon` en `assets/splash` bevatten placeholders. Vervang ze (zie `assets/README.md`) en draai `dart run flutter_launcher_icons` en `dart run flutter_native_splash:create`.

## Meer talen

Alle UI-tekst staat in `lib/core/l10n/strings.dart` (klasse `S`); widgets bevatten geen eigen tekst. De seed-teksten staan in `seed_items.dart`. Voor een tweede taal: migreer `S` naar ARB/gen-l10n en verplaats de seed-teksten naar sleutels.

## Toegankelijkheid

Grote tikdoelen (+ stappers van 56 dp), `Semantics`-labels voor checklist, voortgang, huishoudensteppers en datums, respect voor systeemtekstgrootte (geen vaste hoogtes), contrastrijk thema; alarmkleur alleen voor verlopen items. Test voor release met TalkBack/VoiceOver en tekstgrootte 200%.

## Noodgevallen-wiki

Offline tabblad "Noodgevallen" met per noodsituatie een rustig stappenplan.

- **Inhoud**: `assets/wiki/noodgevallen.json` (schemaversie 1). Per noodgeval: `id`, `categorie`, `titel`, `icoon`, `trefwoorden`, `intro`, `stappenNu`, `stappenDaarna`, `bel112Als`, `voorbereidenItemIds` (ids uit de seed-checklist), `contacten`, `bronnen` en `lastReviewed`. Daarnaast `eersteUur` (de Eerste-uur kaart) en `categories`. De UI-teksten staan in `lib/core/l10n/strings.dart`; de wiki-inhoud staat alleen in de JSON.
- **Validatie**: `test/wiki_data_test.dart` controleert unieke id's, minstens 1 stap, verplichte velden, https-bronnen, nummers en dat elk `voorbereidenItemId` in de seed bestaat. Draai de test na elke wijziging aan de JSON.
- **Opslag**: alleen favorieten en stapvoortgang (sleutel/waarde in `SettingRows`, komt dus mee in de JSON-back-up). Geen netwerk, geen eigen tabel.
- **Schermen**: overzicht (zoeken, Bel 112, Eerste-uur kaart, favorieten, categorieën), detail, stap-voor-stap (scherm blijft aan via `wakelock_plus`, schakelbaar naar lijst) en een "Handig bij"-regel in het itemdetail van de checklist.
- **Bel 112** opent alleen de telefoon-app (`tel:`), er wordt nooit automatisch gebeld.
- **Meterkastkaart** (PDF, afdrukken/opslaan/delen via het systeem-printmenu): Eerste-uur kaart + 5 stappenplannen (`meterkastPlanIds` in `wiki_pdf.dart`). Gebruikt Roboto uit `assets/fonts` (Apache 2.0).

### Inhoudelijke werkwijze

Elk stappenplan is gecontroleerd tegen officiële bronnen (denkvooruit.nl, KNMI, RIVM, rijksoverheid.nl, NVWA, brandweer.nl, Liander/Enexis, nl-alert.nl) op 2026-11-10. **Stappen zonder officiële bron zijn weggelaten**, ook als ze algemeen bekend zijn. Er staan alleen nummers in die letterlijk op een officiële pagina staan (0800-9009, 0900-0904, 0900-8844, 0800-7000, 0800-1508).

Bewust niet opgenomen omdat er geen officieel advies kon worden gevonden of de bron niet leesbaar was: reanimatie (borstcompressies), ernstige bloeding, verslikking, evacuatie als apart stappenplan, gifwolk als apart plan (staat nu onder "Sirene of NL-Alert"), zonnestorm en afgebroken stroomkabels. Vul die aan zodra je de officiële tekst (Rode Kruis, Reanimatieraad, Hartstichting) zelf hebt gecontroleerd.

## Mijn noodplan

Begeleide flow (7 onderdelen + samenvatting) waarmee een huishouden afspraken vastlegt, plus een deelbaar document. Alles lokaal; er verlaat niets het toestel tot de gebruiker zelf deelt.

- **Onderdelen**: Huishouden, Contacten, Verzamelplekken, Afspraken, Thuis (met optionele foto's), Zorg en bijzonderheden (optioneel), Buren en hulp. Overslaan en "Later afmaken" kunnen altijd; alles wordt automatisch opgeslagen (met korte vertraging en nog een keer bij het verlaten van een scherm).
- **Voortgang** (`plan_progress.dart`): per onderdeel leeg / gedeeltelijk / klaar / overgeslagen. Overgeslagen telt als afgehandeld. "Klaar" betekent: huishouden = alle leden hebben een naam; contacten = een contact buiten de regio én minstens één noodcontact; verzamelplekken = alle drie ingevuld; afspraken = de relevante afspraken (kinderen, huisdieren en hulpbehoevenden alleen als ze in het plan voorkomen); thuis = de kernlocaties (noodpakket, meterkast, water, gas, stroom, vluchtroutes); buren = 2 van 3 velden.
- **Ingangen**: kaart bovenaan het tabblad Noodgevallen, wegklikbare banner in de checklist (zolang er geen plan is), blok "Jouw afspraken" in de wiki-detailschermen (koppelingen in `plan_links.dart`) en de locatie van het noodpakket bovenaan de checklist.
- **Samen plannen**: 9 gesprekskaarten met de vragen letterlijk uit de noodplan- en praat-erover-pagina's van denkvooruit.nl; het antwoord wordt direct in het plan opgeslagen.
- **Document**: A4-pdf (Roboto uit `assets/fonts`), korte tekstsamenvatting, afdrukken en een app-bestand (`.json`, `app: nl-noodpakket-plan`, `schemaVersion: 1`). Per onderdeel in/uit te schakelen; zorg en foto's staan standaard uit; foto's gaan alleen mee in het app-bestand. Importeren toont eerst een voorbeeld en kiest samenvoegen (eigen invulling blijft) of vervangen; ongeldige en nieuwere bestanden worden geweigerd. Het plan zit ook in de algemene back-up (zonder foto's) en wordt gewist door "Alles resetten".
- **Versiebeheer**: "laatst gewijzigd", "laatst gedeeld" en "laatst gecontroleerd"; na een wijziging sinds het delen verschijnt "Opnieuw delen?". De Meterkastkaart in de wiki gebruikt het plan als dat er is.
- **Herinnering**: "Klopt je noodplan nog?" 6 maanden na de laatste bevestiging (knop "Alles klopt nog") of wijziging, 10:00. De meldingstoestemming wordt pas gevraagd als de herinnering wordt aangezet (overzicht of Instellingen).
- **Database**: schemaVersion 2 met zes nieuwe tabellen (`PlanMembers`, `PlanContacts`, `PlanPlaces`, `PlanAgreements`, `PlanLocations`, `PlanMeta`); migratie en migratietest staan in `database.dart` en `test/plan_domain_test.dart`.
- **Toestemmingen**: contacten (`READ_CONTACTS` op Android) worden pas gevraagd bij "Kies uit contacten"; handmatig invullen werkt altijd. Camera/galerij pas bij "Foto toevoegen". Vul voor de Play-listing de verklaring voor de contactenpermissie in (alleen-lezen, op verzoek van de gebruiker, nergens opgeslagen of verstuurd).
- **Bronnen**: `denkvooruit.nl/bereid-je-voor/noodplan` en `/praat-erover` (gelezen op 2026-11-10). Het uitgebreide noodplan en de noodkaart (PDF's) waren niet leesbaar.

## Documentenkluis

Plek voor kopieën van belangrijke documenten (paspoort, polissen, medische gegevens, ...), versleuteld op het toestel en ontgrendeld met biometrie of een kluis-PIN. 100% lokaal: geen cloud, account, analytics of crash-logging. In de app staat zichtbaar: *"Dit zijn eigen kopieën. De kluis is geen officieel identiteitsbewijs, geen DigiD en vervangt het origineel niet."*

### Cryptografie en sleutelbeheer (`lib/features/kluis/crypto`)

- **Envelope-encryptie**: één willekeurige datasleutel (DK, 256 bit) versleutelt elk bestand en de metadata met **AES-256-GCM** (pakket `cryptography`, uniek willekeurig 96-bit nonce per bestand, tag 128 bit). De bestands-id zit als AAD in de authenticatie, zodat bestanden niet kunnen worden omgewisseld. Er is geen eigen crypto geschreven.
- **DK wordt drie keer onafhankelijk gewrapt** (`vault.json`): (a) door een sleutel uit de kluis-PIN via **Argon2id** (19 MiB, 2 iteraties, 1 lane = OWASP-minimum, parameters staan in de header), (b) door de **herstelcode** (160 bit, HKDF-SHA256), (c) door een **hardware-sleutel met biometrie**: Android Keystore (`AndroidOptions.biometric`, `requireBiometricsPerOperation`, alleen sterke biometrie) en iOS Keychain (`biometryCurrentSet`), via `flutter_secure_storage`.
- **Biometrie gewijzigd** (sleutel ongeldig): de PIN wordt gevraagd en de DK wordt opnieuw aan een nieuwe hardwaresleutel gewrapt. Biometrie uit of niet beschikbaar: alleen PIN.
- **Metadata** (titels, types, personen, notities, verloopdatums) staat als één versleutelde blob (`meta`); miniaturen zijn aparte versleutelde bestanden. Bestandsnamen zijn UUID's zonder extensie. Schrijven gaat atomair (tmp + rename), bij ontgrendelen worden verweesde bestanden opgeruimd.
- **PIN**: minimaal 6 cijfers (maximaal 16), geen makkelijke patronen (111111, 123456, 121212, ...). **Wachttijd** na foute pogingen: 5 fouten = 30 s, daarna 1 min, 5 min, 15 min, 1 uur.
- **Sleutelmateriaal in het geheugen** wordt na gebruik met nullen overschreven (`zero`). Dart garandeert dat niet volledig (garbage collector), het is best effort.
- **Back-up** (`.noodkluis`, `vault_backup.dart`): wachtwoord (min. 10 tekens) -> Argon2id (32 MiB, 3 iteraties) -> AES-256-GCM per record, met header en volgnummer als AAD en een eindrecord met het aantal. Omwisselen, weglaten, afkappen, een verkeerd wachtwoord en een te nieuw bestand worden gedetecteerd; een mislukte import rolt alle geschreven bestanden terug. Importeren: eerst voorbeeld, dan samenvoegen of vervangen.

### Keuze van pakketten (gecontroleerd op 2026-11-10)

| Doel | Gekozen | Waarom / afgevallen |
|---|---|---|
| Crypto | `cryptography` 2.9 | Gevestigd, pure Dart, AES-GCM, Argon2id, HKDF. Argon2id draait in een isolate. |
| Sleutel + biometrie | `flutter_secure_storage` 11.2 (+ `local_auth` voor beschikbaarheid) | Actief onderhouden (sept. 2026), ondersteunt Keystore per-operatie biometrie en Keychain `biometryCurrentSet`. `biometric_storage` is afgevallen: v5 mist een Android-namespace (bouwt niet met AGP 8) en v6 vereist een nieuwere Flutter. |
| Scannen | `cunning_document_scanner` 3.1 | ML Kit (Android) en VisionKit (iOS) met randdetectie en bijsnijden. De plugin schrijft scans naar app-specifieke opslag; de app leest ze en overschrijft + verwijdert ze direct, en roept `cleanCache()` aan. |
| Afbeeldingen | `image` (4.8.0, gepind) + `image_picker`, `file_picker` | Verkleinen naar max. 2400 px, JPEG-kwaliteit 85 (leesbaarheid gaat voor grootte); miniatuur 320 px. |
| Pdf-weergave | `printing` (`Printing.raster`) | `pdfrx` (in-memory) is afgevallen: het downloaden van PDFium tijdens de build lukte niet. Op Android schrijft `printing` de pdf heel even naar een cachebestand en verwijdert het direct na het openen (zie "niet gedekt"). |
| Schermbeveiliging | eigen native code (`MainActivity.kt`, `AppDelegate.swift`) | `screen_protector` bouwt niet (JVM-target-conflict). |
| Watermerk | `dart:ui` (Canvas) | Diagonale, herhaalde tekst met Nederlandse tekens; resultaat wordt JPEG. |

`dependency_overrides` bevat alleen `image: 4.8.0` (zie hierboven).

### Veiligheidsmaatregelen op het toestel

- **Geen leesbaar bestand op schijf**: de viewer ontsleutelt in het geheugen. Delen schrijft onvermijdelijk een tijdelijk bestand in een app-privémap (`vault_tmp`), dat direct na het delen wordt overschreven en verwijderd (als Android niet meldt wat er met het bestand gebeurt: na 90 seconden). Bij elke start worden restanten opgeruimd, ook tijdelijke bestanden van een onderbroken actie.
- **Schermbeveiliging**: Android `FLAG_SECURE` op alle kluisschermen (screenshots, schermopname en recents-preview geblokkeerd); iOS toont een dekkende laag in de app-switcher en bij schermopname.
- **Back-ups uitsluiten**: Android `dataExtractionRules` + `fullBackupContent` sluiten `vault/` en `vault_tmp/` uit van cloud-back-up en apparaatoverdracht; iOS zet `isExcludedFromBackup` op de kluismap. De Keychain-sleutel heeft toegangsniveau "passcode, alleen dit toestel". De eigen versleutelde export is de enige back-up.
- **Automatisch vergrendelen**: direct (standaard) / 1 min / 5 min na naar de achtergrond gaan, en na 5 minuten inactiviteit in de app. Camera, bestandskiezer en deelmenu worden als "externe actie" behandeld, zodat een lopende actie niet verloren gaat.
- **Meldingen** zijn neutraal ("Een document in je kluis verloopt binnenkort."), zonder titel, naam of nummer. Buiten de kluis staan alleen: *of* er documenten zijn en de anonieme herinneringstijden. De notificatietoestemming wordt pas gevraagd bij het eerste document met een verloopdatum.
- **Geen documentnummers**: de app vraagt er nergens om; voor documenten alleen titel, type, persoon, verloopdatum en notitie.
- Geen klembord, geen logs of analytics met documentinhoud.

### Bedreigingsmodel

**Gedekt**
- *Gevonden of gestolen toestel*: documenten, miniaturen en metadata zijn versleuteld; de sleutel zit achter PIN (Argon2id) of een hardware-biometrische sleutel. Oplopende wachttijd tegen raden via de app.
- *Malware zonder root*: de app-sandbox beschermt de bestanden; er staat geen leesbare inhoud op schijf; screenshots en schermopname worden geblokkeerd.
- *Per ongeluk delen*: expliciete waarschuwing, watermerk met doel en datum voor identiteitsdocumenten, tip om het BSN af te dekken, tijdelijk bestand wordt overschreven.
- *Verloren telefoon / nieuw toestel*: versleutelde back-up + herstelcode.

**Niet gedekt (bewust of onvermijdelijk)**
- Een toestel met root of jailbreak, malware met rootrechten, een gecompromitteerd besturingssysteem of toegankelijkheidsdiensten die het scherm uitlezen (FLAG_SECURE houdt die niet tegen), keyloggers.
- *Offline raden van de PIN* door iemand met een volledige kopie van het bestandssysteem: een PIN van 6 cijfers heeft maar 1 miljoen mogelijkheden. De wachttijd werkt alleen in de app (de teller staat in een gewoon bestand). Gebruik daarom een langere PIN (tot 16 cijfers) en bewaar de herstelcode apart.
- Wie PIN of herstelcode vergeet **en** geen back-up heeft, kan niets herstellen. Dat is bedoeld.
- Geheugen: nullen schrijven is best effort; bij een live geheugendump kan inhoud zichtbaar zijn. Overschrijven van bestanden is op flashgeheugen geen garantie (wear leveling).
- Op Android schrijft `printing` voor pdf-weergave kort een cachebestand (direct ontkoppeld na het openen); HEIC-bestanden die niet te comprimeren zijn blijven origineel en zonder miniatuur bewaard.
- De ontvanger van een gedeeld bestand kan het verder verspreiden.
- *Een zwak back-upwachtwoord* maakt het `.noodkluis`-bestand kwetsbaar voor raden.
- De bestaande (niet-kluis) gegevens van de app, zoals het noodplan, vallen niet onder de kluis.

### Privacylabels

- **Google Play, Data safety**: *"Geen gegevens verzameld of gedeeld"*; alle gegevens blijven op het toestel. Toestemmingen: camera (alleen voor de ingebouwde scanner op toestellen zonder Google Play-services), contacten lezen (alleen bij "Kies uit contacten" in het noodplan), meldingen, biometrie. Verklaar de contactenpermissie in de Play Console.
- **App Store, privacy**: *"Data Not Collected"*. Info.plist-teksten staan er: `NSFaceIDUsageDescription`, `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSContactsUsageDescription`. Beantwoord de exportvraag over versleuteling (de app gebruikt standaard-AES voor lokale opslag en een eigen bestandsformaat) en overweeg `ITSAppUsesNonExemptEncryption` in te stellen.

### Nog handmatig te testen

Alles hierboven is getest op unit-, widget- en bestandsniveau, maar **niet op een echt toestel**: biometrie (Android Keystore en iOS Keychain/Face ID, inclusief wijzigen van vingerafdrukken), de documentscanner, FLAG_SECURE en de iOS-overlay, pdf-weergave, het deelmenu en de back-uprules. Test op zowel Android als iOS, met en zonder schermvergrendeling.

## Ontwerp ("Rustig helder")

- **Navigatie**: vijf tabs: *Start* (dashboard, standaard), *Pakket* (checklist en "Vervangen" als segment), *Noodgevallen* (wiki en noodhacks), *Mijn plan* (noodplan, gesprekskaarten, documentenkluis) en *Meer* (onderhoud, info, instellingen). Diepe links (`/plan`, `/kluis`, `/checklist?tab=vervangen`, `/wiki/:id`) en meldingsroutes blijven werken.
- **Kleur** (`lib/core/theme.dart`): diep blauw als anker, saliegroen voor "in huis", warm zand als zacht accent; rood alleen voor verlopen. Licht en donker zijn samen ontworpen; tekst haalt WCAG AA (primair 4,5:1 of beter).
- **Vorm en ritme**: grote afgeronde vlakken (20 dp) met een subtiele lijn in plaats van schaduwen, 4/8-dp-ritme, tikdoelen van minimaal 48 dp, ronde afvinkvakjes.
- **Typografie**: één lettertype (Roboto, meegeleverd), grote koppen, 17 sp lopende tekst, schaalt mee met de systeemtekstgrootte.
- **Componenten** (`lib/core/ui.dart`): `SoftCard`, `IconBadge`, `ProgressRing`, `SectionHeader`, `PageTitle`. Alle schermen (ook wizard, kluis en formulieren) erven het thema.
- **Beweging**: korte, rustige overgangen (Android fade-forwards, iOS Cupertino); de voortgangsring animeert niet als "animaties verminderen" aan staat.

## Noodhacks

Praktische tips voor als het noodpakket op of ontoereikend is, binnen het tabblad Noodgevallen (kaarten "Mijn pakket is op" en "Noodhacks"). Overzicht met zoeken en labelfilter, detail met materialen, stappen, waarschuwingen, bron en controledatum, stappenplan (één stap per scherm, waarschuwingen eerst), "Wat heb ik in huis?" (materiaalchips, onthouden op dit toestel), "Mijn pakket is op" (volgorde: water, warmte, hygiëne, eten, hulp zoeken) en een sectie Gevaarlijke mythes.

- **Inhoud**: `assets/wiki/noodhacks.json` (schemaVersion 1): categorieën, vaste materialenlijst en hacks (`label`: veilig / letop / nooit, `materialen`, `stappen`, `waarschuwingen`, `reden` + `alternatiefIds` bij "nooit", `bronnen`, `bronType`, `lastReviewed`, koppelingen naar wiki-noodgevallen en checklist-items). Labels tonen altijd icoon én tekst.
- **Validatie** (`test/hacks_data_test.dart`): unieke id's, minstens 1 stap, materiaal-, checklist- en wiki-id's bestaan, elke "nooit"-hack heeft een reden, een veilig alternatief en hoort bij de mythes, elke hack heeft een https-bron. De test bewaakt ook de kerncijfers (koken 3 minuten, bleek 5% tot 9% en 30 minuten) en dat onbewezen onderwerpen er niet in zitten.
- **Koppelingen**: blok "Als je pakket op is" in de wiki-detailschermen (Stroomstoring, Uitval water, Uitval gas/verwarming, Strenge kou, Overstroming) en "Handige hacks" in het itemdetail van de checklist.

### Wat is gecontroleerd en wat is weggelaten (2026-11-11)

Elke hack is vergeleken met officiële of gezaghebbende bronnen (Denk Vooruit, Voedingscentrum, Brandweer, Vitens, Waternet, CDC, EPA). **Stappen zonder bron zijn weggelaten.** Weggelaten omdat er geen onderbouwing kon worden gevonden: hooikist en thermoskoken, blik au bain-marie, gasslang-advies, regenwater en gesmolten sneeuw, zand-houtskoolfilter, noodtoilet, riool/wc afsluiten, bleek mengen met andere middelen, generator, kaarsenkachel, hete baksteen, thuisbatterij, telefoon-batterijtips, kruik en lagen kleding, de categorie Gezondheid (onderkoeling, ORS, noodverband; het Rode Kruis was niet bereikbaar). Afwijkingen: koken is **3 minuten** (Nederlandse drinkwaterbedrijven; CDC noemt 1 minuut); een barbecue mag **niet op een balkon** (Brandweer); koolmonoxide-slachtoffers zijn volgens de Brandweer gemiddeld **5 tot 10 per jaar**; de koelkastgrens is 7 °C (en 10 °C voor weggooien) volgens het Voedingscentrum.

**Bleek**: alleen een statische instructie (CDC en EPA: onparfumeerde bleek van 5% tot 9%, 2 druppels ≈ 0,1 ml per liter, dubbel bij troebel water, 30 minuten wachten, chloorlucht controleren) met een etiketwaarschuwing en "koken is veiliger". Er is **geen rekenhulpmiddel** gebouwd: er is geen officiële Nederlandse bron voor de concentratie van Nederlandse bleek, en de bronnen geven geen tabel buiten 5% tot 9% (CDC) of 6% en 8,25% (EPA).

### Survivalpakket: uitgebreide plannen (2026-11-21)

Aan de oorspronkelijke 25 hacks zijn 46 uitgebreide plannen toegevoegd (de 25 zijn niet gewijzigd): **15 `verified`** en **31 `draft`**.

- **Velden** (alleen bij uitgebreide plannen): `status` (`verified` of `draft`), `safetyCritical`, `duur`, `stopEnBel112`, `stapTimers` (stapnummer: seconden), `bronOpmerking` (afwijking tussen bronnen), en per bron een `geraadpleegd`-datum. Een plan met `status` valt onder de strengere regels: 2 tot 6 stappen van hooguit 140 tekens.
- **Concept (`draft`)** = nog geen officiële bron gelezen. Alleen zichtbaar in een debug-build; `HackData.visible(release: true)` filtert ze, samen met categorieën en materialen die dan leeg zijn. Een `draft` mag nooit een bron hebben (dan wordt het `verified`) en moet een `bronOpmerking` hebben. Onderwerpen die eerder bewust waren weggelaten (noodtoilet, generator, kaarsenkachel) staan alleen als `draft`; `test/hacks_data_test.dart` bewaakt dat ze niet live gaan zonder bron.
- **Pro**: `safetyCritical` plannen, alle mythes en alle plannen in "Eerste hulp" zijn altijd gratis (`Hack.isFree`); de oorspronkelijke proefhacks blijven gratis; overige praktische plannen volgen de bestaande Pro-regel. Bewaakt in `test/pro_protection_test.dart`.
- **Categorieën**: nieuw zijn *Hulp roepen en samen*, *Eerste hulp* en *Veiligheid en weg moeten*. Het kleurenpalet heeft geen vrije tint die de kleurenblindheidstest haalt, dus deze drie zijn neutraal grijs en worden herkend aan pictogram en naam (`hackNeutralCategoryIds`).
- **Stap-voor-stap**: hergebruikt `HackStepsScreen` (grote letters, scherm blijft aan) met "Gedaan" per stap (voortgang in dezelfde opslag als de wiki-stappenplannen, sleutel `hack:<id>`), "Opnieuw beginnen" en een aftelklok bij stappen met `stapTimers`. Er is **geen voorleesmodus (tekst-naar-spraak)** in de app; de schermlezer leest stappen voor via Semantics.
- **Overgeslagen als dubbel**: koelkast-uitval, eten-volgorde, koud-eten, handen-reinigen, licht-zonder-kaars, kamer-warm, (wiki heeft al een plan voor) gasgeur, pan-brand, brandwond, storm, overstroming-thuis, hitte-koel en hitte-uitputting, kwetsbaren (zie buren-checken), mythes bbq-binnen en water-drinken, en de mythe brandwond-smeren (geen plan om naar te linken en de bron noemt het niet).
- **Afwijkingen tussen bronnen en concept**: botbreuk: het Rode Kruis zegt *niet koelen* bij een overduidelijke breuk (concept: koel indirect); onderkoeling: geen warme drank (concept noemde die, bron niet); bloedneus: 10 minuten dichtknijpen volgens het Nederlandse Rode Kruis, Belgische bronnen niet geraadpleegd; vluchttas: geen bedragen voor contant geld (niet in de bron). De wiki-brandwond noemt 10 minuten koelen, het Rode Kruis 10 tot 20 minuten: nog niet aangepast, controleer dit.

## Dashboard "Start"

In één blik: hoe voorbereid is het huishouden en wat is de logische volgende stap. Alles komt uit de bestaande opslag (checklist, huishouden, noodplan, kluis); er is geen aparte database en dus **geen schemawijziging of migratie**. Voorkeuren staan als sleutel/waarde in de bestaande instellingentabel (`dash_later`, `dash_dismissed`, `nlalert_done`, `maint_done`, `maint_anchor`, `maint_remind`, `simpleStart`).

- **Kaartenregistry** (`lib/features/dashboard/dashboard_cards.dart`): elke kaart heeft `id`, `priority`, `isVisible(state)` en `build`. Maximaal zes kaarten naast de smalle noodbalk; wat het laagst staat valt af. Elke kaart leest zijn eigen provider (`dashboard_providers.dart`), afgeleid van de bestaande repositories.
- **Volgorde**: noodbalk (Bel 112 opent alleen de telefoon-app, Eerste uur), Paraatheid, Volgende stap (of "Alles op orde"), Binnenkort vervangen, Nu relevant, Noodplan en Kluis, Onderhoud, Huishouden. Er is geen noodmodus in de app, dus die knop is er niet.
- **Paraatheid** (`domain/readiness.dart`, puur en getest): doel 3 dagen (72 uur). Water: liters gedeeld door 3 liter per persoon per dag. Eten: maaltijden gedeeld door 3 maaltijden per persoon per dag (**eigen afspraak van de app**, Denk Vooruit geeft geen maaltijdenrichtlijn). Het resultaat is het **minimum** van water en eten. Alleen ingevulde hoeveelheden tellen, afgevinkt zonder hoeveelheid telt niet, verlopen items tellen niet mee, het weergegeven getal is afgerond naar beneden en nooit hoger dan 3. Leeg: "Begin met je pakket" (nooit een rode 0). "Hoe is dit berekend?" legt het uit.
- **Prioriteit en dekking per seed-item** (`seed_items.dart`): *kritiek* = water, eten, medicatie, radio, zaklamp, powerbank, babyvoeding, luiers; *belangrijk* = onder meer huisdiervoer, blikopener, kooktoestel, batterijen, kabels, telefoonnummers, dekens, warme kleding, EHBO, pijnstillers, toiletpapier, doekjes, zeep, contant geld, ID-kopieën, recepten, tandenborstel, hoofdlamp, rook- en CO-melder; de rest *aanvullend*. Alleen water (`coverage: water`, liters) en eten (`coverage: food`, maaltijden) tellen mee voor dagen; de compleetheid weegt 3/2/1.
- **Volgende stap** (`domain/suggestions.dart`): vaste volgorde: huishouden onvolledig, NL-Alert controleren, water, verlopen of bijna verlopen, noodplan (nieuw, afmaken of langer dan 6 maanden niet bekeken), kluis (leeg of ID-kopieën open), overige ontbrekende items op prioriteit, onderhoud. Maximaal 3 op het dashboard, "Toon alles" toont de rest. "Later" verbergt 7 dagen, "Niet relevant" blijft verborgen tot "Verborgen suggesties herstellen" in Instellingen.
- **Nu relevant** (`domain/seasonal.dart`): alleen wat een bron onderbouwt. De week voor het NL-Alert-testbericht (eerste maandag van juni en december, rond 12.00 uur, nl-alert.nl) en de wintermaanden december tot en met februari (Brandweer: CO-melder en veilig stoken in de wintermaanden) met links naar de wiki-stappenplannen *CO-vergiftiging* en *Kou en gladheid*. Voor hitte, storm en hoogwater noemt geen officiële bron een kalenderperiode (KNMI-codes hangen aan het weer), dus daar is bewust geen datumkaart voor.
- **NL-Alert controleren**: de uitleg bevat alleen algemene feiten van nl-alert.nl (gratis, geen aanmelding, toestel aan en bereik, halfjaarlijkse test) en een link. **Er staan bewust geen menupaden per telefoonmerk in**: die verschillen per toestel en zijn niet bevestigd.
- **Onderhoud** (`domain/maintenance.dart`): rookmelder (elke maand, Brandweer), pakketcontrole (elk half jaar, Denk Vooruit), powerbank (elk half jaar) en batterijen (elk jaar); die laatste twee zijn **eigen voorstellen van de app**, geen officieel advies. "Gedaan" zet de volgende datum; nieuwe gebruikers krijgen pas na het eerste interval een openstaande taak. Herinneringen staan standaard uit; toestemming voor meldingen wordt pas gevraagd als je er zelf een aanzet. Meldingstekst is neutraal.
- **Eenvoudige start** (Instellingen, standaard uit): vier grote knoppen: Pakket, Noodgevallen, Mijn plan, Bel 112.
- **Toegankelijkheid**: getest op 200% tekstgrootte zonder overflow, Semantics-labels op de noodbalk, ring en kaarten, tikdoelen van 48 dp, de navigatiebalk begrenst zijn eigen tekstschaal op 130%.
- **Tests**: `test/dashboard_domain_test.dart` (paraatheid, suggesties, seizoen, onderhoud, voorkeuren), `test/dashboard_widget_test.dart` (volledige data, leeg, één kaart, alles op orde, 200% tekst, Semantics, Eenvoudige start, navigatie en tabs, diepe links).

## NL-Noodpakket Pro (eenmalig, geen abonnement)

Eén niet-verbruikbare aankoop (`pro_unlock`), geen account. De prijs komt altijd uit `ProductDetails` van de store en staat nergens in de code (een test bewaakt dat).

**Pro ontgrendelt drie dingen** (`lib/features/pro/pro_models.dart`, `ProCatalog` is de enige plek die dat bepaalt):
1. **Noodhacks**: de details (materialen, stappen, waarschuwingen, stappenplan) en de details uit "Wat heb ik in huis?". Overzicht, titels, categorieën, labels, zoeken, alle *Gevaarlijke mythes* en twee proefhacks (`"freePreview": true` in `noodhacks.json`: *Water koken* en *Eten in koelkast en vriezer bij stroomuitval*, dat laatste is onze "voedsel bewaren zonder koeling") blijven gratis. Een Pro-hack zonder Pro opent de paywall (niet blokkerend); een directe link toont alleen titel, label en een uitnodiging.
2. **Vervangherinneringen**: per item met houdbaarheidsdatum de schakelaar "Herinner mij vóór het verloopt" (keuze in `remind_items`). Zonder Pro opent aanzetten de paywall en wordt niets opgeslagen. Met Pro vraagt de app pas bij het aanzetten om meldingstoestemming. Verlies van Pro annuleert alleen deze meldingen; de keuze blijft bewaard. Noodplan-, onderhouds-, kluisverloop- en halfjaarlijkse pakketmeldingen staan los van Pro.
3. **Onbeperkt documenten in de kluis** (`vaultFreeLimit = 3`, gerekend in documenten). Alleen "Document toevoegen" bij de 4e is gegate. Bekijken, delen, exporteren, importeren (back-up terugzetten) en verwijderen nooit; bij verlies van Pro blijft alles staan. De teller "n van 3 gratis documenten" is rustig, zonder alarmkleur.

**Altijd gratis**: checklist, eigen items, houdbaarheidsoverzicht en dashboardkaart, **Bel 112 en de Eerste-uur kaart**, de rampenzender, noodplan (delen, back-up, export), kluis tot 3 documenten met alle kluisfuncties, overige herinneringen, de gevaarlijke mythes en de gratis proefhacks.

**Wat nu? is Pro (besluit van de eigenaar, 2026-12-01)**: alle stappenplannen op het tabblad Wat nu? (de wiki met noodgevallen) staan achter Pro, behalve de Eerste-uur kaart. Zonder Pro is het tabblad Wat nu? **vervaagd en niet aanraakbaar, met onderaan een vast paneel dat je niet kunt wegklikken** (`WikiPaywallGate` en `PaywallPanel`): geen kruisje, geen "Niet nu", niet te slepen en geen modale laag. Het paneel zit in de pagina zelf, dus de tabbalk blijft werken en je kunt altijd naar een ander tabblad (de app blijft gratis voor het bijhouden van het noodpakket). Het koopblok (knop met winkelprijs, "Eenmalig, geen abonnement", "Aankoop herstellen") staat vast onderaan zodat de koopknop altijd in beeld is; naast de titel staat een belknop voor 112. Met Pro of direct na de aankoop verdwijnt het paneel en zie je de pagina. Een directe link naar een stappenplan toont een vergrendeld scherm met Bel 112 en een sluitbare paywall (`PaywallRequest.wiki`), een directe link toont een vergrendeld scherm met altijd de knop **Bel 112**, en bovenaan het tabblad staat een rustige Pro-kaart. De regel zit op één plek: `wikiFreeIds` en `wikiPlanLocked` in `lib/features/pro/pro_models.dart` (voeg een id toe aan `wikiFreeIds` om een plan gratis te maken, bijvoorbeeld gaslucht of brand in huis). Dit keert de eerdere belofte "alle veiligheidsinformatie blijft gratis" om voor de wiki; de store-teksten, `store/iap-review-notes.txt` en `docs/terms.html` moeten daarop worden aangepast.

**De paywall (v2, rustig en eerlijk)**: één bottom sheet (`lib/features/pro/paywall_sheet.dart`) met een kruisje rechtsboven dat vast blijft staan, een "Niet nu" die even groot is als de koopknop, één aanbod ("Ontgrendel Pro voor {prijs}", prijs uit de winkel, "Eenmalig, geen abonnement"), "Aankoop herstellen", een gerust zinnetje over betaling via Apple of Google, en het blok "Dit blijft altijd gratis". De inhoud hangt af van wat de gebruiker deed (`PaywallRequest`): een Pro-hack (aantal hacks uit `noodhacks.json`, categorie en echte titels), het aanzetten van een herinnering (het echte item met datum, of een neutrale zin zonder voorbeeld), een 4e kluisdocument ("n van 3 gratis documenten") of de regel in Instellingen (algemeen). `PaywallConfig` (`paywall_config.dart`) bepaalt rijen, volgorde en blokken; de teksten staan in `strings.dart`. Er is één zachte, niet-modale hint (`pro_hint.dart`): na het invullen van een houdbaarheidsdatum bij een nieuw item, met kruisje en "Niet meer tonen", maximaal één per sessie. De losse Pro-regel op het dashboard is verwijderd. Na een aankoop volgt een rustige bevestiging met één directe actie en nooit een vraag om een review. Geen analytics: de effecten lees je af in de winkelstatistieken, zie `docs/PAYWALL_EXPERIMENTS.md` (logboek, meetmethode, volgende experimenten, regelcontrole). Bewaking: `test/paywall_guard_test.dart` (geen tijdsdruk, schaarste, doorgestreepte prijzen, vooraf gekozen opties, schuldgevoel, angst, uitroeptekens; kruisje en "Niet nu" aanwezig en minstens 48 dp) en `test/paywall_safety_test.dart` (gratis hacks openen nooit een paywall). Screenshots: `docs/paywall/` (te maken met `test/tool_paywall_shots_test.dart`).

**Techniek**: `PurchaseService` (mockbaar; `StorePurchaseService` gebruikt `in_app_purchase`), `Entitlement` (lokale cache in de instellingentabel, werkt offline). Aankopen worden bevestigd (`completePurchase`). Het recht wordt pas ingetrokken als de store op **twee verschillende dagen** bereikbaar was en de aankoop niet meer terugkwam (terugbetaling); een trage of mislukte controle haalt niets weg. Een stille controle bij het opstarten gebeurt alleen op Android; op iOS is "Aankoop herstellen" altijd een eigen keuze. Pro-poorten bestaan alleen op de plekken in `test/pro_protection_test.dart`; die test bewaakt dat wiki, noodplan, checklist, houdbaarheid en alle kluisfuncties behalve toevoegen van een 4e document nooit een poort krijgen.

**Bestaande gebruikers**: de nieuwe app (herbouw) heeft nergens een eerdere Pro-regeling; houdbaarheidsmeldingen waren hier voor iedereen aan. Wat de live-app uit de Play Store/App Store deed, is vanuit deze repo niet betrouwbaar vast te stellen (de oude projectmap is bewust niet geopend, en er is geen oude data of vlag in deze code). Er is daarom **geen `legacyReminders`-recht gebouwd**. Opties: (a) laat het zo en communiceer dat herinneringen Pro zijn; (b) als de live-app al houdbaarheidsmeldingen had, voeg dan voor die installaties een eenmalige migratie toe die `remind_items` vult en een `legacy_reminders`-vlag zet, zodra we weten hoe de oude app zijn data bewaart.

**Controle van de actuele regels** (2026-11-11, officiële documentatie): Google Play: een eenmalige aankoop moet binnen 3 dagen worden bevestigd, anders volgt automatisch terugbetaling; wacht bij "pending" met toekennen tot de status gekocht is (de app doet dat); de pagina geeft geen apart herstelverhaal, alleen opnieuw opvragen van aankopen. App Store (3.1.1): digitale ontgrendeling via in-app aankoop en een herstelmogelijkheid; Family Sharing komt niet in de richtlijnen voor, dat stel je in App Store Connect in. Android 13+: `POST_NOTIFICATIONS` is een runtime-toestemming die het best in context wordt gevraagd; de app vraagt hem alleen bij het aanzetten van een herinnering. Niet apart nagelopen: de nieuwe "one-time products"-indeling in de Play Console en of `in_app_purchase_android 0.5.0` daar iets van merkt; test dat bij de eerste echte aankoop.

### Handmatig door jou
- Product `pro_unlock` (niet-verbruikbaar) aanmaken of aanpassen in Google Play Console en App Store Connect, prijs €3,99, Family Sharing waar gewenst. Test met een licentietester en een sandbox-account.
- Store-beschrijving: "Checklist, Bel 112 en de Eerste-uur kaart, noodplan en je documentenkluis tot 3 documenten blijven gratis. Pro (eenmalig) ontgrendelt alle stappenplannen bij noodgevallen, de noodhacks, automatische herinneringen voor items die aan vervanging toe zijn en onbeperkt documenten." Let op: **noodmodus en voorleesmodus bestaan nog niet in de app**; noem ze pas in de store zodra ze er zijn. Controleer dat screenshots geen Pro-onderdelen (noodhack-stappenplannen, herinneringen, meer dan 3 documenten) als gratis tonen.
- Op een echt toestel testen: kopen, annuleren, herstellen, herinstalleren, notificaties (ook toestemming weigeren) en de 4e kluisdocument-flow.

## Categoriekleuren

`lib/core/theme/category_palette.dart`: één tonale familie. Alleen het icoonbolletje (en in detailschermen een dunne accentlijn) krijgt kleur; kaarten, achtergronden en tekst blijven neutraal, en iconen en tekst dragen altijd de betekenis. Alle gekleurde tinten delen per thema dezelfde verzadiging en helderheid (alleen de hue verschilt). Rood en oranje komen er nooit in voor: die zijn gereserveerd voor 112, verlopen, waarschuwingen en "Doe dit nooit".

Tinten: voorzieningen en water blauw, natuur en hygiëne teal, brand en gevaarlijke stoffen en licht/warmte/koken zacht oker, gezondheid roze, veiligheid violet, noodplan groen, kluis en documenten indigo, informatie en energie blauwgrijs, instellingen en overig grijs, eten bewaren lime (enige uitbreiding), onderhoud teal. De mythes gebruiken het bestaande waarschuwingspatroon (geen eigen tint). Eigen checklistcategorieën blijven grijs.

Bewaakt door `test/category_palette_test.dart` (icoon op bolletje minstens 4,5:1 terwijl 3:1 de eis is, accentlijn minstens 3:1, tekst minstens 4,5:1, gelijke helderheid en verzadiging, geen rood of oranje, elke categorie heeft een tint) en `test/category_golden_test.dart` (screenshots in `test/goldens/`, licht, donker, 200% en protanopie/deuteranopie; regenereer met `flutter test --update-goldens`). Noodplan en Kluis staan alleen in de tab *Mijn plan*; de kaarten in Noodgevallen zijn weggehaald.

## Website, privacybeleid en voorwaarden

De leidende versie van privacybeleid, voorwaarden, support, bronnen en veelgestelde vragen staat op de **website** (`noodpakket-website/`, Astro, gehost op Vercel). De app linkt ernaar onder Meer, Informatie, **Over en juridisch** (Privacybeleid, Gebruiksvoorwaarden, Support en contact, Bronnen, Website). De basis-URL en de paden staan op één plek: `lib/core/config/site_urls.dart` (`lib/core/legal.dart` leidt de volledige URL's daarvan af). Dezelfde waarden staan in `noodpakket-website/src/config/site.ts` en in `STORE_URLS.md`; `python3 tool/check_site_urls.py` controleert dat ze gelijk zijn (draait in CI via `.github/workflows/site-urls.yml`).

- **Winkelformulieren:** de exacte URL's, het supportadres en de plek in App Store Connect en Play Console staan in `STORE_URLS.md`.
- **Opent een link niet** (bijvoorbeeld geen browser), dan toont de app de melding "Deze pagina heeft internet nodig" en gebeurt er verder niets. De app doet zelf geen extra netwerkaanroepen; de pagina's openen in de externe browser. Is er geen internet, dan toont de browser zelf zijn foutpagina.
- **`docs/` (GitHub Pages)** bevat nog de oudere tekstversies (`privacy.html`, `terms.html`). `test/legal_test.dart` controleert daar de toestemmingen en het QR-delen tegen de code. Houd één versie aan: laat deze pagina's op termijn doorverwijzen naar de website, en vul in de winkels alleen de website-URL's in. Oudere appversies verwijzen nog naar `https://gymwiki.github.io/nl-noodpakket/privacy.html`; laat die pagina dus bestaan zolang die versies in omloop zijn.

Let op: de teksten zijn zorgvuldig opgesteld naar wat de app doet, maar niet juridisch getoetst. Laat ze zo nodig controleren. De pagina's noemen geen e-mailadres; contact loopt via GitHub Issues.

## Release-controles (na de audit van 2026-11-11)

- **Signing**: `flutter build appbundle --release` faalt bewust zonder `android/key.properties`. Een release-APK voor lokaal testen mag nog met de debug-sleutel. Controleer na het bouwen met `apksigner verify --print-certs` dat het certificaat niet `Android Debug` is.
- **Obfuscatie (optioneel)**: `flutter build appbundle --release --obfuscate --split-debug-info=build/symbols` en bewaar `build/symbols` voor crashrapporten.
- **iOS**: `ios/Runner/PrivacyInfo.xcprivacy` (geen tracking, geen verzamelde data) staat in het Xcode-project, maar is op Windows niet gebouwd. Bouw op een Mac met Xcode 26 en bekijk het privacyrapport (Product, Archive, Generate Privacy Report). `ITSAppUsesNonExemptEncryption` is **bewust niet** ingevuld: de kluis gebruikt versleuteling en de exportverklaring is jouw juridische keuze. Vul in Info.plist `false` in als je vindt dat je onder de vrijstelling valt, of beantwoord de vraag in App Store Connect.
- **Licenties**: Meer, Informatie, Open-sourcelicenties (`showLicensePage`).
- **Nog open**: het updatepad vanaf de live-app is niet vast te stellen vanuit deze repo; test de update met de oude release. Zie `RELEASE_READINESS.md`.

## Delen met een ander toestel (QR)

Mijn plan, "Deel met een ander toestel" en "Scan een noodplan". Rechtstreeks tussen twee toestellen op hetzelfde lokale netwerk (wifi of hotspot), versleuteld, **zonder server, cloud, account of analytics**. Gratis, nooit achter Pro (`test/pro_protection_test.dart` bewaakt dat `lib/features/deel/` geen Pro-verwijzing bevat).

**Afzender**: kies wat je deelt (documenten standaard niets, zorg standaard uit, foto's apart), daarna **altijd opnieuw biometrie of toestelcode** (`local_auth`, niet gecachet; zonder geslaagde bevestiging bestaat er geen QR-scherm). QR-scherm met FLAG_SECURE / app-switcher-overlay, wakelock, aftelling van 2 minuten en annuleren; naar de achtergrond gaan breekt de sessie af. Zodra een toestel verbindt toont de afzender dezelfde 6-cijferige verificatiecode als de ontvanger en de toestelnaam; pas na "Toestaan" gaat er iets over de lijn.

**Ontvanger**: scannen (`mobile_scanner`, camera pas bij openen van dit scherm), code vergelijken, voorbeeld (van wie, versie en datum, onderdelen, documenten met type en grootte), zelf kiezen. Opslaan als **"Gedeeld plan" (alleen-lezen)** onder Mijn plan; zonder eigen plan ook als **"Mijn eigen plan"** (losgekoppelde kopie). Een eigen plan wordt nooit samengevoegd of overschreven. Een gedeeld plan wordt gebruikt voor de wiki-blokken "Jouw afspraken", de dashboardkaart en de meterkastkaart (met label "van ..." en zonder bewerkknop); telefoonnummers openen alleen de telefoon-app. Bijwerken: hogere versie van hetzelfde `planId` geeft "Nieuwe versie n van ... Bijwerken?" met de gewijzigde secties (via korte hashes per sectie in het manifest); gelijk of lager geeft "al de nieuwste". Er wordt nooit iets verwijderd bij de ontvanger.

### Protocol (`lib/features/deel/protocol/`)
- **QR-inhoud** (< 120 bytes, geen gegevens): `nlnp1;<ip>;<poort>;<sessie-id 8 bytes>;<geheim 32 bytes>`, base64url. Alleen privé-IPv4-adressen worden als doel geaccepteerd. Past later in een https-URL met `#`-fragment; dat is bewust nog niet gebouwd.
- **Handshake**: `Noise_NNpsk0_25519_ChaChaPoly_SHA256` (Noise Protocol Framework, revisie 34), zelf samengesteld uit de primitieven van het pakket `cryptography` (X25519, ChaCha20-Poly1305, SHA-256, HMAC); geen eigen primitieven. Het QR-geheim is de PSK (wie het niet heeft kan niet afronden), beide kanten gebruiken verse tijdelijke sleutels (forward secrecy), de sessie-id zit in de prologue. De verificatiecode komt uit de handshake-hash; een tussenpersoon krijgt een andere code. **Let op**: dit is een eigen implementatie van het Noise-patroon en is alleen getest op onderlinge consistentie (twee kanten, verkeerd geheim, verkeerde prologue, geknoeid/herhaald/verwisseld bericht); er zijn geen officiële Noise-testvectoren tegen gelopen. Laat dit zo nodig door een beveiligingsspecialist beoordelen vóór je het breed uitrolt.
- **Transport**: frames met 4-byte lengtekop (max 64 KiB), elk AEAD-versleuteld met nonce-teller, dus herhaling, herordening en wijziging worden geweigerd. Data in blokken van 32 KiB met SHA-256 per pagina en per plan; ontvanger ontvangt precies wat in het manifest stond.
- **Server op de afzender**: alleen tijdens het QR-scherm, gebonden aan de gekozen lokale interface (wifi of hotspot; mobiele data en VPN-tunnels worden overgeslagen), willekeurige poort, één verbinding tegelijk en daarna meteen dicht, 2 minuten venster, 10 s handshake-timeout, 30 s inactiviteit. Fout geheim sluit de sessie; mislukte/stille verbindingen tellen mee (max. 3). Sleutels en geheim worden niet opgeslagen en na gebruik gewist.
- **Onbetrouwbare invoer** (`ShareLimits`): geen compressie (dus geen decompressiebom), manifest max 40 KiB, max 50 documenten, 30 pagina's per document, 25 MB per pagina, 150 MB totaal, plan max 6 MB, tekstvelden max 200 tekens, id's alleen `[A-Za-z0-9_-]`, stuurtekens worden verwijderd, onbekende of nieuwere schemaversie wordt geweigerd, niets wordt geopend of uitgevoerd.
- **Kluisdocumenten**: de afzender ontsleutelt alleen in het geheugen en leest pas bij het versturen opnieuw; de ontvanger versleutelt direct met de eigen kluissleutel (`addDocument`). Per document pas opslaan na volledige ontvangst en hashcontrole; bij een fout stopt de overdracht en wordt dat document niet opgeslagen. Er is geen kluislimiet bij ontvangen (net als bij een back-up terugzetten). Sleutels, herstelcode en PIN zitten niet in de overdracht. `test/deel_data_test.dart` controleert dat er bij de ontvanger geen leesbare restanten (JPEG-kop of originele bytes) op schijf staan.
- **Plan-identiteit**: `plan_id` en een oplopende `plan_version` staan in de instellingentabel en worden bij elke planwijziging bijgewerkt (geen schemawijziging nodig); gedeelde plannen staan ook daar (`shared_plans`, `shared_plan:<id>`, max 20).

### Gekozen packages (opgehaald 2026-11-11, pub.dev)
`qr_flutter 4.1.0` (stabiel, laatst ruim 3 jaar geleden bijgewerkt, geen discontinued-melding), `mobile_scanner 7.5.0` (actief, 10 dagen oud), `local_auth 3.0.2` en `cryptography 2.9.0` (al in gebruik; het pakket adviseert `cryptography_flutter` voor snelheid, niet gebruikt). Het lokale IP komt uit `dart:io` (`NetworkInterface`), geen extra pakket. Wakelock via het bestaande `wakelock_plus`. De iOS-minimumversie van `mobile_scanner` kon ik niet uit de pakketbron lezen; controleer die bij de eerste Mac-build.

### Platformeisen (officiële bronnen, 2026-11-11)
- **Android**: `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE` staan in de manifest; `CAMERA` bestond al (runtime, door `mobile_scanner` bij openen van het scanscherm). Per developer.android.com/privacy-and-security/local-network-permission: Android 16 (API 36) voegt geen standaard runtime-permissie toe; Android 17 (API 37) voert `ACCESS_LOCAL_NETWORK` in, afgedwongen voor apps met **targetSdk 37 of hoger**; voor targetSdk 36 geldt een impliciete toekenning via INTERNET. **Zodra je targetSdk naar 37 verhoogt, moet `ACCESS_LOCAL_NETWORK` worden toegevoegd en getoetst.** Of `network_security_config`/cleartext-regels voor ruwe sockets gelden staat niet op de officiële pagina (die gaat over TLS/HTTP); ruwe sockets gebruiken dat niet, maar het is niet door mij bevestigd. Test op een echt toestel.
- **iOS**: `NSLocalNetworkUsageDescription` (Nederlands) en een aangepaste `NSCameraUsageDescription` staan in `Info.plist`. Of een directe TCP-verbinding naar een lokaal IP zonder Bonjour de prompt toont en of `NSBonjourServices` nodig is, staat niet op de pagina's die ik kon lezen (TN3179 gaf alleen een titel); met de usage-tekst is het in elk geval correct afgehandeld als de prompt verschijnt. Het privacymanifest hoeft niet te veranderen (geen nieuwe verzamelde data, geen tracking).
- **Winkelformulieren**: Data safety / App Privacy blijven **"geen gegevens verzameld of gedeeld"** (alles lokaal, geen server). Nieuw in de teksten: camera (ook voor QR) en op iPhone lokaal netwerk; het privacybeleid in `docs/privacy.html` beschrijft het delen.

### Bewust niet in deze versie
Geen https-link voor de camera-app (App/Universal Links), geen cloud of relay, geen automatische synchronisatie, geen bewerken van gedeelde plannen door de ontvanger, en geen schermhelderheid omhoog bij het QR-scherm (dat vraagt een extra plugin; de QR staat op een witte achtergrond met hoog contrast).

### Handmatige testmatrix (emulators hebben geïsoleerde netwerken; test op echte toestellen)
| Scenario | Android ↔ Android | Android ↔ iOS | iOS ↔ iOS |
|---|---|---|---|
| Gewone wifi | | | |
| Hotspot van de afzender | | | |
| Hotspot van de ontvanger | | | |
| Gastennetwerk (client-isolatie): moet netjes falen met uitleg | | | |
| VPN aan op een van beide | | | |
| App naar de achtergrond tijdens overdracht (beide kanten) | | | |
| Grote kluis (veel en grote documenten, limieten) | | | |
| Plan alleen, documenten alleen, beide | | | |
| Nieuwe versie sturen, dezelfde versie, oudere versie | | | |
| Ontvanger zonder kluis / met vergrendelde kluis | | | |
| Biometrie geweigerd, geen biometrie ingesteld (toestelcode) | | | |
| Cameratoestemming geweigerd | | | |
| Verkeerde of verlopen QR, QR twee keer scannen | | | |
Controleer ook: er blijft geen leesbaar bestand achter in de app-map van de ontvanger, de QR-pagina is niet te screenshotten (Android) of verdwijnt in de app-switcher (iOS), en er wordt nergens automatisch gebeld.


## Rampenzender

Per gemeente de FM-frequentie en het DAB+-kanaal van de rampenzender (regionale publieke omroep) en NPO Radio 1.
Alles zit gebundeld in `assets/radio/rampenzenders.json`. Er zijn geen netwerkaanroepen en geen locatie.
Het vernieuwen van de data staat in `tool/README_rampenzenders.md`:
`dart run tool/generate_rampenzenders.dart` en `dart run tool/validate_rampenzenders.dart`.
Alleen gegevens die met officiële of gezaghebbende bronnen zijn te onderbouwen staan erin; per regel staan bronnen en controledatum.
