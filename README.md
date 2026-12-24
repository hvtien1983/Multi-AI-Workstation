# Multi-AI Workstation

**Claude Code** là **Điều phối viên chính (Main Coordinator)** trên Windows: chỉ huy, lập kế hoạch và sửa code chính. **Codex CLI** review chéo và nhận việc khó qua kênh thực thi nội bộ. **Kilo Auto Free** nghiên cứu và làm việc phụ, chỉ với dữ liệu `PUBLIC`/`SYNTHETIC`. **Project Owner** duyệt trước mỗi lần merge. ChatGPT Project (nhóm nghiệp vụ) giữ nghiên cứu nghiệp vụ, phản biện đầu bài và quyết định thiết kế (tài liệu gốc/báo cáo chính thức có thể qua Google Drive Handoff, còn spec kỹ thuật và bàn giao task cho agent chuẩn hóa bằng Markdown trong Git).

[Hướng dẫn phân tuyến và theo dõi hạn mức](OPERATING-GUIDE.md) · [Dashboard (prototype)](Dashboard/README.md)

## Kiến trúc điều phối

### Ma trận phân vai & model

| Vai trò | Công cụ / Model | Phạm vi nhiệm vụ | Chính sách dữ liệu & hạn mức |
| --- | --- | --- | --- |
| Project Owner | — | Quyết định cuối, phê duyệt chi phí/phạm vi, duyệt trước khi merge, nghiệm thu | Xác nhận preflight 0 USD cho kênh tham vấn |
| Nghiệp vụ / Phản biện | ChatGPT Project | Nghiên cứu nghiệp vụ, phản biện đầu bài | Báo cáo chính thức qua Drive; spec kỹ thuật lưu Markdown trong Git |
| Điều phối chính, code chính | Claude Code | Lập kế hoạch, phân luồng, sửa code chính, viết `task_brief`, quản lý nhánh, Verify Gate | Tổng hợp và kiểm chứng duy nhất trước khi trình Owner; không tự merge |
| Nghiên cứu, việc phụ | `Kilo Auto Free` | Nghiên cứu, việc phụ | **Chỉ nhận `PUBLIC` hoặc `SYNTHETIC`** |
| Review chéo, việc khó | Codex CLI (`Invoke-WorkstationExecutor.ps1`) | Review thay đổi của Claude Code, logic lõi, refactor lớn, migration khó | Chỉ gọi sau khi Claude Code viết `task_brief` hẹp nhất; chặn `OPENAI_API_KEY` |
| Tham vấn độc lập | `Copilot`, `Kilo`, `Antigravity` (`Invoke-WorkstationAgent.ps1`, `Invoke-WorkstationCouncil.ps1`) | `CONSULT`, `RESEARCH`, `AUDIT`, `COUNCIL` | Chỉ `PUBLIC` / `SYNTHETIC`, preflight 0 USD, nhật ký metadata-only |

### Hai luồng thực hiện & Verify Gate

- **Fast-track** (sửa lỗi nhỏ, task rõ phạm vi): Claude Code phân tích → tự sửa → **Verify Gate** → báo Owner. Codex review chéo khi thay đổi có rủi ro.
- **Full-flow** (feature mới, đổi kiến trúc, bài toán phức tạp): Claude Code khảo sát repo, lập kế hoạch, khoanh vùng file → tham vấn Council độc lập (nếu cần, trên tình huống `PUBLIC`/`SYNTHETIC`) → tự triển khai hoặc giao việc khó cho Codex → Codex review chéo → **Verify Gate** → Owner duyệt trước khi merge.
- **Verify Gate bắt buộc:** Kiểm tra `git status` / `git diff` tại repo đích, chạy build/test sau lần sửa cuối, kiểm tra nhật ký JSONL bằng `Read-WorkstationJournal.ps1` (nếu có chạy Council/Executor) và chỉ báo cáo kết quả quan sát trực tiếp.

## Kênh 1: Tham vấn công khai/giả lập (Agent & Council)

Cần PowerShell 7, GitHub Copilot CLI và một tài khoản có quyền dùng Copilot. Trên Windows, có thể cài CLI qua `winget install GitHub.Copilot`. Giữ ngân sách sử dụng thêm ở 0 USD. Nếu CLI nằm ngoài thư mục cài mặc định của WinGet, truyền đường dẫn tệp thực thi bằng `-CopilotPath`.

