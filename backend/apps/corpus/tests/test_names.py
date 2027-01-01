from types import SimpleNamespace

from django.test import SimpleTestCase

from apps.corpus.names import DIWAN_LATIN, diwan_url_slug, latin_slug, poem_url_slug


class LatinSlugTests(SimpleTestCase):
    def test_accents_apostrophes_and_spaces(self):
        self.assertEqual(latin_slug("a'oûzou billâhi minach chaytânir rajîmi waqad a'âzanî minhou"),
                         "aouzou-billahi-minach-chaytanir-rajimi-waqad")

    def test_word_limit_and_empty(self):
        self.assertEqual(latin_slug("one two three", max_words=2), "one-two")
        self.assertEqual(latin_slug(""), "")
        self.assertEqual(latin_slug("ـ ـ"), "")

    def test_addresses_keep_the_number_first(self):
        poem = SimpleNamespace(slug="008", title_latin="a'oûzou billâhi")
        self.assertEqual(poem_url_slug(poem), "008-aouzou-billahi")
        self.assertEqual(poem_url_slug(SimpleNamespace(slug="009", title_latin="")), "009")
        diwan = SimpleNamespace(slug="diwan-01", title_latin=DIWAN_LATIN[1])
        self.assertEqual(diwan_url_slug(diwan), "diwan-01-diwan-al-qouraniyya")

    def test_every_diwan_has_a_latin_name(self):
        self.assertEqual([n for n in sorted(DIWAN_LATIN) if n < 100], [1, 2, 3, 4, 5, 6, 7, 11])
