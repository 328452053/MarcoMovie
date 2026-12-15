// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'csp_bridge.dart';
import 'models.dart';
import 'storage_service.dart';

/// Live connectivity status of a single content source during or after a speed
/// & reachability audit.
enum SourceProbeStatus {
  pending,
  probing,
  reachable,
  slow,
  unreachable,
}

/// Immutable reachability & latency snapshot for one [CmsSite].
@immutable
class SourceProbeEntry {
  final CmsSite site;
  final SourceProbeStatus status;
  final int? latencyMs;
  final int? statusCode;
  final String? errorMessage;
  final DateTime? checkedAt;

  const SourceProbeEntry({
    required this.site,
    this.status = SourceProbeStatus.pending,
    this.latencyMs,
    this.statusCode,
    this.errorMessage,
    this.checkedAt,
  });

  bool get isReachable =>
      status == SourceProbeStatus.reachable || status == SourceProbeStatus.slow;

  bool get isUnreachable => status == SourceProbeStatus.unreachable;

  bool get isFinished =>
      status == SourceProbeStatus.reachable ||
      status == SourceProbeStatus.slow ||
      status == SourceProbeStatus.unreachable;

  /// Extracted hostname or concise API descriptor for UI display.
  String get targetHost {
    final uri = SourceHealthController.extractProbeUri(site);
    if (uri != null && uri.host.isNotEmpty) {
      return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
    }
    final api = site.api.trim();
    return api.isNotEmpty ? api : site.key;
  }

  /// Short localized badge label suitable for pills in the audit sheet.
  String get conciseStatusLabel {
    switch (status) {
      case SourceProbeStatus.pending:
        return '待核验';
      case SourceProbeStatus.probing:
        return '测速中…';
      case SourceProbeStatus.reachable:
        if (latencyMs != null && latencyMs! > 0) {
          return '${latencyMs}ms';
        }
        return errorMessage?.isNotEmpty == true ? errorMessage! : '联通正常';
      case SourceProbeStatus.slow:
        if (latencyMs != null && latencyMs! > 0) {
          return '较慢 ${latencyMs}ms';
        }
        return '响应较慢';
      case SourceProbeStatus.unreachable:
        if (errorMessage != null && errorMessage!.trim().isNotEmpty) {
          return errorMessage!.trim();
        }
        if (statusCode != null && statusCode! > 0) {
          return 'HTTP $statusCode';
        }
        return '无法联通';
    }
  }

  SourceProbeEntry copyWith({
    CmsSite? site,
    SourceProbeStatus? status,
    int? latencyMs,
    bool clearLatency = false,
    int? statusCode,
    bool clearStatusCode = false,
    String? errorMessage,
    bool clearErrorMessage = false,
    DateTime? checkedAt,
    bool clearCheckedAt = false,
  }) {
    return SourceProbeEntry(
      site: site ?? this.site,
      status: status ?? this.status,
      latencyMs: clearLatency ? null : (latencyMs ?? this.latencyMs),
      statusCode: clearStatusCode ? null : (statusCode ?? this.statusCode),
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      checkedAt: clearCheckedAt ? null : (checkedAt ?? this.checkedAt),
    );
  }
}

typedef SourceProbeCallback = Future<SourceProbeEntry> Function(
  CmsSite site,
  Duration timeout,
);

/// Concurrent site reachability & latency speed-test controller with one-click
/// dead-source hiding and restoration backed by [StorageService].
class SourceHealthController extends ChangeNotifier {
  static const int defaultConcurrency = 6;
  static const Duration defaultTimeout = Duration(seconds: 6);
  static const int slowThresholdMs = 2000;
  static const String _desktopUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

  final http.Client? _injectedClient;
  final SourceProbeCallback? _probeOverride;
  http.Client? _ownedClient;

  List<SourceProbeEntry> _entries = const <SourceProbeEntry>[];
  final Map<String, int> _indexByKey = <String, int>{};
  bool _isRunning = false;
  bool _disposed = false;
  int _runEpoch = 0;
  String? _lastActionMessage;

  SourceHealthController({
    http.Client? client,
    SourceProbeCallback? probeOverride,
  })  : _injectedClient = client,
        _probeOverride = probeOverride;

  /// All probe entries in original site order.
  List<SourceProbeEntry> get entries => List<SourceProbeEntry>.unmodifiable(
        _entries,
      );

