import { Injectable, computed, signal } from '@angular/core';
import { PoemDetail } from '../models/api.model';
import { normalizeArabic } from '../arabic';

export interface OfflinePoemRecord {
  key: string;
  diwanSlug: string;
  poemSlug: string;
  code: string;
  pinned: boolean;
  savedAt: number;
  data: PoemDetail;
}

export interface OfflineSearchLine {
  bayt_number: number | null;
  position: number;
  kind: string;
  hemistichs: string[];
  transcription?: string;
}

export interface OfflineSearchItem {
  diwan_number: number;
  diwan_slug: string;
  diwan_title: string;
  poem_number: number;
  poem_slug: string;
  poem_code: string;
  poem_title: string;
  bayt_count: number;
  is_acrostic: boolean;
  match_type: 'title' | 'verse';
  matched_lines: OfflineSearchLine[];
}

export interface OfflineSearchResponse {
  query: string;
  normalized_query: string;
  scope: string;
  total: number;
  results: OfflineSearchItem[];
  offline?: boolean;
  error?: string;
}

export interface DownloadProgress {
  slug: string;
  done: number;
  total: number;
}

const DB_NAME = 'diwan-offline-db';
const DB_VERSION = 1;
const STORE_META = 'meta';
const STORE_POEMS = 'poems';

/**
 * Browser-side IndexedDB offline cache for corpus, diwans, and poems.
 * Fully SSR-safe: all browser globals are guarded.
 */
@Injectable({ providedIn: 'root' })
export class OfflineCacheService {
  readonly isOnline = signal<boolean>(true);
  readonly cachedKeys = signal<Set<string>>(new Set());
  readonly pinnedKeys = signal<Set<string>>(new Set());
  readonly cachedCount = computed(() => this.cachedKeys().size);
  readonly pinnedCount = computed(() => this.pinnedKeys().size);
  readonly downloadingDiwan = signal<DownloadProgress | null>(null);
  readonly downloadingFavorites = signal<{ done: number; total: number } | null>(null);

  private dbPromise: Promise<IDBDatabase | null> | null = null;

  constructor() {
    if (typeof window !== 'undefined') {
      this.isOnline.set(navigator.onLine);
      window.addEventListener('online', () => this.isOnline.set(true));
      window.addEventListener('offline', () => this.isOnline.set(false));
      void this.hydrateIndex();
    }
  }

  static poemKey(diwanSlug: string, poemSlug: string): string {
    return `${diwanSlug}::${poemSlug}`;
  }

  private get supported(): boolean {
    return typeof window !== 'undefined' && typeof indexedDB !== 'undefined';
  }

  private openDb(): Promise<IDBDatabase | null> {
    if (!this.supported) return Promise.resolve(null);
    if (this.dbPromise) return this.dbPromise;

    this.dbPromise = new Promise((resolve) => {
      try {
        const req = indexedDB.open(DB_NAME, DB_VERSION);
        req.onupgradeneeded = () => {
          const db = req.result;
          if (!db.objectStoreNames.contains(STORE_META)) {
            db.createObjectStore(STORE_META);
          }
          if (!db.objectStoreNames.contains(STORE_POEMS)) {
            db.createObjectStore(STORE_POEMS, { keyPath: 'key' });
          }
        };
        req.onsuccess = () => resolve(req.result);
        req.onerror = () => resolve(null);
      } catch {
        resolve(null);
      }
    });
    return this.dbPromise;
  }

  private async hydrateIndex(): Promise<void> {
    const db = await this.openDb();
    if (!db) return;
    const records = await this.getAllPoemRecords(db);
    const cached = new Set<string>();
    const pinned = new Set<string>();
    for (const r of records) {
      cached.add(r.key);
      if (r.pinned) pinned.add(r.key);
    }
    this.cachedKeys.set(cached);
    this.pinnedKeys.set(pinned);
  }

  private getAllPoemRecords(db: IDBDatabase): Promise<OfflinePoemRecord[]> {
    return new Promise((resolve) => {
      try {
        const tx = db.transaction(STORE_POEMS, 'readonly');
        const req = tx.objectStore(STORE_POEMS).getAll();
        req.onsuccess = () => resolve((req.result as OfflinePoemRecord[]) ?? []);
        req.onerror = () => resolve([]);
      } catch {
        resolve([]);
      }
    });
  }

  isPoemCached(diwanSlug: string, poemSlug: string): boolean {
    return this.cachedKeys().has(OfflineCacheService.poemKey(diwanSlug, poemSlug));
  }

