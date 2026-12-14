`demo-debug.keystore` is a throw-away **debug** key (password `android`, alias
`androiddebugkey`, the Android defaults) used only by GitHub Actions, so every
CI build of a client has the same signature and a new APK installs over the
old one on a demo phone. It is not a release key: Play Store builds use the
per-client `KEYSTORE_<CLIENT>_B64` secrets instead.
