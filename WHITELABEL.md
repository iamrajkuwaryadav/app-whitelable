# White-label guide: one codebase, 100+ client apps

Every client app (its own Play Store listing, name, icon, splash, colours, AWS
backend) is built from **this one repo**. A client is a folder of data, never a
code branch.

```
clients/
  _template/config.json      ← copied by `new`
  goldline/
    config.json              ← the only required file
    icon.png                 ← optional 1024×1024 launcher icon
    icon_foreground.png      ← optional adaptive-icon foreground (transparent)
    logo.png                 ← optional in-app + splash logo
    signing/                 ← git-ignored: keystore.jks + key.properties
  silverleaf/ …
  royalmint/ …
tool/whitelabel.dart         ← the build script
lib/                         ← the app; reads assets/client/config.json at runtime
```

## Easiest way: White-label Studio (form in the browser)

```bash
dart run tool/studio.dart        # then open http://localhost:8787
```

Pick a client or click **+ New client**. Fill in the app name, package name
and colours (or pick a preset), drop in one logo image, and check the live
phone preview (App / Splash / Icon). Then click **Build APK** (for testing) or
**Build AAB** (for Play Store) and download the result from the same page.
The Studio writes `clients/<id>/` and runs the same script as below, so the
form and the command line always give the same result. It listens only on
this computer (127.0.0.1).

### Building many apps at once
Tick several apps in the sidebar (or **Select all**), choose APK/AAB and
**Script** or **fastlane**, then click **Build N apps**. The apps are queued and
built one at a time (they share Gradle and generated files). Each finished
build gets its own download link. Waiting builds can be cancelled.

## Showing it live: phone install and sharing with others

| Who needs to see it | How |
|---|---|
| Only you on this PC | `dart run tool/studio.dart` → http://localhost:8787 |
| Your phone or manager on the **same Wi-Fi** | `dart run tool/studio.dart --lan --password <secret>` → open the `http://<pc-ip>:8787` it prints |
| Manager **anywhere** (demo) | run the Studio with `--password`, then `cloudflared tunnel --url http://localhost:8787` → share the `https://….trycloudflare.com` URL |
| Always-on for the team | an AWS EC2 / Lightsail Linux box (8 GB RAM) with Flutter + Android SDK, Studio behind the password + HTTPS (Caddy or ALB) |

**Install on the phone:** when a build finishes, click **📱 Install on phone**.
Scan the QR code, download the APK, and allow "Install unknown apps" if asked.
The link needs no login and stops working after 24 hours. The Studio itself
always needs the password once it is reachable from other devices (`--lan`
refuses to start without one).

Windows may ask to allow `dart` through the firewall the first time you use
`--lan`. Allow it on **Private** networks only.

**Demo flow for a manager:** open the Studio URL → change a colour or the logo
(the phone preview updates instantly) → Save → Build APK → scan the QR with a
phone → the app installs with the new branding in about 2 minutes.

## Online on GitHub (demo from a phone, no laptop)

`studio-web/` is a mobile version of the Studio hosted on **GitHub Pages**.
**Save** commits the client folder to the repo, and **Build** starts the
**Build apps** workflow (`.github/workflows/build-apps.yml`) on GitHub Actions.
Each APK is published to the Release `app-<client>`, so it has a fixed link:
`https://github.com/<owner>/<repo>/releases/download/app-<client>/<client>.apk`.
On a phone, the Apps tab shows a green **Install** button for it.

One-time setup:
1. Create a **public** GitHub repo. Public gives free Pages and Actions minutes,
   and APKs download without a login. Only demo data lives in `clients/`.
2. Push this project to it (`main` branch).
3. Repo **Settings → Pages → Source: GitHub Actions**, then re-run "Studio site"
   from the Actions tab if it ran before this was set.
4. **Actions → Build apps → Run workflow** once, so the demo apps already have
   APKs before you show anything.
5. Create a **fine-grained token** for this repo only, with **Contents: Read and
   write** and **Actions: Read and write**. Open
   `https://<owner>.github.io/<repo>/` on your phone → ⚙ → paste the token.
   Without a token (e.g. your manager) the page is view-only: preview + install.

From a PC you can also skip the Studio: commit changes under `clients/` with
**`[build]`** in the commit message and push to `main`. GitHub then builds
exactly the clients that changed.

A cloud build takes about 6–10 minutes. Every CI build signs with
`ci/demo-debug.keystore`, so a new APK installs over the old one on the phone.

## fastlane (Android)

`android/fastlane/Fastfile` has three lanes. Each calls `tool/whitelabel.dart`
to prepare the client, so fastlane, the Studio and the CLI all build the same
way. fastlane's own value is the Google Play upload.

