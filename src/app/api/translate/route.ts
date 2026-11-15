import { NextRequest, NextResponse } from "next/server";

const MAX_LINES = 80;
const MAX_CHARS = 400;
const CONCURRENCY = 4;
const CACHE = new Map<string, string>();

type TranslateBody = {
  lines?: unknown;
  sourceLang?: unknown;
  targetLang?: unknown;
};

function cacheKey(source: string, target: string, text: string): string {
  return `${source}|${target}|${text}`;
}

async function translateOne(
  text: string,
  sourceLang: string,
  targetLang: string,
): Promise<string> {
  const key = cacheKey(sourceLang, targetLang, text);
  const cached = CACHE.get(key);
  if (cached) return cached;

  const url = new URL("https://api.mymemory.translated.net/get");
  url.searchParams.set("q", text.slice(0, MAX_CHARS));
  url.searchParams.set("langpair", `${sourceLang}|${targetLang}`);

  const response = await fetch(url.toString(), {
    headers: { Accept: "application/json" },
    next: { revalidate: 60 * 60 * 24 },
  });

  if (!response.ok) {
    throw new Error("Translation service unavailable");
  }

  const data = (await response.json()) as {
    responseData?: { translatedText?: string };
    responseStatus?: number;
  };

  const translated = data.responseData?.translatedText?.trim();
  if (!translated || data.responseStatus !== 200) {
    throw new Error("No translation returned");
  }

  if (translated.toUpperCase().includes("MYMEMORY WARNING")) {
    throw new Error("Translation rate limited");
  }

  CACHE.set(key, translated);
  if (CACHE.size > 2000) {
    const first = CACHE.keys().next().value;
    if (first) CACHE.delete(first);
  }

  return translated;
}

async function mapPool<T, R>(
  items: T[],
  limit: number,
  worker: (item: T, index: number) => Promise<R>,
): Promise<R[]> {
  const results = new Array<R>(items.length);
  let next = 0;

  async function run(): Promise<void> {
    while (next < items.length) {
      const index = next++;
      results[index] = await worker(items[index], index);
    }
  }

  await Promise.all(
    Array.from({ length: Math.min(limit, items.length) }, () => run()),
  );
  return results;
}

export async function POST(request: NextRequest) {
  let body: TranslateBody;
  try {
    body = (await request.json()) as TranslateBody;
  } catch {
    return NextResponse.json({ error: "Invalid JSON" }, { status: 400 });
  }

  const sourceLang =
    typeof body.sourceLang === "string" && /^[a-z]{2}$/i.test(body.sourceLang)
      ? body.sourceLang.toLowerCase()
      : "en";
  const targetLang =
    typeof body.targetLang === "string" && /^[a-z]{2}$/i.test(body.targetLang)
      ? body.targetLang.toLowerCase()
      : "ru";

  if (sourceLang === targetLang) {
    return NextResponse.json({ translations: [] });
  }

  if (!Array.isArray(body.lines)) {
    return NextResponse.json({ error: "lines must be an array" }, { status: 400 });
  }

  const lines = body.lines
    .filter((line): line is string => typeof line === "string")
    .map((line) => line.trim())
    .filter(Boolean)
    .slice(0, MAX_LINES);

  try {
    const translations = await mapPool(lines, CONCURRENCY, async (line) => {
      try {
        return await translateOne(line, sourceLang, targetLang);
      } catch {
        return "";
      }
    });

    return NextResponse.json({ translations });
  } catch {
    return NextResponse.json(
      { error: "Translation failed" },
      { status: 502 },
    );
  }
}
