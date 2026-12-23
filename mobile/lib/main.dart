import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/favorites.dart';
import 'core/offline_cache.dart';
import 'core/reading_progress.dart';
import 'core/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final settings = await AppSettings.load(prefs);
  final favorites = FavoritesStore.fromPrefs(prefs);
  final cache = await OfflineCache.load(prefs);
  final progress = ReadingProgressStore.fromPrefs(prefs);
  runApp(DiwanApp(settings: settings, favorites: favorites, cache: cache, progress: progress));
}
