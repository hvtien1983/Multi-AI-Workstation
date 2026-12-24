# Multi-AI Workstation Dashboard

Prototype Blazor chạy cục bộ. Trang Overview đọc trạng thái tác vụ thật từ nhật ký `.workstation/tasks` của repo, chỉ đọc và chỉ hiển thị metadata. Các phần còn lại vẫn là dữ liệu mẫu. Cần .NET SDK 10 trở lên. Từ thư mục gốc của repo:

```powershell
dotnet run --project Dashboard --launch-profile http
```

Mở `http://localhost:5078`. Nếu Workstation nằm ở thư mục khác, đặt cấu hình `Workstation:Root` trỏ tới thư mục đó.

Mở thư mục này bằng **File → Open Folder** trong VS Code hoặc chạy `code .\Dashboard` từ repo cha. Dùng [AGENTS.md](AGENTS.md) để vào ngữ cảnh, [README-DESIGN.md](README-DESIGN.md) để vào bộ thiết kế, [SETUP-REPORT.md](SETUP-REPORT.md) để xem kết quả chuẩn bị.

Kilo Code hỗ trợ khám phá `.agents/skills/` theo cơ chế tương thích. Giữ một bản nguồn trong thư mục đó. Mở phiên mới hoặc dùng `/reload` sau khi Skills thay đổi. [Tài liệu Skills của Kilo](https://github.com/Kilo-Org/kilocode/blob/main/packages/kilo-docs/pages/customize/skills.md)

Trước phiên có model, xác nhận dữ liệu được phép gửi và tuyến miễn phí có chặn paid fallback. Chỉ khi Owner giao triển khai mới dùng [BOOTSTRAP-PROMPT.md](BOOTSTRAP-PROMPT.md). Môi trường này hiện bàn giao ở mức tài liệu và tài nguyên thiết kế.
