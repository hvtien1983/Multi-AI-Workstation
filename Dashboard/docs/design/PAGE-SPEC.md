# Page specifications

**Ban Thiết kế · v0.3 · 07/12/2026**

P0 = thiết kế ưu tiên; P1 = thiết kế tiếp theo; P2 = mở rộng có điều kiện. Đây không phải phê duyệt triển khai.

| Page ID | Trang / tab | Dữ liệu chính | Hành động chính | Ưu tiên |
|---|---|---|---|---|
| PG-01 | Overview | Task cần chú ý, project, quota snapshot, trạng thái kết nối có nguồn | Đi đến nhiệm vụ cần quyết định | P1 |
| PG-02 | Chat | Project, team snapshot, conversation, task, result | Soạn brief/gửi yêu cầu | P0 |
| PG-03 | Projects | Project, TeamRef, WorkspaceRef, context, task list | Tạo/chọn project, xem task | P0 |
| PG-04 | Teams | Team/version, Role, assignment, capability, fallback preference | Tạo/đổi đội hình cho task mới | P0 |
| PG-05 | AI Resources | Provider, AccountRef, Model, Agent, capability, enablement | Quản lý cấu hình nguồn lực | P0 |
| PG-06 | Usage & Budget | AccountRef, quota bucket, unit, reset, observed/expires, preflight | Nhập/xác minh snapshot, xem cảnh báo | P0 |
| PG-07 | Workspaces | Target workspace, Worker, Git, build/test evidence, preview capability | Xem/kiểm tra workspace, gửi tác vụ được hỗ trợ | P1 |
| PG-08 | Settings | Default policy, display, budget, security, capability | Lưu cấu hình được phép | P1 |

Templates: collection (heading/filter/table/empty); detail (heading/status/actions/tabs); edit (label/help/validation/save/cancel); conversation (history/composer/context/inspector); evidence (summary/timeline/raw metadata được phép). Task detail thuộc Projects, Results thuộc task/chat; Accounts/Models/Agents thuộc AI Resources. Không tạo trang trùng. Preview nằm dưới Workspaces/Project; chỉ hiện live khi có capability và phiên hợp lệ.

## Đặc tả từng trang (đề xuất)

### PG-01 Overview

- Components: PageHeader; NoticeBanner; MetricCard; TaskStatusCard; QuotaBucket; WorkerStatus; ProviderCard; WorkflowDiagram; StatusRow; SegmentedProgress.
- Luồng/bố cục: Dark Control Center pattern: header + contextual notice + KPI cards + split workflow/readiness + provider cards; chỉ hiển thị nhóm có nguồn và ý nghĩa hiện hành. Tổng quan các việc cần quyết định → mở đúng task/project. Thẻ chỉ có số liệu từ nguồn hợp lệ, hiện timestamp.
- Trạng thái: No project, loading, partial, stale, disconnected; không thay quota bằng số 0.
- QA: đúng project scope, có loading/empty/error, responsive, keyboard, permission/capability; đối chiếu COMPONENT-SPEC và UI-CORE-MAPPING.

### PG-02 Coordinator Chat

- Đặc tả chuẩn: CHAT-SPEC.md, dùng các component registry trong COMPONENT-SPEC.md. Coordinator Chat là trung tâm tương tác, không phải cửa sổ chat riêng cho từng provider.
- Header project/team/conversation + thread + composer + inspector tùy kích thước; message bình thường không tự biến thành Task. Task brief → preflight → approval khi cần → run → verify → Owner nghiệm thu. Hiển thị nguồn và scope; không giả runtime.
- Draft per project/conversation; reconnect không tự resend, không ép scroll nếu đang đọc. P0 dùng fixture khi Owner giao prototype; persistence/streaming/Worker capability vẫn là gap.
- QA: CHAT-01..14, UI-01..12 và FX/CHAT cases trong DESIGN-QA.md; 320/390/768/1440 viewport, bàn phím ảo, scope isolation, capability guards.

### PG-03 Projects & Tasks

- Components: ProjectSwitcher; WorkspaceSelector; TeamSelector; DataTable; TaskTimeline; VerifyGateCard.
- Luồng/bố cục: Danh sách → detail tabs Overview/Chat/Tasks/Context/Source/Build & Test/Preview. Tạo project chọn Team và Workspace rõ ràng; task snapshot cố định.
- Trạng thái: No project, invalid workspace, version mismatch, archive pending; dữ liệu dự án cách ly.
- QA: đúng project scope, có loading/empty/error, responsive, keyboard, permission/capability; đối chiếu COMPONENT-SPEC và UI-CORE-MAPPING.

### PG-04 Teams & Roles

- Components: TeamRoleMatrix; AgentCard; ModelPicker; AccountRefPicker; RouteDecisionCard.
- Luồng/bố cục: Danh sách đội → role matrix → sửa assignment → xem diff phiên bản → lưu cho task mới. Coordinator/Executor/Reviewer có thể đổi.
- Trạng thái: Missing role, duplicate assignment, unsupported capability, shared AccountRef; không thay task đang chạy.
- QA: đúng project scope, có loading/empty/error, responsive, keyboard, permission/capability; đối chiếu COMPONENT-SPEC và UI-CORE-MAPPING.

### PG-05 AI Resources

- Components: ProviderRow; AgentCard; ModelPicker; AccountRefPicker; DataTable; DetailDrawer.
- Luồng/bố cục: Provider / Account / Model / Agent là đối tượng riêng. Thêm/sửa cấu hình, enable/disable theo capability; không hiển thị credential.
- Trạng thái: Unknown account, unsupported model, unverified, disabled, invalid; không gọi thử provider mặc định.
- QA: đúng project scope, có loading/empty/error, responsive, keyboard, permission/capability; đối chiếu COMPONENT-SPEC và UI-CORE-MAPPING.

### PG-06 Usage & Budget

- Components: QuotaBucket; QuotaFreshness; PreflightDecision; AccountRefPicker; AlertBanner.
- Luồng/bố cục: Chọn account → xem từng bucket, unit/reset/source/observed/expires → nhập evidence thủ công nếu được hỗ trợ; chi thêm mặc định 0 USD.
- Trạng thái: Unknown/stale/exhausted, multi-window, no credit evidence; NORMAL/RESERVE/UNAVAILABLE chỉ tư vấn; không mua credits.
- QA: đúng project scope, có loading/empty/error, responsive, keyboard, permission/capability; đối chiếu COMPONENT-SPEC và UI-CORE-MAPPING.

### PG-07 Workspaces & Workers

- Components: WorkerStatus; SourceSummary; BuildTestSummary; PreviewPanel; JournalViewer.
- Luồng/bố cục: Chọn project/workspace → xem Git/commit/build/test theo run → Preview chỉ có capability và phiên bảo vệ.
- Trạng thái: Offline/unsupported, incomplete journal, stale build, preview expired; không giả URL và không mở cổng.
- QA: đúng project scope, có loading/empty/error, responsive, keyboard, permission/capability; đối chiếu COMPONENT-SPEC và UI-CORE-MAPPING.

### PG-08 Settings

- Components: Tabs; Select; Switch; ConfirmDialog; AlertBanner.
- Luồng/bố cục: Appearance, default routing advice, budget/security và capability. Thay đổi policy có xác nhận và áp dụng phía server khi hỗ trợ.
- Trạng thái: Read-only/unsupported, unsaved changes, permission denied; UI không override Core policy.
- QA: đúng project scope, có loading/empty/error, responsive, keyboard, permission/capability; đối chiếu COMPONENT-SPEC và UI-CORE-MAPPING.
