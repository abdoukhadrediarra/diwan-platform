import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/favorite.dart';

/// Local store for the reader's favorite khassaïdes, persisted via [SharedPreferences].
class FavoritesStore extends ChangeNotifier {
  FavoritesStore._(this._prefs, List<FavoritePoem> initial) : _items = List<FavoritePoem>.from(initial);

  static const _kFavorites = 'diwan_favorites';

  final SharedPreferences _prefs;
  final List<FavoritePoem> _items;

  static FavoritesStore fromPrefs(SharedPreferences prefs) {
    final raw = prefs.getString(_kFavorites);
    final items = <FavoritePoem>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final entry in decoded) {
            if (entry is Map<String, dynamic> && entry['code'] != null) {
              items.add(FavoritePoem.fromJson(entry));
            }
          }
        }
      } catch (_) {
        // Ignore malformed local data.
      }
    }
    return FavoritesStore._(prefs, items);
  }

  List<FavoritePoem> get items => List<FavoritePoem>.unmodifiable(_items);
  int get count => _items.length;

  bool isFavorite(String code) => _items.any((item) => item.code == code);

  Future<bool> toggle(FavoritePoem poem) async {
    if (isFavorite(poem.code)) {
      await remove(poem.code);
      return false;
    }
    final withTimestamp = poem.addedAt == 0
        ? FavoritePoem(
            code: poem.code,
            number: poem.number,
            slug: poem.slug,
            title: poem.title,
            diwanSlug: poem.diwanSlug,
            diwanNumber: poem.diwanNumber,
            baytCount: poem.baytCount,
            isAcrostic: poem.isAcrostic,
            addedAt: DateTime.now().millisecondsSinceEpoch,
          )
        : poem;
    _items.removeWhere((item) => item.code == poem.code);
    _items.insert(0, withTimestamp);
    notifyListeners();
    await _persist();
    return true;
  }

  Future<void> remove(String code) async {
    final before = _items.length;
    _items.removeWhere((item) => item.code == code);
    if (_items.length != before) {
      notifyListeners();
      await _persist();
    }
  }

  Future<void> clear() async {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
    await _prefs.remove(_kFavorites);
  }

  Future<void> _persist() async {
    final payload = jsonEncode([for (final item in _items) item.toJson()]);
    await _prefs.setString(_kFavorites, payload);
  }
}

/// Exposes [FavoritesStore] to the widget tree.
class FavoritesScope extends InheritedNotifier<FavoritesStore> {
  const FavoritesScope({super.key, required FavoritesStore favorites, required super.child})
      : super(notifier: favorites);

  static FavoritesStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FavoritesScope>()!.notifier!;
}
