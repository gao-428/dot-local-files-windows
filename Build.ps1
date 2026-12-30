[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$npm = Get-Command npm.cmd -ErrorAction SilentlyContinue
if (!$npm) { throw 'Install Node.js 24 LTS with npm on PATH before building.' }
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (!(Test-Path -LiteralPath $compiler -PathType Leaf)) { throw 'The 64-bit .NET Framework C# compiler is required.' }
Add-Type -AssemblyName System.IO.Compression.FileSystem

$cache = Join-Path $PSScriptRoot '.build-cache'
$dist = Join-Path $PSScriptRoot 'dist'
[void][IO.Directory]::CreateDirectory($cache)
[void][IO.Directory]::CreateDirectory($dist)

function Get-VerifiedDownload($name, $url, $sha256) {
    $path = Join-Path $cache $name
    if ((Test-Path -LiteralPath $path -PathType Leaf) -and (Get-FileHash -LiteralPath $path).Hash -eq $sha256) {
        return $path
    }
    $temporary = Join-Path $cache ([guid]::NewGuid().ToString('N') + '.download')
    try {
        Write-Host "Downloading $name"
        & curl.exe --fail --silent --show-error --location --retry 2 --max-time 180 --output $temporary $url
        if ($LASTEXITCODE -ne 0) { throw "Download failed for $name." }
        if ((Get-FileHash -LiteralPath $temporary).Hash -ne $sha256) { throw "SHA-256 mismatch for $name." }
        Move-Item -LiteralPath $temporary -Destination $path -Force
        return $path
    } finally {
        if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary }
    }
}

$node = Get-VerifiedDownload 'node-v24.16.0-win-x64.exe' `
    'https://nodejs.org/download/release/v24.16.0/win-x64/node.exe' `
    'b3094d0b49f9ad602262a9921551737bb97637c05dd357a06ae98188d7290aa3'
$nodeLicense = Get-VerifiedDownload 'node-v24.16.0-LICENSE.txt' `
    'https://raw.githubusercontent.com/nodejs/node/v24.16.0/LICENSE' `
    '4573185d56580da2b890ba34a85a409257640f1c5632eade4300137266194d18'
$tunnel = Get-VerifiedDownload 'tunnel-client-v0.0.21-windows-amd64.zip' `
    'https://github.com/openai/tunnel-client/releases/download/v0.0.21/tunnel-client-v0.0.21-windows-amd64.zip' `
    '2faf80ae62b58485fcef534cd3f78cd8b82e71cb04d14c2a5c73dbb4eb6c575a'

$build = Join-Path $cache ([guid]::NewGuid().ToString('N'))
$stage = Join-Path $build 'payload'
[void][IO.Directory]::CreateDirectory($stage)
try {
    $sourceFiles = 'Dot-Files.ps1', 'Connect-Dot.ps1', 'ConnectionSettings.ps1', 'start.mjs', 'Guide.html', 'package.json', 'package-lock.json'
    foreach ($name in $sourceFiles) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $stage
    }
    & $npm.Source ci --prefix $stage --cache (Join-Path $cache 'npm') --ignore-scripts --no-audit --no-fund
    if ($LASTEXITCODE -ne 0) { throw 'npm ci failed.' }

    Copy-Item -LiteralPath $node -Destination (Join-Path $stage 'node.exe')
    Copy-Item -LiteralPath $nodeLicense -Destination (Join-Path $stage 'node-LICENSE.txt')
    $tunnelFiles = [ordered]@{
        'tunnel-client.exe' = 'tunnel-client.exe'
        'LICENSE' = 'tunnel-client-LICENSE.txt'
        'NOTICE' = 'tunnel-client-NOTICE.txt'
        'tunnel-client-v0.0.21-windows-amd64-licenses.txt' = 'tunnel-client-v0.0.21-windows-amd64-licenses.txt'
    }
    $archive = [IO.Compression.ZipFile]::OpenRead($tunnel)
    try {
        foreach ($name in $tunnelFiles.Keys) {
            $entry = $archive.GetEntry($name)
            if (!$entry) { throw "Tunnel client archive is missing $name." }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $stage $tunnelFiles[$name]))
        }
    } finally {
        $archive.Dispose()
    }

    # Run isolated compatibility checks using the exact staged Node binary and
    # dependency tree. No real settings, credentials or tunnel are needed.
    & (Join-Path $stage 'node.exe') (Join-Path $PSScriptRoot 'tests\offline-smoke.mjs') $stage --client-roots
    if ($LASTEXITCODE -ne 0) { throw 'Offline MCP compatibility test failed.' }
    $powerShell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    & $powerShell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'tests\Test-ConnectionSettings.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'Connection settings test failed.' }
    & $powerShell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'tests\arch\Test-ControlPlane.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'Connection control plane test failed.' }

    $payload = Join-Path $build 'payload.zip'
    [IO.Compression.ZipFile]::CreateFromDirectory($stage, $payload, [IO.Compression.CompressionLevel]::Optimal, $false)
    $filename = 'Dot-Local-Files-Windows-x64-candidate.exe'
    $temporaryExe = Join-Path $build $filename
    $launcher = Join-Path $PSScriptRoot 'DotExeLauncher.cs'
    & $compiler /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 `
        /reference:System.IO.Compression.dll /reference:System.IO.Compression.FileSystem.dll /reference:System.Windows.Forms.dll `
        "/resource:$payload,DotPayload" "/out:$temporaryExe" $launcher
    if ($LASTEXITCODE -ne 0) { throw 'C# launcher compilation failed.' }

    $test = Start-Process -FilePath $temporaryExe -ArgumentList '--self-test' -WindowStyle Hidden -Wait -PassThru
    if ($test.ExitCode -ne 0) { throw "Packaged GUI smoke test failed with exit code $($test.ExitCode)." }
    $output = Join-Path $dist $filename
    Move-Item -LiteralPath $temporaryExe -Destination $output -Force
    $hash = (Get-FileHash -LiteralPath $output -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText(($output + '.sha256'), "$hash  $filename" + [Environment]::NewLine, [Text.Encoding]::ASCII)
    Write-Host "Built and tested $output"
    Write-Host "SHA-256: $hash"
} finally {
    $resolved = (Resolve-Path -LiteralPath $build).Path
    $cacheRoot = (Resolve-Path -LiteralPath $cache).Path + [IO.Path]::DirectorySeparatorChar
    if ($resolved.StartsWith($cacheRoot, [StringComparison]::OrdinalIgnoreCase)) {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
