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

from .image_match import DbIndex, LineMatch, match_page, poems_of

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


def read_photo(jpeg: bytes, page_type: str = "auto") -> list[dict]:
    """Sends the photo to the reading service and returns its lines.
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
    return lines


# ---------------------------------------------------------------- the answer
def _points(value) -> list[list[int]]:
    try:
        return [[int(round(float(x))), int(round(float(y)))] for x, y in value or []]
    except (TypeError, ValueError):
        return []


def poem_links(codes: set[str]) -> dict[str, dict]:
    """code -> title, diwan and address of the published poems among `codes`."""
    from .models import Poem, Status

    out = {}
    for p in Poem.objects.filter(code__in=codes, status=Status.PUBLISHED).select_related("diwan"):
        out[p.code] = {"code": p.code, "title": p.title, "diwan": p.diwan.slug, "slug": p.slug,
                       "url": f"/diwans/{p.diwan.slug}/{p.slug}"}
    return out


def _line_match(m: LineMatch | None, poems: dict[str, dict]) -> dict | None:
    if m is None or m.entry.poem not in poems:
        return None
    e, link = m.entry, poems[m.entry.poem]
    url = link["url"] + (f"#bayt-{e.bayt_number}" if e.bayt_number else "")
    return {"poem": e.poem, "kind": e.kind, "bayt_number": e.bayt_number, "hemistich": e.hemistich,
            "text": e.text, "url": url, "score": round(m.score, 3)}


def search_photo(data: bytes, page_type: str = "auto", *, read=read_photo, index=None, links=poem_links) -> dict:
    """The whole search: photo bytes in, answer for the website out.
    read / index / links can be swapped in tests (no reading service, no database)."""
    jpeg, width, height = prepare_photo(data)
    raw = read(jpeg, page_type)
    lines = [{"polygon": _points(l.get("polygon")), "baseline": _points(l.get("baseline")),
              "read": str(l.get("text") or "")} for l in raw if isinstance(l, dict)]
    matches, _vote = match_page([l["read"] for l in lines], index or DbIndex())
    found = poems_of(matches)
    poems = links({f["code"] for f in found} | {m.entry.poem for m in matches if m})
    for i, (line, m) in enumerate(zip(lines, matches)):
        line["id"] = i
        line["match"] = _line_match(m, poems)
    return {
        "image": {"width": width, "height": height},
        "poems": [{**poems[f["code"]], "abyat": f["abyat"], "lines": f["lines"], "score": f["score"]}
                  for f in found if f["code"] in poems],
        "lines": lines,
    }
