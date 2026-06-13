# ShelfAware

ShelfAware is an iOS app that turns a photo of a bookshelf into a browsable, ranked catalog of your books. Point your camera at a shelf (or pick a photo from your library), and the app identifies every readable book, looks up rich metadata for each title, surfaces the best ones, and saves the scan to your history. All AI and third-party API calls run through a small AWS backend, so no API keys ship inside the app.

## How it works

1. **Snap or pick a photo** — capture a shelf with the in-app camera (pinch-to-zoom) or choose an existing photo from your library.
2. **AI book detection** — the image is sent to the ShelfAware backend, which calls **Claude via Amazon Bedrock** to read each book — spine-out *or* face-out — returning the title, author, position in the photo, spine/text colors, and Claude's own ranked recommendations.
3. **Metadata enrichment** — the backend looks up each title through a source chain: **Hardcover** (primary: ratings, genres, descriptions, covers, moods, series), **Google Books** (fallback + cover backup), and **Open Library** (gap-fill). Results are cached in DynamoDB so popular books cost one upstream call.
4. **Browse your shelf** — results open to curated **Collections** (Top Picks, Claude's Picks, Quick Reads, Fresh Off the Press, mood rows, Part of a Series) with a switch to a searchable **All Books** list. **Locate on Shelf** highlights any book's exact spot in the photo, snapped to the spine with on-device OCR.
5. **Bookmark** — tap the bookmark on any book to add it to your Bookmarked tab.
6. **History** — every scan is persisted locally with SwiftData, so you can revisit past shelves anytime.

## What it can do

### Scan a shelf
Capture a bookshelf with the in-app camera (with pinch-to-zoom) or pick an
existing photo. ShelfAware reads every legible book — spine-out or face-out —
and identifies the title and author.

<img src="screenshots/scan.png" width="260" alt="Scan tab with Take Photo and Choose from Library options">

### Collections
Each scan opens to curated, horizontally-scrolling collections so the best
books jump out: **Top Picks** (confidence-weighted by rating, with gold/silver/
bronze medals), **Claude's Picks**, **Quick Reads**, **Fresh Off the Press**,
mood rows, and **Part of a Series**. Switch to **All Books** for the full,
searchable, filterable list.

<p>
<img src="screenshots/collections.png" width="260" alt="Collections view with Top Picks and Quick Reads rows">
&nbsp;
<img src="screenshots/all-books.png" width="260" alt="All Books searchable list of detected books">
</p>

### Locate on Shelf
For any book, tap **Locate on Shelf** to see exactly where it sits in your
photo — highlighted with a box (snapped to the spine via on-device OCR), plus a
plain-English location, spine color, and text color. The shelf image is
pinch-to-zoom and pannable.

<img src="screenshots/locate-on-shelf.png" width="260" alt="Locate on Shelf view highlighting a book in the photo">

### Book details
Tap any book for its cover, rating, genres, summary, and links out to Hardcover
and Amazon. Bookmark it from here or from any list.

<img src="screenshots/book-detail.png" width="260" alt="Book detail view for Educated with rating and summary">

### Bookmark & History
Bookmark books to a dedicated **Bookmarked** tab for quick access, and revisit
every past scan from the **History** tab — all stored locally on device.

<img src="screenshots/bookmarked.png" width="260" alt="Bookmarked tab listing saved books">

## Architecture

The app is a thin client; all credentials and the expensive/fragile work live
on the backend.

```
iPhone (SwiftUI) ──HMAC-signed HTTPS──▶ AWS Lambda (Node/TS)
                                         ├─ POST /v1/scan  → Bedrock (Claude vision)
                                         ├─ GET  /v1/book  → Hardcover → Google Books → Open Library
                                         │                   └─ DynamoDB cache
                                         └─ rate limiting + SSM secrets
```

The backend lives in [`backend/`](backend/) (AWS CDK) — see
[`backend/DEPLOY_INSTRUCTIONS.md`](backend/DEPLOY_INSTRUCTIONS.md) to stand it up.

## Tech stack

- **SwiftUI** with a tab-based layout (Scan + History + Bookmarked)
- **SwiftData** for local persistence of shelves and books
- **AVFoundation / PhotosUI** for camera capture (with zoom) and photo picking
- **Vision** for on-device OCR that snaps "Locate on Shelf" boxes to spines
- **CryptoKit** for HMAC request signing
- **AWS backend** — Lambda (Node + TypeScript) behind a Function URL, **Amazon Bedrock** (Claude vision), **DynamoDB** (metadata cache + rate-limit counters), **SSM Parameter Store** (secrets), deployed with **CDK**
- **Metadata sources** — Hardcover (primary), Google Books (fallback), Open Library (gap-fill)
- **XcodeGen** for project generation (`project.yml`)

## Getting started

### Requirements

- Xcode 15+
- iOS 18.0+ deployment target
- [Homebrew](https://brew.sh) (used to install XcodeGen if missing)
- A deployed ShelfAware backend (see [`backend/DEPLOY_INSTRUCTIONS.md`](backend/DEPLOY_INSTRUCTIONS.md))

### Setup

1. Clone the repo.
2. Deploy the backend and note its Function URL and the generated app secret
   (the backend owns the Anthropic, Google Books, and Hardcover keys).
3. Create `ShelfAware/Secrets.plist` with two string entries:
   - `BACKEND_URL` — your deployed backend's URL
   - `APP_SECRET` — the HMAC secret the app signs requests with

   `Secrets.plist` is git-ignored, so it stays out of version control. No
   third-party API keys live in the app.
4. Run the setup script, which installs XcodeGen (if needed), generates the Xcode project, and opens it:

   ```sh
   ./setup.sh
   ```

5. Build and run on a device or simulator. Camera capture requires a physical device; the photo-library picker works in the simulator.

## Project structure

```
ShelfAware/
├── Models/        # SwiftData models (Shelf, Book) + supporting types
├── ViewModels/    # Scan and shelf view models (incl. ranking & collections)
├── Views/
│   ├── Scan/      # Camera (with zoom), photo picker, analyzing progress
│   ├── Results/   # Collections, book list, book detail, Locate on Shelf
│   ├── Saved/     # Bookmarked books
│   └── History/   # Past scans
├── Services/      # BackendClient (signed transport), scan & metadata clients,
│                  #   on-device OCR spine locator, metadata backfill, secrets
└── Utilities/     # Adaptive color theme, image helpers, remote image loader

backend/           # AWS CDK app: Lambda handlers, source chain, deploy docs
screenshots/       # README images
```
