import { Component, DestroyRef, computed, effect, inject, signal } from '@angular/core';
import { DecimalPipe } from '@angular/common';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { toSignal } from '@angular/core/rxjs-interop';
import { switchMap } from 'rxjs';
import { DiwanApi } from '../../../core/services/diwan-api.service';
import { Loadable, loadable } from '../../../core/api';
import { PoemDetail, PoemLine, Section } from '../../../core/models/api.model';
import { splitInitial, stripTashkeel } from '../../../core/arabic';
import { apiDiwanSlug, apiPoemSlug, diwanNames, diwanPath, poemPath } from '../../../core/paths';
import { Breadcrumb } from '../../../shared/breadcrumb/breadcrumb';
import { NotFound } from '../../../shared/not-found/not-found';
import { ScriptToggle } from '../../../shared/script-toggle/script-toggle';
import { BaytCardModal } from '../../../shared/bayt-card-modal/bayt-card-modal';
import { BaytBookmarksService } from '../../../core/services/bayt-bookmarks.service';
import { WirdService } from '../../../core/services/wird.service';
import { FavoritesService } from '../../../core/services/favorites.service';
import { OfflineCacheService } from '../../../core/services/offline-cache.service';
import { ReadingService } from '../../../core/services/reading.service';
import { ReadingProgressService } from '../../../core/services/reading-progress.service';
import { PdfExportService } from '../../../core/services/pdf-export.service';
import { LanguageService } from '../../../core/services/language.service';
import { LineSpacing, ReaderSettingsService } from '../../../core/services/reader-settings.service';
import { SeoService } from '../../../core/services/seo.service';

interface ViewLine extends PoemLine {
  initial?: { initial: string; joiner: string; rest: string };
}

/** Same design, progressively narrower: used to fit a long hemistich without making its letters smaller. */
const WOLOFAL_LADDER = ['Wolofal 144', 'Wolofal 160', 'Wolofal 176', 'Wolofal 192'];

@Component({
  selector: 'app-poem-page',
  imports: [DecimalPipe, RouterLink, Breadcrumb, NotFound, ScriptToggle, BaytCardModal],
  templateUrl: './poem-page.html',
  styleUrl: './poem-page.scss',
})
export class PoemPage {
  private readonly api = inject(DiwanApi);
  private readonly pdfExport = inject(PdfExportService);
  private readonly route = inject(ActivatedRoute);
  private readonly router = inject(Router);
  private readonly destroyRef = inject(DestroyRef);
  protected readonly progress = inject(ReadingProgressService);
  protected readonly reading = inject(ReadingService);
  protected readonly favorites = inject(FavoritesService);
  protected readonly baytBookmarks = inject(BaytBookmarksService);
  protected readonly wirds = inject(WirdService);
  protected readonly offline = inject(OfflineCacheService);
  protected readonly i18n = inject(LanguageService);
  protected readonly reader = inject(ReaderSettingsService);
  protected readonly isExportingPdf = signal(false);

  protected readonly spacingOptions: LineSpacing[] = ['compact', 'normal', 'relaxed'];
  protected readonly reciteSpeeds = [0.5, 1, 1.5, 2];
  protected readonly isReciting = signal(false);
  protected readonly isAutoScrolling = signal(false);
  protected readonly reciteSpeed = signal(1);
  protected readonly highlightedBayt = signal<number | null>(null);
  protected readonly copiedBayt = signal<number | null>(null);
  protected readonly scrollPercent = signal(0);
  protected readonly hifzMode = signal<'off' | 'second' | 'all'>('off');
  protected readonly revealedKeys = signal<Set<string>>(new Set());
  protected readonly cardLine = signal<PoemLine | null>(null);
  protected readonly editingNoteBayt = signal<number | null>(null);
  protected readonly noteDraft = signal('');
  protected readonly showWirdPicker = signal(false);
  protected readonly jumpInput = signal('');

