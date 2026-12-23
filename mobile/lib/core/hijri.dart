import 'i18n.dart';

/// Pure Dart tabular Islamic (Hijri) calendar date for daily khassida context.
class HijriDate {
  const HijriDate({required this.day, required this.month, required this.year});

  final int day;
  final int month; // 1..12
  final int year;

  static const List<String> _monthsLatin = [
    'Mouharram',
    'Safar',
    'Rabia al-Awwal',
    'Rabia ath-Thani',
    'Joumada al-Oula',
    'Joumada ath-Thaniya',
    'Rajab',
    'Chaabane',
    'Ramadan',
    'Chawwal',
    'Dhou al-Qada',
    'Dhou al-Hijja',
  ];

  static const List<String> _monthsArabic = [
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];

  /// Converts a Gregorian [DateTime] to an approximate tabular Hijri date.
  factory HijriDate.fromDateTime(DateTime date) {
    final jd = _gregorianToJulianDay(date.year, date.month, date.day);
    return _julianDayToHijri(jd);
  }

  String format(AppLanguage language) {
    final idx = (month - 1).clamp(0, 11);
    if (language == AppLanguage.ar) {
      return '$day ${_monthsArabic[idx]} $year هـ';
    }
    return '$day ${_monthsLatin[idx]} $year H';
  }

  static int _gregorianToJulianDay(int year, int month, int day) {
    final a = ((14 - month) / 12).floor();
    final y = year + 4800 - a;
    final m = month + 12 * a - 3;
    return day +
        ((153 * m + 2) / 5).floor() +
        365 * y +
        (y / 4).floor() -
        (y / 100).floor() +
        (y / 400).floor() -
        32045;
  }

  static HijriDate _julianDayToHijri(int jd) {
    final l0 = jd - 1948440 + 10632;
    final n = ((l0 - 1) / 10631).floor();
    var l = l0 - 10631 * n + 354;
    final j = (((10985 - l) / 5316).floor()) * (((50 * l) / 17719).floor()) +
        ((l / 5670).floor()) * (((43 * l) / 15238).floor());
    l = l -
        (((30 - j) / 15).floor()) * (((17719 * j) / 50).floor()) -
        ((j / 16).floor()) * (((15238 * j) / 43).floor()) +
        29;
    final month = ((24 * l) / 709).floor();
    final day = l - ((709 * month) / 24).floor();
    final year = 30 * n + j - 30;
    return HijriDate(day: day, month: month, year: year);
  }
}

/// Deterministic integer seed for a calendar day (changes once every midnight).
int dailySeed(DateTime date) => date.year * 10000 + date.month * 100 + date.day;
