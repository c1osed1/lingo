<p align="center">
  <img src="docs/lingo/icon.png" width="96" height="96" alt="Lingo" />
</p>

<h1 align="center">Lingo</h1>

<p align="center">
  <strong>Текст Spotify на iPhone и Mac — с тихим переводом EN↔RU / китайский.</strong><br/>
  Строка, смысл и обложка.
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="LICENSE">MIT</a> ·
  <a href="ios/LyricNow/INSTALL.md">Установка iPhone</a> ·
  <a href="macos/Lingo/README.ru.md">Mac</a> ·
  <a href="macos/Lingo/README.md">Mac EN</a> ·
  <a href="https://github.com/c1osed1/lingo/releases">Releases</a>
</p>

<p align="center">
  <img src="docs/lingo/screenshot-lyrics.png" width="220" alt="Lingo на iPhone" />
</p>

---

## Зачем

Встроенный текст в Spotify бывает пустым — и без перевода.  
iOS ещё и не даёт читать Control Center / Now Playing у Spotify.

**Lingo** подключается к Spotify (App Remote на iPhone, AppleScript на Mac), тянет synced-строки с [lrclib.net](https://lrclib.net) и показывает тихий перевод под строкой (EN↔RU по умолчанию, или в китайский / с китайского).

| Есть | Нет |
| --- | --- |
| Karaoke-тайминг | Плейлисты / поиск |
| Автоперевод EN↔RU / китайский (+ фоллбеки) | Реклама / аккаунты / шум |
| Тап по строке → seek | Дев-баннеры |
| Карточка на lock screen Mac | Веб-морда |

---

## Платформы

| | iPhone | Mac |
| --- | --- | --- |
| Spotify | App Remote (Premium) | Desktop AppleScript |
| UI | Fullscreen + blur обложки | Menu bar + glass-карточка на lock screen |
| Seek | Тап по строке | Тап / scrub прогресса |
| Client ID | Нужен (в приложении) | Не нужен |
| Сборка | Xcode / IPA в Releases | [**Lingo-Mac-1.1.dmg**](https://github.com/c1osed1/lingo/releases/tag/v1.1) |

---

## Mac

Компактная glass-карточка на экране блокировки. Тап по обложке — expand как в Apple Music. Пока Spotify **играет**, дисплей не гаснет; на паузе или после разблокировки — может уснуть.

<p align="center">
  <img src="docs/lingo/mac-lock-frosted.jpg" width="720" alt="Lingo Mac — матовое стекло на lock screen" />
</p>
<p align="center"><sub>Экран блокировки · Матовое стекло</sub></p>

<p align="center">
  <img src="docs/lingo/mac-lock-liquid.jpg" width="720" alt="Lingo Mac — liquid glass на lock screen" />
</p>
<p align="center"><sub>Экран блокировки · Liquid glass</sub></p>

<p align="center">
  <img src="docs/lingo/mac-fullscreen.jpg" width="720" alt="Lingo Mac — fullscreen текст" />
</p>
<p align="center"><sub>Fullscreen · обложка + скролл лирики</sub></p>

**Скачать:** [Lingo Mac 1.1](https://github.com/c1osed1/lingo/releases/tag/v1.1) → `Lingo-Mac-1.1.dmg`

Или из исходников:

```bash
cd macos/Lingo
./scripts/package-dmg.sh
open /Applications/Lingo.app
```

1. **Настроить права…** → Automation → Spotify  
2. **Превью на экране**  
3. **На экране блокировки** включено **по умолчанию**  
4. Меню → **Перевод**: EN↔RU или → 中文; для китайских треков — 中文 → Русский / English  

Закрыть превью: `Esc` / **Скрыть превью** / `⌘⇧L`. Карточка на lock screen остаётся, пока экран заблокирован.

Подробнее: [`macos/Lingo/README.ru.md`](macos/Lingo/README.ru.md)

---

## iPhone

См. [`ios/LyricNow/INSTALL.md`](ios/LyricNow/INSTALL.md):

- Bundle `app.lingo.ios`  
- Redirect `lyricnow://callback`  
- Client ID из [Spotify Dashboard](https://developer.spotify.com/dashboard)  
- Подпись Personal Team ≈ 7 дней  

```bash
open ios/LyricNow/LyricNow.xcodeproj
```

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

## Возможности

- Synced lyrics с lrclib + тихий EN↔RU или китайский  
- Перевод: **Yandex / Google batch** (быстро) → MyMemory / Lingva + кэш  
- iOS: fullscreen karaoke, seek по тапу, кнопка 🌐 для режима перевода  
- Mac: Frosted / Liquid glass, expand, экран не гаснет пока играет, переключатель перевода в меню  

---

## Лицензия

Код — [MIT](LICENSE). Spotify® и тексты песен — у правообладателей.
