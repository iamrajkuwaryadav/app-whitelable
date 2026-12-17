# White-Label Bullion App: Process Overview

**Prepared for:** Management review
**Date:** 17 December 2026
**Status:** Demo-ready. Play Store automation in progress: listing, connection check, upload keys and signed AAB build are done; the first Play upload is next.
**See also:** [Setup guide, solved problems and FAQ](setup-and-faq.md)

## Summary

We maintain **one Flutter codebase** that produces a **separate, fully branded Android app for each client**. Each client gets its own app name, package ID, logo, launcher icon, splash screen, colour theme and AWS configuration. The code contains no client-specific logic: everything that differs between clients lives in a single settings folder per client.

Today a new client's demo app is ready in a few minutes. Publishing 100+ apps to the Google Play Store still requires release signing, a private repository and automated upload, which are described below.

| Metric | Value |
|---|---|
| Shared codebase | 1 (no client names in code) |
| Clients configured | 5 (goldline, silverleaf, royalmint, kubergold, arihantbullion) |
| Build time per app | 2–4 minutes on GitHub, can be started from a phone |
| App size | About 17–18 MB (arm64 APK) |

---

## 1. Current flow (working today)

```mermaid
flowchart LR
    A["Mobile Studio<br/>name, logo, colours"] -- saves --> B[("Client folder<br/>config + 3 images")]
    C["Laptop CLI<br/>same steps, scripted"] -- writes --> B
    B -- "Save & Build" --> D["GitHub Actions<br/>applies branding"]
    D -- "icons, splash,<br/>package ID" --> E["Flutter build<br/>arm64 APK"]
    E -- release --> F["Client's phone<br/>install by link / QR"]
    G[("AWS remote config<br/>per-client JSON")] -. "theme, features,<br/>prices at runtime" .-> F
```

1. A team member enters the client's name, logo and colours in the **Mobile Studio**, a web page that also works on a phone.
2. The Studio saves the client's settings folder to the repository.
3. **GitHub Actions** applies the branding (app name, package ID, launcher icon, splash) and builds the APK.
4. The APK is shared with the client through an install link or QR code.
5. The installed app can load a **remote configuration from AWS**, so theme and feature changes do not always need a new build. The app name and package ID can never be changed remotely.

---

## 2. Required flow (for the Play Store)

New components are marked **(new)**.

```mermaid
flowchart LR
    A["Studio + Play tab<br/>branding + store listing"] -- saves --> B[("Client folder<br/>config + play.json")]
    B -- Publish --> W["Deploy workflow (new)<br/>GitHub Actions"]
    S[("AWS Secrets Manager (new)<br/>upload keys, Play key")] -- "keys via OIDC" --> W
    W -- runs --> F["fastlane deploy (new)<br/>signed AAB + listing"]
    F -- uploads --> P["Google Play<br/>internal testing"]
    P -- "promote after<br/>manual approval" --> R["Production<br/>staged rollout %"]
    M["Once per client, by hand:<br/>create app in Play Console,<br/>invite our service account,<br/>first AAB upload,<br/>Data Safety + content rating"] -.-> P
```

- **Signing keys** move to AWS Secrets Manager. GitHub allows only 100 repository secrets, which covers only 50 clients at two secrets each.
- A new **deploy workflow** retrieves the keys securely and runs **fastlane**.
- fastlane builds a **signed AAB** and uploads it, together with the store listing, to Play's **internal testing** track.
- A release moves to **production** only after manual approval, with a staged rollout percentage.
- Google's API cannot create a new app, so the **first setup of each client in Play Console is manual**. After that, every update for every client is automated.

---

## 3. How we convert the app for a new client

| # | Step | Owner | Time |
|---|---|---|---|
| 1 | **Collect the client's details:** app name, package ID (e.g. `com.clientname.bullion`), logo, brand colours, support phone, email and WhatsApp, privacy policy URL, API details and products traded. | Client | — |
| 2 | **Create the client in the Studio** from the template. Fill in branding, colours (or paste a colour JSON), features and products. Check the Preview tab. | Us | Minutes |
| 3 | **Save & Build.** GitHub applies the branding and builds the APK. | Automatic | 2–4 min |
| 4 | **Client reviews the demo** via the install link or QR. For changes, repeat step 2 with the version code increased by one; the update installs over the previous app. | Client | — |
| 5 | **Complete the Play tab:** store title, descriptions, screenshots, feature graphic and policy answers. Details can be copied from an existing client. | Us | Ready |
| 6 | **One-time Play Console setup:** the client creates the app and invites our service account; we upload the first AAB and complete Data Safety and content rating. | Client + us | Once |
| 7 | **Publish:** fastlane builds the signed AAB and uploads it with the listing to internal testing; it is promoted to production after approval. | Automatic | To be built |

Steps 1–4 work today. Steps 5–7 are the Play Store work currently in progress.

