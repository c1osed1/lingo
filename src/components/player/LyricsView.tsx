"use client";

import { useLayoutEffect, useRef, useState } from "react";
import { findActiveLineIndex } from "@/lib/lyrics";
import type { LyricsState } from "@/lib/types";
import { Button } from "@/components/ui/button";
import { Loader2, Music2, Pencil } from "lucide-react";

type LyricsViewProps = {
  lyrics: LyricsState;
  currentTime: number;
  showTranslation: boolean;
  translating: boolean;
  searchedAs?: { title: string; artist: string };
  onEditMeta?: () => void;
};

/**
 * Karaoke like K-Connect / Apple Music:
 * - fixed font size (no wrap jump on activate)
 * - scroll by measured line heights so long + translated lines stay spaced
 * - active line stays vertically centered
 */
export function LyricsView({
  lyrics,
  currentTime,
  showTranslation,
  translating,
  searchedAs,
  onEditMeta,
}: LyricsViewProps) {
  const rawActive =
    lyrics.status === "ready" ? findActiveLineIndex(lyrics.lines, currentTime) : -1;
  // Before the first timestamp, keep the first line in focus
  const activeIndex = rawActive < 0 && lyrics.status === "ready" ? 0 : rawActive;
  const translationKey =
    lyrics.status === "ready"
      ? lyrics.lines.map((line) => line.translation ?? "").join("\0")
      : "";

  const viewportRef = useRef<HTMLDivElement>(null);
  const activeRef = useRef<HTMLDivElement>(null);
  const [offset, setOffset] = useState(0);
  const [ready, setReady] = useState(false);

  const lineCount = lyrics.status === "ready" ? lyrics.lines.length : 0;
  const isInstrumental =
    lyrics.status === "ready" ? lyrics.instrumental : false;

  useLayoutEffect(() => {
    if (lyrics.status !== "ready" || isInstrumental || lineCount === 0) {
      return;
    }

    const viewport = viewportRef.current;
    const active = activeRef.current;
    if (!viewport || !active) return;

    const next =
      active.offsetTop + active.offsetHeight / 2 - viewport.clientHeight / 2;
    setOffset(next);
    setReady(true);
  }, [
    activeIndex,
    lineCount,
    showTranslation,
    translationKey,
    lyrics.status,
    isInstrumental,
  ]);

  if (lyrics.status === "idle") {
    return (
      <EmptyState
        title="Выбери трек"
        subtitle="Открой файлы с ПК — подтянем synced lyrics с lrclib.net"
      />
    );
  }

  if (lyrics.status === "loading") {
    return (
      <div className="flex h-full flex-col items-center justify-center gap-3 text-white/50">
        <Loader2 className="size-7 animate-spin" />
        <p className="text-[15px]">Ищем текст…</p>
        {searchedAs ? (
          <p className="max-w-sm text-center text-sm text-white/30">
            {searchedAs.artist} — {searchedAs.title}
          </p>
        ) : null}
      </div>
    );
  }

  if (lyrics.status === "error" || lyrics.status === "empty") {
    return (
      <EmptyState
        title={lyrics.message}
        subtitle={
          searchedAs
            ? `Искали: ${searchedAs.artist} — ${searchedAs.title}`
            : "Поправь название и артиста"
        }
        action={
          onEditMeta ? (
            <Button
              variant="secondary"
              className="glass-chip mt-5 rounded-full text-white"
              onClick={onEditMeta}
            >
              <Pencil className="size-3.5" />
              Править теги
            </Button>
          ) : null
        }
      />
    );
  }

  if (lyrics.instrumental) {
    return (
      <EmptyState
        title="Instrumental"
        subtitle="У трека нет текста"
        action={
          onEditMeta ? (
            <Button
              variant="secondary"
              className="glass-chip mt-5 rounded-full text-white"
              onClick={onEditMeta}
            >
              <Pencil className="size-3.5" />
              Править теги
            </Button>
          ) : null
        }
      />
    );
  }

  return (
    <div className="relative h-full overflow-hidden">
      {translating ? (
        <div className="glass-chip absolute top-4 right-4 z-10 rounded-full px-3 py-1 text-xs text-white/55">
          Перевод…
        </div>
      ) : null}

      <div
        ref={viewportRef}
        className="lyrics-scroll-area absolute inset-0 overflow-hidden px-5 sm:px-10 lg:px-14"
      >
        <div
          className="mx-auto flex w-full max-w-3xl flex-col items-stretch gap-7 py-[42%] sm:gap-8"
          style={{
            transform: `translate3d(0, ${-offset}px, 0)`,
            transition: ready
              ? "transform 0.45s cubic-bezier(0.22, 1, 0.36, 1)"
              : "none",
            willChange: "transform",
          }}
        >
          {lyrics.lines.map((line, index) => {
            const distance = index - activeIndex;
            const isActive = index === activeIndex;
            const abs = Math.abs(distance);

            let opacity = 0.18;
            let scale = 0.94;
            let color = "rgba(255,255,255,0.28)";

            if (isActive) {
              opacity = 1;
              scale = 1;
              color = "#ffffff";
            } else if (abs === 1) {
              opacity = distance < 0 ? 0.55 : 0.4;
              scale = 0.97;
              color =
                distance < 0
                  ? "rgba(255,255,255,0.55)"
                  : "rgba(255,255,255,0.4)";
            } else if (abs === 2) {
              opacity = 0.26;
              scale = 0.95;
              color = "rgba(255,255,255,0.28)";
            }

            return (
              <div
                key={`${line.time}-${index}`}
                ref={isActive ? activeRef : undefined}
                className="lyric-line w-full min-w-0 origin-left"
                style={{
                  opacity,
                  transform: `scale(${scale})`,
                  transition:
                    "opacity 0.35s ease-out, transform 0.35s ease-out, color 0.35s ease-out",
                }}
              >
                <p
                  className="lyric-text w-full min-w-0 text-left font-bold tracking-[-0.01em]"
                  style={{ color }}
                >
                  {line.text || " "}
                </p>
                {showTranslation && line.translation ? (
                  <p
                    className="lyric-translation mt-1.5 w-full min-w-0 text-left font-semibold tracking-[-0.01em]"
                    style={{
                      color: isActive
                        ? "rgba(255,255,255,0.42)"
                        : "rgba(255,255,255,0.22)",
                    }}
                  >
                    {line.translation}
                  </p>
                ) : null}
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
}

function EmptyState({
  title,
  subtitle,
  action,
}: {
  title: string;
  subtitle: string;
  action?: React.ReactNode;
}) {
  return (
    <div className="flex h-full flex-col items-center justify-center gap-3 px-6 text-center">
      <div className="glass-chip flex size-14 items-center justify-center rounded-full">
        <Music2 className="size-6 text-white/40" />
      </div>
      <div>
        <p className="text-lg font-semibold tracking-tight text-white/85">
          {title}
        </p>
        <p className="mt-1 max-w-sm text-[15px] text-white/40">{subtitle}</p>
        {action}
      </div>
    </div>
  );
}
