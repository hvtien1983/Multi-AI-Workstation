# Dashboard — Design Foundation 001

**Ban Thiết kế · Phòng Nghiên cứu Multi-AI Workstation**  
07/12/2026 · v0.1 · Bản thiết kế đề xuất, chờ Owner phê duyệt

## 0. Mục tiêu và ranh giới

Chuẩn hóa giao diện trước khi tích hợp Workstation Core: design system, app shell, page templates, components, controls, trạng thái, dữ liệu fixture và hợp đồng nối UI–Core. Không triển khai mã nguồn, không thêm API/DB/router, không gọi provider, không thay đổi Core. Mọi thiết kế dưới đây là đề xuất trừ các định hướng Owner đã nêu.

Nguồn nền: `ke-hoach-toi-uu-multi-ai-workstation-v0.2.md` (đặc biệt R04–R16, mục 5–7); `README.md`, `AGENTS.md`, `CONTEXT (1).md`, `SUMMARY.md`, `MVP-READINESS-REPORT.md` ngày 06/12/2026; Product Design 001 và yêu cầu Owner. Kế hoạch 0.2 được Owner xác nhận đã duyệt trong trao đổi. Bản đính kèm cũ mô tả Codex điều phối và log có nội dung; kế hoạch 0.2 cập nhật Antigravity Coordinator, Codex Executor và journal metadata-only. Dùng kế hoạch mới làm căn cứ, không xem báo cáo cũ là trạng thái runtime hiện tại. Chưa đọc checkout đang được Codex sửa; chưa có báo cáo kết quả tối ưu mới nhất. Baseline được báo trong kế hoạch: HEAD 59aef77cb3d43277696588940f808cb7ed331e8b, worktree chưa xác minh sạch. Không tuyên bố các hợp đồng mới đã chạy thật.

## 1. Design rules

| ID | Quy tắc | Tiêu chí |
|---|---|---|
| DS-01 | Simplicity | Một hành động chính trên mỗi màn hình; chi tiết kỹ thuật mở theo nhu cầu |
| DS-02 | Consistency | Dùng cùng token, thuật ngữ, hành vi và trạng thái |
| DS-03 | Clarity | Luôn biết project, team, task, trạng thái và bước tiếp theo |
| DS-04 | Reusability | Không sao chép component; tách primitive, pattern, domain component |
| DS-05 | Responsiveness | Chat và hành động quan trọng dùng được trên điện thoại |
| DS-06 | Transparency | Không suy diễn quota, tiến độ hoặc thành công; hiển thị nguồn và độ mới |
| DS-07 | Efficiency | Ưu tiên thao tác ngắn, tải có kiểm soát, một thư viện UI thống nhất |
| DS-08 | Human Control | Phê duyệt chi phí, quyền ghi, thao tác phá hủy và nghiệm thu thuộc Owner |

## 2. Visual foundations

Hướng mỹ thuật đề xuất: Modern Productivity / Technical Workspace. Nền trung tính, đường viền nhẹ, màu nhấn xanh, bảng rõ, ít hiệu ứng. Không dùng màu nhà cung cấp để mã hóa trạng thái. Light và dark có cùng semantic tokens. Không khóa framework (Blazor/React hoặc thư viện component chưa quyết định).

### Token palette đề xuất (giá trị khởi đầu, chưa nghiệm thu tương phản)

| Semantic token | Light | Dark |
|---|---|---|
| surface.canvas | #F5F7FA | #0F172A |
| surface.panel | #FFFFFF | #182235 |
| text.primary | #172033 | #F1F5F9 |
| text.secondary | #475569 | #CBD5E1 |
| border.subtle | #DCE3EC | #334155 |
| action.primary.fill | #1D4ED8 | #60A5FA |
| action.primary.text | #FFFFFF | #0F172A |
| status.success.text | #166534 | #86EFAC |
| status.warning.text | #92400E | #FCD34D |
| status.danger.text | #B91C1C | #FCA5A5 |
| status.info.text | #1D4ED8 | #93C5FD |
| status.neutral.text | #475569 | #CBD5E1 |

Font: ưu tiên system-ui/Segoe UI với fallback hỗ trợ tiếng Việt; code/log dùng monospace. Body 14–16 CSS px; mobile body 16; label/caption 12–13; h1 24–28; h2 18–20; line-height body 1.5. Thang spacing 4/8/12/16/24/32/48 px; radius 6/8/12 px. Control desktop 36–40 px, mobile 44 px trở lên cho thao tác chính. Focus outline rõ; không loại bỏ focus. Icon line 16/20/24 px từ một bộ icon có license được kiểm tra. Không tải font trả phí; không cần animation trang trí. Hỗ trợ reduced motion. Tiêu chuẩn mục tiêu WCAG 2.2 AA: https://www.w3.org/TR/WCAG22/ ; text thường 4.5:1, text lớn 3:1; thông tin cần thiết trong control 3:1; focus không bị che hoàn toàn; target tối thiểu 24x24 CSS px hoặc ngoại lệ hợp lệ. Thiết kế ưu tiên 44x44 trên mobile. Kiểm tra thực tế ở từng trạng thái, không tuyên bố đã đạt AA chỉ vì có token.

