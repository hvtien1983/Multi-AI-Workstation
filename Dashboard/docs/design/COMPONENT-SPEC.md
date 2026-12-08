# Component specifications

**Ban Thiết kế · v0.3 · 07/12/2026**

| ID | Component/pattern | Trách nhiệm |
|---|---|---|
| CMP-01 | AppShell, Sidebar, Topbar, PageHeader | Điều hướng, ngữ cảnh, responsive |
| CMP-02 | Button, IconButton, Link, Menu | Primary/secondary/quiet/destructive; disabled/pending; accessible name |
| CMP-03 | TextInput, TextArea, Select, Combobox, Checkbox, Switch, Radio | Label rõ, helper, validation, read-only, dirty state |
| CMP-04 | SearchBar, FilterBar, DataTable, Pagination, DetailDrawer | Danh sách, filter, sort, empty/error; keyboard |
| CMP-05 | Tabs, Breadcrumb, Dialog, ConfirmDialog | Navigation, focus management, xác nhận thao tác có hệ quả |
| CMP-06 | StatusBadge, AlertBanner, Toast, EmptyState, Skeleton, ErrorState | Trạng thái thống nhất; không chỉ dựa màu; lỗi dài hạn không chỉ toast |
| CMP-07 | ProjectSwitcher, TeamSelector, WorkspaceSelector | Scope tường minh, báo mismatch, không tự thay đổi task snapshot |
| CMP-08 | ChatComposer, MessageBubble, TaskBriefCard | Nội dung, mode, data classification, quyền, nguồn; sanitize Markdown |
| CMP-09 | TaskStatusCard, TaskTimeline, ResultPanel | Tách Execution / Validation / Acceptance; log thiếu kết thúc không là PASS |
| CMP-10 | ProviderRow, AgentCard, ModelPicker, AccountRefPicker | Tái sử dụng AccountRef, không lộ danh tính/secret |
| CMP-11 | TeamRoleMatrix, RouteDecisionCard | Phiên bản, role, agent, tuyến dự phòng; lý do; advisory ≠ được phép chạy |
| CMP-12 | QuotaBucket, QuotaFreshness, PreflightDecision | Unit, remaining, reset, source, observed/expires; UNKNOWN không là 0 |
| CMP-13 | ApprovalCard, CancelTaskControl | Phạm vi phê duyệt cụ thể; hủy chỉ khi hỗ trợ; chờ xác nhận từ Core |
| CMP-14 | JournalViewer, EvidencePanel, VerifyGateCard | TaskId, metadata, integrity, git diff, build/test sau lần sửa cuối |
| CMP-15 | WorkerStatus, SourceSummary, BuildTestSummary, PreviewPanel | Capability, kết nối, trạng thái build/test có chứng cứ, preview bảo vệ |

Contract mỗi component: ID, mục đích, variant, dữ liệu vào, output intent, trạng thái, permission/capability, a11y, responsive, example/fixture, acceptance test. UI phát intent có cấu trúc, không trực tiếp gọi CLI, parse stdout tùy tiện, chứa secret hoặc tự quyết định ALLOW. Service/adapter tương lai chịu trách nhiệm ánh xạ và kiểm soát policy phía thực thi. Không cần xây component framework riêng nếu thư viện đã đáp ứng.

## Quy chuẩn trạng thái

- Execution: đề xuất nhãn UI Draft, Waiting, Running, Completed, Failed, Timed out, Cancellation requested, Cancelled, Blocked, Unknown; xác nhận ánh xạ với structured results trước khi binding. Không tự suy ra Running chỉ từ spinner.
- Validation: PASS / FAIL / NOT TESTED / UNKNOWN (giữ enum thật theo hợp đồng; không đánh đồng với execution). Acceptance: Pending / Approved / Rejected / Changes requested là nhãn UI đề xuất, chỉ Owner hoặc Verify Gate theo quyền đã xác nhận được ghi kết quả.
- Preflight: ALLOW / ASK / SKIP theo Core. ASK yêu cầu bổ sung/phê duyệt thích hợp, SKIP không gọi. Không có nút bỏ qua gate. NORMAL / RESERVE / UNAVAILABLE là tư vấn phân tuyến; UNKNOWN là tình trạng dữ liệu, không cấp quyền. Không tự suy diễn 25% là ngưỡng chính sách đã duyệt.
- Journal: IsComplete / HasTruncatedTail; không có event kết thúc -> thiếu bằng chứng, không hiển thị thành công. Council giữ kết quả từng provider kể cả khi một provider lỗi.
- Data states: loading, empty, stale, disconnected, unauthorized, unsupported, partial, error, success. Giữ timestamp của dữ liệu cuối, không tô xanh khi mất kết nối. Với quota không có tỷ lệ thì không vẽ progress bar; không cộng cửa sổ khác đơn vị. Không dùng quota như phần trăm tiến độ task.
- Microcopy mẫu: “Chưa xác minh hạn mức. Bổ sung bằng chứng trước khi gọi AI.”; “Đã yêu cầu hủy. Đang chờ xác nhận từ Worker.”; “Thực thi hoàn tất; chưa nghiệm thu.”; “Nhật ký thiếu sự kiện kết thúc. Chưa xác định kết quả cuối.”; “Đội hình mới chỉ áp dụng cho tác vụ mới.”

