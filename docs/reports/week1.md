# Báo cáo Tiến độ Tuần 1 - Tìm hiểu Dịch vụ, Thiết kế Kiến trúc và Dựng Nền tảng

- **Trường:** Trường Đại học Công nghệ Kỹ thuật Tp.HCM (HCMUTE)
- **Học phần:** Điện toán đám mây (Cloud Computing) - Đợt 2, HK1 2026-2027
- **Mã lớp học phần:** `261CLCO332779_04`
- **Đề tài:** Sensitive-Data Scanning on S3 (DLP-lite) Built In-House (Nhóm: Security & Compliance)
- **Giảng viên hướng dẫn:** TS. Huỳnh Xuân Phụng
- **Sinh viên thực hiện:** Nguyễn Phước Minh Triết - 24110357
- **Thời gian thực hiện:** `04/12/2026` - `11/12/2026`
- **Môi trường AWS:** AWS Academy Learner Lab | **Account ID:** `3434-0962-2108` | **Region:** `us-east-1` (N. Virginia)
- **GitHub Repository:** https://github.com/ChissZar/AWS-S3-DLP-Lite

---

## 1. Mục tiêu Tuần 1

Theo kế hoạch 4 tuần của đề tài và hướng dẫn đánh giá học phần, Tuần 1 tập trung hoàn thành các hạng mục sau:
- Tìm hiểu các dịch vụ AWS bắt buộc của đề tài (`S3`, `EventBridge`, `Lambda`, `DynamoDB`, `SNS`, `IAM LabRole`, `CloudWatch`) và các ràng buộc của AWS Academy Learner Lab.
- Thiết kế kiến trúc tổng thể theo hướng Serverless (không sử dụng Amazon Macie), vẽ sơ đồ kiến trúc v1 bằng icon chuẩn AWS.
- Khởi tạo Git repository có cấu trúc thư mục rõ ràng, `.gitignore` chặn thông tin nhạy cảm, quy ước đặt tên và gắn tag tài nguyên (`Project`, `Owner`, `Environment`).
- Chuẩn bị bộ tệp dữ liệu giả (100% synthetic dummy data) phục vụ kiểm thử.
- Viết script AWS CLI tự động dựng, kiểm tra và dọn dẹp hạ tầng nền tảng Tuần 1 (`S3`, `DynamoDB`, `SNS`, kiểm tra `LabRole`) và chạy triển khai thật trên AWS Learner Lab.
- Ghi nhận đầy đủ minh chứng (ảnh chụp có Account ID, Region, ngày giờ), nhật ký công việc (>= 8 giờ) và khai báo sử dụng AI minh bạch.

---

## 2. Tìm hiểu Dịch vụ AWS và Ràng buộc Learner Lab

### 2.1 Danh sách dịch vụ AWS sử dụng

| Dịch vụ AWS | Vai trò trong đề tài | Lý do lựa chọn | Giai đoạn |
| :--- | :--- | :--- | :---: |
| **Amazon S3** | Lưu tệp kiểm thử (dữ liệu giả), bật phát sự kiện sang EventBridge và lưu nhãn phân loại dạng Object Tag | Là dịch vụ lưu trữ mục tiêu của đề tài; hỗ trợ sẵn Block Public Access, mã hóa mặc định SSE-S3 (AES256), Versioning và tích hợp trực tiếp với EventBridge. | Tuần 1 |
| **Amazon DynamoDB** | Bảng `DLPScanReports` lưu kết quả quét từng tệp (chỉ lưu mẫu đã che ký tự) | Dịch vụ NoSQL managed dễ tích hợp từ Lambda qua `boto3`; chọn chế độ On-Demand (`PAY_PER_REQUEST`) nên gần như không phát sinh phí khi không có tải. | Tuần 1 |
| **Amazon SNS** | Topic `dlp-lite-alerts` gửi email cảnh báo tới `24110357@student.hcmute.edu.vn` | Hỗ trợ gửi thông báo qua Email tức thì mà không cần tự vận hành máy chủ mail. | Tuần 1 |
| **AWS IAM (`LabRole`)** | Quyền thực thi mặc định cho các thành phần AWS | Learner Lab cấm tạo IAM User/Group/Role mới nên sử dụng hoàn toàn `LabRole` có sẵn. | Tuần 1 |
| **Amazon EventBridge** | Rule `dlp-lite-s3-upload-rule` bắt sự kiện `Object Created` từ S3 để kích hoạt Lambda | Nằm trong danh sách dịch vụ bắt buộc của đề tài, dễ lọc sự kiện theo tên bucket và thuận tiện mở rộng lịch kiểm tra định kỳ nếu cần. | Tuần 2 |
| **AWS Lambda** | Hàm `dlp-lite-scanner` (Python 3.12) quét PII bằng Regex + Luhn, gắn S3 Object Tag, ghi DynamoDB, kiểm tra public bucket và gửi SNS | Kiến trúc Serverless chạy theo sự kiện, không cần duy trì EC2 liên tục nên tiết kiệm tối đa ngân sách Learner Lab. | Tuần 2 |
| **Amazon CloudWatch** | Lưu log thực thi của Lambda, theo dõi metric và tạo alarm giám sát | Tích hợp mặc định với Lambda, thuận tiện cho việc gỡ lỗi và kiểm thử giám sát ở Tuần 3. | Tuần 3 |

