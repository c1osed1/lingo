"use client";

import { Button } from "@/components/ui/button";
import { Slider } from "@/components/ui/slider";
import { formatTime } from "@/lib/lyrics";
import type { AppSettings, Track } from "@/lib/types";
import {
  ListMusic,
  Music2,
  Pause,
  Pencil,
  Play,
  SkipBack,
  SkipForward,
} from "lucide-react";
import { SettingsDialog } from "@/components/player/SettingsDialog";

type PlayerDockProps = {
  track?: Track;
  playing: boolean;
  currentTime: number;
  duration: number;
  settings: AppSettings;
  onSettingsChange: (settings: AppSettings) => void;
  onTogglePlay: () => void;
  onSeek: (time: number) => void;
  onPrev: () => void;
  onNext: () => void;
  onOpenLibrary: () => void;
  onOpenFiles: () => void;
  onEditMeta: () => void;
  canPrev: boolean;
  canNext: boolean;
};

export function PlayerDock({
  track,
  playing,
  currentTime,
  duration,
  settings,
  onSettingsChange,
  onTogglePlay,
  onSeek,
  onPrev,
  onNext,
  onOpenLibrary,
  onOpenFiles,
  onEditMeta,
  canPrev,
  canNext,
}: PlayerDockProps) {
  const safeDuration = duration > 0 ? duration : track?.duration || 0;

  return (
    <div className="pointer-events-none absolute inset-x-0 bottom-0 z-30 px-3 pb-[max(0.75rem,env(safe-area-inset-bottom))] sm:px-5 sm:pb-5">
      <div className="glass-panel pointer-events-auto mx-auto max-w-3xl rounded-[24px] px-3 py-3 sm:px-4 sm:py-3.5">
        <div className="mb-2.5 flex items-center gap-3">
          <div className="relative size-12 shrink-0 overflow-hidden rounded-[14px] bg-white/10 sm:size-14">
            {track?.pictureUrl ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img
                src={track.pictureUrl}
                alt=""
                className="size-full object-cover"
              />
            ) : (
              <div className="flex size-full items-center justify-center">
                <Music2 className="size-5 text-white/50" />
              </div>
            )}
          </div>

          <button
            type="button"
            className="min-w-0 flex-1 text-left"
            onClick={onEditMeta}
            disabled={!track}
          >
            <p className="truncate text-[14px] font-semibold text-white sm:text-[15px]">
              {track?.title ?? "Нет трека"}
            </p>
            <p className="truncate text-[12px] text-white/55 sm:text-[13px]">
              {track?.artist ?? "Открой файлы с компьютера"}
            </p>
          </button>

          <div className="hidden items-center gap-0.5 sm:flex">
            <Button
              variant="ghost"
              size="icon"
              className="rounded-full text-white/80 hover:bg-white/10 hover:text-white"
              onClick={onEditMeta}
              disabled={!track}
              aria-label="Edit track info"
            >
              <Pencil className="size-4" />
            </Button>
            <Button
              variant="ghost"
              size="icon"
              className="rounded-full text-white/80 hover:bg-white/10 hover:text-white"
              onClick={onOpenLibrary}
              aria-label="Library"
            >
              <ListMusic className="size-5" />
            </Button>
            <SettingsDialog settings={settings} onChange={onSettingsChange} />
            <Button
              variant="secondary"
              className="glass-chip ml-1 rounded-full px-4 text-white"
              onClick={onOpenFiles}
            >
              Open
            </Button>
          </div>
        </div>

        <div className="seek-bar space-y-1 px-0.5">
          <Slider
            value={[Math.min(currentTime, safeDuration || 0)]}
            min={0}
            max={Math.max(safeDuration, 0.1)}
            step={0.1}
            disabled={!track}
            onValueChange={(value) => {
              const next = Array.isArray(value) ? value[0] : 0;
              onSeek(next);
            }}
            className="w-full"
          />
          <div className="flex justify-between px-0.5 text-[11px] tabular-nums text-white/40">
            <span>{formatTime(currentTime)}</span>
            <span>{formatTime(safeDuration)}</span>
          </div>
        </div>

        <div className="mt-1 flex items-center justify-between sm:justify-center">
          <div className="flex items-center gap-0.5 sm:hidden">
            <Button
              variant="ghost"
              size="icon"
              className="rounded-full text-white/80 hover:bg-white/10"
              onClick={onOpenLibrary}
              aria-label="Library"
            >
              <ListMusic className="size-5" />
            </Button>
            <SettingsDialog settings={settings} onChange={onSettingsChange} />
          </div>

          <div className="flex items-center gap-5 sm:gap-8">
            <button
              type="button"
              className="text-[#d3d3d3] transition-colors hover:text-white disabled:opacity-30"
              onClick={onPrev}
              disabled={!canPrev}
              aria-label="Previous"
            >
              <SkipBack className="size-7 fill-current" />
            </button>
            <button
              type="button"
              className="text-white disabled:opacity-30"
              onClick={onTogglePlay}
              disabled={!track}
              aria-label={playing ? "Pause" : "Play"}
            >
              {playing ? (
                <Pause className="size-11 fill-current" />
              ) : (
                <Play className="size-11 fill-current pl-1" />
              )}
            </button>
            <button
              type="button"
              className="text-[#d3d3d3] transition-colors hover:text-white disabled:opacity-30"
              onClick={onNext}
              disabled={!canNext}
              aria-label="Next"
            >
              <SkipForward className="size-7 fill-current" />
            </button>
          </div>

          <Button
            variant="secondary"
            className="glass-chip rounded-full px-3 text-white sm:hidden"
            onClick={onOpenFiles}
          >
            Open
          </Button>
        </div>
      </div>
    </div>
  );
}
