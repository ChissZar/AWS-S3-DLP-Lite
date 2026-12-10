# Thiết kế Kiến trúc Hệ thống (v1)

- **Đề tài:** Sensitive-Data Scanning on S3 (DLP-lite) Built In-House
- **Sinh viên thực hiện:** Nguyễn Phước Minh Triết - 24110357
- **GVHD:** TS. Huỳnh Xuân Phụng
- **Môi trường:** AWS Academy Learner Lab, Region `us-east-1`

---

## 1. Mục tiêu và phạm vi

Trong thực tế, tệp dữ liệu lưu trên Amazon S3 có thể vô tình chứa thông tin cá nhân như số CCCD, số điện thoại, email hoặc số thẻ thanh toán. Nếu bucket bị cấu hình mở công khai (public), dữ liệu này sẽ bị lộ.

Vì đề tài không sử dụng Amazon Macie, hệ thống sẽ tự xây dựng một giải pháp quét gọn nhẹ bằng các dịch vụ Serverless có sẵn trên AWS. Trong giai đoạn 4 tuần của môn học (Phase 1), hệ thống tập trung vào 4 đầu việc chính:
1. Tự động quét file mới tải lên S3 bằng Regex kết hợp kiểm tra Luhn checksum.
2. Gắn S3 Object Tag để đánh dấu mức độ nhạy cảm của file.
3. Lưu kết quả quét vào bảng DynamoDB để tra cứu.
4. Gửi email cảnh báo qua SNS khi phát hiện dữ liệu nhạy cảm, đặc biệt là khi bucket ở trạng thái public.

Toàn bộ dữ liệu dùng để thử nghiệm đều là dữ liệu giả tạo trong thư mục `data/dummy/`.

---

## 2. Sơ đồ kiến trúc và luồng hoạt động

![Sơ đồ kiến trúc v1](architecture.png)

*(File nguồn draw.io: [architecture.drawio](architecture.drawio))*

```mermaid
flowchart LR
    User["Người dùng / Script test<br/>(Chỉ dùng dữ liệu giả)"] -->|1. Upload file| S3["Amazon S3<br/>s3-dlp-lite-24110357"]
    S3 -->|2. Sự kiện Object Created| EB["Amazon EventBridge<br/>dlp-lite-s3-upload-rule"]
    EB -->|3. Kích hoạt| Lambda["AWS Lambda<br/>dlp-lite-scanner<br/>(LabRole)"]
    Lambda -->|4a. Đọc file và gắn Object Tag| S3
    Lambda -->|4b. Lưu kết quả quét| DDB[("Amazon DynamoDB<br/>DLPScanReports")]
    Lambda -->|4c. Gửi cảnh báo nếu có PII / Public Bucket| SNS["Amazon SNS<br/>dlp-lite-alerts"]
    SNS -->|5. Gửi Email| Mail["24110357@student.hcmute.edu.vn"]
    Lambda -.->|Ghi log| CW["Amazon CloudWatch"]
```

### Luồng xử lý chi tiết
1. Tải tệp dữ liệu giả lên bucket `s3-dlp-lite-24110357`.
2. Bucket S3 đã bật tính năng gửi thông báo sang EventBridge, tự động phát sự kiện `Object Created`.
3. EventBridge rule `dlp-lite-s3-upload-rule` lọc đúng sự kiện từ bucket của dự án và gọi hàm Lambda `dlp-lite-scanner`.
4. Hàm Lambda (chạy bằng `LabRole`) thực hiện lần lượt:
   - Tải nội dung tệp văn bản từ S3 (giới hạn các file text như `.txt`, `.csv`, `.json` dung lượng nhỏ để tránh quá tải bộ nhớ).
   - Quét nội dung bằng biểu thức chính quy (Regex) cho CCCD, số điện thoại, email, số thẻ thanh toán; riêng số thẻ thanh toán sẽ kiểm tra thêm thuật toán Luhn để tránh nhận nhầm các dãy 16 số thông thường (như mã đơn hàng).
   - Xác định mức độ nhạy cảm (`NONE`, `LOW`, `MEDIUM`, `HIGH`) và gắn Object Tag lên chính file đó trên S3.
   - Kiểm tra cấu hình public của bucket (kiểm tra `PublicAccessBlock`, bucket policy và ACL).
   - Lưu báo cáo quét vào bảng DynamoDB `DLPScanReports` (chỉ lưu mẫu đã che ký tự, ví dụ `4111-****-****-1111`).
   - Nếu bucket đang ở trạng thái public và file có dữ liệu nhạy cảm (hoặc file ở mức `HIGH`), gửi cảnh báo ngay qua SNS Topic `dlp-lite-alerts`.