  private rafId: number | null = null;
  private wakeLock: { release?: () => Promise<void> } | null = null;
  private lastSavedCode = '';
  private scrolledBaytKey = '';
  private scrollThrottleTimer: ReturnType<typeof setTimeout> | null = null;
  private initialProgressTimer: ReturnType<typeof setTimeout> | null = null;
  private fitTimer: ReturnType<typeof setTimeout> | null = null;
  private wolofalLadderReady = false;
  private resizeObserver: ResizeObserver | null = null;
  private observedPoemEl: HTMLElement | null = null;
  private readonly onWindowScroll = (): void => {
    this.updateScrollPercent();
    if (this.scrollThrottleTimer !== null) return;
    this.scrollThrottleTimer = setTimeout(() => {
      this.scrollThrottleTimer = null;
      this.updateVisibleBaytProgress();
    }, 150);
  };
  private readonly onWindowResize = (): void => {
    this.scheduleFitHemistichs();
  };
  private readonly onWindowKeydown = (e: KeyboardEvent): void => {
    if (!e.altKey) return;
    const p = this.poem();
    if (p.state !== 'ready') return;
    if (e.key === 'ArrowLeft' && p.data.previous) {
      e.preventDefault();
      void this.router.navigateByUrl(this.poemPath(p.data.previous));
    } else if (e.key === 'ArrowRight' && p.data.next) {
      e.preventDefault();
      void this.router.navigateByUrl(this.poemPath(p.data.next));
    }
  };

  protected readonly poem = toSignal(
    this.route.paramMap.pipe(
      switchMap((p) => loadable(this.api.poem(apiDiwanSlug(p.get('diwan')), apiPoemSlug(p.get('poem'))))),
    ),
    { initialValue: { state: 'loading' } as Loadable<PoemDetail> },
  );

  private readonly queryParams = toSignal(this.route.queryParamMap, {
    initialValue: this.route.snapshot.queryParamMap,
  });

  protected readonly showTranscription = this.reading.showTranscription;

  /** Lines grouped by section, with the first letter of each sadr split out when the name is an acrostic. */
  protected readonly sections = computed(() => {
    const p = this.poem();
    if (p.state !== 'ready') return [];
    const groups: { section: Section; lines: ViewLine[] }[] = [];
    for (const line of p.data.lines) {
      const view: ViewLine = line.kind === 'bayt' && p.data.is_acrostic
        ? { ...line, initial: splitInitial(line.hemistichs[0]) }
        : line;
      const last = groups[groups.length - 1];
      last && last.section === line.section ? last.lines.push(view) : groups.push({ section: line.section, lines: [view] });
    }
    return groups;
  });

  protected readonly acrosticAnchors = computed(() => {
    const p = this.poem();
    if (p.state !== 'ready' || !p.data.is_acrostic) return [];
    const items: { letter: string; baytNumber: number }[] = [];
    for (const line of p.data.lines) {
      if (line.kind !== 'bayt' || !line.bayt_number || !line.hemistichs.length) continue;
      if (items.length >= 24) break;
      const init = splitInitial(line.hemistichs[0]);
      items.push({ letter: init.initial, baytNumber: line.bayt_number });
    }
    return items;
  });

  /** Readable addresses (core/paths.ts). */
  protected poemPath(link: { slug: string; url_slug?: string; title_latin?: string }): string {
    const p = this.poem();
    return p.state === 'ready' ? poemPath(p.data.diwan.number, link) : '';
  }

  protected diwanPath(n: number): string {
    return diwanPath(n);
  }

  protected readonly sectionKeys: Record<Section, string> = {
    muqaddima: 'section.muqaddima',
    title: 'section.title',
    matn: 'section.matn',
    khatima: 'section.khatima',
  };

