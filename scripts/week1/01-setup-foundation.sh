#!/usr/bin/env bash
# Script khoi tao ha tang nen tang Tuan 1 - AWS-S3-DLP-Lite
# Sinh vien: Nguyen Phuoc Minh Triet - 24110357

set -e

REGION="${1:-us-east-1}"
ALERT_EMAIL="${2:-24110357@student.hcmute.edu.vn}"

PROJECT="AWS-S3-DLP-Lite"
OWNER="24110357"
ENV="Dev"

BUCKET="s3-dlp-lite-${OWNER}"
TABLE="DLPScanReports"
TOPIC="dlp-lite-alerts"

# Chi cho phep 2 region theo quy dinh AWS Learner Lab
if [ "$REGION" != "us-east-1" ] && [ "$REGION" != "us-west-2" ]; then
  echo "[LOI] Region '$REGION' khong hop le. Chi dung us-east-1 hoac us-west-2."
  exit 1
fi

export AWS_DEFAULT_REGION="$REGION"

echo "=== KHOI TAO HA TANG TUAN 1 ($REGION) ==="
echo "Thoi gian (VN): $(TZ='Asia/Ho_Chi_Minh' date '+%Y-%m-%d %H:%M:%S +07')"

# 1. Kiem tra tai khoan AWS va LabRole
echo ""
echo "[1/4] Xac thuc tai khoan AWS & IAM LabRole..."
ACCOUNT_ID=$(aws sts get-caller-identity --query 'Account' --output text)
CALLER_ARN=$(aws sts get-caller-identity --query 'Arn' --output text)
echo "  Account ID: $ACCOUNT_ID"
echo "  Caller ARN: $CALLER_ARN"

if aws iam get-role --role-name LabRole --query 'Role.Arn' --output text >/dev/null 2>&1; then
  echo "  LabRole   : arn:aws:iam::${ACCOUNT_ID}:role/LabRole (OK)"
else
  echo "  LabRole   : arn:aws:iam::${ACCOUNT_ID}:role/LabRole (xac nhan tren IAM Console)"
fi

# 2. Tao va cau hinh S3 Bucket
echo ""
echo "[2/4] Khoi tao Amazon S3 Bucket ($BUCKET)..."
if aws s3api head-bucket --bucket "$BUCKET" >/dev/null 2>&1; then
  echo "  Bucket da ton tai, cap nhat lai cau hinh & tag."
else
  if [ "$REGION" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" >/dev/null
  else
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
      --create-bucket-configuration LocationConstraint="$REGION" >/dev/null
  fi
  echo "  Da tao bucket $BUCKET."
fi

# Bat Block All Public Access, ma hoa AES256, Versioning, EventBridge va gan Tag
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration \
  "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

aws s3api put-bucket-encryption --bucket "$BUCKET" \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

aws s3api put-bucket-versioning --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled

aws s3api put-bucket-notification-configuration --bucket "$BUCKET" \
  --notification-configuration '{"EventBridgeConfiguration":{}}'

aws s3api put-bucket-tagging --bucket "$BUCKET" \
  --tagging "TagSet=[{Key=Project,Value=$PROJECT},{Key=Owner,Value=$OWNER},{Key=Environment,Value=$ENV}]"

# Upload du lieu gia (dummy data) len S3
if [ -d "data/dummy" ]; then
  aws s3 sync data/dummy "s3://${BUCKET}/dummy-samples/" --exclude "README.md" --region "$REGION"
fi
echo "  Cau hinh S3 hoan tat."

# 3. Tao bang DynamoDB (On-Demand, PK: scanId)
echo ""
echo "[3/4] Khoi tao bang DynamoDB ($TABLE)..."
if aws dynamodb describe-table --table-name "$TABLE" >/dev/null 2>&1; then
  echo "  Bang $TABLE da ton tai."
else
  aws dynamodb create-table \
    --table-name "$TABLE" \
    --billing-mode PAY_PER_REQUEST \
    --attribute-definitions AttributeName=scanId,AttributeType=S \
    --key-schema AttributeName=scanId,KeyType=HASH \
    --tags Key=Project,Value="$PROJECT" Key=Owner,Value="$OWNER" Key=Environment,Value="$ENV" >/dev/null

  echo "  Dang cho bang $TABLE chuyen sang ACTIVE..."
  aws dynamodb wait table-exists --table-name "$TABLE"
  echo "  Da tao bang $TABLE."
fi

# 4. Tao SNS Topic va dang ky email nhan canh bao
echo ""
echo "[4/4] Khoi tao SNS Topic ($TOPIC)..."
TOPIC_ARN=$(aws sns create-topic --name "$TOPIC" \
  --tags Key=Project,Value="$PROJECT" Key=Owner,Value="$OWNER" Key=Environment,Value="$ENV" \
  --query 'TopicArn' --output text)
echo "  Topic ARN: $TOPIC_ARN"

SUB_ARN=$(aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" \
  --query "Subscriptions[?Endpoint=='$ALERT_EMAIL'].SubscriptionArn" --output text)

if [ -n "$SUB_ARN" ] && [ "$SUB_ARN" != "None" ]; then
  echo "  Email $ALERT_EMAIL da dang ky ($SUB_ARN)."
else
  aws sns subscribe --topic-arn "$TOPIC_ARN" --protocol email --notification-endpoint "$ALERT_EMAIL" >/dev/null
  echo "  Da gui thu xac nhan SNS den $ALERT_EMAIL."
fi

echo ""
echo "=== HOAN TAT! Hay mo email $ALERT_EMAIL bam 'Confirm subscription' ==="
echo "Sau do chay kiem tra: bash scripts/week1/02-verify-foundation.sh $REGION"