```bash
cd android
bundle install                                            # once (needs Ruby)
bundle exec fastlane android build     client:goldline type:apk
bundle exec fastlane android build_all clients:goldline,silverleaf
bundle exec fastlane android deploy    client:goldline track:internal
```

For `deploy`, each app needs these files in `clients/<id>/signing/`
(git-ignored): `keystore.jks`, `key.properties`, and
`play-service-account.json` (a Google Play API service account with access to
that app). Google requires the **first** release of a new app to be uploaded
by hand in Play Console. After that, fastlane can upload every update.

On Windows, fastlane needs Ruby+DevKit (`choco install ruby`, then
`gem install bundler`). It is most at home on a Linux CI runner
(CodeBuild / GitHub Actions). The Studio detects fastlane automatically and
enables the option when it is found.

## Daily commands

```bash
dart run tool/whitelabel.dart list                       # all clients + versions
dart run tool/whitelabel.dart new acme --name "Acme Gold" --package com.acme.gold --primary "#C9A227"
dart run tool/whitelabel.dart validate                   # check every config
dart run tool/whitelabel.dart apply goldline             # switch workspace, then `flutter run`
dart run tool/whitelabel.dart build goldline             # → build_wl/goldline/goldline-1.0.0+1.aab
dart run tool/whitelabel.dart build-all                  # every client, keeps going on failure
```

## What `apply <id>` does

| Thing | Where it goes | How |
|---|---|---|
| Package / applicationId | `android/client.properties` | read by `android/app/build.gradle.kts` |
| App name (launcher label) | same → `@string/app_name` | Gradle `resValue` |
| Version name / code | `--build-name` / `--build-number` | passed to `flutter build` |
| Release signing key | same | Gradle `signingConfigs.release` |
| Launcher icon (+ adaptive) | `android/.../mipmap-*`, iOS AppIcon | `flutter_launcher_icons` |
| Native splash (+ Android 12) | `android/.../drawable*`, iOS LaunchScreen | `flutter_native_splash` |
| iOS bundle id / display name | `ios/Flutter/Client.xcconfig` | `$(WL_BUNDLE_ID)`, `$(WL_DISPLAY_NAME)` |
| Theme, products, features, AWS | `assets/client/config.json` | `AppConfig.load()` at startup |
| Logo | `assets/client/logo.png` | `BrandLogo` widget |

Missing images are generated from the theme colours, so a new client can go
live on `config.json` alone and get real artwork later.

## Rules that keep the codebase from forking

1. **No `if (clientId == 'x')` in Dart, Gradle or Swift.** If one client needs
   something different, add a **feature flag** (`features.*`) or a config value,
   with a sensible default so the other 99 configs need no change.
2. **Native files are generic.** `build.gradle.kts`, `AndroidManifest.xml`,
   `project.pbxproj` and `Info.plist` read variables; the script writes the
   variables. Never edit them per client.
3. **Generated files are not source.** `android/client.properties`,
   `assets/client/*`, icon/splash resources and `ios/Flutter/Client.xcconfig`
   are overwritten by every `apply`.
4. **Every config is tested.** `flutter test` boots the app once per client
   folder, so a broken config fails CI before it reaches the Play Store.
5. **Secrets never live in git.** Keystores and passwords come from AWS Secrets
   Manager (or S3 + KMS) in CI and are written to `clients/<id>/signing/`.

## Changing things without a release

Set `aws.remoteConfigUrl` to a JSON file on S3/CloudFront. At startup the app
deep-merges it over the bundled config (3 s timeout, silent fallback). Use it
for colours, tagline, feature flags and products. `clientId`, `android` and
`ios` are ignored from remote, so an app's identity can't be changed remotely.

## Scaling to 100+ clients (CI on AWS)

* **Source of truth:** `clients/` in git, or a DynamoDB table / S3 prefix from
  which CI generates the folders before building.
* **Pipeline:** CodeBuild (or GitHub Actions) with a job matrix, one job per
  client: `apply <id>` → `build <id>` → upload the `.aab` to Play with the
  Google Play Developer API (fastlane `supply`).
* **Only rebuild what changed:** a code change rebuilds everyone; a change under
  `clients/<id>/` rebuilds just that client.
* **Versions:** bump `android.versionCode` in each config (or let CI set
  `--build-number` from the run number) because Play rejects repeated codes.
* **Signing:** use Play App Signing; each app gets its own upload key, stored
  as `wl/<id>/keystore` in Secrets Manager.

## Adding a feature for some clients only

```jsonc
// clients/<id>/config.json
"features": { "sell": true, "limitOrders": true, "reports": true, "priceAlerts": true }
```
```dart
if (config.features.isOn('priceAlerts')) ...   // default false for everyone else
```
