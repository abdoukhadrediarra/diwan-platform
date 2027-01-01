import { Injectable, computed, signal } from '@angular/core';
import { CORPUS_STATS } from '../data/corpus-stats';
import { CorpusStats, DiwanStats } from '../models/corpus.model';

@Injectable({ providedIn: 'root' })
export class CorpusService {
  /** Static figures for now; replace with an HttpClient call to /api/v1/corpus/ when the API exists. */
  private readonly data = signal<CorpusStats>(CORPUS_STATS);

  readonly diwans = computed(() => this.data().diwans);
  readonly pages = computed(() => this.data().pages);

  /** Diwans whose whole text is typed (1-6 and al-Foulk): the words and hemistichs of the corpus. */
  readonly typed = computed(() => this.diwans().filter((d) => d.words > 0));

  /** Corpus totals, each poem counted once: the typed text plus the poems found only in the ancient diwans. */
  readonly totals = computed(() => {
    const typed = this.typed();
    const sum = (f: (d: DiwanStats) => number, list: DiwanStats[] = this.diwans()) => list.reduce((s, d) => s + f(d), 0);
    const poemsAfter = sum((d) => d.poems, typed);
    const poemsBefore = sum((d) => d.poemsBeforeNew);
    return {
      abyat: sum((d) => d.abyat, typed) + sum((d) => d.abyatBeforeNew),
      hemistichs: sum((d) => d.hemistichs, typed) + 2 * sum((d) => d.abyatBeforeNew),
      words: sum((d) => d.words, typed),
      letters: sum((d) => d.letters, typed),
      poems: poemsAfter + poemsBefore,
      poemsAfter,
      poemsBefore,
      diwans: this.diwans().filter((d) => d.kind === 'poems').length,
      books: this.diwans().filter((d) => d.kind === 'book').length,
    };
  });

  readonly largestDiwanAbyat = computed(() => Math.max(...this.diwans().map((d) => d.abyat)));
}
