# Lingo for Mac

Lock-screen Spotify lyrics (SkyLight overlay) + EN↔RU / Chinese translation.

**Release:** [v1.1 — Lingo-Mac-1.1.dmg](https://github.com/c1osed1/lingo/releases/tag/v1.1)

Русская версия: [`README.ru.md`](README.ru.md)

<p align="center">
  <img src="../../docs/lingo/mac-lock-frosted.jpg" width="640" alt="Frosted lock card" />
</p>
<p align="center">
  <img src="../../docs/lingo/mac-fullscreen.jpg" width="640" alt="Fullscreen lyrics" />
</p>

## Run

Prefer the **signed** copy in `/Applications` (so Automation rights stick). Ignore other “Lingo” hits in Spotlight — those are Xcode build leftovers.

```bash
cd macos/Lingo && ./scripts/package-dmg.sh
open /Applications/Lingo.app
```

1. Menu → **Setup permissions…** → Automation → Spotify  
2. Play Spotify → **On-screen preview**  
3. **Show on lock screen** is **on** by default  
4. **Translation**: EN↔RU (default) or → Chinese; for Chinese lyrics pick → Russian / → English  

**Close preview:** `Esc`, **Hide preview**, or `⌘⇧L`.  
The lock card stays while the screen is locked.

While Spotify is **playing** on the lock screen, Lingo holds a display-wake assertion so the panel doesn’t go dark. Pause or unlock to release it.

> Do **not** ad-hoc re-sign the app — that resets TCC. The package script keeps `Apple Development` + team `4X82F68BG9`.

## Build

```bash
cd macos/Lingo
./scripts/package-dmg.sh
```

Output: `release/Lingo-Mac-1.1.1.dmg`

## Notes

- Private SkyLight APIs — fine for personal/test builds, not App Store.  
- Spotify Desktop must be running.  
- No Spotify Client ID (AppleScript to the desktop app).  
- Idle: no Spotify polling unless preview or lock overlay is active.  
- Glass: **Frosted** (default) or **Liquid**; optional **Launch at login**.
- **macOS 27+ menu bar:** Lingo uses a **window-style extra** (panel under the icon, like Cursor), not `NSMenu`. MenuBarAgent often highlights `NSStatusItem.menu` without presenting it. If the icon is missing, allow Lingo in **System Settings → Menu Bar**.
