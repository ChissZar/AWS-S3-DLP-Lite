#!/usr/bin/env bash
# Script kiem tra tu dong ha tang Tuan 1 - AWS-S3-DLP-Lite
# Sinh vien: Nguyen Phuoc Minh Triet (24110357)

REGION="${1:-us-east-1}"
ALERT_EMAIL="${2:-24110357@student.hcmute.edu.vn}"

PROJECT="AWS-S3-DLP-Lite"
OWNER="24110357"
BUCKET="s3-dlp-lite-${OWNER}"
TABLE="DLPScanReports"
TOPIC="dlp-lite-alerts"

export AWS_DEFAULT_REGION="$REGION"

PASS=0
FAIL=0

check() {
  if [ "$1" = "ok" ]; then
    echo "  [PASS] $2"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $2"
    FAIL=$((FAIL + 1))
  fi
}

echo "=== KIEM TRA TU DONG HA TANG TUAN 1 ($REGION) ==="
echo "Thoi gian (VN): $(TZ='Asia/Ho_Chi_Minh' date '+%Y-%m-%d %H:%M:%S +07')"

# 1. Kiem tra Account & Region
echo ""
echo "[1] Danh tinh AWS & Region"
ACCOUNT_ID=$(aws sts get-caller-identity --query 'Account' --output text 2>/dev/null)
[ -n "$ACCOUNT_ID" ] && check ok "Account ID: $ACCOUNT_ID | Region: $REGION" || check err "Khong lay duoc Account ID"

# 2. Kiem tra S3 Bucket & bao mat
echo ""
echo "[2] Amazon S3 ($BUCKET)"
BPA=$(aws s3api get-public-access-block --bucket "$BUCKET" \
  --query 'PublicAccessBlockConfiguration.[BlockPublicAcls,IgnorePublicAcls,BlockPublicPolicy,RestrictPublicBuckets]' \
  --output text 2>/dev/null)
[ "$BPA" = $'True\tTrue\tTrue\tTrue' ] && check ok "Block All Public Access: Bat du 4/4" || check err "Block Public Access chua du"

ENC=$(aws s3api get-bucket-encryption --bucket "$BUCKET" \
  --query 'ServerSideEncryptionConfiguration.Rules[0].ApplyServerSideEncryptionByDefault.SSEAlgorithm' \
  --output text 2>/dev/null)
[ "$ENC" = "AES256" ] && check ok "Ma hoa mac dinh: SSE-S3 (AES256)" || check err "Ma hoa khong phai AES256"

VER=$(aws s3api get-bucket-versioning --bucket "$BUCKET" --query 'Status' --output text 2>/dev/null)
[ "$VER" = "Enabled" ] && check ok "Bucket Versioning: Enabled" || check err "Versioning chua bat"

EB=$(aws s3api get-bucket-notification-configuration --bucket "$BUCKET" --output json 2>/dev/null)
echo "$EB" | grep -q "EventBridgeConfiguration" && check ok "EventBridge Notification: Enabled" || check err "EventBridge chua bat"

S3_TAGS=$(aws s3api get-bucket-tagging --bucket "$BUCKET" --output json 2>/dev/null)
echo "$S3_TAGS" | grep -q "$PROJECT" && echo "$S3_TAGS" | grep -q "$OWNER" \
  && check ok "S3 Tags: Project=$PROJECT, Owner=$OWNER" || check err "Thieu tag tren S3"

# 3. Kiem thu ghi 2 phien ban de xac nhan Versioning
echo ""
echo "[3] Kiem thu S3 Versioning (2 phien ban)"
echo "Version 1 - $(date)" > /tmp/ver_test.txt
aws s3 cp /tmp/ver_test.txt "s3://${BUCKET}/tests/versioning-check.txt" >/dev/null
echo "Version 2 - $(date)" > /tmp/ver_test.txt
aws s3 cp /tmp/ver_test.txt "s3://${BUCKET}/tests/versioning-check.txt" >/dev/null
rm -f /tmp/ver_test.txt

