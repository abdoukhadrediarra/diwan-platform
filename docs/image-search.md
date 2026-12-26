# Search by photo: find each bayt in a picture

Goal: a reader takes a photo of a khassida page. The site shows the photo with **each line it found outlined**, and **the matching bayt written in clean tashkeel under each line**, like Google Lens does for text. It also says **which poem** those abyat come from, with a link to the exact bayt (`/diwans/diwan-04/079#bayt-12`).

## 1. How the work is split

```
phone / browser ──photo──▶  Django  POST /api/v1/search/image/
                              │  1. checks and shrinks the photo
                              │  2. sends it to the reading service ──▶  Reading service (separate)
                              │                                        black & white → Kraken lines
                              │  ◀── lines: outline + baseline + text ── → PP-OCRv6 reads each line
                              │  3. matches every line to a hemistich / bayt in PostgreSQL
                              │  4. picks the poem, fixes single-line mistakes with the page's context
                              ◀── JSON: lines with outline + matched bayt, the poem(s)
frontend: draws the outlines over the photo and writes each bayt under its line
```

| Part | Who | Why there |
|---|---|---|
| Reading service (models) | backend (you) | needs torch + kraken + the 66 MB of models: too heavy for the free Render web service (512 MB RAM). It knows nothing about the database. |
| `POST /api/v1/search/image/` and the matching | backend (you) | the matching needs the poems, and the database is the source. |
| Photo page and drawing | frontend (collaborator) | upload / camera, waiting state, drawing the outlines and the text over the photo. |

If the reading service is down or slow, only search by photo stops; the rest of the site keeps working.

## 2. The reading service

A small FastAPI app with no database, in its own folder (for example `inference/`), deployed as a Docker image. The models live on the host's model storage, not in Git.

- `POST /read`: takes an image and returns its lines, using:
  - black-and-white conversion first, because coloured pages read badly without it (measured on 19 Dec);
  - `diwan_blla_combined_best.mlmodel` for the lines (Kraken, retrained 23 Dec on the combined dataset);
  - `diwan_ppocrv6_combined_best.safetensors` for the reading.
- Each line comes back as `{polygon, baseline, text, confidence}`, in the coordinates of the image it received.
- Protected by a shared token (`INFERENCE_TOKEN`), so that only the Django backend can call it.
- Where it can run: a free Hugging Face Space (CPU, 16 GB RAM: enough, but it sleeps when unused and the first call is slow), or a small paid VM / Render instance with 2 GB or more. **This is a decision to make: free but slow to wake, or paid and always on.**
- Expected time: a few seconds per page on CPU (segmentation is the slow part). The frontend shows a waiting state.

## 3. The Django endpoint

`POST /api/v1/search/image/`, with the photo as `multipart/form-data`, field `image`. An optional field `page_type` can be `auto` (the default), `booklet` (printed khassida) or `manuscript` (diwan scans). The page asks the visitor, because a known type halves the waiting time.

- Refuses files over 8 MB and anything that is not JPEG / PNG / WebP / HEIC.
- Reads the photo's EXIF rotation, rotates it upright, and shrinks the long side to about 2,500 px before sending it.
- Rate-limited (DRF throttle, for example 20 photos an hour per visitor), because each photo costs CPU on the reading service.
- **The photo is not stored**: it is read, matched, and dropped. This is said on the page.
- If the reading service does not answer within its time limit, the endpoint returns 503 with a clear message.

### Answer

```json
{
  "image": {"width": 2480, "height": 3508},
  "page": {"poem_found": true},
  "poems": [
    {"code": "D04K79", "title": "…", "diwan": "diwan-04", "slug": "079",
     "url": "/diwans/diwan-04-…/079-…", "abyat": [12, 13, 14, 15], "score": 0.91}
  ],
  "lines": [
    {
      "id": 0,
      "polygon": [[120, 340], [2310, 332], [2312, 455], [118, 470]],
      "baseline": [[122, 440], [2308, 432]],
      "read": "text read by the model (no tashkeel)",
      "match": {
        "poem": "D04K79", "kind": "bayt", "bayt_number": 12,
        "hemistich": 0,
        "text": "the hemistich from the database, with tashkeel",
        "url": "/diwans/diwan-04-…/079-…#bayt-12",
        "score": 0.87
      }
    },
    {"id": 1, "polygon": [], "baseline": [], "read": "…", "match": null,
     "quote": {"kind": "prose", "text": "بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ", "score": 0.95}}
  ]
}
```

