<div align="center">

# <a href="https://github.com/MaxRekkim/win-dpi-bypass">MaxRekkim/win-dpi-bypass</a>

Автономный обход DPI для **Windows** (`winws2`) и роутеров **Keenetic** (`nfqws2` под OPKG/Entware) на базе Lua-стратегий.

</div>

> [!WARNING]
> ### Антивирусы (Windows)
> `bin\win\WinDivert64.sys` почти наверняка вызовет срабатывание антивируса (`WinDivert` / `RiskTool.Multi.WinDivert`). Это драйвер перехвата пакетов, без которого на Windows ничего работать не будет — добавьте папку в исключения, иначе драйвер сразу улетит в карантин.

## Как это работает

Вместо одной жёстко зашитой стратегии используется оркестратор `circular` на Lua: если на конкретном домене текущая стратегия не проходит или рвётся, движок сам переключает этот домен на следующий вариант по кругу (`nld=2`, быстрый сброс зависших сокетов `reset`) без перезапуска процесса и не трогая остальные сайты.

Набор стратегий рассчитан на разные типы ТСПУ у разных провайдеров:
* Динамическое клонирование реального `ClientHello` (`tls_client_hello_clone` + `ip_autottl=-2,3-20`)
* Перемешанные фейки и реальные сегменты (`fakeddisorder` с `badsum` + `tcp_md5`)
* Случайный сдвиг sequence (`custom_fool_randseq`) + `multisplit` (`seqovl=652`, `tls_mod=rnd,rndsni,dupsid`)
* `multidisorder` с `badseq` и `ip_id=zero` (YouTube / Google)
* `hostfakesplit` с `tcp_ts=-600000` и белый SNI `sberbank_ru` + `badsum`
* Для QUIC (`UDP 443`) и голоса Discord (`UDP 19294-19344, 50000-50100`) — `fake` с `ip_autottl` и автоматический фолбэк на IP-фрагментацию UDP (`ipfrag2` + `ipfrag_disorder`).

Новые заблокированные домены, которых ещё нет в списке, автоматически дописываются в `lists/domains-auto.txt`.

## Что поддерживается «из коробки»

В базовые списки (`lists/domains-bypass.txt`, `lists/domains-google.txt`, `lists/domains-games.txt`) уже включены популярные заблокированные и замедляемые сервисы:
* **YouTube & Google:** видеопотоки, превью `ytimg`, `googlevideo`, Studio, CDN.
* **Discord:** клиент, веб, вложения `cdn.discordapp.com`, WebSockets `gateway.discord.gg` и голос RTC (UDP-профиль расширен до портов `50000-65535` для стабильного соединения на европейских серверах и жестких провайдерах вроде Невалинк и ПАКТ).
* **Игры и внутриигровой голос (VoIP) (`lists/domains-games.txt`):**
  * **Голосовые движки:** Vivox (`vivox.com`, `pubg.vivox.com`, `r6s.vivox.com`, `tarkov.vivox.com` и кластеры `vx*.vivox.com`), Photon Engine (`photonengine.com`, `photonengine.io`, `exitgames.com`).
  * **PUBG (Krafton):** авторизация, лобби, API сервисов (`pubg.com`, `playbattlegrounds.com`, `accounts.krafton.com`, `api.pubg.com`).
  * **Aion & MMORPG:** официальные и популярные серверы (`aiononline.com`, `aionfreetoplay.com`, `gameforge.com`, `ncsoft.com`, `plaync.com`, `lineage2.com`, `euroaion.com`, `aionempire.com`, `4game.com`).
  * **Античиты и лаунчеры:** BattlEye (`battleye.com`), EasyAntiCheat (`easyanticheat.net`), Epic Games, Riot Games, Faceit, EA/Origin.
* **Spotify:** настольный клиент, Web Player `open.spotify.com`, потоки треков `audio4-ak-spotify-com.akamaized.net`, `spclient.wg.spotify.com`, обложки `scdn.co`.
* **Соцсети и медиа:** Twitter/X (`x.com`, `t.co`, `twimg`), Instagram (`cdninstagram`), Reddit, SoundCloud, Pinterest, Medium, Patreon.
* **Стриминг и сообщества:** Twitch (потоки `ttvnw.net`, чат, превью), Steam Community (`steamcommunity.com`), Rutracker, NNMClub, Rutor, Kinozal.
* **Разработка и IT:** Docker Hub (`docker.io`), загрузка драйверов вендоров (`intel.com`, `dell.com`, `amd.com`), Archive.org, Pastebin, Mega, ProtonMail.
* **AI-сервисы (по DPI):** OpenAI / ChatGPT (`oaistatic`, `oaiusercontent`), Claude (`anthropic.com`), Perplexity.

