"""python manage.py test apps.corpus.tests.test_transcription   (needs no database)"""
from django.test import SimpleTestCase

from apps.corpus.transcription import transcribe_hemistich


class AllahTest(SimpleTestCase):
    def test_alif_written_with_its_fatha(self):
        # diwan 6 writes «اَللَّهُ»: the import failed on it (KeyError) until 26 Dec 2026
        self.assertEqual(transcribe_hemistich("اَللَّهُ أَكْبَرُ"), transcribe_hemistich("اللَّهُ أَكْبَرُ"))

    def test_prefix_kept(self):
        self.assertEqual(transcribe_hemistich("وَاللَّهُ"), "wallâhou")


class HeaderLetterTest(SimpleTestCase):
    def test_harf_names_the_next_word(self):
        from apps.corpus.arabic import header_letter
        self.assertEqual(header_letter("حَرْفُ الْأَلِفِ"), header_letter("الْأَلِفُ"))
        self.assertEqual(header_letter("حَرْفُ الشِّينِ الْمُعْجَمَةِ"), "ش")
        self.assertIsNone(header_letter("حَرْفٌ مِنْ كِتَابٍ"))

    def test_harf_la_is_lam_alif(self):
        from apps.corpus.arabic import header_letter
        self.assertEqual(header_letter("حَرْفُ لَا"), "لا")
        self.assertIsNone(header_letter("لَا إِلَهَ إِلَّا اللَّهُ"))