- `kind`: `"bayt"`, or `"prose"` / `"title"` for a line of the opening or closing text. Prose has `bayt_number: null`, and its `url` goes to the poem without `#bayt-`.
- `hemistich`: 0 for the sadr, 1 for the ajz (0–3 in four-hemistich poems), and `null` when one line of the photo holds the whole bayt, or for prose.
- `poems[]` also gives `title`, `diwan`, `slug`, `lines` (how many lines of the photo are abyat of it) and `score`. Only abyat count here, because prose such as the basmala opens many poems.
- `url`: the full readable address of the poem (as the website links it), so no redirect is needed.
- **The page decides, not each line alone** (`confirmed_poems` in `image_match.py`, added 26 Dec 2026). A basmala,
  a verse of the Qur'an or the salawat are quoted in many poems, so a page of the Qur'an matches such quotes line
  by line. A poem is kept only if it has at least one bayt on the page **and** a real share of the vote of all
  the page's lines: share ≥ 0.2, or ≥ 0.07 with 3+ of its abyat on the page (a run, which a Qur'an page does
  not show). A photo of only 1–2 readable lines keeps a bayt that matches at ≥ 0.5.
  - A line matched to a poem the page does not support gets `match: null` and `quote`: the text with tashkeel,
    shown as "text quoted in the poems", without a poem or a link.
  - `page.poem_found: false`: no poem is confirmed; the website says the page shows no poem of the corpus.
  - Measured on 26 Dec 2026 (saved readings of 1,312 khassida pages; the 639 AHDQ Qur'an pages of
    `combined_dataset` with their true text, as if read perfectly, the hardest case): Qur'an pages showing a
    poem 57.3% → 2.5%; khassida pages still showing their right poem 98.1% (of those where it was found);
    0.9% of the right abyat lose their link.
- `match: null`: no bayt is close enough. The frontend shows nothing under that line, or only "not found"; it never shows a guess.
- All coordinates are in the pixels of the original photo, after its rotation is fixed. The frontend draws them with an SVG whose `viewBox` is `0 0 width height`, laid over the `<img>`, so the drawing follows the photo at any screen size.

## 4. Matching: from what the model read to the exact bayt

What the model reads has wrong letters and broken tashkeel, so the matching never compares exact text.

1. **Compare without tashkeel.** Both the reading and the database text go through `normalize_for_search` (apps/corpus/arabic.py), the same function the text search uses.
2. **Find candidates per line.** The comparison uses letter groups of three (trigrams), the method of the photo-search test. It works against an index of every hemistich, and of every whole bayt, because one line of a photo may hold one hemistich or both. The index is built from the published `Line` rows and rebuilt when poems change. It could live in memory, or in PostgreSQL with the existing pg_trgm extension, through a small `HemistichIndex` table that has a GIN index. **PostgreSQL is the recommended choice**: it adds no memory to the web service and is always up to date after `sync_corpus --to-online`.
3. **Use the page, not each line alone.** A page almost always shows abyat of one poem, in order.
   - First, a vote over all lines picks the poem.
   - Then each line is matched again, favouring that poem and keeping the bayt numbers in order down the page. This is one pass of dynamic programming over the lines, the same idea as the docx–page alignment used to build the khassida dataset.
   - This step turns a page of half-right readings into exact bayts: a line read badly is placed between its neighbours.
   - It must never override a strong match of a line on its own: in the test, a vote that forced one poem per page lost about 2.6 points (see section 5). A page may hold the end of one poem and the start of the next.
4. **Group lines.** When two lines turn out to be the sadr and the ajz of the same bayt, the answer gives both the same `bayt_number`, so the frontend can treat them as one bayt.
5. **Refuse weak matches.** Under a threshold (to set on the test pages), `match` is `null`.

## 5. What has been measured, and what has not

