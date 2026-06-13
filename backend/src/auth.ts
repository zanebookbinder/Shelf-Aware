import { createHmac, createHash, timingSafeEqual } from "crypto";
import type { LambdaFunctionURLEvent } from "aws-lambda";
import { getSecret } from "./ssm";

const MAX_SKEW_SECONDS = 300;

export type AuthResult =
  | { ok: true; deviceId: string }
  | { ok: false; reason: string };

/// Phase-1 request auth: the app signs each request with a shared secret.
///   signature = hex(HMAC-SHA256(appSecret, `${timestamp}.${path}.${sha256hex(body)}`))
/// Headers: x-sa-device (UUID), x-sa-timestamp (unix seconds), x-sa-signature.
///
/// This keeps casual abusers out but is not proof the caller is your app —
/// phase 2 replaces the shared secret with Apple App Attest verification,
/// which slots in here without touching the handlers.
export async function verifyRequest(
  event: LambdaFunctionURLEvent,
  body: string
): Promise<AuthResult> {
  const headers = event.headers ?? {};
  const deviceId = headers["x-sa-device"];
  const timestamp = headers["x-sa-timestamp"];
  const signature = headers["x-sa-signature"];

  if (!deviceId || !timestamp || !signature) {
    return { ok: false, reason: "missing auth headers" };
  }
  if (!/^[0-9a-fA-F-]{16,64}$/.test(deviceId)) {
    return { ok: false, reason: "bad device id" };
  }

  const now = Math.floor(Date.now() / 1000);
  const ts = parseInt(timestamp, 10);
  if (!Number.isFinite(ts) || Math.abs(now - ts) > MAX_SKEW_SECONDS) {
    return { ok: false, reason: "stale timestamp" };
  }

  const secret = await getSecret("app-secret");
  const bodyHash = createHash("sha256").update(body).digest("hex");
  const expected = createHmac("sha256", secret)
    .update(`${timestamp}.${event.rawPath}.${bodyHash}`)
    .digest("hex");

  const a = Buffer.from(expected, "hex");
  const b = Buffer.from(signature, "hex");
  if (a.length !== b.length || !timingSafeEqual(a, b)) {
    return { ok: false, reason: "bad signature" };
  }

  return { ok: true, deviceId: deviceId.toLowerCase() };
}
