"""python manage.py test apps.corpus.tests.test_image_search   (needs no database, no reading service)"""
import io
from unittest import mock

from django.core.cache import cache
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import SimpleTestCase, override_settings
from PIL import Image
from rest_framework.test import APIClient

from apps.corpus import image_search
from apps.corpus.api.views import ImageSearchThrottle
from apps.corpus.image_search import PhotoError, ReadingServiceError, prepare_photo, search_photo

from .test_image_match import POEM_A, index


def photo(size=(1200, 1600), fmt="JPEG", orientation=None) -> bytes:
    img = Image.new("RGB", size, "white")
    out = io.BytesIO()
    if orientation:
        exif = Image.Exif()
        exif[0x0112] = orientation
        img.save(out, fmt, exif=exif)
    else:
        img.save(out, fmt)
    return out.getvalue()


def fake_read(jpeg, page_type="auto"):
    """What the reading service would answer for a photo of abyat 2-3 of D09K01."""
    reads = ["ثم صلاته علي المختار", "محمد واله الاطهار", "وبعد فالعلم سراج القلب", "يهدي الي طريق قرب الرب",
             "كتبه الفقير في شهر رمضان"]
    return [{"polygon": [[10, 100 * i], [900, 100 * i], [900, 100 * i + 80.4], [10, 100 * i + 80]],
             "baseline": [[10, 100 * i + 70], [900, 100 * i + 70]], "text": t} for i, t in enumerate(reads)]


def fake_links(codes):
    return {c: {"code": c, "title": "t", "diwan": "diwan-09", "slug": c[-2:].zfill(3),
                "url": f"/diwans/diwan-09/{c[-2:].zfill(3)}"} for c in codes}


class PreparePhotoTest(SimpleTestCase):
    @override_settings(IMAGE_SEARCH_MAX_SIDE=1000)
    def test_shrinks_and_returns_jpeg(self):
        jpeg, w, h = prepare_photo(photo((3000, 4000), "PNG"))
        self.assertEqual((w, h), (750, 1000))
        self.assertEqual(Image.open(io.BytesIO(jpeg)).format, "JPEG")

    def test_turns_phone_photo_upright(self):
        _, w, h = prepare_photo(photo((1600, 1200), orientation=6))   # stored sideways, shown upright
        self.assertEqual((w, h), (1200, 1600))

    def test_refuses_what_is_not_an_image(self):
        with self.assertRaises(PhotoError):
            prepare_photo(b"%PDF-1.7 not a photo")

    def test_refuses_other_formats(self):
        with self.assertRaises(PhotoError):
            prepare_photo(photo(fmt="GIF"))


class SearchPhotoTest(SimpleTestCase):
    def test_answer_shape(self):
        out = search_photo(photo(), read=fake_read, index=index(), links=fake_links)
        self.assertEqual(out["image"], {"width": 1200, "height": 1600})
        self.assertEqual([p["code"] for p in out["poems"]], ["D09K01"])
        self.assertEqual(out["poems"][0]["abyat"], [2, 3])
        first = out["lines"][0]
        self.assertEqual(first["id"], 0)
        self.assertEqual(first["polygon"][2], [900, 80])                     # rounded to pixels
        self.assertEqual(first["match"]["bayt_number"], 2)
        self.assertEqual(first["match"]["hemistich"], 0)
        self.assertEqual(first["match"]["text"], POEM_A[1][0])               # shown with its tashkeel
        self.assertEqual(first["match"]["url"], "/diwans/diwan-09/001#bayt-2")
        self.assertEqual([l["match"]["bayt_number"] if l["match"] else None for l in out["lines"]],
                         [2, 2, 3, 3, None])

    def test_unpublished_poem_is_not_shown(self):
        out = search_photo(photo(), read=fake_read, index=index(), links=lambda codes: {})
        self.assertFalse(out["page"]["poem_found"])
        self.assertTrue(all(l["quote"] is None or l["quote"]["text"] for l in out["lines"]))
        self.assertEqual(out["poems"], [])
        self.assertTrue(all(l["match"] is None for l in out["lines"]))

    def test_latin_page_is_not_matched(self):
        latin = lambda jpeg, page_type: {"script": "latin", "lines": [
            {"polygon": [[0, 0], [9, 0], [9, 9]], "baseline": [[0, 5], [9, 5]], "text": "Cheikh Ahmadou Bamba"}]}
        out = search_photo(photo(), read=latin, index=index(), links=fake_links)
        self.assertEqual(out["page"], {"poem_found": False, "kind": "latin"})
        self.assertEqual((out["poems"], out["quran"]), ([], []))
        self.assertEqual(out["lines"][0]["read"], "Cheikh Ahmadou Bamba")
        self.assertIsNone(out["lines"][0]["match"])