  /// Entries sorted with unreachable sites pinned on top, followed by slow,
  /// probing, pending, and reachable sites sorted by fastest latency first.
  List<SourceProbeEntry> get sortedEntries {
    final copy = List<SourceProbeEntry>.of(_entries);
    int rank(SourceProbeStatus s) => switch (s) {
          SourceProbeStatus.unreachable => 0,
          SourceProbeStatus.slow => 1,
          SourceProbeStatus.probing => 2,
          SourceProbeStatus.pending => 3,
          SourceProbeStatus.reachable => 4,
        };
    copy.sort((a, b) {
      final r = rank(a.status).compareTo(rank(b.status));
      if (r != 0) return r;
      final la = a.latencyMs ?? 999999;
      final lb = b.latencyMs ?? 999999;
      if (la != lb) return la.compareTo(lb);
      return a.site.name.compareTo(b.site.name);
    });
    return copy;
  }

  SourceProbeEntry? entryForKey(String siteKey) {
    final idx = _indexByKey[siteKey];
    if (idx == null || idx < 0 || idx >= _entries.length) return null;
    return _entries[idx];
  }

  int get totalCount => _entries.length;

  int get completedCount {
    var count = 0;
    for (final e in _entries) {
      if (e.isFinished) count++;
    }
    return count;
  }

  int get reachableCount {
    var count = 0;
    for (final e in _entries) {
      if (e.status == SourceProbeStatus.reachable) count++;
    }
    return count;
  }

  int get slowCount {
    var count = 0;
    for (final e in _entries) {
      if (e.status == SourceProbeStatus.slow) count++;
    }
    return count;
  }

  /// Total sites that answered cleanly (both fast `reachable` and `slow`).
  int get healthyCount => reachableCount + slowCount;

  int get unreachableCount {
    var count = 0;
    for (final e in _entries) {
      if (e.status == SourceProbeStatus.unreachable) count++;
    }
    return count;
  }

  bool get isRunning => _isRunning;

  double get progress =>
      totalCount <= 0 ? 0.0 : (completedCount / totalCount).clamp(0.0, 1.0);

  String? get lastActionMessage => _lastActionMessage;

  List<CmsSite> get unreachableSites => [
        for (final e in _entries)
          if (e.status == SourceProbeStatus.unreachable) e.site,
      ];

  List<String> get unreachableSiteKeys => [
        for (final e in _entries)
          if (e.status == SourceProbeStatus.unreachable) e.site.key,
      ];

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  http.Client _ensureHttpClient() {
    if (_injectedClient != null) return _injectedClient;
    return _ownedClient ??= IOClient(
      HttpClient()
        ..connectionTimeout = defaultTimeout
        ..idleTimeout = const Duration(seconds: 15)
        ..maxConnectionsPerHost = 6
        ..autoUncompress = true
        ..badCertificateCallback = (_, __, ___) => false,
    );
  }

  /// Cancels any active concurrent probe session without clearing completed
  /// results.
  void cancel() {
    if (!_isRunning) return;
    _runEpoch++;
    _isRunning = false;
    for (var i = 0; i < _entries.length; i++) {
      if (_entries[i].status == SourceProbeStatus.probing) {
        _entries[i] = _entries[i].copyWith(status: SourceProbeStatus.pending);
      }
    }
    _notify();
  }

  /// Resets all probe results and status messages.
  void clear() {
    _runEpoch++;
    _isRunning = false;
    _entries = const <SourceProbeEntry>[];
    _indexByKey.clear();
    _lastActionMessage = null;
    _notify();
  }

