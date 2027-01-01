import { Component, effect, inject } from '@angular/core';

import { LanguageService } from '../../core/services/language.service';
import { SeoService } from '../../core/services/seo.service';
import { Hero } from './hero/hero';
import { DailyStrip } from './daily-strip/daily-strip';
import { Author } from './author/author';
import { Project } from './project/project';
import { Corpus } from './corpus/corpus';

@Component({
  selector: 'app-home',
  imports: [Hero, DailyStrip, Author, Project, Corpus],
  template: `
    <app-hero />
    <app-daily-strip />
    <app-author />
    <app-project />
    <app-corpus />
  `,
})
export class Home {
  constructor() {
    const seo = inject(SeoService);
    const i18n = inject(LanguageService);
    // the tab's title and the page's description follow the language chosen
    effect(() => {
      const origin = seo.origin();
      seo.set({
        title: i18n.t('meta.title'),
        description: i18n.t('meta.description'),
        path: '/',
        jsonLd: {
          '@type': 'WebSite',
          name: 'Addiwaan',
          alternateName: 'الديوان',
          url: origin + '/',
          inLanguage: ['ar', 'fr', 'en', 'wo'],
          potentialAction: {
            '@type': 'SearchAction',
            target: origin + '/recherche?q={search_term_string}',
            'query-input': 'required name=search_term_string',
          },
        },
      }, i18n.language());
    });
  }
}
