[CmdletBinding()]
param([string]$InstallPath = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'MAIW-SyntheticPilot'))

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/WorkstationMaiwPilotConfig.ps1"
. "$PSScriptRoot/WorkstationMaiwGitFixture.ps1"
. "$PSScriptRoot/WorkstationMaiwPilotUiAdapter.ps1"
Add-Type -AssemblyName System.Windows.Forms

$form = [Windows.Forms.Form]::new()
$form.Text = 'MAIW Pilot • Diễn tập giả lập'
$form.Size = [Drawing.Size]::new(1100, 700)
$form.MinimumSize = [Drawing.Size]::new(680, 440)
$form.StartPosition = 'CenterScreen'

$split = [Windows.Forms.SplitContainer]::new()
$split.Dock = 'Fill'
$split.Width = 1060
$split.Panel1MinSize = 420
$split.Panel2MinSize = 190
$split.SplitterDistance = 690
$form.Controls.Add($split)

$left = [Windows.Forms.TableLayoutPanel]::new()
$left.Dock = 'Fill'
$left.RowCount = 3
$left.ColumnCount = 1
$null = $left.RowStyles.Add([Windows.Forms.RowStyle]::new('Percent', 100))
$null = $left.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute', 56))
$null = $left.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute', 58))
$split.Panel1.Controls.Add($left)

$chat = [Windows.Forms.TextBox]::new()
$chat.Multiline = $true
$chat.ReadOnly = $true
$chat.ScrollBars = 'Vertical'
$chat.Dock = 'Fill'
$left.Controls.Add($chat, 0, 0)

$composer = [Windows.Forms.TableLayoutPanel]::new()
$composer.Dock = 'Fill'
$composer.ColumnCount = 4
$null = $composer.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent', 100))
$null = $composer.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute', 66))
$null = $composer.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute', 100))
$null = $composer.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute', 100))
$left.Controls.Add($composer, 0, 1)
$inputBox = [Windows.Forms.TextBox]::new()
$inputBox.Multiline = $true
$inputBox.ScrollBars = 'Vertical'
$inputBox.MaxLength = 2000
$inputBox.Dock = 'Fill'
$inputBox.AccessibleName = 'Yêu cầu giả lập hoặc TaskId'
$composer.Controls.Add($inputBox, 0, 0)

$send = [Windows.Forms.Button]::new()
$send.Text = 'Gửi'
$send.Dock = 'Fill'
$composer.Controls.Add($send, 1, 0)
$status = [Windows.Forms.Button]::new()
$status.Text = 'Xem trạng thái'
$status.Dock = 'Fill'
$composer.Controls.Add($status, 2, 0)
$work = [Windows.Forms.Button]::new()
$work.Text = 'Chạy giả lập'
$work.Dock = 'Fill'
$composer.Controls.Add($work, 3, 0)

$routes = [Windows.Forms.FlowLayoutPanel]::new()
$routes.Dock = 'Fill'
$routes.Padding = [Windows.Forms.Padding]::new(6)
$left.Controls.Add($routes, 0, 2)
$routes.Controls.Add([Windows.Forms.Label]@{ Text = 'Điều phối dự kiến'; AutoSize = $true })
foreach ($name in 'Antigravity', 'Codex', 'Gemini', 'Kilo') {
    $choice = [Windows.Forms.CheckBox]::new()
    $choice.Text = $name
    $choice.AutoSize = $true
    $choice.Checked = ($name -eq 'Codex')
    $routes.Controls.Add($choice)
}
$gitFixture = [Windows.Forms.CheckBox]@{ Text = 'Thử diff Git'; AutoSize = $true }
$routes.SetFlowBreak($choice, $true)
$routes.Controls.Add($gitFixture)

$logBox = [Windows.Forms.TextBox]::new()
$logBox.Multiline = $true
$logBox.ReadOnly = $true
$logBox.ScrollBars = 'Vertical'
$logBox.Dock = 'Fill'
$logBox.AccessibleName = 'Tiến trình MAIW'
$split.Panel2.Controls.Add($logBox)

$pilot = @{
    Config = $null
    Run = $null
    LastTaskId = ''
    PendingText = ''
    PendingKey = ''
    PendingGitFixture = $false
}
$timer = [Windows.Forms.Timer]::new()
$timer.Interval = 80

function Add-MaiwLine($Box, [string]$Text) {
    $Box.AppendText($Text + [Environment]::NewLine)
    $Box.SelectionStart = $Box.TextLength
    $Box.ScrollToCaret()
}

