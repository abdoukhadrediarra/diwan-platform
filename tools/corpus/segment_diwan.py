"""
tools/corpus/segment_diwan.py

Proposes the cut of a whole diwan into poem files (DnnKxx_<name>.docx), in the format the
platform reads (backend/apps/corpus/parsing.py): muqaddima, name line, abyat, khatima.
The user checks every poem; this only saves the cutting by hand.

The rules were learned from the user's own cuts of diwans 1-4 (26 Dec 2026, 654 cuts):
  - every cut falls on prose between two abyat (never between two abyat directly);
  - the prose between two poems: everything before the next poem's opening formula
    (بسم الله / أعوذ بالله) is the khatima of the previous poem; with no opening formula, the
    khatima ends with its last closing formula (... رب العالمين / على ما نقول وكيل), and a short
    last paragraph is the next poem's name;
  - a name marked 《 》 or ☆ in the typed text: its own line when it ends the opening, otherwise
    BOLD inside the muqaddima (the user's convention when words follow the name).
Measured on diwans 1-4: 649/654 cuts found, split right (±1 word) 92 %; splits decided by an
opening formula 93-99 %, the others 68-77 % (marked "à vérifier" in the report).

    python segment_diwan.py REVIEW.docx TYPED.docx DIWAN OUT_DIR [--first N] [--after-bayt "..."]

REVIEW.docx  the text to cut (with tashkeel; colours and bold are kept run by run)
TYPED.docx   the typed text of the same diwan (diwanN_original.docx): only its 《 》 / ☆ name marks are used
--first      number of the first poem written (default 1)
--after-bayt start after the paragraph holding this bayt (e.g. the last bayt of the last poem already cut);
             the prose after it is shared as usual, and only the next poem's part is written
Nothing is ever written over an existing file.
"""
from __future__ import annotations

import argparse
import collections
import copy
import difflib
import re
import sys
from pathlib import Path

import docx
from docx.enum.text import WD_COLOR_INDEX  # noqa: F401  (kept for readers who colour the report)

BACKEND = Path(__file__).resolve().parents[2] / "backend" / "apps" / "corpus"
sys.path.insert(0, str(BACKEND))
from arabic import normalize_for_search  # noqa: E402
from arabic import acrostic_letters, bayt_initial, header_letter  # noqa: E402
from parsing import acrostic_match, parse_poem_docx  # noqa: E402

OPEN = ("بسم الله", "اعوذ بالله")
CLOSE = [e.split() for e in ("الحمد لله رب العالمين", "والحمد لله رب العالمين", "علي ما نقول وكيل",
                             "يارب العالمين", "يا رب العالمين")]
FORMULA = ("بسم", "اعوذ", "اللهم", "سبحان", "صلي الله", "امين", "والحمد")
SECTION = ("باب", "فصل", "كتاب", "مقدمه", "خاتمه", "تنبيه")
BRACKETS = re.compile(r"[《》☆﴿﴾]")
MARK = re.compile(r"《([^》]{1,120})》|☆([^☆]{1,120})☆")
INVISIBLE = re.compile(r"[\u200e\u200f]")


def norm(text: str) -> str:
    return normalize_for_search(BRACKETS.sub(" ", text.replace("|", " ")))


def grams(t: str) -> set[str]:
    return {("  " + w + " ")[i:i + 3] for w in t.split() for i in range(len(w) + 1)}


# ---------------------------------------------------------------- reading
class Para:
    def __init__(self, p):
        self.p = p
        self.text = INVISIBLE.sub("", p.text).strip()
        self.bayt = "|" in self.text
        self.plain = norm(self.text)
        self.g = grams(self.plain)
        self.marks: list[str] = []      # name marks (《 》 / ☆) of the typed text, normalized
        self.marked = False

    def words(self) -> list[tuple[int, int]]:
        """(start, end) in self.p.text of each word that counts (has letters once normalized)."""
        out = []
        for m in re.finditer(r"\S+", self.p.text):
            if normalize_for_search(BRACKETS.sub("", m.group())):
                out.append((m.start(), m.end()))
        return out


def load(path) -> list[Para]:
    return [x for x in (Para(p) for p in docx.Document(path).paragraphs) if x.text]


