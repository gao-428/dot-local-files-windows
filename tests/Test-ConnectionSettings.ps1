# Run with Windows PowerShell 5.1 or PowerShell 7. No live key/network needed.
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'ConnectionSettings.ps1')
$directory = Join-Path ([IO.Path]::GetTempPath()) ('dot-settings-test-' + [guid]::NewGuid().ToString('N'))
$oldFolder = Join-Path $directory ('old ' + [char]0x6587)
$newFolder = Join-Path $directory ('new ' + [char]0x6863)
$thirdFolder = Join-Path $directory 'third'
function Assert-True([bool]$Condition, [string]$Description) {
    if (!$Condition) { throw "FAILED: $Description" }
    Write-Output "PASS: $Description"
}
try {
    [void][IO.Directory]::CreateDirectory($directory)
    Assert-True ($null -eq (Read-DotSettings $directory)) 'missing initial configuration'
    [IO.File]::WriteAllText((Join-Path $directory 'folder.txt'), $oldFolder)
    $legacyJson = @{ TunnelId = 'tunnel_legacy'; EncryptedKey = 'test-cipher-a' } | ConvertTo-Json
    [IO.File]::WriteAllText((Join-Path $directory 'connection.json'), $legacyJson)
    $legacy = Read-DotSettings $directory
    Assert-True ($legacy.Folder -ceq $oldFolder -and $legacy.TunnelId -ceq 'tunnel_legacy' -and $legacy.EncryptedKey -ceq 'test-cipher-a') 'reads legacy pair'
    Write-DotSettings $directory $newFolder 'tunnel_new' $legacy.EncryptedKey
    $migrated = Read-DotSettings $directory
    Assert-True ($migrated.Folder -ceq $newFolder -and $migrated.TunnelId -ceq 'tunnel_new' -and $migrated.EncryptedKey -ceq 'test-cipher-a' -and $migrated.SchemaVersion -eq 2) 'migration and reused ciphertext'
    Write-DotSettings $directory $thirdFolder 'tunnel_next' 'test-cipher-b'
    $replaced = Read-DotSettings $directory
    Assert-True ($replaced.Folder -ceq $thirdFolder -and $replaced.TunnelId -ceq 'tunnel_next' -and $replaced.EncryptedKey -ceq 'test-cipher-b') 'atomically replaces entire tuple'
    Assert-True (([IO.File]::ReadAllText((Join-Path $directory 'folder.txt')) -ceq $oldFolder) -and ([IO.File]::ReadAllText((Join-Path $directory 'connection.json')) -ceq $legacyJson)) 'legacy files preserved for old clients'
    Assert-True (@(Get-ChildItem -LiteralPath $directory -Filter 'connection-*.tmp').Count -eq 0) 'temporary file cleaned'
    [IO.File]::WriteAllText((Join-Path $directory 'connection-v2.json'), '{')
    $rejected = $false
    try { $null = Read-DotSettings $directory } catch { $rejected = $true }
    Assert-True $rejected 'malformed snapshot fails closed, no fallback to stale legacy folder'
    Write-DotSettings $directory $newFolder 'tunnel_recover' 'test-cipher-c'
    $recovered = Read-DotSettings $directory
    Assert-True ($recovered.TunnelId -ceq 'tunnel_recover' -and $recovered.Folder -ceq $newFolder -and $recovered.EncryptedKey -ceq 'test-cipher-c') 'explicit new settings recover malformed snapshot'
} finally {
    if (Test-Path -LiteralPath $directory) { Remove-Item -LiteralPath $directory -Recurse -Force }
}
