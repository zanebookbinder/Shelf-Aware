#!/usr/bin/env node
import * as cdk from "aws-cdk-lib";
import { ShelfAwareBackendStack } from "../lib/stack";

const app = new cdk.App();
new ShelfAwareBackendStack(app, "ShelfAwareBackend", {
  env: {
    account: process.env.CDK_DEFAULT_ACCOUNT,
    region: process.env.CDK_DEFAULT_REGION ?? "us-east-1",
  },
});