### 2.2 Lý do không dựng VPC / EC2 và không dùng Amazon Macie
- **Không dùng Amazon Macie:** Đề tài quy định rõ không nằm trong danh sách dịch vụ sử dụng; việc tự xây dựng bộ quét Regex + Luhn checksum bằng Python giúp chủ động nhận diện PII đặc thù Việt Nam (CCCD 12 số, SĐT VN) và tránh chi phí quét cố định của Macie.
- **Không tạo VPC / EC2 / NAT Gateway:** Toàn bộ 5 dịch vụ chính của đề tài đều là dịch vụ AWS Managed Serverless. Nếu đưa Lambda vào VPC riêng sẽ phải dựng thêm NAT Gateway hoặc VPC Endpoint (gây phát sinh chi phí theo giờ và dễ hao hụt ngân sách Learner Lab). Vì vậy, thiết kế giữ kiến trúc Serverless trực tiếp để tối ưu chi phí và đúng bản chất bài toán.

### 2.3 Kiểm tra tuân thủ giới hạn AWS Academy Learner Lab

| Quy định Learner Lab | Giới hạn | Áp dụng trong dự án | Kết quả |
| :--- | :--- | :--- | :---: |
| Region | Chỉ `us-east-1` hoặc `us-west-2` | Dùng `us-east-1` (script có bộ lọc chặn region khác) | Đạt |
| IAM | Không tạo User/Role mới; chỉ dùng `LabRole` | Dùng `arn:aws:iam::343409622108:role/LabRole` | Đạt |
| EC2 / EBS | <= 9 EC2, <= 32 vCPU, EBS <= 100 GB | 0 EC2, 0 EBS (thuần Serverless) | Đạt |
| Lambda Concurrency | <= 10 concurrent executions | Khối lượng kiểm thử nhỏ (1-5 file/lần) | Đạt |
| Dữ liệu kiểm thử | Chỉ dùng dữ liệu giả | 100% file tự tạo trong `data/dummy/` | Đạt |
| Bảo mật mã nguồn | Không commit credentials/keys | Có `.gitignore` chặn `.env`, `*.pem`, `credentials` | Đạt |

---

## 3. Thiết kế Kiến trúc và Quy ước Tag

### 3.1 Sơ đồ kiến trúc tổng thể (v1)

![Hình 1. Sơ đồ kiến trúc AWS-S3-DLP-Lite v1](../architecture/architecture.png)
*Hình 1: Sơ đồ kiến trúc Serverless tổng thể của hệ thống AWS-S3-DLP-Lite (v1, vẽ bằng draw.io).*

*(File nguồn draw.io: [`docs/architecture/architecture.drawio`](../architecture/architecture.drawio) | Tài liệu chi tiết: [`docs/architecture/architecture-design.md`](../architecture/architecture-design.md))*

