import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../data/models/corpus.dart';
import '../data/models/diwan.dart';
import '../data/models/favorite.dart';
import '../data/models/poem.dart';
import '../data/models/search.dart';
import 'offline_cache.dart';
import 'theme.dart';

/// Wraps a loaded value with whether it came from the local [OfflineCache].
class CachedResult<T> {
  const CachedResult(this.data, {this.fromCache = false});

  final T data;
  final bool fromCache;
}

/// An error while calling the API, with a message ready to show to the reader.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get notFound => statusCode == 404;

  @override
  String toString() => message;
}

/// Calls the read-only Django API (/api/v1/...). Only published poems are returned.
class ApiClient {
  ApiClient(this.baseUrl, {http.Client? client, this.cache}) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  final OfflineCache? cache;

  static const _timeout = Duration(seconds: 15);
  static const _bundleTimeout = Duration(seconds: 60);
  static const _pdfTimeout = Duration(seconds: 45);

  Future<CorpusOverview> corpus() async {
    final data = await _get('/corpus/') as Map<String, dynamic>;
    await cache?.saveCorpus(data);
    return CorpusOverview.fromJson(data);
  }

  Future<CachedResult<CorpusOverview>> corpusWithCache() async {
    try {
      return CachedResult(await corpus());
    } catch (_) {
      final cached = cache?.readCorpus();
      if (cached != null) return CachedResult(CorpusOverview.fromJson(cached), fromCache: true);
      rethrow;
    }
  }

