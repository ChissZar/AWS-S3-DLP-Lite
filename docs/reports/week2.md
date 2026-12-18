# Báo cáo Tiến độ Tuần 2 - Triển khai Chức năng Cốt lõi và Kiểm thử Thành phần trên AWS

- **Trường:** Trường Đại học Công nghệ Kỹ thuật Tp.HCM (HCMUTE)
- **Học phần:** Điện toán đám mây (Cloud Computing) - Đợt 2, HK1 2026-2027
- **Mã lớp học phần:** `261CLCO332779_04`
- **Đề tài:** Sensitive-Data Scanning on S3 (DLP-lite) Built In-House (Nhóm: Security & Compliance)
- **Giảng viên hướng dẫn:** TS. Huỳnh Xuân Phụng
- **Sinh viên thực hiện:** Nguyễn Phước Minh Triết - 24110357
- **Thời gian thực hiện:** `12/12/2026` - `18/12/2026`
- **Môi trường AWS:** AWS Academy Learner Lab | **Account ID:** `3434-0962-2108` | **Region:** `us-east-1` (N. Virginia)
- **GitHub Repository:** https://github.com/ChissZar/AWS-S3-DLP-Lite

---

## 1. Mục tiêu Tuần 2

Tiếp nối nền tảng Tuần 1 (`S3`, `DynamoDB`, `SNS`, `LabRole`) và thực hiện các yêu cầu từ nhận xét duyệt Tuần 1:
- Xây dựng mã nguồn Python cho hàm AWS Lambda `dlp-lite-scanner` (Python 3.12, dùng `LabRole`) tích hợp Regex + thuật toán kiểm tra Luhn checksum cho 4 loại dữ liệu nhạy cảm (`CCCD`, `PHONE`, `EMAIL`, `CARD`), che ký tự mẫu (masking), gắn S3 Object Tag (`Sensitivity`, `ScanStatus`), kiểm tra trạng thái public của bucket, lưu báo cáo vào `DLPScanReports` và gửi cảnh báo SNS.
- Viết bộ unit test cục bộ kiểm tra logic quét trên cả 4 tệp dữ liệu giả trong `data/dummy/`.
- Tạo EventBridge Rule `dlp-lite-s3-upload-rule` bắt sự kiện `Object Created` từ `s3-dlp-lite-24110357` để kích hoạt Lambda tự động.
- Kiểm thử thực tế trên AWS Learner Lab đủ **4 tệp dữ liệu giả** và **kịch bản public bucket có kiểm soát** (nhận Email cảnh báo SNS `[CRITICAL]` rồi bật lại Block All Public Access ngay lập tức).
- Ghi nhận đầy đủ minh chứng (ảnh Console, CloudShell, CloudWatch Logs, 2 Email cảnh báo SNS), Worklog cập nhật theo ngày (>= 8 giờ) và giữ chi phí Learner Lab ở mức tối ưu.

---

## 2. Thiết kế và Cài đặt Chức năng Cốt lõi

### 2.1 Hàm AWS Lambda `dlp-lite-scanner`
Mã nguồn đặt tại [`lambda/dlp_scanner/lambda_function.py`](../../lambda/dlp_scanner/lambda_function.py) (chỉ dùng thư viện chuẩn Python và `boto3` có sẵn trên Lambda Python 3.12, không cần cài thư viện ngoài):

| Thành phần / Hàm | Vai trò xử lý |
| :--- | :--- |
| `is_valid_luhn(number_str)` | Xác thực chuỗi 13-19 chữ số bằng thuật toán Luhn (Mod-10) để loại bỏ dãy số ngẫu nhiên như mã vận đơn, mã đơn hàng. |
| `mask_value(kind, raw)` | Che giấu ký tự nhạy cảm trước khi lưu DynamoDB và gửi Email SNS (ví dụ: `4111-****-****-1111`, `079******123`, `091****678`, `ng***@example.com`). |
| `scan_text(content)` | Quét lần lượt `CARD` (có Luhn) -> `CCCD` (12 chữ số bắt đầu bằng `0`, bỏ qua vị trí trùng số thẻ) -> `PHONE` (đầu số di động VN `03/05/07/08/09` hoặc `+84`) -> `EMAIL`, sau đó phân loại `NONE` / `LOW` / `MEDIUM` / `HIGH`. |
| `check_bucket_public(s3, bucket)` | Kiểm tra đủ 3 lớp phơi nhiễm công khai: `GetBucketPolicyStatus` (`IsPublic`), `GetBucketAcl` (`AllUsers`/`AuthenticatedUsers`) và `GetPublicAccessBlock` (4 cờ chặn public). |
| `apply_object_tags(...)` | Gắn S3 Object Tags `Sensitivity` (`NONE`/`LOW`/`MEDIUM`/`HIGH`) và `ScanStatus` (`SCANNED`/`SKIPPED`/`ERROR`). |
| `send_sns_alert(...)` | Gửi email cảnh báo `[CRITICAL]` khi bucket public chứa tệp nhạy cảm (`LOW`/`MEDIUM`/`HIGH`), hoặc `[HIGH]` khi phát hiện dữ liệu mức `HIGH` trên bucket private. |
| `lambda_handler(event, context)` | Nhận sự kiện EventBridge `Object Created`, bỏ qua tệp không phải văn bản hoặc vượt quá 5 MB (`SKIPPED`), thực thi quét, gắn tag, gửi SNS nếu cần và ghi bản ghi vào bảng `DLPScanReports` (PK `scanId`). |

