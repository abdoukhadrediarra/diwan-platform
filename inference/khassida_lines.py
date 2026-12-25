"""
Line finder for printed / calligraphed khassida booklets (coloured pages, decorated frames).

Copied unchanged from the dataset tools of the project (HTR OCR/corpus: khassida_builder.py and
kraken_gt_aligner.py, 2026-12), so that this service does not depend on them. On booklet pages it
finds the lines far better than Kraken's model, which was fine-tuned on the diwan manuscripts.
"""
from __future__ import annotations

import cv2
import numpy as np

try:
    from shapely.geometry import Polygon as ShapelyPolygon
    HAS_SHAPELY = True
except ImportError:  # pragma: no cover
    ShapelyPolygon = None
    HAS_SHAPELY = False

def ink_mask(bgr: np.ndarray) -> np.ndarray:
    """Text ink (255) on any paper colour, for black and coloured inks alike."""
    lab = cv2.cvtColor(bgr, cv2.COLOR_BGR2LAB).astype(np.float32)
    h, w = lab.shape[:2]
    small = cv2.resize(lab, (w // 4, h // 4), interpolation=cv2.INTER_AREA)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (int(0.02 * w) | 1, int(0.02 * w) | 1))
    bg_l = cv2.morphologyEx(small[:, :, 0], cv2.MORPH_CLOSE, k)
    bg_a = cv2.medianBlur(small[:, :, 1].astype(np.uint8), 31).astype(np.float32)
    bg_b = cv2.medianBlur(small[:, :, 2].astype(np.uint8), 31).astype(np.float32)
    bg = [cv2.resize(c, (w, h), interpolation=cv2.INTER_LINEAR) for c in (bg_l, bg_a, bg_b)]
    score = np.maximum(bg[0] - lab[:, :, 0], 0) + 0.6 * np.hypot(lab[:, :, 1] - bg[1], lab[:, :, 2] - bg[2])
    score = cv2.GaussianBlur(score, (0, 0), 1.0)
    s8 = np.clip(score * 2.0, 0, 255).astype(np.uint8)
    t, _ = cv2.threshold(s8, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
    _, ink = cv2.threshold(s8, max(float(t), 40.0), 255, cv2.THRESH_BINARY)
    return ink


def khassida_text_box(ink: np.ndarray) -> tuple[int, int, int, int]:
    """Inner edge of a ruled frame; rules must be long, so joined text strokes never qualify."""
    h, w = ink.shape
    hor = cv2.morphologyEx(
        cv2.dilate(ink, cv2.getStructuringElement(cv2.MORPH_RECT, (1, 9))),
        cv2.MORPH_OPEN,
        cv2.getStructuringElement(cv2.MORPH_RECT, (int(0.45 * w), 1)),
    )
    ver = cv2.morphologyEx(
        cv2.dilate(ink, cv2.getStructuringElement(cv2.MORPH_RECT, (9, 1))),
        cv2.MORPH_OPEN,
        cv2.getStructuringElement(cv2.MORPH_RECT, (1, int(0.35 * h))),
    )
    hy = np.where((hor > 0).sum(axis=1) > 0.50 * w)[0]
    vx = np.where((ver > 0).sum(axis=0) > 0.40 * h)[0]
    top = [y for y in hy if y < 0.25 * h]
    bot = [y for y in hy if y > 0.75 * h]
    lef = [x for x in vx if x < 0.25 * w]
    rig = [x for x in vx if x > 0.75 * w]
    y0 = max(top) + 3 if top else int(0.02 * h)
    y1 = min(bot) - 3 if bot else int(0.98 * h)
    x0 = max(lef) + 3 if lef else int(0.02 * w)
    x1 = min(rig) - 3 if rig else int(0.98 * w)
    return x0, y0, x1, y1


def segment_khassida_page(bgr: np.ndarray) -> tuple[list[dict], np.ndarray]:
    h, w = bgr.shape[:2]
    ink = ink_mask(bgr)
    x0, y0, x1, y1 = khassida_text_box(ink)
    if x1 - x0 < 0.4 * w or y1 - y0 < 0.4 * h:
        x0, y0, x1, y1 = int(0.02 * w), int(0.02 * h), int(0.98 * w), int(0.98 * h)
    crop = ink[y0:y1, x0:x1].copy()
    ch, cw = crop.shape
    rules = cv2.morphologyEx(
        cv2.dilate(crop, cv2.getStructuringElement(cv2.MORPH_RECT, (1, 7))),
        cv2.MORPH_OPEN,
        cv2.getStructuringElement(cv2.MORPH_RECT, (int(0.15 * cw), 1)),
    )
    rules |= cv2.morphologyEx(
        cv2.dilate(crop, cv2.getStructuringElement(cv2.MORPH_RECT, (7, 1))),
        cv2.MORPH_OPEN,
        cv2.getStructuringElement(cv2.MORPH_RECT, (1, int(0.10 * ch))),
    )
    edge = np.zeros_like(rules)
    my, mx = max(4, int(0.05 * ch)), max(4, int(0.05 * cw))
    edge[:my, :] = 255
    edge[-my:, :] = 255
    edge[:, :mx] = 255
    edge[:, -mx:] = 255
    n_r, lbl_r, st_r, _ = cv2.connectedComponentsWithStats(rules, connectivity=8)
    for rid in range(1, n_r):
        rx, ry, rw, rh, _a = st_r[rid]
        if not edge[ry : ry + rh, rx : rx + rw][lbl_r[ry : ry + rh, rx : rx + rw] == rid].any():
            rules[lbl_r == rid] = 0
    crop[cv2.dilate(rules, np.ones((3, 3), np.uint8)) > 0] = 0
    # Frame pieces cut by the crop's side edges (braided / floral borders).
    n_c, lbl_c, st_c, _ = cv2.connectedComponentsWithStats(crop, connectivity=8)
    for cid in range(1, n_c):
        cx, cy, cww, chh, _a = st_c[cid]
        touches = cx <= 1 or cx + cww >= cw - 1 or cy <= 1 or cy + chh >= ch - 1
        if touches and min(cww, chh) < 0.5 * min(cw, ch):
            crop[lbl_c == cid] = 0
        # Broken or dotted rule pieces hugging the frame.
        elif (cx < 0.03 * cw or cx + cww > 0.97 * cw) and cww < 0.02 * cw and chh > 3 * cww:
            crop[lbl_c == cid] = 0
        elif (cy < 0.03 * ch or cy + chh > 0.97 * ch) and chh < 0.02 * ch and cww > 3 * chh:
            crop[lbl_c == cid] = 0

    prof = (crop > 0).sum(axis=1).astype(np.float64)
    prof -= prof.mean()
    ac = np.correlate(prof, prof, mode="full")[prof.size - 1 :]
    lo, hi = int(0.025 * ch), min(int(0.20 * ch), ac.size - 2)
    seg = ac[lo:hi]
    peaks = [i for i in range(1, seg.size - 1) if seg[i] >= seg[i - 1] and seg[i] > seg[i + 1] and seg[i] > 0]
    if not peaks:
        return [], ink
    best = max(peaks, key=lambda i: seg[i])
    # Prefer the fundamental: an earlier peak nearly as strong at about half the lag.
    for i in peaks:
        if i < best and abs((lo + i) * 2 - (lo + best)) <= 0.15 * (lo + best) and seg[i] >= 0.6 * seg[best]:
            best = i
            break
    pitch = float(lo + best)

    # Ornaments far bigger than any letter; small border pieces hugging the frame.
    n_c, lbl_c, st_c, _ = cv2.connectedComponentsWithStats(crop, connectivity=8)
    for cid in range(1, n_c):
        cx, cy, cww, chh, _a = st_c[cid]
        near_side = cx < 0.025 * cw or cx + cww > 0.975 * cw
        if near_side and max(cww, chh) < 0.45 * pitch:
            crop[lbl_c == cid] = 0
            continue
        if cww > 2.5 * pitch and chh > 2.5 * pitch:
            if cww < 0.7 * cw and chh < 0.5 * ch:
                crop[cy : cy + chh, cx : cx + cww] = 0
            else:  # frame-like outline around the text: drop only its own pixels
                crop[lbl_c == cid] = 0

    lines = _segment_rows_on_text_mask(
        crop,
        [],
        pitch0=pitch,
        heavy_area=0.023 * pitch * pitch,
        heavy_dim=0.23 * pitch,
        min_row_px=0.08 * pitch * pitch,
        min_blk_px=max(20, int(0.01 * pitch * pitch)),
        offset=(x0, y0),
    )
    return lines, ink


def _segment_rows_on_text_mask(
    text: np.ndarray,
    raw_kraken_lines: list[dict],
    pitch0: float,
    heavy_area: float,
    heavy_dim: float,
    min_row_px: float,
    min_blk_px: int,
    offset: tuple[int, int] = (0, 0),
) -> list[dict]:
    """
    Row segmenter shared by `sdc` and `sfm`, on a binary text mask (255 = text ink).
    `offset` is added to every output point (the mask may be a crop of the page).
    """
    h, w = text.shape
    n_c, lbl_c, st_c, cen_c = cv2.connectedComponentsWithStats(text, connectivity=8)
    heavy = np.zeros(n_c, dtype=bool)
    heavy[1:] = (st_c[1:, 4] >= heavy_area) & (np.maximum(st_c[1:, 2], st_c[1:, 3]) >= heavy_dim)
    ys, xs = np.where(heavy[lbl_c])
    if ys.size < 500:
        return raw_kraken_lines
    mid_x = 0.5 * w
    step = max(1, ys.size // 400000)
    ys_s, xs_s = ys[::step], xs[::step]

    def row_profile(slope: float, yy: np.ndarray, xx: np.ndarray) -> np.ndarray:
        pos = np.round(yy - slope * (xx - mid_x)).astype(int) + h
        return np.bincount(np.clip(pos, 0, 3 * h - 1), minlength=3 * h).astype(np.float64)

    # 1. Text tilt: the angle that makes rows sharpest.
    slopes = np.linspace(-0.09, 0.09, 91)
    page_slope = float(max(slopes, key=lambda s: float(np.sum(row_profile(float(s), ys_s, xs_s) ** 2))))

    # 2. Rows = peaks of the tilt-corrected ink profile.
    prof = row_profile(page_slope, ys, xs)
    k_sm = int(0.20 * pitch0) | 1
    prof = np.convolve(prof, np.hanning(k_sm + 2)[1:-1] / np.hanning(k_sm + 2).sum(), mode="same")

    def find_rows(min_gap: float) -> list[int]:
        cand = np.where((prof[1:-1] >= prof[:-2]) & (prof[1:-1] > prof[2:]))[0] + 1
        strong = float(np.percentile(prof[cand], 90)) if cand.size else 0.0
        rows: list[int] = []
        for r in sorted(cand, key=lambda q: -prof[q]):
            if prof[r] >= 0.13 * strong and all(abs(r - q) >= min_gap for q in rows):
                rows.append(int(r))
        return sorted(rows)

    rows = find_rows(0.62 * pitch0)
    if len(rows) < 3:
        return raw_kraken_lines
    pitch = float(np.median(np.diff(rows)))
    rows = find_rows(0.60 * pitch)

    # 3. One smooth baseline per row, following its own tilt and bend.
    flat_y = ys - page_slope * (xs - mid_x) + h
    n_blk = 10
    baselines: list[tuple[np.ndarray, int, int]] = []
    for r in rows:
        near = np.abs(flat_y - r) <= 0.48 * pitch
        rx, ry = xs[near], flat_y[near]
        if rx.size < min_row_px:
            continue
        x0, x1 = int(np.percentile(rx, 0.3)), int(np.percentile(rx, 99.7))
        if x1 - x0 < 0.12 * w:
            continue
        bx, by, bw = [], [], []
        for e0, e1 in zip(np.linspace(x0, x1, n_blk + 1)[:-1], np.linspace(x0, x1, n_blk + 1)[1:]):
            # Wider window than the block, so a single tall or deep letter cannot pull the fit.
            sel = (rx >= e0 - 0.06 * w) & (rx <= e1 + 0.06 * w)
            if np.count_nonzero(sel) < min_blk_px:
                continue
            p = np.bincount((ry[sel] - r + pitch).astype(int), minlength=int(2 * pitch) + 2).astype(float)
            p = np.convolve(p, np.ones(int(0.14 * pitch) | 1), mode="same")
            off = np.arange(p.size) - pitch
            p *= np.exp(-0.5 * (off / (0.30 * pitch)) ** 2)
            bx.append(0.5 * (e0 + e1))
            by.append(r + off[int(np.argmax(p))])
            bw.append(float(p.max()))
        if len(bx) >= 4 and x1 - x0 > 0.45 * w:
            bxa, bya = np.array(bx), np.array(by)
            ok = np.ones(len(bx), dtype=bool)
            for _ in range(3):
                coef = np.polyfit(bxa[ok] - mid_x, bya[ok], 2 if ok.sum() >= 6 else 1)
                res = np.abs(np.polyval(coef, bxa - mid_x) - bya)
                new_ok = res <= max(0.07 * pitch, 2.0 * float(np.median(res)))
                if new_ok.sum() < 4 or np.array_equal(new_ok, ok):
                    break
                ok = new_ok
        else:
            coef = np.array([0.0, float(r)])
        coef = np.concatenate([np.zeros(3 - len(coef)), coef])
        coef[1] += page_slope
        coef[2] += 0.06 * pitch - h
        baselines.append((coef, x0, x1))
    if len(baselines) < 2:
        return raw_kraken_lines

    def base_y(i: int, x):
        return np.polyval(baselines[i][0], np.asarray(x, dtype=np.float64) - mid_x)

    # A real row holds many separate letter groups centred on it. Rows made only of the
    # long tails of the row above, or of border / page-number strips, hold almost none.
    heavy_ids = np.where(heavy)[0]
    centred = np.zeros(len(baselines), dtype=int)
    for cid in heavy_ids:
        mx, my = cen_c[cid]
        offs = [my - float(base_y(i, mx)) for i in range(len(baselines))]
        i = int(np.argmin([abs(o + 0.15 * pitch) for o in offs]))
        if -0.55 * pitch <= offs[i] <= 0.25 * pitch:
            centred[i] += 1
    min_groups = max(3, int(0.25 * float(np.median(centred))))
    rows_kept = [(b, int(n)) for b, n in zip(baselines, centred) if n >= min_groups]

    def mid_y(b) -> float:
        return float(np.mean(np.polyval(b[0], np.linspace(b[1], b[2], 9) - mid_x)))

    # Two rows closer than about half a line are one row (very large letters) or a row
    # plus the tails hanging under it: keep the one with more letter groups.
    merged: list[tuple[np.ndarray, int]] = []
    for item in sorted(rows_kept, key=lambda it: mid_y(it[0])):
        if merged and mid_y(item[0]) - mid_y(merged[-1][0]) < 0.55 * pitch:
            if item[1] > merged[-1][1]:
                merged[-1] = item
        else:
            merged.append(item)
    # A first/last row far from all the others is scan-edge debris (dark page edges).
    while len(merged) > 2 and mid_y(merged[1][0]) - mid_y(merged[0][0]) > 1.9 * pitch:
        merged.pop(0)
    while len(merged) > 2 and mid_y(merged[-1][0]) - mid_y(merged[-2][0]) > 1.9 * pitch:
        merged.pop()
    baselines = [b for b, _ in merged]
    if len(baselines) < 2:
        return raw_kraken_lines

    n_r = len(baselines)
    row_ink = [np.zeros((h, w), dtype=np.uint8) for _ in range(n_r)]

    # 4a. Large strokes: whole to the row they sit on; split only if they join two rows.
    for cid in np.where(heavy)[0]:
        cx, cy, cw, ch, _ = st_c[cid]
        comp = lbl_c[cy : cy + ch, cx : cx + cw] == cid
        py, px = np.where(comp)
        py, px = py + cy, px + cx
        dist = np.stack([py - base_y(i, px) for i in range(n_r)])
        core = ((dist > -0.30 * pitch) & (dist < 0.10 * pitch)).sum(axis=1)
        best = int(np.argmax(core)) if core.max() > 0 else int(np.argmin(np.abs(dist + 0.12 * pitch).mean(axis=1)))
        if core.max() == 0 and np.abs(dist[best] + 0.12 * pitch).mean() > 0.9 * pitch:
            continue
        others = [i for i in range(n_r) if i != best and core[i] >= min(0.30 * core[best], 0.05 * pitch * pitch)]
        if others:
            cand = np.array(sorted([best] + others))
            owner = cand[np.argmin(np.abs(dist[cand] + 0.14 * pitch), axis=0)]
            for i in cand:
                row_ink[i][py[owner == i], px[owner == i]] = 255
        else:
            row_ink[best][py, px] = 255

    # 4b. Dots and vowel signs: to the row whose letters are closest.
    far = [cv2.distanceTransform(cv2.bitwise_not(m), cv2.DIST_L2, 3) for m in row_ink]
    for cid in np.where(~heavy)[0]:
        if cid == 0:
            continue
        mx, my = cen_c[cid]
        ix, iy = int(mx), int(my)
        best, best_cost = -1, 1e9
        for i in range(n_r):
            d_mid = abs(my - float(base_y(i, mx)) + 0.14 * pitch)
            if d_mid > 0.85 * pitch:
                continue
            cost = float(far[i][iy, ix]) + 0.45 * d_mid
            if cost < best_cost:
                best, best_cost = i, cost
        if best >= 0 and best_cost <= 0.75 * pitch:
            cx, cy, cw, ch, _ = st_c[cid]
            row_ink[best][cy : cy + ch, cx : cx + cw][lbl_c[cy : cy + ch, cx : cx + cw] == cid] = 255

    # 5. Trace each row's own ink; thin stems tie dots to the baseline so nothing is lost.
    lines: list[dict] = []
    pad = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 11))
    for i in range(n_r):
        n_m, lbl_m, st_m, cen_m = cv2.connectedComponentsWithStats(row_ink[i], connectivity=8)
        if n_m < 2:
            continue
        x_ink = np.where(row_ink[i].any(axis=0))[0]
        x0, x1 = int(x_ink[0]), int(x_ink[-1])
        bl_x = np.linspace(max(0, x0 - 6), min(w - 1, x1 + 6), 9)
        base = [(int(round(x)), int(np.clip(round(float(base_y(i, x))), 0, h - 1))) for x in bl_x]
        m = cv2.dilate(row_ink[i], pad)
        cv2.polylines(m, [np.array(base, np.int32)], False, 255, thickness=max(14, int(0.16 * pitch)))
        for cid in range(1, n_m):
            mx, my = cen_m[cid]
            cv2.line(m, (int(mx), int(my)), (int(mx), int(base_y(i, mx))), 255, 9)
        m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (21, 15)))
        cs, _ = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        big = max(cs, key=cv2.contourArea)
        poly = [(int(p[0][0]), int(p[0][1])) for p in cv2.approxPolyDP(big, 3.0, True)]
        fallback = _synthesize_polygon_from_baseline(
            base, img_width=w, img_height=h, above_px=int(0.50 * pitch), below_px=int(0.30 * pitch)
        )
        poly_ok = _ensure_valid_simple_polygon(poly, big, fallback)
        ox, oy = offset
        lines.append(
            _make_line_dict([(x + ox, y + oy) for x, y in base], [(x + ox, y + oy) for x, y in poly_ok])
        )
    lines.sort(key=lambda ln: ln["mean_y"])
    return lines


