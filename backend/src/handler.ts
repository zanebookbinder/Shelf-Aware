import type { LambdaFunctionURLEvent, APIGatewayProxyStructuredResultV2 } from "aws-lambda";

export type JSONResult = APIGatewayProxyStructuredResultV2;
import { verifyRequest } from "./auth";
import { handleScan } from "./scan";
import { handleBook } from "./book";

export async function handler(event: LambdaFunctionURLEvent): Promise<JSONResult> {
  const path = event.rawPath ?? "/";
  const method = event.requestContext.http.method;
  const started = Date.now();

  if (path === "/v1/health") {
    return json(200, { ok: true });
  }

  const body = event.isBase64Encoded
    ? Buffer.from(event.body ?? "", "base64").toString("utf8")
    : event.body ?? "";

  const auth = await verifyRequest(event, body);
  if (!auth.ok) {
    console.log(JSON.stringify({ evt: "auth_rejected", path, method, reason: auth.reason }));
    return json(401, { error: auth.reason });
  }
  const device = auth.deviceId.slice(0, 8);

  try {
    let result: JSONResult | null = null;
    if (path === "/v1/scan" && method === "POST") {
      result = await handleScan(body, auth.deviceId);
    } else if (path === "/v1/book" && method === "GET") {
      const q = event.queryStringParameters ?? {};
      result = await handleBook(q.title ?? "", q.author ?? "", auth.deviceId);
    }
    if (result) {
      console.log(JSON.stringify({
        evt: "request", path, method, device,
        status: result.statusCode, ms: Date.now() - started,
      }));
      return result;
    }
  } catch (err) {
    console.error(JSON.stringify({
      evt: "unhandled_error", path, method, device,
      ms: Date.now() - started, err: String(err),
    }));
    return json(500, { error: "internal error" });
  }

  return json(404, { error: "not found" });
}

export function json(statusCode: number, body: unknown): JSONResult {
  return {
    statusCode,
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  };
}
