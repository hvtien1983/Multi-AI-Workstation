# Multi-AI Workstation — Ngữ cảnh dự án

## Mục tiêu

Dùng **Google Antigravity** làm **Điều phối viên chính (Main Coordinator)** trên Windows để điều phối nhiều AI theo đúng chuyên môn cho nghiên cứu, lập phương án, triển khai và nghiệm thu, đồng thời bảo toàn hạn mức Codex cho các tác vụ code phức tạp và giữ chi phí phát sinh ở 0 đồng.

## Vai trò

| Vai trò | Trách nhiệm |
| --- | --- |
| Chủ dự án (Project Owner) | Đặt mục tiêu, ưu tiên, duyệt phạm vi/chi phí và nghiệm thu cuối cùng. |
| ChatGPT (nhóm nghiệp vụ / nghiên cứu) | Nghiên cứu nghiệp vụ, định hướng, phản biện đầu bài. Tài liệu nghiệp vụ gốc và báo cáo nghiệm thu chính thức có thể đi qua Google Drive Handoff; spec kỹ thuật và bàn giao task cho agent chuẩn hóa bằng Markdown trong Git. |
| Google Antigravity (Điều phối viên chính) | Phân luồng **Fast-track** / **Full-flow**, đọc repo trước để khoanh vùng file & viết `task_brief` gọn, quản lý trạng thái/worktree, điều phối kênh tham vấn và kênh thực thi, chạy **Verify Gate** và tổng hợp trình Owner. |
| Subagent nội bộ / Kilo Auto Free | Đọc hiểu nhẹ, nghiên cứu nhanh, boilerplate/code thông thường. **Kilo Auto Free** chỉ nhận dữ liệu `PUBLIC` hoặc `SYNTHETIC`. |
| Codex CLI (Executor code phức tạp) | Chỉ chạy qua kênh thực thi nội bộ (`Invoke-WorkstationExecutor.ps1`) cho logic lõi, refactor lớn, migration khó sau khi Antigravity đã khoanh vùng ngữ cảnh hẹp nhất. |
| Nhóm tham vấn (`Copilot`, `Kilo`, `Gemini` / Council) | Cung cấp ý kiến độc lập trên dữ liệu `PUBLIC`/`SYNTHETIC` qua `WorkstationDataPolicy.ps1` và `WorkstationProviderPreflight.ps1`. Antigravity đối chiếu trước khi áp dụng. |

## Cách làm việc

- **Hai luồng điều phối:**
  - **Fast-track** (sửa lỗi nhỏ, task rõ phạm vi): Antigravity phân tích → tự xử lý hoặc giao subagent nội bộ (`flash` / `flash_lite`) → Verify Gate → báo Owner.
  - **Full-flow** (feature mới, đổi kiến trúc, bài toán phức tạp): Antigravity khảo sát repo, khoanh vùng file & viết `task_brief` gọn → tham vấn Council (nếu cần, trên bài toán giả lập/công khai) → giao thực thi đúng chuyên môn (Codex CLI cho code phức tạp) → Verify Gate → báo Owner.
- **Tách bạch 2 kênh thực thi:**
  - *Kênh tham vấn công khai/giả lập* (`Invoke-WorkstationAgent.ps1`, `Invoke-WorkstationCouncil.ps1`): `CONSULT`, `RESEARCH`, `AUDIT`, `COUNCIL` — chỉ gửi `PUBLIC` hoặc `SYNTHETIC`, có preflight 0 USD, `OutputConstraints`, nhật ký JSONL metadata-only.
  - *Kênh thực thi code nội bộ* (`Invoke-WorkstationExecutor.ps1`): chạy `codex exec` cục bộ trong thư mục/worktree đích (`-TargetDirectory`, `-Worktree`, `-Sandbox`), không đẩy mã nguồn dự án sang API công khai/miễn phí bên thứ ba.
- Đọc `README.md` để biết cách chạy và `AGENTS.md` để biết quy tắc điều phối. Dùng [SUMMARY.md](SUMMARY.md) để xác định vấn đề đã kiểm chứng, giới hạn và bước tiếp theo.
- Dự án đích đang tạm dừng chờ mô hình điều phối mới: `d:\HVTIEN\DEV\VibeCoding\Projects\BusinessHub` (`.NET 10`, Blazor, LocalDB; đang tạm dừng sau khi hoàn tất nhánh Không duyệt của Phiếu đề xuất tại `.sandbox/p01-businesshub`, chưa commit/push).

## Phạm vi baseline

Council giữ JSON Lines UTF-8 làm nhật ký MVP và phân biệt thực thi, kiểm tra đầu ra, nghiệm thu. Đã kiểm thử luồng Android với Gemini qua Antigravity và Kilo Auto Free. Copilot còn `NOT TESTED` trong Android Council vì chưa xác minh được hạn mức. Workstation dùng có giám sát trong phạm vi đã thử. Toàn bộ MVP và vận hành không giám sát vẫn chờ nghiệm thu.

## Trạng thái HARDENING-002

HARDENING-002 (`07f291c`) áp dụng phân loại dữ liệu tại Bridge và Council. Khi chưa có căn cứ phân loại, mặc định UNKNOWN và dừng gửi. Chỉ PUBLIC hoặc SYNTHETIC mới có thể gửi sau khi kiểm tra điều kiện của provider. Nhật ký mới lưu metadata. SEC-02 là LOCAL PASS và SEC-03 là NOT TESTED với provider thật.

HARDENING-002B đã đồng bộ skill cài trên PC với bản checkout. Codex app-server mới nhận diện đúng bản cài và CLI giả lập xác nhận quy tắc phân loại. Hai cây `.workstation/tasks` và `.workstation/reports` có DACL giới hạn cho tài khoản vận hành, SYSTEM và Administrators. Retention áp dụng cho nhật ký metadata đủ điều kiện sau 30 ngày kể từ `task_completed`, chỉ liệt kê bằng dry-run. LOG-03 chưa đạt toàn phần vì chưa thử từ tài khoản ngoài danh sách cấp quyền.

Mã nguồn chia sẻ tại [repo Multi-AI-Workstation](https://github.com/hvtien1983/Multi-AI-Workstation). Tệp nhật ký Council và báo cáo riêng được lưu cục bộ và loại khỏi Git.

## Trạng thái HARDENING-003

Project Owner đã nghiệm thu cục bộ preflight bắt buộc và ngân sách chi thêm 0 USD. COST-02 là LOCAL PASS. Kiểm tra provider thật và xác minh billing tự động là NOT TESTED. Council ghi quyết định chi phí trong JSONL metadata-only. Bridge trực tiếp chưa có nhật ký bền vững đầy đủ.

## Hướng nghiên cứu dài hạn

Ưu tiên nghiên cứu Local AI, tuyến model miễn phí và phân công theo chuyên môn để giảm hạn mức Codex tiêu hao trên mỗi tác vụ đạt nghiệm thu. Vai trò Agent mô tả công việc, quyền và tiêu chí đầu ra. Provider và model là lựa chọn thực thi phải qua chính sách dữ liệu và preflight. Codex giữ vai trò điều phối, kiểm chứng và nghiệm thu.

Định hướng của Owner là không tiếp tục gia hạn GitHub Copilot Pro. Khả năng duy trì CLI với Copilot Free cần xác minh sau khi chuyển gói. Theo dõi mức ưu tiên, bằng chứng và tiêu chí kiểm chứng trong [Research Backlog](RESEARCH-BACKLOG.md).
