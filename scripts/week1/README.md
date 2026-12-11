# Scripts Hạ tầng Tuần 1

Thư mục này chứa các script AWS CLI (Bash) dùng để khởi tạo, kiểm tra và dọn dẹp hạ tầng nền tảng Tuần 1 trên AWS Academy Learner Lab (Region mặc định `us-east-1`).

## Danh sách script

| Script | Chức năng |
| :--- | :--- |
| `01-setup-foundation.sh` | Kiểm tra danh tính AWS, kiểm tra `LabRole`, tạo và cấu hình S3 Bucket (`s3-dlp-lite-24110357`), bảng DynamoDB (`DLPScanReports`), SNS Topic (`dlp-lite-alerts`), gắn 3 tag chuẩn (`Project`, `Owner`, `Environment`) và tải bộ dữ liệu giả trong `data/dummy/` lên S3. |
| `02-verify-foundation.sh` | Kiểm tra tự động các thành phần đã tạo: cấu hình bảo mật S3 (Block Public Access, SSE-S3 AES256, Versioning, EventBridge), thử ghi 2 phiên bản tệp kiểm chứng Versioning, trạng thái bảng DynamoDB, trạng thái SNS subscription và kiểm tra chặn Region ngoài danh sách cho phép (`ap-southeast-1`). |
| `99-cleanup-week1.sh` | Xóa toàn bộ phiên bản đối tượng S3, xóa bucket `s3-dlp-lite-24110357`, bảng `DLPScanReports` và SNS Topic `dlp-lite-alerts` (có bước xác nhận trước khi xóa). |

## Cách chạy trên AWS CloudShell

```bash
# 1. Khởi tạo hạ tầng nền tảng (mặc định us-east-1)
bash scripts/week1/01-setup-foundation.sh us-east-1

# 2. Kiểm tra tự động sau khi đã xác nhận email SNS
bash scripts/week1/02-verify-foundation.sh us-east-1

# 3. Dọn dẹp tài nguyên khi không sử dụng
bash scripts/week1/99-cleanup-week1.sh us-east-1
```

## Tham số tùy chọn

- Tham số 1 (`REGION`): mặc định `us-east-1`, chỉ chấp nhận `us-east-1` hoặc `us-west-2`.
- Tham số 2 (`ALERT_EMAIL` ở script 01 và 02): mặc định `24110357@student.hcmute.edu.vn`.
- Cờ `--yes` ở script 99: bỏ qua bước hỏi xác nhận khi chạy tự động.
