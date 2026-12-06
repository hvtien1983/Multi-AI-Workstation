# Multi-AI Workstation — Ngữ cảnh dự án

## Mục tiêu

Dùng Codex trên Windows để điều phối nhiều AI độc lập cho các tác vụ nghiên cứu, lập phương án và rà soát. Chủ dự án có thể giao việc qua Codex Desktop hoặc Android. Ưu tiên các gói đang có và giữ chi phí phát sinh ở 0 đồng.

## Vai trò

| Vai trò | Trách nhiệm |
| --- | --- |
| Chủ dự án | Đặt mục tiêu, ưu tiên và quyết định các thay đổi về phạm vi hoặc chi phí. |
| Phòng nghiên cứu Instant | Làm rõ yêu cầu, so sánh lựa chọn, nêu bằng chứng và câu hỏi cần kiểm chứng. |
| Codex Desktop | Kiểm tra nguồn, điều phối các agent, tổng hợp ý kiến, triển khai và kiểm thử trên PC khi được giao. |
| Copilot, Kilo, Gemini | Cung cấp ý kiến độc lập theo tác vụ. Codex đối chiếu kết quả trước khi áp dụng. |

## Cách làm việc

- FAST dùng Codex trực tiếp. CONSULT so sánh phương án. RESEARCH tổng hợp tài liệu được cung cấp. AUDIT rà soát dựa trên bằng chứng. COUNCIL lấy ý kiến độc lập từ nhiều agent.
- Chỉ chia sẻ thông tin cần thiết với các nhà cung cấp. Kilo Auto Free dùng dữ liệu công khai hoặc dữ liệu mẫu. Giữ nội dung riêng trong project tương ứng. Khi cần tham vấn, mô tả tình huống giả lập và kiểm chứng trên nguồn thật ở máy.
- Đọc `README.md` để biết cách chạy và `AGENTS.md` để biết quy tắc điều phối. Dùng [SUMMARY.md](SUMMARY.md) để xác định vấn đề đã kiểm chứng, giới hạn và bước tiếp theo.
- Khi bàn giao đề xuất cho Codex, nêu đầu ra cần có, phạm vi và tiêu chí đạt. Dùng commit hoặc kết quả kiểm thử làm mốc khi cập nhật trạng thái.

## Phạm vi baseline

Council giữ JSON Lines UTF-8 làm nhật ký MVP và phân biệt thực thi, kiểm tra đầu ra, nghiệm thu. Đã kiểm thử luồng Android với Gemini qua Antigravity và Kilo Auto Free. Copilot còn `NOT TESTED` trong Android Council vì chưa xác minh được hạn mức. Workstation dùng có giám sát trong phạm vi đã thử. Toàn bộ MVP và vận hành không giám sát vẫn chờ nghiệm thu.

## Trạng thái HARDENING-002

HARDENING-002 (`07f291c`) áp dụng phân loại dữ liệu tại Bridge và Council. Khi chưa có căn cứ phân loại, mặc định UNKNOWN và dừng gửi. Chỉ PUBLIC hoặc SYNTHETIC mới có thể gửi sau khi kiểm tra điều kiện của provider. Nhật ký mới lưu metadata. SEC-02 là LOCAL PASS và SEC-03 là NOT TESTED với provider thật.

HARDENING-002B đã đồng bộ skill cài trên PC với bản checkout. Codex app-server mới nhận diện đúng bản cài và CLI giả lập xác nhận quy tắc phân loại. Hai cây `.workstation/tasks` và `.workstation/reports` có DACL giới hạn cho tài khoản vận hành, SYSTEM và Administrators. Retention áp dụng cho nhật ký metadata đủ điều kiện sau 30 ngày kể từ `task_completed`, chỉ liệt kê bằng dry-run. LOG-03 chưa đạt toàn phần vì chưa thử từ tài khoản ngoài danh sách cấp quyền.

Mã nguồn chia sẻ tại [repo Multi-AI-Workstation](https://github.com/hvtien1983/Multi-AI-Workstation). Tệp nhật ký Council và báo cáo riêng được lưu cục bộ và loại khỏi Git.

## Trạng thái HARDENING-003

Project Owner đã nghiệm thu cục bộ preflight bắt buộc và ngân sách chi thêm 0 USD. COST-02 là LOCAL PASS. Kiểm tra provider thật và xác minh billing tự động là NOT TESTED. Council ghi quyết định chi phí trong JSONL metadata-only. Bridge trực tiếp chưa có nhật ký bền vững đầy đủ.