def attach_marks(paras: list[Para], typed_path) -> None:
    """Carries the 《 》 / ☆ marks of the typed text over to the review paragraphs (order-keeping match)."""
    typed = [INVISIBLE.sub("", p.text).strip() for p in docx.Document(typed_path).paragraphs]
    typed = [t for t in typed if t]
    tg = [grams(norm(t)) for t in typed]
    post = collections.defaultdict(list)
    for j, g in enumerate(tg):
        for x in g:
            post[x].append(j)
    p = 0
    for para in paras:
        votes = collections.Counter()
        for x in para.g:
            ids = post.get(x, ())
            if len(ids) < 800:
                votes.update(i for i in ids if p - 5 <= i <= p + 80)
        best = None
        for j, _ in votes.most_common(8):
            s = len(para.g & tg[j]) / (len(para.g) or 1)
            if best is None or s > best[0]:
                best = (s, j)
        if best and best[0] >= 0.6:
            j = best[1]
            p = j
            t = typed[j]
            para.marked = bool(MARK.search(t))
            para.marks = [norm(a or b) for a, b in MARK.findall(t) if norm(a or b)]


# ---------------------------------------------------------------- deciding
def rhyme(text: str) -> str:
    w = norm(text.split("|")[-1]).replace(" ", "")
    return w[-1:] if w else ""


def is_header(o: Para) -> bool:
    """A letter header inside a poem: «☆ النون ☆», «اللام», «حَرْفُ الْأَلِفِ» (diwan 7)."""
    if len(o.plain.split()) <= 3 and header_letter(BRACKETS.sub("", o.text)):
        return True
    return len(o.plain.split()) <= 2 and (o.marked or len(o.plain) <= 6)


SIGNALS: dict[int, str] = {}     # prose run start -> "bar" when the page shows a separator (--signals)


def looks_like_bayt(o: Para, around: list[Para]) -> bool:
    sizes = [len(x.plain.split()) for x in around if x.bayt]
    return bool(sizes) and abs(len(o.plain.split()) - sum(sizes) / len(sizes)) <= 2


def runs(paras: list[Para]) -> list[tuple[int, int]]:
    out, j = [], 1
    while j < len(paras):
        if not paras[j].bayt and paras[j - 1].bayt:
            k = j
            while k < len(paras) and not paras[k].bayt:
                k += 1
            if k < len(paras):
                out.append((j, k - 1))
            j = k
        else:
            j += 1
    return out


def decide(paras, j0, j1) -> tuple[bool, str]:
    run = paras[j0:j1 + 1]
    if all(is_header(o) for o in run):
        # «حَرْفُ الْأَلِفِ» opening a series of letter headers starts a poem of its own (D07: after the acrostic
        # «نِعْمَ الْمَوْلَى وَنِعْمَ النَّصِيرُ», the praise of the Prophet letter by letter; told by the user 26 Dec 2026)
        first = run[0]
        if first.plain.split()[0] == "حرف" and header_letter(BRACKETS.sub("", first.text)) == "ا":
            return True, "poème alphabétique (حرف الألف)"
        return False, "en-tête de lettre"
    if SIGNALS.get(j0) == "bar":
        return True, "barre sur la page"
    words = sum(len(o.plain.split()) for o in run)
    formula = any(o.plain.startswith(f) or f" {f}" in o.plain for o in run for f in FORMULA)
    if len(run) == 1 and words <= 14 and not formula:
        o = run[0]
        if o.marks:
            return True, "nom marqué"
        if o.plain.split()[0] in SECTION:
            return False, "titre de section"
        nxt = [paras[j].text.split("|")[0] for j in range(j1 + 1, min(len(paras), j1 + 40)) if paras[j].bayt]
        if len(acrostic_letters(o.text)) >= 3 and acrostic_match(o.text, nxt) >= 75:
            return True, "nom acrostiche"
        if looks_like_bayt(o, paras[max(0, j0 - 3):j0] + paras[j1 + 1:j1 + 4]):
            return False, "bayt sans |"
        before = [rhyme(paras[j].text) for j in range(j0 - 1, max(-1, j0 - 4), -1) if paras[j].bayt]
        after = [rhyme(paras[j].text) for j in range(j1 + 1, min(len(paras), j1 + 4)) if paras[j].bayt]
        top = lambda xs: collections.Counter(xs).most_common(1)[0][0] if xs else ""  # noqa: E731
        return (top(before) != top(after)), "court, la rime change" if top(before) != top(after) else "court, même rime"
    return True, "prose"


