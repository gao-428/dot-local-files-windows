# Dot local connection settings, compatible with Windows PowerShell 5.1.
# Store folder, tunnel ID and the existing DPAPI ciphertext together. Never
# replace legacy files during migration; old executables can still use them.
function Read-DotSettings {
    param([Parameter(Mandatory=$true)][string]$Directory)
    $snapshot = Join-Path $Directory 'connection-v2.json'
    if (Test-Path -LiteralPath $snapshot) {
        try {
            $saved = [IO.File]::ReadAllText($snapshot) | ConvertFrom-Json -ErrorAction Stop
            if ($saved.SchemaVersion -ne 2 -or
                $saved.Folder -isnot [string] -or !$saved.Folder -or
                $saved.TunnelId -isnot [string] -or !$saved.TunnelId -or
                $saved.EncryptedKey -isnot [string] -or !$saved.EncryptedKey) {
                throw 'Invalid connection settings.'
            }
            return $saved
        } catch {
            # Do not resurrect a stale legacy folder or key after a failed load.
            throw 'Cannot read the saved connection snapshot. Enter folder, tunnel ID and key again.'
        }
    }

    $legacySettings = Join-Path $Directory 'connection.json'
    $legacyFolder = Join-Path $Directory 'folder.txt'
    if (!(Test-Path -LiteralPath $legacySettings) -and !(Test-Path -LiteralPath $legacyFolder)) {
        return $null
    }
    $saved = $null
    if (Test-Path -LiteralPath $legacySettings) {
        try { $saved = [IO.File]::ReadAllText($legacySettings) | ConvertFrom-Json -ErrorAction Stop }
        catch { throw 'Cannot read the legacy connection settings. Enter the settings again.' }
    }
    $oldFolder = ''
    if (Test-Path -LiteralPath $legacyFolder) { $oldFolder = [IO.File]::ReadAllText($legacyFolder) }
    return [pscustomobject]@{
        SchemaVersion = 1
        Folder = $oldFolder
        TunnelId = [string]$saved.TunnelId
        EncryptedKey = [string]$saved.EncryptedKey
    }
}

function Write-DotSettings {
    param(
        [Parameter(Mandatory=$true)][string]$Directory,
        [Parameter(Mandatory=$true)][string]$Folder,
        [Parameter(Mandatory=$true)][string]$TunnelId,
        [Parameter(Mandatory=$true)][string]$EncryptedKey
    )
    [void][IO.Directory]::CreateDirectory($Directory)
    $snapshot = Join-Path $Directory 'connection-v2.json'
    $temporary = Join-Path $Directory ('connection-' + [guid]::NewGuid().ToString('N') + '.tmp')
    $json = @{ SchemaVersion = 2; Folder = $Folder; TunnelId = $TunnelId; EncryptedKey = $EncryptedKey } | ConvertTo-Json -Compress
    try {
        [IO.File]::WriteAllText($temporary, $json, [Text.UTF8Encoding]::new($false))
        # Same-directory, atomic replacement. If it fails, do not truncate or
        # fall back to writing the destination in place.
        if (Test-Path -LiteralPath $snapshot) {
            [IO.File]::Replace($temporary, $snapshot, [NullString]::Value)
        } else {
            [IO.File]::Move($temporary, $snapshot)
        }
    } finally {
        if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
    }
}
