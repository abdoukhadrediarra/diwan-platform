"""
apps/corpus/management/commands/seed_appearances.py

    python manage.py seed_appearances

Records, for every ancient diwan, which poems of the recent diwans it contains and in what order
(apps/corpus/data/ancient_appearances.json, made from the page-by-page reading of the ancient diwans).
Poems are linked by code, so nothing has to be imported twice: a poem published in its recent diwan
appears at once in the ancient diwans. Safe to run again (replaces the list of each diwan).
"""
import json
from pathlib import Path

from django.core.management.base import BaseCommand
from django.db import transaction

from apps.corpus.models import Appearance, Diwan

DATA = Path(__file__).resolve().parents[2] / "data" / "ancient_appearances.json"


class Command(BaseCommand):
    help = "Record which recent poems appear in each ancient diwan (by code, in order)."

    def handle(self, *args, **options):
        data = json.loads(DATA.read_text(encoding="utf-8"))["diwans"]
        with transaction.atomic():
            for number, items in data.items():
                diwan = Diwan.objects.filter(number=int(number)).first()
                if diwan is None:
                    self.stdout.write(f"  skip {number}: no such diwan (run seed_diwans first)")
                    continue
                Appearance.objects.filter(diwan=diwan).delete()
                Appearance.objects.bulk_create([
                    Appearance(diwan=diwan, order=i, code=it["code"], bayt_from=it.get("from"), bayt_to=it.get("to"))
                    for i, it in enumerate(items, start=1)
                ])
                self.stdout.write(f"  {number}: {len(items)} appearances")
