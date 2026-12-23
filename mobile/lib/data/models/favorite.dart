import 'json.dart';

/// A bookmarked khassida stored locally on the device.
class FavoritePoem {
  const FavoritePoem({
    required this.code,
    required this.number,
    required this.slug,
    required this.title,
    required this.diwanSlug,
    required this.diwanNumber,
    required this.baytCount,
    required this.isAcrostic,
    required this.addedAt,
  });

  final String code;
  final int number;
  final String slug;
  final String title;
  final String diwanSlug;
  final int diwanNumber;
  final int baytCount;
  final bool isAcrostic;
  final int addedAt;

  Map<String, dynamic> toJson() => {
        'code': code,
        'number': number,
        'slug': slug,
        'title': title,
        'diwanSlug': diwanSlug,
        'diwanNumber': diwanNumber,
        'baytCount': baytCount,
        'isAcrostic': isAcrostic,
        'addedAt': addedAt,
      };

  factory FavoritePoem.fromJson(Map<String, dynamic> json) => FavoritePoem(
        code: readString(json['code']),
        number: readInt(json['number']),
        slug: readString(json['slug']),
        title: readString(json['title']),
        diwanSlug: readString(json['diwanSlug']),
        diwanNumber: readInt(json['diwanNumber']),
        baytCount: readInt(json['baytCount']),
        isAcrostic: json['isAcrostic'] == true,
        addedAt: readInt(json['addedAt']),
      );
}
