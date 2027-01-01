import { Component, computed, effect, inject } from '@angular/core';
import { DecimalPipe } from '@angular/common';
import { RouterLink } from '@angular/router';
import { toSignal } from '@angular/core/rxjs-interop';
import { DiwanApi } from '../../../core/services/diwan-api.service';
import { Loadable, loadable } from '../../../core/api';
import { CorpusService } from '../../../core/services/corpus.service';
import { LanguageService } from '../../../core/services/language.service';
import { OfflineCacheService } from '../../../core/services/offline-cache.service';
import { SeoService } from '../../../core/services/seo.service';
import { diwanLabel, diwanUrlSlug } from '../../../core/paths';
import { DiwanSummary } from '../../../core/models/api.model';
import { Breadcrumb } from '../../../shared/breadcrumb/breadcrumb';

@Component({
  selector: 'app-diwan-list',
  imports: [DecimalPipe, RouterLink, Breadcrumb],
  templateUrl: './diwan-list.html',
  styleUrl: './diwan-list.scss',
})
export class DiwanList {
  private readonly corpus = inject(CorpusService);
  protected readonly i18n = inject(LanguageService);
  protected readonly offline = inject(OfflineCacheService);
  protected readonly remote = toSignal(loadable(inject(DiwanApi).diwans()), {
    initialValue: { state: 'loading' } as Loadable<DiwanSummary[]>,
  });

  /** Every diwan and book, with the figures of its complete text (always known) and its poems online (API). */
  protected readonly all = computed(() => {
    const r = this.remote();
    const online = r.state === 'ready' ? new Map(r.data.map((d) => [d.number, d.poem_count])) : null;
    return this.corpus.diwans().map((d) => ({
      ...d,
      slug: `diwan-${String(d.number).padStart(2, '0')}`,
      urlSlug: diwanUrlSlug(d.number),   // readable address (core/paths.ts)
      label: diwanLabel(d.number),
      poemCount: online ? online.get(d.number) ?? 0 : null,
    }));
  });
  protected readonly diwans = computed(() => this.all().filter((d) => d.collection === '2007'));
  protected readonly ancient = computed(() => this.all().filter((d) => d.collection === 'ancient'));

  constructor() {
    const seo = inject(SeoService);
    effect(() => {
      const origin = seo.origin();
      seo.set({
        title: `${this.i18n.t('diwans.title')} | Addiwaan`,
        description: `${this.i18n.t('diwans.intro')} ${this.i18n.t('meta.description')}`,
        path: '/diwans',
        jsonLd: {
          '@type': 'ItemList',
          name: this.i18n.t('diwans.title'),
          itemListElement: this.all().map((d) => ({
            '@type': 'ListItem',
            position: d.number,
            name: d.title,
            alternateName: d.latin,
            url: `${origin}/diwans/${d.urlSlug}`,
          })),
        },
      }, this.i18n.language());
    });
  }
}