function Add-MaiwProgress([string]$Text) {
    Add-MaiwLine $logBox ("[{0:HH:mm:ss}] {1}" -f [DateTime]::Now, $Text)
}

function Confirm-MaiwUiOperation($Operation) {
    $challenge = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(4))
    $dialog = [Windows.Forms.Form]::new()
    try {
        $dialog.Text = 'Xác nhận Owner'
        $dialog.Size = [Drawing.Size]::new(640, 430)
        $dialog.MinimumSize = [Drawing.Size]::new(430, 300)
        $dialog.StartPosition = 'CenterParent'
        $layout = [Windows.Forms.TableLayoutPanel]::new()
        $layout.Dock = 'Fill'
        $layout.Padding = [Windows.Forms.Padding]::new(8)
        $layout.RowCount = 2
        $layout.ColumnCount = 1
        $null = $layout.RowStyles.Add([Windows.Forms.RowStyle]::new('Percent', 100))
        $null = $layout.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute', 40))
        $dialog.Controls.Add($layout)
        $preview = [Windows.Forms.TextBox]::new()
        $preview.Multiline = $true
        $preview.ReadOnly = $true
        $preview.ScrollBars = 'Vertical'
        $preview.Dock = 'Fill'
        $preview.Text = $Operation.Preview
        $layout.Controls.Add($preview, 0, 0)
        $actions = [Windows.Forms.FlowLayoutPanel]::new()
        $actions.Dock = 'Fill'
        $layout.Controls.Add($actions, 0, 1)
        $actions.Controls.Add([Windows.Forms.Label]@{ Text = "Nhập mã $challenge"; AutoSize = $true })
        $codeBox = [Windows.Forms.TextBox]::new()
        $codeBox.MaxLength = 8
        $actions.Controls.Add($codeBox)
        $confirm = [Windows.Forms.Button]@{ Text = 'Xác nhận'; AutoSize = $true; DialogResult = 'OK' }
        $decline = [Windows.Forms.Button]@{ Text = 'Bỏ qua'; AutoSize = $true; DialogResult = 'Cancel' }
        $actions.Controls.Add($confirm)
        $actions.Controls.Add($decline)
        $dialog.AcceptButton = $confirm
        $dialog.CancelButton = $decline
        $dialog.ActiveControl = $codeBox
        return ($dialog.ShowDialog($form) -eq 'OK' -and $codeBox.Text -ceq $challenge)
    } finally { $dialog.Dispose() }
}

function Add-MaiwUiError([string]$Code) {
    if ($Code -cnotmatch '^[A-Z][A-Z0-9_]{1,63}$') { $Code = 'UI_OPERATION_FAILED' }
    Add-MaiwProgress "Lỗi $Code"
    Add-MaiwLine $chat "MAIW • $Code"
}

function Invoke-MaiwUiClick([string]$Action) {
    if ($pilot.Run -or -not $pilot.Config) { return }
    try {
        Assert-PilotOwner $pilot.Config
        $text = $inputBox.Text.Trim()
        if ($Action -cne 'submit' -and -not $text) { $text = $pilot.LastTaskId }
        if (-not $text) {
            Add-MaiwProgress $(if ($Action -ceq 'submit') { 'Nhập yêu cầu giả lập để gửi.' } else { 'Nhập TaskId hoặc gửi một tác vụ trước.' })
            return
        }
        if ($Action -ceq 'submit' -and ($pilot.PendingText -cne $text -or $pilot.PendingGitFixture -ne $gitFixture.Checked)) {
            $pilot.PendingText = $text
            $pilot.PendingKey = [guid]::NewGuid().ToString('D')
            $pilot.PendingGitFixture = $gitFixture.Checked
        }
        $draft = New-MaiwUiDraft -Action $Action -ProjectRef $pilot.Config.ProjectRef -Text $text -IdempotencyKey $pilot.PendingKey -GitFixture:$gitFixture.Checked
        $operation = Read-MaiwPilotDraft $draft $pilot.Config.ProjectRef
        Add-MaiwProgress "Chờ Owner xác nhận $Action."
        if (-not (Confirm-MaiwUiOperation $operation)) {
            Add-MaiwProgress 'Đã bỏ qua thao tác (OWNER_DECLINED).'
            return
        }

        if ($Action -ceq 'submit') {
            $selected = @($routes.Controls | Where-Object { $_ -is [Windows.Forms.CheckBox] -and $_ -ne $gitFixture -and $_.Checked } | ForEach-Object Text)
            if ($selected.Count -gt 0) { Add-MaiwProgress "Điều phối dự kiến: $($selected -join ', ')." }
            Add-MaiwLine $chat "Bạn • $text"
        } elseif ($Action -ceq 'status') {
            Add-MaiwLine $chat "Bạn • Xem trạng thái $($operation.TaskId)"
        } else {
            Add-MaiwLine $chat "Bạn • Chạy giả lập $($operation.TaskId)"
        }
        Add-MaiwProgress "Đang gọi MAIW cục bộ ($Action)."
        $pilot.Run = Start-MaiwUiCli $pilot.CliPath $operation
        $send.Enabled = $status.Enabled = $work.Enabled = $inputBox.Enabled = $false
        $timer.Start()
    } catch {
        Add-MaiwUiError $_.Exception.Message
    }
}