### 2.2 Kết quả Unit Test cục bộ (`tests/test_dlp_scanner.py`)
Trước khi đưa lên AWS, chạy `python -m unittest discover -s tests -v` với 9 test case (kiểm tra thuật toán Luhn, hàm masking, 4 tệp `data/dummy/`, kịch bản bucket private/public và file không hỗ trợ `.png`):
- Kết quả: **9/9 PASS** trong `0.011s`.
- Đảm bảo 100% không lưu nguyên văn CCCD hay số thẻ trong trường `maskedSamples`.

### 2.3 Bộ script triển khai và kiểm thử Tuần 2 (`scripts/week2/`)
- [`01-deploy-week2.sh`](../../scripts/week2/01-deploy-week2.sh): đóng gói zip `lambda_function.py`, tạo/cập nhật Lambda `dlp-lite-scanner` (`python3.12`, `LabRole`, timeout `30s`, RAM `256 MB`, gắn 3 tag chuẩn), tạo EventBridge Rule `dlp-lite-s3-upload-rule` lọc `source=aws.s3`, `detail-type=Object Created`, `bucket=s3-dlp-lite-24110357` và cấp quyền `events.amazonaws.com` gọi Lambda.
- [`02-test-week2.sh`](../../scripts/week2/02-test-week2.sh): tự động upload 4 tệp dummy vào `uploads/`, kiểm tra S3 Object Tags, chạy kịch bản public bucket có kiểm soát (`public-test/sample_contact.csv`), tự động khôi phục Block All Public Access (4/4 `True`) bằng cơ chế `trap restore_private EXIT` và in bảng báo cáo từ DynamoDB.
- [`99-cleanup-week2.sh`](../../scripts/week2/99-cleanup-week2.sh): gỡ Target, xóa EventBridge Rule và xóa hàm Lambda khi cần dọn dẹp.

---

## 3. Kết quả Triển khai và Kiểm thử Thực tế trên AWS Learner Lab

Quá trình triển khai và kiểm thử chạy thật trên **AWS CloudShell (`us-east-1`, Account `3434-0962-2108`)** tối `17/12/2026` (23:33 - 00:06 GMT+7):

### 3.1 Triển khai Lambda và EventBridge Rule

![Hình 1. Chạy 01-deploy-week2.sh trên AWS CloudShell](../../evidence/week2/01-cloudshell-deploy-week2.png)
*Hình 1: Chạy `01-deploy-week2.sh` thành công lúc 23:33:42 ngày 17/12/2026, tạo `dlp-lite-scanner` (dùng `LabRole`) và EventBridge Rule `dlp-lite-s3-upload-rule`.*

![Hình 2. Biến môi trường của hàm Lambda dlp-lite-scanner](../../evidence/week2/03a-lambda-env-vars.png)
*Hình 2: Biến môi trường `DDB_TABLE=DLPScanReports` và `SNS_TOPIC_ARN=arn:aws:sns:us-east-1:343409622108:dlp-lite-alerts` trên AWS Lambda Console.*

![Hình 3. Trigger EventBridge và Execution role LabRole của Lambda](../../evidence/week2/03b-lambda-role-trigger.png)
*Hình 3: Hàm `dlp-lite-scanner` kết nối trực tiếp với trigger EventBridge và chạy bằng `LabRole` có sẵn của Learner Lab.*