**Luồng xử lý chính (1 luồng tinh gọn):**
1. Người dùng hoặc script kiểm thử tải file dữ liệu giả lên bucket `s3-dlp-lite-24110357`.
2. Amazon S3 (đã bật tích hợp EventBridge) phát sự kiện `Object Created` sang Amazon EventBridge (`dlp-lite-s3-upload-rule`).
3. EventBridge kích hoạt hàm AWS Lambda `dlp-lite-scanner` (Python 3.12, chạy bằng `LabRole`).
4. Lambda tải nội dung tệp văn bản, chạy bộ quét Regex + Luhn checksum (CCCD, SĐT, Email, số thẻ thanh toán), sau đó thực hiện 3 tác vụ:
   - **4a.** Gắn S3 Object Tag (`Sensitivity=NONE|LOW|MEDIUM|HIGH`, `ScanStatus=SCANNED`) lên chính file vừa tải lên.
   - **4b.** Lưu báo cáo quét (đã che ký tự, không lưu nguyên văn PII) vào bảng DynamoDB `DLPScanReports` (Partition Key: `scanId`).
   - **4c.** Kiểm tra cấu hình public của bucket; nếu phát hiện bucket public chứa file nhạy cảm (hoặc dữ liệu mức `HIGH`) thì gửi cảnh báo sang Amazon SNS `dlp-lite-alerts`.
5. Amazon SNS gửi email cảnh báo tới `24110357@student.hcmute.edu.vn`. Log của Lambda được đẩy về CloudWatch để phục vụ giám sát ở Tuần 3.

### 3.2 Quy ước đặt tên và gắn Tag tài nguyên

Chi tiết xem tại [`docs/guidelines/tagging-standards.md`](../guidelines/tagging-standards.md). Mọi tài nguyên AWS đều được gắn đủ 3 tag chuẩn:

| Tag Key | Tag Value | Mục đích |
| :--- | :--- | :--- |
| `Project` | `AWS-S3-DLP-Lite` | Phân biệt tài nguyên dự án trong Tag Editor và Cost Explorer |
| `Owner` | `24110357` | MSSV sinh viên phụ trách |
| `Environment` | `Dev` | Môi trường phát triển và kiểm thử |

---

## 4. Triển khai Hạ tầng Nền tảng và Kiểm thử trên AWS Learner Lab

### 4.1 Bộ script tự động hóa (AWS CloudShell)
Thay vì thao tác thủ công hoàn toàn trên Console, dự án xây dựng 3 script AWS CLI trong thư mục `scripts/week1/` (kèm `.gitattributes` ép định dạng `LF` cho `*.sh`):
- [`01-setup-foundation.sh`](../../scripts/week1/01-setup-foundation.sh): kiểm tra Region hợp lệ, xác thực STS/LabRole, tạo S3 bucket `s3-dlp-lite-24110357` (bật Block All Public Access, AES256, Versioning, EventBridge, gắn 3 tag, đồng bộ 4 file dữ liệu giả từ `data/dummy/`), tạo bảng DynamoDB `DLPScanReports` (`PAY_PER_REQUEST`, PK `scanId`, gắn 3 tag) và SNS Topic `dlp-lite-alerts` (gắn 3 tag, đăng ký email `24110357@student.hcmute.edu.vn`).
- [`02-verify-foundation.sh`](../../scripts/week1/02-verify-foundation.sh): kiểm tra tự động toàn bộ cấu hình bảo mật, thử ghi 2 phiên bản tệp kiểm chứng Versioning, kiểm tra trạng thái DynamoDB/SNS/Tags và chạy Negative Test chặn region ngoài danh sách (`ap-southeast-1`).
- [`99-cleanup-week1.sh`](../../scripts/week1/99-cleanup-week1.sh): xóa toàn bộ object versions trên S3 (dùng `boto3`), xóa bucket, bảng DynamoDB và SNS Topic khi cần dọn dẹp môi trường.

### 4.2 Kết quả triển khai thực tế và Minh chứng

Quá trình chạy thực tế trên **AWS CloudShell (`us-east-1`, Account `3434-0962-2108`)** sáng `11/12/2026` (08:07 - 08:51 GMT+7):

#### (1) Chạy script dựng hạ tầng và kiểm tra tự động (`PASSED=14 | FAILED=0`)
![Hình 2. Chạy 01-setup-foundation.sh trên AWS CloudShell](../../evidence/week1/01-cloudshell-setup.png)
*Hình 2: Khởi tạo thành công S3 `s3-dlp-lite-24110357` (upload 4 file dummy), DynamoDB `DLPScanReports` và SNS `dlp-lite-alerts` lúc 08:07:42 ngày 11/12/2026.*