> [!TIP]
> ### Безопасность для игр и нулевой пинг (Game-Safe Isolation)
> Трафик игровых матчей (UDP 7000–8999 у PUBG, UDP 27015 у Source/CS2, TCP 7777 у Aion) **напрямую исключён из фильтра WinDivert и iptables**. Перехватываются и модифицируются только веб/API-порты (TCP 80/443/CDN) и специализированные сигнатуры STUN/Discord (L7). Игровые UDP-пакеты не проходят проверку и не десинхронизируются, что исключает сетевые лаги ("Network Lag Detected") и подозрения со стороны античитов (BattlEye, Vanguard, EasyAntiCheat).

> [!NOTE]
> ### DPI (ТСПУ) vs Гео-блокировка (Geo-IP)
> * **DPI-фильтрация (РКН):** провайдер глушит пакеты по имени хоста в `SNI` или `Host`. `winws2` расщепляет и маскирует пакеты, поэтому эти сервисы работают на максимальной скорости домашнего интернета без сторонних серверов.
> * **Гео-блокировка сервисом (со стороны самого сайта):** если сервис (например, регистрация аккаунта Spotify, ChatGPT или Canva) сам проверяет IP и не пускает пользователей из РФ, локальный обход доставит пакет до сервера, но сервер вернёт отказ. Для таких действий нужен разовый туннель или встроенный в приложение прокси.

### Как добавить свой сайт
Просто впишите домен в `lists/domains-bypass.txt` (или в `C:\zapret\lists\list-general-user.txt`, если используете классический flowseal zapret) — по одному на строку:
```text
mysite.com
```
Все поддомены (`*.mysite.com`) подхватываются автоматически. После добавления перезапустите службу: `Restart-Service win-dpi-bypass` (или `zapret`).

## Windows

