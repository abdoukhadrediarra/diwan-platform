"""
apps/corpus/image_search.py

Search by photo, around the matching (image_match.py): prepare the photo, ask the reading
service what is written on it, and build the answer for the website. See docs/image-search.md.

The reading service (models, no database) is called with:
    POST {INFERENCE_URL}/read          body: the JPEG bytes     header: Authorization: Bearer {INFERENCE_TOKEN}
and answers:
    {"lines": [{"polygon": [[x, y], ...], "baseline": [[x, y], ...], "text": "...", "confidence": 0.93}, ...]}
in the pixels of the JPEG it received, lines in reading order.
"""
from __future__ import annotations

import io
import json
import urllib.error
import urllib.request

from django.conf import settings
from PIL import Image, ImageOps, UnidentifiedImageError

from .image_match import (DbIndex, LineMatch, catchword_line, catchword_match, confirmed_poems, match_page,
                          poems_of, readable_count, rematch_in_suras, suras_of)

# A line matched to a text of a poem the page does not show is given as a quotation (basmala, a verse
# quoted by the poems...) only if it matches it this well: a header or a variant outside the corpus
# («وَلَا يُسْتَغْنَى عَنْهُ أَبَدَا» over D02K144) otherwise found a far text (0.36) and showed it as read.
QUOTE_MIN = 0.5
from .quran import is_sura_code

ACCEPTED_FORMATS = {"JPEG", "PNG", "WEBP"}


class PhotoError(ValueError):
    """The upload is not a photo we can read (the message is shown to the visitor)."""


class ReadingServiceError(RuntimeError):
    """The reading service is not configured, does not answer, or answers nonsense."""


# ---------------------------------------------------------------- the photo
def prepare_photo(data: bytes, max_side: int | None = None) -> tuple[bytes, int, int]:
    """Opens the upload, turns it upright (phone photos keep their rotation in EXIF),
    shrinks it, and returns it as JPEG bytes with its width and height."""
    max_side = max_side or settings.IMAGE_SEARCH_MAX_SIDE
    try:
        img = Image.open(io.BytesIO(data))
        fmt = img.format
        img.load()
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError):
        raise PhotoError("Ce fichier n'est pas une image lisible (JPEG, PNG ou WebP).")
    if fmt not in ACCEPTED_FORMATS:
        raise PhotoError("Format non accepté : envoyez une photo JPEG, PNG ou WebP.")
    img = ImageOps.exif_transpose(img)
    if img.mode != "RGB":
        img = img.convert("RGB")
    if max(img.size) > max_side:
        img.thumbnail((max_side, max_side), Image.LANCZOS)
    out = io.BytesIO()
    img.save(out, "JPEG", quality=90)
    return out.getvalue(), img.width, img.height


# ---------------------------------------------------------------- the reading service
PAGE_TYPES = ("auto", "booklet", "manuscript")


def read_photo(jpeg: bytes, page_type: str = "auto") -> dict:
    """Sends the photo to the reading service; returns {"script": "arabic" | "latin", "lines": [...]}.
    page_type: "booklet" (printed khassida), "manuscript" (diwan scans) or "auto" (the service
    tries both and keeps the better reading: about twice as long)."""
    url = settings.INFERENCE_URL
    if not url:
        raise ReadingServiceError("INFERENCE_URL is not set")
    req = urllib.request.Request(
        url.rstrip("/") + "/read?mode=" + (page_type if page_type in PAGE_TYPES else "auto"), data=jpeg, method="POST",
        headers={"Content-Type": "image/jpeg", "Authorization": f"Bearer {settings.INFERENCE_TOKEN}"},
    )
    try:
        with urllib.request.urlopen(req, timeout=settings.INFERENCE_TIMEOUT) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
    except (urllib.error.URLError, TimeoutError, ValueError) as exc:
        raise ReadingServiceError(str(exc)) from exc
    lines = payload.get("lines") if isinstance(payload, dict) else None
    if not isinstance(lines, list):
        raise ReadingServiceError("answer without a 'lines' list")
    # "latin": the service read the page with the base PP-OCRv6, the fine-tuned one having forgotten Latin
    return {"script": "latin" if payload.get("script") == "latin" else "arabic", "lines": lines}


# ---------------------------------------------------------------- the answer
def _points(value) -> list[list[int]]:
    try:
        return [[int(round(float(x))), int(round(float(y)))] for x, y in value or []]
    except (TypeError, ValueError):
        return []


def poem_links(codes: set[str]) -> dict[str, dict]:
    """code -> title, diwan and address of the published poems among `codes`."""
    from .models import Poem, Status
    from .names import diwan_url_slug, poem_url_slug

    out = {}
    for p in Poem.objects.filter(code__in=codes, status=Status.PUBLISHED).select_related("diwan"):
        # the full readable address, as the website links it: a short one would have to be rewritten
        out[p.code] = {"code": p.code, "title": p.title, "diwan": p.diwan.slug, "slug": p.slug,
                       "url": f"/diwans/{diwan_url_slug(p.diwan)}/{poem_url_slug(p)}"}
    return out


def sura_names(numbers: set[int]) -> dict[int, str]:
    """sura number -> its name, from the Qur'an loaded with import_quran."""
    from .models import QuranVerse

    return dict(QuranVerse.objects.filter(sura__in=numbers, number__lte=1).order_by("sura", "number")
                .values_list("sura", "sura_name").distinct())


