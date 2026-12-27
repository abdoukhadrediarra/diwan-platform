"""Inner horizontal rules of a framed diwan page (the frame's top and bottom edges left out)."""
import numpy as np, cv2, sys, pymupdf
from bars import render, PDF

def rules(img):
    g = cv2.cvtColor(img, cv2.COLOR_RGB2GRAY)
    ink = (g < 120).astype(np.uint8)
    h, w = ink.shape
    tall = cv2.dilate(ink, cv2.getStructuringElement(cv2.MORPH_RECT, (1, 5)))
    rule = cv2.morphologyEx(tall, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (int(w * 0.1), 1)))
    c = rule.sum(1) / w
    peaks = []
    for y in range(1, h - 1):
        if c[y] >= 0.25 and c[y] >= c[y - 1] and c[y] >= c[y + 1]:
            if peaks and y - peaks[-1][0] <= 14:
                if c[y] > peaks[-1][1]: peaks[-1] = (y, c[y])
            else:
                peaks.append((y, c[y]))
    if len(peaks) < 2:
        return []
    frame = max(peaks[0][1], peaks[-1][1])          # the frame's top and bottom edges: the full width
    if frame < 0.5:
        return []                                   # no frame found
    top, bottom = peaks[0][0], peaks[-1][0]
    return [int(y) for y, v in peaks[1:-1] if v >= 0.45 * frame and top + 30 < y < bottom - 30]

if __name__ == "__main__":
    pdf = pymupdf.open(PDF.format(int(sys.argv[1])))
    for n in map(int, sys.argv[2:]):
        print(n, rules(render(pdf, n)))
