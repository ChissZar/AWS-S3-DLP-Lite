#!/usr/bin/env bash
# Script don dep tai nguyen giam sat CloudWatch Tuan 3
# Sinh vien: Nguyen Phuoc Minh Triet (24110357)

set -e

REGION="${1:-us-east-1}"
AUTO_YES="${2:-}"

LOG_GROUP="/aws/lambda/dlp-lite-scanner"
DASHBOARD_NAME="DLP-Lite-Dashboard"

export AWS_DEFAULT_REGION="$REGION"

echo "=== DON DEP TAI NGUYEN CLOUDWATCH TUAN 3 ($REGION) ==="
echo "Se xoa: Dashboard ($DASHBOARD_NAME), 3 Alarms (dlp-lite-*), 3 Metric Filters"

if [ "$AUTO_YES" != "--yes" ]; then
  read -r -p "Nhap 'yes' de xac nhan xoa: " CONFIRM
  if [ "$CONFIRM" != "yes" ]; then
    echo "Da huy."
    exit 0
  fi
fi

echo ""
echo "[1/3] Xoa Dashboard $DASHBOARD_NAME..."
aws cloudwatch delete-dashboards --dashboard-names "$DASHBOARD_NAME" >/dev/null 2>&1 || true

echo "[2/3] Xoa 3 CloudWatch Alarms..."
aws cloudwatch delete-alarms --alarm-names \
  "dlp-lite-lambda-errors-alarm" \
  "dlp-lite-high-pii-alert-alarm" \
  "dlp-lite-lambda-duration-alarm" >/dev/null 2>&1 || true

echo "[3/3] Xoa 3 Metric Filters..."
for f in "DLP-FilesScanned-Filter" "DLP-AlertsSent-Filter" "DLP-FilesSkipped-Filter"; do
  aws logs delete-metric-filter --log-group-name "$LOG_GROUP" --filter-name "$f" >/dev/null 2>&1 || true
done

echo ""
echo "=== HOAN TAT DON DEP CLOUDWATCH TUAN 3 ==="
