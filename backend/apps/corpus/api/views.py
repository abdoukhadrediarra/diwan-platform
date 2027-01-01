"""
Read-only API for the website and the mobile app. Only published poems are visible.

    GET /api/v1/corpus/                                   totals + the 7 diwans
    GET /api/v1/diwans/                                   the 7 diwans
    GET /api/v1/diwans/diwan-01/                          one diwan and its published poems
    GET /api/v1/diwans/diwan-01/poems/008/                one poem with all its lines and transcriptions
    POST /api/v1/search/image/                            the abyat written on a photo (ImageSearchView)
"""
import copy
import logging
from django.db.models import Count, Exists, F, IntegerField, OuterRef, Prefetch, Q, Subquery, Sum, Value
from django.http import Http404, HttpResponse
from django.db.models.functions import Coalesce
from django.shortcuts import get_object_or_404
from django.urls import reverse
from rest_framework.generics import ListAPIView, RetrieveAPIView
from rest_framework.parsers import MultiPartParser
from rest_framework.throttling import AnonRateThrottle
from rest_framework.response import Response
from rest_framework.views import APIView

logger = logging.getLogger(__name__)

from ..arabic import normalize_for_search
from ..models import Appearance, Collection, Diwan, WorkKind, Line, LineTranscription, Poem, Status
from ..names import diwan_url_slug, poem_url_slug
from ..search_utils import (
    AUTHOR_KEYWORDS,
    DIWAN_THEMES,
    clean_transcription_expression,
    get_latin_search_variants,
    normalize_latin,
)
from .serializers import DiwanDetailSerializer, DiwanSummarySerializer, PoemDetailSerializer

PUBLISHED = Q(poems__status=Status.PUBLISHED)


def diwans_with_counts():
    # an ancient diwan also counts the published recent poems it contains (Appearance, linked by code)
    published_code = Poem.objects.filter(code=OuterRef("code"), status=Status.PUBLISHED)
    shown = (Appearance.objects.filter(diwan=OuterRef("pk")).filter(Exists(published_code))
             .order_by().values("diwan").annotate(c=Count("pk")).values("c"))
    return Diwan.objects.annotate(
        own_count=Count("poems", filter=PUBLISHED),
        shown_count=Coalesce(Subquery(shown, output_field=IntegerField()), Value(0)),
        published_abyat=Coalesce(Sum("poems__bayt_count", filter=PUBLISHED), Value(0), output_field=IntegerField()),
    ).annotate(poem_count=F("own_count") + F("shown_count")).order_by("number")


def robots_txt(request):
    """Ask search engines to stay away while the platform is not launched."""
    return HttpResponse("User-agent: *\nDisallow: /\n", content_type="text/plain")


def _site_base(request) -> str:
    """The website's address, for the sitemap: given by the website's server (?base=https://...),
    else the SITE_URL setting. Only a bare http(s) origin is accepted."""
    from urllib.parse import urlsplit
    from django.conf import settings

    for candidate in (request.GET.get("base", ""), getattr(settings, "SITE_URL", "")):
        parts = urlsplit(candidate.strip())
        if parts.scheme in ("http", "https") and parts.netloc and not parts.path.strip("/") \
                and not parts.query and "@" not in parts.netloc:
            return f"{parts.scheme}://{parts.netloc}"
    return ""


