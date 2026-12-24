# Design decisions

**Ban Thiết kế · v0.3 · 07/12/2026**

| ID | Quyết định Owner | Trạng thái |
|---|---|---|
| DESIGN-DECISION-001 | .NET 10 / C# / Blazor Web App; Blueprint ưu tiên, NeoUI dự phòng, MudBlazor đối chứng; Tailwind 4 khi cần; Lucide; Light/Dark/System; Cloud/VPS; mục tiêu WCAG 2.2 AA | Đã chốt hướng; chưa chốt package/version/render mode |
| DESIGN-DECISION-002 | 0 đồng bản quyền; cho phép dùng cá nhân, tự host, chỉnh sửa; ưu tiên giấy phép mở cho phép thương mại; kiểm cả dependency | Đã chốt |
| DES-002-R03 | Một skill nội bộ, đọc theo nhiệm vụ, không nạp toàn bộ context | Định hướng đã thống nhất |
| DES-002-R04 | Owner đồng ý khảo sát và bổ sung webapp-testing vào danh sách xem xét | Chưa cài hoặc chạy benchmark |
| DESIGN-DECISION-003 | Kế thừa Dark Professional Control Center: palette, typography, layout, component styling, responsive patterns có chọn lọc và UI-01..UI-12. Giữ Modern AI Workspace, stack và IA v0.2. | Owner đồng ý 07/12/2026 |
| DESIGN-DECISION-004 | Bổ sung Coordinator Chat theo DES-004-R02; Chat là trung tâm tương tác, Overview là nơi quan sát. | Owner đồng ý tạo pack v0.3 |
| PROTO-001 | Owner đánh giá tốt ảnh desktop Chat-centric | Tham chiếu thị giác, không phải nghiệm thu UI |

Phạm vi hiện tại: chỉ nghiên cứu/thiết kế, không triển khai Dashboard, không sửa Core, không gọi provider, không phát sinh phí. Dữ liệu thực thi và quyền đến từ Core, không từ mockup. Kế hoạch 0.2 dùng Antigravity Coordinator, Codex Executor là đội hình hiện tại; role linh hoạt. Bản tài liệu cũ ghi Codex điều phối và log chứa nội dung; không dùng nó thay cho hợp đồng mới metadata-only. Quyết định triển khai, chọn package cuối cùng, ngân sách và thay đổi kiến trúc thuộc Owner.

## Các lựa chọn của Ban khi hợp nhất (baseline thiết kế, không phải kết quả runtime)
- Dark là mặc định lần đầu, Light và System vẫn được bảo lưu; theme override do người dùng chọn. Không ép dark khi người dùng đã chọn theme khác.
- Dùng 650/1000 CSS px theo mẫu; inspector Chat chỉ khi đủ chiều rộng (đề xuất ≥1440 và vùng chat ≥600), nếu không mở drawer. Mobile nav cuộn ngang theo mẫu; nghiên cứu drawer riêng nếu kiểm thử chỉ ra vấn đề, không tự đổi IA.
- Giữ Segoe UI/system-ui; không bundle Inter hay font thương mại. Lucide thay ký hiệu Unicode; logo chưa chốt, không kế thừa gradient logo cũ.
- UI-01..UI-12 dành riêng cho checklist mẫu mới; mã component đổi UI-* thành CMP-* (chỉ thay định danh tài liệu, không thay hợp đồng thực thi).
- Dữ liệu Demo chỉ khi được Owner giao prototype; gắn nhãn rõ toàn cục và tại kết quả. Live/production chỉ dùng nguồn có bằng chứng; thiếu dữ liệu là Unknown/Not tested, không giả thành công.
- Định hướng đã duyệt không đồng nghĩa đã chọn package version, render mode, DB/API hoặc chấp thuận tích hợp live. Không thay đổi Core hay thêm provider trong gói này.