5. Amazon SNS gửi thông báo tới email `24110357@student.hcmute.edu.vn`. Toàn bộ log thực thi của Lambda được lưu trên CloudWatch để phục vụ kiểm tra lỗi và giám sát ở Tuần 3.

---

## 3. Lý do lựa chọn các dịch vụ AWS

| Dịch vụ | Vai trò | Lý do chọn |
| :--- | :--- | :--- |
| **Amazon S3** | Lưu file cần quét và lưu Object Tag phân loại | Là dịch vụ mục tiêu của đề tài; hỗ trợ bật mã hóa mặc định SSE-S3 (AES256), Versioning, Block Public Access và tích hợp thẳng với EventBridge. |
| **Amazon EventBridge** | Nhận sự kiện từ S3 để gọi Lambda | Nằm trong danh sách dịch vụ bắt buộc của đề tài; giúp lọc sự kiện theo tên bucket dễ dàng và có thể mở rộng thêm lịch quét định kỳ nếu cần ở tuần sau. |
| **AWS Lambda** | Chạy code Python quét PII, gắn tag, ghi DB, kiểm tra public bucket và gửi SNS | Chạy theo sự kiện, không cần mở máy chủ EC2 liên tục nên tiết kiệm ngân sách Learner Lab. Dùng Python 3.12 sẵn thư viện `boto3` và `re`, không cần cài thêm thư viện bên ngoài. |
| **Amazon DynamoDB** | Lưu kết quả quét từng tệp (`DLPScanReports`) | Dễ kết nối từ Lambda bằng `boto3`, chọn chế độ On-Demand (`PAY_PER_REQUEST`) nên không tốn tiền khi không có request. |
| **Amazon SNS** | Gửi email cảnh báo | Dịch vụ gửi thông báo sẵn có của AWS, chỉ cần tạo Topic và xác nhận email sinh viên là dùng được ngay. |
| **IAM (`LabRole`)** | Cấp quyền cho Lambda truy cập S3, DynamoDB, SNS | Learner Lab không cho tạo IAM Role mới nên bắt buộc dùng `LabRole` có sẵn. |
| **Amazon CloudWatch** | Lưu log Lambda và tạo alarm (Tuần 3) | Tự động nhận log từ Lambda, thuận tiện cho việc kiểm thử và tìm lỗi. |

### Ghi chú về việc không tạo VPC / EC2
Tất cả 5 dịch vụ yêu cầu của đề tài đều là dịch vụ Serverless do AWS quản lý. Nếu đưa Lambda vào VPC riêng sẽ phải cấu hình thêm NAT Gateway hoặc VPC Endpoint (gây phát sinh chi phí và dễ hết tiền Learner Lab). Vì vậy, thiết kế giữ kiến trúc Serverless trực tiếp để đúng trọng tâm đề tài và tối ưu chi phí.

---

## 4. Thiết kế dữ liệu và quy tắc phân loại (dự kiến cho Tuần 2)

