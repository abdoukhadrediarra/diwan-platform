import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Stores downloaded poem JSON files in the app documents directory on mobile/desktop.
class OfflineFileStore {
  OfflineFileStore._(this._dir);

  final Directory _dir;

  static Future<OfflineFileStore?> open() async {
    try {
      final base = await getApplicationDocumentsDirectory();
      final dir = Directory('${base.path}${Platform.pathSeparator}diwan_offline');
      if (!dir.existsSync()) {
        await dir.create(recursive: true);
      }
      return OfflineFileStore._(dir);
    } catch (_) {
      // Unavailable in widget tests or restricted environments: caller falls back to SharedPreferences.
      return null;
    }
  }

  File _fileFor(String key) {
    final safe = key.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return File('${_dir.path}${Platform.pathSeparator}$safe.json');
  }

  String? readString(String key) {
    try {
      final file = _fileFor(key);
      if (!file.existsSync()) return null;
      return file.readAsStringSync();
    } catch (_) {
      return null;
    }
  }

  Future<void> writeString(String key, String value) async {
    final file = _fileFor(key);
    await file.writeAsString(value, flush: true);
  }

  Future<void> delete(String key) async {
    try {
      final file = _fileFor(key);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore cleanup errors.
    }
  }

  Future<void> clearAll() async {
    try {
      if (await _dir.exists()) {
        await _dir.delete(recursive: true);
      }
      await _dir.create(recursive: true);
    } catch (_) {
      // Ignore cleanup errors.
    }
  }

  int approximateBytes() {
    try {
      if (!_dir.existsSync()) return 0;
      var total = 0;
      for (final entity in _dir.listSync(followLinks: false)) {
        if (entity is File) {
          total += entity.lengthSync();
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }
}
