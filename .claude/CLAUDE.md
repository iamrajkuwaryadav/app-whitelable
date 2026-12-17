# Bullion white-label POC: project memory

One Flutter codebase that produces a separate Android app for each bullion client: its own name, package, logo, launcher icon, splash, colour theme and AWS JSON config. The target is 100+ clients, each with its own Play Store listing. The app runs on mock data: dashboard, Buy/Sell (Market/Limit), reports.

The owner writes in Hinglish. Reply in simple Hinglish.

## Layout
- `lib/`: the app. `config/app_config.dart` loads `assets/client/config.json` and deep-merges the remote config from `aws.remoteConfigUrl`; the remote copy cannot change identity fields. `config/app_theme.dart` holds the theme and `BrandColors`. `data/` holds the mock market and `MarketStore`. `ui/` holds the screens. `app_scope.dart` provides the InheritedNotifier.
- `clients/<id>/`: `config.json`, `logo.png`, `icon.png`, `icon_foreground.png`. `_template` is the starting point. Clients: goldline, silverleaf, royalmint, kubergold, arihantbullion (the owner made arihantbullion from the phone Studio).
- `tool/whitelabel.dart`: list, new, validate, apply, build [--apk] [--arm64], build-all, keygen <id>|--all, play-metadata <id> [--strict]. `apply` writes `android/client.properties` (git-ignored) and `ios/Flutter/Client.xcconfig`, then generates the icons and splash (Android only). Builds go to `build_wl/<id>/`.
- `tool/studio.dart` + `tool/studio.html`: the local Studio (LAN mode with a password, share links, QR codes).
- `studio-web/index.html`: the mobile Studio on GitHub Pages, https://iamrajkuwaryadav.github.io/app-whitelable/. It uses the GitHub REST API with a fine-grained PAT kept in the browser's localStorage. It can edit apps, paste a colour JSON, save, save and build, delete an APK, an app or build history, and show an install help/QR modal.
- `.github/workflows/build-apps.yml`: runs on workflow_dispatch, or on a push to main that touches `clients/**` and whose commit message contains `[build]`. Builds an arm64 APK, or an AAB, and publishes it to the release `app-<id>` with the fixed asset name `<id>.apk`. `pages.yml` deploys the Studio; if it fails with "No artifacts named github-pages", re-run it.
- `android/fastlane/`: lanes build, deploy, metadata, build_all. Ruby 3.3 + fastlane installed on the dev PC; `build` tested, deploy/metadata not yet run against Play.
- `tool/play_check.py` + `.github/workflows/play-check.yml`: Play connection check → `play-status.json` on branch `studio-status`.
- Docs: `README.md`, `WHITELABEL.md`, `docs/white-label-flow.md` (management), `docs/setup-and-faq.md` (setup, solved problems, Q&A). Keep the FAQ updated when a new problem is solved or a question answered.
- `ci/demo-debug.keystore` (password android, alias androiddebugkey) is used for every demo build so updates install over each other. **Not for Play Store.**

## Rules
- Keep the code client-agnostic. Anything that differs per client goes in `clients/<id>/config.json` or a feature flag.
- Bump `versionCode` in a client's config before rebuilding it.
- The repo is https://github.com/iamrajkuwaryadav/app-whitelable (public). The owner also commits from the phone Studio, so always `git fetch` and rebase before pushing.
- Never write tokens into files, git config or chat output.
- Checks: `flutter analyze`, `dart analyze tool`, `flutter test` (boots every client).
- Windows: the project is on D: and the pub cache is on C:, so `kotlin.incremental=false` must stay in gradle.properties.

## Status (2026-12-17)
Demo-ready. Phone flow re-verified with a real GitHub build (kubergold vc 3, demo-signed). Upload keys exist for all 5 clients on the dev PC only (owner must back them up). Local builds now use those keys, so they don't install over GitHub-built (demo-key) APKs.
Not tested: the live Studio save/build/delete/Play tab with the owner's token, the first Play upload (needs app in Play Console + PLAY_SERVICE_ACCOUNT_JSON), iOS.

## Production roadmap (needed before 100+ Play Store apps)
1. **Signing:** use a release (upload) key per client, or one upload key shared across apps with Play App Signing. GitHub allows only 100 repo secrets and the current scheme takes 2 per client, so store the keys in AWS Secrets Manager or S3+KMS.
2. **Make the repo private.** Client data is public now. A private repo gets 2000 free Actions min/month (one full 100-app build is about 300–400 min), and Pages on a private repo needs a paid plan.
3. **Play upload:** build AABs and upload them with fastlane `supply`, using a service-account JSON for each client's Play account.
4. The first creation of each app, its store listing, screenshots and Data Safety form are manual in Play Console. Use fastlane metadata to cut that down.
5. **Auto-increment versionCode.**
6. Replace the mock data with the real bullion API/AWS (`lib/data/api_client.dart` is a stub).
7. Test iOS on a Mac.

## Next work (planned for 2026-12-16)
Automate Play Store deployment with fastlane. The full plan and task list are in README.md, section "Play Store deployment automation (fastlane): plan". Start with one pilot client on the internal track.
Per-client Play details are filled in the Studio's Play tab (added 2026-12-16): `clients/<id>/play.json` + `clients/<id>/play/feature-graphic.jpg`, `screenshot-N.jpg`. `dart run tool/whitelabel.dart play-metadata <id> [--strict]` turns them into supply metadata in build_wl/<id>/metadata/android (+ play-console-forms.txt); Fastfile `deploy` uploads AAB + listing, `metadata` uploads the listing only. Ruby 3.3.13 (C:\Ruby33-x64\bin, not on PATH in old shells) + fastlane 2.243.0 via bundler in android/vendor/bundle; `bundle exec fastlane android build client:goldline` works (AAB, debug-signed). Android cmdline-tools installed (AAB builds need it). `whitelabel.dart keygen <id>|--all` makes upload keys (never overwrites). goldline's upload key exists on the dev PC only (clients/goldline/signing/, git-ignored, owner must back it up; SHA-256 A9:27:C4…E3:1C); fastlane build signs with it. deploy/metadata lanes not run yet: need the Play service-account JSON + app created in Play Console. For 500 clients the plan is per-client keys in S3+KMS (or one shared upload key), fetched per build.
Play tab "Connect Play Store" (2026-12-17): one service account for all clients (secret PLAY_SERVICE_ACCOUNT_JSON, not set yet); clients invite its email; play-check.yml + tool/play_check.py write play-status.json to branch studio-status; Studio shows badges. Only not_configured/bad_key paths tested (no real key yet). Owner plans to move everything to the office's private GitHub Enterprise after manager approval.
APK downloads on phones come from the Pages copy `/apk/<id>.apk` (pages.yml copies release APKs after each build) because the GitHub app hijacks github.com links.
