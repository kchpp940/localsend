# UNCOMMENT THESE LINES TO BUILD FROM LATEST COMMIT
# git reset --hard origin/main
# git pull

# Preflight check — must pass before building
$ErrorActionPreference = "Stop"
$PreflightScript = Join-Path $PSScriptRoot "preflight.sh"
if (Test-Path $PreflightScript) {
    Write-Host "Running preflight check (windows/msix-signed)..."
    & bash $PreflightScript windows msix-signed
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Preflight check failed. Build aborted."
        exit 1
    }
} else {
    Write-Warning "preflight.sh not found, skipping local preflight (will run in CI)"
}

param(
    [Parameter(Mandatory=$true)]
    [string]$CERTIFICATE_PASSWORD
)

cd app
fvm flutter clean
fvm flutter pub get
fvm dart run msix:create --certificate-path ../secrets/windows-tienisto.pfx --certificate-password $CERTIFICATE_PASSWORD

Move-Item -Path build/windows/x64/runner/Release/localsend_app.msix -Destination LocalSend-XXX-windows-x86-64.msix

cd ..

Write-Output 'Generated Signed Windows msix!'
