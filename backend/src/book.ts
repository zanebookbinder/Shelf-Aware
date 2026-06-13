import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, GetCommand, PutCommand } from "@aws-sdk/lib-dynamodb";
import type { JSONResult } from "./handler";
import { json } from "./handler";
import { consumeQuota } from "./ratelimit";
import { hardcoverLookup } from "./sources/hardcover";
import { googleBooksLookup } from "./sources/googlebooks";
import { openLibraryFillGaps } from "./sources/openlibrary";
import { coverVerdict } from "./sources/coverCheck";
import type { BookMetadata } from "./sources/types";

// removeUndefinedValues: metadata objects carry undefined fields (e.g. a
// Hardcover result has no googleBooksID; Open Library gap-fill uses `?? undefined`).
// Without this, PutCommand throws and the lookup 500s instead of caching.
const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}), {
  marshallOptions: { removeUndefinedValues: true },
});

/// GET /v1/book?title=…&author=…
/// Source chain mirrors the app's current behavior: Hardcover is primary;
/// Google Books is the full fallback and the cover backup (screened for the
/// fake "image not available" placeholder); Open Library fills leftover gaps.
export async function handleBook(
  title: string,
  author: string,
  deviceId: string
): Promise<JSONResult> {
  if (!title.trim()) {
    return json(400, { error: "missing title" });
  }

  const quota = await consumeQuota("lookup", deviceId);
  if (!quota.allowed) {
    console.log(JSON.stringify({
      evt: "quota_denied", kind: "lookup", device: deviceId.slice(0, 8),
    }));
    return json(429, { error: "daily lookup limit reached" });
  }

  const cacheKey = normalize(`${title}|${author}`);
  const cached = await ddb.send(
    new GetCommand({ TableName: process.env.CACHE_TABLE, Key: { pk: cacheKey } })
  );
  if (cached.Item?.data) {
    console.log(JSON.stringify({ evt: "book", title, author, cached: true }));
    return json(200, { book: cached.Item.data, cached: true });
  }

  let source = "hardcover";
  let metadata = await hardcoverLookup(title, author || null);

  if (metadata) {
    if (!metadata.coverImageURL) {
      const google = await googleBooksLookup(title, author || null).catch(() => null);
      if (google?.coverImageURL && (await coverVerdict(google.coverImageURL)) === "real") {
        metadata.coverImageURL = google.coverImageURL;
      }
    }
  } else {
    source = "google";
    metadata = await googleBooksLookup(title, author || null).catch(() => null);
    if (!metadata) {
      source = "none";
      metadata = { title, author: author || "" };
    }
    if (metadata.coverImageURL && (await coverVerdict(metadata.coverImageURL)) !== "real") {
      metadata.coverImageURL = undefined;
    }
  }

  metadata = await openLibraryFillGaps(metadata, title, author || null);

  console.log(JSON.stringify({
    evt: "book", title, author, cached: false, source,
    hasCover: !!metadata.coverImageURL,
    hasRating: metadata.averageRating != null,
  }));

  const ttlDays = parseInt(process.env.CACHE_TTL_DAYS ?? "100", 10);
  await ddb.send(
    new PutCommand({
      TableName: process.env.CACHE_TABLE,
      Item: {
        pk: cacheKey,
        data: metadata,
        expiresAt: Math.floor(Date.now() / 1000) + ttlDays * 86400,
      },
    })
  );

  return json(200, { book: metadata, cached: false });
}

function normalize(s: string): string {
  return s.toLowerCase().replace(/[^a-z0-9|]+/g, " ").trim().replace(/\s+/g, " ");
}
