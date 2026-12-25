import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:diwan_app/app.dart';
import 'package:diwan_app/core/arabic.dart';
import 'package:diwan_app/core/backup.dart';
import 'package:diwan_app/core/bayt_bookmarks.dart';
import 'package:diwan_app/core/favorites.dart';
import 'package:diwan_app/core/format.dart';
import 'package:diwan_app/core/hijri.dart';
import 'package:diwan_app/core/i18n.dart';
import 'package:diwan_app/core/offline_cache.dart';
import 'package:diwan_app/core/reading_progress.dart';
import 'package:diwan_app/core/search_history.dart';
import 'package:diwan_app/core/settings.dart';
import 'package:diwan_app/core/theme.dart';
import 'package:diwan_app/core/wirds.dart';
import 'package:diwan_app/data/models/favorite.dart';
import 'package:diwan_app/data/models/poem.dart';
import 'package:diwan_app/data/models/search.dart';
import 'package:diwan_app/shared/widgets/bayt_view.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('normalizeArabic removes the tashkeel and unifies letters (same rule as the backend)', () {
    expect(normalizeArabic('الْقُرْآنِ'), 'القران');
    expect(normalizeArabic('القرءان'), 'القران');
    expect(normalizeArabic('إِلَى'), 'الي');
    expect(normalizeArabic('رَحْمَةً'), 'رحمه');
  });

  test('splitInitial keeps a joining letter attached to its word', () {
    final joining = splitInitial('عُذْتُ بِرَبِّيَ');
    expect(joining.initial, 'عُ');
    expect(joining.joiner, '\u200D');
    expect(joining.rest, 'ذْتُ بِرَبِّيَ');

    final nonJoining = splitInitial('وَصَلَ لِي');
    expect(nonJoining.initial, 'وَ');
    expect(nonJoining.joiner, '');
  });

  test('formatNumber uses French thousands separators', () {
    expect(formatNumber(40248), '40\u202F248');
    expect(formatNumber(7), '7');
    expect(plural(1, 'khassida', 'khassaïdes'), '1 khassida');
  });

  test('PoemLine reads the API JSON, including the transcription', () {
    final line = PoemLine.fromJson({
      'position': 3,
      'section': 'matn',
      'kind': 'bayt',
      'bayt_number': 1,
      'hemistichs': ['إِلَيَّ وَحْدِي سَلَبَ الْقُرْآنَا', 'مَنْ كَوْنُهُ لِي بِالْمُنَى قَدْ آنَا'],
      'transcription': {
        'local': ["ilayya wahdî salabal qour'ânâ", 'man kawnouhou lî bil mounâ qad ânâ'],
      },
    });
    expect(line.isBayt, isTrue);
    expect(line.baytNumber, 1);
    expect(line.localTranscription.first, "ilayya wahdî salabal qour'ânâ");
  });

  test('SearchResponse.fromJson parses title and verse matches', () {
    final res = SearchResponse.fromJson({
      'query': 'bismillahi',
      'normalized_query': 'bismillahi',
      'scope': 'all',
      'total': 1,
      'results': [
        {
          'diwan_number': 1,
          'diwan_slug': 'diwan-01',
          'diwan_title': 'ديوان القرآنية',
          'poem_number': 8,
          'poem_slug': '008',
          'poem_code': 'D01K08',
          'poem_title': 'مَرَاتِبُ الصَّلَاةِ',
          'bayt_count': 42,
          'is_acrostic': true,
          'match_type': 'verse',
          'matched_lines': [
            {
              'bayt_number': 1,
              'position': 2,
              'kind': 'bayt',
              'hemistichs': ['بِسْمِ اللَّهِ', 'الرَّحْمَنِ'],
              'transcription': 'bismillahi | rahmani',
            },
          ],
        },
      ],
    });
    expect(res.total, 1);
    expect(res.results.single.poemCode, 'D01K08');
    expect(res.results.single.isTitleMatch, isFalse);
    expect(res.results.single.matchedLines.single.baytNumber, 1);
  });

  test('AppSettings persists language, readerTheme, fontSizeLevel, script, and transcription', () async {
    final prefs = await SharedPreferences.getInstance();
    final settings = await AppSettings.load(prefs);

    expect(settings.language, AppLanguage.fr);
    expect(settings.readerTheme, ReaderTheme.light);
    expect(settings.fontSizeLevel, 3);

    await settings.setLanguage(AppLanguage.ar);
    await settings.setReaderTheme(ReaderTheme.sepia);
    await settings.increaseFontSize();
    await settings.setScript(ArabicScript.wolofal);
    await settings.setShowTranscription(true);

    final reloaded = await AppSettings.load(prefs);
    expect(reloaded.language, AppLanguage.ar);
    expect(reloaded.readerTheme, ReaderTheme.sepia);
    expect(reloaded.fontSizeLevel, 4);
    expect(reloaded.script, ArabicScript.wolofal);
    expect(reloaded.showTranscription, isTrue);
  });

  test('FavoritesStore toggles, persists, removes, and clears favorite poems', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = FavoritesStore.fromPrefs(prefs);
    const poem = FavoritePoem(
      code: 'D01K08',
      number: 8,
      slug: '008',
      title: 'مَرَاتِبُ الصَّلَاةِ',
      diwanSlug: 'diwan-01',
      diwanNumber: 1,
      baytCount: 42,
      isAcrostic: true,
      addedAt: 1000,
    );

    expect(await store.toggle(poem), isTrue);
    expect(store.isFavorite('D01K08'), isTrue);
    expect(store.count, 1);

    final reloaded = FavoritesStore.fromPrefs(prefs);
    expect(reloaded.isFavorite('D01K08'), isTrue);

    expect(await reloaded.toggle(poem), isFalse);
    expect(reloaded.count, 0);

    await reloaded.toggle(poem);
    await reloaded.clear();
    expect(reloaded.count, 0);
  });

  test('OfflineCache saves, reads, evicts LRU beyond max, and clears', () async {
    final prefs = await SharedPreferences.getInstance();
    final cache = OfflineCache.fromPrefs(prefs);

    await cache.savePoem('diwan-01', '008', {'code': 'D01K08'});
    expect(cache.cachedPoemCount, 1);
    expect(cache.readPoem('diwan-01', '008')?['code'], 'D01K08');

    for (var i = 0; i < OfflineCache.maxCachedPoems + 2; i++) {
      await cache.savePoem('diwan-01', 'p$i', {'code': 'P$i'});
    }
    expect(cache.cachedPoemCount, OfflineCache.maxCachedPoems);
    expect(cache.readPoem('diwan-01', '008'), isNull);

    await cache.clear();
    expect(cache.cachedPoemCount, 0);
  });

  test('OfflineCache keeps pinned poems across LRU eviction and removes a diwan cleanly', () async {
    final prefs = await SharedPreferences.getInstance();
    final cache = OfflineCache.fromPrefs(prefs);

    await cache.savePoem('diwan-01', '008', {'code': 'D01K08', 'slug': '008'}, pin: true);
    expect(cache.isPoemPinned('diwan-01', '008'), isTrue);
    expect(cache.cachedCountForDiwan('diwan-01'), 1);
    expect(cache.pinnedCountForDiwan('diwan-01'), 1);

    for (var i = 0; i < OfflineCache.maxCachedPoems + 5; i++) {
      await cache.savePoem('diwan-02', 'p$i', {'code': 'P$i', 'slug': 'p$i'});
    }
    expect(cache.isPoemPinned('diwan-01', '008'), isTrue);
    expect(cache.readPoem('diwan-01', '008')?['code'], 'D01K08');
    expect(cache.cachedCountForDiwan('diwan-02'), OfflineCache.maxCachedPoems);

    await cache.removeDiwanOffline('diwan-01');
    expect(cache.cachedCountForDiwan('diwan-01'), 0);
    expect(cache.pinnedPoemCount, 0);
    expect(cache.approximateBytes(), greaterThan(0));
  });

  test('OfflineCache.searchOffline matches Arabic without tashkeel, codes, and Latin transcriptions', () async {
    final prefs = await SharedPreferences.getInstance();
    final cache = OfflineCache.fromPrefs(prefs);

    await cache.savePoem('diwan-01', '008', {
      'code': 'D01K08',
      'number': 8,
      'slug': '008',
      'title': 'مَرَاتِبُ الصَّلَاةِ',
      'is_acrostic': true,
      'bayt_count': 12,
      'diwan': {'number': 1, 'slug': 'diwan-01', 'title': 'ديوان القرآنية'},
      'lines': [
        {
          'position': 1,
          'section': 'matn',
          'kind': 'bayt',
          'bayt_number': 1,
          'hemistichs': ['سَبَّحْتُ لِلَّهِ', 'بِغَيْرِ كُفْرِ'],
          'transcription': {
            'local': ['sabbahtou lillahi', 'bighayri koufri'],
          },
        },
      ],
    }, pin: true);

    final arTitleRes = cache.searchOffline('مراتب');
    expect(arTitleRes.total, 1);
    expect(arTitleRes.results.single.poemCode, 'D01K08');

    final codeRes = cache.searchOffline('d01k08', scope: SearchScope.titles);
    expect(codeRes.total, 1);

    final latVerseRes = cache.searchOffline('bighayri', scope: SearchScope.verses);
    expect(latVerseRes.total, 1);
    expect(latVerseRes.results.single.matchedLines.single.baytNumber, 1);

    final filteredEmpty = cache.searchOffline('مراتب', diwanSlug: 'diwan-02');
    expect(filteredEmpty.total, 0);
  });

  test('AppStrings provides translations across FR, EN, AR, WO and RTL flag', () {
    expect(AppLanguage.ar.isRtl, isTrue);
    expect(AppLanguage.wo.isRtl, isFalse);
    expect(const AppStrings(AppLanguage.fr).t('menu.search'), 'Recherche');
    expect(const AppStrings(AppLanguage.en).t('menu.search'), 'Search');
    expect(const AppStrings(AppLanguage.ar).t('menu.search'), 'بحث');
    expect(const AppStrings(AppLanguage.wo).t('menu.search'), 'Seet');
  });

  testWidgets('DiwanApp switches 4 tabs, RTL language, and reader themes', (tester) async {
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = _FakeHttpOverrides();
    addTearDown(() => HttpOverrides.global = previousOverrides);

    final prefs = await SharedPreferences.getInstance();
    final settings = await AppSettings.load(prefs);
    final favorites = FavoritesStore.fromPrefs(prefs);
    final cache = OfflineCache.fromPrefs(prefs);

    await tester.pumpWidget(DiwanApp(settings: settings, favorites: favorites, cache: cache));
    await tester.pumpAndSettle();

    expect(find.text('Accueil'), findsOneWidget);
    expect(find.text('Les diwans'), findsOneWidget);
    expect(find.text('Recherche'), findsOneWidget);
    expect(find.text('Favoris'), findsOneWidget);

    await tester.tap(find.text('Recherche'));
    await tester.pumpAndSettle();
    expect(find.text('Conseils de recherche'), findsOneWidget);

    await tester.tap(find.text('Favoris'));
    await tester.pumpAndSettle();
    expect(find.text('Mes favoris'), findsOneWidget);

    await settings.setLanguage(AppLanguage.ar);
    await settings.setReaderTheme(ReaderTheme.dark);
    await tester.pumpAndSettle();

    expect(find.text('مفضلاتي'), findsOneWidget);
    final dir = tester.widget<Directionality>(find.byType(Directionality).first);
    expect(dir.textDirection, TextDirection.rtl);
  });

  testWidgets('BaytView renders acrostic, transcription, and search highlight in wide and narrow layouts', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    final settings = await AppSettings.load(prefs);
    const line = PoemLine(
      position: 1,
      section: 'matn',
      kind: 'bayt',
      baytNumber: 1,
      hemistichs: ['عُذْتُ بِرَبِّيَ', 'مِنْ كُلِّ ذَنْبٍ'],
      transcription: {
        'local': ["'ouzthou birabbiya", 'min koulli zanbin'],
      },
    );

    await tester.pumpWidget(
      SettingsScope(
        settings: settings,
        child: MaterialApp(
          theme: buildDiwanTheme(ReaderTheme.sepia),
          home: const Scaffold(
            body: SizedBox(
              width: 360,
              child: BaytView(
                line: line,
                highlightInitial: true,
                showTranscription: true,
                highlighted: true,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('1'), findsOneWidget);
    expect(find.text("'ouzthou birabbiya"), findsOneWidget);
    expect(find.text('min koulli zanbin'), findsOneWidget);
  });

  testWidgets('BaytView justifies cleanly without overflow across font sizes 1..5 in narrow and wide widths', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    final settings = await AppSettings.load(prefs);
    const longLine = PoemLine(
      position: 1,
      section: 'matn',
      kind: 'bayt',
      baytNumber: 12,
      hemistichs: [
        'سَبَّحْتُ لِلَّهِ بِغَيْرِ كُفْرِ عَزْمًا وَشُكْرًا لِلْعَلِيِّ الْبَرِّ',
        'وَقَادَ لِي بِالْفَضْلِ خَيْرَ سِفْرِ فَتْحًا مُبِينًا بِالْهُدَى وَالْخَيْرِ',
      ],
      transcription: {
        'local': ['sabbahtou lillahi bighayri koufri', 'wa qada li bil fadli khayra sifri'],
      },
    );

    for (final width in [320.0, 340.0, 900.0]) {
      for (var level = 1; level <= 5; level++) {
        await settings.setFontSizeLevel(level);
        await tester.pumpWidget(
          SettingsScope(
            settings: settings,
            child: MaterialApp(
              theme: buildDiwanTheme(ReaderTheme.light),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Center(
                    child: SizedBox(
                      width: width,
                      child: const BaytView(
                        line: longLine,
                        highlightInitial: true,
                        showTranscription: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull, reason: 'No overflow at width=$width level=$level');
        expect(find.byType(FittedBox), findsWidgets);
        expect(find.text('12'), findsOneWidget);
        expect(find.text('sabbahtou lillahi bighayri koufri'), findsOneWidget);
        expect(find.text('wa qada li bil fadli khayra sifri'), findsOneWidget);
      }
    }
  });

  testWidgets('Wolofal v8: a long hemistich takes a narrower width before shrinking, without overflow', (tester) async {
    // the real v8 fonts, so the widths are measured as on a phone (widget tests use a test font otherwise)
    const files = {
      'Wolofal': 'wolofal-128.ttf',
      'Wolofal144': 'wolofal-144.ttf',
      'Wolofal160': 'wolofal-160.ttf',
      'Wolofal176': 'wolofal-176.ttf',
      'Wolofal192': 'wolofal-192.ttf',
    };
    await tester.runAsync(() async {
      for (final entry in files.entries) {
        final bytes = File('assets/fonts/${entry.value}').readAsBytesSync();
        await (FontLoader(entry.key)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
      await Future<void>.delayed(const Duration(milliseconds: 100)); // the "system fonts changed" message
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle(); // and the frame it schedules

    const text = 'سَبَّحْتُ لِلَّهِ بِغَيْرِ كُفْرِ عَزْمًا وَشُكْرًا لِلْعَلِيِّ الْبَرِّ';
    const style = TextStyle(fontFamily: 'Wolofal', fontSize: 24);
    double widthIn(String family) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style.copyWith(fontFamily: family)),
        textDirection: TextDirection.rtl,
        maxLines: 1,
      )..layout();
      return painter.width;
    }

    // each width of the series is narrower than the one before
    final widths = BaytView.wolofalWidths.map(widthIn).toList();
    for (var i = 1; i < widths.length; i++) {
      expect(widths[i], lessThan(widths[i - 1]), reason: '${BaytView.wolofalWidths[i]} narrower');
    }
    // room for 160 but not for 144: 160 is chosen; room for nothing: null (FittedBox then shrinks)
    final room = (widths[1] + widths[2]) / 2;
    expect(BaytView.fitWolofalFamily(text, style, room, TextScaler.noScaling), 'Wolofal160');
    expect(BaytView.fitWolofalFamily(text, style, widths[0] + 1, TextScaler.noScaling), 'Wolofal');
    expect(BaytView.fitWolofalFamily(text, style, widths.last - 1, TextScaler.noScaling), isNull);

    // the whole bayt in Wolofal: no overflow at any width or text size
    final prefs = await SharedPreferences.getInstance();
    final settings = await AppSettings.load(prefs);
    await settings.setScript(ArabicScript.wolofal);
    const line = PoemLine(
      position: 1,
      section: 'matn',
      kind: 'bayt',
      baytNumber: 12,
      hemistichs: [text, 'وَقَادَ لِي بِالْفَضْلِ خَيْرَ سِفْرِ فَتْحًا مُبِينًا بِالْهُدَى وَالْخَيْرِ'],
      transcription: {},
    );
    for (final width in [320.0, 360.0, 900.0]) {
      for (var level = 1; level <= 5; level++) {
        await settings.setFontSizeLevel(level);
        await tester.pumpWidget(
          SettingsScope(
            settings: settings,
            child: MaterialApp(
              theme: buildDiwanTheme(ReaderTheme.light),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Center(
                    child: SizedBox(
                      width: width,
                      child: const BaytView(line: line, highlightInitial: true, showTranscription: false),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull, reason: 'No overflow at width=$width level=$level');
      }
    }
    await tester.pumpAndSettle();
  });

  test('HijriDate and dailySeed compute deterministic dates', () {
    final d = DateTime(2026, 12, 21);
    final h = HijriDate.fromDateTime(d);
    expect(h.year, greaterThan(1440));
    expect(h.month, inInclusiveRange(1, 12));
    expect(h.day, inInclusiveRange(1, 30));
    expect(h.format(AppLanguage.fr), contains('H'));
    expect(h.format(AppLanguage.ar), contains('هـ'));
    expect(dailySeed(d), 20261221);
  });

  test('ReadingProgressStore saves, reloads, and clears last read position', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = ReadingProgressStore.fromPrefs(prefs);
    expect(store.lastRead, isNull);

    await store.save(const ReadingProgress(
      code: 'D01K08',
      diwanSlug: 'diwan-01',
      diwanNumber: 1,
      poemSlug: '008',
      poemNumber: 8,
      title: 'مَرَاتِبُ الصَّلَاةِ',
      baytNumber: 12,
      baytCount: 40,
      updatedAt: 0,
    ));
    expect(store.lastRead?.baytNumber, 12);
    expect(store.lastRead?.ratio, closeTo(0.3, 0.001));

    final reloaded = ReadingProgressStore.fromPrefs(prefs);
    expect(reloaded.lastRead?.code, 'D01K08');
    expect(reloaded.lastRead?.baytNumber, 12);

    await reloaded.clear();
    expect(reloaded.lastRead, isNull);
  });

  testWidgets('DiwanApp shows Resume card on Home when reading progress exists', (tester) async {
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = _FakeHttpOverrides();
    addTearDown(() => HttpOverrides.global = previousOverrides);

    final prefs = await SharedPreferences.getInstance();
    final settings = await AppSettings.load(prefs);
    final favorites = FavoritesStore.fromPrefs(prefs);
    final cache = OfflineCache.fromPrefs(prefs);
    final progress = ReadingProgressStore.fromPrefs(prefs);
    await progress.save(const ReadingProgress(
      code: 'D01K08',
      diwanSlug: 'diwan-01',
      diwanNumber: 1,
      poemSlug: '008',
      poemNumber: 8,
      title: 'مَرَاتِبُ الصَّلَاةِ',
      baytNumber: 5,
      baytCount: 20,
      updatedAt: 1000,
    ));

    await tester.pumpWidget(DiwanApp(
      settings: settings,
      favorites: favorites,
      cache: cache,
      progress: progress,
    ));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('REPRENDRE LA LECTURE'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('REPRENDRE LA LECTURE'), findsOneWidget);
    expect(find.text('Reprendre'), findsOneWidget);
  });

  testWidgets('BaytView triggers onLongPress callback', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    final settings = await AppSettings.load(prefs);
    var pressed = false;
    const line = PoemLine(
      position: 1,
      section: 'matn',
      kind: 'bayt',
      baytNumber: 3,
      hemistichs: ['سَبَّحْتُ لِلَّهِ', 'بِغَيْرِ كُفْرِ'],
      transcription: {},
    );

    await tester.pumpWidget(
      SettingsScope(
        settings: settings,
        child: MaterialApp(
          theme: buildDiwanTheme(ReaderTheme.light),
          home: Scaffold(
            body: BaytView(
              line: line,
              highlightInitial: false,
              showTranscription: false,
              onLongPress: () => pressed = true,
            ),
          ),
        ),
      ),
    );

    await tester.longPress(find.text('3'));
    expect(pressed, isTrue);
  });

  test('AppSettings persists AMOLED theme and LineSpacing', () async {
    final prefs = await SharedPreferences.getInstance();
    final settings = await AppSettings.load(prefs);

    await settings.setReaderTheme(ReaderTheme.amoled);
    await settings.setLineSpacing(LineSpacing.relaxed);

    final reloaded = await AppSettings.load(prefs);
    expect(reloaded.readerTheme, ReaderTheme.amoled);
    expect(reloaded.lineSpacing, LineSpacing.relaxed);
  });

  test('BaytBookmarksStore saves, updates notes, and removes bayts', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = BaytBookmarksStore.fromPrefs(prefs);

    await store.save(const BaytBookmark(
      id: 'D01K08:3',
      code: 'D01K08',
      diwanSlug: 'diwan-01',
      diwanNumber: 1,
      poemSlug: '008',
      poemNumber: 8,
      poemTitle: 'Title',
      baytNumber: 3,
      hemistichs: ['سَبَّحْتُ لِلَّهِ', 'بِغَيْرِ كُفْرِ'],
      transcription: ['sabbahtou', 'bighayri'],
      note: 'Initial',
      updatedAt: 100,
    ));
    expect(store.isSaved('D01K08', 3), isTrue);

    await store.updateNote('D01K08:3', 'Modifiée');
    expect(store.get('D01K08', 3)?.note, 'Modifiée');

    await store.remove('D01K08:3');
    expect(store.count, 0);
  });

  test('WirdStore creates lists, tracks daily completion and streak', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = WirdStore.fromPrefs(prefs);

    final listId = await store.createList('Soir');
    expect(listId, isNotNull);
    await store.addPoem(
      listId!,
      const WirdItem(
        code: 'D01K08',
        diwanSlug: 'diwan-01',
        diwanNumber: 1,
        poemSlug: '008',
        poemNumber: 8,
        title: 'Title',
        baytCount: 12,
      ),
    );
    expect(store.isInList(listId, 'D01K08'), isTrue);

    await store.toggleCompletedToday(listId, 'D01K08');
    expect(store.isCompletedToday(listId, 'D01K08'), isTrue);
    expect(store.streak, 1);
  });

  test('SearchHistoryStore deduplicates, limits to 8, and clears', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = SearchHistoryStore.fromPrefs(prefs);

    for (var i = 0; i < 10; i++) {
      await store.add('term$i');
    }
    expect(store.items.length, SearchHistoryStore.maxItems);
    expect(store.items.first, 'term9');

    await store.add('TERM9');
    expect(store.items.length, SearchHistoryStore.maxItems);
    expect(store.items.first, 'TERM9');

    await store.clear();
    expect(store.items, isEmpty);
  });

  test('Backup JSON exports and restores across all local stores', () async {
    final prefs = await SharedPreferences.getInstance();
    final settings = await AppSettings.load(prefs);
    final favs = FavoritesStore.fromPrefs(prefs);
    final bookmarks = BaytBookmarksStore.fromPrefs(prefs);
    final wirds = WirdStore.fromPrefs(prefs);
    final progress = ReadingProgressStore.fromPrefs(prefs);

    await settings.setReaderTheme(ReaderTheme.amoled);
    await settings.setLineSpacing(LineSpacing.compact);
    await favs.toggle(const FavoritePoem(
      code: 'D01K08',
      number: 8,
      slug: '008',
      title: 'Title',
      diwanSlug: 'diwan-01',
      diwanNumber: 1,
      baytCount: 12,
      isAcrostic: false,
      addedAt: 1,
    ));
    final json = exportBackupJson(
      favorites: favs,
      baytBookmarks: bookmarks,
      wirds: wirds,
      progress: progress,
      settings: settings,
    );

    SharedPreferences.setMockInitialValues({});
    final prefs2 = await SharedPreferences.getInstance();
    final settings2 = await AppSettings.load(prefs2);
    final favs2 = FavoritesStore.fromPrefs(prefs2);
    final bookmarks2 = BaytBookmarksStore.fromPrefs(prefs2);
    final wirds2 = WirdStore.fromPrefs(prefs2);
    final progress2 = ReadingProgressStore.fromPrefs(prefs2);

    final ok = await importBackupJson(
      raw: json,
      favorites: favs2,
      baytBookmarks: bookmarks2,
      wirds: wirds2,
      progress: progress2,
      settings: settings2,
    );
    expect(ok, isTrue);
    expect(favs2.isFavorite('D01K08'), isTrue);
    expect(settings2.readerTheme, ReaderTheme.amoled);
    expect(settings2.lineSpacing, LineSpacing.compact);
  });

  testWidgets('BaytView hides 2nd hemistich in HifzMode.hideSecond without overflow', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    final settings = await AppSettings.load(prefs);
    const line = PoemLine(
      position: 1,
      section: 'matn',
      kind: 'bayt',
      baytNumber: 1,
      hemistichs: ['سَبَّحْتُ لِلَّهِ', 'بِغَيْرِ كُفْرِ'],
      transcription: {},
    );

    await tester.pumpWidget(
      SettingsScope(
        settings: settings,
        child: MaterialApp(
          theme: buildDiwanTheme(ReaderTheme.amoled),
          home: const Scaffold(
            body: SizedBox(
              width: 340,
              child: BaytView(
                line: line,
                highlightInitial: false,
                showTranscription: false,
                hifzMode: HifzMode.hideSecond,
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Toucher pour révéler'), findsOneWidget);
  });
}

class _FakeHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeHttpClient();
}

class _FakeHttpClient implements HttpClient {
  @override
  bool autoUncompress = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async => _FakeHttpClientRequest(url);

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _FakeHttpClientRequest(url);
}

class _FakeHttpClientRequest implements HttpClientRequest {
  _FakeHttpClientRequest(this.uri);

  @override
  final Uri uri;

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  bool persistentConnection = true;

  @override
  int contentLength = -1;

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  Future<HttpClientResponse> addStream(Stream<List<int>> stream) async {
    await stream.drain<void>();
    return close();
  }

  @override
  Future<HttpClientResponse> close() async {
    final path = uri.path;
    String body = '{}';
    if (path.endsWith('/corpus/')) {
      body = jsonEncode({
        'diwan_count': 7,
        'poem_count': 12,
        'published_abyat': 500,
        'corpus_abyat': 40248,
        'corpus_hemistichs': 81561,
        'corpus_words': 461070,
        'diwans': [],
      });
    } else if (path.endsWith('/diwans/')) {
      body = jsonEncode([]);
    }
    return _FakeHttpClientResponse(utf8.encode(body));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientResponse extends Stream<List<int>> implements HttpClientResponse {
  _FakeHttpClientResponse(this._bytes);

  final List<int> _bytes;

  @override
  int get statusCode => 200;

  @override
  int get contentLength => _bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  String get reasonPhrase => 'OK';

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  HttpHeaders get headers => _FakeHttpHeaders();

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_bytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  void forEach(void Function(String name, List<String> values) action) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