![Hình 4. Cấu hình EventBridge Rule dlp-lite-s3-upload-rule](../../evidence/week2/04-eventbridge-rule.png)
*Hình 4: EventBridge Rule `dlp-lite-s3-upload-rule` ở trạng thái `Enabled`, lọc sự kiện `Object Created` từ bucket `s3-dlp-lite-24110357` (tránh vòng lặp vô hạn khi gắn Object Tag).*

### 3.2 Kiểm thử tự động 4 tệp dữ liệu giả và kịch bản Public Bucket có kiểm soát

![Hình 5. Chạy 02-test-week2.sh đạt PASSED=7, FAILED=0](../../evidence/week2/02-cloudshell-test-pass.png)
*Hình 5: Script `02-test-week2.sh` đạt 7/7 PASS lúc 23:35:58 ngày 17/12/2026, hiển thị đủ 5 bản ghi DynamoDB và xác nhận đã khôi phục Block All Public Access (4/4 True).*

![Hình 6. S3 Object Tags của uploads/clean_document.txt](../../evidence/week2/05a-s3-tag-clean-none.png)
*Hình 6: Tệp sạch `uploads/clean_document.txt` được gắn tag `Sensitivity=NONE`, `ScanStatus=SCANNED`.*

![Hình 7. S3 Object Tags của uploads/sample_contact.csv](../../evidence/week2/05b-s3-tag-contact-medium.png)
*Hình 7: Tệp `uploads/sample_contact.csv` (Email + SĐT) được gắn tag `Sensitivity=MEDIUM`, `ScanStatus=SCANNED`.*

![Hình 8. S3 Object Tags của uploads/sample_customer_pii.json](../../evidence/week2/05c-s3-tag-pii-high.png)
*Hình 8: Tệp `uploads/sample_customer_pii.json` (CCCD + số thẻ Luhn hợp lệ + SĐT + Email) được gắn tag `Sensitivity=HIGH`, `ScanStatus=SCANNED`.*

![Hình 9. S3 Object Tags của uploads/sample_invalid_luhn.txt](../../evidence/week2/05d-s3-tag-invalid-luhn-none.png)
*Hình 9: Tệp `uploads/sample_invalid_luhn.txt` (3 dãy 16 số sai Luhn checksum) được gắn tag `Sensitivity=NONE`, `ScanStatus=SCANNED` (không báo động giả).*

### 3.3 Báo cáo DynamoDB, Cảnh báo Email SNS và Khôi phục Bảo mật Bucket

![Hình 10. Bảng DynamoDB DLPScanReports ghi nhận 5 bản ghi](../../evidence/week2/06-dynamodb-scan-reports.png)
*Hình 10: Bảng `DLPScanReports` trên DynamoDB Console ghi nhận đủ 5 lượt quét, mẫu PII đã che ký tự (`maskedSamples`), đánh dấu đúng `isBucketPublic=true` và `alertSent=true` cho kịch bản public bucket.*

![Hình 11. Email cảnh báo SNS mức HIGH cho uploads/sample_customer_pii.json](../../evidence/week2/07a-sns-email-high.png)
*Hình 11: Email cảnh báo `[HIGH][DLP-Lite]` gửi tới `24110357@student.hcmute.edu.vn` lúc 23:36 ngày 17/12/2026, liệt kê đủ 8 mục PII đã che ký tự (`CARD`, `CCCD`, `EMAIL`, `PHONE`) và trạng thái `Bucket Public: False (Private)`.*

![Hình 12. Email cảnh báo SNS mức CRITICAL cho kịch bản Public Bucket](../../evidence/week2/07b-sns-email-critical-public.png)
*Hình 12: Email cảnh báo khẩn cấp `[CRITICAL][DLP-Lite]` cho `public-test/sample_contact.csv` lúc 23:36 ngày 17/12/2026, phát hiện `Bucket Public: True (BucketPolicyPublic, BlockPublicAccessDisabled)` kèm khuyến nghị bật lại Block Public Access ngay lập tức.*

![Hình 13. Xác nhận bật lại Block All Public Access và xóa Bucket Policy tạm](../../evidence/week2/08-s3-bpa-restored.png)
*Hình 13: Sau khi kiểm thử xong, bucket `s3-dlp-lite-24110357` đã khôi phục `Block all public access: On` (4/4) và `Bucket policy: No policy to display`.*

### 3.4 CloudWatch Logs và Chi phí Learner Lab Tuần 2

![Hình 14. CloudWatch Logs của hàm Lambda dlp-lite-scanner](../../evidence/week2/09-cloudwatch-lambda-logs.png)
*Hình 14: Log thực thi trên `/aws/lambda/dlp-lite-scanner` ghi nhận rõ 2 lượt gửi SNS `[ALERT]` kèm số liệu hiệu năng: `2101.67 ms` / `97 MB` (cold start) và `622.05 ms` / `98 MB` (warm).*