The photo-search test (19 Dec, `HTR OCR/corpus/locate_test/`) used khassida scans whose lines were outlined by hand, read by the fine-tuned PP-OCRv6.

- **Black-and-white pages** (550 pages; 511 of them have their poem in the database; 5,046 lines):
  - right poem from the page: 505 of 511 pages (98.8%);
  - **exact hemistich from one line alone: 96.8%;**
  - right poem from one line alone: 91.3%.
  - The simple page vote of the test *lowered* the exact-line score to 94.2%. In Mafatihul_Bichri it dropped from 95% to 80%, probably because some pages hold two poems, or because the same hemistich appears in several poems. So step 3 of section 4 must:
    - keep a line's own match when that match is strong;
    - allow more than one poem on a page.
- **Pages left in colour:** the right poem was found on only about 18% of pages, and the exact line on about 18% of lines. This is why the black-and-white step comes first.

Not tested yet, and needed before showing it:

- **Real phone photos** (tilt, shadows, curved pages, part of a page). Build a small test set of 30–50 photos of different khassidas, with the expected bayts written down, and measure on it before the defence.
- **Lines found by Kraken** instead of lines outlined by hand.
- **Time per photo** on the chosen host.

## 6. What the frontend does

- A "Search by photo" page, with the camera on phones and file upload elsewhere.
- While waiting: the photo with a progress state.
- Result:
  - the photo, with each found line outlined;
  - under each line, the matched hemistich in Amiri with tashkeel, on a light band so that it can be read on any photo;
  - a tap on a line opens the bayt on its poem page;
  - above the photo: "Khassida D04K79 · abyat 12–15", with a link.
- Lines with no match are outlined in grey, with nothing written under them.

## 7. Order of work

1. ~~Reading service~~ **done (22 Dec)**: see section 10.
2. ~~Matching in Django~~ **done (22 Dec)**: see section 8.
3. ~~The endpoint~~ **done (22 Dec)**: see section 9.
4. Choose the host, deploy the reading service, and set `INFERENCE_URL` / `INFERENCE_TOKEN` on Render.
5. Frontend page (collaborator), working from the answer format in section 3.
6. Measure on real phone photos and set the threshold.

## 8. The matching, as built (22 Dec 2026)

| File | What it does |
|---|---|
| `backend/apps/corpus/image_match.py` | `match_page(readings, index)`: one match (or none) per line, and the page vote. `poems_of(matches)`: the poems and abyat seen. |
| `DbIndex` (same file) | what the website uses: **one** SQL query for all the lines of a photo. pg_trgm `word_similarity` uses the GIN index already on `Line.text_plain`, so **no migration and no new table** were needed. Each line found is then split into its hemistichs and rescored in Python. About 1 s for a 10-line page on the local database. |
| `MemoryIndex` (same file) | the same thing from the `corpus-json/` files, for measuring without a database. |
| `backend/apps/corpus/management/commands/eval_image_match.py` | `python manage.py eval_image_match READINGS.jsonl` measures the matching on saved readings. |
| `backend/apps/corpus/tests/test_image_match.py` | 7 tests that need no database: `python manage.py test apps.corpus.tests.test_image_match` |

What can be matched:
- each hemistich;
- each whole bayt, for a photo line that holds both halves;
- pieces of about 7 words of every prose and title line (muqaddima, salawat, khatima). Without the prose, a prayer line on a photo was matched to some bayt that shares its formulas.

Prose matches are shown under their line, but they do not count when naming the poem, because the basmala or the salawat open many poems.

### Measured on the 550 black-and-white test pages (readings of 19 Dec, lines outlined by hand)

| | Lines | Result |
|---|---|---|
| Abyat: exact hemistich from one line alone | 5,081 | 95.7% |
| **Abyat: exact hemistich with the page decoding** | 5,081 | **96.8%** (0.6% wrong, 2.6% no match) |
| Prose lines: right text shown | 272 | 80.5% |
| Lines whose text is nowhere in the database: wrongly given a match | 116 | 83% |