  constructor() {
    const seo = inject(SeoService);
    effect(() => {
      const p = this.poem();
      if (p.state !== 'ready') return;
      const path = this.poemPath(p.data);
      const dPath = diwanPath(p.data.diwan.number);
      seo.useAddress(path);
      const origin = seo.origin();
      const diwan = diwanNames(p.data.diwan.number);
      const latin = p.data.title_latin ? ` (${p.data.title_latin})` : '';
      // the opening bayt, vocalised and without tashkeel, so searches typed either way match
      const opening = p.data.lines.find((l) => l.kind === 'bayt')?.hemistichs.join(' ') ?? p.data.incipit;
      const openingPlain = stripTashkeel(opening);
      const description = [
        this.i18n.t('meta.poemDescription')
          .replace('{title}', p.data.title + latin)
          .replace('{n}', `${p.data.diwan.number}, ${diwan.arabic}`)
          .replace('{count}', String(p.data.bayt_count)),
        opening,
        openingPlain !== opening ? openingPlain : '',
      ].filter(Boolean).join(' — ');
      const firstAbyat = p.data.lines.filter((l) => l.kind === 'bayt').slice(0, 3)
        .map((l) => l.hemistichs.join(' ')).join('\n');
      seo.set({
        title: `${p.data.title}${latin} – Cheikh Ahmadou Bamba | Addiwaan`,
        description,
        path,
        type: 'article',
        jsonLd: {
          '@graph': [
            {
              '@type': 'CreativeWork',
              '@id': origin + path,
              url: origin + path,
              name: p.data.title,
              alternateName: [p.data.title_latin, stripTashkeel(p.data.title)].filter(Boolean),
              genre: 'Poetry',
              inLanguage: 'ar',
              author: { '@type': 'Person', name: 'Cheikh Ahmadou Bamba' },
              position: p.data.number,
              description,
              text: firstAbyat || opening,
              isPartOf: {
                '@type': 'Book',
                name: diwan.arabic,
                alternateName: diwan.latin,
                url: origin + dPath,
                author: { '@type': 'Person', name: 'Cheikh Ahmadou Bamba' },
              },
            },
            {
              '@type': 'BreadcrumbList',
              itemListElement: [
                { '@type': 'ListItem', position: 1, name: 'Addiwaan', item: origin + '/' },
                { '@type': 'ListItem', position: 2, name: this.i18n.t('diwans.title'), item: origin + '/diwans' },
                { '@type': 'ListItem', position: 3, name: diwan.arabic, item: origin + dPath },
                { '@type': 'ListItem', position: 4, name: p.data.title, item: origin + path },
              ],
            },
          ],
        },
      }, this.i18n.language());

      const rawBayt = this.queryParams().get('bayt');
      const targetBayt = rawBayt ? parseInt(rawBayt, 10) : NaN;
      const validBayt = Number.isFinite(targetBayt) && targetBayt >= 1 ? targetBayt : null;

      if (this.lastSavedCode !== p.data.code) {
        this.lastSavedCode = p.data.code;
        const existing = this.progress.lastRead();
        const resumeBayt = validBayt ?? (existing?.code === p.data.code ? existing.baytNumber : 1);
        this.highlightedBayt.set(validBayt);
        this.progress.save({
          code: p.data.code,
          diwanSlug: p.data.diwan.slug,
          diwanNumber: p.data.diwan.number,
          poemSlug: p.data.slug,
          poemNumber: p.data.number,
          title: p.data.title,
          baytNumber: resumeBayt,
          baytCount: p.data.bayt_count,
        });

        if (typeof window !== 'undefined' && !validBayt) {
          if (this.initialProgressTimer !== null) clearTimeout(this.initialProgressTimer);
          this.initialProgressTimer = setTimeout(() => {
            this.initialProgressTimer = null;
            this.updateVisibleBaytProgress();
          }, 300);
        }
      }

      if (validBayt && typeof window !== 'undefined') {
        const key = `${p.data.code}#${validBayt}`;
        if (this.scrolledBaytKey !== key) {
          this.scrolledBaytKey = key;
          this.highlightedBayt.set(validBayt);
          setTimeout(() => {
            document.getElementById(`bayt-${validBayt}`)?.scrollIntoView({ behavior: 'smooth', block: 'center' });
          }, 120);
        }
      }
    });

    effect(() => {
      const p = this.poem();
      this.reader.fontSizeLevel();
      this.reading.script();
      if (p.state !== 'ready' || typeof window === 'undefined') return;
      this.scheduleFitHemistichs();
    });

    if (typeof window !== 'undefined') {
      window.addEventListener('scroll', this.onWindowScroll, { passive: true });
      window.addEventListener('resize', this.onWindowResize, { passive: true });
      window.addEventListener('keydown', this.onWindowKeydown);
      document.fonts?.ready?.then(() => this.scheduleFitHemistichs());
    }

    this.destroyRef.onDestroy(() => {
      this.stopAutoScroll();
      void this.releaseWakeLock();
      if (this.scrollThrottleTimer !== null) clearTimeout(this.scrollThrottleTimer);
      if (this.initialProgressTimer !== null) clearTimeout(this.initialProgressTimer);
      if (this.fitTimer !== null) clearTimeout(this.fitTimer);
      this.resizeObserver?.disconnect();
      if (typeof window !== 'undefined') {
        window.removeEventListener('scroll', this.onWindowScroll);
        window.removeEventListener('resize', this.onWindowResize);
        window.removeEventListener('keydown', this.onWindowKeydown);
      }
    });
  }

