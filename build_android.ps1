# Exports the Godot project to an Android .apk using the "Android" preset
# in export_presets.cfg.
#
# Usage:
#   ./build_android.ps1
#   $env:GODOT_EXE = "C:\path\to\Godot.exe"; ./build_android.ps1
#
# Requires the Godot 4.6.x Android export templates + the Android build
# template installed (Project > Install Android Build Template), plus a
# working Android SDK/JDK configured in Editor Settings > Export > Android.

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
$outputApk = Join-Path $projectRoot "build\android\GravidRecipeMaster.apk"
New-Item -ItemType Directory -Force -Path (Split-Path $outputApk) | Out-Null

# data/ and exports/ are marked .gdignore so Godot's importer never touches the
# Python pipeline's raw output. That means Godot can't see or embed the 4
# files the app actually reads at runtime unless they live somewhere Godot
# does scan - so refresh a small mirror in game_data/ (itself gitignored;
# regenerated here, not a second source of truth) before exporting.
Write-Host "Refreshing game_data/ ..."
$gameData = Join-Path $projectRoot "game_data"
New-Item -ItemType Directory -Force -Path $gameData | Out-Null
Copy-Item -Path (Join-Path $projectRoot "data\pregnancy_recipe_database.sqlite") -Destination (Join-Path $gameData "pregnancy_recipe_database.sqlite") -Force
Copy-Item -Path (Join-Path $projectRoot "data\guidelines\guidelines.sqlite") -Destination (Join-Path $gameData "guidelines.sqlite") -Force
Copy-Item -Path (Join-Path $projectRoot "exports\app_summary.json") -Destination (Join-Path $gameData "app_summary.json") -Force
Copy-Item -Path (Join-Path $projectRoot "exports\recipes.json") -Destination (Join-Path $gameData "recipes.json") -Force

# Unlike Windows (where .env just sits next to the exe as a loose file), a
# mobile APK has no "next to the exe" - the DeepSeek key has to travel inside
# the package itself, so it goes through the same game_data/ include_filter
# mechanism as the databases above. Anyone who unpacks the APK (apktool etc.)
# can recover it; this is a sideload-to-your-own-phone tradeoff, not meant
# for public distribution.
$envSource = Join-Path $projectRoot ".env"
if (Test-Path $envSource) {
    Copy-Item -Path $envSource -Destination (Join-Path $gameData ".env") -Force
} else {
    Write-Warning ".env not found at $envSource - the built APK will ship without a DeepSeek API key."
}

Write-Host "Using Godot: $godotExe"
Write-Host "Exporting to: $outputApk"

# Godot's editor filesystem cache only picks up new/changed files in game_data/
# on a rescan - without this, freshly (re)generated .sqlite files silently
# fail to embed in the .pck even though export_presets.cfg's include_filter
# expects them there.
& $godotExe --headless --editor --path $projectRoot --quit | Out-Null

Remove-Item -Force -ErrorAction SilentlyContinue $outputApk
& $godotExe --headless --path $projectRoot --export-debug "Android" $outputApk

if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) {
    throw "Godot export failed with exit code $LASTEXITCODE"
}
# The apk can take a moment to become visible/unlocked right after Godot exits
# (embeds ~450MB+ of data, so antivirus scanning and disk flush can take a
# while).
for ($i = 0; $i -lt 40 -and -not (Test-Path $outputApk); $i++) {
    Start-Sleep -Milliseconds 500
}
if (-not (Test-Path $outputApk)) {
    throw "Godot export did not produce $outputApk"
}

Write-Host "Done: $outputApk"
