param([switch]$SmokeTest, [string]$PreviewPath)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$settingsDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Codex\Dot-Local-Files-Windows'
$settingsPath = Join-Path $settingsDir 'connection.json'
$folderPath = Join-Path $settingsDir 'folder.txt'
$script:worker = $null
$script:healthPort = 18766
$script:connected = $false

$form = New-Object Windows.Forms.Form
$form.Text = 'Dot 本地文件连接'
$form.StartPosition = 'CenterScreen'
$form.ClientSize = [Drawing.Size]::new(772, 458)
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.AutoScaleMode = 'Dpi'
$form.Font = [Drawing.Font]::new('Microsoft YaHei UI', 10)

function Color($hex) { [Drawing.ColorTranslator]::FromHtml($hex) }

$white = [Drawing.Color]::White
$ink = Color '#292435'
$muted = Color '#655D73'
$accent = Color '#5E3BB0'
$surface = Color '#F6F3FA'
$form.BackColor = $white

function Add-Control($type, $label, $x, $y, $width, $height, $parent = $form) {
    $control = New-Object "Windows.Forms.$type"
    $control.Text = $label
    $control.SetBounds($x, $y, $width, $height)
    $control.ForeColor = $ink
    [void]$parent.Controls.Add($control)
    return $control
}

function Set-Rounded($control, $radius) {
    $path = [Drawing.Drawing2D.GraphicsPath]::new()
    $size = 2 * $radius
    try {
        $path.AddArc(0, 0, $size, $size, 180, 90)
        $path.AddArc($control.Width - $size, 0, $size, $size, 270, 90)
        $path.AddArc($control.Width - $size, $control.Height - $size, $size, $size, 0, 90)
        $path.AddArc(0, $control.Height - $size, $size, $size, 90, 90)
        $path.CloseFigure()
        $control.Region = [Drawing.Region]::new($path)
    } finally { $path.Dispose() }
}

function Style-Button($button, $background, $foreground, $hover) {
    $button.FlatStyle = 'Flat'
    $button.FlatAppearance.BorderSize = 0
    $button.FlatAppearance.MouseOverBackColor = $hover
    $button.BackColor = $background
    $button.ForeColor = $foreground
    $button.Cursor = [Windows.Forms.Cursors]::Hand
    Set-Rounded $button 9
}

function Add-Field($caption, $x, $y, $width, [bool]$locked = $false) {
    $field = Add-Control Panel '' $x $y $width 38
    $field.BackColor = $surface
    Set-Rounded $field 9
    $input = Add-Control TextBox '' 12 9 ($width - 24) 24 $field
    $input.BorderStyle = 'None'
    $input.BackColor = $surface
    $input.ReadOnly = $locked
    $input.AccessibleName = $caption
    $input.Add_Enter({ param($sender); $sender.BackColor = Color '#EEE7FC'; $sender.Parent.BackColor = $sender.BackColor })
    $input.Add_Leave({ param($sender); $sender.BackColor = $surface; $sender.Parent.BackColor = $surface })
    return $input
}

$rail = Add-Control Panel '' 0 0 224 458
$rail.BackColor = Color '#EEE8F8'
$rail.Anchor = 'Top, Bottom, Left'

$mark = Add-Control Label 'D' 26 29 44 44 $rail
$mark.Font = [Drawing.Font]::new('Segoe UI', 17, [Drawing.FontStyle]::Bold)
$mark.TextAlign = 'MiddleCenter'
$mark.BackColor = Color '#DED0F3'
$mark.ForeColor = $accent
Set-Rounded $mark 11
$title = Add-Control Label '本地文件' 24 92 176 39 $rail
$title.Font = [Drawing.Font]::new('Microsoft YaHei UI', 22, [Drawing.FontStyle]::Bold)
$description = Add-Control Label "用安全隧道让云端 Dot`r`n访问选定目录。" 27 143 165 55 $rail
$description.ForeColor = $muted

$status = Add-Control Label '●  未连接' 26 335 172 35 $rail
$status.TextAlign = 'MiddleCenter'
$status.Anchor = 'Bottom, Left'
$help = Add-Control LinkLabel '使用说明' 28 405 164 24 $rail
$help.Anchor = 'Bottom, Left'
$help.LinkColor = $accent
$help.ActiveLinkColor = $ink
$help.Add_LinkClicked({
    $manual = Join-Path $PSScriptRoot 'Guide.html'
    if (Test-Path -LiteralPath $manual) { [void][Diagnostics.Process]::Start($manual) }
})
$help.Visible = Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Guide.html')