### App shell / responsive

- Desktop ≥1200: sidebar khoảng 224–248 px, topbar 56–64 px, main linh hoạt, inspector tùy chọn 300–360 px. Không ép inspector trên trang không cần.
- Tablet 768–1199: sidebar thu gọn, inspector thành drawer; bảng cuộn trong vùng phù hợp.
- Mobile <768: menu drawer, Chat toàn chiều rộng, composer không che focus; thao tác chính dễ chạm. Bảng chuyển danh sách/chi tiết, giữ các cột thiết yếu. Không cuộn ngang toàn trang; test ở 320/390/768/1280/1440 CSS px, zoom 200%.
- Topbar có ProjectSwitcher, breadcrumb, notifications, kết nối/độ mới khi có dữ liệu. Project scope luôn hiện trong thao tác tạo task, sửa workspace và phê duyệt. Không chọn project ngầm khi chưa rõ.

## 3. Page inventory (8 khu vực)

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

## 4. Component registry và controls

| ID | Component/pattern | Trách nhiệm |
|---|---|---|
| UI-01 | AppShell, Sidebar, Topbar, PageHeader | Điều hướng, ngữ cảnh, responsive |
| UI-02 | Button, IconButton, Link, Menu | Primary/secondary/quiet/destructive; disabled/pending; accessible name |
| UI-03 | TextInput, TextArea, Select, Combobox, Checkbox, Switch, Radio | Label rõ, helper, validation, read-only, dirty state |
| UI-04 | SearchBar, FilterBar, DataTable, Pagination, DetailDrawer | Danh sách, filter, sort, empty/error; keyboard |
| UI-05 | Tabs, Breadcrumb, Dialog, ConfirmDialog | Navigation, focus management, xác nhận thao tác có hệ quả |
| UI-06 | StatusBadge, AlertBanner, Toast, EmptyState, Skeleton, ErrorState | Trạng thái thống nhất; không chỉ dựa màu; lỗi dài hạn không chỉ toast |
| UI-07 | ProjectSwitcher, TeamSelector, WorkspaceSelector | Scope tường minh, báo mismatch, không tự thay đổi task snapshot |
| UI-08 | ChatComposer, MessageBubble, TaskBriefCard | Nội dung, mode, data classification, quyền, nguồn; sanitize Markdown |
| UI-09 | TaskStatusCard, TaskTimeline, ResultPanel | Tách Execution / Validation / Acceptance; log thiếu kết thúc không là PASS |
| UI-10 | ProviderRow, AgentCard, ModelPicker, AccountRefPicker | Tái sử dụng AccountRef, không lộ danh tính/secret |
| UI-11 | TeamRoleMatrix, RouteDecisionCard | Phiên bản, role, agent, tuyến dự phòng; lý do; advisory ≠ được phép chạy |
| UI-12 | QuotaBucket, QuotaFreshness, PreflightDecision | Unit, remaining, reset, source, observed/expires; UNKNOWN không là 0 |
| UI-13 | ApprovalCard, CancelTaskControl | Phạm vi phê duyệt cụ thể; hủy chỉ khi hỗ trợ; chờ xác nhận từ Core |
| UI-14 | JournalViewer, EvidencePanel, VerifyGateCard | TaskId, metadata, integrity, git diff, build/test sau lần sửa cuối |
| UI-15 | WorkerStatus, SourceSummary, BuildTestSummary, PreviewPanel | Capability, kết nối, trạng thái build/test có chứng cứ, preview bảo vệ |

Contract mỗi component: ID, mục đích, variant, dữ liệu vào, output intent, trạng thái, permission/capability, a11y, responsive, example/fixture, acceptance test. UI phát intent có cấu trúc, không trực tiếp gọi CLI, parse stdout tùy tiện, chứa secret hoặc tự quyết định ALLOW. Service/adapter tương lai chịu trách nhiệm ánh xạ và kiểm soát policy phía thực thi. Không cần xây component framework riêng nếu thư viện đã đáp ứng.

## 5. Trạng thái và microcopy

