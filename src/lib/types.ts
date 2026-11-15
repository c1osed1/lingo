export type Track = {
  id: string;
  file: File;
  url: string;
  title: string;
  artist: string;
  album: string;
  duration: number;
  pictureUrl?: string;
};

export type LyricLine = {
  time: number;
  text: string;
  translation?: string;
};

export type LyricsState =
  | { status: "idle" }
  | { status: "loading" }
  | { status: "empty"; message: string }
  | { status: "error"; message: string }
  | { status: "ready"; lines: LyricLine[]; instrumental: boolean; source: "synced" | "plain" };

export type AppSettings = {
  sourceLang: string;
  targetLang: string;
  autoTranslate: boolean;
  showTranslation: boolean;
};

export const DEFAULT_SETTINGS: AppSettings = {
  sourceLang: "en",
  targetLang: "ru",
  autoTranslate: true,
  showTranslation: true,
};

export const LANGUAGE_OPTIONS = [
  { value: "ru", label: "Русский" },
  { value: "en", label: "English" },
  { value: "uk", label: "Українська" },
  { value: "es", label: "Español" },
  { value: "fr", label: "Français" },
  { value: "de", label: "Deutsch" },
  { value: "it", label: "Italiano" },
  { value: "pt", label: "Português" },
  { value: "pl", label: "Polski" },
  { value: "tr", label: "Türkçe" },
  { value: "ja", label: "日本語" },
  { value: "ko", label: "한국어" },
  { value: "zh", label: "中文" },
] as const;

/** Same list both ways — translate RU→EN, EN→RU, etc. */
export const TARGET_LANGUAGE_OPTIONS = LANGUAGE_OPTIONS;
