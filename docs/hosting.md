# Hosting the platform (decided 23 Dec 2026)

| Part | Where | Plan | Cost / month | Sleeps? |
|---|---|---|---|---|
| Website (Angular, server-rendered) | Cloudflare Workers | Free (100,000 requests/day) | $0 | no |
| API (Django) | Azure Container Apps | Azure for Students credit, 1 copy always on (0.5 vCPU, 1 GiB) | ≈ $5–10, from the credit | no |
| Photo reader (Kraken + PP-OCRv6) | Azure Container Apps | Azure for Students credit | ≈ $5 (the image registry), from the credit | yes: first photo after a pause waits longer |
| Database (PostgreSQL) | Neon | Free | $0 | wakes in ~1 s |

Why: the reader needs ~1.6 GB of memory but is used rarely, so paying per second of use
costs far less than a 2 GB server running all month (Render $25). The website on Cloudflare
is free and never sleeps. The database stays on Neon, so `sync_corpus --to-online` is unchanged.
Measurements behind this: `docs/image-search.md`; prices checked on 23 Dec 2026.

The reader was first planned on Google Cloud Run. Google needs a bank card for billing (prepaid
cards are refused), so it runs on Azure for Students instead (25 Dec 2026): $100 credit, no card,
valid until 25 Dec 2027. The API moved there too the same day: Render's free plan sleeps after
15 minutes (the website then waits 30-60 s for its first page) and Starter needs a card. Check the
real cost after a few days in the Azure portal > Cost Management; 0.25 vCPU / 0.5 GiB halves it.

Never paste a secret (the token, the Neon URL, a key) in chat, in a file in Git, or in a screenshot.

## Order

