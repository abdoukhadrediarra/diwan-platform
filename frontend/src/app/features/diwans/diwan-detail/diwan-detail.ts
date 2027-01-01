import { Component, computed, effect, inject, signal } from '@angular/core';
import { DecimalPipe } from '@angular/common';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { toSignal } from '@angular/core/rxjs-interop';
import { switchMap } from 'rxjs';
import { DiwanApi } from '../../../core/services/diwan-api.service';
import { Loadable, loadable } from '../../../core/api';
import { DiwanDetail, PoemSummary } from '../../../core/models/api.model';
import { FavoritesService } from '../../../core/services/favorites.service';
import { OfflineCacheService } from '../../../core/services/offline-cache.service';
import { normalizeArabic } from '../../../core/arabic';
import { apiDiwanSlug, diwanLabel, diwanNames, diwanPath, poemPath } from '../../../core/paths';
import { CORPUS_STATS } from '../../../core/data/corpus-stats';
import { LanguageService } from '../../../core/services/language.service';
import { SeoService } from '../../../core/services/seo.service';
import { Breadcrumb } from '../../../shared/breadcrumb/breadcrumb';
import { NotFound } from '../../../shared/not-found/not-found';

@Component({
  selector: 'app-diwan-detail',
  imports: [DecimalPipe, RouterLink, Breadcrumb, NotFound],
  templateUrl: './diwan-detail.html',
  styleUrl: './diwan-detail.scss',
})
export class DiwanDetailPage {
  private readonly api = inject(DiwanApi);
  protected readonly favorites = inject(FavoritesService);
  protected readonly offline = inject(OfflineCacheService);
  protected readonly i18n = inject(LanguageService);

  protected readonly diwan = toSignal(
    inject(ActivatedRoute).paramMap.pipe(switchMap((p) => loadable(this.api.diwan(apiDiwanSlug(p.get('diwan')))))),
    { initialValue: { state: 'loading' } as Loadable<DiwanDetail> },
  );

  protected label(n: number): string { return diwanLabel(n); }
  protected stats(n: number) { return CORPUS_STATS.diwans.find((x) => x.number === n); }

  protected readonly query = signal('');
  protected readonly activeFilter = signal<'all' | 'acrostic' | 'short' | 'medium' | 'long' | 'offline'>('all');
  protected readonly currentPage = signal(1);
  protected readonly pageSize = 50;

  protected readonly filteredPoems = computed(() => {
    const d = this.diwan();
    if (d.state !== 'ready') return [];
    const q = normalizeArabic(this.query());
    const f = this.activeFilter();
    return d.data.poems.filter((p) => {
      if (q && !normalizeArabic(p.title).includes(q) && String(p.number) !== q) return false;
      if (f === 'acrostic') return p.is_acrostic;
      if (f === 'short') return p.bayt_count <= 30;
      if (f === 'medium') return p.bayt_count > 30 && p.bayt_count <= 100;
      if (f === 'long') return p.bayt_count > 100;
      if (f === 'offline') return this.offline.isPoemCached(d.data.slug, p.slug);
      return true;
    });
  });

  protected setFilter(filter: 'all' | 'acrostic' | 'short' | 'medium' | 'long' | 'offline'): void {
    this.activeFilter.set(filter);
    this.currentPage.set(1);
  }

  protected readonly totalPages = computed(() => {
    return Math.max(1, Math.ceil(this.filteredPoems().length / this.pageSize));
  });

  protected readonly pagesList = computed(() => {
    const count = this.totalPages();
    return Array.from({ length: count }, (_, i) => i + 1);
  });

  protected readonly poems = computed(() => {
    const start = (this.currentPage() - 1) * this.pageSize;
    return this.filteredPoems().slice(start, start + this.pageSize);
  });

  protected readonly paginationInfo = computed(() => {
    const total = this.filteredPoems().length;
    if (total === 0) return '';
    const start = (this.currentPage() - 1) * this.pageSize + 1;
    const end = Math.min(this.currentPage() * this.pageSize, total);
    return this.i18n.t('pagination.showing')
      .replace('{start}', String(start))
      .replace('{end}', String(end))
      .replace('{total}', String(total));
  });

  constructor() {
    const seo = inject(SeoService);
    effect(() => {
      const d = this.diwan();
      if (d.state !== 'ready') return;
      const path = diwanPath(d.data.number);
      seo.useAddress(path);
      const origin = seo.origin();
      const names = diwanNames(d.data.number);
      seo.set({
        title: `${names.arabic} (${names.latin}) – Cheikh Ahmadou Bamba | Addiwaan`,
        description: this.i18n.t('meta.diwanDescription')
          .replace('{title}', `${names.arabic} (${names.latin})`)
          .replace('{n}', String(d.data.number))
          .replace('{count}', String(d.data.poem_count)),
        path,
        jsonLd: {
          '@type': 'Book',
          '@id': origin + path,
          url: origin + path,
          name: names.arabic,
          alternateName: [names.latin, `Diwan ${d.data.number}`],
          inLanguage: 'ar',
          author: { '@type': 'Person', name: 'Cheikh Ahmadou Bamba' },
          hasPart: d.data.poems.map((poem) => ({
            '@type': 'CreativeWork',
            name: poem.title,
            ...(poem.title_latin ? { alternateName: poem.title_latin } : {}),
            url: origin + poemPath(d.data.number, poem),
            position: poem.number,
          })),
        },
      }, this.i18n.language());
    });
  }

  /** Readable address of a poem of this diwan (core/paths.ts). */
  protected poemPath(n: number, poem: PoemSummary): string {
    return poemPath(n, poem);
  }

  protected onSearch(event: Event): void {
    this.query.set((event.target as HTMLInputElement).value);
    this.currentPage.set(1);
  }

  protected clearSearch(): void {
    this.query.set('');
    this.currentPage.set(1);
  }

  protected setPage(page: number): void {
    if (page >= 1 && page <= this.totalPages() && page !== this.currentPage()) {
      this.currentPage.set(page);
      this.scrollToTop();
    }
  }

  protected prevPage(): void {
    if (this.currentPage() > 1) {
      this.currentPage.update((p) => p - 1);
      this.scrollToTop();
    }
  }

  protected nextPage(): void {
    if (this.currentPage() < this.totalPages()) {
      this.currentPage.update((p) => p + 1);
      this.scrollToTop();
    }
  }

  private scrollToTop(): void {
    if (typeof window !== 'undefined') {
      const el = document.querySelector('.list-tools') || document.querySelector('.poem-list');
      if (el) {
        el.scrollIntoView({ behavior: 'smooth', block: 'start' });
      }
    }
  }

  protected async downloadOffline(slug: string): Promise<void> {
    try {
      await this.api.downloadDiwanOffline(slug);
    } catch (err) {
      console.error('Erreur téléchargement hors-ligne du diwan', err);
    }
  }

  protected async removeOffline(slug: string): Promise<void> {
    await this.offline.removeDiwanPoems(slug);
  }

  protected toggleFavorite(event: Event, poem: PoemSummary, diwan: DiwanDetail): void {
    event.preventDefault();
    event.stopPropagation();
    this.favorites.toggle({
      code: poem.code,
      number: poem.number,
      slug: poem.slug,
      title: poem.title,
      diwanSlug: diwan.slug,
      diwanNumber: diwan.number,
      baytCount: poem.bayt_count,
      isAcrostic: poem.is_acrostic,
    });
  }
}
