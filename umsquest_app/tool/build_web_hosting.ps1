# Builds the UMSQuest web app for Firebase Hosting (see DEPLOY_WEB.md).
#
#   powershell -ExecutionPolicy Bypass -File tool\build_web_hosting.ps1
#
# 1. Checks the web Mapbox token in .env.web (a public "pk." token).
# 2. Builds Flutter web for the /play/ path with that token.
# 3. Copies the build into hosting/public/play/, next to the landing page.
# It never deploys: run `firebase deploy --only hosting` yourself afterwards.
#
# -UseAndroidMapboxToken builds without .env.web, so the web map uses the
# Android app's unrestricted token. Only for a quick test.

param([switch]$UseAndroidMapboxToken)

$ErrorActionPreference = 'Stop'
$app = Split-Path -Parent $PSScriptRoot
Set-Location $app

# --- Mapbox web token -------------------------------------------------------
$envFile = Join-Path $app '.env.web'
$defineArgs = @()
if (Test-Path $envFile) {
    $line = Get-Content $envFile | Where-Object { $_ -match '^\s*MAPBOX_WEB_TOKEN\s*=' } | Select-Object -First 1
    $token = if ($line) { ($line -split '=', 2)[1].Trim() } else { '' }
    if ($token -like 'sk.*') {
        throw '.env.web holds a SECRET Mapbox token (sk.). Use a PUBLIC token (pk.) - see DEPLOY_WEB.md.'
    }
    if ($token -notlike 'pk.*' -or $token -like 'pk.paste-*') {
        throw '.env.web has no real MAPBOX_WEB_TOKEN=pk.... value - see DEPLOY_WEB.md.'
    }
    # Passed with --dart-define, not --dart-define-from-file: with the
    # latter, this Flutter version leaves manifest.json, favicon.png and
    # flutter_service_worker.js out of build/web.
    $defineArgs = @("--dart-define=MAPBOX_WEB_TOKEN=$token")
    Write-Host 'Using the web Mapbox token from .env.web'
} elseif ($UseAndroidMapboxToken) {
    Write-Warning 'No .env.web: the web map will use the Android app''s Mapbox token.'
} else {
    throw 'No .env.web found. Copy web.env.example to .env.web and add the web Mapbox token (see DEPLOY_WEB.md), or run with -UseAndroidMapboxToken for a quick test.'
}

# --- APK link ----------------------------------------------------------------
if ((Get-Content (Join-Path $app 'firebase.json') -Raw) -match 'GITHUB_OWNER/APK_REPO') {
    Write-Warning 'firebase.json still has the placeholder APK link (GITHUB_OWNER/APK_REPO). "Download the Android app" will not work until it is replaced - see DEPLOY_WEB.md.'
}

# --- Build ---------------------------------------------------------------------
# Its own, emptied output folder: when the build settings change between
# builds (e.g. a plain `flutter build web` in between), Flutter can drop
# manifest.json, favicon.png and flutter_service_worker.js from a reused
# output folder.
$out = Join-Path $app 'build\web_hosting'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
flutter build web --release --base-href /play/ --output $out @defineArgs
if ($LASTEXITCODE -ne 0) { throw 'flutter build web failed.' }
foreach ($required in 'index.html', 'main.dart.js', 'manifest.json', 'flutter_bootstrap.js', 'flutter_service_worker.js', 'favicon.png', 'icons\Icon-192.png') {
    if (-not (Test-Path (Join-Path $out $required))) {
        throw "build\web_hosting\$required is missing - the web build is incomplete, not copying it."
    }
}

# --- Copy next to the landing page ---------------------------------------------
$play = Join-Path $app 'hosting\public\play'
if (Test-Path $play) { Remove-Item $play -Recurse -Force }
Copy-Item $out $play -Recurse

Write-Host ''
Write-Host 'Built. hosting/public/ now holds:'
Write-Host '  /       the landing page'
Write-Host '  /play/  the Flutter web app'
Write-Host 'Preview locally:  firebase emulators:start --only hosting'
Write-Host 'Deploy:           firebase deploy --only hosting'
