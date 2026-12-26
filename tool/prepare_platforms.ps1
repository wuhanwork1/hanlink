<#
.SYNOPSIS
    Generate and patch HanLink Android / Windows / macOS platform projects.

.DESCRIPTION
    Runs `flutter create` in a temporary folder using your installed Flutter SDK,
    copies only android / windows / macos folders back (never touches lib/ or pubspec.yaml),
    then applies permissions, MainActivity.kt, ATS, sandbox, window title and icon patches.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\tool\prepare_platforms.ps1
#>
param(
    [string]$Platforms = 'android,windows,macos',
    [switch]$SkipCreate,
    [switch]$SkipPubGet,
    [string]$FlutterBat = ''
)

$ErrorActionPreference = 'Stop'
$toolDir = $PSScriptRoot
$projectRoot = (Resolve-Path (Join-Path $toolDir '..')).Path

. (Join-Path $toolDir 'lib_platform_patch.ps1')

function Resolve-Flutter {
    if ($FlutterBat -and (Test-Path -LiteralPath $FlutterBat)) { return (Resolve-Path $FlutterBat).Path }
    $cmd = Get-Command 'flutter' -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $cmdBat = Get-Command 'flutter.bat' -ErrorAction SilentlyContinue
    if ($cmdBat) { return $cmdBat.Source }
    throw 'flutter command not found in PATH. Install Flutter SDK or pass -FlutterBat <path to flutter.bat>.'
}

if (-not $SkipCreate) {
    $flutterExe = Resolve-Flutter
    $tmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('hanlink_create_' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $tmpRoot | Out-Null
    try {
        Write-Host "Generating platform templates ($Platforms) in temp dir..." -ForegroundColor Yellow
        & $flutterExe create --project-name hanlink --org io.hanlink --platforms $Platforms --no-pub $tmpRoot
        if ($LASTEXITCODE -ne 0) { throw "flutter create failed with exit code $LASTEXITCODE" }

        foreach ($raw in $Platforms.Split(',')) {
            $p = $raw.Trim()
            if ($p -eq '') { continue }
            if ($p -notin @('android', 'windows', 'macos', 'linux', 'ios', 'web')) { continue }
            $src = Join-Path $tmpRoot $p
            $dst = Join-Path $projectRoot $p
            if (-not $dst.StartsWith($projectRoot)) { throw 'Unsafe destination path' }
            if (Test-Path -LiteralPath $src) {
                if (Test-Path -LiteralPath $dst) { Remove-Item -LiteralPath $dst -Recurse -Force }
                Copy-Item -LiteralPath $src -Destination $dst -Recurse -Force
                Write-Host "Updated platform folder: $p" -ForegroundColor Green
            }
        }
    } finally {
        if (Test-Path -LiteralPath $tmpRoot) { Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Write-Host 'Applying HanLink platform patches...' -ForegroundColor Yellow
Repair-HanLinkPlatform -ProjectRoot $projectRoot
Write-Host 'Platform patches applied successfully.' -ForegroundColor Green

if (-not $SkipPubGet) {
    $flutterExe = Resolve-Flutter
    Push-Location $projectRoot
    try {
        & $flutterExe pub get
        if ($LASTEXITCODE -ne 0) { Write-Warning 'flutter pub get returned non-zero' }
    } finally {
        Pop-Location
    }
}
