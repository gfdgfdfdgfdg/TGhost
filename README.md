# TGhost — iOS-клиент Telegram с ghost-режимом

Репозиторий из двух частей:

- `poc/` — быстрая проверка поведения API на Windows (Telethon):
  чтение без `readHistory`, статус offline, метаданные устройства.
- `ios/` — нативное приложение SwiftUI + официальная **TDLib** (JSON-протокол),
  сборка unsigned IPA в GitHub Actions, установка через Sideloadly.

> Сторонний клиент. Не связан с Telegram. Ghost-режим использует штатные
> возможности API (`viewMessages` с `forceRead:false`, `online = false`),
> без патчей чужих приложений и без имитации официального клиента.

## iOS-приложение

Экраны: вход (телефон → код → 2FA), список чатов, переписка, настройки.
Устройство в «Активных сессиях» — `Android / Android 14`, клиент `TGhost 0.1.0`.

Подробности: [ios/README.md](ios/README.md).

### Сборка

```bash
gh workflow run "Build TGhost"      # или просто push в main
gh run watch
gh run download <run-id> -n TGhost-unsigned-ipa -D dist
```

Workflow: `.github/workflows/build-ios.yml` — `macos-latest`, XcodeGen,
`xcodebuild -sdk iphoneos` (arm64, unsigned), упаковка `Payload/TGhost.app`,
проверки `plutil`/`lipo`, SHA-256, артефакт, Release по тегу `v*`.

## PoC

```powershell
cd poc
.\.venv\Scripts\Activate.ps1
python ghost_probe.py --hold 120
```

Требуется свой Apple ID/аккаунт Telegram — код входа вводится только локально.

## Безопасность

- `poc/config_local.py`, `poc/session/`, `session/` — в `.gitignore`.
- `api_hash` в `ios/TGhost/App/Secrets.swift` засветился в переписке:
  перед распространением перегенерируй на my.telegram.org.
- Никакие сертификаты и пароли в репозитории не хранятся.
