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
$SnowflakeExe = Join-Path $TorDir "tor\pluggable_transports\snowflake-client.exe"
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
$SnowflakeEsc = $SnowflakeExe.Replace("\", "\\")

$TorRcContent = @"
SocksPort 9050
DataDirectory $TorDataEsc
AvoidDiskWrites 1
ConnectionPadding 0
NumEntryGuards 3
CircuitBuildTimeout 15
LearnCircuitBuildTimeout 0
UseBridges 1
ClientTransportPlugin snowflake exec $SnowflakeEsc
Bridge snowflake 192.0.2.3:80 2B280B23E1107BB62ABFC40DDCC8824814F80A72 fingerprint=2B280B23E1107BB62ABFC40DDCC8824814F80A72 url=https://1098762253.rsc.cdn77.org/ fronts=www.cdn77.com,www.phpmyadmin.net ice=stun:stun.l.google.com:19302,stun:stun.antisip.com:3478,stun:stun.bluesip.net:3478,stun:stun.dus.net:3478,stun:stun.epygi.com:3478,stun:stun.sonetel.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.voys.nl:3478 utls-imitate=hellorandomizedalpn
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
