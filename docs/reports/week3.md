# Báo cáo Tiến độ Tuần 3 - Giám sát CloudWatch, Kiểm thử Biên và Đóng gói Hạ tầng (IaC)

- **Trường:** Trường Đại học Công nghệ Kỹ thuật Tp.HCM (HCMUTE)
- **Học phần:** Điện toán đám mây (Cloud Computing) - Đợt 2, HK1 2026-2027
- **Mã lớp học phần:** `261CLCO332779_04`
- **Đề tài:** Sensitive-Data Scanning on S3 (DLP-lite) Built In-House (Nhóm: Security & Compliance)
- **Giảng viên hướng dẫn:** TS. Huỳnh Xuân Phụng
- **Sinh viên thực hiện:** Nguyễn Phước Minh Triết - 24110357
- **Thời gian thực hiện:** `19/12/2026` - `25/12/2026`
- **Môi trường AWS:** AWS Academy Learner Lab | **Account ID:** `3434-0962-2108` | **Region:** `us-east-1` (N. Virginia)
- **GitHub Repository:** https://github.com/ChissZar/AWS-S3-DLP-Lite

---

## 1. Mục tiêu Tuần 3

Thực hiện đầy đủ các hạng mục theo nhận xét duyệt Tuần 2 và kế hoạch Tuần 3:
- **Giám sát với Amazon CloudWatch:** Cấu hình thời gian lưu log (Log Retention = 7 ngày) cho `/aws/lambda/dlp-lite-scanner` để tối ưu chi phí, tạo 3 Metric Filters (số tệp đã quét, số cảnh báo đã gửi, số tệp bỏ qua), tạo 3 CloudWatch Alarms kết nối Amazon SNS (`dlp-lite-alerts`) và dựng Dashboard `DLP-Lite-Dashboard`.
- **Kiểm thử trường hợp biên & rà soát bảo mật:** Xử lý chuẩn tên tệp chứa ký tự đặc biệt từ EventBridge, mở rộng unit test cục bộ (14/14 PASS) và kiểm thử thực tế trên AWS với tệp không hỗ trợ (`.png`, `.pdf`), tệp rỗng (0 byte), tệp mức `LOW` (chỉ có Email), tệp có khoảng trắng và ký tự đặc biệt (`bao cao+2026 (test) #1.txt`) cùng tệp kích hoạt Alarm (`HIGH`).
- **Đóng gói hạ tầng bằng Infrastructure as Code (IaC):** Xây dựng template **AWS CloudFormation** (`iac/cloudformation/dlp-lite-stack.yaml`) định nghĩa trọn vẹn 15 tài nguyên của hệ thống (tuân thủ giới hạn `LabRole`), kiểm chứng dựng mới hoàn chỉnh (`CREATE_COMPLETE`) và xóa sạch (`DELETE_COMPLETE`) trên stack song song.
- **Theo dõi chi phí và tài liệu hóa:** Kiểm tra AWS Cost Explorer theo từng dịch vụ và ngân sách Learner Lab, lưu đủ 17 ảnh minh chứng vào `evidence/week3/`, cập nhật Worklog theo ngày (>= 8 giờ) và khai báo AI đầy đủ.

---

## 2. Cấu hình Giám sát CloudWatch, Xử lý Trường hợp Biên và Template IaC

### 2.1 Xử lý tên tệp đặc biệt từ EventBridge và mở rộng Unit Test (`tests/test_dlp_scanner.py`)
- Khi rà soát mã nguồn `lambda/dlp_scanner/lambda_function.py`, phát hiện Amazon EventBridge gửi trường `detail.object.key` ở dạng nguyên bản (raw key, không URL-encode), khác với S3 Event Notification trực tiếp. Nếu gọi `urllib.parse.unquote_plus()` cho sự kiện EventBridge, ký tự `+` trong tên tệp (ví dụ `edge-cases/bao cao+2026 (test) #1.txt`) sẽ bị biến thành khoảng trắng và gây lỗi `NoSuchKey`.
- Hàm `extract_s3_event()` đã được cập nhật để giữ nguyên raw key cho nhánh EventBridge và chỉ giải mã `unquote_plus` cho nhánh S3 Notification trực tiếp.
- Bộ unit test cục bộ trong [`tests/test_dlp_scanner.py`](../../tests/test_dlp_scanner.py) được mở rộng từ 9 lên **14 test case** (bổ sung kiểm thử `.pdf` bị `SKIPPED`, tệp rỗng 0 byte `NONE`/`SCANNED`, tệp chỉ chứa Email `LOW`, tên tệp chứa dấu cách/`+`/`()`/`#` qua EventBridge và tệp vượt 5 MB bị `SKIPPED`). Kết quả chạy `python -m unittest discover -s tests -v`: **14/14 PASS** trong `0.102s`.

