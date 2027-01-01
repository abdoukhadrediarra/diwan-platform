/**
 * Server entry for Cloudflare Workers (the Render/Node entry stays src/server.ts).
 * Built with: npm run build:cloudflare  (angular.json > configurations > cloudflare)
 *
 * Static files (dist/diwan-web/browser) are served by Cloudflare before this code runs
 * (wrangler.jsonc > assets); every other request comes here:
 *   /api/...   forwarded to the Django backend (same as src/server.ts);
 *   the rest   rendered by Angular on the server.
 *
 * Settings (wrangler.jsonc > vars, or the Cloudflare dashboard):
 *   API_URL            https://diwan-api.politeplant-b0a7c0b2.germanywestcentral.azurecontainerapps.io/api/v1
 *   NG_ALLOWED_HOSTS   the site's addresses, comma-separated, e.g. "diwan-web.<account>.workers.dev"
 */
import { AngularAppEngine, createRequestHandler } from '@angular/ssr';

interface Env {
  API_URL?: string;
  NG_ALLOWED_HOSTS?: string;
}

let engine: AngularAppEngine | undefined;

function angularApp(env: Env): AngularAppEngine {
  // created on the first request, when the settings are known
  if (!engine) {
    const allowedHosts = (env.NG_ALLOWED_HOSTS ?? '')
      .split(',')
      .map((host) => host.trim())
      .filter(Boolean);
    engine = new AngularAppEngine({ allowedHosts });
  }
  return engine;
}

const FORWARDED_HEADERS = ['accept', 'accept-language', 'content-type', 'authorization', 'user-agent'];

async function forwardToApi(request: Request, env: Env): Promise<Response> {
  const backendBase = (env.API_URL || 'https://diwan-api.politeplant-b0a7c0b2.germanywestcentral.azurecontainerapps.io/api/v1').replace(/\/api\/v1\/?$/, '');
  const url = new URL(request.url);
  const headers = new Headers();
  for (const name of FORWARDED_HEADERS) {
    const value = request.headers.get(name);
    if (value) headers.set(name, value);
  }
  if (!headers.has('user-agent')) headers.set('user-agent', 'Diwan-Web-Proxy');
  const hasBody = !['GET', 'HEAD'].includes(request.method);
  const response = await fetch(`${backendBase}${url.pathname}${url.search}`, {
    method: request.method,
    headers,
    body: hasBody ? await request.arrayBuffer() : undefined,
  });
  return new Response(response.body, { status: response.status, headers: response.headers });
}

/** robots.txt and sitemap.xml are built here (not files in public/) because both need the site's own address. */
function robotsTxt(origin: string): Response {
  const body = `User-agent: *\nAllow: /\nDisallow: /api/\nDisallow: /recherche\nDisallow: /favoris\n\nSitemap: ${origin}/sitemap.xml\n`;
  return new Response(body, { headers: { 'content-type': 'text/plain; charset=utf-8' } });
}

/** Made by the API from the database, so a newly published poem is in it at once. */
async function sitemapXml(origin: string, env: Env): Promise<Response> {
  const api = (env.API_URL || 'https://diwan-api.politeplant-b0a7c0b2.germanywestcentral.azurecontainerapps.io/api/v1').replace(/\/$/, '');
  const response = await fetch(`${api}/sitemap.xml?base=${encodeURIComponent(origin)}`);
  return new Response(response.body, {
    status: response.status,
    headers: { 'content-type': 'application/xml; charset=utf-8', 'cache-control': 'public, max-age=3600' },
  });
}

/**
 * al-Foulk al-Mach'houn was diwan 7 until 1 Jan 2027; it is now the 9th ancient diwan, number 109, and
 * diwan 7 is the prose book al-Majmou'a. Its old addresses (the diwan page, with or without the Latin
 * words, and every poem under it) are sent on for good to the new ones.
 */
// the diwan page with its Latin words, any poem under it, and old short poem links (/diwans/diwan-07/005);
// the bare /diwans/diwan-07 now belongs to al-Majmou'a
const OLD_FOULK = /^\/diwans\/diwan-07(?:-al-foulk[a-z0-9-]*(\/[^?#]*)?|(\/[^?#]+))$/;

function foulkRedirect(url: URL): Response | null {
  const match = OLD_FOULK.exec(url.pathname);
  if (!match) return null;
  const poem = match[1] ?? match[2] ?? '';
  const rest = poem && poem !== '/' ? poem : '';
  const target = new URL(`/diwans/diwan-109-al-foulk-al-machhoun${rest}${url.search}`, url);
  return Response.redirect(target.toString(), 301);
}

async function handle(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url);
  const { pathname } = url;
  const moved = foulkRedirect(url);
  if (moved) return moved;
  if (pathname === '/api' || pathname.startsWith('/api/')) {
    return forwardToApi(request, env);
  }
  const local = ['localhost', '127.0.0.1'].includes(url.hostname);
  const origin = `${local ? url.protocol : 'https:'}//${url.host}`;
  if (pathname === '/robots.txt') return robotsTxt(origin);
  if (pathname === '/sitemap.xml') return sitemapXml(origin, env);
  return (await angularApp(env).handle(request)) ?? new Response('Page not found.', { status: 404 });
}

/** Used by the Angular CLI (dev server and build). */
export const reqHandler = createRequestHandler((request) =>
  handle(request, { API_URL: process.env['API_URL'], NG_ALLOWED_HOSTS: 'localhost,127.0.0.1' }),
);

/** Cloudflare Workers entry. */
export default {
  fetch: (request: Request, env: Env) => handle(request, env),
};
