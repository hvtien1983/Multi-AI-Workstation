# Agent entry point

**Ban Thiết kế · v0.3 · 07/12/2026**

1. Đọc AGENTS.md, CONTEXT.md (tên hiện hành), README.md, SUMMARY.md của checkout. Đọc báo cáo tối ưu mới nhất; nếu mâu thuẫn với tài liệu lịch sử, báo rõ, không sửa ngầm.
2. Đọc `DECISIONS.md`, `DESIGN.md`, `design-tokens.json`, `.agents/skills/workstation-dashboard-design/SKILL.md`. Chỉ đọc các file liên quan theo bảng dưới. Tất cả đường dẫn docs ở đây tương đối với `docs/design/`, skill nằm ở repo root.
3. Trước tác vụ, ghi phạm vi Owner giao, skill/spec đã nạp, phiên bản package/contract nếu biết, gaps. Giai đoạn hiện tại DESIGN ONLY; không cài package, sửa Core, chạy provider hoặc build Dashboard. Khi Owner cho phép implementation, vẫn phải giữ gates Core và giấy phép.

| Task | Đọc thêm |
|---|---|
| App Shell / page | PAGE-SPEC.md, design-tokens.json, wireframes/README.md |
| Chat | CHAT-SPEC.md, COMPONENT-SPEC.md, wireframes/README.md, fixtures/demo-chat.json, UI-CORE-MAPPING.md |
| Component | COMPONENT-SPEC.md, Blueprint docs đúng version, .NET skills đã duyệt |
| Integration | UI-CORE-MAPPING.md, fixtures/README.md, báo cáo Core mới nhất |
| License / skill | DESIGN-RESOURCES.md, THIRD-PARTY-NOTICES.md, SKILL-IMPORT-BRIEF.md |
| Review | DESIGN-QA.md, fixture tương ứng, guideline/test skill đã duyệt |

Cuối nhiệm vụ báo thay đổi, bằng chứng, điểm chưa kiểm chứng. Nếu chỉ thiết kế, báo mockup/fixture, không báo runtime PASS. Không đọc mọi tài liệu upstream nếu không cần.

Gói được nhập vào `Dashboard/` trong worktree riêng: đường dẫn trong gói tương đối với Dashboard root; đồng thời tuân thủ AGENTS.md repository cha, chỉ cung cấp context được phép cho tuyến Free. Đọc `CHANGELOG.md` và `SOURCE-NOTES.md` để hiểu thay đổi. Nếu nhận gói v0.3 trên bản v0.2, so diff trước khi copy, không ghi đè code/AGENTS của Core. Kiểm SHA-256 theo MANIFEST.json. Không bắt buộc nạp upstream khi chưa review/import.
