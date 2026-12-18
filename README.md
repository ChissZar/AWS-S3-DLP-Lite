# AWS-S3-DLP-Lite

- **Trường Đại học Công nghệ Kỹ thuật Tp.HCM**
- **Đề tài môn học Điện toán đám mây (Cloud Computing)** - Đợt 2, HK1 2026-2027 (HCMUTE) 
- **Tên đề tài:** Sensitive-Data Scanning on S3 (DLP-lite) Built In-House (Nhóm: Security & Compliance)  
- **Mã lớp học phần**: 261CLCO332779_04 
- **Giảng viên hướng dẫn:** TS. Huỳnh Xuân Phụng  
- **Sinh viên thực hiện:** Nguyễn Phước Minh Triết - MSSV 24110357 
- **Môi trường:** AWS Academy Learner Lab (Region `us-east-1`, IAM `LabRole`)

## 1. Giới thiệu đề tài

Dự án xây dựng một hệ thống quét dữ liệu nhạy cảm gọn nhẹ (DLP-lite) trên Amazon S3 mà không sử dụng Amazon Macie. Khi có tệp mới tải lên S3, hệ thống sẽ tự động kiểm tra xem tệp có chứa thông tin cá nhân hay không (chỉ sử dụng dữ liệu giả để kiểm thử).

Các chức năng chính dự kiến hoàn thành trong 4 tuần:
- Quét tệp văn bản mới tải lên S3 bằng AWS Lambda (kết hợp Regex và thuật toán Luhn checksum) để phát hiện: số CCCD/CMND, số điện thoại, email và số thẻ thanh toán.
- Gắn S3 Object Tag để đánh dấu mức độ nhạy cảm của tệp (`NONE`, `LOW`, `MEDIUM`, `HIGH`).
- Lưu kết quả quét vào bảng DynamoDB (chỉ lưu phần dữ liệu đã che giấu, không lưu nguyên văn).
- Gửi email cảnh báo qua Amazon SNS khi phát hiện dữ liệu nhạy cảm nằm trong bucket cấu hình public (hoặc dữ liệu nhạy cảm mức cao).

## 2. Kiến trúc hệ thống (v1)

![Sơ đồ kiến trúc hệ thống](docs/architecture/architecture.png)

*(Sơ đồ nguồn: [docs/architecture/architecture.drawio](docs/architecture/architecture.drawio))*

Chi tiết thiết kế luồng xử lý, danh sách dịch vụ và quy ước gắn tag:
- Thiết kế kiến trúc: [docs/architecture/architecture-design.md](docs/architecture/architecture-design.md)
- Quy ước đặt tên và gắn tag: [docs/guidelines/tagging-standards.md](docs/guidelines/tagging-standards.md)

### Dịch vụ AWS sử dụng

| Dịch vụ | Vai trò trong hệ thống | Giai đoạn |
| :--- | :--- | :---: |
| Amazon S3 | Lưu tệp kiểm thử (dữ liệu giả), bật gửi sự kiện sang EventBridge và lưu Object Tag phân loại | Tuần 1 |
| Amazon DynamoDB | Bảng `DLPScanReports` lưu lịch sử và kết quả quét | Tuần 1 |
| Amazon SNS | Topic `dlp-lite-alerts` gửi cảnh báo qua email sinh viên | Tuần 1 |
| AWS IAM (`LabRole`) | Quyền thực thi mặc định của Learner Lab (không tạo IAM User/Role mới) | Tuần 1 |
| Amazon EventBridge | Bắt sự kiện `Object Created` từ S3 để kích hoạt Lambda | Tuần 2 |
| AWS Lambda | Hàm `dlp-lite-scanner` quét PII, gắn tag S3, ghi DynamoDB và kiểm tra trạng thái public của bucket | Tuần 2 |
| Amazon CloudWatch | Xem log thực thi của Lambda, theo dõi metric và tạo alarm cảnh báo | Tuần 3 |

## 3. Cấu trúc thư mục

```text
AWS-S3-DLP-Lite/
├── README.md
├── .gitignore
├── .gitattributes
├── lambda/
│   └── dlp_scanner/               # Mã nguồn hàm AWS Lambda dlp-lite-scanner (Python 3.12)
├── tests/
│   └── test_dlp_scanner.py        # Unit test cục bộ cho logic Regex + Luhn và masking
├── docs/
│   ├── architecture/
│   │   ├── architecture.drawio
│   │   ├── architecture.png
│   │   └── architecture-design.md
│   ├── guidelines/
│   │   └── tagging-standards.md
│   ├── worklogs/
│   │   ├── week-01.md
│   │   └── week-02.md
│   └── reports/
│       ├── week1.md
│       ├── BaoCaoTuan1.docx
│       ├── week2.md
│       └── BaoCaoTuan2.docx
├── scripts/
│   ├── week1/                     # Script AWS CLI dựng, kiểm tra và xóa nền tảng Tuần 1
│   └── week2/                     # Script AWS CLI triển khai, kiểm thử và xóa Lambda/EventBridge Tuần 2
├── data/
│   └── dummy/                     # Bộ file dữ liệu giả dùng để kiểm thử
└── evidence/
    ├── week1/                     # Ảnh chụp màn hình minh chứng Tuần 1
    └── week2/                     # Ảnh chụp màn hình minh chứng Tuần 2
```

## 4. Triển khai, kiểm thử và dọn dẹp

Các lệnh thực hiện trực tiếp trên **AWS CloudShell** (Region `us-east-1`):

```bash
git clone https://github.com/ChissZar/AWS-S3-DLP-Lite.git
cd AWS-S3-DLP-Lite

# --- Tuần 1: Dựng và kiểm tra nền tảng (S3, DynamoDB, SNS, Tags) ---
bash scripts/week1/01-setup-foundation.sh us-east-1
bash scripts/week1/02-verify-foundation.sh us-east-1

# --- Tuần 2: Triển khai Lambda + EventBridge và chạy kiểm thử 4 tệp dummy + Public Bucket ---
bash scripts/week2/01-deploy-week2.sh us-east-1
bash scripts/week2/02-test-week2.sh us-east-1

# Chạy unit test cục bộ trên Python (không cần boto3)
python -m unittest discover -s tests -v

# --- Dọn dẹp tài nguyên khi kết thúc đợt ---
bash scripts/week2/99-cleanup-week2.sh us-east-1
bash scripts/week1/99-cleanup-week1.sh us-east-1
```

## 5. Kế hoạch thực hiện 4 tuần

- **Tuần 1 (04/12 - 11/12/2026):** Tìm hiểu dịch vụ AWS, thiết kế kiến trúc, vẽ sơ đồ, thống nhất quy ước tag, chuẩn bị dữ liệu giả và dựng nền tảng (S3, DynamoDB, SNS, kiểm tra `LabRole`).
- **Tuần 2 (12/12 - 18/12/2026):** Viết và triển khai hàm Lambda quét PII (Regex + Luhn), gắn Object Tag, kết nối EventBridge và kiểm tra cảnh báo SNS khi bucket public chứa file nhạy cảm.
- **Tuần 3 (19/12 - 25/12/2026):** Tích hợp toàn bộ luồng, kiểm tra bảo mật, cấu hình CloudWatch (logs/alarm/dashboard) và bổ sung template tự động hóa (CloudFormation/script).
- **Tuần 4 (26/12/2026 - 01/01/2027):** Kiểm thử tổng thể theo kịch bản, kiểm tra chi phí bằng Cost Explorer, dọn dẹp tài nguyên, hoàn thiện báo cáo và quay video demo.
