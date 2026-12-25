import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/api_client.dart';
import '../../core/arabic.dart';
import '../../core/bayt_bookmarks.dart';
import '../../core/favorites.dart';
import '../../core/format.dart';
import '../../core/offline_cache.dart';
import '../../core/pdf_saver.dart';
import '../../core/reading_progress.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../core/wirds.dart';
import '../../data/models/favorite.dart';
import '../../data/models/poem.dart';
import '../../shared/widgets/arabic_text.dart';
import '../../shared/widgets/bayt_card_sheet.dart';
import '../../shared/widgets/bayt_view.dart';
import '../../shared/widgets/message_view.dart';
import '../../shared/widgets/script_toggle.dart';
import '../../shared/widgets/skeleton.dart';

/// One khassida: its name, opening text, abyat, closing text, transcription, PDF export,
/// theme/font-size controls, favorites, and neighbours.
class PoemScreen extends StatefulWidget {
  const PoemScreen({
    super.key,
    required this.diwanSlug,
    required this.poemSlug,
    this.initialBaytNumber,
  });

  final String diwanSlug;
  final String poemSlug;
  final int? initialBaytNumber;

  @override
  State<PoemScreen> createState() => _PoemScreenState();
}

class _PoemScreenState extends State<PoemScreen> {
  static const List<double> _reciteSpeeds = [0.5, 1.0, 1.5, 2.0];

