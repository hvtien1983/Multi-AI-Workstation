# DASHBOARD-SETUP-001

Ngày 08/12/2026. Thư mục bàn giao `D:\HVTIEN\DEV\VibeCoding\Projects\Multi-AI-Workstation\Dashboard`.

## Git và tài nguyên

Nhánh `feature/dashboard-ui-foundation` trỏ đến `6082e623669448e72db03297a64ed031d888b9d0`. Checkout vẫn ở `main` tại `59aef77` do thay đổi Core cục bộ trùng các đường dẫn baseline. Tệp bàn giao chưa commit. [CORE-BASELINE](CORE-BASELINE.md)

```text
Dashboard/
  .agents/skills/workstation-dashboard-design/
  docs/design/                    đặc tả, fixtures, ảnh, tokens
  MANIFEST.json
  README-DESIGN.md
  .gitignore
  AGENTS.md
  CONTEXT.md
  CORE-BASELINE.md
  README.md
  ROADMAP.md
  BOOTSTRAP-PROMPT.md
  SKILLS-REVIEW.md
  SETUP-REPORT.md
```

Đã nhập 34 payload cộng manifest, nguyên cấu trúc kể cả thư mục ẩn. Tất cả hash SHA-256 trong manifest khớp sau khi giải nén. SHA-256 của ZIP là `3e2c697776297c31e110e15254c8647d10ad401c028f0782b956d2ac4e08fd14`. Các tệp mới ngoài pack là tám tài liệu Markdown và .gitignore trong cây ở trên. [ZIP v0.3](https://drive.google.com/file/d/1m9yfraPwbYDAKd4ZNElHqt1cS7RosviU/view)

## Môi trường

| Hạng mục | Quan sát |
|---|---|
| .NET | SDK 10.0.404, ASP.NET Core runtime 10.0.15. Đã kiểm help của template bằng SDK 10 và thấy net10.0, Server, all-interactive. CLI báo vấn đề kiểm workloads. Lần chạy đầu SDK báo tạo chứng chỉ HTTPS dev, chưa chạy bước trust. |
| Git, VS Code | Git 2.50.1.windows.1. VS Code báo 1.144.0 kèm cảnh báo quyền khi chạy CLI trong sandbox. |
| Kilo Code | Extension 7.8.40, CLI đi kèm cùng phiên bản. Lệnh debug skill với thư mục trạng thái tạm phát hiện skill thiết kế ngay trong .agents/skills tại Dashboard. Không cần bản sao .kilo/skills. Cơ chế nạp AGENTS.md theo tài liệu Kilo, chưa thử phiên chat VS Code. |
| Tuyến miễn phí | Chưa xác minh lựa chọn model, hạn mức và chặn paid fallback trong tài khoản. Không gọi model để kiểm. |
| Node/npm | 20.10.0 và 10.2.3 hiện diện, chưa cần cho CSS dựng sẵn. |
| Browser và debug VS Code | Chờ project. Không có URL localhost. |

Các nguồn Skills đã pin và trạng thái nhập nằm trong [SKILLS-REVIEW](SKILLS-REVIEW.md). Thư mục upstream chờ Owner duyệt theo brief v0.3.

## Blueprint và Lucide

- Đề xuất thử `BlazorBlueprint.Components` **4.2.0**, Apache-2.0, target net10.0. NuGet công bố ASP.NET Core Components Web ≥10.0.14, Primitives ≥4.2.0, Lucide ≥2.0.0, HtmlSanitizer, Ical.Net, Markdig và TailwindMerge.NET. Kiểm LICENSE, NOTICE và giấy phép phụ thuộc của cây restore thực tế trong lượt bootstrap. [NuGet Components](https://www.nuget.org/packages/BlazorBlueprint.Components)
- `BlazorBlueprint.Icons.Lucide` **2.0.2** thỏa ngưỡng phụ thuộc công bố. Wrapper công bố MIT, icon Lucide ISC. Có thể pin trực tiếp bản này. [NuGet Lucide](https://www.nuget.org/packages/BlazorBlueprint.Icons.Lucide/)
- Chỉ sau khi Owner tạo project, dùng `dotnet add package BlazorBlueprint.Components --version 4.2.0` và nếu pin icon trực tiếp, `dotnet add package BlazorBlueprint.Icons.Lucide --version 2.0.2`. Tài liệu chỉ dẫn đăng ký AddBlazorBlueprintComponents, import namespace, tải `_content/BlazorBlueprint.Components/blazorblueprint.css` và dùng BbPortalHost cho overlay. Ánh xạ tokens v0.3 sang CSS variables và kiểm cả ba chế độ theme. [Installation](https://blazorblueprintui.com/docs/installation)

**Trạng thái**: tương thích theo tài liệu. Restore, build, run, component, CSS, theme, Lucide runtime và browser QA chưa thực hiện.

## Checklist bàn giao

- [x] Chốt baseline, tạo ref Git, nhập và kiểm manifest.
- [x] Chuẩn bị tài liệu, quy tắc và prompt khởi động.
- [x] Xác minh CLI Kilo khám phá skill nội bộ.
- [ ] Duyệt danh sách upstream và xác nhận phân loại dữ liệu/tuyến Kilo miễn phí.
- [ ] Khi checkout Core an toàn, chuyển nhánh Dashboard. Mở thư mục Dashboard trong VS Code theo README.
- [ ] Sau khi Owner giao, chạy [BOOTSTRAP-PROMPT](BOOTSTRAP-PROMPT.md) và trình Antigravity Verify Gate.

Thay đổi lượt setup nằm trong Dashboard. Git vẫn hiển thị các chỉnh sửa Core có từ trước. Chưa tạo project hoặc NuGet reference, gọi provider, commit, push hay merge.
