"""
apps/corpus/image_match.py

Search by photo, second half: from the lines the reading service read on a photo
to the exact hemistich (or bayt) of the corpus each line shows. See docs/image-search.md.

The model's reading has wrong letters and broken tashkeel, so nothing here compares exact text:
  1. both sides go through normalize_for_search (no tashkeel, one alif, ...);
  2. each line gets candidates by letter groups of three (trigrams), from an index of every
     hemistich and every whole bayt (one line of a photo may hold one hemistich or both);
  3. the page is decoded as a whole: a line keeps its own best match when it is strong,
     but a weak line is pulled toward the poem of the page and the bayt that follows its neighbour.

The core (match_page) does not know where candidates come from: MemoryIndex builds them from
corpus-json files (offline evaluation, tests), DbIndex from PostgreSQL (the website).
"""
from __future__ import annotations

import collections
import glob
import json
import os
from dataclasses import dataclass, field, replace

from .arabic import clean_display_text, normalize_for_search


# ---------------------------------------------------------------- similarity
def trigrams(plain: str) -> frozenset[str]:
    """Letter groups of three of every word, with the word's edges marked (same as the 19 Dec test)."""
    return frozenset(("  " + w + " ")[i:i + 3] for w in plain.split() for i in range(len(w) + 1))


def similarity(a: frozenset[str], b: frozenset[str]) -> float:
    """Jaccard of two trigram sets: 1 = same letters, 0 = nothing in common."""
    if not a or not b:
        return 0.0
    n = len(a & b)
    return n / (len(a) + len(b) - n)


# ---------------------------------------------------------------- what can be matched
@dataclass(frozen=True)
class Entry:
    """Something a line of a photo can show: one hemistich of a bayt, a whole bayt
    (hemistich=None), a piece of a prose line (muqaddima, title, khatima), or a piece of a sura
    (kind "quran": poem is the sura's code "Q002", bayt_number its first verse, last its last verse)."""
    poem: str                 # "D04K79", or "Q002" for a sura
    kind: str                 # "bayt", "prose", "title" or "quran"
    position: int             # Line.position inside the poem
    bayt_number: int | None   # None for prose
    hemistich: int | None     # 0 = sadr, 1 = ajz (0..3 in four-hemistich poems); None = whole bayt or prose
    text: str                 # as shown, with tashkeel ("sadr | ajz" for a whole bayt)
    plain: str                # normalized, for comparing
    parts: tuple[str, ...]    # normalized hemistichs it covers (one, or all of the bayt)
    start: int                # order inside the poem: position * STRIDE + hemistich (or word / 8 for prose)
    end: int
    grams: frozenset[str] = field(compare=False, repr=False, default=frozenset())
    last: int | None = None   # quran: the last verse the piece reaches
    # prose and title: every word of the whole corpus line, (as shown, normalized), so that the text
    # given for a manuscript line can be cut to the words that line shows (fit_prose)
    line_words: tuple[tuple[str, str], ...] = field(compare=False, repr=False, default=())


STRIDE = 8          # room for 4 hemistichs of a line, or the pieces of a long prose line
PROSE_WORDS = 7     # a prose line is cut into pieces of about the length of a manuscript line
PROSE_STEP = 4


