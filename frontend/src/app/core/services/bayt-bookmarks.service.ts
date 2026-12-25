import { DOCUMENT } from '@angular/common';
import { Injectable, computed, inject, signal } from '@angular/core';

export interface BaytBookmark {
  id: string;
  code: string;
  diwanSlug: string;
  diwanNumber: number;
  poemSlug: string;
  poemNumber: number;
  poemTitle: string;
  baytNumber: number;
  hemistichs: string[];
  transcription: string[];
  note: string;
  updatedAt: number;
}

const STORAGE_KEY = 'diwan-bayt-bookmarks';

@Injectable({ providedIn: 'root' })
export class BaytBookmarksService {
  private readonly document = inject(DOCUMENT);

  readonly bookmarks = signal<BaytBookmark[]>(this.read());
  readonly count = computed(() => this.bookmarks().length);

  static makeId(code: string, baytNumber: number): string {
    return `${code}:${baytNumber}`;
  }

  isSaved(code: string, baytNumber: number): boolean {
    const id = BaytBookmarksService.makeId(code, baytNumber);
    return this.bookmarks().some((b) => b.id === id);
  }

  get(code: string, baytNumber: number): BaytBookmark | undefined {
    const id = BaytBookmarksService.makeId(code, baytNumber);
    return this.bookmarks().find((b) => b.id === id);
  }

  save(entry: Omit<BaytBookmark, 'id' | 'updatedAt'> & { updatedAt?: number }): void {
    const id = BaytBookmarksService.makeId(entry.code, entry.baytNumber);
    const full: BaytBookmark = {
      ...entry,
      id,
      updatedAt: entry.updatedAt ?? Date.now(),
    };
    const next = [full, ...this.bookmarks().filter((b) => b.id !== id)];
    this.bookmarks.set(next);
    this.write(next);
  }

  updateNote(id: string, note: string): void {
    const next = this.bookmarks().map((b) =>
      b.id === id ? { ...b, note, updatedAt: Date.now() } : b,
    );
    this.bookmarks.set(next);
    this.write(next);
  }

  remove(id: string): void {
    const next = this.bookmarks().filter((b) => b.id !== id);
    this.bookmarks.set(next);
    this.write(next);
  }

  replaceAll(list: BaytBookmark[]): void {
    this.bookmarks.set(list);
    this.write(list);
  }

  merge(incoming: BaytBookmark[]): void {
    const byId = new Map<string, BaytBookmark>();
    for (const item of this.bookmarks()) {
      byId.set(item.id, item);
    }
    for (const item of incoming) {
      if (!item?.code || !item?.baytNumber) continue;
      const id = item.id || BaytBookmarksService.makeId(item.code, item.baytNumber);
      const existing = byId.get(id);
      if (!existing || (item.updatedAt ?? 0) >= existing.updatedAt) {
        byId.set(id, { ...item, id });
      }
    }
    const next = Array.from(byId.values()).sort((a, b) => b.updatedAt - a.updatedAt);
    this.bookmarks.set(next);
    this.write(next);
  }

  clear(): void {
    this.bookmarks.set([]);
    this.write([]);
  }

  private read(): BaytBookmark[] {
    try {
      const raw = this.document.defaultView?.localStorage.getItem(STORAGE_KEY);
      if (!raw) return [];
      const parsed = JSON.parse(raw);
      return Array.isArray(parsed) ? (parsed as BaytBookmark[]) : [];
    } catch {
      return [];
    }
  }

  private write(list: BaytBookmark[]): void {
    try {
      this.document.defaultView?.localStorage.setItem(STORAGE_KEY, JSON.stringify(list));
    } catch {
      // Ignore SSR or private browsing storage restrictions.
    }
  }
}
