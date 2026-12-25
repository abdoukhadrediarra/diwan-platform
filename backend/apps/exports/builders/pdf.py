"""
apps/exports/builders/pdf.py

Builds the PDF of one poem with WeasyPrint (HTML + CSS -> PDF). WeasyPrint uses HarfBuzz, so the
Arabic letters join and the harakat stack correctly — unlike a conversion through LibreOffice.

Two versions of a poem can be produced:
    script "classic"   Amiri letterforms (the default)
    script "wolofal"   the Wolofal font, for readers of the Wolof writing style
and the Latin transcription can be printed under each line.
"""
import re
from pathlib import Path

from django.conf import settings
from django.template.loader import render_to_string

NON_JOINING = "\u0627\u0623\u0625\u0622\u0671\u062F\u0630\u0631\u0632\u0648\u0624\u0629\u0621"
INITIAL = re.compile("^([\u0621-\u064A][\u064B-\u065F\u0670]*)([\\s\\S]*)$")

SCRIPTS = {
    "classic": {"family": "Amiri", "text_size": 15, "title_size": 17},
    "wolofal": {"family": "Wolofal", "text_size": 19, "title_size": 21},
}


def split_initial(sadr: str):
    """First letter of a sadr, kept joined to its word by a zero-width joiner when it connects."""
    match = INITIAL.match(sadr)
    if not match:
        return "", sadr
    letter, rest = match.group(1), match.group(2)
    joins = letter[0] not in NON_JOINING and re.match("^[\u0621-\u064A]", rest)
    joiner = "\u200D" if joins else ""
    return letter + joiner, joiner + rest


def fonts_url() -> str:
    return (Path(settings.BASE_DIR) / "apps" / "exports" / "static" / "exports" / "fonts").as_uri()


def split_acrostic_spans(text: str, spans: list[str]) -> list[dict]:
    """Splits text around each of spans, so only those exact parts can be coloured red — the
    untouched prose around them (and the paragraph's own text) is never touched or reordered."""
    segments, rest = [], text
    for span in spans:
        index = rest.find(span)
        if index == -1:
            continue  # not found in what's left (shouldn't happen): leave it as plain text
        if index > 0:
            segments.append({"text": rest[:index], "hl": False})
        segments.append({"text": span, "hl": True})
        rest = rest[index + len(span):]
    if rest:
        segments.append({"text": rest, "hl": False})
    return segments or [{"text": text, "hl": False}]


# width of the line of abyat on the page (templates/exports/poem.html): A5 (148 mm) minus the
# 16 mm side margins and the 8 mm bayt number
ABYAT_WIDTH_MM = 148 - 2 * 16 - 8


def wolofal_style(text: str, size_pt: float, hemistichs: int) -> str:
    """Inline style for a hemistich in Wolofal: a narrower width of the font before a smaller size."""
    from .wolofal_fit import fit

    try:
        family, size = fit(text, size_pt, ABYAT_WIDTH_MM / max(1, hemistichs))
    except ImportError:
        return ""
    style = "" if family == "Wolofal" else f'font-family: "{family}", "Wolofal";'
    if size < size_pt:
        style += f" font-size: {size}pt;"
    return style.strip()


def poem_context(poem, script: str = "classic", transcription: bool = False) -> dict:
    style = SCRIPTS.get(script, SCRIPTS["classic"])
    sections, current = [], None
    for line in poem.lines.all():
        if current is None or current["section"] != line.section:
            current = {"section": line.section, "lines": []}
            sections.append(current)

        latin = ""
        if transcription:
            parts = next((t.parts for t in line.transcriptions.all() if t.style == "local"), [])
            latin = "   |   ".join(parts)

        if line.kind == "bayt":
            parts = []
            for index, hemistich in enumerate(line.hemistichs):
                fit_style = (wolofal_style(hemistich, style["text_size"], len(line.hemistichs))
                             if script == "wolofal" else "")
                if index == 0 and poem.is_acrostic:
                    initial, rest = split_initial(hemistich)
                    parts.append({"initial": initial, "rest": rest, "text": hemistich, "style": fit_style})
                else:
                    parts.append({"initial": "", "rest": "", "text": hemistich, "style": fit_style})
            current["lines"].append({"is_bayt": True, "bayt_number": line.bayt_number,
                                     "parts": parts, "transcription": latin})
        else:
            text = " ".join(line.hemistichs)
            segments = split_acrostic_spans(text, line.acrostic_spans) if line.acrostic_spans else None
            current["lines"].append({"is_bayt": False, "kind": line.kind,
                                     "text": text, "segments": segments, "transcription": latin})

    return {
        "poem": poem,
        "sections": sections,
        "fonts": fonts_url(),
        "font_family": style["family"],
        "text_size": style["text_size"],
        "title_size": style["title_size"],
        "footer": getattr(settings, "EXPORT_FOOTER",
                          "Diwan — les khassaïdes de Cheikh Ahmadou Bamba"),
    }


def build_poem_pdf(poem, script: str = "classic", transcription: bool = False) -> bytes:
    """The poem as PDF bytes."""
    from weasyprint import HTML          # imported here: the API works even without WeasyPrint

    html = render_to_string("exports/poem.html", poem_context(poem, script, transcription))
    return HTML(string=html, base_url=str(settings.BASE_DIR)).write_pdf()


def build_poem_printable_html(poem, script: str = "classic", transcription: bool = False) -> str:
    """Printable HTML fallback served to browsers when WeasyPrint is unavailable."""
    ctx = poem_context(poem, script, transcription)
    # a folder, so not static(): online the manifest only knows files; WhiteNoise also serves the plain names
    ctx["fonts"] = settings.STATIC_URL.rstrip("/") + "/exports/fonts"
    ctx["browser_print"] = True
    return render_to_string("exports/poem.html", ctx)


def poem_filename(poem, script: str = "classic", transcription: bool = False) -> str:
    suffix = "" if script == "classic" else f"-{script}"
    suffix += "-transcription" if transcription else ""
    return f"{poem.code}{suffix}.pdf"
