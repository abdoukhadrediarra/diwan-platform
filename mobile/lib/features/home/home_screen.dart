import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/hijri.dart';
import '../../core/offline_cache.dart';
import '../../core/reading_progress.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../data/corpus_static.dart';
import '../../data/models/corpus.dart';
import '../../data/models/diwan.dart';
import '../../data/models/poem.dart';
import '../../shared/widgets/arabic_text.dart';
import '../../shared/widgets/language_menu.dart';
import '../diwans/diwan_list_screen.dart';
import '../poem/poem_screen.dart';
import '../settings/settings_screen.dart';

/// Home: Cheikh Ahmadou Bamba, the corpus in figures, his life, the project.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onOpenDiwans});

  final VoidCallback? onOpenDiwans;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Future<CachedResult<CorpusOverview>?>? _live;
  Future<_DailyPick?>? _daily;
  String? _apiUrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final url = SettingsScope.of(context).apiBaseUrl;
    if (url != _apiUrl) {
      _apiUrl = url;
      final liveFuture = _fetch();
      _live = liveFuture; // no setState here: build() runs right after
      _daily = _fetchDaily(liveFuture);
    }
  }

  Future<CachedResult<CorpusOverview>?> _fetch() async {
    final cache = CacheScope.of(context);
    try {
      return await ApiClient(_apiUrl!, cache: cache).corpusWithCache();
    } catch (_) {
      return null;
    }
  }

  Future<_DailyPick?> _fetchDaily(Future<CachedResult<CorpusOverview>?> liveFuture) async {
    final cache = CacheScope.of(context);
    try {
      final corpusResult = await liveFuture;
      if (corpusResult == null) return null;
      final available = corpusResult.data.diwans.where((d) => d.poemCount > 0).toList();
      if (available.isEmpty) return null;
      final seed = dailySeed(DateTime.now());
      final chosenDiwan = available[seed % available.length];
      final detailResult = await ApiClient(_apiUrl!, cache: cache).diwanWithCache(chosenDiwan.slug);
      final poems = detailResult.data.poems;
      if (poems.isEmpty) return null;
      final chosenPoem = poems[seed % poems.length];
      return _DailyPick(diwan: detailResult.data.summary, poem: chosenPoem);
    } catch (_) {
      return null;
    }
  }

  void _load() => setState(() {
        final liveFuture = _fetch();
        _live = liveFuture;
        _daily = _fetchDaily(liveFuture);
      });

  void _openDiwans() {
    if (widget.onOpenDiwans != null) {
      widget.onOpenDiwans!();
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DiwanListScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final palette = DiwanPalette.of(context);

    final offers = [
      (strings.t('offer.page.t'), strings.t('offer.page.d')),
      (strings.t('offer.latin.t'), strings.t('offer.latin.d')),
      (strings.t('offer.pdf.t'), strings.t('offer.pdf.d')),
      (strings.t('offer.search.t'), strings.t('offer.search.d')),
    ];

    final steps = [
      (strings.t('step.typing.t'), strings.t('step.typing.d')),
      (strings.t('step.normal.t'), strings.t('step.normal.d')),
      (strings.t('step.tashkeel.t'), strings.t('step.tashkeel.d')),
      (strings.t('step.publish.t'), strings.t('step.publish.d')),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.asset('assets/images/logo.png', width: 28, height: 28, fit: BoxFit.cover),
          ),
          const SizedBox(width: 8),
          Text(
            'ديوان',
            textDirection: TextDirection.rtl,
            style: TextStyle(fontFamily: arabicFont, fontSize: 24, color: palette.emerald),
          ),
          const SizedBox(width: 8),
          const Text('Diwan'),
        ]),
        actions: [
          const LanguageMenu(),
          IconButton(
            tooltip: strings.t('settings.title'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          _load();
          await _live;
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            _Hero(onOpenDiwans: _openDiwans),
            _DailyReadingSection(daily: _daily),
            const SizedBox(height: 36),
            _SectionTitle(strings.t('home.corpusTitle')),
            _Figures(live: _live),
            const SizedBox(height: 36),
            _SectionTitle(strings.t('home.cheikhTitle')),
            for (var i = 1; i <= 5; i++) _Paragraph(strings.t('bio.$i')),
            const SizedBox(height: 12),
            _SectionTitle(strings.t('home.timeline')),
            const _Timeline(),
            const SizedBox(height: 36),
            _SectionTitle(strings.t('home.projectTitle')),
            _Paragraph(strings.t('home.projectAim')),
            _Paragraph(strings.t('home.projectText')),
            const SizedBox(height: 6),
            Text(
              strings.t('home.offers'),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: palette.emerald),
            ),
            const SizedBox(height: 6),
            for (final o in offers) _Offer(title: o.$1, text: o.$2),
            const SizedBox(height: 28),
            Text(
              strings.t('steps.title'),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: palette.emerald),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < steps.length; i++)
              _Offer(title: '${i + 1}. ${steps[i].$1}', text: steps[i].$2),
            const SizedBox(height: 28),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.sheet,
                border: Border.all(color: palette.rule),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.t('footer.xidma'),
                    style: TextStyle(fontFamily: arabicFont, fontSize: 20, fontWeight: FontWeight.w700, color: palette.emerald),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    strings.t('footer.xidmaText'),
                    textAlign: TextAlign.justify,
                    style: TextStyle(fontSize: 14, color: palette.muted, height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 14),
            Text(
              strings.t('bio.source'),
              style: TextStyle(fontSize: 13, color: palette.muted, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyPick {
  const _DailyPick({required this.diwan, required this.poem});

  final DiwanSummary diwan;
  final PoemSummary poem;
}

class _DailyReadingSection extends StatelessWidget {
  const _DailyReadingSection({required this.daily});

  final Future<_DailyPick?>? daily;

  @override
  Widget build(BuildContext context) {
    final progressStore = ReadingProgressScope.of(context);
    final lastRead = progressStore.lastRead;

    return FutureBuilder<_DailyPick?>(
      future: daily,
      builder: (context, snapshot) {
        final pick = snapshot.data;
        if (lastRead == null && pick == null) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(top: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (lastRead != null) _ResumeCard(progress: lastRead, onDismiss: progressStore.clear),
              if (lastRead != null && pick != null) const SizedBox(height: 12),
              if (pick != null) _DailyCard(pick: pick),
            ],
          ),
        );
      },
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.progress, required this.onDismiss});

  final ReadingProgress progress;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final strings = SettingsScope.of(context).strings;
    final palette = DiwanPalette.of(context);
    final progressText = strings.t('daily.baytProgress', {
      'current': '${progress.baytNumber}',
      'total': '${progress.baytCount}',
    });

    return Container(
      decoration: BoxDecoration(
        color: palette.sheet,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.rule),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(height: 3, color: palette.emerald),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.bookmark_outline, size: 18, color: palette.emerald),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          strings.t('daily.resumeTitle').toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: palette.emerald,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: strings.t('daily.dismiss'),
                        icon: Icon(Icons.close, size: 18, color: palette.muted),
                        visualDensity: VisualDensity.compact,
                        onPressed: onDismiss,
                      ),
                    ],
                  ),
                  ArabicText(
                    progress.title,
                    size: 23,
                    weight: FontWeight.w700,
                    align: TextAlign.right,
                    height: 1.5,
                    maxLines: 2,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${strings.t('diwan.label')} ${progress.diwanNumber} · ${strings.t('poem.label')} ${progress.poemNumber} · $progressText',
                    style: TextStyle(fontSize: 13, color: palette.muted),
                  ),
                  if (progress.baytCount > 0) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress.ratio,
                        minHeight: 5,
                        backgroundColor: palette.stone,
                        color: palette.emerald,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PoemScreen(
                            diwanSlug: progress.diwanSlug,
                            poemSlug: progress.poemSlug,
                            initialBaytNumber: progress.baytNumber,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.auto_stories_outlined, size: 18),
                      label: Text(strings.t('daily.resumeAction')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyCard extends StatelessWidget {
  const _DailyCard({required this.pick});

  final _DailyPick pick;

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final palette = DiwanPalette.of(context);
    final hijri = HijriDate.fromDateTime(DateTime.now()).format(settings.language);

    return Container(
      decoration: BoxDecoration(
        color: palette.sheet,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.rule),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(height: 3, color: palette.gold),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.wb_sunny_outlined, size: 18, color: palette.gold),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          strings.t('daily.ofTheDay').toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: palette.gold,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: palette.stone,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          hijri,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: palette.muted),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ArabicText(
                    pick.poem.title,
                    size: 23,
                    weight: FontWeight.w700,
                    align: TextAlign.right,
                    height: 1.5,
                    maxLines: 2,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${strings.t('diwan.label')} ${pick.diwan.number} · ${formatNumber(pick.poem.baytCount)} ${strings.t('poem.abyat')}',
                    style: TextStyle(fontSize: 13, color: palette.muted),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PoemScreen(
                            diwanSlug: pick.diwan.slug,
                            poemSlug: pick.poem.slug,
                          ),
                        ),
                      ),
                      icon: Icon(Icons.menu_book_outlined, size: 18, color: palette.emerald),
                      label: Text(
                        strings.t('daily.readNow'),
                        style: TextStyle(color: palette.emerald, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.onOpenDiwans});

  final VoidCallback onOpenDiwans;

  @override
  Widget build(BuildContext context) {
    final strings = SettingsScope.of(context).strings;
    final palette = DiwanPalette.of(context);
    final photoWidth = (MediaQuery.sizeOf(context).width * 0.62).clamp(180.0, 300.0);

    return Column(
      children: [
        const SizedBox(height: 12),
        SizedBox(
          width: photoWidth + 14,
          child: Stack(
            children: [
              // thin gold arch behind the photograph, like a mihrab
              Positioned(
                left: 0,
                top: 0,
                right: 14,
                bottom: 26,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: palette.gold),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(photoWidth), bottom: const Radius.circular(4)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 14, top: 14),
                child: ClipRRect(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(photoWidth / 2), bottom: const Radius.circular(4)),
                  child: Image.asset(
                    'assets/images/cheikh-ahmadou-bamba.jpg',
                    width: photoWidth,
                    height: photoWidth * 1.46,
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                    semanticLabel: strings.t('home.photoAlt'),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        ArabicText('الشيخ أحمد بمب', size: 46, weight: FontWeight.w700, color: palette.emerald, height: 1.4),
        Text(
          'Cheikh Ahmadou Bamba',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: arabicFont, fontSize: 32, fontWeight: FontWeight.w700, height: 1.2, color: palette.ink),
        ),
        const SizedBox(height: 8),
        ArabicText('خَادِمُ الرَّسُولِ', size: 22, color: palette.gold, height: 1.6),
        Text(strings.t('home.epithet'), textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: palette.ink)),
        const SizedBox(height: 4),
        Text(strings.t('home.dates'), textAlign: TextAlign.center, style: TextStyle(color: palette.muted)),
        const SizedBox(height: 16),
        Text(
          strings.t('home.lede'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 17, height: 1.5, color: palette.ink),
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: onOpenDiwans, child: Text(strings.t('home.discover'))),
      ],
    );
  }
}

