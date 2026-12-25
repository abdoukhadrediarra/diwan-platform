import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api_client.dart';
import '../../core/backup.dart';
import '../../core/bayt_bookmarks.dart';
import '../../core/config.dart';
import '../../core/favorites.dart';
import '../../core/i18n.dart';
import '../../core/offline_cache.dart';
import '../../core/reading_progress.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../core/wirds.dart';
import '../../data/corpus_static.dart';
import '../../shared/widgets/script_toggle.dart';

/// Application settings: interface language, reading theme/font/script, offline cache, Django API address.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _controller = TextEditingController();
  bool _initialised = false;
  bool _testing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialised) {
      _controller.text = SettingsScope.of(context).apiBaseUrl;
      _initialised = true;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final settings = SettingsScope.of(context);
    await settings.setApiBaseUrl(_controller.text);
    if (!mounted) return;
    _controller.text = settings.apiBaseUrl;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(settings.strings.t('settings.saved'))),
    );
  }

  Future<void> _test() async {
    final strings = SettingsScope.of(context).strings;
    setState(() => _testing = true);
    final url = _controller.text.trim().replaceAll(RegExp(r'/+$'), '');
    String message;
    try {
      final corpus = await ApiClient(url).corpus();
      final countText = strings.countLabel(corpus.poemCount, 'detail.singlePoem', 'detail.poemsCount');
      message = strings.t('settings.testSuccess', {'count': countText});
    } catch (e) {
      message = '$e';
    }
    if (!mounted) return;
    setState(() => _testing = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _clearCache() async {
    final strings = SettingsScope.of(context).strings;
    final cache = CacheScope.of(context);
    if (cache.pinnedPoemCount > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.t('settings.cacheClear')),
          content: Text(strings.t('offline.clearConfirm', {'count': '${cache.pinnedPoemCount}'})),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(strings.t('action.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(strings.t('action.confirm')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await cache.clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.t('settings.cacheCleared'))),
    );
  }

  Future<void> _exportBackup() async {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final json = exportBackupJson(
      favorites: FavoritesScope.of(context),
      baytBookmarks: BaytBookmarksScope.of(context),
      wirds: WirdScope.of(context),
      progress: ReadingProgressScope.of(context),
      settings: settings,
    );
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.t('backup.exported'))),
    );
    await Share.share(json, subject: 'diwan-sauvegarde.json');
  }

  Future<void> _importBackupDialog() async {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final favs = FavoritesScope.of(context);
    final bookmarks = BaytBookmarksScope.of(context);
    final wirds = WirdScope.of(context);
    final progress = ReadingProgressScope.of(context);
    final input = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t('backup.import')),
        content: TextField(
          controller: input,
          maxLines: 6,
          decoration: InputDecoration(hintText: strings.t('backup.importHint')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.t('action.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.t('action.confirm')),
          ),
        ],
      ),
    );
    if (ok != true || input.text.trim().isEmpty) return;
    final success = await importBackupJson(
      raw: input.text,
      favorites: favs,
      baytBookmarks: bookmarks,
      wirds: wirds,
      progress: progress,
      settings: settings,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.t(success ? 'backup.imported' : 'backup.invalid'))),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes o';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} Ko';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} Mo';
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final palette = DiwanPalette.of(context);
    final cache = CacheScope.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(strings.t('settings.title'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Language
          Text(
            strings.t('settings.languageTitle'),
            style: TextStyle(fontFamily: arabicFont, fontSize: 24, fontWeight: FontWeight.w700, color: palette.ink),
          ),
          const SizedBox(height: 4),
          Text(strings.t('settings.languageDesc'), style: TextStyle(color: palette.muted, height: 1.45)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final lang in AppLanguage.values)
                ChoiceChip(
                  label: Text('${lang.shortCode} · ${lang.label}'),
                  selected: settings.language == lang,
                  showCheckmark: false,
                  selectedColor: palette.emerald,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: settings.language == lang ? palette.onEmerald : palette.ink,
                  ),
                  onSelected: (_) => settings.setLanguage(lang),
                ),
            ],
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 20),

          // Reading & Appearance
          Text(
            strings.t('settings.readingTitle'),
            style: TextStyle(fontFamily: arabicFont, fontSize: 24, fontWeight: FontWeight.w700, color: palette.ink),
          ),
          const SizedBox(height: 12),
          Text(strings.t('reader.themeLabel'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final t in ReaderTheme.values)
                ChoiceChip(
                  label: Text(strings.t(_themeKey(t))),
                  selected: settings.readerTheme == t,
                  showCheckmark: false,
                  selectedColor: palette.emerald,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: settings.readerTheme == t ? palette.onEmerald : palette.ink,
                  ),
                  onSelected: (_) => settings.setReaderTheme(t),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(strings.t('reader.fontSizeLabel'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
          Row(
            children: [
              OutlinedButton(
                onPressed: settings.fontSizeLevel > 1 ? settings.decreaseFontSize : null,
                child: const Text('A-'),
              ),
              Expanded(
                child: Slider(
                  min: 1,
                  max: 5,
                  divisions: 4,
                  value: settings.fontSizeLevel.toDouble(),
                  activeColor: palette.emerald,
                  onChanged: (v) => settings.setFontSizeLevel(v.round()),
                ),
              ),
              Text('${settings.fontSizeLevel}/5', style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: settings.fontSizeLevel < 5 ? settings.increaseFontSize : null,
                child: const Text('A+'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(strings.t('reader.spacingLabel'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final s in LineSpacing.values)
                ChoiceChip(
                  label: Text(strings.t(_spacingKey(s))),
                  selected: settings.lineSpacing == s,
                  showCheckmark: false,
                  selectedColor: palette.emerald,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: settings.lineSpacing == s ? palette.onEmerald : palette.ink,
                  ),
                  onSelected: (_) => settings.setLineSpacing(s),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(strings.t('script.label'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.muted)),
          const SizedBox(height: 8),
          const Align(alignment: AlignmentDirectional.centerStart, child: ScriptToggle()),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.t('poem.showTranscription'), style: TextStyle(fontWeight: FontWeight.w600, color: palette.ink)),
            subtitle: Text(strings.t('poem.transcriptionSub'), style: TextStyle(color: palette.muted)),
            value: settings.showTranscription,
            onChanged: settings.setShowTranscription,
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 20),

          // Offline cache
          Text(
            strings.t('settings.cacheTitle'),
            style: TextStyle(fontFamily: arabicFont, fontSize: 24, fontWeight: FontWeight.w700, color: palette.ink),
          ),
          const SizedBox(height: 6),
          Text(
            strings.t('settings.cacheCount', {'count': '${cache.cachedPoemCount}'}),
            style: TextStyle(color: palette.muted, height: 1.45),
          ),
          if (cache.pinnedPoemCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                strings.t('offline.pinnedCount', {'count': '${cache.pinnedPoemCount}'}),
                style: TextStyle(color: palette.emerald, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              strings.t('offline.storageSize', {'size': _formatBytes(cache.approximateBytes())}),
              style: TextStyle(color: palette.muted, fontSize: 13),
            ),
          ),
          if (staticDiwans.any((d) => cache.cachedCountForDiwan(d.slug) > 0)) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final d in staticDiwans)
                  if (cache.cachedCountForDiwan(d.slug) > 0)
                    Chip(
                      avatar: Icon(Icons.offline_pin, size: 16, color: palette.emerald),
                      label: Text(
                        '${strings.t('diwan.label')} ${d.number} · ${cache.cachedCountForDiwan(d.slug)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: cache.cachedPoemCount > 0 ? _clearCache : null,
              icon: const Icon(Icons.delete_sweep_outlined),
              label: Text(strings.t('settings.cacheClear')),
            ),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 20),

          // Backup & transfer
          Text(
            strings.t('backup.title'),
            style: TextStyle(fontFamily: arabicFont, fontSize: 24, fontWeight: FontWeight.w700, color: palette.ink),
          ),
          const SizedBox(height: 6),
          Text(strings.t('backup.desc'), style: TextStyle(color: palette.muted, height: 1.45)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _exportBackup,
                icon: const Icon(Icons.upload_file_outlined),
                label: Text(strings.t('backup.export')),
              ),
              OutlinedButton.icon(
                onPressed: _importBackupDialog,
                icon: const Icon(Icons.download_outlined),
                label: Text(strings.t('backup.import')),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 20),

          // Server address
          Text(
            strings.t('settings.serverTitle'),
            style: TextStyle(fontFamily: arabicFont, fontSize: 24, fontWeight: FontWeight.w700, color: palette.ink),
          ),
          const SizedBox(height: 6),
          Text(strings.t('settings.serverDesc'), style: TextStyle(color: palette.muted, height: 1.5)),
          const SizedBox(height: 16),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: _controller,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: strings.t('settings.apiLabel'),
                hintText: 'http://192.168.1.20:8000/api/v1',
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ActionChip(label: Text(strings.t('settings.androidChip')), onPressed: () => _controller.text = ApiConfig.androidEmulator),
            ActionChip(label: Text(strings.t('settings.iosChip')), onPressed: () => _controller.text = ApiConfig.localComputer),
            ActionChip(label: Text(strings.t('settings.defaultChip')), onPressed: () => _controller.text = ApiConfig.defaultBaseUrl),
          ]),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _testing ? null : _test,
                child: Text(_testing ? strings.t('settings.testing') : strings.t('settings.test')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _save,
                child: Text(strings.t('settings.save')),
              ),
            ),
          ]),
          const SizedBox(height: 28),
          Text(strings.t('settings.realPhoneTitle'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: palette.ink)),
          const SizedBox(height: 6),
          Text(strings.t('settings.realPhoneSteps'), style: TextStyle(height: 1.6, color: palette.ink)),
        ],
      ),
    );
  }

  String _themeKey(ReaderTheme theme) {
    switch (theme) {
      case ReaderTheme.light:
        return 'reader.themeLight';
      case ReaderTheme.sepia:
        return 'reader.themeSepia';
      case ReaderTheme.dark:
        return 'reader.themeDark';
      case ReaderTheme.amoled:
        return 'reader.themeAmoled';
    }
  }

  String _spacingKey(LineSpacing spacing) {
    switch (spacing) {
      case LineSpacing.compact:
        return 'reader.spacingCompact';
      case LineSpacing.normal:
        return 'reader.spacingNormal';
      case LineSpacing.relaxed:
        return 'reader.spacingRelaxed';
    }
  }
}