  final _scrollController = ScrollController();
  final _targetKey = GlobalKey();
  Future<CachedResult<PoemDetail>>? _poem;
  PoemDetail? _loadedPoem;
  String? _apiUrl;
  bool _exportingPdf = false;
  bool _savingOffline = false;
  bool _scrolledToInitial = false;
  bool _savedInitialProgress = false;
  int _lastSavedBayt = 0;
  DateTime? _lastProgressWrite;
  int? _bookmarkedBayt;
  double _scrollRatio = 0;
  HifzMode _hifzMode = HifzMode.off;
  final Map<int, Set<int>> _revealedMap = {};
  bool _reciting = false;
  bool _autoScrolling = false;
  double _reciteSpeed = 1.0;
  Timer? _scrollTimer;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScrollProgress);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final url = SettingsScope.of(context).apiBaseUrl;
    if (url != _apiUrl) {
      _apiUrl = url;
      _poem = _fetch();
    }
  }

  @override
  void dispose() {
    _scrollTimer?.cancel();
    _disableWakelock();
    _scrollController.removeListener(_onScrollProgress);
    _scrollController.dispose();
    super.dispose();
  }

  void _enableWakelock() {
    try {
      WakelockPlus.enable();
    } catch (_) {
      // Ignored in tests or unsupported environments.
    }
  }

  void _disableWakelock() {
    try {
      WakelockPlus.disable();
    } catch (_) {
      // Ignored in tests or unsupported environments.
    }
  }

  void _onScrollProgress() {
    final poem = _loadedPoem;
    if (poem == null || poem.summary.baytCount <= 0 || !_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= 0) return;
    final nextRatio = (pos.pixels / pos.maxScrollExtent).clamp(0.0, 1.0);
    if ((nextRatio - _scrollRatio).abs() >= 0.015 && mounted) {
      setState(() => _scrollRatio = nextRatio);
    }
    final isAtBottom = pos.pixels >= pos.maxScrollExtent - 24;
    final estBayt = isAtBottom
        ? poem.summary.baytCount
        : (nextRatio * poem.summary.baytCount).round().clamp(1, poem.summary.baytCount);
    if (estBayt == _lastSavedBayt) return;
    final now = DateTime.now();
    if (!isAtBottom && _lastProgressWrite != null && now.difference(_lastProgressWrite!).inMilliseconds < 250) {
      return;
    }
    _lastProgressWrite = now;
    _saveProgress(poem, estBayt);
  }

  void _saveInitialProgress(PoemDetail poem) {
    if (_savedInitialProgress) return;
    _savedInitialProgress = true;
    _loadedPoem = poem;
    final progressStore = ReadingProgressScope.of(context);
    final existing = progressStore.lastRead;
    final initialBayt = widget.initialBaytNumber ??
        (existing != null && existing.code == poem.summary.code ? existing.baytNumber : 1);
    _bookmarkedBayt = widget.initialBaytNumber ?? _bookmarkedBayt;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final fitsOnScreen = widget.initialBaytNumber == null &&
          _scrollController.hasClients &&
          _scrollController.position.maxScrollExtent <= 24;
      _saveProgress(poem, fitsOnScreen ? poem.summary.baytCount : initialBayt);
    });
  }

  void _saveProgress(PoemDetail poem, int baytNumber) {
    final clamped = poem.summary.baytCount > 0 ? baytNumber.clamp(1, poem.summary.baytCount) : baytNumber;
    _lastSavedBayt = clamped;
    ReadingProgressScope.of(context).save(ReadingProgress(
      code: poem.summary.code,
      diwanSlug: poem.diwanSlug,
      diwanNumber: poem.diwanNumber,
      poemSlug: poem.summary.slug,
      poemNumber: poem.summary.number,
      title: poem.summary.title,
      baytNumber: clamped,
      baytCount: poem.summary.baytCount,
      updatedAt: 0,
    ));
  }

  void _toggleRecitation() {
    HapticFeedback.selectionClick();
    if (_reciting) {
      _stopRecitation();
    } else {
      setState(() {
        _reciting = true;
        _autoScrolling = true;
      });
      _enableWakelock();
      _startScrollTimer();
    }
  }

  void _stopRecitation() {
    _scrollTimer?.cancel();
    _scrollTimer = null;
    _disableWakelock();
    if (!mounted) return;
    setState(() {
      _reciting = false;
      _autoScrolling = false;
    });
  }

  void _toggleAutoScroll() {
    if (_autoScrolling) {
      _scrollTimer?.cancel();
      _scrollTimer = null;
      setState(() => _autoScrolling = false);
    } else {
      setState(() => _autoScrolling = true);
      _startScrollTimer();
    }
  }

  void _setReciteSpeed(double speed) {
    HapticFeedback.selectionClick();
    setState(() => _reciteSpeed = speed);
  }

  void _toggleHifz(int linePos, int hemistichIndex) {
    setState(() {
      final set = _revealedMap.putIfAbsent(linePos, () => <int>{});
      if (!set.add(hemistichIndex)) set.remove(hemistichIndex);
    });
  }

  void _setHifzMode(HifzMode mode) {
    HapticFeedback.selectionClick();
    setState(() {
      _hifzMode = mode;
      _revealedMap.clear();
    });
  }

  void _revealAllHifz(PoemDetail poem) {
    HapticFeedback.selectionClick();
    setState(() {
      for (final line in poem.lines) {
        if (!line.isBayt) continue;
        _revealedMap[line.position] = {for (var i = 0; i < line.hemistichs.length; i++) i};
      }
    });
  }

  void _jumpToBaytNumber(PoemDetail poem, int baytNum) {
    final idx = poem.lines.indexWhere((l) => l.baytNumber == baytNum);
    if (idx < 0 || !_scrollController.hasClients) return;
    setState(() => _bookmarkedBayt = baytNum);
    final pos = _scrollController.position;
    final approxOffset = (260.0 + idx * 92.0).clamp(0.0, pos.maxScrollExtent);
    _scrollController.animateTo(approxOffset, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  void _showJumpSheet(PoemDetail poem) {
    final strings = SettingsScope.of(context).strings;
    final palette = DiwanPalette.of(context);
    final controller = TextEditingController();
    final acrosticItems = <(String, int)>[];
    if (poem.summary.isAcrostic) {
      for (final line in poem.lines) {
        if (!line.isBayt || line.baytNumber == null || line.hemistichs.isEmpty) continue;
        if (acrosticItems.length >= 24) break;
        acrosticItems.add((splitInitial(line.hemistichs.first).initial, line.baytNumber!));
      }
    }

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.t('jump.title'),
                style: TextStyle(fontFamily: arabicFont, fontSize: 22, fontWeight: FontWeight.w700, color: palette.ink),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: '${strings.t('jump.placeholder')} (1 – ${poem.summary.baytCount})',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      final n = int.tryParse(controller.text.trim());
                      Navigator.of(sheetContext).pop();
                      if (n != null && n >= 1) _jumpToBaytNumber(poem, n);
                    },
                    child: Text(strings.t('jump.go')),
                  ),
                ],
              ),
              if (acrosticItems.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(strings.t('jump.acrosticSummary'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final item in acrosticItems)
                      ActionChip(
                        label: Text(item.$1, style: const TextStyle(fontFamily: arabicFont, fontSize: 18)),
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _jumpToBaytNumber(poem, item.$2);
                        },
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showWirdPickerSheet(PoemDetail poem) {
    final strings = SettingsScope.of(context).strings;
    final palette = DiwanPalette.of(context);
    final wirds = WirdScope.of(context);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.t('wird.addToWird'),
                style: TextStyle(fontFamily: arabicFont, fontSize: 22, fontWeight: FontWeight.w700, color: palette.ink),
              ),
              const SizedBox(height: 8),
              for (final list in wirds.lists)
                ListTile(
                  leading: Icon(
                    wirds.isInList(list.id, poem.summary.code) ? Icons.check_circle : Icons.playlist_add,
                    color: palette.emerald,
                  ),
                  title: Text(list.name),
                  onTap: () async {
                    HapticFeedback.selectionClick();
                    if (wirds.isInList(list.id, poem.summary.code)) {
                      await wirds.removePoem(list.id, poem.summary.code);
                    } else {
                      await wirds.addPoem(
                        list.id,
                        WirdItem(
                          code: poem.summary.code,
                          diwanSlug: poem.diwanSlug,
                          diwanNumber: poem.diwanNumber,
                          poemSlug: poem.summary.slug,
                          poemNumber: poem.summary.number,
                          title: poem.summary.title,
                          baytCount: poem.summary.baytCount,
                        ),
                      );
                    }
                    if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showBaytNoteDialog(PoemDetail poem, PoemLine line) async {
    final strings = SettingsScope.of(context).strings;
    final bookmarks = BaytBookmarksScope.of(context);
    final baytNum = line.baytNumber ?? 1;
    final existing = bookmarks.get(poem.summary.code, baytNum);
    final controller = TextEditingController(text: existing?.note ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t('bayt.actionsTitle', {'n': '$baytNum'})),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: InputDecoration(hintText: strings.t('bayt.notePlaceholder')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.t('action.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.t('action.confirm')),
          ),
        ],
      ),
    );
    if (saved != true) return;
    HapticFeedback.selectionClick();
    await bookmarks.save(BaytBookmark(
      id: BaytBookmark.makeId(poem.summary.code, baytNum),
      code: poem.summary.code,
      diwanSlug: poem.diwanSlug,
      diwanNumber: poem.diwanNumber,
      poemSlug: poem.summary.slug,
      poemNumber: poem.summary.number,
      poemTitle: poem.summary.title,
      baytNumber: baytNum,
      hemistichs: line.hemistichs,
      transcription: line.localTranscription,
      note: controller.text.trim(),
      updatedAt: 0,
    ));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.t('bayt.savedInNotes'))),
    );
  }

  void _startScrollTimer() {
    _scrollTimer?.cancel();
    _scrollTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted || !_autoScrolling || !_scrollController.hasClients) return;
      final pos = _scrollController.position;
      final next = pos.pixels + (1.4 * _reciteSpeed);
      if (next >= pos.maxScrollExtent) {
        _scrollController.jumpTo(pos.maxScrollExtent);
        _scrollTimer?.cancel();
        _scrollTimer = null;
        if (mounted) setState(() => _autoScrolling = false);
        return;
      }
      _scrollController.jumpTo(next);
    });
  }

  String _formatBaytForShare(PoemDetail poem, PoemLine line, AppSettings settings) {
    final strings = settings.strings;
    final buffer = StringBuffer()..writeln(line.hemistichs.join('  ·  '));
    if (settings.showTranscription && line.localTranscription.isNotEmpty) {
      buffer.writeln(line.localTranscription.join(' | '));
    }
    buffer
      ..writeln()
      ..write('— Cheikh Ahmadou Bamba · ${strings.t('diwan.label')} ${poem.diwanNumber}, '
          '${strings.t('poem.label')} ${poem.summary.number}');
    if (line.baytNumber != null) {
      buffer.write(', Bayt ${line.baytNumber}');
    }
    return buffer.toString();
  }

  void _showBaytActions(PoemDetail poem, PoemLine line) {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final palette = DiwanPalette.of(context);
    final formatted = _formatBaytForShare(poem, line, settings);
    final baytNum = line.baytNumber ?? 1;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.t('bayt.actionsTitle', {'n': '$baytNum'}),
                style: TextStyle(fontFamily: arabicFont, fontSize: 22, fontWeight: FontWeight.w700, color: palette.ink),
              ),
              const SizedBox(height: 6),
              ArabicText(
                line.hemistichs.join('  ·  '),
                size: 18,
                align: TextAlign.right,
                height: 1.6,
                maxLines: 2,
                color: palette.muted,
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: Icon(Icons.copy_outlined, color: palette.emerald),
                title: Text(strings.t('bayt.copy')),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await Clipboard.setData(ClipboardData(text: formatted));
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(strings.t('bayt.copied'))),
                  );
                },
              ),
              ListTile(
                leading: Icon(Icons.share_outlined, color: palette.emerald),
                title: Text(strings.t('bayt.share')),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await Share.share(formatted, subject: poem.summary.title);
                },
              ),
              ListTile(
                leading: Icon(Icons.image_outlined, color: palette.gold),
                title: Text(strings.t('card.create')),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  showBaytCardSheet(context, poem, line);
                },
              ),
              if (line.baytNumber != null) ...[
                ListTile(
                  leading: Icon(Icons.note_add_outlined, color: palette.emerald),
                  title: Text(strings.t('bayt.saveNote')),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _showBaytNoteDialog(poem, line);
                  },
                ),
                ListTile(
                  leading: Icon(Icons.bookmark_add_outlined, color: palette.gold),
                  title: Text(strings.t('bayt.bookmarkHere')),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.of(sheetContext).pop();
                    setState(() => _bookmarkedBayt = baytNum);
                    _saveProgress(poem, baytNum);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(strings.t('bayt.bookmarked', {'n': '$baytNum'}))),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<CachedResult<PoemDetail>> _fetch() {
    final cache = CacheScope.of(context);
    return ApiClient(_apiUrl!, cache: cache).poemWithCache(widget.diwanSlug, widget.poemSlug);
  }

  void _reload() => setState(() {
        _scrolledToInitial = false;
        _savedInitialProgress = false;
        _poem = _fetch();
      });

  void _open(PoemLink link) {
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => PoemScreen(diwanSlug: widget.diwanSlug, poemSlug: link.slug),
    ));
  }

  void _maybeScrollToInitialBayt(PoemDetail poem) {
    final target = widget.initialBaytNumber;
    if (_scrolledToInitial || target == null) return;
    _scrolledToInitial = true;

    final idx = poem.lines.indexWhere((l) => l.baytNumber == target);
    if (idx < 0) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final keyContext = _targetKey.currentContext;
      if (keyContext != null) {
        Scrollable.ensureVisible(keyContext, duration: const Duration(milliseconds: 300), alignment: 0.25);
        return;
      }
      if (_scrollController.hasClients) {
        final approxOffset = (280.0 + idx * 82.0).clamp(0.0, _scrollController.position.maxScrollExtent);
        _scrollController.jumpTo(approxOffset);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final ctx = _targetKey.currentContext;
          if (ctx != null) {
            Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 250), alignment: 0.25);
          }
        });
      }
    });
  }

  Future<void> _toggleOfflinePin(PoemDetail poem) async {
    if (_savingOffline) return;
    final strings = SettingsScope.of(context).strings;
    final cache = CacheScope.of(context);
    setState(() => _savingOffline = true);
    try {
      if (cache.isPoemPinned(poem.diwanSlug, poem.summary.slug)) {
        await cache.unpinPoem(poem.diwanSlug, poem.summary.slug);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.t('offline.removed'))),
        );
      } else {
        final raw = cache.readPoem(poem.diwanSlug, poem.summary.slug);
        if (raw != null) {
          await cache.savePoem(poem.diwanSlug, poem.summary.slug, raw, pin: true);
        } else {
          await ApiClient(_apiUrl!, cache: cache).poem(poem.diwanSlug, poem.summary.slug, pin: true);
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.t('offline.savedPoem'))),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _savingOffline = false);
    }
  }

  Future<void> _toggleFavorite(PoemDetail poem) async {
    final strings = SettingsScope.of(context).strings;
    final favorites = FavoritesScope.of(context);
    final added = await favorites.toggle(FavoritePoem(
      code: poem.summary.code,
      number: poem.summary.number,
      slug: poem.summary.slug,
      title: poem.summary.title,
      diwanSlug: poem.diwanSlug,
      diwanNumber: poem.diwanNumber,
      baytCount: poem.summary.baytCount,
      isAcrostic: poem.summary.isAcrostic,
      addedAt: 0,
    ));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.t(added ? 'reader.addedFavorite' : 'reader.removedFavorite'))),
    );
  }

  Future<void> _shareText(PoemDetail poem) async {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final buffer = StringBuffer()
      ..writeln('${poem.summary.title} (${poem.summary.code})')
      ..writeln('${strings.t('diwan.label')} ${poem.diwanNumber} · ${formatNumber(poem.summary.baytCount)} ${strings.t('poem.abyat')}')
      ..writeln();
    for (final line in poem.lines) {
      if (line.isBayt && line.baytNumber != null) {
        buffer.writeln('${line.baytNumber}. ${line.hemistichs.join('   |   ')}');
      } else {
        buffer.writeln(line.hemistichs.join(' '));
      }
      if (settings.showTranscription && line.localTranscription.isNotEmpty) {
        buffer.writeln(line.localTranscription.join(' | '));
      }
    }
    await Share.share(buffer.toString(), subject: poem.summary.title);
  }

  Future<void> _downloadAndSharePdf(PoemDetail poem) async {
    if (_exportingPdf) return;
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final pdfUri = ApiClient(_apiUrl!).poemPdfUri(
      widget.diwanSlug,
      widget.poemSlug,
      script: settings.script,
      transcription: settings.showTranscription,
    );

    if (kIsWeb) {
      await launchUrl(pdfUri, mode: LaunchMode.externalApplication);
      return;
    }

    setState(() => _exportingPdf = true);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.t('pdf.generating'))),
    );

    try {
      final result = await ApiClient(_apiUrl!).downloadPoemPdf(
        widget.diwanSlug,
        widget.poemSlug,
        script: settings.script,
        transcription: settings.showTranscription,
        fallbackFilename: '${poem.summary.code}.pdf',
      );
      if (!mounted) return;
      await saveAndSharePdfBytes(
        bytes: result.bytes,
        filename: result.filename,
        subject: poem.summary.title,
        fallbackUri: pdfUri,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${strings.t('pdf.error')} $e'),
          action: SnackBarAction(
            label: strings.t('reader.openPdfBrowser'),
            onPressed: () => launchUrl(pdfUri, mode: LaunchMode.externalApplication),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _exportingPdf = false);
      }
    }
  }

  void _openReaderSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => const _ReaderOptionsSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final palette = DiwanPalette.of(context);
    final favorites = FavoritesScope.of(context);

    return FutureBuilder<CachedResult<PoemDetail>>(
      future: _poem,
      builder: (context, snapshot) {
        final poem = snapshot.data?.data;
        final isFav = poem != null && favorites.isFavorite(poem.summary.code);

        return Scaffold(
          appBar: AppBar(
            title: Text(poem == null ? strings.t('poem.label') : '${strings.t('poem.label')} ${poem.summary.number}'),
            actions: [
              if (poem != null) ...[
                IconButton(
                  tooltip: strings.t(_reciting ? 'recite.exit' : 'recite.mode'),
                  icon: Icon(
                    _reciting ? Icons.stop_circle_outlined : Icons.play_circle_outline,
                    color: _reciting ? palette.emerald : null,
                  ),
                  onPressed: _toggleRecitation,
                ),
                if (!_reciting) ...[
                  IconButton(
                    tooltip: strings.t('jump.title'),
                    icon: const Icon(Icons.format_list_numbered),
                    onPressed: () => _showJumpSheet(poem),
                  ),
                  IconButton(
                    tooltip: strings.t('hifz.label'),
                    icon: Icon(
                      _hifzMode == HifzMode.off ? Icons.visibility_outlined : Icons.visibility_off,
                      color: _hifzMode == HifzMode.off ? null : palette.gold,
                    ),
                    onPressed: () => _setHifzMode(
                      _hifzMode == HifzMode.off
                          ? HifzMode.hideSecond
                          : (_hifzMode == HifzMode.hideSecond ? HifzMode.hideAll : HifzMode.off),
                    ),
                  ),
                  IconButton(
                    tooltip: strings.t('wird.addToWird'),
                    icon: const Icon(Icons.playlist_add),
                    onPressed: () => _showWirdPickerSheet(poem),
                  ),
                  IconButton(
                    tooltip: strings.t(isFav ? 'reader.removeFromFavorites' : 'reader.addToFavorites'),
                    icon: Icon(
                      isFav ? Icons.favorite : Icons.favorite_border,
                      color: isFav ? palette.rubric : null,
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      _toggleFavorite(poem);
                    },
                  ),
                ],
              ],
              IconButton(
                tooltip: strings.t('reader.options'),
                icon: const Icon(Icons.tune),
                onPressed: _openReaderSettingsSheet,
              ),
            ],
            bottom: poem != null
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(3),
                    child: LinearProgressIndicator(
                      value: _scrollRatio,
                      minHeight: 3,
                      backgroundColor: palette.rule.withValues(alpha: 0.4),
                      valueColor: AlwaysStoppedAnimation<Color>(palette.gold),
                    ),
                  )
                : null,
          ),
          body: _body(snapshot, settings),
          bottomNavigationBar: _reciting
              ? _RecitationBar(
                  autoScrolling: _autoScrolling,
                  speed: _reciteSpeed,
                  speeds: _reciteSpeeds,
                  onTogglePlay: _toggleAutoScroll,
                  onSelectSpeed: _setReciteSpeed,
                  onExit: _stopRecitation,
                )
              : null,
        );
      },
    );
  }

  Widget _body(AsyncSnapshot<CachedResult<PoemDetail>> snapshot, AppSettings settings) {
    final strings = settings.strings;
    final palette = DiwanPalette.of(context);

    if (snapshot.connectionState != ConnectionState.done) {
      return const PoemSkeleton();
    }
    if (snapshot.hasError) {
      return MessageView.forError(
        context,
        snapshot.error,
        onRetry: _reload,
        notFoundMessage: strings.t('error.poemNotFound'),
      );
    }

    final result = snapshot.requireData;
    final poem = result.data;
    final lines = poem.lines;
    _saveInitialProgress(poem);
    _maybeScrollToInitialBayt(poem);

    // item 0: header; then one item per line; last item: previous / next
    return Column(
      children: [
        if (_hifzMode != HifzMode.off)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: palette.stone,
              border: Border(bottom: BorderSide(color: palette.rule)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text(strings.t('hifz.hideSecond')),
                    selected: _hifzMode == HifzMode.hideSecond,
                    showCheckmark: false,
                    onSelected: (_) => _setHifzMode(HifzMode.hideSecond),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: Text(strings.t('hifz.hideAll')),
                    selected: _hifzMode == HifzMode.hideAll,
                    showCheckmark: false,
                    onSelected: (_) => _setHifzMode(HifzMode.hideAll),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    label: Text(strings.t('hifz.revealAll')),
                    onPressed: () => _revealAllHifz(poem),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    label: Text(strings.t('hifz.off')),
                    onPressed: () => _setHifzMode(HifzMode.off),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: EdgeInsets.fromLTRB(12, 8, 12, _reciting ? 88 : 28),
            itemCount: lines.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return _PoemHeader(
                  poem: poem,
                  fromCache: result.fromCache,
                  isFavorite: FavoritesScope.of(context).isFavorite(poem.summary.code),
                  isPinnedOffline: CacheScope.of(context).isPoemPinned(poem.diwanSlug, poem.summary.slug),
                  savingOffline: _savingOffline,
                  exportingPdf: _exportingPdf,
                  reciting: _reciting,
                  onToggleFavorite: () => _toggleFavorite(poem),
                  onToggleOffline: () => _toggleOfflinePin(poem),
                  onDownloadPdf: () => _downloadAndSharePdf(poem),
                  onShareText: () => _shareText(poem),
                  onToggleRecitation: _toggleRecitation,
                );
              }
              if (index == lines.length + 1) return _Neighbours(poem: poem, onOpen: _open);

              final line = lines[index - 1];
              final previous = index > 1 ? lines[index - 2] : null;
              final newSection = previous == null || previous.section != line.section;
              final highlightNum = _bookmarkedBayt ?? widget.initialBaytNumber;
              final isTarget = highlightNum != null && line.baytNumber == highlightNum;

              return _Sheet(
                first: index == 1,
                last: index == lines.length,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (newSection) ...[
                      if (previous != null) const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider()),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          '❖ ${strings.t('section.${line.section}').toUpperCase()} ❖',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: palette.gold,
                          ),
                        ),
                      ),
                    ],
                    if (line.isBayt)
                      BaytView(
                        key: (widget.initialBaytNumber != null && line.baytNumber == widget.initialBaytNumber) ? _targetKey : null,
                        line: line,
                        highlightInitial: poem.summary.isAcrostic,
                        showTranscription: settings.showTranscription,
                        highlighted: isTarget,
                        noted: line.baytNumber != null &&
                            BaytBookmarksScope.of(context).isSaved(poem.summary.code, line.baytNumber!),
                        hifzMode: _hifzMode,
                        revealedHemistichs: _revealedMap[line.position] ?? const {},
                        onToggleReveal: (i) => _toggleHifz(line.position, i),
                        onLongPress: () => _showBaytActions(poem, line),
                      )
                    else
                      _ProseLine(
                        line: line,
                        acrostic: poem.summary.isAcrostic,
                        showTranscription: settings.showTranscription,
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The text is set on a light "sheet", like a printed diwan page. Each line is one piece of the sheet.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.child, required this.first, required this.last});

  final Widget child;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final palette = DiwanPalette.of(context);
    final side = BorderSide(color: palette.rule);
    return Container(
      padding: EdgeInsets.fromLTRB(12, first ? 18 : 0, 12, last ? 18 : 0),
      decoration: BoxDecoration(
        color: palette.sheet,
        border: Border(left: side, right: side, top: first ? side : BorderSide.none, bottom: last ? side : BorderSide.none),
      ),
      child: child,
    );
  }
}