def _ensure_valid_simple_polygon(
    pts: list[tuple[int, int]],
    contour_arr: np.ndarray,
    fallback_poly: list[tuple[int, int]],
) -> list[tuple[int, int]]:
    if len(pts) < 4:
        return fallback_poly
    if len(set(pts)) != len(pts):
        hull = cv2.convexHull(contour_arr)
        pts = [(int(p[0][0]), int(p[0][1])) for p in hull]
        if len(pts) < 4 or len(set(pts)) != len(pts):
            return fallback_poly

    if HAS_SHAPELY and ShapelyPolygon is not None:
        try:
            sp = ShapelyPolygon(pts)
            if not sp.is_valid or not sp.is_simple or sp.area <= 1.0:
                repaired = sp.buffer(0)
                if repaired.geom_type == "MultiPolygon" and len(repaired.geoms) > 0:
                    repaired = max(repaired.geoms, key=lambda g: g.area)
                if repaired.geom_type == "Polygon" and repaired.is_valid and repaired.area > 1.0:
                    ext_coords = list(repaired.exterior.coords)[:-1]
                    rep_pts = [(int(round(x)), int(round(y))) for x, y in ext_coords]
                    dedup_pts: list[tuple[int, int]] = []
                    for pt in rep_pts:
                        if not dedup_pts or dedup_pts[-1] != pt:
                            dedup_pts.append(pt)
                    if len(dedup_pts) > 1 and dedup_pts[0] == dedup_pts[-1]:
                        dedup_pts.pop()
                    sp2 = ShapelyPolygon(dedup_pts) if len(dedup_pts) >= 4 else None
                    if sp2 is not None and sp2.is_valid and sp2.is_simple and len(set(dedup_pts)) == len(dedup_pts):
                        return dedup_pts
                hull = cv2.convexHull(contour_arr)
                hull_pts = [(int(p[0][0]), int(p[0][1])) for p in hull]
                return hull_pts if len(hull_pts) >= 4 else fallback_poly
        except Exception:
            hull = cv2.convexHull(contour_arr)
            hull_pts = [(int(p[0][0]), int(p[0][1])) for p in hull]
            return hull_pts if len(hull_pts) >= 4 else fallback_poly

    return pts


