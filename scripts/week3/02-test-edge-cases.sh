#!/usr/bin/env bash
# Script kiem thu truong hop bien (.png, .pdf, tep rong, LOW, ten dac biet) & CloudWatch
# Sinh vien: Nguyen Phuoc Minh Triet (24110357)

REGION="${1:-us-east-1}"
OWNER="24110357"
BUCKET="s3-dlp-lite-${OWNER}"
LOG_GROUP="/aws/lambda/dlp-lite-scanner"
DASHBOARD_NAME="DLP-Lite-Dashboard"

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

echo "=== KIEM THU TRUONG HOP BIEN & CLOUDWATCH TUAN 3 ($REGION) ==="
echo "Thoi gian (VN): $(TZ='Asia/Ho_Chi_Minh' date '+%Y-%m-%d %H:%M:%S +07')"
echo "Account ID    : $(aws sts get-caller-identity --query 'Account' --output text)"

# Tao cac file kiem thu bien tam thoi trong /tmp/dlp_edge/
TMP_DIR="/tmp/dlp_edge"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"

printf '\x89PNG\r\n\x1a\nfake-png-content' > "$TMP_DIR/sample_image.png"
printf '%%PDF-1.4\nfake-pdf-content\n' > "$TMP_DIR/sample_doc.pdf"
: > "$TMP_DIR/empty_file.txt"
printf 'Lien he bo phan ho tro: support.demo@example.com\n' > "$TMP_DIR/email_only.txt"
printf 'Bao cao mau 2026\nSDT: 0912345678\nEmail: demo.user@example.org\n' > "$TMP_DIR/special.txt"

SPECIAL_KEY="edge-cases/bao cao+2026 (test) #1.txt"

echo ""
echo "[PHAN 1] Tai len 6 tep kiem thu bien vao s3://${BUCKET}/edge-cases/ ..."
aws s3 cp "$TMP_DIR/sample_image.png" "s3://${BUCKET}/edge-cases/sample_image.png" >/dev/null
aws s3 cp "$TMP_DIR/sample_doc.pdf" "s3://${BUCKET}/edge-cases/sample_doc.pdf" >/dev/null
aws s3 cp "$TMP_DIR/empty_file.txt" "s3://${BUCKET}/edge-cases/empty_file.txt" >/dev/null
aws s3 cp "$TMP_DIR/email_only.txt" "s3://${BUCKET}/edge-cases/email_only.txt" >/dev/null
aws s3 cp "$TMP_DIR/special.txt" "s3://${BUCKET}/${SPECIAL_KEY}" >/dev/null
aws s3 cp data/dummy/sample_customer_pii.json "s3://${BUCKET}/edge-cases/trigger_alarm_pii.json" >/dev/null

rm -rf "$TMP_DIR"

echo "  Dang cho EventBridge -> Lambda xu ly (15 giay)..."
sleep 15

verify_tag() {
  local KEY="$1"
  local EXP_SENS="$2"
  local EXP_STAT="$3"
  local SENS STATUS
  SENS=$(aws s3api get-object-tagging --bucket "$BUCKET" --key "$KEY" \
    --query "TagSet[?Key=='Sensitivity'].Value | [0]" --output text 2>/dev/null)
  STATUS=$(aws s3api get-object-tagging --bucket "$BUCKET" --key "$KEY" \
    --query "TagSet[?Key=='ScanStatus'].Value | [0]" --output text 2>/dev/null)
  if [ "$SENS" = "$EXP_SENS" ] && [ "$STATUS" = "$EXP_STAT" ]; then
    check ok "$KEY -> Sensitivity=$SENS, ScanStatus=$STATUS"
  else
    check err "$KEY -> nhan $SENS/$STATUS (ky vong $EXP_SENS/$EXP_STAT)"
  fi
}

verify_tag "edge-cases/sample_image.png" "NONE" "SKIPPED"
verify_tag "edge-cases/sample_doc.pdf" "NONE" "SKIPPED"
verify_tag "edge-cases/empty_file.txt" "NONE" "SCANNED"
verify_tag "edge-cases/email_only.txt" "LOW" "SCANNED"
verify_tag "$SPECIAL_KEY" "MEDIUM" "SCANNED"
verify_tag "edge-cases/trigger_alarm_pii.json" "HIGH" "SCANNED"

# Kiem tra cau hinh CloudWatch (Retention, Metric Filters, Alarms, Dashboard)
echo ""
echo "[PHAN 2] Kiem tra cau hinh Amazon CloudWatch..."
RET=$(aws logs describe-log-groups --log-group-name-prefix "$LOG_GROUP" \
  --query "logGroups[?logGroupName=='$LOG_GROUP'].retentionInDays | [0]" --output text 2>/dev/null)
[ "$RET" = "7" ] && check ok "Log Retention = $RET ngay" || check err "Log Retention chua dung: '$RET'"

MF_COUNT=$(aws logs describe-metric-filters --log-group-name "$LOG_GROUP" \
  --query "length(metricFilters)" --output text 2>/dev/null)
[ "${MF_COUNT:-0}" -ge 3 ] && check ok "Metric Filters: $MF_COUNT (>= 3)" || check err "Thieu Metric Filters: $MF_COUNT"

AL_COUNT=$(aws cloudwatch describe-alarms --alarm-name-prefix "dlp-lite-" \
  --query "length(MetricAlarms)" --output text 2>/dev/null)
[ "${AL_COUNT:-0}" -ge 3 ] && check ok "CloudWatch Alarms: $AL_COUNT (>= 3)" || check err "Thieu CloudWatch Alarms: $AL_COUNT"

if aws cloudwatch get-dashboard --dashboard-name "$DASHBOARD_NAME" >/dev/null 2>&1; then
  check ok "Dashboard $DASHBOARD_NAME ton tai"
else
  check err "Khong tim thay Dashboard $DASHBOARD_NAME"
fi

echo ""
echo "[PHAN 3] Trang thai cac CloudWatch Alarms:"
aws cloudwatch describe-alarms --alarm-name-prefix "dlp-lite-" --no-cli-pager \
  --query 'MetricAlarms[].{Alarm:AlarmName,State:StateValue,Metric:MetricName,Threshold:Threshold}' \
  --output table

echo ""
echo "=== TONG KET KIEM THU TUAN 3: PASSED=$PASS | FAILED=$FAIL ==="
[ "$FAIL" -eq 0 ]
