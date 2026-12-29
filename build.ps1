# Builds ScreenZoom-Setup.exe on Windows. Needs NSIS 3 (https://nsis.sourceforge.io).
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$root = $PSScriptRoot
$build = Join-Path $root 'build'

if (Test-Path $build) { Remove-Item $build -Recurse -Force }
New-Item -ItemType Directory "$build\app", "$build\tools" | Out-Null

# Download a pinned tool and check that it is exactly the expected file
function Get-Tool($url, $sha256, $folder) {
    $zip = "$build\tools\$folder.zip"
    Invoke-WebRequest $url -OutFile $zip -UseBasicParsing
    if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $sha256) { throw "Unexpected file: $url" }
    Expand-Archive $zip "$build\tools\$folder"
}

Get-Tool 'https://github.com/AutoHotkey/AutoHotkey/releases/download/v2.0.19/AutoHotkey_2.0.19.zip' `
    '4e0d0e65655066a646a210951320feaef0729a3597177131adaec4066bef5869' 'ahk'
Get-Tool 'https://github.com/AutoHotkey/Ahk2Exe/releases/download/Ahk2Exe1.1.37.02a2/Ahk2Exe1.1.37.02a2.zip' `
    'c29b8c3a5124850d79fc9e66e2ca79677c377d7f31631ad3022ba159c5d9e3be' 'ahk2exe'

# 1. script -> exe (with the icon inside)
$arguments = "/in `"$root\src\ScreenZoom.ahk`" /out `"$build\app\ScreenZoomApp.exe`" " +
    "/icon `"$root\assets\ScreenZoom.ico`" /base `"$build\tools\ahk\AutoHotkey64.exe`" /silent verbose"
$compiler = Start-Process "$build\tools\ahk2exe\Ahk2Exe.exe" -ArgumentList $arguments -Wait -PassThru
if ($compiler.ExitCode -ne 0 -or -not (Test-Path "$build\app\ScreenZoomApp.exe")) { throw 'Compile failed' }

# 2. exe -> installer
Copy-Item "$root\assets\ScreenZoom.ico" "$build\app\"
Copy-Item "$build\tools\ahk\license.txt" "$build\app\AutoHotkey-license.txt"
Copy-Item "$root\installer\setup.nsi" $build

$makensis = (Get-Command makensis -ErrorAction SilentlyContinue).Source
if (-not $makensis) { $makensis = "${env:ProgramFiles(x86)}\NSIS\makensis.exe" }
if (-not (Test-Path $makensis)) { throw 'NSIS is not installed' }
& $makensis /V2 "$build\setup.nsi"
if ($LASTEXITCODE -ne 0) { throw 'Installer build failed' }

Write-Host "Done: $build\ScreenZoom-Setup.exe"
