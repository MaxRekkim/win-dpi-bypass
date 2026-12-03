# ==============================================================================
# NR-BREAK - VPN Gate Fast Relay Finder (443 TCP / High Speed)
# ==============================================================================
param(
    [string]$OutOvpn = ""
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 -bor 12288
} catch {}

$Root = Split-Path -Parent $PSScriptRoot
$CacheDir = Join-Path $Root "_cache"
if (-not (Test-Path $CacheDir)) { New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null }
if (-not $OutOvpn) { $OutOvpn = Join-Path $CacheDir "vpngate.ovpn" }

Write-Host "[INFO] Загрузка списка публичных релеев VPN Gate..." -ForegroundColor Cyan
$Raw = & curl.exe -sL --max-time 12 "https://www.vpngate.net/api/iphone/"
if (-not $Raw) {
    throw "Не удалось получить список серверов VPN Gate."
}

$Lines = $Raw -split "`r?`n"
$BestList = @()

foreach ($line in $Lines) {
    if (-not $line -or $line.StartsWith("*") -or $line.StartsWith("#")) { continue }
    $cols = $line -split ","
    if ($cols.Count -lt 15) { continue }

    $ip = $cols[1]
    $ping = 9999
    [void][int]::TryParse($cols[3], [ref]$ping)
    $speedBps = [int64]0
    [void][int64]::TryParse($cols[4], [ref]$speedBps)
    $country = $cols[5]
    $b64 = $cols[14]

    if (-not $b64 -or $speedBps -lt 20000000) { continue }

    $BestList += [PSCustomObject]@{
        IP = $ip
        Ping = $ping
        SpeedMbps = [math]::Round($speedBps / 1000000.0, 1)
        Country = $country
        B64 = $b64
    }
}

$Top = $BestList | Sort-Object -Property SpeedMbps -Descending | Select-Object -First 5
if (-not $Top) {
    throw "Не найдено подходящих быстрых серверов (>20 Mbps)."
}

Write-Host "[OK] Топ-5 быстрых узлов VPN Gate:" -ForegroundColor Green
foreach ($s in $Top) {
    Write-Host ("  • {0,-15} | {1,6} Mbps | Ping {2,3} ms | {3}" -f $s.IP, $s.SpeedMbps, $s.Ping, $s.Country) -ForegroundColor White
}

$Chosen = $Top | Select-Object -First 1
$OvpnText = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Chosen.B64))
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($OutOvpn, $OvpnText, $Utf8NoBom)

Write-Host ""
Write-Host "[OK] Выбран лучший узел: $($Chosen.IP) ($($Chosen.Country), $($Chosen.SpeedMbps) Mbps)" -ForegroundColor Yellow
Write-Host "[OK] Конфиг сохранён: $OutOvpn" -ForegroundColor Green
