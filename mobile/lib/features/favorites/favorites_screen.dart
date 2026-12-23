import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api_client.dart';
import '../../core/arabic.dart';
import '../../core/favorites.dart';
import '../../core/format.dart';
import '../../core/offline_cache.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../data/models/favorite.dart';
import '../../shared/widgets/arabic_text.dart';
import '../../shared/widgets/language_menu.dart';
import '../../shared/widgets/number_badge.dart';
import '../poem/poem_screen.dart';
import '../settings/settings_screen.dart';

/// Displays locally saved favorite khassaïdes with filter, share, and clear actions.
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key, this.onBrowseDiwans});

  final VoidCallback? onBrowseDiwans;

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  String _query = '';
  bool _downloading = false;
  int _downloadDone = 0;
  int _downloadTotal = 0;

  Future<void> _downloadFavoritesOffline(List<FavoritePoem> items) async {
    if (_downloading || items.isEmpty) return;
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final cache = CacheScope.of(context);
    setState(() {
      _downloading = true;
      _downloadDone = 0;
      _downloadTotal = items.length;
    });
    try {
      final count = await ApiClient(settings.apiBaseUrl, cache: cache).downloadFavoritesOffline(
        items,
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
        SnackBar(
          content: Text(
            count == 0
                ? strings.t('offline.favoritesReady')
                : strings.t('offline.downloadDone', {'count': '$count'}),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  List<FavoritePoem> _filter(List<FavoritePoem> items) {
    final raw = _query.trim();
    if (raw.isEmpty) return items;
    final normAr = normalizeArabic(raw);
    final lower = raw.toLowerCase();
    return items.where((p) {
      return normalizeArabic(p.title).contains(normAr) ||
          p.code.toLowerCase().contains(lower) ||
          '${p.number}' == raw ||
          '${p.diwanNumber}' == raw;
    }).toList();
  }

  Future<void> _shareList(List<FavoritePoem> items) async {
    if (items.isEmpty) return;
    final strings = SettingsScope.of(context).strings;
    final lines = items
        .map((p) =>
            '${strings.t('diwan.label')} ${p.diwanNumber} - ${strings.t('poem.label')} ${p.number} (${p.code}) : ${p.title} (${formatNumber(p.baytCount)} ${strings.t('poem.abyat')})')
        .join('\n');
    await Share.share(
      '${strings.t('fav.exportedTitle')}\n\n$lines',
      subject: strings.t('fav.exportedTitle'),
    );
  }

  Future<void> _confirmClear() async {
    final strings = SettingsScope.of(context).strings;
    final favorites = FavoritesScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.t('fav.clear')),
        content: Text(strings.t('fav.clearConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(strings.t('action.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(strings.t('action.confirm')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await favorites.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final palette = DiwanPalette.of(context);
    final favorites = FavoritesScope.of(context);
    final cache = CacheScope.of(context);
    final all = favorites.items;
    final filtered = _filter(all);
    final pinnedFavorites = all.where((p) => cache.isPoemPinned(p.diwanSlug, p.slug)).length;
    final allFavoritesPinned = all.isNotEmpty && pinnedFavorites == all.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.t('fav.title')),
        actions: [
          if (all.isNotEmpty) ...[
            IconButton(
              tooltip: strings.t('fav.export'),
              icon: const Icon(Icons.share_outlined),
              onPressed: () => _shareList(all),
            ),
            IconButton(
              tooltip: strings.t('fav.clear'),
              icon: const Icon(Icons.delete_outline),
              onPressed: _confirmClear,
            ),
          ],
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
      body: all.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.favorite_border, size: 52, color: palette.gold),
                    const SizedBox(height: 14),
                    Text(
                      strings.t('fav.emptyTitle'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: arabicFont, fontSize: 24, fontWeight: FontWeight.w700, color: palette.ink),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      strings.t('fav.emptyText'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: palette.muted, height: 1.5),
                    ),
                    if (widget.onBrowseDiwans != null) ...[
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: widget.onBrowseDiwans,
                        child: Text(strings.t('fav.browse')),
                      ),
                    ],
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                Text(
                  strings.t('fav.desc'),
                  style: TextStyle(fontSize: 15, color: palette.muted, height: 1.45),
                ),
                const SizedBox(height: 12),
                if (all.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: palette.sheet,
                      border: Border.all(
                        color: allFavoritesPinned ? palette.emerald.withValues(alpha: 0.45) : palette.rule,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              allFavoritesPinned ? Icons.offline_pin : Icons.download_for_offline_outlined,
                              size: 20,
                              color: palette.emerald,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _downloading && _downloadTotal > 0
                                    ? strings.t('offline.downloadingProgress', {
                                        'done': '$_downloadDone',
                                        'total': '$_downloadTotal',
                                      })
                                    : allFavoritesPinned
                                        ? strings.t('offline.favoritesReady')
                                        : strings.t('offline.savedCount', {
                                            'saved': '$pinnedFavorites',
                                            'total': '${all.length}',
                                          }),
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: palette.ink),
                              ),
                            ),
                            if (!_downloading && !allFavoritesPinned)
                              FilledButton.tonalIcon(
                                onPressed: () => _downloadFavoritesOffline(all),
                                icon: const Icon(Icons.download, size: 16),
                                label: Text(strings.t('offline.downloadFavorites')),
                              ),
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
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  decoration: InputDecoration(
                    hintText: strings.t('fav.searchPlaceholder'),
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
                const SizedBox(height: 12),
                if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Text(
                      strings.t('fav.noMatch'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: palette.muted),
                    ),
                  )
                else
                  for (final poem in filtered)
                    Container(
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: palette.rule)),
                      ),
                      child: InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PoemScreen(diwanSlug: poem.diwanSlug, poemSlug: poem.slug),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                          child: Row(
                            children: [
                              NumberBadge(poem.diwanNumber, size: 34),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    ArabicText(
                                      poem.title,
                                      size: 20,
                                      align: TextAlign.left,
                                      height: 1.6,
                                      maxLines: 2,
                                    ),
                                    Row(
                                      children: [
                                        if (poem.isAcrostic)
                                          Container(
                                            margin: const EdgeInsetsDirectional.only(end: 8),
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                                            decoration: BoxDecoration(
                                              border: Border.all(color: palette.gold),
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              strings.t('poem.acrostic'),
                                              style: TextStyle(fontSize: 11, color: palette.gold),
                                            ),
                                          ),
                                        Expanded(
                                          child: Text(
                                            '${strings.t('diwan.label')} ${poem.diwanNumber} · ${poem.code} · ${formatNumber(poem.baytCount)} ${strings.t('poem.abyat')}',
                                            style: TextStyle(fontSize: 13, color: palette.muted),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (cache.isPoemCached(poem.diwanSlug, poem.slug)) ...[
                                          const SizedBox(width: 4),
                                          Icon(Icons.offline_pin, size: 14, color: palette.emerald),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: strings.t('reader.removeFromFavorites'),
                                icon: Icon(Icons.favorite, color: palette.rubric),
                                onPressed: () => favorites.remove(poem.code),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
              ],
            ),
    );
  }
}
