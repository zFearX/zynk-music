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
    Write-Host "OK! Windows ZIP pronto em: $WinZip" -ForegroundColor Green

    $iscc = @(
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe"
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($iscc) {
        Write-Host "Gerando Instalador Windows (Setup .exe)..." -ForegroundColor Yellow
        & $iscc "/DMyAppVersion=$Version" (Join-Path $ProjectDir "scripts\zynk_installer.iss")
        Write-Host "OK! Instalador pronto em: $DistDir\ZynkMusic-Setup-v$Version.exe" -ForegroundColor Green
    }
}

if (-not $SkipAndroid) {
    Write-Host "`n[2/2] Compilando Zynk Music para Android (.apk)..." -ForegroundColor Yellow
    # AGP 9.x compatibility patch for flutter_inappwebview_android if needed
    $inappGradle = Get-ChildItem "$env:LOCALAPPDATA\Pub\Cache\hosted\pub.dev\flutter_inappwebview_android-*\android\build.gradle" -ErrorAction SilentlyContinue
    foreach ($f in $inappGradle) {
        $txt = Get-Content $f.FullName -Raw
        if ($txt -match "proguard-android\.txt") {
            $txt.Replace("proguard-android.txt", "proguard-android-optimize.txt") | Set-Content $f.FullName -NoNewline
        }
    }
    flutter build apk --release --dart-define="ZYNK_BACKEND_URL=$CleanUrl"
    if ($LASTEXITCODE -ne 0) { throw "Falha no build Android." }

    $ApkSrc = Join-Path $ProjectDir "build\app\outputs\flutter-apk\app-release.apk"
    $ApkDst = Join-Path $DistDir "ZynkMusic-Android-v$Version.apk"
    Copy-Item $ApkSrc $ApkDst -Force
    Write-Host "OK! Android pronto em: $ApkDst" -ForegroundColor Green
}

Write-Host "`n=== Build finalizado com sucesso! ===" -ForegroundColor Cyan
Write-Host "Pasta de entrega: $DistDir" -ForegroundColor Green
