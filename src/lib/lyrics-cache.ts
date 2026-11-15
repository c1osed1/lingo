import type { LyricLine, LyricsState } from "@/lib/types";

const LYRICS_PREFIX = "lyrics-player:lyrics:v1:";
const TRANSLATE_PREFIX = "lyrics-player:translate:v1:";
const MAX_ENTRIES = 80;

type CacheIndex = { keys: string[]; updatedAt: number };

function safeStorage(): Storage | null {
  if (typeof window === "undefined") return null;
  try {
    return window.localStorage;
  } catch {
    return null;
  }
}

function readIndex(storage: Storage, indexKey: string): string[] {
  try {
    const raw = storage.getItem(indexKey);
    if (!raw) return [];
    const parsed = JSON.parse(raw) as CacheIndex;
    return Array.isArray(parsed.keys) ? parsed.keys : [];
  } catch {
    return [];
  }
}

function touchIndex(storage: Storage, indexKey: string, key: string) {
  const keys = readIndex(storage, indexKey).filter((item) => item !== key);
  keys.push(key);
  while (keys.length > MAX_ENTRIES) {
    const oldest = keys.shift();
    if (oldest) storage.removeItem(oldest);
  }
  const payload: CacheIndex = { keys, updatedAt: Date.now() };
  storage.setItem(indexKey, JSON.stringify(payload));
}

function normalizePart(value: string): string {
  return value.trim().toLowerCase().replace(/\s+/g, " ");
}

export function lyricsCacheKey(input: {
  title: string;
  artist: string;
  album: string;
  duration: number;
}): string {
  const duration = input.duration > 0 ? Math.round(input.duration) : 0;
  return [
    normalizePart(input.title),
    normalizePart(input.artist),
    normalizePart(input.album),
    String(duration),
  ].join("|");
}

export function translationCacheKey(
  lyricsKey: string,
  sourceLang: string,
  targetLang: string,
  lineTextKey: string,
): string {
  return [lyricsKey, sourceLang, targetLang, lineTextKey].join("::");
}

export function getCachedLyrics(key: string): LyricsState | null {
  const storage = safeStorage();
  if (!storage) return null;
  try {
    const raw = storage.getItem(LYRICS_PREFIX + key);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as LyricsState;
    if (!parsed || typeof parsed !== "object" || !("status" in parsed)) {
      return null;
    }
    return parsed;
  } catch {
    return null;
  }
}

export function setCachedLyrics(key: string, value: LyricsState) {
  const storage = safeStorage();
  if (!storage) return;
  if (value.status === "loading" || value.status === "idle") return;
  try {
    const fullKey = LYRICS_PREFIX + key;
    storage.setItem(fullKey, JSON.stringify(value));
    touchIndex(storage, LYRICS_PREFIX + "__index", fullKey);
  } catch {
    // Quota / private mode — ignore
  }
}

export function getCachedTranslations(key: string): string[] | null {
  const storage = safeStorage();
  if (!storage) return null;
  try {
    const raw = storage.getItem(TRANSLATE_PREFIX + key);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as { translations?: string[] };
    return Array.isArray(parsed.translations) ? parsed.translations : null;
  } catch {
    return null;
  }
}

export function setCachedTranslations(key: string, translations: string[]) {
  const storage = safeStorage();
  if (!storage) return;
  try {
    const fullKey = TRANSLATE_PREFIX + key;
    storage.setItem(fullKey, JSON.stringify({ translations }));
    touchIndex(storage, TRANSLATE_PREFIX + "__index", fullKey);
  } catch {
    // ignore
  }
}

export type { LyricLine };
