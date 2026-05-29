# Using Visual Studio 2022 Developer PowerShell
# or using e.g. "C:\Program Files (x86)\Windows Kits\10\bin\10.0.26100.0\x64\makeappx.exe"

# Preflight check — must pass before building
$ErrorActionPreference = "Stop"
$PreflightScript = Join-Path $PSScriptRoot "preflight.sh"
if (Test-Path $PreflightScript) {
    Write-Host "Running preflight check (windows/msix-helper)..."
    & bash $PreflightScript windows msix-helper
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Preflight check failed. Build aborted."
        exit 1
    }
} else {
    Write-Warning "preflight.sh not found, skipping local preflight (will run in CI)"
}

MakeAppx.exe pack /o /d .\msix /nv /p .\app\windows\localsend_msix_helper.msix