![Hình 3. Chạy 02-verify-foundation.sh đạt PASSED=14, FAILED=0](../../evidence/week1/02-cloudshell-verify-pass.png)
*Hình 3: Sau khi xác nhận email SNS, script kiểm tra tự động đạt 14/14 PASS (bao gồm kiểm chứng Versioning 2 phiên bản và chặn region `ap-southeast-1`).*

#### (2) Xác nhận IAM `LabRole` có sẵn
![Hình 4. IAM LabRole trong AWS Learner Lab](../../evidence/week1/03-iam-labrole.png)
*Hình 4: Vai trò `LabRole` (`arn:aws:iam::343409622108:role/LabRole`) có sẵn trong tài khoản Learner Lab, không tạo mới IAM User/Role.*

#### (3) Amazon S3 (`s3-dlp-lite-24110357`): Cấu hình bảo mật, Versioning, EventBridge, Tags và Dữ liệu giả
![Hình 5. S3 Overview và Bucket Versioning Enabled](../../evidence/week1/04a-s3-overview-versioning.png)
*Hình 5: Thông tin bucket `s3-dlp-lite-24110357` tại `us-east-1` (tạo lúc 08:07:47), Bucket Versioning ở trạng thái Enabled.*

![Hình 6. S3 Tags chuẩn (3 tag)](../../evidence/week1/04b-s3-tags-encryption.png)
*Hình 6: 3 User-defined tags (`Environment=Dev`, `Owner=24110357`, `Project=AWS-S3-DLP-Lite`) đã được gắn đầy đủ.*

![Hình 7. S3 Amazon EventBridge On](../../evidence/week1/04c-s3-eventbridge.png)
*Hình 7: Tùy chọn gửi thông báo sự kiện sang Amazon EventBridge đã bật (`On`), sẵn sàng kết nối Rule ở Tuần 2.*

![Hình 8. S3 Block All Public Access On](../../evidence/week1/05-s3-block-public-access.png)
*Hình 8: Cả 4 thiết lập Block Public Access đều đang bật (`On`) đảm bảo an toàn mặc định ở Tuần 1.*

![Hình 9. 4 tệp dữ liệu giả trong dummy-samples/](../../evidence/week1/06a-s3-dummy-samples.png)
*Hình 9: 4 file dữ liệu giả (`clean_document.txt`, `sample_contact.csv`, `sample_customer_pii.json`, `sample_invalid_luhn.txt`) đã tải lên `dummy-samples/`.*

![Hình 10. Kiểm chứng S3 Versioning có 2 phiên bản](../../evidence/week1/06b-s3-versioning-2version.png)
*Hình 10: Bật Show versions tại `tests/versioning-check.txt` xác nhận S3 lưu đầy đủ 2 phiên bản riêng biệt (08:11:07 và 08:11:08).*

#### (4) Amazon DynamoDB (`DLPScanReports`) và Amazon SNS (`dlp-lite-alerts`)
![Hình 11. Bảng DynamoDB DLPScanReports](../../evidence/week1/07-dynamodb-table.png)
*Hình 11: Bảng `DLPScanReports` trạng thái `Active`, Capacity mode `On-demand`, Partition key `scanId (String)`.*

![Hình 12. SNS Topic dlp-lite-alerts đã Confirmed](../../evidence/week1/08-sns-topic-confirmed.png)
*Hình 12: Topic `dlp-lite-alerts` với Email subscription `24110357@student.hcmute.edu.vn` ở trạng thái `Confirmed`.*

#### (5) Tổng hợp Tài nguyên theo Tag và Chi phí Baseline Tuần 1
![Hình 13. Kiểm tra tài nguyên gắn tag qua Resource Groups Tagging API](../../evidence/week1/09-tag-editor-resources.png)
*Hình 13: Console Tag Editor bị SCP của Learner Lab chặn `resource-explorer:ListResourceTypes`; đã xử lý bằng CLI `aws resourcegroupstaggingapi get-resources` liệt kê đủ cả 3 tài nguyên (S3, DynamoDB, SNS) mang tag `Project=AWS-S3-DLP-Lite`, `Owner=24110357`, `Environment=Dev`.*

