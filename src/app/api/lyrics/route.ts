import { NextRequest, NextResponse } from "next/server";
import { cleanTrackText, isUnknownArtist } from "@/lib/lyrics";

const LRCLIB = "https://lrclib.net";
const USER_AGENT = "LyricsPlayer/1.0 (https://github.com/local-lyrics-player)";

type LrcRecord = {
  id: number;
  trackName: string;
  artistName: string;
  albumName: string;
  duration: number;
  instrumental: boolean;
  plainLyrics: string | null;
  syncedLyrics: string | null;
};

async function fetchJson(url: string): Promise<Response> {
  return fetch(url, {
    headers: {
      "User-Agent": USER_AGENT,
      Accept: "application/json",
    },
    next: { revalidate: 60 * 60 * 24 },
  });
}

function scoreRecord(record: LrcRecord, duration?: number): number {
  let score = 0;
  if (record.syncedLyrics) score += 100;
  else if (record.plainLyrics) score += 40;
  if (record.instrumental) score -= 20;
  if (duration && record.duration) {
    const diff = Math.abs(record.duration - duration);
    if (diff <= 2) score += 50;
    else if (diff <= 5) score += 20;
    else if (diff <= 15) score += 5;
    else score -= 10;
  }
  return score;
}

function pickBest(records: LrcRecord[], duration?: number): LrcRecord | null {
  if (records.length === 0) return null;
  return [...records].sort((a, b) => scoreRecord(b, duration) - scoreRecord(a, duration))[0];
}

function toResponse(data: LrcRecord, matched: string) {
  return NextResponse.json({
    trackName: data.trackName,
    artistName: data.artistName,
    albumName: data.albumName,
    duration: data.duration,
    instrumental: data.instrumental,
    plainLyrics: data.plainLyrics,
    syncedLyrics: data.syncedLyrics,
    matched,
  });
}

async function getExact(params: {
  trackName: string;
  artistName: string;
  albumName?: string;
  duration?: number;
}): Promise<LrcRecord | null> {
  const url = new URL(`${LRCLIB}/api/get`);
  url.searchParams.set("track_name", params.trackName);
  url.searchParams.set("artist_name", params.artistName);
  if (params.albumName) url.searchParams.set("album_name", params.albumName);
  if (params.duration && params.duration > 0) {
    url.searchParams.set("duration", String(Math.round(params.duration)));
  }

  const response = await fetchJson(url.toString());
  if (!response.ok) return null;
  return (await response.json()) as LrcRecord;
}

async function searchRecords(params: {
  q?: string;
  trackName?: string;
  artistName?: string;
}): Promise<LrcRecord[]> {
  const url = new URL(`${LRCLIB}/api/search`);
  if (params.q) url.searchParams.set("q", params.q);
  if (params.trackName) url.searchParams.set("track_name", params.trackName);
  if (params.artistName && !isUnknownArtist(params.artistName)) {
    url.searchParams.set("artist_name", params.artistName);
  }

  const response = await fetchJson(url.toString());
  if (!response.ok) return [];
  const data = (await response.json()) as LrcRecord[];
  return Array.isArray(data) ? data : [];
}

export async function GET(request: NextRequest) {
  const { searchParams } = request.nextUrl;
  const trackName = cleanTrackText(searchParams.get("track_name")?.trim() || "");
  const artistName = cleanTrackText(searchParams.get("artist_name")?.trim() || "");
  const albumName = cleanTrackText(searchParams.get("album_name")?.trim() || "");
  const query = cleanTrackText(searchParams.get("q")?.trim() || "");
  const durationRaw = searchParams.get("duration");
  const duration = durationRaw ? Number(durationRaw) : undefined;
  const safeDuration =
    duration && Number.isFinite(duration) && duration > 0 ? duration : undefined;

  if (!trackName && !query) {
    return NextResponse.json(
      { error: "track_name or q is required" },
      { status: 400 },
    );
  }

  const title = trackName || query;
  const artist = artistName || "Unknown artist";

  try {
    // 1) Exact match with duration (best when tags are correct)
    if (title && !isUnknownArtist(artist)) {
      const withDuration = await getExact({
        trackName: title,
        artistName: artist,
        albumName,
        duration: safeDuration,
      });
      if (withDuration?.syncedLyrics || withDuration?.plainLyrics || withDuration?.instrumental) {
        return toResponse(withDuration, "exact");
      }

      // 2) Exact without duration — duration mismatch is a common miss
      if (safeDuration) {
        const withoutDuration = await getExact({
          trackName: title,
          artistName: artist,
          albumName,
        });
        if (
          withoutDuration?.syncedLyrics ||
          withoutDuration?.plainLyrics ||
          withoutDuration?.instrumental
        ) {
          return toResponse(withoutDuration, "exact-no-duration");
        }
      }
    }

    // 3) Structured search
    const structured = await searchRecords({
      trackName: title,
      artistName: isUnknownArtist(artist) ? undefined : artist,
    });
    const bestStructured = pickBest(structured, safeDuration);
    if (bestStructured?.syncedLyrics || bestStructured?.plainLyrics || bestStructured?.instrumental) {
      return toResponse(bestStructured, "search");
    }

    // 4) Free-text q search — helps Downloads filenames / missing tags
    const queries = Array.from(
      new Set(
        [
          query,
          !isUnknownArtist(artist) ? `${artist} ${title}` : "",
          title,
          !isUnknownArtist(artist) ? artist : "",
        ]
          .map((value) => cleanTrackText(value))
          .filter((value) => value.length >= 2),
      ),
    );

    for (const q of queries) {
      const results = await searchRecords({ q });
      const best = pickBest(results, safeDuration);
      if (best?.syncedLyrics || best?.plainLyrics || best?.instrumental) {
        return toResponse(best, "q-search");
      }
    }

    return NextResponse.json(
      {
        error: "Lyrics not found",
        notFound: true,
        searched: { trackName: title, artistName: artist, albumName, duration: safeDuration },
      },
      { status: 404 },
    );
  } catch {
    return NextResponse.json(
      { error: "Could not reach lrclib.net" },
      { status: 502 },
    );
  }
}
