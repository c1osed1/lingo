# Lingo для Mac

Текст Spotify на экране блокировки (SkyLight overlay) + перевод EN↔RU / китайский.

**Релиз:** [v1.1 — Lingo-Mac-1.1.dmg](https://github.com/c1osed1/lingo/releases/tag/v1.1)

English: [`README.md`](README.md)

<p align="center">
  <img src="../../docs/lingo/mac-lock-frosted.jpg" width="640" alt="Матовая карточка на lock screen" />
</p>
<p align="center">
  <img src="../../docs/lingo/mac-fullscreen.jpg" width="640" alt="Fullscreen текст" />
</p>

## Запуск

Лучше ставить **подписанную** копию в `/Applications` (чтобы Automation не слетала). Остальные «Lingo» в Spotlight — сборки Xcode, их не запускай.

```bash
cd macos/Lingo && ./scripts/package-dmg.sh
open /Applications/Lingo.app
```

1. Меню → **Настроить права…** → Automation → Spotify  
2. Включи Spotify → **Превью на экране**  
3. **На экране блокировки** включено **по умолчанию**  
4. **Перевод**: EN↔RU (по умолчанию) или → 中文; для китайских треков — 中文 → Русский / English  

**Закрыть превью:** `Esc`, **Скрыть превью** или `⌘⇧L`.  
Карточка на lock screen остаётся, пока экран заблокирован.

Пока Spotify **играет** на lock screen, Lingo держит дисплей включённым. Пауза или разблокировка — можно уснуть.

> Не переподписывай приложение ad-hoc — слетит TCC. Скрипт пакета оставляет `Apple Development` + team `4X82F68BG9`.

## Сборка

```bash
cd macos/Lingo
./scripts/package-dmg.sh
```

Результат: `release/Lingo-Mac-1.1.1.dmg`

## Заметки

- Приватные SkyLight API — ок для личного/теста, не App Store.  
- Нужен запущенный Spotify Desktop.  
- Client ID Spotify не нужен (AppleScript к десктоп-приложению).  
- В простое нет polling Spotify, пока нет превью / lock overlay.  
- Стекло: **Frosted** (по умолчанию) или **Liquid**; опционально **Автозапуск**.
- **macOS 27+ меню:** выпадашка — окно под иконкой (как Cursor), не системный `NSMenu`. Если иконки нет — включи Lingo в **Настройки → Строка меню**.
