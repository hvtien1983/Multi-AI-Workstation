# Source catalog — 07/12/2026
Trạng thái: danh mục đã khảo sát qua web; chưa clone/pin/copy upstream vào pack. Không coi các nguồn là đã cài. Kiểm LICENSE/NOTICE và nội dung tại commit chính xác trước nhập. Không chạy script upstream.

| Nguồn | Đường dẫn | License quan sát | Quyết định |
|---|---|---|---|
| Anthropic frontend-design | https://github.com/anthropics/skills/tree/main/skills/frontend-design | Apache-2.0 (LICENSE.txt trong folder) | Ưu tiên nhập |
| .NET Blazor skills | https://github.com/dotnet/skills/tree/main/plugins/dotnet-blazor/skills | MIT ở repo | Ưu tiên plan-ui-change, author-component, coordinate-components; kiểm folder và references tại commit |
| OpenAI aspnet-core | https://github.com/openai/skills/tree/main/skills/.curated/aspnet-core | Apache-2.0 tại LICENSE.txt trong folder | Tùy nhiệm vụ kiến trúc |
| Vercel web-design-guidelines skill | https://github.com/vercel-labs/agent-skills/tree/main/skills/web-design-guidelines | Chưa xác nhận license riêng của repo tại lượt này | Chờ kiểm license; không nhập tự động |
| Vercel Web Interface Guidelines | https://github.com/vercel-labs/web-interface-guidelines | MIT ở repo | Dùng bản review đã pin; lọc React/Next |
| Blueprint | https://blazorblueprintui.com/llms.txt ; https://github.com/blazorblueprintui/ui | Repo thư viện Apache-2.0 theo quyết định 002; quyền bản sao docs cần kiểm riêng | Tra trực tiếp; chỉ lưu bản docs khi xác minh quyền |
| NeoUI | https://neoui.io/llms.txt | Core MIT theo quyết định 002; không gồm Pro | Dự phòng, không nạp mặc định |

Blueprint: https://blazorblueprintui.com/llms/setup.txt ; https://blazorblueprintui.com/llms/patterns.txt ; https://blazorblueprintui.com/llms/services.txt ; https://blazorblueprintui.com/llms/icons.txt ; https://blazorblueprintui.com/llms/blueprints.txt ; https://blazorblueprintui.com/llms/llms-full.txt (chỉ đọc khi thật cần). Index quan sát có metadata version 3, ngày 2026-07-02; không dùng nó thay phiên bản package thực tế.

.NET 10 docs: https://learn.microsoft.com/aspnet/core/blazor/?view=aspnetcore-10.0 ; Tailwind: https://tailwindcss.com/docs ; Lucide: https://lucide.dev/guide/ ; WCAG: https://www.w3.org/TR/WCAG22/ . Tài liệu tham chiếu, không tự động vendor nội dung.

| Anthropic webapp-testing | https://github.com/anthropics/skills/tree/main/skills/webapp-testing | Apache-2.0 theo khảo sát; kiểm tại commit | Owner đồng ý bổ sung danh sách kiểm duyệt; chưa nhập/chạy |

## Chat references (research, not bundled)
- Blueprint Chat blueprint: https://blazorblueprintui.com/blueprints/apps/app-chat — check exact installed version and license before use.
- IBM Carbon conversational pattern: https://carbondesignsystem.com/community/patterns/chatbot/overview/ — inspiration only, no vendoring.
- Microsoft HAX Toolkit: https://www.microsoft.com/en-us/haxtoolkit/ai-guidelines/ — guidance only; no dependency.
- Owner reference `DESIGN.md`, `Multi-AI-Control-Center.html`, `2086.png`, `2089.png` — source text read; original HTML/MD bytes unavailable for packaging in this environment. Derived spec and original uploaded images included; do not treat old JS as implementation.
