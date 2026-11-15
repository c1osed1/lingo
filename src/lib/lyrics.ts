import type { LyricLine } from "@/lib/types";

const LRC_LINE = /^\[(\d{1,3}):(\d{2})(?:\.(\d{1,3}))?\](.*)$/;

const JUNK_PATTERNS = [
  /\((?:official(?:\s+(?:video|audio|lyric(?:s)?\s*video)?)?|lyrics?|lyric\s*video|audio|visualizer|hd|hq|4k|music\s*video|mv|live|remix|explicit|clean)\)/gi,
  /\[(?:official(?:\s+(?:video|audio))?|lyrics?|audio|hd|hq|4k|explicit|clean)\]/gi,
  /\b(?:official(?:\s+(?:video|audio|lyrics?))?|lyrics?\s*video|visualizer|music\s*video)\b/gi,
  /\byoutube\b/gi,
  /\s{2,}/g,
];

export function cleanTrackText(value: string): string {
  let text = value.trim();
  for (const pattern of JUNK_PATTERNS) {
    text = text.replace(pattern, " ");
  }
  return text.replace(/\s{2,}/g, " ").trim();
}

export function parseLrc(syncedLyrics: string): LyricLine[] {
  const lines: LyricLine[] = [];

  for (const raw of syncedLyrics.split(/\r?\n/)) {
    const trimmed = raw.trim();
    if (!trimmed) continue;

    const match = trimmed.match(LRC_LINE);
    if (!match) continue;

    const minutes = Number(match[1]);
    const seconds = Number(match[2]);
    const fraction = match[3] ?? "0";
    const millis =
      fraction.length === 1
        ? Number(fraction) * 100
        : fraction.length === 2
          ? Number(fraction) * 10
          : Number(fraction.padEnd(3, "0").slice(0, 3));

    const text = match[4].trim();
    if (!text) continue;

    lines.push({
      time: minutes * 60 + seconds + millis / 1000,
      text,
    });
  }

  return lines.sort((a, b) => a.time - b.time);
}

export function plainToLines(plainLyrics: string): LyricLine[] {
  return plainLyrics
    .split(/\r?\n/)
    .map((text) => text.trim())
    .filter(Boolean)
    .map((text, index) => ({ time: index * 4, text }));
}

export function findActiveLineIndex(lines: LyricLine[], currentTime: number): number {
  if (lines.length === 0) return -1;

  let low = 0;
  let high = lines.length - 1;
  let active = -1;

  while (low <= high) {
    const mid = Math.floor((low + high) / 2);
    if (lines[mid].time <= currentTime) {
      active = mid;
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }

  return active;
}

export function formatTime(seconds: number): string {
  if (!Number.isFinite(seconds) || seconds < 0) return "0:00";
  const mins = Math.floor(seconds / 60);
  const secs = Math.floor(seconds % 60);
  return `${mins}:${secs.toString().padStart(2, "0")}`;
}

export function guessMetaFromFilename(filename: string): {
  title: string;
  artist: string;
} {
  let base = filename.replace(/\.[^.]+$/, "").trim();
  base = cleanTrackText(base);

  const separators = [" - ", " – ", " — ", " —", "–", " — ", "_-_", " — ", " | "];

  for (const sep of separators) {
    if (base.includes(sep)) {
      const parts = base.split(sep).map((part) => part.trim()).filter(Boolean);
      if (parts.length >= 2) {
        const artist = cleanTrackText(parts[0]);
        const title = cleanTrackText(parts.slice(1).join(" - "));
        if (artist && title) return { artist, title };
      }
    }
  }

  // "Artist_Title" or "01. Title"
  const numbered = base.match(/^\d{1,3}[\s._-]+(.+)$/);
  if (numbered?.[1]) {
    return { title: cleanTrackText(numbered[1]), artist: "Unknown artist" };
  }

  return {
    title: cleanTrackText(base) || "Unknown track",
    artist: "Unknown artist",
  };
}

export function isUnknownArtist(artist: string): boolean {
  const value = artist.trim().toLowerCase();
  return !value || value === "unknown artist" || value === "unknown" || value === "артист";
}
