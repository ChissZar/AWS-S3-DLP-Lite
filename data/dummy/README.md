# Bộ file dữ liệu giả (Dummy Data)

Tất cả các file trong thư mục này đều là **dữ liệu giả** tự tạo để kiểm thử chức năng quét của hệ thống, không chứa thông tin cá nhân thật.

| Tên file | Nội dung giả lập | Mức nhạy cảm kỳ vọng | Mục đích test |
| :--- | :--- | :---: | :--- |
| [clean_document.txt](clean_document.txt) | Ghi chú công việc bình thường, không có PII | `NONE` | Đảm bảo file sạch không bị báo nhầm |
| [sample_contact.csv](sample_contact.csv) | Danh sách email (`@example.com`) và SĐT giả | `MEDIUM` | Test Regex nhận diện Email và SĐT Việt Nam |
| [sample_customer_pii.json](sample_customer_pii.json) | Có CCCD 12 số giả, SĐT, email và số thẻ test hợp lệ Luhn | `HIGH` | Test phát hiện đủ 4 loại dữ liệu và kích hoạt cảnh báo SNS |
| [sample_invalid_luhn.txt](sample_invalid_luhn.txt) | Các dãy 16 chữ số nhưng sai checksum Luhn | `NONE` | Test bộ lọc Luhn để không báo nhầm mã đơn hàng là số thẻ |
