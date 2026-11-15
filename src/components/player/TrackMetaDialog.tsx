"use client";

import { useState } from "react";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Label } from "@/components/ui/label";
import type { Track } from "@/lib/types";

type TrackMetaDialogProps = {
  track?: Track;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onSave: (meta: { title: string; artist: string; album: string }) => void;
};

export function TrackMetaDialog({
  track,
  open,
  onOpenChange,
  onSave,
}: TrackMetaDialogProps) {
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="glass-panel gap-0 overflow-hidden rounded-[24px] border-0 p-0 text-white sm:max-w-md">
        {track ? (
          <TrackMetaForm
            key={`${track.id}-${open ? "open" : "closed"}`}
            track={track}
            onCancel={() => onOpenChange(false)}
            onSave={(meta) => {
              onSave(meta);
              onOpenChange(false);
            }}
          />
        ) : null}
      </DialogContent>
    </Dialog>
  );
}

function TrackMetaForm({
  track,
  onCancel,
  onSave,
}: {
  track: Track;
  onCancel: () => void;
  onSave: (meta: { title: string; artist: string; album: string }) => void;
}) {
  const [title, setTitle] = useState(track.title);
  const [artist, setArtist] = useState(track.artist);
  const [album, setAlbum] = useState(track.album);

  return (
    <>
      <DialogHeader className="px-6 py-5">
        <DialogTitle className="text-xl font-semibold tracking-tight text-white">
          Track info
        </DialogTitle>
        <DialogDescription className="text-[15px] text-white/45">
          lrclib ищет по названию и артисту. Если файл из Загрузок без тегов —
          поправь поля.
        </DialogDescription>
      </DialogHeader>

      <form
        className="space-y-4 px-6 py-5"
        onSubmit={(event) => {
          event.preventDefault();
          onSave({
            title: title.trim() || "Unknown track",
            artist: artist.trim() || "Unknown artist",
            album: album.trim(),
          });
        }}
      >
        <div className="space-y-2">
          <Label htmlFor="track-title" className="text-white">
            Title
          </Label>
          <input
            id="track-title"
            value={title}
            onChange={(event) => setTitle(event.target.value)}
            className="glass-input h-11 w-full rounded-xl px-3 text-[15px]"
            placeholder="Song title"
            autoFocus
          />
        </div>
        <div className="space-y-2">
          <Label htmlFor="track-artist" className="text-white">
            Artist
          </Label>
          <input
            id="track-artist"
            value={artist}
            onChange={(event) => setArtist(event.target.value)}
            className="glass-input h-11 w-full rounded-xl px-3 text-[15px]"
            placeholder="Artist name"
          />
        </div>
        <div className="space-y-2">
          <Label htmlFor="track-album" className="text-white">
            Album
          </Label>
          <input
            id="track-album"
            value={album}
            onChange={(event) => setAlbum(event.target.value)}
            className="glass-input h-11 w-full rounded-xl px-3 text-[15px]"
            placeholder="Optional"
          />
        </div>

        <DialogFooter className="border-0 bg-transparent p-0 pt-2">
          <Button
            type="button"
            variant="ghost"
            className="rounded-full text-white/70 hover:bg-white/10 hover:text-white"
            onClick={onCancel}
          >
            Cancel
          </Button>
          <Button
            type="submit"
            className="rounded-full bg-white text-black hover:bg-white/90"
          >
            Find lyrics
          </Button>
        </DialogFooter>
      </form>
    </>
  );
}