class _PoemHeader extends StatelessWidget {
  const _PoemHeader({
    required this.poem,
    required this.fromCache,
    required this.isFavorite,
    required this.isPinnedOffline,
    required this.savingOffline,
    required this.exportingPdf,
    required this.reciting,
    required this.onToggleFavorite,
    required this.onToggleOffline,
    required this.onDownloadPdf,
    required this.onShareText,
    required this.onToggleRecitation,
  });

  final PoemDetail poem;
  final bool fromCache;
  final bool isFavorite;
  final bool isPinnedOffline;
  final bool savingOffline;
  final bool exportingPdf;
  final bool reciting;
  final VoidCallback onToggleFavorite;
  final VoidCallback onToggleOffline;
  final VoidCallback onDownloadPdf;
  final VoidCallback onShareText;
  final VoidCallback onToggleRecitation;

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final palette = DiwanPalette.of(context);
    final s = poem.summary;

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 18),
      child: Column(
        children: [
          if (fromCache)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: palette.stone, borderRadius: BorderRadius.circular(6)),
                child: Row(
                  children: [
                    Icon(Icons.cloud_off, size: 16, color: palette.muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(strings.t('offline.banner'), style: TextStyle(fontSize: 13, color: palette.muted)),
                    ),
                  ],
                ),
              ),
            ),
          ArabicText(poem.diwanTitle, size: 19, color: palette.emerald, height: 1.5),
          Text(
            '${strings.t('poem.label')} ${s.number}, ${formatNumber(s.baytCount)} ${strings.t('poem.abyat')}',
            style: TextStyle(color: palette.muted),
          ),
          const SizedBox(height: 10),
          ArabicText(s.title, size: 32, weight: FontWeight.w700, height: 1.6),
          if (!reciting) ...[
            if (s.isAcrostic)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  strings.t('poem.acrosticNote'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.muted, height: 1.4),
                ),
              ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                ActionChip(
                  avatar: Icon(Icons.play_circle_outline, size: 18, color: palette.emerald),
                  label: Text(strings.t('recite.mode')),
                  onPressed: onToggleRecitation,
                ),
                ActionChip(
                  avatar: Icon(
                    isFavorite ? Icons.favorite : Icons.favorite_border,
                    size: 18,
                    color: isFavorite ? palette.rubric : palette.emerald,
                  ),
                  label: Text(strings.t(isFavorite ? 'reader.removeFromFavorites' : 'reader.addToFavorites')),
                  onPressed: onToggleFavorite,
                ),
                ActionChip(
                  avatar: Icon(
                    isPinnedOffline ? Icons.offline_pin : Icons.download_for_offline_outlined,
                    size: 18,
                    color: palette.emerald,
                  ),
                  label: Text(savingOffline ? '…' : strings.t(isPinnedOffline ? 'offline.savedPoem' : 'offline.savePoem')),
                  onPressed: savingOffline ? null : onToggleOffline,
                ),
                ActionChip(
                  avatar: Icon(Icons.picture_as_pdf_outlined, size: 18, color: palette.emerald),
                  label: Text(exportingPdf ? '…' : strings.t('reader.downloadPdf')),
                  onPressed: exportingPdf ? null : onDownloadPdf,
                ),
                ActionChip(
                  avatar: Icon(Icons.share_outlined, size: 18, color: palette.emerald),
                  label: Text(strings.t('reader.shareText')),
                  onPressed: onShareText,
                ),
              ],
            ),
            const SizedBox(height: 12),
            const ScriptToggle(),
            const SizedBox(height: 10),
            // Compact Theme + Font size toolbar matching web
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: palette.sheet,
                border: Border.all(color: palette.rule),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final t in ReaderTheme.values)
                        ChoiceChip(
                          label: Text(strings.t(_themeKey(t))),
                          selected: settings.readerTheme == t,
                          showCheckmark: false,
                          selectedColor: palette.emerald,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: settings.readerTheme == t ? palette.onEmerald : palette.ink,
                          ),
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            settings.setReaderTheme(t);
                          },
                        ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: strings.t('reader.zoomOut'),
                        icon: const Text('A-', style: TextStyle(fontWeight: FontWeight.w700)),
                        onPressed: settings.fontSizeLevel > 1 ? settings.decreaseFontSize : null,
                      ),
                      Text('${settings.fontSizeLevel}/5', style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
                      IconButton(
                        tooltip: strings.t('reader.zoomIn'),
                        icon: const Text('A+', style: TextStyle(fontWeight: FontWeight.w700)),
                        onPressed: settings.fontSizeLevel < 5 ? settings.increaseFontSize : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.t('poem.showTranscription'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.ink)),
              subtitle: Text(strings.t('poem.transcriptionSub'), style: TextStyle(color: palette.muted)),
              value: settings.showTranscription,
              onChanged: settings.setShowTranscription,
            ),
            const SizedBox(height: 4),
            Text(
              strings.t('bayt.longPressHint'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: palette.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _RecitationBar extends StatelessWidget {
  const _RecitationBar({
    required this.autoScrolling,
    required this.speed,
    required this.speeds,
    required this.onTogglePlay,
    required this.onSelectSpeed,
    required this.onExit,
  });

  final bool autoScrolling;
  final double speed;
  final List<double> speeds;
  final VoidCallback onTogglePlay;
  final ValueChanged<double> onSelectSpeed;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final strings = SettingsScope.of(context).strings;
    final palette = DiwanPalette.of(context);

    return Material(
      color: palette.sheet,
      elevation: 8,
      child: Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: palette.gold, width: 1.5))),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              FilledButton.icon(
                onPressed: onTogglePlay,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
                icon: Icon(autoScrolling ? Icons.pause : Icons.play_arrow, size: 18),
                label: Text(strings.t(autoScrolling ? 'recite.pause' : 'recite.play')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final s in speeds)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: ChoiceChip(
                            label: Text('${s == s.toInt() ? s.toInt() : s}×'),
                            selected: speed == s,
                            showCheckmark: false,
                            selectedColor: palette.emerald,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: speed == s ? palette.onEmerald : palette.ink,
                            ),
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => onSelectSpeed(s),
                          ),
                        ),
                      const SizedBox(width: 4),
                      Icon(Icons.wb_sunny_outlined, size: 15, color: palette.gold),
                      const SizedBox(width: 4),
                      Text(
                        strings.t('recite.screenAwake'),
                        style: TextStyle(fontSize: 11, color: palette.muted, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: strings.t('recite.exit'),
                icon: Icon(Icons.close, color: palette.muted),
                onPressed: onExit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReaderOptionsSheet extends StatelessWidget {
  const _ReaderOptionsSheet();

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final palette = DiwanPalette.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              strings.t('reader.options'),
              style: TextStyle(fontFamily: arabicFont, fontSize: 22, fontWeight: FontWeight.w700, color: palette.ink),
            ),
            const SizedBox(height: 14),
            Text(strings.t('reader.themeLabel'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final t in ReaderTheme.values)
                  ChoiceChip(
                    label: Text(strings.t(_themeKey(t))),
                    selected: settings.readerTheme == t,
                    showCheckmark: false,
                    selectedColor: palette.emerald,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: settings.readerTheme == t ? palette.onEmerald : palette.ink,
                    ),
                    onSelected: (_) => settings.setReaderTheme(t),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(strings.t('reader.fontSizeLabel'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton(
                  onPressed: settings.fontSizeLevel > 1 ? settings.decreaseFontSize : null,
                  child: const Text('A-'),
                ),
                Expanded(
                  child: Slider(
                    min: 1,
                    max: 5,
                    divisions: 4,
                    value: settings.fontSizeLevel.toDouble(),
                    activeColor: palette.emerald,
                    onChanged: (v) => settings.setFontSizeLevel(v.round()),
                  ),
                ),
                OutlinedButton(
                  onPressed: settings.fontSizeLevel < 5 ? settings.increaseFontSize : null,
                  child: const Text('A+'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(strings.t('reader.spacingLabel'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final s in LineSpacing.values)
                  ChoiceChip(
                    label: Text(strings.t(_spacingKey(s))),
                    selected: settings.lineSpacing == s,
                    showCheckmark: false,
                    selectedColor: palette.emerald,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: settings.lineSpacing == s ? palette.onEmerald : palette.ink,
                    ),
                    onSelected: (_) => settings.setLineSpacing(s),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(strings.t('script.label'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
            const SizedBox(height: 8),
            const ScriptToggle(),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.t('poem.showTranscription'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.ink)),
              value: settings.showTranscription,
              onChanged: settings.setShowTranscription,
            ),
          ],
        ),
      ),
    );
  }
}

String _themeKey(ReaderTheme theme) {
  switch (theme) {
    case ReaderTheme.light:
      return 'reader.themeLight';
    case ReaderTheme.sepia:
      return 'reader.themeSepia';
    case ReaderTheme.dark:
      return 'reader.themeDark';
    case ReaderTheme.amoled:
      return 'reader.themeAmoled';
  }
}

String _spacingKey(LineSpacing spacing) {
  switch (spacing) {
    case LineSpacing.compact:
      return 'reader.spacingCompact';
    case LineSpacing.normal:
      return 'reader.spacingNormal';
    case LineSpacing.relaxed:
      return 'reader.spacingRelaxed';
  }
}

class _ProseLine extends StatelessWidget {
  const _ProseLine({required this.line, required this.acrostic, required this.showTranscription});

  final PoemLine line;
  final bool acrostic;
  final bool showTranscription;

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final palette = DiwanPalette.of(context);
    final isTitle = line.kind == 'title';
    final isHeader = line.kind == 'header';
    final parts = line.localTranscription;
    final scale = settings.fontSizeScale;
    final text = line.hemistichs.join(' ');
    final style = arabicStyle(
      size: (isTitle ? 26 : (isHeader ? 20 : 22)) * scale,
      weight: isTitle || isHeader ? FontWeight.w700 : FontWeight.w400,
      color: (isTitle || isHeader) && acrostic ? palette.rubric : palette.ink,
      height: settings.lineSpacing.height,
      script: settings.script,
    );

    return Padding(
      padding: EdgeInsets.only(top: isHeader ? 18 : 6, bottom: 6),
      child: Column(children: [
        line.acrosticSpans.isEmpty
            ? Text(text, textDirection: TextDirection.rtl, textAlign: TextAlign.center, style: style)
            : Text.rich(
                _highlighted(text, line.acrosticSpans, style, palette.rubric),
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
              ),
        if (showTranscription && parts.isNotEmpty)
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              parts.join(' '),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15.0 * (0.85 + 0.15 * scale),
                color: palette.transcription,
                height: 1.45,
              ),
            ),
          ),
      ]),
    );
  }

  /// Splits [text] around each of [spans], colouring only those parts red.
  TextSpan _highlighted(String text, List<String> spans, TextStyle style, Color rubric) {
    final children = <TextSpan>[];
    var rest = text;
    for (final span in spans) {
      final i = rest.indexOf(span);
      if (i == -1) continue;
      if (i > 0) children.add(TextSpan(text: rest.substring(0, i)));
      children.add(TextSpan(text: span, style: TextStyle(color: rubric)));
      rest = rest.substring(i + span.length);
    }
    if (rest.isNotEmpty) children.add(TextSpan(text: rest));
    return TextSpan(style: style, children: children.isEmpty ? [TextSpan(text: text)] : children);
  }
}

