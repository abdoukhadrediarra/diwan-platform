"""
Check the reading service before (or after) deploying it, and make a report to look at.

    # before deploying: starts the reader here, as the host would, with the models in models/
    python check_reader.py --data "<...>/HTR OCR/corpus/combined_dataset" --out "<report folder>" --compare-old

    # after deploying: the same pages, sent to the deployed service (Azure Container Apps)
    #   ($env:INFERENCE_TOKEN set in your own terminal, never written in a file)
    python check_reader.py --data "<...>/combined_dataset" --out "<report folder>" --url https://diwan-reader.<env>.germanywestcentral.azurecontainerapps.io

What it checks:
  1. the service: /health names the models, a request without the token or with a wrong one is
     refused (401), an empty body, a file that is not an image and an unknown mode are refused
     (400), and a JPEG taken sideways (EXIF rotation) gets its lines in the pixels it was sent in;
  2. the reading, on held-out pages of the combined dataset (never seen in training): pages of
     Diwan 1, khassida booklets, two booklets of books never seen at all, and each AHDQ style;
     and four of them changed to look like phone photos (tilted, shadow, blur, JPEG);
     for each true line, the read line closest to it ("line match", rapidfuzz partial ratio,
     weighted by characters) and the share of the page's words found;
  3. with --compare-old (local only): the same pages through the setup used before 23-24 Dec
     (old line finder, old reading model, page made black and white first);
  4. which model files go into the Docker image (.dockerignore).

--report-only rebuilds the report from the saved results, reading nothing.
Writes <out>/reader_check.html (pages with the lines found, true text against what was read)
and <out>/reader_check.json. The pages are research data: keep --out outside this repository.
"""
from __future__ import annotations

import argparse
import base64
import fnmatch
import hashlib
import html
import io
import json
import os
import secrets
import subprocess
import sys
import threading
import time
import unicodedata
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
from collections import Counter
from datetime import datetime
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw
from rapidfuzz import fuzz

HERE = Path(__file__).resolve().parent
NEW = {"SEG_MODEL": "diwan_blla_combined_best.mlmodel", "REC_MODEL": "diwan_ppocrv6_combined_best.safetensors"}
OLD = {"SEG_MODEL": "diwan_blla_clean_best.mlmodel", "REC_MODEL": "diwan_ppocrv6_best.safetensors"}

# held-out pages: the first test page of each group (split.json), in this order
GROUPS = [("test", "d1_", 3), ("test", "kh_Nourou", 1), ("test", "kh_Mafatihul", 1), ("test", "kh_Taysirul", 1),
          ("test_unseen", "kh_Radiitu", 1), ("test_unseen", "kh_Ashinu", 1),
          ("test", "ahdq_dmn", 1), ("test", "ahdq_sbi", 1), ("test", "ahdq_sas", 1), ("test", "ahdq_sdc", 1),
          ("test", "ahdq_sal", 1), ("test", "ahdq_sfm", 1)]
PHOTO_LIKE = ["d1_", "kh_Nourou", "kh_Radiitu", "ahdq_sdc"]   # the first chosen page of these groups

# the setup used before 23-24 Dec: lines read on the page made black and white
OLD_SERVER = r'''
import sys, uvicorn, app
def read_page(img, mode="auto"):
    page = app.black_and_white(img)
    tried = {n: app.recognize(page, app.SEGMENTERS[n](img)) for n in (app.SEGMENTERS if mode == "auto" else [mode])}
    best = max(tried, key=lambda n: app.quality(tried[n]))
    return best, "arabic", tried[best]
app.read_page = read_page
uvicorn.run(app.app, host="127.0.0.1", port=int(sys.argv[1]), log_level="warning")
'''

norm = lambda s: " ".join(unicodedata.normalize("NFC", s).split())