- Execution: đề xuất nhãn UI Draft, Waiting, Running, Completed, Failed, Timed out, Cancellation requested, Cancelled, Blocked, Unknown; xác nhận ánh xạ với structured results trước khi binding. Không tự suy ra Running chỉ từ spinner.
- Validation: PASS / FAIL / NOT TESTED / UNKNOWN (giữ enum thật theo hợp đồng; không đánh đồng với execution). Acceptance: Pending / Approved / Rejected / Changes requested là nhãn UI đề xuất, chỉ Owner hoặc Verify Gate theo quyền đã xác nhận được ghi kết quả.
- Preflight: ALLOW / ASK / SKIP theo Core. ASK yêu cầu bổ sung/phê duyệt thích hợp, SKIP không gọi. Không có nút bỏ qua gate. NORMAL / RESERVE / UNAVAILABLE là tư vấn phân tuyến; UNKNOWN là tình trạng dữ liệu, không cấp quyền. Không tự suy diễn 25% là ngưỡng chính sách đã duyệt.
- Journal: IsComplete / HasTruncatedTail; không có event kết thúc -> thiếu bằng chứng, không hiển thị thành công. Council giữ kết quả từng provider kể cả khi một provider lỗi.
- Data states: loading, empty, stale, disconnected, unauthorized, unsupported, partial, error, success. Giữ timestamp của dữ liệu cuối, không tô xanh khi mất kết nối. Với quota không có tỷ lệ thì không vẽ progress bar; không cộng cửa sổ khác đơn vị. Không dùng quota như phần trăm tiến độ task.
- Microcopy mẫu: “Chưa xác minh hạn mức. Bổ sung bằng chứng trước khi gọi AI.”; “Đã yêu cầu hủy. Đang chờ xác nhận từ Worker.”; “Thực thi hoàn tất; chưa nghiệm thu.”; “Nhật ký thiếu sự kiện kết thúc. Chưa xác định kết quả cuối.”; “Đội hình mới chỉ áp dụng cho tác vụ mới.”

## 6. UI–Core integration map (không phải API mới)

A = entry point/nguồn có mô tả trong kế hoạch, chưa chứng nhận kết nối Dashboard; F = hợp đồng logic/fixture; G = gap cần xác minh hoặc chức năng tương lai.

| UI | Điểm nối từ kế hoạch 0.2 | Mức | Điều kiện / giới hạn |
|---|---|---|---|
| Agent consultation | Invoke-WorkstationAgent.ps1: Provider, Mode, DataClassification, PreflightPath, AsResult | A | Kiểm policy, quyền, model hiện hành; độ phủ journal lượt trực tiếp còn thiếu |
| Council | Invoke-WorkstationCouncil.ps1: Providers, Results | A | Xác nhận structured result và hạn chế dữ liệu; giữ kết quả từng agent |
| Executor task | Invoke-WorkstationExecutor.ps1: TargetDirectory, TaskBriefPath, Sandbox, TaskId, LogPath | A | Entry point đọc được ngoài cây HEAD tại mốc kế hoạch; xác minh baseline; quyền ghi explicit |
| Timeline/journal | Read-WorkstationJournal.ps1; JSONL SchemaVersion 1; IsComplete, HasTruncatedTail | A | Metadata-only theo kế hoạch; không nhập prompt/raw result từ journal lịch sử vào UI cloud |
| Cancel Council | Stop-WorkstationCouncil.ps1 theo TaskId | A | Chỉ hiện khi run hỗ trợ; không mặc định hủy mọi loại tác vụ hoặc Android E2E |
| Preflight | WorkstationProviderPreflight.ps1; ALLOW/ASK/SKIP; evidence | A | Core quyết định, UI không tự chuyển trạng thái |
| Usage snapshot | AccountRef, nguồn, unit, QuotaRemaining khi áp dụng, reset, verified/expires | A/F | Một account nhiều team; manual và stale; chưa có polling tự động tổng quát |
| Team / Project | ProjectRef, WorkspaceRef, TeamRef/version, TaskId snapshot | F | Hai fixture, không phải registry/engine đa dự án đã chạy thật |
| Routing advice | NORMAL/RESERVE/UNAVAILABLE, evidence và lý do | F | Advisory, không tự mở tiến trình; automatic failover/allocator chưa nghiệm thu |
| Chat history | Conversation/session, brief, results theo quyền | G | Entry point có task brief/results, chưa xác minh dịch vụ conversation persistence/resume |
| Git/build/test | Verify Gate, git status/diff, lint/build/test sau sửa cuối | A/G | Quy trình kiểm chứng có mô tả; chưa xác minh API, structured runner, streaming riêng |
| Worker/remote preview | Worker registration/heartbeat, preview access/session | G | Chưa có hợp đồng đã nghiệm thu; ẩn/disabled chức năng live, không giả URL |
| Billing / subscriptions | Manual evidence, status nếu quan sát được | F/G | Không mua credit/gia hạn qua UI; chưa có billing integration |