1. Reader on Azure Container Apps (gives the address the API needs). Done 25 Dec 2026.
2. API on Azure Container Apps (gets the reader's address and the token). Done 25 Dec 2026.
3. Website on Cloudflare (gets the API's address).
4. Check everything, then delete the old `diwan-web` and API services on Render.

## 1. Photo reader on Azure Container Apps

What exists (subscription "Azure for Students", region `germanywestcentral`):

| Thing | Name |
|---|---|
| Resource group | `diwan-rg` |
| Image registry (Basic, admin login on) | `diwanreader7917` (`diwanreader7917.azurecr.io`) |
| Container Apps environment | `diwan-env` |
| Reader app | `diwan-reader`: 2 vCPU, 4 GiB, 0 to 2 copies, port 7860, public HTTPS |
| Token | app secret `inference-token`, given to the reader as `INFERENCE_TOKEN` |

Limits of this subscription, found while setting it up:
- Only these regions are allowed: austriaeast, denmarkeast, belgiumcentral, brazilsouth, germanywestcentral.
- `az acr build` (building the image on Azure's side) is refused, so the image is built on the PC
  with Docker Desktop and pushed. The build needs ~10 GB free on C: (Docker's disk file grows).
- `diwan-env` is an "express" environment: the app cannot pull from the registry with its own
  identity, so it uses the registry's admin login, kept as a secret inside the app.

Once (already done; kept here to rebuild from scratch):
1. Install the Azure CLI (`winget install Microsoft.AzureCLI`) and Docker Desktop, then `az login`.
   In a window opened before the install, call `az` by its full path:
   `& "C:\Program Files\Microsoft SDKs\Azure\CLI2\wbin\az.cmd"`.
2. Create the group, registry and environment:

```powershell
az provider register -n Microsoft.App; az provider register -n Microsoft.ContainerRegistry; az provider register -n Microsoft.OperationalInsights
az extension add -n containerapp
az group create -n diwan-rg -l germanywestcentral
az acr create -g diwan-rg -n diwanreader7917 --sku Basic --admin-enabled true
az containerapp env create -g diwan-rg -n diwan-env -l germanywestcentral --logs-destination none
```

3. Copy the two models into `inference/models/` (they are not in Git, see `inference/README.md`):
   `diwan_blla_combined_best.mlmodel` and `diwan_ppocrv6_combined_best.safetensors`.

Build and push the image (also to update after a model change; from the repository root):

```powershell
docker build --platform linux/amd64 -t diwanreader7917.azurecr.io/diwan-reader:stage2 inference
az acr login -n diwanreader7917
docker push diwanreader7917.azurecr.io/diwan-reader:stage2
```

Create the app (first time). The registry password is read into a variable and never printed:

```powershell
$u = az acr credential show -n diwanreader7917 --query username -o tsv; $p = az acr credential show -n diwanreader7917 --query "passwords[0].value" -o tsv
az containerapp create -g diwan-rg -n diwan-reader --environment diwan-env --image diwanreader7917.azurecr.io/diwan-reader:stage2 --registry-server diwanreader7917.azurecr.io --registry-username $u --registry-password $p --cpu 2 --memory 4Gi --min-replicas 0 --max-replicas 2 --scale-rule-name http-rule --scale-rule-type http --scale-rule-http-concurrency 2 --ingress external --target-port 7860
Remove-Variable u,p
```

Set the token (it goes on the reader and on the API, nowhere else). This makes a random one,
copies it to the clipboard, and stores it as a secret; save it in a password manager:

```powershell
$bytes = New-Object byte[] 32; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes); $env:INFERENCE_TOKEN = [Convert]::ToBase64String($bytes) -replace '[+/=]',''; Set-Clipboard $env:INFERENCE_TOKEN
az containerapp secret set -g diwan-rg -n diwan-reader --secrets inference-token=$env:INFERENCE_TOKEN -o none
az containerapp update -g diwan-rg -n diwan-reader --set-env-vars INFERENCE_TOKEN=secretref:inference-token -o none
```

Lost it? Read it back: `az containerapp secret show -g diwan-rg -n diwan-reader --secret-name inference-token --query value -o tsv`.

After pushing a new image with the same tag, start a new revision so the app takes it:

```powershell
az containerapp update -g diwan-rg -n diwan-reader --image diwanreader7917.azurecr.io/diwan-reader:stage2
```

Notes:
- 0 copies when unused: it costs nothing while idle (the consumption free grant covers the reading
  time). After a quiet spell the first photo waits while it starts and loads the models.
  Before a demo, send one photo a few minutes earlier.
- 4 GiB: highest use measured is 1.7 GB (`docs/image-search.md` §11). 2 vCPU / 4 GiB is one of the
  CPU/memory pairs Container Apps allows.
- Azure cuts a request after 240 s. The slowest test page took 104 s; avoid sending huge photos.
- Every `/read` needs the token; an app with no token set refuses everything.

Get the address and check it:

```powershell
az containerapp show -g diwan-rg -n diwan-reader --query properties.configuration.ingress.fqdn -o tsv
curl.exe https://<that address>/health
```

Checked on 25 Dec 2026 with `inference/check_reader.py --url`: the same scores as the local test
(14 scans: 97.2% line match, 80.4% words; 4 photo-like pages: 97.5% / 80.5%), all 9 service checks
pass, 34 s per page on average.

## 2. API on Azure Container Apps

App `diwan-api` in the same group, registry and environment as the reader: 0.5 vCPU, 1 GiB,
**1 to 2 copies** (one always on, so it never sleeps), port 8000, public HTTPS.
The image is `backend/Dockerfile`; on each start `backend/start.sh` runs the database steps of
`build.sh` (migrate, seed_diwans, ensure_superuser), then gunicorn with a 200 s timeout
(gunicorn's default 30 s would cut search by photo).

| Setting | Value |
|---|---|
| `DJANGO_DEBUG` | `0` |
| `DJANGO_SECRET_KEY` | secret `django-secret-key` (random, made at creation) |
| `DJANGO_ALLOWED_HOSTS` | the app's address, `diwan-api.<env>.germanywestcentral.azurecontainerapps.io` |
| `DJANGO_CSRF_TRUSTED_ORIGINS` | `https://` + the same address |
| `DATABASE_URL` | secret `database-url` (the Neon address) |
| `INFERENCE_URL` | the reader's address |
| `INFERENCE_TOKEN` | secret `inference-token`, the same value as on the reader |
| `INFERENCE_TIMEOUT` | `180` |
| `CORPUS_AUTO_EXPORT` | `0` (no repository on the server) |
| `CORS_ALLOWED_ORIGINS` | the website's address from step 3, once known. While empty, every site may call the API. |

Build, push, update (from `backend/`):

```powershell
docker build --platform linux/amd64 -t diwanreader7917.azurecr.io/diwan-api:v2 .
az acr login -n diwanreader7917
docker push diwanreader7917.azurecr.io/diwan-api:v2
az containerapp update -g diwan-rg -n diwan-api --image diwanreader7917.azurecr.io/diwan-api:v2
```

Use a new tag each time (v2, v3...) so the update really starts the new image.

Setting the database address: `az` is a batch file, so an `&` in the address cuts it (Neon's
`&channel_binding=require` was dropped this way; `sslmode=require` still encrypts). Copy the address,
then in PowerShell (it reads the clipboard, never prints the address):

```powershell
$db=(Get-Clipboard -Raw).Trim(); az containerapp secret set -g diwan-rg -n diwan-api --secrets "database-url=$db" -o none; az containerapp update -g diwan-rg -n diwan-api --set-env-vars DATABASE_URL=secretref:database-url -o none; Set-Clipboard " "; Remove-Variable db
```

Other settings later (for example `CORS_ALLOWED_ORIGINS`):
`az containerapp update -g diwan-rg -n diwan-api --set-env-vars CORS_ALLOWED_ORIGINS=https://...`

Checked on 25 Dec 2026: same figures as Render (7 diwans, 661 poems, 16,443 published abyat); admin
styled; sitemap; search by photo through the API 30-42 s (the very first request after the app started
was cut once, then 3 out of 3 worked); memory at most 294 MB; the Cloudflare build run locally against
it renders every page with the poem text.

`backend/render.yaml` still describes the Render setup, in case the API goes back there.

## 3. Website on Cloudflare Workers

The Cloudflare version uses its own server entry, `frontend/src/server.worker.ts`; the Node entry
`src/server.ts` is unchanged, so `npm run build` still builds the Node version.

Tested locally on 23 Dec 2026 (Node 22.24, `npx wrangler@4 dev`, against the live API): home, diwans,
diwan 1, poem 008, search, favourites, the not-found page and `/api/...` all answer 200, with the
poem text in the HTML; hashed JS/CSS get a one-year cache (`frontend/cloudflare/_headers`); a POST
is forwarded to Django. The Node build gives the same pages (sizes within a few bytes).

Either from the dashboard (rebuilds on every push):
1. Cloudflare dashboard > Workers & Pages > Create > Import a repository > `diwan-platform`.
2. Root directory: `frontend`. Build command: `npm run build:cloudflare`.
   Deploy command: `npx wrangler@4 deploy`.

Or from a PC with Node.js 22:

```powershell
cd frontend
npm ci
npm run deploy:cloudflare
```

Then:
1. Note the address Cloudflare gives (`https://diwan-web.<your-subdomain>.workers.dev`).
2. In `frontend/wrangler.jsonc` > `vars`, set `NG_ALLOWED_HOSTS` to that exact host and any
   custom-domain hostnames, comma-separated, then redeploy.
3. Add each website origin (including custom domains) to the API's `CORS_ALLOWED_ORIGINS` (step 2).

Settings (`frontend/wrangler.jsonc` > `vars`):
- `API_URL`: the Django API used while rendering pages on the server.
- `NG_ALLOWED_HOSTS`: the addresses Angular agrees to render for.
The browser itself calls the API at the address set at build time (`angular.json` > `NG_API_BASE_URL`).

## 4. Check, then retire the old website

- Open a few pages on the new address, including a poem page, a diwan page and the search.
- Look at the page source: the poem text must be in the HTML (server rendering works).
- Then delete or suspend the old `diwan-web` service on Render (it was free, so this changes no cost).
  Do it soon: while both sites are up, search engines see the same poems at two addresses.

## 5. Search engines (the site is open to them since 23 Dec 2026)

What the site gives them, built by `frontend/src/app/core/services/seo.service.ts` during server rendering:
- every poem, diwan and the diwan list has its own address, title, description, canonical address,
  Open Graph / Twitter preview and schema.org data (poem: CreativeWork + breadcrumbs; diwan: Book
  with its poems; home: WebSite with the search box);
- search, favourites and missing pages say `noindex`; a missing page answers 404, and a page whose
  data the API could not give answers 503 (search engines come back later instead of dropping it);
- `/robots.txt` and `/sitemap.xml` are made by the website's server (both entries), the sitemap from
  the API (`/api/v1/sitemap.xml`), so a poem published with `sync_corpus --to-online` is listed at once.

Readable addresses (23 Dec 2026): `/diwans/diwan-01-diwan-al-qouraniyya/008-aouzou-billahi-minach-chaytanir-rajimi-waqad`.
- The number at the start of each part is what is looked up; the words are the Latin name
  (poems: the transcription of the name line, `Poem.title_latin`; diwans: `DIWAN_LATIN` in
  `backend/apps/corpus/names.py`, copied in `frontend/src/app/core/data/corpus-stats.ts` — change both together).
- Old addresses (`/diwans/diwan-01/008`, links already shared, favourites) answer 301 to the full one,
  keeping `?bayt=`.
- Page titles: `<Arabic name> (<Latin name>) – Cheikh Ahmadou Bamba | Diwan`. The description has the
  opening bayt with and without tashkeel, so searches typed either way match.
- **Deploy the backend first** (its migration `0005_title_latin` fills the Latin names of every poem and
  `seed_diwans` those of the diwans), then the website: a website talking to an API without these fields
  falls back to the short addresses.

After the site is live on its final address:
1. Google Search Console (https://search.google.com/search-console): add the site, prove you own it
   (DNS record, or the HTML tag method), then Sitemaps > add `sitemap.xml`.
2. Bing Webmaster Tools (https://www.bing.com/webmasters): import from Google Search Console.
3. If you connect your own domain later, add it to `NG_ALLOWED_HOSTS` and to the API's
   `CORS_ALLOWED_ORIGINS`, and add the new address in Search Console: canonical addresses follow
   the address the page was opened at.
