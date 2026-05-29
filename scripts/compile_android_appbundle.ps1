# UNCOMMENT THESE LINES TO BUILD FROM LATEST COMMIT
# git reset --hard origin/main
# git pull

$PreflightScript = Join-Path $PSScriptRoot "preflight.sh"
if (Test-Path $PreflightScript) {
    Write-Host "Running preflight check (android/appbundle)..."
    & bash $PreflightScript android appbundle
    if ($LASTEXITCODE -ne 0) { exit 1 }
} else {
    Write-Warning "preflight.sh not found, skipping local preflight (will run in CI)"
}

cd app
fvm flutter clean
fvm flutter pub get
fvm flutter build appbundle
cd ..

Write-Output 'Generated Android Appbundle!'