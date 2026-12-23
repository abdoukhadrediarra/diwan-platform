/// Web stub: browsers fall back to SharedPreferences (or IndexedDB on the Angular site).
class OfflineFileStore {
  const OfflineFileStore._();

  static Future<OfflineFileStore?> open() async => null;

  String? readString(String key) => null;

  Future<void> writeString(String key, String value) async {}

  Future<void> delete(String key) async {}

  Future<void> clearAll() async {}

  int approximateBytes() => 0;
}
