"""
python manage.py import_quran "path/to/UthmanicWarsh V21.docx"

Loads the Qur'an (Warsh reading, KFGQPC Uthmanic Warsh data) for search by photo: 6,214 verses
and their pieces (apps/corpus/quran.py). Replaces what was loaded before; the poems are not touched.
"""
from django.core.management.base import BaseCommand
from django.db import transaction

from apps.corpus.models import QuranPiece, QuranVerse
from apps.corpus.quran import all_pieces, parse_docx


class Command(BaseCommand):
    help = "Load the Qur'an (Warsh) for search by photo, from the KFGQPC Uthmanic Warsh .docx."

    def add_arguments(self, parser):
        parser.add_argument("docx")

    def handle(self, *args, **o):
        suras = parse_docx(o["docx"])          # checks 114 suras and 6,214 verses before writing anything
        verses = [QuranVerse(sura=s.number, number=v.number, sura_name=s.name, text=v.text)
                  for s in suras for v in s.verses]
        pieces = [QuranPiece(sura=p.sura, first_verse=p.first, last_verse=p.last, start=p.start, size=p.size,
                             text=p.text, text_plain=p.plain) for p in all_pieces(suras)]
        with transaction.atomic():
            QuranPiece.objects.all().delete()
            QuranVerse.objects.all().delete()
            QuranVerse.objects.bulk_create(verses, batch_size=2000)
            QuranPiece.objects.bulk_create(pieces, batch_size=2000)
        self.stdout.write(self.style.SUCCESS(
            f"{len(suras)} suras, {sum(v.number > 0 for v in verses)} verses, {len(pieces)} pieces loaded"))
