# Deploying the ShelfAware Backend to AWS

Step-by-step from a fresh machine to a live endpoint. Everything runs from the
`backend/` directory. Estimated time: 30–45 minutes, most of it one-time setup.

---

## 0. Prerequisites

- An AWS account where you have admin (or near-admin) access
- Node.js 20+ (`node --version`)
- AWS CLI v2 installed (`aws --version`) — `brew install awscli` if missing

## 1. Authenticate the AWS CLI

If you don't have credentials configured yet:

```sh
aws configure
# AWS Access Key ID:     <from IAM → your user → Security credentials>
# AWS Secret Access Key: <same place>
# Default region name:   us-east-1
# Default output format: json
```

Verify:

```sh
aws sts get-caller-identity
```

> The stack defaults to `us-east-1` (set in `bin/app.ts`). If you deploy
> elsewhere, use a region where Anthropic models are available on Bedrock, and
> use that region consistently in every step below.

## 2. Install dependencies

```sh
cd backend
npm install
```

## 3. Create the secrets in SSM Parameter Store

```sh
# Shared secret the iOS app will use to sign requests — generate fresh:
aws ssm put-parameter --type SecureString --name /shelfaware/app-secret \
  --value "$(openssl rand -hex 32)"

# Hardcover API token (currently in ShelfAware/Secrets.plist):
aws ssm put-parameter --type SecureString --name /shelfaware/hardcover-token \
  --value "<paste Hardcover token>"

# Google Books API key (currently in ShelfAware/Secrets.plist):
aws ssm put-parameter --type SecureString --name /shelfaware/google-books-key \
  --value "<paste Google Books key>"
```

To read the values back later (e.g. the app secret for the iOS side):

```sh
aws ssm get-parameter --name /shelfaware/app-secret --with-decryption \
  --query Parameter.Value --output text
```

## 4. Enable Claude in Bedrock

1. AWS Console → **Amazon Bedrock** → **Model access** (bottom of left nav)
2. **Manage model access** → check the **Anthropic** models → submit.
   Approval is usually instant.
3. Model access is automatic on first invoke (the old Model access page is
   retired): the first call to an Anthropic model creates a $0 AWS Marketplace
   agreement for it, account-wide — expect a confirmation email. The stack uses
   `us.anthropic.claude-opus-4-6-v1` (`BEDROCK_MODEL_ID` in `lib/stack.ts`).
   Note: Opus 4.7/4.8 require an AWS Sales arrangement and will return
   AccessDeniedException on standard accounts. If you prefer per-app cost
   attribution, point `BEDROCK_MODEL_ID` at an application inference profile
   ARN instead.

## 5. Bootstrap CDK (first deploy in this account/region only)

```sh
npx cdk bootstrap
```

## 6. Deploy

```sh
npx cdk deploy
```

Approve the IAM changes when prompted. On success the output includes:

```
ShelfAwareBackend.ApiUrl = https://xxxxxxxxxxxx.lambda-url.us-east-1.on.aws/
```

That URL is the live endpoint — save it; the iOS app will need it.

## 7. Smoke test

Health check (no auth):

```sh
URL=<ApiUrl from the deploy output>
curl "${URL}v1/health"        # → {"ok":true}
```

Authenticated metadata lookup:

```sh
SECRET=$(aws ssm get-parameter --name /shelfaware/app-secret --with-decryption --query Parameter.Value --output text)
TS=$(date +%s)
BODYHASH=$(printf "" | shasum -a 256 | cut -d' ' -f1)
SIG=$(printf "%s./v1/book.%s" "$TS" "$BODYHASH" | openssl dgst -sha256 -hmac "$SECRET" -hex | sed 's/^.* //')

curl "${URL}v1/book?title=Educated&author=Tara%20Westover" \
  -H "x-sa-device: 11111111-2222-3333-4444-555555555555" \
  -H "x-sa-timestamp: $TS" \
  -H "x-sa-signature: $SIG"
```

Expected: `{"book":{"title":"Educated: A Memoir","author":"Tara Westover",…},"cached":false}`.
Run it twice — the second response should say `"cached":true`.

Scan endpoint (uses a real shelf photo, costs a few cents):

```sh
IMG=$(base64 -i /path/to/shelf.jpg | tr -d '\n')
BODY="{\"image\":\"$IMG\",\"mediaType\":\"image/jpeg\"}"
TS=$(date +%s)
BODYHASH=$(printf "%s" "$BODY" | shasum -a 256 | cut -d' ' -f1)
SIG=$(printf "%s./v1/scan.%s" "$TS" "$BODYHASH" | openssl dgst -sha256 -hmac "$SECRET" -hex | sed 's/^.* //')

curl -X POST "${URL}v1/scan" \
  -H "content-type: application/json" \
  -H "x-sa-device: 11111111-2222-3333-4444-555555555555" \
  -H "x-sa-timestamp: $TS" \
  -H "x-sa-signature: $SIG" \
  --data "$BODY"
```

Expected: `{"books":[{"title":…,"xCenter":…},…]}` after 10–30 seconds.

## 8. Set a spend alarm (strongly recommended)

The global scan cap (1,000/day) bounds the worst case, but at Opus pricing
that's still up to ~$40–80/day. Put a budget under it:

```sh
aws budgets create-budget --account-id $(aws sts get-caller-identity --query Account --output text) --budget '{
  "BudgetName": "shelfaware-monthly",
  "BudgetLimit": {"Amount": "100", "Unit": "USD"},
  "TimeUnit": "MONTHLY",
  "BudgetType": "COST"
}' --notifications-with-subscribers '[{
  "Notification": {"NotificationType": "ACTUAL", "ComparisonOperator": "GREATER_THAN", "Threshold": 80},
  "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "zane.bookbinder@gmail.com"}]
}]'
```

(Or do the same in Console → Billing → Budgets if you prefer clicking.)

## 9. Wire up the iOS app (separate task)

- `ClaudeVisionService` → `POST {ApiUrl}v1/scan` (same base64 payload, same
  response shape as today's Claude call)
- Metadata chain → `GET {ApiUrl}v1/book?title=…&author=…`
- Add HMAC signing with the app secret + a per-install device UUID
- Remove the Anthropic/Google/Hardcover keys from Secrets.plist in release
  builds — only the backend URL and app secret remain

---

## Ongoing operations

| Task | Command |
|---|---|
| Redeploy after code changes | `npx cdk deploy` |
| Preview infra changes first | `npx cdk diff` |
| Tail live logs | `aws logs tail /aws/lambda/$(aws lambda list-functions --query "Functions[?starts_with(FunctionName,'ShelfAwareBackend-Api')].FunctionName" --output text) --follow` |
| Change quotas / TTL / model | edit `environment` in `lib/stack.ts`, then `npx cdk deploy` |
| Rotate the app secret | `aws ssm put-parameter --overwrite …` then ship the new value in an app update |
| Tear everything down | `npx cdk destroy` (tables are set to delete with the stack) |

**Cost reality check:** infrastructure is ~$0–2/month (Lambda free tier,
DynamoDB on-demand, free SSM standard parameters). Spend is driven almost
entirely by Bedrock per-scan (~4–8¢ on Opus, ~1¢ on Haiku — swap
`BEDROCK_MODEL_ID` to try it).
