import * as cdk from "aws-cdk-lib";
import * as dynamodb from "aws-cdk-lib/aws-dynamodb";
import * as iam from "aws-cdk-lib/aws-iam";
import * as lambda from "aws-cdk-lib/aws-lambda";
import { NodejsFunction } from "aws-cdk-lib/aws-lambda-nodejs";
import * as logs from "aws-cdk-lib/aws-logs";
import { Construct } from "constructs";
import * as path from "path";

/// All secrets live in SSM Parameter Store (SecureString) under /shelfaware/:
///   /shelfaware/app-secret        — HMAC secret shared with the iOS app
///   /shelfaware/hardcover-token   — Hardcover API token
///   /shelfaware/google-books-key  — Google Books API key
/// Claude is invoked through Bedrock, so it needs no API key — just IAM.
export class ShelfAwareBackendStack extends cdk.Stack {
  constructor(scope: Construct, id: string, props?: cdk.StackProps) {
    super(scope, id, props);

    // Metadata cache (TTL via CACHE_TTL_DAYS), keyed by normalized "title|author".
    const cacheTable = new dynamodb.Table(this, "MetadataCache", {
      partitionKey: { name: "pk", type: dynamodb.AttributeType.STRING },
      billingMode: dynamodb.BillingMode.PAY_PER_REQUEST,
      timeToLiveAttribute: "expiresAt",
      removalPolicy: cdk.RemovalPolicy.DESTROY,
    });

    // Per-device and global daily counters; rows expire on their own.
    const rateTable = new dynamodb.Table(this, "RateLimits", {
      partitionKey: { name: "pk", type: dynamodb.AttributeType.STRING },
      billingMode: dynamodb.BillingMode.PAY_PER_REQUEST,
      timeToLiveAttribute: "expiresAt",
      removalPolicy: cdk.RemovalPolicy.DESTROY,
    });

    const fn = new NodejsFunction(this, "Api", {
      entry: path.join(__dirname, "../src/handler.ts"),
      runtime: lambda.Runtime.NODEJS_22_X,
      memorySize: 512,
      // The Claude vision call can take 10–30s on large shelves.
      timeout: cdk.Duration.seconds(90),
      logRetention: logs.RetentionDays.TWO_WEEKS,
      environment: {
        CACHE_TABLE: cacheTable.tableName,
        RATE_TABLE: rateTable.tableName,
        SSM_PREFIX: "/shelfaware",
        // Newest Opus-class model this account can invoke — Opus 4.7/4.8 are
        // gated behind an AWS Sales arrangement (verified 2026-06-12).
        BEDROCK_MODEL_ID: "us.anthropic.claude-opus-4-6-v1",
        DEVICE_DAILY_SCANS: "50",
        GLOBAL_DAILY_SCANS: "1000",
        DEVICE_DAILY_LOOKUPS: "300",
        CACHE_TTL_DAYS: "100",
      },
    });

    cacheTable.grantReadWriteData(fn);
    rateTable.grantReadWriteData(fn);

    fn.addToRolePolicy(
      new iam.PolicyStatement({
        actions: ["bedrock:InvokeModel"],
        resources: ["*"], // inference profiles fan out across regional model ARNs
      })
    );
    fn.addToRolePolicy(
      new iam.PolicyStatement({
        actions: ["ssm:GetParameter", "ssm:GetParametersByPath"],
        resources: [
          `arn:aws:ssm:${this.region}:${this.account}:parameter/shelfaware/*`,
        ],
      })
    );

    const url = fn.addFunctionUrl({
      authType: lambda.FunctionUrlAuthType.NONE, // request auth is HMAC in-handler
    });

    new cdk.CfnOutput(this, "ApiUrl", { value: url.url });
  }
}
