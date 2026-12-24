"""
apps/exports/builders/wolofal_fit.py

The PDF engine (WeasyPrint) cannot measure a line and then change it, as the website does, so the
width of a hemistich in Wolofal is estimated here from the font itself: each letter takes the advance
of its positional form (isolated, initial, medial, final, from the font's init/medi/fina tables),
vowel marks take no width. The v8 widths are the same design narrowed by a fixed factor, so one
estimate gives the width in all five. The estimate is calibrated against the browser
(see docs/wolofal-v8.md): it ignores the contextual short endings and ligatures.

Rule, as on the website: a hemistich too long for its column moves to a narrower width of the font
(144, 160, 176, 192) before its letters get smaller.
"""
from functools import lru_cache
from pathlib import Path

FONTS_DIR = Path(__file__).resolve().parent.parent / "static" / "exports" / "fonts"

# family name in the PDF template -> how much narrower than the normal width (wolofal-128)
WIDTHS = [("Wolofal", 1.0), ("Wolofal 144", 0.89), ("Wolofal 160", 0.80), ("Wolofal 176", 0.73), ("Wolofal 192", 0.67)]

# letters that do not join to the next letter
RIGHT_JOINING = set("اأإآٱدذرزوؤةۀء")
# Measured on 300 hemistichs against the browser (Wolofal 128, same features as the site, 23 Dec 2026):
# estimate / real width = 0.99 median, 0.88 at the 5th percentile, 1.08 at the 95th. Too narrow an
# estimate makes a line run over its column, so the estimate is raised until only ~5% are under.
SAFETY = 1.17


@lru_cache(maxsize=1)
def _font_tables():
    from fontTools.ttLib import TTFont

    font = TTFont(str(FONTS_DIR / "wolofal-128.ttf"))
    cmap = font.getBestCmap()
    hmtx = font["hmtx"].metrics
    marks = {g for g, c in font["GDEF"].table.GlyphClassDef.classDefs.items() if c == 3} if "GDEF" in font else set()
    forms = {"init": {}, "medi": {}, "fina": {}}
    gsub = font["GSUB"].table
    for record in gsub.FeatureList.FeatureRecord:
        if record.FeatureTag in forms:
            for index in record.Feature.LookupListIndex:
                lookup = gsub.LookupList.Lookup[index]
                for sub in lookup.SubTable:
                    if lookup.LookupType == 7:
                        sub = sub.ExtSubTable
                    if hasattr(sub, "mapping"):
                        forms[record.FeatureTag].update(sub.mapping)
    return cmap, hmtx, marks, forms, font["head"].unitsPerEm


def _is_arabic_letter(ch: str) -> bool:
    return "\u0620" <= ch <= "\u064A" or "\u066E" <= ch <= "\u06D3"


def width_em(text: str) -> float:
    """Estimated width of `text` in Wolofal (normal width), in em."""
    cmap, hmtx, marks, forms, upm = _font_tables()
    glyphs = [(ch, cmap.get(ord(ch))) for ch in text]
    letters = [i for i, (ch, g) in enumerate(glyphs) if g and g not in marks and _is_arabic_letter(ch)]
    joins_next = {}
    for a, b in zip(letters, letters[1:]):
        # two letters join when nothing but marks lies between them and the first joins forward
        between = glyphs[a + 1:b]
        joins_next[a] = (glyphs[a][0] not in RIGHT_JOINING and all(g in marks for _, g in between if g))
    total = 0
    previous_joins = False
    for i, (ch, g) in enumerate(glyphs):
        if not g:
            continue
        if g in marks:
            continue
        if i in joins_next or i in letters:
            nxt = joins_next.get(i, False)
            form = ("medi" if nxt else "fina") if previous_joins else ("init" if nxt else None)
            g = forms[form].get(g, g) if form else g
            previous_joins = nxt
        else:
            previous_joins = False
        total += hmtx.get(g, (0, 0))[0]
    return total / upm * SAFETY


def fit(text: str, size_pt: float, column_mm: float, min_pt: float = 10.0) -> tuple[str, float]:
    """(family, size in pt) for one hemistich: the first width of the font that fits the column,
    else the narrowest width made smaller (never below min_pt)."""
    column_pt = column_mm / 25.4 * 72
    em = width_em(text)
    for family, factor in WIDTHS:
        if em * factor * size_pt <= column_pt:
            return family, size_pt
    narrowest = WIDTHS[-1][1]
    return WIDTHS[-1][0], max(min_pt, round(column_pt / (em * narrowest), 1))
