# Offline tests for the exact GUI helper functions, without loading WinForms,
# credentials or a tunnel client. Run with PowerShell 5.1 (Windows) or 7.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$tokens = $null
$parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'Dot-Files.ps1'), [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw ($parseErrors | Out-String) }
$names = @('Get-LogTail', 'Get-HealthMetricsUri', 'New-HealthClient', 'Reset-HealthProbe', 'Start-HealthProbe', 'Get-HealthState', 'Receive-HealthProbe')
foreach ($name in $names) {
    $definition = $ast.Find({ param($node)
        $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
    }, $true)
    if (!$definition) { throw "Missing helper: $name" }
    . ([scriptblock]::Create($definition.Extent.Text))
}
$script:passed = 0
function Assert-True([bool]$condition, [string]$message) {
    if (!$condition) { throw "FAIL: $message" }
    $script:passed++
    Write-Output "PASS: $message"
}
# Stub only the visual target; the HTTP and file helpers below are real.
$script:status = ''
function Set-Status($message, $tone) { $script:status = "$tone" }
$script:healthClient = $null
$script:healthUri = $null
$script:healthProbe = $null
$script:healthUrlFile = $null
$script:healthGeneration = [long]0
$script:connected = $false
$script:worker = [pscustomobject]@{ HasExited = $false }
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('dot-health-fixture-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($fixture)
$listener = $null
$peer = $null
function Wait-Completed($task) {
    $until = [Diagnostics.Stopwatch]::StartNew()
    while (!$task.IsCompleted -and $until.ElapsedMilliseconds -lt 5000) { Start-Sleep -Milliseconds 20 }
    if (!$task.IsCompleted) { throw 'Fixture task timed out.' }
}
function New-LocalRequest {
    Start-HealthProbe
    if (!$script:healthProbe) { throw 'Probe was not started.' }
    $socket = $listener.AcceptTcpClientAsync()
    Wait-Completed $socket
    return $socket.GetAwaiter().GetResult()
}
function Write-MockResponse($socket, [string]$body, [string]$statusLine = '200 OK', [string]$extra = '') {
    $data = [Text.Encoding]::UTF8.GetBytes($body)
    $header = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 $statusLine`r`nContent-Length: $($data.Length)`r`nContent-Type: text/plain; charset=UTF-8`r`nConnection: close`r`n$extra`r`n")
    $stream = $socket.GetStream()
    $stream.Write($header, 0, $header.Length)
    $stream.Write($data, 0, $data.Length)
    $stream.Flush()
}
try {
    $logFile = Join-Path $fixture 'log.txt'
    [IO.File]::WriteAllLines($logFile, [string[]](1..40 | ForEach-Object { "line-$_" }))
    $tail = @(Get-LogTail $logFile)
    Assert-True ($tail.Count -eq 20 -and $tail[0] -eq 'line-21' -and $tail[19] -eq 'line-40') 'last 20 short lines'
    [IO.File]::WriteAllText($logFile, ('x' * 200000) + "`nlast-message`n")
    $tail = @(Get-LogTail $logFile)
    Assert-True (($tail -join '').Length -le 65536 -and $tail[-1] -eq 'last-message') 'large line tail is bounded'
    [IO.File]::WriteAllText($logFile, "一行`r`n末行", [Text.Encoding]::Unicode)
    $tail = @(Get-LogTail $logFile)
    Assert-True ($tail.Count -eq 2 -and $tail[-1] -eq '末行') 'UTF-16 BOM decoding'

    $urlFile = Join-Path $fixture 'listener.url'
    [IO.File]::WriteAllText($urlFile, 'http://127.0.0.1:17888/')
    Assert-True ((Get-HealthMetricsUri $urlFile).AbsoluteUri -eq 'http://127.0.0.1:17888/metrics') 'valid loopback URI'
    foreach ($invalid in @('http://127.0.0.1:0', 'http://127.0.0.1:65536','https://127.0.0.1:17888','http://localhost:17888','http://192.0.2.1:80','http://127.0.0.1:17888/other','http://127.0.0.1:17888/?q=1','http://user@127.0.0.1:17888',('x'*300))) {
        [IO.File]::WriteAllText($urlFile, $invalid)
        Assert-True ($null -eq (Get-HealthMetricsUri $urlFile)) 'reject invalid listener origin'
    }
    Assert-True ((Get-HealthState "commands_poll_last_successful_timestamp_seconds 911" 1000) -eq 'connected') '89s is connected'
    Assert-True ((Get-HealthState "commands_poll_last_successful_timestamp_seconds 910" 1000) -eq 'waiting') '90s is not connected'
    Assert-True ((Get-HealthState 'http_response_status_code="403",http_route="/v1/poll"' 1000) -eq 'auth') 'poll auth marker'
    Assert-True ((Get-HealthState 'commands_poll_last_successful_timestamp_seconds invalid' 1000) -eq 'waiting') 'malformed timestamp'

    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    $port = $listener.LocalEndpoint.Port
    $script:healthUrlFile = $urlFile
    [IO.File]::WriteAllText($urlFile, "http://127.0.0.1:$port")
    $script:healthClient = New-HealthClient
    $peer = New-LocalRequest
    $pending = $script:healthProbe.Task
    Receive-HealthProbe
    Assert-True (!$pending.IsCompleted -and $script:status -eq '') 'UI receive returns while request is pending'
    Start-HealthProbe
    Assert-True ([object]::ReferenceEquals($pending, $script:healthProbe.Task)) 'single request in flight'
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    Write-MockResponse $peer "commands_poll_last_successful_timestamp_seconds $now`n"
    Wait-Completed $pending
    Receive-HealthProbe
    Assert-True ($script:connected -and $script:status -eq 'success' -and !$script:healthProbe) 'real loopback metrics update connected state'
    $peer.Dispose(); $peer = $null

    $peer = New-LocalRequest
    $pending = $script:healthProbe.Task
    Write-MockResponse $peer "commands_poll_last_successful_timestamp_seconds $now`n"
    Wait-Completed $pending
    Reset-HealthProbe
    $script:status = 'waiting'
    $script:connected = $false
    Receive-HealthProbe
    Assert-True (!$script:connected -and $script:status -eq 'waiting' -and !$script:healthProbe) 'old completed response cannot restore connected after reset'
    Assert-True (!(Test-Path -LiteralPath $urlFile)) 'per-run URL file removed on reset'
    $peer.Dispose(); $peer = $null

    $script:healthUrlFile = $urlFile
    [IO.File]::WriteAllText($urlFile, "http://127.0.0.1:$port")
    $peer = New-LocalRequest
    $pending = $script:healthProbe.Task
    Reset-HealthProbe
    Wait-Completed $pending
    Receive-HealthProbe
    Assert-True ($pending.IsCanceled -or $pending.IsFaulted) 'cancel in-flight request during reset'
    Assert-True (!$script:healthProbe -and !$script:connected) 'canceled probe drained'
    $peer.Dispose(); $peer = $null

    $script:healthUrlFile = $urlFile
    [IO.File]::WriteAllText($urlFile, "http://127.0.0.1:$port")
    $peer = New-LocalRequest
    $pending = $script:healthProbe.Task
    Wait-Completed $pending
    Receive-HealthProbe
    Assert-True (($pending.IsCanceled -or $pending.IsFaulted) -and !$script:healthProbe) 'silent loopback request times out and drains'
        $peer.Dispose(); $peer = $null

    # A local HTTP redirect must not trigger another connection or become healthy.
    $script:status = 'waiting'
    $peer = New-LocalRequest
    $pending = $script:healthProbe.Task
    Write-MockResponse $peer '' '302 Found' "Location: http://127.0.0.1:$port/other`r`n"
    Wait-Completed $pending
    Receive-HealthProbe
    Assert-True (!$listener.Pending() -and $script:status -eq 'waiting') 'health client follows no redirects'
    $peer.Dispose(); $peer = $null

    $peer = New-LocalRequest
    $pending = $script:healthProbe.Task
    # Announce a body above the buffer limit; no need to transmit that body.
    $header = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Length: 1048577`r`nConnection: close`r`n`r`n")
    $peer.GetStream().Write($header, 0, $header.Length)
    Wait-Completed $pending
    Receive-HealthProbe
    Assert-True ($pending.IsFaulted -and !$script:healthProbe -and $script:status -eq 'waiting') 'oversized health body rejected and task drains'
    Write-Output "Total: $script:passed passed."
} finally {
    if ($peer) { $peer.Dispose() }
    if ($listener) { $listener.Stop() }
    if ($script:healthClient) { $script:healthClient.Dispose() }
    [IO.Directory]::Delete($fixture, $true)
}
