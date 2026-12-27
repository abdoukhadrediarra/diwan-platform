"""Full-width bands of a two-column diwan page: where the rule between the columns stops (a name box, prose)."""
import numpy as np, cv2, sys
from bars import render, PDF
import pymupdf

def bands(img, min_h=25):
    g = cv2.cvtColor(img, cv2.COLOR_RGB2GRAY)
    ink = (g < 120).astype(np.uint8)
    h, w = ink.shape
    vert = cv2.morphologyEx(ink, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (1, 50)))
    n, lab, st, _ = cv2.connectedComponentsWithStats(vert, 8)
    frame, divider = [], np.zeros(h, bool)
    for i in range(1, n):
        x, y, bw, bh, _ = st[i]
        cx = x + bw / 2
        if bw > 0.03 * w:
            continue
        if (cx < 0.25 * w or cx > 0.75 * w) and bh > 0.3 * h:
            frame.append((y, y + bh))
        elif 0.4 * w < cx < 0.6 * w and bh > 40:
            divider[y:y + bh] = True
    if not frame or not divider.any():
        return None, []                     # no frame or no two columns: a page of prose, or another layout
    top, bottom = min(f[0] for f in frame), max(f[1] for f in frame)
    # a real band is closed by a horizontal rule across the frame (the scan's faint or broken column rule
    # also leaves gaps): ink across at least 70 % of the width, a few pixels of tilt allowed
    tall = cv2.dilate(ink, cv2.getStructuringElement(cv2.MORPH_RECT, (1, 5)))   # a little tilt allowed
    rule = cv2.morphologyEx(tall, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (int(w * 0.25), 1)))
    cover = rule.sum(1) / w
    def ruled(y):
        lo, hi = max(0, y - 18), min(h, y + 19)
        return cover[lo:hi].max() >= 0.55 if hi > lo else False
    out, y = [], top + 8
    while y < bottom - 8:
        if not divider[y]:
            y0 = y
            while y < bottom - 8 and not divider[y]:
                y += 1
            if y - y0 >= min_h:
                out.append((y0, y))
        y += 1
    joined = []                              # letters near the middle (alifs) split one band in pieces
    for b in out:
        if joined and b[0] - joined[-1][1] < 90:
            joined[-1] = (joined[-1][0], b[1])
        else:
            joined.append(b)
    return (top, bottom), [b for b in joined if ruled(b[0]) or ruled(b[1])]

if __name__ == "__main__":
    d = int(sys.argv[1]); pdf = pymupdf.open(PDF.format(d))
    for n in map(int, sys.argv[2:]):
        img = render(pdf, n)
        fr, bs = bands(img)
        print(n, fr, bs)
        out = img.copy()
        for y0, y1 in bs:
            cv2.rectangle(out, (20, y0), (out.shape[1] - 20, y1), (255, 0, 0), 6)
        cv2.imwrite(f"bands_{n}.png", cv2.cvtColor(cv2.resize(out, None, fx=0.35, fy=0.35), cv2.COLOR_RGB2BGR))