# ---------------------------------------------------------------- data
def pick_pages(data: Path) -> list[str]:
    split = json.loads((data / "split.json").read_text(encoding="utf-8"))
    pages = []
    for part, prefix, n in GROUPS:
        pages += [p for p in split[part] if p.startswith(prefix)][:n]
    return pages


def image_path(data: Path, page: str) -> Path:
    for ext in (".png", ".jpg", ".jpeg"):
        if (data / (page + ext)).exists():
            return data / (page + ext)
    raise FileNotFoundError(page)


def true_lines(data: Path, page: str) -> list[str]:
    root = ET.parse(data / (page + ".xml")).getroot()
    out = []
    for tl in root.iter():
        if tl.tag.endswith("TextLine"):
            u = [e.text for e in tl.iter() if e.tag.endswith("Unicode") and e.text]
            if u and norm(u[-1]):
                out.append(norm(u[-1]))
    return out


def photo_like(png: bytes, seed: int) -> bytes:
    """A scan made to look like a phone photo: on a table, tilted in perspective, a shadow, a little blur, JPEG."""
    rng = np.random.default_rng(seed)
    img = cv2.imdecode(np.frombuffer(png, np.uint8), cv2.IMREAD_COLOR)
    h, w = img.shape[:2]
    m = int(0.08 * max(h, w))
    canvas = np.full((h + 2 * m, w + 2 * m, 3), (96, 110, 120), np.uint8)          # a wooden table
    j = lambda: rng.uniform(-0.035, 0.035) * max(h, w)
    src = np.float32([[0, 0], [w, 0], [w, h], [0, h]])
    dst = np.float32([[m + j(), m + j()], [m + w + j(), m + j()], [m + w + j(), m + h + j()], [m + j(), m + h + j()]])
    warped = cv2.warpPerspective(img, cv2.getPerspectiveTransform(src, dst), canvas.shape[1::-1],
                                 dst=canvas, borderMode=cv2.BORDER_TRANSPARENT)
    rot = cv2.getRotationMatrix2D((canvas.shape[1] / 2, canvas.shape[0] / 2), rng.uniform(-3, 3), 1.0)
    warped = cv2.warpAffine(warped, rot, canvas.shape[1::-1], borderValue=(96, 110, 120))
    gx = np.linspace(0.72, 1.05, warped.shape[1])[None, :, None]                   # light from one side
    gy = np.linspace(1.0, 0.88, warped.shape[0])[:, None, None]
    warped = np.clip(warped * gx * gy, 0, 255).astype(np.uint8)
    warped = cv2.GaussianBlur(warped, (3, 3), 0.8)
    ok, jpg = cv2.imencode(".jpg", warped, [cv2.IMWRITE_JPEG_QUALITY, 72])
    return jpg.tobytes()


def sideways_jpeg(png: bytes) -> tuple[bytes, tuple[int, int]]:
    """The page stored lying on its side, with an EXIF tag saying to turn it upright (as phones do)."""
    im = Image.open(io.BytesIO(png)).convert("RGB")
    im.thumbnail((1200, 1200))
    lying = im.transpose(Image.Transpose.ROTATE_90)          # stored turned left...
    exif = Image.Exif()
    exif[0x0112] = 6                                          # ...and tagged "turn 90 degrees right"
    buf = io.BytesIO()
    lying.save(buf, "JPEG", quality=85, exif=exif)
    return buf.getvalue(), im.size