```powershell
$preflight = '.workstation/reports/provider-preflight.local.json'
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -PreflightPath $preflight -SmokeTest
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -PreflightPath $preflight -Mode CONSULT -DataClassification PUBLIC -Task 'Compare JSON and Markdown for a shared task log.'
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Provider Kilo -PreflightPath $preflight -SmokeTest
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Provider Kilo -PreflightPath $preflight -Mode AUDIT -DataClassification SYNTHETIC -Task 'Review this sample API naming convention: use nouns for endpoints.'
pwsh -NoProfile -File ./Invoke-WorkstationAgent.ps1 -Provider Antigravity -PreflightPath $preflight -SmokeTest
```

Kilo cần Node.js và `npm install -g @kilocode/cli`. Script chọn `kilo/kilo-auto/free` cho cả phản hồi chính và tác vụ nền. Chỉ gửi dữ liệu công khai hoặc dữ liệu mẫu qua Kilo Auto Free do nhà cung cấp mô hình có thể giữ prompt. [Chính sách sử dụng Kilo Auto Free](https://kilo.ai/docs/getting-started/using-kilo-for-free)

Antigravity cần CLI `agy` và tài khoản Google có quyền sử dụng Gemini. Script chọn `gemini-4-hydrogen-low`, chạy ở chế độ lập kế hoạch trong thư mục tạm. Workstation đặt giới hạn mặc định 45 giây. Kiểm tra hạn mức bằng `agy usage`. [Tài liệu Antigravity CLI](https://antigravity.google/docs/cli/headless/)

Lệnh trả lời qua stdout và báo lỗi nếu CLI thoát thất bại hoặc thiếu phản hồi. `CONSULT`, `RESEARCH` và `AUDIT` dùng chỉ dẫn theo vai trò. Muốn lấy nhiều ý kiến, gọi cùng một tác vụ mẫu với từng nhà cung cấp và để Claude Code đối chiếu kết quả. Repo công khai chỉ chứa mã và ví dụ tổng hợp.

## Kênh 2: Thực thi code nội bộ (`Invoke-WorkstationExecutor.ps1`)

Kênh này tách bạch hoàn toàn với kênh tham vấn công khai/giả lập: chạy `codex exec` cục bộ trên tài khoản ChatGPT đã đăng nhập (dừng khi có `OPENAI_API_KEY` hoặc `CODEX_API_KEY`; `-AllowApiKey` không còn được hỗ trợ và cũng bị chặn), không đẩy mã nguồn dự án sang API miễn phí bên thứ ba.

- Tái sử dụng `WorkstationProcess.ps1` + `WorkstationProcessJob.cs` + `WorkstationTaskControl.ps1` để giới hạn thời gian (`-TimeoutSeconds`, mặc định 300 giây), hủy theo `-CancellationFile` hoặc `Stop-WorkstationCouncil.ps1 -TaskId <GUID>`, và ghi nhật ký metadata-only dưới `.workstation/tasks/<TaskId>.jsonl`.
- Mặc định chạy với `-Sandbox read-only` để phân tích/đề xuất an toàn; chỉ truyền `-Sandbox workspace-write` (và `-Worktree` trên repo Git sạch khi cần cô lập thay đổi) khi tác vụ được phép ghi.
- Tự động dò `codex.exe` từ `-CodexPath`, `PATH`, gói Microsoft Store `OpenAI.Codex` hoặc phần mở rộng VS Code OpenAI ChatGPT.
- Sandbox của Codex không khởi chạy được PowerShell bản Microsoft Store. Executor bỏ các thư mục `WindowsApps` khỏi `PATH` của Codex. Trên PC vận hành, Codex khi đó chọn Windows PowerShell. Nếu mọi lệnh shell vẫn bị sandbox chặn, Executor trả `FAIL` với `Reason: SANDBOX_SHELL_BLOCKED`. `CommandsRun` và `CommandsBlocked` cho biết số lệnh đã chạy và bị chặn.

```powershell
pwsh -NoProfile -File ./Invoke-WorkstationExecutor.ps1 `
  -TargetDirectory 'C:\path\to\target-repository' `
  -TaskBriefPath './path/to/task-brief.md' `
  -Sandbox read-only `
  -TimeoutSeconds 300
```

## Preflight chi phí trước mỗi lượt gọi

Bridge, Council và smoke test dùng cùng chính sách **0 USD chi thêm**. Chuẩn bị một tệp JSON cục bộ cho lượt đã được Project Owner duyệt. Có thể lưu tệp tại `.workstation/reports/provider-preflight.local.json`. Chỉ cung cấp dữ liệu cho các provider đã được xác minh. Không đưa token, ảnh thanh toán hoặc nội dung tác vụ vào tệp bằng chứng.

- **Copilot**: đối chiếu tài khoản CLI bằng `/user show` không gửi prompt với tài khoản GitHub Billing. Kiểm tra Copilot Pro đang hoạt động, AI Credits đi kèm đủ cho lượt, kỳ reset và Additional usage đã tắt hoặc có chặn cứng 0 USD. Xác nhận `claude-haiku-4.5` khả dụng qua gói chính thức. Tuyến BYOK và lựa chọn model tự động nằm ngoài chính sách MVP.
- **Antigravity**: đối chiếu tài khoản và nhóm quota chứa `gemini-4-hydrogen-low`. Kiểm tra các cửa sổ quota liên quan, dùng lượng còn lại nhỏ nhất và mốc reset gần nhất. Xác nhận `Use AI Credits` tắt và không có tuyến dự phòng tính phí.
- **Kilo**: đối chiếu tài khoản và xác minh trên danh mục miễn phí rằng `kilo/kilo-auto/free` còn dùng được cho model chính và nền. Kiểm tra cấu hình hiệu lực, kể cả thiết lập tổ chức hoặc quản trị nếu có. Nếu chưa loại trừ được tuyến trả phí, giữ trạng thái chưa xác minh.

Tệp chứa `SchemaVersion: 1` và object `Providers` có khóa `Copilot`, `Antigravity` hoặc `Kilo`. Điền `CliAccount` và `QuotaAccount` bằng hai tên định danh thực sự quan sát được. `OwnerConfirmed` là boolean và chỉ đặt `true` sau khi Owner duyệt lượt. Dùng `Get-FileHash -Algorithm SHA256 -LiteralPath <launcher>` cho `LauncherSha256`. Đối với Kilo, hash file `node_modules/@kilocode/cli/bin/kilo` cạnh shim `kilo.cmd`. Hai provider còn lại dùng tệp thực thi đúng đường dẫn mà Bridge sẽ gọi.

| Provider | Source | Plan | Route | Model | BackgroundModel |
| --- | --- | --- | --- | --- | --- |
| Copilot | `OWNER_GITHUB_BILLING` | `PRO_ACTIVE` | `GITHUB_SUBSCRIPTION` | `claude-haiku-4.5` | `null` |
| Antigravity | `OWNER_ANTIGRAVITY_USAGE` | `INCLUDED_ACTIVE` | `ANTIGRAVITY_INCLUDED` | `gemini-4-hydrogen-low` | `null` |
| Kilo | `OWNER_KILO_CATALOG` | `FREE_ROUTE_ACTIVE` | `KILO_AUTO_FREE` | `kilo/kilo-auto/free` | `kilo/kilo-auto/free` |

Mỗi bản ghi cần `VerifiedAtUtc` và `ExpiresAtUtc` là thời gian ISO 8601 UTC. Cửa sổ tối đa 15 phút, và với Copilot/Antigravity còn phải có `ResetAtUtc` và `QuotaRemaining` dạng số dương. `QuotaStatus` là `SUFFICIENT` khi đủ cho lượt, hoặc `EXHAUSTED`, `UNAVAILABLE`, `UNKNOWN`. Chỉ đặt `ProbeStatus` là `VERIFIED` khi đã đối chiếu nguồn và tài khoản. Có thể ghi `HTTP_403`, `HTTP_404`, `HTTP_429` hoặc `TIMEOUT` nếu bước kiểm tra tương ứng chưa có kết quả. Với Kilo, bỏ hai trường số dư và reset nếu chỉ xác minh được tuyến miễn phí. Chỉ đặt `AdditionalUsage: "DISABLED"` và `Fallback: "NO_PAID_FALLBACK"` khi có bằng chứng. Copilot chấp nhận thêm `"HARD_CAP_ZERO"` cho cơ chế chặn ở 0 USD.

`ALLOW` cho phép gọi. `ASK` yêu cầu xác minh lại. `SKIP` chặn điều kiện đã biết không đạt. Với Council, quyết định nằm trong `Results[].Preflight` và sự kiện `provider_completed`. Với Bridge độc lập, dùng `-InformationVariable preflight` để lấy metadata quyết định. Khi ASK hoặc SKIP, Bridge không khởi chạy CLI. Workstation không thử lại hoặc đổi tuyến.

Khi PowerShell phân giải launcher mặc định sang thư mục khác, có thể truyền -CopilotPath và -AntigravityPath cho Bridge, Council hoặc Test-Workstation.ps1. Preflight tiếp tục kiểm tra launcher được chỉ định với cùng bằng chứng đã xác nhận.

Khi CLI thoát lỗi, trả JSON không hợp lệ hoặc thiếu phản hồi, Bridge báo loại lỗi và bước kiểm tra tiếp theo. Kết quả Council có ErrorCode và Recovery cho các lỗi nhận diện được. Nhật ký chỉ lưu mã lỗi, cùng trạng thái thực thi hiện có.

## Timeout và hủy tác vụ trên Windows

| Phạm vi | Mặc định | Tham số |
| --- | --- | --- |
| Copilot và Kilo | 60 giây mỗi agent | Bridge: `-TimeoutSeconds`. Council: `-ProviderTimeoutSeconds`. |
| Antigravity | 45 giây mỗi agent | Giữ cửa sổ 45 giây của MVP với giới hạn do Workstation kiểm soát. |
| Toàn Council | 150 giây | Council: `-TimeoutSeconds`. Agent đang chạy dùng thời hạn gần nhất. |

Thay đổi giới hạn và đặt tệp tín hiệu hủy dành riêng cho lượt chạy khi cần. Giữ đường dẫn này chưa tồn tại lúc bắt đầu.

```powershell
./Invoke-WorkstationCouncil.ps1 -Providers Antigravity,Kilo -PreflightPath $preflight -TimeoutSeconds 120 `
  -ProviderTimeoutSeconds @{ Antigravity = 45; Kilo = 60 } `
  -CancellationFile "$env:TEMP/workstation-example.cancel" -DataClassification SYNTHETIC -Task 'Review a synthetic logging example.'
```

Để hủy có kiểm soát, tạo tệp tín hiệu từ phiên PowerShell khác trên cùng PC.

```powershell
New-Item -ItemType File -Path "$env:TEMP/workstation-example.cancel"
```

Council giữ các phản hồi đã hoàn tất. Agent hết giờ riêng có thể được theo sau bởi agent khác nếu Council còn thời gian. Khi hết giờ của Council hoặc có tín hiệu hủy, các agent còn lại được ghi `Started: false` và không chạy. `ExecutionStatus` phân biệt `PASS`, `FAIL`, `TIMEOUT` và `CANCELLED`. `TimeoutScope` phân biệt `PROVIDER` với `COUNCIL`. `Status` và mã thoát `0/1` giữ hợp đồng cũ. Không tự gọi lại agent.

Mỗi lượt dùng Windows Job Object riêng để dọn tiến trình của agent. Giới hạn thời gian dừng việc thực thi. Thu hồi tiến trình và đọc phần đầu ra còn lại có thể thêm một khoảng dọn dẹp ngắn. Hủy qua tệp tín hiệu cho phép Council ghi sự kiện kết thúc. Tắt cưỡng bức tiến trình điều phối có thể để lại nhật ký thiếu `task_completed`. Nút Cancel của Codex Android cần nghiệm thu riêng.


### Hủy một Council theo TaskId

Council in `Workstation Council TaskId: <GUID>` trên **stderr** trước provider đầu tiên. Kết quả JSON cuối vẫn nằm trên stdout. Từ một PowerShell khác trên cùng PC và cùng checkout, chạy:

```powershell
./Stop-WorkstationCouncil.ps1 -TaskId '<GUID>'
```

- `REQUESTED` xác nhận host đã tạo tín hiệu. Kết quả cuối xác nhận `CANCELLED`.
- `ALREADY_REQUESTED` cho biết lượt đang chạy đã có tín hiệu. `FINISHED` cho biết lượt đã ghi kết quả cuối.
- `NOT_FOUND` cho biết không có TaskId này trong checkout. `ABNORMAL` cho biết lượt để lại dấu vết, không còn giữ khóa hoạt động và chưa có nhật ký kết thúc hợp lệ.

Metadata điều khiển nằm trong `.workstation/control/<GUID>/`. JSONL vẫn chỉ chứa metadata. Cơ chế này hỗ trợ cả tệp tín hiệu tùy chọn `-CancellationFile` truyền lúc bắt đầu Council. Mất kết nối trình quan sát không gửi tín hiệu. Nút **Cancel** của Codex Android chưa được nối vào lệnh này.

Chạy bộ thử không gọi provider bằng `pwsh -NoProfile -File ./tests/Test-TimeoutCancellation.ps1`.

## Chính sách dữ liệu

Khai báo `-DataClassification PUBLIC` hoặc `SYNTHETIC` trước khi gửi tác vụ ra ngoài. Bridge và Council mặc định là `UNKNOWN` và chặn các mức `INTERNAL`, `CONFIDENTIAL`, `SECRET`, `UNKNOWN` hoặc giá trị không hợp lệ. Smoke test chỉ gửi chuỗi mẫu cố định. Dấu hiệu thông tin xác thực hoặc tham chiếu tệp cục bộ có thể chặn cả đề bài đã được khai báo cho phép. Không gửi tệp đính kèm và không chuyển sang provider khác khi bị chặn.

Với nhật ký mới, chỉ metadata được lưu. Prompt, phản hồi và lỗi thô không được ghi vào JSONL. Phản hồi được phép vẫn trả trong kết quả Council. Nhật ký cũ vẫn đọc được và có thể chứa nội dung. Thư mục tạm và quyền CLI giảm ngữ cảnh mặc định, chưa được kiểm chứng là ranh giới cấm provider đọc toàn bộ tệp hoặc kết nối đã cấu hình. Chỉ chạy với dữ liệu đã kiểm tra và provider đã được cấp phép.

## Giới hạn đầu ra

Dùng `-OutputConstraints @{ TargetWords = 200; MaxWords = 239 }` với Bridge và Council. `MaxWords` là mức tối đa tính bao gồm. “Dưới 240 từ” tương đương `MaxWords = 239`. `TargetWords` là mục tiêu tùy chọn và phải nhỏ hơn hoặc bằng mức tối đa. Chỉ vượt mức tối đa mới gây `ValidationStatus = FAIL`.

```powershell
$limits = @{ TargetWords = 200; MaxWords = 239 }
./Invoke-WorkstationAgent.ps1 -Mode RESEARCH -DataClassification PUBLIC -PreflightPath $preflight -OutputConstraints $limits -AsResult -Task 'Compare the supplied publication schedules.'
./Invoke-WorkstationCouncil.ps1 -Mode RESEARCH -DataClassification PUBLIC -PreflightPath $preflight -OutputConstraints $limits -Task 'Compare the supplied publication schedules.'
```

Đặt giới hạn trong cấu hình và bỏ chỉ dẫn độ dài khỏi `Task`. Khi phát hiện một dạng chỉ dẫn độ dài tiếng Việt hoặc tiếng Anh trong đề bài, Workstation dừng và yêu cầu làm rõ. Workstation không trích xuất số từ từ văn bản tự do. Tham số Council `-MaxResponseWords` vẫn nhận số nguyên dương và ánh xạ vào `MaxWords`. Nếu truyền cả hai, hai giá trị tối đa phải khớp.

Bridge và Council đếm mỗi nhóm ký tự ngăn bằng khoảng trắng chứa ít nhất một chữ hoặc số Unicode là một từ. Ký hiệu đứng riêng không tính. Cụm tiếng Nhật hoặc tiếng Trung không có khoảng trắng tính là một nhóm. Phản hồi có ràng buộc được giữ nguyên, kể cả khi vượt giới hạn. Workstation không tự gọi lại agent.

Bridge với `-AsResult` trả `Reply`, `OutputConstraints`, `WordCount`, `TargetExceeded` (nếu có mục tiêu) và các trạng thái. Khi bỏ `-AsResult`, stdout vẫn là chuỗi và có thể lấy metadata qua `-InformationVariable`. Council ghi cấu hình và kết quả kiểm tra vào nhật ký metadata-only.

## Toàn vẹn nhật ký Council

- `Status` là trạng thái thực thi như trước. Mã thoát `0` hoặc `1` vẫn phản ánh việc thực thi.
- `ValidationStatus` cho biết kiểm tra giới hạn từ đạt, không đạt hoặc chưa thực hiện. `AcceptanceStatus` kết hợp trạng thái thực thi và kiểm tra đầu ra. Khi không đặt giới hạn, kết quả thực thi thành công có nghiệm thu `NOT TESTED`.
- Dùng `./Read-WorkstationJournal.ps1 -Path <tệp-jsonl>` để đọc nhật ký UTF-8. Nếu bản ghi cuối bị ghi dở và thiếu ký tự kết dòng, trình đọc báo `HasTruncatedTail`, trả lại các bản ghi hợp lệ trước đó và giữ nguyên tệp. Lỗi ở một dòng đã kết thúc gây lỗi đọc. Trường `IsComplete` cho biết có sự kiện kết thúc hợp lệ hay không.

## Kiểm thử từ Android

Từ Codex trên Android, giao một tác vụ có mã thử riêng cho phiên đang kết nối với PC. Dùng FAST để xác minh chặng gửi, chạy và nhận kết quả. Với COUNCIL, kiểm tra hạn mức trước khi chọn tối thiểu hai nhà cung cấp đủ điều kiện. Yêu cầu trả mã thử, TaskId, trạng thái từng agent, số từ và kết quả đọc lại JSONL trong cùng phiên Android. Dùng `AcceptanceStatus` bên cạnh mã thoát để đánh giá đầu ra.

Lệnh dưới đây là smoke test cả ba nhà cung cấp trên Windows. Chỉ chạy khi đã xác minh hạn mức và chi phí của cả ba. Bỏ `-IncludeAntigravity` nếu phạm vi smoke test đã xác minh chỉ gồm Copilot và Kilo.

```powershell
pwsh -NoProfile -File ./Test-Workstation.ps1 -PreflightPath $preflight -IncludeAntigravity
```

## Chạy Council và lưu kết quả

Từ PowerShell 7, gửi cùng một tác vụ mẫu cho các agent đã chọn:

```powershell
./Invoke-WorkstationCouncil.ps1 -Mode AUDIT -PreflightPath $preflight -Providers Copilot,Kilo,Antigravity -DataClassification SYNTHETIC -Task 'Review this example: use one JSON Lines log per task.'
```

Council chạy các agent độc lập với cùng nội dung. Claude Code đọc `Results` để đối chiếu nhận xét và tổng hợp cho người giao việc. Mặc định dùng Copilot và Kilo. Chỉ gửi tác vụ công khai hoặc tác vụ mẫu nếu danh sách có Kilo.

Mỗi lượt tạo một tệp `.workstation/tasks/<TaskId>.jsonl` lưu cục bộ và được Git bỏ qua. Nhật ký mới ghi chế độ, thời điểm UTC, quyết định chính sách, trạng thái và số từ của từng agent nếu có. Tiến trình Council ghi riêng mỗi tệp nên các lượt chạy đồng thời không cùng ghi một tệp. Khi một agent lỗi hoặc hết thời hạn riêng, Council giữ kết quả đã thu được và tiếp tục nếu cả lượt còn thời gian và chưa bị hủy. Council trả mã thoát `1` khi thực thi không thành công. Nếu tiến trình bị ngắt, tệp giữ các sự kiện đã ghi và có thể thiếu sự kiện `task_completed`.

| Thành phần | Trạng thái |
| --- | --- |
| Claude Code | Điều phối viên chính (Main Coordinator), code chính và Verify Gate |
| Codex CLI (`Invoke-WorkstationExecutor.ps1`) | Kênh thực thi nội bộ cho review chéo và việc khó (`codex exec` headless) |
| GitHub Copilot CLI | Script đã vượt qua bài kiểm thử `-SmokeTest` trên Windows |
| Kilo CLI | Auto Free đã trả về `KILO_BRIDGE_OK` với chi phí báo cáo bằng 0 (`PUBLIC`/`SYNTHETIC` only) |
| Google Antigravity CLI (`agy`) | Gemini 4 Hydrogen (Low) đã trả về `ANTIGRAVITY_BRIDGE_OK` |
| ChatGPT Project | Nghiệp vụ, định hướng và phản biện đầu bài |

## Trạng thái baseline

FIX-001 đã qua hồi quy cục bộ. Lượt Council Android sau sửa có hai phản hồi giữ nguyên Unicode khi đọc lại JSONL và đều trong giới hạn 200 từ. [SUMMARY.md](SUMMARY.md) ghi kết quả từng lượt và những phần còn chờ. Kết quả này chỉ áp dụng phạm vi đã thử, còn toàn bộ MVP chưa được nghiệm thu.

Chạy lại hồi quy cục bộ bằng `pwsh -NoProfile -File ./tests/Test-LoggingIntegrity.ps1`. Bộ thử dùng chương trình giả lập và không gọi nhà cung cấp.

## Quyền truy cập và thời hạn lưu nhật ký

Trên PC vận hành, Windows giới hạn hai cây `.workstation/tasks` và `.workstation/reports` cho tài khoản vận hành (Modify), SYSTEM và Administrators (FullControl). Hai thư mục gốc ngừng nhận quyền từ thư mục cha. Tệp và thư mục con kế thừa từ gốc tương ứng.

Chạy `pwsh -NoProfile -File ./Get-WorkstationJournalRetention.ps1` để liệt kê nhật ký metadata đủ điều kiện từ 30 ngày kể từ `task_completed`. Lệnh chạy dry-run. Nhật ký lịch sử có nội dung, bản ghi chưa hoàn tất và báo cáo nghiệm thu nằm ngoài chính sách này.

## Bàn giao qua Google Drive for Desktop

Đặt biến môi trường cục bộ `WORKSTATION_HANDOFF_ROOT` hoặc truyền `-Root` với đường dẫn tuyệt đối đến thư mục gốc kho bàn giao. Bên dưới gốc là `Multi-AI-Workstation/Requests`, `Tasks` và `Decisions`. `Decisions` lưu quyết định của Owner. `LATEST.md` chỉ trỏ tới kết quả đã xác minh, không dùng để chọn nhiệm vụ. Khi Owner chỉ định TaskId duy nhất, đọc đúng `Requests/<TaskId>.md`. Nếu yêu cầu mơ hồ thì hỏi lại. Tệp mới xuất hiện trên Drive không kích hoạt tác vụ.

Đầu tệp yêu cầu cần có tiêu đề `# <TaskId>`, `Project: Multi-AI-Workstation`, `Status: OWNER_APPROVED / READY` và `Baseline:` kèm SHA Git đầy đủ. Tên hiển thị `Multi-AI Workstation` cũng hợp lệ trong trường Project. Trạng thái tài liệu là bằng chứng quy trình cùng chỉ dẫn tường minh của Owner, không phải chữ ký hay cơ chế xác thực danh tính. Tệp tùy chọn `<TaskId>.md.sha256` chứa một SHA-256 thuần. Thiếu tệp kiểm tra vẫn báo cảnh báo và trả hash đã tính. Đọc phần nội dung trước khi thực thi, kiểm tra HEAD, phạm vi và quyền cần thiết. Script không chạy lệnh trong Markdown.

```powershell
$claim = ./Invoke-WorkstationHandoff.ps1 Receive HANDOFF-123
$claim.Content
# Sau khi rà soát nội dung được phép chia sẻ:
./Invoke-WorkstationHandoff.ps1 Publish HANDOFF-123 -ClaimId $claim.ClaimId -Status PENDING_APPROVAL -ReportPath ./REPORT.md -ResponsePath ./RESPONSE.md -ShareApproved
$result = ./Invoke-WorkstationHandoff.ps1 Read HANDOFF-123
$result.Contents['REPORT.md']
```

- Claim cục bộ chuyển `READY → IN_PROGRESS`. Cùng máy và thư mục trạng thái dùng một khóa tệp. Dùng mặc định dưới LocalApplicationData hoặc cấu hình `WORKSTATION_HANDOFF_STATE_ROOT` đến thư mục cục bộ ngoài vùng đồng bộ. Mọi runner cùng máy phải dùng cùng vị trí. Khóa không điều phối các máy khác.
- Publish chấp nhận `COMPLETED`, `PENDING_APPROVAL` hoặc `BLOCKED`. Nếu đã commit theo yêu cầu, truyền `-Commit <SHA đầy đủ>` trùng HEAD và có baseline là tổ tiên. Publish kiểm tra lại yêu cầu đã claim và giữ gói đã xuất. Không chạy lại tác vụ đã có gói, kể cả gói đang chờ phê duyệt.
- Nếu dừng trước khi có gói, `Block -ClaimId ...` ghi `BLOCKED`. Chỉ sau khi Owner xác nhận lượt trước đã dừng và đồng ý nhận lại, dùng `Recover -ClaimId ... -OwnerApproved` để về `READY`. Lần Receive tiếp theo sinh claim mới. Không xóa claim thủ công hoặc tái sử dụng claim cũ.
- Publish kiểm tra hai tệp đã được duyệt chia sẻ, ghi vào thư mục staging, xác minh hash, đổi tên thư mục và đọc lại gói trước khi cập nhật LATEST. Nếu gói đã có và pointer chưa cập nhật, dùng `Read` để kiểm tra, rồi `UpdateLatest -OwnerApproved` nếu Owner chọn trỏ lại đúng gói. Người đọc dùng TaskId và kiểm tra manifest cùng cả hai SHA-256. Khi tệp thiếu, sai hash hoặc chưa đồng bộ, coi là pending. Tính nguyên tử trên filesystem cục bộ không đảm bảo thứ tự đồng bộ trên Drive.
- Chỉ xuất nội dung đã rà soát cho độc giả dự kiến. Giữ ngoài Drive thông tin xác thực, dữ liệu nhạy cảm, nhật ký thô và repo. Bộ lọc mẫu chỉ hỗ trợ rà soát. Không sửa tệp Requests hoặc manifest lịch sử. Dùng `Tasks/<TaskId>/` cho kết quả và `Decisions/` để ghi nhận phê duyệt sau đó.

## Supervised Codex Desktop pilot

This pilot offers `submit`, `status` and supervised `work` for one synthetic project on
Windows PowerShell 7 with the system `winsqlite3.dll`. Use two Windows sessions.
In the standard, non-admin Codex Desktop session, prepare a one-line JSON draft.
In the Owner session, open a local terminal and confirm the draft.

Run the installer from the reviewed checkout in the Owner session. Replace the
account name below with the standard account that runs Codex Desktop.

```powershell
pwsh -NoProfile -File ./Install-MaiwPilot.ps1 -ProjectRef pilot-fixture -CodexAccount 'MY-PC\MaiwCodex'
```

The installer creates a fresh `MAIW-SyntheticPilot` under the Owner's local
application data. The root ACL grants Owner, SYSTEM and Administrators full
control. The scripts, configuration, database and SQLite sidecars inherit
those permissions. The installed configuration fixes the Owner SID, project
and database path. Before use, verify that the actual Codex Windows session
uses the intended standard account, cannot access the installation or database,
and cannot obtain Owner or administrator credentials.

Run `Confirm-MaiwPilotTask.ps1` from the installed directory in the Owner
terminal. Paste the **JSON draft as text** when prompted. For submit, the envelope
is `{"action":"submit","request":{...}}`, where `request` is the complete v1
request with the configured project and `dataClassification: SYNTHETIC`.
A lookup draft looks like this:

```json
{"action":"status","taskId":"00000000-0000-0000-0000-000000000001"}
```

Review the displayed operation and type the one-time code in the same terminal.
The launcher passes the in-memory snapshot to the protected local CLI. An
empty or incorrect code cancels the operation. Return the resulting JSON to the
chat manually. A successful submit yields `ACCEPTED` with a null `attemptId`
and `verifyGate: NOT_RUN`.

`Invoke-MaiwTask.ps1` is the underlying CLI within the Owner trust boundary.
It checks the configured Windows SID and rejects non-synthetic submits.
Interactive confirmation is provided by `Confirm-MaiwPilotTask.ps1`. The
configuration is set at installation. To update an existing installation from
a reviewed checkout, close the pilot window and run the following as Owner.
Use the same `-InstallPath` on both commands if you installed elsewhere. The
update replaces the scripts and preserves the configuration, database and TaskIds.

From the reviewed checkout, the Owner can also open the pilot window:

```powershell
pwsh -NoProfile -File ./Install-MaiwPilot.ps1 -Update
pwsh -NoProfile -STA -File ./Start-MaiwPilotUi.ps1
```

For an installation outside the default location, pass its absolute path
using `-InstallPath`. Enter synthetic text and click **Gửi** to submit it.
To run the local worker, paste a TaskId and click **Chạy giả lập**. The console
equivalent is a draft with `"action":"work"` and `"taskId"`. The worker handles one
approved `R0` task in the `synthetic` workspace, echoes its submitted scope as
text, and stores one result and AttemptId in SQLite. Approving the same work
again retrieves that result. The CLI returns `COMPLETED` for finished work
and `verifyGate: NOT_RUN` for the text-only rehearsal.

Check **Thử diff Git** before submitting to select the fixed Git fixture.
The worker sets `status=ready` in `sample.txt` of a temporary Git repository.
The result includes the exact diff, its SHA-256, baseline, TaskId, AttemptId
and post-change checks. Use **Xem trạng thái** to retrieve the same evidence
by TaskId. This fixture requires Git for Windows on PATH.

To look up the task and its result, paste its TaskId and click **Xem trạng thái**.
An empty field selects the last ID seen in this window. For each operation,
review the captured request and enter the displayed confirmation code.
The right panel shows the CLI outcome. Coordinator selections are labels for
the rehearsal. The window invokes only the local pilot CLI.

Run `pwsh -NoProfile -File tests/Test-MaiwTaskCli.ps1` for temporary deployments
that exercise the SID check, rejection of redirected confirmation, captured
draft, SQLite recovery and project scope. Use the actual two Windows sessions
for the separate deployment access check.
Run `pwsh -NoProfile -STA -File tests/Test-MaiwPilotUi.ps1` for the window's
submit, work and status rehearsal on a temporary SQLite database.

### Synthetic Kilo lifecycle and apply

The optional Owner-managed `kiloPilot` configuration contains `approvedTaskId`,
`baselineSha`, `preflightPath` and, for apply only, `applyRepoPath`. Keep the
deployment disabled until the Owner authorizes a specific synthetic task and
provides a valid 0 USD Kilo preflight. The pilot supports workspace
`synthetic-kilo`, risk `R1` and scope `draft-hello-js`.

After reviewing the proposed diff, the Owner can paste this draft into
`Confirm-MaiwPilotTask.ps1`, substituting values from the stored evidence:

```json
{"action":"apply","taskId":"<TaskId>","attemptId":"<AttemptId>","diffSha256":"<SHA-256>"}
```

The trusted target must be a clean detached linked worktree at the configured
baseline. Apply checks the stored diff and only adds `hello.js`. Status returns
the saved apply receipt. A completed receipt is replayed without another write.
A reservation left by an interrupted apply requires investigation before any
new operation. Apply leaves the file uncommitted and performs no push.

Run `pwsh -NoProfile -File tests/Test-MaiwKiloPilot.ps1` for offline coverage
with a fake launcher and temporary linked worktree.