  isPoemPinned(diwanSlug: string, poemSlug: string): boolean {
    return this.pinnedKeys().has(OfflineCacheService.poemKey(diwanSlug, poemSlug));
  }

  cachedCountForDiwan(diwanSlug: string): number {
    const prefix = `${diwanSlug}::`;
    let count = 0;
    for (const key of this.cachedKeys()) {
      if (key.startsWith(prefix)) count++;
    }
    return count;
  }

  pinnedCountForDiwan(diwanSlug: string): number {
    const prefix = `${diwanSlug}::`;
    let count = 0;
    for (const key of this.pinnedKeys()) {
      if (key.startsWith(prefix)) count++;
    }
    return count;
  }

  async saveMeta<T>(key: string, value: T): Promise<void> {
    const db = await this.openDb();
    if (!db) return;
    return new Promise((resolve) => {
      try {
        const tx = db.transaction(STORE_META, 'readwrite');
        tx.objectStore(STORE_META).put(value, key);
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      } catch {
        resolve();
      }
    });
  }

  async getMeta<T>(key: string): Promise<T | null> {
    const db = await this.openDb();
    if (!db) return null;
    return new Promise((resolve) => {
      try {
        const tx = db.transaction(STORE_META, 'readonly');
        const req = tx.objectStore(STORE_META).get(key);
        req.onsuccess = () => resolve((req.result as T) ?? null);
        req.onerror = () => resolve(null);
      } catch {
        resolve(null);
      }
    });
  }

  async savePoem(diwanSlug: string, poemSlug: string, data: PoemDetail, pin = false): Promise<void> {
    const db = await this.openDb();
    if (!db) return;
    const key = OfflineCacheService.poemKey(diwanSlug, poemSlug);
    const keepPinned = pin || this.pinnedKeys().has(key);
    const record: OfflinePoemRecord = {
      key,
      diwanSlug,
      poemSlug,
      code: data.code,
      pinned: keepPinned,
      savedAt: Date.now(),
      data,
    };

    await new Promise<void>((resolve) => {
      try {
        const tx = db.transaction(STORE_POEMS, 'readwrite');
        tx.objectStore(STORE_POEMS).put(record);
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      } catch {
        resolve();
      }
    });

    const nextCached = new Set(this.cachedKeys());
    nextCached.add(key);
    this.cachedKeys.set(nextCached);

    if (keepPinned) {
      const nextPinned = new Set(this.pinnedKeys());
      nextPinned.add(key);
      this.pinnedKeys.set(nextPinned);
    }
  }

  async savePoemsBatch(diwanSlug: string, poems: PoemDetail[], pin = true): Promise<void> {
    const db = await this.openDb();
    if (!db || poems.length === 0) return;

    const now = Date.now();
    const nextCached = new Set(this.cachedKeys());
    const nextPinned = new Set(this.pinnedKeys());

    await new Promise<void>((resolve) => {
      try {
        const tx = db.transaction(STORE_POEMS, 'readwrite');
        const store = tx.objectStore(STORE_POEMS);
        for (const data of poems) {
          const key = OfflineCacheService.poemKey(diwanSlug, data.slug);
          const keepPinned = pin || nextPinned.has(key);
          store.put({
            key,
            diwanSlug,
            poemSlug: data.slug,
            code: data.code,
            pinned: keepPinned,
            savedAt: now,
            data,
          } satisfies OfflinePoemRecord);
          nextCached.add(key);
          if (keepPinned) nextPinned.add(key);
        }
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      } catch {
        resolve();
      }
    });

    this.cachedKeys.set(nextCached);
    this.pinnedKeys.set(nextPinned);
  }

  async getPoem(diwanSlug: string, poemSlug: string): Promise<PoemDetail | null> {
    const db = await this.openDb();
    if (!db) return null;
    const key = OfflineCacheService.poemKey(diwanSlug, poemSlug);
    return new Promise((resolve) => {
      try {
        const tx = db.transaction(STORE_POEMS, 'readonly');
        const req = tx.objectStore(STORE_POEMS).get(key);
        req.onsuccess = () => resolve((req.result as OfflinePoemRecord | undefined)?.data ?? null);
        req.onerror = () => resolve(null);
      } catch {
        resolve(null);
      }
    });
  }

