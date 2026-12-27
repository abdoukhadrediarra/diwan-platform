"""python manage.py test apps.corpus.tests.test_image_match   (needs no database)"""
from django.test import SimpleTestCase

from apps.corpus.image_match import (LineMatch, MemoryIndex, catchword_line, catchword_match, confirmed_poems,
                                     entries_of_bayt, entries_of_line, match_page, poems_of)

POEM_A = [  # D09K01, five abyat
    ("حَمِدْتُ رَبِّي خَالِقَ الْأَكْوَانِ", "مُنَزِّلَ الْفُرْقَانِ وَالْبَيَانِ"),
    ("ثُمَّ صَلَاتُهُ عَلَى الْمُخْتَارِ", "مُحَمَّدٍ وَآلِهِ الْأَطْهَارِ"),
    ("وَبَعْدُ فَالْعِلْمُ سِرَاجُ الْقَلْبِ", "يَهْدِي إِلَى طَرِيقِ قُرْبِ الرَّبِّ"),
    ("فَاطْلُبْهُ بِالْجِدِّ وَبِالتَّوَاضُعِ", "وَاتْرُكْ سَبِيلَ الْكِبْرِ وَالتَّنَازُعِ"),
    ("وَاعْمَلْ بِهِ تَنْجُ مِنَ الْعَذَابِ", "وَتَلْقَ رَبَّكَ بِلَا ارْتِيَابِ"),
]
POEM_B = [  # D09K02, two abyat
    ("يَا سَائِلًا عَنْ طَيْبَةَ الْغَرَّاءِ", "هِيَ الَّتِي فَاقَتْ عَلَى الْأَرْجَاءِ"),
    ("سَكَنَهَا خَيْرُ الْوَرَى الْمُشَفَّعُ", "فَنُورُهَا فِي كُلِّ قُطْرٍ يَسْطَعُ"),
]


def index():
    entries = []
    for code, poem in (("D09K01", POEM_A), ("D09K02", POEM_B)):
        for n, (sadr, ajz) in enumerate(poem, 1):
            entries += entries_of_bayt(code, n, [sadr, ajz], 2)
    return MemoryIndex(entries)


class EntriesTest(SimpleTestCase):
    def test_hemistichs_and_whole_bayt(self):
        es = entries_of_bayt("D09K01", 3, list(POEM_A[2]), 2)
        self.assertEqual([e.hemistich for e in es], [0, 1, None])
        self.assertEqual([(e.start, e.end) for e in es], [(24, 24), (25, 25), (24, 25)])
        self.assertNotIn("\u064e", es[0].plain)          # no tashkeel in the compared text


class MatchPageTest(SimpleTestCase):
    def setUp(self):
        self.idx = index()

    def test_clean_page_in_order(self):
        reads = [h for bayt in POEM_A[1:4] for h in bayt]
        matches, vote = match_page(reads, self.idx)
        got = [(m.entry.poem, m.entry.bayt_number, m.entry.hemistich) for m in matches]
        self.assertEqual(got, [("D09K01", 2, 0), ("D09K01", 2, 1), ("D09K01", 3, 0),
                               ("D09K01", 3, 1), ("D09K01", 4, 0), ("D09K01", 4, 1)])
        self.assertEqual(max(vote, key=vote.get), "D09K01")

    def test_whole_bayt_on_one_line(self):
        matches, _ = match_page([" ".join(POEM_A[0]), " ".join(POEM_A[1])], self.idx)
        self.assertEqual([(m.entry.bayt_number, m.entry.hemistich) for m in matches], [(1, None), (2, None)])

    def test_bad_reading_with_letters_lost(self):
        # what a model may read: letters dropped and confused, no tashkeel
        reads = ["حمدت ربي خالق الاكوان", "منزل الفرقان والبيان", "ثم صلانه علي المختار", "محمد واله الاطهار"]
        reads[2] = "ثم صلا عل لمخنار"
        matches, _ = match_page(reads, self.idx)
        self.assertEqual((matches[2].entry.bayt_number, matches[2].entry.hemistich), (2, 0))

    def test_prose_line_matches_its_prose_not_a_bayt(self):
        idx = MemoryIndex(self.idx.entries + entries_of_line(
            "D09K01", 0, "prose", None, ["بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ وَصَلَّى اللَّهُ عَلَى سَيِّدِنَا مُحَمَّدٍ وَآلِهِ وَصَحْبِهِ وَسَلَّمَ تَسْلِيمًا"]))
        matches, _ = match_page(["وصلي الله علي سيدنا محمد واله", "حمدت ربي خالق الاكوان"], idx)
        self.assertEqual((matches[0].entry.kind, matches[0].entry.position), ("prose", 0))
        self.assertEqual(matches[1].entry.bayt_number, 1)

    def test_text_outside_the_corpus_is_not_matched(self):
        matches, _ = match_page(["كتبه الفقير الى ربه في شهر رمضان", "حمدت ربي خالق الاكوان"], self.idx)
        self.assertIsNone(matches[0])
        self.assertIsNotNone(matches[1])

    def test_page_with_end_of_one_poem_and_start_of_next(self):
        reads = list(POEM_A[4]) + list(POEM_B[0])
        matches, _ = match_page(reads, self.idx)
        self.assertEqual([m.entry.poem for m in matches], ["D09K01", "D09K01", "D09K02", "D09K02"])
        self.assertEqual([p["code"] for p in poems_of(matches)], ["D09K01", "D09K02"])