def split_point(paras, j0, j1) -> tuple[int, str]:
    """Word index in the run where the next poem begins, and how sure the rule is."""
    sizes = [len(paras[j].words()) for j in range(j0, j1 + 1)]
    words = [w for j in range(j0, j1 + 1) for w in norm_words(paras[j])]
    if " ".join(words[:2]) in OPEN:
        return 0, "sûr"
    for i in range(1, len(words)):
        if " ".join(words[i:i + 2]) in OPEN:
            return i, "sûr"
    ends = [i + len(e) for i in range(len(words)) for e in CLOSE if words[i:i + len(e)] == e]
    ends = [e for e in ends if e < len(words)]
    if ends:
        return max(ends), "à vérifier"
    if len(sizes) >= 2 and sizes[-1] <= 8:
        return len(words) - sizes[-1], "à vérifier"
    return 0, "à vérifier"


def norm_words(o: Para) -> list[str]:
    out = []
    for s, e in o.words():
        out += normalize_for_search(BRACKETS.sub("", o.p.text[s:e])).split()[:1]
    return out


# ---------------------------------------------------------------- pieces of text
class Piece:
    """A stretch of one source paragraph: paragraph, character range in its text."""

    def __init__(self, para: Para, start: int, end: int):
        self.para, self.start, self.end = para, start, end


def cut_run(paras, j0, j1, k) -> tuple[list[Piece], list[Piece]]:
    """Splits a prose run at its k-th counted word: (khatima pieces, opening pieces)."""
    before, after, seen = [], [], 0
    for j in range(j0, j1 + 1):
        o = paras[j]
        ws = o.words()
        n = len(o.p.text)
        if seen + len(ws) <= k:
            before.append(Piece(o, 0, n))
        elif seen >= k:
            after.append(Piece(o, 0, n))
        else:
            at = ws[k - seen][0]
            before.append(Piece(o, 0, at))
            after.append(Piece(o, at, n))
        seen += len(ws)
    return before, after


def find_name(pieces: list[Piece]) -> tuple[int, int, int] | None:
    """The name marked in the typed text inside these opening pieces: (piece index, start, end)."""
    for pi in range(len(pieces) - 1, -1, -1):
        pc = pieces[pi]
        for mark in reversed(pc.para.marks):
            target = mark.split()
            ws = [(s, e) for s, e in pc.para.words() if pc.start <= s < pc.end]
            nw = [normalize_for_search(BRACKETS.sub("", pc.para.p.text[s:e])) for s, e in ws]
            for i in range(len(nw) - len(target), -1, -1):
                if nw[i:i + len(target)] == target:
                    return pi, ws[i][0], ws[i + len(target) - 1][1]
    return None


