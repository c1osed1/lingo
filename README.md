<p align="center">
  <img src="docs/lingo/icon.png" width="96" height="96" alt="Lingo" />
</p>

<h1 align="center">Lingo</h1>

<p align="center">
  <strong>Spotify lyrics on iPhone & Mac — with quiet EN↔RU translation.</strong><br/>
  Just the line, the meaning, and the cover.
</p>

<p align="center">
  <a href="README.ru.md">Русский</a> ·
  <a href="LICENSE">MIT</a> ·
  <a href="ios/LyricNow/INSTALL.md">Install guide</a> ·
  <a href="https://github.com/c1osed1/lingo/releases">Releases</a>
</p>

<p align="center">
  <img src="docs/lingo/screenshot-lyrics.png" width="260" alt="Lingo screenshot" />
</p>

---

## Why

Spotify’s built-in lyrics aren’t always there — and they don’t translate.  
iOS also won’t let third-party apps read Control Center / Now Playing for Spotify.

**Lingo** talks to Spotify (App Remote on iPhone, AppleScript on Mac), pulls synced lines from [lrclib.net](https://lrclib.net), and shows a soft EN↔RU translation under each line.

| You get | You don’t get |
| --- | --- |
| Karaoke-timed lyrics | Playlists / search UI |
| Auto EN↔RU translation (+ fallbacks) | Ads / accounts / clutter |
| Tap a line to seek (iOS) | Dev banners & debug chrome |
| Mac lock-screen lyrics card | Web junk |

---

## Requirements (iPhone)

- iPhone + Mac with Xcode  
- [Spotify](https://www.spotify.com/) installed (**Premium** — App Remote)  
- Free Apple ID (Personal Team signing ≈ **7 days**, then rebuild)  
- Spotify Developer **Client ID** (secret not needed)

---

## Quick start (iPhone)

### 1. Spotify Dashboard

1. [Create an app](https://developer.spotify.com/dashboard)  
2. Enable **iOS**  
3. Redirect URI: `lyricnow://callback`  
4. Bundle ID: `app.lingo.ios`  
5. **User Management** → add your Spotify email (dev mode)  
6. Copy **Client ID**

### 2. Build & run

```bash
git clone https://github.com/c1osed1/lingo.git
cd lingo
open ios/LyricNow/LyricNow.xcodeproj
```

In Xcode: wait for **SpotifyiOS**, sign with your Apple ID, run on device.  
First launch: paste **Client ID**. Trust the developer cert once.

Full walkthrough: [`ios/LyricNow/INSTALL.md`](ios/LyricNow/INSTALL.md)

---

## Mac

Menu-bar app with a compact lyrics card (under the clock / above the password field on the lock screen).

```bash
cd macos/Lingo
./scripts/package-dmg.sh
open /Applications/Lingo.app
```

1. **Настроить права…** → Automation → Spotify  
2. Preview from the menu bar  
3. Lock-screen overlay is off by default  

Close overlay: `Esc` / **Закрыть** / `⌘⇧L`.

---

## Project layout

```text
lingo/
├── ios/LyricNow/   # iPhone
├── macos/Lingo/    # Mac
├── docs/lingo/     # Icon & screenshots
├── README.md
└── README.ru.md
```

---

## Features

- Synced lyrics from lrclib + soft EN↔RU  
- Translation chain: **MyMemory → Google GTX → Lingva** + on-device cache  
- iOS: tap a synced line to seek  
- Mac: SkyLight lock-screen card (Atoll-style private API)

## Stack

- **SwiftUI** / AppKit  
- [Spotify iOS SDK](https://github.com/spotify/ios-sdk) (iPhone)  
- [lrclib.net](https://lrclib.net)  
- MyMemory / Google GTX / Lingva  

---

## License

Code is [MIT](LICENSE).

Spotify®, cover art, audio, and song lyrics belong to their respective owners and are **not** covered by this license.
