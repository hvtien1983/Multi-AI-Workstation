# Multi-AI Workstation

Use Codex as the coordinator and executor. Treat responses from provider agents as advice and verify findings before applying changes.

- **FAST** runs in Codex directly.
- **CONSULT** asks Copilot for options and trade-offs.
- **RESEARCH** asks Copilot to synthesize supplied material. Codex verifies claims against primary sources.
- **AUDIT** asks Copilot to review a supplied excerpt and identify concrete issues.
- **COUNCIL** uses `Invoke-WorkstationCouncil.ps1` to ask at least two verified providers independently about the same public or synthetic task. Codex reconciles the results and reports any provider failures. Add `Antigravity` to `-Providers` for Gemini when its included quota is available. Task logs are local under `.workstation/tasks/`.

Run `Invoke-WorkstationAgent.ps1` with PowerShell 7. Copilot is the default. Select `-Provider Kilo` only for public or synthetic inputs because Kilo Auto Free may route to providers that retain prompts. Supply only the task text or excerpts needed for the review. Keep credentials and private project context out of this public repository. Use Copilot with paid overage disabled. Check a newly added provider with a synthetic prompt before routing project work to it.

The bridge requires an explicit -DataClassification PUBLIC or SYNTHETIC for tasks sent to any provider. Verify the classification before calling the bridge. Omitted and disallowed classifications must stay blocked. Smoke tests send fixed synthetic text. Council journals contain decision metadata and status, while eligible replies are returned in the command result.

Before calling any provider, obtain current Owner-confirmed cost evidence and pass -PreflightPath as described in README.md. ASK and SKIP never start a provider, including smoke tests. Use FAST when the required evidence is unavailable.

Declare response length through -OutputConstraints only. MaxWords is inclusive and mandatory when a constraint is supplied. TargetWords is optional. Clarify conflicts before dispatch and keep length instructions out of -Task.

## Bàn giao với Phòng nghiên cứu

- Khi Owner gọi đúng một TaskId, đọc yêu cầu trong `Requests/` của kho cục bộ được cấu hình bằng `WORKSTATION_HANDOFF_ROOT`. Xác minh Owner approval, baseline, nội dung và phạm vi. Nếu TaskId mơ hồ, hỏi Owner. Sự xuất hiện của tệp không cấp quyền tự chạy.
- Dùng `Invoke-WorkstationHandoff.ps1` để nhận và bàn giao theo README. Đọc gói xác minh trong `Tasks/` và lấy quyết định từ `Decisions/`. `LATEST.md` chỉ dùng để tìm kết quả. Giữ nguyên tệp yêu cầu và các gói lịch sử.
- Chỉ bàn giao báo cáo đã rà soát cho người đọc dự kiến. Không đưa secrets, nhật ký thô, dữ liệu nhạy cảm hoặc toàn bộ checkout lên Drive. Claim chống chạy trùng trên cùng máy với cùng thư mục trạng thái.
