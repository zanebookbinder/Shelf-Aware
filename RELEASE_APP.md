# Releasing ShelfAware to the App Store

This takes you from "runs on my phone via Xcode" to "live on the App Store."
Realistic timeline: a few focused days of prep, then 1–3 days of Apple review.

It assumes the current state: a working app signed under a **free Personal
Team** (`XFNCN2MARQ`), XcodeGen-managed (`project.yml`), bundle ID
`com.zanebookbinder.shelfaware`, talking to the live AWS backend.

---

## Phase 0 — Blockers to fix before anything else

These will stop a submission cold. Knock them out first.

| Blocker | Current state | Needed |
|---|---|---|
| **Apple Developer Program** | Free Personal Team only | Paid membership ($99/yr) — Personal Teams cannot publish |
| **App icon** | ❌ No asset catalog exists at all (blank icon on device) | A full `AppIcon` set, 1024×1024 source |
| **Privacy policy URL** | None | A hosted page (App Store requires it for apps that collect data) |
| **App privacy "nutrition labels"** | None | Declared in App Store Connect |
| **Privacy manifest** | None | `PrivacyInfo.xcprivacy` in the bundle |
| **Encryption compliance** | Not declared | `ITSAppUsesNonExemptEncryption` in Info.plist |

Everything below walks through each of these.

---

## Phase 1 — Enroll in the Apple Developer Program

1. Go to <https://developer.apple.com/programs/enroll/> and enroll with the
   Apple ID you want to own the app (`zane.bookbinder@gmail.com`).
2. **Individual vs. Organization**: Individual is fine and fast (your legal
   name shows as the "seller"). Organization requires a D-U-N-S number and
   shows a company name — only needed if you want the app under a business.
3. Cost: **$99/year**. Approval is usually hours to ~2 days.
4. Once approved, you'll have a **Team ID** (10 chars, *different* from the
   free Personal Team `XFNCN2MARQ`). Note it — it replaces the team in
   `project.yml`.

---

## Phase 2 — Register the App ID and create the app record

