param(
    [Parameter(Mandatory=$true)]
    [string]$BackendUrl,
    [string]$Version = "1.0.0",
    [switch]$SkipAndroid,
    [switch]$SkipWindows
)

$ErrorActionPreference = "Stop"
$ProjectDir = "C:\Users\Victor\dev\zynk_music"
$DistDir = Join-Path $ProjectDir "dist"

New-Item -ItemType Directory -Force -Path $DistDir | Out-Null
Set-Location $ProjectDir

$CleanUrl = $BackendUrl.Trim().TrimEnd('/')
Write-Host "=== Zynk Music Release Builder v$Version ===" -ForegroundColor Cyan
Write-Host "Backend URL: $CleanUrl" -ForegroundColor Gray

if (-not $SkipWindows) {
    Write-Host "`n[1/2] Compilando Zynk Music para Windows (.exe)..." -ForegroundColor Yellow
    flutter build windows --release --dart-define="ZYNK_BACKEND_URL=$CleanUrl"
    if ($LASTEXITCODE -ne 0) { throw "Falha no build Windows." }

    $ReleaseDir = Join-Path $ProjectDir "build\windows\x64\runner\Release"
    $WinZip = Join-Path $DistDir "ZynkMusic-Windows-v$Version.zip"
    if (Test-Path $WinZip) { Remove-Item $WinZip -Force }
    Compress-Archive -Path "$ReleaseDir\*" -DestinationPath $WinZip -CompressionLevel Optimal
    Write-Host "OK! Windows pronto em: $WinZip" -ForegroundColor Green
}

if (-not $SkipAndroid) {
    Write-Host "`n[2/2] Compilando Zynk Music para Android (.apk)..." -ForegroundColor Yellow
    flutter build apk --release --dart-define="ZYNK_BACKEND_URL=$CleanUrl"
    if ($LASTEXITCODE -ne 0) { throw "Falha no build Android." }

    $ApkSrc = Join-Path $ProjectDir "build\app\outputs\flutter-apk\app-release.apk"
    $ApkDst = Join-Path $DistDir "ZynkMusic-Android-v$Version.apk"
    Copy-Item $ApkSrc $ApkDst -Force
    Write-Host "OK! Android pronto em: $ApkDst" -ForegroundColor Green
}

Write-Host "`n=== Build finalizado com sucesso! ===" -ForegroundColor Cyan
Write-Host "Pasta de entrega: $DistDir" -ForegroundColor Green
