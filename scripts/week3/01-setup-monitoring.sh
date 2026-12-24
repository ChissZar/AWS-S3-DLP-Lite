#!/usr/bin/env bash
# Script cau hinh giam sat Amazon CloudWatch Tuan 3 (Retention, Metric Filters, Alarms, Dashboard)
# Sinh vien: Nguyen Phuoc Minh Triet (24110357)

set -e

REGION="${1:-us-east-1}"
LAMBDA_NAME="dlp-lite-scanner"
LOG_GROUP="/aws/lambda/${LAMBDA_NAME}"
TOPIC_NAME="dlp-lite-alerts"
NAMESPACE="DLP-Lite/Scanner"
DASHBOARD_NAME="DLP-Lite-Dashboard"

if [ "$REGION" != "us-east-1" ] && [ "$REGION" != "us-west-2" ]; then
  echo "[LOI] Region '$REGION' khong hop le. Chi dung us-east-1 hoac us-west-2."
  exit 1
fi

export AWS_DEFAULT_REGION="$REGION"

echo "=== CAU HINH GIAM SAT CLOUDWATCH TUAN 3 ($REGION) ==="
echo "Thoi gian (VN): $(TZ='Asia/Ho_Chi_Minh' date '+%Y-%m-%d %H:%M:%S +07')"
ACCOUNT_ID=$(aws sts get-caller-identity --query 'Account' --output text)
TOPIC_ARN=$(aws sns list-topics --query "Topics[?ends_with(TopicArn, ':$TOPIC_NAME')].TopicArn" --output text)

if [ -z "$TOPIC_ARN" ] || [ "$TOPIC_ARN" = "None" ]; then
  echo "[LOI] Khong tim thay SNS Topic $TOPIC_NAME."
  exit 1
fi

echo "  Account ID : $ACCOUNT_ID"
echo "  SNS Topic  : $TOPIC_ARN"

# 1. Cap nhat ma nguon Lambda moi nhat (da xu ly ten tep dac biet tu EventBridge)
echo ""
echo "[1/5] Cap nhat ma nguon Lambda $LAMBDA_NAME (phien ban Tuan 3)..."
bash scripts/week2/01-deploy-week2.sh "$REGION" >/dev/null
echo "  Da cap nhat Lambda $LAMBDA_NAME."

# 2. Dat Log Retention = 7 ngay cho CloudWatch Log Group
echo ""
echo "[2/5] Dat Log Retention = 7 ngay cho $LOG_GROUP..."
aws logs create-log-group --log-group-name "$LOG_GROUP" >/dev/null 2>&1 || true
aws logs put-retention-policy --log-group-name "$LOG_GROUP" --retention-in-days 7
echo "  Da cau hinh retention = 7 ngay."

# 3. Tao 3 CloudWatch Metric Filters tu log Lambda
echo ""
echo "[3/5] Tao 3 CloudWatch Metric Filters (Namespace: $NAMESPACE)..."
aws logs put-metric-filter \
  --log-group-name "$LOG_GROUP" \
  --filter-name "DLP-FilesScanned-Filter" \
  --filter-pattern '"[DONE]"' \
  --metric-transformations "metricName=DLP-FilesScanned,metricNamespace=$NAMESPACE,metricValue=1"

aws logs put-metric-filter \
  --log-group-name "$LOG_GROUP" \
  --filter-name "DLP-AlertsSent-Filter" \
  --filter-pattern '"[ALERT]"' \
  --metric-transformations "metricName=DLP-AlertsSent,metricNamespace=$NAMESPACE,metricValue=1"

aws logs put-metric-filter \
  --log-group-name "$LOG_GROUP" \
  --filter-name "DLP-FilesSkipped-Filter" \
  --filter-pattern '"[SKIP]"' \
  --metric-transformations "metricName=DLP-FilesSkipped,metricNamespace=$NAMESPACE,metricValue=1"
echo "  Da tao 3 Metric Filters: DLP-FilesScanned, DLP-AlertsSent, DLP-FilesSkipped."