After the vote, a **second lookup restricted to the page's main poems** runs (one more query). A refrain such as «يَا رَبَّنَا يَا رَبَّنَا يَا رَبَّنَا» is in hundreds of abyat, and without this second lookup the copy in the page's poem could be missing from the candidates.

Settings: `accept = 0.3`. Raising it to 0.4 cuts those wrong matches to 66%, but loses about 4 points of good abyat.

**The weak point is a poem that is not online yet.** Its lines find the closest published bayt instead (Ajabani_Raboussama: only one page of it is in the database, and 26% of its lines got a wrong match). This shrinks as diwans 4–7 get published. Until then:
- the answer gives each line's `score`;
- the frontend can show a weak match (under 0.5) as "maybe" instead of as certain.

## 9. The endpoint, as built (22 Dec 2026)

`POST /api/v1/search/image/`: the `ImageSearchView` in `backend/apps/corpus/api/views.py`. The work is done in `backend/apps/corpus/image_search.py`.

| Answer | When |
|---|---|
| 200 | the answer of section 3 |
| 400 | no `image` field, not an image, or not JPEG / PNG / WebP (iPhone HEIC photos are normally converted to JPEG by the browser on upload) |
| 413 | over `IMAGE_SEARCH_MAX_MB` |
| 429 | more than `IMAGE_SEARCH_RATE` photos from one visitor |
| 503 | `INFERENCE_URL` not set, or the reading service failed or took too long (logged) |

Environment variables (all optional; without `INFERENCE_URL`, search by photo answers 503 and nothing else changes):

| Variable | Default | |
|---|---|---|
| `INFERENCE_URL` | empty | address of the reading service; the API calls `{INFERENCE_URL}/read` |
| `INFERENCE_TOKEN` | empty | sent as `Authorization: Bearer …`; the same secret is set on the reading service |
| `INFERENCE_TIMEOUT` | 120 | seconds (a page takes 10–60 s on CPU) |
| `IMAGE_SEARCH_MAX_MB` | 8 | |
| `IMAGE_SEARCH_MAX_SIDE` | 2500 | long side, in pixels, of the photo sent for reading |
| `IMAGE_SEARCH_RATE` | 20/hour | per visitor |

The reading service receives the JPEG bytes as the body (`Content-Type: image/jpeg`) and answers `{"lines": [{"polygon": [[x, y], ...], "baseline": [[x, y], ...], "text": "...", "confidence": 0.9}]}`, lines in reading order, in the pixels of the JPEG it received. That contract is all that step 1 has to meet.

CORS now also allows `POST`, used only by this endpoint. The view takes no session or login, so it needs no CSRF token.

Tests (no database, no reading service): `python manage.py test apps.corpus.tests`, 21 tests. They cover the photo preparation (shrinking, EXIF rotation, refused formats), the answer shape, and every status code above, including the throttle.

End-to-end check (22 Dec): a stand-in reading service answering with the readings of one test page (Jaalibatul_Maraaxib), against the local database. Answer 200 in about 2 s. All 10 lines were matched to D02K146: 6 prose lines and abyat 23–24, each hemistich in order.

## 10. The reading service, as built (22 Dec 2026)

It lives in the `inference/` folder: `app.py`, `khassida_lines.py`, the `Dockerfile` and `README.md`. The README covers how to run it and how to put it online (a Hugging Face Space or any Docker host). The models are not in Git.

**What the first run showed:**
- The plan of section 2, Kraken lines for every page, **does not work on khassida booklets**. Kraken's line model was fine-tuned on the diwan manuscripts, and on booklets it found the frame ornaments and fragments of lines: 2 of 30 lines read. The khassida dataset's own line finder reads 29 of 30 lines on the same pages. On Diwan 1 scans it is the other way round: Kraken reads 42 of 48 lines, the booklet finder 14 of 48.
- So the service reads the page both ways and keeps the one read with more confidence (confidence × characters read). It kept the right one on all 5 test pages. `page_type` skips the other way.
- PP-OCRv6 through Kraken must run with **bidi reordering on**. Without it, the text comes out reversed (display order), and nothing matches.

**Whole chain, on this laptop** (Django endpoint → reading service → matching in the local database):