---

## 4. Done vs. still needed

| Area | Status | Notes |
|---|---|---|
| Single codebase with per-client configuration | ✅ Done | |
| Branding: name, package, icon, splash, colours | ✅ Done | |
| GitHub build of one or many clients | ✅ Done | arm64 APK; AAB option available |
| Mobile Studio: create, edit, build, delete, install QR | ✅ Done | |
| Play tab and store-listing export for fastlane | ✅ Done | |
| Connect Play Store: one service account for all clients, connection check | ✅ Done | Real check waits for our service-account key |
| Upload (signing) keys for every client | ✅ Done (dev PC) | Made by one command; backup pending; move to AWS/S3 for production |
| fastlane installed, signed AAB build | ✅ Done | Tested with goldline |
| Phone flow re-verified after the Play changes | ✅ Done | Real GitHub build, 17 Dec |
| Remote configuration from AWS at runtime | ✅ Done in code | Per-client JSON not hosted yet |
| Signing keys stored in AWS (S3+KMS or Secrets Manager) | ⏳ Needed | No per-client secrets by hand, even for 500 clients |
| Private repository | ⏳ Needed | Client data is currently public; the company GitHub solves this |
| First upload to Play with fastlane | ⏳ Needed | Needs the app created in Play Console + service-account key |
| Automatic version code | ⏳ Needed | |
| Real bullion API in place of mock data | ⏳ Needed | |
| iOS build and test on a Mac | Later | |

---

## 5. Decisions needed from management

1. **Make the repository private.** The free plan includes 2,000 build minutes per month; a full 100-app build takes about 300–400 minutes. GitHub Pages on a private repository requires a paid plan, or the Studio must be hosted elsewhere.
2. **AWS access** (S3 + KMS, or Secrets Manager) to store each client's upload key and our Play service-account key. With 500 clients nobody adds keys by hand: a script creates and stores them.
3. **Client Play accounts:** each client opens its own Play Console **organization** account (USD 25 one-time, requires a D-U-N-S number). New personal accounts must run a 14-day closed test with at least 12 testers before going to production.
4. **One pilot client** for the first upload to the internal testing track.

---

## 6. Running on the company's internal GitHub (GitHub Enterprise Server)

The company hosts GitHub on its own network (GitHub Enterprise Server, "GHES"). Most of the system works there unchanged. The parts that depend on GitHub's public cloud need the changes below.

### 6.1 Target setup on the company network

```mermaid
flowchart LR
    ST["Studio<br/>internal web server<br/>or Local Studio"] -- "REST API<br/>https://HOST/api/v3" --> GH[("Company GitHub<br/>(GHES) repo")]
    GH -- "job" --> RN["Self-hosted runner (new)<br/>Linux: Java 17,<br/>Android SDK, Flutter"]
    RN -- "packages via<br/>internet / proxy" --> NET["pub.dev, Maven"]
    RN -- "APK" --> REL["GHES Release<br/>internal link"]
    REL -- "office Wi-Fi / VPN" --> PH["Test phones"]
    RN -- "AWS role / keys" --> AWS[("AWS Secrets Manager")]
    RN -- "fastlane upload<br/>(internet)" --> GP["Google Play"]
```

### 6.2 What works without changes

| Component | Why it works |
|---|---|
| App code (`lib/`) and client folders (`clients/<id>/`) | Plain git and Flutter; no dependency on github.com |
| `tool/whitelabel.dart` (new, validate, apply, build, build-all, play-metadata) | Runs on any machine with Flutter |
| Local Studio (`dart run tool/studio.dart --lan --password <pw>`) | Runs on a laptop and is reachable from phones on the office Wi-Fi |
| This document | GHES renders Markdown and Mermaid diagrams (recent GHES versions) |
| Repository privacy | A GHES repository is internal by default, which resolves the "make the repo private" item |
| Build cost | Self-hosted runners do not use paid GitHub Actions minutes |

### 6.3 What must change

| Component | Today | On the company network | Work needed |
|---|---|---|---|
| Mobile Studio API address | Fixed to `https://api.github.com` | `https://<company-github-host>/api/v3` | Code change: add a "GitHub server URL" field in Studio Settings |
| Studio hosting | GitHub Pages on github.io | GHES Pages (if the admin enables it) or any internal web server | Admin setting, or copy `studio-web/index.html` to an internal server |
| Build machine | GitHub cloud runner (`runs-on: ubuntu-latest`) | Not available on GHES | Register a **self-hosted Linux runner** and change `runs-on` to `[self-hosted, linux]` |
| Actions used in workflows (`actions/checkout`, `actions/setup-java`, `subosito/flutter-action`, Pages actions) | Downloaded from github.com | Must be available on GHES | Admin enables **GitHub Connect** or syncs the actions with the `actions-sync` tool; alternatively pre-install Flutter and Java on the runner |
| Package downloads during build | Direct internet | Runner needs outbound access | Allow pub.dev, Maven/Google repositories and Flutter downloads, directly or through the company proxy |
| APK download links | Public github.io and github.com links | Internal links only | Phones must be on office Wi-Fi or VPN; external clients receive the APK separately or through Play internal testing. Update the link in `build-apps.yml` to use `$GITHUB_SERVER_URL` |
| AWS login from the workflow | OIDC (planned) | **Does not work**: AWS must reach the GitHub server's OIDC endpoint, which is private | Run the runner on AWS EC2 with an IAM instance role (recommended), or store AWS access keys as runner secrets |
| Play Store upload (fastlane) | Planned | Runner needs internet access to Google Play and AWS | Network rule for `googleapis.com` and AWS endpoints |