### 2.2 Kiến trúc Giám sát Amazon CloudWatch (`scripts/week3/01-setup-monitoring.sh`)

| Thành phần CloudWatch | Tên tài nguyên / Cấu hình | Mục đích |
| :--- | :--- | :--- |
| **Log Group Retention** | `/aws/lambda/dlp-lite-scanner` (`7 days` / `1 week`) | Tự động xóa log cũ sau 7 ngày, kiểm soát dung lượng lưu trữ CloudWatch Logs. |
| **Metric Filter 1** | `DLP-FilesScanned-Filter` (pattern `"[DONE]"`) -> `DLP-Lite/Scanner / DLP-FilesScanned` | Đếm số lượt quét hoàn tất tệp văn bản hợp lệ. |
| **Metric Filter 2** | `DLP-AlertsSent-Filter` (pattern `"[ALERT]"`) -> `DLP-Lite/Scanner / DLP-AlertsSent` | Đếm số cảnh báo PII mức `HIGH` / `CRITICAL` đã gửi qua SNS. |
| **Metric Filter 3** | `DLP-FilesSkipped-Filter` (pattern `"[SKIP]"`) -> `DLP-Lite/Scanner / DLP-FilesSkipped` | Đếm số tệp bị bỏ qua do sai định dạng (`.png`, `.pdf`, `.zip`) hoặc quá 5 MB. |
| **Alarm 1** | `dlp-lite-lambda-errors-alarm` (`AWS/Lambda Errors >= 1` trong 5 phút -> SNS) | Cảnh báo khi hàm Lambda gặp lỗi thực thi. |
| **Alarm 2** | `dlp-lite-high-pii-alert-alarm` (`DLP-AlertsSent >= 1` trong 5 phút -> SNS) | Cảnh báo tập trung qua CloudWatch Alarm khi phát sinh sự kiện rò rỉ PII. |
| **Alarm 3** | `dlp-lite-lambda-duration-alarm` (`AWS/Lambda Duration Max >= 10000 ms` trong 5 phút -> SNS) | Cảnh báo khi thời gian xử lý tiến sát giới hạn timeout (`30s`). |
| **Dashboard** | `DLP-Lite-Dashboard` (3 biểu đồ) | Theo dõi trực quan Invocations/Errors/Throttles, Duration Avg/Max và bộ 3 DLP Metrics. |

### 2.3 Template Infrastructure as Code - AWS CloudFormation (`iac/cloudformation/dlp-lite-stack.yaml`)
Template [`iac/cloudformation/dlp-lite-stack.yaml`](../../iac/cloudformation/dlp-lite-stack.yaml) đóng gói toàn bộ **15 tài nguyên** của kiến trúc Serverless + CloudWatch:
- **Lưu trữ & Dữ liệu (2 tài nguyên):** `DLPScanBucket` (Block Public Access 4/4, SSE-S3 AES256, Versioning, EventBridge Enabled), `DLPScanReportsTable` (DynamoDB On-Demand, PK `scanId`).
- **Cảnh báo (2 tài nguyên):** `DLPAlertsTopic`, `DLPAlertsEmailSubscription`.
- **Xử lý & Sự kiện (3 tài nguyên):** `DLPScannerFunction` (Python 3.12, dùng sẵn `LabRole` qua tham số `LabRoleArn`, không tạo IAM Role mới), `DLPS3UploadRule` (EventBridge lọc `Object Created`), `DLPAllowEventBridgePermission`.
- **Giám sát CloudWatch (8 tài nguyên):** `DLPScannerLogGroup` (retention 7 ngày), 3 `MetricFilter`, 3 `Alarm` kết nối SNS và `DLPOperationsDashboard`.
- Template hỗ trợ tham số `NameSuffix` (ví dụ `-iac`) giúp dựng thử nghiệm một stack song song hoàn chỉnh để kiểm chứng IaC mà không ảnh hưởng hệ thống chính đang chạy.

