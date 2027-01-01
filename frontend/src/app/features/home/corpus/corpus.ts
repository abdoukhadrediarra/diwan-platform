import { Component, computed, inject } from '@angular/core';
import { DecimalPipe } from '@angular/common';
import { RouterLink } from '@angular/router';
import { toSignal } from '@angular/core/rxjs-interop';
import { CorpusService } from '../../../core/services/corpus.service';
import { DiwanApi } from '../../../core/services/diwan-api.service';
import { Loadable, loadable } from '../../../core/api';
import { CorpusOverview } from '../../../core/models/api.model';
import { LanguageService } from '../../../core/services/language.service';
import { diwanLabel, diwanUrlSlug } from '../../../core/paths';

@Component({
  selector: 'app-corpus',
  imports: [DecimalPipe, RouterLink],
  templateUrl: './corpus.html',
  styleUrl: './corpus.scss',
})
export class Corpus {
  protected readonly i18n = inject(LanguageService);
  protected readonly corpus = inject(CorpusService);

  /** Live counts from the database: how many khassaïdes are already online. */
  private readonly live = toSignal(loadable(inject(DiwanApi).corpus()), {
    initialValue: { state: 'loading' } as Loadable<CorpusOverview>,
  });
  protected readonly online = computed(() => {
    const l = this.live();
    return l.state === 'ready'
      ? { total: l.data.poem_count,
          byDiwan: l.data.online_by_diwan
            ? new Map(Object.entries(l.data.online_by_diwan).map(([n, c]) => [Number(n), c]))
            : new Map(l.data.diwans.map((d) => [d.number, d.poem_count])) }
      : null;
  });

  /** Every poem known to the platform (online or in review): after the exile (the 7 diwans) and before it. */
  protected readonly poems = computed(() => {
    const l = this.live();
    return l.state === 'ready' && l.data.corpus_poems
      ? { total: l.data.corpus_poems, after: l.data.poems_after ?? 0, before: l.data.poems_before ?? 0,
          abyat: l.data.corpus_abyat, abyatBefore: l.data.abyat_before ?? 0 }
      : null;
  });

  protected slug(n: number): string { return diwanUrlSlug(n); }   // readable address (core/paths.ts)

  /** The tables: the recent diwans, then the ancient ones (all with their figures; poems online as reviewed). */
  protected readonly groups = [
    { key: '2007', title: 'diwans.mainTitle', diwans: computed(() => this.corpus.diwans().filter((d) => d.collection === '2007')) },
    { key: 'ancient', title: 'diwans.ancientTitle', diwans: computed(() => this.corpus.diwans().filter((d) => d.collection === 'ancient')) },
  ];

  protected label(n: number): string { return diwanLabel(n); }
}
