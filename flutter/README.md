# sctv-dl Flutter Client (`com.sctv.dl.flutter`)

Direct-to-upstream iOS and Android client for Sichuan TV (SCTV) broadcast archives. Uses an independent application ID (`com.sctv.dl.flutter`) so it can be installed side by side with the native Android client (`com.sctv.dl`).

For full architecture details, platform bridges, database schemas, and testing strategy, see [`../docs/flutter.md`](../docs/flutter.md) and [`../docs/upstream-and-domain.md`](../docs/upstream-and-domain.md).

## Common Commands

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```