$heading = Add-Control Label '连接设置' 258 28 478 34
$heading.Font = [Drawing.Font]::new('Microsoft YaHei UI', 17, [Drawing.FontStyle]::Bold)
[void](Add-Control Label '工作文件夹' 258 91 478 22)
$folder = Add-Field '工作文件夹' 260 118 358 $true
$folder.TabStop = $false
$choose = Add-Control Button '浏览…' 630 118 106 38
[void](Add-Control Label '隧道 ID' 258 175 478 22)
$tunnel = Add-Field '隧道 ID' 260 202 476
[void](Add-Control Label '运行密钥' 258 259 180 22)
$hint = Add-Control Label '已保存的密钥可留空' 480 259 256 22
$hint.TextAlign = 'TopRight'
$hint.ForeColor = $muted
$keyBox = Add-Field '运行密钥' 260 286 476
$keyBox.UseSystemPasswordChar = $true

$save = Add-Control Button '保存配置' 494 352 102 38
$connect = Add-Control Button '连接' 610 352 126 38
$disconnect = Add-Control Button '断开' 610 352 126 38
foreach ($button in @($choose, $save, $disconnect)) { Style-Button $button $surface $accent (Color '#EDE5F9') }
Style-Button $connect $accent $white (Color '#4F2F99')
$disconnect.Visible = $false
$form.AcceptButton = $connect
$form.ActiveControl = $choose

$logToggle = Add-Control LinkLabel '连接日志  ▾' 260 366 164 24
$logToggle.LinkColor = $accent
$logToggle.ActiveLinkColor = $ink
$log = Add-Control TextBox '' 260 425 476 124
$log.BackColor = $surface
$log.ForeColor = $muted
$log.BorderStyle = 'None'
$log.Multiline = $true
$log.ReadOnly = $true
$log.ScrollBars = 'Vertical'
$log.Visible = $false
$script:logsExpanded = $false
$extraHeight = [int][Math]::Round(116 * $form.DeviceDpi / 96)

function Set-LogsExpanded([bool]$expanded) {
    if ($script:logsExpanded -eq $expanded) { return }
    $script:logsExpanded = $expanded
    $log.Visible = $expanded
    if ($expanded) {
        $form.Height += $extraHeight
        $logToggle.Text = '收起日志  ▴'
    } else {
        $form.Height -= $extraHeight
        $logToggle.Text = '连接日志  ▾'
    }
}

$logToggle.Add_LinkClicked({ Set-LogsExpanded (!$script:logsExpanded) })

function Set-Status($message, $tone = 'neutral') {
    $status.Text = "●  $message"
    $colors = switch ($tone) {
        'success' { '#D6EEE4', '#17634E' }
        'error' { '#F6DAE2', '#852E48' }
        'waiting' { '#E1D4F7', '#543191' }
        default { '#E3D9F2', '#514465' }
    }
    $status.BackColor = Color $colors[0]
    $status.ForeColor = Color $colors[1]
    Set-Rounded $status 10
    if ($tone -eq 'error') { Set-LogsExpanded $true }
}

Set-Status '未连接'

function Save-Settings {
    if (!(Test-Path -LiteralPath $folder.Text -PathType Container)) { throw '请先选择存在的工作文件夹。' }
    $id = $tunnel.Text.Trim()
    if ($id -notmatch '^tunnel_[a-zA-Z0-9_-]+$') { throw '请输入以 tunnel_ 开头的完整隧道 ID。' }
    $secret = $keyBox.Text.Trim()
    if ($secret) {
        if ($secret -notmatch '^sk-[!-~]+$' -or $secret -match '\*|\.\.\.') { throw '请输入完整的运行密钥。' }
        $secure = ConvertTo-SecureString $secret -AsPlainText -Force
        try { $encrypted = ConvertFrom-SecureString $secure } finally { $secure.Dispose() }
    } else {
        if (!(Test-Path -LiteralPath $settingsPath)) { throw '首次连接需要输入运行密钥。' }
        $saved = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json
        $encrypted = $saved.EncryptedKey
        if (!$encrypted) { throw '请输入运行密钥。' }
    }
    [void][IO.Directory]::CreateDirectory($settingsDir)
    @{ TunnelId = $id; EncryptedKey = $encrypted } | ConvertTo-Json | Set-Content -LiteralPath $settingsPath -Encoding UTF8
    [IO.File]::WriteAllText($folderPath, $folder.Text)
    $keyBox.Clear()
}

function Set-Running([bool]$running) {
    foreach ($control in @($choose, $tunnel, $keyBox, $save)) { $control.Enabled = !$running }
    $connect.Visible = !$running
    $disconnect.Visible = $running
    if ($running) {
        $form.AcceptButton = $null
        [void]$disconnect.Focus()
    } else {
        $form.AcceptButton = $connect
        [void]$connect.Focus()
    }
}

function Stop-Connection {
    if ($script:worker -and !$script:worker.HasExited) {
        $killer = Start-Process -FilePath "$env:SystemRoot\System32\taskkill.exe" -ArgumentList "/PID $($script:worker.Id) /T /F" -WindowStyle Hidden -Wait -PassThru
        if ($killer.ExitCode -ne 0 -and !$script:worker.HasExited) { throw '无法关闭连接进程，请重试。' }
    }
    if ($script:worker) { $script:worker.Dispose() }
    $script:worker = $null
    $script:connected = $false
    Set-Running $false
    Set-Status '未连接'
}

