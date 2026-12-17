#!/usr/bin/env bash
# Script kiem thu 4 tep du lieu gia va kich ban Public Bucket co kiem soat
# Sinh vien: Nguyen Phuoc Minh Triet (24110357)

REGION="${1:-us-east-1}"
OWNER="24110357"
BUCKET="s3-dlp-lite-${OWNER}"
TABLE="DLPScanReports"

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

# Ham khoi phuc trang thai an toan cho S3 Bucket (luon chay ke ca khi bi ngat)
restore_private() {
  aws s3api delete-bucket-policy --bucket "$BUCKET" >/dev/null 2>&1 || true
  aws s3api put-public-access-block --bucket "$BUCKET" \
    --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true" >/dev/null 2>&1 || true
}
trap restore_private EXIT

echo "=== KIEM THU CHUC NANG CORE TUAN 2 ($REGION) ==="
echo "Thoi gian (VN): $(TZ='Asia/Ho_Chi_Minh' date '+%Y-%m-%d %H:%M:%S +07')"
echo "Account ID    : $(aws sts get-caller-identity --query 'Account' --output text)"

# Dam bao bucket dang private truoc khi test 4 file dummy
restore_private

# --- PHAN 1: Kiem thu 4 tep du lieu gia tren bucket Private ---
echo ""
echo "[PHAN 1] Tai len 4 tep du lieu gia vao s3://${BUCKET}/uploads/ ..."
aws s3 cp data/dummy/clean_document.txt "s3://${BUCKET}/uploads/clean_document.txt" >/dev/null
aws s3 cp data/dummy/sample_contact.csv "s3://${BUCKET}/uploads/sample_contact.csv" >/dev/null
aws s3 cp data/dummy/sample_customer_pii.json "s3://${BUCKET}/uploads/sample_customer_pii.json" >/dev/null
aws s3 cp data/dummy/sample_invalid_luhn.txt "s3://${BUCKET}/uploads/sample_invalid_luhn.txt" >/dev/null

echo "  Dang cho EventBridge -> Lambda xu ly (15 giay)..."
sleep 15

verify_tag() {
  local KEY="$1"
  local EXPECTED="$2"
  local SENS STATUS
  SENS=$(aws s3api get-object-tagging --bucket "$BUCKET" --key "$KEY" \
    --query "TagSet[?Key=='Sensitivity'].Value | [0]" --output text 2>/dev/null)
  STATUS=$(aws s3api get-object-tagging --bucket "$BUCKET" --key "$KEY" \
    --query "TagSet[?Key=='ScanStatus'].Value | [0]" --output text 2>/dev/null)
  if [ "$SENS" = "$EXPECTED" ] && [ "$STATUS" = "SCANNED" ]; then
    check ok "$KEY -> Sensitivity=$SENS, ScanStatus=$STATUS"
  else
    check err "$KEY -> nhan Sensitivity='$SENS', ScanStatus='$STATUS' (ky vong $EXPECTED/SCANNED)"
  fi
}

verify_tag "uploads/clean_document.txt" "NONE"
verify_tag "uploads/sample_contact.csv" "MEDIUM"
verify_tag "uploads/sample_customer_pii.json" "HIGH"
verify_tag "uploads/sample_invalid_luhn.txt" "NONE"

# --- PHAN 2: Kiem thu kich ban Public Bucket co kiem soat ---
echo ""
echo "[PHAN 2] Kiem thu kich ban Public Bucket co kiem soat (chi dung du lieu gia)..."
echo "  -> Tam tat BlockPublicPolicy va RestrictPublicBuckets trong ~15 giay..."
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration \
  "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=false,RestrictPublicBuckets=false"

POLICY_JSON="{\"Version\":\"2012-10-17\",\"Statement\":[{\"Sid\":\"TempPublicTestOnly\",\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"s3:GetObject\",\"Resource\":\"arn:aws:s3:::${BUCKET}/public-test/*\"}]}"
if aws s3api put-bucket-policy --bucket "$BUCKET" --policy "$POLICY_JSON" >/dev/null 2>&1; then
  echo "  -> Da gan Bucket Policy public tam thoi cho prefix public-test/*"
else
  echo "  -> [INFO] Policy public bi han che; tiep tuc test o trang thai BlockPublicAccessDisabled."
fi

echo "  -> Tai sample_contact.csv (MEDIUM) len s3://${BUCKET}/public-test/sample_contact.csv ..."
aws s3 cp data/dummy/sample_contact.csv "s3://${BUCKET}/public-test/sample_contact.csv" >/dev/null

echo "  Dang cho Lambda quet & gui canh bao SNS [CRITICAL] (15 giay)..."
sleep 15

verify_tag "public-test/sample_contact.csv" "MEDIUM"

echo "  -> Bat lai Block All Public Access (4/4 True) va xoa policy tam ngay lap tuc..."
restore_private

BPA=$(aws s3api get-public-access-block --bucket "$BUCKET" \
  --query 'PublicAccessBlockConfiguration.[BlockPublicAcls,IgnorePublicAcls,BlockPublicPolicy,RestrictPublicBuckets]' \
  --output text 2>/dev/null)
[ "$BPA" = $'True\tTrue\tTrue\tTrue' ] \
  && check ok "Da khoi phuc Block All Public Access (4/4 True) an toan" \
  || check err "Chua khoi phuc duoc Block All Public Access: $BPA"

# --- PHAN 3: Kiem tra ket qua luu trong DynamoDB DLPScanReports ---
echo ""
echo "[PHAN 3] Bao cao quet luu trong DynamoDB ($TABLE):"
aws dynamodb scan --table-name "$TABLE" --no-cli-pager \
  --query 'Items[].{Key:objectKey.S,Sensitivity:sensitivity.S,Count:findingCount.N,Public:isBucketPublic.BOOL,Alert:alertSent.BOOL,Time:scannedAt.S}' \
  --output table

ITEM_COUNT=$(aws dynamodb scan --table-name "$TABLE" --select COUNT --query 'Count' --output text 2>/dev/null)
[ "${ITEM_COUNT:-0}" -ge 5 ] \
  && check ok "DynamoDB da ghi nhan $ITEM_COUNT ban ghi bao cao (>= 5)" \
  || check err "DynamoDB chi co ${ITEM_COUNT:-0} ban ghi (ky vong >= 5)"

echo ""
echo "=== TONG KET KIEM THU TUAN 2: PASSED=$PASS | FAILED=$FAIL ==="
echo "Kiem tra hop thu 24110357@student.hcmute.edu.vn de xac nhan email canh bao [HIGH] va [CRITICAL]."
[ "$FAIL" -eq 0 ]