1. Включите Secure DNS (DoH) в браузере или в Windows 11 (например `https://dns.google/dns-query`, не «по умолчанию от провайдера»).
2. Скачайте готовый архив со страницы [**Releases**](https://github.com/MaxRekkim/win-dpi-bypass/releases/latest) или склонируйте репозиторий в путь без кириллицы (например `C:\win-dpi-bypass`).
3. **Универсальная панель управления:** дважды кликните по [`menu.bat`](./menu.bat) — скрипт сам запросит права администратора и покажет интерактивное меню (статус службы, запуск, тест, обновление, сбор логов).
4. Либо прямой запуск: [`run-smart.bat`](./run-smart.bat) **от имени администратора** (или [`run-debug.bat`](./run-debug.bat) для полного лога пакетов в `logs\winws2.log`). Автоматически найденные домены и лог срабатываний пишутся в `logs\hostlist-auto.log`.
5. Поставить в автозапуск службой: [`service-install.bat`](./service-install.bat) (удалить — [`service-remove.bat`](./service-remove.bat)).
6. Экспресс-проверка доступности сервисов (YouTube, Discord, Spotify, Steam, Vivox, PUBG):
   ```cmd
   check.bat
   ```
7. Бесплатный Cloudflare WARP шлюз (для сервисов с жестким Geo-IP: Spotify, Aion Gameforge, ChatGPT):
   ```cmd
   warp.bat
   ```
   *(Автоматически генерирует бесплатный WireGuard-аккаунт, сканирует чистый Anycast-эндпоинт и сохраняет `_cache\warp.conf`. Сам трафик туннеля на портах 500, 1701, 2408, 4500 защищён от блокировок РКН через десинхронизатор `winws2` с `ipfrag2:disorder`)*.
8. Сбор всех логов в единую папку `logs\latest\` и экспорт zip-архива на Рабочий стол (или на выбранный диск):
   - Двойной клик по [`collect-logs.bat`](./collect-logs.bat) — сохранит `win-dpi-bypass-logs-YYYYMMDD-HHMMSS.zip` на **Рабочий стол** (учитывает OneDrive).
   - Сохранить в другую папку / на другой диск: `collect-logs.bat D:\logs` (или создать файл `logs-export.path` с путём, либо задать переменную `DPI_LOGS_DIR`).
   - В архив попадают `diagnose.log`, `network-and-service.txt`, `hostlist-auto.log`, `winws2.log`, `update.log`, `lists\domains-auto.txt` и хвост RTC-логов Discord (если он установлен).
9. Автообновление до свежего релиза с GitHub (сохраняет `lists\domains-auto.txt`, `logs-export.path` и перезапускает службу, если она работала): запустите [`update.bat`](./update.bat) от имени администратора.

## Keenetic (OPKG / Entware)

Требуется установленный OPKG и компоненты системы **«Модули ядра Netfilter»** (`NFQUEUE`). В `bin/` уже лежат сборки под `linux-mipsel` и `linux-arm64`.

1. Скопируйте папку проекта на роутер (например в `/opt/tmp/win-dpi-bypass`).
2. Запустите установку по SSH:
   ```sh
   chmod +x /opt/tmp/win-dpi-bypass/keenetic/install.sh
   /opt/tmp/win-dpi-bypass/keenetic/install.sh
   ```
3. Сбор всех логов роутера (`summary.txt`, `processes.txt`, `iptables`, `domains-auto.txt`, `hostlist-auto.log`, `syslog`) в `.tar.gz`:
   ```sh
   /opt/dpi-bypass/collect-logs.sh
   # или на внешний USB-диск:
   /opt/dpi-bypass/collect-logs.sh /tmp/mnt/USB/logs
   ```
4. Обновление с GitHub Releases: `/opt/tmp/win-dpi-bypass/keenetic/update.sh` (или с `GITHUB_TOKEN`, если репозиторий приватный).
5. Удаление: `/opt/tmp/win-dpi-bypass/keenetic/uninstall.sh`.

*(Если обход включён на роутере — на ПК и телефонах в этой сети локальный обход нужно выключить.)*

## Файлы

* [`menu.bat`](./menu.bat) — интерактивная панель управления со статусом службы, процесса и авто-повышением прав
* [`check.bat`](./check.bat) / [`scripts/test-strategies.ps1`](./scripts/test-strategies.ps1) — быстрый тест доступности сервисов (YouTube, Discord RTC, Spotify, Steam, PUBG, Vivox)
* [`warp.bat`](./warp.bat) / [`scripts/warp.ps1`](./scripts/warp.ps1) — генератор бесплатного Cloudflare WARP туннеля и сканер быстрых Anycast-эндпоинтов
* [`run-smart.bat`](./run-smart.bat) / [`run-debug.bat`](./run-debug.bat) — запуск на Windows (обычный и с отладкой в `logs\`)
* [`collect-logs.bat`](./collect-logs.bat) / [`scripts/collect-logs.ps1`](./scripts/collect-logs.ps1) — сбор всех логов в `logs\latest\` и экспорт zip-архива на Рабочий стол или указанный диск
* [`service-install.bat`](./service-install.bat) / [`service-remove.bat`](./service-remove.bat) — служба автозапуска Windows
* [`update.bat`](./update.bat) / [`scripts/update.ps1`](./scripts/update.ps1) — обновление с GitHub (`git pull` или скачивание последнего релиза)
* [`scripts/diagnose.ps1`](./scripts/diagnose.ps1) — диагностика сетевых адаптеров, IPv6, системных прокси и конфликтов
* [`keenetic/install.sh`](./keenetic/install.sh) / [`keenetic/collect-logs.sh`](./keenetic/collect-logs.sh) / [`keenetic/update.sh`](./keenetic/update.sh) / [`keenetic/uninstall.sh`](./keenetic/uninstall.sh) — установка, сбор логов, обновление и удаление на Keenetic
* [`lua/custom-dpi.lua`](./lua/custom-dpi.lua) — свои Lua-функции (`custom_fool_randseq`, IPv4/IPv6-условия, логгер)
* [`lists/domains-google.txt`](./lists/domains-google.txt) / [`lists/domains-bypass.txt`](./lists/domains-bypass.txt) / [`lists/domains-games.txt`](./lists/domains-games.txt) / [`lists/domains-exclude.txt`](./lists/domains-exclude.txt) — списки доменов и исключений (`domains-auto.txt` пополняется сам)

## Частые проблемы и решения

### Пинг 5 000 мс или «нет интернета» в приложениях (Chromium / Spotify)
Если сторонний VPN или прокси-клиент (например Happ, Sing-box, v2ray) аварийно закрылся или завис, в Windows может остаться включённым системный прокси на мёртвый локальный порт (например `127.0.0.1:2080`). Любой запрос через системный сетевой стек зависает ровно на 5 секунд до тайм-аута:
1. Выключить зависший системный прокси в PowerShell:
   ```powershell
   Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -Name ProxyEnable -Value 0
   ```
2. Остановить и перевести в ручной режим конфликтующую службу:
   ```powershell
   Stop-Service HappService -ErrorAction SilentlyContinue
   Set-Service HappService -StartupType Manual -ErrorAction SilentlyContinue
   ```

### Ошибка `0x8032000a` (`FWP_E_IN_USE`) при запуске
Означает, что подсистема WFP (Windows Filtering Platform) или драйвер WinDivert удерживаются другим процессом (например, античитом игры EasyAntiCheat или зависшим экземпляром `winws.exe`).
* Завершите процессы: `Get-Process winws* -ErrorAction SilentlyContinue | Stop-Process -Force`
* Если драйвер заблокирован античитом — сделайте быструю перезагрузку ПК.
