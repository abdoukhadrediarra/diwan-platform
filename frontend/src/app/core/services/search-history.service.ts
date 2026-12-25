import { DOCUMENT } from '@angular/common';
import { Injectable, inject, signal } from '@angular/core';

const STORAGE_KEY = 'diwan-search-history';
const MAX_ITEMS = 8;

@Injectable({ providedIn: 'root' })
export class SearchHistoryService {
  private readonly document = inject(DOCUMENT);

  readonly items = signal<string[]>(this.read());

  add(query: string): void {
    const trimmed = query.trim();
    if (trimmed.length < 2) return;
    const next = [trimmed, ...this.items().filter((q) => q.toLowerCase() !== trimmed.toLowerCase())].slice(
      0,
      MAX_ITEMS,
    );
    this.items.set(next);
    this.write(next);
  }

  remove(query: string): void {
    const next = this.items().filter((q) => q !== query);
    this.items.set(next);
    this.write(next);
  }

  clear(): void {
    this.items.set([]);
    this.write([]);
  }

  private read(): string[] {
    try {
      const raw = this.document.defaultView?.localStorage.getItem(STORAGE_KEY);
      if (!raw) return [];
      const parsed = JSON.parse(raw);
      return Array.isArray(parsed) ? parsed.filter((v): v is string => typeof v === 'string').slice(0, MAX_ITEMS) : [];
    } catch {
      return [];
    }
  }

  private write(list: string[]): void {
    try {
      this.document.defaultView?.localStorage.setItem(STORAGE_KEY, JSON.stringify(list));
    } catch {
      // Ignore SSR or private browsing storage restrictions.
    }
  }
}
