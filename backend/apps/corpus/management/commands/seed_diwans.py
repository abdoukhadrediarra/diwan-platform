"""
apps/corpus/management/commands/seed_diwans.py

    python manage.py seed_diwans

Creates (or updates) every diwan and book of the platform with its title and the figures of its
complete text, so the website can list them all before their poems are reviewed and imported.
Safe to run again: it never touches poems.

Two series (decided with the user, 1 Jan 2027):
  - "2007"    the recent diwans gathered by Daaray Kamil: diwans 1-6 (the poems written after the exile),
              diwan 7 al-Majmou'a (a prose book of answers and advice) and diwan 11 al-Mouqaddima
              al-Koubra (a salawat book published on its own because of its size).
  - "ancient" the diwans gathered by Serigne Abdoul Ahad in the 1970s (101-113): the 8 read page by
              page, al-Foulk al-Mach'houn (109, gathered by the Cheikh himself; its poems count as
              after the exile), and the books al-Hikam, Silk al-Jawahir, Mouqaddimat al-Khidma (inside
              the Salawat diwan) and the Diwan of religious sciences. Each poem is either also in the
              recent diwans (after the exile) or found only here (before the exile).
              Counts come from reading every page (HTR OCR/corpus/ancient, scripts/counts.py).
"""
from django.core.management.base import BaseCommand

from apps.corpus.arabic import normalize_for_search
from apps.corpus.models import Collection, Diwan, Status, WorkKind
from apps.corpus.names import DIWAN_LATIN

# number, title, abyat, hemistichs, words, poems   (counted on diwan_corpus_complet.docx and on the
# segmented poems; every poem of these diwans is from after the exile)
DIWANS_2007 = [
    (1, "ديوان القرآنية", 5588, 11203, 65700, 261),
    (2, "ديوان الأمداح النبوية", 6059, 13156, 71121, 167),
    (3, "مراقي الأمن والسعادة", 3840, 7680, 44631, 155),
    (4, "الفيوضات الربانية بالأعوام والشهور", 5523, 11046, 67682, 341),
    (5, "القصائد المطرزة بغير الآيات القرآنية", 5387, 10774, 69448, 401),
    (6, "الفيوضات الربانية في الذكر والشكر والتحدث بالنعم الإلهية", 4857, 9714, 57324, 254),
]
BOOKS_2007 = [
    (7, "المجموعة المشتملة على أجوبة ووصايا"),
    (11, "المقدمة الكبرى في الصلاة على البشرى"),
]

# number, title, abyat, poems, of which also in the 7 (after), of which only here (before),
# of those not already in an earlier ancient diwan (so the platform total counts each poem once), and their abyat
# (read page by page, 27 Dec 2026 - 1 Jan 2027; abyat approximate until the manual review)
DIWANS_ANCIENT = [
    (101, "ديوان أبجد", 1873, 90, 90, 0, 0, 0),                   # title to check in Touba
    (102, "مفتاح المنى والسؤل في الثناء على الله تعالى والرسول", 2226, 70, 46, 24, 22, 997),
    (103, "سعادات المريدين في أمداح خير المرسلين", 3512, 148, 128, 20, 20, 851),
    (104, "نور الدارين في خدمة الحامي عن العارين", 7560, 410, 392, 18, 18, 327),
    (105, "ديوان القصائد الخديمية المقيدة بالآيات القرآنية", 9458, 431, 367, 64, 60, 1540),
    (106, "ديوان الصلوات على النبي الهاشمي المنظومة والمنثورة", 3908, 38, 18, 20, 15, 1941),   # Salawat part 1
    # Salawat part 2, pp.154-end, from the poem «يا الله بالمصطفى»: a diwan of its own
    (108, "ديوان مطلب الفوزين", 3369, 82, 30, 52, 42, 2490),
    (110, "ديوان بغير الآيات القرآنية", 10553, 683, 627, 56, 18, 272),
    (111, "ديوان ٣١٣", 9680, 480, 476, 4, 3, 26),                  # title to check in Touba
]
# Salawat part 2, pp.1-152 (ends «انتهى المنثور ويليه المنظوم» p.150 + its index): «مقدمة الخدمة», prose.
# The user is not sure it is a separate diwan: it may be the prose half of the Salawat diwan (106 the verse half).
# The three Salawat parts are numbered together: 106, 107, 108 (decided 1 Jan 2027)
# (مقدمة الخدمة, فتح الغفار) with one short poem; the same book as the recent series' Diwan 12
MUQADDIMAT_KHIDMA = (107, "ديوان مقدمة الخدمة في الصلاة على نبي الرحمة", 13, 1, 0, 1, 1, 13)

