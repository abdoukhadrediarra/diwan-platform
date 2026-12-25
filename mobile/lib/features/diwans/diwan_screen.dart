import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/arabic.dart';
import '../../core/favorites.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/offline_cache.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../data/models/diwan.dart';
import '../../data/models/favorite.dart';
import '../../data/models/poem.dart';
import '../../shared/widgets/arabic_text.dart';
import '../../shared/widgets/language_menu.dart';
import '../../shared/widgets/message_view.dart';
import '../../shared/widgets/number_badge.dart';
import '../../shared/widgets/skeleton.dart';
import '../poem/poem_screen.dart';

/// One diwan and its published khassaïdes, with search by name/number and 50-per-page pagination.
class DiwanScreen extends StatefulWidget {
  const DiwanScreen({super.key, required this.slug, required this.number, required this.title});

  final String slug;
  final int number;
  final String title;

  @override
  State<DiwanScreen> createState() => _DiwanScreenState();
}

class _DiwanScreenState extends State<DiwanScreen> {
  static const int _pageSize = 50;

  final _scrollController = ScrollController();
  Future<CachedResult<DiwanDetail>>? _diwan;
  String? _apiUrl;
  String _query = '';
  String _filterMode = 'all';
  int _currentPage = 1;
  bool _downloading = false;
  int _downloadDone = 0;
  int _downloadTotal = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final url = SettingsScope.of(context).apiBaseUrl;
    if (url != _apiUrl) {
      _apiUrl = url;
      _diwan = _fetch();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<CachedResult<DiwanDetail>> _fetch() {
    final cache = CacheScope.of(context);
    return ApiClient(_apiUrl!, cache: cache).diwanWithCache(widget.slug);
  }

  void _reload() => setState(() => _diwan = _fetch());

  Future<void> _downloadOffline() async {
    if (_downloading) return;
    final strings = SettingsScope.of(context).strings;
    final cache = CacheScope.of(context);
    setState(() {
      _downloading = true;
      _downloadDone = 0;
      _downloadTotal = 0;
    });
    try {
      final count = await ApiClient(_apiUrl!, cache: cache).downloadDiwanOffline(
        widget.slug,
        onProgress: (done, total) {
          if (!mounted) return;
          setState(() {
            _downloadDone = done;
            _downloadTotal = total;
          });
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.t('offline.downloadDone', {'count': '$count'}))),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _removeOffline() async {
    final strings = SettingsScope.of(context).strings;
    await CacheScope.of(context).removeDiwanOffline(widget.slug);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.t('offline.removed'))),
    );
  }

  List<PoemSummary> _filter(List<PoemSummary> poems, String diwanSlug, OfflineCache cache) {
    final raw = _query.trim();
    final q = normalizeArabic(raw);
    final lower = raw.toLowerCase();
    return poems.where((p) {
      if (raw.isNotEmpty &&
          !normalizeArabic(p.title).contains(q) &&
          '${p.number}' != raw &&
          !p.code.toLowerCase().contains(lower)) {
        return false;
      }
      switch (_filterMode) {
        case 'acrostic':
          return p.isAcrostic;
        case 'short':
          return p.baytCount <= 30;
        case 'medium':
          return p.baytCount > 30 && p.baytCount <= 100;
        case 'long':
          return p.baytCount > 100;
        case 'offline':
          return cache.isPoemCached(diwanSlug, p.slug);
        default:
          return true;
      }
    }).toList();
  }

  void _goToPage(int page) {
    setState(() => _currentPage = page);
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = SettingsScope.of(context).strings;
    final palette = DiwanPalette.of(context);
    final favorites = FavoritesScope.of(context);
    final cache = CacheScope.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('${strings.t('diwan.label')} ${widget.number}'),
        actions: const [LanguageMenu()],
      ),
      body: FutureBuilder<CachedResult<DiwanDetail>>(
        future: _diwan,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const DiwanListSkeleton();
          }
          if (snapshot.hasError) {
            return MessageView.forError(
              context,
              snapshot.error,
              onRetry: _reload,
              notFoundMessage: strings.t('error.diwanNotFound'),
            );
          }

          final result = snapshot.requireData;
          final diwan = result.data;
          final filtered = _filter(diwan.poems, diwan.summary.slug, cache);
          final totalPages = math.max(1, (filtered.length / _pageSize).ceil());
          final safePage = _currentPage.clamp(1, totalPages);
          final startIndex = (safePage - 1) * _pageSize;
          final endIndex = math.min(startIndex + _pageSize, filtered.length);
          final pagePoems = filtered.isEmpty ? const <PoemSummary>[] : filtered.sublist(startIndex, endIndex);
          final showPagination = filtered.length > _pageSize;