![Hình 15. Ngân sách AWS Academy Learner Lab cuối Tuần 2](../../evidence/week2/10-learner-lab-budget-w2.png)
*Hình 15: Ngân sách Learner Lab sau khi triển khai và chạy kiểm thử toàn bộ luồng Tuần 2 vẫn ở mức `Used $0 of $50`.*

---

## 4. Bảng Tổng hợp Kết quả Kiểm thử Tuần 2

| STT | Kịch bản / Tệp kiểm thử | Trạng thái Bucket | Kỳ vọng Tag | Kết quả Tag thực tế | Số mục PII | Cảnh báo Email SNS | Trạng thái |
| :---: | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| 1 | `uploads/clean_document.txt` | Private | `NONE` | `Sensitivity=NONE`, `ScanStatus=SCANNED` | 0 | Không gửi (`False`) | **PASS** |
| 2 | `uploads/sample_contact.csv` | Private | `MEDIUM` | `Sensitivity=MEDIUM`, `ScanStatus=SCANNED` | 6 (`EMAIL`, `PHONE`) | Không gửi (`False`) | **PASS** |
| 3 | `uploads/sample_customer_pii.json` | Private | `HIGH` | `Sensitivity=HIGH`, `ScanStatus=SCANNED` | 8 (`CARD`, `CCCD`, `EMAIL`, `PHONE`) | Có (`[HIGH]`, 23:36 17/12) | **PASS** |
| 4 | `uploads/sample_invalid_luhn.txt` | Private | `NONE` | `Sensitivity=NONE`, `ScanStatus=SCANNED` | 0 (Luhn lọc sạch 3 dãy giả) | Không gửi (`False`) | **PASS** |
| 5 | `public-test/sample_contact.csv` | Public tạm (~15s) | `MEDIUM` + Alert | `Sensitivity=MEDIUM`, `ScanStatus=SCANNED` | 6 (`EMAIL`, `PHONE`) | Có (`[CRITICAL]`, 23:36 17/12) | **PASS** |
| 6 | Khôi phục bảo mật sau test public | Private lại | BPA 4/4 `On`, xóa policy | `Block all public access: On`, `No policy` | - | - | **PASS** |

**Ghi nhận hiệu năng từ CloudWatch Logs (Memory cấu hình `256 MB`):**
- Lượt chạy cold start (`uploads/sample_customer_pii.json`): Duration `2101.67 ms`, Max Memory Used `97 MB`.
- Lượt chạy warm (`public-test/sample_contact.csv`): Duration `622.05 ms`, Max Memory Used `98 MB`.
- Chi phí AWS Academy Learner Lab cuối Tuần 2: **`Used $0 of $50`**.

---

## 5. Khó khăn Thực tế và Cách Giải quyết

| STT | Khó khăn gặp phải | Nguyên nhân | Cách giải quyết |
| :---: | :--- | :--- | :--- |
| 1 | Lỗi `ModuleNotFoundError: No module named 'botocore'` khi chạy unit test cục bộ | Máy Windows cá nhân chưa cài `boto3`/`botocore` (chỉ có sẵn trên runtime AWS Lambda). | Thêm khối `try/except ImportError` cho `boto3`/`ClientError` trong `lambda_function.py` và mock client trong `tests/test_dlp_scanner.py` để unit test chạy độc lập không cần cài thêm gói. |
| 2 | Unit test báo sai số lượng PII trên `sample_customer_pii.json` (`7 != 8`) | Biểu thức `PHONE_RE` ban đầu chưa cho phép dấu cách ngay sau mã quốc gia `+84` nên bỏ sót số `+84 912 345 678`. | Cập nhật Regex thành `(?:\+84[ .-]*\|0)` để hỗ trợ khoảng trắng/gạch nối sau `+84`, chạy lại đạt 9/9 PASS. |
| 3 | Nguy cơ vòng lặp vô hạn khi Lambda gắn S3 Object Tag | Nếu kích hoạt Lambda trên mọi sự kiện S3, lệnh `put_object_tagging` có thể phát sinh sự kiện lặp lại. | Cấu hình EventBridge Rule chỉ lọc `detail-type = ["Object Created"]`, bỏ qua sự kiện `Object Tags Added`. |
| 4 | Khung "Summary of resources" trên tab Permissions của Lambda báo đỏ `iam:GetPolicy` | Chính sách hạn chế mặc định `VocLabPolicy` của Learner Lab không cho tài khoản sinh viên gọi `iam:GetPolicy`. | Xác nhận đây là giới hạn hiển thị giao diện của Learner Lab; hàm Lambda dùng `LabRole` vẫn thực thi đủ quyền S3, DynamoDB, SNS và CloudWatch Logs thành công (`7/7 PASS`). |