def _quran_ref(e, names: dict[int, str]) -> dict:
    sura = int(e.poem[1:])
    return {"sura": sura, "sura_name": names.get(sura, ""), "first_verse": e.bayt_number, "last_verse": e.last}


def _line_match(m: LineMatch | None, poems: dict[str, dict], suras: set[str], names: dict[int, str]) -> dict | None:
    if m is None:
        return None
    e = m.entry
    if e.kind == "quran":
        if e.poem not in suras and not (e.poem == "Q000" and suras):
            return None
        return {"poem": e.poem, "kind": "quran", "bayt_number": None, "hemistich": None, "text": e.text,
                "url": None, "score": round(m.score, 3), **_quran_ref(e, names)}
    if e.poem not in poems:
        return None
    link = poems[e.poem]
    url = link["url"] + (f"#bayt-{e.bayt_number}" if e.bayt_number else "")
    return {"poem": e.poem, "kind": e.kind, "bayt_number": e.bayt_number, "hemistich": e.hemistich,
            "text": e.text, "url": url, "score": round(m.score, 3)}


def search_photo(data: bytes, page_type: str = "auto", *, read=read_photo, index=None, links=poem_links,
                 suras=sura_names) -> dict:
    """The whole search: photo bytes in, answer for the website out.
    read / index / links can be swapped in tests (no reading service, no database)."""
    jpeg, width, height = prepare_photo(data)
    raw = read(jpeg, page_type)
    script = "arabic"
    if isinstance(raw, dict):            # the service's answer (a bare list: older services, tests)
        script, raw = raw.get("script", "arabic"), raw.get("lines") or []
    lines = [{"polygon": _points(l.get("polygon")), "baseline": _points(l.get("baseline")),
              "read": str(l.get("text") or "")} for l in raw if isinstance(l, dict)]
    readings = [l["read"] for l in lines]
    if script == "latin":
        # Latin letters: no khassida and no Qur'an to look for; the text read is the answer
        for i, line in enumerate(lines):
            line.update(id=i, match=None, quote=None)
        return {"image": {"width": width, "height": height},
                "page": {"poem_found": False, "kind": "latin" if any(readings) else "none"},
                "poems": [], "quran": [], "lines": lines}
    index = index or DbIndex()
    matches, vote = match_page(readings, index)
    # The page decides, not each line alone: a basmala or a verse of the Qur'an is quoted in many poems,
    # so a line matching such a quote says nothing until the page's vote supports that poem. The Qur'an
    # itself (Warsh) competes in the same vote: a page of the Qur'an is recognised as such.
    confirmed = confirmed_poems(matches, vote, readable_count(readings))
    confirmed_suras = {c for c in confirmed if is_sura_code(c)}
    matches = rematch_in_suras(readings, matches, confirmed_suras, confirmed, index)
    boxes = [(min(x for x, _ in l["polygon"]), min(y for _, y in l["polygon"]),
              max(x for x, _ in l["polygon"]), max(y for _, y in l["polygon"])) if l["polygon"] else None
             for l in lines]
    catchword = catchword_line(boxes, readings)
    catch = None
    if catchword is not None:
        # the first words of the next page: given as the start of the bayt after the page's last one when
        # they fit it (and then not counted for the page); otherwise the line stays as it was, but is never
        # given as a quotation (two or three words begin hemistichs of many poems)
        catch = catchword_match(readings[catchword], matches[:catchword], confirmed, index)
        if catch is not None:
            matches[catchword] = None
    found = [f for f in poems_of(matches) if f["code"] in confirmed]
    poems = links({c for c in confirmed if not is_sura_code(c)})
    quran_numbers = {int(m.entry.poem[1:]) for m in matches if m and m.entry.kind == "quran"} - {0}
    names = suras(quran_numbers) if quran_numbers else {}
    for i, (line, m) in enumerate(zip(lines, matches)):
        line["id"] = i
        if i == catchword and catch is not None:
            # the first words of the next page: the start of the bayt after this page's last one, if it fits
            line.update(catchword=True, match=_line_match(catch, poems, confirmed_suras, names), quote=None)
            continue
        line["match"] = _line_match(m, poems, confirmed_suras, names)
        # matched, but its poem (or sura) is not on the page: the text with tashkeel as a quotation;
        # a verse of the Qur'an keeps its reference (sura, verses), never a link
        quote = None
        if m is not None and line["match"] is None and m.score >= QUOTE_MIN and i != catchword:
            quote = {"kind": m.entry.kind, "text": m.entry.text, "score": round(m.score, 3)}
            if m.entry.kind == "quran":
                quote.update(_quran_ref(m.entry, names))
        line["quote"] = quote
    found = [f for f in found if f["code"] in poems]
    quran = [{**f, "sura_name": names.get(f["sura"], "")} for f in suras_of(matches) if f["code"] in confirmed_suras]
    kind = ("mixed" if found and quran else "khassida" if found else "quran" if quran
            else "unknown" if any(l["match"] or l["quote"] for l in lines) else "none")
    return {
        "image": {"width": width, "height": height},
        "page": {"poem_found": bool(found), "kind": kind},
        "poems": [{**poems[f["code"]], "abyat": f["abyat"], "lines": f["lines"], "score": f["score"]}
                  for f in found],
        "quran": quran,
        "lines": lines,
    }
