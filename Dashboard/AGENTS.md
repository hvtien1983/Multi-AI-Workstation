# Multi-AI Workstation Dashboard

Phạm vi của tệp này là `Dashboard/`. Mở trực tiếp thư mục này bằng VS Code. Việc thay đổi Core cần nhiệm vụ riêng do Owner giao và tuân thủ AGENTS.md của repo cha.

## Bắt đầu mỗi phiên

1. Đọc [CONTEXT.md](CONTEXT.md), [CORE-BASELINE.md](CORE-BASELINE.md), [ROADMAP.md](ROADMAP.md) và [SETUP-REPORT.md](SETUP-REPORT.md). Xác định chính xác mục Owner giao.
2. Đọc [README-DESIGN.md](README-DESIGN.md), [READ-FIRST](docs/design/READ-FIRST.md), [DECISIONS](docs/design/DECISIONS.md), [DESIGN](docs/design/DESIGN.md), [tokens](docs/design/design-tokens.json) và nạp [Workstation Dashboard Design](.agents/skills/workstation-dashboard-design/SKILL.md). Đường dẫn gói tính từ Dashboard hoặc từ thư mục của tài liệu đang đọc.
3. Chọn tài liệu theo nhiệm vụ. Chat đọc CHAT-SPEC, trang đọc PAGE-SPEC, component đọc COMPONENT-SPEC, kiểm tra đọc DESIGN-QA, tích hợp đọc UI-CORE-MAPPING. Ghi phạm vi, phiên bản đã xác minh và các điểm còn thiếu.
4. Chỉ bắt đầu sinh mã khi Owner giao triển khai. [BOOTSTRAP-PROMPT.md](BOOTSTRAP-PROMPT.md) là bản bàn giao để Owner dùng cho phiên triển khai.

## Quy ước

- .NET 10, C#, Blazor Web App, Interactive Server cho prototype local. Project `Workstation.Dashboard` nằm trực tiếp tại Dashboard. Blueprint ưu tiên, Lucide, Tailwind CSS 4 khi cần. Báo bằng chứng nếu Blueprint không phù hợp và chờ quyết định thư viện.
- Modern AI Workspace và Dark Professional Control Center theo v0.3. Dark mặc định lần đầu, tôn trọng Light/Dark/System sau khi người dùng chọn. Áp dụng design tokens, kiểm bàn phím, focus, tương phản, responsive và hướng tới WCAG 2.2 AA.
- Claude Code điều phối và chạy Verify Gate, Owner duyệt trước khi merge. Core quyết định quyền, trạng thái và hợp đồng thực thi. Gắn nhãn dữ liệu SYNTHETIC; chỉ báo PASS cho kiểm tra đã chạy. Giữ nguyên tài nguyên gốc của pack.
- Chỉ dùng Kilo Free với dữ liệu đã phân loại PUBLIC hoặc SYNTHETIC. Không đưa mã Core, tài liệu riêng tư hoặc bí mật vào prompt, tự động đọc tệp hay ngữ cảnh gửi model. Xác nhận quyền dùng và tuyến 0 đồng có chặn paid fallback trước phiên có model. Trạng thái chưa xác minh thì dừng trước khi gửi. Không thực thi script upstream chưa kiểm duyệt.
