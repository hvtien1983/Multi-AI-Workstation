# Synthetic fixtures

**Ban Thiết kế · v0.3 · 07/12/2026**

demo-workspace.json chứa dữ liệu mẫu để dựng UI, không phải payload Core hoặc schema DB. Quota là số minh họa lịch sử đã gắn synthetic/stale; không cho phép thực thi. Team B task snapshot v1 dùng để thử đổi team sang v2; fixture không chứa đầy đủ assignment lịch sử v1, phải hiện snapshot version và không suy diễn assignment. scenarios.json mô tả ca kiểm thử, chưa phải test executable. Không dùng dữ liệu thật của BusinessHub hay tài khoản cá nhân.

demo-chat.json là ca độc lập minh họa đề xuất brief/draft; không ghép trạng thái run từ demo-workspace.json thành lịch sử Chat thật. CH-FX-01..10 nằm trong scenarios.json; không phải test executable.
