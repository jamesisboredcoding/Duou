# Duou app

The Flutter app for [Duou](../README.md). It talks to your Duou server; see the main README to set that up.

```sh
./dev.sh               # run on the plugged-in phone, hot reload on every save
./dev.sh apk           # release APK, copied to the phone's Download folder
./dev.sh apk debug     # debug APK for phones that block USB installs, then ./dev.sh attach
DUOU_API=https://duou.yourdomain.com ./dev.sh apk   # reach the server through a tunnel instead of USB
```

`flutter analyze` and `flutter test` check it. Tests run against `test/fake_api.dart`, never a real server.
