/**
 * Readable website addresses (decided 23 Dec 2026):
 *   /diwans/diwan-01-diwan-al-qouraniyya/008-aouzou-billahi-minach-chaytanir-rajimi-waqad
 * The number at the start of each part (diwan-01, 008) is what is looked up in the API; the words after
 * it are the Latin name, for readers and search engines. Old addresses (/diwans/diwan-01/008) still work:
 * the pages send them on to the full address (see SeoService.useAddress).
 * The words are made exactly as the backend makes them (backend/apps/corpus/names.py), so the
 * sitemap and the links agree.
 */
import { CORPUS_STATS } from './data/corpus-stats';

const SLUG_WORDS = 6;

/** "a'oûzou billâhi minach" -> "aouzou-billahi-minach" (same rule as latin_slug in names.py). */
export function latinSlug(text: string | null | undefined, maxWords = SLUG_WORDS): string {
  return (text ?? '')
    .normalize('NFKD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/['’ʼ`]/g, '')
    .split(/[^a-z0-9]+/)
    .filter(Boolean)
    .slice(0, maxWords)
    .join('-');
}

function withWords(numberSlug: string, latin: string | null | undefined): string {
  const words = latinSlug(latin);
  return words ? `${numberSlug}-${words}` : numberSlug;
}

export function diwanNumberSlug(n: number): string {
  return `diwan-${String(n).padStart(2, '0')}`;
}

/** "diwan-01-diwan-al-qouraniyya" for diwan 1. */
export function diwanUrlSlug(n: number): string {
  return withWords(diwanNumberSlug(n), CORPUS_STATS.diwans.find((d) => d.number === n)?.latin);
}

/** A poem's address part: the API's url_slug when it gives one, else built from its number and Latin name. */
export function poemUrlSlug(p: { slug: string; url_slug?: string; title_latin?: string }): string {
  return p.url_slug || withWords(p.slug, p.title_latin);
}

export function diwanPath(n: number): string {
  return `/diwans/${diwanUrlSlug(n)}`;
}

export function poemPath(diwanNumber: number, p: { slug: string; url_slug?: string; title_latin?: string }): string {
  return `${diwanPath(diwanNumber)}/${poemUrlSlug(p)}`;
}

/** From an address part to what the API looks up: "diwan-01-diwan-al-..." -> "diwan-01", "008-aouzou-..." -> "008". */
export function apiDiwanSlug(param: string | null): string {
  const p = param ?? '';
  return p.match(/^diwan-\d+/)?.[0] ?? p;
}

export function apiPoemSlug(param: string | null): string {
  const p = param ?? '';
  return p.match(/^\d+/)?.[0] ?? p;
}

/** The diwan's full names: Arabic and Latin. */
/** Number shown to readers: 1-11 for the recent diwans, «A1»-«A13» for the ancient ones (101-113). */
export function diwanLabel(n: number): string {
  return n > 100 ? `A${n - 100}` : String(n);
}

export function diwanNames(n: number): { arabic: string; latin: string } {
  const d = CORPUS_STATS.diwans.find((x) => x.number === n);
  return { arabic: d?.title ?? `Diwan ${n}`, latin: d?.latin ?? `Diwan ${n}` };
}
