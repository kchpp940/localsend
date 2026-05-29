# Preflight check — must pass before building
$ErrorActionPreference = "Stop"
$PreflightScript = Join-Path $PSScriptRoot "preflight.sh"
if (Test-Path $PreflightScript) {
    Write-Host "Running preflight check (windows/exe)..."
    & bash $PreflightScript windows exe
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

Remove-Item "D:\inno" -Force  -Recurse -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path "D:\inno"
Copy-Item -Path "build\windows\x64\runner\Release\*" -Destination "D:\inno" -Recurse
Copy-Item -Path "assets\packaging\logo.ico" -Destination "D:\inno"

cd ..

Copy-Item -Path "scripts\windows\x64\*" -Destination "D:\inno" -Recurse
Remove-Item "D:\inno-result" -Force  -Recurse -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path "D:\inno-result"
iscc .\scripts\compile_windows_exe-inno.iss

Write-Output 'Generated Windows exe installer!'
