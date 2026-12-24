"""
apps/corpus/names.py

Latin names of the diwans and poems, and the readable website addresses made from them:
    /diwans/diwan-01-diwan-al-qouraniyya/008-aouzou-billahi-minach-chaytanir-rajimi
The number at the start of each part (diwan-01, 008) is what the website looks up; the words after
it are for readers and search engines. Old addresses without words keep working.
"""
import re
import unicodedata

# Latin names of the 7 diwans, in the same style as the poems' transcription (ou, ch, kh, â/î/oû).
DIWAN_LATIN = {
    1: "Dîwân al-Qour'âniyya",
    2: "Dîwân al-Amdâh an-Nabawiyya",
    3: "Marâqî al-Amn wa-s-Sa'âda",
    4: "Al-Fouyoudât ar-Rabbâniyya bil-A'wâm wa-ch-Chouhoûr",
    5: "Al-Qasâ'id al-Moutarraza bi-Ghayr al-Âyât al-Qour'âniyya",
    6: "Al-Fouyoudât ar-Rabbâniyya fî-z-Zikr wa-ch-Choukr wa-t-Tahaddous bin-Ni'am al-Ilâhiyya",
    7: "Al-Foulk al-Mach'hoûn",
}

SLUG_WORDS = 6        # words of the name kept in an address


def latin_slug(text: str, max_words: int = SLUG_WORDS) -> str:
    """"A'oûzou billâhi minach chaytânir rajîmi" -> "aouzou-billahi-minach-chaytanir-rajimi"."""
    plain = unicodedata.normalize("NFKD", text or "")
    plain = "".join(c for c in plain if not unicodedata.combining(c)).lower()
    plain = re.sub(r"['’ʼ`]", "", plain)
    words = [w for w in re.split(r"[^a-z0-9]+", plain) if w]
    return "-".join(words[:max_words])


def with_words(number_slug: str, latin: str) -> str:
    words = latin_slug(latin)
    return f"{number_slug}-{words}" if words else number_slug


def diwan_url_slug(diwan) -> str:
    return with_words(diwan.slug, diwan.title_latin)


def poem_url_slug(poem) -> str:
    return with_words(poem.slug, poem.title_latin)


def poem_title_latin(poem, database: str = "default") -> str:
    """The poem's name in Latin letters: the transcription of the line (or hemistich) that is its name."""
    from .models import LineTranscription

    title = (poem.title or "").strip()
    if not title:
        return ""
    rows = (LineTranscription.objects.using(database)
            .filter(line__poem=poem, style="local")
            .select_related("line").order_by("line__position"))
    for t in rows:
        hemistichs = [h.strip() for h in t.line.hemistichs]
        if title in hemistichs and len(t.parts) == len(hemistichs):
            return t.parts[hemistichs.index(title)].strip()
        if " ".join(hemistichs) == title:
            return " ".join(p.strip() for p in t.parts)
    return transcribe_title(title)


def transcribe_title(title: str) -> str:
    """A name that is only part of a line (a bold title inside the opening prose) has no transcription
    of its own: the automatic transcriber makes one."""
    from .transcription import STYLES, transcribe_hemistichs

    parts = transcribe_hemistichs([title], STYLES["local"])
    return (parts[0] if parts else "").strip()