  /// Concurrently probes [sites] with bounded [concurrency] (`1..16`) and
  /// per-site [timeout].
  Future<void> probeAll(
    List<CmsSite> sites, {
    int concurrency = defaultConcurrency,
    Duration timeout = defaultTimeout,
  }) async {
    final epoch = ++_runEpoch;
    _lastActionMessage = null;
    _entries = [
      for (final site in sites) SourceProbeEntry(site: site),
    ];
    _indexByKey
      ..clear()
      ..addEntries([
        for (var i = 0; i < _entries.length; i++)
          MapEntry(_entries[i].site.key, i),
      ]);

    if (_entries.isEmpty) {
      _isRunning = false;
      _notify();
      return;
    }

    _isRunning = true;
    _notify();

    final workerCount = concurrency.clamp(1, 16);
    var nextIndex = 0;

    Future<void> runWorker() async {
      while (!_disposed && _runEpoch == epoch) {
        final idx = nextIndex++;
        if (idx >= _entries.length) return;
        final site = _entries[idx].site;

        _entries[idx] = _entries[idx].copyWith(
          status: SourceProbeStatus.probing,
          clearLatency: true,
          clearStatusCode: true,
          clearErrorMessage: true,
        );
        _notify();

        final result = _probeOverride != null
            ? await _probeOverride(site, timeout)
            : await _probeSingleSite(site, timeout: timeout);

        if (_disposed || _runEpoch != epoch) return;
        if (idx < _entries.length && _entries[idx].site.key == site.key) {
          _entries[idx] = result;
          _notify();
        }
      }
    }

    await Future.wait(
      List<Future<void>>.generate(
        workerCount.clamp(1, _entries.length),
        (_) => runWorker(),
      ),
    );

    if (!_disposed && _runEpoch == epoch) {
      _isRunning = false;
      _notify();
    }
  }

  /// One-click hides all currently unreachable sites via [StorageService] so
  /// they disappear from the active source switcher and can be restored later.
  Future<int> hideUnreachableSites(StorageService storage) async {
    final targets = unreachableSites;
    if (targets.isEmpty) return 0;
    await storage.removeSitesBatch(targets);
    final hiddenKeys = targets.map((s) => s.key).toSet();
    _entries = _entries
        .where((e) => !hiddenKeys.contains(e.site.key))
        .toList(growable: false);
    _rebuildIndex();
    _lastActionMessage = '已安全隐藏 ${targets.length} 个失联片源，可随时一键恢复';
    _notify();
    return targets.length;
  }

  /// Hides a single [site] via [StorageService] and removes it from the current
  /// audit list.
  Future<void> hideSite(StorageService storage, CmsSite site) async {
    await storage.hideSite(storage.siteIdentityOf(site));
    _entries =
        _entries.where((e) => e.site.key != site.key).toList(growable: false);
    _rebuildIndex();
    _lastActionMessage = '已隐藏「${site.name.isEmpty ? site.key : site.name}」';
    _notify();
  }

  /// Restores all previously hidden sites in the current public/private space.
  Future<void> restoreAllHiddenSites(
    StorageService storage, {
    bool? privateMode,
  }) async {
    await storage.resetRemovedSites(privateMode: privateMode);
    _lastActionMessage = '已恢复全部隐藏片源';
    _notify();
  }

  /// Number of hidden sites persisted in [StorageService] for [privateMode].
  int hiddenSiteCount(StorageService storage, {required bool privateMode}) {
    return storage.getRemovedSiteEntries(privateMode: privateMode).length;
  }

  void _rebuildIndex() {
    _indexByKey
      ..clear()
      ..addEntries([
        for (var i = 0; i < _entries.length; i++)
          MapEntry(_entries[i].site.key, i),
      ]);
  }

  /// Extracts a probeable HTTP/HTTPS [Uri] from [site]'s `api`, `ext`, or known
  /// built-in CSP adapter host. Returns `null` for purely local/offline sites.
  static Uri? extractProbeUri(CmsSite site) {
    Uri? tryUrl(String raw) {
      final t = raw.trim();
      if (!t.startsWith('http://') && !t.startsWith('https://')) return null;
      final parsed = Uri.tryParse(t);
      if (parsed == null || parsed.host.isEmpty) return null;
      return parsed;
    }

    // 1. Direct HTTP(S) API URL
    final direct = tryUrl(site.api);
    if (direct != null) return direct;

    // 2. Explicit backends recognized by CspBridge
    final backends = CspBridge.backendsForSite(site);
    for (final b in backends) {
      final u = tryUrl(b.api);
      if (u != null) return u;
    }

    // 3. Extract from ext (plain URL, delimited tokens, JSON, or base64 JSON)
    final ext = site.ext.trim();
    if (ext.isNotEmpty) {
      final directExt = tryUrl(ext);
      if (directExt != null) return directExt;

      Uri? fromJsonText(String text) {
        if (!text.startsWith('{')) return null;
        try {
          final decoded = jsonDecode(text);
          if (decoded is Map) {
            for (final k in const [
              'api',
              'url',
              'host',
              'site',
              'baseUrl',
              'server',
            ]) {
              final v = decoded[k];
              if (v is String) {
                final u = tryUrl(v);
                if (u != null) return u;
              }
            }
          }
        } catch (_) {}
        return null;
      }

      final jsonUri = fromJsonText(ext);
      if (jsonUri != null) return jsonUri;

      if (!ext.startsWith('{')) {
        for (final token in ext.split(RegExp(r'[\$,|;\s]+'))) {
          final u = tryUrl(token);
          if (u != null) return u;
        }
        try {
          final decoded =
              utf8.decode(base64.decode(ext), allowMalformed: true).trim();
          final u = tryUrl(decoded) ?? fromJsonText(decoded);
          if (u != null) return u;
        } catch (_) {}
      }
    }

    // 4. Built-in CSP services backed by known public endpoints
    if (CspBridge.isDoubanSite(site) && !CspBridge.isBannerNoticeSite(site)) {
      return Uri.parse('https://m.douban.com/');
    }
    if (CspBridge.isBiliSite(site)) {
      return Uri.parse('https://api.bilibili.com/x/web-interface/nav');
    }
    if (CspBridge.isHuyaSite(site)) {
      return Uri.parse('https://www.huya.com/');
    }
    if (CspBridge.isDouyuSite(site)) {
      return Uri.parse('https://m.douyu.com/');
    }
    if (CspBridge.isTuxiaobeiSite(site)) {
      return Uri.parse('https://www.tuxiaobei.com/');
    }
    if (CspBridge.isFirstAidSite(site)) {
      return Uri.parse('https://m.youlai.cn/jijiu/');
    }

    return null;
  }

