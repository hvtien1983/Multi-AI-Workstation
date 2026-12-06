# Multi-AI Workstation

Codex Desktop điều phối và thực thi trên Windows. ChatGPT Project giữ yêu cầu và quyết định thiết kế. Android là điểm giao việc và theo dõi từ xa.

## Chạy agent đầu tiên

Cần PowerShell 7, GitHub Copilot CLI và một tài khoản có quyền dùng Copilot. Trên Windows, có thể cài CLI qua `winget install GitHub.Copilot`. Giữ ngân sách sử dụng thêm ở 0 USD. Nếu CLI nằm ngoài thư mục cài mặc định của WinGet, truyền đường dẫn tệp thực thi bằng `-CopilotPath`.

```powershell
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -SmokeTest
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Mode CONSULT -Task 'Compare JSON and Markdown for a shared task log.'
```

Lệnh trả lời qua stdout và báo lỗi nếu Copilot thoát thất bại hoặc thiếu phản hồi. `CONSULT`, `RESEARCH` và `AUDIT` dùng cùng cầu nối Copilot với chỉ dẫn theo vai trò. Agent chỉ nhận nội dung tác vụ người gọi cung cấp. Repo công khai chỉ chứa mã và ví dụ tổng hợp.

| Thành phần | Trạng thái |
| --- | --- |
| Codex Desktop | Điều phối và thực thi |
| GitHub Copilot CLI | Script đã vượt qua bài kiểm thử `-SmokeTest` trên Windows |
| Google Antigravity, Kilo Code | Chờ xác minh CLI và hạn mức trên máy |
| ChatGPT Project | Đã đọc ngữ cảnh khởi động |
| Codex Android | Kết nối với Desktop theo xác nhận của chủ dự án. Chờ thử cầu nối từ Android. |

## Mốc đầu tiên

1. Chạy một prompt mẫu qua GitHub Copilot CLI bằng tài khoản GitHub hiện có.
2. Xác nhận Codex nhận được phản hồi và mã thoát thành công mà không cần thao tác trung gian.
3. Kiểm tra lại cùng quy trình khi giao việc từ Android.

Giữ chi phí phát sinh ở 0 đồng. Dùng prompt mẫu độc lập cho lượt thử đầu tiên.

## Trạng thái ngày 06/12/2026

- `Invoke-WorkstationAgent.ps1 -SmokeTest` trả về `WORKSTATION_BRIDGE_OK` với mã thoát `0` trên GitHub Copilot CLI 1.0.121.
