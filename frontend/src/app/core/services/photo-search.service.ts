import { Injectable, inject } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { Observable, timeout } from 'rxjs';
import { API_BASE_URL } from '../api';

/**
 * Search by photo: POST /api/v1/search/image/ (see docs/image-search.md, section 3).
 * The photo is read by the reading service, matched with the corpus, and not stored.
 */

export type PageType = 'auto' | 'booklet' | 'manuscript';

/** Where a verse of the Qur'an is (Warsh numbering; verse 0 = the basmala heading a sura, sura 0 = the basmala alone). */
export interface QuranRef {
  sura: number;
  sura_name: string;            // "سُورَةُ اُ۬لْبَقَرَةِ", as in the KFGQPC Warsh text
  first_verse: number;
  last_verse: number;
}

export interface PhotoMatch extends Partial<QuranRef> {
  poem: string;                 // "D04K79", or "Q002" for a sura of the Qur'an
  kind: 'bayt' | 'prose' | 'title' | 'quran';
  bayt_number: number | null;
  hemistich: number | null;     // 0 sadr, 1 ajz (0-3 in four-hemistich poems), null: the whole bayt or prose
  text: string;                 // the hemistich from the database, with tashkeel
  url: string | null;           // "/diwans/diwan-04-.../079-...#bayt-12"; null for the Qur'an
  score: number;
}

export interface PhotoLine {
  id: number;
  polygon: [number, number][];  // pixels of the photo that was sent
  baseline: [number, number][];
  read: string;                 // what the model read (no tashkeel)
  match: PhotoMatch | null;     // null: nothing close enough, or its poem is not on the page; never a guess
  /** Matched a text the poems quote (basmala, a verse of the Qur'an...) but the page does not support
   *  that poem: the text with tashkeel, without a poem. */
  /** The catchword at the foot of the page (the first words of the next page); `match` is then the start
   *  of the bayt after the page's last one. */
  catchword?: boolean;
  quote?: ({ kind: 'bayt' | 'prose' | 'title' | 'quran'; text: string; score: number } & Partial<QuranRef>) | null;
}

export interface PhotoPoem {
  code: string;
  title: string;
  diwan: string;                // "diwan-04"
  slug: string;                 // "079"
  url: string;                  // "/diwans/diwan-04/079"
  abyat: number[];
  lines: number;
  score: number;
}

export interface PhotoSearchResponse {
  image: { width: number; height: number };
  /** The page's verdict, from the vote of all its lines: does it show a poem of the corpus? */
  page?: { poem_found: boolean; kind?: 'khassida' | 'quran' | 'mixed' | 'latin' | 'unknown' | 'none' };
  poems: PhotoPoem[];
  /** Suras of the Qur'an the page shows (Warsh reading). Not khassidas: no link. */
  quran?: (QuranRef & { code: string; lines: number; score: number })[];
  lines: PhotoLine[];
}

/** The photo as it is sent: the same pixels are shown under the outlines, so they line up. */
export interface PreparedPhoto {
  blob: Blob;
  url: string;                  // object URL, to show it
  name: string;
}

/** Long side sent for reading: the backend shrinks to 2,500 px anyway, so a bigger photo only costs upload time. */
const MAX_SIDE = 2500;

@Injectable({ providedIn: 'root' })
export class PhotoSearchService {
  private readonly http = inject(HttpClient);
  private readonly apiBase = inject(API_BASE_URL);

  private get endpoint(): string {
    const base = this.apiBase.endsWith('/') ? this.apiBase.slice(0, -1) : this.apiBase;
    return `${base}/search/image/`;
  }

  search(photo: Blob, name: string, pageType: PageType): Observable<PhotoSearchResponse> {
    const body = new FormData();
    body.append('image', photo, name);
    body.append('page_type', pageType);
    // the API waits up to 180 s for the reader (it may be waking up): give it a little more
    return this.http.post<PhotoSearchResponse>(this.endpoint, body).pipe(timeout(200_000));
  }

  /**
   * Turns the photo upright (EXIF), shrinks its long side to 2,500 px and makes it a JPEG.
   * A phone photo of 4-12 MB becomes ~0.5-1.5 MB: faster to send, and under the API's 8 MB limit.
   * When the browser cannot decode it (HEIC outside Safari), the file is sent as it is.
   */
  async prepare(file: File): Promise<PreparedPhoto> {
    try {
      const bitmap = await createImageBitmap(file, { imageOrientation: 'from-image' });
      const scale = Math.min(1, MAX_SIDE / Math.max(bitmap.width, bitmap.height));
      const w = Math.round(bitmap.width * scale);
      const h = Math.round(bitmap.height * scale);
      const canvas = document.createElement('canvas');
      canvas.width = w;
      canvas.height = h;
      const ctx = canvas.getContext('2d');
      if (!ctx) throw new Error('no canvas');
      ctx.fillStyle = '#fff';           // a transparent PNG gets a white page, not a black one
      ctx.fillRect(0, 0, w, h);
      ctx.drawImage(bitmap, 0, 0, w, h);
      bitmap.close();
      const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.9));
      if (!blob) throw new Error('no blob');
      return { blob, url: URL.createObjectURL(blob), name: 'photo.jpg' };
    } catch {
      return { blob: file, url: URL.createObjectURL(file), name: file.name || 'photo' };
    }
  }
}