| Page | Time | Lines matched | Poem found |
|---|---|---|---|
| Nourou_Darayni p. 20 (booklet) | 27 s | 10/10 | D02K144, abyat 93–97 in order |
| Mimiya p. 10 (booklet) | 38 s | 10/10 | D02K81, abyat 42–46 |
| Diwan 1 page 200 (manuscript) | 41 s | 26/27 | D01K98 |

These are scans. **Real phone photos are still to be tested** (step 6).

## 11. Memory of the reading service, and the new line finder (23 Dec 2026)

Measured on a Windows PC (14 GB), one page at a time, memory of the process sampled every 0.1 s,
3 pages (Nourou_Darayni p. 20, Diwan 1 p. 20, AHDQ dmn 022) x 3 modes:

| | Old line finder (Diwan 1 only) | New line finder (combined dataset) |
|---|---|---|
| After loading the models | 0.6 GB | 0.6 GB |
| Highest | **4.5 GB** | **1.6 GB** |
| AHDQ page, manuscript mode | 98 s | 23 s |

Cause of the 4.5 GB: on the AHDQ page the old model took five vertical strokes (frame rules or the
margin, 30–650 px tall, 1–6 px wide) for lines. Each was turned into a very long line image and
read for nothing (0 characters); read together in one batch they took 84 s and 4.7 GB.
Fixes in `inference/app.py`: the new model `diwan_blla_combined_best.mlmodel` (test F1 0.995 vs
0.795; unseen books 0.982 vs 0.680), and `is_text_line()`, which drops any baseline taller than wide
or narrower than 10 px (it removed exactly those five with the old model).

Second run, same day, 12 test pages in auto mode (2 Diwan 1, 2 booklets, one page of each of the 6
AHDQ styles, 2 pages of the unseen book Ashinu_muhjamatan; images up to 2000x2851):

| | |
|---|---|
| Highest | **1.70 GB** |
| Memory between pages | grows from 0.6 to ~1.0 GB (PyTorch keeps freed memory for reuse), then stays |
| Time per page | 25–46 s; ahdq_sfm_142 (28 lines) 110 s |

So the reader gets **4 GiB** on Azure Container Apps (see `docs/hosting.md`; first planned as 3 GiB on Cloud Run). Not yet measured on Linux, nor with
the new recognition model. The slowest page plus waking up (~35 s) stays under the API's 180 s limit.

## 12. The Qur'an in the index, and what the page says (26 Dec 2026)

The visitors are people who hold Senegalese manuscripts (khassidas, copies of the Qur'an, Wolof
ajami) and want to know what they are. So a photo gets one of these answers (`page.kind`):

| What the photo shows | `page.kind` | What the page says |
|---|---|---|
| A khassida of the corpus | `khassida` | the poem, its diwan and each bayt, with links |
| A khassida that also holds a passage of the Qur'an | `mixed` | the same, plus the sura and verses |
| A page of the Qur'an | `quran` | "Qur'an, Warsh reading: sura, verses a–b"; not a khassida, no link |
| Lines matching only quotations (basmala, a verse) | `unknown` | no poem of the corpus on this page |
| Latin script (French, English, Wolof in Latin letters…) | `latin` | the text read by the base model, line by line; no search |
| Nothing matched (another book, a blurred photo) | `none` | no text of the corpus or the Qur'an recognised |

### Source

The Qur'an is the KFGQPC Uthmanic Warsh text, version 2.1 (King Fahd Glorious Qur'an Printing
Complex), the same text the AHDQ labels were made from. Copies made in Senegal follow the Warsh
reading. Verses are numbered as Warsh counts them (6,214), which differs from the Hafs numbering
most websites use: the page says "Warsh numbering". The source file is not in the repository;
load it with

```powershell
python manage.py import_quran "C:\...\UthmanicWarsh_V21\UthmanicWarsh V21.docx"
```

(`apps/corpus/quran.py`, `import_quran`). It checks 114 suras and 6,214 verses before writing, and
replaces what was loaded before. Tables `QuranVerse` (the text, unchanged) and `QuranPiece` (pieces of
6, 9 and 12 words, every 2 words, 115,704 rows, 83 MB with the trigram index). The Qur'an is never
listed, searched as text or shown as a poem.

