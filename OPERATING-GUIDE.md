# Phân tuyến và theo dõi hạn mức Workstation

## Chọn tuyến cho từng task

Mục tiêu là có nhiều task đạt nghiệm thu trong ngân sách Owner duyệt. Tính cả thời gian chờ, kiểm chứng và công sức làm lại. Giới hạn vận hành hiện tại là **0 USD chi thêm**.

| Việc cần làm | Tuyến phù hợp |
|---|---|
| Tìm file, lấy diff, chạy build/test, trích lỗi đã biết | PowerShell, Git, ripgrep hoặc test runner. |
| Khoanh vùng, viết brief, tổng hợp Verify Gate | Coordinator trong đội hình của project. Đội hình hiện hành dùng Claude Code. |
| Xin ý kiến độc lập trên dữ liệu PUBLIC hoặc SYNTHETIC | Một agent đủ năng lực qua Bridge. Ưu tiên Kilo Auto Free khi phù hợp và preflight cho phép. Copilot dùng quota đi kèm Pro khi quyền, model và số dư đã được xác minh. |
| Lỗi phức tạp, logic lõi, migration, rủi ro dữ liệu | Claude Code tự làm hoặc giao Codex với brief hẹp và tiêu chí kiểm chứng. |
| Review chéo trước khi trình Owner duyệt merge (bắt buộc với Full-flow, tùy rủi ro với Fast-track) | Codex qua kênh thực thi nội bộ, `-Sandbox read-only`. |

### Vị trí trong nhóm tham vấn

Phân công này dựa trên model và quota mà Bridge đang dùng, chưa có phép đo chất lượng riêng. Xem lại khi đổi model, đổi gói hoặc có kết quả so sánh.

| Thành viên | Vị trí | Lý do | Mode phù hợp |
|---|---|---|---|
| Antigravity (Gemini qua `agy`) | Phản biện chính, tổng hợp tài liệu | Khác hãng với Claude Code và Codex nên ý kiến độc lập hơn. Dùng quota đi kèm. | `CONSULT`, `RESEARCH` |
| Kilo Auto Free | Nghiên cứu nhanh, ý kiến thứ hai, việc phụ | Tuyến miễn phí. Model thay đổi theo thời điểm nên kết quả cần kiểm chứng kỹ hơn. | `RESEARCH`, `CONSULT` |
| Copilot | Dự bị: rà soát ngắn, câu hỏi về GitHub | Bridge ghim `claude-haiku-4.5`, cùng họ với Claude Code nên ít độc lập. Owner không định gia hạn Pro, còn gói Free chỉ có chọn model tự động, chưa được preflight chấp nhận. | `AUDIT`, `CONSULT` |

Antigravity và Gemini là cùng một tuyến trong Workstation. Khi cần Council, truyền rõ `-Providers Antigravity,Kilo` vì mặc định của script vẫn là Copilot và Kilo. Mọi lượt gọi vẫn chỉ nhận `PUBLIC`/`SYNTHETIC` và cần preflight `ALLOW`.

Ghi quyết định trong brief theo mẫu sau. Việc ghi quyết định chỉ để tư vấn và không khởi động agent.

- Project, workspace và phiên bản đội hình lúc nhận task.
- Mục tiêu, phân loại dữ liệu, rủi ro và hạn chót.
- Kiểm tra cục bộ đã làm, bằng chứng còn thiếu và tiêu chí đạt.
- Tuyến đề xuất, lý do, nguồn quota và mốc đọc. Nếu cần, ghi thời điểm xem lại.
- Khi đầu ra có lỗi cụ thể, xem xét tối đa một lần sửa ở task thường. Lần gọi mới cần quyết định và preflight phù hợp. Chỉ chọn Council khi có một quyết định cụ thể cần thêm góc nhìn.

## Ghi quota tại thời điểm quyết định

