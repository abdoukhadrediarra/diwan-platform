# Separators read on the page images (diwan 7)

The poem cutter (`../segment_diwan.py`) can take, with `--signals`, what the page images show: where a
horizontal rule or a full-width band closes a poem's abyat. Diwan 7 (الفلك المشحون) needs it: its poems
have almost no muqaddima or khatima, and the text alone cannot tell a poem's name from a line inside it.

Order (diwan N, from the folder of these scripts):

1. `python rows7.py N`: renders each PDF page, finds the inner rules (`rules.py`) and the bands where the rule
   between the columns stops (`bands.py`), and puts the lines read on the page (`work/dN/pages.jsonl` from
   the tashkeel step) in reading order: bayt rows (right + left column) and full-width lines.
2. `python place7.py N`: matches the rows to the paragraphs of `diwanN_final_review.docx`, keeping the order
   (8,900 of 8,991 abyat found for diwan 7), and places every rule between two paragraphs.
3. `python signals7.py N`: for each prose run between abyat, `bar` (a rule, or a band holding one of its lines),
   `none` or `unknown`. Only `bar` is used: a coloured scan can hide a band (page 104 of diwan 7).

Paths to the PDFs, the review files and `pages.jsonl` are written at the top of `bars.py`, `rows7.py`.
Measured 26 Dec 2026 on diwan 7: 154 prose runs with a bar; the letter headers («حَرْفُ الْأَلِفِ» ...) have none.