  private updateScrollPercent(): void {
    if (typeof window === 'undefined') return;
    const maxY = document.documentElement.scrollHeight - window.innerHeight;
    if (maxY <= 0) {
      this.scrollPercent.set(100);
      return;
    }
    this.scrollPercent.set(Math.min(100, Math.max(0, Math.round((window.scrollY / maxY) * 100))));
  }

  protected setHifzMode(mode: 'off' | 'second' | 'all'): void {
    this.hifzMode.set(mode);
    this.revealedKeys.set(new Set());
  }

  protected isHemistichHidden(line: PoemLine, index: number): boolean {
    const mode = this.hifzMode();
    if (mode === 'off') return false;
    if (mode === 'second' && index === 0) return false;
    return !this.revealedKeys().has(`${line.position}:${index}`);
  }

  protected toggleRevealHemistich(line: PoemLine, index: number): void {
    if (this.hifzMode() === 'off') return;
    const key = `${line.position}:${index}`;
    const next = new Set(this.revealedKeys());
    if (next.has(key)) next.delete(key);
    else next.add(key);
    this.revealedKeys.set(next);
  }

  protected revealAllHifz(): void {
    const p = this.poem();
    if (p.state !== 'ready') return;
    const next = new Set<string>();
    for (const line of p.data.lines) {
      if (line.kind !== 'bayt') continue;
      for (let i = 0; i < line.hemistichs.length; i++) {
        next.add(`${line.position}:${i}`);
      }
    }
    this.revealedKeys.set(next);
  }

  protected hideAllHifz(): void {
    this.revealedKeys.set(new Set());
  }

  protected jumpToBayt(raw?: number): void {
    if (typeof window === 'undefined') return;
    const n = raw ?? parseInt(this.jumpInput(), 10);
    if (!Number.isFinite(n) || n < 1) return;
    this.highlightedBayt.set(n);
    document.getElementById(`bayt-${n}`)?.scrollIntoView({ behavior: 'smooth', block: 'center' });
  }

  protected jumpToSection(section: Section): void {
    if (typeof window === 'undefined') return;
    document.querySelector(`.block.${section}`)?.scrollIntoView({ behavior: 'smooth', block: 'start' });
  }

  protected openNoteEditor(line: PoemLine): void {
    const p = this.poem();
    if (p.state !== 'ready' || !line.bayt_number) return;
    if (this.editingNoteBayt() === line.bayt_number) {
      this.editingNoteBayt.set(null);
      return;
    }
    const existing = this.baytBookmarks.get(p.data.code, line.bayt_number);
    this.noteDraft.set(existing?.note ?? '');
    this.editingNoteBayt.set(line.bayt_number);
  }

  protected saveBaytNote(line: PoemLine): void {
    const p = this.poem();
    if (p.state !== 'ready' || !line.bayt_number) return;
    this.baytBookmarks.save({
      code: p.data.code,
      diwanSlug: p.data.diwan.slug,
      diwanNumber: p.data.diwan.number,
      poemSlug: p.data.slug,
      poemNumber: p.data.number,
      poemTitle: p.data.title,
      baytNumber: line.bayt_number,
      hemistichs: line.hemistichs,
      transcription: line.transcription['local'] ?? [],
      note: this.noteDraft().trim(),
    });
    this.editingNoteBayt.set(null);
  }

