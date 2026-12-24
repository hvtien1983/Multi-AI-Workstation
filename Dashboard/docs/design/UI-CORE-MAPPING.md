# UI–Core mapping

**Ban Thiết kế · v0.3 · 07/12/2026**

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

## Baseline và nguyên tắc tích hợp
Chuẩn hóa giao diện trước khi tích hợp Workstation Core: design system, app shell, page templates, components, controls, trạng thái, dữ liệu fixture và hợp đồng nối UI–Core. Không triển khai mã nguồn, không thêm API/DB/router, không gọi provider, không thay đổi Core. Mọi thiết kế dưới đây là đề xuất trừ các định hướng Owner đã nêu.

Nguồn nền: `ke-hoach-toi-uu-multi-ai-workstation-v0.2.md` (đặc biệt R04–R16, mục 5–7); `README.md`, `AGENTS.md`, `CONTEXT (1).md`, `SUMMARY.md`, `MVP-READINESS-REPORT.md` ngày 06/12/2026; Product Design 001 và yêu cầu Owner. Kế hoạch 0.2 được Owner xác nhận đã duyệt trong trao đổi. Bản đính kèm cũ mô tả Codex điều phối và log có nội dung; kế hoạch 0.2 cập nhật Antigravity Coordinator, Codex Executor và journal metadata-only. Dùng kế hoạch mới làm căn cứ, không xem báo cáo cũ là trạng thái runtime hiện tại. Chưa đọc checkout đang được Codex sửa; chưa có báo cáo kết quả tối ưu mới nhất. Baseline được báo trong kế hoạch: HEAD 59aef77cb3d43277696588940f808cb7ed331e8b, worktree chưa xác minh sạch. Không tuyên bố các hợp đồng mới đã chạy thật.

## Gate trước binding
Đối chiếu bản bàn giao tối ưu mới nhất của Codex; lập bảng param/result thật, phiên bản, capability, lỗi và bằng chứng. Không tự viết API để khớp mockup; UI phát intent, adapter/server thực hiện kiểm quyền và policy. Không giả định A nghĩa là đã nghiệm thu. F chỉ là fixture; G là gap. Đặc biệt Core mới có routing advisory, chưa có scheduler đa dự án hoặc failover tự động đã nghiệm thu. Chỉ dùng synthetic/public cho Kilo theo chính sách; private context không đi qua provider không được phép.

## Chat bổ sung v0.3
CHAT-SPEC.md định nghĩa UI logical model, không đổi CLI hay schema JSONL. Message ordinary / propose task là intents riêng; chưa có hợp đồng Chat send/store/reconnect (G). AUTO là preference/advisory (F), không truyền như Mode CLI. RunRef/ConversationRef là logical keys, cần mapping thực tế. Preflight/approval/evidence dùng entry point đã mô tả (A/F), không tự ghi Owner acceptance hoặc cho phép thực thi từ UI. Chat inspector chỉ đọc metadata/evidence theo quyền. Streaming, attach/upload, remote submit idempotency và generalized cancel đều G nếu chưa có bàn giao mới. Mock Services chỉ synthetic khi Owner giao prototype; giao diện live không substitute demo nếu thiếu evidence.