1. **App Store Connect** (<https://appstoreconnect.apple.com>) → **Apps** → **+**
   → **New App**.
2. Fill in:
   - **Platform**: iOS
   - **Name**: the public app name (must be globally unique on the App Store —
     "ShelfAware" may be taken; have a backup like "ShelfAware: Book Scanner")
   - **Primary language**: English (U.S.)
   - **Bundle ID**: select `com.zanebookbinder.shelfaware`. If it's not listed,
     first register it under **Certificates, Identifiers & Profiles** →
     **Identifiers** → **+** → App ID → explicit, `com.zanebookbinder.shelfaware`.
   - **SKU**: any internal string, e.g. `shelfaware-001`
3. This creates the placeholder you'll later attach a build and metadata to.

---

## Phase 3 — Production signing

Right now `project.yml` pins the free Personal Team. Update it to the paid team.

1. Edit `project.yml`:
   ```yaml
   settings:
     base:
       ...
       DEVELOPMENT_TEAM: <YOUR_PAID_TEAM_ID>   # replaces XFNCN2MARQ
       CODE_SIGN_STYLE: Automatic
   ```
2. Regenerate and open:
   ```sh
   xcodegen generate --spec project.yml --project .
   open ShelfAware.xcodeproj
   ```
3. In Xcode → target **ShelfAware** → **Signing & Capabilities**: confirm your
   paid team is selected and "Automatically manage signing" is on. Xcode will
   create the **Distribution** certificate and **App Store** provisioning
   profile automatically the first time you archive.

> Keep `OTHER_SWIFT_FLAGS: "-DDEBUG"` **out** of the Release config (it's only
> on `base` today — verify it isn't leaking into Release, or the app ships in
> debug mode). Consider removing it from `base` and adding it only under the
> Debug config.

---

## Phase 4 — App icon (currently missing)

The project references `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon` but **no
asset catalog exists**, so the app has the blank default icon. You must add one.

1. Design a **1024×1024 px** PNG icon (no transparency, no rounded corners —
   Apple rounds it). The three-spine logo from `LogoView` is a natural basis.
2. In Xcode: **File → New → File → Asset Catalog**, name it `Assets`, save into
   the `ShelfAware/` folder.
3. In the catalog, **+ → iOS → App Icons & Launch Images → New iOS App Icon**,
   name it `AppIcon`. Drag the 1024×1024 in (single-size "Any Appearance" is
   accepted by modern Xcode).
4. Because this is XcodeGen, the new `Assets.xcassets` will be picked up under
   the existing `sources:` path automatically on the next
   `xcodegen generate` — verify it's bundled after generating.
5. While here, add a **launch screen background color**: the Info.plist already
   references `UIColorName: "LaunchBackground"`, which currently resolves to
   nothing. Add a color set named `LaunchBackground` to the catalog (your cream
   `#F5F0E8` for light, the dark `#1B1813` for dark) so the launch screen isn't
   black.

---

## Phase 5 — Privacy & compliance (the part Apple scrutinizes for this app)

ShelfAware photographs users' homes and sends those images to your backend
(then to Anthropic). Apple will look closely. Get this right.

### 5a. Encryption export compliance

Add to `ShelfAware/Info.plist` (under `properties:` in `project.yml`, or
directly):
```xml
<key>ITSAppUsesNonExemptEncryption</key>
<false/>
```
The app only uses standard HTTPS + HMAC (exempt encryption), so `false` is
correct and spares you uploading compliance docs on every build.

### 5b. Privacy manifest

Create `ShelfAware/PrivacyInfo.xcprivacy` and add it to the target's resources.
Minimum honest manifest for this app:
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>NSPrivacyTracking</key>
  <false/>
  <key>NSPrivacyTrackingDomains</key>
  <array/>
  <key>NSPrivacyCollectedDataTypes</key>
  <array>
    <dict>
      <key>NSPrivacyCollectedDataType</key>
      <string>NSPrivacyCollectedDataTypePhotosorVideos</string>
      <key>NSPrivacyCollectedDataTypeLinked</key>
      <false/>
      <key>NSPrivacyCollectedDataTypeTracking</key>
      <false/>
      <key>NSPrivacyCollectedDataTypePurposes</key>
      <array>
        <string>NSPrivacyCollectedDataTypePurposeAppFunctionality</string>
      </array>
    </dict>
  </array>
  <key>NSPrivacyAccessedAPITypes</key>
  <array>
    <dict>
      <key>NSPrivacyAccessedAPIType</key>
      <string>NSPrivacyAccessedAPICategoryUserDefaults</string>
      <key>NSPrivacyAccessedAPITypeReasons</key>
      <array><string>CA92.1</string></array>
    </dict>
  </array>
</dict>
</plist>
```
(`UserDefaults` reason `CA92.1` covers the device-ID we store in
`BackendClient`. Add a `FileTimestamp`/`DiskSpace` entry only if you later use
those APIs.)

### 5c. App Privacy labels in App Store Connect

App Store Connect → your app → **App Privacy**. Declare honestly:
- **Photos or Videos** → collected → **App Functionality** → *not* linked to
  identity, *not* used for tracking.
- Note in your reviewer notes that **images are not stored** server-side — the
  backend passes them to the model and discards them (true of the current
  Lambda).

### 5d. Privacy policy

Host a privacy policy at a public URL (GitHub Pages works —
`zanebookbinder.github.io` is right there). It must state: what's collected
(shelf photos, anonymous device ID), why (to identify books), who it's shared
with (Anthropic for vision, Google Books / Open Library / Hardcover for
metadata), retention (photos not retained; metadata cached 100 days), and a
contact email. Put the URL in App Store Connect → **App Information**.

---

## Phase 6 — Backend production readiness

The backend is already live, but before public traffic:

1. **AWS Budgets alarm** — confirm it's set (Phase 8 of
   `backend/DEPLOY_INSTRUCTIONS.md`). This is your spend backstop behind the
   1,000-scan/day global cap.
2. **Hardcover token expiry** — the token in SSM auto-expires annually
   (resets Jan 1). Calendar a yearly rotation: regenerate it and
   `aws ssm put-parameter --overwrite --name /shelfaware/hardcover-token`.
3. **App secret** — it ships inside the app bundle (phase-1 auth). Acceptable
   for launch; plan **Apple App Attest** (swap in `backend/src/auth.ts`) before
   the app gets popular. See the security note in `backend/README.md`.
4. **Quotas** — 50 scans/device/day is generous for real users; consider
   lowering to ~10–15 once you see real usage, to blunt a leaked-secret abuser.
5. **Model cost** — currently Opus 4.6 (~4–8¢/scan). Test Haiku 4.5
   (`global.anthropic.claude-haiku-4-5-20251001-v1:0`, ~1¢/scan) on your
   shelves; if accuracy holds, it makes a free tier far cheaper.

---

## Phase 7 — Versioning & deployment target

1. **Deployment target**: currently iOS **18.0**, which excludes a large slice
   of in-use iPhones. SwiftData only needs iOS **17.0** — lowering it (in
   `project.yml`: `deploymentTarget` and `IPHONEOS_DEPLOYMENT_TARGET`) widens
   your audience meaningfully. Test on a 17.x simulator if you change it.
2. **Version / build**: `MARKETING_VERSION` (e.g. `1.0`) is the public version;
   `CURRENT_PROJECT_VERSION` (build number) must increase with **every** upload
   to App Store Connect. They're currently `1.0` / `1`. Bump the build number
   each TestFlight/submission iteration.

---

## Phase 8 — Pre-flight checklist

- [ ] Paid team selected; archive builds with a Distribution cert
- [ ] App icon present and rendering
- [ ] `Secrets.plist` is present locally (it's gitignored — **it must exist at
      archive time** with the production `BACKEND_URL` + `APP_SECRET`, or the
      app can't reach the backend)
- [ ] `ITSAppUsesNonExemptEncryption` set
- [ ] `PrivacyInfo.xcprivacy` in the bundle
- [ ] Release config is NOT building with `-DDEBUG`
- [ ] Tested a full scan end-to-end on a real device against the prod backend

---

## Phase 9 — Archive & upload

1. In Xcode, set the run destination to **Any iOS Device (arm64)** (not a
   simulator).
2. **Product → Archive**. (If "Archive" is greyed out, you're on a simulator
   destination.)
3. When the Organizer opens: **Distribute App → App Store Connect → Upload**.
   Let Xcode manage signing. It uploads to App Store Connect.
4. The build appears under your app → **TestFlight** after ~5–15 min of
   processing (you may get an email about an "ITSAppUsesNonExemptEncryption"
   prompt if you skipped 5a).

> XcodeGen note: never hand-edit the `.xcodeproj` — if you need a capability or
> setting, change `project.yml` and regenerate, otherwise the next
> `xcodegen generate` wipes it.

---

## Phase 10 — TestFlight beta (strongly recommended before public release)

1. App Store Connect → **TestFlight** → your build.
2. Add yourself and friends as **Internal Testers** (up to 100, no review
   needed). For wider beta, **External Testing** groups require a quick review.
3. Install via the **TestFlight** app on device. Builds last **90 days**.
4. Real-world test: bad lighting, huge shelves, no network, airplane mode,
   quota-exceeded (you'll hit the friendly 429 message), small/large phones.
   Watch the backend CloudWatch logs (`evt:"scan"`) while testers use it.

---

## Phase 11 — Store listing & screenshots

In App Store Connect → your app version:

- **Screenshots** (required): at minimum 6.7" (iPhone 15/16 Pro Max) and 6.5".
  Capture real scans on a device or simulator (`xcrun simctl io booted
  screenshot`). Show the scan result list, a book detail page, and Locate on
  Shelf.
- **Promotional text / Description**: what it does, the photo→books flow.
- **Keywords**: e.g. `books,bookshelf,scanner,library,reading,catalog`.
- **Support URL** and **Marketing URL** (GitHub Pages is fine).
- **Category**: Books (primary), Productivity (secondary).
- **Age rating**: fill the questionnaire — ShelfAware is **4+** (no
  objectionable content; books' subject matter doesn't count).
- **App Review Information**: since there's no login, note "No account needed."
  In **Notes**, proactively address the AI/photo angle (see below).

---

## Phase 12 — Submit for review

1. Attach the processed build to the version, complete all metadata, **Add for
   Review → Submit**.
2. **Reviewer notes that head off rejections for this specific app:**
   - "Book metadata and spine identification are AI-generated from the user's
     photo via a server backend; results are best-effort and clearly presented
     as identifications, not authoritative facts."
   - "Shelf photos are sent to the backend for one-time processing and are
     **not stored**; only anonymous metadata is cached."
   - "No user account or login. An anonymous per-install ID is used solely for
     rate limiting."
   - Confirm camera/photo usage strings (already in Info.plist) match behavior.
3. Typical review: **24–72 hours**. If rejected, Apple cites a guideline in
   Resolution Center; reply there or resubmit a fixed build (bump build number).

---

## Phase 13 — Release & after

- Choose **manual** or **automatic** release after approval (manual lets you
  pick the moment).
- **Monitor**: CloudWatch logs + AWS Budgets for cost; Xcode Organizer →
  Crashes for stability. Consider adding Sentry/Crashlytics for detail.
- **Updates**: each new version = bump `MARKETING_VERSION`/build, archive,
  upload, submit. Patch releases follow the same path.
- **Watch your spend** as installs grow — this is the moment a StoreKit
  subscription (gated by scan count) starts to make sense to fund the per-scan
  Bedrock cost.

---

### Quick reference — files this release touches

| File | Change |
|---|---|
| `project.yml` | paid `DEVELOPMENT_TEAM`, `ITSAppUsesNonExemptEncryption`, maybe iOS 17 target, build number |
| `ShelfAware/Assets.xcassets` | **new** — AppIcon + LaunchBackground color |
| `ShelfAware/PrivacyInfo.xcprivacy` | **new** — privacy manifest |
| `ShelfAware/Secrets.plist` | must exist at archive time (gitignored), prod values |
| Hosted privacy policy | **new** — public URL |