### 2.4 Bộ script triển khai và kiểm thử Tuần 3 (`scripts/week3/`)
- [`01-setup-monitoring.sh`](../../scripts/week3/01-setup-monitoring.sh): cập nhật Lambda phiên bản Tuần 3, đặt Log Retention 7 ngày, tạo 3 Metric Filters, 3 Alarms và Dashboard `DLP-Lite-Dashboard`.
- [`02-test-edge-cases.sh`](../../scripts/week3/02-test-edge-cases.sh): tải 6 tệp trường hợp biên lên `s3://s3-dlp-lite-24110357/edge-cases/`, kiểm tra S3 Object Tags và xác nhận đủ 4 hạng mục CloudWatch.
- [`03-test-cfn-iac.sh`](../../scripts/week3/03-test-cfn-iac.sh): chạy `validate-template`, tải gói zip Lambda lên `artifacts/`, dựng stack song song `dlp-lite-iac-test` (`NameSuffix=-iac`) đến `CREATE_COMPLETE`, sau đó dọn sạch version trong bucket `-iac` và xóa stack đến `DELETE_COMPLETE`.
- [`99-cleanup-monitoring.sh`](../../scripts/week3/99-cleanup-monitoring.sh): dọn dẹp Dashboard, 3 Alarms và 3 Metric Filters khi kết thúc môn học.

---

## 3. Kết quả Triển khai và Minh chứng Thực tế trên AWS Learner Lab

Toàn bộ kiểm thử được chạy trực tiếp trên **AWS CloudShell (`us-east-1`, Account `3434-0962-2108`)** tối `24/12/2026` (19:57 - 20:34 GMT+7):

### 3.1 Cấu hình CloudWatch và Kiểm thử Trường hợp Biên trên CloudShell

![Hình 1. Chạy 01-setup-monitoring.sh trên AWS CloudShell](../../evidence/week3/01-cloudshell-setup-monitoring.png)
*Hình 1: Chạy `01-setup-monitoring.sh` thành công lúc 19:57:28 ngày 24/12/2026, cập nhật Lambda và tạo đủ Log Retention 7 ngày, 3 Metric Filters, 3 Alarms và Dashboard `DLP-Lite-Dashboard`.*

![Hình 2. Chạy 02-test-edge-cases.sh đạt PASSED=10, FAILED=0](../../evidence/week3/02-cloudshell-edge-cases-pass.png)
*Hình 2: Script `02-test-edge-cases.sh` lúc 19:59:03 đạt `PASSED=10 | FAILED=0`, vượt qua đủ 6 tệp trường hợp biên và 4 kiểm tra cấu hình CloudWatch.*

### 3.2 Kiểm chứng Template CloudFormation IaC (`CREATE_COMPLETE` và `DELETE_COMPLETE`)

![Hình 3. Chạy 03-test-cfn-iac.sh kiểm chứng validate-template và dựng stack song song](../../evidence/week3/03-cloudshell-cfn-create.png)
*Hình 3: `03-test-cfn-iac.sh` kiểm tra cú pháp template hợp lệ, tải gói `artifacts/dlp-lite-scanner.zip` và dựng stack `dlp-lite-iac-test` (`NameSuffix=-iac`) với 15/15 tài nguyên `CREATE_COMPLETE`.*

![Hình 4. CloudFormation Console xác nhận 15/15 tài nguyên CREATE_COMPLETE](../../evidence/week3/04a-cfn-stack-create-complete.png)
*Hình 4: Giao diện CloudFormation Console hiển thị đầy đủ 15 tài nguyên của `dlp-lite-iac-test` ở trạng thái `CREATE_COMPLETE`.*

![Hình 5. Xóa stack kiểm thử dlp-lite-iac-test trên CloudShell](../../evidence/week3/04b-cloudshell-cfn-delete.png)
*Hình 5: Script tự động dọn sạch các phiên bản tệp trong bucket `-iac` và xóa stack `dlp-lite-iac-test` đạt `DELETE_COMPLETE`.*

![Hình 6. CloudFormation Console xác nhận 15/15 tài nguyên DELETE_COMPLETE](../../evidence/week3/04c-cfn-stack-delete-complete.png)
*Hình 6: Giao diện CloudFormation Console xác nhận toàn bộ 15 tài nguyên của stack kiểm thử đã xóa sạch (`DELETE_COMPLETE`), giữ nguyên vẹn hệ thống chính.*

