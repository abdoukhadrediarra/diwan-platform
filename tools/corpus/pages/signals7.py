"""For each prose run between abyat of the review text: does the page show a separator there?
"bar": an inner horizontal rule, or a full-width band (column rule stopped) holding one of the run's lines;
"none": the run's lines were found on a page, with neither; "unknown": not found on any page."""
import json, sys, pickle, collections
sys.path.insert(0, r"C:/Users/Abdou Khadre Diarra/Documents/Documents/Documents/Github/Diwan/diwan-platform/tools/corpus")
import segment_diwan as S
from rows7 import REVIEW

d = int(sys.argv[1])
paras = S.load(REVIEW.format(d))
ev = json.load(open(f"events{d}.json"))
match = ev["match"]
data = pickle.load(open(f"rows{d}.pkl", "rb"))
rows = data["rows"]
out = {}
for j0, j1 in S.runs(paras):
    ruled = any(e["a"] is not None and e["b"] is not None and e["a"] < j0 and j1 < e["b"] for e in ev["events"])
    mine = [i for i, m in enumerate(match) if m is not None and j0 <= m <= j1]
    banded = any(rows[i][4] is not None for i in mine)
    out[j0] = "bar" if (ruled or banded) else ("none" if mine else "unknown")
json.dump(out, open(f"signals{d}.json", "w"))
print(collections.Counter(out.values()))