### 4.1 Cấu trúc bảng DynamoDB `DLPScanReports`
- Chế độ thanh toán: `PAY_PER_REQUEST` (On-Demand)
- Partition Key: `scanId` (String, sinh bằng UUID cho mỗi lần quét)

| Trường dữ liệu | Kiểu | Mô tả |
| :--- | :---: | :--- |
| `scanId` | String (PK) | Mã định danh lượt quét |
| `bucketName` | String | Tên bucket chứa file |
| `objectKey` | String | Đường dẫn / tên file trên S3 |
| `sensitivity` | String | Mức nhạy cảm: `NONE`, `LOW`, `MEDIUM`, `HIGH` |
| `findingCount` | Number | Tổng số mục dữ liệu nhạy cảm tìm thấy |
| `findingTypes` | List | Danh sách loại tìm thấy (`CCCD`, `PHONE`, `EMAIL`, `CARD`) |
| `maskedSamples` | List | Mẫu giá trị đã che bớt ký tự để đối chiếu |
| `isBucketPublic` | Boolean | `true` nếu bucket đang cấu hình public tại thời điểm quét |
| `alertSent` | Boolean | `true` nếu đã gửi thông báo qua SNS |
| `scannedAt` | String | Thời điểm quét (ISO-8601 UTC) |

### 4.2 Quy tắc gắn mức nhạy cảm (`Sensitivity`)

| Mức độ | Điều kiện | Xử lý |
| :--- | :--- | :--- |
| `NONE` | Không phát hiện PII | Gắn tag `Sensitivity=NONE`, ghi DynamoDB |
| `LOW` | Chỉ có Email | Gắn tag `Sensitivity=LOW`, ghi DynamoDB |
| `MEDIUM` | Có Số điện thoại (hoặc Email + SĐT) | Gắn tag `Sensitivity=MEDIUM`, ghi DynamoDB |
| `HIGH` | Có số CCCD/CMND hoặc số thẻ thanh toán hợp lệ Luhn | Gắn tag `Sensitivity=HIGH`, ghi DynamoDB, gửi SNS |
| Cảnh báo Public Bucket | Bất kỳ file nào có mức `LOW`/`MEDIUM`/`HIGH` nằm trong bucket đang public | Gửi ngay email cảnh báo khẩn qua SNS kèm tên bucket và tên file |

---

## 5. Kiểm tra giới hạn AWS Learner Lab

| Quy định Learner Lab | Giới hạn | Áp dụng trong đề tài | Kết quả |
| :--- | :--- | :--- | :---: |
| Region | Chỉ `us-east-1` hoặc `us-west-2` | Dùng `us-east-1` | Đạt |
| IAM | Không tạo User/Role mới, dùng `LabRole` | Dùng `LabRole` cho Lambda | Đạt |
| EC2 & EBS | Tối đa 9 EC2, 32 vCPU, EBS ≤ 100 GB | Không dùng EC2, không dùng EBS | Đạt |
| Lambda Concurrency | Tối đa 10 concurrent executions | Lưu lượng kiểm thử nhỏ (1-5 file/lần) | Đạt |
| Dịch vụ ngoài danh sách | Không dùng Amazon Macie | Tự viết code Python (Regex + Luhn) | Đạt |
| Dữ liệu kiểm thử | Chỉ dùng dữ liệu giả | Dùng dữ liệu tự tạo trong `data/dummy/` | Đạt |

---

## 6. Hướng mở rộng sau môn học

Theo mô tả đề tài, kết quả 4 tuần là Phase 1 trên S3. Nếu tiếp tục phát triển thành đồ án lớn:
- Phase 2: mở rộng quét dữ liệu nhạy cảm trên RDS và DynamoDB.
- Phase 3: tự động mã hóa hoặc di chuyển file nhạy cảm sang bucket cách ly.
- Hướng nghiên cứu: thử nghiệm nhận diện thông tin cá nhân tiếng Việt (họ tên, địa chỉ) bằng NLP và so sánh với cách dùng Regex.
