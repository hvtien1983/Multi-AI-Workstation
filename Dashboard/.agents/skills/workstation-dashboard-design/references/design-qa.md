# Design QA checklist
- Scope rõ (project/team/task/workspace); thao tác destructive/chi phí có xác nhận và quyền phù hợp; không suy diễn thành công.
- Mục tiêu WCAG 2.2 AA: keyboard, label, semantic HTML, focus hiển thị/không che, focus trap/return ở modal, text 4.5:1 thường/3:1 lớn, control boundaries cần thiết 3:1, target ≥24 CSS px hoặc ngoại lệ hợp lệ; ưu tiên 44px mobile. Không dùng màu đơn độc. Reduced motion.
- Kiểm light/dark, 320/390/768/1280/1440 CSS px và zoom 200%; text Việt, log dài, bảng, chat, error/empty/stale/blocked, mất kết nối. Kiểm không có dữ liệu riêng tư trong fixture.
- Thử 2 project dùng chung account; đổi team không đổi task snapshot; quota unknown/stale; preflight ASK/SKIP; journal truncated; validation fail; hủy không hỗ trợ; preview chưa khả dụng.
- Kiểm giấy phép ở phiên bản chính xác, dependency, notices; kiểm component API thật. Sau khi được phép triển khai, build/test và kiểm browser. Ghi PASS/FAIL/NOT TESTED riêng; chưa chạy thì không tuyên bố đạt AA.
- Nguồn chuẩn: https://www.w3.org/TR/WCAG22/ ; https://www.w3.org/WAI/ARIA/apg/ ; https://github.com/vercel-labs/web-interface-guidelines (lọc phần dành riêng React/Next.js).

- v0.3: apply UI-01..12 and CH-FX-01..10 in DESIGN-QA.md; test 1440×1050 and 390×844 plus 768/320 and keyboard/IME. Distinguish mock UI vs actual screenshot. All checks NOT TESTED until executed.
