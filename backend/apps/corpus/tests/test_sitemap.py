from django.test import TestCase, override_settings

from apps.corpus.models import Diwan, Poem, Status


class SitemapTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        d1 = Diwan.objects.create(number=1, slug="diwan-01", title="ديوان")
        Diwan.objects.create(number=2, slug="diwan-02", title="ديوان")
        Poem.objects.create(diwan=d1, number=8, code="D01K08", slug="008", title="t", incipit="i",
                            status=Status.PUBLISHED)
        Poem.objects.create(diwan=d1, number=9, code="D01K09", slug="009", title="t", incipit="i",
                            status=Status.DRAFT)

    def get(self, query=""):
        return self.client.get("/api/v1/sitemap.xml" + query)

    def test_lists_pages_and_published_poems_only(self):
        r = self.get("?base=https://diwan.example")
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r["Content-Type"], "application/xml; charset=utf-8")
        body = r.content.decode()
        for loc in ("https://diwan.example/", "https://diwan.example/diwans",
                    "https://diwan.example/diwans/diwan-01", "https://diwan.example/diwans/diwan-02",
                    "https://diwan.example/diwans/diwan-01/008"):
            self.assertIn(f"<loc>{loc}</loc>", body)
        self.assertNotIn("/009", body)
        self.assertIn("<lastmod>", body)

    def test_refuses_anything_but_a_bare_origin(self):
        for bad in ("", "?base=javascript:alert(1)", "?base=https://x.example/path",
                    "?base=https://user@x.example", "?base=ftp://x.example"):
            self.assertEqual(self.get(bad).status_code, 400, bad)

    @override_settings(SITE_URL="https://site.example")
    def test_falls_back_to_setting(self):
        self.assertIn("<loc>https://site.example/</loc>", self.get().content.decode())
