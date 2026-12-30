param([int]$HealthPort = 18766, [string]$HealthUrlFile)

$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$client = Join-Path $PSScriptRoot 'tunnel-client.exe'
$env:Path = "$PSScriptRoot;$env:Path"
$settingsDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Codex\Dot-Local-Files-Windows'
. (Join-Path $PSScriptRoot 'ConnectionSettings.ps1')
# One saved configuration snapshot per worker, reused by every MCP child.
$settings = Read-DotSettings -Directory $settingsDir
if (!$settings -or !$settings.Folder) { throw 'Select a folder first.' }
$folder = $settings.Folder
if (!(Test-Path -LiteralPath $folder -PathType Container)) { throw 'Use the application to select an existing folder.' }
Write-Host "Selected folder: $folder"
$key = $null
try {
    $tunnel = $settings.TunnelId
    if ($tunnel -notmatch '^tunnel_[a-zA-Z0-9_-]+$') { throw 'Invalid saved tunnel ID.' }
    $key = ConvertTo-SecureString -String $settings.EncryptedKey
    if (!$key.Length) { throw 'Runtime key is required.' }
    $env:CONTROL_PLANE_API_KEY = [Net.NetworkCredential]::new('', $key).Password.Trim()
    if ($env:CONTROL_PLANE_API_KEY -notmatch '^sk-[!-~]+$' -or $env:CONTROL_PLANE_API_KEY -match '\*|\.\.\.') {
        throw 'Paste the full secret key from the creation dialog. A masked key or tunnel ID cannot authenticate.'
    }
    $env:CONTROL_PLANE_TUNNEL_ID = $tunnel
    $env:DOT_LOCAL_FILES_FOLDER = $folder
    Write-Host 'Starting the tunnel. Keep this window open. Press Ctrl+C to stop.'
    $options = @('run', '--mcp.command', 'node.exe start.mjs', '--health.listen-addr', "127.0.0.1:$HealthPort")
    if ($HealthUrlFile) {
        if (![IO.Path]::IsPathRooted($HealthUrlFile)) { throw 'Health URL file must be an absolute path.' }
        $options = @('run', '--mcp.command', 'node.exe start.mjs', '--health.listen-addr', '127.0.0.1:0', '--health.url-file', $HealthUrlFile)
    }
    # Shorten only the first empty poll; keep subsequent polls at the upstream default.
    $options += @('--control-plane.initial-poll-timeout', '5s')
    $network = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
    if ($network.ProxyEnable -and $network.ProxyServer -match '^(127\.0\.0\.1|localhost):\d+$') {
        $options += @('--control-plane.http-proxy', ('http://' + $network.ProxyServer))
        Write-Host 'Using the Windows local proxy for the OpenAI tunnel connection.'
    }
    & $client @options
    exit $LASTEXITCODE
} finally {
    Remove-Item Env:CONTROL_PLANE_API_KEY -ErrorAction SilentlyContinue
    Remove-Item Env:DOT_LOCAL_FILES_FOLDER -ErrorAction SilentlyContinue
    Remove-Item Env:CONTROL_PLANE_TUNNEL_ID -ErrorAction SilentlyContinue
    if ($null -ne $key) { $key.Dispose() }
}
