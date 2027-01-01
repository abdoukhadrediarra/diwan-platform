import { Component, RESPONSE_INIT, effect, inject, input } from '@angular/core';
import { RouterLink } from '@angular/router';

import { LanguageService } from '../../core/services/language.service';
import { SeoService } from '../../core/services/seo.service';

@Component({
  selector: 'app-not-found',
  imports: [RouterLink],
  template: `
    <section class="section">
      <div class="container measure">
        <h1 class="section-title">{{ heading() }}</h1>
        <p class="section-intro">{{ text() }}</p>
        <p class="mt-4"><a class="btn btn-primary" routerLink="/diwans">{{ i18n.t('menu.diwans') }}</a></p>
      </div>
    </section>
  `,
})
export class NotFound {
  protected readonly i18n = inject(LanguageService);
  readonly heading = input(this.i18n.t('error.pageTitle'));
  readonly text = input(this.i18n.t('error.pageText'));
  /** HTTP status sent with the page when it is rendered on the server: 404 (nothing here), or 503 when
   *  the API did not answer, so search engines come back later instead of dropping the page. */
  readonly status = input(404);

  constructor() {
    const seo = inject(SeoService);
    const response = inject(RESPONSE_INIT, { optional: true });
    effect(() => {
      if (response) response.status = this.status();
      seo.set({
        title: `${this.heading()} | Addiwaan`,
        description: this.text(),
        path: seo.currentPath(),
        index: false,
      }, this.i18n.language());
    });
  }
}
