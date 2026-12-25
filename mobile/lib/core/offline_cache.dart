import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/search.dart';
import 'arabic.dart';
import 'offline_store.dart';

/// Offline cache for corpus, diwans, pinned khassaïdes (never evicted), and recent poems (LRU).
/// Uses local files via [OfflineFileStore] on Android/iOS and falls back to [SharedPreferences]
/// on web and in widget tests.
class OfflineCache extends ChangeNotifier {
  OfflineCache._(this._prefs, this._fileStore);

  static const int maxCachedPoems = 40;
  static const _kCorpus = 'cache_corpus_v1';
  static const _kDiwans = 'cache_diwans_v1';
  static const _kDiwanPrefix = 'cache_diwan_';
  static const _kPoemPrefix = 'cache_poem_';
  static const _kPoemIndex = 'cache_poem_index_v1';
  static const _kPinnedIndex = 'cache_pinned_index_v1';

  final SharedPreferences _prefs;
  final OfflineFileStore? _fileStore;

  /// Synchronous factory kept for tests and environments without local file storage.
  static OfflineCache fromPrefs(SharedPreferences prefs) => OfflineCache._(prefs, null);

  /// Opens the local file store when available, falling back to [SharedPreferences].
  static Future<OfflineCache> load(SharedPreferences prefs) async {
    final store = await OfflineFileStore.open();
    return OfflineCache._(prefs, store);
  }

  List<String> get _recentKeys => List<String>.from(_prefs.getStringList(_kPoemIndex) ?? const []);
  List<String> get _pinnedKeys => List<String>.from(_prefs.getStringList(_kPinnedIndex) ?? const []);

  Set<String> get _allPoemKeys => {..._pinnedKeys, ..._recentKeys};

  int get cachedPoemCount => _allPoemKeys.length;
  int get pinnedPoemCount => _pinnedKeys.toSet().length;

  String _diwanKey(String slug) => '$_kDiwanPrefix${slug}_v1';
  String _poemKey(String diwanSlug, String poemSlug) => '$_kPoemPrefix${diwanSlug}__${poemSlug}_v1';
  String _diwanPoemPrefix(String diwanSlug) => '$_kPoemPrefix${diwanSlug}__';

  bool isPoemCached(String diwanSlug, String poemSlug) {
    final key = _poemKey(diwanSlug, poemSlug);
    return _pinnedKeys.contains(key) || _recentKeys.contains(key);
  }

  bool isPoemPinned(String diwanSlug, String poemSlug) => _pinnedKeys.contains(_poemKey(diwanSlug, poemSlug));

  int cachedCountForDiwan(String diwanSlug) {
    final prefix = _diwanPoemPrefix(diwanSlug);
    return _allPoemKeys.where((k) => k.startsWith(prefix)).length;
  }

  int pinnedCountForDiwan(String diwanSlug) {
    final prefix = _diwanPoemPrefix(diwanSlug);
    return _pinnedKeys.toSet().where((k) => k.startsWith(prefix)).length;
  }

  int approximateBytes() {
    var total = _fileStore?.approximateBytes() ?? 0;
    for (final key in _prefs.getKeys()) {
      if (key == _kPoemIndex || key == _kPinnedIndex) continue;
      if (key == _kCorpus ||
          key == _kDiwans ||
          key.startsWith(_kDiwanPrefix) ||
          key.startsWith(_kPoemPrefix)) {
        final value = _prefs.get(key);
        if (value is String) {
          total += utf8.encode(value).length;
        } else if (value is List) {
          for (final item in value) {
            if (item is String) {
              total += utf8.encode(item).length;
            }
          }
        }
      }
    }
    return total;
  }

  Future<void> saveCorpus(Map<String, dynamic> json) async {
    await _prefs.setString(_kCorpus, jsonEncode(json));
  }

