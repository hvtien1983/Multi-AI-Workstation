# Baseline Workstation Core

> Cập nhật 25/12/2026: Dashboard được đưa lên `main` tại `ac9043e`, giữ nguyên phần lõi của `main`. Giao diện vẫn là prototype. Phần duy nhất nối với lõi là danh sách tác vụ ở Overview, đọc nhật ký JSONL và lease mà không ghi gì. Bảng dưới là hồ sơ lúc thiết kế.

| Mục | Giá trị |
|---|---|
| Nguồn | `optimize/workstation-v0.2` |
| Baseline Owner chọn | `6082e623669448e72db03297a64ed031d888b9d0` |
| Nhánh Dashboard đã tạo | `feature/dashboard-ui-foundation` tại baseline trên |
| Checkout nơi chuẩn bị tài liệu | `main` tại `59aef77`, có chỉnh sửa Core cục bộ |

Git xác nhận ref và SHA. Việc nghiệm thu baseline dựa vào xác nhận của Owner, phiên này chưa chạy lại Core Verify Gate. Tài liệu được chuẩn bị dưới Dashboard trong checkout hiện tại, chưa commit vào nhánh Dashboard. Chuyển nhánh chờ checkout Core an toàn vì các đường dẫn Core đang chỉnh sửa trùng với baseline mới.

Đợt tối ưu 0.2 còn tiếp tục riêng. Trước khi nối tính năng, kiểm lại hợp đồng thực tế tại commit được chấp thuận và đối chiếu [UI-CORE-MAPPING](docs/design/UI-CORE-MAPPING.md). Core giữ kiểm soát dữ liệu, chi phí, quyền và Verify Gate. Dashboard không suy ra kết quả live từ chứng cứ mock.