  static bool _isBuiltinLocalSite(CmsSite site) {
    final lowerApi = site.api.trim().toLowerCase();
    return CspBridge.isMyDriveSite(site) ||
        CspBridge.isBannerNoticeSite(site) ||
        lowerApi.startsWith('csp_local') ||
        lowerApi == 'csp_about' ||
        lowerApi.startsWith('csp_push');
  }

  Future<SourceProbeEntry> _probeSingleSite(
    CmsSite site, {
    required Duration timeout,
  }) async {
    final now = DateTime.now();

    if (_isBuiltinLocalSite(site)) {
      return SourceProbeEntry(
        site: site,
        status: SourceProbeStatus.reachable,
        latencyMs: 0,
        errorMessage: '内置/本地源',
        checkedAt: now,
      );
    }

    if (!site.supported) {
      final reason = site.unsupportedReason.trim().isNotEmpty
          ? site.unsupportedReason.trim()
          : '当前平台受限';
      return SourceProbeEntry(
        site: site,
        status: SourceProbeStatus.unreachable,
        latencyMs: 0,
        errorMessage: reason,
        checkedAt: now,
      );
    }

    final targetUri = extractProbeUri(site);
    if (targetUri == null) {
      // Built-in CSP or local script adapter without a standalone HTTP URL.
      final label = site.isPythonSource
          ? 'Python 脚本源'
          : (site.isJavaScriptSource || site.isDrpySource)
              ? 'JS 脚本源'
              : '内置适配源';
      return SourceProbeEntry(
        site: site,
        status: SourceProbeStatus.reachable,
        latencyMs: 0,
        errorMessage: label,
        checkedAt: now,
      );
    }

    final client = _ensureHttpClient();
    final headers = <String, String>{
      'User-Agent': _desktopUa,
      'Accept': 'application/json, text/plain, */*',
      ...site.headers,
    };

    final sw = Stopwatch()..start();
    try {
      final headCode = await _sendLightweightRequest(
        client,
        method: 'HEAD',
        uri: targetUri,
        headers: headers,
        timeout: timeout,
      );

      // Many CMS/API endpoints reject HEAD with 400/403/404/405/501; fall back
      // to a lightweight GET (headers-only drain) within remaining timeout.
      var finalCode = headCode;
      if (headCode == 400 ||
          headCode == 403 ||
          headCode == 404 ||
          headCode == 405 ||
          headCode == 501) {
        final leftMs = timeout.inMilliseconds - sw.elapsedMilliseconds;
        if (leftMs > 300) {
          try {
            finalCode = await _sendLightweightRequest(
              client,
              method: 'GET',
              uri: targetUri,
              headers: headers,
              timeout: Duration(milliseconds: leftMs),
            );
          } catch (_) {
            // Keep HEAD status code if fallback GET fails.
          }
        }
      }

      sw.stop();
      final elapsed = sw.elapsedMilliseconds;
      final isAlive = (finalCode >= 200 && finalCode < 400) ||
          finalCode == 400 ||
          finalCode == 401 ||
          finalCode == 405;

      if (isAlive) {
        return SourceProbeEntry(
          site: site,
          status: elapsed >= slowThresholdMs
              ? SourceProbeStatus.slow
              : SourceProbeStatus.reachable,
          latencyMs: elapsed,
          statusCode: finalCode,
          checkedAt: DateTime.now(),
        );
      }

      return SourceProbeEntry(
        site: site,
        status: SourceProbeStatus.unreachable,
        latencyMs: elapsed,
        statusCode: finalCode,
        errorMessage: _describeHttpStatus(finalCode),
        checkedAt: DateTime.now(),
      );
    } catch (headError) {
      // Some servers abruptly drop HEAD sockets; retry once with GET if budget
      // allows before declaring unreachable.
      final leftMs = timeout.inMilliseconds - sw.elapsedMilliseconds;
      if (leftMs > 600 && headError is! TimeoutException) {
        try {
          final getCode = await _sendLightweightRequest(
            client,
            method: 'GET',
            uri: targetUri,
            headers: headers,
            timeout: Duration(milliseconds: leftMs),
          );
          sw.stop();
          final elapsed = sw.elapsedMilliseconds;
          final isAlive = (getCode >= 200 && getCode < 400) ||
              getCode == 400 ||
              getCode == 401 ||
              getCode == 405;
          if (isAlive) {
            return SourceProbeEntry(
              site: site,
              status: elapsed >= slowThresholdMs
                  ? SourceProbeStatus.slow
                  : SourceProbeStatus.reachable,
              latencyMs: elapsed,
              statusCode: getCode,
              checkedAt: DateTime.now(),
            );
          }
          return SourceProbeEntry(
            site: site,
            status: SourceProbeStatus.unreachable,
            latencyMs: elapsed,
            statusCode: getCode,
            errorMessage: _describeHttpStatus(getCode),
            checkedAt: DateTime.now(),
          );
        } catch (getError) {
          sw.stop();
          return SourceProbeEntry(
            site: site,
            status: SourceProbeStatus.unreachable,
            latencyMs: sw.elapsedMilliseconds,
            errorMessage: _describeNetworkError(getError),
            checkedAt: DateTime.now(),
          );
        }
      }

      sw.stop();
      return SourceProbeEntry(
        site: site,
        status: SourceProbeStatus.unreachable,
        latencyMs: sw.elapsedMilliseconds,
        errorMessage: _describeNetworkError(headError),
        checkedAt: DateTime.now(),
      );
    }
  }

