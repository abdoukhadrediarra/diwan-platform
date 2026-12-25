"""
python manage.py eval_image_match READINGS.jsonl [...] [--corpus ../corpus-json]

Measures search by photo (apps/corpus/image_match.py) on saved readings, without the models
and without the database. Each READINGS line is a page:
    {"page": ..., "lines": [{"gt": "true text", "pred": "what the model read"}, ...]}
(the files of the 19 Dec photo-search test have this shape).

The true text says which hemistich each line really is (when it is in the corpus at all);
the reading is then matched as the website would, and the two are compared.
"""
import collections
import json
import re

from django.core.management.base import BaseCommand

from apps.corpus.arabic import normalize_for_search
from apps.corpus.image_match import MemoryIndex, Settings, match_page, similarity


def same(pred, truth) -> bool:
    """The prediction shows the true hemistich (itself, or the whole bayt holding it),
    or, for prose, a piece of the same prose line."""
    if truth.kind != "bayt" or pred.kind != "bayt":
        # prose: right if it is the same prose line, or the same words (a basmala is the same basmala
        # whichever poem it opens)
        return (truth.poem == pred.poem and truth.position == pred.position) or similarity(truth.grams, pred.grams) >= 0.6
    return truth.plain == pred.plain or truth.plain in pred.parts or pred.plain in truth.parts


class Command(BaseCommand):
    help = "Measure photo matching on saved readings (no model, no database needed)."

    def add_arguments(self, parser):
        parser.add_argument("readings", nargs="+")
        parser.add_argument("--corpus", default="../corpus-json")
        parser.add_argument("--min-lines", type=int, default=4)
        for name, default in vars(Settings()).items():
            parser.add_argument("--" + name.replace("_", "-"), type=type(default), default=default)

    def handle(self, *args, **o):
        st = Settings(**{k: o[k] for k in vars(Settings())})
        index = MemoryIndex.from_corpus_json(o["corpus"])
        self.stdout.write(f"entries {len(index.entries)}  settings {vars(st)}")

        books = collections.defaultdict(collections.Counter)
        for path in o["readings"]:
            with open(path, encoding="utf-8") as f:
                pages = [json.loads(x) for x in f if x.strip()]
            for page in pages:
                lines = [l for l in page["lines"] if l.get("gt") and l.get("pred") is not None]
                if len(lines) < o["min_lines"]:
                    continue
                book = re.sub(r"_p(age_)?\d+\.xml$", "", page["page"])
                b = books[book]
                b["pages"] += 1
                truth = []
                for l in lines:
                    c = index.candidates(normalize_for_search(l["gt"]), 1)
                    truth.append(c[0][1] if c and c[0][0] >= 0.6 else None)
                matches, _ = match_page([l["pred"] for l in lines], index, st)
                for l, t, m in zip(lines, truth, matches):
                    alone = index.candidates(normalize_for_search(l["pred"]), 1)
                    alone = alone[0][1] if alone and alone[0][0] >= st.accept else None
                    if t is None:                       # line not in the corpus
                        b["outside"] += 1
                        b["outside_matched"] += m is not None
                        continue
                    if t.kind != "bayt":
                        b["prose"] += 1
                        b["prose_exact"] += m is not None and same(m.entry, t)
                        continue
                    b["lines"] += 1
                    b["alone_exact"] += alone is not None and same(alone, t)
                    b["exact"] += m is not None and same(m.entry, t)
                    b["wrong"] += m is not None and not same(m.entry, t)
                    b["none"] += m is None

        def pct(a, n):
            return f"{100 * a / max(1, n):5.1f}%"

        head = f"{'book':28} pages abyat | alone exact | page exact  wrong  no match | outside: matched | prose: right"
        self.stdout.write(head)
        tot = collections.Counter()
        for book, b in sorted(books.items()):
            tot.update(b)
            self.stdout.write(f"{book[:28]:28} {b['pages']:5} {b['lines']:6} | {pct(b['alone_exact'], b['lines'])} "
                              f"| {pct(b['exact'], b['lines'])} {pct(b['wrong'], b['lines'])} {pct(b['none'], b['lines'])}"
                              f" | {b['outside']:5}: {pct(b['outside_matched'], b['outside'])} | {b['prose']:4}: {pct(b['prose_exact'], b['prose'])}")
        b = tot
        self.stdout.write(f"{'ALL':28} {b['pages']:5} {b['lines']:6} | {pct(b['alone_exact'], b['lines'])} "
                          f"| {pct(b['exact'], b['lines'])} {pct(b['wrong'], b['lines'])} {pct(b['none'], b['lines'])}"
                          f" | {b['outside']:5}: {pct(b['outside_matched'], b['outside'])} | {b['prose']:4}: {pct(b['prose_exact'], b['prose'])}")
