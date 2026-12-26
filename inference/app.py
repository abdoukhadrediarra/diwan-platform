"""
Diwan reading service: what is written on a photo of a khassida page.

    POST /read     body: JPEG / PNG bytes      header: Authorization: Bearer <INFERENCE_TOKEN>
    -> {"width": w, "height": h, "seconds": s, "segmenter": "booklet" | "manuscript",
        "script": "arabic" | "latin",
        "lines": [{"polygon": [[x, y], ...], "baseline": [[x, y], ...], "text": "...", "confidence": 0.93}, ...]}
    GET  /health   -> {"ok": true, ...}   (no token: for the host's health check)

Lines are in reading order, in the pixels of the image received. The service knows nothing about
the poems: the Django API (apps/corpus/image_search.py) matches the lines to the corpus.
See docs/image-search.md.

Steps:
  1. the lines are read on the original image, as the reading model was trained (24 Dec, with
     the stage-2 model: black ink on white paper had been needed by the old model on coloured
     pages, and now costs AHDQ pages most of their words);
  2. lines, two ways (POST /read?mode=auto|booklet|manuscript, default auto = both):
       booklet     the khassida line finder of the dataset tools (khassida_lines.py): printed
                   booklets with coloured pages and decorated frames;
       manuscript  Kraken baseline segmentation, fine-tuned on the combined dataset
                   (diwan_blla_combined_best.mlmodel: Diwan 1, khassida booklets, AHDQ;
                   test F1 0.995, unseen books 0.982, measured on Kaggle 23 Dec);
     in auto, both are read and the one read with more confidence is kept (measured 22 Dec on
     3 booklet pages and 2 Diwan 1 pages: the right one was kept on all 5);
  3. reading: the fine-tuned PP-OCRv6 (diwan_ppocrv6_combined_best.safetensors: stage 2 on the
     combined dataset, test 96.0 % characters / 81.2 % words, measured 24 Dec) through Kraken, with bidi
     reordering on (off, the letters come out in display order, i.e. reversed);
  4. script: the fine-tuning made the model forget Latin (it reads French as Arabic letters with
     0.7-0.8 confidence), so confidence cannot tell. The base PP-OCRv6 medium (Kiessling, Apache-2.0,
     44 languages, ppocrv6_medium_base.safetensors) reads the SAMPLE_LINES widest lines: if most of
     the letters it gives are Latin, the whole page is read again with it and marked "latin".
     Measured 26 Dec: on a khassida page and an AHDQ Qur'an page it gave 0 Latin letters
     (500 and 382 Arabic); French and English pages were read word for word, confidence 1.00.

Environment:
  INFERENCE_TOKEN   required: the same secret as the API's INFERENCE_TOKEN
  SEG_MODEL         default models/diwan_blla_combined_best.mlmodel
  REC_MODEL         default models/diwan_ppocrv6_combined_best.safetensors
  BASE_MODEL        default models/ppocrv6_medium_base.safetensors (missing file: no script check)
  MAX_SIDE          default 2500 (longer images are shrunk first)
  BATCH_SIZE        default 8
"""
from __future__ import annotations

import hmac
import io
import os
import threading
import time
import unicodedata
from pathlib import Path

import cv2
import numpy as np
from fastapi import FastAPI, HTTPException, Request
from PIL import Image, ImageOps

HERE = Path(__file__).resolve().parent
SEG_MODEL = Path(os.environ.get("SEG_MODEL", HERE / "models" / "diwan_blla_combined_best.mlmodel"))
REC_MODEL = Path(os.environ.get("REC_MODEL", HERE / "models" / "diwan_ppocrv6_combined_best.safetensors"))
BASE_MODEL = Path(os.environ.get("BASE_MODEL", HERE / "models" / "ppocrv6_medium_base.safetensors"))
SAMPLE_LINES = 4
MAX_SIDE = int(os.environ.get("MAX_SIDE", "2500"))
BATCH_SIZE = int(os.environ.get("BATCH_SIZE", "8"))
MAX_BYTES = 15 * 1024 * 1024

