# White-label app: setup guide, solved problems and FAQ

**For:** the developers and ops people who run the white-label system.
**Last updated:** 17 December 2026

This page collects every setup step, every problem we hit and how we fixed
it, and the questions asked during the POC with their answers. For the
overall design see [README.md](../README.md); for the management summary see
[white-label-flow.md](white-label-flow.md).

**Contents**
1. [Setup guides](#1-setup-guides)
2. [Problems we hit and how they were solved](#2-problems-we-hit-and-how-they-were-solved)
3. [Questions and answers](#3-questions-and-answers)
4. [Current status](#4-current-status-17-december-2026)

---

## 1. Setup guides

### 1.1 Developer PC (Windows)

| Tool | How | Check |
|---|---|---|
| Flutter 3.47 | Already installed at `D:\flutter_sdk\flutter` | `flutter doctor` |
| Android SDK + **cmdline-tools** | Android Studio → SDK Manager → SDK Tools → *Android SDK Command-line Tools (latest)*. Without it, AAB builds fail with "failed to strip debug symbols". | `flutter doctor` shows no ✗ for the Android toolchain |
| Java / `keytool` | Comes with Android Studio (`C:\Program Files\Android\Android Studio\jbr`). `whitelabel.dart keygen` finds it there. | — |
| Ruby 3.3 + DevKit | `winget install RubyInstallerTeam.RubyWithDevKit.3.3` → installs to `C:\Ruby33-x64`. Open a **new** terminal afterwards so `ruby` is on PATH. | `ruby -v` |
| fastlane | Inside the project only: `cd android`, `bundle config set --local path vendor/bundle`, `bundle install` (version pinned in `android/Gemfile.lock`: fastlane 2.243.0). Full details in [1.8](#18-ruby-and-fastlane-setup-in-detail) | `bundle exec fastlane lanes` |

Project rule on this PC: the project is on `D:` and the pub cache on `C:`,
so `kotlin.incremental=false` must stay in `android/gradle.properties`.

Optional, to hide fastlane warnings: set `LANG=en_US.UTF-8`,
`FASTLANE_SKIP_UPDATE_CHECK=1`, `FASTLANE_HIDE_CHANGELOG=1`.

### 1.2 GitHub repository (one time)

1. **Pages:** Settings → Pages → Source: **GitHub Actions**. The Studio is then
   served at `https://<owner>.github.io/<repo>/`, together with a copy of
   every APK at `/apk/<client>.apk`.
2. **Workflows** (already in the repo):
   - `build-apps.yml`: builds APK/AAB and publishes it to the release `app-<client>`
   - `pages.yml`: deploys the Studio and the APK copies, and runs again after every build
   - `play-check.yml`: checks the Play connection for each client
3. **Secret for Play (when ready):** Settings → Secrets and variables →
   Actions → New repository secret `PLAY_SERVICE_ACCOUNT_JSON` = the whole
   service-account JSON file. Paste it only there, never in chat or in a file
   in the repo.

### 1.3 Phone (Mobile Studio)

1. Create a **fine-grained token** on GitHub: Settings → Developer settings →
   Fine-grained tokens → *Only select repositories*: this repo. Permissions:
   **Contents: Read and write** and **Actions: Read and write**.
2. Open the Studio on the phone **in Chrome**, tap ⚙, paste the token, then
   tap Connect. Every line of the check should show ✓.
3. The token stays only in that phone's browser. Without a token, the Studio
   is view-only (preview and install), which is fine for a manager.

### 1.4 Google Play: one service account for all clients

**Our side (once):**
1. Google Cloud Console → create a project → APIs & Services → enable
   **Google Play Android Developer API**.
2. IAM & Admin → Service accounts → Create (no roles needed) → Keys →
   Add key → JSON. Keep this file safe.
3. Put it in the GitHub secret `PLAY_SERVICE_ACCOUNT_JSON` (1.2). For local
   fastlane runs, also copy it to `clients/<id>/signing/play-service-account.json`
   (git-ignored).

**Each client's side (once per client):**
1. Create the app in their Play Console (organization account), using the
   package ID from the Studio, e.g. `com.goldline.bullion`.
2. Upload the first signed AAB by hand (Internal testing).
3. Invite our service-account email. The Studio → Play → *Connect Play Store*
   → **Copy invite steps / Share** button gives them the exact text and
   permissions.
4. We tap **Check connection** in the Studio. ✓ Connected means fastlane can
   upload for that client.

### 1.5 Upload keys (app signing)

```bash
dart run tool/whitelabel.dart keygen goldline   # one client
dart run tool/whitelabel.dart keygen --all      # every client that has no key yet
```
- Creates `clients/<id>/signing/keystore.jks` (PKCS12, alias `upload`, RSA
  2048, valid until 2054) and `key.properties` with a random 28-character
  password. This is the same `.jks` Android Studio makes with *Generate Signed
  Bundle → Create new*.
- It **never overwrites** an existing key.
- `clients/*/signing/` is git-ignored. **Back up every signing folder** to a
  password manager or encrypted drive. A lost upload key means asking Google
  for an upload-key reset.
- `build` and fastlane pick the key up automatically. Without a key, builds
  use the shared demo key `ci/demo-debug.keystore`, which is for phone testing
  only and is rejected by Play.

Keys created so far (dev PC only): goldline, arihantbullion, kubergold,
royalmint and silverleaf.

### 1.6 Play Store details per client (Studio → 🚀 Play)

Fill the form for each client: package and version, Play Console status,
store listing, graphics, and business and policy answers. It is saved as
`clients/<id>/play.json` + `clients/<id>/play/*.jpg`. Then:

```bash
dart run tool/whitelabel.dart play-metadata goldline --strict
```
writes the listing in fastlane format to `build_wl/goldline/metadata/android/`,
plus `play-console-forms.txt` with the answers to type into Play Console →
App content (the API cannot fill those forms).

### 1.7 fastlane commands

Run them in the `android/` folder:

```bash
bundle exec fastlane android build    client:goldline              # signed AAB → build_wl/goldline/
bundle exec fastlane android deploy   client:goldline              # AAB + listing → Play (track from play.json)
bundle exec fastlane android deploy   client:goldline track:production rollout:20
bundle exec fastlane android metadata client:goldline              # store listing only
bundle exec fastlane android build_all clients:goldline,silverleaf
```
Testing tracks upload as a **draft** until the app's first release has been
rolled out by hand; after that, add `status:completed`.

### 1.8 Ruby and fastlane setup in detail

**How it is set up:** Ruby is installed on the PC. fastlane is installed
**only inside this project** (`android/`), not globally, so every machine and
the GitHub runner use exactly the same version.

#### Where things are

| What | Where | In git? |
|---|---|---|
| Ruby 3.3.13 + DevKit (MSYS2) | `C:\Ruby33-x64` (its `bin` folder is on the user PATH) | — |
| `Gemfile` (says: we need the `fastlane` gem) | `android/Gemfile` | ✅ yes |
| `Gemfile.lock` (pins fastlane **2.243.0** and its ~104 gems; includes the `x86_64-linux` platform for CI) | `android/Gemfile.lock` | ✅ yes |
| Installed gems | `android/vendor/bundle/` | ❌ no (git-ignored) |
| Bundler setting "gems are in vendor/bundle" | `android/.bundle/config` | ❌ no (git-ignored) |
| Our lanes: `build`, `deploy`, `metadata`, `build_all` | `android/fastlane/Fastfile` | ✅ yes |
| `Appfile` (empty on purpose: the package differs per client and is read from `config.json`) | `android/fastlane/Appfile` | ✅ yes |
| fastlane run reports | `android/fastlane/report.xml`, `android/fastlane/README.md` | ❌ no (git-ignored) |

DevKit is included because some of fastlane's gems compile native code on Windows.

#### Install on a new Windows PC (or the office laptop)

```powershell
# 1. Ruby (once per PC)
winget install RubyInstallerTeam.RubyWithDevKit.3.3
# 2. Close and reopen the terminal (or restart VS Code) so `ruby` is on PATH
ruby -v          # ruby 3.3.13 …
bundle -v        # Bundler 2.5.x

# 3. fastlane, inside the project
cd <project>\android
bundle config set --local path vendor/bundle
bundle install   # installs the exact versions from Gemfile.lock (~5 min the first time)

# 4. Check
bundle exec fastlane lanes   # lists build, deploy, metadata, build_all
```

What was run on the dev PC on 16 Dec 2026, in order:
1. `winget install RubyInstallerTeam.RubyWithDevKit.3.3 --scope user`
2. `bundle config set --local path vendor/bundle`
3. `bundle install`
4. `bundle lock --add-platform x86_64-linux`, so the lock file also works on
   GitHub's Linux runners
5. `bundle exec fastlane android build client:goldline`, which produced a
   signed AAB ✅

#### Running fastlane

Always run it from `android/` and always prefix it with `bundle exec`, which
uses the version pinned in `Gemfile.lock`:

```powershell
cd d:\multitalent_poc\android
bundle exec fastlane lanes
bundle exec fastlane android build client:goldline
```

To keep the output quiet, run these first in the same terminal (optional):
```powershell
$env:LANG='en_US.UTF-8'; $env:LC_ALL='en_US.UTF-8'
$env:FASTLANE_SKIP_UPDATE_CHECK='1'; $env:FASTLANE_HIDE_CHANGELOG='1'; $env:FASTLANE_OPT_OUT_USAGE='1'
```

#### Warnings you can ignore

| Message | Meaning |
|---|---|
| `fastlane requires your locale to be set to UTF-8` | Cosmetic on Windows; set `LANG` as above to hide it |
| `Support for your Ruby version (3.3.13) is going away… 3.4.0 or newer` | Ruby 3.3 still works. Upgrade later (below) |
| `Node.js 20 is deprecated` (in GitHub Actions logs) | GitHub's notice about action versions; no effect on our builds |

#### Upgrading

- **fastlane:** `cd android`, `bundle update fastlane`. Commit the new
  `Gemfile.lock`.
- **Ruby 3.4:** `winget install RubyInstallerTeam.RubyWithDevKit.3.4`, open a
  new terminal, then `cd android` and `bundle install`. Remove the old
  `C:\Ruby33-x64` from PATH if both versions are present.

#### On GitHub Actions or a self-hosted runner (planned `deploy-play.yml`)

```yaml
- uses: ruby/setup-ruby@v1
  with:
    ruby-version: "3.3"
    bundler-cache: true          # runs bundle install and caches vendor/bundle
    working-directory: android
- run: bundle exec fastlane android deploy client:${{ matrix.client }}
  working-directory: android
```
A self-hosted runner (company GitHub) needs Ruby installed once, plus
internet access to rubygems.org for `bundle install`.

#### Troubleshooting

| Problem | Fix |
|---|---|
| `ruby` / `bundle` not recognized | Open a new terminal. Otherwise add `C:\Ruby33-x64\bin` to PATH |
| `Could not find gem 'fastlane'` | You are not in `android/`, or `bundle install` was not run there |
| `fastlane` (without `bundle exec`) not found | Expected: fastlane is not installed globally. Use `bundle exec fastlane …` |
| Native gem fails to build during `bundle install` | Ruby was installed without DevKit. Reinstall the `RubyWithDevKit` package, or run `ridk install` and choose the MSYS2 toolchain |
| `bundle install` fails on the CI runner with a platform error | `Gemfile.lock` lacks the runner's platform: `bundle lock --add-platform x86_64-linux`, then commit |
| AAB build inside fastlane fails with `failed to strip debug symbols` | Android SDK cmdline-tools missing; see 1.1 |

---

## 2. Problems we hit and how they were solved

| # | Problem | Cause | Solution |
|---|---|---|---|
| 1 | APK download on the phone stays at **100% "Downloading…"** and never finishes (Wi-Fi or mobile data) | The phone has the **GitHub app**. It takes over every `github.com` link and opens it in its mini browser (X and ⌄ at the top), which cannot finish an APK download | `pages.yml` copies every APK to the Studio's own site (`…github.io/…/apk/<id>.apk`), which the GitHub app does not intercept. The Install button uses that copy and waits until it matches the latest build (1–2 min after a build). Quick fix on a phone: Settings → Apps → GitHub → Open by default → turn off *Open supported links* |
| 2 | Studio site deploy fails: **"No artifacts named github-pages"** | A GitHub hiccup between the artifact upload and the deploy | `pages.yml` now builds and deploys in separate jobs (GitHub's own pattern) and retries the deploy once. If it still fails, re-run the workflow |
| 3 | Build succeeded, then **"Publish to release" failed with HTTP 500** | GitHub's API had a brief server error | The publish step retries 3 times (10 s, 20 s, 30 s) |
| 4 | `flutter build appbundle` fails: **"failed to strip debug symbols from native libraries"** | Android SDK **cmdline-tools** missing (Flutter uses them to check the AAB) | Install cmdline-tools (1.1). `flutter doctor` must show no ✗ |
| 5 | fastlane: `ruby` not found | Ruby not installed | Install Ruby 3.3 + DevKit with winget (1.1) and open a new terminal |
| 6 | After a local build, `git status` shows many changed icons, splash and `assets/client/` files | `apply` rewrites the workspace for the client being built | Expected. Restore with `git checkout -- android/app/src/main/res assets/client ios/Flutter/Client.xcconfig` |
| 7 | Phone: "App not installed" / package conflict when installing a **locally built** APK over a GitHub-built one | Local builds now use the client's **Play upload key**; GitHub builds use the **demo key**. Android only installs an update signed with the same key | Uninstall the old app first, or install only GitHub-built APKs on test phones |
| 8 | Studio: "token invalid / expired" | Token deleted, expired, or copied with extra characters | ⚙ → paste a new fine-grained token (1.3). The Studio keeps working view-only meanwhile |
| 9 | Push from the PC rejected | Someone committed from the phone Studio in the meantime | `git pull --rebase`, then push again |
| 10 | Kotlin build errors about caches on Windows | Project on `D:` and pub cache on `C:` | Keep `kotlin.incremental=false` in `android/gradle.properties` |
| 11 | Updates did not install over the previous version on phones (early POC) | CI used a new random debug key on every run | All demo builds sign with the fixed `ci/demo-debug.keystore` |
| 12 | Repeated "Downloading…" in WhatsApp, Gmail or Instagram browsers | In-app browsers drop APK downloads | The install popup shows an **Open in Chrome** button when it detects an in-app browser |

---

## 3. Questions and answers

### Is this setup good enough for many builds?
The architecture is right for 100+ clients: one codebase, one folder per
client, scripted and CI builds. It is demo-ready. For Play Store production,
these items were still needed: upload keys, a private repository, the fastlane
upload, automatic version codes, and the real API. Most of the Play items have
now been built; see [Current status](#4-current-status-17-december-2026).

### Can the Studio connect to each client's Play Store? Can we connect many clients?
Yes. We use **one Google service account** for all clients. Each client
invites its email in their own Play Console (*Users and permissions*), so no
client shares a password or key with us. The Studio's *Connect Play Store*
section gives the invite text and a **Check connection** button that shows
✓ Connected / Not invited / App not found per client. It works the same for
5 or 500 clients. A "Login with Google" button was not used, because it
needs a backend server and per-client token storage.

### With 500 clients, do I add 500 secrets one by one?
No.
- **Play access:** one secret in total (`PLAY_SERVICE_ACCOUNT_JSON`).
- **Upload keys**, two options:
  - **A. One shared upload key for all apps.** Google allows this; each app
    still has its own app signing key kept by Google. That makes 3 secrets in
    total, forever. Risk: if it leaks, every app's upload key must be reset
    (users are not affected).
  - **B. A key per client, generated and stored automatically.**
    `keygen --all` creates the keys. For production, a script uploads them to
    AWS (S3 + KMS ≈ USD 1–2/month for 500 keys; Secrets Manager ≈ USD 0.40
    per key per month). The build fetches only that client's key. GitHub
    holds just the AWS access (OIDC role).
- Recommendation: A for the POC and the first clients; B on the company
  GitHub for 500 clients. Either way, nobody adds secrets by hand per client.

### Each client needs its own .jks. How does one codebase handle that?
A `.jks` does not contain a package name; the folder decides which key
belongs to which client. `whitelabel.dart build <id>` reads
`clients/<id>/config.json` (package, name, version) and
`clients/<id>/signing/` (keystore + passwords). It writes them to
`android/client.properties`, and `android/app/build.gradle.kts` signs with
that key. The Gradle code is the same for every client.

### Play Store has two keys. Which one do we keep?
| Key | Made by | Kept by |
|---|---|---|
| App signing key (what users' phones see) | Google, one per app | Google (Play App Signing) |
| Upload key (our `.jks`) | Us (`keygen`) | Us: dev PC now, AWS/S3 later |

A lost upload key can be reset through Google support, and users are not
affected.

### We usually make the keystore in Android Studio. Does the command make the same file?
Yes. Android Studio's *Create new keystore* form runs `keytool` underneath;
`keygen` runs the same `keytool` with the values filled in. The resulting
`.jks` works in Android Studio too (use the password from `key.properties`).
The difference: one command instead of filling the form 500 times, and a
strong random password.

### What do we need from Play Store? (We have an organization account.)
- **Once for the account:** Google Cloud project + Play Developer API +
  service account + JSON key, invited in Play Console.
- **Per app:** create the app; store listing (title 30, short description 80,
  full description 4000, 512 icon, 1024×500 feature graphic, 2+ screenshots,
  contact email); App content forms (privacy policy URL, app access/test
  login, ads, content rating, target audience 18+, Data safety, **financial
  features declaration**); the first AAB by hand.
- With an organization account, the 12-testers/14-days rule for new
  personal accounts does not apply.
- **Caution:** publishing many near-identical apps from **one** developer
  account can trigger Google's spam / repetitive-content policy. The usual
  white-label setup is **each client's own Play account**, which invites our
  service account. A trading app may also need licence or registration proof.

### Why does the APK download show "success" late or not at all?
See problems 1 and 12. Use the Studio's **Install** button in Chrome. After a
new build, the download link is ready in about 1–2 minutes ("Preparing
download link…").

### Does the phone flow still work after adding Play keys?
Yes. Verified on 17 Dec with a real GitHub build of kubergold (version code
3). The phone APK is still signed with the demo key (SHA-256 `2174c329…`), so
updates install over the old app. The Play upload keys exist only on the dev
PC and are not used by GitHub builds.

### Where is fastlane, and how was Ruby set up?
Ruby 3.3.13 (with DevKit) is installed on the PC at `C:\Ruby33-x64` with
winget. fastlane is **not** global: it is installed inside the project in
`android/vendor/bundle/`, with the version pinned by `android/Gemfile.lock`
(fastlane 2.243.0). Our lanes are in `android/fastlane/Fastfile`. Run it as
`cd android` then `bundle exec fastlane …`. Steps for a new machine:
[1.8](#18-ruby-and-fastlane-setup-in-detail).

### Will this work on the company's private GitHub (GitHub Enterprise Server)?
Mostly, yes. See [white-label-flow.md §6](white-label-flow.md#6-running-on-the-companys-internal-github-github-enterprise-server).
Key points:
- A self-hosted runner is needed.
- The runner needs internet access to pub.dev, Maven, **googleapis.com**
  (Play) and AWS.
- Pages or an internal web server is needed for the Studio.
- The Studio needs a "GitHub server URL" setting.
- `play-check.yml` already uses `$GITHUB_SERVER_URL`.
- The secrets must be added again in the company repository.

---

## 4. Current status (17 December 2026)

| Item | Status |
|---|---|
| Phone flow: Studio → build → install (APK via the Studio site) | ✅ Working, verified with a real build |
| Studio Play tab (store details, graphics, readiness bar, copy between clients) | ✅ Live |
| Connect Play Store (invite text, connection check) | ✅ Live; real check waits for `PLAY_SERVICE_ACCOUNT_JSON` |
| `play-metadata` (listing in fastlane format + Play Console form answers) | ✅ Tested |
| Ruby 3.3 + fastlane 2.243 on the dev PC | ✅ Installed; `fastlane android build` works |
| Upload keys for all 5 clients | ✅ Created on the dev PC; **backup pending** |
| Signed AAB for goldline (signer checked) | ✅ |
| First upload to Play (`deploy` / `metadata` lanes) | ⏳ Needs: app created in Play Console + service-account key |
| Keys in AWS/S3 + `deploy-play.yml` CI workflow | ⏳ Planned (company GitHub) |
| Automatic version code, `promote` and `deploy_all` lanes | ⏳ Planned |
| Real bullion API, iOS | ⏳ Later |