### How a page is decided

- Each sura is a source next to the poems ("Q002" for al-Baqara). A line can match a piece of a sura;
  consecutive lines on consecutive pieces get the same bonus as consecutive abyat.
- Spelling: the Uthmanic text writes a small alef where copies and the poems write a full one
  («العٰلمين» / «العالمين»), and the reverse is as common («الرحمن»). Lines are compared with the
  Qur'an without the alefs inside words (`quran_plain`), on both sides. Matching with the poems is unchanged.
- A sura is confirmed by **3 or more lines** of the page decoded as its verses. Its share of the page vote
  is no guide: the basmala and the verses are quoted in dozens of poems, which share the vote with it.
  A sura right before or after a confirmed one, with a line matching at 0.6 or more, is confirmed too
  (a page often ends one sura and starts the next).
- Once a sura is confirmed, lines matched to poems that only quote it are compared again with that sura.
- The basmala alone is a piece of its own ("Q000"): a basmala line is shown as "Basmala", never as one of
  the 113 suras it heads, and never confirms anything.
- A verse quoted on a khassida page keeps its reference (sura, verses) as a quotation, without a link.

### Measured (26 Dec 2026)

Corpus in memory with the Qur'an (`MemoryIndex.from_corpus_json(..., quran_docx=...)`):