class _Neighbours extends StatelessWidget {
  const _Neighbours({required this.poem, required this.onOpen});

  final PoemDetail poem;
  final void Function(PoemLink) onOpen;

  @override
  Widget build(BuildContext context) {
    final strings = SettingsScope.of(context).strings;
    if (poem.previous == null && poem.next == null) return const SizedBox(height: 8);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Row(children: [
        Expanded(child: poem.previous == null ? const SizedBox.shrink() : _link(context, poem.previous!, strings.t('poem.previous'), CrossAxisAlignment.start)),
        const SizedBox(width: 12),
        Expanded(child: poem.next == null ? const SizedBox.shrink() : _link(context, poem.next!, strings.t('poem.next'), CrossAxisAlignment.end)),
      ]),
    );
  }

  Widget _link(BuildContext context, PoemLink link, String label, CrossAxisAlignment alignment) {
    final palette = DiwanPalette.of(context);
    return InkWell(
      onTap: () => onOpen(link),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: palette.gold))),
        child: Column(crossAxisAlignment: alignment, children: [
          Text(label, style: TextStyle(fontSize: 13, color: palette.muted)),
          ArabicText(
            link.title,
            size: 18,
            color: palette.emerald,
            height: 1.6,
            maxLines: 2,
            align: alignment == CrossAxisAlignment.start ? TextAlign.left : TextAlign.right,
          ),
        ]),
      ),
    );
  }
}
