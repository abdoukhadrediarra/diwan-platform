import { AfterViewInit, Component, ElementRef, EventEmitter, Input, Output, ViewChild, effect, inject, signal } from '@angular/core';
import { PoemDetail, PoemLine } from '../../core/models/api.model';
import { LanguageService } from '../../core/services/language.service';
import { ReadingService } from '../../core/services/reading.service';

export type CardTheme = 'emerald' | 'parchment' | 'amoled';

@Component({
  selector: 'app-bayt-card-modal',
  templateUrl: './bayt-card-modal.html',
})
export class BaytCardModal implements AfterViewInit {
  @Input({ required: true }) poem!: PoemDetail;
  @Input({ required: true }) line!: PoemLine;
  @Output() closed = new EventEmitter<void>();

  @ViewChild('cardCanvas') canvasRef?: ElementRef<HTMLCanvasElement>;

  protected readonly i18n = inject(LanguageService);
  private readonly reading = inject(ReadingService);

  protected readonly cardTheme = signal<CardTheme>('emerald');
  protected readonly includeTranscription = signal(true);

  constructor() {
    effect(() => {
      this.cardTheme();
      this.includeTranscription();
      this.reading.script();
      if (typeof window !== 'undefined' && this.canvasRef) {
        this.drawCard();
      }
    });
  }

  ngAfterViewInit(): void {
    if (typeof window !== 'undefined') {
      const fonts = (document as unknown as { fonts?: { ready: Promise<void> } }).fonts;
      if (fonts?.ready) {
        fonts.ready.then(() => this.drawCard());
      } else {
        this.drawCard();
      }
    }
  }

  protected setTheme(theme: CardTheme): void {
    this.cardTheme.set(theme);
  }

  protected toggleTranscription(): void {
    this.includeTranscription.update((v) => !v);
  }

  protected drawCard(): void {
    const canvas = this.canvasRef?.nativeElement;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const w = canvas.width;
    const h = canvas.height;
    const theme = this.cardTheme();

    const palette =
      theme === 'emerald'
        ? { bg1: '#0a4533', bg2: '#062c20', border: '#d4af37', ink: '#f8faf8', muted: '#cfe0d8', accent: '#d4af37' }
        : theme === 'parchment'
          ? { bg1: '#fbf5e9', bg2: '#efe3cb', border: '#966f28', ink: '#291d14', muted: '#6e5946', accent: '#155c45' }
          : { bg1: '#050807', bg2: '#000000', border: '#e0bb4d', ink: '#edf1ee', muted: '#8b9a92', accent: '#2ec292' };

    const grad = ctx.createLinearGradient(0, 0, w, h);
    grad.addColorStop(0, palette.bg1);
    grad.addColorStop(1, palette.bg2);
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, w, h);

    // Double ornamental gold border
    ctx.strokeStyle = palette.border;
    ctx.lineWidth = 4;
    ctx.strokeRect(44, 44, w - 88, h - 88);
    ctx.lineWidth = 1.5;
    ctx.strokeRect(60, 60, w - 120, h - 120);

    // Corner diamonds
    const corners: [number, number][] = [
      [60, 60], [w - 60, 60], [60, h - 60], [w - 60, h - 60],
    ];
    ctx.fillStyle = palette.border;
    for (const [cx, cy] of corners) {
      ctx.save();
      ctx.translate(cx, cy);
      ctx.rotate(Math.PI / 4);
      ctx.fillRect(-7, -7, 14, 14);
      ctx.restore();
    }

    // Header
    ctx.textAlign = 'center';
    ctx.direction = 'ltr';
    ctx.fillStyle = palette.border;
    ctx.font = '600 26px "Source Sans 3", sans-serif';
    ctx.fillText('DIWAN · CHEIKH AHMADOU BAMBA', w / 2, 130);

    // Thin divider
    ctx.strokeStyle = palette.border;
    ctx.globalAlpha = 0.55;
    ctx.beginPath();
    ctx.moveTo(w / 2 - 140, 158);
    ctx.lineTo(w / 2 + 140, 158);
    ctx.stroke();
    ctx.globalAlpha = 1;

