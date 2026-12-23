# Rijles

Oefenapp voor het theorie-examen auto (rijbewijs B): korte lessen, elke dag een stukje, met een streak.

## Starten

```sh
mise install          # installeert de vastgezette Flutter-versie
mise run dev          # Linux desktop
mise run web          # http://localhost:8080
mise run check        # analyse, vragencontrole en tests
mise run install      # controleert, bouwt de APK en zet hem op je telefoon
```

Alleen bouwen: `mise run apk` (arm64, voor vrijwel elke telefoon van na 2017) of `mise run apk-alles`
(ook oude telefoons en emulators, ruim twee keer zo groot). Het bestand staat daarna in
`build/app/outputs/flutter-apk/app-release.apk`.

Voor Android zijn ook nodig: JDK 17 of nieuwer, de Android SDK met geaccepteerde licenties
(`flutter doctor --android-licenses`) en `adb`. Zet op de telefoon USB-foutopsporing aan.

## Op je telefoon

- **Bijwerken**: zet de nieuwe versie over de oude heen (`mise run install`, of open de APK op je telefoon).
  Verwijder de app niet eerst, want dan is je voortgang weg.
- **Voortgang** staat op het toestel. De app heeft geen internettoegang, maar Android kan de gegevens meenemen in
  de back-up naar je eigen Google-account en ze terugzetten bij opnieuw installeren. Reken daar niet op:
  maak zelf een kopie met exporteren en importeren op het tabblad Profiel.
- **Herinnering**: komt binnen tien minuten na het gekozen tijdstip, of zodra je een telefoon oppakt die al een tijd
  stil lag. Na twee weken zonder de app te openen stoppen de herinneringen vanzelf.

## Eigen sleutel

Android accepteert een update alleen als die met dezelfde sleutel is ondertekend. Zonder eigen sleutel gebruikt
elke release de debugsleutel van deze pc (`~/.android/debug.keystore`), en `mise run apk` meldt dat. Op een andere pc
gebouwde versies passen er dan niet overheen. Een eigen sleutel maken:

```sh
keytool -genkeypair -v -keystore ~/rijles.jks -alias rijles -keyalg RSA -keysize 4096 -validity 10000
```

Zet daarna in `android/key.properties` (staat niet in git):

```properties
storeFile=/home/jij/rijles.jks
storePassword=…
keyAlias=rijles
keyPassword=…
```

Bewaar het `.jks`-bestand en het wachtwoord ook buiten deze pc: zonder die twee kun je nooit meer bijwerken.

**Staat de app al op je telefoon?** Dan weigert Android de eerste versie met de nieuwe sleutel. Eenmalig:
exporteer je voortgang bij Profiel, verwijder de app, installeer de nieuwe versie en importeer je voortgang.

## In het Linux-menu

Na `flutter build linux --release`, vanuit de projectmap:

```sh
sed "s|@BUNDEL@|$PWD/build/linux/x64/release/bundle|" linux/nl.rijles.rijles_app.desktop \
  > ~/.local/share/applications/nl.rijles.rijles_app.desktop
```

## Hoe het werkt

- **Route**: 8 hoofdstukken, gelijk aan de 8 CBR-onderwerpen. De eerste les van elk hoofdstuk is altijd open.
- **Streak**: één les, oefenronde of proefexamen per dag. Elke 7 dagen op rij levert pechhulp op (max. 2), die een
  gemiste dag opvangt.
- **Slim herhalen**: beantwoorde vragen komen terug na 1, 3, 7, 14 en 30 dagen; een fout zet de vraag terug naar
  vandaag.
- **Bordentrainer**: rondes uit `assets/signs/signs.json`.
- **Proefexamen**: 50 vragen, 30 minuten (45 met extra tijd), 44 goed om te slagen.

## Verder lezen

- [Architectuur en afspraken](docs/architectuur.md)
- [Vragen schrijven](docs/vragen-schrijven.md)
- Herkomst van de borden: `assets/signs/SOURCES.md`

## Licentie

De code en de vragen vallen onder de [MIT-licentie](LICENSE). Daarbuiten vallen:

- het lettertype Overpass: SIL Open Font License, zie `assets/fonts/OFL.txt`;
- de borden die niet zelf getekend zijn: publiek domein, CC0 of overgenomen uit het RVV 1990, zie
  `assets/signs/SOURCES.md`.

Rijles is geen officiële uitgave van het CBR. Bij twijfel gelden de wet en de informatie op cbr.nl.