Mỗi binding phải có: contract version, source, supported capability, mapping input/output, error/timeout/cancel behavior, data sensitivity, verification evidence và fixture. Payload/log cần tối thiểu metadata cần thiết. Không đưa credentials, raw identity, billing screenshot, đường dẫn nhạy cảm, prompt/private raw result vào journal chia sẻ. Kilo Auto Free chỉ PUBLIC/SYNTHETIC theo chính sách hiện hành. Quyền thực thi phải cưỡng chế phía server/worker, không chỉ disable nút.

## 7. Fixture / kịch bản nghiệm thu thiết kế

| ID | Tình huống | Kết quả UI kỳ vọng |
|---|---|---|
| FX-01 | Project A/B, Team Bánh bèo/Thần sấm, dùng chung AccountRef | Hai project độc lập, quota chỉ tính một lần |
| FX-02 | Thay Team B khi task đang chạy | Task giữ version snapshot ban đầu |
| FX-03 | Quota có nhiều cửa sổ; một stale; một unknown | Hiển thị riêng unit/reset/source; không báo 0 hoặc ALLOW giả |
| FX-04 | ASK/SKIP; Kilo nhận classification không phù hợp | Không chạy; lý do rõ; không có bypass |
| FX-05 | Council một agent timeout, agent khác có kết quả | Giữ kết quả riêng; không báo toàn task PASS |
| FX-06 | Journal có truncated tail hoặc thiếu kết thúc | Cảnh báo thiếu bằng chứng |
| FX-07 | Execution exit 0 nhưng validation fail | Không hiển thị approved; có bước review |
| FX-08 | Worker mất kết nối, người dùng bấm hủy | Chờ/xác minh trạng thái; không báo đã hủy khi chưa có xác nhận |
| FX-09 | Double submit hoặc reconnect | Không tạo run trùng; cần xác minh idempotency contract ở bước tích hợp |
| FX-10 | Preview không hỗ trợ hoặc hết phiên | Disabled/ẩn và lý do; không public URL mặc định |

Fixture là synthetic, không dùng BusinessHub hoặc mã nguồn riêng. Có thể dùng dữ liệu quota lịch sử đã che danh tính nhưng luôn gắn nhãn thời điểm, không mô phỏng thành dữ liệu realtime.

## 8. Tài nguyên thiết kế và quy trình bàn giao (đề xuất)

Tổ chức một nguồn chuẩn, khi Owner duyệt có thể đưa vào repo dưới `docs/design/`:

- `DESIGN.md`: principles, tokens, typography, responsive, a11y (nguồn chuẩn cho agent).
- `PAGE-SPEC.md`: navigation, layout, page inventory, user flows.
- `COMPONENT-SPEC.md`: component registry, controls, states, microcopy.
- `UI-CORE-MAPPING.md`: mapping, capability, contract gaps, data security.
- `fixtures/`: synthetic scenarios, trạng thái và evidence mẫu (chưa tạo JSON/schema trong phiên thiết kế này).
- `assets/`: icon set, logo, SVG, color/typography resources có license; chưa chọn bộ chính thức.
- `wireframes/`: light/dark, desktop/mobile và state variants; chưa tạo mockup high-fidelity.
- `DESIGN-QA.md`: checklist nghiệm thu và traceability page/component/fixture.

Chỉ tách file khi cần, tránh nhân bản nội dung. Phiên này mới tạo tài liệu foundation duy nhất, chưa tạo thư viện component, assets thực hoặc các file triển khai. Bước tiếp theo: duyệt visual direction và app shell; sau đó thiết kế Chat + component gallery, Teams/Resources/Usage; hoàn thiện wireframe trạng thái và đối chiếu hợp đồng Codex. Chọn thư viện UI/framework ở bước riêng theo tiêu chí hỗ trợ a11y, responsive, license, công sức bảo trì và mức độ tận dụng stack đã có.

### Design gate trước khi bàn giao triển khai

1. Owner duyệt visual direction, app shell và scope P0.
2. Các trang P0 có wireframe desktop/mobile và states quan trọng; component registry không trùng lặp.
3. Có contract mapping A/F/G cập nhật theo bản bàn giao Codex, fixture và capability flags; ghi rõ gap không triển khai.
4. Thiết kế không có thao tác phá hủy/chi phí thiếu xác nhận; dữ liệu nhạy cảm không phơi ra.
5. Tiêu chí a11y và responsive có thể kiểm thử; giai đoạn implementation mới chạy kiểm tra thực tế.
6. Chỉ nối một luồng nhỏ đầu cuối trước khi mở rộng: chọn project → brief → preflight → run có quyền → structured result/journal → verify → Owner acceptance. Không bỏ gate khi quota thấp.

**Trạng thái:** Draft design foundation v0.1; không phải nghiệm thu UI hoặc Core. Không sửa repo, không gọi provider, không triển khai dashboard.