    // Arabic hemistichs
    const fontFamily = this.reading.script() === 'wolofal' ? '"Wolofal", "Amiri", serif' : '"Amiri", serif';
    const hemistichs = this.line.hemistichs;
    const count = Math.max(1, hemistichs.length);
    const showTrans = this.includeTranscription() && (this.line.transcription?.['local']?.length ?? 0) > 0;
    const transParts = this.line.transcription?.['local'] ?? [];

    const totalBlockHeight = count * (showTrans ? 155 : 115);
    let y = (h - totalBlockHeight) / 2 + 55;

    ctx.direction = 'rtl';
    for (let i = 0; i < hemistichs.length; i++) {
      const text = hemistichs[i];
      let fontSize = 58;
      ctx.font = `700 ${fontSize}px ${fontFamily}`;
      while (fontSize > 26 && ctx.measureText(text).width > w - 180) {
        fontSize -= 2;
        ctx.font = `700 ${fontSize}px ${fontFamily}`;
      }
      ctx.fillStyle = palette.ink;
      ctx.fillText(text, w / 2, y);

      if (showTrans && transParts[i]) {
        y += 52;
        ctx.direction = 'ltr';
        ctx.fillStyle = palette.muted;
        ctx.font = 'italic 26px "Source Sans 3", sans-serif';
        this.drawWrappedLine(ctx, transParts[i], w / 2, y, w - 200, 32);
        ctx.direction = 'rtl';
        y += 88;
      } else {
        y += 105;
      }
    }

    // Ornamental separator above footer
    ctx.direction = 'ltr';
    ctx.fillStyle = palette.border;
    ctx.font = '400 26px serif';
    ctx.fillText('❖', w / 2, h - 185);

    // Reference footer
    ctx.fillStyle = palette.ink;
    ctx.font = '700 26px "Amiri", serif';
    ctx.fillText(this.poem.title, w / 2, h - 135);

    ctx.fillStyle = palette.muted;
    ctx.font = '600 22px "Source Sans 3", sans-serif';
    const ref = `${this.i18n.t('diwan.label')} ${this.poem.diwan.number} · ${this.i18n.t('poem.label')} ${this.poem.number}${this.line.bayt_number ? ` · Bayt ${this.line.bayt_number}` : ''}`;
    ctx.fillText(ref, w / 2, h - 95);
  }

  private drawWrappedLine(ctx: CanvasRenderingContext2D, text: string, x: number, y: number, maxW: number, lh: number): void {
    const words = text.split(/\s+/);
    let line = '';
    let curY = y;
    for (const word of words) {
      const test = line ? `${line} ${word}` : word;
      if (ctx.measureText(test).width > maxW && line) {
        ctx.fillText(line, x, curY);
        line = word;
        curY += lh;
      } else {
        line = test;
      }
    }
    if (line) ctx.fillText(line, x, curY);
  }

  protected downloadPng(): void {
    const canvas = this.canvasRef?.nativeElement;
    if (!canvas) return;
    const link = document.createElement('a');
    link.href = canvas.toDataURL('image/png');
    link.download = `${this.poem.code}_bayt_${this.line.bayt_number ?? this.line.position}.png`;
    link.click();
  }

  protected async sharePng(): Promise<void> {
    const canvas = this.canvasRef?.nativeElement;
    if (!canvas) return;
    if (typeof navigator !== 'undefined' && navigator.share && navigator.canShare) {
      const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, 'image/png'));
      if (blob) {
        const file = new File([blob], `${this.poem.code}_bayt_${this.line.bayt_number ?? this.line.position}.png`, {
          type: 'image/png',
        });
        if (navigator.canShare({ files: [file] })) {
          try {
            await navigator.share({ title: this.poem.title, files: [file] });
            return;
          } catch {
            // Fall through to download.
          }
        }
      }
    }
    this.downloadPng();
  }
}