def acrostic_ratio(phrase: str, sadrs: list[str]) -> float:
    """parsing.acrostic_match without the rounding: «بِلَا إِلَهَ» and «لَا إِلَهَ» both round to 98 %,
    but only the second has no letter the abyat leave out."""
    expected = acrostic_letters(phrase)
    if not expected or not sadrs:
        return 0.0
    initials = "".join(bayt_initial(s) for s in sadrs)
    window = initials[: len(expected) + max(3, len(expected) // 5)]
    matcher = difflib.SequenceMatcher(None, expected, window, autojunk=False)
    return sum(b.size for b in matcher.get_matching_blocks()) / len(expected)


def find_acrostic_name(pieces: list[Piece], sadrs: list[str]) -> tuple[int, int, int] | None:
    """No mark in the typed text: the words of the opening that the abyat spell with their first letters
    (the user's own way to find a name: «يَوْمَ عَاشُورَاءَ», «صَفَرْ صَفَرْ» at the end of a muqaddima).
    First the words that end the opening, when they are spelled at 90 % or more (the best spelled, the
    longer on a tie, at least 3 letters); else the longest span of 2 words or more spelled fully with at
    least 5 letters (a name inside the muqaddima: bold); else the ending words spelled at 75 %.
    No limit on the number of words: a whole verse can be the name (D07K75 «لَيْسَ الْبِرَّ …», 286 abyat);
    the old cap of 8 words cut such names."""
    initials = len(sadrs)
    first = bayt_initial(sadrs[0])

    def starts_right(letters: str) -> bool:
        # the name starts where the abyat start: no stray word in front of it; an attached
        # preposition is allowed («بِشَوَّالِ عَامِ بَلَسَشْ» spelled from its ش)
        return letters[:1] == first or (letters[:1] in "بلوفك" and letters[1:2] == first)

    last = pieces[-1]
    ws = [(s, e) for s, e in last.para.words() if last.start <= s < last.end]
    best = None
    for i in range(len(ws)):
        text = last.para.p.text[ws[i][0]:ws[-1][1]]
        letters = acrostic_letters(text)
        if not (3 <= len(letters) and len(letters) * 3 <= initials * 4 + 12 and starts_right(letters)):
            continue
        score = (acrostic_ratio(text, sadrs), len(letters))
        if score[0] >= 0.75 and (best is None or score > best[0]):
            best = (score, (len(pieces) - 1, ws[i][0], ws[-1][1]))
    if best and best[0][0] >= 0.9:
        return drop_preposition(pieces, best[1], first)
    ending, best = best, None               # a weak ending span: a fully spelled inner span is better
    for pi, pc in enumerate(pieces):
        ws = [(s, e) for s, e in pc.para.words() if pc.start <= s < pc.end]
        for i in range(len(ws)):
            for j in range(i + 1, len(ws)):
                text = pc.para.p.text[ws[i][0]:ws[j][1]]
                n = len(acrostic_letters(text))
                if n > initials + 3:
                    break                   # more letters than abyat: no longer span can be spelled
                if n >= 5 and (best is None or n > best[0]) and acrostic_match(text, sadrs) == 100:
                    best = (n, (pi, ws[i][0], ws[j][1]))
    if best:
        return best[1]
    return drop_preposition(pieces, ending[1], first) if ending else None


def drop_preposition(pieces: list[Piece], span: tuple[int, int, int], first: str) -> tuple[int, int, int]:
    """«بِلَا إِلَهَ إِلَّا اللَّهُ …» spelled from its ل: the name starts after the attached ب (and its vowel)."""
    pi, start, end = span
    text = pieces[pi].para.p.text
    if acrostic_letters(text[start:end])[:1] == first:
        return span
    i = start + 1
    while i < end and not ("\u0621" <= text[i] <= "\u064A" or text[i] == "\u0671"):
        i += 1                              # the preposition's own marks (kasra, fatha…)
    return pi, i, end


# ---------------------------------------------------------------- writing
QUOTES = re.compile(r"[«»]")


def add_runs(out_par, piece: Piece, bold_range: tuple[int, int] | None = None, strip_brackets=True,
             strip_quotes=False):
    """Copies the runs of piece (formatting kept) into out_par; bold_range (in the source text) is made bold."""
    pos = 0
    for r in piece.para.p.runs:
        t = r.text
        a, b = pos, pos + len(t)
        pos = b
        lo, hi = max(a, piece.start), min(b, piece.end)
        if lo >= hi:
            continue
        cuts = sorted({lo, hi} | ({x for x in bold_range if lo < x < hi} if bold_range else set()))
        for x, y in zip(cuts, cuts[1:]):
            text = t[x - a:y - a]
            if strip_brackets:
                text = BRACKETS.sub("", text)
            if strip_quotes or (bold_range and bold_range[0] <= x and y <= bold_range[1]):
                text = QUOTES.sub("", text)        # the name's « » (the review text's form of 《 》)
            if not text:
                continue
            new = copy.deepcopy(r._r)
            out_par._p.append(new)
            run = docx.text.run.Run(new, out_par)
            run.text = text
            if bold_range and bold_range[0] <= x and y <= bold_range[1]:
                run.bold = True


def write_par(doc, pieces: list[Piece], bold: tuple[int, int, int] | None = None, name_line=False):
    """One output paragraph from pieces (joined by a space), with the source's paragraph properties."""
    par = doc.add_paragraph()
    ppr = pieces[0].para.p._p.pPr
    if ppr is not None:
        par._p.insert(0, copy.deepcopy(ppr))
    for i, pc in enumerate(pieces):
        if i:
            par.add_run(" ")
        rng = (bold[1], bold[2]) if bold and bold[0] == i else None
        add_runs(par, pc, rng, strip_quotes=name_line)
    # tidy spaces at the joins
    for r in par.runs:
        r.text = re.sub(r"\s{2,}", " ", r.text)
    if par.runs:
        par.runs[0].text = par.runs[0].text.lstrip()
        par.runs[-1].text = par.runs[-1].text.rstrip()
    return par


SAFE = re.compile(r'[\\/:*?"<>|\u200e\u200f]')


def file_title(text: str, limit: int = 60) -> str:
    t = SAFE.sub("", QUOTES.sub("", BRACKETS.sub("", text))).strip()
    t = re.sub(r"\s+", " ", t)
    return t[:limit].rstrip()


# ---------------------------------------------------------------- the whole diwan
def build(paras: list[Para], start: int):
    """The poems from paragraph `start` on: [(opening pieces, matn paragraphs, khatima pieces, notes)]."""
    cuts = []
    for j0, j1 in runs(paras):
        if j0 < start:
            continue
        cut, why = decide(paras, j0, j1)
        if cut:
            k, sure = split_point(paras, j0, j1)
            if why.startswith("poème alphabétique"):
                k, sure = 0, "sûr"
            if why in ("barre sur la page", "nom acrostiche") and sure != "sûr":
                sure = "sûr" if k == 0 else "à vérifier"      # the bar or the name says a poem starts; the split stays a guess
            cuts.append((j0, j1, k, sure, why))
    poems = []
    first = start
    # the first poem's opening: the prose before its first bayt
    while first < len(paras) and not paras[first].bayt:
        first += 1
    opening = [Piece(o, 0, len(o.p.text)) for o in paras[start:first]]
    sure_open, why_open = "sûr", "début"
    bounds = [(c[0], c[1], c[2], c[3], c[4]) for c in cuts] + [(len(paras), len(paras) - 1, 0, "fin", "fin")]
    for j0, j1, k, sure, why in bounds:
        matn = paras[first:j0]
        if j0 < len(paras):
            khatima, nxt = cut_run(paras, j0, j1, k)
        else:
            # after the last bayt: the end of the diwan is this poem's khatima
            last = max((i for i, o in enumerate(paras) if o.bayt), default=first)
            matn = paras[first:last + 1]
            khatima, nxt = [Piece(o, 0, len(o.p.text)) for o in paras[last + 1:]], []
        notes = []
        for o in matn:
            if not o.bayt:
                notes.append(("ligne sans | dans les abyat", o.text[:80]))
        poems.append({"opening": opening, "matn": matn, "khatima": [p for p in khatima if p.start < p.end],
                      "sure": sure_open, "why": why_open, "notes": notes, "end_sure": sure})
        opening = [p for p in nxt if p.start < p.end]
        sure_open, why_open = sure, why
        first = j1 + 1
    return poems


def write_poem(poem, code: str, out_dir: Path, template) -> tuple[Path, dict]:
    doc = docx.Document(template) if template else docx.Document()
    body = doc.element.body
    for el in list(body):
        if el.tag.endswith("}p") or el.tag.endswith("}tbl"):
            body.remove(el)
    opening = poem["opening"]
    name = find_name(opening) if opening else None
    sadrs = [o.text.split("|")[0] for o in poem["matn"] if o.bayt]
    short_last = False
    if name is None and opening:
        last = opening[-1]
        lw = len([w for w in last.para.words() if last.start <= w[0] < last.end])
        short_last = len(opening) >= 2 and lw <= 12 and not any(f in last.para.plain for f in FORMULA)
        if not short_last:
            name = find_acrostic_name(opening, sadrs)
    name_text, name_how = None, None
    if name:
        pi, s, e = name
        pc = opening[pi]
        t = pc.para.p.text
        while s > pc.start and t[s - 1] in "«":
            s -= 1
        while e < pc.end and t[e] in "»":
            e += 1
        name = (pi, s, e)
        rest = pc.para.p.text[e:pc.end]
        after = [p for p in opening[pi + 1:]]
        if not normalize_for_search(BRACKETS.sub("", rest)) and not after:
            # the name ends the opening: its own line
            head = opening[:pi] + ([Piece(pc.para, pc.start, s)] if normalize_for_search(
                BRACKETS.sub("", pc.para.p.text[pc.start:s])) else [])
            if head:
                write_par(doc, head)
            write_par(doc, [Piece(pc.para, s, pc.end)], name_line=True)
            name_how = "ligne du nom"
        else:
            write_par(doc, opening, bold=(pi, s, e))
            name_how = "nom en gras"
        name_text = QUOTES.sub("", BRACKETS.sub("", pc.para.p.text[s:e])).strip()
    elif opening:
        last = opening[-1]
        if short_last:
            write_par(doc, opening[:-1])
            write_par(doc, [last], name_line=True)
            name_how, name_text = "ligne courte avant les abyat", QUOTES.sub("", BRACKETS.sub("", last.para.p.text[last.start:last.end])).strip()
        else:
            write_par(doc, opening)
    for o in poem["matn"]:
        write_par(doc, [Piece(o, 0, len(o.p.text))])
    if poem["khatima"]:
        write_par(doc, poem["khatima"])
    first_sadr = next((o.text.split("|")[0] for o in poem["matn"] if o.bayt), code)
    title = file_title(name_text or first_sadr)
    path = out_dir / f"{code}_{title}.docx"
    if path.exists():
        raise SystemExit(f"{path} exists: nothing is written over an existing file")
    doc.save(path)
    return path, {"name": name_text, "how": name_how}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("review")
    ap.add_argument("typed")
    ap.add_argument("diwan", type=int)
    ap.add_argument("out")
    ap.add_argument("--first", type=int, default=1)
    ap.add_argument("--after-bayt", default=None)
    ap.add_argument("--template", default=None, help="a poem file of the user's, for page settings and styles")
    ap.add_argument("--signals", default=None,
                    help="JSON {first paragraph of a prose run: 'bar'} from the page images (a separator is drawn there)")
    a = ap.parse_args()

    paras = load(a.review)
    attach_marks(paras, a.typed)
    if a.signals:
        import json
        SIGNALS.update({int(k): v for k, v in json.load(open(a.signals, encoding="utf-8")).items()})
    start = 0
    if a.after_bayt:
        target = grams(norm(a.after_bayt))
        hits = [i for i, o in enumerate(paras) if o.bayt and len(target & o.g) / (len(target) or 1) >= 0.9]
        if not hits:
            raise SystemExit("--after-bayt: bayt not found")
        last = hits[0]
        j = last + 1
        while j < len(paras) and not paras[j].bayt:
            j += 1
        k, _ = split_point(paras, last + 1, j - 1) if j > last + 1 else (0, "")
        # keep only the next poem's part of the prose after that bayt
        _, nxt = cut_run(paras, last + 1, j - 1, k) if j > last + 1 else ([], [])
        start = j
        prefix = [p for p in nxt if p.start < p.end]
    else:
        prefix = None

    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    poems = build(paras, start)
    if prefix is not None:
        poems[0]["opening"] = prefix + poems[0]["opening"]
    report = []
    total_in = sum(o.bayt for o in paras[start:])
    total_out = 0
    for i, poem in enumerate(poems):
        code = f"D{a.diwan:02d}K{a.first + i:02d}"
        path, info = write_poem(poem, code, out, a.template)
        try:
            data = parse_poem_docx(path)
            abyat, warns = data["bayt_count"], data["warnings"]
        except Exception as exc:          # the platform's reader refused the file: the poem is still written
            abyat = sum(o.bayt for o in poem["matn"])
            warns = [f"lecture par la plateforme impossible : {type(exc).__name__} {exc}"]
        total_out += abyat
        report.append((code, path.name, abyat, poem["sure"], poem["why"], info, warns, poem["notes"]))
    write_report(out / f"rapport_D{a.diwan:02d}.docx", a.diwan, report, total_in, total_out)
    sure = sum(1 for r in report if r[3] == "sûr")
    print(f"diwan {a.diwan}: {len(report)} poems written to {out}; abyat in {total_in}, in the poem files {total_out}; "
          f"cuts sûr {sure}, à vérifier {len(report) - sure}")


def write_report(path: Path, diwan: int, report, total_in: int, total_out: int):
    doc = docx.Document()
    doc.add_heading(f"Diwan {diwan} : découpage proposé", 1)
    doc.add_paragraph(
        f"{len(report)} poèmes. Abyat dans le fichier de départ : {total_in} ; dans les fichiers des poèmes : {total_out}. "
        "« sûr » : le début du poème est donné par la formule d'ouverture (بسم الله / أعوذ بالله) ; "
        "« à vérifier » : décidé sans formule d'ouverture (formule de clôture ou ligne courte). "
        "Le nom : « ligne du nom » (ligne à part avant les abyat), « nom en gras » (dans la muqaddima, "
        "des mots le suivent), « ligne courte » (sans marque, à confirmer), rien : le poème est connu par son premier sadr.")
    t = doc.add_table(rows=1, cols=6)
    t.style = "Table Grid"
    for c, h in zip(t.rows[0].cells, ("Poème", "Abyat", "Début", "Nom", "Comment", "Remarques")):
        c.text = h
    for code, name, abyat, sure, why, info, warns, notes in report:
        row = t.add_row().cells
        row[0].text = code
        row[1].text = str(abyat)
        row[2].text = sure if sure != "sûr" else "sûr"
        row[3].text = info["name"] or ""
        row[4].text = info["how"] or "premier sadr"
        rem = [f"{a} : {b}" for a, b in notes][:4] + [w for w in warns if "red" not in w and "haraka" not in w][:3]
        row[5].text = "\n".join(rem)
    doc.save(path)


if __name__ == "__main__":
    main()
