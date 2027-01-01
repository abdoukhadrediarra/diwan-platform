import { Component, DestroyRef, computed, effect, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { Subscription } from 'rxjs';
import {
  PageType, PhotoLine, PhotoMatch, PhotoPoem, PhotoSearchResponse, PhotoSearchService, PreparedPhoto,
} from '../../core/services/photo-search.service';
import { LanguageService } from '../../core/services/language.service';
import { SeoService } from '../../core/services/seo.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { Breadcrumb } from '../../shared/breadcrumb/breadcrumb';

/** A line of the photo, ready to draw and to list. */
interface ViewLine {
  n: number;                    // number shown on the photo and in the list (1, 2, 3...)
  line: PhotoLine;
  points: string;               // SVG polygon
  box: { x0: number; y0: number; x1: number; y1: number };
  base: number;                 // height of the line's baseline: the text drawn on the photo sits on it
  link: { path: string; bayt: number | null } | null;
}

type Phase = 'idle' | 'reading' | 'done' | 'error';

/**
 * Search by photo (docs/image-search.md): the visitor photographs a khassida page; the page shows the
 * photo with each line outlined, the bayt from the corpus (with tashkeel) for each line, and the poem.
 */
@Component({
  selector: 'app-photo-page',
  imports: [RouterLink, Breadcrumb, TranslatePipe],
  templateUrl: './photo.html',
  styleUrl: './photo.scss',
})
export class PhotoPage {
  private readonly service = inject(PhotoSearchService);
  protected readonly lang = inject(LanguageService);

  readonly pageType = signal<PageType>('auto');
  readonly phase = signal<Phase>('idle');
  readonly photo = signal<PreparedPhoto | null>(null);
  readonly answer = signal<PhotoSearchResponse | null>(null);
  readonly errorKey = signal('');
  readonly errorText = signal('');
  readonly seconds = signal(0);
  readonly selected = signal<number | null>(null);
  readonly showText = signal(true);
  readonly dragging = signal(false);

  private request?: Subscription;
  private ticker?: ReturnType<typeof setInterval>;

  readonly lines = computed<ViewLine[]>(() => {
    const a = this.answer();
    if (!a) return [];
    // a line with no match and nothing read is a speck or a frame line: not worth showing
    return a.lines
      .filter((l) => l.polygon.length > 2 && (l.match || l.quote || l.read.trim()))
      .map((line, i) => {
        const xs = line.polygon.map((p) => p[0]);
        const ys = line.polygon.map((p) => p[1]);
        return {
          n: i + 1,
          line,
          points: line.polygon.map((p) => p.join(',')).join(' '),
          box: { x0: Math.min(...xs), y0: Math.min(...ys), x1: Math.max(...xs), y1: Math.max(...ys) },
          base: line.baseline.length
            ? line.baseline.reduce((s, p) => s + p[1], 0) / line.baseline.length
            : Math.max(...ys) - (Math.max(...ys) - Math.min(...ys)) * 0.3,
          link: line.match?.url ? this.linkOf(line.match) : null,   // the Qur'an: no link
        };
      });
  });

  readonly found = computed(() => this.lines().filter((l) => l.line.match).length);
  readonly quotes = computed(() => this.lines().filter((l) => !l.line.match && l.line.quote).length);
  readonly poems = computed<PhotoPoem[]>(() => this.answer()?.poems ?? []);
  readonly quran = computed(() => this.answer()?.quran ?? []);
  readonly pageKind = computed(() => this.answer()?.page?.kind ?? (this.poems().length ? 'khassida' : 'unknown'));
  readonly viewBox = computed(() => {
    const img = this.answer()?.image;
    return img ? `0 0 ${img.width} ${img.height}` : '0 0 1 1';
  });
  /** Stroke width and badge size follow the photo's size, so they look the same on any photo. */
  readonly stroke = computed(() => Math.max(2, (this.answer()?.image.width ?? 1000) / 450));
  readonly badge = computed(() => Math.max(16, (this.answer()?.image.width ?? 1000) / 45));
  readonly imageWidth = computed(() => this.answer()?.image.width ?? 1);
  readonly imageHeight = computed(() => this.answer()?.image.height ?? 1);

  constructor() {
    const seo = inject(SeoService);
    effect(() => {
      seo.set({
        title: `${this.lang.t('photo.title')} | Addiwaan`,
        description: this.lang.t('photo.desc'),
        path: '/photo',
      }, this.lang.language());
    });
    inject(DestroyRef).onDestroy(() => this.reset());
  }

  // ------------------------------------------------------------------ choosing the photo
  async onFile(event: Event): Promise<void> {
    const input = event.target as HTMLInputElement;
    const file = input.files?.[0];
    input.value = '';               // the same photo can be chosen again
    if (file) await this.read(file);
  }

  onDragOver(event: DragEvent): void {
    event.preventDefault();
    this.dragging.set(true);
  }

  async onDrop(event: DragEvent): Promise<void> {
    event.preventDefault();
    this.dragging.set(false);
    const file = event.dataTransfer?.files?.[0];
    if (file) await this.read(file);
  }

  private async read(file: File): Promise<void> {
    if (!file.type.startsWith('image/') && !/\.(heic|heif)$/i.test(file.name)) {
      this.fail('photo.error.notImage');
      return;
    }
    this.reset();
    this.phase.set('reading');
    const started = Date.now();
    this.ticker = setInterval(() => this.seconds.set(Math.round((Date.now() - started) / 1000)), 1000);

    const photo = await this.service.prepare(file);
    this.photo.set(photo);
    this.request = this.service.search(photo.blob, photo.name, this.pageType()).subscribe({
      next: (answer) => {
        this.stopTicker();
        this.answer.set(answer);
        this.phase.set('done');
      },
      error: (err) => {
        this.stopTicker();
        const status: number | undefined = err?.status;
        const text: string = typeof err?.error?.error === 'string' ? err.error.error : '';
        if (err?.name === 'TimeoutError') this.fail('photo.error.timeout');
        else if (status === 0) this.fail('photo.error.network');
        else if (status === 429) this.fail('photo.error.tooMany');
        else if (status === 413) this.fail('photo.error.tooBig');
        else if (status === 503) this.fail('photo.error.unavailable', text);
        else this.fail('photo.error.generic', text);
      },
    });
  }

  // ------------------------------------------------------------------ the result
  select(n: number | null, scroll = false): void {
    this.selected.set(this.selected() === n ? null : n);
    if (scroll && n !== null && typeof document !== 'undefined') {
      document.getElementById(`photo-line-${n}`)?.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
    }
  }

  /** The text written over a line of the photo, as Google Lens does: the corpus text (with tashkeel)
   *  when the line was found, the text read on a Latin page; nothing otherwise. */
  overlayText(v: ViewLine): string | null {
    return v.line.match?.text ?? v.line.quote?.text ?? (v.line.read || null);   // not found: what was read, in grey
  }

  /** The patch covers the line's band around its baseline, not the whole outline (outlines of
   *  neighbouring lines overlap); the text sits on the baseline. */
  patchTop(v: ViewLine): number {
    return Math.max(v.box.y0, v.base - this.textSize(v) * 1.45);
  }
  patchHeight(v: ViewLine): number {
    return Math.min(v.box.y1, v.base + this.textSize(v) * 0.95) - this.patchTop(v);
  }

  /** Font size of that text: about the height of the written line (ascenders included). */
  /** The frame of a line on the original page: the same band as the patch, a little larger. */
  frameX(v: ViewLine): number {
    return v.box.x0 - this.textSize(v) * 0.15;
  }
  frameY(v: ViewLine): number {
    return this.patchTop(v) - this.textSize(v) * 0.1;
  }
  frameWidth(v: ViewLine): number {
    return v.box.x1 - v.box.x0 + this.textSize(v) * 0.3;
  }
  frameHeight(v: ViewLine): number {
    return this.patchHeight(v) + this.textSize(v) * 0.2;
  }

  textSize(v: ViewLine): number {
    return Math.max(12, (v.box.y1 - v.box.y0) * 0.45);
  }

  /** Width given to that text: the line's width, but never stretched much past its own width
   *  (estimated: ~0.45 em a letter, tashkeel not counted), so short texts keep their letter spacing. */
  textWidth(v: ViewLine, text: string): number {
    const letters = text.replace(/[\u064B-\u0652\u0670]/g, '').length;
    return Math.min((v.box.x1 - v.box.x0) * 0.96, letters * this.textSize(v) * 0.45 * 1.15);
  }

  /** "Al-Baqara (2), verses 3–5", "Basmala", in the language chosen; the sura name stays in Arabic in the template. */
  verses(r: { sura?: number; first_verse?: number; last_verse?: number }): string {
    if (!r.sura) return this.lang.t('photo.basmala');
    const a = r.first_verse ?? 0, b = r.last_verse ?? a;
    const one = (v: number) => (v === 0 ? this.lang.t('photo.basmala') : String(v));
    return a === b ? `${this.lang.t('photo.verse')} ${one(a)}` : `${this.lang.t('photo.verses')} ${one(a)}–${b}`;
  }

  kindLabel(m: PhotoMatch): string {
    if (m.kind === 'quran') return `${this.lang.t('photo.quranShort')} · ${this.verses(m)}`;
    if (m.kind !== 'bayt') return this.lang.t(m.kind === 'title' ? 'photo.kind.title' : 'photo.kind.prose');
    const half = m.hemistich === null ? '' : ` · ${this.lang.t(m.hemistich % 2 === 0 ? 'photo.sadr' : 'photo.ajz')}`;
    return `${this.lang.t('photo.bayt')} ${m.bayt_number}${half}`;
  }

  poemLink(p: PhotoPoem): { path: string; bayt: number | null } {
    return { path: p.url, bayt: p.abyat.length ? p.abyat[0] : null };
  }

  again(): void {
    this.reset();
  }

  // ------------------------------------------------------------------ helpers
  /** "/diwans/diwan-04/079#bayt-12" -> the poem's address and the bayt to open it at (?bayt=12). */
  private linkOf(m: PhotoMatch): { path: string; bayt: number | null } {
    return { path: (m.url ?? '').split('#')[0], bayt: m.kind === 'bayt' ? m.bayt_number : null };
  }

  private fail(key: string, text = ''): void {
    this.errorKey.set(key);
    this.errorText.set(text);
    this.phase.set('error');
  }

  private stopTicker(): void {
    if (this.ticker) clearInterval(this.ticker);
    this.ticker = undefined;
  }

  private reset(): void {
    this.request?.unsubscribe();
    this.stopTicker();
    const old = this.photo();
    if (old && typeof URL !== 'undefined') URL.revokeObjectURL(old.url);
    this.photo.set(null);
    this.answer.set(null);
    this.selected.set(null);
    this.seconds.set(0);
    this.errorKey.set('');
    this.errorText.set('');
    this.phase.set('idle');
  }
}
