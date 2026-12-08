# Modern AI Workspace — Design system

**Ban Thiết kế · v0.3 · 07/12/2026**

| ID | Quy tắc | Tiêu chí |
|---|---|---|
| DS-01 | Simplicity | Một hành động chính trên mỗi màn hình; chi tiết kỹ thuật mở theo nhu cầu |
| DS-02 | Consistency | Dùng cùng token, thuật ngữ, hành vi và trạng thái |
| DS-03 | Clarity | Luôn biết project, team, task, trạng thái và bước tiếp theo |
| DS-04 | Reusability | Không sao chép component; tách primitive, pattern, domain component |
| DS-05 | Responsiveness | Chat và hành động quan trọng dùng được trên điện thoại |
| DS-06 | Transparency | Không suy diễn quota, tiến độ hoặc thành công; hiển thị nguồn và độ mới |
| DS-07 | Efficiency | Ưu tiên thao tác ngắn, tải có kiểm soát, một thư viện UI thống nhất |
| DS-08 | Human Control | Phê duyệt chi phí, quyền ghi, thao tác phá hủy và nghiệm thu thuộc Owner |

| ID | Quy tắc bổ sung |
|---|---|
| DS-09 | Không phát sinh chi phí bản quyền UI. |
| DS-10 | Ưu tiên MIT, Apache-2.0, BSD, ISC, OFL theo loại tài nguyên. |
| DS-11 | Không phụ thuộc tính năng trả phí. |
| DS-12 | Cho phép tự host trên VPS cá nhân. |
| DS-13 | Ưu tiên mã nguồn chỉnh sửa và bảo trì độc lập. |
| DS-14 | Không dùng tài nguyên chưa xác minh quyền. |
| DS-15 | Kiểm tra dependency và thông báo bản quyền. |

## Visual foundations — Dark Professional Control Center
Modern AI Workspace là định hướng sản phẩm; Dark Professional Control Center là ngôn ngữ thị giác. Nền dark navy/slate, phẳng, panel sáng hơn một cấp, viền mảnh, thông tin có nhóm, mật độ vừa. Blue dùng cho focus, active, link, CTA; không dùng để giả healthy. Không glass/neon/gradient diện rộng/shadow mạnh; logo chưa duyệt. Dark mặc định lần đầu; Light/System và override vẫn có. Light giữ palette v0.2, chưa nghiệm thu. Nguồn chuẩn token máy đọc: `design-tokens.json`. CSS gốc chỉ là nguồn tham khảo; không nhập nguyên HTML/JS hoặc dữ liệu cũ.

| Token | Dark | Vai trò |
|---|---|---|
| surface.canvas | #0D111B | Nền |
| surface.sidebar | #101623 | Sidebar/top navigation |
| surface.panel | #151C2A | Card |
| border.subtle | #293348 | Viền/divider |
| text.primary | #E9EEF8 | Nội dung |
| text.secondary | #94A3B8 | Metadata |
| action.accent | #6EA8FE | Focus/link |
| action.primary.fill | #3268DB | CTA chữ trắng |
| action.secondary.fill | #1E293B | Secondary action |
| status.success.text | #51D7A0 | Bằng chứng thành công |
| status.warning.text | #F2C66C | Cảnh báo/chưa kiểm chứng |
| status.danger.text | #FB8B91 | Lỗi/blocked có lý do |
| nav.inactive.text | #A9B7CB | Menu thường |
| nav.active.fill/border/text | #23324D / #30456B / #C2D9FF | Menu chọn |
| surface.input | #0F1521 | Form/composer |
| surface.code / text.code | #0C121D / #C7D6ED | Code/log |
| surface.workflow / border.workflow | #1B293F / #354969 | Workflow node |
| surface.avatar | #27344D | AI icon tile |
| progress.track | #252F43 | Progress track |
| notice.fill/border/text | #221E1B / #6C5733 / #EFDCAC | Notice warning, viền trái amber |

Typography: Segoe UI, system-ui, sans-serif; body 14px line-height 1.6; H1 30px/1.2 (mobile 25px), H2 17px, H3 15px; KPI 29px (mobile 23px), metadata 12px, table body 13px/header 11px, eyebrow 11px uppercase weight 700, badge 11px; code/log ui-monospace 12px. Tăng size/target khi kiểm thử chứng minh cần, không giữ pixel nếu gây khó đọc. Không bundle font. Lucide line 16/20/24 px, có accessible name hoặc aria-hidden đúng ngữ nghĩa.

