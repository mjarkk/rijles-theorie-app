# Rijles

A practice app for the Dutch car theory exam (driving licence B): short lessons, a little every day, with a streak.
The app itself is in Dutch.

![The route with lessons, an answered question about right of way, and the sign trainer](docs/screenshots.png)

## Getting started

```sh
mise install          # installs the pinned Flutter version
mise run dev          # Linux desktop
mise run web          # http://localhost:8080
mise run check        # analysis, question validation and tests
mise run install      # checks, builds the APK and puts it on your phone
```

To only build: `mise run apk` (arm64, for nearly every phone from after 2017) or `mise run apk-alles`
(also old phones and emulators, more than twice the size). The file ends up at
`build/app/outputs/flutter-apk/app-release.apk`.

Android also needs JDK 17 or newer, the Android SDK with accepted licences
(`flutter doctor --android-licenses`) and `adb`. Turn on USB debugging on the phone.

## On your phone

- **Updating**: install the new version over the old one (`mise run install`, or open the APK on your phone).
  Don't uninstall the app first, because that deletes your progress.
- **Progress** is stored on the device. The app has no internet access, but Android may include the data in the
  backup to your own Google account and restore it when you reinstall. Don't rely on that: make your own copy with
  export and import on the Profiel tab.
- **Reminder**: arrives within ten minutes of the chosen time, or as soon as you pick up a phone that has been lying
  still for a while. After two weeks without opening the app, the reminders stop by themselves.

## Your own signing key

Android only accepts an update signed with the same key. Without your own key, every release uses the debug key of
the PC it is built on (`~/.android/debug.keystore`), and `mise run apk` tells you so. Versions built on another PC
then won't install over it. To create your own key:

```sh
keytool -genkeypair -v -keystore ~/rijles.jks -alias rijles -keyalg RSA -keysize 4096 -validity 10000
```

Then put this in `android/key.properties` (not in git):

```properties
storeFile=/home/you/rijles.jks
storePassword=…
keyAlias=rijles
keyPassword=…
```

Keep a copy of the `.jks` file and the password somewhere other than this PC: without both you can never update again.

**Is the app already on your phone?** Then Android refuses the first version signed with the new key. Once only:
export your progress under Profiel, uninstall the app, install the new version and import your progress.

## In the Linux menu

After `flutter build linux --release`, from the project folder:

```sh
sed "s|@BUNDEL@|$PWD/build/linux/x64/release/bundle|" linux/nl.rijles.rijles_app.desktop \
  > ~/.local/share/applications/nl.rijles.rijles_app.desktop
```

## How it works

- **Route**: 8 chapters, matching the 8 CBR topics. The first lesson of each chapter is always open.
- **Streak**: one lesson, practice round or mock exam a day. Every 7 days in a row earns roadside assistance
  ("pechhulp", max. 2), which covers a missed day.
- **Spaced repetition**: answered questions come back after 1, 3, 7, 14 and 30 days; a mistake moves the question
  back to today.
- **Sign trainer**: rounds from `assets/signs/signs.json`.
- **Mock exam**: 50 questions, 30 minutes (45 with extra time), 44 correct to pass.

## Further reading (in Dutch)

- [Architecture and conventions](docs/architectuur.md)
- [Writing questions](docs/vragen-schrijven.md)
- [Where the signs come from](assets/signs/SOURCES.md)

## Licence

The code and the questions are under the [MIT licence](LICENSE). Not covered by it:

- the Overpass font: SIL Open Font License, see `assets/fonts/OFL.txt`;
- the signs that were not drawn for this app: public domain, CC0 or taken from the RVV 1990 (the Dutch traffic
  rules), see `assets/signs/SOURCES.md`.

Rijles is not an official CBR publication. When in doubt, the law and the information on cbr.nl apply.
