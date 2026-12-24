# Design QA & acceptance

**Ban Thiết kế · v0.3 · 07/12/2026**

| ID | Tình huống | Kết quả UI kỳ vọng |
|---|---|---|
| FX-01 | Project A/B, Team Bánh bèo/Thần sấm, dùng chung AccountRef | Hai project độc lập, quota chỉ tính một lần |
| FX-02 | Thay Team B khi task đang chạy | Task giữ version snapshot ban đầu |
| FX-03 | Quota có nhiều cửa sổ; một stale; một unknown | Hiển thị riêng unit/reset/source; không báo 0 hoặc ALLOW giả |
| FX-04 | ASK/SKIP; Kilo nhận classification không phù hợp | Không chạy; lý do rõ; không có bypass |
| FX-05 | Council một agent timeout, agent khác có kết quả | Giữ kết quả riêng; không báo toàn task PASS |
| FX-06 | Journal có truncated tail hoặc thiếu kết thúc | Cảnh báo thiếu bằng chứng |
| FX-07 | Execution exit 0 nhưng validation fail | Không hiển thị approved; có bước review |
| FX-08 | Worker mất kết nối, người dùng bấm hủy | Chờ/xác minh trạng thái; không báo đã hủy khi chưa có xác nhận |
| FX-09 | Double submit hoặc reconnect | Không tạo run trùng; cần xác minh idempotency contract ở bước tích hợp |
| FX-10 | Preview không hỗ trợ hoặc hết phiên | Disabled/ẩn và lý do; không public URL mặc định |

Fixture là synthetic, không dùng BusinessHub hoặc mã nguồn riêng. Có thể dùng dữ liệu quota lịch sử đã che danh tính nhưng luôn gắn nhãn thời điểm, không mô phỏng thành dữ liệu realtime.

## Checklist thực thi khi có môi trường
- [ ] Kiểm ở 320/390/768/1280/1440 CSS px và zoom 200%, Light/Dark/System; kiểm bàn phím, reduced motion, focus, screen reader labels, contrast. Kiểm tự động hỗ trợ, không thay audit thủ công.
- [ ] Không lỗi console, không overflow trang, không mất draft khi chuyển context; focus restore sau dialog; loading/empty/error/stale/unsupported/partial rõ ràng.
- [ ] FX-01–10 chạy fixture trước; UI không tạo tiến trình ở chế độ thiết kế; Verify Gate chỉ hiển thị bằng chứng.
- [ ] Khi Owner cho triển khai, dùng Playwright/.NET hoặc webapp-testing đã duyệt để chụp screenshot, kiểm thao tác và console; báo PASS/FAIL/NOT TESTED theo từng case. Screenshot mockup không phải bằng chứng.
- [ ] License/notice theo phiên bản và dependency; không paid fallback. Chỉ một component library.

## Gate bàn giao


1. Owner duyệt visual direction, app shell và scope P0.
2. Các trang P0 có wireframe desktop/mobile và states quan trọng; component registry không trùng lặp.
3. Có contract mapping A/F/G cập nhật theo bản bàn giao Codex, fixture và capability flags; ghi rõ gap không triển khai.
4. Thiết kế không có thao tác phá hủy/chi phí thiếu xác nhận; dữ liệu nhạy cảm không phơi ra.
5. Tiêu chí a11y và responsive có thể kiểm thử; giai đoạn implementation mới chạy kiểm tra thực tế.
6. Chỉ nối một luồng nhỏ đầu cuối trước khi mở rộng: chọn project → brief → preflight → run có quyền → structured result/journal → verify → Owner acceptance. Không bỏ gate khi quota thấp.


Trạng thái hiện tại: mới tạo tài liệu/fixture và ảnh minh họa; runtime, accessibility, package compatibility, benchmark và acceptance đều NOT TESTED.

## UI-01..UI-12 (theo mẫu mới, điều chỉnh theo IA và từng trang)
| ID | Tiêu chí |
|---|---|
| UI-01 | Palette/typography/token đúng; ngoại lệ ghi lý do |
| UI-02 | Desktop 1440×1050: sidebar 234, main padding 34 ngang, header/CTA đúng trang |
| UI-03 | Overview KPI 4/2, split 1.15:1/1, provider 3/1 tại breakpoint; không ép vào Chat |
| UI-04 | Mobile 390×844: brand/nav cuộn, header stack, KPI 2 nếu phù hợp, không tràn; Chat composer dùng được |
| UI-05 | Tablet 768, viewport 320 và zoom 200%; bảng cuộn trong vùng riêng |
| UI-06 | Card radius 12/border 1, control radius 8, spacing nhất quán |
| UI-07 | Active/hover/focus/disabled và semantic text phân biệt; đo contrast/target thực tế |
| UI-08 | Empty/loading/error/stale/unsupported có nghĩa; synthetic có nhãn, không fake success |
| UI-09 | Navigation/CTA/form/filter/Chat không regression trong phạm vi hiện có |
| UI-10 | Không đưa số liệu/menu/roles/logic lịch sử vào nghiệp vụ mới |
| UI-11 | Screenshot desktop/mobile thực tế sau triển khai, tablet và dark/light nếu có; so mẫu, nêu khác biệt |
| UI-12 | Báo diff/test/evidence/blocker/gaps; NOT TESTED khi chưa chạy |

## Chat fixture cases (CH-FX)
| ID | Ca | Kỳ vọng |
|---|---|---|
| CH-FX-01 | Hỏi đáp bình thường | Không tự tạo Run/Task |
| CH-FX-02 | Switch Project A/B với draft | Draft và thread cách ly; scope rõ; không gửi ngầm |
| CH-FX-03 | Đổi coordinator/team | Historic sender, snapshot task không đổi |
| CH-FX-04 | ASK/SKIP, evidence expired | Không chạy; lý do; yêu cầu lại approval đúng scope |
| CH-FX-05 | Offline/reconnect/double submit | Giữ draft; không retry hoặc tạo run trùng |
| CH-FX-06 | Đang đọc nội dung cũ, event mới | Không ép scroll; jump action |
| CH-FX-07 | Execution Completed, validation FAIL | Không Approved; request changes |
| CH-FX-08 | Cancel unsupported/pending | Không báo Cancelled khi chưa xác nhận |
| CH-FX-09 | Mobile keyboard/long code/IME | Composer không che, wrap/scroll trong container, không submit lúc IME |
| CH-FX-10 | Evidence thiếu, demo/live, unauthorized | Không fake PASS; nguồn rõ; không lộ dữ liệu |

Tất cả UI, FX, CH-FX hiện NOT TESTED; ZIP/file checks không thay runtime tests. UI-01..12 là QA IDs, không phải component registry CMP-*.