## Layout và spacing
- Desktop >1000px: shell grid 234px + minmax(0,1fr); sidebar sticky, height viewport, padding 22px 14px; main max-width 1500px, padding 28px 34px 40px; header gap 16px, margin-bottom 22px. KPI 4 cột, split 1.15fr/1fr, provider 3 cột, mode tiles 5 cột.
- Tablet 651–1000px: sidebar giữ 234px, main padding 22px; KPI 2, split/provider 1, mode 3. Mobile ≤650px: top bar brand + nav cuộn ngang có dấu hiệu còn mục, main padding 16px; header stack, KPI 2, provider/split 1, mode 2. Nếu 320px bị tràn, cho phép giảm cột có giải thích; không để cả trang cuộn ngang. Drawer mobile là hướng nghiên cứu nếu nav cuộn không đạt.
- Card padding 18px (mobile 13), radius 12px, border 1px, không shadow. Control radius 8px; grid gap 14px, section gap 20px, row padding 10px, action gap 8px, notice padding 12px 15px radius 8px và border-left 3px amber. Dùng tokens; ngoại lệ có lý do. Main chat tối ưu chiều cao; xem CHAT-SPEC.md, không ép max-width/bố cục Overview vào thread.
- PageHeader: eyebrow WORKSTATION / CONTROL CENTER, title, mô tả, source/freshness và CTA ưu tiên. Chỉ 8 khu vực theo PAGE-SPEC.md. Không sao chép 7 menu hoặc workflow Codex cố định từ HTML cũ. ProjectSwitcher và team scope luôn rõ ở Chat/tác vụ.

## Component & UX
- Foundation controls dùng Blazor Blueprint sau kiểm chứng; Tailwind 4 khi cần; không tự cài thêm framework, không React/Next. Component có state, output intent, permission, capability, a11y, fixture. Tái sử dụng AlertBanner/NoticeBanner cùng một họ, AgentCard/ProviderCard cùng primitive card, tránh wrapper trùng.
- Một CTA chính mỗi ngữ cảnh; secondary/quiet/destructive rõ. Loading, empty, error, stale, disconnected, disabled và blocked có text lý do. Toast không là nơi duy nhất báo lỗi; focus outline 2px accent, offset 2px. Form có label, lỗi cạnh trường; dialog trap/return focus; bảng có headers và cuộn trong wrapper. Status luôn có chữ, không chỉ màu. Không suy diễn quota, progress, PASS, realtime.
- Mục tiêu WCAG 2.2 AA: text thường ≥4.5:1, lớn ≥3:1; biên control cần thiết ≥3:1; focus không bị che; vùng chạm tối thiểu 24x24 CSS px hoặc ngoại lệ hợp lệ, mục tiêu thao tác chính mobile ≥44px. Keyboard, zoom 200%, screen reader, reduced motion; kiểm thực tế, không tuyên bố đạt AA từ token. Nếu màu/border gốc không đạt, ghi ngoại lệ và xin duyệt điều chỉnh.
- Chat là trung tâm tương tác; Overview là nơi quan sát. Xem CHAT-SPEC.md và DESIGN-QA.md. Không biến mọi message thành Task; không hiển thị toàn log mặc định. Nguồn data/demo phân biệt rõ. Trong prototype được giao, chỉ dùng synthetic/mock; khi live dùng evidence thật hoặc Unknown/Not tested.
- Quy chuẩn nguồn lực miễn phí và giấy phép theo DESIGN-RESOURCES.md/THIRD-PARTY-NOTICES.md. Không phát sinh phí, không bỏ policy, không tự đổi stack.

## Thứ tự áp dụng
Owner/AGENTS và policy Core hiện hành > DECISIONS.md > DESIGN.md + design-tokens.json > PAGE-SPEC/CHAT-SPEC/COMPONENT-SPEC > ảnh tham chiếu. UI-CORE-MAPPING.md quyết định ranh giới nối, không bị ghi đè bởi mockup. Báo mọi mâu thuẫn; không lấy tài liệu lịch sử làm yêu cầu mới.
