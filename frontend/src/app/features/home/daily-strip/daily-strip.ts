import { DecimalPipe } from '@angular/common';
import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';

import { DiwanApi } from '../../../core/services/diwan-api.service';
import { LanguageService } from '../../../core/services/language.service';
import { ReadingProgressService } from '../../../core/services/reading-progress.service';
import { DiwanSummary, PoemSummary } from '../../../core/models/api.model';
import { poemPath } from '../../../core/paths';

interface DailyPick {
  diwan: DiwanSummary;
  poem: PoemSummary;
}

@Component({
  selector: 'app-daily-strip',
  imports: [DecimalPipe, RouterLink],
  templateUrl: './daily-strip.html',
  styleUrl: './daily-strip.scss',
})
export class DailyStrip implements OnInit {
  private readonly api = inject(DiwanApi);
  protected readonly progress = inject(ReadingProgressService);
  protected readonly i18n = inject(LanguageService);

  protected readonly dailyPick = signal<DailyPick | null>(null);
  /** Readable address of the poem of the day (core/paths.ts). */
  protected readonly pickPath = computed(() => {
    const pick = this.dailyPick();
    return pick ? poemPath(pick.diwan.number, pick.poem) : '/diwans';
  });

  protected readonly hijriDate = computed(() => {
    const lang = this.i18n.language();
    const locale = lang === 'ar' ? 'ar-TN-u-ca-islamic' : lang === 'en' ? 'en-u-ca-islamic' : 'fr-FR-u-ca-islamic';
    try {
      return new Intl.DateTimeFormat(locale, {
        day: 'numeric',
        month: 'long',
        year: 'numeric',
      }).format(new Date());
    } catch {
      return '';
    }
  });

  protected readonly progressPct = computed(() => {
    const r = this.progress.lastRead();
    if (!r || r.baytCount <= 0) return 0;
    return Math.min(100, Math.max(0, Math.round((r.baytNumber / r.baytCount) * 100)));
  });

  protected readonly resumeProgressText = computed(() => {
    const r = this.progress.lastRead();
    if (!r) return '';
    return this.i18n
      .t('daily.baytProgress')
      .replace('{current}', String(r.baytNumber))
      .replace('{total}', String(r.baytCount));
  });

  ngOnInit(): void {
    if (typeof window === 'undefined') return;
    this.loadDailyPoem();
  }

  private loadDailyPoem(): void {
    const now = new Date();
    const seed = now.getFullYear() * 10000 + (now.getMonth() + 1) * 100 + now.getDate();

    this.api.corpus().subscribe({
      next: (corpus) => {
        const available = corpus.diwans.filter((d) => d.poem_count > 0);
        if (available.length === 0) return;
        const chosen = available[seed % available.length];
        this.api.diwan(chosen.slug).subscribe({
          next: (detail) => {
            if (detail.poems.length === 0) return;
            const poem = detail.poems[seed % detail.poems.length];
            this.dailyPick.set({ diwan: chosen, poem });
          },
          error: () => {
            // Silently ignore offline/transient errors on home showcase.
          },
        });
      },
      error: () => {
        // Silently ignore offline/transient errors on home showcase.
      },
    });
  }
}
