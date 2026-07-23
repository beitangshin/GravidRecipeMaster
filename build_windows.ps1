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

# data/ and exports/ are marked .gdignore so Godot's importer never touches the
# Python pipeline's raw output (huge CSV/TXT dumps would otherwise get
# misimported, e.g. as translation resources). That means Godot can't see or
# embed the 4 files the app actually reads at runtime unless they live
# somewhere Godot does scan - so refresh a small mirror in game_data/ (itself
# gitignored; regenerated here, not a second source of truth) before exporting.
Write-Host "Refreshing game_data/ ..."
$gameData = Join-Path $projectRoot "game_data"
New-Item -ItemType Directory -Force -Path $gameData | Out-Null
Copy-Item -Path (Join-Path $projectRoot "data\pregnancy_recipe_database.sqlite") -Destination (Join-Path $gameData "pregnancy_recipe_database.sqlite") -Force
Copy-Item -Path (Join-Path $projectRoot "data\guidelines\guidelines.sqlite") -Destination (Join-Path $gameData "guidelines.sqlite") -Force
Copy-Item -Path (Join-Path $projectRoot "exports\app_summary.json") -Destination (Join-Path $gameData "app_summary.json") -Force
Copy-Item -Path (Join-Path $projectRoot "exports\recipes.json") -Destination (Join-Path $gameData "recipes.json") -Force

Write-Host "Using Godot: $godotExe"
Write-Host "Exporting to: $outputExe"

# Godot's editor filesystem cache only picks up new/changed files in game_data/
# on a rescan - without this, freshly (re)generated .sqlite files silently
# fail to embed in the .pck even though export_presets.cfg's include_filter
# expects them there.
& $godotExe --headless --editor --path $projectRoot --quit | Out-Null

Remove-Item -Force -ErrorAction SilentlyContinue $outputExe
& $godotExe --headless --path $projectRoot --export-release "Windows Desktop" $outputExe

if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) {
    throw "Godot export failed with exit code $LASTEXITCODE"
}
# The exe can take a moment to become visible/unlocked right after Godot exits
# (a single-file build now embeds ~450MB+ of data, so antivirus scanning and
# disk flush can take longer than the old lightweight build did).
for ($i = 0; $i -lt 40 -and -not (Test-Path $outputExe); $i++) {
    Start-Sleep -Milliseconds 500
}
if (-not (Test-Path $outputExe)) {
    throw "Godot export did not produce $outputExe"
}

# game_data/ (just embedded into the .pck above) is read out to a real
# user:// path on first launch (see local_file_cache.gd), so the exe is fully
# self-contained - no data/, exports/, or game_data/ folder needs to travel
# with it.
$outputDir = Split-Path $outputExe

# .env holds your live DeepSeek API key - copied here only for local testing
# convenience. Do NOT send this file (or bundle it) if you share the exe with
# anyone else; they should supply their own key.
if (Test-Path (Join-Path $projectRoot ".env")) {
    Copy-Item -Path (Join-Path $projectRoot ".env") -Destination $outputDir -Force
}

Write-Host "Done: $outputExe"
