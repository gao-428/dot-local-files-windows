param([switch]$SmokeTest, [string]$PreviewPath)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$settingsDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Codex\Dot-Local-Files-Windows'
. (Join-Path $PSScriptRoot 'ConnectionSettings.ps1')
$script:worker = $null
$script:healthUrlFile = $null
$script:healthUri = $null
$script:healthGeneration = [long]0
$script:healthProbe = $null
$script:healthClient = $null
$script:stdout = $null
$script:stderr = $null
$script:statusTone = $null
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

# Read at most a 64 KiB tail (plus the BOM check), even if a single line is huge.
# Match Windows PowerShell's default text encoding when no BOM is present.
function Get-LogTail([string]$file) {
    if (!$file) { return }
    $stream = $null
    try {
        $share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
        $stream = [IO.File]::Open($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, $share)
        $length = $stream.Length
        $head = New-Object byte[] 3
        $count = $stream.Read($head, 0, $head.Length)
        $encoding = [Text.Encoding]::Default
        $bomLength = 0
        if ($count -ge 3 -and $head[0] -eq 239 -and $head[1] -eq 187 -and $head[2] -eq 191) {
            $encoding = [Text.Encoding]::UTF8; $bomLength = 3
        } elseif ($count -ge 2 -and $head[0] -eq 255 -and $head[1] -eq 254) {
            $encoding = [Text.Encoding]::Unicode; $bomLength = 2
        } elseif ($count -ge 2 -and $head[0] -eq 254 -and $head[1] -eq 255) {
            $encoding = [Text.Encoding]::BigEndianUnicode; $bomLength = 2
        }
        $offset = [Math]::Max([long]$bomLength, $length - 65536)
        # Preserve the alignment of UTF-16 code units.
        if ($bomLength -eq 2 -and ($offset % 2)) { $offset++ }
        [void]$stream.Seek($offset, [IO.SeekOrigin]::Begin)
        $buffer = New-Object byte[] ([int][Math]::Max(0, $length - $offset))
        $read = 0
        while ($read -lt $buffer.Length) {
            $n = $stream.Read($buffer, $read, $buffer.Length - $read)
            if (!$n) { break }
            $read += $n
        }
        $content = $encoding.GetString($buffer, 0, $read)
        $lines = $content.TrimEnd([char]13, [char]10) -split '\r?\n'
        # The beginning may be a partial line or multibyte character.
        if ($offset -gt $bomLength -and $lines.Count -gt 1) { $lines = @($lines | Select-Object -Skip 1) }
        $lines | Select-Object -Last 20
    } catch {
        # The child may be launching or rotating its log. Try again next refresh.
    } finally {
        if ($stream) { $stream.Dispose() }
    }
}

function Update-ConnectionLog {
    $lines = @(Get-LogTail $script:stdout) + @(Get-LogTail $script:stderr)
    $latest = $lines -join [Environment]::NewLine
    if ($log.Text -cne $latest) {
        $log.Text = $latest
        $log.SelectionStart = $log.TextLength
        $log.ScrollToCaret()
    }
}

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

$logToggle.Add_LinkClicked({
    if (!$script:logsExpanded -and $script:worker) { Update-ConnectionLog }
    Set-LogsExpanded (!$script:logsExpanded)
})

function Set-Status($message, $tone = 'neutral') {
    $newText = "●  $message"
    if ($status.Text -ceq $newText -and $script:statusTone -ceq $tone) { return }
    $status.Text = $newText
    $colors = switch ($tone) {
        'success' { '#D6EEE4', '#17634E' }
        'error' { '#F6DAE2', '#852E48' }
        'waiting' { '#E1D4F7', '#543191' }
        default { '#E3D9F2', '#514465' }
    }
    $status.BackColor = Color $colors[0]
    $status.ForeColor = Color $colors[1]
    $script:statusTone = $tone
    if (!$status.Region) { Set-Rounded $status 10 }
    if ($tone -eq 'error') {
        if ($script:worker) { Update-ConnectionLog }
        Set-LogsExpanded $true
    }
}

