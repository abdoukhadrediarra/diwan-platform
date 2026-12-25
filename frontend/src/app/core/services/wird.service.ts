import { DOCUMENT } from '@angular/common';
import { Injectable, computed, inject, signal } from '@angular/core';

export interface WirdItem {
  code: string;
  diwanSlug: string;
  diwanNumber: number;
  poemSlug: string;
  poemNumber: number;
  title: string;
  baytCount: number;
}

export interface WirdList {
  id: string;
  name: string;
  items: WirdItem[];
}

export interface WirdActivity {
  completedToday: Record<string, string[]>;
  streak: number;
  lastCompletedDate: string;
}

export interface WirdExportState {
  lists: WirdList[];
  activity: WirdActivity;
}

const STORAGE_KEY = 'diwan-wirds';

function todayKey(date = new Date()): string {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, '0');
  const d = String(date.getDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

function yesterdayKey(): string {
  const d = new Date();
  d.setDate(d.getDate() - 1);
  return todayKey(d);
}

const DEFAULT_LISTS: WirdList[] = [
  { id: 'morning', name: 'Wird du matin', items: [] },
  { id: 'friday', name: 'Vendredi', items: [] },
  { id: 'magal', name: 'Magal', items: [] },
];

@Injectable({ providedIn: 'root' })
export class WirdService {
  private readonly document = inject(DOCUMENT);

  private readonly state = signal<WirdExportState>(this.read());

  readonly lists = computed(() => this.state().lists);
  readonly activity = computed(() => this.state().activity);
  readonly streak = computed(() => this.state().activity.streak);

  createList(name: string): string | null {
    const trimmed = name.trim();
    if (!trimmed) return null;
    const id = `wird-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`;
    const next: WirdExportState = {
      ...this.state(),
      lists: [...this.state().lists, { id, name: trimmed, items: [] }],
    };
    this.commit(next);
    return id;
  }

  deleteList(id: string): void {
    const current = this.state();
    const completedToday = { ...current.activity.completedToday };
    delete completedToday[id];
    this.commit({
      lists: current.lists.filter((l) => l.id !== id),
      activity: { ...current.activity, completedToday },
    });
  }

  isInList(listId: string, code: string): boolean {
    const list = this.state().lists.find((l) => l.id === listId);
    return list ? list.items.some((i) => i.code === code) : false;
  }

  addPoem(listId: string, item: WirdItem): void {
    const current = this.state();
    const lists = current.lists.map((l) => {
      if (l.id !== listId || l.items.some((i) => i.code === item.code)) return l;
      return { ...l, items: [...l.items, item] };
    });
    this.commit({ ...current, lists });
  }

  removePoem(listId: string, code: string): void {
    const current = this.state();
    const lists = current.lists.map((l) => {
      if (l.id !== listId) return l;
      return { ...l, items: l.items.filter((i) => i.code !== code) };
    });
    this.commit({ ...current, lists });
  }

  isCompletedToday(listId: string, code: string): boolean {
    const done = this.state().activity.completedToday[listId] ?? [];
    return this.state().activity.lastCompletedDate === todayKey() && done.includes(code);
  }

  toggleCompletedToday(listId: string, code: string): void {
    const today = todayKey();
    const current = this.state();
    const isSameDay = current.activity.lastCompletedDate === today;
    const completedToday: Record<string, string[]> = isSameDay ? { ...current.activity.completedToday } : {};
    const listDone = new Set(completedToday[listId] ?? []);

    if (listDone.has(code)) {
      listDone.delete(code);
    } else {
      listDone.add(code);
    }
    completedToday[listId] = Array.from(listDone);

    const anyCompleted = Object.values(completedToday).some((arr) => arr.length > 0);
    let streak = current.activity.streak;
    if (anyCompleted) {
      if (!isSameDay) {
        streak = current.activity.lastCompletedDate === yesterdayKey() ? streak + 1 : 1;
      } else if (streak === 0) {
        streak = 1;
      }
    }

    this.commit({
      ...current,
      activity: {
        completedToday,
        streak,
        lastCompletedDate: anyCompleted ? today : current.activity.lastCompletedDate,
      },
    });
  }

  exportState(): WirdExportState {
    return this.state();
  }

  importState(data: Partial<WirdExportState>): void {
    if (!data || typeof data !== 'object') return;
    const lists = Array.isArray(data.lists) && data.lists.length > 0 ? data.lists : this.state().lists;
    const activity = data.activity && typeof data.activity === 'object'
      ? {
          completedToday: data.activity.completedToday ?? {},
          streak: Number(data.activity.streak ?? 0),
          lastCompletedDate: String(data.activity.lastCompletedDate ?? ''),
        }
      : this.state().activity;
    this.commit({ lists, activity });
  }

  private commit(next: WirdExportState): void {
    this.state.set(next);
    try {
      this.document.defaultView?.localStorage.setItem(STORAGE_KEY, JSON.stringify(next));
    } catch {
      // Ignore SSR or private browsing storage restrictions.
    }
  }

  private read(): WirdExportState {
    try {
      const raw = this.document.defaultView?.localStorage.getItem(STORAGE_KEY);
      if (!raw) {
        return {
          lists: DEFAULT_LISTS.map((l) => ({ ...l, items: [] })),
          activity: { completedToday: {}, streak: 0, lastCompletedDate: '' },
        };
      }
      const parsed = JSON.parse(raw) as Partial<WirdExportState>;
      const lists = Array.isArray(parsed.lists) && parsed.lists.length > 0
        ? parsed.lists
        : DEFAULT_LISTS.map((l) => ({ ...l, items: [] }));
      const rawAct = parsed.activity;
      const activity: WirdActivity = rawAct && typeof rawAct === 'object'
        ? {
            completedToday: rawAct.lastCompletedDate === todayKey() ? (rawAct.completedToday ?? {}) : {},
            streak: Number(rawAct.streak ?? 0),
            lastCompletedDate: String(rawAct.lastCompletedDate ?? ''),
          }
        : { completedToday: {}, streak: 0, lastCompletedDate: '' };
      return { lists, activity };
    } catch {
      return {
        lists: DEFAULT_LISTS.map((l) => ({ ...l, items: [] })),
        activity: { completedToday: {}, streak: 0, lastCompletedDate: '' },
      };
    }
  }
}