  protected isBaytNoted(line: PoemLine): boolean {
    const p = this.poem();
    return p.state === 'ready' && !!line.bayt_number && this.baytBookmarks.isSaved(p.data.code, line.bayt_number);
  }

  protected togglePoemInWird(listId: string): void {
    const p = this.poem();
    if (p.state !== 'ready') return;
    if (this.wirds.isInList(listId, p.data.code)) {
      this.wirds.removePoem(listId, p.data.code);
    } else {
      this.wirds.addPoem(listId, {
        code: p.data.code,
        diwanSlug: p.data.diwan.slug,
        diwanNumber: p.data.diwan.number,
        poemSlug: p.data.slug,
        poemNumber: p.data.number,
        title: p.data.title,
        baytCount: p.data.bayt_count,
      });
    }
  }

  private updateVisibleBaytProgress(): void {
    if (typeof window === 'undefined') return;
    const p = this.poem();
    if (p.state !== 'ready' || p.data.bayt_count <= 0) return;
    const poemEl = document.getElementById('poem-text');
    if (!poemEl) return;

    let detectedBayt = 1;
    if (poemEl.getBoundingClientRect().bottom <= window.innerHeight + 32) {
      detectedBayt = p.data.bayt_count;
    } else {
      const threshold = window.innerHeight * 0.8;
      const baytEls = poemEl.querySelectorAll<HTMLElement>('.bayt[id^="bayt-"]');
      for (const el of Array.from(baytEls)) {
        if (el.getBoundingClientRect().top <= threshold) {
          const parsed = parseInt(el.id.slice(5), 10);
          if (Number.isFinite(parsed) && parsed >= 1) {
            detectedBayt = parsed;
          }
        } else {
          break;
        }
      }
    }

    const clamped = Math.max(1, Math.min(detectedBayt, p.data.bayt_count));
    const current = this.progress.lastRead();
    if (current?.code === p.data.code && current.baytNumber !== clamped) {
      this.progress.updateBayt(p.data.code, clamped);
    }
  }

  private scheduleFitHemistichs(): void {
    if (typeof window === 'undefined') return;
    if (this.fitTimer !== null) clearTimeout(this.fitTimer);
    this.fitTimer = setTimeout(() => {
      this.fitTimer = null;
      this.fitHemistichs();
    }, 0);
  }

  private fitHemistichs(): void {
    if (typeof window === 'undefined') return;
    const poemEl = document.getElementById('poem-text');
    if (!poemEl) return;

    if (typeof ResizeObserver !== 'undefined' && this.observedPoemEl !== poemEl) {
      this.resizeObserver?.disconnect();
      this.observedPoemEl = poemEl;
      let lastWidth = -1;
      this.resizeObserver = new ResizeObserver((entries) => {
        // classical style: exactly as before
        if (!document.body.classList.contains('script-wolofal')) {
          this.fitHemistichs();
          return;
        }
        // Wolofal: only a change of width needs a new fit; the fit itself changes the height (stacking),
        // so it runs after the observer's callback, never inside it (no ResizeObserver loop)
        const width = Math.round(entries[0]?.contentRect.width ?? 0);
        if (width === lastWidth) return;
        lastWidth = width;
        this.scheduleFitHemistichs();
      });
      this.resizeObserver.observe(poemEl);
    }

    const hemistichs = Array.from(poemEl.querySelectorAll<HTMLElement>('.h'));
    const reset = () => {
      for (const el of hemistichs) {
        el.style.fontSize = '';
        el.style.fontFamily = '';
      }
    };
    poemEl.classList.remove('wolofal-stacked');
    reset();
    const wolofal = document.body.classList.contains('script-wolofal');
    const overflows = (el: HTMLElement) => el.clientWidth > 0 && el.scrollWidth > el.clientWidth;
    // Wolofal: keep the letter size and move to a narrower width of the same font (144 → 192) first.
    const stillTooWide = () => hemistichs.filter((el) => {
      if (!overflows(el)) return false;
      if (!wolofal) return true;
      for (const family of WOLOFAL_LADDER) {
        el.style.fontFamily = `"${family}", "Wolofal", var(--arabic)`;
        if (!overflows(el)) return false;
      }
      return true;
    });

    let tooWide = stillTooWide();
    if (wolofal && tooWide.length > 0) {
      // the narrower widths must be downloaded before they can be measured: fit again once they are
      if (!this.wolofalLadderReady && document.fonts?.load) {
        this.wolofalLadderReady = true;
        void Promise.all(WOLOFAL_LADDER.map((f) => document.fonts.load(`1em "${f}"`)))
          .then(() => this.scheduleFitHemistichs())
          .catch(() => undefined);
      }
      // 768-1100 px: the two hemistichs side by side do not fit even in the narrowest width,
      // so the whole poem goes one hemistich per line (as under 768 px) before any letter shrinks
      if (window.matchMedia?.('(min-width: 768px) and (max-width: 1100px)').matches) {
        poemEl.classList.add('wolofal-stacked');
        reset();
        tooWide = stillTooWide();
      }
    }
    for (const el of tooWide) {
      // Still too wide (or classical style): shrink as before.
      const computedPx = parseFloat(window.getComputedStyle(el).fontSize);
      if (!Number.isFinite(computedPx) || computedPx <= 0) continue;
      const scaledPx = Math.max(11, Math.floor(computedPx * (el.clientWidth / el.scrollWidth) * 0.98 * 10) / 10);
      el.style.fontSize = `${scaledPx}px`;
    }
  }