app = FastAPI(title="Diwan reading service", docs_url=None, redoc_url=None)
_models: dict = {}
_lock = threading.Lock()          # one page at a time: the models use every CPU core anyway


# ---------------------------------------------------------------- models
def models():
    """Loaded once, on the first request (or at start-up, see below)."""
    if not _models:
        from kraken.lib import vgsl
        from kraken.tasks import RecognitionTaskModel

        _models["seg"] = vgsl.TorchVGSLModel.load_model(str(SEG_MODEL))
        _models["rec"] = RecognitionTaskModel.load_model(str(REC_MODEL))
        _models["base"] = RecognitionTaskModel.load_model(str(BASE_MODEL)) if BASE_MODEL.exists() else None
    return _models["seg"], _models["rec"]


def base_model():
    models()
    return _models["base"]


@app.on_event("startup")
def _warm_up():
    if os.environ.get("LOAD_ON_START", "1") == "1":
        models()


# ---------------------------------------------------------------- image
from khassida_lines import ink_mask, segment_khassida_page  # noqa: E402


def open_image(data: bytes) -> tuple[Image.Image, float]:
    """Upright RGB image, shrunk to MAX_SIDE; returns it and the factor to go back to the received pixels."""
    try:
        img = Image.open(io.BytesIO(data))
        img.load()
    except Exception:
        raise HTTPException(400, "not an image")
    img = ImageOps.exif_transpose(img).convert("RGB")
    scale = 1.0
    if max(img.size) > MAX_SIDE:
        scale = MAX_SIDE / max(img.size)
        img = img.resize((round(img.width * scale), round(img.height * scale)), Image.LANCZOS)
    return img, scale


def black_and_white(img: Image.Image) -> Image.Image:
    """Black ink on white paper. No longer used for reading (see the steps above); kept for tests."""
    bgr = cv2.cvtColor(np.asarray(img), cv2.COLOR_RGB2BGR)
    return Image.fromarray(255 - ink_mask(bgr)).convert("RGB")


# ---------------------------------------------------------------- reading
def kraken_lines(img: Image.Image) -> list[dict]:
    """Lines by Kraken's baseline model, fine-tuned on the diwan manuscripts."""
    from kraken import blla

    seg = blla.segment(img, text_direction="horizontal-rl", model=models()[0])
    return [{"boundary": l.boundary, "baseline": l.baseline}
            for l in seg.lines if l.boundary and l.baseline and len(l.baseline) > 1 and is_text_line(l.baseline)]


MIN_LINE_WIDTH = 10   # px


def is_text_line(baseline) -> bool:
    """Arabic lines run across the page. A baseline taller than it is wide (a frame rule or the
    margin taken for a line) gives no text, and reading it is very costly: the old model made five
    on an AHDQ page (ahdq_dmn_022), which took 84 s and 4.7 GB to read (measured 23 Dec)."""
    xs = [p[0] for p in baseline]
    ys = [p[1] for p in baseline]
    width, height = max(xs) - min(xs), max(ys) - min(ys)
    return width >= MIN_LINE_WIDTH and width > height


def booklet_lines(img: Image.Image) -> list[dict]:
    """Lines by the khassida booklet finder (coloured pages, decorated frames)."""
    bgr = cv2.cvtColor(np.asarray(img), cv2.COLOR_RGB2BGR)
    lines, _ink = segment_khassida_page(bgr)
    return [{"boundary": l["boundary"], "baseline": l["baseline"]} for l in lines if l.get("baseline")]


SEGMENTERS = {"booklet": booklet_lines, "manuscript": kraken_lines}