| Trường | Cách ghi |
|---|---|
| Nguồn | Usage chính thức của Codex, Antigravity Usage, GitHub Usage/Billing, hoặc bằng chứng Kilo Free đã xác minh. |
| Định danh | AccountRef, provider, model, kênh và loại quota. Dùng định danh tham chiếu, tránh đưa thông tin tài khoản thô vào báo cáo. |
| Đo lường | Thời điểm UTC, số còn lại, đơn vị, cửa sổ, kỳ reset và thời điểm hết hiệu lực nếu nguồn có. Ghi một dòng cho mỗi cửa sổ. |
| Chi phí | Tuyến miễn phí hay quota đã có trong gói, trạng thái chi thêm và fallback đã xác minh. |
| Thiếu dữ liệu | Ghi UNKNOWN và lý do. Nếu preflight chỉ xác nhận đủ cho một lượt, giữ nguyên trạng thái đó. Kilo Free có thể thiếu số dư dạng số. |

- **NORMAL:** Chọn theo năng lực, thời hạn và chi phí đến nghiệm thu.
- **RESERVE:** Giữ hạn mức cho việc khó hoặc đang chặn tiến độ. Với Codex, có thể dùng mức **còn 25% hoặc thấp hơn** ở một cửa sổ đang áp dụng làm tín hiệu tư vấn. Xét từng cửa sổ cùng mốc reset và hạn chót.
- **UNAVAILABLE:** Chờ hoặc trình phương án khác khi tuyến đã hết quota hay không đủ điều kiện. UNKNOWN là trạng thái dữ liệu. Quyết định gọi vẫn do preflight hiện hành của kênh tham vấn. ASK/SKIP chặn khởi chạy.
- Quota theo tài khoản và cửa sổ. Hai đội cùng dùng một AccountRef thì tham chiếu cùng số dư. Khi có chạy đồng thời, chênh lệch số dư là quan sát cấp tài khoản. Khi đổi kỳ reset, tách lần đo.

## Hợp đồng ban đầu cho Dashboard

[Fixture hai đội hình](tests/fixtures/project-team-routing.json) là dữ liệu giả lập phục vụ đối chiếu hợp đồng. Tệp này mô tả phân công Role trong Team, project/workspace, snapshot khi bắt đầu task và AccountRef dùng chung. Các script hiện hành nhận tham số CLI của riêng chúng. Một giao diện tương lai có thể chuyển cấu hình thành các tham số dưới đây.

| Thao tác | Entry point | Đầu ra cần đọc |
|---|---|---|
| Tham vấn đơn | Invoke-WorkstationAgent.ps1 với Provider, Mode, Task, DataClassification, PreflightPath và AsResult. | Kết quả có trạng thái và Reply. Preflight có thể lấy qua PreflightResult hoặc luồng Information. |
| Council | Invoke-WorkstationCouncil.ps1 với Providers, Task, DataClassification và PreflightPath. | Kết quả từng provider, Preflight, trạng thái thực thi và vị trí nhật ký. |
| Thực thi nội bộ | Invoke-WorkstationExecutor.ps1 với TargetDirectory, Task hoặc TaskBriefPath và Sandbox. | TaskId, Started, ExecutionStatus, ExitCode, LogPath và Reply. Sandbox mặc định read-only. |
| Đọc journal và hủy | Read-WorkstationJournal.ps1 với Path. Stop-WorkstationCouncil.ps1 với TaskId cho lượt có cơ chế hủy tương ứng. | IsComplete, HasTruncatedTail và trạng thái hủy. Giữ trạng thái chưa hoàn tất khi journal thiếu sự kiện cuối. |

Gắn ngữ cảnh project/workspace và phiên bản đội hình một lần khi giao task. Khi đội đổi thành viên hoặc nhiệm vụ, dùng phiên bản mới cho task tiếp theo. Khi thiếu quota, chỉ đề xuất chờ hoặc quyết định lại theo hạn chót và ưu tiên của Owner. Thuê bao, credits và cảnh báo là thông tin quan sát có nguồn và thời điểm. Owner quyết định gia hạn hoặc mua thêm. Tách trạng thái thực thi, kết quả Verify Gate và quyết định nghiệm thu của Owner.

## Kiểm chứng trước nghiệm thu

Chạy kiểm tra cục bộ trên diff ở repo đích, rồi build/test phù hợp sau lần sửa cuối. Dùng journal reader cho Council/Executor khi có lượt chạy. Trong một tuần có đầu việc tương đương, ghi số task đạt, tổng thời gian đến nghiệm thu, lượt Codex trên task đạt, lượt chuyển tuyến và chi ngoài gói. Ghi rõ phần dữ liệu còn thiếu và quan sát tài khoản dùng chung.