class ConfirmedPoemsTest(SimpleTestCase):
    """The page decides which poems are on it, from the vote of all its lines."""

    def setUp(self):
        self.idx = index()

    def test_clean_page_confirms_its_poem(self):
        reads = [h for bayt in POEM_A[1:4] for h in bayt]
        matches, vote = match_page(reads, self.idx)
        self.assertEqual(confirmed_poems(matches, vote, len(reads)), {"D09K01"})

    def test_quotes_spread_over_many_poems_confirm_none(self):
        # a page of the Qur'an: each line matches a quotation in a different poem, one of them a bayt
        bayt = next(e for e in self.idx.entries if e.poem == "D09K02" and e.kind == "bayt")
        matches = [LineMatch(bayt, 0.62), None, None, None, None, None]
        vote = {"D09K02": 0.08, "D01K57": 0.3, "D01K83": 0.3, "D02K10": 0.32}
        self.assertEqual(confirmed_poems(matches, vote, readable=6), set())

    def test_photo_of_one_bayt(self):
        bayt = next(e for e in self.idx.entries if e.poem == "D09K02" and e.kind == "bayt")
        self.assertEqual(confirmed_poems([LineMatch(bayt, 0.8)], {"D09K02": 1.0}, readable=1), {"D09K02"})
        self.assertEqual(confirmed_poems([LineMatch(bayt, 0.35)], {"D09K02": 1.0}, readable=1), set())


PROSE = "بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ وَصَلَّى اللَّهُ عَلَى سَيِّدِنَا وَمَوْلَانَا مُحَمَّدٍ وَعَلَى آلِهِ وَصَحْبِهِ وَسَلَّمَ تَسْلِيمًا كَمَا خَاطَبَهُ مَنْ قَالَ"


class FitProseTest(SimpleTestCase):
    def test_each_line_gets_its_own_words(self):
        # D02K04, 26 Dec: the fixed pieces gave «وَصَلَّى اللَّهُ عَلَى» to the first two lines
        idx = MemoryIndex(index().entries + entries_of_line("D09K01", 0, "prose", None, [PROSE]))
        matches, _ = match_page(["بسم الله الرحمن الرحيم وصلى الله", "على سيدنا ومولانا محمد وعلى آله",
                                 "حمدت ربي خالق الاكوان"], idx)
        self.assertEqual(matches[0].entry.text, "بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ وَصَلَّى اللَّهُ")
        self.assertEqual(matches[1].entry.text, "عَلَى سَيِّدِنَا وَمَوْلَانَا مُحَمَّدٍ وَعَلَى آلِهِ")
        self.assertEqual(matches[1].score, 1.0)

    def test_reading_longer_than_the_whole_line(self):
        # ancient diwans, 27 Dec: a reading 3+ words longer than the corpus prose line has no window to cut
        from apps.corpus.image_match import fit_prose
        e = entries_of_line("D09K01", 0, "prose", None, ["حسبنا الله"])[0]
        self.assertIsNone(fit_prose(e, "حسبنا الله ونعم الوكيل نعم المولى ونعم النصير"))


class CatchwordTest(SimpleTestCase):
    BOXES = [(100, 100, 900, 180), (100, 200, 900, 280), (100, 300, 900, 380), (150, 400, 300, 440)]

    def test_short_line_under_the_page(self):
        self.assertEqual(catchword_line(self.BOXES, ["a b c", "d e f", "g h i", "ثم صلاته"]), 3)

    def test_full_last_line_is_not_one(self):
        boxes = self.BOXES[:3] + [(100, 400, 880, 480)]
        self.assertIsNone(catchword_line(boxes, ["a", "b", "c", "ثم صلاته"]))

    def test_given_as_the_start_of_the_next_bayt(self):
        idx = index()
        matches, _ = match_page(list(POEM_A[0]), idx)
        m = catchword_match("ثم صلاته", matches, {"D09K01"}, idx)
        self.assertEqual((m.entry.bayt_number, m.entry.hemistich, m.entry.text), (2, 0, "ثُمَّ صَلَاتُهُ"))
        self.assertIsNone(catchword_match("فنورها في كل", matches, {"D09K01"}, idx))
