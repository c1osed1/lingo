<p align="center">
  <img src="docs/lingo/icon.png" width="96" height="96" alt="Lingo" />
</p>

<h1 align="center">Lingo</h1>

<p align="center">
  <strong>Fullscreen Spotify lyrics on iPhone — with quiet auto-translation.</strong><br/>
  Nothing else on the screen. Just the line, the meaning, and the cover behind it.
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

**Lingo** talks to Spotify through the official **App Remote** SDK, pulls synced lines from [lrclib.net](https://lrclib.net), and shows a soft EN↔RU translation under each line. Album art blurs into the background.

| You get | You don’t get |
| --- | --- |
| Karaoke-timed lyrics | Playlists / search UI |
| Auto EN↔RU translation (+ fallbacks) | Ads / accounts / clutter |
| Tap a line to seek in Spotify | Dev banners & debug chrome |
| Blurred track artwork | Settings clutter |

---

## Requirements

- iPhone + Mac with Xcode  
- [Spotify](https://www.spotify.com/) installed (**Premium** — App Remote)  
- Free Apple ID (Personal Team signing ≈ **7 days**, then rebuild)  
- Spotify Developer **Client ID** (secret not needed)

---

## Quick start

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

In Xcode:

1. Wait for SPM package **SpotifyiOS**  
2. Signing → your Apple ID (Personal Team)  
3. Plug in iPhone → enable **Developer Mode**  
4. **Product → Run**

First launch: paste your **Client ID** → Continue.  
Trust the developer cert once: **Settings → General → VPN & Device Management**.

> Long-press the lyrics screen to reset Client ID.

Full walkthrough: [`ios/LyricNow/INSTALL.md`](ios/LyricNow/INSTALL.md)

---

## IPA / Releases

Prebuilt **`.ipa`** (when published) lives in [Releases](https://github.com/c1osed1/lingo/releases).

- Client ID is entered **in the app** — not baked into the binary  
- Development IPA still needs a Mac/signing for *your* device  
- Easiest path for most people: **Run from Xcode**

---

## Project layout

```text
lingo/
├── ios/LyricNow/     # Lingo iPhone — SwiftUI + Spotify App Remote
├── macos/Lingo/      # Lingo Mac — lock-screen lyrics (SkyLight)
├── docs/lingo/       # Icon & screenshots
├── src/              # Optional web lyrics player (local files)
├── README.md         # English
└── README.ru.md      # Русский
```

### Mac (lock screen)

Menu-bar app: Spotify lyrics + translation on the **lock screen** (Atoll-style private SkyLight host).

DMG: [Releases](https://github.com/c1osed1/lingo/releases) → `Lingo-Mac-1.0.dmg`  
Build: `cd macos/Lingo && ./scripts/package-dmg.sh`

### Optional: web player

Local file player with the same karaoke + translate idea:

```bash
npm install
npm run dev   # http://127.0.0.1:3457
```

---

## Features

- Synced lyrics from lrclib, soft EN↔RU under each line  
- Translation chain: **MyMemory → Google GTX → Lingva**, with on-device disk cache  
- Tap a synced line → seek Spotify  
- Edge fade into the cover blur  

## Stack

- **SwiftUI**  
- [Spotify iOS SDK](https://github.com/spotify/ios-sdk) (App Remote)  
- [lrclib.net](https://lrclib.net) — synced lyrics  
- MyMemory / Google GTX / Lingva — translation fallbacks  

---

## License

Code is [MIT](LICENSE).

Spotify®, cover art, audio, and song lyrics belong to their respective owners and are **not** covered by this license. Use Spotify APIs under the [Developer Terms](https://developer.spotify.com/terms).
