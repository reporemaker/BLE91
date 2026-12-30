# App

The companion app for Android and macOS, written in Flutter. It was built and tested with Flutter 3.44. The iOS files are included, but no iOS version has been released.

```sh
cd app
flutter pub get
flutter analyze
flutter test
```

| Script | What it does |
|---|---|
| `scripts/run-macos.sh` | Runs the app on a Mac |
| `scripts/install-android.sh` | Builds the APK and installs it on a connected phone. `--apk-only` only builds it |
| `scripts/make-keystore.sh` | Creates your own Android signing key (once) |

The texts are in `lib/l10n/*.arb`. `python3 tool/l10n.py` compares them with the reference screens.

Without your own key, `install-android.sh` signs the APK with Flutter's debug key. That is enough for a test on your own phone. Do not publish such an APK.

An APK signed with your own key does not install over the published one. Uninstall the published app first.
