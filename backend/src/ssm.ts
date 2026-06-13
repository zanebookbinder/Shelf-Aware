import { SSMClient, GetParameterCommand } from "@aws-sdk/client-ssm";

const ssm = new SSMClient({});
const cache = new Map<string, string>();

/// SecureString parameters under the configured prefix, cached for the
/// lifetime of the Lambda sandbox.
export async function getSecret(name: string): Promise<string> {
  const cached = cache.get(name);
  if (cached !== undefined) return cached;

  const prefix = process.env.SSM_PREFIX ?? "/shelfaware";
  const result = await ssm.send(
    new GetParameterCommand({ Name: `${prefix}/${name}`, WithDecryption: true })
  );
  const value = result.Parameter?.Value ?? "";
  cache.set(name, value);
  return value;
}