### 3.3 Minh chứng CloudWatch Logs, Metric Filters, Alarms, Email SNS và Dashboard

![Hình 7. CloudWatch Log Group đặt Retention 1 week (7 ngày)](../../evidence/week3/05a-cloudwatch-log-retention.png)
*Hình 7: Log Group `/aws/lambda/dlp-lite-scanner` hiển thị `Retention: 1 week` (7 ngày), `Metric filters: 3`, dung lượng lưu trữ chỉ `2.99 KB`.*

![Hình 8. Danh sách 3 Metric Filters trong CloudWatch Logs](../../evidence/week3/05b-cloudwatch-metric-filters.png)
*Hình 8: 3 Metric Filters (`DLP-AlertsSent-Filter`, `DLP-FilesScanned-Filter`, `DLP-FilesSkipped-Filter`) hoạt động đúng, trong đó `DLP-AlertsSent-Filter` liên kết trực tiếp với alarm `dlp-lite-high-pii-alert-alarm`.*

![Hình 9. Danh sách 3 CloudWatch Alarms với Actions enabled](../../evidence/week3/06a-cloudwatch-alarms-list.png)
*Hình 9: Cả 3 CloudWatch Alarms (`dlp-lite-high-pii-alert-alarm`, `dlp-lite-lambda-errors-alarm`, `dlp-lite-lambda-duration-alarm`) đều có `Actions enabled` và trạng thái `OK` sau khi tự phục hồi.*

![Hình 10. Lịch sử chuyển trạng thái OK -> In alarm -> SNS -> OK của dlp-lite-high-pii-alert-alarm](../../evidence/week3/06b-cloudwatch-alarm-history.png)
*Hình 10: Tab History của `dlp-lite-high-pii-alert-alarm` ghi nhận trọn vẹn vòng đời: chuyển `OK to In alarm` lúc `13:00:07 UTC` (20:00:07 VN), thực thi thành công hành động gửi SNS `arn:aws:sns:us-east-1:343409622108:dlp-lite-alerts` và tự phục hồi `In alarm to OK` lúc `13:15:07 UTC`.*

![Hình 11. Email cảnh báo từ Amazon CloudWatch Alarm gửi qua SNS](../../evidence/week3/07-sns-cloudwatch-alarm-email.png)
*Hình 11: Email cảnh báo `ALARM: "dlp-lite-high-pii-alert-alarm" in US East (N. Virginia)` gửi tới `24110357@student.hcmute.edu.vn` lúc `20:00` ngày `24/12/2026` khi metric `DLP-Lite/Scanner / DLP-AlertsSent` chạm ngưỡng `1.0 >= 1.0`.*

![Hình 12. Dashboard DLP-Lite-Dashboard hiển thị dữ liệu thực tế trên cả 3 biểu đồ](../../evidence/week3/08-cloudwatch-dashboard.png)
*Hình 12: Dashboard `DLP-Lite-Dashboard` hiển thị đầy đủ số liệu khớp tuyệt đối với kịch bản chạy: khung `12:55 UTC` có `6` Invocations (`4` `DLP-FilesScanned` + `2` `DLP-FilesSkipped`, `1` `DLP-AlertsSent`, `Errors=0`, `Throttles=0`, Max `2.1 sec`, Avg `1.2 sec`); khung `13:00 UTC` có `1` Invocation (tệp `.zip` artifact -> `1` `DLP-FilesSkipped`, `285.2 ms`).*

### 3.4 Xác nhận S3 Object Tags cho các Trường hợp Biên

![Hình 13. S3 Object Tags của edge-cases/sample_doc.pdf](../../evidence/week3/09a-s3-edge-pdf-skipped.png)
*Hình 13: Tệp `edge-cases/sample_doc.pdf` (`application/pdf`) được bỏ qua an toàn với `Sensitivity=NONE`, `ScanStatus=SKIPPED`.*

![Hình 14. S3 Object Tags của edge-cases/email_only.txt](../../evidence/week3/09b-s3-edge-email-low.png)
*Hình 14: Tệp `edge-cases/email_only.txt` (chỉ chứa Email) được phân loại đúng mức `Sensitivity=LOW`, `ScanStatus=SCANNED`.*

