"""
apps/corpus/management/commands/import_poems.py

    python manage.py import_poems json/                                   # JSON files from the web page
    python manage.py import_poems corpus-source/diwan-01/                 # or the .docx files directly
    python manage.py import_poems json/D01K08.json corpus-source/x.docx  # any mix of files and folders
    python manage.py import_poems json/ --dry-run                         # check only, write nothing
    python manage.py import_poems json/ --refresh-transcriptions          # after improving the transcription rules
    python manage.py import_poems json/ --force                           # no hash shortcut: check every poem

FAST PATH: all the {code: content_hash} pairs of the target database are loaded with ONE query.
A poem whose hash is identical is skipped without touching the database at all.
Only poems with a different hash (updated) or unknown to the database (created) go through save_poem.

You can also upload files in the admin: Poems > "Import poems".
Safe to run again and again: unchanged poems are skipped; hand-corrected transcriptions are kept.
Poems without red flags are published right away (see CORPUS_AUTO_PUBLISH in apps/corpus/importing.py).
"""
from collections import Counter

from django.core.management.base import BaseCommand, CommandError
from django.db import IntegrityError

from apps.corpus.importing import save_poem
from apps.corpus.models import Poem
from apps.corpus.parsing import find_poem_files, load_poem_json, name_summary, parse_poem_docx


class Command(BaseCommand):
    help = "Import poems (JSON from the web page, or .docx files named D01K08_...) into PostgreSQL."

    def add_arguments(self, parser):
        parser.add_argument("paths", nargs="+", help=".json / .docx files and/or folders")
        parser.add_argument("--dry-run", action="store_true", help="read and report without saving")
        parser.add_argument("--refresh-transcriptions", action="store_true",
                            help="regenerate automatic transcriptions, even for poems whose text did not change")
        parser.add_argument("--force", action="store_true",
                            help="disable the hash shortcut: run the full check on every poem "
                                 "(use it after changing how titles/status/details are computed)")
        parser.add_argument("--database", default="default",
                            help="which connection to write to (used by sync_corpus)")

    def handle(self, *args, paths, dry_run, refresh_transcriptions, force, database='default', **options):
        verbosity = options.get("verbosity", 1)
        try:
            files = find_poem_files(paths)
        except ValueError as exc:
            raise CommandError(str(exc))
        if not files:
            raise CommandError("No .json or .docx files found.")

        # One query instead of one per poem. These flags need the full path, so no shortcut for them.
        use_shortcut = not (dry_run or refresh_transcriptions or force)
        known_hashes = {}
        if use_shortcut:
            known_hashes = dict(Poem.objects.using(database).values_list("code", "content_hash"))

        totals = {"created": 0, "updated": 0, "unchanged": 0, "failed": 0}
        for path in files:
            try:
                data = load_poem_json(path) if path.suffix.lower() == ".json" else parse_poem_docx(path)
            except ValueError as exc:
                totals["failed"] += 1
                self.stderr.write(self.style.ERROR(f"✗ {exc}"))
                continue

            sections = Counter(line["section"] for line in data["lines"])
            summary = (f"{data['code']}: {name_summary(data)} · {sections['muqaddima']} muqaddima · "
                       f"{data['bayt_count']} abyat · {sections['khatima']} khatima")

            if dry_run:
                self.stdout.write(f"  {summary}  (dry run)")

            # Same hash as in the database: nothing to do, no query, no write.
            elif use_shortcut and data["content_hash"] and known_hashes.get(data["code"]) == data["content_hash"]:
                totals["unchanged"] += 1
                if verbosity >= 2:
                    self.stdout.write(f"  {data['code']}  → unchanged (same hash)")

            # Different hash (update) or code not in the database yet (create).
            else:
                try:
                    r = save_poem(data, refresh_transcriptions, database=database)
                except (IntegrityError, KeyError) as exc:
                    totals["failed"] += 1
                    self.stderr.write(self.style.ERROR(f"✗ {data['code']}: not saved ({exc})"))
                    continue
                totals[r.result] += 1
                self.stdout.write(f"  {summary}  → {r.result}, {r.status}" + (f" ({r.notes})" if r.notes else ""))

            for warning in data["warnings"]:
                self.stdout.write(self.style.WARNING(f"      ! {warning}"))

        self.stdout.write(self.style.SUCCESS(" · ".join(f"{k}: {v}" for k, v in totals.items())))
