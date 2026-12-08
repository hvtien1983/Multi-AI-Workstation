# Blazor components — implementation guidance (not implementation authorization)
- Kiểm target net10.0, package versions, render mode và conventions hiện hành. Không đổi framework theo ví dụ upstream.
- Blazor Blueprint là ứng viên ưu tiên; chỉ dùng sau kiểm chứng kỹ thuật/phê duyệt. Không thêm NeoUI hoặc MudBlazor song song. Dùng tài liệu API tương ứng package version, tránh tự tạo tên component/parameter.
- Tách page, reusable UI, domain components. Dữ liệu/commands qua contract/service được phê duyệt; không gọi PowerShell trực tiếp từ browser, không giữ secret client-side.
- Ưu tiên typed parameters, EventCallback, validation, state ownership rõ ràng; cân nhắc lifecycle, cancellation, disposal, prerender và reconnect. Chọn render mode phù hợp sau review kiến trúc; không tự chốt render mode.
- Tailwind 4 chỉ bổ sung khi thiếu styling; kiểm prefix, CSS isolation, theme tokens và build CSS trước khi thêm pipeline. Lucide là icon system chính.
- Component spec phải có inputs, outputs, state, scope, error, accessibility, mobile layout, source/contract mapping, fixture và tiêu chí kiểm chứng. Tạo mock bằng dữ liệu synthetic, không trình bày mock như tích hợp thật.