# al-Foulk al-Mach'houn, the 9th ancient diwan (gathered by the Cheikh himself): its poems are the D07K..
# files; all of them count as after the exile (user, 1 Jan 2027)
FOULK = (109, "الفلك المشحون", 8994, 17988, 85164, 151)

BOOKS_ANCIENT = [
    (112, "الحكم الخديمية"),
    (113, "سلك الجواهر"),
    (114, "ديوان العلوم الدينية"),                    # knowledge books (Masalik al-Jinan ...), not online yet
]


class Command(BaseCommand):
    help = "Create or update every diwan and book (titles, collections, figures of the complete text)."

    def save(self, number, **fields):
        title = fields["title"]
        fields.update(slug=f"diwan-{number:02d}", title_plain=normalize_for_search(title),
                      title_latin=DIWAN_LATIN[number], status=Status.PUBLISHED)
        diwan, created = Diwan.objects.update_or_create(number=number, defaults=fields)
        self.stdout.write(f"  {'created' if created else 'updated'}  {number}: {title}")
        return diwan

    def handle(self, *args, **options):
        for number, title, abyat, hemistichs, words, poems in DIWANS_2007:
            self.save(number, title=title, collection=Collection.KHIDMA, kind=WorkKind.POEMS,
                      corpus_abyat=abyat, corpus_hemistichs=hemistichs, corpus_words=words,
                      corpus_poems=poems, poems_after=poems, poems_before=0, poems_before_new=0, abyat_before_new=0)
        for number, title, abyat, poems, after, before, before_new, abyat_new in DIWANS_ANCIENT:
            self.save(number, title=title, collection=Collection.ANCIENT, kind=WorkKind.POEMS,
                      corpus_abyat=abyat, corpus_hemistichs=2 * abyat, corpus_words=0,
                      corpus_poems=poems, poems_after=after, poems_before=before,
                      poems_before_new=before_new, abyat_before_new=abyat_new)
        number, title, abyat, hemistichs, words, poems = FOULK
        self.save(number, title=title, collection=Collection.ANCIENT, kind=WorkKind.POEMS,
                  corpus_abyat=abyat, corpus_hemistichs=hemistichs, corpus_words=words,
                  corpus_poems=poems, poems_after=poems, poems_before=0, poems_before_new=0, abyat_before_new=0, same_as=None)
        number, title, abyat, poems, after, before, before_new, abyat_new = MUQADDIMAT_KHIDMA
        self.save(number, title=title, collection=Collection.ANCIENT, kind=WorkKind.BOOK,
                  corpus_abyat=abyat, corpus_hemistichs=2 * abyat, corpus_words=0,
                  corpus_poems=poems, poems_after=after, poems_before=before,
                  poems_before_new=before_new, abyat_before_new=abyat_new)
        for collection, books in ((Collection.KHIDMA, BOOKS_2007), (Collection.ANCIENT, BOOKS_ANCIENT)):
            for number, title in books:
                self.save(number, title=title, collection=collection, kind=WorkKind.BOOK,
                          corpus_abyat=0, corpus_hemistichs=0, corpus_words=0,
                          corpus_poems=0, poems_after=0, poems_before=0, poems_before_new=0, abyat_before_new=0)
        # numbers used by an earlier version of this command (only rows without poems)
        used = {n for n, *_ in DIWANS_2007} | {n for n, _ in BOOKS_2007} | {n for n, *_ in DIWANS_ANCIENT} \
            | {n for n, _ in BOOKS_ANCIENT} | {FOULK[0], MUQADDIMAT_KHIDMA[0]}
        Diwan.objects.exclude(number__in=used).filter(poems__isnull=True).delete()