          return RefreshIndicator(
            onRefresh: () async {
              _reload();
              await _diwan?.catchError((_) => result);
            },
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              itemCount: pagePoems.length + 1 + (showPagination ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return _header(
                    diwan: diwan,
                    shown: filtered.length,
                    fromCache: result.fromCache,
                    start: filtered.isEmpty ? 0 : startIndex + 1,
                    end: endIndex,
                    showPagination: showPagination,
                    palette: palette,
                  );
                }
                if (showPagination && index == pagePoems.length + 1) {
                  return _PaginationBar(
                    currentPage: safePage,
                    totalPages: totalPages,
                    onPageChanged: _goToPage,
                  );
                }
                final poem = pagePoems[index - 1];
                final isFav = favorites.isFavorite(poem.code);
                return _PoemRow(
                  poem: poem,
                  isFavorite: isFav,
                  isCached: cache.isPoemCached(diwan.summary.slug, poem.slug),
                  onToggleFavorite: () => favorites.toggle(FavoritePoem(
                    code: poem.code,
                    number: poem.number,
                    slug: poem.slug,
                    title: poem.title,
                    diwanSlug: diwan.summary.slug,
                    diwanNumber: diwan.summary.number,
                    baytCount: poem.baytCount,
                    isAcrostic: poem.isAcrostic,
                    addedAt: 0,
                  )),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => PoemScreen(diwanSlug: diwan.summary.slug, poemSlug: poem.slug),
                  )),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _header({
    required DiwanDetail diwan,
    required int shown,
    required bool fromCache,
    required int start,
    required int end,
    required bool showPagination,
    required DiwanPalette palette,
  }) {
    final strings = SettingsScope.of(context).strings;
    final s = diwan.summary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fromCache)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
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
        Row(children: [
          NumberBadge(s.number, size: 34),
          const SizedBox(width: 10),
          Text('${strings.t('diwan.label')} ${s.number}', style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
        ]),
        const SizedBox(height: 8),
        ArabicText(s.title.isEmpty ? widget.title : s.title, size: 34, weight: FontWeight.w700, align: TextAlign.left, height: 1.5),
        const SizedBox(height: 12),
        Divider(color: palette.ink),
        Wrap(children: [
          _Fact(strings.t('diwan.poemsOnline'), formatNumber(s.poemCount)),
          _Fact(strings.t('diwan.abyatOnline'), formatNumber(s.publishedAbyat)),
          _Fact(strings.t('diwan.abyatTotal'), formatNumber(s.corpusAbyat)),
        ]),
        const Divider(),
        const SizedBox(height: 16),
        if (diwan.poems.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              strings.t('diwan.emptyText'),
              style: TextStyle(fontSize: 16, color: palette.muted, height: 1.5),
            ),
          )
        else ...[
          _buildOfflineCard(diwan, palette, strings),
          const SizedBox(height: 12),
          TextField(
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.right,
            style: arabicStyle(size: 20, height: 1.4, color: palette.ink),
            decoration: InputDecoration(
              hintText: strings.t('diwan.searchHint'),
              hintTextDirection: TextDirection.rtl,
              labelText: strings.t('diwan.searchLabel'),
              prefixIcon: const Icon(Icons.search),
            ),
            onChanged: (value) => setState(() {
              _query = value;
              _currentPage = 1;
            }),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final mode in const [
                  ('all', 'filter.all'),
                  ('acrostic', 'filter.acrostic'),
                  ('short', 'filter.short'),
                  ('medium', 'filter.medium'),
                  ('long', 'filter.long'),
                  ('offline', 'filter.offline'),
                ])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      label: Text(strings.t(mode.$2)),
                      selected: _filterMode == mode.$1,
                      showCheckmark: false,
                      selectedColor: palette.emerald,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _filterMode == mode.$1 ? palette.onEmerald : palette.ink,
                      ),
                      onSelected: (_) => setState(() {
                        _filterMode = mode.$1;
                        _currentPage = 1;
                      }),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Text(
              shown == 0
                  ? strings.t('diwan.noMatch')
                  : showPagination
                      ? strings.t('pagination.showing', {
                          'start': '$start',
                          'end': '$end',
                          'total': '$shown',
                        })
                      : strings.countLabel(shown, 'detail.singlePoem', 'detail.poemsCount'),
              style: TextStyle(color: palette.muted),
            ),
          ),
          Divider(color: palette.ink),
        ],
      ],
    );
  }

  Widget _buildOfflineCard(DiwanDetail diwan, DiwanPalette palette, AppStrings strings) {
    final cache = CacheScope.of(context);
    final total = diwan.poems.length;
    final cachedCount = cache.cachedCountForDiwan(diwan.summary.slug);
    final pinnedCount = cache.pinnedCountForDiwan(diwan.summary.slug);
    final allReady = total > 0 && cachedCount >= total;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.sheet,
        border: Border.all(color: allReady ? palette.emerald.withValues(alpha: 0.45) : palette.rule),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                allReady ? Icons.offline_pin : Icons.download_for_offline_outlined,
                color: palette.emerald,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _downloading && _downloadTotal > 0
                      ? strings.t('offline.downloadingProgress', {
                          'done': '$_downloadDone',
                          'total': '$_downloadTotal',
                        })
                      : allReady
                          ? strings.t('offline.ready')
                          : strings.t('offline.savedCount', {
                              'saved': '$cachedCount',
                              'total': '$total',
                            }),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: palette.ink),
                ),
              ),
              if (!_downloading) ...[
                if (!allReady)
                  FilledButton.tonalIcon(
                    onPressed: _downloadOffline,
                    icon: const Icon(Icons.download, size: 16),
                    label: Text(strings.t('offline.downloadDiwan')),
                  ),
                if (pinnedCount > 0)
                  TextButton(
                    onPressed: _removeOffline,
                    child: Text(strings.t('offline.removeDiwan')),
                  ),
              ],
            ],
          ),
          if (_downloading) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: _downloadTotal > 0 ? (_downloadDone / _downloadTotal).clamp(0.0, 1.0) : null,
              color: palette.emerald,
            ),
          ],
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = DiwanPalette.of(context);
    return SizedBox(
      width: 150,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: palette.muted)),
          Text(
            value,
            style: TextStyle(fontFamily: arabicFont, fontSize: 26, fontWeight: FontWeight.w700, color: palette.emerald, height: 1.25),
          ),
        ]),
      ),
    );
  }
}

