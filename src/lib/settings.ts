import { DEFAULT_SETTINGS, type AppSettings } from "@/lib/types";

const STORAGE_KEY = "lyrics-player-settings-v1";
const listeners = new Set<() => void>();

let cachedSnapshot: AppSettings = DEFAULT_SETTINGS;
let cachedRaw: string | null = null;
let hydrated = false;

function emit(): void {
  listeners.forEach((listener) => listener());
}

function readRaw(): string | null {
  if (typeof window === "undefined") return null;
  try {
    return window.localStorage.getItem(STORAGE_KEY);
  } catch {
    return null;
  }
}

function parseSettings(raw: string | null): AppSettings {
  if (!raw) return DEFAULT_SETTINGS;
  try {
    const parsed = JSON.parse(raw) as Partial<AppSettings>;
    return {
      ...DEFAULT_SETTINGS,
      ...parsed,
    };
  } catch {
    return DEFAULT_SETTINGS;
  }
}

/** Stable snapshot for useSyncExternalStore — same reference until data changes. */
export function loadSettings(): AppSettings {
  if (typeof window === "undefined") return DEFAULT_SETTINGS;

  const raw = readRaw();
  if (hydrated && raw === cachedRaw) {
    return cachedSnapshot;
  }

  cachedRaw = raw;
  cachedSnapshot = parseSettings(raw);
  hydrated = true;
  return cachedSnapshot;
}

export function saveSettings(settings: AppSettings): void {
  if (typeof window === "undefined") return;
  const raw = JSON.stringify(settings);
  window.localStorage.setItem(STORAGE_KEY, raw);
  cachedRaw = raw;
  cachedSnapshot = settings;
  hydrated = true;
  emit();
}

export function subscribeSettings(listener: () => void): () => void {
  listeners.add(listener);

  const onStorage = (event: StorageEvent) => {
    if (event.key !== STORAGE_KEY) return;
    cachedRaw = null;
    hydrated = false;
    emit();
  };

  window.addEventListener("storage", onStorage);
  return () => {
    listeners.delete(listener);
    window.removeEventListener("storage", onStorage);
  };
}

export function getServerSettings(): AppSettings {
  return DEFAULT_SETTINGS;
}