VER_COUNT=$(aws s3api list-object-versions --bucket "$BUCKET" \
  --prefix "tests/versioning-check.txt" --query 'length(Versions)' --output text 2>/dev/null)
[ "${VER_COUNT:-0}" -ge 2 ] && check ok "Da luu $VER_COUNT phien ban cho tests/versioning-check.txt" || check err "Versioning khong tao du 2 phien ban"

# 4. Kiem tra DynamoDB
echo ""
echo "[4] Amazon DynamoDB ($TABLE)"
DDB_STATUS=$(aws dynamodb describe-table --table-name "$TABLE" --query 'Table.TableStatus' --output text 2>/dev/null)
DDB_MODE=$(aws dynamodb describe-table --table-name "$TABLE" --query 'Table.BillingModeSummary.BillingMode' --output text 2>/dev/null)
DDB_PK=$(aws dynamodb describe-table --table-name "$TABLE" --query 'Table.KeySchema[0].AttributeName' --output text 2>/dev/null)
DDB_ARN=$(aws dynamodb describe-table --table-name "$TABLE" --query 'Table.TableArn' --output text 2>/dev/null)

[ "$DDB_STATUS" = "ACTIVE" ] && check ok "Bang $TABLE dang ACTIVE" || check err "Bang chua ACTIVE"
[ "$DDB_MODE" = "PAY_PER_REQUEST" ] && [ "$DDB_PK" = "scanId" ] \
  && check ok "Che do On-Demand, Partition Key = scanId" || check err "Cau hinh bang chua khop"

DDB_TAGS=$(aws dynamodb list-tags-of-resource --resource-arn "$DDB_ARN" --output json 2>/dev/null)
echo "$DDB_TAGS" | grep -q "$PROJECT" && echo "$DDB_TAGS" | grep -q "$OWNER" \
  && check ok "DynamoDB Tags hop le" || check err "Thieu tag tren DynamoDB"

# 5. Kiem tra SNS Topic & Email
echo ""
echo "[5] Amazon SNS ($TOPIC)"
TOPIC_ARN=$(aws sns list-topics --query "Topics[?ends_with(TopicArn, ':$TOPIC')].TopicArn" --output text 2>/dev/null)
if [ -n "$TOPIC_ARN" ] && [ "$TOPIC_ARN" != "None" ]; then
  check ok "SNS Topic ton tai: $TOPIC_ARN"
  SNS_TAGS=$(aws sns list-tags-for-resource --resource-arn "$TOPIC_ARN" --output json 2>/dev/null)
  echo "$SNS_TAGS" | grep -q "$PROJECT" && echo "$SNS_TAGS" | grep -q "$OWNER" \
    && check ok "SNS Tags hop le" || check err "Thieu tag tren SNS Topic"
  SUB_ARN=$(aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" \
    --query "Subscriptions[?Endpoint=='$ALERT_EMAIL'].SubscriptionArn" --output text 2>/dev/null)
  if [[ "$SUB_ARN" == arn:aws:sns:* ]]; then
    check ok "Email $ALERT_EMAIL da xac nhan (Confirmed)"
  else
    echo "  [WARN] Email $ALERT_EMAIL chua Confirm (trang thai: $SUB_ARN)"
  fi
else
  check err "Khong tim thay SNS Topic $TOPIC"
fi

# 6. Kiem thu chan Region sai (Negative Test)
echo ""
echo "[6] Kiem thu chan Region ngoai Learner Lab (ap-southeast-1)"
if bash scripts/week1/01-setup-foundation.sh ap-southeast-1 >/dev/null 2>&1; then
  check err "Khong chan duoc region ap-southeast-1"
else
  check ok "Da chan dung region khong hop le (ap-southeast-1)"
fi

echo ""
echo "=== TONG KET: PASSED=$PASS | FAILED=$FAIL ==="
[ "$FAIL" -eq 0 ]
