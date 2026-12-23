import 'json.dart';

/// Search perimeter supported by GET /api/v1/search/.
enum SearchScope {
  all('all'),
  titles('titles'),
  verses('verses');

  const SearchScope(this.apiValue);
  final String apiValue;
}

/// One matching verse/line inside a search result.
class SearchResultLine {
  const SearchResultLine({
    required this.baytNumber,
    required this.position,
    required this.kind,
    required this.hemistichs,
    required this.transcription,
  });

  final int? baytNumber;
  final int position;
  final String kind;
  final List<String> hemistichs;
  final String transcription;

  factory SearchResultLine.fromJson(Map<String, dynamic> json) => SearchResultLine(
        baytNumber: readIntOrNull(json['bayt_number']),
        position: readInt(json['position']),
        kind: readString(json['kind']),
        hemistichs: readStrings(json['hemistichs']),
        transcription: readString(json['transcription']),
      );
}

/// One poem returned by GET /api/v1/search/.
class SearchResultItem {
  const SearchResultItem({
    required this.diwanNumber,
    required this.diwanSlug,
    required this.diwanTitle,
    required this.poemNumber,
    required this.poemSlug,
    required this.poemCode,
    required this.poemTitle,
    required this.baytCount,
    required this.isAcrostic,
    required this.matchType,
    required this.matchedLines,
  });

  final int diwanNumber;
  final String diwanSlug;
  final String diwanTitle;
  final int poemNumber;
  final String poemSlug;
  final String poemCode;
  final String poemTitle;
  final int baytCount;
  final bool isAcrostic;
  final String matchType; // 'title' or 'verse'
  final List<SearchResultLine> matchedLines;

  bool get isTitleMatch => matchType == 'title';

  factory SearchResultItem.fromJson(Map<String, dynamic> json) => SearchResultItem(
        diwanNumber: readInt(json['diwan_number']),
        diwanSlug: readString(json['diwan_slug']),
        diwanTitle: readString(json['diwan_title']),
        poemNumber: readInt(json['poem_number']),
        poemSlug: readString(json['poem_slug']),
        poemCode: readString(json['poem_code']),
        poemTitle: readString(json['poem_title']),
        baytCount: readInt(json['bayt_count']),
        isAcrostic: json['is_acrostic'] == true,
        matchType: readString(json['match_type']),
        matchedLines: (json['matched_lines'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SearchResultLine.fromJson)
            .toList(),
      );
}

/// Top-level payload from GET /api/v1/search/.
class SearchResponse {
  const SearchResponse({
    required this.query,
    required this.normalizedQuery,
    required this.scope,
    required this.total,
    required this.results,
    this.error,
  });

  final String query;
  final String normalizedQuery;
  final String scope;
  final int total;
  final List<SearchResultItem> results;
  final String? error;

  factory SearchResponse.fromJson(Map<String, dynamic> json) => SearchResponse(
        query: readString(json['query']),
        normalizedQuery: readString(json['normalized_query']),
        scope: readString(json['scope']),
        total: readInt(json['total']),
        results: (json['results'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SearchResultItem.fromJson)
            .toList(),
        error: json['error'] is String ? json['error'] as String : null,
      );
}
