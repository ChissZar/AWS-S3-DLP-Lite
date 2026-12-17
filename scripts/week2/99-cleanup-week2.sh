#!/usr/bin/env bash
# Script don dep tai nguyen Tuan 2 (EventBridge Rule va AWS Lambda)
# Sinh vien: Nguyen Phuoc Minh Triet (24110357)

set -e

REGION="${1:-us-east-1}"
AUTO_YES="${2:-}"

LAMBDA_NAME="dlp-lite-scanner"
RULE_NAME="dlp-lite-s3-upload-rule"

export AWS_DEFAULT_REGION="$REGION"

echo "=== DON DEP TAI NGUYEN TUAN 2 ($REGION) ==="
echo "Se xoa: EventBridge Rule ($RULE_NAME), Lambda ($LAMBDA_NAME)"

if [ "$AUTO_YES" != "--yes" ]; then
  read -r -p "Nhap 'yes' de xac nhan xoa: " CONFIRM
  if [ "$CONFIRM" != "yes" ]; then
    echo "Da huy."
    exit 0
  fi
fi

# Xoa Target va EventBridge Rule
echo ""
echo "[1/2] Xoa EventBridge Rule ($RULE_NAME)..."
if aws events describe-rule --name "$RULE_NAME" >/dev/null 2>&1; then
  aws events remove-targets --rule "$RULE_NAME" --ids "dlp-scanner-target" >/dev/null 2>&1 || true
  aws events delete-rule --name "$RULE_NAME"
  echo "  Da xoa rule $RULE_NAME."
else
  echo "  Rule khong ton tai, bo qua."
fi

# Xoa ham AWS Lambda
echo ""
echo "[2/2] Xoa ham Lambda ($LAMBDA_NAME)..."
if aws lambda get-function --function-name "$LAMBDA_NAME" >/dev/null 2>&1; then
  aws lambda delete-function --function-name "$LAMBDA_NAME"
  echo "  Da xoa ham Lambda $LAMBDA_NAME."
else
  echo "  Ham Lambda khong ton tai, bo qua."
fi

echo ""
echo "=== HOAN TAT DON DEP TUAN 2 ==="
