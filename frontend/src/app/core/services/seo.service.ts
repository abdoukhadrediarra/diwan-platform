import { DOCUMENT, Injectable, REQUEST, RESPONSE_INIT, inject } from '@angular/core';
import { Meta, Title } from '@angular/platform-browser';
import { Router } from '@angular/router';

/** What one page says about itself to search engines and to link previews. */
export interface PageSeo {
  title: string;
  description: string;
  /** The page's own address, without the domain: "/diwans/diwan-01/008". Query strings are left out. */
  path: string;
  /** "website" for the lists, "article" for a poem (Open Graph). */
  type?: 'website' | 'article';
  /** schema.org data, written as JSON-LD in the page's head. */
  jsonLd?: Record<string, unknown>;
  /** false: search engines may follow the links but not list the page (search results, favourites). */
  index?: boolean;
}

const SITE_NAME = 'Addiwaan';

function safeDecode(s: string): string {
  try {
    return decodeURI(s);
  } catch {
    return s;
  }
}
const JSON_LD_ID = 'seo-json-ld';
const LOCALES: Record<string, string> = { fr: 'fr_FR', en: 'en_US', ar: 'ar_AR', wo: 'wo_SN' };

/**
 * Title, description, canonical address, Open Graph / Twitter cards and JSON-LD for each page.
 * Runs during server-side rendering, so search engines get it in the HTML without running scripts.
 */
@Injectable({ providedIn: 'root' })
export class SeoService {
  private readonly title = inject(Title);
  private readonly meta = inject(Meta);
  private readonly document = inject(DOCUMENT);
  private readonly request = inject(REQUEST, { optional: true });
  private readonly responseInit = inject(RESPONSE_INIT, { optional: true });
  private readonly router = inject(Router);

  /** The site's own address (https://host), from the request on the server, from the address bar in the browser. */
  origin(): string {
    const url = this.request?.url ?? this.document.location?.href;
    try {
      if (!url) return '';
      const u = new URL(url);
      // behind a host's proxy the server may see http: the public site is always https
      const local = ['localhost', '127.0.0.1', '[::1]'].includes(u.hostname);
      return `${local ? u.protocol : 'https:'}//${u.host}`;
    } catch {
      return '';
    }
  }

  /** The address of the page being shown, without the domain and query string. */
  currentPath(): string {
    const url = this.request?.url ?? this.document.location?.href;
    try {
      return url ? new URL(url).pathname : '/';
    } catch {
      return '/';
    }
  }

  /**
   * The page's full address is `path`: an old or shortened one (/diwans/diwan-01/008) is sent on to it,
   * with a permanent redirect (301) when rendered on the server, by replacing the address in the browser.
   * The query string (?bayt=12) is kept.
   */
  useAddress(path: string): void {
    // In the browser, during a navigation inside the site the address bar still shows the previous page
    // (/photo, /favoris): read the address the router is going to instead, or ?bayt= would be lost.
    const nav = this.request ? null : this.router.getCurrentNavigation();
    const target = nav ? this.router.serializeUrl(nav.finalUrl ?? nav.extractedUrl) : null;
    const url = this.request?.url ?? target ?? this.document.location?.href ?? '';
    let current = '/';
    let rest = '';
    try {
      const u = new URL(url, 'http://localhost');
      current = u.pathname;
      rest = u.search + u.hash;
    } catch { /* keep no query */ }
    if (current === path || safeDecode(current) === path) return;
    if (this.request && this.responseInit) {
      this.responseInit.status = 301;
      const headers = this.responseInit.headers;
      if (headers instanceof Headers) headers.set('Location', path + rest);
      else this.responseInit.headers = { ...(headers as Record<string, string> | undefined), Location: path + rest };
    } else if (!this.request && typeof window !== 'undefined') {
      void this.router.navigateByUrl(path + rest, { replaceUrl: true });
    }
  }

  set(page: PageSeo, language = 'fr'): void {
    const url = this.origin() + page.path;
    const description = page.description.replace(/\s+/g, ' ').trim();
    this.title.setTitle(page.title);

    this.tag('name', 'description', description);
    this.tag('name', 'robots', page.index === false ? 'noindex, follow' : 'index, follow');
    this.tag('property', 'og:site_name', SITE_NAME);
    this.tag('property', 'og:type', page.type ?? 'website');
    this.tag('property', 'og:title', page.title);
    this.tag('property', 'og:description', description);
    this.tag('property', 'og:url', url);
    this.tag('property', 'og:locale', LOCALES[language] ?? LOCALES['fr']);
    this.tag('property', 'og:image', this.origin() + '/images/logo.png');
    this.tag('name', 'twitter:card', 'summary');
    this.tag('name', 'twitter:title', page.title);
    this.tag('name', 'twitter:description', description);

    this.canonical(url);
    this.jsonLd(page.jsonLd);
  }

  private tag(attr: 'name' | 'property', key: string, content: string): void {
    this.meta.updateTag({ [attr]: key, content }, `${attr}="${key}"`);
  }

  private canonical(url: string): void {
    const head = this.document.head;
    let link = head.querySelector<HTMLLinkElement>('link[rel="canonical"]');
    if (!link) {
      link = this.document.createElement('link');
      link.setAttribute('rel', 'canonical');
      head.appendChild(link);
    }
    link.setAttribute('href', url);
  }

  private jsonLd(data?: Record<string, unknown>): void {
    const head = this.document.head;
    head.querySelector(`#${JSON_LD_ID}`)?.remove();
    if (!data) return;
    const script = this.document.createElement('script');
    script.id = JSON_LD_ID;
    script.setAttribute('type', 'application/ld+json');
    // "<" escaped so a title can never close the script element
    script.textContent = JSON.stringify({ '@context': 'https://schema.org', ...data }).replace(/</g, '\\u003c');
    head.appendChild(script);
  }
}
