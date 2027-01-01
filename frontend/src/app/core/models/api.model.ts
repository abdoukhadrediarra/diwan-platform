/** Shapes returned by the Django API (/api/v1/...). */

export interface DiwanSummary {
  number: number;
  slug: string;
  url_slug?: string;         // "diwan-01-diwan-al-qouraniyya": the website address (see core/paths.ts)
  title: string;
  title_latin?: string;
  poem_count: number;        // published khassaïdes
  published_abyat: number;
  corpus_abyat: number;      // figures of the diwan's complete text
  corpus_hemistichs: number;
  corpus_words: number;
  collection?: '2007' | 'ancient' | 'books';   // the 7 diwans (after the exile), the ancient diwans, the books
  kind?: 'poems' | 'book';
  corpus_poems?: number;     // poems of the complete text, online or still in review
  poems_after?: number;      // of which also in the 7 diwans: written after the exile
  poems_before?: number;     // of which found only in the ancient diwans: written before it
  same_as_number?: number | null;   // the same diwan in the other series (al-Foulk al-Mach'houn = 7)
}

export interface PoemSummary {
  code: string;
  number: number;
  slug: string;
  url_slug?: string;         // "008-aouzou-billahi-...": the website address (see core/paths.ts)
  title: string;
  title_latin?: string;      // the name's transcription
  title_source: 'name_line' | 'first_sadr';
  is_acrostic: boolean;
  bayt_count: number;
  hemistichs_per_bayt: number;
  diwan_number?: number;     // the poem's own (recent) diwan: in an ancient diwan the poem links to its page there
  bayt_from?: number | null; // in an ancient diwan: only these abyat of the poem stand there
  bayt_to?: number | null;
}

export interface DiwanDetail extends DiwanSummary {
  poems: PoemSummary[];
}

export type Section = 'muqaddima' | 'title' | 'matn' | 'khatima';

export interface PoemLine {
  position: number;
  section: Section;
  kind: 'prose' | 'title' | 'bayt' | 'header' | 'quran';
  bayt_number: number | null;
  hemistichs: string[];
  transcription: Record<string, string[]>;   // { local: [...] }
}

export interface PoemLink {
  slug: string;
  url_slug?: string;
  title: string;
  title_latin?: string;
  number: number;
}

export interface PoemDetail extends PoemSummary {
  acrostic_match: number | null;
  incipit: string;
  diwan: { number: number; slug: string; url_slug?: string; title: string; title_latin?: string };
  lines: PoemLine[];
  previous: PoemLink | null;
  next: PoemLink | null;
}

export interface CorpusOverview {
  diwan_count: number;
  poem_count: number;
  published_abyat: number;
  corpus_abyat: number;
  corpus_hemistichs: number;
  corpus_words: number;
  corpus_poems?: number;     // every poem known to the platform, each counted once
  online_by_diwan?: Record<string, number>;  // poems online in each diwan, ancient ones included
  abyat_after?: number;      // abyat of the typed text (diwans 1-6 and al-Foulk)
  abyat_before?: number;     // abyat of the poems found only in the ancient diwans
  poems_after?: number;
  poems_before?: number;
  diwans: DiwanSummary[];
}