  Future<int> _sendLightweightRequest(
    http.Client client, {
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    required Duration timeout,
  }) async {
    final req = http.Request(method, uri)
      ..followRedirects = true
      ..maxRedirects = 3;
    req.headers.addAll(headers);
    final streamed = await client.send(req).timeout(timeout);
    final code = streamed.statusCode;
    // Immediately cancel response body stream so large payloads aren't buffered.
    unawaited(
      streamed.stream.listen((_) {}).cancel().catchError((Object _) {}),
    );
    return code;
  }

  static String _describeHttpStatus(int statusCode) {
    switch (statusCode) {
      case 403:
        return '访问受限 (403)';
      case 404:
        return '接口不存在 (404)';
      case 429:
        return '请求限流 (429)';
      case 500:
        return '服务异常 (500)';
      case 502:
        return '网关错误 (502)';
      case 503:
        return '服务不可用 (503)';
      case 504:
        return '网关超时 (504)';
      default:
        return 'HTTP $statusCode';
    }
  }

  static String _describeNetworkError(Object error) {
    if (error is TimeoutException) return '连接超时';
    if (error is HandshakeException || error is TlsException) {
      return 'SSL 证书异常';
    }
    final msg = error.toString().toLowerCase();
    if (msg.contains('failed host lookup') ||
        msg.contains('no address associated') ||
        msg.contains('name or service not known')) {
      return '域名解析失败';
    }
    if (msg.contains('connection refused')) return '连接被拒绝';
    if (msg.contains('connection reset')) return '连接被重置';
    if (msg.contains('timed out')) return '连接超时';
    if (msg.contains('certificate') || msg.contains('handshake')) {
      return 'SSL 证书异常';
    }
    return '网络不可达';
  }

  @override
  void dispose() {
    _disposed = true;
    _runEpoch++;
    _ownedClient?.close();
    _ownedClient = null;
    super.dispose();
  }
}
