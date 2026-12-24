# Scripts Giám sát CloudWatch, Kiểm thử Biên và IaC Tuần 3

Thư mục này chứa các script AWS CLI (Bash) phục vụ cấu hình giám sát CloudWatch, kiểm thử trường hợp biên trên AWS và kiểm chứng template CloudFormation (`us-east-1`).

## Danh sách script

| Script | Chức năng |
| :--- | :--- |
| `01-setup-monitoring.sh` | Cập nhật mã nguồn Lambda phiên bản Tuần 3, đặt Log Retention = 7 ngày cho `/aws/lambda/dlp-lite-scanner`, tạo 3 Metric Filters (`DLP-FilesScanned`, `DLP-AlertsSent`, `DLP-FilesSkipped`), tạo 3 CloudWatch Alarms kết nối SNS `dlp-lite-alerts` và tạo Dashboard `DLP-Lite-Dashboard`. |
| `02-test-edge-cases.sh` | Kiểm thử thực tế trên S3 với 6 trường hợp: `.png` (`SKIPPED`), `.pdf` (`SKIPPED`), `empty_file.txt` (`NONE`/`SCANNED`), `email_only.txt` (`LOW`/`SCANNED`), `bao cao+2026 (test) #1.txt` (`MEDIUM`/`SCANNED`), `trigger_alarm_pii.json` (`HIGH`/`SCANNED`) và kiểm tra trạng thái CloudWatch. |
| `03-test-cfn-iac.sh` | Kiểm tra cú pháp `iac/cloudformation/dlp-lite-stack.yaml`, tải gói Lambda lên `artifacts/`, dựng stack kiểm thử song song `dlp-lite-iac-test` (`NameSuffix=-iac`, không ảnh hưởng hệ thống chính) đến `CREATE_COMPLETE` rồi xóa sạch (`DELETE_COMPLETE`). |
| `99-cleanup-monitoring.sh` | Xóa Dashboard `DLP-Lite-Dashboard`, 3 CloudWatch Alarms và 3 Metric Filters (có bước xác nhận). |

## Cách chạy trên AWS CloudShell

```bash
# 1. Cấu hình CloudWatch (retention 7 ngày, Metric Filters, Alarms, Dashboard)
bash scripts/week3/01-setup-monitoring.sh us-east-1

# 2. Chạy kiểm thử trường hợp biên và kiểm tra CloudWatch
bash scripts/week3/02-test-edge-cases.sh us-east-1

# 3. Kiểm chứng dựng và xóa CloudFormation stack song song
bash scripts/week3/03-test-cfn-iac.sh us-east-1

# 4. Dọn dẹp tài nguyên CloudWatch khi cần
bash scripts/week3/99-cleanup-monitoring.sh us-east-1
```
