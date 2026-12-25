from django.test import SimpleTestCase

from apps.exports.builders.wolofal_fit import WIDTHS, fit, width_em

SHORT = "عُذْتُ بِرَبِّي"
LONG = "عُذْتُ بِرَبِّيَ وَإِنَّهُ الْمُعِينْ مِنْ كُلِّ مَا سَاءَ وَمِنْ كُلِّ لَعِينْ"


class WolofalFitTests(SimpleTestCase):
    def test_marks_take_no_width(self):
        self.assertAlmostEqual(width_em("بِسْمِ"), width_em("بسم"), places=6)

    def test_short_line_keeps_the_normal_width_and_size(self):
        self.assertEqual(fit(SHORT, 19, 54), ("Wolofal", 19))

    def test_narrower_width_before_smaller_size(self):
        em = width_em(LONG)
        column_mm = em * 19 * 0.85 / 72 * 25.4        # too narrow for 128 and 144, wide enough for 160
        family, size = fit(LONG, 19, column_mm)
        self.assertEqual((family, size), ("Wolofal 160", 19))

    def test_shrinks_only_after_the_narrowest_width(self):
        family, size = fit(LONG, 19, 20)
        self.assertEqual(family, WIDTHS[-1][0])
        self.assertLess(size, 19)
        self.assertGreaterEqual(size, 10)
