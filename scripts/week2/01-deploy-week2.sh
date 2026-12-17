#!/usr/bin/env bash
# Script trien khai Lambda (dlp-lite-scanner) va EventBridge Rule Tuan 2
# Sinh vien: Nguyen Phuoc Minh Triet (24110357)

set -e

REGION="${1:-us-east-1}"
PROJECT="AWS-S3-DLP-Lite"
OWNER="24110357"
ENV="Dev"

BUCKET="s3-dlp-lite-${OWNER}"
TABLE="DLPScanReports"
TOPIC="dlp-lite-alerts"
LAMBDA_NAME="dlp-lite-scanner"
RULE_NAME="dlp-lite-s3-upload-rule"
ZIP_FILE="/tmp/${LAMBDA_NAME}.zip"

if [ "$REGION" != "us-east-1" ] && [ "$REGION" != "us-west-2" ]; then
  echo "[LOI] Region '$REGION' khong hop le. Chi dung us-east-1 hoac us-west-2."
  exit 1
fi

export AWS_DEFAULT_REGION="$REGION"

echo "=== TRIEN KHAI HA TANG CORE TUAN 2 ($REGION) ==="
echo "Thoi gian (VN): $(TZ='Asia/Ho_Chi_Minh' date '+%Y-%m-%d %H:%M:%S +07')"

# 1. Lay thong tin Account ID, LabRole va SNS Topic ARN
ACCOUNT_ID=$(aws sts get-caller-identity --query 'Account' --output text)
ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/LabRole"
TOPIC_ARN=$(aws sns list-topics --query "Topics[?ends_with(TopicArn, ':$TOPIC')].TopicArn" --output text)

if [ -z "$TOPIC_ARN" ] || [ "$TOPIC_ARN" = "None" ]; then
  echo "[LOI] Khong tim thay SNS Topic $TOPIC. Hay chay scripts/week1/01-setup-foundation.sh truoc."
  exit 1
fi

echo "  Account ID : $ACCOUNT_ID"
echo "  IAM Role   : $ROLE_ARN"
echo "  SNS Topic  : $TOPIC_ARN"

# 2. Dong goi ma nguon Lambda thanh file zip (dung python3 co san tren CloudShell)
echo ""
echo "[1/4] Dong goi lambda/dlp_scanner/lambda_function.py -> $ZIP_FILE ..."
rm -f "$ZIP_FILE"
python3 -c "import zipfile; z=zipfile.ZipFile('$ZIP_FILE','w'); z.write('lambda/dlp_scanner/lambda_function.py','lambda_function.py'); z.close()"
echo "  Da dong goi xong."

# 3. Tao hoac cap nhat ham AWS Lambda (dung LabRole)
echo ""
echo "[2/4] Trien khai AWS Lambda ($LAMBDA_NAME)..."
if aws lambda get-function --function-name "$LAMBDA_NAME" >/dev/null 2>&1; then
  aws lambda update-function-code --function-name "$LAMBDA_NAME" --zip-file "fileb://$ZIP_FILE" >/dev/null
  aws lambda wait function-updated-v2 --function-name "$LAMBDA_NAME"
  aws lambda update-function-configuration \
    --function-name "$LAMBDA_NAME" \
    --runtime python3.12 \
    --handler lambda_function.lambda_handler \
    --timeout 30 \
    --memory-size 256 \
    --environment "Variables={DDB_TABLE=$TABLE,SNS_TOPIC_ARN=$TOPIC_ARN}" >/dev/null
  aws lambda wait function-updated-v2 --function-name "$LAMBDA_NAME"
  echo "  Da cap nhat ham Lambda $LAMBDA_NAME."
else
  aws lambda create-function \
    --function-name "$LAMBDA_NAME" \
    --runtime python3.12 \
    --role "$ROLE_ARN" \
    --handler lambda_function.lambda_handler \
    --zip-file "fileb://$ZIP_FILE" \
    --timeout 30 \
    --memory-size 256 \
    --environment "Variables={DDB_TABLE=$TABLE,SNS_TOPIC_ARN=$TOPIC_ARN}" \
    --tags "Project=$PROJECT,Owner=$OWNER,Environment=$ENV" >/dev/null
  aws lambda wait function-active-v2 --function-name "$LAMBDA_NAME"
  echo "  Da tao ham Lambda $LAMBDA_NAME."
fi

LAMBDA_ARN=$(aws lambda get-function --function-name "$LAMBDA_NAME" --query 'Configuration.FunctionArn' --output text)
aws lambda tag-resource --resource "$LAMBDA_ARN" --tags "Project=$PROJECT,Owner=$OWNER,Environment=$ENV"
echo "  Lambda ARN : $LAMBDA_ARN"

# 4. Dam bao S3 bat gui su kien sang EventBridge va tao EventBridge Rule
echo ""
echo "[3/4] Cau hinh Amazon EventBridge Rule ($RULE_NAME)..."
aws s3api put-bucket-notification-configuration --bucket "$BUCKET" \
  --notification-configuration '{"EventBridgeConfiguration":{}}'

EVENT_PATTERN="{\"source\":[\"aws.s3\"],\"detail-type\":[\"Object Created\"],\"detail\":{\"bucket\":{\"name\":[\"$BUCKET\"]}}}"
RULE_ARN=$(aws events put-rule \
  --name "$RULE_NAME" \
  --state ENABLED \
  --description "Trigger dlp-lite-scanner when objects are created in $BUCKET" \
  --event-pattern "$EVENT_PATTERN" \
  --tags Key=Project,Value="$PROJECT" Key=Owner,Value="$OWNER" Key=Environment,Value="$ENV" \
  --query 'RuleArn' --output text)

aws events tag-resource \
  --resource-arn "$RULE_ARN" \
  --tags Key=Project,Value="$PROJECT" Key=Owner,Value="$OWNER" Key=Environment,Value="$ENV" >/dev/null 2>&1 || true

aws events put-targets \
  --rule "$RULE_NAME" \
  --targets "Id=dlp-scanner-target,Arn=$LAMBDA_ARN" >/dev/null
echo "  Rule ARN   : $RULE_ARN"

# 5. Cap quyen cho EventBridge goi Lambda
echo ""
echo "[4/4] Cap quyen cho EventBridge kich hoat Lambda..."
aws lambda add-permission \
  --function-name "$LAMBDA_NAME" \
  --statement-id "AllowEventBridgeInvokeDLP" \
  --action "lambda:InvokeFunction" \
  --principal "events.amazonaws.com" \
  --source-arn "$RULE_ARN" >/dev/null 2>&1 || echo "  Quyen AllowEventBridgeInvokeDLP da ton tai."

rm -f "$ZIP_FILE"
echo ""
echo "=== HOAN TAT TRIEN KHAI TUAN 2 ==="
echo "Chay kiem thu: bash scripts/week2/02-test-week2.sh $REGION"
