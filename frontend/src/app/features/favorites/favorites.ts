import { Component, computed, effect, inject, signal } from '@angular/core';
import { DecimalPipe } from '@angular/common';
import { RouterLink } from '@angular/router';
import { FavoritesService } from '../../core/services/favorites.service';
import { BaytBookmarksService } from '../../core/services/bayt-bookmarks.service';
import { WirdService } from '../../core/services/wird.service';
import { BackupService } from '../../core/services/backup.service';
import { DiwanApi } from '../../core/services/diwan-api.service';
import { OfflineCacheService } from '../../core/services/offline-cache.service';
import { LanguageService } from '../../core/services/language.service';
import { SeoService } from '../../core/services/seo.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { normalizeArabic } from '../../core/arabic';
import { Breadcrumb } from '../../shared/breadcrumb/breadcrumb';

@Component({
  selector: 'app-favorites',
  imports: [DecimalPipe, RouterLink, Breadcrumb, TranslatePipe],
  templateUrl: './favorites.html',
  styleUrl: './favorites.scss',
})
export class FavoritesPage {
  private readonly api = inject(DiwanApi);
  protected readonly offline = inject(OfflineCacheService);
  protected readonly favoritesService = inject(FavoritesService);
  protected readonly baytBookmarks = inject(BaytBookmarksService);
  protected readonly wirds = inject(WirdService);
  protected readonly backup = inject(BackupService);
  protected readonly lang = inject(LanguageService);

  protected readonly tab = signal<'poems' | 'notes' | 'wirds'>('poems');
  protected readonly query = signal('');
  protected readonly newWirdName = signal('');
  protected readonly statusMessage = signal('');

  protected readonly pinnedFavCount = computed(() =>
    this.favoritesService.favorites().filter((p) => this.offline.isPoemPinned(p.diwanSlug, p.slug)).length,
  );

  protected readonly filteredFavorites = computed(() => {
    const list = this.favoritesService.favorites();
    const q = normalizeArabic(this.query().trim());
    if (!q) return list;

    return list.filter((poem) =>
      normalizeArabic(poem.title).includes(q) ||
      poem.code.toLowerCase().includes(q.toLowerCase()) ||
      String(poem.number) === q ||
      String(poem.diwanNumber) === q,
    );
  });

  constructor() {
    const seo = inject(SeoService);
    effect(() => {
      seo.set({
        title: `${this.lang.t('fav.title')} | Addiwaan`,
        description: this.lang.t('meta.description'),
        path: '/favoris',
        index: false,
      }, this.lang.language());
    });
  }

  protected async downloadFavoritesOffline(): Promise<void> {
    try {
      await this.api.downloadFavoritesOffline(this.favoritesService.favorites());
    } catch (err) {
      console.error('Erreur téléchargement hors-ligne des favoris', err);
    }
  }

  protected onSearch(event: Event): void {
    this.query.set((event.target as HTMLInputElement).value);
  }

  protected clearSearch(): void {
    this.query.set('');
  }

  protected remove(event: Event, code: string): void {
    event.preventDefault();
    event.stopPropagation();
    this.favoritesService.remove(code);
  }

  protected clearAll(): void {
    if (typeof window !== 'undefined' && window.confirm(this.lang.t('fav.clearConfirm'))) {
      this.favoritesService.clear();
    }
  }

  protected createWird(): void {
    if (this.wirds.createList(this.newWirdName())) {
      this.newWirdName.set('');
    }
  }

  protected exportBackup(): void {
    this.backup.downloadBackup();
    this.flash(this.lang.t('backup.exported'));
  }

  protected async importBackup(event: Event): Promise<void> {
    const input = event.target as HTMLInputElement;
    const file = input.files?.[0];
    if (!file) return;
    const text = await file.text();
    const ok = this.backup.importFromJson(text);
    this.flash(this.lang.t(ok ? 'backup.imported' : 'backup.invalid'));
    input.value = '';
  }

  protected exportFavorites(): void {
    const list = this.favoritesService.favorites();
    if (list.length === 0 || typeof window === 'undefined') return;

    const content = list
      .map(
        (p) =>
          `Diwan ${p.diwanNumber} - ${this.lang.t('detail.poemTag')} ${p.number} (${p.code}): ${p.title} (${p.baytCount} ${this.lang.t('corpus.abyat')})`,
      )
      .join('\n');

    const header = this.lang.t('fav.exportedTitle');
    const blob = new Blob([`${header}\n\n${content}`], { type: 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = 'diwan-mes-favoris.txt';
    link.click();
    URL.revokeObjectURL(url);
  }

  private flash(msg: string): void {
    this.statusMessage.set(msg);
    setTimeout(() => {
      if (this.statusMessage() === msg) this.statusMessage.set('');
    }, 3000);
  }
}