$status.Add_SizeChanged({ Set-Rounded $status 10 })
Set-Status '未连接'

# The tunnel client binds port 0 itself and writes a private per-attempt URL.
# Only accept an explicit HTTP loopback origin; never follow a remote URL.
function Get-HealthMetricsUri([string]$file) {
    if (!$file) { return }
    $stream = $null
    try {
        $stream = [IO.File]::Open($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        if ($stream.Length -le 0 -or $stream.Length -gt 256) { return }
        $buffer = New-Object byte[] 257
        $count = $stream.Read($buffer, 0, $buffer.Length)
        if ($count -gt 256) { return }
        $url = [Text.Encoding]::UTF8.GetString($buffer, 0, $count).Trim()
        if ($url -cnotmatch '^http://127\.0\.0\.1:([1-9][0-9]{0,4})/?$') { return }
        if ([int]$Matches[1] -gt 65535) { return }
        return [uri]($url.TrimEnd('/') + '/metrics')
    } catch {
        # The tunnel may not yet have published its listener address.
    } finally {
        if ($stream) { $stream.Dispose() }
    }
}

function New-HealthClient {
    Add-Type -AssemblyName System.Net.Http
    $handler = [Net.Http.HttpClientHandler]::new()
    $handler.UseProxy = $false
    $handler.AllowAutoRedirect = $false
    $handler.UseCookies = $false
    $client = [Net.Http.HttpClient]::new($handler, $true)
    $client.Timeout = [TimeSpan]::FromSeconds(1)
    $client.MaxResponseContentBufferSize = 1048576
    return $client
}

function Reset-HealthProbe {
    $script:healthGeneration++
    if ($script:healthProbe) { $script:healthProbe.Cancel.Cancel() }
    $script:healthUri = $null
    if ($script:healthUrlFile) {
        Remove-Item -LiteralPath $script:healthUrlFile -ErrorAction SilentlyContinue
    }
    $script:healthUrlFile = $null
}

function Start-HealthProbe {
    if ($script:healthProbe) { return } # at most one in flight, including canceled old work
    if (!$script:healthUri) { $script:healthUri = Get-HealthMetricsUri $script:healthUrlFile }
    if (!$script:healthUri) { return }
    $cancel = [Threading.CancellationTokenSource]::new()
    try {
        $task = $script:healthClient.GetAsync($script:healthUri, $cancel.Token)
        $script:healthProbe = @{ Generation = $script:healthGeneration; Task = $task; Cancel = $cancel }
    } catch {
        $cancel.Dispose()
        if ($script:connected) { Set-Status '连接中断，正在重试…' 'waiting' }
    }
}

function Get-HealthState([string]$metrics, [long]$now) {
    if ($metrics -match '(?m)^commands_poll_last_successful_timestamp_seconds\S* (\S+)') {
        $last = [double]0
        if ([double]::TryParse($Matches[1], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$last)) {
            $age = $now - $last
            if ($last -gt 0 -and $age -lt 90) { return 'connected' }
        }
    }
    if ($metrics -match 'http_response_status_code="(401|403)"[^\r\n]*http_route="[^"]+/poll"') {
        return 'auth'
    }
    return 'waiting'
}

function Receive-HealthProbe {
    $probe = $script:healthProbe
    if (!$probe -or !$probe.Task.IsCompleted) { return }
    $script:healthProbe = $null
    $metrics = ''
    $response = $null
    try {
        # GetAsync completes only after buffering the bounded response body.
        # The response is therefore not waiting on the network on the UI thread.
        $response = $probe.Task.GetAwaiter().GetResult()
        if ($response.IsSuccessStatusCode) {
            $textTask = $response.Content.ReadAsStringAsync()
            if ($textTask.IsCompleted) { $metrics = $textTask.GetAwaiter().GetResult() }
        }
    } catch {
    } finally {
        if ($response) { $response.Dispose() }
        $probe.Cancel.Dispose()
    }
    if (!$script:worker -or $probe.Generation -ne $script:healthGeneration -or $script:worker.HasExited) { return }
    switch (Get-HealthState $metrics ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())) {
        'connected' {
            $script:connected = $true
            Set-Status '已连接云端' 'success'
        }
        'auth' { Set-Status '密钥认证失败' 'error' }
        'waiting' {
            if ($script:connected) { Set-Status '连接中断，正在重试…' 'waiting' }
        }
    }
}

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
        $saved = Read-DotSettings -Directory $settingsDir
        if (!$saved -or !$saved.EncryptedKey) { throw '首次连接需要输入运行密钥。' }
        $encrypted = $saved.EncryptedKey
    }
    Write-DotSettings -Directory $settingsDir -Folder $folder.Text -TunnelId $id -EncryptedKey $encrypted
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
    if ($script:worker) {
        Update-ConnectionLog
        $script:worker.Dispose()
    }
    $script:worker = $null
    Reset-HealthProbe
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
        if (!$script:healthClient) { $script:healthClient = New-HealthClient }
        Reset-HealthProbe
        $script:healthUrlFile = Join-Path $settingsDir ('health-' + [guid]::NewGuid().ToString('N') + '.url')
        $script:stdout = Join-Path $settingsDir 'connection-out.log'
        $script:stderr = Join-Path $settingsDir 'connection-error.log'
        $workerPath = Join-Path $PSScriptRoot 'Connect-Dot.ps1'
        $arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -HealthUrlFile "{1}"' -f $workerPath, $script:healthUrlFile
        $script:worker = Start-Process powershell.exe -ArgumentList $arguments -WindowStyle Hidden -RedirectStandardOutput $script:stdout -RedirectStandardError $script:stderr -PassThru
        Set-Status '正在连接…' 'waiting'
        $log.Clear()
        Set-Running $true
    } catch {
        if (!$script:worker) { Reset-HealthProbe }
        Set-Status '启动失败' 'error'; $log.Text = $_.Exception.Message
    }
})
$disconnect.Add_Click({ try { Stop-Connection } catch { $log.Text = $_.Exception.Message } })
$form.Add_FormClosing({
    param($sender, $eventArgs)
    try { Stop-Connection } catch { $eventArgs.Cancel = $true; $log.Text = $_.Exception.Message }
})