def sitemap_xml(request):
    """Every page search engines should know: home, the diwans, and each published poem, with the
    date it last changed. Live: a poem published with sync_corpus appears here at once.
    Served to search engines by the website as /sitemap.xml (see frontend/src/server.ts)."""
    from xml.sax.saxutils import escape

    base = _site_base(request)
    if not base:
        return HttpResponse("missing ?base=https://<website> (or the SITE_URL setting)", status=400,
                            content_type="text/plain")
    poems = (Poem.objects.filter(status=Status.PUBLISHED).select_related("diwan")
             .order_by("diwan__number", "number")
             .only("slug", "title_latin", "updated_at", "diwan__slug", "diwan__number", "diwan__title_latin"))
    latest_by_diwan = {}
    entries = []
    for poem in poems:
        entries.append((f"/diwans/{diwan_url_slug(poem.diwan)}/{poem_url_slug(poem)}", poem.updated_at))
        seen = latest_by_diwan.get(poem.diwan.slug)
        latest_by_diwan[poem.diwan.slug] = max(seen, poem.updated_at) if seen else poem.updated_at
    newest = max(latest_by_diwan.values(), default=None)
    head = [("/", newest), ("/diwans", newest)]
    for diwan in Diwan.objects.order_by("number").only("slug", "title_latin", "updated_at"):
        changed = latest_by_diwan.get(diwan.slug)
        head.append((f"/diwans/{diwan_url_slug(diwan)}", max(changed, diwan.updated_at) if changed else diwan.updated_at))

    out = ['<?xml version="1.0" encoding="UTF-8"?>',
           '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
    for path, changed in head + entries:
        out.append(f"  <url><loc>{escape(base + path)}</loc>"
                   + (f"<lastmod>{changed.date().isoformat()}</lastmod>" if changed else "") + "</url>")
    out.append("</urlset>")
    response = HttpResponse("\n".join(out) + "\n", content_type="application/xml; charset=utf-8")
    response["Cache-Control"] = "public, max-age=3600"
    return response


class ApiRootView(APIView):
    """What lives at the root of the server: a short index, so the address is never a dead end."""

    def get(self, request):
        base = request.build_absolute_uri('/api/v1/')
        return Response({
            "name": "Diwan API",
            "description": "Les sept diwans de Cheikh Ahmadou Bamba (lecture seule).",
            "endpoints": {
                "corpus": base + "corpus/",
                "diwans": base + "diwans/",
                "one_diwan": base + "diwans/diwan-01/",
                "diwan_bundle": base + "diwans/diwan-01/bundle/",
                "one_poem": base + "diwans/diwan-01/poems/008/",
                "search": base + "search/?q=",
                "search_by_photo": base + "search/image/  (POST, field image)",
            },
            "admin": request.build_absolute_uri('/admin/'),
        })


class CorpusView(APIView):
    def get(self, request):
        diwans = list(diwans_with_counts().select_related("same_as"))
        # diwans whose whole text is typed (1-6 and al-Foulk, 109): they hold every poem from after the exile
        typed = [d for d in diwans if d.corpus_words > 0]
        recent = [d for d in diwans if d.collection == Collection.KHIDMA]
        ancient = [d for d in diwans if d.collection == Collection.ANCIENT]
        poems_after = sum(d.corpus_poems for d in typed)
        poems_before = sum(d.poems_before_new for d in ancient)          # each counted once
        return Response({
            "diwan_count": len(typed),                                   # diwans of poems with their full text
            # online (reviewed and published), each poem once even when it also stands in ancient diwans
            "poem_count": Poem.objects.filter(status=Status.PUBLISHED).count(),
            "published_abyat": sum(d.published_abyat for d in diwans),
            # the typed text, plus the abyat of the poems found only in the ancient diwans
            "corpus_abyat": sum(d.corpus_abyat for d in typed) + sum(d.abyat_before_new for d in ancient),
            "abyat_after": sum(d.corpus_abyat for d in typed),
            "abyat_before": sum(d.abyat_before_new for d in ancient),
            "corpus_hemistichs": sum(d.corpus_hemistichs for d in typed),
            "corpus_words": sum(d.corpus_words for d in typed),
            # every poem known to the platform, online or still in review
            "corpus_poems": poems_after + poems_before,
            "poems_after": poems_after,
            "poems_before": poems_before,
            "collections": {
                "2007": {"diwans": sum(d.kind == WorkKind.POEMS for d in recent),
                         "books": sum(d.kind == WorkKind.BOOK for d in recent)},
                "ancient": {"diwans": sum(d.kind == WorkKind.POEMS for d in ancient),
                            "books": sum(d.kind == WorkKind.BOOK for d in ancient),
                            "poems": sum(d.corpus_poems for d in ancient),
                            "poems_after": sum(d.poems_after for d in ancient),
                            "poems_before": sum(d.poems_before for d in ancient),
                            "poems_before_distinct": poems_before},
            },
            "online_by_diwan": {d.number: d.poem_count for d in diwans},  # every diwan, ancient ones included
            "diwans": DiwanSummarySerializer(typed, many=True).data,  # the diwans of the home page table
        })


class DiwanListView(ListAPIView):
    serializer_class = DiwanSummarySerializer
    pagination_class = None

    def get_queryset(self):
        return diwans_with_counts()


class DiwanDetailView(RetrieveAPIView):
    serializer_class = DiwanDetailSerializer

    def get_object(self):
        published = Poem.objects.filter(status=Status.PUBLISHED).select_related("diwan").order_by("number")
        queryset = diwans_with_counts().prefetch_related(Prefetch("poems", queryset=published, to_attr="published_poems"))
        diwan = get_object_or_404(queryset, slug=self.kwargs["diwan"])
        appearances = list(Appearance.objects.filter(diwan=diwan).order_by("order"))
        if appearances:
            # the recent poems this ancient diwan contains, in its own order, then its own poems
            by_code = {p.code: p for p in published.filter(code__in={a.code for a in appearances})}
            shown = []
            for a in appearances:
                poem = by_code.get(a.code)
                if poem is None:
                    continue
                poem = copy.copy(poem)
                poem.appearance_order, poem.appearance_from, poem.appearance_to = a.order, a.bayt_from, a.bayt_to
                shown.append(poem)
            diwan.published_poems = shown + list(diwan.published_poems)
        return diwan


class PoemDetailView(RetrieveAPIView):
    serializer_class = PoemDetailSerializer

    def get_object(self):
        lines = Line.objects.order_by("position").prefetch_related(
            Prefetch("transcriptions", queryset=LineTranscription.objects.all()))
        queryset = Poem.objects.select_related("diwan").prefetch_related(Prefetch("lines", queryset=lines))
        poem = queryset.filter(diwan__slug=self.kwargs["diwan"], slug=self.kwargs["poem"],
                               status=Status.PUBLISHED).first()
        if poem is None and self.kwargs["poem"].isdigit():
            # an ancient diwan's address (/diwans/diwan-105/005): the 5th poem there is a recent poem,
            # returned as such, so the page moves on to its single address in its recent diwan
            appearance = Appearance.objects.filter(diwan__slug=self.kwargs["diwan"],
                                                   order=int(self.kwargs["poem"])).first()
            if appearance is not None:
                poem = queryset.filter(code=appearance.code, status=Status.PUBLISHED).first()
        if poem is None:
            raise Http404
        return poem


class DiwanBundleView(APIView):
    """Return one diwan plus all of its published poems (lines & transcriptions) for offline download."""

    def get(self, request, diwan: str):
        diwan_obj = get_object_or_404(diwans_with_counts(), slug=diwan)
        lines_qs = Line.objects.order_by("position").prefetch_related(
            Prefetch("transcriptions", queryset=LineTranscription.objects.all())
        )
        poems = list(
            Poem.objects.filter(diwan=diwan_obj, status=Status.PUBLISHED)
            .select_related("diwan")
            .prefetch_related(Prefetch("lines", queryset=lines_qs))
            .order_by("number")
        )
        diwan_obj.published_poems = poems
        diwan_data = DiwanDetailSerializer(diwan_obj).data

        diwan_ref = {
            "number": diwan_obj.number,
            "slug": diwan_obj.slug,
            "title": diwan_obj.title,
        }

        poems_data = []
        total = len(poems)
        for idx, poem in enumerate(poems):
            prev_poem = poems[idx - 1] if idx > 0 else None
            next_poem = poems[idx + 1] if idx + 1 < total else None
            pdf_base = reverse("api-poem-pdf", kwargs={"diwan": diwan_obj.slug, "poem": poem.slug})
            pdf_full = request.build_absolute_uri(pdf_base)
            lines_data = [
                {
                    "position": line.position,
                    "section": line.section,
                    "kind": line.kind,
                    "bayt_number": line.bayt_number,
                    "hemistichs": line.hemistichs,
                    "acrostic_spans": line.acrostic_spans,
                    "transcription": {t.style: t.parts for t in line.transcriptions.all()},
                }
                for line in poem.lines.all()
            ]
            poems_data.append({
                "code": poem.code,
                "number": poem.number,
                "slug": poem.slug,
                "title": poem.title,
                "title_source": poem.title_source,
                "is_acrostic": poem.is_acrostic,
                "acrostic_match": poem.acrostic_match,
                "incipit": poem.incipit,
                "bayt_count": poem.bayt_count,
                "hemistichs_per_bayt": poem.hemistichs_per_bayt,
                "diwan": diwan_ref,
                "lines": lines_data,
                "previous": (
                    {"slug": prev_poem.slug, "title": prev_poem.title, "number": prev_poem.number}
                    if prev_poem else None
                ),
                "next": (
                    {"slug": next_poem.slug, "title": next_poem.title, "number": next_poem.number}
                    if next_poem else None
                ),
                "downloads": {
                    "pdf": pdf_full,
                    "pdf_transcription": f"{pdf_full}?transcription=1",
                    "pdf_wolofal": f"{pdf_full}?script=wolofal",
                    "pdf_wolofal_transcription": f"{pdf_full}?script=wolofal&transcription=1",
                },
            })

        return Response({
            "diwan": diwan_data,
            "poems": poems_data,
        })


class SearchView(APIView):
    """
    Search across published poems and verses in the corpus.
    Supports:
        - Arabic with or without tashkeel / hamzas (طوبى, الله, محمد...)
        - Phonetic Latin transcription (bismillahi, a'oûzou, aoudhou, chaytan, rahman...)
        - Diwan names / numbers in French, English, Wolof (diwan 1, coranique, éloges...)
        - Poem codes (D01K08, K08) and poem numbers (poème 8, poem 8)
        - Acrostic filter (acrostiche, acrostic)
        - Author & spiritual terms (bamba, cheikh, touba, khadim...)
    """

    def get(self, request):
        import re
        raw_query = request.query_params.get("q", "").strip()
        if not raw_query or len(raw_query) < 2:
            return Response({
                "error": "La requête de recherche doit comporter au moins 2 caractères.",
                "results": [],
                "total": 0,
            }, status=400)
        if len(raw_query) > 100:
            return Response({
                "error": "La requête est trop longue (maximum 100 caractères).",
                "results": [],
                "total": 0,
            }, status=400)

        scope = request.query_params.get("scope", "all")
        diwan_filter = request.query_params.get("diwan", "").strip()
        try:
            limit = min(max(int(request.query_params.get("limit", 30)), 1), 60)
        except ValueError:
            limit = 30

        # Normalizations
        norm_ar = normalize_for_search(raw_query)
        norm_lat = normalize_latin(raw_query)
        latin_variants = get_latin_search_variants(raw_query)
        has_latin = bool(re.search(r'[a-zA-Z]', raw_query))
        has_arabic = bool(re.search(r'[\u0600-\u06FF]', raw_query))

        # Check structured references
        diwan_match = re.search(r'\b(?:diwan|d)\s*[-_]?\s*0?([1-7])\b', norm_lat)
        poem_match = re.search(r'\b(?:poeme|poem|khassida|xassida|k)\s*[-_]?\s*0?(\d+)\b', norm_lat)
        code_match = re.search(r'\b(d\d{2}k\d{2})\b', norm_lat)

        # Diwan thematic keywords
        matched_diwan_themes = []
        for dnum, keywords in DIWAN_THEMES.items():
            if any(kw in norm_lat for kw in keywords):
                matched_diwan_themes.append(dnum)

        is_acrostic_search = bool('acrosti' in norm_lat)

        # Base poem filter
        base_poem_q = Q(status=Status.PUBLISHED)
        if diwan_filter:
            base_poem_q &= Q(diwan__slug=diwan_filter)

        results = []
        seen_poem_ids = set()

        # Expression to search transcriptions cleanly
        clean_parts_expr = clean_transcription_expression()

        # -------------------------------------------------------------
        # 1. Search in titles / codes / diwan metadata / acrostics
        # -------------------------------------------------------------
        if scope in ("all", "titles"):
            poem_q = Q()

            # Exact or partial code
            if code_match:
                poem_q |= Q(code__iexact=code_match.group(1).upper())
            else:
                poem_q |= Q(code__iexact=raw_query) | Q(code__icontains=raw_query)

            # Poem number
            if poem_match:
                poem_q |= Q(number=int(poem_match.group(1)))
            elif raw_query.isdigit():
                poem_q |= Q(number=int(raw_query))

            # Diwan reference (e.g. "diwan 1")
            if diwan_match:
                poem_q |= Q(diwan__number=int(diwan_match.group(1)))

            # Diwan themes (e.g. "coranique", "éloge")
            if matched_diwan_themes:
                poem_q |= Q(diwan__number__in=matched_diwan_themes)

            # Acrostic filter
            if is_acrostic_search:
                poem_q |= Q(is_acrostic=True)

            # Arabic title
            if has_arabic:
                poem_q |= Q(title_plain__icontains=norm_ar) | Q(title__icontains=raw_query)

            # Latin title search via LineTranscription (kind='title' or kind='prose' opening)
            if has_latin and latin_variants and not (diwan_match or poem_match):
                try:
                    trans_title_q = Q(line__kind__in=['title', 'prose'])
                    var_q = Q()
                    for v in latin_variants:
                        var_q |= Q(clean_text__icontains=v.replace("'", ""))
                    trans_title_q &= var_q

                    matching_title_lines = (
                        LineTranscription.objects.annotate(clean_text=clean_parts_expr)
                        .filter(trans_title_q, line__poem__status=Status.PUBLISHED)
                        .values_list('line__poem_id', flat=True)[:limit]
                    )
                    latin_title_poem_ids = list(matching_title_lines)
                    if latin_title_poem_ids:
                        poem_q |= Q(id__in=latin_title_poem_ids)
                except Exception as exc:
                    logger.warning("Erreur lors de la recherche des titres latins: %s", exc)

            if poem_q:
                matching_poems = (
                    Poem.objects.filter(base_poem_q & poem_q)
                    .select_related("diwan")
                    .order_by("diwan__number", "number")[:limit]
                )

                for p in matching_poems:
                    seen_poem_ids.add(p.id)
                    results.append({
                        "diwan_number": p.diwan.number,
                        "diwan_slug": p.diwan.slug,
                        "diwan_title": p.diwan.title,
                        "poem_number": p.number,
                        "poem_slug": p.slug,
                        "poem_code": p.code,
                        "poem_title": p.title,
                        "bayt_count": p.bayt_count,
                        "is_acrostic": p.is_acrostic,
                        "match_type": "title",
                        "matched_lines": [],
                    })

        # -------------------------------------------------------------
        # 2. Search in verses (Arabic Line.text_plain + Latin LineTranscription)
        # -------------------------------------------------------------
        if scope in ("all", "verses") and len(results) < limit:
            remaining_slots = limit - len(results)
            lines_by_poem = {}

            # 2a. Arabic verse search
            if has_arabic:
                line_filter = Q(poem__status=Status.PUBLISHED) & Q(text_plain__icontains=norm_ar)
                if diwan_filter:
                    line_filter &= Q(poem__diwan__slug=diwan_filter)

                matching_lines = (
                    Line.objects.filter(line_filter)
                    .select_related("poem", "poem__diwan")
                    .prefetch_related(Prefetch("transcriptions", queryset=LineTranscription.objects.all()))
                    .order_by("poem__diwan__number", "poem__number", "position")[:remaining_slots * 5]
                )

                for line in matching_lines:
                    pid = line.poem_id
                    if pid not in lines_by_poem:
                        lines_by_poem[pid] = {"poem": line.poem, "lines": []}
                    if len(lines_by_poem[pid]["lines"]) < 3:
                        trans_text = ""
                        trans_obj = line.transcriptions.first()
                        if trans_obj and trans_obj.parts:
                            trans_text = " | ".join(trans_obj.parts)
                        lines_by_poem[pid]["lines"].append({
                            "bayt_number": line.bayt_number,
                            "position": line.position,
                            "kind": line.kind,
                            "hemistichs": line.hemistichs,
                            "transcription": trans_text,
                        })

            # 2b. Latin verse search (LineTranscription)
            if has_latin and latin_variants and not (diwan_match or poem_match) and len(lines_by_poem) < remaining_slots:
                try:
                    trans_verse_q = Q(line__kind__in=['bayt', 'prose'])
                    var_q = Q()
                    for v in latin_variants:
                        var_q |= Q(clean_text__icontains=v.replace("'", ""))
                    trans_verse_q &= var_q

                    line_trans_filter = Q(line__poem__status=Status.PUBLISHED) & trans_verse_q
                    if diwan_filter:
                        line_trans_filter &= Q(line__poem__diwan__slug=diwan_filter)

                    matching_trans_lines = (
                        LineTranscription.objects.annotate(clean_text=clean_parts_expr)
                        .filter(line_trans_filter)
                        .select_related("line", "line__poem", "line__poem__diwan")
                        .order_by("line__poem__diwan__number", "line__poem__number", "line__position")[:remaining_slots * 5]
                    )

                    for lt in matching_trans_lines:
                        line = lt.line
                        pid = line.poem_id
                        if pid not in lines_by_poem:
                            lines_by_poem[pid] = {"poem": line.poem, "lines": []}
                        if len(lines_by_poem[pid]["lines"]) < 3:
                            lines_by_poem[pid]["lines"].append({
                                "bayt_number": line.bayt_number,
                                "position": line.position,
                                "kind": line.kind,
                                "hemistichs": line.hemistichs,
                                "transcription": " | ".join(lt.parts) if lt.parts else "",
                            })
                except Exception as exc:
                    logger.warning("Erreur lors de la recherche des versets latins: %s", exc)

            # Merge matched lines into results
            for pid, data in lines_by_poem.items():
                if pid in seen_poem_ids:
                    for r in results:
                        if r["poem_code"] == data["poem"].code and not r["matched_lines"]:
                            r["matched_lines"] = data["lines"]
                            break
                    continue

                p = data["poem"]
                seen_poem_ids.add(p.id)
                results.append({
                    "diwan_number": p.diwan.number,
                    "diwan_slug": p.diwan.slug,
                    "diwan_title": p.diwan.title,
                    "poem_number": p.number,
                    "poem_slug": p.slug,
                    "poem_code": p.code,
                    "poem_title": p.title,
                    "bayt_count": p.bayt_count,
                    "is_acrostic": p.is_acrostic,
                    "match_type": "verse",
                    "matched_lines": data["lines"],
                })

                if len(results) >= limit:
                    break

        return Response({
            "query": raw_query,
            "normalized_query": norm_ar if has_arabic else norm_lat,
            "scope": scope,
            "total": len(results),
            "results": results,
        })




class ImageSearchThrottle(AnonRateThrottle):
    scope = "image_search"


class ImageSearchView(APIView):
    """
    POST /api/v1/search/image/      multipart/form-data, field "image" (JPEG, PNG or WebP),
                                    optional field "page_type": auto (default), booklet or manuscript

    Finds the abyat written on a photo: every line found on it, with its outline, what was read,
    and the hemistich / bayt / prose of the corpus it matches. See docs/image-search.md.
    The photo is not stored.
    """
    authentication_classes = []          # anonymous: no session, so no CSRF token needed
    parser_classes = [MultiPartParser]
    throttle_classes = [ImageSearchThrottle]

    def post(self, request):
        from django.conf import settings
        from ..image_search import PhotoError, ReadingServiceError, search_photo

        upload = request.FILES.get("image")
        if upload is None:
            return Response({"error": "Envoyez une photo dans le champ « image »."}, status=400)
        if upload.size > settings.IMAGE_SEARCH_MAX_MB * 1024 * 1024:
            return Response({"error": f"Photo trop lourde (maximum {settings.IMAGE_SEARCH_MAX_MB:g} Mo)."}, status=413)
        if not settings.INFERENCE_URL:
            return Response({"error": "La recherche par photo n'est pas encore disponible."}, status=503)
        page_type = request.data.get("page_type") or "auto"
        if page_type not in ("auto", "booklet", "manuscript"):
            return Response({"error": "page_type : auto, booklet ou manuscript."}, status=400)
        try:
            return Response(search_photo(upload.read(), page_type))
        except PhotoError as exc:
            return Response({"error": str(exc)}, status=400)
        except ReadingServiceError:
            logger.exception("search by photo: reading service failed")
            return Response({"error": "La lecture de la photo n'a pas abouti. Réessayez dans un instant."},
                            status=503)
