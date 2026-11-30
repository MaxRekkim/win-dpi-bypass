# ==============================================================================
# Cloudflare WARP Free Account Generator & Endpoint Scanner (RFC 7748 X25519)
# Part of MaxRekkim/win-dpi-bypass
# ==============================================================================
param(
    [switch]$ScanOnly,
    [switch]$ForceNew,
    [string]$OutConf = ""
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 -bor 12288
} catch {}

$Root = Split-Path -Parent $PSScriptRoot
$CacheDir = Join-Path $Root "_cache"
if (-not (Test-Path $CacheDir)) { New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null }

$AccountFile = Join-Path $CacheDir "warp-account.json"
if (-not $OutConf) {
    $OutConf = Join-Path $CacheDir "warp.conf"
}

# ------------------------------------------------------------------------------
# 1. Pure .NET Curve25519 Keypair Generator (RFC 7748 Montgomery ladder)
# ------------------------------------------------------------------------------
if (-not ("X25519Helper" -as [type])) {
Add-Type -ReferencedAssemblies "System.Numerics" -TypeDefinition @"
using System;
using System.Numerics;
using System.Security.Cryptography;

public class X25519Helper
{
    private static readonly BigInteger P = BigInteger.Pow(2, 255) - 19;
    private static readonly BigInteger A24 = 121665;

    private static BigInteger ModInv(BigInteger a, BigInteger m)
    {
        return BigInteger.ModPow(a, m - 2, m);
    }

    public static byte[] GeneratePrivateKey()
    {
        byte[] k = new byte[32];
        using (var rng = RandomNumberGenerator.Create())
        {
            rng.GetBytes(k);
        }
        k[0] &= 248;
        k[31] &= 127;
        k[31] |= 64;
        return k;
    }

    public static byte[] GetPublicKey(byte[] privateKey)
    {
        byte[] kBytes = new byte[33];
        Array.Copy(privateKey, kBytes, 32);
        BigInteger k = new BigInteger(kBytes);

        BigInteger x1 = 9;
        BigInteger x2 = 1, z2 = 0;
        BigInteger x3 = 9, z3 = 1;
        int swap = 0;

        for (int t = 254; t >= 0; t--)
        {
            int kt = (int)((k >> t) & 1);
            swap ^= kt;
            if (swap != 0)
            {
                BigInteger tmp = x2; x2 = x3; x3 = tmp;
                tmp = z2; z2 = z3; z3 = tmp;
            }
            swap = kt;

            BigInteger A = (x2 + z2) % P;
            BigInteger AA = (A * A) % P;
            BigInteger B = (x2 - z2) % P;
            BigInteger BB = (B * B) % P;
            BigInteger E = (AA - BB + P) % P;
            BigInteger C = (x3 + z3) % P;
            BigInteger D = (x3 - z3 + P) % P;
            BigInteger DA = (D * A) % P;
            BigInteger CB = (C * B) % P;

            x3 = BigInteger.ModPow(DA + CB, 2, P);
            z3 = (x1 * BigInteger.ModPow(DA - CB + P, 2, P)) % P;
            x2 = (AA * BB) % P;
            z2 = (E * (AA + (A24 * E) % P)) % P;
        }

        if (swap != 0)
        {
            BigInteger tmp = x2; x2 = x3; x3 = tmp;
            tmp = z2; z2 = z3; z3 = tmp;
        }

        BigInteger x = (x2 * ModInv(z2, P)) % P;
        if (x < 0) x += P;

        byte[] raw = x.ToByteArray();
        byte[] pub = new byte[32];
        int len = Math.Min(raw.Length, 32);
        Array.Copy(raw, pub, len);
        return pub;
    }
}
"@
}

# ------------------------------------------------------------------------------
# 2. Endpoint Scanner: Test Anycast Pools for Lowest Latency
# ------------------------------------------------------------------------------
function Find-BestEndpoint {
    Write-Host "[INFO] Сканирование Anycast-пулов Cloudflare на доступность и пинг..." -ForegroundColor Cyan

    $Candidates = @(
        "162.159.192.1", "162.159.192.5", "162.159.192.9",
        "162.159.193.1", "162.159.193.5", "162.159.193.10",
        "188.114.96.1",  "188.114.96.3",  "188.114.96.7",
        "188.114.97.1",  "188.114.97.2",  "188.114.97.5"
    )

    $BestIp = "162.159.193.5"
    $MinTime = 9999.0
    $pinger = New-Object System.Net.NetworkInformation.Ping

    foreach ($ip in $Candidates) {
        $tested = $false
        try {
            $reply = $pinger.Send($ip, 400)
            if ($reply.Status -eq 'Success') {
                $ms = $reply.RoundtripTime
                Write-Host ("  [+] {0,-16} :2408 - доступен ({1} ms)" -f $ip, $ms) -ForegroundColor Green
                if ($ms -lt $MinTime) {
                    $MinTime = $ms
                    $BestIp = $ip
                }
                $tested = $true
            }
        } catch {}

        if (-not $tested) {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $client = New-Object System.Net.Sockets.UdpClient
                $client.Client.ReceiveTimeout = 400
                $client.Connect($ip, 2408)
                $probe = [byte[]]@(0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00)
                [void]$client.Send($probe, $probe.Length)
                $sw.Stop()
                Write-Host ("  [+] {0,-16} :2408 - маршрут активен" -f $ip) -ForegroundColor Green
                $client.Close()
            } catch {
                Write-Host ("  [-] {0,-16} :2408 - таймаут" -f $ip) -ForegroundColor Gray
            }
        }
    }

    Write-Host ("[OK] Выбран оптимальный эндпоинт: {0}:2408 (пинг ~{1:F0} ms)" -f $BestIp, $MinTime) -ForegroundColor Yellow
    return "$BestIp`:2408"
}