![Hình 14. Ngân sách AWS Academy Learner Lab Tuần 1](../../evidence/week1/10-billing-baseline.png)
*Hình 14: Ghi nhận chi phí baseline cuối Tuần 1 là `Used $0 of $50` nhờ sử dụng kiến trúc Serverless thuần.*

### 4.3 Bảng tổng hợp kết quả kiểm thử Tuần 1

| STT | Hạng mục kiểm thử | Kết quả | Minh chứng |
| :---: | :--- | :---: | :--- |
| 1 | Xác thực Account ID (`343409622108`), Region `us-east-1`, `LabRole` | PASS | `01-cloudshell-setup.png`, `03-iam-labrole.png` |
| 2 | S3: Block All Public Access (4/4), SSE-S3 (AES256), Versioning, EventBridge | PASS | `02-cloudshell-verify-pass.png`, `04a`-`05` |
| 3 | S3: Upload 4 file dữ liệu giả và kiểm chứng Versioning (2 phiên bản) | PASS | `06a-s3-dummy-samples.png`, `06b-s3-versioning-2version.png` |
| 4 | DynamoDB: `DLPScanReports` ACTIVE, On-Demand, PK `scanId`, đủ Tags | PASS | `02-cloudshell-verify-pass.png`, `07-dynamodb-table.png` |
| 5 | SNS: `dlp-lite-alerts` tồn tại, đủ Tags, Email `Confirmed` | PASS | `02-cloudshell-verify-pass.png`, `08-sns-topic-confirmed.png` |
| 6 | Lọc tài nguyên theo Tag (`Project=AWS-S3-DLP-Lite`) | PASS | `09-tag-editor-resources.png` |
| 7 | Negative Test: chạy script với region ngoài danh sách (`ap-southeast-1`) | PASS | `02-cloudshell-verify-pass.png` |
| 8 | Kiểm tra chi phí Learner Lab baseline | PASS (`$0 / $50`) | `10-billing-baseline.png` |

---

## 5. Khó khăn gặp phải và Cách giải quyết

| STT | Khó khăn thực tế | Nguyên nhân | Cách giải quyết |
| :---: | :--- | :--- | :--- |
| 1 | `git push` bị từ chối và xung đột merge ở file `README.md` | Trên GitHub đã có sẵn `first commit` (`019da29`) chứa `README.md` tạo từ PowerShell (UTF-16 nên Git nhận diện là binary). | Chạy `git fetch origin`, `git rebase origin/main`, chọn giữ bản `README.md` mới (`git checkout --theirs README.md`) và push lại thành lịch sử tuyến tính sạch. |
| 2 | Nguy cơ lỗi ký tự xuống dòng `\r` khi chạy script `.sh` tạo trên Windows lên CloudShell (Linux) | Windows mặc định dùng `CRLF` trong khi Bash trên Linux yêu cầu `LF`. | Bổ sung file `.gitattributes` quy định `*.sh text eol=lf` và kiểm tra chuyển đổi toàn bộ script sang `LF` trước khi commit. |
| 3 | Giao diện **Tag Editor** trên Console báo lỗi `AccessDenied` / `UnknownError` | Service Control Policy (SCP) của AWS Academy Learner Lab chặn quyền `resource-explorer:ListResourceTypes` (`p-gmli6avq`). | Sử dụng trực tiếp AWS CLI trên CloudShell (`aws resourcegroupstaggingapi get-resources --tag-filters Key=Project,Values=AWS-S3-DLP-Lite`) để kiểm tra và đối chiếu đủ cả 3 tài nguyên đã gắn tag. |

---

## 6. Nhật ký Công việc Tuần 1 (Tóm tắt)

Chi tiết đầy đủ xem tại: [`docs/worklogs/week-01.md`](../worklogs/week-01.md).

| Sinh viên | Thời gian | Tổng giờ Tuần 1 | Yêu cầu tối thiểu | Trạng thái |
| :--- | :---: | :---: | :---: | :---: |
| Nguyễn Phước Minh Triết - 24110357 | `04/12` - `11/12/2026` | **10.0 giờ** | >= 8.0 giờ/tuần | **Đạt** |

