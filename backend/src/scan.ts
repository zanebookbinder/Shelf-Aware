import {
  BedrockRuntimeClient,
  InvokeModelCommand,
} from "@aws-sdk/client-bedrock-runtime";
import type { JSONResult } from "./handler";
import { json } from "./handler";
import { consumeQuota } from "./ratelimit";

const bedrock = new BedrockRuntimeClient({});

const MAX_IMAGE_BYTES = 2_000_000; // app sends ≤1.5MB JPEGs

// Must stay in sync with the expectations of the iOS parser
// (ClaudeBookResult: title, author, xCenter, yMin, yMax, spineColor, textColor).
const PROMPT = `
You are examining a bookshelf photograph. Locate every readable book — both
books shown SPINE-OUT (the narrow side facing you) and books shown FACE-OUT
(the front cover facing the camera, e.g. propped up or displayed on a stand).

Step 1 (think through): scan left to right. For each book note whether you see
its spine or its front cover, and what text is legible on it.
Step 2 (output): return ONLY a JSON array, no prose, no fences:

[
  {
    "title": "Exact title as printed on the book, or null if you cannot read it confidently",
    "author": "Author name if visible, else null",
    "xCenter": 11,
    "yMin": 0.05,
    "yMax": 0.95,
    "spineColor": "dark teal",
    "textColor": "white",
    "pickRank": null
  }
]

Rules:
- A book counts whether it shows its spine OR its front cover. A face-out cover
  usually shows the title, author, and cover art — read the title from it.
- xCenter = INTEGER 0–100, the percentage position of the CENTRE of that book
  (its spine or its cover) across the full image width (0 = far-left edge, 100 = far-right edge)
- Focus on where the book is centred, not exact text placement
- List books in LEFT-TO-RIGHT order (xCenter must be strictly ascending)
- yMin / yMax = normalized 0.0–1.0 top/bottom of the visible book (spine or cover)
- spineColor = short plain-English description of the dominant color of the spine or cover (e.g. "dark navy", "bright red", "cream")
- textColor = plain-English color of the title text (e.g. "white", "gold", "black")
- pickRank = your personal recommendations. From all the books you found, choose the 3–6 you would most recommend — the genuinely best, most rewarding, or most interesting reads — and rank them: pickRank = 1 for your single top recommendation, 2 for the next, and so on. Set pickRank to null for every book you are NOT specially recommending. Base this only on the book's own quality and appeal, never on its position on the shelf. Most books should have pickRank null.
- Do NOT list the same physical book twice (e.g. once for a spine and once for a cover).
- ONLY report a title you are confident you read correctly off the book. Never guess, autocomplete, or substitute a similar-sounding book. If unsure, set "title" to null.
- Always report the real book exactly as printed. Never return derivative editions such as "Summary of …", "Workbook for …", "Analysis of …", or "Study Guide for …" unless those exact words are printed on the book.
- If only the author is readable, return "title": null with the author filled in.
- If only the title is readable, return the title with "author": null.
- Skip books where neither the title nor the author is readable
- Return [] if no books are legible
`.trim();

interface ScanRequest {
  image: string; // base64 JPEG/PNG
  mediaType?: string;
}

export async function handleScan(
  body: string,
  deviceId: string
): Promise<JSONResult> {
  let request: ScanRequest;
  try {
    request = JSON.parse(body);
  } catch {
    return json(400, { error: "invalid JSON body" });
  }
  if (!request.image) {
    return json(400, { error: "missing image" });
  }
  if (request.image.length * 0.75 > MAX_IMAGE_BYTES) {
    return json(413, { error: "image too large" });
  }

  const quota = await consumeQuota("scan", deviceId);
  if (!quota.allowed) {
    console.log(JSON.stringify({
      evt: "quota_denied", kind: "scan", scope: quota.scope,
      device: deviceId.slice(0, 8),
    }));
    return json(429, { error: `daily ${quota.scope} scan limit reached` });
  }

  const bedrockStarted = Date.now();
  const response = await bedrock.send(
    new InvokeModelCommand({
      modelId: process.env.BEDROCK_MODEL_ID,
      contentType: "application/json",
      accept: "application/json",
      body: JSON.stringify({
        anthropic_version: "bedrock-2023-05-31",
        max_tokens: 4096,
        messages: [
          {
            role: "user",
            content: [
              {
                type: "image",
                source: {
                  type: "base64",
                  media_type: request.mediaType ?? "image/jpeg",
                  data: request.image,
                },
              },
              { type: "text", text: PROMPT },
            ],
          },
        ],
      }),
    })
  );

  const payload = JSON.parse(new TextDecoder().decode(response.body));
  const text: string =
    payload.content?.find((c: any) => c.type === "text")?.text ?? "";

  const books = parseBooks(text);
  console.log(JSON.stringify({
    evt: "scan", device: deviceId.slice(0, 8),
    imageKB: Math.round((request.image.length * 0.75) / 1024),
    model: process.env.BEDROCK_MODEL_ID,
    bedrockMs: Date.now() - bedrockStarted,
    inputTokens: payload.usage?.input_tokens,
    outputTokens: payload.usage?.output_tokens,
    books: books?.length ?? -1,
  }));
  if (books === null) {
    console.error("unparseable model output", { sample: text.slice(0, 200) });
    return json(502, { error: "could not parse model output" });
  }

  return json(200, { books });
}

function parseBooks(text: string): unknown[] | null {
  let cleaned = text.trim();
  if (cleaned.startsWith("```")) {
    cleaned = cleaned.split("\n").slice(1, -1).join("\n").trim();
  }
  try {
    const parsed = JSON.parse(cleaned);
    if (!Array.isArray(parsed)) return null;
    return parsed.sort(
      (a: any, b: any) => (a?.xCenter ?? 0) - (b?.xCenter ?? 0)
    );
  } catch {
    return null;
  }
}