  Future<List<DiwanSummary>> diwans() async {
    final data = await _get('/diwans/') as List<dynamic>;
    await cache?.saveDiwans(data);
    return data.map((e) => DiwanSummary.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<CachedResult<List<DiwanSummary>>> diwansWithCache() async {
    try {
      return CachedResult(await diwans());
    } catch (_) {
      final cached = cache?.readDiwans();
      if (cached != null) {
        return CachedResult(
          cached.map((e) => DiwanSummary.fromJson(e as Map<String, dynamic>)).toList(),
          fromCache: true,
        );
      }
      rethrow;
    }
  }

  Future<DiwanDetail> diwan(String slug) async {
    final data = await _get('/diwans/${Uri.encodeComponent(slug)}/') as Map<String, dynamic>;
    await cache?.saveDiwan(slug, data);
    return DiwanDetail.fromJson(data);
  }

  Future<CachedResult<DiwanDetail>> diwanWithCache(String slug) async {
    try {
      return CachedResult(await diwan(slug));
    } on ApiException catch (e) {
      if (e.notFound) rethrow;
      final cached = cache?.readDiwan(slug);
      if (cached != null) return CachedResult(DiwanDetail.fromJson(cached), fromCache: true);
      rethrow;
    } catch (_) {
      final cached = cache?.readDiwan(slug);
      if (cached != null) return CachedResult(DiwanDetail.fromJson(cached), fromCache: true);
      rethrow;
    }
  }

  Future<PoemDetail> poem(String diwanSlug, String poemSlug, {bool pin = false}) async {
    final path = '/diwans/${Uri.encodeComponent(diwanSlug)}/poems/${Uri.encodeComponent(poemSlug)}/';
    final data = await _get(path) as Map<String, dynamic>;
    await cache?.savePoem(diwanSlug, poemSlug, data, pin: pin);
    return PoemDetail.fromJson(data);
  }

  /// Downloads an entire diwan and pins all of its published poems in [cache].
  /// Uses the single-request `/bundle/` endpoint when available, falling back to batches of 4.
  Future<int> downloadDiwanOffline(
    String diwanSlug, {
    void Function(int done, int total)? onProgress,
  }) async {
    final targetCache = cache;
    if (targetCache == null) return 0;

    try {
      final path = '/diwans/${Uri.encodeComponent(diwanSlug)}/bundle/';
      final data = await _get(path, timeout: _bundleTimeout) as Map<String, dynamic>;
      final diwanJson = data['diwan'];
      final rawPoems = data['poems'];
      if (diwanJson is Map<String, dynamic> && rawPoems is List) {
        final poems = rawPoems.whereType<Map<String, dynamic>>().toList();
        onProgress?.call(0, poems.length);
        await targetCache.saveDiwanBundle(diwanSlug, diwanJson, poems, pin: true);
        onProgress?.call(poems.length, poems.length);
        return poems.length;
      }
    } on ApiException catch (e) {
      if (!e.notFound) rethrow;
    }

    // Fallback for older backends without /bundle/.
    final detail = await diwan(diwanSlug);
    final poems = detail.poems;
    onProgress?.call(0, poems.length);
    var done = 0;
    const batchSize = 4;
    for (var i = 0; i < poems.length; i += batchSize) {
      final end = (i + batchSize < poems.length) ? i + batchSize : poems.length;
      final batch = poems.sublist(i, end);
      await Future.wait(batch.map((p) => poem(diwanSlug, p.slug, pin: true)));
      done += batch.length;
      onProgress?.call(done, poems.length);
    }
    return done;
  }

  /// Downloads and pins all favorite poems not yet pinned in [cache].
  Future<int> downloadFavoritesOffline(
    List<FavoritePoem> favorites, {
    void Function(int done, int total)? onProgress,
  }) async {
    final targetCache = cache;
    if (targetCache == null) return 0;

    final pending = favorites.where((f) => !targetCache.isPoemPinned(f.diwanSlug, f.slug)).toList();
    if (pending.isEmpty) {
      onProgress?.call(favorites.length, favorites.length);
      return 0;
    }

    var done = 0;
    onProgress?.call(0, pending.length);
    const batchSize = 4;
    for (var i = 0; i < pending.length; i += batchSize) {
      final end = (i + batchSize < pending.length) ? i + batchSize : pending.length;
      final batch = pending.sublist(i, end);
      await Future.wait(batch.map((f) => poem(f.diwanSlug, f.slug, pin: true)));
      done += batch.length;
      onProgress?.call(done, pending.length);
    }
    return done;
  }

  /// Searches online first, falling back to local cached poems when offline or unreachable.
  Future<CachedResult<SearchResponse>> searchWithOfflineFallback(
    String query, {
    SearchScope scope = SearchScope.all,
    String diwanSlug = '',
    int limit = 30,
  }) async {
    try {
      final res = await search(query, scope: scope, diwanSlug: diwanSlug, limit: limit);
      return CachedResult(res);
    } on ApiException catch (e) {
      if (e.statusCode == 400 || cache == null) rethrow;
      return CachedResult(
        cache!.searchOffline(query, scope: scope, diwanSlug: diwanSlug, limit: limit),
        fromCache: true,
      );
    } catch (_) {
      if (cache == null) rethrow;
      return CachedResult(
        cache!.searchOffline(query, scope: scope, diwanSlug: diwanSlug, limit: limit),
        fromCache: true,
      );
    }
  }

  Future<CachedResult<PoemDetail>> poemWithCache(String diwanSlug, String poemSlug) async {
    try {
      return CachedResult(await poem(diwanSlug, poemSlug));
    } on ApiException catch (e) {
      if (e.notFound) rethrow;
      final cached = cache?.readPoem(diwanSlug, poemSlug);
      if (cached != null) return CachedResult(PoemDetail.fromJson(cached), fromCache: true);
      rethrow;
    } catch (_) {
      final cached = cache?.readPoem(diwanSlug, poemSlug);
      if (cached != null) return CachedResult(PoemDetail.fromJson(cached), fromCache: true);
      rethrow;
    }
  }

  /// Searches across published poems and verses in the corpus.
  Future<SearchResponse> search(
    String query, {
    SearchScope scope = SearchScope.all,
    String diwanSlug = '',
    int limit = 30,
  }) async {
    final trimmed = query.trim();
    final base = Uri.parse('$baseUrl/search/');
    final params = <String, String>{
      'q': trimmed,
      'scope': scope.apiValue,
      'limit': '$limit',
      if (diwanSlug.isNotEmpty) 'diwan': diwanSlug,
    };
    final uri = base.replace(queryParameters: params);

    http.Response response;
    try {
      response = await _client.get(uri, headers: const {'Accept': 'application/json'}).timeout(_timeout);
    } on TimeoutException {
      throw ApiException('Le serveur ne répond pas. Vérifiez son adresse dans les paramètres : $baseUrl');
    } catch (_) {
      throw ApiException('Impossible de joindre le serveur. Vérifiez son adresse dans les paramètres : $baseUrl');
    }

    if (response.statusCode == 400) {
      final parsedError = _tryParseJsonError(response.bodyBytes);
      if (parsedError != null) {
        return SearchResponse(
          query: trimmed,
          normalizedQuery: '',
          scope: scope.apiValue,
          total: 0,
          results: const [],
          error: parsedError,
        );
      }
      throw _allowedHostsException(uri.host);
    }

    if (response.statusCode != 200) {
      throw ApiException('Erreur du serveur (${response.statusCode}).', statusCode: response.statusCode);
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return SearchResponse.fromJson(decoded);
  }

  /// Direct URL for the backend PDF export endpoint.
  Uri poemPdfUri(
    String diwanSlug,
    String poemSlug, {
    required ArabicScript script,
    required bool transcription,
  }) {
    final base = Uri.parse(
      '$baseUrl/diwans/${Uri.encodeComponent(diwanSlug)}/poems/${Uri.encodeComponent(poemSlug)}/pdf/',
    );
    return base.replace(queryParameters: {
      'script': script.name,
      'transcription': transcription ? '1' : '0',
    });
  }

  /// Downloads a poem PDF from the Django export endpoint.
  Future<({Uint8List bytes, String filename})> downloadPoemPdf(
    String diwanSlug,
    String poemSlug, {
    required ArabicScript script,
    required bool transcription,
    String fallbackFilename = 'khassida.pdf',
  }) async {
    final uri = poemPdfUri(diwanSlug, poemSlug, script: script, transcription: transcription);
    http.Response response;
    try {
      response = await _client.get(uri, headers: const {'Accept': 'application/pdf'}).timeout(_pdfTimeout);
    } on TimeoutException {
      throw ApiException('Le serveur met trop de temps à générer le PDF.');
    } catch (_) {
      throw ApiException('Impossible de joindre le serveur pour générer le PDF.');
    }

    if (response.statusCode == 404) {
      throw ApiException('Ce poème n\u2019est pas encore disponible en PDF.', statusCode: 404);
    }
    if (response.statusCode == 503) {
      throw ApiException('La génération PDF n\u2019est pas activée sur ce serveur (WeasyPrint absent).', statusCode: 503);
    }
    if (response.statusCode == 400) {
      throw _allowedHostsException(uri.host);
    }
    if (response.statusCode != 200) {
      throw ApiException('Erreur du serveur (${response.statusCode}).', statusCode: response.statusCode);
    }

    final disposition = response.headers['content-disposition'] ?? '';
    final match = RegExp(r'filename="?([^";]+)"?').firstMatch(disposition);
    final filename = match?.group(1)?.trim();

    return (
      bytes: response.bodyBytes,
      filename: (filename != null && filename.isNotEmpty) ? filename : fallbackFilename,
    );
  }

  Future<dynamic> _get(String path, {Duration? timeout}) async {
    final uri = Uri.parse('$baseUrl$path');
    http.Response response;
    try {
      response = await _client.get(uri, headers: const {'Accept': 'application/json'}).timeout(timeout ?? _timeout);
    } on TimeoutException {
      throw ApiException('Le serveur ne répond pas. Vérifiez son adresse dans les paramètres : $baseUrl');
    } catch (_) {
      throw ApiException('Impossible de joindre le serveur. Vérifiez son adresse dans les paramètres : $baseUrl');
    }

    if (response.statusCode == 404) {
      throw ApiException('Ce contenu n\u2019est pas (encore) en ligne.', statusCode: 404);
    }
    if (response.statusCode == 400) {
      final parsedError = _tryParseJsonError(response.bodyBytes);
      if (parsedError != null) {
        throw ApiException(parsedError, statusCode: 400);
      }
      throw _allowedHostsException(uri.host);
    }
    if (response.statusCode != 200) {
      throw ApiException('Erreur du serveur (${response.statusCode}).', statusCode: response.statusCode);
    }
    // Always decode as UTF-8: without it, the Arabic text would be garbled.
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  String? _tryParseJsonError(Uint8List bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is Map<String, dynamic> && decoded['error'] is String) {
        return decoded['error'] as String;
      }
    } catch (_) {
      // Not JSON (e.g. Django's DisallowedHost HTML page).
    }
    return null;
  }

  ApiException _allowedHostsException(String host) => ApiException(
        'Le serveur a refusé l\u2019adresse « $host ». Sur l\u2019ordinateur, ajoutez-la à '
        'DJANGO_ALLOWED_HOSTS (ou laissez DEBUG activé, qui accepte toutes les adresses), puis relancez le serveur.',
        statusCode: 400,
      );
}
