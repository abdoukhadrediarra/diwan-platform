"""Diwan 7 pages -> rows in reading order (bayt rows from the two columns, full-width lines), each matched to
its paragraph of the review text; and the full-width bands of every page placed in the text."""
import json, sys, os, collections, pickle
import numpy as np, pymupdf
from bars import render, PDF
from bands import bands
from rules import rules
sys.path.insert(0, r"C:/Users/Abdou Khadre Diarra/Documents/Documents/Documents/Github/Diwan/diwan-platform/tools/corpus")
import segment_diwan as S

PAGES = r"C:/Users/Abdou Khadre Diarra/Documents/Documents/Documents/L3-TDSI/Mémoire/HTR OCR/corpus/tashkeel/work/d{}/pages.jsonl"
REVIEW = os.path.expanduser(r"~/Documents/Documents/Documents/L3-TDSI/Mémoire/HTR OCR/corpus/diwans_source/diwan{}_final_review.docx")

def merge(bs, gap=90):
    out = []
    for b in bs:
        if out and b[0] - out[-1][1] < gap:
            out[-1] = (out[-1][0], b[1])
        else:
            out.append(tuple(map(int, b)))
    return out

def page_rows(page, img_w, bs):
    """Rows of one page in reading order: ('bayt', y, text) from a right+left pair, ('full', y, text)."""
    cx = img_w / 2
    items = []
    for l in page["lines"]:
        xs = [q[0] for q in l["poly"]]; ys = [q[1] for q in l["poly"]]
        x0, x1, y = min(xs), max(xs), (min(ys) + max(ys)) / 2
        inband = any(b0 - 10 <= y <= b1 + 10 for b0, b1 in bs)
        if inband or (x0 < cx - 0.05 * img_w and x1 > cx + 0.05 * img_w):
            items.append(("full", y, l["read"], None))
        else:
            items.append(("col", y, l["read"], "R" if (x0 + x1) / 2 > cx else "L"))
    full = [i for i in items if i[0] == "full"]
    R = sorted([i for i in items if i[3] == "R"], key=lambda i: i[1])
    L = sorted([i for i in items if i[3] == "L"], key=lambda i: i[1])
    rows, used = [], set()
    for r in R:
        best = min(((abs(l[1] - r[1]), k) for k, l in enumerate(L) if k not in used), default=None)
        if best and best[0] < 60:
            used.add(best[1]); rows.append(("bayt", r[1], r[2] + " | " + L[best[1]][2]))
        else:
            rows.append(("half", r[1], r[2]))
    rows += [("half", l[1], l[2]) for k, l in enumerate(L) if k not in used]
    rows += [("full", f[1], f[2]) for f in full]
    rows.sort(key=lambda r: r[1])
    return rows

if __name__ == "__main__":
    d = int(sys.argv[1])
    pdf = pymupdf.open(PDF.format(d))
    pages = [json.loads(l) for l in open(PAGES.format(d), encoding="utf-8")]
    allrows = []          # (page, kind, y, text, band index on page or None)
    bandlist = []
    rulelist = []
    for p in pages:
        img = render(pdf, p["page"])
        for y in rules(img):
            rulelist.append((p["page"], y))
        fr, bs = bands(img)
        bs = merge(bs)
        for bi, b in enumerate(bs):
            bandlist.append((p["page"], b))
        for kind, y, text in page_rows(p, img.shape[1], bs):
            bi = next((k for k, (b0, b1) in enumerate(bs) if b0 - 10 <= y <= b1 + 10), None)
            allrows.append((p["page"], kind, y, text, bi))
    pickle.dump({"rows": allrows, "bands": bandlist, "rules": rulelist}, open(f"rows{d}.pkl", "wb"))
    c = collections.Counter(r[1] for r in allrows)
    print("rows", len(allrows), dict(c), "bands", len(bandlist), "pages with bands", len({b[0] for b in bandlist}))
