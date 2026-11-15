import { parseBlob } from "music-metadata";
import { cleanTrackText, guessMetaFromFilename } from "@/lib/lyrics";
import type { Track } from "@/lib/types";

function makeId(): string {
  return `${Date.now()}-${Math.random().toString(36).slice(2, 9)}`;
}

export async function createTrackFromFile(file: File): Promise<Track> {
  const url = URL.createObjectURL(file);
  const guessed = guessMetaFromFilename(file.name);

  let title = guessed.title;
  let artist = guessed.artist;
  let album = "";
  let duration = 0;
  let pictureUrl: string | undefined;

  try {
    const metadata = await parseBlob(file, { duration: true });
    const taggedTitle = cleanTrackText(metadata.common.title?.trim() || "");
    const taggedArtist = cleanTrackText(
      metadata.common.artist?.trim() ||
        metadata.common.artists?.[0]?.trim() ||
        "",
    );
    title = taggedTitle || title;
    artist = taggedArtist || artist;
    album = cleanTrackText(metadata.common.album?.trim() || "");
    duration = metadata.format.duration ?? 0;

    const picture = metadata.common.picture?.[0];
    if (picture) {
      const blob = new Blob([picture.data as BlobPart], {
        type: picture.format || "image/jpeg",
      });
      pictureUrl = URL.createObjectURL(blob);
    }
  } catch {
    // Keep filename-based metadata when tags are missing.
  }

  return {
    id: makeId(),
    file,
    url,
    title: cleanTrackText(title) || "Unknown track",
    artist: cleanTrackText(artist) || "Unknown artist",
    album,
    duration,
    pictureUrl,
  };
}

export function revokeTrack(track: Track): void {
  URL.revokeObjectURL(track.url);
  if (track.pictureUrl) URL.revokeObjectURL(track.pictureUrl);
}

export const AUDIO_ACCEPT =
  "audio/mpeg,audio/mp3,audio/mp4,audio/x-m4a,audio/aac,audio/flac,audio/wav,audio/ogg,audio/webm,.mp3,.m4a,.aac,.flac,.wav,.ogg,.opus,.webm";
