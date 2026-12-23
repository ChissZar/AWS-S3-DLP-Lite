# Infrastructure as Code (AWS CloudFormation)

File [`dlp-lite-stack.yaml`](dlp-lite-stack.yaml) đóng gói toàn bộ kiến trúc Serverless của dự án **AWS-S3-DLP-Lite** vào một template CloudFormation duy nhất, tuân thủ giới hạn AWS Academy Learner Lab (`us-east-1`, sử dụng `LabRole` có sẵn, không tạo IAM User/Role mới).

## Danh sách tài nguyên trong Template

| Nhóm | Tài nguyên CloudFormation | Mô tả |
| :--- | :--- | :--- |
| Lưu trữ | `DLPScanBucket` (`AWS::S3::Bucket`) | Block All Public Access (4/4), SSE-S3 AES256, Versioning, EventBridge Enabled, 3 Tags |
| Cơ sở dữ liệu | `DLPScanReportsTable` (`AWS::DynamoDB::Table`) | On-Demand (`PAY_PER_REQUEST`), Partition Key `scanId`, 3 Tags |
| Cảnh báo | `DLPAlertsTopic`, `DLPAlertsEmailSubscription` | SNS Topic và đăng ký Email nhận cảnh báo |
| Xử lý | `DLPScannerFunction` (`AWS::Lambda::Function`) | Python 3.12, `LabRole`, timeout 30s, RAM 256 MB |
| Sự kiện | `DLPS3UploadRule`, `DLPAllowEventBridgePermission` | Bắt `Object Created` từ S3 bucket và kích hoạt Lambda |
| Giám sát | `DLPScannerLogGroup`, 3 `MetricFilter`, 3 `Alarm`, `DLPOperationsDashboard` | Log retention 7 ngày, metric `[DONE]`/`[ALERT]`/`[SKIP]`, Alarm gửi SNS, Dashboard `DLP-Lite-Dashboard` |

## Kiểm tra cú pháp và triển khai thử nghiệm (AWS CloudShell)

```bash
# Kiểm tra cú pháp template
aws cloudformation validate-template \
  --template-body file://iac/cloudformation/dlp-lite-stack.yaml \
  --region us-east-1

# Triển khai stack kiểm thử song song (hậu tố -iac để không ảnh hưởng hệ thống chính)
bash scripts/week3/03-test-cfn-iac.sh us-east-1
```
