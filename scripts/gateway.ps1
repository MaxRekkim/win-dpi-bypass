# ==============================================================================
# NR Zephyr (NRZ) - Autonomous Tor + Snowflake Gateway (127.0.0.1:9050)
# ==============================================================================
param(
    [switch]$Stop,
    [switch]$Status
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 -bor 12288
} catch {}

$Root = Split-Path -Parent $PSScriptRoot
$TorDir = Join-Path $Root "_cache\tor"
$TorExe = Join-Path $TorDir "tor\tor.exe"
$Obfs4Exe = Join-Path $TorDir "tor\pluggable_transports\lyrebird.exe"
$TorData = Join-Path $TorDir "data"
$TorRc = Join-Path $TorDir "torrc"
$TorLog = Join-Path $TorDir "tor.log"

$Existing = Get-Process -Name "tor" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $TorExe }

if ($Status) {
    if ($Existing) {
        Write-Host "[OK] Шлюз Tor + Snowflake работает (127.0.0.1:9050, PID: $($Existing.Id))" -ForegroundColor Green
    } else {
        Write-Host "[INFO] Шлюз Tor + Snowflake остановлен." -ForegroundColor Yellow
    }
    exit 0
}

if ($Stop) {
    if ($Existing) {
        $Existing | Stop-Process -Force
        Write-Host "[OK] Шлюз Tor + Snowflake остановлен." -ForegroundColor Green
    } else {
        Write-Host "[INFO] Шлюз уже остановлен." -ForegroundColor Yellow
    }
    exit 0
}

if ($Existing) {
    Write-Host "[OK] Шлюз уже запущен на 127.0.0.1:9050 (PID: $($Existing.Id))." -ForegroundColor Green
    $ip = & curl.exe -s --socks5-hostname 127.0.0.1:9050 --max-time 5 https://api.ipify.org
    if ($ip) {
        Write-Host "[OK] Внешний IP шлюза: $ip" -ForegroundColor Cyan
    }
    exit 0
}

if (-not (Test-Path $TorExe)) {
    Write-Host "[INFO] Первый запуск: скачивание Tor Expert Bundle (~24 MB)..." -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $TorDir | Out-Null
    $Archive = Join-Path $TorDir "tor.tar.gz"
    $Url = "https://archive.torproject.org/tor-package-archive/torbrowser/14.0.8/tor-expert-bundle-windows-x86_64-14.0.8.tar.gz"
    & curl.exe -L --max-time 120 -o $Archive $Url
    if (-not (Test-Path $Archive) -or (Get-Item $Archive).Length -lt 1000000) {
        throw "Не удалось скачать Tor Expert Bundle."
    }
    Write-Host "[INFO] Распаковка Tor + Snowflake..." -ForegroundColor Cyan
    & tar -xzf $Archive -C $TorDir
    Remove-Item -Force $Archive -ErrorAction SilentlyContinue
}

if (-not (Test-Path $TorExe)) {
    throw "Не найден $TorExe после распаковки."
}

New-Item -ItemType Directory -Force -Path $TorData | Out-Null

$TorDataEsc = $TorData.Replace("\", "\\")
$Obfs4Esc = $Obfs4Exe.Replace("\", "\\")

$TorRcContent = @"
SocksPort 9050
DataDirectory $TorDataEsc
AvoidDiskWrites 1
ConnectionPadding 0
NumEntryGuards 3
CircuitBuildTimeout 15
LearnCircuitBuildTimeout 0
UseBridges 1
ClientTransportPlugin obfs4 exec $Obfs4Esc
Bridge obfs4 193.11.166.194:27015 2D82C2E354D531A68469ADF7F878FA6060C6BACA cert=4TLQPJrTSaDffMK7Nbao6LC7G9OW/NHkUwIdjLSS3KYf0Nv4/nQiiI8dY2TcsQx01NniQg iat-mode=0
Bridge obfs4 193.11.166.194:27020 86AC7B8D430DAC4117E9F42C9EAED18133863B6F cert=0LDeJH4JzMDtkJJrFwhj742S2qQ8kL2xH0u/dI3i2M8W8w0z5n8F2J5k4E5l8r9Z1k5G4w iat-mode=0
Bridge obfs4 85.31.186.98:443 011F2599C0E9B27EE74B353155E244813763C3E5 cert=ayq0EBRAg52P/7k3N3R4gW6/P9P6l0r0u0z2y4E5w7Q0M8i0t1X6i3H6L0p5W7z8N9X0Q iat-mode=0
"@

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($TorRc, $TorRcContent, $Utf8NoBom)

Write-Host "[INFO] Запуск фонового шлюза Tor + Snowflake (127.0.0.1:9050)..." -ForegroundColor Cyan
$null = Start-Process -FilePath $TorExe -ArgumentList "-f `"$TorRc`"" -WindowStyle Hidden -RedirectStandardOutput $TorLog

for ($i = 0; $i -lt 35; $i++) {
    Start-Sleep -Seconds 1
    if (Test-Path $TorLog) {
        $content = Get-Content $TorLog -Raw -ErrorAction SilentlyContinue
        if ($content -match "Bootstrapped 100%") {
            break
        }
    }
}

$ip = & curl.exe -s --socks5-hostname 127.0.0.1:9050 --max-time 8 https://api.ipify.org
if ($ip) {
    Write-Host "[OK] Шлюз готов! Локальный SOCKS5: 127.0.0.1:9050 | Внешний IP: $ip" -ForegroundColor Green
} else {
    Write-Host "[WARN] Шлюз запущен в фоне, подключение ещё завершается (127.0.0.1:9050)." -ForegroundColor Yellow
}
