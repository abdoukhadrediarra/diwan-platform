from django.urls import reverse
from rest_framework import serializers

from ..models import Diwan, Line, Poem
from ..names import diwan_url_slug, poem_url_slug


class DiwanSummarySerializer(serializers.ModelSerializer):
    poem_count = serializers.IntegerField(read_only=True)        # published poems (annotated in the view)
    published_abyat = serializers.IntegerField(read_only=True)
    url_slug = serializers.SerializerMethodField()               # "diwan-01-diwan-al-qouraniyya": the website address

    class Meta:
        model = Diwan
        fields = ["number", "slug", "url_slug", "title", "title_latin", "poem_count", "published_abyat",
                  "corpus_abyat", "corpus_hemistichs", "corpus_words",
                  "collection", "kind", "corpus_poems", "poems_after", "poems_before", "same_as_number"]

    same_as_number = serializers.IntegerField(source="same_as.number", read_only=True, default=None)

    def get_url_slug(self, diwan) -> str:
        return diwan_url_slug(diwan)


class PoemSummarySerializer(serializers.ModelSerializer):
    url_slug = serializers.SerializerMethodField()               # "008-aouzou-billahi-...": the website address
    # the poem's own (recent) diwan: in an ancient diwan the poems link to their single page there
    diwan_number = serializers.IntegerField(source="diwan.number", read_only=True)
    # in an ancient diwan: the poem's place there, and the abyat it holds when it is only a part
    number = serializers.SerializerMethodField()
    bayt_count = serializers.SerializerMethodField()
    bayt_from = serializers.SerializerMethodField()
    bayt_to = serializers.SerializerMethodField()

    class Meta:
        model = Poem
        fields = ["code", "number", "slug", "url_slug", "title", "title_latin", "title_source", "is_acrostic",
                  "bayt_count", "hemistichs_per_bayt", "diwan_number", "bayt_from", "bayt_to"]

    def get_url_slug(self, poem) -> str:
        return poem_url_slug(poem)

    def get_number(self, poem) -> int:
        return getattr(poem, "appearance_order", poem.number)

    def get_bayt_from(self, poem):
        return getattr(poem, "appearance_from", None)

    def get_bayt_to(self, poem):
        return getattr(poem, "appearance_to", None)

    def get_bayt_count(self, poem) -> int:
        a, b = getattr(poem, "appearance_from", None), getattr(poem, "appearance_to", None)
        return (b - a + 1) if a and b else poem.bayt_count


class DiwanDetailSerializer(DiwanSummarySerializer):
    poems = PoemSummarySerializer(many=True, read_only=True, source="published_poems")

    class Meta(DiwanSummarySerializer.Meta):
        fields = DiwanSummarySerializer.Meta.fields + ["poems"]


class LineSerializer(serializers.ModelSerializer):
    transcription = serializers.SerializerMethodField()

    class Meta:
        model = Line
        fields = ["position", "section", "kind", "bayt_number", "hemistichs", "acrostic_spans", "transcription"]

    def get_transcription(self, line) -> dict:
        return {t.style: t.parts for t in line.transcriptions.all()}   # {"local": ["sadr", "ajz"]}


class DiwanRefSerializer(serializers.ModelSerializer):
    url_slug = serializers.SerializerMethodField()

    class Meta:
        model = Diwan
        fields = ["number", "slug", "url_slug", "title", "title_latin"]

    def get_url_slug(self, diwan) -> str:
        return diwan_url_slug(diwan)


class PoemDetailSerializer(serializers.ModelSerializer):
    diwan = DiwanRefSerializer(read_only=True)
    lines = LineSerializer(many=True, read_only=True)
    previous = serializers.SerializerMethodField()
    next = serializers.SerializerMethodField()
    downloads = serializers.SerializerMethodField()
    url_slug = serializers.SerializerMethodField()

    class Meta:
        model = Poem
        fields = ["code", "number", "slug", "url_slug", "title", "title_latin", "title_source", "is_acrostic", "acrostic_match", "incipit",
                  "bayt_count", "hemistichs_per_bayt", "diwan", "lines", "previous", "next", "downloads"]

    def get_url_slug(self, poem) -> str:
        return poem_url_slug(poem)

    def get_downloads(self, poem) -> dict:
        """Ready-made addresses of the PDF versions of this poem."""
        base = reverse("api-poem-pdf", kwargs={"diwan": poem.diwan.slug, "poem": poem.slug})
        request = self.context.get("request")
        full = request.build_absolute_uri(base) if request else base
        return {
            "pdf": full,
            "pdf_transcription": f"{full}?transcription=1",
            "pdf_wolofal": f"{full}?script=wolofal",
            "pdf_wolofal_transcription": f"{full}?script=wolofal&transcription=1",
        }

    def _neighbour(self, poem, before: bool):
        siblings = Poem.objects.filter(diwan=poem.diwan, status="published")
        siblings = siblings.filter(number__lt=poem.number).order_by("-number") if before \
            else siblings.filter(number__gt=poem.number).order_by("number")
        other = siblings.only("slug", "title", "title_latin", "number").first()
        return {"slug": other.slug, "url_slug": poem_url_slug(other), "title": other.title,
                "title_latin": other.title_latin, "number": other.number} if other else None

    def get_previous(self, poem):
        return self._neighbour(poem, before=True)

    def get_next(self, poem):
        return self._neighbour(poem, before=False)
