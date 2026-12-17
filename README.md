# Bullion trading app: white-label POC

A Flutter bullion trading app (dashboard with live mock rates, buy and sell
orders, reports) built so that **one codebase can ship as 100+ branded client
apps**. Each client gets its own app name, package ID, logo, launcher icon,
splash, colour theme and AWS JSON config, and its own Play Store listing.

- **Mobile Studio (no laptop needed):** https://iamrajkuwaryadav.github.io/app-whitelable/
- **Built APKs:** [Releases](https://github.com/iamrajkuwaryadav/app-whitelable/releases)
- **Detailed guide:** [WHITELABEL.md](WHITELABEL.md)
- **Process overview for management (flow diagrams + status email):** [docs/white-label-flow.md](docs/white-label-flow.md)
- **Setup guide, solved problems and FAQ:** [docs/setup-and-faq.md](docs/setup-and-faq.md)

> **Status (17 Dec 2026):** demo-ready POC. Android APKs build on GitHub and
> install on phones. For Play Store: the Studio collects each client's store
> details and checks the Play connection, upload keys exist for all clients
> (dev PC), and fastlane builds signed AABs. The first real Play upload needs
> the app created in Play Console and our service-account key. See
> [Road to production](#road-to-production-100-clients-on-play-store).

---

## How it works

```mermaid
flowchart LR
    A[Mobile Studio<br/>GitHub Pages] -- commit config + logo --> B[(clients/&lt;id&gt;/)]
    C[Local Studio /<br/>whitelabel.dart] -- writes --> B
    B -- "push with [build]<br/>or Build button" --> D[GitHub Actions<br/>build-apps.yml]
    D -- "apply: icons, splash,<br/>package, name" --> E[flutter build]
    E --> F[Release app-&lt;id&gt;<br/>&lt;id&gt;.apk]
    F -- "pages.yml copies it" --> P[Studio site<br/>/apk/&lt;id&gt;.apk]
    P -- "Install button / QR" --> G[Phone install]
    H[(AWS remote config)] -. "theme, features,<br/>prices at runtime" .-> G
```

1. **One codebase** (`lib/`) contains no client names. Everything that differs
   per client is in `clients/<id>/config.json` plus three images.
2. **`tool/whitelabel.dart apply <id>`** copies the client's config and assets
   into the app and generates the launcher icons and splash. It also sets the
   package ID and app name (`android/client.properties`) and signing.
3. **`flutter build`** produces that client's APK or AAB.
4. At runtime the app can **merge a remote JSON** from `aws.remoteConfigUrl`
   (theme, features, products). Most changes therefore don't need a new
   build. Identity fields (name, package) cannot be changed remotely.

### What a client looks like

```
clients/goldline/
  config.json           # name, package, version, theme, features, products, support, aws
  logo.png              # 512×512, in-app logo
  icon.png              # 1024×1024, launcher icon
  icon_foreground.png   # 1024×1024, adaptive icon foreground
  play.json             # Play Store details (Studio → Play tab)
  play/                 # feature-graphic.jpg, screenshot-N.jpg
  signing/              # NOT in git: keystore.jks + key.properties (+ play-service-account.json)
```

Current clients: `goldline`, `silverleaf`, `royalmint`, `kubergold`,
`arihantbullion`. Start new ones from `_template`.

---

## Everyday flows

### A. Make or edit an app from the phone (Mobile Studio)
1. Open the Studio and tap **⚙ Settings**. Paste a **fine-grained GitHub
   token**: only this repo, with *Contents* and *Actions* set to Read and
   write. Tap Save; the connection check should show all ✓.
2. **Apps** tab: tap **+ New app**, or pick an existing one.
3. **Edit** tab: name, package ID, tagline, logo (upload or auto-generated),
   colours (presets, colour pickers, or **{ } Colour JSON** paste), features,
   products, support and AWS.
4. **Preview** tab: check the look.
5. **Save & Build.** The Build tab shows progress (about 2–4 min).
6. When it shows ✅, tap **Install** (in Chrome). The download comes from the
   Studio's own site (`/apk/<id>.apk`), which is ready 1–2 min after the build.
   Allow "Install unknown apps" when asked.

### B. Update an existing app
Change anything, tap **+1** next to **Version code** in the Edit tab, and run
Save & Build. The new APK installs over the old one because
all demo builds use the same key.

### C. Build from the command line (laptop)
```bash
dart run tool/whitelabel.dart new acmegold      # copy _template
dart run tool/whitelabel.dart validate          # check every client
dart run tool/whitelabel.dart build acmegold --apk --arm64
dart run tool/whitelabel.dart build-all         # every client, AAB
```
Or run the local form UI with `dart run tool/studio.dart` (add
`--lan --password <pw>` to use it from a phone on the same Wi-Fi).

### D. Build on GitHub without the Studio
- **Actions → Build white-label apps → Run workflow**, then enter the client
  IDs (`goldline,silverleaf`) and choose `apk` or `aab`.
- Or push a change under `clients/` with **`[build]`** in the commit message.
  Only the changed clients are built.

### E. Clean up
In the Studio: 🗑 on a build deletes the APK release. The **Danger zone** in
the Edit tab deletes the whole app (type the client ID to confirm).
**Clear finished** removes the run history.

### F. Run and test the app code
```bash
dart run tool/whitelabel.dart apply goldline
flutter run
flutter analyze && dart analyze tool && flutter test   # the test boots every client
```

---

## Road to production (100+ clients on Play Store)

What is **done** and what is still **needed**:

| Area | Now (POC) | Needed for production | Who |
|---|---|---|---|
| Single codebase + per-client config | ✅ Done | — | — |
| Branding: name, package, icon, splash, colours | ✅ Done | — | — |
| Script and CI build of many apps | ✅ Done (APK, arm64) | Build **AAB** for Play | Dev |
| Mobile Studio | ✅ Done | Restrict to the team; audit who changed what | Dev |
| **Signing** | Demo key for phone builds. **Upload keys for all 5 clients** made with `whitelabel.dart keygen` (dev PC, git-ignored) | Back them up; for 500 clients store them in S3+KMS (or use one shared upload key) and fetch per build. GitHub allows only 100 secrets per repo. | Dev + owner |
| **Repo visibility** | Public | **Private.** Client configs and logos must not be public. The free plan gives 2000 Action minutes/month (one full 100-app build is about 300–400 min). Pages on a private repo needs a paid plan, or host the Studio elsewhere. | Owner |
| **Play Store upload** | fastlane installed; `build` lane makes signed AABs; `deploy`/`metadata` lanes written; Studio checks the Play connection | **One** service-account JSON for all clients (each client invites its email). First real upload: pilot client on the internal track. | Dev + each client |
| **First listing per app** | Studio Play tab collects listing, graphics and policy answers; `play-metadata` exports them for fastlane | Creating the app, the first AAB and the App content forms stay **manual once per app** (the API can't do them). | Owner/ops |
| **versionCode** | Bumped by hand (+1 button in the Studio) | Auto-increment in CI (e.g. from the run number) so Play never rejects an upload | Dev |
| **Real data** | Mock prices and orders | Connect `lib/data/api_client.dart` to the real bullion/AWS API: login, live rates, orders, KYC | Backend + Dev |
| **Remote config** | Supported in code | Host a per-client JSON on S3/CloudFront and fill `aws.remoteConfigUrl` | Backend |
| **iOS** | Set up, untested | Mac + Apple Developer account per client, fastlane `match` for certificates | Dev + each client |
| Compliance | — | Privacy policy, terms, and the trading/financial-app declarations each client's store listing needs | Owner + clients |

### Suggested order
1. Make the repo private and move the Studio's hosting if needed.
2. Set up signing keys and secret storage, and switch CI to signed **AAB** builds.
3. Automate versionCode.
4. Test the fastlane Play upload on **one** pilot client's internal track.
5. Connect the real API and remote config.
6. Onboard clients in batches: create the Play Console app, add the service
   account, add the client folder, build, upload.
7. iOS, if needed.

### What each new client must provide
- App name, package ID (e.g. `com.clientname.bullion`), logo (PNG, 1024×1024
  for the icon), brand colours (or a colour JSON)
- Their Play Console developer account (organization), with our service-account
  email invited (Studio → Play → Copy invite steps)
- Privacy policy URL, support phone, email and WhatsApp
- API/AWS endpoint details and the products they trade

---

## Play Store deployment automation (fastlane): plan

> **Status (17 Dec):** Ruby + fastlane installed; `build` lane tested (signed
> AAB); listing export, connection check and upload keys done. `deploy` and
> `metadata` lanes are written but not run against Play yet (they need the app
> in Play Console + our service-account key). Still to build: the CI
> `deploy-play.yml`, keys in AWS/S3, auto versionCode.

### The target flow

```mermaid
flowchart LR
    S[Studio / commit] --> W[GitHub Actions<br/>deploy-play.yml]
    W -- OIDC --> AWS[(AWS Secrets Manager<br/>upload keys + Play JSON)]
    AWS --> W
    W --> F[fastlane android deploy<br/>client:x track:internal]
    F -- "whitelabel.dart build<br/>(signed AAB)" --> AAB[app-release.aab]
    F -- "supply<br/>(Play Developer API)" --> P[Google Play<br/>internal → production]
```

For one client, `fastlane android deploy client:<id> track:<track>`:
1. checks for `clients/<id>/signing/keystore.jks` and
   `play-service-account.json`,
2. runs `tool/whitelabel.dart build <id>`, which applies the branding and
   builds a release-signed **AAB**,
3. uploads it with `upload_to_play_store` (`supply`) to the chosen track.

### 0. Collect each client's Play details in the Studio (Play tab)

The Studio's **🚀 Play** tab holds one form per client with everything Play
Console asks for. It shows a progress bar per client and the items still missing.

| Section | Fields | Saved in |
|---|---|---|
| App & version | package name, version name, version code (+1) | `clients/<id>/config.json` |
| Play Console | published from (client's or our account), developer name, owner email, app created ✓, service account invited ✓, first AAB uploaded ✓, track, rollout %, testers | `clients/<id>/play.json` |
| Store listing | language, title (30), short (80) and full (4000) description, category, contact email/phone, website, privacy policy URL, what's new (500) | `clients/<id>/play.json` |
| Graphics | feature graphic (auto-cropped to 1024×500), 2–8 phone screenshots (trimmed to the 2:1 limit); the 512 icon comes from the logo | `clients/<id>/play/*.jpg` |
| Business & policy | legal name, address, GSTIN, licence, login needed, ads, target age, data collected, account deletion URL | `clients/<id>/play.json` |

"Copy common details" copies descriptions and policy answers from another
client and swaps in the app name, which speeds up adding many clients.
**No secrets here**: the repo is public. Keystores, passwords and the
service-account JSON stay on the build machine or in AWS.

**From the Play tab to Play Store:**

```bash
dart run tool/whitelabel.dart play-metadata goldline           # preview, warns about gaps
dart run tool/whitelabel.dart play-metadata goldline --strict  # fail if anything is missing
```
writes `build_wl/<id>/metadata/android/` in fastlane `supply` layout:
`default_language.txt`, `contact_email/phone/website.txt`, and under the
language folder `title.txt`, `short_description.txt`, `full_description.txt`,
`changelogs/<versionCode>.txt`, `images/icon.png` (512, from the client icon),
`images/featureGraphic.jpg` and `images/phoneScreenshots/1.jpg…`. It also
writes `build_wl/<id>/play-console-forms.txt`: the business and policy
answers to type into Play Console → App content (the API cannot fill those).

fastlane uses it automatically:
- `fastlane android deploy client:<id>`: checks the listing first (`--strict`),
  builds the AAB, uploads AAB + listing + "what's new". The track comes from
  `play.json` (`track:` overrides). Production uses `play.json` rollout %
  (`rollout:` overrides). `metadata:false` uploads only the AAB.
- `fastlane android metadata client:<id>`: uploads only the listing.

### 0b. Connect each client's Play Store (Studio → Play → Connect Play Store)

One service account of ours serves **all** clients: each client invites its
email in their own Play Console. No client shares a password or key.

1. One-time (us): Google Cloud project → enable *Google Play Android Developer
   API* → service account → JSON key → repo secret
   **`PLAY_SERVICE_ACCOUNT_JSON`** (Settings → Secrets → Actions).
2. Per client: they create the app, upload the first AAB, then invite our
   service-account email (the Studio's **Copy invite steps / Share** button
   gives them the exact steps and permissions).
3. **Check connection** (one client) or **Check all clients** runs
   `.github/workflows/play-check.yml` → `tool/play_check.py`, which opens and
   deletes a Play "edit" per package (changes nothing). Results:
   `connected`, `app_missing`, `no_access`, `api_disabled`, `bad_key`,
   `not_configured`, `error`, saved to `play-status.json` on the
   **`studio-status`** branch (never main) and shown as badges in the Studio.

### 1. What we need: checklist

**Tools (on the build machine or CI runner)**
| Need | Notes |
|---|---|
| Ruby 3.x + Bundler | Windows: `winget install RubyInstallerTeam.RubyWithDevKit.3.3` (installed on the dev PC: Ruby 3.3.13 in `C:\Ruby33-x64`; fastlane warns it will soon need 3.4). CI: `ruby/setup-ruby@v1`. Set `LANG=en_US.UTF-8` to silence the locale warning. |
| fastlane | `cd android && bundle config set --local path vendor/bundle && bundle install`. Pinned in `android/Gemfile.lock` (fastlane 2.243.0, includes the `x86_64-linux` platform for CI). |
| Android SDK **cmdline-tools** | Needed for AAB builds: without it `flutter build appbundle` fails with "failed to strip debug symbols". Installed in `%LOCALAPPDATA%\Android\Sdk\cmdline-tools\latest`. |
| Flutter 3.47, Java 17 | Same as the current build. |
| `keytool` | Ships with Java. Used to create upload keys. |

**Accounts and access**
| Need | Who | Notes |
|---|---|---|
| Google Play Console developer account **per client** ($25 once) | Client | The client's own Play account. Use an **organization** account (needs a D-U-N-S number), not a personal one: new personal accounts must run a closed test with 12+ testers for 14 days before production. |
| A Google Cloud project (ours) | Us | Enable the **Google Play Android Developer API**. |
| A **service account** + JSON key | Us | Create it in Google Cloud → IAM → Service accounts → Keys → JSON. **One service account can be invited into every client's Play Console**, so one JSON covers all clients. |
| Service account invited into each client's Play Console | Client (admin) | Play Console → *Users and permissions* → Invite the service-account email → **App permissions** for their app: *Release apps to testing tracks*, *Release to production*, *Manage store presence* (for listing upload). |
| AWS account + Secrets Manager | Us | Holds the keys (below). GitHub reads them via OIDC, with no AWS keys stored in GitHub. |

**Per client, before the first automated upload**
| Need | Notes |
|---|---|
| App created in Play Console | **The API cannot create apps.** Create it by hand: name, default language, app/game, free/paid. |
| **Upload key** (`keystore.jks`) | `dart run tool/whitelabel.dart keygen <id>` (or `--all`): runs keytool like Android Studio's *Create new keystore* and writes `clients/<id>/signing/keystore.jks` (PKCS12, alias `upload`, RSA 2048, ~27 years) + `key.properties` with a random password. Never overwrites an existing key. `build` then signs with it automatically. **Back it up**: losing it means asking Google for an upload-key reset. |
| `key.properties` | `storePassword=…`, `keyAlias=upload`, `keyPassword=…`. The format is already read by `tool/whitelabel.dart`. |
| **Play App Signing** | On by default for new apps. Google keeps the real signing key; we only hold the upload key. |
| **First AAB uploaded by hand** | Build it once (`fastlane android build client:<id>`) and upload it in Play Console → Internal testing. The API works only after the package exists in Play. |
| Store listing + policy forms | Short/full description, icon 512², feature graphic 1024×500, 2+ phone screenshots, privacy policy URL, **Data safety**, **content rating**, target audience, ads declaration, **financial features declaration** (trading app). Listing text and images can later be managed by fastlane (step 6). |
| Testers list for internal testing | Email list or Google Group. |

### 2. Where secrets live (AWS Secrets Manager)

```
wl/play-service-account          → JSON key (shared, if one service account is used)
wl/<clientId>/upload-keystore    → base64 of keystore.jks
wl/<clientId>/key-properties     → storePassword / keyAlias / keyPassword text
```
In CI they are written to `clients/<id>/signing/` (git-ignored) just before
the build and deleted afterwards. **Never commit keystores or JSON keys.**
Note: the current GitHub-secrets method (`KEYSTORE_<ID>_B64`) stops working
after 50 clients (100-secret limit). That is why the keys go to AWS.

### 3. Local first run (one pilot client)
```bash
dart run tool/whitelabel.dart keygen goldline   # done: upload key in clients/goldline/signing/
cd android
bundle config set --local path vendor/bundle && bundle install   # done on the dev PC
# put play-service-account.json in clients/goldline/signing/
bundle exec fastlane android build  client:goldline             # done: signed AAB in build_wl/goldline/
bundle exec fastlane run validate_play_store_json_key json_key:../clients/goldline/signing/play-service-account.json
bundle exec fastlane android deploy client:goldline track:internal
```
Success means the build appears in Play Console → Internal testing (as a
**draft**; the Fastfile uses `release_status: draft` for non-production tracks).

### 4. CI workflow to add: `.github/workflows/deploy-play.yml`
- Trigger: `workflow_dispatch` with inputs `clients` (comma list or `all`)
  and `track` (`internal` | `alpha` | `beta` | `production`). Optional
  `rollout` (e.g. `0.1` for a 10% staged rollout).
- Permissions: `id-token: write` (AWS OIDC), `contents: read`.
- Steps per client (matrix, `max-parallel` about 10):
  1. checkout, setup-java 17, flutter-action 3.47, `ruby/setup-ruby` with
     `bundler-cache: true`, `working-directory: android`
  2. `aws-actions/configure-aws-credentials` (role ARN from a repo variable)
  3. fetch the 3 secrets, then write `clients/<id>/signing/*`
  4. `bundle exec fastlane android deploy client:<id> track:<track>`
  5. always: delete `clients/<id>/signing/`
- Protect production with a GitHub **Environment** `play-production` that
  needs manual approval.
- Add a button "Publish to Play (internal)" to the Mobile Studio, the same way
  the Build button dispatches `build-apps.yml`.

### 5. Code changes still to make (tomorrow's tasks)
1. **Auto versionCode:** in the `deploy` lane, read the highest code already in
   Play with `google_play_track_version_codes` across all tracks, add 1, and
   pass it to the build. This needs a new `--build-number <n>` option in
   `tool/whitelabel.dart build` that overrides the config value.
2. ~~Release notes~~ **done**: "What's new" in the Play tab → `changelogs/<versionCode>.txt`.
3. ~~Staged rollout~~ **done** (`rollout`). Still to add: a `promote` lane
   (`track_promote_to`) to move internal → production without rebuilding.
4. **`deploy_all` lane:** deploy many clients and continue past failures
   (same pattern as `build_all`), then print a summary.
5. ~~Store listing as code~~ **done**: Play tab → `play.json` →
   `whitelabel.dart play-metadata` → `supply`.
6. **Target SDK:** confirm that the app's `targetSdk` meets Play's current
   minimum before the first upload.
7. ~~Commit `android/Gemfile.lock`~~ **done**. Add `clients/*/signing/` checks to CI so a
   key can never be committed.

### 6. Track and release strategy
| Track | Used for | Who sees it |
|---|---|---|
| `internal` | Every automated build | Up to 100 testers, available in minutes, no review |
| `alpha` (closed) | Client UAT | The client's testers |
| `production` | Live | Everyone. Google review takes hours to days. Use a staged rollout (10% → 50% → 100%). |

### 7. Common errors
| Error | Fix |
|---|---|
| `Package not found: com.x.y` | The app isn't created in Play yet, or the first AAB wasn't uploaded by hand |
| `The caller does not have permission` | Service account not invited in that client's Play Console, or missing the release permission |
| `Version code N has already been used` | Bump versionCode (task 5.1 fixes this for good) |
| `You uploaded an APK or Android App Bundle that was signed in debug mode` | `clients/<id>/signing/` missing in that run, so whitelabel.dart fell back to the demo key |
| `The Android App Bundle was signed with the wrong key` | Wrong upload key for that app; check the AWS secret for that client |
| `Only releases with status draft may be created on draft app` | The app isn't fully set up/published yet. Keep `release_status: draft` until the first manual release goes live. |
| `failed to strip debug symbols` (AAB build) | Install Android SDK cmdline-tools |
| More (APK download stuck, Pages deploy, HTTP 500…) | See [docs/setup-and-faq.md](docs/setup-and-faq.md#2-problems-we-hit-and-how-they-were-solved) |

---

## Repo map

| Path | What |
|---|---|
| `lib/` | The app (config, theme, mock data, screens) |
| `clients/` | One folder per client, plus `_template` |
| `tool/whitelabel.dart` | CLI: list, new, validate, apply, build, build-all, keygen, play-metadata |
| `tool/play_check.py` | Play connection check (run by `play-check.yml`) |
| `tool/studio.dart`, `tool/studio.html` | Local Studio (laptop or Wi-Fi) |
| `studio-web/` | Mobile Studio on GitHub Pages |
| `.github/workflows/` | `build-apps.yml` (build and release), `pages.yml` (Studio site + APK copies), `play-check.yml` (Play connection check → `studio-status` branch) |
| `android/fastlane/` | build, deploy, metadata and build_all lanes (Play upload); `Gemfile.lock` pins fastlane |
| `ci/demo-debug.keystore` | Shared **demo-only** signing key. Never use it for Play. |
| `WHITELABEL.md` | Detailed guide |
| `docs/white-label-flow.md` | Process overview for management |
| `docs/setup-and-faq.md` | Setup guides, solved problems, FAQ |
