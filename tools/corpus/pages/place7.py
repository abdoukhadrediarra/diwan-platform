"""Rows (page lines) -> paragraphs of the review text, keeping the order; then where each band falls."""
import pickle, sys, os, collections, json
sys.path.insert(0, r"C:/Users/Abdou Khadre Diarra/Documents/Documents/Documents/Github/Diwan/diwan-platform/tools/corpus")
import segment_diwan as S
from rows7 import REVIEW

def place(d):
    data = pickle.load(open(f"rows{d}.pkl", "rb"))
    rows = data["rows"]
    paras = S.load(REVIEW.format(d))
    post = collections.defaultdict(list)
    for j, o in enumerate(paras):
        for g in o.g:
            post[g].append(j)
    N = len(paras)
    tree = [(0.0, -1)] * (N + 1)
    def query(j):
        best, i = (0.0, -1), j
        while i > 0:
            if tree[i][0] > best[0]: best = tree[i]
            i -= i & -i
        return best
    def update(j, v):
        i = j + 1
        while i <= N:
            if v[0] > tree[i][0]: tree[i] = v
            i += i & -i
    nodes = []
    for ri, (page, kind, y, text, bi) in enumerate(rows):
        g = S.grams(S.norm(text))
        if len(g) < 4: continue
        votes = collections.Counter()
        for x in g:
            ids = post.get(x, ())
            if len(ids) < 1500: votes.update(ids)
        cands = sorted(((len(g & paras[j].g) / len(g), j) for j, _ in votes.most_common(25)), reverse=True)[:5]
        news = []
        for s, j in cands:
            if s < 0.45: continue
            prev = query(j + 1) if kind != "bayt" else query(j)    # prose lines: several rows in one paragraph
            news.append((prev[0] + s, j, prev[1]))
        for v, j, parent in news:
            nodes.append((ri, j, parent)); update(j, (v, len(nodes) - 1))
    match = [None] * len(rows)
    k = query(N)[1]
    while k >= 0:
        ri, j, parent = nodes[k]; match[ri] = j; k = parent
    return paras, rows, match, data["rules"]

if __name__ == "__main__":
    d = int(sys.argv[1])
    paras, rows, match, bands = place(d)
    got = [m for m in match if m is not None]
    print(f"rows matched {len(got)}/{len(rows)}; paragraphs reached {len(set(got))}/{len(paras)} "
          f"(abyat {len({m for m in got if paras[m].bayt})}/{sum(o.bayt for o in paras)})")
    # band events: last bayt paragraph before the band, first after, prose paragraphs inside
    events, seen = [], set()
    for page, y in bands:                 # here: the inner horizontal rules
        idx = [i for i, r in enumerate(rows) if r[0] == page]
        above = [i for i in idx if rows[i][2] < y]
        cut = (above[-1] + 1) if above else (idx[0] if idx else 0)
        before = [match[i] for i in range(cut) if match[i] is not None and paras[match[i]].bayt]
        after = [match[i] for i in range(cut, len(rows)) if match[i] is not None and paras[match[i]].bayt][:1]
        a, b = (before[-1] if before else None), (after[0] if after else None)
        if (a, b) in seen:
            continue
        seen.add((a, b))
        events.append({"page": page, "band": (int(y), int(y)), "a": a, "b": b, "inside": []})
    json.dump({"events": events, "match": match}, open(f"events{d}.json", "w"))
    c = collections.Counter()
    for e in events:
        if e["a"] is None or e["b"] is None: c["edge"] += 1; continue
        between = [j for j in range(e["a"] + 1, e["b"]) if not paras[j].bayt]
        c["prose between" if between else ("no prose between" if e["b"] == e["a"] + 1 else "abyat between?")] += 1
    print(dict(c))
