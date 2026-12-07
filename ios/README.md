# TGhost — сторонний клиент Telegram с ghost-режимом

Нативный iOS-клиент на SwiftUI поверх официальной **TDLib**. Сборка — в GitHub
Actions без MacBook, установка — через Sideloadly.

> Сторонний клиент. Не связан с Telegram. Используй только со своим аккаунтом.

## Что умеет (v0.1)

- Вход по номеру: код из Telegram + облачный пароль 2FA.
- Список чатов с непрочитанными и превью последнего сообщения.
- Переписка: история, отправка текста, обновления в реальном времени.
- **Ghost-режим**: просмотр без отправки `readHistory` (`viewMessages(forceRead:false)`),
  собеседник не видит «прочитано».
- **Скрытый онлайн**: `setOption("online", false)` — статус «был(а) недавно».
- Устройство в «Активных сессиях»: **Android / Android 14**, клиент `TGhost 0.1.0`.
- Тёмная тема, иконка, офлайн-кэш TDLib (сообщения и чаты на диске).

## Архитектура

```
TGhost/
├── App/           TGhostApp, Secrets (api_id/hash)
├── Services/      TDEngine (tdjson C API), AppModel (состояние, JSON-протокол)
├── Models/        ChatSummary, MessageItem
├── Views/         Root, Login, ChatList, Chat, Settings
├── Theme/         палитра, компоненты
└── Resources/     Assets.xcassets (иконка, цвета)
```

Взаимодействие с Telegram — JSON-командами через `td_send` / `td_receive`
(модуль `TDLibFramework`, бинарный XCFramework 1.8.71). Никакой генерации
типизированных схем и приватных API.

Ключевые места:

| Файл | Что делает |
|---|---|
| `Services/TDEngine.swift` | цикл приёма, отправка JSON, маршрутизация `@extra` |
| `Services/AppModel.swift` | авторизация, чаты, история, ghost-настройки |
| `Views/ChatView.swift` | переписка, «Прочитано не будет отмечено» |
| `Views/SettingsView.swift` | переключатели ghost/online, устройство, выход |

## Сборка

```bash
cd ios
brew install xcodegen
xcodegen generate
open TGhost.xcodeproj
```

Облако: пуш в `main` → job `build-ipa` на `macos-latest` собирает arm64 unsigned
`.ipa` и кладёт артефакт `TGhost-unsigned-ipa`. Тег `v*` создаёт Release.

Сборка тянет `TDLibFramework` (~300 МБ) из GitHub Releases — первый прогон
дольше обычного, дальше работает кэш SPM.

## Установка

1. Скачать `TGhost-unsigned.ipa` из артефакта/релиза.
2. Sideloadly → IPA → свой Apple ID → Start.
3. iPhone: Настройки → Основные → VPN и управление устройством → довериться профилю.

Подпись бесплатного Apple ID живёт 7 дней; переустановка тем же Apple ID и
bundle id (`com.testlab.tghost`) сохраняет данные.

## Ограничения

- Медиа (фото/видео) пока показываются как пометки, без превью и загрузки.
- Нет пушей (бесплатная подпись их не даёт), нет секретных чатов.
- Ghost-режим не обходит серверную логику Telegram, а использует штатные
  возможности API: `viewMessages` с `force_read: false` и `online = false`.
- `api_hash` в `Secrets.swift` засветился в переписке — перед публикацией
  перегенерируй его на my.telegram.org.
- Имитации официального приложения нет: устройство подписано как `Android`,
  приложение — `TGhost`.
