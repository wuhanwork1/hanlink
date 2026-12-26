# HanLink platform patch library (pure ASCII so encoding never breaks PS 5.1)
# Compatible with Windows PowerShell 5.1 and PowerShell 7+ (Windows/macOS/Linux)

function Write-Utf8NoBom {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $enc)
}

function Read-Utf8NoBomText {
    param([Parameter(Mandatory = $true)][string]$Path)
    return ([System.IO.File]::ReadAllText($Path)).TrimStart([char]0xFEFF)
}

function Set-ApplicationAttribute {
    param(
        [Parameter(Mandatory = $true)][string]$XmlText,
        [Parameter(Mandatory = $true)][string]$AttrName,
        [Parameter(Mandatory = $true)][string]$AttrValue
    )
    $m = [regex]::Match($XmlText, '<application\b[^>]*>')
    if (-not $m.Success) { throw "AndroidManifest.xml missing <application>" }
    $tag = $m.Value
    $attrPattern = $AttrName + '="[^"]*"'
    $replacement = $AttrName + '="' + $AttrValue + '"'
    if ($tag -match $attrPattern) {
        $newTag = [regex]::Replace($tag, $attrPattern, $replacement)
    } else {
        $pos = $tag.LastIndexOf('>')
        if ($pos -gt 0 -and $tag[$pos - 1] -eq '/') { $pos-- }
        $newTag = $tag.Insert($pos, ' ' + $replacement)
    }
    return $XmlText.Substring(0, $m.Index) + $newTag + $XmlText.Substring($m.Index + $m.Length)
}

function Add-ManifestPermissionIfMissing {
    param(
        [Parameter(Mandatory = $true)][string]$XmlText,
        [Parameter(Mandatory = $true)][string]$PermissionName
    )
    if ($XmlText.Contains('android:name="' + $PermissionName + '"')) { return $XmlText }
    $m = [regex]::Match($XmlText, '<manifest\b[^>]*>')
    if (-not $m.Success) { throw "AndroidManifest.xml missing <manifest>" }
    $line = "`n    <uses-permission android:name=`"" + $PermissionName + "`" />"
    $pos = $m.Index + $m.Length
    return $XmlText.Substring(0, $pos) + $line + $XmlText.Substring($pos)
}

function Set-PlistKeyBool {
    param(
        [Parameter(Mandatory = $true)][string]$PlistText,
        [Parameter(Mandatory = $true)][string]$Key,
        [Parameter(Mandatory = $true)][string]$Value
    )
    $pattern = '(<key>' + [regex]::Escape($Key) + '</key>\s*)<(true|false)\s*/>'
    if ([regex]::IsMatch($PlistText, $pattern)) {
        return [regex]::Replace($PlistText, $pattern, ('${1}<' + $Value + '/>'))
    }
    $entry = "`n    <key>$Key</key>`n    <$Value/>"
    $idx = $PlistText.LastIndexOf('</dict>')
    if ($idx -lt 0) { throw "plist missing </dict>" }
    return $PlistText.Insert($idx, $entry + "`n")
}

