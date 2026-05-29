# UNCOMMENT THESE LINES TO BUILD FROM LATEST COMMIT
# git reset --hard origin/main
# git pull

# Preflight check — must pass before building
$ErrorActionPreference = "Stop"
$PreflightScript = Join-Path $PSScriptRoot "preflight.sh"
if (Test-Path $PreflightScript) {
    Write-Host "Running preflight check (windows/zip)..."
    & bash $PreflightScript windows zip
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Preflight check failed. Build aborted."
        exit 1
    }
} else {
    Write-Warning "preflight.sh not found, skipping local preflight (will run in CI)"
}

cd app

fvm flutter clean
fvm flutter pub get
fvm flutter build windows

Compress-Archive -Path build/windows/x64/runner/Release/* -DestinationPath LocalSend-XXX-windows-x86-64.zip

cd ..

Write-Output 'Generated Windows zip!'