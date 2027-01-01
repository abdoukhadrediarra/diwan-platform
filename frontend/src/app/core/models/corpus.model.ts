/** One diwan and its figures. */
export interface DiwanStats {
  number: number;
  /** Arabic title. */
  title: string;
  /** Latin name (same as backend/apps/corpus/names.py DIWAN_LATIN): used in addresses and page titles. */
  latin: string;
  abyat: number;
  hemistichs: number;
  words: number;
  letters: number;
  collection: '2007' | 'ancient';   // the recent diwans (Daaray Kamil) or the ancient ones (Serigne Abdoul Ahad)
  kind: 'poems' | 'book';
  poems: number;           // poems of the complete text, online or in review
  poemsBefore: number;     // of which from before the exile (found only in the ancient diwans)
  poemsBeforeNew: number;  // of those, not already in an earlier ancient diwan
  abyatBeforeNew: number;
}

export interface CorpusStats {
  diwans: DiwanStats[];
  /** Page count of the complete typed corpus. */
  pages: number;
}

/** A bayt as the API will return it: hemistichs plus their transcription. */
export interface Bayt {
  hemistichs: string[];
  transcription?: string[];
}
