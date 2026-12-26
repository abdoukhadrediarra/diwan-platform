# Diwan · reading service (search by photo)

Reads what is written on a photo of a khassida page: each line, with its outline and its text.
The Django API (`POST /api/v1/search/image/`) calls it and then matches the lines to the corpus.
The whole design is in [docs/image-search.md](../docs/image-search.md).

It holds no database and no poems, only the two fine-tuned models and the base reading model:

| File in `models/` | What it does | Where the original is |
|---|---|---|
| `diwan_blla_combined_best.mlmodel` (5 MB) | Kraken line finder, fine-tuned on the combined dataset (Diwan 1, booklets, AHDQ) | `L3-TDSI/Mémoire/HTR OCR/finetuning notebooks/segmentation/` |
| `diwan_ppocrv6_combined_best.safetensors` (61 MB) | PP-OCRv6 reading, fine-tuned on the combined dataset (stage 2; test 96.0 % characters, 81.2 % words) | `L3-TDSI/Mémoire/HTR OCR/finetuning notebooks/recognition/` |
| `ppocrv6_medium_base.safetensors` (61 MB) | the base PP-OCRv6 medium (44 languages, Apache-2.0): reads Latin pages, which the fine-tuned model has forgotten. Optional: without it, no script check | `medium.safetensors` of https://zenodo.org/records/21788410, renamed |

The models are **not in Git** (`models/` is ignored). Copy them into `models/` before running or building.

## API

```
POST /read?mode=auto|booklet|manuscript      body: the image bytes (JPEG / PNG)
     Authorization: Bearer <INFERENCE_TOKEN>
-> {"width", "height", "seconds", "segmenter": "booklet" | "manuscript",
    "lines": [{"polygon": [[x, y], ...], "baseline": [[x, y], ...], "text": "...", "confidence": 0.93}]}
GET  /health                                 no token: for the host's health check
```

## How a page is read

1. The lines are read on the original image, as the reading model was trained. (The old model needed
   black ink on white paper for coloured pages; with the stage-2 model that step lowered AHDQ pages
   from 87 % to 13 % of words found, measured 24 Dec, so it was removed.)
2. The lines are found in one of two ways:
   - **booklet** (`khassida_lines.py`): the line finder of the khassida dataset, for printed booklets with coloured pages and decorated frames;
   - **manuscript**: Kraken with the fine-tuned model, for the diwan manuscripts (two hemistich columns, small hand);
   - **auto** (the default): both are read, and the one read with more confidence is kept. It is about twice as slow.
3. The fine-tuned PP-OCRv6 reads each line, with bidi reordering on. Without it, the letters come out reversed.

Measured on 22 Dec 2026, on this laptop's CPU. "Lines read" counts lines whose reading is close to the true text (trigram similarity ≥ 0.5):

| Page | booklet | manuscript | auto kept | Time (auto) |
|---|---|---|---|---|
| 3 khassida booklet pages (30 lines) | **29/30 lines read** | 2/30 | booklet ✓ | 26–65 s |
| 2 Diwan 1 manuscript pages (48 lines) | 14/48 | **42/48** | manuscript ✓ | ~40 s |

Through the whole chain (API → this service → matching), 3 of those pages had 46 of their 47 lines matched to the right bayt.

## Run it on your computer

```bash
pip install -r requirements.txt          # torch must be installed already (CPU is enough)
set INFERENCE_TOKEN=some-long-secret     # PowerShell: $env:INFERENCE_TOKEN="..."
uvicorn app:app --port 8765
```

Then set the same values on the API side, for example in `backend/.env` or as Windows user variables:
`INFERENCE_URL=http://127.0.0.1:8765` and `INFERENCE_TOKEN=some-long-secret`.

## Check it before (and after) deploying

`check_reader.py` starts the service here exactly as the host runs it. It then checks:

- the answers: `/health` names the models, a missing or wrong token gets 401, a bad request gets 400,
  and a sideways phone JPEG is turned upright;
- the reading: 14 held-out pages of the combined dataset (Diwan 1, booklets, two books never seen in
  training, every AHDQ style), plus 4 of them made to look like phone photos.

It writes a report to look at, with each page, the lines found, and the true text against what was read.

```powershell
python check_reader.py --data "<...>\HTR OCR\corpus\combined_dataset" --out "<...>\HTR OCR\reader_checks\<date>" --compare-old
```

- `--compare-old` also reads the pages with the setup used before 23–24 Dec.
- `--pages 2` makes a quick run.
- `--report-only` rebuilds the report from the saved results.

After deploying, check the online service with the same pages. Set `$env:INFERENCE_TOKEN` in your own terminal first:

```powershell
python check_reader.py --data "<...>\combined_dataset" --out "<...>\reader_checks\<date>-cloud" --url https://diwan-reader.<env>.germanywestcentral.azurecontainerapps.io
```

The pages are research data, so keep `--out` outside this repository. The script ends with `READY` or `NOT READY`.

## Put it online

The image (`Dockerfile`) installs CPU-only torch, Kraken and the service, and copies the models in.
It needs about 2 GB of RAM.

**Hugging Face Space (free CPU, 16 GB RAM):**

1. Create a new Space with the **Docker** SDK, and make it private.
2. Push this folder to it, **with** the two model files (they go through Git LFS on the Space, not in the platform repository).
3. Add this front matter at the top of the Space's README:
   ```
   ---
   title: Diwan reader
   sdk: docker
   app_port: 7860
   ---
   ```
4. In the Space settings, add the secret `INFERENCE_TOKEN`.
5. On Render (the API), set:
   - `INFERENCE_URL=https://<user>-<space>.hf.space`
   - the same `INFERENCE_TOKEN`

A free Space sleeps after a while without visits, and the first photo after that waits for it to start (a minute or more). A paid Space or a small VM avoids this.

**Any Docker host** (Render, Railway, a VM): run the image with `INFERENCE_TOKEN` set. It listens on `$PORT` (default 7860).

## Speed

A page takes 10–60 s on CPU. Most of the time is spent in `auto` reading the page twice, and in Kraken reading the many small pieces it finds on booklet pages. When the page type is known, `mode=booklet` or `mode=manuscript` halves the time. The API passes the visitor's choice as the `page_type` field.