$choose.Add_Click({
    $picker = New-Object Windows.Forms.FolderBrowserDialog
    $picker.Description = '选择 Dot 可以读写的文件夹'
    $picker.SelectedPath = $folder.Text
    try {
        if ($picker.ShowDialog($form) -eq 'OK') { $folder.Text = $picker.SelectedPath }
    } finally { $picker.Dispose() }
})
$save.Add_Click({
    try { Save-Settings; Set-Status '配置已保存' } catch { Set-Status '保存失败' 'error'; $log.Text = $_.Exception.Message }
})
$connect.Add_Click({
    try {
        Save-Settings
        $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
        $listener.Start()
        try { $script:healthPort = $listener.LocalEndpoint.Port } finally { $listener.Stop() }
        $script:stdout = Join-Path $settingsDir 'connection-out.log'
        $script:stderr = Join-Path $settingsDir 'connection-error.log'
        $workerPath = Join-Path $PSScriptRoot 'Connect-Dot.ps1'
        $arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -HealthPort {1}' -f $workerPath, $script:healthPort
        $script:worker = Start-Process powershell.exe -ArgumentList $arguments -WindowStyle Hidden -RedirectStandardOutput $script:stdout -RedirectStandardError $script:stderr -PassThru
        Set-Status '正在连接…' 'waiting'
        $log.Clear()
        Set-Running $true
    } catch { Set-Status '启动失败' 'error'; $log.Text = $_.Exception.Message }
})
$disconnect.Add_Click({ try { Stop-Connection } catch { $log.Text = $_.Exception.Message } })
$form.Add_FormClosing({
    param($sender, $eventArgs)
    try { Stop-Connection } catch { $eventArgs.Cancel = $true; $log.Text = $_.Exception.Message }
})

$timer = New-Object Windows.Forms.Timer
$timer.Interval = 1500
$timer.Add_Tick({
    if (!$script:worker) { return }
    $lines = Get-Content -LiteralPath @($script:stdout, $script:stderr) -Tail 20 -ErrorAction SilentlyContinue
    $latestLog = $lines -join [Environment]::NewLine
    if ($log.Text -ne $latestLog) {
        $log.Text = $latestLog
        $log.SelectionStart = $log.TextLength
        $log.ScrollToCaret()
    }
    if ($script:worker.HasExited) {
        Stop-Connection
        Set-Status '连接已停止' 'error'
        return
    }
    try {
        $metrics = Invoke-WebRequest -UseBasicParsing "http://127.0.0.1:$script:healthPort/metrics" -TimeoutSec 1
        if ($metrics.Content -match '(?m)^commands_poll_last_successful_timestamp_seconds\S* (\S+)') {
            $last = [double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture)
            $age = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $last
            if ($last -gt 0 -and $age -lt 90) {
                $script:connected = $true
                Set-Status '已连接云端' 'success'
                return
            }
        }
        if ($metrics.Content -match 'http_response_status_code="(401|403)"[^\r\n]*http_route="[^"]+/poll"') {
            Set-Status '密钥认证失败' 'error'
            return
        }
    } catch {}
    if ($script:connected) { Set-Status '连接中断，正在重试…' 'waiting' }
})

if (!$SmokeTest) {
    $created = $false
    $mutex = [Threading.Mutex]::new($false, 'Local\Codex-Dot-Local-Files-Windows', [ref]$created)
    if (!$created) {
        [void][Windows.Forms.MessageBox]::Show('连接窗口已打开。', 'Dot 本地文件连接')
        $mutex.Dispose()
        return
    }
    if (Test-Path -LiteralPath $folderPath) { $folder.Text = [IO.File]::ReadAllText($folderPath) }
    if (Test-Path -LiteralPath $settingsPath) {
        try { $tunnel.Text = (Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json).TunnelId }
        catch { $log.Text = '无法读取旧配置，请重新输入隧道 ID 和密钥。' }
    }
    $timer.Start()
    try { [void]$form.ShowDialog() } finally { $timer.Dispose(); $form.Dispose(); $mutex.Dispose() }
} else {
    if ($PreviewPath) {
        $folder.Text = 'D:\Projects\Dot Workspace'
        $tunnel.Text = 'tunnel_demo'
        Set-Status '未连接'
        $form.StartPosition = 'Manual'
        $form.Location = [Drawing.Point]::new(-2200, -1800)
        $form.Show()
        [Windows.Forms.Application]::DoEvents()
        $bitmap = [Drawing.Bitmap]::new($form.Width, $form.Height)
        try {
            $form.DrawToBitmap($bitmap, [Drawing.Rectangle]::new(0, 0, $bitmap.Width, $bitmap.Height))
            $bitmap.Save($PreviewPath, [Drawing.Imaging.ImageFormat]::Png)
        } finally { $bitmap.Dispose() }
    }
    $timer.Dispose()
    $form.Dispose()
    Write-Output 'WinForms controls initialized.'
}
