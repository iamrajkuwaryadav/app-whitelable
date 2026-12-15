# Bullion trading app: white-label POC

A Flutter bullion trading app (dashboard with live mock rates, buy and sell
orders, reports) built so that **one codebase can ship as 100+ branded client
apps**. Each client gets its own app name, package ID, logo, launcher icon,
splash, colour theme and AWS JSON config, and its own Play Store listing.

- **Mobile Studio (no laptop needed):** https://iamrajkuwaryadav.github.io/app-whitelable/
- **Built APKs:** [Releases](https://github.com/iamrajkuwaryadav/app-whitelable/releases)
- **Detailed guide:** [WHITELABEL.md](WHITELABEL.md)

> **Status:** demo-ready POC. Android APKs build on GitHub and install on
> phones. Play Store publishing still needs the steps in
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
    F -- link / QR --> G[Phone install]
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
6. When it shows ✅, tap **Install**, then open the link or QR on the phone and
   allow "Install unknown apps".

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
| **Signing** | One shared demo debug key | A release/upload key per client (or one upload key with Play App Signing), kept in AWS Secrets Manager or S3+KMS. GitHub allows only 100 secrets per repo, which is not enough for 100 clients × 2. | Dev + owner |
| **Repo visibility** | Public | **Private.** Client configs and logos must not be public. The free plan gives 2000 Action minutes/month (one full 100-app build is about 300–400 min). Pages on a private repo needs a paid plan, or host the Studio elsewhere. | Owner |
| **Play Store upload** | Not automated | fastlane `supply` lane uploads the AAB to the internal/production track. It needs a **service-account JSON** for each client's Play Console. The lanes exist in `android/fastlane` but are untested. | Dev + each client |
| **First listing per app** | — | Done **by hand once per app** in Play Console: create the app, store listing, screenshots, Data Safety, content rating, privacy policy URL. Later updates are automatic. fastlane metadata can fill listing text and screenshots. | Owner/ops |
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
- Their Play Console developer account, plus a service account with release
  rights for our CI
- Privacy policy URL, support phone, email and WhatsApp
- API/AWS endpoint details and the products they trade

---

## Repo map

| Path | What |
|---|---|
| `lib/` | The app (config, theme, mock data, screens) |
| `clients/` | One folder per client, plus `_template` |
| `tool/whitelabel.dart` | CLI: list, new, validate, apply, build, build-all |
| `tool/studio.dart`, `tool/studio.html` | Local Studio (laptop or Wi-Fi) |
| `studio-web/` | Mobile Studio on GitHub Pages |
| `.github/workflows/` | `build-apps.yml` (build and release), `pages.yml` (Studio site) |
| `android/fastlane/` | build, deploy and build_all lanes (Play upload) |
| `ci/demo-debug.keystore` | Shared **demo-only** signing key. Never use it for Play. |
| `WHITELABEL.md` | Detailed guide |