$send.Add_Click({ Invoke-MaiwUiClick 'submit' })
$status.Add_Click({ Invoke-MaiwUiClick 'status' })
$work.Add_Click({ Invoke-MaiwUiClick 'work' })
$timer.Add_Tick({
    $run = $pilot.Run
    if (-not $run) { return }
    try {
        $reply = Receive-MaiwUiCli $run
        if ($null -eq $reply) { return }

        $pilot.LastTaskId = $reply.taskId
        if ($run.Operation.Action -ceq 'submit') {
            $pilot.PendingText = $pilot.PendingKey = ''
            $label = if ($reply.replayed) { 'Đã tìm lại tác vụ' } else { 'Đã nhận tác vụ giả lập' }
        } elseif ($run.Operation.Action -ceq 'work') {
            $label = if ($reply.replayed) { 'Đã lấy lại kết quả giả lập' } else { 'Đã chạy xong tác vụ giả lập' }
        } else {
            $label = 'Đã đọc trạng thái'
        }
        Add-MaiwLine $chat "MAIW • $label [$($reply.taskId)]"
        Add-MaiwProgress "$($run.Operation.Action) $($reply.status) • TaskId $($reply.taskId) • Verify Gate $($reply.verifyGate)."
        if ($reply.status -ceq 'COMPLETED') {
            Add-MaiwLine $chat ("Kết quả giả lập • " + ($reply.result.lines -join [Environment]::NewLine))
            Add-MaiwProgress "AttemptId $($reply.attemptId)."
            if ($reply.result.evidence) {
                $evidence = $reply.result.evidence
                Add-MaiwLine $chat ("Diff Git đã kiểm chứng" + [Environment]::NewLine + $evidence.diff.TrimEnd())
                Add-MaiwProgress "Baseline $($evidence.baselineSha) • SHA-256 $($evidence.diffSha256)."
                foreach ($check in $evidence.checks) { Add-MaiwProgress "PASS • $check" }
            }
        }
        $inputBox.Clear()
    } catch {
        Add-MaiwUiError $_.Exception.Message
        try { if (-not $run.Process.HasExited) { $run.Process.Kill($true) } }
        catch { Add-MaiwProgress 'Không thể dừng tiến trình CLI.' }
    }
    $timer.Stop()
    $run.Process.Dispose()
    $pilot.Run = $null
    $send.Enabled = $status.Enabled = $work.Enabled = $inputBox.Enabled = $true
    $null = $inputBox.Focus()
})

$form.Add_FormClosing({
    param($sender, $eventArgs)
    if ($pilot.Run) { $eventArgs.Cancel = $true }
})

try {
    $root = Assert-LocalPilotPath $InstallPath
    foreach ($name in 'WorkstationMaiwPilotConfig.ps1', 'WorkstationMaiwOwnerApproval.ps1', 'Invoke-MaiwTask.ps1') {
        $file = Assert-LocalPilotPath (Join-Path $root $name)
        if (-not [IO.File]::Exists($file)) { throw 'PILOT_INSTALL_MISSING' }
    }
    . (Join-Path $root 'WorkstationMaiwPilotConfig.ps1')
    . (Join-Path $root 'WorkstationMaiwOwnerApproval.ps1')
    $config = Read-PilotConfiguration
    Assert-PilotOwner $config
    $pilot.CliPath = Join-Path $root 'Invoke-MaiwTask.ps1'
    $pilot.Config = $config
    Add-MaiwProgress "Dự án $($config.ProjectRef) • Chỉ dùng dữ liệu giả lập."
    Add-MaiwProgress 'Gửi nội dung thử, Chạy giả lập hoặc Xem trạng thái theo TaskId.'
} catch {
    $send.Enabled = $status.Enabled = $work.Enabled = $inputBox.Enabled = $false
    Add-MaiwUiError $_.Exception.Message
}

if ($MyInvocation.InvocationName -ne '.') {
    try { $null = $form.ShowDialog() }
    finally {
        $timer.Dispose()
        $form.Dispose()
    }
}