# ---------------------------------------------------------------- two columns
def column_rules(bgr: np.ndarray) -> list[tuple[int, int, int, int]]:
    """Vertical rules between the two hemistich columns: (x0, x1, y0, y1).
    Long, thin, upright strokes in the middle of the page; letters never stand that tall."""
    ink = ink_mask(bgr)
    h, w = ink.shape
    tall = cv2.morphologyEx(ink, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (1, max(15, int(0.08 * h)))))
    n, _, stats, _ = cv2.connectedComponentsWithStats(tall)
    rules = []
    for x, y, bw, bh, _area in stats[1:n]:
        if bh >= 0.2 * h and bw <= 0.03 * w and 0.3 * w <= x + bw / 2 <= 0.7 * w:
            rules.append((int(x), int(x + bw), int(y), int(y + bh)))
    return rules


def split_columns(img: Image.Image, lines: list[dict]) -> list[dict]:
    """A row crossing a column rule holds two hemistichs: it becomes two lines, the right one first
    (Arabic reading order). Measured 26 Dec on a Diwan 2 page (D02K04): the booklet finder gave whole
    rows, read perfectly, but each row could only be matched to one hemistich, so the left column was lost."""
    if not lines:
        return lines
    from shapely.geometry import LineString, Polygon, box

    bgr = cv2.cvtColor(np.asarray(img.convert("RGB")), cv2.COLOR_RGB2BGR)
    rules = column_rules(bgr)
    if not rules:
        return lines
    margin = 0.08 * img.width
    out = []
    for line in lines:
        xs = [p[0] for p in line["baseline"]]
        ymid = sum(p[1] for p in line["baseline"]) / len(line["baseline"])
        rule = next((r for r in rules if r[2] - 20 <= ymid <= r[3] + 20
                     and min(xs) < r[0] - margin and max(xs) > r[1] + margin), None)
        if rule is None:
            out.append(line)
            continue
        poly, base = Polygon(line["boundary"]).buffer(0), LineString(line["baseline"])
        halves = []
        for side in (box(rule[1], -1, img.width + 1, img.height + 1), box(-1, -1, rule[0], img.height + 1)):
            part, bl = poly.intersection(side), base.intersection(side)
            if part.is_empty or bl.is_empty:
                continue
            if part.geom_type != "Polygon":
                part = max(getattr(part, "geoms", [part]), key=lambda g: g.area)
            if bl.geom_type != "LineString":
                bl = max(getattr(bl, "geoms", [bl]), key=lambda g: g.length)
            if part.geom_type == "Polygon" and bl.geom_type == "LineString" and bl.length > 10:
                halves.append({"boundary": [[int(x), int(y)] for x, y in part.exterior.coords],
                               "baseline": [[int(x), int(y)] for x, y in bl.coords]})
        out.extend(halves if len(halves) == 2 else [line])
    return out


def recognize(page: Image.Image, lines: list[dict], model=None) -> list[dict]:
    """PP-OCRv6 on each line (the fine-tuned one unless another is given); text in reading order
    (bidi on), with the model's mean confidence."""
    from kraken.configs import RecognitionInferenceConfig
    from kraken.containers import BaselineLine, Segmentation

    if not lines:
        return []
    container = Segmentation(
        type="baselines", imagename="page.png", text_direction="horizontal-rl", script_detection=False,
        lines=[BaselineLine(id=f"l{i}", baseline=l["baseline"], boundary=l["boundary"]) for i, l in enumerate(lines)],
        regions={},
    )
    cfg = RecognitionInferenceConfig(accelerator="cpu", precision="32", batch_size=BATCH_SIZE,
                                     num_line_workers=0, bidi_reordering=True)
    out = []
    for line, r in zip(lines, (model or models()[1]).predict(im=page, segmentation=container, config=cfg)):
        conf = [float(c) for c in (getattr(r, "confidences", None) or [])]
        out.append({"polygon": line["boundary"], "baseline": line["baseline"],
                    "text": (r.prediction or "").strip(), "confidence": round(sum(conf) / len(conf), 3) if conf else 0.0})
    return out


