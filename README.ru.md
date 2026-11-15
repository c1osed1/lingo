<p align="center">
  <img src="docs/lingo/icon.png" width="96" height="96" alt="Lingo" />
</p>

<h1 align="center">Lingo</h1>

<p align="center">
  <strong>Полноэкранный текст Spotify на iPhone — с тихим автопереводом.</strong><br/>
  На экране только строка, смысл и обложка на фоне.
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="LICENSE">MIT</a> ·
  <a href="ios/LyricNow/INSTALL.md">Установка</a> ·
  <a href="https://github.com/c1osed1/lingo/releases">Releases</a>
</p>

<p align="center">
  <img src="docs/lingo/screenshot-lyrics.png" width="260" alt="Скриншот Lingo" />
</p>

---

## Зачем

Встроенный текст в Spotify бывает пустым — и без перевода.  
iOS ещё и не даёт сторонним приложениям читать Control Center / Now Playing у Spotify.

**Lingo** подключается через официальный **App Remote**, тянет synced-строки с [lrclib.net](https://lrclib.net) и показывает тихий перевод EN↔RU под каждой строкой. Обложка уходит в блюр на фон.

| Есть | Нет |
| --- | --- |
| Karaoke-тайминг | Плейлисты / поиск |
| Автоперевод EN↔RU (+ фоллбеки) | Реклама / аккаунты / шум |
| Тап по строке → seek в Spotify | Дев-баннеры и дебаг |
| Блюр обложки трека | Лишние настройки |

---

## Что нужно

- iPhone + Mac с Xcode  
- Установленный [Spotify](https://www.spotify.com/) (**Premium** — так устроен App Remote)  
- Бесплатный Apple ID (Personal Team ≈ **7 дней**, потом пересборка)  
- Spotify Developer **Client ID** (Secret не нужен)

---

## Быстрый старт

### 1. Spotify Dashboard

1. [Создай приложение](https://developer.spotify.com/dashboard)  
2. Включи **iOS**  
3. Redirect URI: `lyricnow://callback`  
4. Bundle ID: `app.lingo.ios`  
5. **User Management** → добавь email своего Spotify (режим разработки)  
6. Скопируй **Client ID**

### 2. Сборка и запуск

```bash
git clone https://github.com/c1osed1/lingo.git
cd lingo
open ios/LyricNow/LyricNow.xcodeproj
```

В Xcode:

1. Дождись пакета **SpotifyiOS** (SPM)  
2. Signing → свой Apple ID (Personal Team)  
3. Подключи iPhone → включи **Режим разработчика**  
4. **Product → Run**

Первый запуск: вставь **Client ID** → Далее.  
Один раз доверь сертификат: **Настройки → Основные → VPN и управление устройством**.

> Долгий тап по экрану с текстом сбрасывает Client ID.

Подробно: [`ios/LyricNow/INSTALL.md`](ios/LyricNow/INSTALL.md)

---

## IPA / Releases

Готовый **`.ipa`** (когда выложен) — в [Releases](https://github.com/c1osed1/lingo/releases).

- Client ID вводится **в приложении**, в бинарь не зашит  
- Development IPA всё равно нужно подписать под *своё* устройство  
- Самый простой путь: **Run из Xcode**

---

## Структура

```text
lingo/
├── ios/LyricNow/     # Lingo iPhone — SwiftUI + Spotify App Remote
├── macos/Lingo/      # Lingo Mac — текст на экране блокировки (SkyLight)
├── docs/lingo/       # Иконка и скриншоты
├── src/              # Опциональный веб-плеер (локальные файлы)
├── README.md         # English
└── README.ru.md      # Русский
```

### Mac (экран блокировки)

Menu-bar приложение: текст Spotify + перевод на **lock screen** (как Atoll, через SkyLight).

DMG: [Releases](https://github.com/c1osed1/lingo/releases) → `Lingo-Mac-1.0.dmg`  
Сборка: `cd macos/Lingo && ./scripts/package-dmg.sh`

### Опционально: веб-плеер

Локальный плеер файлов с тем же karaoke + переводом:

```bash
npm install
npm run dev   # http://127.0.0.1:3457
```

---

## Фичи

- Synced-текст с lrclib, тихий EN↔RU под строкой  
- Цепочка перевода: **MyMemory → Google GTX → Lingva**, плюс кэш на диске  
- Тап по synced-строке → seek в Spotify  
- Мягкий фейд текста в блюр обложки  

## Стек

- **SwiftUI**  
- [Spotify iOS SDK](https://github.com/spotify/ios-sdk) (App Remote)  
- [lrclib.net](https://lrclib.net) — synced lyrics  
- MyMemory / Google GTX / Lingva — фоллбеки перевода  

---

## Лицензия

Код — [MIT](LICENSE).

Spotify®, обложки, аудио и тексты песен принадлежат правообладателям и **не** покрываются этой лицензией. API/SDK Spotify — по [Developer Terms](https://developer.spotify.com/terms).
