import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/favorites.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/offline_cache.dart';
import '../../core/search_history.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../data/corpus_static.dart';
import '../../data/models/favorite.dart';
import '../../data/models/search.dart';
import '../../shared/widgets/arabic_text.dart';
import '../../shared/widgets/language_menu.dart';
import '../../shared/widgets/number_badge.dart';
import '../poem/poem_screen.dart';
import '../settings/settings_screen.dart';

/// Global search across all 7 diwans (titles, codes, Arabic verses, Latin transcriptions).
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  SearchScope _scope = SearchScope.all;
  String _selectedDiwan = '';
  bool _loading = false;
  bool _fromOfflineCache = false;
  String? _error;
  SearchResponse? _response;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _execute([String? overrideQuery]) async {
    final q = (overrideQuery ?? _controller.text).trim();
    if (overrideQuery != null) {
      _controller.text = q;
      _controller.selection = TextSelection.collapsed(offset: q.length);
    }
    final strings = SettingsScope.of(context).strings;
    if (q.length < 2) {
      setState(() {
        _error = strings.t('search.minLength');
        _response = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _fromOfflineCache = false;
      _error = null;
    });

    SearchHistoryScope.of(context).add(q);

    try {
      final apiUrl = SettingsScope.of(context).apiBaseUrl;
      final cache = CacheScope.of(context);
      final cached = await ApiClient(apiUrl, cache: cache).searchWithOfflineFallback(
        q,
        scope: _scope,
        diwanSlug: _selectedDiwan,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _fromOfflineCache = cached.fromCache;
        _response = cached.data;
        _error = cached.data.error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _fromOfflineCache = false;
        _error = '$e';
      });
    }
  }

  void _clear() {
    _controller.clear();
    setState(() {
      _response = null;
      _fromOfflineCache = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final palette = DiwanPalette.of(context);
    final favorites = FavoritesScope.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.t('menu.search')),
        actions: [
          const LanguageMenu(),
          IconButton(
            tooltip: strings.t('settings.title'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Text(
            strings.t('search.desc'),
            style: TextStyle(fontSize: 15, color: palette.muted, height: 1.45),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _execute(),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: strings.t('search.placeholder'),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _controller.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: _clear,
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _loading ? null : () => _execute(),
                child: Text(strings.t('search.action')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Scope selector
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _scopeChip(strings.t('search.scopeAll'), SearchScope.all, palette),
              _scopeChip(strings.t('search.scopeTitles'), SearchScope.titles, palette),
              _scopeChip(strings.t('search.scopeVerses'), SearchScope.verses, palette),
            ],
          ),
          const SizedBox(height: 12),
          // Diwan filter
          DropdownButtonFormField<String>(
            initialValue: _selectedDiwan,
            isExpanded: true,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
            ),
            items: [
              DropdownMenuItem(value: '', child: Text(strings.t('search.allDiwans'))),
              for (final d in staticDiwans)
                DropdownMenuItem(
                  value: d.slug,
                  child: Text('${strings.t('diwan.label')} ${d.number} · ${d.title}', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) {
              setState(() => _selectedDiwan = value ?? '');
              if (_controller.text.trim().length >= 2) {
                _execute();
              }
            },
          ),
          const SizedBox(height: 14),
          // Quick suggestions
          Text(
            strings.t('search.quickSuggestions'),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: palette.muted),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final chip in strings.searchQuickChips)
                ActionChip(
                  label: Text(chip),
                  onPressed: () => _execute(chip),
                ),
            ],
          ),
          if (SearchHistoryScope.of(context).items.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  strings.t('search.history'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: palette.muted),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => SearchHistoryScope.of(context).clear(),
                  child: Text(strings.t('search.clearHistory')),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final term in SearchHistoryScope.of(context).items)
                  ActionChip(
                    avatar: const Icon(Icons.history, size: 15),
                    label: Text(term),
                    onPressed: () => _execute(term),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            _errorBox(_error!, palette)
          else if (_response == null)
            _tipsCard(strings, palette)
          else if (_response!.results.isEmpty)
            _emptyBox(strings, palette)
          else ...[
            if (_fromOfflineCache)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: palette.stone,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.cloud_off, size: 16, color: palette.muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          strings.t('offline.searchBanner', {
                            'count': '${CacheScope.of(context).cachedPoemCount}',
                          }),
                          style: TextStyle(fontSize: 13, color: palette.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '${formatNumber(_response!.total)} ${strings.t(_response!.total == 1 ? 'search.resultsSingle' : 'search.resultsPlural')}',
                style: TextStyle(fontWeight: FontWeight.w600, color: palette.emerald),
              ),
            ),
            for (final item in _response!.results)
              _SearchResultCard(
                item: item,
                isFavorite: favorites.isFavorite(item.poemCode),
                onToggleFavorite: () => favorites.toggle(FavoritePoem(
                  code: item.poemCode,
                  number: item.poemNumber,
                  slug: item.poemSlug,
                  title: item.poemTitle,
                  diwanSlug: item.diwanSlug,
                  diwanNumber: item.diwanNumber,
                  baytCount: item.baytCount,
                  isAcrostic: item.isAcrostic,
                  addedAt: 0,
                )),
                onTap: () {
                  final firstBayt = item.matchedLines
                      .map((l) => l.baytNumber)
                      .whereType<int>()
                      .firstOrNull;
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => PoemScreen(
                      diwanSlug: item.diwanSlug,
                      poemSlug: item.poemSlug,
                      initialBaytNumber: firstBayt,
                    ),
                  ));
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _scopeChip(String label, SearchScope scope, DiwanPalette palette) {
    final selected = _scope == scope;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: palette.emerald,
      backgroundColor: palette.inputFill,
      labelStyle: TextStyle(
        fontWeight: FontWeight.w600,
        color: selected ? palette.onEmerald : palette.ink,
      ),
      onSelected: (_) {
        setState(() => _scope = scope);
        if (_controller.text.trim().length >= 2) {
          _execute();
        }
      },
    );
  }

  Widget _errorBox(String message, DiwanPalette palette) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.sheet,
        border: Border.all(color: palette.rubric.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(message, style: TextStyle(color: palette.rubric, height: 1.45)),
    );
  }

  Widget _emptyBox(AppStrings strings, DiwanPalette palette) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.sheet,
        border: Border.all(color: palette.rule),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Icon(Icons.search_off, size: 36, color: palette.muted),
          const SizedBox(height: 10),
          Text(
            strings.t('search.noResults'),
            style: TextStyle(fontFamily: arabicFont, fontSize: 22, fontWeight: FontWeight.w700, color: palette.ink),
          ),
          const SizedBox(height: 6),
          Text(
            strings.t('search.noMatchText'),
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.muted, height: 1.45),
          ),
        ],
      ),
    );
  }

  Widget _tipsCard(AppStrings strings, DiwanPalette palette) {
    final tips = [
      (strings.t('search.tip1Title'), strings.t('search.tip1Text')),
      (strings.t('search.tip2Title'), strings.t('search.tip2Text')),
      (strings.t('search.tip3Title'), strings.t('search.tip3Text')),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.sheet,
        border: Border.all(color: palette.rule),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.t('search.welcomeTitle'),
            style: TextStyle(fontFamily: arabicFont, fontSize: 22, fontWeight: FontWeight.w700, color: palette.ink),
          ),
          const SizedBox(height: 12),
          for (final tip in tips)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tip.$1, style: TextStyle(fontWeight: FontWeight.w700, color: palette.emerald)),
                  const SizedBox(height: 2),
                  Text(tip.$2, style: TextStyle(color: palette.muted, height: 1.4)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchResultCard extends StatelessWidget {
  const _SearchResultCard({
    required this.item,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onTap,
  });

  final SearchResultItem item;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = DiwanPalette.of(context);
    final strings = SettingsScope.of(context).strings;

    return Card(
      color: palette.sheet,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: palette.rule),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  NumberBadge(item.diwanNumber, size: 30),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${strings.t('diwan.label')} ${item.diwanNumber} · ${item.poemCode}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: palette.muted),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: palette.stone,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      strings.t(item.isTitleMatch ? 'search.matchTitle' : 'search.matchVerse'),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: palette.emerald),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      isFavorite ? Icons.favorite : Icons.favorite_border,
                      color: isFavorite ? palette.rubric : palette.muted,
                      size: 20,
                    ),
                    onPressed: onToggleFavorite,
                    tooltip: strings.t(isFavorite ? 'reader.removeFromFavorites' : 'reader.addToFavorites'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ArabicText(
                item.poemTitle,
                size: 22,
                weight: FontWeight.w700,
                align: TextAlign.right,
                height: 1.6,
                maxLines: 2,
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  if (item.isAcrostic)
                    Container(
                      margin: const EdgeInsetsDirectional.only(end: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                      decoration: BoxDecoration(
                        border: Border.all(color: palette.gold),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(strings.t('poem.acrostic'), style: TextStyle(fontSize: 11, color: palette.gold)),
                    ),
                  Text(
                    '${formatNumber(item.baytCount)} ${strings.t('poem.abyat')}',
                    style: TextStyle(fontSize: 13, color: palette.muted),
                  ),
                ],
              ),
              if (item.matchedLines.isNotEmpty) ...[
                const SizedBox(height: 10),
                Divider(color: palette.rule),
                const SizedBox(height: 8),
                for (final line in item.matchedLines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          textDirection: TextDirection.rtl,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (line.baytNumber != null)
                              Padding(
                                padding: const EdgeInsets.only(left: 8, top: 6),
                                child: Text(
                                  '${line.baytNumber}',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: palette.gold),
                                ),
                              ),
                            Expanded(
                              child: ArabicText(
                                line.hemistichs.join('  ·  '),
                                size: 18,
                                align: TextAlign.right,
                                height: 1.6,
                              ),
                            ),
                          ],
                        ),
                        if (line.transcription.isNotEmpty)
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              line.transcription,
                              style: TextStyle(fontSize: 13, color: palette.transcription, height: 1.35),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
