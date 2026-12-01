import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marco_movie/core/series_scraper.dart';
import 'package:marco_movie/core/tmdb_service.dart';

void main() {
  tearDown(() async {
    TmdbArtworkService.currentConfig = const TmdbConfig();
    await TmdbArtworkService.instance.clearCache();
  });

  group('Title normalization, year & TV-hint extraction', () {
    test('cleans noisy Chinese and English titles for TMDB search', () {
      expect(
        TmdbArtworkService.cleanSearchTitle(
          '庆余年 第二季 [4K HDR 国语 更新至36集] (2024)',
        ),
        '庆余年',
      );
      expect(
        TmdbArtworkService.cleanSearchTitle(
          '流浪地球2 (2023) [4K 杜比视界 国语中字 未删减版]',
        ),
        '流浪地球2',
      );
      expect(
        TmdbArtworkService.cleanSearchTitle(
          '【更新至24集】繁花 4K HDR 粤语 蓝光 抢先版',
        ),
        '繁花',
      );
      expect(
        TmdbArtworkService.cleanSearchTitle(
          'Breaking Bad S05 [2160P HDR10+ 完结]',
        ),
        'Breaking Bad',
      );
      expect(
        TmdbArtworkService.cleanSearchTitle(
          'The Bear Season 3 1080P HD TC BD 中字',
        ),
        'The Bear',
      );
      expect(
        TmdbArtworkService.cleanSearchTitle(
          'Dune.Part.Two.2024.2160p.WEB-DL.HDR',
        ),
        'Dune Part Two',
      );
      expect(
        TmdbArtworkService.cleanSearchTitle('《三体》第1季（国语）'),
        '三体',
      );
      expect(
        TmdbArtworkService.cleanSearchTitle('【奥本海默】'),
        '奥本海默',
      );
    });

    test('extracts season hints, year hints, and TV preferences accurately', () {
      expect(
        TmdbArtworkService.extractSeasonHint(
          '庆余年 第二季 [4K HDR 国语 更新至36集] (2024)',
        ),
        2,
      );
      expect(
        TmdbArtworkService.extractSeasonHint('Breaking Bad S05E16'),
        5,
      );
      expect(
        TmdbArtworkService.extractSeasonHint('The Bear Season 3'),
        3,
      );
      expect(TmdbArtworkService.extractSeasonHint('流浪地球2'), isNull);

      expect(
        TmdbArtworkService.extractYearHint(
          '庆余年 第二季 [4K HDR 国语 更新至36集] (2024)',
          '',
        ),
        '2024',
      );
      expect(
        TmdbArtworkService.extractYearHint('流浪地球2 (2022)', '2023-01-22'),
        '2023',
      );
      expect(
        TmdbArtworkService.extractYearHint('千与千寻', ''),
        '',
      );

      expect(
        TmdbArtworkService.inferPreferTv(
          '庆余年 第二季 [4K HDR 国语 更新至36集] (2024)',
        ),
        isTrue,
      );
      expect(TmdbArtworkService.inferPreferTv('Breaking Bad S01'), isTrue);
      expect(TmdbArtworkService.inferPreferTv('鬼灭之刃', '', '动漫'), isTrue);
      expect(TmdbArtworkService.inferPreferTv('歌手', '第12期', '综艺'), isTrue);
      expect(TmdbArtworkService.inferPreferTv('葬送的芙莉莲', '', '番剧'), isTrue);
      expect(TmdbArtworkService.inferPreferTv('狂飙', '全39', '国产剧'), isTrue);

      // Movie genres/audio terms must not falsely trigger TV preference.
      expect(
        TmdbArtworkService.inferPreferTv('流浪地球2', '4K 杜比全景声', '科幻片'),
        isFalse,
      );
      expect(
        TmdbArtworkService.inferPreferTv('肖申克的救赎', 'HD中字', '剧情片'),
        isFalse,
      );
      expect(
        TmdbArtworkService.inferPreferTv('功夫', 'BD1080P', '喜剧'),
        isFalse,
      );
      expect(
        TmdbArtworkService.inferPreferTv('名侦探柯南 剧场版', 'HD', '电影'),
        isFalse,
      );
    });

    test('TmdbConfig validates URLs, detects auth mode, and round-trips JSON',
        () {
      const defaults = TmdbConfig();
      expect(defaults.isConfigured, isFalse);
      expect(defaults.normalizedApiBaseUrl, 'https://api.themoviedb.org');
      expect(defaults.normalizedImageBaseUrl, 'https://image.tmdb.org');
      expect(defaults.normalizedLanguage, 'zh-CN');

      const v3 = TmdbConfig(
        apiKey: '0123456789abcdef0123456789abcdef',
        apiBaseUrl: 'https://api-proxy.test///',
        imageBaseUrl: 'https://img-proxy.test/t/p/',
        language: 'zh-CN',
      );
      expect(v3.isConfigured, isTrue);
      expect(v3.isBearerToken, isFalse);
      expect(v3.normalizedApiBaseUrl, 'https://api-proxy.test');
      expect(v3.normalizedImageBaseUrl, 'https://img-proxy.test/t/p');

      const invalidUrls = TmdbConfig(
        apiKey: '0123456789abcdef0123456789abcdef',
        apiBaseUrl: 'ftp://invalid.test',
        imageBaseUrl: 'not a url',
      );
      expect(invalidUrls.normalizedApiBaseUrl, 'https://api.themoviedb.org');
      expect(invalidUrls.normalizedImageBaseUrl, 'https://image.tmdb.org');

      const jwt = TmdbConfig(
        apiKey: 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ0ZXN0In0.sig_part',
      );
      expect(jwt.isConfigured, isTrue);
      expect(jwt.isBearerToken, isTrue);
      expect(
        jwt.bearerToken,
        'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ0ZXN0In0.sig_part',
      );

      const prefixedBearer = TmdbConfig(apiKey: 'Bearer short_v4_token');
      expect(prefixedBearer.isConfigured, isTrue);
      expect(prefixedBearer.isBearerToken, isTrue);
      expect(prefixedBearer.bearerToken, 'short_v4_token');

      const emptyBearer = TmdbConfig(apiKey: 'Bearer   ');
      expect(emptyBearer.isConfigured, isFalse);

      const disabled = TmdbConfig(
        enabled: false,
        apiKey: '0123456789abcdef0123456789abcdef',
      );
      expect(disabled.isConfigured, isFalse);

      final roundTripped = TmdbConfig.fromJson(v3.toJson());
      expect(roundTripped, v3);
    });
  });

  group('Authentication modes (v3 api_key vs v4 Bearer header)', () {
    late HttpServer server;
    final recordedRequests = <({
      String path,
      Map<String, String> query,
      String? authHeader,
    })>[];

    setUp(() async {
      recordedRequests.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        recordedRequests.add((
          path: req.uri.path,
          query: Map<String, String>.from(req.uri.queryParameters),
          authHeader: req.headers.value(HttpHeaders.authorizationHeader),
        ));
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'results': [
              {
                'id': 91834,
                'media_type': 'tv',
                'name': '庆余年',
                'original_name': '庆余年',
                'first_air_date': '2019-11-26',
                'poster_path': '/qyn_poster.jpg',
                'backdrop_path': '/qyn_backdrop.jpg',
                'overview': '范闲成长史',
                'vote_average': 8.4,
                'popularity': 120.0,
              },
            ],
          }));
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('uses api_key query param for v3 keys and Bearer header for v4 tokens',
        () async {
      final service = TmdbArtworkService();
      addTearDown(service.dispose);
      final base = 'http://127.0.0.1:${server.port}';

      const v3Key = '0123456789abcdef0123456789abcdef';
      final v3Match = await service.resolveArtwork(
        '庆余年',
        config: TmdbConfig(
          apiKey: v3Key,
          apiBaseUrl: base,
          imageBaseUrl: base,
        ),
      );
      expect(v3Match, isNotNull);
      expect(recordedRequests.length, 1);
      expect(recordedRequests.first.path, '/3/search/multi');
      expect(recordedRequests.first.query['api_key'], v3Key);
      expect(recordedRequests.first.query['language'], 'zh-CN');
      expect(recordedRequests.first.query['include_adult'], 'false');
      expect(recordedRequests.first.authHeader, isNull);

      await service.clearCache();
      recordedRequests.clear();

      const jwtToken =
          'eyJhbGciOiJIUzI1NiJ9.eyJhdWQiOiJtYXJjbyIsInN1YiI6InRlc3QifQ.fake_sig_123';
      final v4Match = await service.resolveArtwork(
        '庆余年',
        config: TmdbConfig(
          apiKey: jwtToken,
          apiBaseUrl: base,
          imageBaseUrl: base,
        ),
      );
      expect(v4Match, isNotNull);
      expect(recordedRequests.length, 1);
      expect(recordedRequests.first.query.containsKey('api_key'), isFalse);
      expect(recordedRequests.first.authHeader, 'Bearer $jwtToken');

      await service.clearCache();
      recordedRequests.clear();

      final prefixedMatch = await service.resolveArtwork(
        '庆余年',
        config: TmdbConfig(
          apiKey: 'Bearer my_prefixed_token',
          apiBaseUrl: base,
          imageBaseUrl: base,
        ),
      );
      expect(prefixedMatch, isNotNull);
      expect(recordedRequests.first.query.containsKey('api_key'), isFalse);
      expect(recordedRequests.first.authHeader, 'Bearer my_prefixed_token');
    });
  });

  group('Ranking, custom imageBaseUrl, targeted & en-US artwork fallback', () {
    late HttpServer server;
    final seenPaths = <String>[];

    setUp(() async {
      seenPaths.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        final path = req.uri.path;
        final query = req.uri.queryParameters['query'] ?? '';
        final lang = req.uri.queryParameters['language'] ?? '';
        seenPaths.add('$path?q=$query&lang=$lang');

        Map<String, dynamic> payload = {'results': <dynamic>[]};
        if (query == '沙丘' && path == '/3/search/multi') {
          payload = {
            'results': [
              {
                'id': 11,
                'media_type': 'person',
                'name': '沙丘导演',
              },
              {
                'id': 841,
                'media_type': 'movie',
                'title': '沙丘',
                'original_title': 'Dune',
                'release_date': '1984-12-14',
                'poster_path': '/dune1984.jpg',
                'backdrop_path': '/dune1984_bg.jpg',
                'vote_average': 6.2,
                'popularity': 40.0,
              },
              {
                'id': 438631,
                'media_type': 'movie',
                'title': '沙丘',
                'original_title': 'Dune',
                'release_date': '2021-09-15',
                'poster_path': '/dune2021.jpg',
                'backdrop_path': '/dune2021_bg.jpg',
                'overview': '天赋异禀的少年保罗',
                'vote_average': 7.8,
                'popularity': 180.0,
              },
              {
                'id': 90001,
                'media_type': 'tv',
                'name': '沙丘',
                'original_name': 'Dune: The Series',
                'first_air_date': '2021-10-01',
                'poster_path': '/dune_tv.jpg',
                'backdrop_path': '/dune_tv_bg.jpg',
                'vote_average': 7.5,
                'popularity': 60.0,
              },
            ],
          };
        } else if (query == '神秘剧集') {
          if (path == '/3/search/multi' && lang == 'zh-CN') {
            payload = {
              'results': [
                {
                  'id': 777,
                  'media_type': 'tv',
                  'name': '神秘剧集',
                  'original_name': 'Mystery Show',
                  'first_air_date': '2024-03-01',
                  'poster_path': '/zh_poster_only.jpg',
                  'backdrop_path': null,
                  'overview': '中文简介保留',
                  'vote_average': 8.1,
                },
              ],
            };
          } else if (lang == 'en-US') {
            payload = {
              'results': [
                {
                  'id': 777,
                  'media_type': 'tv',
                  'name': 'Mystery Show',
                  'original_name': 'Mystery Show',
                  'first_air_date': '2024-03-01',
                  'poster_path': '/en_poster.jpg',
                  'backdrop_path': '/en_backdrop_filled.jpg',
                  'overview': 'English overview',
                  'vote_average': 8.1,
                },
              ],
            };
          }
        } else if (query == '纯剧集目标') {
          if (path == '/3/search/multi') {
            // Only returns a movie, forcing targeted `/3/search/tv` fallback.
            payload = {
              'results': [
                {
                  'id': 501,
                  'media_type': 'movie',
                  'title': '纯剧集目标 番外电影',
                  'release_date': '2022-01-01',
                  'poster_path': '/mv.jpg',
                  'backdrop_path': '/mv_bg.jpg',
                },
              ],
            };
          } else if (path == '/3/search/tv') {
            payload = {
              'results': [
                {
                  'id': 502,
                  'name': '纯剧集目标',
                  'original_name': 'Pure TV Target',
                  'first_air_date': '2024-05-01',
                  'poster_path': '/tv_exact.jpg',
                  'backdrop_path': '/tv_exact_bg.jpg',
                  'vote_average': 8.7,
                },
              ],
            };
          }
        }

        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(payload));
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('ranks by exact title, year, mediaType preference and builds custom image URLs',
        () async {
      final service = TmdbArtworkService();
      addTearDown(service.dispose);
      final cfg = TmdbConfig(
        apiKey: '0123456789abcdef0123456789abcdef',
        apiBaseUrl: 'http://127.0.0.1:${server.port}/',
        imageBaseUrl: 'https://cdn-proxy.test/',
      );

      final movieMatch = await service.resolveArtwork(
        '沙丘 [4K HDR] (2021)',
        preferTv: false,
        config: cfg,
      );
      expect(movieMatch, isNotNull);
      expect(movieMatch!.tmdbId, 438631);
      expect(movieMatch.mediaType, 'movie');
      expect(movieMatch.year, '2021');
      expect(
        movieMatch.posterUrl,
        'https://cdn-proxy.test/t/p/w500/dune2021.jpg',
      );
      expect(
        movieMatch.backdropUrl,
        'https://cdn-proxy.test/t/p/w1280/dune2021_bg.jpg',
      );

      final tvMatch = await service.resolveArtwork(
        '沙丘',
        year: '2021',
        preferTv: true,
        config: cfg,
      );
      expect(tvMatch, isNotNull);
      expect(tvMatch!.tmdbId, 90001);
      expect(tvMatch.mediaType, 'tv');
      expect(
        tvMatch.posterUrl,
        'https://cdn-proxy.test/t/p/w500/dune_tv.jpg',
      );

      // JSON round-trip preserves all artwork fields.
      final jsonRoundTrip = TmdbArtworkMatch.fromJson(movieMatch.toJson());
      expect(jsonRoundTrip, movieMatch);
    });

    test('backfills missing backdrop from en-US while keeping zh-CN title and overview',
        () async {
      final service = TmdbArtworkService();
      addTearDown(service.dispose);
      final cfg = TmdbConfig(
        apiKey: '0123456789abcdef0123456789abcdef',
        apiBaseUrl: 'http://127.0.0.1:${server.port}',
        imageBaseUrl: 'https://img.example/t/p',
        language: 'zh-CN',
      );

      final match = await service.resolveArtwork('神秘剧集', config: cfg);
      expect(match, isNotNull);
      expect(match!.tmdbId, 777);
      expect(match.title, '神秘剧集');
      expect(match.overview, '中文简介保留');
      expect(
        match.posterUrl,
        'https://img.example/t/p/w500/zh_poster_only.jpg',
      );
      expect(
        match.backdropUrl,
        'https://img.example/t/p/w1280/en_backdrop_filled.jpg',
      );
      expect(seenPaths.any((p) => p.contains('lang=en-US')), isTrue);
    });

    test('falls back to targeted /3/search/tv when multi misses preferTv',
        () async {
      final service = TmdbArtworkService();
      addTearDown(service.dispose);
      final cfg = TmdbConfig(
        apiKey: '0123456789abcdef0123456789abcdef',
        apiBaseUrl: 'http://127.0.0.1:${server.port}',
        imageBaseUrl: 'http://127.0.0.1:${server.port}',
      );

      final match = await service.resolveArtwork(
        '纯剧集目标 第1季',
        preferTv: true,
        config: cfg,
      );
      expect(match, isNotNull);
      expect(match!.tmdbId, 502);
      expect(match.mediaType, 'tv');
      expect(seenPaths.any((p) => p.startsWith('/3/search/tv')), isTrue);
    });
  });

  group('In-flight deduplication, LRU/disk cache, negative cache & batching',
      () {
    late HttpServer server;
    late Directory tempDir;
    var totalRequests = 0;
    var activeRequests = 0;
    var maxConcurrentRequests = 0;

    setUp(() async {
      totalRequests = 0;
      activeRequests = 0;
      maxConcurrentRequests = 0;
      tempDir = await Directory.systemTemp.createTemp('marco_tmdb_test_');
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        totalRequests++;
        activeRequests++;
        if (activeRequests > maxConcurrentRequests) {
          maxConcurrentRequests = activeRequests;
        }
        try {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          final q = req.uri.queryParameters['query'] ?? '';
          if (q == '不存在的作品') {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(jsonEncode({'results': <dynamic>[]}));
          } else if (q == '服务端故障') {
            req.response
              ..statusCode = HttpStatus.internalServerError
              ..write('Internal Server Error');
          } else {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(jsonEncode({
                'results': [
                  {
                    'id': 1000 + q.hashCode.abs() % 50000,
                    'media_type': 'tv',
                    'name': q,
                    'original_name': q,
                    'first_air_date': '2024-01-01',
                    'poster_path': '/poster_${q.length}.jpg',
                    'backdrop_path': '/backdrop_${q.length}.jpg',
                    'vote_average': 8.2,
                  },
                ],
              }));
          }
          await req.response.close();
        } finally {
          activeRequests--;
        }
      });
    });

    tearDown(() async {
      await server.close(force: true);
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('coalesces 5 concurrent requests into 1 HTTP call and persists cache to disk',
        () async {
      final cacheFile = '${tempDir.path}/tmdb_cache.json';
      final service = TmdbArtworkService(
        cacheFilePath: cacheFile,
        saveDebounce: const Duration(milliseconds: 20),
      );
      addTearDown(service.dispose);
      final cfg = TmdbConfig(
        apiKey: '0123456789abcdef0123456789abcdef',
        apiBaseUrl: 'http://127.0.0.1:${server.port}',
        imageBaseUrl: 'http://127.0.0.1:${server.port}',
      );

      final concurrentResults = await Future.wait(
        List<Future<TmdbArtworkMatch?>>.generate(
          5,
          (_) => service.resolveArtwork('庆余年 第二季 [4K]', config: cfg),
        ),
      );

      expect(totalRequests, 1);
      expect(service.cacheEntryCount, 1);
      for (final match in concurrentResults) {
        expect(match, isNotNull);
        expect(match!.title, '庆余年');
      }

      // Subsequent lookup with a new imageBaseUrl hits memory cache (0 new HTTP)
      // and dynamically rewrites artwork URLs to the new image CDN.
      final proxyHit = await service.resolveArtwork(
        '庆余年 第二季',
        config: cfg.copyWith(imageBaseUrl: 'https://new-cdn.test'),
      );
      expect(totalRequests, 1);
      expect(proxyHit!.posterUrl, startsWith('https://new-cdn.test/t/p/w500/'));

      await service.flushCache();
      expect(File(cacheFile).existsSync(), isTrue);

      // Fresh service instance reloads from disk cache with 0 HTTP requests.
      final service2 = TmdbArtworkService(cacheFilePath: cacheFile);
      addTearDown(service2.dispose);
      final diskHit = await service2.resolveArtwork(
        '庆余年 第二季',
        config: cfg,
      );
      expect(totalRequests, 1);
      expect(diskHit, isNotNull);
      expect(diskHit!.title, '庆余年');
      expect(service2.cacheEntryCount, 1);

      await service2.clearCache();
      expect(service2.cacheEntryCount, 0);
      expect(File(cacheFile).existsSync(), isFalse);
    });

    test('negative-caches 200 misses for 6 hours without poisoning on 500 errors',
        () async {
      var fakeNow = DateTime.utc(2026, 6, 1, 12, 0, 0);
      final service = TmdbArtworkService(now: () => fakeNow);
      addTearDown(service.dispose);
      final cfg = TmdbConfig(
        apiKey: '0123456789abcdef0123456789abcdef',
        apiBaseUrl: 'http://127.0.0.1:${server.port}',
        imageBaseUrl: 'http://127.0.0.1:${server.port}',
      );

      final miss1 = await service.resolveArtwork('不存在的作品', config: cfg);
      expect(miss1, isNull);
      final reqsAfterFirstMiss = totalRequests;
      expect(reqsAfterFirstMiss, greaterThan(0));
      expect(service.cacheEntryCount, 1);

      // Cached miss within 6h TTL must make 0 additional HTTP requests.
      final miss2 = await service.resolveArtwork('不存在的作品', config: cfg);
      expect(miss2, isNull);
      expect(totalRequests, reqsAfterFirstMiss);

      // Advancing past 6 hours expires negative cache and re-queries TMDB.
      fakeNow = fakeNow.add(const Duration(hours: 7));
      final miss3 = await service.resolveArtwork('不存在的作品', config: cfg);
      expect(miss3, isNull);
      expect(totalRequests, greaterThan(reqsAfterFirstMiss));

      // Transient HTTP 500 must NOT enter the negative cache.
      final beforeErr = totalRequests;
      final errRes = await service.resolveArtwork('服务端故障', config: cfg);
      expect(errRes, isNull);
      final afterFirstErr = totalRequests;
      expect(afterFirstErr, greaterThan(beforeErr));

      await service.resolveArtwork('服务端故障', config: cfg);
      expect(totalRequests, greaterThan(afterFirstErr));
    });

    test('enrichArtworkBatch bounds concurrency to 4 and tolerates misses',
        () async {
      final service = TmdbArtworkService();
      addTearDown(service.dispose);
      final cfg = TmdbConfig(
        apiKey: '0123456789abcdef0123456789abcdef',
        apiBaseUrl: 'http://127.0.0.1:${server.port}',
        imageBaseUrl: 'http://127.0.0.1:${server.port}',
      );

      final batch = <TmdbArtworkQuery>[
        for (int i = 1; i <= 8; i++)
          TmdbArtworkQuery(key: 'v$i', title: '测试剧集$i', preferTv: true),
        const TmdbArtworkQuery(key: 'miss', title: '不存在的作品'),
        const TmdbArtworkQuery(key: 'err', title: '服务端故障'),
      ];

      final results = await service.enrichArtworkBatch(
        batch,
        config: cfg,
        maxConcurrency: 4,
      );

      expect(maxConcurrentRequests, lessThanOrEqualTo(4));
      expect(results.length, 8);
      expect(results.containsKey('v1'), isTrue);
      expect(results.containsKey('v8'), isTrue);
      expect(results.containsKey('miss'), isFalse);
      expect(results.containsKey('err'), isFalse);
    });
  });

  group('testConnection diagnostics', () {
    late HttpServer server;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        if (req.uri.path != '/3/configuration') {
          req.response
            ..statusCode = HttpStatus.notFound
            ..write('Not Found');
          await req.response.close();
          return;
        }
        final apiKey = req.uri.queryParameters['api_key'] ?? '';
        final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
        if (apiKey == 'valid_v3_key_1234567890abcdef1234' ||
            auth == 'Bearer valid_v4_bearer_token') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'images': {
                'secure_base_url': 'https://image.tmdb.org/t/p/',
                'poster_sizes': ['w500', 'original'],
                'backdrop_sizes': ['w1280', 'original'],
              },
            }));
        } else {
          req.response
            ..statusCode = HttpStatus.unauthorized
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'status_code': 7,
              'status_message': 'Invalid API key',
            }));
        }
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('reports ok=true on 200 and ok=false with statusCode=401 on bad key',
        () async {
      final service = TmdbArtworkService();
      addTearDown(service.dispose);
      final base = 'http://127.0.0.1:${server.port}';

      final okRes = await service.testConnection(
        TmdbConfig(
          apiKey: 'valid_v3_key_1234567890abcdef1234',
          apiBaseUrl: base,
          imageBaseUrl: 'https://img-custom.test/',
        ),
      );
      expect(okRes['ok'], isTrue);
      expect(okRes['statusCode'], 200);
      expect(okRes['latencyMs'], isA<int>());
      expect((okRes['latencyMs'] as int) >= 0, isTrue);
      expect(okRes['imageBaseUrl'], 'https://img-custom.test');
      expect((okRes['message'] as String).isNotEmpty, isTrue);

      final bearerOk = await service.testConnection(
        TmdbConfig(
          apiKey: 'Bearer valid_v4_bearer_token',
          apiBaseUrl: base,
          imageBaseUrl: '',
        ),
      );
      expect(bearerOk['ok'], isTrue);
      expect(bearerOk['statusCode'], 200);
      expect(bearerOk['imageBaseUrl'], 'https://image.tmdb.org/t/p');

      final badKeyRes = await service.testConnection(
        TmdbConfig(
          apiKey: 'wrong_key_1234567890abcdef123456',
          apiBaseUrl: base,
        ),
      );
      expect(badKeyRes['ok'], isFalse);
      expect(badKeyRes['statusCode'], 401);
      expect(badKeyRes['message'], contains('401'));

      final missingKeyRes = await service.testConnection(
        TmdbConfig(apiKey: '', apiBaseUrl: base),
      );
      expect(missingKeyRes['ok'], isFalse);
      expect(missingKeyRes['statusCode'], 0);

      final invalidUrlRes = await service.testConnection(
        const TmdbConfig(
          apiKey: 'valid_v3_key_1234567890abcdef1234',
          apiBaseUrl: 'ftp://invalid.test',
        ),
      );
      expect(invalidUrlRes['ok'], isFalse);
      expect(invalidUrlRes['statusCode'], 0);
    });
  });

  group('SeriesScraper.searchCandidates TMDB integration', () {
    late HttpServer server;
    var requestCount = 0;

    setUp(() async {
      requestCount = 0;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        requestCount++;
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'results': [
              {
                'id': 91834,
                'media_type': 'tv',
                'name': '庆余年',
                'original_name': 'Joy of Life',
                'first_air_date': '2019-11-26',
                'poster_path': '/qyn_p.jpg',
                'backdrop_path': '/qyn_b.jpg',
                'overview': '少年范闲的江湖与庙堂传奇',
                'vote_average': 8.4,
                'number_of_episodes': 46,
                'popularity': 150.0,
              },
              {
                'id': 438631,
                'media_type': 'movie',
                'title': '庆余年特别电影',
                'original_title': 'Joy of Life Movie',
                'release_date': '2024-05-01',
                'poster_path': '/qyn_mv_p.jpg',
                'backdrop_path': '/qyn_mv_b.jpg',
                'overview': '特别篇电影',
                'vote_average': 7.9,
                'popularity': 45.0,
              },
            ],
          }));
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('skips TMDB gracefully when unconfigured and returns mapped candidates when configured',
        () async {
      // 1. Unconfigured: zero TMDB requests, returns empty list cleanly.
      TmdbArtworkService.currentConfig = const TmdbConfig();
      final unconfigured = await SeriesScraper.searchCandidates('庆余年');
      expect(unconfigured, isEmpty);
      expect(requestCount, 0);

      // 2. Configured: queries TMDB and maps candidates accurately.
      final base = 'http://127.0.0.1:${server.port}';
      TmdbArtworkService.currentConfig = TmdbConfig(
        apiKey: '0123456789abcdef0123456789abcdef',
        apiBaseUrl: base,
        imageBaseUrl: base,
      );

      final candidates = await SeriesScraper.searchCandidates('庆余年');
      expect(requestCount, greaterThan(0));
      expect(candidates.length, 2);

      final tv = candidates.first;
      expect(tv.source, 'tmdb');
      expect(tv.subjectId, 'tv:91834');
      expect(tv.title, '庆余年');
      expect(tv.subtitle, 'Joy of Life');
      expect(tv.year, '2019');
      expect(tv.isTv, isTrue);
      expect(tv.mediaBadge, 'TMDB 剧集');
      expect(tv.posterUrl, '$base/t/p/w500/qyn_p.jpg');
      expect(tv.backdropUrl, '$base/t/p/w1280/qyn_b.jpg');
      expect(tv.synopsis, '少年范闲的江湖与庙堂传奇');
      expect(tv.rating, 8.4);
      expect(tv.episodeCount, 46);

      final movieOnly = await SeriesScraper.searchCandidates(
        '庆余年',
        filter: 'movie',
      );
      expect(movieOnly.length, 1);
      expect(movieOnly.first.source, 'tmdb');
      expect(movieOnly.first.subjectId, 'movie:438631');
      expect(movieOnly.first.isTv, isFalse);
      expect(movieOnly.first.mediaBadge, 'TMDB 电影');
    });
  });
}