### 6.4 Step-by-step migration

1. **Confirm with IT** (see 6.5) that Actions, a runner and internet access are available.
2. **Create the repository** on the company GitHub and push the code:
   ```bash
   git remote add company https://<company-github-host>/<org>/app-whitelable.git
   git push company main
   ```
3. **Set up the self-hosted runner:** a Linux machine (preferably an AWS EC2 instance with an IAM role) with Java 17, Android SDK and Flutter 3.47. Register it under *Repository → Settings → Actions → Runners → New self-hosted runner*.
4. **Update the workflows:** change `runs-on` to `[self-hosted, linux]`, use `$GITHUB_SERVER_URL` for release links, and replace the AWS OIDC step with the runner's IAM role.
5. **Update the Mobile Studio:** add the "GitHub server URL" setting, then host the Studio on GHES Pages or an internal web server. Create a fine-grained (or classic) token on the company GitHub with repository Contents and Actions access.
6. **Pilot build:** build one client (`goldline`) from the Studio and install it on a phone connected to the office Wi-Fi.
7. **Pilot Play upload:** run fastlane for the same client to the Play internal testing track.
8. **Roll out** to the remaining clients in batches.

### 6.5 Questions for the IT / GitHub admin

1. Which GHES version is installed, and are GitHub Actions enabled?
2. Can we register a self-hosted Linux runner (on-premises or on AWS EC2)?
3. Will the runner have internet access, directly or through a proxy, to pub.dev, Maven, Google Play and AWS?
4. Is GitHub Connect enabled (to use public actions), or should we sync the required actions?
5. Is GitHub Pages enabled, or is there an internal web server for the Studio?
6. Can phones on the office Wi-Fi or VPN reach the GHES server to download APKs?

---

## 7. Status email

> **Subject:** White-Label Bullion App: How We Convert One App into Many Client Apps (Status and Next Steps)
>
> Hi,
>
> Please find below a short update on the white-label bullion app.
>
> **Overview**
> One Flutter codebase produces a separate Android app for each client, with its own name, package ID, logo, launcher icon, splash screen, colours and AWS configuration. There is no client-specific code; each client is defined by a single settings folder.
>
> **How we convert the app for a client today**
> 1. Collect the client's details: app name, package ID, logo, brand colours, support contacts and API details.
> 2. Create the client in our Mobile Studio (a web page that also works on a phone), starting from a template.
> 3. Click Save & Build. GitHub applies the branding and builds the APK in 2–4 minutes.
> 4. Share the install link or QR code with the client for review. Updates are built the same way and install over the previous version.
>
> Theme and feature changes can also be delivered through the remote AWS configuration without a new build.
>
> **Current status**
> The system is demo-ready. Five clients are configured and four apps have been built on GitHub (about 17–18 MB each). The Studio also collects each client's Play Store listing details.
>
> **Remaining work for 100+ apps on the Play Store**
> - Release signing keys for each client, stored in AWS Secrets Manager
> - Making the repository private (client data is currently public)
> - Signed AAB builds uploaded automatically with fastlane (internal track first, production after approval)
> - A one-time manual setup per client in Play Console (app creation, access for our service account, first upload, Data Safety and content rating)
> - Automatic version numbering, integration with the real bullion API, and iOS support at a later stage
>
> **Support required**
> - Approval to make the repository private (Studio hosting may require a paid plan)
> - Access to AWS Secrets Manager for the signing keys
> - Agreement that each client opens its own Play Console organization account (USD 25 one-time)
> - One pilot client for the first Play Store upload
>
> **Company GitHub**
> The system can run on our internal GitHub Enterprise Server. This requires a self-hosted build runner with internet access (for packages, Google Play and AWS), a configurable server address in the Studio, and internal hosting for the Studio. Section 6 of the document lists the steps and the questions for IT.
>
> **Next step**
> A fastlane pilot with one client on the Play internal testing track.
>
> The full process document with flow diagrams is available in the repository: `docs/white-label-flow.md`.
>
> Best regards,
> Rajkuwar Yadav
