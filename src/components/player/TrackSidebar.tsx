"use client";

import type { Track } from "@/lib/types";
import { Button } from "@/components/ui/button";
import { Music2, Trash2, X } from "lucide-react";

type TrackSidebarProps = {
  tracks: Track[];
  currentId?: string;
  open: boolean;
  onClose: () => void;
  onSelect: (id: string) => void;
  onRemove: (id: string) => void;
};

export function TrackSidebar({
  tracks,
  currentId,
  open,
  onClose,
  onSelect,
  onRemove,
}: TrackSidebarProps) {
  return (
    <>
      <div
        className={`fixed inset-0 z-40 bg-black/50 transition-opacity md:hidden ${
          open ? "opacity-100" : "pointer-events-none opacity-0"
        }`}
        onClick={onClose}
      />
      <aside
        className={`library-panel fixed inset-y-3 left-3 z-50 flex w-[min(100%-1.5rem,19rem)] flex-col rounded-[24px] transition-transform duration-300 ease-out md:static md:z-0 md:m-3 md:w-72 md:translate-x-0 ${
          open ? "translate-x-0" : "-translate-x-[120%] md:translate-x-0"
        }`}
      >
        <div className="flex items-center justify-between px-5 pt-5 pb-3">
          <div>
            <p className="text-[11px] font-medium tracking-[0.14em] text-white/35 uppercase">
              Library
            </p>
            <h2 className="text-lg font-semibold tracking-tight text-white">
              {tracks.length} {tracks.length === 1 ? "song" : "songs"}
            </h2>
          </div>
          <Button
            variant="ghost"
            size="icon"
            className="rounded-full text-white/70 hover:bg-white/10 md:hidden"
            onClick={onClose}
            aria-label="Close library"
          >
            <X className="size-5" />
          </Button>
        </div>

        <div className="flex-1 overflow-y-auto px-2.5 pb-5">
          {tracks.length === 0 ? (
            <div className="mx-2 mt-3 rounded-2xl bg-white/[0.04] px-4 py-8 text-center">
              <Music2 className="mx-auto size-6 text-white/25" />
              <p className="mt-3 text-sm text-white/40">
                Drop audio or press Open
              </p>
            </div>
          ) : (
            <ul className="space-y-0.5">
              {tracks.map((track) => {
                const active = track.id === currentId;
                return (
                  <li key={track.id}>
                    <div
                      className={`group flex items-center gap-3 rounded-2xl px-2 py-2 transition-colors ${
                        active ? "bg-white/10" : "hover:bg-white/[0.05]"
                      }`}
                    >
                      <button
                        type="button"
                        className="flex min-w-0 flex-1 items-center gap-3 text-left"
                        onClick={() => onSelect(track.id)}
                      >
                        <div className="relative size-10 shrink-0 overflow-hidden rounded-xl bg-white/10">
                          {track.pictureUrl ? (
                            // eslint-disable-next-line @next/next/no-img-element
                            <img
                              src={track.pictureUrl}
                              alt=""
                              className="size-full object-cover"
                            />
                          ) : (
                            <div className="flex size-full items-center justify-center">
                              <Music2 className="size-4 text-white/35" />
                            </div>
                          )}
                        </div>
                        <div className="min-w-0">
                          <p className="truncate text-[14px] font-medium text-white">
                            {track.title}
                          </p>
                          <p className="truncate text-[12px] text-white/45">
                            {track.artist}
                          </p>
                        </div>
                      </button>
                      <Button
                        variant="ghost"
                        size="icon-sm"
                        className="rounded-full text-white/40 opacity-0 transition-opacity group-hover:opacity-100 hover:bg-white/10 hover:text-white"
                        onClick={() => onRemove(track.id)}
                        aria-label={`Remove ${track.title}`}
                      >
                        <Trash2 className="size-3.5" />
                      </Button>
                    </div>
                  </li>
                );
              })}
            </ul>
          )}
        </div>
      </aside>
    </>
  );
}