---

## 7. Khai báo Sử dụng Công cụ AI (Phụ lục B)

| Phần công việc | Công cụ AI & Model | Nội dung đã hỏi / Mục đích sử dụng | Phần sinh viên đã kiểm tra, chỉnh sửa và hoàn thiện |
| :--- | :--- | :--- | :--- |
| Tham khảo cấu trúc repo, thiết kế sơ bộ & mẫu dữ liệu giả | Gemini (`Gemini 4 Neon`) | Tham khảo đề xuất cấu trúc thư mục, phác thảo sơ bộ kiến trúc Serverless cho đề tài DLP-lite và gợi ý mẫu file dữ liệu giả. | Phân tích lại phạm vi đề tài và trực tiếp tinh gọn kiến trúc từ bản phác thảo ban đầu (2 bucket, 2 Lambda, GSI) về 1 luồng duy nhất (`s3-dlp-lite-24110357`, `DLPScanReports` PK `scanId`, `dlp-lite-scanner`); tự vẽ sơ đồ `architecture.drawio` và xuất `architecture.png` bằng bộ icon AWS chuẩn; trực tiếp biên tập lại toàn bộ tài liệu (`README.md`, `architecture-design.md`, `tagging-standards.md`, `data/dummy/README.md`) và kiểm tra thuật toán Luhn cho bộ số thẻ test. |
| Khung script AWS CLI Tuần 1 (`scripts/week1/`) | Gemini (`Gemini 4 Neon`) | Gợi ý khung script Bash AWS CLI khởi tạo, kiểm tra và dọn dẹp S3, DynamoDB, SNS trên AWS CloudShell. | Rà soát, tinh giản 3 script sang cú pháp AWS CLI trực tiếp khớp 100% với thiết kế 1 bucket / 1 bảng, bổ sung kiểm tra tag cho SNS Topic trong `02-verify-foundation.sh`, thêm `.gitattributes` chuẩn `LF`; xử lý xung đột Git rebase; trực tiếp triển khai trên AWS Learner Lab (`Account 3434-0962-2108`, `us-east-1`), xác nhận email SNS, chạy kiểm thử đạt `14/14 PASS`, tự xử lý lỗi SCP chặn Tag Editor bằng `aws resourcegroupstaggingapi get-resources` và thu thập 13 ảnh minh chứng thật. |
| Hỗ trợ rà soát trình bày báo cáo Tuần 1 | Gemini (`Gemini 4 Neon`) | Rà soát bố cục và hỗ trợ định dạng bảng biểu khi tổng hợp báo cáo Tuần 1 (`.md`, `.docx`). | Tự đối chiếu toàn bộ số liệu triển khai thực tế (Account ID, thời gian, ARN, kết quả kiểm thử, lỗi SCP Tag Editor, chi phí `$0/$50`) và rà soát từng file trước khi commit lên GitHub. |

---

## 8. Kế hoạch Tuần 2 (`12/12` - `18/12/2026`)

1. Viết mã nguồn Python cho hàm AWS Lambda `dlp-lite-scanner`:
   - Bộ quét Regex cho CCCD 12 số, SĐT Việt Nam, Email và số thẻ thanh toán kèm hàm xác thực **Luhn checksum**.
   - Hàm che giấu mẫu phát hiện (masking) trước khi ghi vào DynamoDB.
   - Logic gắn S3 Object Tag (`Sensitivity`, `ScanStatus`), ghi báo cáo vào bảng `DLPScanReports`, kiểm tra trạng thái public của bucket (`PublicAccessBlock`, Bucket Policy, ACL) và gửi cảnh báo qua SNS `dlp-lite-alerts`.
2. Triển khai hàm Lambda `dlp-lite-scanner` sử dụng `LabRole` và tạo EventBridge Rule `dlp-lite-s3-upload-rule` kết nối từ `s3-dlp-lite-24110357`.
3. Kiểm thử lần lượt 4 tệp dữ liệu giả trong `data/dummy/` và kịch bản mở public có kiểm soát để xác nhận cảnh báo email SNS hoạt động đúng, sau đó bật lại Block Public Access ngay lập tức.