# ---------------------------------------------------------------- service
class Reader:
    """A reader running here (as the host runs it), or the deployed one at a URL."""

    def __init__(self, url: str | None, token: str, env_models: dict | None = None, old: bool = False, port: int = 8790):
        self.token, self.proc, self.peak_mb = token, None, 0.0
        if url:
            self.url = url.rstrip("/")
            return
        self.url = f"http://127.0.0.1:{port}"
        env = dict(os.environ, INFERENCE_TOKEN=token, PYTHONUTF8="1", PYTHONIOENCODING="utf-8")
        env.update({k: str(HERE / "models" / v) for k, v in env_models.items()})
        cmd = ([sys.executable, "-c", OLD_SERVER, str(port)] if old else
               [sys.executable, "-m", "uvicorn", "app:app", "--host", "127.0.0.1", "--port", str(port), "--log-level", "warning"])
        self.proc = subprocess.Popen(cmd, cwd=HERE, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        threading.Thread(target=self._watch_memory, daemon=True).start()
        t = time.time()
        while True:
            try:
                self.get("/health")
                break
            except Exception:
                if self.proc.poll() is not None:
                    raise SystemExit("the reader stopped:\n" + self.proc.stderr.read().decode("utf-8", "replace")[-3000:])
                if time.time() - t > 600:
                    raise SystemExit("the reader did not start in 10 minutes")
                time.sleep(1)

    def _watch_memory(self):
        import psutil
        p = psutil.Process(self.proc.pid)
        while self.proc.poll() is None:
            try:
                rss = p.memory_info().rss + sum(c.memory_info().rss for c in p.children(recursive=True))
                self.peak_mb = max(self.peak_mb, rss / 2**20)
            except Exception:
                pass
            time.sleep(0.25)

    def get(self, path: str) -> dict:
        return json.load(urllib.request.urlopen(self.url + path, timeout=30))

    def post(self, path: str, body: bytes, token: str | None = "default", timeout: int = 900) -> tuple[int, dict | str]:
        headers = {"Content-Type": "application/octet-stream"}
        if token:
            headers["Authorization"] = f"Bearer {self.token if token == 'default' else token}"
        req = urllib.request.Request(self.url + path, data=body, method="POST", headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as r:
                return r.status, json.load(r)
        except urllib.error.HTTPError as e:
            try:                      # a refusal may close the connection before its message is read
                detail = e.read().decode("utf-8", "replace")
            except OSError:
                detail = ""
            return e.code, detail

    def stop(self):
        if self.proc:
            self.proc.kill()
            self.proc.wait()


def service_checks(reader: Reader, sample_png: bytes, expect: dict | None) -> list[dict]:
    checks = []

    def check(name, ok, detail=""):
        checks.append({"name": name, "ok": bool(ok), "detail": str(detail)})
        print(f"  {'PASS' if ok else 'FAIL'}  {name}  {detail}", flush=True)

    h = reader.get("/health")
    check("/health answers", h.get("ok") is True, h)
    if expect:
        check("/health names the new line finder", h.get("seg") == expect["SEG_MODEL"], h.get("seg"))
        check("/health names the new reading model", h.get("rec") == expect["REC_MODEL"], h.get("rec"))
    small = Image.open(io.BytesIO(sample_png)).convert("RGB")
    small.thumbnail((600, 600))
    buf = io.BytesIO()
    small.save(buf, "PNG")
    s, _ = reader.post("/read", buf.getvalue(), token=None)
    check("no token -> 401", s == 401, s)
    s, _ = reader.post("/read", buf.getvalue(), token="not-the-token")
    check("wrong token -> 401", s == 401, s)
    s, _ = reader.post("/read", b"")
    check("empty body -> 400", s == 400, s)
    s, _ = reader.post("/read", b"this is not an image")
    check("not an image -> 400", s == 400, s)
    s, _ = reader.post("/read?mode=nonsense", buf.getvalue())
    check("unknown mode -> 400", s == 400, s)
    jpg, (w, h_) = sideways_jpeg(sample_png)
    s, r = reader.post("/read?mode=manuscript", jpg)
    ok = s == 200 and r["width"] == w and r["height"] == h_ and len(r["lines"]) > 0
    check("sideways phone JPEG: turned upright, lines in its pixels", ok,
          f"status {s}, size {(r['width'], r['height']) if s == 200 else '-'} (upright {w}x{h_}), "
          f"{len(r['lines']) if s == 200 else 0} lines")
    return checks


# ---------------------------------------------------------------- scoring
def score(truth: list[str], read: list[str]) -> dict:
    chars = sum(len(t) for t in truth)
    pairs = []
    for t in truth:
        best = max(((fuzz.partial_ratio(t, r), r) for r in read), default=(0.0, ""))
        pairs.append({"truth": t, "read": best[1], "match": round(best[0], 1)})
    gw, rw = Counter(" ".join(truth).split()), Counter(" ".join(read).split())
    return {"line_match": round(sum(len(p["truth"]) * p["match"] for p in pairs) / max(1, chars), 1),
            "words_found": round(100 * sum((gw & rw).values()) / max(1, sum(gw.values())), 1),
            "chars": chars, "words": sum(gw.values()), "found": sum((gw & rw).values()), "pairs": pairs}


def read_all(reader: Reader, items: list[dict], label: str) -> dict:
    out = {}
    for it in items:
        t = time.time()
        s, r = reader.post("/read?mode=auto", it["body"])
        if s != 200:
            print(f"  {it['name']:34s} ERROR {s}: {str(r)[:200]}", flush=True)
            out[it["name"]] = {"error": f"{s}: {str(r)[:300]}"}
            continue
        read = [norm(l["text"]) for l in r["lines"]]
        sc = score(it["truth"], read)
        sc.update(seconds=round(time.time() - t, 1), segmenter=r["segmenter"], width=r["width"], height=r["height"],
                  lines=[{"polygon": l["polygon"], "confidence": l["confidence"], "text": norm(l["text"])} for l in r["lines"]])
        out[it["name"]] = sc
        print(f"  [{label}] {it['name']:34s} {r['segmenter']:10s} {len(read):3d} lines  line match {sc['line_match']:5.1f} %"
              f"  words {sc['words_found']:5.1f} %  {sc['seconds']:5.1f} s", flush=True)
    return out


def totals(res: dict, names: list[str]) -> dict:
    ok = [res[n] for n in names if n in res and "error" not in res[n]]
    c, w = sum(r["chars"] for r in ok), sum(r["words"] for r in ok)
    return {"pages": len(ok), "errors": len(names) - len(ok),
            "line_match": round(sum(r["chars"] * r["line_match"] for r in ok) / max(1, c), 1),
            "words_found": round(100 * sum(r["found"] for r in ok) / max(1, w), 1),
            "seconds_max": max((r["seconds"] for r in ok), default=0),
            "seconds_mean": round(sum(r["seconds"] for r in ok) / max(1, len(ok)), 1)}


def upload_list() -> list[dict]:
    pats = [l.strip() for l in (HERE / ".dockerignore").read_text(encoding="utf-8").splitlines()
            if l.strip() and not l.startswith("#")]
    out = []
    for f in sorted((HERE / "models").iterdir()):
        rel = f"models/{f.name}"
        skipped = any(fnmatch.fnmatch(rel, p) or fnmatch.fnmatch(f.name, p) for p in pats)
        out.append({"file": f.name, "mb": round(f.stat().st_size / 2**20, 1), "uploaded": not skipped,
                    "sha256": hashlib.sha256(f.read_bytes()).hexdigest()[:16]})
    return out


# ---------------------------------------------------------------- report
def thumb(body: bytes, lines: list[dict] | None, width: int = 520) -> str:
    im = Image.open(io.BytesIO(body))
    from PIL import ImageOps
    im = ImageOps.exif_transpose(im).convert("RGB")
    k = width / im.width
    im = im.resize((width, round(im.height * k)))
    if lines:
        d = ImageDraw.Draw(im, "RGBA")
        for l in lines:
            c = l["confidence"]
            col = (22, 140, 80) if c >= 0.9 else (200, 130, 0) if c >= 0.75 else (200, 40, 40)
            pts = [(x * k, y * k) for x, y in l["polygon"]]
            if len(pts) > 2:
                d.polygon(pts, fill=col + (40,), outline=col + (230,))
    buf = io.BytesIO()
    im.save(buf, "JPEG", quality=70)
    return "data:image/jpeg;base64," + base64.b64encode(buf.getvalue()).decode()


def marked(read: str, truth: str) -> str:
    """The read line, with the words that are not in the true line marked. The booklet finder reads a
    whole bayt where the true lines are half-bayts: only the part of the read line that lines up with
    the true line is judged; the rest (the other half) is shown greyed."""
    if not read:
        return '<span class="other">(nothing read here)</span>'
    al = fuzz.partial_ratio_alignment(truth, read)
    start = read.rfind(" ", 0, al.dest_start) + 1
    end = al.dest_end if al.dest_end >= len(read) or read[al.dest_end - 1:al.dest_end + 1].find(" ") >= 0 else read.find(" ", al.dest_end)
    end = len(read) if end < 0 else end
    tw = Counter(truth.split())
    out = []
    for w in read[start:end].split():
        if tw[w] > 0:
            tw[w] -= 1
            out.append(html.escape(w))
        else:
            out.append(f'<span class="miss">{html.escape(w)}</span>')
    grey = lambda s: f'<span class="other">{html.escape(s.strip())}</span>' if s.strip() else ""
    return " ".join(x for x in (grey(read[:start]), " ".join(out), grey(read[end:])) if x)


CSS = """
:root{--bg:#faf8f4;--fg:#1d1d1b;--mut:#6b675f;--line:#e2ddd3;--good:#168c50;--warn:#c88200;--bad:#c82828;--card:#fff}
@media (prefers-color-scheme:dark){:root{--bg:#171614;--fg:#ece8e0;--mut:#a39e94;--line:#33302b;--card:#201f1c}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif}
main{max-width:1180px;margin:0 auto;padding:28px 20px 80px}h1{font-size:26px;margin:0 0 4px}h2{font-size:19px;margin:36px 0 10px}
.sub{color:var(--mut);margin:0 0 22px}.tiles{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:12px}
.tile{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:12px 14px}.tile b{display:block;font-size:24px}
.tile span{color:var(--mut);font-size:13px}.was{color:var(--mut);font-size:13px}
table{border-collapse:collapse;width:100%;background:var(--card);border:1px solid var(--line);border-radius:10px;overflow:hidden}
th,td{padding:7px 10px;border-bottom:1px solid var(--line);text-align:left;vertical-align:top}th{font-size:13px;color:var(--mut);font-weight:600}
td.n{text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}.ok{color:var(--good);font-weight:600}.no{color:var(--bad);font-weight:600}
details{background:var(--card);border:1px solid var(--line);border-radius:10px;margin:10px 0}summary{cursor:pointer;padding:12px 14px;font-weight:600}
summary small{font-weight:400;color:var(--mut);margin-left:8px}.page{display:grid;grid-template-columns:520px 1fr;gap:16px;padding:0 14px 14px}
@media (max-width:900px){.page{grid-template-columns:1fr}.page img{width:100%}}
.page img{border:1px solid var(--line);border-radius:6px;max-width:100%}
.ar{font-family:"Amiri","Scheherazade New","Traditional Arabic","Arabic Typesetting",serif;font-size:19px;line-height:1.9;direction:rtl;text-align:right}
.miss{background:rgba(200,40,40,.16);border-bottom:2px solid var(--bad)}.other{color:var(--mut);opacity:.55;font-size:.85em}.pct{font-size:12px;color:var(--mut);white-space:nowrap}
.lines td{border-bottom:1px solid var(--line)}.lines td.lab{font-size:12px;color:var(--mut);width:56px}
.key span{display:inline-block;width:12px;height:12px;border-radius:3px;margin:0 4px -1px 10px}
"""


def pct(v):
    return f"{v:.1f} %"


def build_report(out: Path, meta: dict, items: list[dict], new: dict, old: dict | None, checks: list[dict], uploads: list[dict]):
    scans = [it["name"] for it in items if not it["photo"]]
    photos = [it["name"] for it in items if it["photo"]]
    tn, tp = totals(new, scans), totals(new, photos)
    to, tpo = (totals(old, scans), totals(old, photos)) if old else (None, None)
    was = lambda t, k: f'<div class="was">before: {pct(t[k])}</div>' if t else ""
    passed = sum(c["ok"] for c in checks)
    h = [f"<!DOCTYPE html><html lang='en'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'>"
         f"<title>Reader check {meta['date']}</title><style>{CSS}</style></head><body><main>",
         f"<h1>Reader check before deploying</h1><p class='sub'>{html.escape(meta['where'])} · {meta['date']} · "
         f"line finder <b>{html.escape(meta['seg'])}</b>, reading model <b>{html.escape(meta['rec'])}</b></p>",
         "<div class='tiles'>",
         f"<div class='tile'><span>Scanned pages, line match</span><b>{pct(tn['line_match'])}</b>{was(to, 'line_match')}</div>",
         f"<div class='tile'><span>Scanned pages, words found</span><b>{pct(tn['words_found'])}</b>{was(to, 'words_found')}</div>",
         f"<div class='tile'><span>Photo-like pages, words found</span><b>{pct(tp['words_found'])}</b>{was(tpo, 'words_found')}</div>",
         f"<div class='tile'><span>Service checks passed</span><b>{passed} / {len(checks)}</b></div>",
         f"<div class='tile'><span>Slowest page</span><b>{tn['seconds_max'] if tn['seconds_max'] >= tp['seconds_max'] else tp['seconds_max']:.0f} s</b>"
         f"<div class='was'>limit on Azure: 240 s</div></div>"]
    if meta.get("peak_mb"):
        h.append(f"<div class='tile'><span>Memory, highest</span><b>{meta['peak_mb'] / 1024:.2f} GB</b><div class='was'>Azure: 4 GiB</div></div>")
    h.append("</div>")
    h.append("<p class='sub' style='margin-top:14px'><b>Line match</b>: for each true line, how close the nearest read line is "
             "(characters, weighted by length). <b>Words found</b>: share of the page's words read exactly, with all their vowels. "
             "Pages are from the held-out test sets; none was used in training.</p>")

    h.append("<h2>Service checks</h2><table><tr><th>Check</th><th>Result</th><th>Detail</th></tr>")
    for c in checks:
        h.append(f"<tr><td>{html.escape(c['name'])}</td><td class='{'ok' if c['ok'] else 'no'}'>{'pass' if c['ok'] else 'FAIL'}</td>"
                 f"<td>{html.escape(c['detail'][:160])}</td></tr>")
    h.append("</table>")

    if uploads:
        h.append("<h2>Model files in the Docker image</h2><table><tr><th>File</th><th>Size</th><th>Uploaded</th><th>sha256 (start)</th></tr>")
        for u in uploads:
            h.append(f"<tr><td>{u['file']}</td><td class='n'>{u['mb']} MB</td><td class='{'ok' if u['uploaded'] else ''}'>"
                     f"{'yes' if u['uploaded'] else 'no (.dockerignore)'}</td><td><code>{u['sha256']}</code></td></tr>")
        h.append("</table>")

    h.append("<h2>Page by page</h2><table><tr><th>Page</th><th>Kept</th><th class='n'>Line match</th><th class='n'>Words found</th>"
             + ("<th class='n'>Before: line match</th><th class='n'>Before: words</th>" if old else "") + "<th class='n'>Seconds</th></tr>")
    for it in items:
        r, o = new.get(it["name"], {}), (old or {}).get(it["name"], {})
        if "error" in r:
            h.append(f"<tr><td>{it['name']}</td><td colspan='6' class='no'>{html.escape(r['error'])}</td></tr>")
            continue
        h.append(f"<tr><td>{it['name']}</td><td>{r['segmenter']}</td><td class='n'>{pct(r['line_match'])}</td><td class='n'>{pct(r['words_found'])}</td>"
                 + (f"<td class='n'>{pct(o['line_match']) if 'line_match' in o else '-'}</td><td class='n'>{pct(o['words_found']) if 'words_found' in o else '-'}</td>" if old else "")
                 + f"<td class='n'>{r['seconds']}</td></tr>")
    h.append(f"<tr><th>All scanned pages</th><th></th><th class='n'>{pct(tn['line_match'])}</th><th class='n'>{pct(tn['words_found'])}</th>"
             + (f"<th class='n'>{pct(to['line_match'])}</th><th class='n'>{pct(to['words_found'])}</th>" if old else "") + "<th></th></tr>")
    h.append(f"<tr><th>All photo-like pages</th><th></th><th class='n'>{pct(tp['line_match'])}</th><th class='n'>{pct(tp['words_found'])}</th>"
             + (f"<th class='n'>{pct(tpo['line_match'])}</th><th class='n'>{pct(tpo['words_found'])}</th>" if old else "") + "<th></th></tr></table>")

    h.append("<h2>What was read</h2><p class='sub key'>Lines found, by the model's confidence:"
             "<span style='background:#168c50'></span>0.9 and more<span style='background:#c88200'></span>0.75–0.9"
             "<span style='background:#c82828'></span>less. In the text, <span class='miss' style='width:auto;height:auto;margin:0'>marked words</span> "
             "are not in the true line (a wrong letter or vowel); <span class='other' style='width:auto;height:auto;margin:0'>greyed words</span> "
             "were read on the same line but belong to the other half of the bayt (the booklet line finder reads whole bayts).</p>")
    for it in items:
        r, o = new.get(it["name"], {}), (old or {}).get(it["name"], {})
        if "error" in r:
            continue
        h.append(f"<details><summary>{it['name']}<small>{it['what']} · line match {pct(r['line_match'])} · words {pct(r['words_found'])}"
                 + (f" · before {pct(o['words_found'])}" if 'words_found' in o else "") + "</small></summary><div class='page'>"
                 f"<div><img loading='lazy' src='{thumb(it['body'], r['lines'])}' alt='{it['name']}'></div><div><table class='lines'>")
        opairs = o.get("pairs", [])
        for i, p in enumerate(r["pairs"]):
            h.append(f"<tr><td class='lab'>true</td><td class='ar'>{html.escape(p['truth'])}</td><td></td></tr>"
                     f"<tr><td class='lab'>read</td><td class='ar'>{marked(p['read'], p['truth'])}</td><td class='pct'>{p['match']:.0f} %</td></tr>")
            if i < len(opairs):
                op = opairs[i]
                h.append(f"<tr><td class='lab'>before</td><td class='ar' style='opacity:.7'>{marked(op['read'], op['truth'])}</td>"
                         f"<td class='pct'>{op['match']:.0f} %</td></tr>")
        h.append("</table></div></div></details>")
    h.append("</main></body></html>")
    (out / "reader_check.html").write_text("".join(h), encoding="utf-8")


# ---------------------------------------------------------------- main
def main():
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--data", required=True, type=Path, help="the combined dataset folder (split.json, pages, PAGE XML)")
    ap.add_argument("--out", required=True, type=Path, help="where to write the report (outside this repository)")
    ap.add_argument("--url", help="check the deployed service at this address instead of starting one here")
    ap.add_argument("--compare-old", action="store_true", help="also read the pages with the setup used before 23-24 Dec")
    ap.add_argument("--pages", type=int, default=0, help="only the first N pages (a quick run)")
    ap.add_argument("--report-only", action="store_true", help="rebuild the report from <out>/reader_check.json, reading nothing")
    a = ap.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    if a.url and a.compare_old:
        raise SystemExit("--compare-old starts the old setup here: use it without --url")
    token = os.environ.get("INFERENCE_TOKEN", "") if a.url else secrets.token_urlsafe(24)
    if a.url and not token:
        raise SystemExit("set INFERENCE_TOKEN in this terminal first (the same as on the deployed reader)")

    pages = pick_pages(a.data)[: a.pages or None]
    items = []
    for p in pages:
        body = image_path(a.data, p).read_bytes()
        what = ("Diwan 1" if p.startswith("d1_") else "AHDQ" if p.startswith("ahdq") else "khassida booklet")
        if p.startswith(("kh_Radiitu", "kh_Ashinu")):
            what += ", a book never seen in training"
        items.append({"name": p, "body": body, "truth": true_lines(a.data, p), "photo": False, "what": what + ", scan"})
    for i, prefix in enumerate(PHOTO_LIKE):
        src = next((it for it in items if it["name"].startswith(prefix) and not it["photo"]), None)
        if src:
            items.append({"name": src["name"] + " (photo-like)", "body": photo_like(src["body"], seed=i), "truth": src["truth"],
                          "photo": True, "what": src["what"].replace(", scan", "") + ", made to look like a phone photo"})
    if a.report_only:
        saved = json.loads((a.out / "reader_check.json").read_text(encoding="utf-8"))
        names = set(saved["pages_new"])
        items = [it for it in items if it["name"] in names]
        build_report(a.out, saved["meta"], items, saved["pages_new"], saved["pages_old"], saved["checks"], saved["uploads"])
        print(f"report: {a.out / 'reader_check.html'}")
        return
    print(f"{len(items)} pages ({sum(not i['photo'] for i in items)} scans, {sum(i['photo'] for i in items)} photo-like)", flush=True)

    print("\nNew setup" + (f" at {a.url}" if a.url else " (started here, as on the host)"), flush=True)
    reader = Reader(a.url, token, NEW)
    try:
        h = reader.get("/health")
        checks = service_checks(reader, items[0]["body"], NEW)
        new = read_all(reader, items, "new")
        peak = reader.peak_mb
    finally:
        reader.stop()

    old = None
    if a.compare_old:
        print("\nSetup used before 23-24 Dec (old models, black-and-white page)", flush=True)
        reader = Reader(None, token, OLD, old=True, port=8791)
        try:
            old = read_all(reader, items, "old")
        finally:
            reader.stop()

    meta = {"date": datetime.now().strftime("%d %b %Y %H:%M"), "where": f"deployed service {a.url}" if a.url else "reader started on this computer",
            "seg": h.get("seg", "?"), "rec": h.get("rec", "?"), "peak_mb": round(peak) if not a.url else None}
    uploads = [] if a.url else upload_list()
    build_report(a.out, meta, items, new, old, checks, uploads)
    scans = [i["name"] for i in items if not i["photo"]]
    photos = [i["name"] for i in items if i["photo"]]
    summary = {"meta": meta, "checks": checks, "uploads": uploads,
               "new": {"scans": totals(new, scans), "photo_like": totals(new, photos)},
               "old": {"scans": totals(old, scans), "photo_like": totals(old, photos)} if old else None}
    (a.out / "reader_check.json").write_text(json.dumps({**summary, "pages_new": new, "pages_old": old},
                                                        ensure_ascii=False), encoding="utf-8")
    print("\nSUMMARY " + json.dumps(summary, ensure_ascii=False), flush=True)
    print(f"report: {a.out / 'reader_check.html'}", flush=True)
    failed = [c["name"] for c in checks if not c["ok"]]
    if failed or any("error" in v for v in new.values()):
        print("NOT READY: " + ", ".join(failed or ["some pages gave an error"]), flush=True)
        sys.exit(1)
    print("READY: every service check passed and every page was read", flush=True)


if __name__ == "__main__":
    main()