def entries_of_line(poem: str, position: int, kind: str, bayt_number: int | None,
                    hemistichs: list[str]) -> list[Entry]:
    """What one Line row of the corpus can be matched as."""
    shown = [clean_display_text(h) for h in hemistichs]
    base = position * STRIDE
    out = []
    if kind == "bayt":
        plains = tuple(normalize_for_search(h) for h in shown)
        for h, (text, plain) in enumerate(zip(shown, plains)):
            if plain:
                out.append(Entry(poem, "bayt", position, bayt_number, h, text, plain, (plain,),
                                 base + h, base + h, trigrams(plain)))
        if len([p for p in plains if p]) > 1:
            whole = " ".join(p for p in plains if p)
            out.append(Entry(poem, "bayt", position, bayt_number, None, " | ".join(shown), whole, plains,
                             base, base + len(shown) - 1, trigrams(whole)))
        return out
    # prose and title: pieces of PROSE_WORDS words, overlapping, so that any manuscript line
    # of a long paragraph has a piece of about its own length
    words = " ".join(shown).split()
    plains = [normalize_for_search(w) for w in words]
    keep = tuple((w, p) for w, p in zip(words, plains) if p)
    if not keep:
        return out
    starts = range(0, max(1, len(keep) - PROSE_WORDS + PROSE_STEP), PROSE_STEP) if len(keep) > PROSE_WORDS + 2 else [0]
    n = len(keep) if len(keep) <= PROSE_WORDS + 2 else PROSE_WORDS
    for i in starts:
        piece = keep[i:i + n]
        plain = " ".join(p for _, p in piece)
        o = base + min(STRIDE - 1, i * STRIDE // max(1, len(keep)))
        out.append(Entry(poem, kind, position, None, None, " ".join(w for w, _ in piece), plain, (plain,),
                         o, o, trigrams(plain), line_words=keep))
    return out


def fit_prose(e: Entry, plain: str) -> tuple[Entry, float] | None:
    """A prose line is matched through pieces of PROSE_WORDS words cut at fixed places, so the piece found
    for a manuscript line may begin a few words early or end a few words late (in the 26 Dec test,
    «وَصَلَّى اللَّهُ عَلَى» was given to two lines). Once the line is matched, the words of the whole corpus
    line that best fit the reading are taken instead: the same number of words as read, give or take two."""
    words = e.line_words
    if e.kind not in ("prose", "title") or not words:
        return None
    q, n = trigrams(plain), len(plain.split())
    best = None
    for size in range(max(1, n - 2), min(len(words), n + 2) + 1):
        for i in range(len(words) - size + 1):
            p = " ".join(w for _, w in words[i:i + size])
            key = (similarity(q, trigrams(p)), -abs(size - n))
            if best is None or key > best[0]:
                best = (key, i, size, p)
    if best is None:                    # the reading has 3+ words more than the whole corpus line: nothing to cut
        return None
    (score, _), i, size, p = best
    return replace(e, text=" ".join(w for w, _ in words[i:i + size]), plain=p, parts=(p,), grams=trigrams(p)), score


def entries_of_bayt(poem: str, bayt_number: int, hemistichs: list[str], per_bayt: int = 2,
                    position: int | None = None) -> list[Entry]:
    """Every hemistich of a bayt, plus the whole bayt (position defaults to the bayt number)."""
    return entries_of_line(poem, bayt_number if position is None else position, "bayt", bayt_number, hemistichs)


MATCHED_KINDS = ("bayt", "prose", "title")
SOURCE_KINDS = ("bayt", "quran")     # what says which poem or sura is on the page (prose is quoted everywhere)


def query_grams(plain: str) -> tuple[frozenset[str], frozenset[str]]:
    """A reading's trigrams as compared with the poems [0] and with the Qur'an [1] (see quran.quran_plain)."""
    from .quran import quran_plain

    return trigrams(plain), trigrams(quran_plain(plain))


def entry_of_piece(sura: int, first: int, last: int, start: int, size: int, text: str, plain: str) -> Entry:
    """A piece of a sura (apps/corpus/quran.py) as something a line can be matched to."""
    from .quran import sura_code

    return Entry(sura_code(sura), "quran", start, first, None, text, plain, (plain,),
                 start, start + size - 1, trigrams(plain), last)


def _top(scored: list[tuple[float, "Entry"]], k: int, cap: int = 40) -> list[tuple[float, "Entry"]]:
    """The k best, plus every candidate tied with the k-th: a refrain like «يَا رَبَّنَا يَا رَبَّنَا»
    is the same text in many poems, and the page must be able to pick the copy of its own poem."""
    scored.sort(key=lambda x: -x[0])
    if len(scored) <= k:
        return scored
    floor = scored[k - 1][0] - 1e-9
    return [x for x in scored[:cap] if x[0] >= floor]


# ---------------------------------------------------------------- candidate sources
class MemoryIndex:
    """All entries in memory, with an inverted trigram index. For evaluation and tests."""

    COMMON = 4000   # trigrams found in more entries than this only rescore, they do not propose

    def __init__(self, entries: list[Entry]):
        self.entries = entries
        self.postings: dict[str, list[int]] = collections.defaultdict(list)
        for i, e in enumerate(entries):
            for g in e.grams:
                self.postings[g].append(i)

    @classmethod
    def from_corpus_json(cls, folder: str, published_only: bool = True, quran_docx: str | None = None) -> "MemoryIndex":
        entries = []
        if quran_docx:
            from .quran import all_pieces, parse_docx
            entries += [entry_of_piece(p.sura, p.first, p.last, p.start, p.size, p.text, p.plain)
                        for p in all_pieces(parse_docx(quran_docx))]
        for path in sorted(glob.glob(os.path.join(folder, "*", "*.json"))):
            with open(path, encoding="utf-8") as f:
                poem = json.load(f)
            if published_only and poem.get("status") != "published":
                continue
            for line in poem["lines"]:
                if line.get("kind") in MATCHED_KINDS:
                    entries += entries_of_line(poem["code"], line["position"], line["kind"],
                                               line.get("bayt_number"), line["hemistichs"])
        return cls(entries)

    def candidates(self, plain: str, k: int = 8, poems: set[str] | None = None) -> list[tuple[float, Entry]]:
        qs = query_grams(plain)
        if poems:      # only some poems: few entries, score them all
            scored = [(similarity(qs[e.kind == "quran"], e.grams), e) for e in self.entries if e.poem in poems]
            return _top(scored, k)
        votes = collections.Counter()
        for g in qs[0] | qs[1]:
            ids = self.postings.get(g, ())
            if len(ids) <= self.COMMON:
                votes.update(ids)
        scored = [(similarity(qs[self.entries[i].kind == "quran"], self.entries[i].grams), self.entries[i])
                  for i, _ in votes.most_common(160)]
        return _top(scored, k)

    def candidates_many(self, plains: list[str], k: int = 8,
                        poems: set[str] | None = None) -> list[list[tuple[float, Entry]]]:
        return [self.candidates(p, k, poems) if p else [] for p in plains]

    def bayt(self, poem: str, bayt_number: int) -> list[Entry]:
        """The hemistichs of one bayt (for the catchword at the foot of a page)."""
        return [e for e in self.entries if e.poem == poem and e.kind == "bayt" and e.bayt_number == bayt_number
                and e.hemistich is not None]


class DbIndex:
    """Candidates from PostgreSQL: pg_trgm finds the bayt lines that contain the reading
    (word_similarity, served by the GIN index on Line.text_plain), then each line is split
    into its hemistichs and rescored here with the same similarity as MemoryIndex."""

    # all the lines of a photo in ONE query (one round trip to the online database, not one per line)
    SQL = """
        SELECT q.i, x.code, x.position, x.kind, x.bayt_number, x.hemistichs
        FROM unnest(%s::text[]) WITH ORDINALITY AS q(t, i)
        CROSS JOIN LATERAL (
            SELECT p.code, l.position, l.kind, l.bayt_number, l.hemistichs
            FROM corpus_line l JOIN corpus_poem p ON p.id = l.poem_id
            WHERE l.kind IN ('bayt', 'prose', 'title') AND p.status = 'published' AND q.t <%% l.text_plain
              AND (%s::text[] IS NULL OR p.code = ANY(%s::text[]))
            ORDER BY word_similarity(q.t, l.text_plain) DESC
            LIMIT %s
        ) x
    """

    # the same for the pieces of the Qur'an (QuranPiece)
    QURAN_SQL = """
        SELECT q.i, x.sura, x.first_verse, x.last_verse, x.start, x.size, x.text, x.text_plain
        FROM unnest(%s::text[]) WITH ORDINALITY AS q(t, i)
        CROSS JOIN LATERAL (
            SELECT sura, first_verse, last_verse, start, size, text, text_plain
            FROM corpus_quranpiece
            WHERE q.t <%% text_plain AND (%s::int[] IS NULL OR sura = ANY(%s::int[]))
            ORDER BY word_similarity(q.t, text_plain) DESC
            LIMIT %s
        ) x
    """

    def __init__(self, threshold: float = 0.3, rows: int = 40, quran_rows: int = 24):
        self.threshold = threshold
        self.rows = rows
        self.quran_rows = quran_rows

    def candidates_many(self, plains: list[str], k: int = 8,
                        poems: set[str] | None = None) -> list[list[tuple[float, Entry]]]:
        from django.db import connection, transaction

        out: list[list[tuple[float, Entry]]] = [[] for _ in plains]
        asked = [p for p in plains if p]
        if not asked:
            return out
        def quranic(c: str) -> bool:         # "Q001".."Q114", and "Q000" for the basmala alone
            return c[:1] == "Q" and c[1:].isdigit()

        codes = sorted(c for c in poems if not quranic(c)) if poems else None
        suras = sorted(int(c[1:]) for c in poems if quranic(c)) if poems else None
        rows, quran_rows = [], []
        with transaction.atomic(), connection.cursor() as cur:
            cur.execute("SET LOCAL pg_trgm.word_similarity_threshold = %s", [self.threshold])
            if codes is None or codes:
                cur.execute(self.SQL, [plains, codes, codes, self.rows])
                rows = cur.fetchall()
            if suras is None or suras:
                from .quran import quran_plain
                cur.execute(self.QURAN_SQL, [[quran_plain(p) for p in plains], suras, suras, self.quran_rows])
                quran_rows = cur.fetchall()
        by_line = collections.defaultdict(list)
        for i, *row in rows:
            by_line[i - 1].append(("line", row))
        for i, *row in quran_rows:
            by_line[i - 1].append(("quran", row))
        for i, found in by_line.items():
            qs = query_grams(plains[i])
            seen, scored = set(), []
            for what, row in found:
                es = entries_of_line(*row) if what == "line" else [entry_of_piece(*row)]
                for e in es:
                    if e not in seen:
                        seen.add(e)
                        scored.append((similarity(qs[e.kind == "quran"], e.grams), e))
            out[i] = _top(scored, k)
        return out

    def candidates(self, plain: str, k: int = 8, poems: set[str] | None = None) -> list[tuple[float, Entry]]:
        return self.candidates_many([plain], k, poems)[0]

    BAYT_SQL = """
        SELECT p.code, l.position, l.kind, l.bayt_number, l.hemistichs
        FROM corpus_line l JOIN corpus_poem p ON p.id = l.poem_id
        WHERE p.code = %s AND l.bayt_number = %s AND l.kind = 'bayt' AND p.status = 'published'
    """

    def bayt(self, poem: str, bayt_number: int) -> list[Entry]:
        """The hemistichs of one bayt (for the catchword at the foot of a page)."""
        from django.db import connection

        with connection.cursor() as cur:
            cur.execute(self.BAYT_SQL, [poem, bayt_number])
            rows = cur.fetchall()
        return [e for row in rows for e in entries_of_line(*row) if e.hemistich is not None]


# ---------------------------------------------------------------- decoding a page
@dataclass
class Settings:
    k: int = 8               # candidates kept per line
    min_chars: int = 6       # shorter readings are not matched (too little to go on)
    min_candidate: float = 0.2
    accept: float = 0.3      # a line's final match must reach this on its own, else no match
    none_score: float = 0.3  # what "this line matches nothing" is worth
    next_bonus: float = 0.15 # same poem, the next hemistich/bayt after the previous line's
    near_bonus: float = 0.05 # same poem, a little further on
    poem_bonus: float = 0.10 # times the poem's share of the page vote
    main_poems: int = 3      # second look inside the page's main poems: at most this many
    main_share: float = 0.15 # ... each with at least this share of the vote
    # Which poems the page itself supports (confirmed_poems). A basmala, a verse of the Qur'an or the
    # salawat are quoted in many poems: a page of the Qur'an matches such quotes line by line, but its
    # vote is spread over many poems. A poem needs a real share of the vote of all the page's lines.
    confirm_vote: float = 0.2    # share of the page vote, at least (Qur'an pages: 90% under 0.13)
    run_lines: int = 3           # ... or this many abyat of the poem on the page (a run, which a page of
    run_vote: float = 0.07       #     the Qur'an does not show) with at least this share
    quran_lines: int = 3         # a sura: this many lines of the page decoded as its verses (in order, as the
                                 # page is decoded with the run bonus). Its vote is no guide: the basmala and
                                 # the verses are quoted in dozens of poems, which share the vote with it.
    single_lines: int = 2        # a photo of only 1-2 readable lines (one bayt cropped) confirms with one bayt
    single_score: float = 0.5    # ... if it matches this well


@dataclass
class LineMatch:
    entry: Entry
    score: float              # similarity of the line's reading to this entry alone


def _vote(cands: list[list[tuple[float, Entry]]]) -> dict[str, float]:
    """Each line votes for the poems it could come from, by its best similarity per poem (squared)."""
    v = collections.Counter()
    for cs in cands:
        best: dict[str, float] = {}
        for s, e in cs:
            best[e.poem] = max(best.get(e.poem, 0.0), s)
        for poem, s in best.items():
            if s > 0.25:
                v[poem] += s * s
    total = sum(v.values()) or 1.0
    return {p: x / total for p, x in v.items()}


def _link(prev: Entry | None, cur: Entry, st: Settings) -> float:
    if prev is None or prev.poem != cur.poem:
        return 0.0
    step = cur.start - prev.end
    if cur.kind == "quran":              # pieces overlap: the next line may start a word or two early
        return st.next_bonus if -3 <= step <= 14 else (st.near_bonus if 0 < step <= 60 else 0.0)
    if 1 <= step <= STRIDE + 2:          # the next hemistich, the next line, or one line skipped... roughly
        return st.next_bonus
    if 0 < step <= 4 * STRIDE:
        return st.near_bonus
    return 0.0


def match_page(readings: list[str], index, st: Settings | None = None) -> tuple[list[LineMatch | None], dict[str, float]]:
    """readings: the text read on each line, in reading order.
    Returns one LineMatch (or None) per line, and the page vote (poem -> share)."""
    st = st or Settings()
    plains = [normalize_for_search(r or "") for r in readings]
    asked = [p if len(p.replace(" ", "")) >= st.min_chars else "" for p in plains]
    raw = index.candidates_many(asked, st.k)
    cands = [[(s, e) for s, e in cs if s >= st.min_candidate] for cs in raw]
    vote = _vote(cands)

    # Second look, only inside the page's main poems: a refrain such as «يَا رَبَّنَا يَا رَبَّنَا»
    # is in hundreds of abyat, and the copy of this page's poem may not be among the first found.
    main = {p for p, share in sorted(vote.items(), key=lambda x: -x[1])[:st.main_poems] if share >= st.main_share}
    if main:
        extra = index.candidates_many(asked, st.k, main)
        for cs, more in zip(cands, extra):
            have = {e for _, e in cs}
            cs += [(s, e) for s, e in more if s >= st.min_candidate and e not in have]

    # Viterbi over the lines. A state is one candidate of the line, or None (no match).
    # "None" carries the last real entry along, so one unreadable line does not break the chain.
    # best[j] = (total, path, last real entry)
    prev_states: list[tuple[float, list, Entry | None]] = [(0.0, [], None)]
    for cs in cands:
        states = []
        options = [(None, st.none_score)] + [(e, s + st.poem_bonus * vote.get(e.poem, 0.0)) for s, e in cs]
        for e, emit in options:
            best = None
            for total, path, last in prev_states:
                t = total + emit + (_link(last, e, st) if e is not None else 0.0)
                if best is None or t > best[0]:
                    best = (t, path + [e], e if e is not None else last)
            states.append(best)
        # keep the strongest few paths per distinct "last entry" so the search stays small
        states.sort(key=lambda x: -x[0])
        kept, seen = [], set()
        for s in states:
            key = s[2]
            if key not in seen:
                seen.add(key)
                kept.append(s)
            if len(kept) >= 50:
                break
        prev_states = kept
    path = max(prev_states, key=lambda x: x[0])[1]

    out: list[LineMatch | None] = []
    for e, cs, plain in zip(path, cands, asked):
        own = next((s for s, c in cs if c == e), 0.0) if e is not None else 0.0
        if e is not None and own >= st.accept:
            fitted = fit_prose(e, plain)
            if fitted and fitted[1] >= own:
                e, own = fitted
        out.append(LineMatch(e, own) if e is not None and own >= st.accept else None)
    return out, vote


def confirmed_poems(matches: list[LineMatch | None], vote: dict[str, float], readable: int,
                    st: Settings | None = None) -> set[str]:
    """The poems (and suras, "Q002") the page as a whole supports: at least one of their abyat (or verse
    pieces) matched on the page, and a real share of the vote of all the page's lines (match_page's
    second result).
    readable: how many lines of the page had something to match (see readable_count)."""
    st = st or Settings()
    best: dict[str, float] = {}
    count: collections.Counter = collections.Counter()
    for m in matches:
        if m and m.entry.kind in SOURCE_KINDS:
            best[m.entry.poem] = max(best.get(m.entry.poem, 0.0), m.score)
            count[m.entry.poem] += 1
    if readable <= st.single_lines:
        return {p for p, score in best.items() if score >= st.single_score}
    from .quran import is_sura_code

    # poems by the page vote; suras by their run of lines only (one verse strongly matched on a badly read
    # khassida page could win the vote alone: measured on 26 Dec, 8 of 1,314 khassida pages)
    out = {p for p in best
           if (not is_sura_code(p) and (vote.get(p, 0.0) >= st.confirm_vote
                                        or (count[p] >= st.run_lines and vote.get(p, 0.0) >= st.run_vote)))
           or (is_sura_code(p) and count[p] >= st.quran_lines)}
    # a page often ends one sura and starts the next: a well-matched sura next to a confirmed one is that one
    suras = {int(p[1:]) for p in out if is_sura_code(p)}
    out |= {p for p in best if is_sura_code(p) and best[p] >= 0.6 and ({int(p[1:]) - 1, int(p[1:]) + 1} & suras)}
    out.discard("Q000")               # the basmala alone says nothing about which sura or poem
    return out


def rematch_in_suras(readings: list[str], matches: list[LineMatch | None], suras: set[str], keep: set[str],
                     index, st: Settings | None = None) -> list[LineMatch | None]:
    """Once the page is known to show these suras, a line matched to anything not confirmed (a poem quoting
    the basmala or the same verse) is compared again with those suras only, and taken back if it fits."""
    st = st or Settings()
    if not suras:
        return matches
    todo = [i for i, m in enumerate(matches) if m is None or m.entry.poem not in keep]
    plains = [normalize_for_search(readings[i] or "") for i in todo]
    asked = [p if len(p.replace(" ", "")) >= st.min_chars else "" for p in plains]
    out = list(matches)
    for i, cs in zip(todo, index.candidates_many(asked, 3, suras | {"Q000"})):   # and the basmala alone
        if cs and cs[0][0] >= max(st.accept, 0.45):
            out[i] = LineMatch(cs[0][1], cs[0][0])
    return out


def readable_count(readings: list[str], st: Settings | None = None) -> int:
    """Lines long enough to be matched at all (the same rule as match_page)."""
    st = st or Settings()
    return sum(len(normalize_for_search(r or "").replace(" ", "")) >= st.min_chars for r in readings)


def poems_of(matches: list[LineMatch | None]) -> list[dict]:
    """The poems the matched lines belong to, most lines first, with the abyat seen.
    Only abyat count: prose such as the basmala or the salawat is shared by many poems,
    so a prose match says little about which poem is on the photo."""
    by = collections.defaultdict(list)
    for m in matches:
        if m and m.entry.kind == "bayt":
            by[m.entry.poem].append(m)
    out = [{"code": p, "abyat": sorted({m.entry.bayt_number for m in ms if m.entry.bayt_number}),
            "lines": len(ms), "score": round(sum(m.score for m in ms) / len(ms), 3)}
           for p, ms in by.items()]
    out.sort(key=lambda x: (-x["lines"], -x["score"]))
    return out


def suras_of(matches: list[LineMatch | None]) -> list[dict]:
    """The suras the matched lines belong to, most lines first, with the verses seen (0 = basmala)."""
    by = collections.defaultdict(list)
    for m in matches:
        if m and m.entry.kind == "quran" and m.entry.poem != "Q000":
            by[m.entry.poem].append(m)
    out = []
    for code, ms in by.items():
        verses = [v for m in ms for v in (m.entry.bayt_number, m.entry.last) if v]
        out.append({"code": code, "sura": int(code[1:]), "first_verse": min(verses, default=0),
                    "last_verse": max(verses, default=0), "lines": len(ms),
                    "score": round(sum(m.score for m in ms) / len(ms), 3)})
    out.sort(key=lambda x: (-x["lines"], -x["score"]))
    return out


# ---------------------------------------------------------------- the catchword
# Booklets and manuscripts repeat, at the foot of a page, the first words of the next page (a catchword,
# «مَعَ سَلَامٍ لَا» under D02K144 bayt 1372). Matched alone, those two or three words find any hemistich
# that begins the same way, in any poem. They are recognised by where they stand, and given as the start
# of the bayt that follows the page's last bayt.
CATCHWORD_WORDS = 4      # at most this many words read
CATCHWORD_WIDTH = 0.45   # at most this share of the median width of the page's other lines


def catchword_line(boxes: list[tuple[float, float, float, float] | None], readings: list[str]) -> int | None:
    """The index of the page's catchword, if its last line looks like one: short, narrow, below all the others.
    boxes: (x0, y0, x1, y1) of each line, in reading order (None when a line has no outline)."""
    if len(boxes) < 3 or boxes[-1] is None:
        return None
    x0, y0, x1, y1 = boxes[-1]
    others = [b for b in boxes[:-1] if b is not None]
    if len(others) < 2 or not 0 < len(normalize_for_search(readings[-1] or "").split()) <= CATCHWORD_WORDS:
        return None
    widths = sorted(b[2] - b[0] for b in others)
    mid = (y0 + y1) / 2
    if x1 - x0 <= CATCHWORD_WIDTH * widths[len(widths) // 2] and all(mid > (b[1] + b[3]) / 2 for b in others):
        return len(boxes) - 1
    return None


def catchword_match(reading: str, matches: list[LineMatch | None], keep: set[str], index,
                    min_score: float = 0.5) -> LineMatch | None:
    """The first words of the bayt after the last bayt matched on the page (in a confirmed poem), if the
    catchword's reading fits them."""
    last = next((m.entry for m in reversed(matches) if m and m.entry.kind == "bayt" and m.entry.poem in keep
                 and m.entry.bayt_number), None)
    plain = normalize_for_search(reading or "")
    if last is None or not plain:
        return None
    nxt = [e for e in index.bayt(last.poem, last.bayt_number + 1) if e.hemistich == 0]
    if not nxt:
        return None
    e = nxt[0]
    shown = e.text.split()
    words = [(w, normalize_for_search(w)) for w in shown]
    words = [(w, p) for w, p in words if p]
    q, n = trigrams(plain), len(plain.split())
    best = max(((similarity(q, trigrams(" ".join(p for _, p in words[:k]))), -abs(k - n), k)
                for k in range(1, min(len(words), n + 2) + 1)), default=None)
    if best is None or best[0] < min_score:
        return None
    k = best[2]
    p = " ".join(p for _, p in words[:k])
    return LineMatch(replace(e, text=" ".join(w for w, _ in words[:k]), plain=p, parts=(p,), grams=trigrams(p)),
                     best[0])