$timer = New-Object Windows.Forms.Timer
$timer.Interval = 1500
# Fast completion polling is active only while asynchronous work is pending.
$completionTimer = New-Object Windows.Forms.Timer
$completionTimer.Interval = 100
$completionTimer.Add_Tick({
    Receive-HealthProbe
    if (!$script:healthProbe) { $completionTimer.Stop() }
})
$timer.Add_Tick({
    if (!$script:worker) { return }
    if ($script:worker.HasExited) {
        Stop-Connection
        Set-Status '连接已停止' 'error'
        return
    }
    if ($script:logsExpanded) { Update-ConnectionLog }
    Start-HealthProbe
    if ($script:healthProbe) { $completionTimer.Start() }
})

if (!$SmokeTest) {
    $created = $false
    $mutex = [Threading.Mutex]::new($false, 'Local\Codex-Dot-Local-Files-Windows', [ref]$created)
    if (!$created) {
        [void][Windows.Forms.MessageBox]::Show('连接窗口已打开。', 'Dot 本地文件连接')
        $mutex.Dispose()
        return
    }
    try {
        $saved = Read-DotSettings -Directory $settingsDir
        if ($saved) {
            $folder.Text = $saved.Folder
            $tunnel.Text = $saved.TunnelId
        }
    } catch {
        $log.Text = '无法读取配置，请重新选择文件夹并输入隧道 ID 和密钥。'
        Set-Status '配置读取失败' 'error'
    }
    try {
        $timer.Start()
        [void]$form.ShowDialog()
    } finally {
        $timer.Dispose()
        $completionTimer.Dispose()
        if ($script:healthClient) { $script:healthClient.Dispose() }
        Receive-HealthProbe
        $form.Dispose()
        $mutex.Dispose()
    }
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
    $completionTimer.Dispose()
    $form.Dispose()
    Write-Output 'WinForms controls initialized.'
}
