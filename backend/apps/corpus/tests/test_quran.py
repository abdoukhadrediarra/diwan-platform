"""python manage.py test apps.corpus.tests.test_quran   (needs no database)"""
from django.test import SimpleTestCase

from apps.corpus.arabic import normalize_for_search
from apps.corpus.image_match import (MemoryIndex, confirmed_poems, entry_of_piece, match_page, readable_count,
                                     rematch_in_suras, suras_of)
from apps.corpus.quran import Sura, Verse, all_pieces, check, is_sura_code, pieces_of, quran_plain, sura_code

from .test_image_match import POEM_A, index

BASMALA = "بِسْمِ اِ۬للَّهِ اِ۬لرَّحْمَٰنِ اِ۬لرَّحِيمِ"
# al-Fatiha as the KFGQPC Warsh text writes it (small alefs, the Warsh signs); 6 verses here, for the test
FATIHA = Sura(1, "سُورَةُ اُ۬لْفَاتِحَةِ", [Verse(1, 0, BASMALA)] + [Verse(1, i, t) for i, t in enumerate([
    "اِ۬لْحَمْدُ لِلهِ رَبِّ اِ۬لْعَٰلَمِينَ", "اَ۬لرَّحْمَٰنِ اِ۬لرَّحِيمِ", "مَلِكِ يَوْمِ اِ۬لدِّينِۖ",
    "إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُۖ", "اِ۪هْدِنَا اَ۬لصِّرَٰطَ اَ۬لْمُسْتَقِيمَ",
    "صِرَٰطَ اَ۬لذِينَ أَنْعَمْتَ عَلَيْهِمْ غَيْرِ اِ۬لْمَغْضُوبِ عَلَيْهِمْ وَلَا اَ۬لضَّآلِّينَ"], 1)])


def index_with_fatiha() -> MemoryIndex:
    pieces = all_pieces([FATIHA])
    return MemoryIndex(index().entries + [entry_of_piece(p.sura, p.first, p.last, p.start, p.size, p.text, p.plain)
                                          for p in pieces])


class QuranTextTest(SimpleTestCase):
    def test_small_alef_and_full_alef_compare_alike(self):
        self.assertEqual(quran_plain(normalize_for_search("اِ۬لْعَٰلَمِينَ")), quran_plain(normalize_for_search("الْعَالَمِينَ")))
        self.assertEqual(quran_plain(normalize_for_search("اَ۬لرَّحْمَٰنِ")), quran_plain(normalize_for_search("الرَّحْمَنِ")))
        self.assertEqual(normalize_for_search("فِے"), "في")                    # yeh barree

    def test_pieces_know_their_verses(self):
        ps = pieces_of(FATIHA)
        self.assertEqual({p.size for p in ps}, {6, 9, 12})
        first = next(p for p in ps if p.start == 0 and p.size == 6)
        self.assertEqual((first.first, first.last), (0, 1))                  # the basmala (4 words), then verse 1
        self.assertEqual(max(p.last for p in ps), 6)

    def test_check_refuses_an_incomplete_source(self):
        with self.assertRaises(ValueError):
            check([FATIHA])

    def test_codes(self):
        self.assertEqual(sura_code(2), "Q002")
        self.assertTrue(is_sura_code("Q114"))
        self.assertFalse(is_sura_code("Q000"))                                # the basmala alone
        self.assertFalse(is_sura_code("D01K02"))


class QuranPageTest(SimpleTestCase):
    def setUp(self):
        self.idx = index_with_fatiha()

    def verdict(self, reads):
        m, vote = match_page(reads, self.idx)
        conf = confirmed_poems(m, vote, readable_count(reads))
        suras = {c for c in conf if is_sura_code(c)}
        return conf, rematch_in_suras(reads, m, suras, conf, self.idx)

    def test_page_of_the_quran_is_recognised(self):
        # as a copyist writes it: full alefs, no Warsh signs
        reads = ["بسم الله الرحمن الرحيم", "الحمد لله رب العالمين الرحمن الرحيم", "ملك يوم الدين اياك نعبد واياك نستعين",
                 "اهدنا الصراط المستقيم صراط الذين انعمت عليهم", "غير المغضوب عليهم ولا الضالين"]
        conf, m = self.verdict(reads)
        self.assertEqual(conf, {"Q001"})
        self.assertEqual(m[0].entry.poem, "Q000")                             # the basmala, as itself
        q = suras_of(m)[0]
        self.assertEqual(q["sura"], 1)
        self.assertLessEqual(q["first_verse"], 2)        # a piece may start a word into the line
        self.assertEqual(q["last_verse"], 6)

    def test_khassida_page_stays_a_khassida(self):
        reads = [h for bayt in POEM_A[1:4] for h in bayt]
        conf, _ = self.verdict(reads)
        self.assertEqual(conf, {"D09K01"})
