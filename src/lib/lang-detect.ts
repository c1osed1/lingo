/** Lightweight script detection for lyrics — enough to skip pointless translations. */

export type DetectedScript = "cyrillic" | "latin" | "cjk" | "mixed" | "unknown";

const CYRILLIC_LANGS = new Set(["ru", "uk", "be", "bg", "sr"]);
const CJK_LANGS = new Set(["ja", "zh", "ko"]);
const LATIN_LANGS = new Set([
  "en",
  "es",
  "fr",
  "de",
  "it",
  "pt",
  "pl",
  "tr",
]);

export function detectScript(text: string): DetectedScript {
  const sample = text.slice(0, 1200);
  const cyrillic = (sample.match(/[\u0400-\u04FF]/g) || []).length;
  const latin = (sample.match(/[A-Za-z]/g) || []).length;
  const cjk =
    (sample.match(/[\u3040-\u30FF\u3400-\u9FFF\uAC00-\uD7AF]/g) || []).length;
  const total = cyrillic + latin + cjk;
  if (total < 8) return "unknown";

  const share = (n: number) => n / total;
  if (share(cyrillic) >= 0.55) return "cyrillic";
  if (share(cjk) >= 0.4) return "cjk";
  if (share(latin) >= 0.55) return "latin";
  return "mixed";
}

/** Guess a source lang code from script; falls back to preferred. */
export function guessSourceLang(
  text: string,
  preferredSource: string,
): string {
  const script = detectScript(text);
  if (script === "cyrillic") {
    if (preferredSource === "uk" || preferredSource === "be") return preferredSource;
    return "ru";
  }
  if (script === "cjk") {
    if (CJK_LANGS.has(preferredSource)) return preferredSource;
    return "ja";
  }
  if (script === "latin" && LATIN_LANGS.has(preferredSource)) {
    return preferredSource;
  }
  if (script === "latin") return preferredSource || "en";
  return preferredSource;
}

/** True when lyrics already look like the target language — don't translate. */
export function lyricsAlreadyInTarget(
  text: string,
  targetLang: string,
): boolean {
  const script = detectScript(text);
  if (script === "unknown" || script === "mixed") return false;

  if (CYRILLIC_LANGS.has(targetLang) && script === "cyrillic") return true;
  if (CJK_LANGS.has(targetLang) && script === "cjk") return true;

  // Latin targets: only skip if user also set source === target (handled elsewhere)
  // or if we clearly shouldn't force EN→RU on already-Latin for non-EN targets...
  // For EN target with Latin lyrics — could be French etc., so do NOT skip by script alone.
  return false;
}

export function normalizeForCompare(value: string): string {
  return value
    .toLowerCase()
    .replace(/[^\p{L}\p{N}]+/gu, "")
    .trim();
}

/** Drop translations that are the same as the original line. */
export function filterUsefulTranslations(
  lines: string[],
  translations: string[],
): string[] {
  return translations.map((translated, index) => {
    const original = lines[index] ?? "";
    if (!translated) return "";
    const a = normalizeForCompare(original);
    const b = normalizeForCompare(translated);
    if (!b || a === b) return "";
    return translated;
  });
}