class _PoemRow extends StatelessWidget {
  const _PoemRow({
    required this.poem,
    required this.isFavorite,
    required this.isCached,
    required this.onToggleFavorite,
    required this.onTap,
  });

  final PoemSummary poem;
  final bool isFavorite;
  final bool isCached;
  final VoidCallback onToggleFavorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = DiwanPalette.of(context);
    final strings = SettingsScope.of(context).strings;

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: palette.rule))),
        child: Row(children: [
          SizedBox(
            width: 40,
            child: Text(
              '${poem.number}',
              style: TextStyle(fontFamily: arabicFont, fontSize: 18, fontWeight: FontWeight.w700, color: palette.muted),
            ),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ArabicText(poem.title, size: 21, align: TextAlign.left, height: 1.7, maxLines: 2),
              Row(children: [
                if (poem.isAcrostic)
                  Container(
                    margin: const EdgeInsetsDirectional.only(end: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                    decoration: BoxDecoration(border: Border.all(color: palette.gold), borderRadius: BorderRadius.circular(12)),
                    child: Text(strings.t('poem.acrostic'), style: TextStyle(fontSize: 12, color: palette.gold)),
                  ),
                Text(
                  '${formatNumber(poem.baytCount)} ${strings.t('poem.abyat')}',
                  style: TextStyle(fontSize: 14, color: palette.muted),
                ),
                if (isCached) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.offline_pin, size: 14, color: palette.emerald),
                ],
              ]),
            ]),
          ),
          IconButton(
            tooltip: strings.t(isFavorite ? 'reader.removeFromFavorites' : 'reader.addToFavorites'),
            icon: Icon(
              isFavorite ? Icons.favorite : Icons.favorite_border,
              color: isFavorite ? palette.rubric : palette.muted,
              size: 20,
            ),
            onPressed: onToggleFavorite,
          ),
          Icon(Icons.chevron_right, color: palette.muted),
        ]),
      ),
    );
  }
}

class _PaginationBar extends StatelessWidget {
  const _PaginationBar({
    required this.currentPage,
    required this.totalPages,
    required this.onPageChanged,
  });

  final int currentPage;
  final int totalPages;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final strings = SettingsScope.of(context).strings;
    final palette = DiwanPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          OutlinedButton.icon(
            onPressed: currentPage > 1 ? () => onPageChanged(currentPage - 1) : null,
            icon: const Icon(Icons.chevron_left, size: 18),
            label: Text(strings.t('pagination.prev')),
          ),
          Text(
            '${strings.t('pagination.page')} $currentPage ${strings.t('pagination.of')} $totalPages',
            style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted),
          ),
          OutlinedButton.icon(
            onPressed: currentPage < totalPages ? () => onPageChanged(currentPage + 1) : null,
            icon: const Icon(Icons.chevron_right, size: 18),
            label: Text(strings.t('pagination.next')),
          ),
        ],
      ),
    );
  }
}
