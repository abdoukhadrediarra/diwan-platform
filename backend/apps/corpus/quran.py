"""
apps/corpus/quran.py

The Qur'an, Warsh reading (KFGQPC Uthmanic Warsh text), so that search by photo can recognise a page
of the Qur'an instead of taking its verses for poems that quote them. The text is stored as it is
in the source and never changed; only a normalized copy is made for comparing.

    python manage.py import_quran "UthmanicWarsh V21.docx"

The source (King Fahd Glorious Qur'an Printing Complex, Uthmanic Warsh data, version 2.1) gives each
sura as: its title (سُورَةُ ...), the basmala (except sura 9), then the verses, each followed by its
number in Arabic-Indic digits. Verses are numbered as in the Warsh (Madani) count: 6,214 in all.

For matching, each sura is cut into overlapping pieces of PIECE_SIZES words: a line of a manuscript
holds about 6-12 words and often runs from the end of one verse into the next, so each piece knows
its first and last verse. The basmala is kept as verse 0 of its sura (it heads the page).
"""
from __future__ import annotations

import re
from dataclasses import dataclass

from .arabic import normalize_for_search

PIECE_SIZES = (6, 9, 12)
PIECE_STEP = 2
TOTAL_VERSES = 6214

_DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩", "0123456789")
_NUMBER = re.compile(r"[\s\u00a0]*([٠-٩]+)")
_BASMALA = normalize_for_search("بسم الله الرحمن الرحيم").replace(" ", "")
_MEDIAL_ALEF = re.compile(r"(?<=\S)ا")


def quran_plain(plain: str) -> str:
    """How a line and the Qur'an are compared: the normalized text without its alefs inside words.
    The Uthmanic text writes a small alef (dropped by normalize_for_search: «العلمين») where the copies
    and the poems write a full one («العالمين»), and the reverse is just as common («الرحمن», «ذلك»).
    Without its medial alefs, every way of writing a word looks the same."""
    return _MEDIAL_ALEF.sub("", plain)


@dataclass
class Verse:
    sura: int
    number: int          # 0 = the basmala heading the sura
    text: str            # as in the source, with tashkeel


@dataclass
class Sura:
    number: int
    name: str            # "سُورَةُ اُ۬لْبَقَرَةِ", as in the source
    verses: list[Verse]


@dataclass
class Piece:
    sura: int
    first: int           # first verse it covers (0 = basmala)
    last: int
    start: int           # word index inside the sura
    size: int
    text: str            # with tashkeel
    plain: str           # quran_plain: normalized, without medial alefs


def parse_docx(path: str) -> list[Sura]:
    import docx

    paragraphs = [p.text.strip() for p in docx.Document(path).paragraphs]
    suras: list[Sura] = []
    body: list[str] = []

    def close():
        if not suras:
            return
        s = suras[-1]
        if body and normalize_for_search(body[0]).replace(" ", "") == _BASMALA:
            s.verses.append(Verse(s.number, 0, body[0]))
            rest = body[1:]
        else:
            rest = body
        parts = _NUMBER.split(" ".join(rest).replace("\n", " "))
        for i in range(0, len(parts) - 1, 2):
            s.verses.append(Verse(s.number, int(parts[i + 1].translate(_DIGITS)), parts[i].strip()))

    for t in paragraphs:
        if not t:
            continue
        if t.startswith("سُورَةُ") and len(t) < 60:
            close()
            body = []
            suras.append(Sura(len(suras) + 1, t, []))
        elif suras:
            body.append(t)
    close()
    check(suras)
    return suras


def check(suras: list[Sura]) -> None:
    """The source must give 114 suras, verses numbered 1, 2, 3... in each, 6,214 in all."""
    if len(suras) != 114:
        raise ValueError(f"{len(suras)} suras found, 114 expected")
    total = 0
    for s in suras:
        numbers = [v.number for v in s.verses if v.number]
        if numbers != list(range(1, len(numbers) + 1)):
            raise ValueError(f"sura {s.number}: verse numbers are not 1, 2, 3...")
        total += len(numbers)
    if total != TOTAL_VERSES:
        raise ValueError(f"{total} verses found, {TOTAL_VERSES} expected")


def pieces_of(sura: Sura) -> list[Piece]:
    """Overlapping pieces of the sura's text, of each size in PIECE_SIZES, every PIECE_STEP words."""
    words: list[tuple[str, str, int]] = []           # (shown, plain, verse)
    for v in sura.verses:
        for w in v.text.split():
            p = quran_plain(normalize_for_search(w))
            if p:
                words.append((w, p, v.number))
    out = []
    for size in PIECE_SIZES:
        if len(words) < size:
            starts = [0]
        else:
            starts = list(range(0, len(words) - size + 1, PIECE_STEP))
            if starts[-1] != len(words) - size:
                starts.append(len(words) - size)      # the sura's last words too
        for i in starts:
            chunk = words[i:i + size]
            out.append(Piece(sura.number, chunk[0][2], chunk[-1][2], i, len(chunk),
                             " ".join(w for w, _, _ in chunk), " ".join(p for _, p, _ in chunk)))
    return out


BASMALA_SURA = 0     # the basmala alone, as a piece of "sura 0": a basmala line is shown as the basmala,
                     # never as one of the 113 suras it heads


def basmala_piece(suras: list[Sura]) -> Piece:
    text = next(v.text for v in suras[0].verses if v.number == 0)
    plain = " ".join(quran_plain(normalize_for_search(w)) for w in text.split())
    return Piece(BASMALA_SURA, 0, 0, 0, len(text.split()), text, plain)


def all_pieces(suras: list[Sura]) -> list[Piece]:
    return [basmala_piece(suras)] + [p for s in suras for p in pieces_of(s)]


def sura_code(n: int) -> str:
    """How a sura is named next to the poems in search by photo: "Q002" for al-Baqara."""
    return f"Q{n:03d}"


def is_sura_code(code: str) -> bool:
    """A real sura ("Q001"-"Q114"); the basmala's "Q000" is not one."""
    return len(code) == 4 and code[0] == "Q" and code[1:].isdigit() and code != "Q000"
