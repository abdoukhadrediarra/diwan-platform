import { DOCUMENT } from '@angular/common';
import { Injectable, inject, signal } from '@angular/core';

export interface ReadingProgress {
  code: string;
  diwanSlug: string;
  diwanNumber: number;
  poemSlug: string;
  poemNumber: number;
  title: string;
  baytNumber: number;
  baytCount: number;
  updatedAt: number;
}

const STORAGE_KEY = 'diwan-last-reading';

/**
 * Tracks the reader's last opened khassida and bayt position in localStorage.
 * Safe for Angular SSR: all browser storage accesses are guarded.
 */
@Injectable({ providedIn: 'root' })
export class ReadingProgressService {
  private readonly document = inject(DOCUMENT);

  readonly lastRead = signal<ReadingProgress | null>(this.read());

  save(progress: Omit<ReadingProgress, 'updatedAt'> & { updatedAt?: number }): void {
    const entry: ReadingProgress = {
      ...progress,
      baytNumber: Math.max(1, progress.baytCount > 0 ? Math.min(progress.baytNumber, progress.baytCount) : progress.baytNumber),
      updatedAt: progress.updatedAt ?? Date.now(),
    };
    this.lastRead.set(entry);
    this.write(entry);
  }

  updateBayt(code: string, baytNumber: number): void {
    const current = this.lastRead();
    if (!current || current.code !== code) return;
    this.save({ ...current, baytNumber });
  }

  clear(): void {
    this.lastRead.set(null);
    try {
      this.document.defaultView?.localStorage.removeItem(STORAGE_KEY);
    } catch {
      // Ignore SSR or private browsing storage restrictions.
    }
  }

  private read(): ReadingProgress | null {
    try {
      const raw = this.document.defaultView?.localStorage.getItem(STORAGE_KEY);
      if (!raw) return null;
      const parsed = JSON.parse(raw) as Partial<ReadingProgress>;
      if (!parsed || typeof parsed !== 'object' || !parsed.code || !parsed.diwanSlug || !parsed.poemSlug) {
        return null;
      }
      return {
        code: String(parsed.code),
        diwanSlug: String(parsed.diwanSlug),
        diwanNumber: Number(parsed.diwanNumber ?? 0),
        poemSlug: String(parsed.poemSlug),
        poemNumber: Number(parsed.poemNumber ?? 0),
        title: String(parsed.title ?? parsed.code),
        baytNumber: Number(parsed.baytNumber ?? 1),
        baytCount: Number(parsed.baytCount ?? 0),
        updatedAt: Number(parsed.updatedAt ?? Date.now()),
      };
    } catch {
      return null;
    }
  }

  private write(entry: ReadingProgress): void {
    try {
      this.document.defaultView?.localStorage.setItem(STORAGE_KEY, JSON.stringify(entry));
    } catch {
      // Ignore SSR or private browsing storage restrictions.
    }
  }
}
