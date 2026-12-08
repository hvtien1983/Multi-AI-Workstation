# Rà soát Agent Skills

Nguồn upstream được tải vào staging tạm tại SHA cố định. Bảng trình Owner duyệt theo [SKILL-IMPORT-BRIEF](docs/design/SKILL-IMPORT-BRIEF.md). Chỉ skill nội bộ từ pack hiện nằm trong .agents/skills.

| Tài nguyên | Nguồn | Kết quả và đề xuất |
|---|---|---|
| Workstation Dashboard Design | [Manifest v0.3](MANIFEST.json) | Đã nhập nguyên bản, kiểm hash và xác nhận Kilo CLI tìm thấy. |
| Anthropic Frontend Design | [anthropics/skills](https://github.com/anthropics/skills/tree/c82f95bc9d46711013adb11f692bcd915f559ce0) | Apache-2.0 theo LICENSE.txt. Đề xuất nhập skills/frontend-design gồm SKILL.md và LICENSE.txt. Giữ thiết kế v0.3 và stack Blazor. |
| Anthropic Web App Testing | [anthropics/skills](https://github.com/anthropics/skills/tree/c82f95bc9d46711013adb11f692bcd915f559ce0) | Apache-2.0. Dùng skills/webapp-testing làm nguồn tham chiếu cho QA local. Có ba ví dụ Python và helper with_server.py dùng subprocess với shell=True. Chưa chạy các script. |
| .NET Blazor | [dotnet/skills](https://github.com/dotnet/skills/tree/53058bcec4b70a74b516ab7193d1d8b51b59bc9a) | MIT. Đề xuất nhập plan-ui-change, author-component (gồm ba references), coordinate-components dưới plugins/dotnet-blazor/skills và giữ LICENSE cấp repo. |
| ASP.NET Core | [openai/skills](https://github.com/openai/skills/tree/49f948faa9258a0c61caceaf225e179651397431) | Apache-2.0 theo LICENSE.txt. Đề xuất nhập skills/.curated/aspnet-core (17 tệp) khi cần kiến trúc hoặc pipeline. |
| Vercel Web Design Guidelines | [vercel-labs/agent-skills](https://github.com/vercel-labs/agent-skills/tree/5a37a6329fbad3666c3207392a6a7c0110e92efb) · [vercel-labs/web-interface-guidelines](https://github.com/vercel-labs/web-interface-guidelines/tree/434b7f91364665f2f733b310ec54809bf8f37937) | Repo skill công bố MIT trong README, chưa thấy LICENSE riêng. Repo guideline có MIT LICENSE. Rule đi kèm skill khớp hash với guideline đã pin. Đề xuất dùng guideline kèm LICENSE cho QA và bỏ qua mục chỉ áp dụng React/Next. |
| Blueprint LLM docs | [Index v4](https://blazorblueprintui.com/llms.txt) | Tra trực tiếp phần setup, patterns, services hoặc icons. Hoãn snapshot vì chưa xác minh quyền sao chép nội dung website. |

SHA-256 cho danh sách tệp, mỗi dòng gồm đường dẫn tương đối, một dấu cách và hash tệp, nối bằng LF theo thứ tự đường dẫn:

| Folder | SHA-256 |
|---|---|
| frontend-design | 8c83e5a17e7f6e3fb5d5c9646e7714173b3abf1a0bcfd89d845fae6b04598e0f |
| webapp-testing | 46f07711d2e96b50a7f4ef46b02e6ba2713164aaedbbb95a5a1508d4f3da4058 |
| plan-ui-change | b92f8938f387657bb969aa7a7c9591c16bc32e387c86768dec6b239cf6e02f4c |
| author-component | 806f12e4fd1b7ab0bcce546e295f5f36959c8d007dc4864cabde6d9696791e60 |
| coordinate-components | 547c8161e86105b5e838828658d3a94a04cf848d2cde5cf9fb57b97515570768 |
| aspnet-core | c8507bb83abf19b5d4c7443ac96e31ffef05546d9669125f66a465a92664cd03 |
| web-design-guidelines | 7acae6dc2852ef937d4ba1211ddaf82d66c9cb227e95cf57589cdaf9febea9d4 |

Sau duyệt, chỉ thêm thư mục được chọn và license/notice tương ứng. Dùng CLI kèm extension chạy `kilo debug skill` tại Dashboard để kiểm nhận diện. Khi hoàn nguyên, bỏ đúng folder upstream đã nhập.