  Map<String, dynamic>? readCorpus() {
    final raw = _prefs.getString(_kCorpus);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDiwans(List<dynamic> json) async {
    await _prefs.setString(_kDiwans, jsonEncode(json));
  }

  List<dynamic>? readDiwans() {
    final raw = _prefs.getString(_kDiwans);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is List<dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDiwan(String slug, Map<String, dynamic> json) async {
    await _prefs.setString(_diwanKey(slug), jsonEncode(json));
  }

  Map<String, dynamic>? readDiwan(String slug) {
    final raw = _prefs.getString(_diwanKey(slug));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _writePoemRaw(String key, String encoded) async {
    if (_fileStore != null) {
      await _fileStore.writeString(key, encoded);
      if (_prefs.containsKey(key)) {
        await _prefs.remove(key);
      }
    } else {
      await _prefs.setString(key, encoded);
    }
  }

  String? _readPoemRaw(String key) {
    final fromFile = _fileStore?.readString(key);
    if (fromFile != null) return fromFile;
    final value = _prefs.get(key);
    return value is String ? value : null;
  }

  Future<void> _deletePoemRaw(String key) async {
    await _fileStore?.delete(key);
    if (_prefs.containsKey(key)) {
      await _prefs.remove(key);
    }
  }

  Future<void> savePoem(
    String diwanSlug,
    String poemSlug,
    Map<String, dynamic> json, {
    bool pin = false,
  }) async {
    final key = _poemKey(diwanSlug, poemSlug);
    await _writePoemRaw(key, jsonEncode(json));

    final pinned = _pinnedKeys;
    final recent = _recentKeys;

    if (pin || pinned.contains(key)) {
      if (!pinned.contains(key)) pinned.add(key);
      recent.remove(key);
    } else {
      recent.remove(key);
      recent.add(key);
      while (recent.length > maxCachedPoems) {
        final oldest = recent.removeAt(0);
        if (!pinned.contains(oldest)) {
          await _deletePoemRaw(oldest);
        }
      }
    }

    await _prefs.setStringList(_kPinnedIndex, pinned);
    await _prefs.setStringList(_kPoemIndex, recent);
    notifyListeners();
  }

  Future<void> unpinPoem(String diwanSlug, String poemSlug) async {
    final key = _poemKey(diwanSlug, poemSlug);
    final pinned = _pinnedKeys..remove(key);
    final recent = _recentKeys..remove(key);
    await _deletePoemRaw(key);
    await _prefs.setStringList(_kPinnedIndex, pinned);
    await _prefs.setStringList(_kPoemIndex, recent);
    notifyListeners();
  }

  Future<void> saveDiwanBundle(
    String diwanSlug,
    Map<String, dynamic> diwanJson,
    List<Map<String, dynamic>> poemsJson, {
    bool pin = true,
  }) async {
    await _prefs.setString(_diwanKey(diwanSlug), jsonEncode(diwanJson));
    final pinned = _pinnedKeys;
    final recent = _recentKeys;

    for (final poem in poemsJson) {
      final slug = poem['slug']?.toString() ?? '';
      if (slug.isEmpty) continue;
      final key = _poemKey(diwanSlug, slug);
      await _writePoemRaw(key, jsonEncode(poem));
      if (pin || pinned.contains(key)) {
        if (!pinned.contains(key)) pinned.add(key);
        recent.remove(key);
      } else {
        recent.remove(key);
        recent.add(key);
      }
    }

    while (recent.length > maxCachedPoems) {
      final oldest = recent.removeAt(0);
      if (!pinned.contains(oldest)) {
        await _deletePoemRaw(oldest);
      }
    }

    await _prefs.setStringList(_kPinnedIndex, pinned);
    await _prefs.setStringList(_kPoemIndex, recent);
    notifyListeners();
  }

  Future<void> removeDiwanOffline(String diwanSlug) async {
    final prefix = _diwanPoemPrefix(diwanSlug);
    final pinned = _pinnedKeys;
    final recent = _recentKeys;
    final toRemove = <String>{
      ...pinned.where((k) => k.startsWith(prefix)),
      ...recent.where((k) => k.startsWith(prefix)),
    };
    for (final key in toRemove) {
      await _deletePoemRaw(key);
      pinned.remove(key);
      recent.remove(key);
    }
    await _prefs.setStringList(_kPinnedIndex, pinned);
    await _prefs.setStringList(_kPoemIndex, recent);
    notifyListeners();
  }

  Map<String, dynamic>? readPoem(String diwanSlug, String poemSlug) {
    final raw = _readPoemRaw(_poemKey(diwanSlug, poemSlug));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  /// Searches locally across all cached poems (pinned + recent).
  SearchResponse searchOffline(
    String query, {
    SearchScope scope = SearchScope.all,
    String diwanSlug = '',
    int limit = 30,
  }) {
    final trimmed = query.trim();
    final normAr = normalizeArabic(trimmed);
    final lower = trimmed.toLowerCase();
    final prefix = diwanSlug.isNotEmpty ? _diwanPoemPrefix(diwanSlug) : null;

    // Preserve pinned poems first, then recent ones.
    final orderedKeys = <String>[
      ..._pinnedKeys,
      ..._recentKeys.where((k) => !_pinnedKeys.contains(k)),
    ];

    final results = <SearchResultItem>[];
    for (final key in orderedKeys) {
      if (results.length >= limit) break;
      if (prefix != null && !key.startsWith(prefix)) continue;

      final raw = _readPoemRaw(key);
      if (raw == null) continue;
      Map<String, dynamic> poem;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map<String, dynamic>) continue;
        poem = decoded;
      } catch (_) {
        continue;
      }

      final diwanMap = (poem['diwan'] is Map<String, dynamic>)
          ? poem['diwan'] as Map<String, dynamic>
          : const <String, dynamic>{};
      final dNum = (diwanMap['number'] as num?)?.toInt() ?? 0;
      final dSlug = diwanMap['slug']?.toString() ?? '';
      final dTitle = diwanMap['title']?.toString() ?? '';
      final pNum = (poem['number'] as num?)?.toInt() ?? 0;
      final pSlug = poem['slug']?.toString() ?? '';
      final pCode = poem['code']?.toString() ?? '';
      final pTitle = poem['title']?.toString() ?? '';
      final baytCount = (poem['bayt_count'] as num?)?.toInt() ?? 0;
      final isAcrostic = poem['is_acrostic'] == true;

      var titleMatched = false;
      if (scope == SearchScope.all || scope == SearchScope.titles) {
        if ((normAr.isNotEmpty && normalizeArabic(pTitle).contains(normAr)) ||
            pCode.toLowerCase().contains(lower) ||
            '$pNum' == trimmed ||
            (lower.contains('diwan') && lower.contains('$dNum'))) {
          titleMatched = true;
        }
      }

      final matchedLines = <SearchResultLine>[];
      if (scope == SearchScope.all || scope == SearchScope.verses) {
        final rawLines = poem['lines'];
        if (rawLines is List) {
          for (final entry in rawLines) {
            if (matchedLines.length >= 3) break;
            if (entry is! Map<String, dynamic>) continue;
            final hemistichs = (entry['hemistichs'] is List)
                ? (entry['hemistichs'] as List).map((e) => e.toString()).toList()
                : const <String>[];
            final transMap = entry['transcription'];
            final localParts = (transMap is Map && transMap['local'] is List)
                ? (transMap['local'] as List).map((e) => e.toString()).toList()
                : const <String>[];
            final joinedTrans = localParts.join(' | ');
            final joinedAr = hemistichs.join(' ');

            final arHit = normAr.isNotEmpty && normalizeArabic(joinedAr).contains(normAr);
            final latHit = lower.isNotEmpty && joinedTrans.toLowerCase().contains(lower);
            if (arHit || latHit) {
              matchedLines.add(SearchResultLine(
                baytNumber: (entry['bayt_number'] as num?)?.toInt(),
                position: (entry['position'] as num?)?.toInt() ?? 0,
                kind: entry['kind']?.toString() ?? 'bayt',
                hemistichs: hemistichs,
                transcription: joinedTrans,
              ));
            }
          }
        }
      }

      if (titleMatched || matchedLines.isNotEmpty) {
        results.add(SearchResultItem(
          diwanNumber: dNum,
          diwanSlug: dSlug,
          diwanTitle: dTitle,
          poemNumber: pNum,
          poemSlug: pSlug,
          poemCode: pCode,
          poemTitle: pTitle,
          baytCount: baytCount,
          isAcrostic: isAcrostic,
          matchType: titleMatched ? 'title' : 'verse',
          matchedLines: matchedLines,
        ));
      }
    }

    return SearchResponse(
      query: trimmed,
      normalizedQuery: normAr.isNotEmpty ? normAr : lower,
      scope: scope.apiValue,
      total: results.length,
      results: results,
    );
  }

  Future<void> clear() async {
    final keys = _prefs.getKeys().where((k) =>
        k == _kCorpus ||
        k == _kDiwans ||
        k == _kPoemIndex ||
        k == _kPinnedIndex ||
        k.startsWith(_kDiwanPrefix) ||
        k.startsWith(_kPoemPrefix));
    for (final key in keys.toList()) {
      await _prefs.remove(key);
    }
    await _fileStore?.clearAll();
    notifyListeners();
  }
}

/// Exposes [OfflineCache] to the widget tree.
class CacheScope extends InheritedNotifier<OfflineCache> {
  const CacheScope({super.key, required OfflineCache cache, required super.child}) : super(notifier: cache);

  static OfflineCache of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CacheScope>()!.notifier!;
}
