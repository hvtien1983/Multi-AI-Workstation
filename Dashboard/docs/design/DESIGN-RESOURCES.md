# Design resources & license register

**Ban Thiết kế · v0.3 · 07/12/2026**

Các giấy phép dưới đây theo kết quả khảo sát đã trao đổi; chưa audit theo phiên bản/commit, chưa duyệt để vendor tự động.

| Resource | Source | License quan sát | Trạng thái |
|---|---|---|---|
| .NET/ASP.NET Core | https://github.com/dotnet/aspnetcore | MIT và notices | Chọn hướng; kiểm dependencies |
| Blazor Blueprint | https://github.com/blazorblueprintui/ui | Apache-2.0 | Ưu tiên, chưa pin/build |
| NeoUI Core | https://github.com/microbian-systems/NeoUI | MIT (Core) | Dự phòng; loại Pro |
| MudBlazor | https://github.com/MudBlazor/MudBlazor | MIT | Đối chứng |
| Tailwind CSS | https://github.com/tailwindlabs/tailwindcss | MIT | Khi cần; không Tailwind Plus |
| Lucide | https://lucide.dev/ | ISC và notices | Không bundle icon upstream trong gói này |
| Inter | https://rsms.me/inter/ | SIL OFL 1.1 | Ứng viên; không bundle font |
| WCAG | https://www.w3.org/TR/WCAG22/ | Tài liệu tham chiếu | Mục tiêu AA |
| Prototype | wireframes/PROTO-001-desktop-light.png | Ảnh tạo trong phiên thiết kế, không phải assets thư viện | Tham chiếu, không dùng làm bằng chứng runtime |

Danh mục Skills: `.agents/skills/workstation-dashboard-design/references/source-catalog.md`. Kiểm chính xác repo, commit, LICENSE/NOTICE, dependency, quyền dùng/copy/self-host và phần miễn phí trước khi nhập. Không lấy ảnh demo, logo hoặc tài nguyên độc quyền của Linear/Vercel/ChatGPT vào sản phẩm. Không tải font trả phí hoặc CDN bắt buộc. VPS/thuê bao AI không nằm trong ngân sách bản quyền UI 0 đồng.

| Reference bổ sung | Nguồn | Phạm vi |
|---|---|---|
| Dark desktop/mobile | wireframes/REF-002-control-center-desktop-dark.png; REF-003-control-center-mobile-dark.png | Owner cung cấp; tham khảo nội bộ, không bundle làm production assets |
| Dark DESIGN/HTML | SOURCE-NOTES.md | Đã đọc, đặc tả dẫn xuất; raw bytes chưa lấy được |
| Chat patterns | https://blazorblueprintui.com/blueprints/apps/app-chat ; https://carbondesignsystem.com/community/patterns/chatbot/overview/ ; https://www.microsoft.com/en-us/haxtoolkit/ai-guidelines/ | Tham chiếu, không thêm dependency hay tự vendor |
