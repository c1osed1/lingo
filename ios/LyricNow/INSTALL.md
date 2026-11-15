# Lingo — install on iPhone (free signing ≈ 7 days)

[Русская версия ниже ↓](#lingo--установка-на-iphone-бесплатная-подпись--7-дней)

You need a **Mac with Xcode**, a cable, and an Apple ID. Personal Team cert lasts about **7 days**, then rebuild.

## 1. Spotify Client ID

1. https://developer.spotify.com/dashboard → Create app  
2. Redirect URI: `lyricnow://callback`  
3. Bundle ID: `app.lingo.ios`  
4. User Management → add your Spotify email  
5. Copy **Client ID** (no Secret)

You can paste the Client ID **in the app** on first launch.  
Optional for Xcode-only builds:

```bash
cd ios/LyricNow
cp Secrets.xcconfig.example Secrets.xcconfig
# set SPOTIFY_CLIENT_ID=...
```

## 2. Xcode → iPhone

1. Open `LyricNow.xcodeproj`  
2. Wait for **SpotifyiOS** (SPM)  
3. Signing: Personal Team, Bundle ID `app.lingo.ios`  
4. iPhone: Developer Mode on  
5. Product → Run  

## 3. Trust

Settings → General → VPN & Device Management → Trust.

## 4. Use

Spotify (Premium) playing → open **Lingo** → allow access.  
Tap a synced line to seek. Long-press the lyrics screen to reset Client ID.

## After 7 days

Run again from Xcode. That’s Apple’s free signing limit.

---

# Lingo — установка на iPhone (бесплатная подпись ≈ 7 дней)

Нужен **Mac с Xcode**, кабель и Apple ID. Personal Team живёт около **7 дней**, потом пересобери.

## 1. Spotify Client ID

1. https://developer.spotify.com/dashboard → Create app  
2. Redirect URI: `lyricnow://callback`  
3. Bundle ID: `app.lingo.ios`  
4. User Management → свой Spotify email  
5. Скопируй **Client ID** (Secret не нужен)

Client ID можно вставить **в приложении** при первом запуске.  
Опционально для сборки из Xcode:

```bash
cd ios/LyricNow
cp Secrets.xcconfig.example Secrets.xcconfig
# SPOTIFY_CLIENT_ID=...
```

## 2. Xcode → iPhone

1. Открой `LyricNow.xcodeproj`  
2. Дождись **SpotifyiOS** (SPM)  
3. Signing: Personal Team, Bundle ID `app.lingo.ios`  
4. Режим разработчика на iPhone  
5. Product → Run  

## 3. Доверие

Настройки → Основные → VPN и управление устройством → Доверять.

## 4. Использование

Spotify (Premium) играет → открой **Lingo** → разреши доступ.  
Тап по synced-строке — перемотка. Долгий тап по экрану сбрасывает Client ID.

## Через 7 дней

Снова **Run** из Xcode. Так устроена бесплатная подпись Apple.
