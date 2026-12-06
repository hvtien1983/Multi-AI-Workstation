# Multi-AI Workstation

Codex Desktop điều phối và thực thi trên Windows. ChatGPT Project giữ yêu cầu và quyết định thiết kế. Android là điểm giao việc và theo dõi từ xa.

## Chạy các agent

Cần PowerShell 7, GitHub Copilot CLI và một tài khoản có quyền dùng Copilot. Trên Windows, có thể cài CLI qua `winget install GitHub.Copilot`. Giữ ngân sách sử dụng thêm ở 0 USD. Nếu CLI nằm ngoài thư mục cài mặc định của WinGet, truyền đường dẫn tệp thực thi bằng `-CopilotPath`.

```powershell
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -SmokeTest
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Mode CONSULT -DataClassification PUBLIC -Task 'Compare JSON and Markdown for a shared task log.'
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Provider Kilo -SmokeTest
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Provider Kilo -Mode AUDIT -DataClassification SYNTHETIC -Task 'Review this sample API naming convention: use nouns for endpoints.'
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Provider Antigravity -SmokeTest
```

Kilo cần Node.js và `npm install -g @kilocode/cli`. Script chọn `kilo/kilo-auto/free` cho cả phản hồi chính và tác vụ nền. Chỉ gửi dữ liệu công khai hoặc dữ liệu mẫu qua Kilo Auto Free do nhà cung cấp mô hình có thể giữ prompt. [Chính sách sử dụng Kilo Auto Free](https://kilo.ai/docs/getting-started/using-kilo-for-free)

Antigravity cần CLI `agy` và tài khoản Google có quyền sử dụng Gemini. Script chọn `gemini-4-hydrogen-low`, chạy ở chế độ lập kế hoạch trong thư mục tạm. Workstation đặt giới hạn mặc định 45 giây. Kiểm tra hạn mức bằng `agy usage`. [Tài liệu Antigravity CLI](https://antigravity.google/docs/cli/headless/)

Lệnh trả lời qua stdout và báo lỗi nếu CLI thoát thất bại hoặc thiếu phản hồi. `CONSULT`, `RESEARCH` và `AUDIT` dùng chỉ dẫn theo vai trò. Muốn lấy nhiều ý kiến, gọi cùng một tác vụ mẫu với từng nhà cung cấp và để Codex đối chiếu kết quả. Repo công khai chỉ chứa mã và ví dụ tổng hợp.

## Timeout và hủy tác vụ trên Windows

| Phạm vi | Mặc định | Tham số |
| --- | --- | --- |
| Copilot và Kilo | 60 giây mỗi agent | Bridge: `-TimeoutSeconds`. Council: `-ProviderTimeoutSeconds`. |
| Antigravity | 45 giây mỗi agent | Giữ cửa sổ 45 giây của MVP với giới hạn do Workstation kiểm soát. |
| Toàn Council | 150 giây | Council: `-TimeoutSeconds`. Agent đang chạy dùng thời hạn gần nhất. |

Thay đổi giới hạn và đặt tệp tín hiệu hủy dành riêng cho lượt chạy khi cần. Giữ đường dẫn này chưa tồn tại lúc bắt đầu.

```powershell
./Invoke-WorkstationCouncil.ps1 -Providers Antigravity,Kilo -TimeoutSeconds 120 `
  -ProviderTimeoutSeconds @{ Antigravity = 45; Kilo = 60 } `
  -CancellationFile "$env:TEMP/workstation-example.cancel" -DataClassification SYNTHETIC -Task 'Review a synthetic logging example.'
```

Để hủy có kiểm soát, tạo tệp tín hiệu từ phiên PowerShell khác trên cùng PC.

```powershell
New-Item -ItemType File -Path "$env:TEMP/workstation-example.cancel"
```

Council giữ các phản hồi đã hoàn tất. Agent hết giờ riêng có thể được theo sau bởi agent khác nếu Council còn thời gian. Khi hết giờ của Council hoặc có tín hiệu hủy, các agent còn lại được ghi `Started: false` và không chạy. `ExecutionStatus` phân biệt `PASS`, `FAIL`, `TIMEOUT` và `CANCELLED`. `TimeoutScope` phân biệt `PROVIDER` với `COUNCIL`. `Status` và mã thoát `0/1` giữ hợp đồng cũ. Không tự gọi lại agent.

Mỗi lượt dùng Windows Job Object riêng để dọn tiến trình của agent. Giới hạn thời gian dừng việc thực thi. Thu hồi tiến trình và đọc phần đầu ra còn lại có thể thêm một khoảng dọn dẹp ngắn. Hủy qua tệp tín hiệu cho phép Council ghi sự kiện kết thúc. Tắt cưỡng bức tiến trình điều phối có thể để lại nhật ký thiếu `task_completed`. Nút Cancel của Codex Android cần nghiệm thu riêng.

Chạy bộ thử không gọi provider bằng `pwsh -NoProfile -File ./tests/Test-TimeoutCancellation.ps1`.

## Chính sách dữ liệu

Khai báo `-DataClassification PUBLIC` hoặc `SYNTHETIC` trước khi gửi tác vụ ra ngoài. Bridge và Council mặc định là `UNKNOWN` và chặn các mức `INTERNAL`, `CONFIDENTIAL`, `SECRET`, `UNKNOWN` hoặc giá trị không hợp lệ. Smoke test chỉ gửi chuỗi mẫu cố định. Dấu hiệu thông tin xác thực hoặc tham chiếu tệp cục bộ có thể chặn cả đề bài đã được khai báo cho phép. Không gửi tệp đính kèm và không chuyển sang provider khác khi bị chặn.

Với nhật ký mới, chỉ metadata được lưu. Prompt, phản hồi và lỗi thô không được ghi vào JSONL. Phản hồi được phép vẫn trả trong kết quả Council. Nhật ký cũ vẫn đọc được và có thể chứa nội dung. Thư mục tạm và quyền CLI giảm ngữ cảnh mặc định, chưa được kiểm chứng là ranh giới cấm provider đọc toàn bộ tệp hoặc kết nối đã cấu hình. Chỉ chạy với dữ liệu đã kiểm tra và provider đã được cấp phép.

## Toàn vẹn nhật ký Council

Truyền `-MaxResponseWords 200` khi tác vụ cần giới hạn phản hồi. Council đếm mỗi nhóm ký tự ngăn bằng khoảng trắng có chứa ít nhất một chữ hoặc số Unicode là một từ. Ký hiệu đứng riêng không tính. Cụm tiếng Nhật hoặc tiếng Trung không có khoảng trắng tính là một nhóm, theo quy tắc này. Phản hồi được giữ nguyên, kể cả khi vượt giới hạn. Council không gọi lại agent để rút gọn.

- `Status` là trạng thái thực thi như trước. Mã thoát `0` hoặc `1` vẫn phản ánh việc thực thi.
- `ValidationStatus` cho biết kiểm tra giới hạn từ đạt, không đạt hoặc chưa thực hiện. `AcceptanceStatus` kết hợp trạng thái thực thi và kiểm tra đầu ra. Khi không đặt giới hạn, kết quả thực thi thành công có nghiệm thu `NOT TESTED`.
- Dùng `./Read-WorkstationJournal.ps1 -Path <tệp-jsonl>` để đọc nhật ký UTF-8. Nếu bản ghi cuối bị ghi dở và thiếu ký tự kết dòng, trình đọc báo `HasTruncatedTail`, trả lại các bản ghi hợp lệ trước đó và giữ nguyên tệp. Lỗi ở một dòng đã kết thúc gây lỗi đọc. Trường `IsComplete` cho biết có sự kiện kết thúc hợp lệ hay không.

## Kiểm thử từ Android

Từ Codex trên Android, giao một tác vụ có mã thử riêng cho phiên đang kết nối với PC. Dùng FAST để xác minh chặng gửi, chạy và nhận kết quả. Với COUNCIL, kiểm tra hạn mức trước khi chọn tối thiểu hai nhà cung cấp đủ điều kiện. Yêu cầu trả mã thử, TaskId, trạng thái từng agent, số từ và kết quả đọc lại JSONL trong cùng phiên Android. Dùng `AcceptanceStatus` bên cạnh mã thoát để đánh giá đầu ra.

Lệnh dưới đây là smoke test cả ba nhà cung cấp trên Windows. Chỉ chạy khi đã xác minh hạn mức và chi phí của cả ba. Bỏ `-IncludeAntigravity` nếu phạm vi smoke test đã xác minh chỉ gồm Copilot và Kilo.

```powershell
pwsh -NoProfile -File ./Test-Workstation.ps1 -IncludeAntigravity
```

## Chạy Council và lưu kết quả

Từ PowerShell 7, gửi cùng một tác vụ mẫu cho các agent đã chọn:

```powershell
./Invoke-WorkstationCouncil.ps1 -Mode AUDIT -Providers Copilot,Kilo,Antigravity -DataClassification SYNTHETIC -Task 'Review this example: use one JSON Lines log per task.'
```

Council chạy các agent độc lập với cùng nội dung. Codex đọc `Results` để đối chiếu nhận xét và tổng hợp cho người giao việc. Mặc định dùng Copilot và Kilo. Chỉ gửi tác vụ công khai hoặc tác vụ mẫu nếu danh sách có Kilo.

Mỗi lượt tạo một tệp `.workstation/tasks/<TaskId>.jsonl` lưu cục bộ và được Git bỏ qua. Nhật ký mới ghi chế độ, thời điểm UTC, quyết định chính sách, trạng thái và số từ của từng agent nếu có. Tiến trình Council ghi riêng mỗi tệp nên các lượt chạy đồng thời không cùng ghi một tệp. Khi một agent lỗi hoặc hết thời hạn riêng, Council giữ kết quả đã thu được và tiếp tục nếu cả lượt còn thời gian và chưa bị hủy. Council trả mã thoát `1` khi thực thi không thành công. Nếu tiến trình bị ngắt, tệp giữ các sự kiện đã ghi và có thể thiếu sự kiện `task_completed`.

| Thành phần | Trạng thái |
| --- | --- |
| Codex Desktop | Điều phối và thực thi |
| GitHub Copilot CLI | Script đã vượt qua bài kiểm thử `-SmokeTest` trên Windows |
| Kilo CLI | Auto Free đã trả về `KILO_BRIDGE_OK` với chi phí báo cáo bằng 0 |
| Google Antigravity | Gemini 4 Hydrogen (Low) đã trả về `ANTIGRAVITY_BRIDGE_OK` |
| ChatGPT Project | Đã đọc ngữ cảnh khởi động |
| Codex Android | FAST đạt phía PC. AND-01C và SKILL-02 đạt với Gemini và Kilo. Copilot trong Android Council chưa được thử vì chưa xác minh được hạn mức. |

## Trạng thái baseline

FIX-001 đã qua hồi quy cục bộ. Lượt Council Android sau sửa có hai phản hồi giữ nguyên Unicode khi đọc lại JSONL và đều trong giới hạn 200 từ. [SUMMARY.md](SUMMARY.md) ghi kết quả từng lượt và những phần còn chờ. Kết quả này chỉ áp dụng phạm vi đã thử, còn toàn bộ MVP chưa được nghiệm thu.

Chạy lại hồi quy cục bộ bằng `pwsh -NoProfile -File ./tests/Test-LoggingIntegrity.ps1`. Bộ thử dùng chương trình giả lập và không gọi nhà cung cấp.

## Quyền truy cập và thời hạn lưu nhật ký

Trên PC vận hành, Windows giới hạn hai cây `.workstation/tasks` và `.workstation/reports` cho tài khoản vận hành (Modify), SYSTEM và Administrators (FullControl). Hai thư mục gốc ngừng nhận quyền từ thư mục cha. Tệp và thư mục con kế thừa từ gốc tương ứng.

Chạy `pwsh -NoProfile -File ./Get-WorkstationJournalRetention.ps1` để liệt kê nhật ký metadata đủ điều kiện từ 30 ngày kể từ `task_completed`. Lệnh chạy dry-run. Nhật ký lịch sử có nội dung, bản ghi chưa hoàn tất và báo cáo nghiệm thu nằm ngoài chính sách này.