def _make_line_dict(
    baseline: list[tuple[int, int]],
    boundary: list[tuple[int, int]],
) -> dict:
    pts = np.array(boundary, dtype=np.int32)
    base_pts = np.array(baseline, dtype=np.int32)
    return {
        "baseline": baseline,
        "boundary": boundary,
        "bbox": (
            int(pts[:, 0].min()),
            int(pts[:, 1].min()),
            int(pts[:, 0].max()),
            int(pts[:, 1].max()),
        ),
        "mean_y": float(base_pts[:, 1].mean()),
        "mean_x": float(base_pts[:, 0].mean()),
    }


def _synthesize_polygon_from_baseline(
    baseline: list[tuple[int, int]],
    img_width: int,
    img_height: int,
    above_px: int = 34,
    below_px: int = 20,
    x_pad: int = 0,
) -> list[tuple[int, int]]:
    pts = sorted(baseline, key=lambda p: p[0])
    if len(pts) == 1:
        x, y = pts[0]
        pts = [(max(0, x - 20), y), (min(img_width - 1, x + 20), y)]
    elif x_pad > 0:
        lx, ly = pts[0]
        rx, ry = pts[-1]
        pts = (
            [(max(0, lx - x_pad), ly)]
            + pts
            + [(min(img_width - 1, rx + x_pad), ry)]
        )

    top_edge = [
        (max(0, min(img_width - 1, int(x))), max(0, int(y - above_px)))
        for x, y in pts
    ]
    bot_edge = [
        (max(0, min(img_width - 1, int(x))), min(img_height - 1, int(y + below_px)))
        for x, y in reversed(pts)
    ]
    return top_edge + bot_edge

