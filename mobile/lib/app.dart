import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/favorites.dart';
import 'core/offline_cache.dart';
import 'core/reading_progress.dart';
import 'core/settings.dart';
import 'core/theme.dart';
import 'features/shell/main_shell.dart';

class DiwanApp extends StatelessWidget {
  const DiwanApp({
    super.key,
    required this.settings,
    required this.favorites,
    required this.cache,
    ReadingProgressStore? progress,
  }) : _progress = progress;

  final AppSettings settings;
  final FavoritesStore favorites;
  final OfflineCache cache;
  final ReadingProgressStore? _progress;

  @override
  Widget build(BuildContext context) {
    final progressStore = _progress ?? ReadingProgressStore.fromPrefs(settings.prefs);
    return SettingsScope(
      settings: settings,
      child: FavoritesScope(
        favorites: favorites,
        child: CacheScope(
          cache: cache,
          child: ReadingProgressScope(
            progress: progressStore,
            child: ListenableBuilder(
              listenable: settings,
              builder: (context, _) {
                final lang = settings.language;
                return MaterialApp(
                  title: 'Diwan',
                  debugShowCheckedModeBanner: false,
                  theme: buildDiwanTheme(settings.readerTheme),
                  locale: lang.materialLocale,
                  supportedLocales: const [Locale('fr'), Locale('en'), Locale('ar')],
                  localizationsDelegates: GlobalMaterialLocalizations.delegates,
                  builder: (context, child) => Directionality(
                    textDirection: lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
                    child: child ?? const SizedBox.shrink(),
                  ),
                  home: const MainShell(),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
