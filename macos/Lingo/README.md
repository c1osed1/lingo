# Lingo for Mac

Lock-screen Spotify lyrics (Atoll-style SkyLight overlay) + EN↔RU translation.

## Run from DMG

1. Open `Lingo-Mac-1.0.dmg` → drag **Lingo** to Applications (or open directly).  
2. First launch: if Gatekeeper blocks → right-click → **Open**.  
3. Allow **Automation → Spotify** when prompted.  
4. Play Spotify → lock Mac **or** menu bar → **Превью на экране**.

Menu bar icon: text-align lines.

## Build

```bash
cd macos/Lingo
./scripts/package-dmg.sh
```

Output: `release/Lingo-Mac-1.0.dmg`

## Notes

- Uses private SkyLight APIs (same family as Atoll) — fine for personal/test builds, not App Store.  
- Spotify Desktop must be running.  
- No Spotify Client ID needed (AppleScript to the desktop app).
