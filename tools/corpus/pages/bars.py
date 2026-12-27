"""Horizontal bars of a diwan page (the frames that close a poem and hold the next one's name)."""
import numpy as np, cv2, pymupdf, sys, json

PDF = r"C:/Users/Abdou Khadre Diarra/Documents/Documents/Documents/L3-TDSI/Mémoire/HTR OCR/corpus/diwans_source/diwan{}.pdf"

def render(pdf, n, width=1600):
    p = pdf[n - 1]
    x = p.get_pixmap(matrix=pymupdf.Matrix(width / p.rect.width, width / p.rect.width))
    return np.frombuffer(x.samples, np.uint8).reshape(x.h, x.w, x.n)[:, :, :3].copy()

def bars(img):
    """y-bands (y0, y1) of long horizontal rules inside the text frame, top and bottom frame edges left out."""
    g = cv2.cvtColor(img, cv2.COLOR_RGB2GRAY)
    ink = (g < 110).astype(np.uint8)
    h, w = ink.shape
    long = cv2.morphologyEx(ink, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (int(w * 0.35), 1)))
    rows = long.sum(1) > w * 0.35
    bands, y = [], 0
    while y < h:
        if rows[y]:
            y0 = y
            while y < h and rows[y]:
                y += 1
            bands.append((y0, y))
        y += 1
    # join rules closer than 12 px (a thick or double rule)
    merged = []
    for b in bands:
        if merged and b[0] - merged[-1][1] <= 12:
            merged[-1] = (merged[-1][0], b[1])
        else:
            merged.append(b)
    if len(merged) >= 2:
        merged = merged[1:-1]          # the frame's top and bottom edges
    else:
        merged = []
    return merged

if __name__ == "__main__":
    d, n = int(sys.argv[1]), int(sys.argv[2])
    pdf = pymupdf.open(PDF.format(d))
    img = render(pdf, n)
    bs = bars(img)
    print(n, img.shape, bs)
    out = img.copy()
    for y0, y1 in bs:
        cv2.rectangle(out, (0, y0), (out.shape[1] - 1, y1), (255, 0, 0), 4)
    cv2.imwrite(sys.argv[3], cv2.cvtColor(cv2.resize(out, None, fx=0.4, fy=0.4), cv2.COLOR_RGB2BGR))
