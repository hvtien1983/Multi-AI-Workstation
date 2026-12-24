# UI–Core mapping — design constraints
Căn cứ Kế hoạch tối ưu 0.2 đã được Owner xác nhận duyệt và Design Foundation 001; kiểm lại báo cáo Core mới nhất trước khi tích hợp.
- Dashboard / Workstation Core / Execution Worker là ba ranh giới trách nhiệm. Dashboard không tái hiện preflight hay orchestration trong UI.
- Entry points được tài liệu mô tả: Invoke-WorkstationAgent.ps1, Invoke-WorkstationCouncil.ps1, Invoke-WorkstationExecutor.ps1, Read-WorkstationJournal.ps1, Stop-WorkstationCouncil.ps1, WorkstationProviderPreflight.ps1. Đây không phải cam kết mọi API đã tích hợp; dùng adapter server/worker ở giai đoạn được duyệt.
- Team/Role/Project/Task: project chọn team và workspace tường minh, task giữ snapshot đội hình, AccountRef dùng chung nhiều đội. Không nhân đôi quota.
- Quota: bucket, unit, remaining, reset, source, observedAt, expiry; UNKNOWN/stale khác 0. NORMAL/RESERVE/UNAVAILABLE là advisory; ALLOW/ASK/SKIP là preflight. Chi thêm 0 USD trong phạm vi tối ưu hiện hành; thay ngân sách cần Owner.
- Execution/Validation/Acceptance độc lập; IsComplete/HasTruncatedTail không cho suy diễn PASS. Verify Gate theo bằng chứng Git/build/test sau lần sửa cuối và nghiệm thu Owner.
- Chỉ hiện Cancel khi capability hỗ trợ đúng entry point; chờ kết quả Core. Chat persistence, worker registry/heartbeat, live preview, polling/billing, orchestration đa dự án thật cần hợp đồng/kiểm chứng riêng.
- Trạng thái giao diện: loading, empty, error, offline, stale, unknown, blocked, awaiting approval, pending cancellation. Không để nút giả chức năng; ghi rõ chưa hỗ trợ.
