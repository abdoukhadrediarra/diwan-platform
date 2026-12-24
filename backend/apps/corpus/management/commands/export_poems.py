"""
apps/corpus/management/commands/export_poems.py

    python manage.py export_poems                       # writes ../corpus-json/diwan-01/D01K08.json …
    python manage.py export_poems --diwan 1             # only one diwan
    python manage.py export_poems --out ../corpus-json  # somewhere else

Writes every poem of the database as a JSON file, in exactly the format `import_poems` reads
(the same format as apps/corpus/exporting.py, so both writers give identical files).
Commit that folder to Git: anyone who clones the project rebuilds the same database with

    python manage.py migrate && python manage.py seed_diwans && python manage.py import_poems ../corpus-json/

Hand-corrected transcriptions are included and are restored on import.

FAST: the whole export uses 3 queries (poems, their lines, the hand-corrected transcriptions),
whatever the number of poems, and a file whose content did not change is not rewritten.
"""
import json
from collections import defaultdict
from pathlib import Path

from django.core.management.base import BaseCommand

from apps.corpus.models import LineTranscription, Poem


class Command(BaseCommand):
    help = 'Write the poems of the database as JSON files (the format import_poems reads).'

    def add_arguments(self, parser):
        parser.add_argument('--out', default='../corpus-json', help='folder to write into (default ../corpus-json)')
        parser.add_argument('--diwan', type=int, help='only this diwan number')
        parser.add_argument('--database', default='default', help='which connection to read from')

    def handle(self, *args, out, diwan, database, **options):
        poems = Poem.objects.using(database).select_related('diwan').prefetch_related('lines')
        transcriptions = LineTranscription.objects.using(database).filter(is_manual=True).order_by()
        if diwan:
            poems = poems.filter(diwan__number=diwan)
            transcriptions = transcriptions.filter(line__poem__diwan__number=diwan)

        # ONE query for every hand-corrected transcription, grouped by line id in memory
        manual = {line_id: (style, parts)
                  for line_id, style, parts in transcriptions.values_list('line_id', 'style', 'parts')}

        root = Path(out)
        written = unchanged = 0
        for poem in poems.order_by('diwan__number', 'number'):
            lines = []
            for line in poem.lines.all():          # already loaded by prefetch_related
                entry = {
                    'position': line.position,
                    'section': line.section,
                    'kind': line.kind,
                    'bayt_number': line.bayt_number,
                    'hemistichs': line.hemistichs,
                    'acrostic_spans': line.acrostic_spans,
                }
                if line.id in manual:
                    style, parts = manual[line.id]
                    entry['transcription_manual'] = {style: parts}
                lines.append(entry)

            data = {
                'code': poem.code,
                'diwan': poem.diwan.number,
                'number': poem.number,
                'source_file': poem.source_file,
                'incipit': poem.incipit,
                'title': poem.title,
                'title_source': poem.title_source,
                'is_acrostic': poem.is_acrostic,
                'acrostic_match': poem.acrostic_match,
                'hemistichs_per_bayt': poem.hemistichs_per_bayt,
                'bayt_count': poem.bayt_count,
                'has_open_flags': poem.has_open_flags,
                'status': poem.status,
                'content_hash': poem.content_hash,
                'warnings': [],
                'lines': lines,
            }
            folder = root / f'diwan-{poem.diwan.number:02d}'
            folder.mkdir(parents=True, exist_ok=True)
            path = folder / f'{poem.code}.json'
            text = json.dumps(data, ensure_ascii=False, indent=2) + '\n'
            if path.exists() and path.read_text(encoding='utf-8') == text:
                unchanged += 1                      # same content: leave the file (and Git) alone
                continue
            path.write_text(text, encoding='utf-8')
            written += 1
            self.stdout.write(f'  {poem.code}  {poem.title[:40]}')
        self.stdout.write(self.style.SUCCESS(
            f'{written} poem(s) written, {unchanged} unchanged, in {root.resolve()}'))
