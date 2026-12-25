import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WirdItem {
  const WirdItem({
    required this.code,
    required this.diwanSlug,
    required this.diwanNumber,
    required this.poemSlug,
    required this.poemNumber,
    required this.title,
    required this.baytCount,
  });

  final String code;
  final String diwanSlug;
  final int diwanNumber;
  final String poemSlug;
  final int poemNumber;
  final String title;
  final int baytCount;

  Map<String, dynamic> toJson() => {
        'code': code,
        'diwanSlug': diwanSlug,
        'diwanNumber': diwanNumber,
        'poemSlug': poemSlug,
        'poemNumber': poemNumber,
        'title': title,
        'baytCount': baytCount,
      };

  factory WirdItem.fromJson(Map<String, dynamic> json) => WirdItem(
        code: json['code']?.toString() ?? '',
        diwanSlug: json['diwanSlug']?.toString() ?? '',
        diwanNumber: (json['diwanNumber'] as num?)?.toInt() ?? 0,
        poemSlug: json['poemSlug']?.toString() ?? '',
        poemNumber: (json['poemNumber'] as num?)?.toInt() ?? 0,
        title: json['title']?.toString() ?? '',
        baytCount: (json['baytCount'] as num?)?.toInt() ?? 0,
      );
}

class WirdList {
  const WirdList({required this.id, required this.name, required this.items});

  final String id;
  final String name;
  final List<WirdItem> items;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory WirdList.fromJson(Map<String, dynamic> json) => WirdList(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        items: (json['items'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(WirdItem.fromJson)
            .toList(),
      );
}

String _dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Manages personalized Wird recitation lists and daily completion streak.
class WirdStore extends ChangeNotifier {
  WirdStore._(this._prefs, this._lists, this._completedToday, this._streak, this._lastCompletedDate);

  static const _kStorageKey = 'diwan_wirds_v1';

  final SharedPreferences _prefs;
  List<WirdList> _lists;
  Map<String, List<String>> _completedToday;
  int _streak;
  String _lastCompletedDate;

  static List<WirdList> _defaults() => const [
        WirdList(id: 'morning', name: 'Wird du matin', items: []),
        WirdList(id: 'friday', name: 'Vendredi', items: []),
        WirdList(id: 'magal', name: 'Magal', items: []),
      ];

  static WirdStore fromPrefs(SharedPreferences prefs) {
    final raw = prefs.getString(_kStorageKey);
    final today = _dateKey(DateTime.now());
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final lists = (decoded['lists'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(WirdList.fromJson)
              .toList();
          final rawAct = decoded['activity'];
          var completedToday = <String, List<String>>{};
          var streak = 0;
          var lastDate = '';
          if (rawAct is Map<String, dynamic>) {
            lastDate = rawAct['lastCompletedDate']?.toString() ?? '';
            streak = (rawAct['streak'] as num?)?.toInt() ?? 0;
            final rawDone = rawAct['completedToday'];
            if (lastDate == today && rawDone is Map) {
              completedToday = rawDone.map(
                (k, v) => MapEntry('$k', (v is List ? v.map((e) => '$e').toList() : <String>[])),
              );
            }
          }
          return WirdStore._(prefs, lists.isEmpty ? _defaults() : lists, completedToday, streak, lastDate);
        }
      } catch (_) {
        // Fallback to defaults.
      }
    }
    return WirdStore._(prefs, _defaults(), {}, 0, '');
  }

  List<WirdList> get lists => List.unmodifiable(_lists);
  int get streak => _streak;

  bool isInList(String listId, String code) {
    for (final l in _lists) {
      if (l.id == listId) return l.items.any((i) => i.code == code);
    }
    return false;
  }

  Future<String?> createList(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final id = 'wird-${DateTime.now().millisecondsSinceEpoch}';
    _lists = [..._lists, WirdList(id: id, name: trimmed, items: const [])];
    notifyListeners();
    await _persist();
    return id;
  }

  Future<void> deleteList(String id) async {
    _lists = _lists.where((l) => l.id != id).toList();
    _completedToday.remove(id);
    notifyListeners();
    await _persist();
  }

  Future<void> addPoem(String listId, WirdItem item) async {
    _lists = _lists.map((l) {
      if (l.id != listId || l.items.any((i) => i.code == item.code)) return l;
      return WirdList(id: l.id, name: l.name, items: [...l.items, item]);
    }).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> removePoem(String listId, String code) async {
    _lists = _lists.map((l) {
      if (l.id != listId) return l;
      return WirdList(id: l.id, name: l.name, items: l.items.where((i) => i.code != code).toList());
    }).toList();
    notifyListeners();
    await _persist();
  }

  bool isCompletedToday(String listId, String code) {
    if (_lastCompletedDate != _dateKey(DateTime.now())) return false;
    return _completedToday[listId]?.contains(code) ?? false;
  }

  Future<void> toggleCompletedToday(String listId, String code) async {
    final today = _dateKey(DateTime.now());
    final yesterday = _dateKey(DateTime.now().subtract(const Duration(days: 1)));
    final sameDay = _lastCompletedDate == today;
    final nextDone = sameDay ? Map<String, List<String>>.from(_completedToday) : <String, List<String>>{};
    final set = (nextDone[listId] ?? const <String>[]).toSet();
    if (set.contains(code)) {
      set.remove(code);
    } else {
      set.add(code);
    }
    nextDone[listId] = set.toList();

    final anyCompleted = nextDone.values.any((list) => list.isNotEmpty);
    if (anyCompleted) {
      if (!sameDay) {
        _streak = _lastCompletedDate == yesterday ? _streak + 1 : 1;
      } else if (_streak == 0) {
        _streak = 1;
      }
      _lastCompletedDate = today;
    }
    _completedToday = nextDone;
    notifyListeners();
    await _persist();
  }

  Map<String, dynamic> exportState() => {
        'lists': _lists.map((l) => l.toJson()).toList(),
        'activity': {
          'completedToday': _completedToday,
          'streak': _streak,
          'lastCompletedDate': _lastCompletedDate,
        },
      };

  Future<void> importState(Map<String, dynamic> data) async {
    final rawLists = data['lists'];
    if (rawLists is List && rawLists.isNotEmpty) {
      _lists = rawLists.whereType<Map<String, dynamic>>().map(WirdList.fromJson).toList();
    }
    final rawAct = data['activity'];
    if (rawAct is Map<String, dynamic>) {
      _streak = (rawAct['streak'] as num?)?.toInt() ?? _streak;
      _lastCompletedDate = rawAct['lastCompletedDate']?.toString() ?? _lastCompletedDate;
      final rawDone = rawAct['completedToday'];
      if (rawDone is Map) {
        _completedToday = rawDone.map(
          (k, v) => MapEntry('$k', v is List ? v.map((e) => '$e').toList() : <String>[]),
        );
      }
    }
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    await _prefs.setString(_kStorageKey, jsonEncode(exportState()));
  }
}

class WirdScope extends InheritedNotifier<WirdStore> {
  const WirdScope({super.key, required WirdStore wirds, required super.child}) : super(notifier: wirds);

  static WirdStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WirdScope>()!.notifier!;
}
