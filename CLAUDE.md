# ShelfAware — Claude Code Guide

## What This App Does

ShelfAware is an iOS app that photographs bookshelves and identifies every book on them. The user takes or uploads a photo, the backend sends it to Claude (via AWS Bedrock), and the app returns a ranked list of books with ratings, summaries, genres, and exact shelf locations.

---

## Full Stack Architecture

```
iPhone App (SwiftUI + SwiftData)
    │
    │  HTTPS + HMAC-signed requests
    ▼
AWS Lambda (Function URL — no API Gateway)
    ├── /v1/scan   POST  — sends photo to Bedrock, returns book list
    └── /v1/book   GET   — fetches/enriches metadata for one book
    │
    ├── AWS Bedrock (Claude claude-opus-4-6) — vision scan
    ├── DynamoDB (MetadataCache) — caches book metadata for 100 days
    ├── DynamoDB (RateLimits) — per-device + global daily scan counters
    └── SSM Parameter Store — holds 3 secrets (see below)
```

### iOS App (`ShelfAware/`)

- **SwiftUI + SwiftData** (iOS 18+). Data persists on-device only — no iCloud sync.
- `ScanViewModel` drives the scan flow: image → base64 → POST /v1/scan → parse books → enrich via /v1/book → save Shelf + Books to SwiftData.
- `BackendClient` signs every request: `HMAC-SHA256(appSecret, "{timestamp}.{path}.{sha256hex(body)}")`, sent as `x-sa-signature` header alongside `x-sa-device` (stable per-install UUID) and `x-sa-timestamp`.
- `SecretsManager` reads `Secrets.plist` (gitignored) for `BACKEND_URL` and `APP_SECRET`. **This file must exist locally to build — it is never committed.**
- Book metadata is enriched post-scan via Google Books, Open Library, and Hardcover APIs — all called from the backend, no API keys in the app.
- Color scheme preference stored in `UserDefaults` via `@AppStorage("colorScheme")`. Applied at UIKit window level via `applyColorScheme()` in `ShelfAwareApp.swift` (not SwiftUI `.preferredColorScheme` — sheets don't inherit that reliably).

### Backend (`backend/`)

TypeScript, AWS CDK v2, deployed to `us-east-1`.

| File | Purpose |
|---|---|
| `src/handler.ts` | Lambda entrypoint, routes to scan/book handlers |
| `src/auth.ts` | HMAC request verification, ±5 min timestamp tolerance |
| `src/scan.ts` | Sends image to Bedrock, parses JSON book array from Claude |
| `src/book.ts` | Metadata enrichment: Google Books → Open Library → Hardcover fallback chain |
| `src/ratelimit.ts` | DynamoDB atomic counters: 50 scans/device/day, 1000 scans/day global |
| `src/ssm.ts` | Lazy-cached SSM secret reads |
| `lib/stack.ts` | CDK stack: Lambda + 2 DynamoDB tables + IAM + Function URL |

**SSM secrets** (stored under `/shelfaware/`):
- `/shelfaware/app-secret` — HMAC secret, must match `Secrets.plist`
- `/shelfaware/hardcover-token` — expires annually (Jan 1), rotate with `aws ssm put-parameter --overwrite`
- `/shelfaware/google-books-key` — Google Books API key

**Lambda env vars:** `BEDROCK_MODEL_ID`, `DEVICE_DAILY_SCANS` (50), `GLOBAL_DAILY_SCANS` (1000), `DEVICE_DAILY_LOOKUPS` (300), `CACHE_TTL_DAYS` (100).

---

## How to Deploy

### Backend

```bash
cd backend
npm install
npm run deploy          # cdk deploy — takes ~2 min, outputs the Lambda URL
```

After first deploy, set secrets in SSM:
```bash
aws ssm put-parameter --name /shelfaware/app-secret --value "..." --type SecureString
aws ssm put-parameter --name /shelfaware/hardcover-token --value "..." --type SecureString
aws ssm put-parameter --name /shelfaware/google-books-key --value "..." --type SecureString
```

Update `Secrets.plist` in the iOS project with the new Lambda URL and matching app secret.

### iOS App (device/TestFlight)

```bash
# Regenerate project after any project.yml change
xcodegen --spec project.yml --project .

# Build and install to connected iPhone (must be unlocked)
xcodebuild -project ShelfAware.xcodeproj \
  -scheme ShelfAware \
  -destination 'generic/platform=iOS' \
  -configuration Release \
  -allowProvisioningUpdates \
  build

xcrun devicectl device install app \
  --device <DEVICE_UUID> \
  /path/to/DerivedData/.../ShelfAware.app
```

Find device UUID: `xcrun devicectl list devices`

### iOS App (App Store Archive)

1. Open `ShelfAware.xcodeproj` in Xcode
2. Set destination to "Any iOS Device (arm64)"
3. Product → Archive
4. Organizer → Distribute App → App Store Connect → Upload

**Before archiving:** confirm `Secrets.plist` has prod values, `DEVELOPMENT_TEAM` in `project.yml` is the paid team ID (not `XFNCN2MARQ`), and build number (`CURRENT_PROJECT_VERSION`) is incremented.

---

## Important Notes

### Never commit `Secrets.plist`
It's gitignored. It must exist locally with:
```
BACKEND_URL = https://<lambda-id>.lambda-url.us-east-1.on.aws
APP_SECRET  = <same value as /shelfaware/app-secret in SSM>
```

### XcodeGen — always regenerate after `project.yml` changes
```bash
xcodegen --spec project.yml --project .
```
Never hand-edit `project.pbxproj`. New files/folders added to `ShelfAware/` are picked up automatically on the next `xcodegen` run — this is how `Assets.xcassets` was added.

### Changing the Claude model
Edit `BEDROCK_MODEL_ID` in `lib/stack.ts` and redeploy. The model must be enabled in your AWS account under Bedrock → Model Access (`us-east-1`). Cross-region inference profiles (prefix `us.anthropic.`) route automatically — don't use bare model IDs.

### Scan cost
~4–8¢/scan with Opus. Haiku (`us.anthropic.claude-haiku-4-5-20251001-v1:0`) is ~1¢/scan — worth testing if accuracy is acceptable.

### Rate limits
Enforced server-side in DynamoDB. To change limits, update Lambda env vars in `lib/stack.ts` and redeploy — no app update needed. Current limits: 50 scans/device/day, 1000 global/day.

### Auth security
Current auth is HMAC with a shared secret bundled in the app — keeps casual abusers out but not a determined attacker who extracts the binary. Plan to replace with **Apple App Attest** in `src/auth.ts` before the app gets popular. The interface is designed for this swap.

### Hardcover token rotation
The Hardcover API token expires annually on Jan 1. Rotate with:
```bash
aws ssm put-parameter --name /shelfaware/hardcover-token --value "NEW_TOKEN" --type SecureString --overwrite
```

### AWS budget alert
Set at 15% of $30/month (~$4.50) — update to 50% ($15) via AWS Console or CLI if the threshold triggers too early.
