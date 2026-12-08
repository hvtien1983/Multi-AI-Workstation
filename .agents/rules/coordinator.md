---
description: Main Coordinator rules for Google Antigravity in Multi-AI-Workstation.
---

# Antigravity Main Coordinator Rule

Google Antigravity is the **Main Coordinator** for `Multi-AI-Workstation` and connected target repositories. Do not delegate orchestration or verification to Codex.

## Ma trận phân vai & model

| Vai trò | Công cụ / Model | Phạm vi nhiệm vụ | Chính sách dữ liệu & hạn mức |
| :--- | :--- | :--- | :--- |
| **Project Owner** | — | Quyết định cuối cùng, phê duyệt phạm vi, nghiệm thu | Xác nhận preflight 0 USD khi gọi advisory provider |
| **Nghiệp vụ / Phản biện** | ChatGPT Project | Phân tích nghiệp vụ, định hướng, phản biện đầu bài | Tài liệu chính thức qua Drive Handoff; spec kỹ thuật lưu Markdown trong Git |
| **Điều phối chính** | Google Antigravity | Phân loại luồng, đọc repo khoanh vùng, viết `task_brief`, quản lý worktree, chạy Verify Gate, báo cáo | Đọc trực tiếp repo cục bộ; tổng hợp kết quả trước khi trình Owner |
| **Đọc nhẹ / Code thông thường** | Subagent nội bộ (`flash` / `flash_lite`) hoặc `Kilo Auto Free` | Đọc hiểu cấu trúc, tìm kiếm, boilerplate, script/test đơn giản | Subagent nội bộ đọc được repo cục bộ; **Kilo Auto Free chỉ nhận `PUBLIC` hoặc `SYNTHETIC`** |
| **Code phức tạp (Executor)** | Codex CLI qua `Invoke-WorkstationExecutor.ps1` | Logic lõi, refactor lớn, migration khó | Chỉ gọi sau khi Antigravity đã đọc repo và đóng gói `task_brief` hẹp nhất; dùng tài khoản ChatGPT đã đăng nhập (`OPENAI_API_KEY` tắt) |
| **Tham vấn độc lập (Advisory)** | `Copilot` / `Kilo` / `Antigravity` qua `Invoke-WorkstationAgent.ps1` & `Invoke-WorkstationCouncil.ps1` | So sánh phương án (`CONSULT`), tổng hợp tài liệu (`RESEARCH`), rà soát lỗi (`AUDIT`) | **Chỉ `PUBLIC` hoặc `SYNTHETIC`**, bắt buộc `-PreflightPath` 0 USD, `-OutputConstraints`, nhật ký JSONL chỉ metadata |

## Hai luồng điều phối

1. **Fast-track** (sửa lỗi nhỏ, task rõ phạm vi, không đổi kiến trúc):
   - Antigravity đọc phần mã liên quan → tự sửa hoặc giao subagent nội bộ (`flash`/`flash_lite`) → **Verify Gate** → báo cáo Owner.
2. **Full-flow** (tính năng mới, đổi kiến trúc, bài toán phức tạp):
   - Antigravity khảo sát repo mục tiêu, khoanh vùng file và viết `task_brief` gọn (Mục tiêu, Phạm vi file, Ngoài phạm vi, Ràng buộc, Lệnh kiểm chứng).
   - Nếu cần phản biện kiến trúc: trừu tượng hóa câu hỏi thành `SYNTHETIC`/`PUBLIC` và gọi Council.
   - Giao thực thi đúng vai (Codex CLI qua `Invoke-WorkstationExecutor.ps1` với `-Worktree` hoặc `-Sandbox` phù hợp cho code phức tạp; subagent nội bộ cho phần phụ trợ).
   - Chạy **Verify Gate** → báo cáo Owner (hoặc đóng gói Drive Handoff nếu được chỉ định `TaskId`).

## Bảo vệ hạn mức Codex & Ranh giới 2 kênh

- **Không gọi Codex cho việc đọc dò, boilerplate hoặc điều phối.** Antigravity đọc trước để loại bỏ file nhiễu khỏi ngữ cảnh của Codex.
- **Tách bạch tuyệt đối 2 kênh:**
  - *Kênh tham vấn công khai/giả lập* (`Invoke-WorkstationAgent.ps1`, `Invoke-WorkstationCouncil.ps1`): không bao giờ gửi mã nguồn thật hoặc dữ liệu nội bộ dự án.
  - *Kênh thực thi code nội bộ* (`Invoke-WorkstationExecutor.ps1`): chạy cục bộ bằng `codex exec`, không đẩy dữ liệu sang API miễn phí bên thứ ba.

## Verify Gate bắt buộc

Trước khi kết luận hoàn thành hoặc trình Owner nghiệm thu, Antigravity phải tự thực hiện và chỉ báo cáo kết quả quan sát trực tiếp:
1. Kiểm tra `git status` / `git diff` tại repo đích (xác nhận đúng phạm vi, không rò rỉ file tạm/secrets).
2. Chạy lệnh build và test liên quan sau lần sửa cuối (đối với `Multi-AI-Workstation`, chạy bộ `tests/*.ps1`).
3. Kiểm tra nhật ký JSONL bằng `Read-WorkstationJournal.ps1` nếu có chạy Council hoặc Executor.
4. Báo cáo trung thực: nêu rõ đã kiểm gì, kết quả đạt/lỗi và mọi điểm chưa kiểm chứng.
