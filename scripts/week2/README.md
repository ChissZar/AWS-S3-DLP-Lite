# Scripts Triển khai và Kiểm thử Tuần 2

Thư mục này chứa các script AWS CLI (Bash) để triển khai hàm Lambda `dlp-lite-scanner`, tạo EventBridge Rule `dlp-lite-s3-upload-rule` và kiểm thử chức năng quét dữ liệu nhạy cảm trên AWS CloudShell (`us-east-1`).

## Danh sách script

| Script | Chức năng |
| :--- | :--- |
| `01-deploy-week2.sh` | Đóng gói `lambda/dlp_scanner/lambda_function.py`, tạo/cập nhật hàm Lambda `dlp-lite-scanner` (Python 3.12, `LabRole`, gắn 3 tag chuẩn), tạo EventBridge Rule `dlp-lite-s3-upload-rule` lọc `Object Created` từ `s3-dlp-lite-24110357` và cấp quyền EventBridge gọi Lambda. |
| `02-test-week2.sh` | Upload 4 tệp dữ liệu giả trong `data/dummy/` vào `uploads/` kiểm tra S3 Object Tags (`NONE`, `MEDIUM`, `HIGH`, `NONE`), chạy kịch bản public bucket có kiểm soát kích hoạt cảnh báo SNS `[CRITICAL]` rồi tự động khôi phục Block All Public Access (4/4 `True`), và in bảng báo cáo từ `DLPScanReports`. |
| `99-cleanup-week2.sh` | Gỡ target, xóa EventBridge Rule `dlp-lite-s3-upload-rule` và xóa hàm Lambda `dlp-lite-scanner` (có xác nhận trước khi xóa). |

## Cách chạy trên AWS CloudShell

```bash
# 1. Triển khai Lambda và EventBridge Rule
bash scripts/week2/01-deploy-week2.sh us-east-1

# 2. Kiểm thử 4 tệp dữ liệu giả và kịch bản public bucket có kiểm soát
bash scripts/week2/02-test-week2.sh us-east-1

# 3. Dọn dẹp tài nguyên Tuần 2 khi cần
bash scripts/week2/99-cleanup-week2.sh us-east-1
```
