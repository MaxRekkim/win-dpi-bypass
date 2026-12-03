<div align="center">

# NR-BREAK

**B**ypass **R**outing & **E**vasion **A**nti-DPI **K**ernel — локальный обход DPI для **Windows** (`winws2`) и роутеров **Keenetic** (`nfqws2` / Entware).

</div>

> **Антивирусы (Windows):** `bin\win\WinDivert64.sys` — драйвер перехвата пакетов. Антивирусы часто помечают его как `RiskTool.WinDivert`. Добавьте папку с программой в исключения.

## Как это работает

* **TCP / QUIC / UDP:** `winws2` под управлением Lua-оркестратора `circular` подбирает рабочую стратегию десинхронизации для каждого домена на лету (`tls_client_hello_clone`, `fakeddisorder`, `multisplit`, `hostfakesplit`, `ipfrag2`). Если стратегия не проходит — домен переключается на следующую без перезапуска службы.
* **Автодополнение:** неизвестные заблокированные домены автоматически дописываются в `lists/domains-auto.txt`.
* **Игры без лагов:** игровой UDP/TCP-трафик матчей (PUBG `7000–8999`, Source/CS2 `27015`, Aion `7777`) исключён из фильтра WinDivert и iptables. Перехватываются только веб/API-порты, лобби и войс (Discord RTC `50000–65535`, Steam Voice, Vivox).
* **DPI vs Geo-IP:** локальный обход снимает фильтрацию провайдера (YouTube, Discord, Twitch, Steam, Twitter, Rutracker и др.). Для сервисов с IP-блокировкой или Geo-IP (Telegram, Spotify, ChatGPT, Aion EU) встроен автономный шлюз **Tor + Snowflake** (`127.0.0.1:9050`).

## Установка и запуск (Windows)

1. Включите **Secure DNS (DoH)** в браузере или в параметрах сети Windows (например, Cloudflare `1.1.1.1` или Google `8.8.8.8`).
2. Скачайте последний архив из [**Releases**](https://github.com/NasaRekkim/NR-BREAK/releases/latest) и распакуйте в путь без кириллицы (например, `C:\NR-BREAK`).
3. Запустите **`NR-BREAK.exe`** (приложение само запросит права администратора) — нажмите кнопку **«ПОДКЛЮЧИТЬ»** и можете закрывать окно, служба останется работать в фоне.

### Скрипты (консольный режим)
* `menu.bat` — интерактивное меню (статус, запуск, служба, тест, обновление, логи)
* `service-install.bat` / `service-remove.bat` — установка и удаление фоновой службы Windows
* `run-smart.bat` / `run-debug.bat` — ручной запуск в окне (обычный и с логом в `logs\winws2.log`)
* `check.bat` — быстрая проверка доступности сервисов
* `gateway.bat` — автономный шлюз Tor + Snowflake (`SOCKS5 127.0.0.1:9050`) для Telegram и Geo-IP
* `collect-logs.bat` — сбор диагностики и логов в zip-архив на Рабочий стол
* `update.bat` — обновление до свежего релиза с GitHub (сохраняет `lists\domains-auto.txt`)

Добавить свой домен: впишите его с новой строки в `lists/domains-bypass.txt` и перезапустите службу (`Restart-Service win-dpi-bypass`).

## Keenetic (OPKG / Entware)

Требуется OPKG и компонент системы **«Модули ядра Netfilter»** (`NFQUEUE`). Бинарники для `linux-mipsel` и `linux-arm64` уже в папке `bin/`.

```sh
chmod +x /opt/tmp/NR-BREAK/keenetic/install.sh
/opt/tmp/NR-BREAK/keenetic/install.sh
```

* Сбор логов: `/opt/dpi-bypass/collect-logs.sh`
* Обновление: `/opt/tmp/NR-BREAK/keenetic/update.sh`
* Удаление: `/opt/tmp/NR-BREAK/keenetic/uninstall.sh`

*(Если обход работает на роутере, на ПК в этой же сети его нужно выключить.)*

## Частые проблемы

* **Зависания по 5 секунд / «нет интернета» после падения VPN:** в Windows мог остаться включённым мёртвый системный прокси. Отключите его в PowerShell:
  ```powershell
  Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -Name ProxyEnable -Value 0
  ```
* **Ошибка `0x8032000a` (`FWP_E_IN_USE`):** драйвер WinDivert занят другим процессом или античитом. Выполните `Get-Process winws* | Stop-Process -Force` или перезагрузите ПК.