class _Figures extends StatelessWidget {
  const _Figures({required this.live});

  final Future<CachedResult<CorpusOverview>?>? live;

  @override
  Widget build(BuildContext context) {
    final strings = SettingsScope.of(context).strings;
    final palette = DiwanPalette.of(context);
    final figures = <(IconData, String, String)>[
      (Icons.menu_book_outlined, strings.t('figure.diwans'), '${staticDiwans.length}'),
      (Icons.format_list_numbered_rtl, strings.t('figure.abyat'), formatNumber(totalAbyat)),
      (Icons.view_column_outlined, strings.t('figure.hemistichs'), formatNumber(totalHemistichs)),
      (Icons.edit_note_outlined, strings.t('figure.words'), formatNumber(totalWords)),
      (Icons.auto_stories_outlined, strings.t('figure.pages'), formatNumber(corpusPages)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 10.0;
            final width = constraints.maxWidth;
            final cols = width >= 820 ? 5 : (width >= 520 ? 3 : 2);
            final cardWidth = ((width - gap * (cols - 1)) / cols).clamp(120.0, double.infinity);

            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < figures.length; i++)
                  SizedBox(
                    width: (cols == 2 && i == figures.length - 1) ? width : cardWidth,
                    child: Container(
                      decoration: BoxDecoration(
                        color: palette.sheet,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.rule),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: Column(
                          children: [
                            Container(height: 3, color: palette.gold),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                              child: Column(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: palette.emerald.withValues(alpha: 0.10),
                                    ),
                                    child: Icon(figures[i].$1, size: 18, color: palette.emerald),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    figures[i].$3,
                                    style: TextStyle(
                                      fontFamily: arabicFont,
                                      fontSize: 28,
                                      fontWeight: FontWeight.w700,
                                      color: palette.emerald,
                                      height: 1.15,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    figures[i].$2.toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                      color: palette.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        FutureBuilder<CachedResult<CorpusOverview>?>(
          future: live,
          builder: (context, snapshot) {
            final result = snapshot.data;
            if (result == null) return const SizedBox.shrink();
            final count = result.data.poemCount;
            final label = strings.countLabel(count, 'detail.singlePoem', 'detail.poemsCount');
            return Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                strings.t('home.onlineCount', {'count': label}),
                style: TextStyle(fontSize: 16, color: palette.muted),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline();

  static const _years = ['1853', '1881', '1888', '1895', '1902', '1903', '1907', '1912', '1927'];

  @override
  Widget build(BuildContext context) {
    final strings = SettingsScope.of(context).strings;
    final palette = DiwanPalette.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.only(start: 16),
      decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: palette.gold))),
      child: Column(
        children: [
          for (final year in _years)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 64,
                  child: Text(
                    year,
                    style: TextStyle(fontFamily: arabicFont, fontSize: 20, fontWeight: FontWeight.w700, color: palette.emerald),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      strings.t('time.$year'),
                      textAlign: TextAlign.justify,
                      style: TextStyle(fontSize: 16, color: palette.ink),
                    ),
                  ),
                ),
              ]),
            ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = DiwanPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: TextStyle(fontFamily: arabicFont, fontSize: 30, fontWeight: FontWeight.w700, height: 1.2, color: palette.ink),
      ),
    );
  }
}

class _Paragraph extends StatelessWidget {
  const _Paragraph(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = DiwanPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        textAlign: TextAlign.justify,
        style: TextStyle(fontSize: 17, height: 1.55, color: palette.ink),
      ),
    );
  }
}

class _Offer extends StatelessWidget {
  const _Offer({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = DiwanPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: palette.rule))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: palette.ink)),
        const SizedBox(height: 2),
        Text(
          text,
          textAlign: TextAlign.justify,
          style: TextStyle(fontSize: 15, color: palette.muted, height: 1.45),
        ),
      ]),
    );
  }
}
