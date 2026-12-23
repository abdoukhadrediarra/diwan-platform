import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable, catchError, firstValueFrom, from, switchMap, tap, throwError } from 'rxjs';
import { API_BASE_URL } from '../api';
import { CorpusOverview, DiwanDetail, DiwanSummary, PoemDetail } from '../models/api.model';
import { FavoritePoem } from './favorites.service';
import { OfflineCacheService } from './offline-cache.service';

interface DiwanBundleResponse {
  diwan: DiwanDetail;
  poems: PoemDetail[];
}

@Injectable({ providedIn: 'root' })
export class DiwanApi {
  private readonly http = inject(HttpClient);
  private readonly base = inject(API_BASE_URL);
  private readonly offline = inject(OfflineCacheService);

  corpus(): Observable<CorpusOverview> {
    return this.http.get<CorpusOverview>(`${this.base}/corpus/`).pipe(
      tap((data) => void this.offline.saveMeta('corpus', data)),
      catchError((err) => this.fallbackMeta<CorpusOverview>('corpus', err)),
    );
  }

  diwans(): Observable<DiwanSummary[]> {
    return this.http.get<DiwanSummary[]>(`${this.base}/diwans/`).pipe(
      tap((data) => void this.offline.saveMeta('diwans', data)),
      catchError((err) => this.fallbackMeta<DiwanSummary[]>('diwans', err)),
    );
  }

  diwan(slug: string): Observable<DiwanDetail> {
    const metaKey = `diwan:${slug}`;
    return this.http.get<DiwanDetail>(`${this.base}/diwans/${encodeURIComponent(slug)}/`).pipe(
      tap((data) => void this.offline.saveMeta(metaKey, data)),
      catchError((err) => {
        if (err?.status === 404) return throwError(() => err);
        return this.fallbackMeta<DiwanDetail>(metaKey, err);
      }),
    );
  }

  poem(diwanSlug: string, poemSlug: string): Observable<PoemDetail> {
    return this.http
      .get<PoemDetail>(
        `${this.base}/diwans/${encodeURIComponent(diwanSlug)}/poems/${encodeURIComponent(poemSlug)}/`,
      )
      .pipe(
        tap((data) => void this.offline.savePoem(diwanSlug, poemSlug, data)),
        catchError((err) => {
          if (err?.status === 404) return throwError(() => err);
          return from(this.offline.getPoem(diwanSlug, poemSlug)).pipe(
            switchMap((cached) => (cached ? [cached] : throwError(() => err))),
          );
        }),
      );
  }

  async downloadDiwanOffline(diwanSlug: string): Promise<number> {
    this.offline.downloadingDiwan.set({ slug: diwanSlug, done: 0, total: 0 });
    try {
      try {
        const bundle = await firstValueFrom(
          this.http.get<DiwanBundleResponse>(
            `${this.base}/diwans/${encodeURIComponent(diwanSlug)}/bundle/`,
          ),
        );
        const total = bundle.poems.length;
        this.offline.downloadingDiwan.set({ slug: diwanSlug, done: 0, total });
        await this.offline.saveMeta(`diwan:${diwanSlug}`, bundle.diwan);
        await this.offline.savePoemsBatch(diwanSlug, bundle.poems, true);
        this.offline.downloadingDiwan.set({ slug: diwanSlug, done: total, total });
        return total;
      } catch (err: unknown) {
        const status = (err as { status?: number })?.status;
        if (status !== 404) throw err;
      }

      // Fallback for older backends without /bundle/.
      const detail = await firstValueFrom(this.diwan(diwanSlug));
      const poems = detail.poems;
      this.offline.downloadingDiwan.set({ slug: diwanSlug, done: 0, total: poems.length });
      let done = 0;
      const batchSize = 4;
      for (let i = 0; i < poems.length; i += batchSize) {
        const batch = poems.slice(i, i + batchSize);
        const fetched = await Promise.all(
          batch.map((p) =>
            firstValueFrom(
              this.http.get<PoemDetail>(
                `${this.base}/diwans/${encodeURIComponent(diwanSlug)}/poems/${encodeURIComponent(p.slug)}/`,
              ),
            ),
          ),
        );
        await this.offline.savePoemsBatch(diwanSlug, fetched, true);
        done += fetched.length;
        this.offline.downloadingDiwan.set({ slug: diwanSlug, done, total: poems.length });
      }
      return done;
    } finally {
      this.offline.downloadingDiwan.set(null);
    }
  }

  async downloadFavoritesOffline(favorites: FavoritePoem[]): Promise<number> {
    const pending = favorites.filter((f) => !this.offline.isPoemPinned(f.diwanSlug, f.slug));
    if (pending.length === 0) return 0;

    this.offline.downloadingFavorites.set({ done: 0, total: pending.length });
    try {
      let done = 0;
      const batchSize = 4;
      for (let i = 0; i < pending.length; i += batchSize) {
        const batch = pending.slice(i, i + batchSize);
        await Promise.all(
          batch.map(async (f) => {
            const data = await firstValueFrom(
              this.http.get<PoemDetail>(
                `${this.base}/diwans/${encodeURIComponent(f.diwanSlug)}/poems/${encodeURIComponent(f.slug)}/`,
              ),
            );
            await this.offline.savePoem(f.diwanSlug, f.slug, data, true);
          }),
        );
        done += batch.length;
        this.offline.downloadingFavorites.set({ done, total: pending.length });
      }
      return done;
    } finally {
      this.offline.downloadingFavorites.set(null);
    }
  }

  private fallbackMeta<T>(key: string, err: unknown): Observable<T> {
    if (typeof window === 'undefined') return throwError(() => err);
    return from(this.offline.getMeta<T>(key)).pipe(
      switchMap((cached) => (cached !== null ? [cached] : throwError(() => err))),
    );
  }
}
