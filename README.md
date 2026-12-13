<p align="center">
  <img src="docs/lingo/icon.png" width="96" height="96" alt="Lingo" />
</p>

<h1 align="center">Lingo</h1>

<p align="center">
  <strong>Spotify lyrics on iPhone & Mac — with quiet EN↔RU / Chinese translation.</strong><br/>
  Karaoke lines, soft meaning, cover behind them.
</p>

<p align="center">
  <a href="README.ru.md">Русский</a> ·
  <a href="LICENSE">MIT</a> ·
  <a href="ios/LyricNow/INSTALL.md">iPhone install</a> ·
  <a href="macos/Lingo/README.md">Mac</a> ·
  <a href="macos/Lingo/README.ru.md">Mac RU</a> ·
  <a href="https://github.com/c1osed1/lingo/releases">Releases</a>
</p>

<p align="center">
  <img src="docs/lingo/screenshot-lyrics.png" width="220" alt="Lingo on iPhone" />
</p>

---

## Why

Spotify’s built-in lyrics aren’t always there — and they don’t translate.  
iOS also won’t let third-party apps read Control Center / Now Playing for Spotify.

**Lingo** talks to Spotify (App Remote on iPhone, AppleScript on Mac), pulls synced lines from [lrclib.net](https://lrclib.net), and shows a soft translation under each line (EN↔RU by default, or into Chinese / from Chinese).

| You get | You don’t get |
| --- | --- |
| Karaoke-timed lyrics | Playlists / search UI |
| Auto EN↔RU / Chinese translation (+ fallbacks) | Ads / accounts / clutter |
| Tap a line to seek | Dev banners & debug chrome |
| Mac lock-screen lyrics card | Web junk |

---

## Platforms

| | iPhone | Mac |
| --- | --- | --- |
| Spotify | App Remote (Premium) | Desktop AppleScript |
| UI | Fullscreen lyrics + blur cover | Menu bar + lock-screen glass card |
| Seek | Tap a synced line | Tap a line / scrub progress |
| Client ID | Required (in-app) | Not needed |
| Latest build | Run from Xcode / IPA in Releases | [**Lingo-Mac-1.1.dmg**](https://github.com/c1osed1/lingo/releases/tag/v1.1) |

---

## Mac

Compact glass card on the lock screen (under the clock / above the password field). Tap the cover to expand Apple Music–style. While Spotify is **playing**, the display stays awake; pause or unlock to let it sleep.

<p align="center">
  <img src="docs/lingo/mac-lock-frosted.jpg" width="720" alt="Lingo Mac — frosted glass on lock screen" />
</p>
<p align="center"><sub>Lock screen · Frosted glass</sub></p>

<p align="center">
  <img src="docs/lingo/mac-lock-liquid.jpg" width="720" alt="Lingo Mac — liquid glass on lock screen" />
</p>
<p align="center"><sub>Lock screen · Liquid glass</sub></p>

<p align="center">
  <img src="docs/lingo/mac-fullscreen.jpg" width="720" alt="Lingo Mac — fullscreen lyrics" />
</p>
<p align="center"><sub>Fullscreen expand · cover + scrolling lyrics</sub></p>

**Download:** [Lingo Mac 1.1](https://github.com/c1osed1/lingo/releases/tag/v1.1) → `Lingo-Mac-1.1.dmg`

Or build from source:

```bash
cd macos/Lingo
./scripts/package-dmg.sh
open /Applications/Lingo.app
```

1. Menu → **Setup permissions…** → Automation → Spotify  
2. **On-screen preview** to try the card  
3. **Show on lock screen** is **on** by default  
4. Menu → **Translation**: EN↔RU or → Chinese; for Chinese lyrics pick → Russian / → English  

Close preview: `Esc` / **Hide preview** / `⌘⇧L`. Lock card stays while the screen is locked.

Details: [`macos/Lingo/README.md`](macos/Lingo/README.md)

---

## iPhone

### Requirements

- iPhone + Mac with Xcode  
- [Spotify](https://www.spotify.com/) (**Premium** — App Remote)  
- Free Apple ID (Personal Team ≈ **7 days**, then rebuild)  
- Spotify Developer **Client ID** (secret not needed)

### Spotify Dashboard

1. [Create an app](https://developer.spotify.com/dashboard)  
2. Enable **iOS**  
3. Redirect URI: `lyricnow://callback`  
4. Bundle ID: `app.lingo.ios`  
5. **User Management** → add your Spotify email (dev mode)  
6. Copy **Client ID**

### Build & run

```bash
git clone https://github.com/c1osed1/lingo.git
cd lingo
open ios/LyricNow/LyricNow.xcodeproj
```

In Xcode: wait for **SpotifyiOS**, sign with your Apple ID, run on device.  
First launch: paste **Client ID**. Trust the developer cert once.

Full walkthrough: [`ios/LyricNow/INSTALL.md`](ios/LyricNow/INSTALL.md)

---

## Project layout

```text
lingo/
├── ios/LyricNow/   # iPhone (SwiftUI + Spotify App Remote)
├── macos/Lingo/    # Mac (menu bar + SkyLight lock overlay)
├── docs/lingo/     # Icon & screenshots
├── README.md
└── README.ru.md
```

---

## Features

- Synced lyrics from lrclib + soft EN↔RU or Chinese  
- Translation: **Yandex / Google batch** (fast) → MyMemory / Lingva fallback + on-device cache  
- iOS: fullscreen karaoke, tap line to seek, globe button for translation mode  
- Mac: Frosted / Liquid glass, expand/collapse, display wake while playing, menu translation switcher  

## Stack

- **SwiftUI** / AppKit  
- [Spotify iOS SDK](https://github.com/spotify/ios-sdk) (iPhone)  
- [lrclib.net](https://lrclib.net)  
- Yandex / Google GTX / MyMemory / Lingva  

---

## License

Code is [MIT](LICENSE).

Spotify®, cover art, audio, and song lyrics belong to their respective owners and are **not** covered by this license.
