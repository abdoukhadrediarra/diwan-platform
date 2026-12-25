import { DOCUMENT } from '@angular/common';
import { Injectable, computed, effect, inject, signal } from '@angular/core';

export type ReaderTheme = 'light' | 'sepia' | 'dark' | 'amoled';
export type LineSpacing = 'compact' | 'normal' | 'relaxed';

export interface FontSizeOption {
  level: number;
  label: string;
  cssSize: string;
}

export const FONT_SIZE_LEVELS: FontSizeOption[] = [
  { level: 1, label: 'Petit', cssSize: '1.45rem' },
  { level: 2, label: 'Moyen', cssSize: '1.68rem' },
  { level: 3, label: 'Normal', cssSize: '1.9rem' },
  { level: 4, label: 'Grand', cssSize: '2.25rem' },
  { level: 5, label: 'Très grand', cssSize: '2.65rem' },
];

export const LINE_SPACING_CSS: Record<LineSpacing, string> = {
  compact: '1.75',
  normal: '2.1',
  relaxed: '2.55',
};

const THEME_STORAGE_KEY = 'diwan.reader.theme';
const FONT_STORAGE_KEY = 'diwan.reader.fontSizeLevel';
const SPACING_STORAGE_KEY = 'diwan.reader.lineSpacing';

@Injectable({ providedIn: 'root' })
export class ReaderSettingsService {
  private readonly document = inject(DOCUMENT);

  readonly theme = signal<ReaderTheme>('light');
  readonly fontSizeLevel = signal<number>(3);
  readonly lineSpacing = signal<LineSpacing>('normal');

  readonly currentFontSize = computed(() => {
    const lvl = this.fontSizeLevel();
    return FONT_SIZE_LEVELS.find((f) => f.level === lvl) ?? FONT_SIZE_LEVELS[2];
  });

  constructor() {
    this.loadSavedSettings();

    effect(() => {
      const currentTheme = this.theme();
      const currentFont = this.currentFontSize();
      const currentSpacing = this.lineSpacing();

      this.saveSettings(currentTheme, currentFont.level, currentSpacing);

      if (this.document?.documentElement) {
        this.document.documentElement.setAttribute('data-theme', currentTheme);
        this.document.documentElement.style.setProperty('--bayt-font-size', currentFont.cssSize);
        this.document.documentElement.style.setProperty('--bayt-line-height', LINE_SPACING_CSS[currentSpacing]);
      }
    });
  }

  setTheme(newTheme: ReaderTheme): void {
    this.theme.set(newTheme);
  }

  setLineSpacing(spacing: LineSpacing): void {
    this.lineSpacing.set(spacing);
  }

  increaseFontSize(): void {
    this.fontSizeLevel.update((lvl) => Math.min(5, lvl + 1));
  }

  decreaseFontSize(): void {
    this.fontSizeLevel.update((lvl) => Math.max(1, lvl - 1));
  }

  resetFontSize(): void {
    this.fontSizeLevel.set(3);
  }

  exportSettings(): { theme: ReaderTheme; fontSizeLevel: number; lineSpacing: LineSpacing } {
    return {
      theme: this.theme(),
      fontSizeLevel: this.fontSizeLevel(),
      lineSpacing: this.lineSpacing(),
    };
  }

  importSettings(data: Partial<{ theme: string; fontSizeLevel: number; lineSpacing: string }>): void {
    if (data.theme && ['light', 'sepia', 'dark', 'amoled'].includes(data.theme)) {
      this.theme.set(data.theme as ReaderTheme);
    }
    if (typeof data.fontSizeLevel === 'number' && data.fontSizeLevel >= 1 && data.fontSizeLevel <= 5) {
      this.fontSizeLevel.set(Math.round(data.fontSizeLevel));
    }
    if (data.lineSpacing && ['compact', 'normal', 'relaxed'].includes(data.lineSpacing)) {
      this.lineSpacing.set(data.lineSpacing as LineSpacing);
    }
  }

  private loadSavedSettings(): void {
    try {
      if (typeof window !== 'undefined' && window.localStorage) {
        const savedTheme = window.localStorage.getItem(THEME_STORAGE_KEY) as ReaderTheme | null;
        if (savedTheme && ['light', 'sepia', 'dark', 'amoled'].includes(savedTheme)) {
          this.theme.set(savedTheme);
        }

        const savedFont = window.localStorage.getItem(FONT_STORAGE_KEY);
        if (savedFont) {
          const parsed = parseInt(savedFont, 10);
          if (parsed >= 1 && parsed <= 5) {
            this.fontSizeLevel.set(parsed);
          }
        }

        const savedSpacing = window.localStorage.getItem(SPACING_STORAGE_KEY) as LineSpacing | null;
        if (savedSpacing && ['compact', 'normal', 'relaxed'].includes(savedSpacing)) {
          this.lineSpacing.set(savedSpacing);
        }
      }
    } catch {
      // Safe fallback on storage restrictions
    }
  }

  private saveSettings(theme: ReaderTheme, fontLevel: number, spacing: LineSpacing): void {
    try {
      if (typeof window !== 'undefined' && window.localStorage) {
        window.localStorage.setItem(THEME_STORAGE_KEY, theme);
        window.localStorage.setItem(FONT_STORAGE_KEY, String(fontLevel));
        window.localStorage.setItem(SPACING_STORAGE_KEY, spacing);
      }
    } catch {
      // Safe fallback
    }
  }
}