| Test | Result |
|---|---|
| 50 AHDQ test pages, read by the live reader | 50/50 said "Qur'an", right sura 50/50, 483 of 486 verses found, 1 verse shown that is not on the page, no poem shown |
| 639 AHDQ pages, true text | 639/639 "Qur'an", no poem |
| 1,314 khassida pages (saved readings) | right poem still shown 98.2% (757/771; 98.1% before the Qur'an was added) |
| Khassida pages showing a sura | 10 at first; 8 came from one strongly matched verse winning the page vote, so suras are now confirmed by their run of lines only. The 2 left have a run of verse lines: Walaqad_karamna p1 (al-Isra 17:69–71; the khassida is named after 17:70) and Radiitu p1 (an-Nisa 4:74, next to D02K40, "mixed") |
| A French and an English printed page | "none": 0 lines matched |

The fine-tuned reading model has forgotten Latin script: its alphabet still has all 1,627 symbols of the base
PP-OCRv6 (Latin included), but on a printed French page it writes Arabic letters with 0.7–0.8 confidence. Such
pages are still answered correctly ("none": nothing matches). To read Latin, either keep the base model as a
fallback in the reader, or fine-tune again with Latin lines mixed in (replay).

**Chosen (26 Dec 2026): the base model beside the fine-tuned one.** The reader reads every page with the
fine-tuned model as before; then the base PP-OCRv6 medium (`ppocrv6_medium_base.safetensors`) reads the 4 widest
lines. If most of the letters it gives are Latin, the page is read again with the base model and the answer says
`"script": "latin"`; the API then answers `kind: "latin"` with the text read, and does not search. Measured on
26 Dec with the base model through the reader's own steps:

| Page | Base model: Latin / Arabic letters | Decision |
|---|---|---|
| Diwan 1, `d1_0028` (khassida manuscript) | 0 / 500 | Arabic, fine-tuned reading kept |
| AHDQ `ahdq_dmn_006` (Qur'an) | 0 / 382 | Arabic, fine-tuned reading kept |
| printed French page | 225 / 0 | Latin: read word for word, confidence 1.00 |
| printed English page | Latin only | Latin: all 4 lines word for word |

The check costs 3.5–4.5 s on an Arabic page on a laptop CPU (the 4 sample lines); a Latin page is read twice
(about 8 s more). Confidence could not have decided: the fine-tuned model reads French with 0.7–0.8, as much as a real khassida line.
Arabic-script pages keep exactly the reading measured above (the base model's reading of the sample is thrown
away). A page mixing scripts (Arabic text, French notes) is decided as a whole; reading line by line would double
the time and is left for later.

## 13. Two-column pages and the text drawn on the photo (26 Dec 2026)

**The bug.** On a page with two hemistich columns separated by a vertical rule (Diwan 1, Diwan 2), the
booklet line finder gives whole rows. They are read well, but a row holds two hemistichs and the search
can match it to only one: the other column disappeared from the answer (a Diwan 2 photo of D02K04 showed
12 lines instead of 20). In `auto`, the booklet finder often wins on these pages, because a whole row
gives more confident characters than one hemistich.

**The fix (reader, `split_columns` in `inference/app.py`).** The vertical rule is found on the ink: a stroke
at least 20 % of the page tall, at most 3 % wide, in the middle 30–70 % of the width. Every line crossing it
(with at least 8 % of the width on each side) is cut in two along the rule, right half first, and each half
is read alone. This is done for both line finders before they are compared.

| Check | Result |
|---|---|
| where a rule is found (test pages, up to 15 per group) | all Diwan 1 pages and the D02K04 photo; no AHDQ page, no booklet page |
| D02K04 photo | 20 lines, all matched in order: 4 opening lines, bayts 1–4 (4 hemistichs each) |
| 6 Diwan 1 test pages, best similarity per true line (diacritics removed) | 0.806 → **0.974** (146 lines); 3 pages fixed (0.66 → 0.96–0.99), 3 unchanged |

**The drawing (Google Lens principles, chosen by the user after comparing with Lens on the same pages).**
The outlines are no longer drawn (they stay as invisible places to tap; the line chosen is outlined). Each line
gets a paper-coloured patch, around its baseline, with the text on it: the corpus text with tashkeel, coloured as
the line (green poem, purple Qur'an, blue quotation), or, for a line not found, the text read, in grey. A short
text is not stretched more than about 15 % past its natural width. A switch on the photo, "Afficher le texte
original", shows the manuscript as it is. On the same two pages Lens read the D02K04 rows mostly wrong
("روبن رب العلمين", "تاجها العرش"); our reader gives the 20 lines of the corpus.

## 14. Prose cut to its line, weak quotations, the catchword, the original page (26 Dec 2026)

Three faults found on two test pages (D02K04, and the "Ahmadu mughniyan" booklet page D02K144 bayt 1369-1372):

- **Prose given twice.** A prose line is matched through pieces of 7 words cut at fixed places (section 12), so the
  piece found may begin or end a few words off. On D02K04, «وَصَلَّى اللَّهُ عَلَى» was given to the first two
  lines. Now, once a line is matched to prose, `fit_prose` takes the words of the whole corpus line that best fit
  what was read (as many words as read, give or take two). D02K04: line 1 «بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ
  وَصَلَّى اللَّهُ» (0.96), line 2 «عَلَى سَيِّدِنَا وَمَوْلَانَا مُحَمَّدٍ وَعَلَى آلِهِ» (1.00).
- **A header outside the corpus.** «وَلَا يُسْتَغْنَى عَنْهُ أَبَدَا» heads the booklet page, but it is not in
  the corpus version of the poem. It was read well, then shown as the far quotation «عَنِّي وَلَا إِلَهَ إِلَّا
  اللهُ» (0.36). A quotation (a text of a poem the page does not show) is now given only from 0.5
  (`QUOTE_MIN`); below that the line shows what was read, in grey.
- **The catchword.** The first words of the next page, at the foot of the page («مَعَ سَلَامٍ لَا»), were shown as
  a hemistich of another poem that begins the same way («مَعْ سَلَامٍ يُحْمَدُ», 0.62). `catchword_line` picks
  out a last line of at most 4 words, at most 45 % of the median width of the other lines, and below all of them.
  If its reading fits the start of the bayt after the page's last bayt (`catchword_match`, from 0.5), it is given
  as that, labelled "Renvoi : premiers mots de la page suivante", with the link to that bayt. It does not count
  among the page's abyat. If it does not fit, the line stays as it was, but it is never given as a quotation.

The page's verdict (which poem, which sura) does not change: these are changes to what each line shows. The two
pages, offline with the corpus-json index: D02K04 20/20 lines, D02K144 8 abyat + the catchword (bayt 1373), and
the header in grey.

**The original page.** With the switch on, the page is dimmed and each line found is left clear in a light
frame, the band of its patch, as Google Lens shows it. The number stays at the frame's corner.
