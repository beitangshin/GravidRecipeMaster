# Exports the Godot project to a standalone Windows .exe using the
# "Windows Desktop" preset in export_presets.cfg.
#
# Usage:
#   ./build_windows.ps1
#   $env:GODOT_EXE = "C:\path\to\Godot.exe"; ./build_windows.ps1
#
# Requires the Godot 4.6.x Windows export templates to be installed
# (Editor > Manage Export Templates, or download from godotengine.org
# and place them under %APPDATA%\Godot\export_templates\4.6.3.stable).

$ErrorActionPreference = "Stop"

$godotExe = $env:GODOT_EXE
if (-not $godotExe) {
    $candidates = Get-ChildItem -Path "$env:USERPROFILE\Downloads" -Filter "Godot_v4.6*win64.exe" -File -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike "*console*" }
    if ($candidates) {
        $godotExe = $candidates[0].FullName
    }
}
if (-not $godotExe -or -not (Test-Path $godotExe)) {
    throw "Could not find the Godot executable. Set `$env:GODOT_EXE` to its full path and re-run."
}

$projectRoot = $PSScriptRoot
$outputExe = Join-Path $projectRoot "build\windows\GravidRecipeMaster.exe"
New-Item -ItemType Directory -Force -Path (Split-Path $outputExe) | Out-Null

Write-Host "Using Godot: $godotExe"
Write-Host "Exporting to: $outputExe"

Remove-Item -Force -ErrorAction SilentlyContinue $outputExe
& $godotExe --headless --path $projectRoot --export-release "Windows Desktop" $outputExe

if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) {
    throw "Godot export failed with exit code $LASTEXITCODE"
}
# The exe can take a moment to become visible/unlocked right after Godot exits.
for ($i = 0; $i -lt 10 -and -not (Test-Path $outputExe); $i++) {
    Start-Sleep -Milliseconds 500
}
if (-not (Test-Path $outputExe)) {
    throw "Godot export did not produce $outputExe"
}

# The SQLite databases and JSON exports are read from disk next to the
# executable at runtime (res:// globalizes to the exe's folder in an
# export), so they have to be copied alongside it, not baked into the .pck.
$outputDir = Split-Path $outputExe
foreach ($folder in @("data", "exports")) {
    Write-Host "Copying $folder\ ..."
    Copy-Item -Path (Join-Path $projectRoot $folder) -Destination (Join-Path $outputDir $folder) -Recurse -Force
}
if (Test-Path (Join-Path $projectRoot ".env")) {
    Copy-Item -Path (Join-Path $projectRoot ".env") -Destination $outputDir -Force
}

Write-Host "Done: $outputExe"
