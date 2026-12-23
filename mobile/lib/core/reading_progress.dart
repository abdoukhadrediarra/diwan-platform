import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/json.dart';

/// Tracks the reader's last opened khassida and bayt position.
class ReadingProgress {
  const ReadingProgress({
    required this.code,
    required this.diwanSlug,
    required this.diwanNumber,
    required this.poemSlug,
    required this.poemNumber,
    required this.title,
    required this.baytNumber,
    required this.baytCount,
    required this.updatedAt,
  });

  final String code;
  final String diwanSlug;
  final int diwanNumber;
  final String poemSlug;
  final int poemNumber;
  final String title;
  final int baytNumber;
  final int baytCount;
  final int updatedAt;

  double get ratio => baytCount <= 0 ? 0.0 : (baytNumber / baytCount).clamp(0.0, 1.0);

  ReadingProgress copyWith({int? baytNumber, int? updatedAt}) => ReadingProgress(
        code: code,
        diwanSlug: diwanSlug,
        diwanNumber: diwanNumber,
        poemSlug: poemSlug,
        poemNumber: poemNumber,
        title: title,
        baytNumber: baytNumber ?? this.baytNumber,
        baytCount: baytCount,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'code': code,
        'diwanSlug': diwanSlug,
        'diwanNumber': diwanNumber,
        'poemSlug': poemSlug,
        'poemNumber': poemNumber,
        'title': title,
        'baytNumber': baytNumber,
        'baytCount': baytCount,
        'updatedAt': updatedAt,
      };

  factory ReadingProgress.fromJson(Map<String, dynamic> json) => ReadingProgress(
        code: readString(json['code']),
        diwanSlug: readString(json['diwanSlug']),
        diwanNumber: readInt(json['diwanNumber']),
        poemSlug: readString(json['poemSlug']),
        poemNumber: readInt(json['poemNumber']),
        title: readString(json['title']),
        baytNumber: readInt(json['baytNumber']),
        baytCount: readInt(json['baytCount']),
        updatedAt: readInt(json['updatedAt']),
      );
}

/// Persists the reader's last reading position in [SharedPreferences].
class ReadingProgressStore extends ChangeNotifier {
  ReadingProgressStore._(this._prefs, this._lastRead);

  static const _kLastReading = 'diwan_last_reading_v1';

  final SharedPreferences _prefs;
  ReadingProgress? _lastRead;

  static ReadingProgressStore fromPrefs(SharedPreferences prefs) {
    final raw = prefs.getString(_kLastReading);
    ReadingProgress? progress;
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic> && decoded['code'] != null) {
          progress = ReadingProgress.fromJson(decoded);
        }
      } catch (_) {
        // Ignore malformed local data.
      }
    }
    return ReadingProgressStore._(prefs, progress);
  }

  ReadingProgress? get lastRead => _lastRead;

  Future<void> save(ReadingProgress progress) async {
    final stamped = progress.updatedAt == 0
        ? progress.copyWith(updatedAt: DateTime.now().millisecondsSinceEpoch)
        : progress;
    _lastRead = stamped;
    notifyListeners();
    await _prefs.setString(_kLastReading, jsonEncode(stamped.toJson()));
  }

  Future<void> clear() async {
    if (_lastRead == null) return;
    _lastRead = null;
    notifyListeners();
    await _prefs.remove(_kLastReading);
  }
}

/// Exposes [ReadingProgressStore] to the widget tree.
class ReadingProgressScope extends InheritedNotifier<ReadingProgressStore> {
  const ReadingProgressScope({
    super.key,
    required ReadingProgressStore progress,
    required super.child,
  }) : super(notifier: progress);

  static ReadingProgressStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReadingProgressScope>()!.notifier!;
}
