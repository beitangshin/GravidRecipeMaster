# Exports the Godot project to a Windows client, distributed as an exe plus
# an accompanying game_data/ folder (client + folder distribution - not a
# single self-contained exe), using the "Windows Desktop" preset in
# export_presets.cfg.
#
# Usage:
#   ./build_windows.ps1
#   $env:GODOT_EXE = "C:\path\to\Godot.exe"; ./build_windows.ps1
#
# Requires the Godot 4.6.x Windows export templates to be installed
# (Editor > Manage Export Templates, or download from godotengine.org
# and place them under %APPDATA%\Godot\export_templates\4.6.3.stable).
#
# Distribute the whole build/windows/ folder (exe + game_data/ + .env) - the
# exe alone will not work standalone.

$ErrorActionPreference = "Stop"

$godotExe = $env:GODOT_EXE
if (-not $godotExe) {
    $candidates = Get-ChildItem -Path "$env:USERPROFILE\Desktop" -Filter "Godot_v4.6*win64.exe" -File -Recurse -ErrorAction SilentlyContinue |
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
$outputDir = Split-Path $outputExe
New-Item -ItemType Directory -Force -Path $outputDir | Out-Null

Write-Host "Using Godot: $godotExe"
Write-Host "Exporting to: $outputExe"

Remove-Item -Force -ErrorAction SilentlyContinue $outputExe
& $godotExe --headless --path $projectRoot --export-release "Windows Desktop" $outputExe

if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) {
    throw "Godot export failed with exit code $LASTEXITCODE"
}
# The exe can take a moment to become visible/unlocked right after Godot exits.
for ($i = 0; $i -lt 20 -and -not (Test-Path $outputExe); $i++) {
    Start-Sleep -Milliseconds 500
}
if (-not (Test-Path $outputExe)) {
    throw "Godot export did not produce $outputExe"
}

# data/ and exports/ are marked .gdignore so Godot's importer never touches
# the Python pipeline's raw output - the app reads these at runtime via
# ExternalDataPath, which resolves to a game_data/ folder sitting next to the
# exe (not embedded in the .pck). Refresh that folder here.
Write-Host "Refreshing game_data/ next to the exe..."
$gameData = Join-Path $outputDir "game_data"
New-Item -ItemType Directory -Force -Path $gameData | Out-Null
Copy-Item -Path (Join-Path $projectRoot "data\pregnancy_recipe_database.sqlite") -Destination (Join-Path $gameData "pregnancy_recipe_database.sqlite") -Force
Copy-Item -Path (Join-Path $projectRoot "data\guidelines\guidelines.sqlite") -Destination (Join-Path $gameData "guidelines.sqlite") -Force
Copy-Item -Path (Join-Path $projectRoot "exports\app_summary.json") -Destination (Join-Path $gameData "app_summary.json") -Force
Copy-Item -Path (Join-Path $projectRoot "exports\recipes.json") -Destination (Join-Path $gameData "recipes.json") -Force

# .env holds the DeepSeek API key. Ships next to the exe so recipients don't
# need to configure anything themselves - same tradeoff as the Android build:
# anyone who has the exe folder can read this key in plain text.
if (Test-Path (Join-Path $projectRoot ".env")) {
    Copy-Item -Path (Join-Path $projectRoot ".env") -Destination $outputDir -Force
} else {
    Write-Warning ".env not found at $projectRoot - the built client will ship without a DeepSeek API key."
}

Write-Host "Done: $outputExe (distribute the whole $outputDir folder)"
