# Chỉ dẫn nhập vào AGENTS.md hiện có

**Ban Thiết kế · v0.3 · 07/12/2026**

Không thay thế AGENTS.md gốc. Khi Owner giao nhập gói, so diff và đề xuất thêm đoạn dưới vào AGENTS.md gốc; giữ quy tắc Core, quyền, data policy và ngân sách.

```markdown
## Dashboard UI / Design
Khi tác vụ liên quan Dashboard, đọc `docs/design/READ-FIRST.md`, nạp `.agents/skills/workstation-dashboard-design/SKILL.md`, và tuân thủ `docs/design/DECISIONS.md` + `docs/design/DESIGN.md`. Chọn reference theo nhiệm vụ; xác minh version component, license và UI–Core contract. Không thay đổi framework hoặc design system tùy ý. DESIGN ONLY đến khi Owner giao implementation; không bỏ qua preflight, data policy hoặc Verify Gate. Không tuyên bố chức năng live dựa trên fixture/mockup. Báo bằng chứng và gaps.
```

Nếu agent không tự nhận `.agents/skills`, chỉ định đường dẫn bằng prompt. Chỉ tạo bản đồng bộ riêng khi xác minh yêu cầu phiên bản của agent; tránh hai nguồn nội dung khác nhau.

## Phạm vi Dashboard/
Nếu giải nén tại Dashboard/, thêm chỉ dẫn vào Dashboard/AGENTS.md theo quyền Owner, không thay AGENTS.md gốc. Tất cả path docs/ và .agents/ ở trên tính từ Dashboard/. Nếu Agent mở cả repo, chỉ rõ Dashboard/docs/design/READ-FIRST.md và Dashboard/.agents/skills/workstation-dashboard-design/SKILL.md. Khi làm Chat đọc CHAT-SPEC.md; UI-01..12 là checklist QA. Không gửi private Core context cho Kilo Free.
