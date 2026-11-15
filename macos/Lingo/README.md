# Lingo for Mac

Lock-screen Spotify lyrics (Atoll-style SkyLight overlay) + EN↔RU translation.

## Run

Prefer the **signed** copy in `/Applications` (so Automation rights stick):

```bash
cd macos/Lingo && ./scripts/package-dmg.sh
open /Applications/Lingo.app
```

1. Menu → **Настроить права…** → Automation → Spotify (+ Accessibility).  
2. Play Spotify → **Превью на экране**.  
3. Lock-screen overlay is **off by default**.

**Close overlay:** `Esc`, **Закрыть**, click outside, or `⌘⇧L`.

> Do **not** ad-hoc re-sign the app — that resets TCC. The package script keeps `Apple Development` + team `4X82F68BG9`.

## Build

```bash
cd macos/Lingo
./scripts/package-dmg.sh
```

Output: `release/Lingo-Mac-1.1.dmg`

## Notes

- Uses private SkyLight APIs (same family as Atoll) — fine for personal/test builds, not App Store.  
- Spotify Desktop must be running.  
- No Spotify Client ID needed (AppleScript to the desktop app).