function New-HanLinkIconsIfSupported {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)
    if ($env:OS -ne 'Windows_NT') { return }
    try {
        Add-Type -AssemblyName System.Drawing

        function Draw-LogoBitmap([int]$size) {
            $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $g.Clear([System.Drawing.Color]::Transparent)

            $s = [float]$size
            $radius = $s * 0.26
            $rectF = New-Object System.Drawing.RectangleF(0, 0, $s, $s)
            $d = $radius * 2
            $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
            $gp.AddArc(0, 0, $d, $d, 180, 90)
            $gp.AddArc($s - $d, 0, $d, $d, 270, 90)
            $gp.AddArc($s - $d, $s - $d, $d, $d, 0, 90)
            $gp.AddArc(0, $s - $d, $d, $d, 90, 90)
            $gp.CloseFigure()

            $lg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
                (New-Object System.Drawing.PointF(0, 0)),
                (New-Object System.Drawing.PointF($s, $s)),
                [System.Drawing.Color]::FromArgb(255, 58, 120, 255),
                [System.Drawing.Color]::FromArgb(255, 31, 86, 227)
            )
            $g.FillPath($lg, $gp)

            $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, [float]($s * 0.095))
            $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
            $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
            $g.DrawLine($pen, [float]($s * 0.29), [float]($s * 0.25), [float]($s * 0.29), [float]($s * 0.75))
            $g.DrawLine($pen, [float]($s * 0.71), [float]($s * 0.25), [float]($s * 0.71), [float]($s * 0.75))
            $g.DrawLine($pen, [float]($s * 0.29), [float]($s * 0.5), [float]($s * 0.71), [float]($s * 0.5))

            $g.Dispose()
            $lg.Dispose()
            $pen.Dispose()
            return $bmp
        }

        # Android legacy icons
        $androidRes = Join-Path $ProjectRoot 'android/app/src/main/res'
        if (Test-Path -LiteralPath $androidRes) {
            $sizes = @{ 'mipmap-mdpi' = 48; 'mipmap-hdpi' = 72; 'mipmap-xhdpi' = 96; 'mipmap-xxhdpi' = 144; 'mipmap-xxxhdpi' = 192 }
            foreach ($kv in $sizes.GetEnumerator()) {
                $dir = Join-Path $androidRes $kv.Key
                New-Item -ItemType Directory -Force -Path $dir | Out-Null
                $bmp = Draw-LogoBitmap $kv.Value
                $bmp.Save((Join-Path $dir 'ic_launcher.png'), [System.Drawing.Imaging.ImageFormat]::Png)
                $bmp.Dispose()
            }
        }

        # Windows ICO (PNG-compressed 256x256 frame inside .ico container)
        $icoPath = Join-Path $ProjectRoot 'windows/runner/resources/app_icon.ico'
        if (Test-Path -LiteralPath (Split-Path -Parent $icoPath)) {
            $bmp256 = Draw-LogoBitmap 256
            $ms = New-Object System.IO.MemoryStream
            $bmp256.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
            $pngBytes = $ms.ToArray()
            $bmp256.Dispose()
            $ms.Dispose()

            $outMs = New-Object System.IO.MemoryStream
            $bw = New-Object System.IO.BinaryWriter($outMs)
            $bw.Write([uint16]0)
            $bw.Write([uint16]1)
            $bw.Write([uint16]1)
            $bw.Write([byte]0)
            $bw.Write([byte]0)
            $bw.Write([byte]0)
            $bw.Write([byte]0)
            $bw.Write([uint16]1)
            $bw.Write([uint16]32)
            $bw.Write([uint32]$pngBytes.Length)
            $bw.Write([uint32]22)
            $bw.Write($pngBytes)
            $bw.Flush()
            [System.IO.File]::WriteAllBytes($icoPath, $outMs.ToArray())
            $bw.Dispose()
            $outMs.Dispose()
        }
        Write-Host "Custom HanLink icons generated (Android + Windows)."
    } catch {
        Write-Warning ("Icon generation skipped due to environment: " + $_.Exception.Message)
    }
}

function Repair-HanLinkPlatform {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $dartScript = Join-Path $ProjectRoot 'tool/patch_platforms.dart'
    if (-not (Test-Path -LiteralPath $dartScript)) { throw "Missing patch script: $dartScript" }
    $dartExe = $null
    $flutterCmd = Get-Command flutter.bat -ErrorAction SilentlyContinue
    if (-not $flutterCmd) { $flutterCmd = Get-Command flutter -ErrorAction SilentlyContinue }
    if ($flutterCmd) {
        $binDir = Split-Path -Parent $flutterCmd.Source
        $candidateExe = Join-Path $binDir 'cache/dart-sdk/bin/dart.exe'
        if (Test-Path -LiteralPath $candidateExe) { $dartExe = $candidateExe }
        $candidateBat = Join-Path $binDir 'dart.bat'
        if (-not $dartExe -and (Test-Path -LiteralPath $candidateBat)) { $dartExe = $candidateBat }
    }
    if (-not $dartExe) {
        $d = Get-Command dart.exe -ErrorAction SilentlyContinue
        if ($d) { $dartExe = $d.Source }
    }
    if (-not $dartExe) { throw 'dart executable not found to run patch_platforms.dart' }
    & $dartExe $dartScript $ProjectRoot
    if ($LASTEXITCODE -ne 0) { throw "patch_platforms.dart failed with exit code $LASTEXITCODE" }
    New-HanLinkIconsIfSupported -ProjectRoot $ProjectRoot
    return
}
