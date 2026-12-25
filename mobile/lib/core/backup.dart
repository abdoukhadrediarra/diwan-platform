import 'dart:convert';

import '../data/models/favorite.dart';
import 'bayt_bookmarks.dart';
import 'favorites.dart';
import 'reading_progress.dart';
import 'settings.dart';
import 'wirds.dart';

/// Builds a portable JSON backup containing favorites, bayt notes, wirds, progress, and settings.
String exportBackupJson({
  required FavoritesStore favorites,
  required BaytBookmarksStore baytBookmarks,
  required WirdStore wirds,
  required ReadingProgressStore progress,
  required AppSettings settings,
}) {
  final last = progress.lastRead;
  final payload = {
    'version': 1,
    'exportedAt': DateTime.now().toIso8601String(),
    'favorites': favorites.items.map((f) => f.toJson()).toList(),
    'baytBookmarks': baytBookmarks.items.map((b) => b.toJson()).toList(),
    'wirds': wirds.exportState(),
    'readingProgress': last?.toJson(),
    'readerSettings': settings.exportSettings(),
  };
  return const JsonEncoder.withIndent('  ').convert(payload);
}

/// Restores/merges a JSON backup into local stores. Returns `false` if invalid JSON.
Future<bool> importBackupJson({
  required String raw,
  required FavoritesStore favorites,
  required BaytBookmarksStore baytBookmarks,
  required WirdStore wirds,
  required ReadingProgressStore progress,
  required AppSettings settings,
}) async {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return false;

    final rawFavs = decoded['favorites'];
    if (rawFavs is List) {
      for (final entry in rawFavs.whereType<Map<String, dynamic>>()) {
        final fav = FavoritePoem.fromJson(entry);
        if (fav.code.isNotEmpty && !favorites.isFavorite(fav.code)) {
          await favorites.toggle(fav);
        }
      }
    }

    final rawBookmarks = decoded['baytBookmarks'];
    if (rawBookmarks is List) {
      final list = rawBookmarks
          .whereType<Map<String, dynamic>>()
          .map(BaytBookmark.fromJson)
          .where((b) => b.code.isNotEmpty && b.baytNumber > 0)
          .toList();
      await baytBookmarks.merge(list);
    }

    final rawWirds = decoded['wirds'];
    if (rawWirds is Map<String, dynamic>) {
      await wirds.importState(rawWirds);
    }

    final rawProgress = decoded['readingProgress'];
    if (rawProgress is Map<String, dynamic>) {
      final entry = ReadingProgress.fromJson(rawProgress);
      if (entry.code.isNotEmpty) {
        await progress.save(entry);
      }
    }

    final rawSettings = decoded['readerSettings'];
    if (rawSettings is Map<String, dynamic>) {
      await settings.importSettings(rawSettings);
    }

    return true;
  } catch (_) {
    return false;
  }
}