# 4. Tao 3 CloudWatch Alarms ket noi SNS
echo ""
echo "[4/5] Tao 3 CloudWatch Alarms ket noi SNS ($TOPIC_NAME)..."
aws cloudwatch put-metric-alarm \
  --alarm-name "dlp-lite-lambda-errors-alarm" \
  --alarm-description "Canh bao khi ham Lambda dlp-lite-scanner phat sinh loi" \
  --namespace "AWS/Lambda" \
  --metric-name "Errors" \
  --dimensions "Name=FunctionName,Value=$LAMBDA_NAME" \
  --statistic "Sum" \
  --period 300 \
  --evaluation-periods 1 \
  --threshold 1 \
  --comparison-operator "GreaterThanOrEqualToThreshold" \
  --treat-missing-data "notBreaching" \
  --alarm-actions "$TOPIC_ARN"

aws cloudwatch put-metric-alarm \
  --alarm-name "dlp-lite-high-pii-alert-alarm" \
  --alarm-description "Canh bao khi he thong phat hien tep nhay cam / public bucket chua PII" \
  --namespace "$NAMESPACE" \
  --metric-name "DLP-AlertsSent" \
  --statistic "Sum" \
  --period 300 \
  --evaluation-periods 1 \
  --threshold 1 \
  --comparison-operator "GreaterThanOrEqualToThreshold" \
  --treat-missing-data "notBreaching" \
  --alarm-actions "$TOPIC_ARN"

aws cloudwatch put-metric-alarm \
  --alarm-name "dlp-lite-lambda-duration-alarm" \
  --alarm-description "Canh bao khi thoi gian xu ly Lambda vuot 10 giay" \
  --namespace "AWS/Lambda" \
  --metric-name "Duration" \
  --dimensions "Name=FunctionName,Value=$LAMBDA_NAME" \
  --statistic "Maximum" \
  --period 300 \
  --evaluation-periods 1 \
  --threshold 10000 \
  --comparison-operator "GreaterThanOrEqualToThreshold" \
  --treat-missing-data "notBreaching" \
  --alarm-actions "$TOPIC_ARN"
echo "  Da tao 3 CloudWatch Alarms."

# 5. Tao CloudWatch Dashboard DLP-Lite-Dashboard
echo ""
echo "[5/5] Tao CloudWatch Dashboard ($DASHBOARD_NAME)..."
DASHBOARD_BODY=$(cat <<EOF
{
  "widgets": [
    {
      "type": "metric",
      "x": 0, "y": 0, "width": 12, "height": 6,
      "properties": {
        "title": "Lambda Invocations, Errors & Throttles",
        "region": "$REGION",
        "stat": "Sum",
        "period": 300,
        "metrics": [
          ["AWS/Lambda", "Invocations", "FunctionName", "$LAMBDA_NAME"],
          [".", "Errors", ".", "."],
          [".", "Throttles", ".", "."]
        ]
      }
    },
    {
      "type": "metric",
      "x": 12, "y": 0, "width": 12, "height": 6,
      "properties": {
        "title": "Lambda Duration (ms)",
        "region": "$REGION",
        "period": 300,
        "metrics": [
          ["AWS/Lambda", "Duration", "FunctionName", "$LAMBDA_NAME", {"stat": "Average"}],
          ["...", {"stat": "Maximum"}]
        ]
      }
    },
    {
      "type": "metric",
      "x": 0, "y": 6, "width": 24, "height": 6,
      "properties": {
        "title": "DLP Scanner Metrics (Scanned / Alerts / Skipped)",
        "region": "$REGION",
        "stat": "Sum",
        "period": 300,
        "metrics": [
          ["$NAMESPACE", "DLP-FilesScanned"],
          [".", "DLP-AlertsSent"],
          [".", "DLP-FilesSkipped"]
        ]
      }
    }
  ]
}
EOF
)
aws cloudwatch put-dashboard --dashboard-name "$DASHBOARD_NAME" --dashboard-body "$DASHBOARD_BODY" >/dev/null
echo "  Da tao Dashboard $DASHBOARD_NAME."

echo ""
echo "=== HOAN TAT CAU HINH GIAM SAT CLOUDWATCH ==="
echo "Chay kiem thu bien: bash scripts/week3/02-test-edge-cases.sh $REGION"
