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
from dataclasses import dataclass, field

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
    (hemistich=None), or a piece of a prose line (muqaddima, title, khatima)."""
    poem: str                 # "D04K79"
    kind: str                 # "bayt", "prose" or "title"
    position: int             # Line.position inside the poem
    bayt_number: int | None   # None for prose
    hemistich: int | None     # 0 = sadr, 1 = ajz (0..3 in four-hemistich poems); None = whole bayt or prose
    text: str                 # as shown, with tashkeel ("sadr | ajz" for a whole bayt)
    plain: str                # normalized, for comparing
    parts: tuple[str, ...]    # normalized hemistichs it covers (one, or all of the bayt)
    start: int                # order inside the poem: position * STRIDE + hemistich (or word / 8 for prose)
    end: int
    grams: frozenset[str] = field(compare=False, repr=False, default=frozenset())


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
    keep = [(w, p) for w, p in zip(words, plains) if p]
    if not keep:
        return out
    starts = range(0, max(1, len(keep) - PROSE_WORDS + PROSE_STEP), PROSE_STEP) if len(keep) > PROSE_WORDS + 2 else [0]
    n = len(keep) if len(keep) <= PROSE_WORDS + 2 else PROSE_WORDS
    for i in starts:
        piece = keep[i:i + n]
        plain = " ".join(p for _, p in piece)
        o = base + min(STRIDE - 1, i * STRIDE // max(1, len(keep)))
        out.append(Entry(poem, kind, position, None, None, " ".join(w for w, _ in piece), plain, (plain,),
                         o, o, trigrams(plain)))
    return out


def entries_of_bayt(poem: str, bayt_number: int, hemistichs: list[str], per_bayt: int = 2,
                    position: int | None = None) -> list[Entry]:
    """Every hemistich of a bayt, plus the whole bayt (position defaults to the bayt number)."""
    return entries_of_line(poem, bayt_number if position is None else position, "bayt", bayt_number, hemistichs)


MATCHED_KINDS = ("bayt", "prose", "title")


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
    def from_corpus_json(cls, folder: str, published_only: bool = True) -> "MemoryIndex":
        entries = []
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
        q = trigrams(plain)
        if poems:      # only some poems: few entries, score them all
            scored = [(similarity(q, e.grams), e) for e in self.entries if e.poem in poems]
            return _top(scored, k)
        votes = collections.Counter()
        for g in q:
            ids = self.postings.get(g, ())
            if len(ids) <= self.COMMON:
                votes.update(ids)
        scored = [(similarity(q, self.entries[i].grams), self.entries[i]) for i, _ in votes.most_common(120)]
        return _top(scored, k)

    def candidates_many(self, plains: list[str], k: int = 8,
                        poems: set[str] | None = None) -> list[list[tuple[float, Entry]]]:
        return [self.candidates(p, k, poems) if p else [] for p in plains]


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

    def __init__(self, threshold: float = 0.3, rows: int = 40):
        self.threshold = threshold
        self.rows = rows

    def candidates_many(self, plains: list[str], k: int = 8,
                        poems: set[str] | None = None) -> list[list[tuple[float, Entry]]]:
        from django.db import connection, transaction

        out: list[list[tuple[float, Entry]]] = [[] for _ in plains]
        asked = [p for p in plains if p]
        if not asked:
            return out
        with transaction.atomic(), connection.cursor() as cur:
            cur.execute("SET LOCAL pg_trgm.word_similarity_threshold = %s", [self.threshold])
            only = sorted(poems) if poems else None
            cur.execute(self.SQL, [plains, only, only, self.rows])
            rows = cur.fetchall()
        by_line = collections.defaultdict(list)
        for i, *row in rows:
            by_line[i - 1].append(row)
        for i, found in by_line.items():
            q = trigrams(plains[i])
            seen, scored = set(), []
            for code, position, kind, bayt, hemistichs in found:
                for e in entries_of_line(code, position, kind, bayt, hemistichs):
                    if e not in seen:
                        seen.add(e)
                        scored.append((similarity(q, e.grams), e))
            out[i] = _top(scored, k)
        return out

    def candidates(self, plain: str, k: int = 8, poems: set[str] | None = None) -> list[tuple[float, Entry]]:
        return self.candidates_many([plain], k, poems)[0]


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
    for e, cs in zip(path, cands):
        own = next((s for s, c in cs if c == e), 0.0) if e is not None else 0.0
        out.append(LineMatch(e, own) if e is not None and own >= st.accept else None)
    return out, vote


def confirmed_poems(matches: list[LineMatch | None], vote: dict[str, float], readable: int,
                    st: Settings | None = None) -> set[str]:
    """The poems the page as a whole supports: at least one of their abyat matched on the page, and a
    real share of the vote of all the page's lines (match_page's second result).
    readable: how many lines of the page had something to match (see readable_count)."""
    st = st or Settings()
    best: dict[str, float] = {}
    count: collections.Counter = collections.Counter()
    for m in matches:
        if m and m.entry.kind == "bayt":
            best[m.entry.poem] = max(best.get(m.entry.poem, 0.0), m.score)
            count[m.entry.poem] += 1
    if readable <= st.single_lines:
        return {p for p, score in best.items() if score >= st.single_score}
    return {p for p in best
            if vote.get(p, 0.0) >= st.confirm_vote or (count[p] >= st.run_lines and vote.get(p, 0.0) >= st.run_vote)}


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
