import { Injectable, inject } from '@angular/core';
import { BaytBookmark, BaytBookmarksService } from './bayt-bookmarks.service';
import { FavoritePoem, FavoritesService } from './favorites.service';
import { ReadingProgress, ReadingProgressService } from './reading-progress.service';
import { ReaderSettingsService } from './reader-settings.service';
import { WirdExportState, WirdService } from './wird.service';

export interface DiwanBackupPayload {
  version: 1;
  exportedAt: string;
  favorites: FavoritePoem[];
  baytBookmarks: BaytBookmark[];
  wirds: WirdExportState;
  readingProgress: ReadingProgress | null;
  readerSettings: {
    theme: string;
    fontSizeLevel: number;
    lineSpacing: string;
  };
}

@Injectable({ providedIn: 'root' })
export class BackupService {
  private readonly favorites = inject(FavoritesService);
  private readonly bookmarks = inject(BaytBookmarksService);
  private readonly wirds = inject(WirdService);
  private readonly progress = inject(ReadingProgressService);
  private readonly reader = inject(ReaderSettingsService);

  buildPayload(): DiwanBackupPayload {
    return {
      version: 1,
      exportedAt: new Date().toISOString(),
      favorites: this.favorites.favorites(),
      baytBookmarks: this.bookmarks.bookmarks(),
      wirds: this.wirds.exportState(),
      readingProgress: this.progress.lastRead(),
      readerSettings: this.reader.exportSettings(),
    };
  }

  downloadBackup(): void {
    if (typeof window === 'undefined') return;
    const json = JSON.stringify(this.buildPayload(), null, 2);
    const blob = new Blob([json], { type: 'application/json;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = 'diwan-sauvegarde.json';
    link.click();
    URL.revokeObjectURL(url);
  }

  importFromJson(raw: string): boolean {
    try {
      const parsed = JSON.parse(raw) as Partial<DiwanBackupPayload>;
      if (!parsed || typeof parsed !== 'object') return false;

      if (Array.isArray(parsed.favorites)) {
        for (const fav of parsed.favorites) {
          if (fav?.code && fav?.diwanSlug && fav?.slug && !this.favorites.isFavorite(fav.code)) {
            this.favorites.toggle({
              code: fav.code,
              number: fav.number,
              slug: fav.slug,
              title: fav.title,
              diwanSlug: fav.diwanSlug,
              diwanNumber: fav.diwanNumber,
              baytCount: fav.baytCount,
              isAcrostic: fav.isAcrostic,
            });
          }
        }
      }

      if (Array.isArray(parsed.baytBookmarks)) {
        this.bookmarks.merge(parsed.baytBookmarks);
      }

      if (parsed.wirds && typeof parsed.wirds === 'object') {
        this.wirds.importState(parsed.wirds);
      }

      if (parsed.readingProgress?.code) {
        this.progress.save(parsed.readingProgress);
      }

      if (parsed.readerSettings && typeof parsed.readerSettings === 'object') {
        this.reader.importSettings(parsed.readerSettings);
      }

      return true;
    } catch {
      return false;
    }
  }
}
