import { Component, computed, effect, inject } from '@angular/core';
import { DecimalPipe, NgTemplateOutlet } from '@angular/common';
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
  imports: [DecimalPipe, NgTemplateOutlet, RouterLink, Breadcrumb],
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

  /** Titles and full-text figures are always known; poem counts come from the API when it answers. */
  protected readonly diwans = computed(() => {
    const r = this.remote();
    const byNumber = r.state === 'ready' ? new Map(r.data.map((d) => [d.number, d])) : null;
    return this.corpus.diwans().filter((d) => d.number < 100).map((d) => ({
      ...d,
      slug: `diwan-${String(d.number).padStart(2, '0')}`,
      urlSlug: diwanUrlSlug(d.number),   // readable address (core/paths.ts)
      poemCount: byNumber ? byNumber.get(d.number)?.poem_count ?? 0 : null,
      poemsTotal: byNumber?.get(d.number)?.corpus_poems ?? null,
    }));
  });

  /** The books of the recent series (7, 11) and the ancient diwans and books: listed with their figures;
   *  their text follows after manual review. Only diwans whose names the site knows get a page link. */
  protected readonly recentBooks = computed(() => this.fromApi((d) => d.collection === '2007' && d.kind === 'book'));
  protected readonly ancient = computed(() => this.fromApi((d) => d.collection === 'ancient'));

  private fromApi(keep: (d: DiwanSummary) => boolean) {
    const r = this.remote();
    if (r.state !== 'ready') return [];
    const known = new Set(this.corpus.diwans().map((d) => d.number));
    return r.data.filter(keep).map((d) => ({
      ...d,
      label: diwanLabel(d.number),
      link: known.has(d.number) ? diwanUrlSlug(d.number) : null,
    }));
  }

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
          itemListElement: this.diwans().map((d) => ({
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
