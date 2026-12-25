import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores the 8 most recent unique search queries locally.
class SearchHistoryStore extends ChangeNotifier {
  SearchHistoryStore._(this._prefs, this._items);

  static const _kStorageKey = 'diwan_search_history_v1';
  static const int maxItems = 8;

  final SharedPreferences _prefs;
  List<String> _items;

  static SearchHistoryStore fromPrefs(SharedPreferences prefs) {
    final list = List<String>.from(prefs.getStringList(_kStorageKey) ?? const []);
    return SearchHistoryStore._(prefs, list.take(maxItems).toList());
  }

  List<String> get items => List.unmodifiable(_items);

  Future<void> add(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return;
    _items = [
      trimmed,
      ..._items.where((q) => q.toLowerCase() != trimmed.toLowerCase()),
    ].take(maxItems).toList();
    notifyListeners();
    await _prefs.setStringList(_kStorageKey, _items);
  }

  Future<void> remove(String query) async {
    _items = _items.where((q) => q != query).toList();
    notifyListeners();
    await _prefs.setStringList(_kStorageKey, _items);
  }

  Future<void> clear() async {
    _items = [];
    notifyListeners();
    await _prefs.remove(_kStorageKey);
  }
}

class SearchHistoryScope extends InheritedNotifier<SearchHistoryStore> {
  const SearchHistoryScope({super.key, required SearchHistoryStore history, required super.child})
      : super(notifier: history);

  static SearchHistoryStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SearchHistoryScope>()!.notifier!;
}
