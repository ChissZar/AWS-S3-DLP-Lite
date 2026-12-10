# Quy ước Đặt tên và Gắn Tag Tài nguyên AWS

- **Dự án:** AWS-S3-DLP-Lite
- **Sinh viên thực hiện:** Nguyễn Phước Minh Triết - 24110357
- **Region:** `us-east-1`

---

## 1. Quy ước gắn Tag tài nguyên

Mọi tài nguyên AWS được tạo trong dự án (S3 Bucket, DynamoDB Table, SNS Topic, Lambda Function, EventBridge Rule) đều gắn thống nhất 3 tag cơ bản sau để dễ lọc bằng Tag Editor và kiểm tra chi phí trong Cost Explorer:

| Tag Key | Tag Value | Mục đích |
| :--- | :--- | :--- |
| `Project` | `AWS-S3-DLP-Lite` | Phân biệt tài nguyên của đồ án với các bài lab khác |
| `Owner` | `24110357` | MSSV sinh viên tạo tài nguyên |
| `Environment` | `Dev` | Môi trường thực hành và kiểm thử |

### Tag gắn cho đối tượng S3 sau khi quét (Object Tags - Tuần 2)

| Object Tag Key | Giá trị | Ý nghĩa |
| :--- | :--- | :--- |
| `Sensitivity` | `NONE`, `LOW`, `MEDIUM`, `HIGH` | Mức độ nhạy cảm sau khi quét |
| `ScanStatus` | `SCANNED`, `SKIPPED`, `ERROR` | Trạng thái xử lý của Lambda |

---

## 2. Quy ước đặt tên tài nguyên

| Dịch vụ | Tên tài nguyên | Tuần triển khai |
| :--- | :--- | :---: |
| Amazon S3 | `s3-dlp-lite-24110357` | Tuần 1 |
| Amazon DynamoDB | `DLPScanReports` | Tuần 1 |
| Amazon SNS | `dlp-lite-alerts` | Tuần 1 |
| AWS Lambda | `dlp-lite-scanner` | Tuần 2 |
| Amazon EventBridge | `dlp-lite-s3-upload-rule` | Tuần 2 |
| CloudWatch Dashboard | `DLP-Lite-Dashboard` | Tuần 3 |

---

## 3. Lưu ý tuân thủ Learner Lab

- Chỉ tạo tài nguyên tại Region `us-east-1`.
- Không tạo mới IAM User/Role, chỉ chọn `LabRole` có sẵn.
- Chỉ tải dữ liệu giả (`data/dummy/`) lên S3, tuyệt đối không dùng thông tin cá nhân thật.
- Không commit thông tin xác thực AWS (`credentials`, `.pem`, `.env`) lên GitHub.
