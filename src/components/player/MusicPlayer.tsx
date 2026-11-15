"use client";

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { LyricsView } from "@/components/player/LyricsView";
import { PlayerDock } from "@/components/player/PlayerDock";
import { TrackMetaDialog } from "@/components/player/TrackMetaDialog";
import { TrackSidebar } from "@/components/player/TrackSidebar";
import { useLyrics } from "@/hooks/use-lyrics";
import { useSettings } from "@/hooks/use-settings";
import {
  AUDIO_ACCEPT,
  createTrackFromFile,
  revokeTrack,
} from "@/lib/tracks";
import type { Track } from "@/lib/types";
import { FolderOpen, Music2 } from "lucide-react";
import { Button } from "@/components/ui/button";

export function MusicPlayer() {
  const audioRef = useRef<HTMLAudioElement | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);

  const [tracks, setTracks] = useState<Track[]>([]);
  const [currentId, setCurrentId] = useState<string>();
  const [playing, setPlaying] = useState(false);
  const [currentTime, setCurrentTime] = useState(0);
  const [duration, setDuration] = useState(0);
  const [libraryOpen, setLibraryOpen] = useState(false);
  const [dragging, setDragging] = useState(false);
  const [metaOpen, setMetaOpen] = useState(false);
  const [settings, setSettings] = useSettings();

  const currentIndex = useMemo(
    () => tracks.findIndex((t) => t.id === currentId),
    [tracks, currentId],
  );
  const currentTrack = currentIndex >= 0 ? tracks[currentIndex] : undefined;
  const { lyrics, translating } = useLyrics(currentTrack, settings);
  const showArt =
    !!currentTrack &&
    (lyrics.status !== "ready" ||
      lyrics.instrumental ||
      lyrics.lines.length === 0);

  const addFiles = useCallback(async (files: FileList | File[]) => {
    const audioFiles = Array.from(files).filter(
      (file) =>
        file.type.startsWith("audio/") ||
        /\.(mp3|m4a|aac|flac|wav|ogg|opus|webm)$/i.test(file.name),
    );
    if (audioFiles.length === 0) return;

    const created = await Promise.all(audioFiles.map(createTrackFromFile));
    setTracks((prev) => [...prev, ...created]);
    setCurrentId((prev) => prev ?? created[0]?.id);
    setLibraryOpen(true);

    const first = created[0];
    if (first && /unknown/i.test(first.artist)) {
      setMetaOpen(true);
    }
  }, []);

  const updateTrackMeta = useCallback(
    (meta: { title: string; artist: string; album: string }) => {
      if (!currentId) return;
      setTracks((prev) =>
        prev.map((track) =>
          track.id === currentId ? { ...track, ...meta } : track,
        ),
      );
    },
    [currentId],
  );

  const removeTrack = useCallback(
    (id: string) => {
      setTracks((prev) => {
        const target = prev.find((t) => t.id === id);
        if (target) revokeTrack(target);
        const next = prev.filter((t) => t.id !== id);
        if (currentId === id) {
          const idx = prev.findIndex((t) => t.id === id);
          const fallback = next[idx] ?? next[idx - 1] ?? next[0];
          setCurrentId(fallback?.id);
          if (!fallback) {
            setPlaying(false);
            setCurrentTime(0);
            setDuration(0);
          }
        }
        return next;
      });
    },
    [currentId],
  );

  useEffect(() => {
    const audio = audioRef.current;
    if (!audio || !currentTrack) return;

    audio.src = currentTrack.url;
    audio.load();
    setCurrentTime(0);
    setDuration(currentTrack.duration || 0);

    if (playing) {
      void audio.play().catch(() => setPlaying(false));
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [currentTrack?.id]);

  useEffect(() => {
    const audio = audioRef.current;
    if (!audio) return;
    if (playing) {
      void audio.play().catch(() => setPlaying(false));
    } else {
      audio.pause();
    }
  }, [playing]);

  const onTogglePlay = () => {
    if (!currentTrack) return;
    setPlaying((prev) => !prev);
  };

  const onSeek = (time: number) => {
    const audio = audioRef.current;
    if (!audio) return;
    audio.currentTime = time;
    setCurrentTime(time);
  };

  const playAt = (index: number) => {
    const track = tracks[index];
    if (!track) return;
    setCurrentId(track.id);
    setPlaying(true);
  };

  const artwork = currentTrack?.pictureUrl;

  return (
    <div
      className="relative flex h-dvh overflow-hidden bg-[#1a1a1a] text-white"
      onDragEnter={(event) => {
        event.preventDefault();
        setDragging(true);
      }}
      onDragOver={(event) => {
        event.preventDefault();
        setDragging(true);
      }}
      onDragLeave={(event) => {
        if (event.currentTarget === event.target) setDragging(false);
      }}
      onDrop={(event) => {
        event.preventDefault();
        setDragging(false);
        if (event.dataTransfer.files?.length) {
          void addFiles(event.dataTransfer.files);
        }
      }}
    >
      {/* Blurred cover wash — K-Connect FullScreenPlayer style */}
      <div className="pointer-events-none absolute inset-0 -z-10 overflow-hidden">
        {artwork ? (
          <div
            className="cover-wash"
            style={{ backgroundImage: `url(${artwork})` }}
          />
        ) : (
          <div className="absolute inset-0 bg-[#1a1a1a]" />
        )}
        <div className="absolute inset-0 bg-gradient-to-b from-black/35 via-black/55 to-black/80" />
        <div className="absolute inset-0 bg-[radial-gradient(circle_at_30%_20%,rgba(255,255,255,0.06),transparent_50%)]" />
      </div>

      <TrackSidebar
        tracks={tracks}
        currentId={currentId}
        open={libraryOpen}
        onClose={() => setLibraryOpen(false)}
        onSelect={(id) => {
          setCurrentId(id);
          setPlaying(true);
          setLibraryOpen(false);
        }}
        onRemove={removeTrack}
      />

      <main className="relative flex min-w-0 flex-1 flex-col">
        <header className="flex items-center justify-between px-5 pt-5 sm:px-8">
          <div>
            <p className="text-[11px] font-semibold tracking-[0.16em] text-white/35 uppercase">
              Lyrics Player
            </p>
            <h1 className="text-xl font-semibold tracking-tight text-white sm:text-2xl">
              Now Playing
            </h1>
          </div>
          <Button
            variant="secondary"
            className="glass-chip rounded-full text-white"
            onClick={() => fileInputRef.current?.click()}
          >
            <FolderOpen className="size-4" />
            Open
          </Button>
        </header>

        <div className="relative min-h-0 flex-1 pb-44 sm:pb-48">
          {tracks.length === 0 ? (
            <div className="flex h-full flex-col items-center justify-center px-6 text-center">
              <div className="glass-panel max-w-md rounded-[28px] px-8 py-10">
                <p className="text-4xl font-semibold tracking-tight text-white sm:text-5xl">
                  Lyrics Player
                </p>
                <p className="mx-auto mt-3 max-w-sm text-[15px] leading-relaxed text-white/50">
                  Локальные треки, synced lyrics и тихий перевод под строкой.
                </p>
                <Button
                  className="mt-7 rounded-full bg-white px-7 text-black hover:bg-white/90"
                  onClick={() => fileInputRef.current?.click()}
                >
                  Выбрать аудио
                </Button>
                <p className="mt-4 text-sm text-white/35">
                  Или перетащи MP3 / M4A / FLAC сюда
                </p>
              </div>
            </div>
          ) : showArt && currentTrack ? (
            <div className="flex h-full flex-col items-center justify-center gap-6 px-6 pb-8">
              <div className="relative size-[min(72vw,20rem)] overflow-hidden rounded-[20px] shadow-2xl sm:size-[22rem]">
                {artwork ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img
                    src={artwork}
                    alt=""
                    className="size-full object-cover"
                  />
                ) : (
                  <div className="flex size-full items-center justify-center bg-white/5">
                    <Music2 className="size-16 text-white/25" />
                  </div>
                )}
              </div>
              <div className="max-w-md text-center">
                <p className="text-2xl font-bold tracking-tight text-white">
                  {currentTrack.title}
                </p>
                <p className="mt-1 text-base text-white/65">
                  {currentTrack.artist}
                </p>
                {(lyrics.status === "empty" || lyrics.status === "error") && (
                  <Button
                    variant="secondary"
                    className="glass-chip mt-4 rounded-full text-white"
                    onClick={() => setMetaOpen(true)}
                  >
                    Править теги для поиска текста
                  </Button>
                )}
              </div>
            </div>
          ) : (
            <LyricsView
              lyrics={lyrics}
              currentTime={currentTime}
              showTranslation={
                settings.autoTranslate && settings.showTranslation
              }
              translating={translating}
              searchedAs={
                currentTrack
                  ? { title: currentTrack.title, artist: currentTrack.artist }
                  : undefined
              }
              onEditMeta={() => setMetaOpen(true)}
            />
          )}
        </div>

        <PlayerDock
          track={currentTrack}
          playing={playing}
          currentTime={currentTime}
          duration={duration}
          settings={settings}
          onSettingsChange={setSettings}
          onTogglePlay={onTogglePlay}
          onSeek={onSeek}
          onPrev={() => {
            if (currentIndex > 0) playAt(currentIndex - 1);
          }}
          onNext={() => {
            if (currentIndex >= 0 && currentIndex < tracks.length - 1) {
              playAt(currentIndex + 1);
            }
          }}
          onOpenLibrary={() => setLibraryOpen(true)}
          onOpenFiles={() => fileInputRef.current?.click()}
          onEditMeta={() => setMetaOpen(true)}
          canPrev={currentIndex > 0}
          canNext={currentIndex >= 0 && currentIndex < tracks.length - 1}
        />
      </main>

      <TrackMetaDialog
        track={currentTrack}
        open={metaOpen}
        onOpenChange={setMetaOpen}
        onSave={updateTrackMeta}
      />

      <audio
        ref={audioRef}
        preload="metadata"
        onTimeUpdate={() => {
          const audio = audioRef.current;
          if (!audio) return;
          setCurrentTime(audio.currentTime);
        }}
        onLoadedMetadata={() => {
          const audio = audioRef.current;
          if (!audio) return;
          const next = audio.duration || currentTrack?.duration || 0;
          setDuration(next);
          if (
            currentTrack &&
            (!currentTrack.duration || currentTrack.duration <= 0) &&
            next > 0
          ) {
            setTracks((prev) =>
              prev.map((track) =>
                track.id === currentTrack.id
                  ? { ...track, duration: next }
                  : track,
              ),
            );
          }
        }}
        onEnded={() => {
          if (currentIndex >= 0 && currentIndex < tracks.length - 1) {
            playAt(currentIndex + 1);
          } else {
            setPlaying(false);
          }
        }}
      />

      <input
        ref={fileInputRef}
        type="file"
        accept={AUDIO_ACCEPT}
        multiple
        className="hidden"
        onChange={(event) => {
          if (event.target.files) void addFiles(event.target.files);
          event.target.value = "";
        }}
      />

      {dragging ? (
        <div className="pointer-events-none absolute inset-0 z-50 flex items-center justify-center bg-black/50 backdrop-blur-md">
          <div className="glass-panel rounded-[28px] px-10 py-8 text-center">
            <p className="text-2xl font-semibold tracking-tight text-white">
              Отпусти — добавим треки
            </p>
            <p className="mt-1 text-sm text-white/45">
              MP3, M4A, FLAC, WAV, OGG
            </p>
          </div>
        </div>
      ) : null}
    </div>
  );
}
