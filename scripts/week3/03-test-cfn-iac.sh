#!/usr/bin/env bash
# Script kiem chung CloudFormation IaC: validate -> create-stack (-iac) -> delete-stack
# Sinh vien: Nguyen Phuoc Minh Triet (24110357)

set -e

REGION="${1:-us-east-1}"
AUTO_DELETE="${2:-}"

OWNER="24110357"
MAIN_BUCKET="s3-dlp-lite-${OWNER}"
STACK_NAME="dlp-lite-iac-test"
SUFFIX="-iac"
IAC_BUCKET="s3-dlp-lite-${OWNER}${SUFFIX}"
TEMPLATE_FILE="iac/cloudformation/dlp-lite-stack.yaml"
CODE_KEY="artifacts/dlp-lite-scanner.zip"
ZIP_FILE="/tmp/dlp-lite-scanner-cfn.zip"

if [ "$REGION" != "us-east-1" ] && [ "$REGION" != "us-west-2" ]; then
  echo "[LOI] Region '$REGION' khong hop le. Chi dung us-east-1 hoac us-west-2."
  exit 1
fi

export AWS_DEFAULT_REGION="$REGION"

echo "=== KIEM CHUNG CLOUDFORMATION IAC TUAN 3 ($REGION) ==="
echo "Thoi gian (VN): $(TZ='Asia/Ho_Chi_Minh' date '+%Y-%m-%d %H:%M:%S +07')"
echo "Account ID    : $(aws sts get-caller-identity --query 'Account' --output text)"

# 1. Kiem tra cu phap CloudFormation template
echo ""
echo "[1/4] Kiem tra cu phap template ($TEMPLATE_FILE)..."
aws cloudformation validate-template --template-body "file://$TEMPLATE_FILE" --no-cli-pager \
  --query '{Description:Description,Parameters:Parameters[].ParameterKey}' --output table

# 2. Dong goi zip ma nguon Lambda va tai len s3://MAIN_BUCKET/artifacts/
echo ""
echo "[2/4] Dong goi va tai artifact Lambda len s3://${MAIN_BUCKET}/${CODE_KEY}..."
rm -f "$ZIP_FILE"
python3 -c "import zipfile; z=zipfile.ZipFile('$ZIP_FILE','w'); z.write('lambda/dlp_scanner/lambda_function.py','lambda_function.py'); z.close()"
aws s3 cp "$ZIP_FILE" "s3://${MAIN_BUCKET}/${CODE_KEY}" >/dev/null
rm -f "$ZIP_FILE"
echo "  Da tai artifact xong."

# 3. Dung stack kiem thu song song (hau to -iac de khong anh huong he thong chinh)
echo ""
echo "[3/4] Tao CloudFormation Stack kiem thu ($STACK_NAME)..."
aws cloudformation create-stack \
  --stack-name "$STACK_NAME" \
  --template-body "file://$TEMPLATE_FILE" \
  --parameters \
    ParameterKey=NameSuffix,ParameterValue="$SUFFIX" \
    ParameterKey=EnvironmentTag,ParameterValue="Test" \
    ParameterKey=LambdaCodeBucket,ParameterValue="$MAIN_BUCKET" \
    ParameterKey=LambdaCodeKey,ParameterValue="$CODE_KEY" >/dev/null

echo "  Dang cho stack $STACK_NAME chuyen sang CREATE_COMPLETE..."
aws cloudformation wait stack-create-complete --stack-name "$STACK_NAME"

echo "  [PASS] Stack $STACK_NAME da CREATE_COMPLETE! Danh sach tai nguyen:"
aws cloudformation list-stack-resources --stack-name "$STACK_NAME" --no-cli-pager \
  --query 'StackResourceSummaries[].{LogicalId:LogicalResourceId,Type:ResourceType,Status:ResourceStatus}' \
  --output table

# Tam dung neu khong co co --auto-delete de kiem tra stack tren Console truoc khi xoa
if [ "$AUTO_DELETE" != "--auto-delete" ]; then
  echo ""
  read -r -p "Kiem tra stack $STACK_NAME tren Console xong thi nhan Enter de tien hanh xoa stack..." _
fi

# 4. Don sach S3 bucket cua stack -iac va xoa stack
echo ""
echo "[4/4] Xoa CloudFormation Stack kiem thu ($STACK_NAME)..."
if aws s3api head-bucket --bucket "$IAC_BUCKET" >/dev/null 2>&1; then
  python3 -c "import boto3; boto3.resource('s3', region_name='$REGION').Bucket('$IAC_BUCKET').object_versions.all().delete()"
fi

aws cloudformation delete-stack --stack-name "$STACK_NAME"
echo "  Dang cho stack $STACK_NAME chuyen sang DELETE_COMPLETE..."
aws cloudformation wait stack-delete-complete --stack-name "$STACK_NAME"
echo "  [PASS] Stack $STACK_NAME da xoa sach (DELETE_COMPLETE)."

echo ""
echo "=== HOAN TAT KIEM CHUNG CLOUDFORMATION IAC ==="