![Hình 15. S3 Object Tags của tệp tên chứa ký tự đặc biệt bao cao+2026 (test) #1.txt](../../evidence/week3/09c-s3-edge-special-chars.png)
*Hình 15: Tệp `edge-cases/bao cao+2026 (test) #1.txt` (chứa khoảng trắng, `+`, `()`, `#`) được xử lý trọn vẹn không lỗi `NoSuchKey`, gắn đúng `Sensitivity=MEDIUM`, `ScanStatus=SCANNED`.*

### 3.5 Kiểm tra Chi phí AWS Cost Explorer và Ngân sách Learner Lab Tuần 3

![Hình 16. AWS Cost Explorer tháng 12/2026 hiển thị 8 dịch vụ đều $0.00](../../evidence/week3/10a-aws-cost-explorer-w3.png)
*Hình 16: AWS Cost Explorer (`2026-12-01` đến `2026-12-24`) ghi nhận đủ 8 dịch vụ sử dụng (`S3`, `CloudWatch`, `CloudWatch Events`, `DynamoDB`, `CloudShell`, `CloudFormation`, `Lambda`, `SNS`) với tổng chi phí `$0.00`.*

![Hình 17. Ngân sách AWS Academy Learner Lab cuối Tuần 3](../../evidence/week3/10b-learner-lab-budget-w3.png)
*Hình 17: Ngân sách AWS Academy Learner Lab sau toàn bộ quá trình triển khai, kiểm thử biên, CloudWatch và CloudFormation IaC vẫn giữ mức `Used $0 of $50`.*

---

## 4. Bảng Tổng hợp Kiểm thử Trường hợp Biên, Giám sát và Bảo mật Tuần 3

### 4.1 Kết quả 6 trường hợp biên, 4 hạng mục CloudWatch và CloudFormation IaC

| STT | Hạng mục / Tệp kiểm thử | Kỳ vọng | Kết quả thực tế trên AWS | Trạng thái |
| :---: | :--- | :--- | :--- | :---: |
| 1 | `edge-cases/sample_image.png` | Bỏ qua tệp nhị phân (`NONE` / `SKIPPED`) | `Sensitivity=NONE`, `ScanStatus=SKIPPED` | **PASS** |
| 2 | `edge-cases/sample_doc.pdf` | Bỏ qua tệp PDF (`NONE` / `SKIPPED`) | `Sensitivity=NONE`, `ScanStatus=SKIPPED` | **PASS** |
| 3 | `edge-cases/empty_file.txt` | Không lỗi trên tệp 0 byte (`NONE` / `SCANNED`) | `Sensitivity=NONE`, `ScanStatus=SCANNED` | **PASS** |
| 4 | `edge-cases/email_only.txt` | Phân loại mức `LOW` (`LOW` / `SCANNED`) | `Sensitivity=LOW`, `ScanStatus=SCANNED` | **PASS** |
| 5 | `edge-cases/bao cao+2026 (test) #1.txt` | Giữ nguyên raw key có `+`, `()`, `#` (`MEDIUM` / `SCANNED`) | `Sensitivity=MEDIUM`, `ScanStatus=SCANNED` | **PASS** |
| 6 | `edge-cases/trigger_alarm_pii.json` | Quét mức `HIGH` và kích hoạt CloudWatch Alarm -> SNS | `Sensitivity=HIGH`, `ScanStatus=SCANNED`; Alarm `In alarm` lúc `13:00:07 UTC` & gửi Email SNS lúc `20:00` | **PASS** |
| 7 | CloudWatch Log Retention | `7 days` (`1 week`) | `/aws/lambda/dlp-lite-scanner` = `1 week` (`2.99 KB`) | **PASS** |
| 8 | CloudWatch Metric Filters | `>= 3` filters (`DLP-Lite/Scanner`) | Đủ `3` filters (`FilesScanned`, `AlertsSent`, `FilesSkipped`) | **PASS** |
| 9 | CloudWatch Alarms | `>= 3` alarms kết nối SNS `dlp-lite-alerts` | Đủ `3` alarms, `Actions enabled`, kiểm chứng xong `OK -> In alarm -> OK` | **PASS** |
| 10 | CloudWatch Dashboard (`DLP-Lite-Dashboard`) | Dashboard tồn tại và hiển thị đủ 3 biểu đồ | `DLP-Lite-Dashboard` hiển thị đầy đủ dữ liệu thực tế (`6` + `1` invocations, `Errors=0`) | **PASS** |
| 11 | CloudFormation IaC (`dlp-lite-iac-test`) | Validate, dựng và xóa sạch stack song song | `validate-template` hợp lệ; `15/15` tài nguyên `CREATE_COMPLETE` -> `DELETE_COMPLETE` | **PASS** |

### 4.2 Rà soát Bảo mật và Chi phí Tuần 3

| Hạng mục rà soát | Trạng thái xác nhận |
| :--- | :--- |
| Quyền IAM (`LabRole`) | Toàn bộ Lambda và CloudFormation đều tái sử dụng `LabRole` có sẵn, không tạo IAM User/Role hay Access Key mới. |
| Bảo vệ Amazon S3 | Bucket `s3-dlp-lite-24110357` bật `Block all public access: On (4/4)`, mã hóa SSE-S3 AES256, Versioning bật và không có Bucket Policy công khai. |
| Bảo vệ dữ liệu trong DynamoDB & SNS | Chỉ lưu dữ liệu đã che ký tự (`maskedSamples`), không lưu nguyên văn CCCD hoặc số thẻ; toàn bộ tệp kiểm thử là dữ liệu giả. |
| Kiểm tra bí mật trong Git | Không có AWS Key, mật khẩu hoặc token nào được commit; mọi tài nguyên đều gắn đủ 3 tag chuẩn (`Project`, `Owner`, `Environment`). |
| Chi phí thực tế (Cost Explorer & Learner Lab) | Cost Explorer tháng 12/2026 (`8` dịch vụ): **`$0.00`**; Ngân sách Learner Lab: **`Used $0 of $50`**. |

---

## 5. Khó khăn Thực tế và Cách Giải quyết

| STT | Khó khăn gặp phải | Nguyên nhân | Cách giải quyết |
| :---: | :--- | :--- | :--- |
| 1 | Nguy cơ lỗi `NoSuchKey` khi tên tệp trên S3 chứa dấu `+` | EventBridge S3 `Object Created` truyền raw key nguyên bản (khác với S3 Notification trực tiếp có URL-encode), nên gọi `unquote_plus` sẽ đổi `+` thành khoảng trắng. | Tách nhánh xử lý trong `extract_s3_event()`: giữ nguyên key từ EventBridge, chỉ dùng `unquote_plus` cho S3 `Records`; xác nhận chạy thật thành công với `bao cao+2026 (test) #1.txt`. |
| 2 | Xóa stack CloudFormation bị lỗi nếu S3 Bucket có Versioning chứa dữ liệu | CloudFormation không tự xóa S3 Bucket còn object hoặc object version. | Bổ sung đoạn tự động xóa sạch `Versions` và `DeleteMarkers` của bucket `-iac` trong `03-test-cfn-iac.sh` trước khi gọi `delete-stack`, giúp stack đạt `DELETE_COMPLETE` sạch sẽ. |
| 3 | CloudWatch Alarm tự động chuyển về `OK` sau chu kỳ cảnh báo nên không thấy trạng thái `In alarm` ở màn hình danh sách | Alarm `dlp-lite-high-pii-alert-alarm` dùng `TreatMissingData=notBreaching`, sau khi kích hoạt `In alarm` lúc `13:00:07 UTC` và gửi Email SNS thì tự phục hồi về `OK` lúc `13:15:07 UTC` khi không còn sự kiện mới. | Đối chiếu tab **History** của Alarm kết hợp Email cảnh báo trong Gmail để xác minh trọn vẹn vòng đời `OK -> In alarm -> SNS -> OK`. |

---

## 6. Nhật ký Công việc Tuần 3 (Tóm tắt)

Chi tiết đầy đủ theo từng ngày xem tại: [`docs/worklogs/week-03.md`](../worklogs/week-03.md).

| Sinh viên | Thời gian | Tổng giờ Tuần 3 | Yêu cầu tối thiểu | Trạng thái |
| :--- | :---: | :---: | :---: | :---: |
| Nguyễn Phước Minh Triết - 24110357 | `19/12` - `25/12/2026` | **10.5 giờ** | >= 8.0 giờ/tuần | **Đạt** |

---

## 7. Khai báo Sử dụng Công cụ AI (Phụ lục B)

| Phần công việc | Công cụ AI & Model | Nội dung đã hỏi / Mục đích sử dụng | Phần sinh viên đã kiểm tra, chỉnh sửa và hoàn thiện |
| :--- | :--- | :--- | :--- |
| Mở rộng unit test biên và template CloudFormation IaC | Gemini (`Gemini 4 Neon`) | Gợi ý bổ sung các test case biên cho `tests/test_dlp_scanner.py` và khung template YAML CloudFormation (`iac/cloudformation/dlp-lite-stack.yaml`) gom 15 tài nguyên sử dụng `LabRole`. | Rà soát sửa logic `extract_s3_event` giữ nguyên raw key từ EventBridge (không làm hỏng dấu `+`), chạy đạt 14/14 unit test cục bộ; kiểm tra lại toàn bộ tài nguyên YAML dùng đúng `LabRoleArn` và tham số `NameSuffix` để kiểm thử song song an toàn. |
| Bộ script giám sát CloudWatch, test biên và test IaC (`scripts/week3/`) | Gemini (`Gemini 4 Neon`) | Gợi ý 4 script AWS CLI chạy trên CloudShell để cấu hình Log Retention 7 ngày, 3 Metric Filters, 3 Alarms, Dashboard `DLP-Lite-Dashboard`, kiểm thử 6 tệp biên và dựng/xóa stack CloudFormation song song. | Chỉnh thông điệp log và điều kiện kiểm tra nhất quán giữa các script, bổ sung bước xóa S3 object version trước khi xóa stack `-iac`; trực tiếp chạy toàn bộ trên AWS Learner Lab (`3434-0962-2108`, `us-east-1`) đạt `PASSED=10 \| FAILED=0`, xác nhận dựng/xóa sạch 15/15 tài nguyên CloudFormation, xác minh lịch sử Alarm + Email SNS + Dashboard + Cost Explorer (`$0.00`) và chụp đủ 17 ảnh minh chứng thật. |
| Tổng hợp và trình bày báo cáo Tuần 3 | Gemini (`Gemini 4 Neon`) | Tổng hợp bảng số liệu kiểm thử biên, lịch sử CloudWatch Alarm, kết quả CloudFormation IaC và 17 ảnh minh chứng thành khung báo cáo Tuần 3 (`.md`, `.docx`) theo đúng chuẩn trình bày Tuần 1-2. | Tự đối chiếu từng số liệu thực tế (6 + 1 invocations trên Dashboard, mốc `13:00:07 UTC` / `13:15:07 UTC` của Alarm, 8 dịch vụ Cost Explorer `$0.00`, ngân sách `$0/$50`), chỉnh sửa lại nội dung báo cáo và kiểm tra đồng bộ toàn bộ tài liệu trước khi commit lên GitHub. |

---

## 8. Kế hoạch Tuần 4 (`26/12/2026` - `01/01/2027`)

1. **Kiểm thử tổng thể cuối kỳ (End-to-End):** Chạy kiểm thử đồng bộ toàn bộ luồng (4 tệp dummy, kịch bản public bucket có kiểm soát, 6 tệp trường hợp biên, CloudWatch Alarms/Dashboard và đối chiếu bảng DynamoDB `DLPScanReports`).
2. **Kiểm tra chi phí cuối đợt & Dọn dẹp sạch tài nguyên:** Xuất báo cáo AWS Cost Explorer cuối đợt, chạy tuần tự các script cleanup (`99-cleanup-monitoring.sh` -> `99-cleanup-week2.sh` -> `99-cleanup-week1.sh`), xác nhận trên Console tất cả tài nguyên đã xóa sạch (0 tài nguyên thừa, tránh phát sinh phí) và chụp ảnh minh chứng cleanup.
3. **Hoàn thiện Báo cáo tổng kết và Video Demo:** Hoàn thiện Báo cáo cuối kỳ (15-30 trang, đầy đủ kiến trúc, triển khai, kiểm thử, bảo mật, chi phí, Worklog tổng hợp 4 tuần và Khai báo AI), quay Video Demo thực tế <= 10 phút minh họa toàn bộ hệ thống và kiểm tra toàn bộ repo GitHub trước hạn nộp cuối đợt.
