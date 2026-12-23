import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/offline_cache.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../data/corpus_static.dart';
import '../../data/models/diwan.dart';
import '../../shared/widgets/arabic_text.dart';
import '../../shared/widgets/language_menu.dart';
import '../../shared/widgets/number_badge.dart';
import '../settings/settings_screen.dart';
import 'diwan_screen.dart';

/// The 7 diwans. Titles and figures are always shown; the number of poems online comes from the API.
class DiwanListScreen extends StatefulWidget {
  const DiwanListScreen({super.key});

  @override
  State<DiwanListScreen> createState() => _DiwanListScreenState();
}

class _DiwanListScreenState extends State<DiwanListScreen> {
  Future<CachedResult<List<DiwanSummary>>>? _counts;
  String? _apiUrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final url = SettingsScope.of(context).apiBaseUrl;
    if (url != _apiUrl) {
      _apiUrl = url;
      _counts = _fetch(); // no setState here: build() runs right after
    }
  }

  Future<CachedResult<List<DiwanSummary>>> _fetch() {
    final cache = CacheScope.of(context);
    return ApiClient(_apiUrl!, cache: cache).diwansWithCache();
  }

  void _load() => setState(() => _counts = _fetch());

  @override
  Widget build(BuildContext context) {
    final strings = SettingsScope.of(context).strings;
    final palette = DiwanPalette.of(context);
    final cache = CacheScope.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.t('diwans.title')),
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
          await _counts?.catchError((_) => const CachedResult(<DiwanSummary>[]));
        },
        child: FutureBuilder<CachedResult<List<DiwanSummary>>>(
          future: _counts,
          builder: (context, snapshot) {
            final counts = snapshot.hasData
                ? {for (final d in snapshot.data!.data) d.number: d.poemCount}
                : null;
            final fromCache = snapshot.hasData && snapshot.data!.fromCache;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
                  child: Text(
                    strings.t('diwans.intro'),
                    style: TextStyle(fontSize: 16, color: palette.muted, height: 1.5),
                  ),
                ),
                if (fromCache)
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
                            child: Text(strings.t('offline.banner'), style: TextStyle(fontSize: 13, color: palette.muted)),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(children: [
                      Expanded(
                        child: Text(strings.t('diwan.countsError'), style: TextStyle(color: palette.muted)),
                      ),
                      TextButton(onPressed: _load, child: Text(strings.t('state.retry'))),
                    ]),
                  ),
                Divider(color: palette.ink),
                for (final d in staticDiwans) ...[
                  _DiwanRow(
                    diwan: d,
                    poemCount: counts?[d.number],
                    offlineCount: cache.cachedCountForDiwan(d.slug),
                    loading: snapshot.connectionState != ConnectionState.done,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => DiwanScreen(slug: d.slug, number: d.number, title: d.title),
                    )),
                  ),
                  const Divider(),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DiwanRow extends StatelessWidget {
  const _DiwanRow({
    required this.diwan,
    required this.poemCount,
    required this.offlineCount,
    required this.loading,
    required this.onTap,
  });

  final StaticDiwan diwan;
  final int? poemCount;
  final int offlineCount;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = SettingsScope.of(context).strings;
    final palette = DiwanPalette.of(context);
    final String online;
    if (poemCount == null) {
      online = loading ? '…' : '';
    } else if (poemCount == 0) {
      online = strings.t('diwan.none');
    } else {
      online = strings.countLabel(poemCount!, 'diwan.poemOnline', 'diwan.poemsOnline');
    }
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        child: Row(children: [
          NumberBadge(diwan.number),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ArabicText(diwan.title, size: 23, align: TextAlign.left, height: 1.6),
              Text(
                '${strings.t('diwan.label')} ${diwan.number}, ${formatNumber(diwan.abyat)} ${strings.t('poem.abyat')}',
                style: TextStyle(fontSize: 14, color: palette.muted),
              ),
              if (online.isNotEmpty || offlineCount > 0)
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (online.isNotEmpty)
                      Text(
                        online,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: (poemCount ?? 0) > 0 ? palette.emerald : palette.muted,
                        ),
                      ),
                    if (offlineCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: palette.emerald.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.offline_pin, size: 13, color: palette.emerald),
                            const SizedBox(width: 4),
                            Text(
                              strings.t('offline.diwanSavedBadge', {'count': '$offlineCount'}),
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: palette.emerald),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
            ]),
          ),
          Icon(Icons.chevron_right, color: palette.muted),
        ]),
      ),
    );
  }
}
