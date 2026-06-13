# ShelfAware Backend

AWS proxy for the ShelfAware iOS app. Owns all API credentials so none ship in
the app bundle, and adds rate limiting, spend caps, and a metadata cache.

```
iPhone app ──HTTPS──▶ Lambda Function URL (Node 20)
                       ├─ POST /v1/scan   → Bedrock (Claude vision)
                       ├─ GET  /v1/book   → Hardcover → Google Books → Open Library
                       │                    └─ DynamoDB cache (100-day TTL)
                       ├─ GET  /v1/health
                       ├─ SSM Parameter Store (secrets)
                       └─ DynamoDB rate-limit counters
```

## One-time setup

1. **Install dependencies**
   ```sh
   cd backend && npm install
   ```

2. **Create the secrets** (SecureString, in the deploy region):
   ```sh
   aws ssm put-parameter --type SecureString --name /shelfaware/app-secret \
     --value "$(openssl rand -hex 32)"
   aws ssm put-parameter --type SecureString --name /shelfaware/hardcover-token \
     --value "<hardcover token>"
   aws ssm put-parameter --type SecureString --name /shelfaware/google-books-key \
     --value "<google books key>"
   ```
   The `app-secret` value also goes into the iOS app (it signs requests with it).

3. **Enable Claude in Bedrock**: AWS Console → Bedrock → Model access →
   request access to Anthropic Claude models in your region. Then confirm the
   `BEDROCK_MODEL_ID` in `lib/stack.ts` matches an available model/inference
   profile (Console → Bedrock → Cross-region inference).

4. **Bootstrap + deploy**
   ```sh
   npx cdk bootstrap   # first time in the account/region only
   npx cdk deploy      # outputs ApiUrl
   ```

5. **Recommended**: AWS Budgets alert on monthly spend, as the backstop behind
   the in-app global scan cap.

## Endpoints

All requests need three headers (phase-1 auth):

| Header | Value |
|---|---|
| `x-sa-device` | stable per-install UUID |
| `x-sa-timestamp` | unix seconds (±300s tolerated) |
| `x-sa-signature` | hex HMAC-SHA256(app-secret, `"{ts}.{path}.{sha256hex(body)}"`) — body is `""` for GET |

- `POST /v1/scan` — body `{"image": "<base64 jpeg>", "mediaType": "image/jpeg"}` →
  `{"books": [{title, author, xCenter, yMin, yMax, spineColor, textColor}]}`
- `GET /v1/book?title=…&author=…` → `{"book": {…BookMetadata}, "cached": bool}`
- `GET /v1/health` → `{"ok": true}` (unauthenticated)

Smoke test:
```sh
URL=<ApiUrl from deploy output>
SECRET=$(aws ssm get-parameter --name /shelfaware/app-secret --with-decryption --query Parameter.Value --output text)
TS=$(date +%s)
BODYHASH=$(printf "" | shasum -a 256 | cut -d' ' -f1)
SIG=$(printf "%s./v1/book.%s" "$TS" "$BODYHASH" | openssl dgst -sha256 -hmac "$SECRET" -hex | sed 's/^.* //')
curl "${URL}v1/book?title=Educated&author=Tara%20Westover" \
  -H "x-sa-device: 11111111-2222-3333-4444-555555555555" \
  -H "x-sa-timestamp: $TS" -H "x-sa-signature: $SIG"
```

## Knobs (env vars on the Lambda, set in `lib/stack.ts`)

| Var | Default | Meaning |
|---|---|---|
| `DEVICE_DAILY_SCANS` | 50 | scans per device per day |
| `GLOBAL_DAILY_SCANS` | 1000 | hard daily cap across all devices (bounds the Bedrock bill) |
| `DEVICE_DAILY_LOOKUPS` | 300 | metadata lookups per device per day |
| `CACHE_TTL_DAYS` | 100 | metadata cache lifetime |
| `BEDROCK_MODEL_ID` | `us.anthropic.claude-opus-4-6-v1` | swap to `global.anthropic.claude-haiku-4-5-20251001-v1:0` for ~10× cheaper scans |

## Security roadmap

- **Phase 1 (this scaffold)**: shared-secret HMAC + per-device/global quotas.
  Stops casual abuse; a determined reverse-engineer can extract the secret.
- **Phase 2**: Apple App Attest — the app proves it's the genuine binary on
  real hardware. Replace `verifyRequest` in `src/auth.ts`; handlers untouched.

## iOS integration (when ready)

- `ClaudeVisionService` → `POST {ApiUrl}v1/scan` with the existing base64
  image payload; the response array matches `ClaudeBookResult` exactly.
- `GoogleBooksService.fetch`'s chain → `GET {ApiUrl}v1/book`; the response
  matches `GoogleBooksMetadata` field-for-field.
- Keep the on-device OCR location refinement; it's free and private.
- Release builds drop all provider keys from Secrets.plist, keeping only the
  backend URL + app secret.
