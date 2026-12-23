import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'i18n.dart';
import 'theme.dart';

/// Settings kept on the phone: API address, script, transcription, language, reader theme, font size.
class AppSettings extends ChangeNotifier {
  AppSettings._(
    this._prefs,
    this._apiBaseUrl,
    this._showTranscription,
    this._script,
    this._language,
    this._readerTheme,
    this._fontSizeLevel,
  );

  static const _kApiUrl = 'api_base_url';
  static const _kTranscription = 'show_transcription';
  static const _kScript = 'arabic_script';
  static const _kLanguage = 'app_language';
  static const _kReaderTheme = 'reader_theme';
  static const _kFontSizeLevel = 'font_size_level';

  final SharedPreferences _prefs;
  String _apiBaseUrl;
  bool _showTranscription;
  ArabicScript _script;
  AppLanguage _language;
  ReaderTheme _readerTheme;
  int _fontSizeLevel;

  static Future<AppSettings> load([SharedPreferences? prefs]) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    final savedScript = store.getString(_kScript);
    final savedLang = store.getString(_kLanguage);
    final savedTheme = store.getString(_kReaderTheme);
    final savedFont = (store.getInt(_kFontSizeLevel) ?? 3).clamp(1, 5);
    return AppSettings._(
      store,
      store.getString(_kApiUrl) ?? ApiConfig.defaultBaseUrl,
      store.getBool(_kTranscription) ?? false,
      ArabicScript.values.firstWhere((s) => s.name == savedScript, orElse: () => ArabicScript.classic),
      AppLanguage.fromCode(savedLang),
      ReaderTheme.values.firstWhere((t) => t.name == savedTheme, orElse: () => ReaderTheme.light),
      savedFont,
    );
  }

  SharedPreferences get prefs => _prefs;
  String get apiBaseUrl => _apiBaseUrl;
  bool get showTranscription => _showTranscription;
  ArabicScript get script => _script;
  AppLanguage get language => _language;
  AppStrings get strings => AppStrings(_language);
  ReaderTheme get readerTheme => _readerTheme;
  int get fontSizeLevel => _fontSizeLevel;
  double get fontSizeScale => fontSizeScaleForLevel(_fontSizeLevel);

  Future<void> setScript(ArabicScript value) async {
    _script = value;
    notifyListeners();
    await _prefs.setString(_kScript, value.name);
  }

  Future<void> setLanguage(AppLanguage value) async {
    if (_language == value) return;
    _language = value;
    notifyListeners();
    await _prefs.setString(_kLanguage, value.code);
  }

  Future<void> setReaderTheme(ReaderTheme value) async {
    if (_readerTheme == value) return;
    _readerTheme = value;
    notifyListeners();
    await _prefs.setString(_kReaderTheme, value.name);
  }

  Future<void> setFontSizeLevel(int level) async {
    final clamped = level.clamp(1, 5);
    if (_fontSizeLevel == clamped) return;
    _fontSizeLevel = clamped;
    notifyListeners();
    await _prefs.setInt(_kFontSizeLevel, clamped);
  }

  Future<void> increaseFontSize() => setFontSizeLevel(_fontSizeLevel + 1);
  Future<void> decreaseFontSize() => setFontSizeLevel(_fontSizeLevel - 1);
  Future<void> resetFontSize() => setFontSizeLevel(3);

  /// Saves the API address. An empty value goes back to the default address.
  Future<void> setApiBaseUrl(String value) async {
    final cleaned = value.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) {
      _apiBaseUrl = ApiConfig.defaultBaseUrl;
      await _prefs.remove(_kApiUrl);
    } else {
      _apiBaseUrl = cleaned;
      await _prefs.setString(_kApiUrl, cleaned);
    }
    notifyListeners();
  }

  Future<void> setShowTranscription(bool value) async {
    _showTranscription = value;
    notifyListeners();
    await _prefs.setBool(_kTranscription, value);
  }
}

/// Makes [AppSettings] available to every screen.
class SettingsScope extends InheritedNotifier<AppSettings> {
  const SettingsScope({super.key, required AppSettings settings, required super.child})
      : super(notifier: settings);

  /// Reads the settings and rebuilds the caller when they change.
  static AppSettings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsScope>()!.notifier!;
}