  async unpinPoem(diwanSlug: string, poemSlug: string): Promise<void> {
    const db = await this.openDb();
    if (!db) return;
    const key = OfflineCacheService.poemKey(diwanSlug, poemSlug);
    await new Promise<void>((resolve) => {
      try {
        const tx = db.transaction(STORE_POEMS, 'readwrite');
        tx.objectStore(STORE_POEMS).delete(key);
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      } catch {
        resolve();
      }
    });

    const nextCached = new Set(this.cachedKeys());
    nextCached.delete(key);
    this.cachedKeys.set(nextCached);

    const nextPinned = new Set(this.pinnedKeys());
    nextPinned.delete(key);
    this.pinnedKeys.set(nextPinned);
  }

  async removeDiwanPoems(diwanSlug: string): Promise<void> {
    const db = await this.openDb();
    if (!db) return;
    const prefix = `${diwanSlug}::`;
    const toDelete: string[] = [];
    for (const key of this.cachedKeys()) {
      if (key.startsWith(prefix)) toDelete.push(key);
    }
    if (toDelete.length === 0) return;

    await new Promise<void>((resolve) => {
      try {
        const tx = db.transaction(STORE_POEMS, 'readwrite');
        const store = tx.objectStore(STORE_POEMS);
        for (const key of toDelete) {
          store.delete(key);
        }
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      } catch {
        resolve();
      }
    });

    const nextCached = new Set(this.cachedKeys());
    const nextPinned = new Set(this.pinnedKeys());
    for (const key of toDelete) {
      nextCached.delete(key);
      nextPinned.delete(key);
    }
    this.cachedKeys.set(nextCached);
    this.pinnedKeys.set(nextPinned);
  }

  async searchOffline(
    query: string,
    scope: 'all' | 'titles' | 'verses' = 'all',
    diwanSlug = '',
    limit = 30,
  ): Promise<OfflineSearchResponse> {
    const trimmed = query.trim();
    const normAr = normalizeArabic(trimmed);
    const lower = trimmed.toLowerCase();
    const db = await this.openDb();
    if (!db || trimmed.length < 2) {
      return { query: trimmed, normalized_query: '', scope, total: 0, results: [], offline: true };
    }

    const records = await this.getAllPoemRecords(db);
    records.sort((a, b) => Number(b.pinned) - Number(a.pinned) || b.savedAt - a.savedAt);

    const results: OfflineSearchItem[] = [];
    for (const rec of records) {
      if (results.length >= limit) break;
      if (diwanSlug && rec.diwanSlug !== diwanSlug) continue;
      const p = rec.data;

      let titleMatched = false;
      if (scope === 'all' || scope === 'titles') {
        if (
          (normAr && normalizeArabic(p.title).includes(normAr)) ||
          p.code.toLowerCase().includes(lower) ||
          String(p.number) === trimmed ||
          (lower.includes('diwan') && lower.includes(String(p.diwan.number)))
        ) {
          titleMatched = true;
        }
      }

      const matchedLines: OfflineSearchLine[] = [];
      if (scope === 'all' || scope === 'verses') {
        for (const line of p.lines) {
          if (matchedLines.length >= 3) break;
          const arText = line.hemistichs.join(' ');
          const latText = (line.transcription['local'] ?? []).join(' | ');
          const arHit = Boolean(normAr && normalizeArabic(arText).includes(normAr));
          const latHit = Boolean(lower && latText.toLowerCase().includes(lower));
          if (arHit || latHit) {
            matchedLines.push({
              bayt_number: line.bayt_number,
              position: line.position,
              kind: line.kind,
              hemistichs: line.hemistichs,
              transcription: latText,
            });
          }
        }
      }

      if (titleMatched || matchedLines.length > 0) {
        results.push({
          diwan_number: p.diwan.number,
          diwan_slug: p.diwan.slug,
          diwan_title: p.diwan.title,
          poem_number: p.number,
          poem_slug: p.slug,
          poem_code: p.code,
          poem_title: p.title,
          bayt_count: p.bayt_count,
          is_acrostic: p.is_acrostic,
          match_type: titleMatched ? 'title' : 'verse',
          matched_lines: matchedLines,
        });
      }
    }

    return {
      query: trimmed,
      normalized_query: normAr || lower,
      scope,
      total: results.length,
      results,
      offline: true,
    };
  }

  async clearAll(): Promise<void> {
    const db = await this.openDb();
    if (!db) return;
    await new Promise<void>((resolve) => {
      try {
        const tx = db.transaction([STORE_META, STORE_POEMS], 'readwrite');
        tx.objectStore(STORE_META).clear();
        tx.objectStore(STORE_POEMS).clear();
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      } catch {
        resolve();
      }
    });
    this.cachedKeys.set(new Set());
    this.pinnedKeys.set(new Set());
  }
}
