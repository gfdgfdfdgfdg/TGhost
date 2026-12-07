#!/usr/bin/env python3
"""TGhost PoC — читаем, не отмечая прочитанным, и не показываемся онлайн.

Штатные вызовы Telegram API, без патчей и приватных методов.
Запуск:  python ghost_probe.py [--chat X] [--hold SECONDS]
"""

from __future__ import annotations

import argparse
import asyncio
import getpass
import os
import sys
from pathlib import Path

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")

from telethon import TelegramClient, events
from telethon.errors import SessionPasswordNeededError
from telethon.tl.functions.account import UpdateStatusRequest

ROOT = Path(__file__).resolve().parent
SESSION_DIR = ROOT.parent / "session"
SESSION_PATH = SESSION_DIR / "ghost"

# Учётные данные берём из окружения или из локального config.local.py (в .gitignore).
API_ID = os.environ.get("TG_API_ID")
API_HASH = os.environ.get("TG_API_HASH")

if (ROOT / "config.local.py").exists():
    sys.path.insert(0, str(ROOT))
    import config_local  # type: ignore

    API_ID = API_ID or str(getattr(config_local, "API_ID", ""))
    API_HASH = API_HASH or str(getattr(config_local, "API_HASH", ""))

# Профили метаданных, которые клиент передаёт при авторизации.
# По требованию владельца проекта по умолчанию — Android.
# Важно: это идентичность НАШЕГО клиента (TGhost), а не имитация официального
# приложения Telegram — за имитацию отзывают api_id.
DEVICE_PROFILES = {
    "android": {
        "device_model": "Android",
        "system_version": "Android 14",
        "app_version": "TGhost 1.0.0",
        "lang_code": "en",
    },
    "ios": {
        "device_model": "TGhost",
        "system_version": "iOS 18.0",
        "app_version": "TGhost 1.0.0",
        "lang_code": "en",
    },
}

DEVICE = DEVICE_PROFILES["android"]


def die(message: str) -> None:
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


async def ensure_login(client: TelegramClient) -> None:
    if await client.is_user_authorized():
        return

    phone = input("Телефон (+7...): ").strip()
    if not phone:
        die("номер не введён")

    await client.send_code_request(phone)
    code = input("Код из Telegram: ").strip()

    try:
        await client.sign_in(phone=phone, code=code)
    except SessionPasswordNeededError:
        password = getpass.getpass("Пароль 2FA (ввод скрыт): ")
        await client.sign_in(password=password)


async def set_offline(client: TelegramClient) -> None:
    """Скрыть «онлайн»: сервер видит только «был(а) недавно»."""
    try:
        await client(UpdateStatusRequest(offline=True))
    except Exception as exc:  # сеть/лимиты — не критично для PoC
        print(f"[warn] offline status: {exc}")


async def pick_entity(client: TelegramClient, query: str | None):
    dialogs = await client.get_dialogs(limit=50)

    if query:
        needle = query.lower().lstrip("@")
        for dialog in dialogs:
            name = (dialog.name or "").lower()
            username = (getattr(dialog.entity, "username", "") or "").lower()
            if needle in name or needle == username or query == str(dialog.id):
                return dialog.entity
        die(f"чат «{query}» не найден среди первых 50 диалогов")

    for dialog in dialogs:
        if dialog.unread_count:
            return dialog.entity
    return dialogs[0].entity if dialogs else None


async def dump(client: TelegramClient, entity, limit: int = 15) -> None:
    if entity is None:
        print("диалогов нет")
        return

    title = getattr(entity, "title", None) or getattr(entity, "first_name", "") or "?"
    print(f"\n=== {title} ===")

    # get_history синхронизирует историю с сервера, но НЕ вызывает readHistory.
    messages = await client.get_messages(entity, limit=limit)
    for message in reversed(messages):
        direction = "→" if message.out else "←"
        text = (message.message or "").replace("\n", " ")
        if len(text) > 70:
            text = text[:67] + "..."
        kind = "media" if message.media else "text"
        print(f"  {direction} [{message.id:>6}] {message.date:%H:%M} {kind:>5}  {text}")

    unread = [m for m in messages if not m.out]
    print(f"\nпрочитано локально: {len(unread)} входящих; readHistory НЕ отправлялся")


async def hold(client: TelegramClient, entity, seconds: int) -> None:
    print(f"\nДержу соединение {seconds} с, статус offline, read-ack выключен...")

    @client.on(events.NewMessage)
    async def on_new(event):  # noqa: ANN001
        if entity is not None and event.chat_id != getattr(entity, "id", None):
            return
        text = (event.raw_text or "").replace("\n", " ")
        if len(text) > 70:
            text = text[:67] + "..."
        print(f"  [new] {event.date:%H:%M:%S}  {text}")
        # намеренно не вызываем send_read_acknowledge / mark_read

    deadline = asyncio.get_running_loop().time() + seconds
    while asyncio.get_running_loop().time() < deadline:
        await asyncio.sleep(15)
        await set_offline(client)

    print("готово: ни одно сообщение не отмечено прочитанным")


async def main() -> None:
    parser = argparse.ArgumentParser(description="TGhost PoC")
    parser.add_argument("--chat", help="username, телефон, ID или часть названия")
    parser.add_argument("--hold", type=int, default=0, help="секунды удержания соединения")
    parser.add_argument("--limit", type=int, default=15, help="сколько сообщений показать")
    parser.add_argument(
        "--device",
        choices=sorted(DEVICE_PROFILES),
        default="android",
        help="профиль метаданных устройства (по умолчанию android)",
    )
    args = parser.parse_args()

    global DEVICE
    DEVICE = DEVICE_PROFILES[args.device]

    if not API_ID or not API_HASH:
        die(
            "нет API_ID/API_HASH: задай переменные окружения TG_API_ID и TG_API_HASH "
            "или создай poc/config.local.py с API_ID и API_HASH"
        )

    SESSION_DIR.mkdir(parents=True, exist_ok=True)

    client = TelegramClient(str(SESSION_PATH), int(API_ID), API_HASH, **DEVICE)
    await client.connect()

    try:
        await ensure_login(client)
        await set_offline(client)

        me = await client.get_me()
        print(f"аккаунт: {me.first_name or ''} @{me.username or me.id}")
        print(f"устройство в сессии: {DEVICE['device_model']} / {DEVICE['system_version']}")

        entity = await pick_entity(client, args.chat)
        await dump(client, entity, args.limit)

        if args.hold > 0:
            await hold(client, entity, args.hold)
        else:
            await set_offline(client)
    finally:
        await client.disconnect()


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        print("\nпрервано")
