#!/usr/bin/env bash
# Script don dep tai nguyen Tuan 1 - AWS-S3-DLP-Lite
# Sinh vien: Nguyen Phuoc Minh Triet (24110357)

set -e

REGION="${1:-us-east-1}"
AUTO_YES="${2:-}"

OWNER="24110357"
BUCKET="s3-dlp-lite-${OWNER}"
TABLE="DLPScanReports"
TOPIC="dlp-lite-alerts"

export AWS_DEFAULT_REGION="$REGION"

echo "=== DON DEP TAI NGUYEN TUAN 1 ($REGION) ==="
echo "Se xoa: S3 ($BUCKET), DynamoDB ($TABLE), SNS ($TOPIC)"

if [ "$AUTO_YES" != "--yes" ]; then
  read -r -p "Nhap 'yes' de xac nhan xoa: " CONFIRM
  if [ "$CONFIRM" != "yes" ]; then
    echo "Da huy."
    exit 0
  fi
fi

# 1. Xoa toan bo phien ban file trong S3 (vi da bat Versioning) roi xoa bucket
echo ""
echo "[1/3] Xoa S3 Bucket ($BUCKET)..."
if aws s3api head-bucket --bucket "$BUCKET" >/dev/null 2>&1; then
  python3 -c "import boto3; boto3.resource('s3', region_name='$REGION').Bucket('$BUCKET').object_versions.all().delete()"
  aws s3api delete-bucket --bucket "$BUCKET"
  echo "  Da xoa bucket $BUCKET."
else
  echo "  Bucket khong ton tai, bo qua."
fi

# 2. Xoa bang DynamoDB
echo ""
echo "[2/3] Xoa bang DynamoDB ($TABLE)..."
if aws dynamodb describe-table --table-name "$TABLE" >/dev/null 2>&1; then
  aws dynamodb delete-table --table-name "$TABLE" >/dev/null
  aws dynamodb wait table-not-exists --table-name "$TABLE"
  echo "  Da xoa bang $TABLE."
else
  echo "  Bang khong ton tai, bo qua."
fi

# 3. Xoa SNS Topic
echo ""
echo "[3/3] Xoa SNS Topic ($TOPIC)..."
TOPIC_ARN=$(aws sns list-topics --query "Topics[?ends_with(TopicArn, ':$TOPIC')].TopicArn" --output text)
if [ -n "$TOPIC_ARN" ] && [ "$TOPIC_ARN" != "None" ]; then
  aws sns delete-topic --topic-arn "$TOPIC_ARN"
  echo "  Da xoa SNS Topic $TOPIC."
else
  echo "  SNS Topic khong ton tai, bo qua."
fi

echo ""
echo "=== HOAN TAT DON DEP ==="