def quality(lines: list[dict]) -> float:
    """How much was read with confidence: confidence x characters, summed over the lines.
    A line finder that fails gives fragments read with low confidence, so it scores low."""
    return sum(l["confidence"] * len(l["text"]) for l in lines)


def letters(text: str) -> tuple[int, int]:
    """(Latin letters, Arabic-script letters) in a text."""
    latin = sum(c.isalpha() and (c.isascii() or "\u00c0" <= c <= "\u024f") for c in text)
    arabic = sum("\u0600" <= c <= "\u06ff" or "\u0750" <= c <= "\u077f" or "\u08a0" <= c <= "\u08ff"
                 for c in text)
    return latin, arabic


def as_segmentation(read: list[dict]) -> list[dict]:
    """Lines read (polygon, baseline) back to lines to read (boundary, baseline)."""
    return [{"boundary": l["polygon"], "baseline": l["baseline"]} for l in read]


def is_latin_page(page: Image.Image, lines: list[dict]) -> bool:
    """The base model reads the widest lines; Latin if most of the letters it gives are Latin."""
    base = base_model()
    if base is None or not lines:
        return False
    width = lambda l: max(x for x, _ in l["baseline"]) - min(x for x, _ in l["baseline"])
    sample = sorted(lines, key=width, reverse=True)[:SAMPLE_LINES]
    latin, arabic = letters("".join(l["text"] for l in recognize(page, as_segmentation(sample), base)))
    return latin > arabic


def read_page(img: Image.Image, mode: str = "auto") -> tuple[str, str, list[dict]]:
    """mode: "booklet", "manuscript", or "auto" (both, keep the better reading).
    Returns the segmenter kept, the script ("arabic" or "latin") and the lines."""
    page = img.convert("RGB")
    tried = {}
    for name in (SEGMENTERS if mode == "auto" else [mode]):
        tried[name] = recognize(page, split_columns(img, SEGMENTERS[name](img)))
    best = max(tried, key=lambda n: quality(tried[n]))
    lines = tried[best]
    if is_latin_page(page, lines):
        # the base model writes accents apart (NFD: "e" + U+0301); joined here for display and search
        latin = recognize(page, as_segmentation(lines), base_model())
        return best, "latin", [{**l, "text": unicodedata.normalize("NFC", l["text"])} for l in latin]
    return best, "arabic", lines


# ---------------------------------------------------------------- HTTP
def _check_token(request: Request):
    token = os.environ.get("INFERENCE_TOKEN", "")
    given = request.headers.get("authorization", "")
    if not token or not hmac.compare_digest(given.encode(), f"Bearer {token}".encode()):
        raise HTTPException(401, "bad token")


@app.get("/health")
def health():
    return {"ok": True, "models_loaded": bool(_models), "seg": SEG_MODEL.name, "rec": REC_MODEL.name,
            "base": BASE_MODEL.name if BASE_MODEL.exists() else None}


@app.post("/read")
async def read(request: Request):
    _check_token(request)
    data = await request.body()
    if not data:
        raise HTTPException(400, "empty body")
    if len(data) > MAX_BYTES:
        raise HTTPException(413, "image too large")
    mode = request.query_params.get("mode", "auto")
    if mode not in ("auto", *SEGMENTERS):
        raise HTTPException(400, "mode must be auto, booklet or manuscript")
    img, scale = open_image(data)
    t = time.time()

    def work():
        with _lock:
            return read_page(img, mode)

    from starlette.concurrency import run_in_threadpool
    used, script, lines = await run_in_threadpool(work)
    back = 1.0 / scale
    pts = lambda ps: [[round(x * back), round(y * back)] for x, y in ps]
    return {
        "width": round(img.width * back), "height": round(img.height * back),
        "seconds": round(time.time() - t, 2), "segmenter": used, "script": script,
        "lines": [{"polygon": pts(l["polygon"]), "baseline": pts(l["baseline"]), "text": l["text"],
                   "confidence": l["confidence"]} for l in lines],
    }
