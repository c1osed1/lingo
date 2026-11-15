"use client";

import { useEffect, useMemo, useState } from "react";
import {
  filterUsefulTranslations,
  guessSourceLang,
  lyricsAlreadyInTarget,
} from "@/lib/lang-detect";
import {
  getCachedLyrics,
  getCachedTranslations,
  lyricsCacheKey,
  setCachedLyrics,
  setCachedTranslations,
  translationCacheKey,
} from "@/lib/lyrics-cache";
import { parseLrc, plainToLines } from "@/lib/lyrics";
import type { AppSettings, LyricLine, LyricsState, Track } from "@/lib/types";

export function useLyrics(track: Track | undefined, settings: AppSettings) {
  const [baseLyrics, setBaseLyrics] = useState<LyricsState>({ status: "idle" });
  const [translations, setTranslations] = useState<string[]>([]);
  const [translating, setTranslating] = useState(false);

  const trackId = track?.id ?? "";
  const title = track?.title ?? "";
  const artist = track?.artist ?? "";
  const album = track?.album ?? "";
  const duration = track?.duration ?? 0;

  const cacheKey = useMemo(
    () => lyricsCacheKey({ title, artist, album, duration }),
    [title, artist, album, duration],
  );

  useEffect(() => {
    if (!trackId) {
      queueMicrotask(() => {
        setBaseLyrics({ status: "idle" });
        setTranslations([]);
        setTranslating(false);
      });
      return;
    }

    const cached = getCachedLyrics(cacheKey);
    if (cached) {
      queueMicrotask(() => {
        setBaseLyrics(cached);
        setTranslations([]);
        setTranslating(false);
      });
      return;
    }

    const controller = new AbortController();
    queueMicrotask(() => {
      setBaseLyrics({ status: "loading" });
      setTranslations([]);
      setTranslating(false);
    });

    const params = new URLSearchParams({
      track_name: title,
      artist_name: artist,
    });
    if (album) params.set("album_name", album);
    if (duration > 0) {
      params.set("duration", String(Math.round(duration)));
    }

    void (async () => {
      try {
        const response = await fetch(`/api/lyrics?${params.toString()}`, {
          signal: controller.signal,
        });

        if (response.status === 404) {
          const empty: LyricsState = {
            status: "empty",
            message: "No lyrics found on lrclib.net",
          };
          setCachedLyrics(cacheKey, empty);
          setBaseLyrics(empty);
          return;
        }

        if (!response.ok) {
          setBaseLyrics({
            status: "error",
            message: "Couldn’t load lyrics right now",
          });
          return;
        }

        const data = (await response.json()) as {
          instrumental?: boolean;
          syncedLyrics?: string | null;
          plainLyrics?: string | null;
        };

        if (data.instrumental) {
          const ready: LyricsState = {
            status: "ready",
            lines: [],
            instrumental: true,
            source: "synced",
          };
          setCachedLyrics(cacheKey, ready);
          setBaseLyrics(ready);
          return;
        }

        let lines: LyricLine[] = [];
        let source: "synced" | "plain" = "synced";

        if (data.syncedLyrics) {
          lines = parseLrc(data.syncedLyrics);
          source = "synced";
        } else if (data.plainLyrics) {
          lines = plainToLines(data.plainLyrics);
          source = "plain";
        }

        if (lines.length === 0) {
          const empty: LyricsState = {
            status: "empty",
            message: "Lyrics record has no text",
          };
          setCachedLyrics(cacheKey, empty);
          setBaseLyrics(empty);
          return;
        }

        const ready: LyricsState = {
          status: "ready",
          lines,
          instrumental: false,
          source,
        };
        setCachedLyrics(cacheKey, ready);
        setBaseLyrics(ready);
      } catch (error) {
        if ((error as Error).name === "AbortError") return;
        setBaseLyrics({
          status: "error",
          message: "Couldn’t load lyrics right now",
        });
      }
    })();

    return () => controller.abort();
  }, [trackId, title, artist, album, duration, cacheKey]);

  const readyLines =
    baseLyrics.status === "ready" && !baseLyrics.instrumental
      ? baseLyrics.lines
      : null;
  const lineTextKey = readyLines
    ? readyLines.map((line) => line.text).join("\n")
    : "";

  useEffect(() => {
    if (!readyLines) {
      queueMicrotask(() => {
        setTranslations([]);
        setTranslating(false);
      });
      return;
    }

    const linesSnapshot = readyLines.map((line) => line.text);
    const joined = linesSnapshot.join("\n");
    const alreadyTarget = lyricsAlreadyInTarget(joined, settings.targetLang);
    const effectiveSource = guessSourceLang(joined, settings.sourceLang);

    if (
      !settings.autoTranslate ||
      settings.sourceLang === settings.targetLang ||
      effectiveSource === settings.targetLang ||
      alreadyTarget
    ) {
      queueMicrotask(() => {
        setTranslations([]);
        setTranslating(false);
      });
      return;
    }

    const tKey = translationCacheKey(
      cacheKey,
      effectiveSource,
      settings.targetLang,
      lineTextKey,
    );
    const cached = getCachedTranslations(tKey);
    if (cached) {
      queueMicrotask(() => {
        setTranslations(
          filterUsefulTranslations(linesSnapshot, cached),
        );
        setTranslating(false);
      });
      return;
    }

    const controller = new AbortController();
    queueMicrotask(() => setTranslating(true));

    void (async () => {
      try {
        const response = await fetch("/api/translate", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          signal: controller.signal,
          body: JSON.stringify({
            lines: linesSnapshot,
            sourceLang: effectiveSource,
            targetLang: settings.targetLang,
          }),
        });

        if (!response.ok) {
          setTranslating(false);
          return;
        }

        const data = (await response.json()) as { translations?: string[] };
        const next = filterUsefulTranslations(
          linesSnapshot,
          data.translations ?? [],
        );
        setCachedTranslations(tKey, next);
        setTranslations(next);
      } catch (error) {
        if ((error as Error).name === "AbortError") return;
      } finally {
        if (!controller.signal.aborted) setTranslating(false);
      }
    })();

    return () => controller.abort();
  }, [
    cacheKey,
    lineTextKey,
    readyLines,
    settings.autoTranslate,
    settings.sourceLang,
    settings.targetLang,
  ]);

  const lyrics = useMemo<LyricsState>(() => {
    if (baseLyrics.status !== "ready") return baseLyrics;
    if (!settings.autoTranslate || translations.length === 0) return baseLyrics;

    const hasAny = translations.some(Boolean);
    if (!hasAny) return baseLyrics;

    return {
      ...baseLyrics,
      lines: baseLyrics.lines.map((line, index) => ({
        ...line,
        translation: translations[index] || undefined,
      })),
    };
  }, [baseLyrics, settings.autoTranslate, translations]);

  return { lyrics, translating };
}