@override_settings(INFERENCE_URL="http://reader.test", INFERENCE_TOKEN="t")
class ImageSearchEndpointTest(SimpleTestCase):
    url = "/api/v1/search/image/"

    def setUp(self):
        cache.clear()
        self.client = APIClient()
        patcher = mock.patch.object(image_search, "search_photo", wraps=lambda data, page_type="auto": search_photo(
            data, page_type, read=fake_read, index=index(), links=fake_links))
        self.search = patcher.start()
        self.addCleanup(patcher.stop)
        # DRF reads the rates when the class is loaded: set them on the class
        rates = mock.patch.object(ImageSearchThrottle, "THROTTLE_RATES", {"image_search": "3/hour"})
        rates.start()
        self.addCleanup(rates.stop)

    def post(self, data=None, name="p.jpg"):
        files = {} if data is None else {"image": SimpleUploadedFile(name, data, "image/jpeg")}
        return self.client.post(self.url, files, format="multipart")

    def test_ok(self):
        r = self.post(photo())
        self.assertEqual(r.status_code, 200, r.content)
        self.assertEqual(r.json()["lines"][2]["match"]["bayt_number"], 3)

    def test_no_photo(self):
        self.assertEqual(self.post().status_code, 400)

    def test_not_a_photo(self):
        self.assertEqual(self.post(b"hello", "p.txt").status_code, 400)

    @override_settings(IMAGE_SEARCH_MAX_MB=0.001)
    def test_too_big(self):
        self.assertEqual(self.post(photo()).status_code, 413)

    @override_settings(INFERENCE_URL="")
    def test_switched_off(self):
        self.assertEqual(self.post(photo()).status_code, 503)

    def test_reading_service_down(self):
        self.search.side_effect = ReadingServiceError("timeout")
        with self.assertLogs("apps.corpus.api.views", "ERROR"):
            self.assertEqual(self.post(photo()).status_code, 503)

    def test_throttled(self):
        codes = [self.post(photo()).status_code for _ in range(4)]
        self.assertEqual(codes, [200, 200, 200, 429])

    def test_page_type_is_passed_on(self):
        self.post_type = self.client.post(self.url, {"image": SimpleUploadedFile("p.jpg", photo(), "image/jpeg"),
                                                     "page_type": "booklet"}, format="multipart")
        self.assertEqual(self.post_type.status_code, 200)
        self.assertEqual(self.search.call_args.args[1], "booklet")

    def test_bad_page_type(self):
        r = self.client.post(self.url, {"image": SimpleUploadedFile("p.jpg", photo(), "image/jpeg"),
                                        "page_type": "poster"}, format="multipart")
        self.assertEqual(r.status_code, 400)

    def test_get_not_allowed(self):
        self.assertEqual(self.client.get(self.url).status_code, 405)


class CatchwordAndQuoteTest(SimpleTestCase):
    def read(self, texts, last_box=None):
        def fake(jpeg, page_type="auto"):
            out = [{"polygon": [[10, 100 * i], [900, 100 * i], [900, 100 * i + 80], [10, 100 * i + 80]],
                    "baseline": [[10, 100 * i + 70], [900, 100 * i + 70]], "text": t} for i, t in enumerate(texts)]
            if last_box:
                x0, y0, x1, y1 = last_box
                out[-1]["polygon"] = [[x0, y0], [x1, y0], [x1, y1], [x0, y1]]
            return out
        return fake

    def test_catchword_is_the_next_bayt(self):
        texts = ["ثم صلاته علي المختار", "محمد واله الاطهار", "وبعد فالعلم سراج القلب", "يهدي الي طريق قرب الرب",
                 "فاطلبه بالجد"]
        out = search_photo(photo(), read=self.read(texts, (700, 420, 880, 470)), index=index(), links=fake_links)
        last = out["lines"][-1]
        self.assertTrue(last["catchword"])
        self.assertEqual((last["match"]["bayt_number"], last["match"]["hemistich"]), (4, 0))
        self.assertEqual(out["poems"][0]["abyat"], [2, 3])           # the catchword is not a bayt of the page

    def test_weak_quote_is_not_shown(self):
        texts = ["ثم صلاته علي المختار", "محمد واله الاطهار", "وبعد فالعلم سراج القلب", "يهدي الي طريق قرب الرب",
                 "يا سائلا عن الكتاب المبين في الارض"]
        out = search_photo(photo(), read=self.read(texts), index=index(), links=fake_links)
        self.assertIsNone(out["lines"][-1]["match"])
        q = out["lines"][-1]["quote"]
        self.assertTrue(q is None or q["score"] >= image_search.QUOTE_MIN)