  protected toggleRecitation(): void {
    if (this.isReciting()) {
      this.isReciting.set(false);
      this.stopAutoScroll();
      void this.releaseWakeLock();
      return;
    }
    this.isReciting.set(true);
    this.startAutoScroll();
    void this.requestWakeLock();
  }

  protected toggleAutoScroll(): void {
    if (this.isAutoScrolling()) {
      this.stopAutoScroll();
    } else {
      this.startAutoScroll();
    }
  }

  protected setReciteSpeed(speed: number): void {
    this.reciteSpeed.set(speed);
  }

  private startAutoScroll(): void {
    if (typeof window === 'undefined') return;
    this.stopAutoScroll();
    this.isAutoScrolling.set(true);
    const step = () => {
      if (!this.isAutoScrolling() || !this.isReciting()) return;
      const maxY = document.documentElement.scrollHeight - window.innerHeight;
      if (window.scrollY >= maxY - 2) {
        this.stopAutoScroll();
        return;
      }
      window.scrollBy(0, 0.75 * this.reciteSpeed());
      this.rafId = window.requestAnimationFrame(step);
    };
    this.rafId = window.requestAnimationFrame(step);
  }

  private stopAutoScroll(): void {
    this.isAutoScrolling.set(false);
    if (this.rafId !== null && typeof window !== 'undefined') {
      window.cancelAnimationFrame(this.rafId);
      this.rafId = null;
    }
  }

  private async requestWakeLock(): Promise<void> {
    try {
      const nav = typeof navigator !== 'undefined' ? (navigator as unknown as { wakeLock?: { request(t: string): Promise<{ release(): Promise<void> }> } }) : null;
      if (nav?.wakeLock) {
        this.wakeLock = await nav.wakeLock.request('screen');
      }
    } catch {
      // Wake lock unavailable or denied.
    }
  }

  private async releaseWakeLock(): Promise<void> {
    try {
      if (this.wakeLock?.release) {
        await this.wakeLock.release();
      }
    } catch {
      // Ignore release errors.
    } finally {
      this.wakeLock = null;
    }
  }

  protected bookmarkBayt(line: PoemLine): void {
    const p = this.poem();
    if (p.state !== 'ready' || !line.bayt_number) return;
    this.highlightedBayt.set(line.bayt_number);
    this.progress.save({
      code: p.data.code,
      diwanSlug: p.data.diwan.slug,
      diwanNumber: p.data.diwan.number,
      poemSlug: p.data.slug,
      poemNumber: p.data.number,
      title: p.data.title,
      baytNumber: line.bayt_number,
      baytCount: p.data.bayt_count,
    });
  }

