# GZ beta release checklist (Android)

## One-time setup
1. Install JDK 17 and the Android SDK (easiest: install Android Studio once).
2. Godot: Editor > Editor Settings > Export > Android: set the Java SDK and Android SDK paths.
3. Editor > Manage Export Templates: install the ones matching your exact Godot version.
4. Create a signing key and keep it safe (losing it means no updates to the same app):
   `keytool -genkey -v -keystore gz-release.keystore -alias gz -keyalg RSA -keysize 2048 -validity 10000`
5. Never commit or zip the keystore or its password.

## Debug keystore (needed for plain "debug" exports to a phone)
Run once, then set Editor Settings > Export > Android > Debug Keystore (path, user `androiddebugkey`, password `android`):
`keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android -keystore debug.keystore -storepass android -dname "CN=Android Debug,O=Android,C=US" -validity 9999 -deststoretype pkcs12`

## Preset (export_presets.cfg is already included: "Android Beta")
- Project > Export > Android Beta: set the package unique name (permanent once published), e.g. `com.yourname.gz`.
- Fill in the Release keystore path, user (`gz`) and password. Leave them out of any shared copy of the project.
- Raise version/code by 1 for every build you hand out; version/name is the label testers see.
- arm64-v8a only. Landscape is already set; the icon files are in `icons/`.
- Paste your AdMob ids into data/ads.json only for the production release (test ids are fine for the beta). Plugin: needs Gradle Build on.

## Build and hand out
- APK (quick): Export Project > untick "Export With Debug" > `build/gz-beta.apk`. Send the file; testers allow "install unknown apps". Sign every build with the same key or updates won't install.
- Play internal testing (best): enable Gradle Build, Export Format = AAB, upload in Play Console > Testing > Internal testing, add tester emails. New personal accounts need a closed test with 12 testers for 14 days before production.
- iOS needs a Mac and a $99 Apple Developer account (TestFlight). Do Android first.

## Before sending
- [ ] Played a full day+night on a real phone (touch controls, HUD layout, fps on a cheap device)
- [ ] Bug report link given to testers
- [ ] Told testers: no saves yet, no skills yet, ads are test ads
- [ ] version/code bumped

## Android notes (checked in code)
- Sprites, sounds and data load through ResourceLoader / res://data, which export correctly (data/* and sounds/* are in the preset's include filter).
- Mods live in user://mods (app storage), saves/settings in user://settings.cfg.
- Touch: every on-screen control accepts touch; lists scroll by finger drag (scripts/touch_scroll.gd).
- Orientation is sensor-landscape (either landscape direction).
