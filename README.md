# Multi-AI Workstation

Codex Desktop điều phối và thực thi trên Windows. ChatGPT Project giữ yêu cầu và quyết định thiết kế. Android là điểm giao việc và theo dõi từ xa.

## Chạy các agent

Cần PowerShell 7, GitHub Copilot CLI và một tài khoản có quyền dùng Copilot. Trên Windows, có thể cài CLI qua `winget install GitHub.Copilot`. Giữ ngân sách sử dụng thêm ở 0 USD. Nếu CLI nằm ngoài thư mục cài mặc định của WinGet, truyền đường dẫn tệp thực thi bằng `-CopilotPath`.

```powershell
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -SmokeTest
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Mode CONSULT -Task 'Compare JSON and Markdown for a shared task log.'
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Provider Kilo -SmokeTest
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Provider Kilo -Mode AUDIT -Task 'Review this sample API naming convention: use nouns for endpoints.'
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Provider Antigravity -SmokeTest
```

Kilo cần Node.js và `npm install -g @kilocode/cli`. Script chọn `kilo/kilo-auto/free` cho cả phản hồi chính và tác vụ nền. Chỉ gửi dữ liệu công khai hoặc dữ liệu mẫu qua Kilo Auto Free do nhà cung cấp mô hình có thể giữ prompt. [Chính sách sử dụng Kilo Auto Free](https://kilo.ai/docs/getting-started/using-kilo-for-free)

Antigravity cần CLI `agy` và tài khoản Google có quyền sử dụng Gemini. Script chọn `gemini-4-hydrogen-low`, chạy ở chế độ lập kế hoạch trong thư mục tạm và giới hạn lượt gọi ở 45 giây. Kiểm tra hạn mức bằng `agy usage`. [Tài liệu Antigravity CLI](https://antigravity.google/docs/cli/headless/)

Lệnh trả lời qua stdout và báo lỗi nếu CLI thoát thất bại hoặc thiếu phản hồi. `CONSULT`, `RESEARCH` và `AUDIT` dùng chỉ dẫn theo vai trò. Muốn lấy nhiều ý kiến, gọi cùng một tác vụ mẫu với từng nhà cung cấp và để Codex đối chiếu kết quả. Repo công khai chỉ chứa mã và ví dụ tổng hợp.

## Kiểm thử từ Android

Trong cuộc trò chuyện Codex đang kết nối với PC Windows, gửi **Chạy `Test-Workstation.ps1 -IncludeAntigravity` trên PC và báo kết quả từng agent**. Codex chạy lệnh dưới đây từ thư mục repo. Đạt khi Android nhận được `PASS` cho từng agent và lệnh kết thúc với mã `0`. Bỏ `-IncludeAntigravity` để thử riêng hai cầu nối Copilot và Kilo.

```powershell
pwsh -NoProfile -File ./Test-Workstation.ps1 -IncludeAntigravity
```

## Chạy Council và lưu kết quả

Từ PowerShell 7, gửi cùng một tác vụ mẫu cho các agent đã chọn:

```powershell
./Invoke-WorkstationCouncil.ps1 -Mode AUDIT -Providers Copilot,Kilo,Antigravity -Task 'Review this example: use one JSON Lines log per task.'
```

Council chạy các agent độc lập với cùng nội dung. Codex đọc `Results` để đối chiếu nhận xét và tổng hợp cho người giao việc. Mặc định dùng Copilot và Kilo. Chỉ gửi tác vụ công khai hoặc tác vụ mẫu nếu danh sách có Kilo.

Mỗi lượt tạo một tệp `.workstation/tasks/<TaskId>.jsonl` lưu cục bộ và được Git bỏ qua. Nhật ký chứa nội dung tác vụ, chế độ, thời điểm UTC và kết quả của từng agent. Tiến trình Council ghi riêng mỗi tệp nên các lượt chạy đồng thời không cùng ghi một tệp. Khi một agent lỗi, Council tiếp tục gọi các agent còn lại, giữ kết quả đã thu được và trả mã thoát `1`. Nếu tiến trình bị ngắt, tệp giữ các sự kiện đã ghi và có thể thiếu sự kiện `task_completed`.

| Thành phần | Trạng thái |
| --- | --- |
| Codex Desktop | Điều phối và thực thi |
| GitHub Copilot CLI | Script đã vượt qua bài kiểm thử `-SmokeTest` trên Windows |
| Kilo CLI | Auto Free đã trả về `KILO_BRIDGE_OK` với chi phí báo cáo bằng 0 |
| Google Antigravity | Gemini 4 Hydrogen (Low) đã trả về `ANTIGRAVITY_BRIDGE_OK` |
| ChatGPT Project | Đã đọc ngữ cảnh khởi động |
| Codex Android | Kết nối với Desktop theo xác nhận của chủ dự án. Chờ thử cầu nối từ Android. |

## Mốc đầu tiên

1. Chạy một prompt mẫu qua GitHub Copilot CLI bằng tài khoản GitHub hiện có.
2. Xác nhận Codex nhận được phản hồi và mã thoát thành công mà không cần thao tác trung gian.
3. Kiểm tra lại cùng quy trình khi giao việc từ Android.

Giữ chi phí phát sinh ở 0 đồng. Dùng prompt mẫu độc lập cho lượt thử đầu tiên.

## Trạng thái ngày 06/12/2026

- `Invoke-WorkstationAgent.ps1 -SmokeTest` trả về `WORKSTATION_BRIDGE_OK` với mã thoát `0` trên GitHub Copilot CLI 1.0.121.