---

## 6. Nhật ký Công việc Tuần 2 (Tóm tắt)

Chi tiết đầy đủ theo từng ngày xem tại: [`docs/worklogs/week-02.md`](../worklogs/week-02.md).

| Sinh viên | Thời gian | Tổng giờ Tuần 2 | Yêu cầu tối thiểu | Trạng thái |
| :--- | :---: | :---: | :---: | :---: |
| Nguyễn Phước Minh Triết - 24110357 | `12/12` - `18/12/2026` | **10.5 giờ** | >= 8.0 giờ/tuần | **Đạt** |

---

## 7. Khai báo Sử dụng Công cụ AI (Phụ lục B)

| Phần công việc | Công cụ AI & Model | Nội dung đã hỏi / Mục đích sử dụng | Phần sinh viên đã kiểm tra, chỉnh sửa và hoàn thiện |
| :--- | :--- | :--- | :--- |
| Mã nguồn Lambda `dlp-lite-scanner` và bộ unit test cục bộ | Gemini (`Gemini 4 Neon`) | Gợi ý khung hàm Python quét PII (Regex + Luhn checksum, masking, kiểm tra public bucket) và unit test trên 4 tệp `data/dummy/`. | Đọc hiểu và rà soát từng hàm khớp 100% schema `DLPScanReports` và bộ tag Tuần 1; xử lý lỗi import `botocore` cục bộ, phát hiện và sửa lỗi Regex SĐT `+84 912 345 678` qua chạy unit test (đạt 9/9 PASS). |
| Bộ script triển khai & kiểm thử Tuần 2 (`scripts/week2/`) | Gemini (`Gemini 4 Neon`) | Gợi ý script AWS CLI đóng gói zip, tạo Lambda + EventBridge Rule, chạy test 4 file dummy + kịch bản public bucket có cơ chế tự khôi phục. | Rà soát đồng bộ tên tài nguyên, tăng thời gian chờ cold start lên 15s, chỉnh lại thông báo kết quả kiểm thử trong `02-test-week2.sh`, bổ sung `events tag-resource` an toàn; trực tiếp triển khai và chạy kiểm thử trên AWS Learner Lab (`3434-0962-2108`, `us-east-1`) đạt `7/7 PASS`, xác nhận 2 email cảnh báo SNS (`[HIGH]`, `[CRITICAL]`), kiểm tra CloudWatch Logs và thu thập 15 ảnh minh chứng thật. |
| Hỗ trợ rà soát trình bày báo cáo Tuần 2 | Gemini (`Gemini 4 Neon`) | Tổng hợp số liệu thực tế và định dạng báo cáo Tuần 2 (`.md`, `.docx`) theo đúng chuẩn trình bày Tuần 1. | Tự đối chiếu toàn bộ số liệu thực tế từ CloudShell, DynamoDB, CloudWatch Logs (`2101 ms` / `622 ms`), 2 Email SNS, ngân sách `$0/$50` và rà soát đồng bộ toàn bộ nội dung và số liệu trước khi đẩy lên GitHub. |

---

## 8. Kế hoạch Tuần 3 (`19/12` - `25/12/2026`)

1. **Giám sát với Amazon CloudWatch:** Cấu hình log retention ngắn (7 ngày) để tối ưu chi phí, đẩy custom metric hoặc Metric Filter (số lượt quét, số tệp nhạy cảm, lỗi Lambda), tạo CloudWatch Alarms kết nối SNS và dựng Dashboard **`DLP-Lite-Dashboard`**.
2. **Bảo mật và rà soát cấu hình:** Kiểm tra chặt quyền thực thi `LabRole`, mã hóa S3/DynamoDB, kiểm thử các trường hợp biên (file không hỗ trợ định dạng `.png`/`.pdf`, file trống, file tên có ký tự đặc biệt/khoảng trắng).
3. **Tự động hóa / IaC:** Đóng gói hạ tầng thành template **AWS CloudFormation** (hoặc bộ script deploy + cleanup thống nhất toàn hệ thống) để có thể tái lập hệ thống hoàn chỉnh từ đầu và kiểm chứng khả năng chạy lại.