## Đặc tả binding ưu tiên (logical, không phải API)
| Component | Input tối thiểu | Intent / output | Gate / ca lỗi |
|---|---|---|---|
| ProjectSwitcher | projectRef, label, selected | select project | scope rõ; không đổi snapshot |
| ChatComposer | projectRef, workspaceRef, teamVersion, draft, mode, classification | submit brief | disable pending; không gọi CLI trực tiếp; idempotency cần xác minh |
| TaskStatusCard | TaskId, execution, validation, acceptance | open task | ba trạng thái độc lập; unknown không success |
| TaskTimeline | TaskId, event summaries, completeness | open evidence | giữ thứ tự/UTC; truncated tail cảnh báo |
| TeamRoleMatrix | teamRef/version, assignments, accountRef, capability | propose change | phiên bản mới, không sửa run cũ |
| AgentCard | agentRef, provider, model, accountRef, capability | edit/view | không lộ credential; account shared |
| QuotaBucket | AccountRef, window, unit, remaining, reset, observed, expires, source | view evidence | unknown không bar; stale rõ; không cộng bucket |
| PreflightDecision | decision, reason, evidence expiry | request clarification/approval | ALLOW/ASK/SKIP từ Core; ASK không chạy |
| ApprovalCard | task/run, scope, evidence, permission | approve/reject/request changes | Owner, chống double action; chờ xác nhận |
| CancelTaskControl | TaskId, cancelCapability, state | request cancellation | chưa xác nhận không hiển thị Cancelled |
| JournalViewer | metadata, IsComplete, HasTruncatedTail | inspect | sanitize; không raw secrets |
| VerifyGateCard | commit/run, checks, evidence | inspect/submit for review | sau lần sửa cuối; exit 0 không đồng nghĩa PASS |
| PreviewPanel | capability, authorized session, expiry | open authorized preview | unsupported/expired/unauthorized không mở URL |

Component còn lại dùng registry nhóm bên trên; trước implementation Agent cần xác nhận API/parameter, event, variant và fixture thật. Không tạo wrapper riêng nếu component thư viện đã đáp ứng.

## Bổ sung từ mẫu mới (tái sử dụng primitives; không sao chép JS)
| ID | Component / pattern | Inputs, output, state |
|---|---|---|
| CMP-16 | DashboardCard, MetricCard | Label/value/unit/source/time; unknown → —; open detail khi có quyền |
| CMP-17 | NoticeBanner (AlertBanner variant), StatusRow | Severity/text/source/action; chú thích snapshot/demo; không dùng warning nếu không cần |
| CMP-18 | ProviderCard (AgentCard/ProviderRow pattern) | Provider/agent/ref/capability/evidence; historical ≠ live |
| CMP-19 | SegmentedProgress | Counts/group/denominator/source; label count; no bar khi denominator unknown; không nhầm với task progress |
| CMP-20 | WorkflowDiagram | Role-based nodes/relations từ configuration; không hardcode Codex Coordinator; textual equivalent |
| CMP-21 | ModeSelector, TaskForm | Preference/brief/classification/scope; validation; AUTO UI advisory; không gọi CLI |
| CMP-22 | CodeViewer, ExpandableDetail | Authorized sanitized content, scroll/copy; no secrets/raw journal |
| CMP-23 | ChatHeader, ConversationList, MessageThread, TaskInspector | Scope/source/history/draft/read state; drawer; xem CHAT-SPEC.md |

CMP-01..15 là mã registry cũ đổi prefix; UI-01..12 là checklist nghiệm thu. Không cần tạo component mới nếu component hiện có đáp ứng. NoticeBanner và AlertBanner dùng một họ; ProviderCard không nhân đôi AgentCard logic. Dùng card/control radius, typography, token, focus theo DESIGN.md; áp dụng với Light/Dark/System. Chat components ưu tiên theo CHAT-SPEC.md.