  protected async copyBayt(line: PoemLine): Promise<void> {
    const text = this.formatBaytText(line);
    if (!text || typeof navigator === 'undefined' || !navigator.clipboard) return;
    try {
      await navigator.clipboard.writeText(text);
      this.copiedBayt.set(line.bayt_number ?? line.position);
      setTimeout(() => {
        if (this.copiedBayt() === (line.bayt_number ?? line.position)) {
          this.copiedBayt.set(null);
        }
      }, 1800);
    } catch {
      // Clipboard blocked.
    }
  }

  protected async shareBayt(line: PoemLine): Promise<void> {
    const p = this.poem();
    if (p.state !== 'ready') return;
    const text = this.formatBaytText(line);
    if (typeof navigator !== 'undefined' && navigator.share) {
      try {
        await navigator.share({ title: p.data.title, text });
        return;
      } catch {
        // Fallback to copy.
      }
    }
    await this.copyBayt(line);
  }

  private formatBaytText(line: PoemLine): string {
    const p = this.poem();
    if (p.state !== 'ready') return '';
    const parts = [line.hemistichs.join('  ·  ')];
    if (this.showTranscription() && line.transcription['local']?.length) {
      parts.push(line.transcription['local'].join(' | '));
    }
    const ref = `— Cheikh Ahmadou Bamba · ${this.i18n.t('diwan.label')} ${p.data.diwan.number}, ${this.i18n.t('poem.label')} ${p.data.number}${line.bayt_number ? `, Bayt ${line.bayt_number}` : ''}`;
    return `${parts.join('\n')}\n\n${ref}`;
  }

  protected toggleTranscription(): void {
    this.reading.toggleTranscription();
  }

  protected isFavorite(): boolean {
    const p = this.poem();
    return p.state === 'ready' ? this.favorites.isFavorite(p.data.code) : false;
  }

  protected isPinnedOffline(): boolean {
    const p = this.poem();
    return p.state === 'ready' ? this.offline.isPoemPinned(p.data.diwan.slug, p.data.slug) : false;
  }

  protected async toggleOfflinePin(): Promise<void> {
    const p = this.poem();
    if (p.state !== 'ready') return;
    if (this.offline.isPoemPinned(p.data.diwan.slug, p.data.slug)) {
      await this.offline.unpinPoem(p.data.diwan.slug, p.data.slug);
    } else {
      await this.offline.savePoem(p.data.diwan.slug, p.data.slug, p.data, true);
    }
  }

  protected share(): void {
    if (typeof navigator !== 'undefined' && navigator.share) {
      void navigator.share({ title: document.title, url: window.location.href });
    } else if (typeof navigator !== 'undefined' && navigator.clipboard) {
      void navigator.clipboard.writeText(window.location.href);
    }
  }

  protected async downloadPdf(): Promise<void> {
    const p = this.poem();
    if (p.state !== 'ready' || this.isExportingPdf()) return;

    this.isExportingPdf.set(true);
    try {
      await this.pdfExport.exportPoem(p.data, {
        showTranscription: this.showTranscription(),
      });
    } catch (err) {
      console.error('Erreur lors de la génération du PDF', err);
    } finally {
      this.isExportingPdf.set(false);
    }
  }

  protected printPoem(): void {
    const p = this.poem();
    if (p.state !== 'ready') return;
    this.pdfExport.printPoemDirect(p.data, this.showTranscription());
  }

  protected downloadPoem(): void {
    const p = this.poem();
    if (p.state !== 'ready' || typeof window === 'undefined') return;

    const text = p.data.lines
      .map((line) => line.hemistichs.join(' | '))
      .join('\n');
    const blob = new Blob([`${p.data.title}\n\n${text}`], { type: 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `${p.data.code}.txt`;
    link.click();
    URL.revokeObjectURL(url);
  }

  protected toggleFavorite(): void {
    const p = this.poem();
    if (p.state !== 'ready') return;

    this.favorites.toggle({
      code: p.data.code,
      number: p.data.number,
      slug: p.data.slug,
      title: p.data.title,
      diwanSlug: p.data.diwan.slug,
      diwanNumber: p.data.diwan.number,
      baytCount: p.data.bayt_count,
      isAcrostic: p.data.is_acrostic,
    });
  }
}
