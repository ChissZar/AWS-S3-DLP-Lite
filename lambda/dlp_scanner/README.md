# AWS Lambda - `dlp-lite-scanner`

Hàm Lambda Python 3.12 thực hiện quét dữ liệu nhạy cảm cho các tệp mới tải lên Amazon S3.

## Luồng xử lý trong `lambda_function.py`

1. Nhận sự kiện `Object Created` từ Amazon EventBridge (`dlp-lite-s3-upload-rule`).
2. Kiểm tra định dạng tệp văn bản hỗ trợ (`.txt`, `.csv`, `.json`, `.log`, `.md`, `.xml`) và giới hạn dung lượng (<= 5 MB).
3. Quét nội dung bằng Regex kết hợp thuật toán Luhn checksum để phát hiện 4 nhóm PII (`CCCD`, `PHONE`, `EMAIL`, `CARD`).
4. Phân loại mức độ nhạy cảm (`NONE`, `LOW`, `MEDIUM`, `HIGH`) và gắn S3 Object Tag (`Sensitivity`, `ScanStatus`).
5. Kiểm tra cấu hình public của bucket (`GetBucketPolicyStatus`, `GetBucketAcl`, `GetPublicAccessBlock`).
6. Che ký tự mẫu phát hiện (masking) và ghi báo cáo vào bảng DynamoDB `DLPScanReports` (PK: `scanId`).
7. Gửi cảnh báo qua SNS (`dlp-lite-alerts`) khi phát hiện dữ liệu mức `HIGH` hoặc khi bucket ở trạng thái public có chứa tệp nhạy cảm (`LOW`/`MEDIUM`/`HIGH`).

## Biến môi trường

| Biến | Mặc định | Mô tả |
| :--- | :--- | :--- |
| `DDB_TABLE` | `DLPScanReports` | Tên bảng DynamoDB lưu kết quả quét |
| `SNS_TOPIC_ARN` | *(bắt buộc khi chạy trên AWS)* | ARN của SNS Topic nhận cảnh báo |
| `MAX_FILE_SIZE_BYTES` | `5242880` (5 MB) | Giới hạn dung lượng tối đa cho mỗi file quét |