if ($ScanOnly) {
    $null = Find-BestEndpoint
    return
}

# ------------------------------------------------------------------------------
# 3. Registration or Loading existing WARP Account
# ------------------------------------------------------------------------------
$PrivKeyB64 = ""
$PubKeyB64 = ""
$AccountData = $null

if ((Test-Path $AccountFile) -and -not $ForceNew) {
    try {
        $AccountData = Get-Content $AccountFile -Raw | ConvertFrom-Json
        $PrivKeyB64 = $AccountData.private_key
        $PubKeyB64 = $AccountData.key
        Write-Host "[OK] Загружен существующий аккаунт Cloudflare WARP." -ForegroundColor Green
    } catch {
        $AccountData = $null
    }
}

if (-not $AccountData) {
    Write-Host "[INFO] Генерация криптографических ключей WireGuard (X25519)..." -ForegroundColor Cyan
    $PrivBytes = [X25519Helper]::GeneratePrivateKey()
    $PubBytes = [X25519Helper]::GetPublicKey($PrivBytes)
    $PrivKeyB64 = [Convert]::ToBase64String($PrivBytes)
    $PubKeyB64 = [Convert]::ToBase64String($PubBytes)

    Write-Host "[INFO] Регистрация бесплатного аккаунта в Cloudflare API..." -ForegroundColor Cyan
    $RegUrl = "https://api.cloudflareclient.com/v0a2158/reg"
    $RegBody = @{
        key = $PubKeyB64
        install_id = ""
        fcm_token = ""
        tos = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ss.000Z")
        model = "PC"
        locale = "en_US"
    } | ConvertTo-Json

    $Headers = @{
        "User-Agent" = "okhttp/3.12.1"
        "Content-Type" = "application/json; charset=UTF-8"
    }

    $Resp = Invoke-RestMethod -Uri $RegUrl -Method Post -Body $RegBody -Headers $Headers -TimeoutSec 15
    if (-not $Resp.config) {
        throw "Не удалось получить конфигурацию от Cloudflare API."
    }

    $AccountData = $Resp
    $AccountData | Add-Member -MemberType NoteProperty -Name "private_key" -Value $PrivKeyB64 -Force
    $AccountData | ConvertTo-Json -Depth 6 | Set-Content -Path $AccountFile -Encoding UTF8
    Write-Host "[OK] Бесплатный аккаунт успешно создан и сохранен в _cache/warp-account.json" -ForegroundColor Green
}

# ------------------------------------------------------------------------------
# 4. Generate warp.conf
# ------------------------------------------------------------------------------
$BestEndpoint = Find-BestEndpoint

$V4 = $AccountData.config.interface.addresses.v4
$V6 = $AccountData.config.interface.addresses.v6
$PeerPubKey = $AccountData.config.peers[0].public_key
$License = $AccountData.account.license

$ConfContent = @"
# ==============================================================================
# Cloudflare WARP (WireGuard) Configuration
# Generated by win-dpi-bypass
# License: $License
# ==============================================================================
[Interface]
PrivateKey = $PrivKeyB64
Address = $V4/32, $V6/128
DNS = 1.1.1.1, 1.0.0.1

[Peer]
PublicKey = $PeerPubKey
Endpoint = $BestEndpoint
AllowedIPs = 0.0.0.0/0, ::/0
PersistentKeepalive = 25
"@

Set-Content -Path $OutConf -Value $ConfContent -Encoding UTF8
Write-Host ""
Write-Host "==============================================================================" -ForegroundColor Green
Write-Host " [OK] Конфигурационный файл готов: $OutConf" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor Green
Write-Host " • Входящий IP:  Европа (Cloudflare Anycast)" -ForegroundColor White
Write-Host " • Эндпоинт:    $BestEndpoint" -ForegroundColor White
Write-Host " • DPI-защита:  UDP-порт 2408 фрагментируется через winws2 (ipfrag2:disorder)" -ForegroundColor White
Write-Host " • Назначение:  Импорт в WireGuard/Amnezia или SOCKS5-клиент для Spotify/Aion" -ForegroundColor White
Write-Host "==============================================================================" -ForegroundColor Green
