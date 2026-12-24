# Multi-AI Workstation — Trạng thái

## Cập nhật ngày 25/12/2026

- `main` ở `d03b5eb`, đã gộp kênh Executor và luồng MAIW R1 có giám sát (PR 1).
- Owner chốt phân vai: Claude Code chỉ huy, lập kế hoạch và sửa code chính. Codex review chéo và nhận việc khó. Kilo Auto Free nghiên cứu và làm việc phụ với dữ liệu `PUBLIC`/`SYNTHETIC`. Owner duyệt trước khi merge.
- `Test-JournalSecurity.ps1` từng lỗi ở phiên không có quyền quản trị, vì bước khôi phục ACL cần `SeSecurityPrivilege`. Test nay chỉ khôi phục phần quyền truy cập (DACL).
- Dashboard Blazor nằm ở `Dashboard/`. Khung giao diện, menu và theme chạy được. Trang Overview đọc trạng thái tác vụ từ nhật ký cục bộ, chỉ đọc. Các trang còn lại là khung giữ chỗ, chưa nối với lõi.
- Khi đưa Dashboard vào, đã sửa các lỗi mà báo cáo UI-002-FIX-001 ghi là đạt: `BbPortalHost` không hoạt động (cảnh báo RZ10012 là lỗi thật), menu không đổi khi đổi kích thước cửa sổ, menu không ẩn và nền mờ không hiện ở cỡ máy tính bảng, và nhãn theme sai lúc mở trang.
- Đã sửa lỗi Codex không mở được terminal: sandbox từ chối PowerShell bản Microsoft Store (`CreateProcessAsUserW failed: 5`). Executor nay để Codex dùng Windows PowerShell và trả `FAIL` khi mọi lệnh shell bị chặn, thay vì báo `PASS`.
- Toàn bộ MVP, SEC-03 và LOG-03 vẫn chưa nghiệm thu đầy đủ.

Các phần dưới đây là hồ sơ ngày 06/12/2026, giữ nguyên theo phân vai lúc đó.

Mốc mã nguồn chia sẻ là commit [`904d4c3`](https://github.com/hvtien1983/Multi-AI-Workstation/commit/904d4c3). Baseline cục bộ là e3ff987 (HARDENING-003). Project Owner đã nghiệm thu HARDENING-003 ở mức Local Acceptance.

## Đã kiểm chứng

- PowerShell trên Windows gọi thành công GitHub Copilot CLI, Kilo Auto Free và Gemini qua Google Antigravity CLI. Bài thử chung trả về 3/3 PASS. Một lượt Copilot đã sử dụng Claude Sonnet qua Copilot.
- Council gửi cùng tác vụ cho từng agent, trả kết quả để Codex đối chiếu và lưu một tệp JSON Lines mỗi tác vụ. Đã chạy với cả ba agent và thử tình huống một agent lỗi, hai phần kết quả và lỗi được ghi theo từng agent.
- Trang demo cục bộ trong `demo/` có `index.htm`, `main.css`, `main.js`. Đã kiểm tra các nút JavaScript trên Edge ở hai kích thước màn hình. Các nút dùng dữ liệu mô phỏng.
- Skill `multi-ai-orchestrator` đã được cài và kiểm tra hợp lệ trên PC. Đường dẫn tham chiếu đã chuyển sang bản trên ổ D.
- Đã dùng Workstation cho một lượt rà soát dự án khác. Các agent nhận tình huống giả lập và Codex đối chiếu riêng với mã nguồn.

## Bằng chứng nghiệm thu baseline

| Mốc | Kết quả | Bằng chứng |
| --- | --- | --- |
| AND-20261206-001 | PASS phía PC | Android gửi tác vụ FAST. PC xác minh Git HEAD, ba script và cú pháp. |
| AND-20261206-002 | Execution PASS, Acceptance FAIL | Gemini và Kilo trả kết quả. Nhật ký sai dấu tiếng Việt và Gemini vượt 200 từ. |
| FIX-001 | Local Regression PASS | Sửa giải mã stdout UTF-8, xác minh dữ liệu qua JSONL, phát hiện đuôi ghi dở và tách ba lớp trạng thái. Hồi quy được chạy lại trong BASELINE-002. |
| AND-20261206-003 | AND-01C PASS, SKILL-02 PASS | Phiên Android mới dùng skill để chạy Council. Gemini 181 từ, Kilo 140 từ. Cả hai trong giới hạn 200 từ và khớp từng ký tự với JSONL. Đủ bốn sự kiện và exit 0. |

## Trạng thái HARDENING-002

| Tiêu chí | Trạng thái | Bằng chứng |
| --- | --- | --- |
| SEC-02 | LOCAL PASS | CLI giả lập xác nhận phân loại bị chặn không khởi động provider. |
| SEC-03 | NOT TESTED | Chưa kiểm chứng cô lập tệp, MCP và connector với provider thật. |
| LOG-03 | Chưa đạt toàn phần | DACL thực tế trên hai cây đã được thu hẹp. Tài khoản vận hành đọc/ghi được với token hiện tại. Retention metadata 30 ngày đã áp dụng ở chế độ dry-run. Từ chối truy cập bằng tài khoản ngoài danh sách: NOT TESTED. |

## Trạng thái HARDENING-003

COST-02 là LOCAL PASS theo nghiệm thu của Project Owner. Bridge trực tiếp chưa có nhật ký bền vững đầy đủ. Xác minh hạn mức tự động và vận hành với provider thật trên baseline này vẫn NOT TESTED. Mỗi lượt cần bằng chứng có thời hạn do Owner xác nhận. ASK và SKIP chặn khởi chạy provider.

## Trạng thái HARDENING-004

Bridge và Council dùng cùng `OutputConstraints` để tạo prompt và nghiệm thu. Project Owner đã phê duyệt Local Acceptance cho HARDENING-004. BUG-004 là LOCAL PASS. Nghiệm thu MVP có giám sát vẫn đang chờ.

## Giới hạn đã biết

- **Copilot Android Council: NOT TESTED.** Hai lượt Council Android bỏ qua Copilot vì chưa xác minh được hạn mức. Kết quả smoke test Windows vẫn là bằng chứng riêng.
- **Toàn bộ MVP chưa nghiệm thu.** Còn bài thử RESEARCH đối chiếu nguồn và các điều kiện về timeout, hủy tác vụ, kiểm soát dữ liệu và chi phí khi chạy không giám sát.
- Chưa thiết lập đường gọi riêng qua Claude Code. Chưa kiểm thử khả năng khôi phục nhật ký khi tiến trình hoặc PC tắt đột ngột.
- `demo/` và `skills/` có ở bản cục bộ trên ổ D. Commit chia sẻ ở trên là mốc của các script Workstation và tài liệu đã đưa lên GitHub.

## Hướng làm tiếp

Dùng mức Workstation hiện tại vào các tác vụ thật. Chỉ ưu tiên nâng skill hoặc thêm tự động hóa khi gặp vấn đề lặp lại có thể mô tả và kiểm thử. Phòng nghiên cứu có thể rà lại tiêu chí MVP, tổng hợp các vướng mắc theo mức ưu tiên và chuyển đề bài cụ thể cho Claude Code.
