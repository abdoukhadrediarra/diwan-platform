import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A single bookmarked bayt with an optional personal note.
class BaytBookmark {
  const BaytBookmark({
    required this.id,
    required this.code,
    required this.diwanSlug,
    required this.diwanNumber,
    required this.poemSlug,
    required this.poemNumber,
    required this.poemTitle,
    required this.baytNumber,
    required this.hemistichs,
    required this.transcription,
    required this.note,
    required this.updatedAt,
  });

  final String id;
  final String code;
  final String diwanSlug;
  final int diwanNumber;
  final String poemSlug;
  final int poemNumber;
  final String poemTitle;
  final int baytNumber;
  final List<String> hemistichs;
  final List<String> transcription;
  final String note;
  final int updatedAt;

  static String makeId(String code, int baytNumber) => '$code:$baytNumber';

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'diwanSlug': diwanSlug,
        'diwanNumber': diwanNumber,
        'poemSlug': poemSlug,
        'poemNumber': poemNumber,
        'poemTitle': poemTitle,
        'baytNumber': baytNumber,
        'hemistichs': hemistichs,
        'transcription': transcription,
        'note': note,
        'updatedAt': updatedAt,
      };

  factory BaytBookmark.fromJson(Map<String, dynamic> json) => BaytBookmark(
        id: json['id']?.toString() ??
            makeId(json['code']?.toString() ?? '', (json['baytNumber'] as num?)?.toInt() ?? 0),
        code: json['code']?.toString() ?? '',
        diwanSlug: json['diwanSlug']?.toString() ?? '',
        diwanNumber: (json['diwanNumber'] as num?)?.toInt() ?? 0,
        poemSlug: json['poemSlug']?.toString() ?? '',
        poemNumber: (json['poemNumber'] as num?)?.toInt() ?? 0,
        poemTitle: json['poemTitle']?.toString() ?? '',
        baytNumber: (json['baytNumber'] as num?)?.toInt() ?? 0,
        hemistichs: (json['hemistichs'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
        transcription: (json['transcription'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
        note: json['note']?.toString() ?? '',
        updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
      );

  BaytBookmark copyWith({String? note, int? updatedAt}) => BaytBookmark(
        id: id,
        code: code,
        diwanSlug: diwanSlug,
        diwanNumber: diwanNumber,
        poemSlug: poemSlug,
        poemNumber: poemNumber,
        poemTitle: poemTitle,
        baytNumber: baytNumber,
        hemistichs: hemistichs,
        transcription: transcription,
        note: note ?? this.note,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

/// Persists bookmarked bayts and personal notes locally.
class BaytBookmarksStore extends ChangeNotifier {
  BaytBookmarksStore._(this._prefs, this._items);

  static const _kStorageKey = 'diwan_bayt_bookmarks_v1';

  final SharedPreferences _prefs;
  List<BaytBookmark> _items;

  static BaytBookmarksStore fromPrefs(SharedPreferences prefs) {
    final raw = prefs.getString(_kStorageKey);
    var items = <BaytBookmark>[];
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          items = decoded
              .whereType<Map<String, dynamic>>()
              .map(BaytBookmark.fromJson)
              .where((b) => b.code.isNotEmpty && b.baytNumber > 0)
              .toList();
        }
      } catch (_) {
        items = <BaytBookmark>[];
      }
    }
    return BaytBookmarksStore._(prefs, items);
  }

  List<BaytBookmark> get items => List.unmodifiable(_items);
  int get count => _items.length;

  bool isSaved(String code, int baytNumber) {
    final id = BaytBookmark.makeId(code, baytNumber);
    return _items.any((b) => b.id == id);
  }

  BaytBookmark? get(String code, int baytNumber) {
    final id = BaytBookmark.makeId(code, baytNumber);
    for (final b in _items) {
      if (b.id == id) return b;
    }
    return null;
  }

  Future<void> save(BaytBookmark bookmark) async {
    final entry = bookmark.updatedAt == 0
        ? bookmark.copyWith(updatedAt: DateTime.now().millisecondsSinceEpoch)
        : bookmark;
    _items = [entry, ..._items.where((b) => b.id != entry.id)];
    notifyListeners();
    await _persist();
  }

  Future<void> updateNote(String id, String note) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _items = _items.map((b) => b.id == id ? b.copyWith(note: note, updatedAt: now) : b).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String id) async {
    _items = _items.where((b) => b.id != id).toList();
    notifyListeners();
    await _persist();
  }

  Future<void> merge(List<BaytBookmark> incoming) async {
    final byId = <String, BaytBookmark>{for (final b in _items) b.id: b};
    for (final b in incoming) {
      final existing = byId[b.id];
      if (existing == null || b.updatedAt >= existing.updatedAt) {
        byId[b.id] = b;
      }
    }
    _items = byId.values.toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    notifyListeners();
    await _persist();
  }

  Future<void> clear() async {
    _items = [];
    notifyListeners();
    await _prefs.remove(_kStorageKey);
  }

  Future<void> _persist() async {
    await _prefs.setString(_kStorageKey, jsonEncode(_items.map((e) => e.toJson()).toList()));
  }
}

class BaytBookmarksScope extends InheritedNotifier<BaytBookmarksStore> {
  const BaytBookmarksScope({super.key, required BaytBookmarksStore bookmarks, required super.child})
      : super(notifier: bookmarks);

  static BaytBookmarksStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BaytBookmarksScope>()!.notifier!;
}
