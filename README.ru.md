<p align="center">
  <img src="docs/lingo/icon.png" width="96" height="96" alt="Lingo" />
</p>

<h1 align="center">Lingo</h1>

<p align="center">
  <strong>Текст Spotify на iPhone и Mac — с тихим переводом EN↔RU.</strong><br/>
  Только строка, смысл и обложка.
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
iOS ещё и не даёт читать Control Center / Now Playing у Spotify.

**Lingo** подключается к Spotify (App Remote на iPhone, AppleScript на Mac), тянет synced-строки с [lrclib.net](https://lrclib.net) и показывает тихий EN↔RU.

| Есть | Нет |
| --- | --- |
| Karaoke-тайминг | Плейлисты / поиск |
| Автоперевод EN↔RU (+ фоллбеки) | Реклама / аккаунты / шум |
| Тап по строке → seek (iOS) | Дев-баннеры |
| Карточка на lock screen Mac | Веб-морда |

---

## iPhone

См. [`ios/LyricNow/INSTALL.md`](ios/LyricNow/INSTALL.md) и английский README — Client ID, Bundle `app.lingo.ios`, redirect `lyricnow://callback`.

---

## Mac

```bash
cd macos/Lingo
./scripts/package-dmg.sh
open /Applications/Lingo.app
```

Сначала **Настроить права…** → Automation → Spotify.  
Превью из menu bar. Lock screen выключен по умолчанию.  
Закрыть оверлей: `Esc` / **Закрыть** / `⌘⇧L`.

---

## Структура

```text
lingo/
├── ios/LyricNow/   # iPhone
├── macos/Lingo/    # Mac
├── docs/lingo/
├── README.md
└── README.ru.md
```

---

## Лицензия

Код — [MIT](LICENSE). Spotify® и тексты песен — у правообладателей.
