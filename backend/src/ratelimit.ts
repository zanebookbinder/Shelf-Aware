import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, UpdateCommand } from "@aws-sdk/lib-dynamodb";

const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}));

/// Daily counters with atomic conditional increments. The global cap is the
/// kill switch that bounds the worst-case Bedrock bill no matter how many
/// devices show up.
export async function consumeQuota(
  kind: "scan" | "lookup",
  deviceId: string
): Promise<{ allowed: boolean; scope?: "device" | "global" }> {
  const day = new Date().toISOString().slice(0, 10);
  const deviceLimit =
    kind === "scan"
      ? parseInt(process.env.DEVICE_DAILY_SCANS ?? "50", 10)
      : parseInt(process.env.DEVICE_DAILY_LOOKUPS ?? "300", 10);

  if (!(await increment(`${kind}#device#${deviceId}#${day}`, deviceLimit))) {
    return { allowed: false, scope: "device" };
  }

  if (kind === "scan") {
    const globalLimit = parseInt(process.env.GLOBAL_DAILY_SCANS ?? "1000", 10);
    if (!(await increment(`scan#global#${day}`, globalLimit))) {
      return { allowed: false, scope: "global" };
    }
  }

  return { allowed: true };
}

async function increment(pk: string, limit: number): Promise<boolean> {
  try {
    await ddb.send(
      new UpdateCommand({
        TableName: process.env.RATE_TABLE,
        Key: { pk },
        UpdateExpression: "ADD #c :one SET expiresAt = if_not_exists(expiresAt, :ttl)",
        ConditionExpression: "attribute_not_exists(#c) OR #c < :limit",
        ExpressionAttributeNames: { "#c": "count" },
        ExpressionAttributeValues: {
          ":one": 1,
          ":limit": limit,
          ":ttl": Math.floor(Date.now() / 1000) + 3 * 86400,
        },
      })
    );
    return true;
  } catch (err: any) {
    if (err?.name === "ConditionalCheckFailedException") return false;
    throw err;
  }
}
