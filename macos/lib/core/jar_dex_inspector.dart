import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'cms_parser.dart';
import 'models.dart';

/// Classification of actionable read-only metadata extracted from a TVBox `.jar`.
enum JarSpiderKind {
  none,
  drpyRule,
  ruleJson,
  httpOrigin,
}

/// Read-only inspection summary for a single `csp_*` spider class inside a `.jar`.
class JarInspectionResult {
  final JarSpiderKind kind;
  final String spiderClassName;
  final String embeddedRule;
  final Map<String, dynamic>? ruleMap;
  final List<String> extractedUrls;
  final bool isNetdiskHint;
  final bool isAppApiHint;
  final String detectedRuleKind;

  const JarInspectionResult({
    required this.kind,
    required this.spiderClassName,
    this.embeddedRule = '',
    this.ruleMap,
    this.extractedUrls = const [],
    this.isNetdiskHint = false,
    this.isAppApiHint = false,
    this.detectedRuleKind = '',
  });

  static const JarInspectionResult empty = JarInspectionResult(
    kind: JarSpiderKind.none,
    spiderClassName: '',
  );

  bool get hasActionablePayload =>
      kind != JarSpiderKind.none &&
      (embeddedRule.isNotEmpty ||
          ruleMap != null ||
          extractedUrls.isNotEmpty);
}

/// Pure-Dart, strictly read-only `.jar` ZIP & Android DEX string-pool / asset
/// inspector.
///
/// **Security invariant:** NEVER executes Dalvik bytecode, Java classes, or
/// native `.so` binaries. Only parses ZIP asset entries, DEX headers,
/// `string_ids`, `type_ids`, `class_defs`, `static_values`, and
/// `const-string` / `const-string/jumbo` string-table references as passive
/// data so macOS can natively dispatch rule-backed or HTTP-backed TVBox spiders.
class JarDexInspector {
  static const int maxJarBytes = 16 * 1024 * 1024;
  static const int maxUnpackedBytes = 32 * 1024 * 1024;
  static const int maxZipEntries = 4096;
  static const int maxCacheEntries = 64;
  static const int maxDexCacheEntries = 8;
  static const int _maxStringIds = 300000;
  static const int _maxTypeIds = 120000;
  static const int _maxClassDefs = 60000;
  static const int _maxSingleStringBytes = 256 * 1024;

  static final Map<String, JarInspectionResult> _resultCache = {};
  static final Map<String, _ParsedJarArchive> _archiveCache = {};

  /// APIs that must never be claimed by static JAR inspection (P2P/magnet,
  /// interactive captcha, forum-unlock, proprietary DRM/device-signature,
  /// Android `.so`-dependent families, self-hosted templates, local script
  /// sentinels, and test/placeholder sentinel names).
  static final RegExp _blockedJarApiPattern = RegExp(
    r'^csp_(?:'
    r'sixv|p2p|magnet|thunderbt|xunleibt|'
    r'music(?:guard|spider)?$|aidj|wexaiyueyue|ainewguanying|ainewlibvio|soaipansoo|aipan1me|'
    r'maiduidui|sportaifeiqiu|sssp|'
    r'manjuai|duanjuai|anime|book|childrenai|musicai|sportai|liveaibili|'
    r'emby|alist|webdav|diyvod|fakeai115|'
    r'mydrive|localscript\.|localrule\.|'
    r'unknown|unported|unsupported|testpending|customandroid'
    r')',
    caseSensitive: false,
  );

  static final RegExp _emptyExtExcludedPattern = RegExp(
    r'^csp_(?:pansou|xbpq|xyq|xyqhiker|xp|xpath(?:filter|mac|macfilter)?)(?:v?\d+|guard|spider)*$',
    caseSensitive: false,
  );

  static final RegExp _validSpiderApiPattern = RegExp(
    r'^csp_[a-zA-Z0-9_$]+$',
  );

  /// Parses `<url>[;md5;<32-hex>]` from [pluginReference].
  static ({String url, String? expectedMd5}) parseJarReference(
    String pluginReference,
  ) {
    final trimmed = pluginReference.trim();
    if (trimmed.isEmpty) return (url: '', expectedMd5: null);
    final marker = RegExp(';md5;', caseSensitive: false).firstMatch(trimmed);
    final rawUrl =
        (marker == null ? trimmed : trimmed.substring(0, marker.start)).trim();
    final md5Suffix =
        marker == null ? null : trimmed.substring(marker.end).trim();
    return (url: rawUrl, expectedMd5: md5Suffix);
  }

  /// True when [site] is an eligible `type: 3` `csp_*` spider carrying a valid
  /// HTTP(S) `.jar` `pluginReference` and is not in the blocked/sentinel set.
  static bool canInspectJarSite(CmsSite site) {
    if (site.type != 3 || site.isExtTooLarge) return false;
    final rawApi = site.api.trim();
    if (!_validSpiderApiPattern.hasMatch(rawApi)) return false;
    final lowerApi = rawApi.toLowerCase();
    if (_blockedJarApiPattern.hasMatch(lowerApi)) return false;
    if (site.ext.trim().isEmpty && _emptyExtExcludedPattern.hasMatch(lowerApi)) {
      return false;
    }
    final parsed = parseJarReference(site.pluginReference);
    if (parsed.url.isEmpty) return false;
    final uri = Uri.tryParse(parsed.url);
    if (uri == null ||
        !const {'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty) {
      return false;
    }
    return true;
  }

  static String _cacheKey(String jarUrl, String spiderApi) =>
      '${jarUrl.trim()}|${spiderApi.trim().toLowerCase()}';

  static JarInspectionResult? getCached(String jarUrl, String spiderApi) {
    final key = _cacheKey(jarUrl, spiderApi);
    final hit = _resultCache.remove(key);
    if (hit != null) {
      _resultCache[key] = hit; // Refresh LRU order.
    }
    return hit;
  }

  static void _putCache(
    String jarUrl,
    String spiderApi,
    JarInspectionResult result,
  ) {
    if (jarUrl.trim().isEmpty) return;
    final key = _cacheKey(jarUrl, spiderApi);
    _resultCache.remove(key);
    if (_resultCache.length >= maxCacheEntries) {
      _resultCache.remove(_resultCache.keys.first);
    }
    _resultCache[key] = result;
  }

  @visibleForTesting
  static void clearCache() {
    _resultCache.clear();
    _archiveCache.clear();
  }

  /// Validates optional `;md5;` digest against [jarBytes], throwing
  /// [FormatException] on mismatch or malformed digest.
  static void verifyOptionalMd5(Uint8List jarBytes, String? expectedMd5) {
    if (expectedMd5 == null) return;
    if (!RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(expectedMd5)) {
      throw const FormatException('插件摘要格式无效，请检查订阅中的完整地址');
    }
    if (md5.convert(jarBytes).toString() != expectedMd5.toLowerCase()) {
      throw const FormatException('插件摘要校验失败，请刷新原订阅后重试');
    }
  }

  /// Safely inspects `.jar` bytes in pure Dart (read-only ZIP + DEX string pool
  /// & asset inspection) for the spider declared by [spiderApi] (e.g.
  /// `csp_CustomCinema` or `csp_CustomRule`).
  static JarInspectionResult inspectJarBytes(
    Uint8List jarBytes, {
    required String spiderApi,
    String jarUrl = '',
  }) {
    if (jarUrl.isNotEmpty) {
      final cached = getCached(jarUrl, spiderApi);
      if (cached != null) return cached;
    }
    if (jarBytes.isEmpty || jarBytes.length > maxJarBytes) {
      throw const FormatException('插件包为空或超过 16 MB');
    }
    final rawClassName = spiderApi
        .trim()
        .replaceFirst(RegExp(r'^csp_', caseSensitive: false), '');
    if (rawClassName.isEmpty) return JarInspectionResult.empty;

    final jarDigest = sha256.convert(jarBytes).toString();
    var parsedArchive = _archiveCache.remove(jarDigest);
    if (parsedArchive == null) {
      parsedArchive = _parseJarArchive(jarBytes);
      if (_archiveCache.length >= maxDexCacheEntries) {
        _archiveCache.remove(_archiveCache.keys.first);
      }
    }
    _archiveCache[jarDigest] = parsedArchive;

    final stemName = _stripSpiderSuffixes(rawClassName);
    final candidateNames = <String>{
      rawClassName.toLowerCase(),
      if (stemName.isNotEmpty) stemName.toLowerCase(),
    };

    // 1. Scan embedded ZIP assets (JSON rules / DRPY JS rules).
    final assetResult = _inspectAssets(
      parsedArchive.assets,
      candidateNames,
      rawClassName,
    );
    if (assetResult != null && assetResult.hasActionablePayload) {
      _putCache(jarUrl, spiderApi, assetResult);
      return assetResult;
    }

    // 2. Scan parsed DEX images (classes.dex, classes2.dex, ...).
    final dexResult = _inspectDexFiles(
      parsedArchive.dexFiles,
      candidateNames,
      rawClassName,
    );
    _putCache(jarUrl, spiderApi, dexResult);
    return dexResult;
  }

  static String _stripSpiderSuffixes(String name) {
    var s = name.trim();
    var prev = '';
    while (prev != s) {
      prev = s;
      s = s.replaceFirst(RegExp(r'(?:Guard|Spider)$', caseSensitive: false), '');
    }
    return s;
  }

  static _ParsedJarArchive _parseJarArchive(Uint8List jarBytes) {
    // Some community TVBox JARs prepend a small fake PNG/JPEG header before the
    // ZIP payload; locate the local file header magic `PK\x03\x04` if needed.
    Uint8List zipSlice = jarBytes;
    if (jarBytes.length >= 4 &&
        !(jarBytes[0] == 0x50 &&
            jarBytes[1] == 0x4B &&
            jarBytes[2] == 0x03 &&
            jarBytes[3] == 0x04)) {
      var pkOffset = -1;
      final limit = jarBytes.length - 4 < 256 * 1024
          ? jarBytes.length - 4
          : 256 * 1024;
      for (var i = 1; i <= limit; i++) {
        if (jarBytes[i] == 0x50 &&
            jarBytes[i + 1] == 0x4B &&
            jarBytes[i + 2] == 0x03 &&
            jarBytes[i + 3] == 0x04) {
          pkOffset = i;
          break;
        }
      }
      if (pkOffset > 0) {
        zipSlice = Uint8List.sublistView(jarBytes, pkOffset);
      }
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipSlice);
    } catch (_) {
      return const _ParsedJarArchive(assets: {}, dexFiles: []);
    }

    if (archive.files.length > maxZipEntries) {
      throw const FormatException('插件包条目数超过安全上限');
    }

    var unpackedTotal = 0;
    final assets = <String, String>{};
    final dexFiles = <_DexImage>[];

    for (final entry in archive.files) {
      if (!entry.isFile) continue;
      final declaredSize = entry.size;
      if (declaredSize < 0) {
        throw const FormatException('插件包包含无效文件长度');
      }
      unpackedTotal += declaredSize;
      if (unpackedTotal > maxUnpackedBytes) {
        throw const FormatException('插件包解压体积超过 32 MB 安全上限');
      }
      final normalizedPath = entry.name.replaceAll('\\', '/');
      final lowerPath = normalizedPath.toLowerCase();

      if (RegExp(r'^classes\d*\.dex$').hasMatch(lowerPath)) {
        final dexBytes = entry.content;
        if (dexBytes.length > maxUnpackedBytes) {
          throw const FormatException('DEX 文件体积超过安全上限');
        }
        final parsed = _DexImage.tryParse(dexBytes);
        if (parsed != null) dexFiles.add(parsed);
        continue;
      }

      if ((lowerPath.startsWith('assets/') ||
              lowerPath.startsWith('res/') ||
              !lowerPath.contains('/')) &&
          RegExp(r'\.(?:json|m?js|txt)$').hasMatch(lowerPath) &&
          declaredSize <= 2 * 1024 * 1024) {
        try {
          final bytes = entry.content;
          if (bytes.length <= 2 * 1024 * 1024) {
            assets[normalizedPath] = utf8.decode(bytes, allowMalformed: true);
          }
        } catch (_) {}
      }
    }

    return _ParsedJarArchive(assets: assets, dexFiles: dexFiles);
  }

  static JarInspectionResult? _inspectAssets(
    Map<String, String> assets,
    Set<String> candidateNames,
    String rawClassName,
  ) {
    if (assets.isEmpty) return null;
    for (final entry in assets.entries) {
      final path = entry.key;
      final fileName = path.split('/').last;
      final dotIdx = fileName.lastIndexOf('.');
      final baseName =
          (dotIdx > 0 ? fileName.substring(0, dotIdx) : fileName).toLowerCase();
      final strippedBase = _stripSpiderSuffixes(baseName).toLowerCase();
      if (!candidateNames.contains(baseName) &&
          !candidateNames.contains(strippedBase)) {
        continue;
      }
      final text = entry.value.trim();
      if (text.isEmpty) continue;
      if (path.toLowerCase().endsWith('.js') ||
          path.toLowerCase().endsWith('.mjs')) {
        if (CmsParser.looksLikeDrpyRule(text)) {
          return JarInspectionResult(
            kind: JarSpiderKind.drpyRule,
            spiderClassName: rawClassName,
            embeddedRule: text,
          );
        }
      }
      final parsedMap = _tryParseRuleJson(text);
      if (parsedMap != null) {
        final ruleKind = _classifyRuleMap(parsedMap);
        if (ruleKind.isNotEmpty) {
          return JarInspectionResult(
            kind: JarSpiderKind.ruleJson,
            spiderClassName: rawClassName,
            embeddedRule: text,
            ruleMap: parsedMap,
            detectedRuleKind: ruleKind,
          );
        }
      }
    }
    return null;
  }

  static JarInspectionResult _inspectDexFiles(
    List<_DexImage> dexFiles,
    Set<String> candidateNames,
    String rawClassName,
  ) {
    if (dexFiles.isEmpty) return JarInspectionResult.empty;

    final collectedStrings = <String>[];
    final seenStrings = <String>{};
    var isNetdiskHint = _nameHintsNetdisk(rawClassName);
    var isAppApiHint = _nameHintsAppApi(rawClassName);
    var matchedAnyClass = false;

    for (final dex in dexFiles) {
      final matchedDefs = dex.findSpiderClasses(candidateNames);
      if (matchedDefs.isEmpty) continue;
      matchedAnyClass = true;
      for (final def in matchedDefs) {
        final superDesc = dex.typeDescriptor(def.superclassIdx) ?? '';
        if (_nameHintsNetdisk(superDesc)) isNetdiskHint = true;
        if (_nameHintsAppApi(superDesc)) isAppApiHint = true;
        for (final s in dex.extractClassStrings(def)) {
          if (seenStrings.add(s)) collectedStrings.add(s);
        }
      }
      // If a thin subclass has no URLs/rules directly, also inspect its direct
      // catvod spider superclass (e.g. `Lcom/github/catvod/spider/Base...;`).
      if (collectedStrings.every((s) => !_looksInterestingString(s))) {
        for (final def in matchedDefs) {
          final superDesc = dex.typeDescriptor(def.superclassIdx) ?? '';
          if (superDesc.startsWith('Lcom/github/catvod/spider/') &&
              !superDesc.endsWith('/Spider;')) {
            final superDef = dex.findClassByDescriptor(superDesc);
            if (superDef != null) {
              for (final s in dex.extractClassStrings(superDef)) {
                if (seenStrings.add(s)) collectedStrings.add(s);
              }
            }
          }
        }
      }
    }

    if (!matchedAnyClass || collectedStrings.isEmpty) {
      return JarInspectionResult.empty;
    }

    // 1. Check for embedded DRPY JS rule or JSON rule (direct or Base64).
    final extractedUrls = <String>[];
    final seenUrls = <String>{};

    void absorbCandidateString(String raw, {bool allowBase64 = true}) {
      final s = raw.trim();
      if (s.isEmpty) return;
      final lower = s.toLowerCase();
      if (lower.contains('api.php/app') ||
          lower.contains('api.php/v1.vod') ||
          lower.contains('xgapp.php') ||
          lower.contains('getappapi')) {
        isAppApiHint = true;
      }
      if (lower.contains('pan.quark.cn') ||
          lower.contains('drive.uc.cn') ||
          lower.contains('pan.baidu.com') ||
          lower.contains('alipan.com') ||
          lower.contains('aliyundrive.com') ||
          lower.contains('cloud-drive')) {
        isNetdiskHint = true;
      }
      for (final url in _extractCandidateUrls(s)) {
        if (seenUrls.add(url)) extractedUrls.add(url);
      }
      if (allowBase64 &&
          s.length >= 16 &&
          s.length <= 8192 &&
          !s.startsWith('http://') &&
          !s.startsWith('https://') &&
          !s.startsWith('{') &&
          RegExp(r'^[A-Za-z0-9+/_-]+={0,2}$').hasMatch(s)) {
        try {
          var b64 = s.replaceAll('-', '+').replaceAll('_', '/');
          while (b64.length % 4 != 0) {
            b64 += '=';
          }
          final decoded =
              utf8.decode(base64Decode(b64), allowMalformed: true).trim();
          if (decoded.startsWith('http://') ||
              decoded.startsWith('https://') ||
              decoded.startsWith('{')) {
            absorbCandidateString(decoded, allowBase64: false);
          }
        } catch (_) {}
      }
    }

    for (final raw in collectedStrings) {
      final s = raw.trim();
      if (s.length >= 20 && CmsParser.looksLikeDrpyRule(s)) {
        return JarInspectionResult(
          kind: JarSpiderKind.drpyRule,
          spiderClassName: rawClassName,
          embeddedRule: s,
          isNetdiskHint: isNetdiskHint,
          isAppApiHint: isAppApiHint,
        );
      }
      final parsedMap = _tryParseRuleJson(s);
      if (parsedMap != null) {
        final ruleKind = _classifyRuleMap(parsedMap);
        if (ruleKind.isNotEmpty) {
          return JarInspectionResult(
            kind: JarSpiderKind.ruleJson,
            spiderClassName: rawClassName,
            embeddedRule: s,
            ruleMap: parsedMap,
            detectedRuleKind: ruleKind,
            isNetdiskHint: isNetdiskHint,
            isAppApiHint: isAppApiHint || ruleKind == 'app',
          );
        }
      }
      absorbCandidateString(s);
    }

    if (extractedUrls.isNotEmpty) {
      // Rank API / homepage URLs ahead of secondary deep links.
      extractedUrls.sort((a, b) => _rankUrl(b).compareTo(_rankUrl(a)));
      final primary = extractedUrls.first.toLowerCase();
      if (primary.contains('/api.php/app') ||
          primary.contains('/api.php/v1.vod') ||
          primary.contains('/xgapp.php') ||
          primary.contains('/getappapi') ||
          primary.contains('/provide/vod')) {
        isAppApiHint = true;
      }
      return JarInspectionResult(
        kind: JarSpiderKind.httpOrigin,
        spiderClassName: rawClassName,
        extractedUrls: extractedUrls.take(8).toList(growable: false),
        isNetdiskHint: isNetdiskHint,
        isAppApiHint: isAppApiHint,
      );
    }

    return JarInspectionResult.empty;
  }

  static bool _looksInterestingString(String s) {
    final lower = s.toLowerCase();
    return lower.contains('http://') ||
        lower.contains('https://') ||
        lower.contains('var rule') ||
        lower.contains('分类url') ||
        lower.contains('主页url') ||
        lower.contains('cateurl');
  }

  static bool _nameHintsNetdisk(String name) {
    final lower = name.toLowerCase();
    return RegExp(
      r'(?:wogg|wanou|muou|labi|duoduo|zhizhen|ouge|shandian|huban|xiaomi|erxiao|tudou|pan|cloud|quark|baidu|ali|115|xunlei|tianyi|guangya|pikpak|netdisk|4k)',
    ).hasMatch(lower);
  }

  static bool _nameHintsAppApi(String name) {
    final lower = name.toLowerCase();
    return RegExp(
      r'(?:^|[/_.])(?:app[a-z0-9_]*|hxq|maccms|cms|vod)(?:$|;)',
    ).hasMatch(lower);
  }

  static Map<String, dynamic>? _tryParseRuleJson(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('{') || trimmed.length < 12) return null;
    try {
      final decoded = jsonDecode(CmsParser.stripJsonComments(trimmed));
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {}
    return null;
  }

  static String _classifyRuleMap(Map<String, dynamic> map) {
    if (map.containsKey('分类url') ||
        map.containsKey('数组') ||
        map.containsKey('播放数组') ||
        map.containsKey('主页url')) {
      return 'xbpq';
    }
    if (map.containsKey('分类链接') ||
        map.containsKey('列表数组规则') ||
        map.containsKey('分类列表数组规则') ||
        map.containsKey('首页推荐链接') ||
        map.containsKey('首页片单列表数组规则')) {
      return 'xyq';
    }
    if (map.containsKey('cateUrl') ||
        map.containsKey('homeVodNode') ||
        map.containsKey('dtUrl') ||
        map.containsKey('homeUrl')) {
      return 'xpath';
    }
    if (map.containsKey('dataKey') || map.containsKey('dataIv')) {
      return 'app';
    }
    return '';
  }

  static List<String> _extractCandidateUrls(String text) {
    final out = <String>[];
    final matches = RegExp(
      r'''https?://[^\s"'<>`|\\{}^\[\]]+''',
      caseSensitive: false,
    ).allMatches(text);
    for (final m in matches) {
      var candidate = m.group(0)!.trim();
      candidate = candidate.replaceFirst(RegExp(r'[.,;)\]]+$'), '');
      final uri = Uri.tryParse(candidate);
      if (uri == null ||
          !const {'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        continue;
      }
      if (_isBoilerplateOrAssetUrl(uri)) continue;
      out.add(uri.removeFragment().toString());
    }
    return out;
  }

  static bool _isBoilerplateOrAssetUrl(Uri uri) {
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    // Skip XML/Android/browser/standard SDK boilerplate domains without
    // embedding third-party URLs.
    if (host == 'schemas.android.com' ||
        host == 'www.w3.org' ||
        host == 'w3.org' ||
        host == 'apache.org' ||
        host == 'www.apache.org' ||
        host == 'xml.org' ||
        host == 'purl.org' ||
        host == 'opensource.org' ||
        host == 'developer.mozilla.org' ||
        host == '0.0.0.0' ||
        host.endsWith('.w3.org') ||
        host.endsWith('.android.com') ||
        host.endsWith('.apache.org') ||
        host.endsWith('.googleapis.com') ||
        host.endsWith('.mozilla.org')) {
      return true;
    }
    // Skip cloud-drive share link hosts (not site origins).
    if (host == 'pan.quark.cn' ||
        host == 'drive.uc.cn' ||
        host == 'pan.baidu.com' ||
        host == 'www.alipan.com' ||
        host == 'www.aliyundrive.com') {
      return true;
    }
    // Skip static image/font/style/binary assets and templates with placeholders.
    if (RegExp(
      r'\.(?:png|jpe?g|gif|webp|svg|ico|css|woff2?|ttf|otf|apk|jar|zip|rar|pdf)$',
    ).hasMatch(path)) {
      return true;
    }
    if (uri.toString().contains('%s') || uri.toString().contains('{')) {
      return true;
    }
    return false;
  }

  static int _rankUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return 0;
    final lower = url.toLowerCase();
    var score = 0;
    if (lower.contains('/api.php/provide/vod') ||
        lower.contains('/api.php/app') ||
        lower.contains('/api.php/v1.vod') ||
        lower.contains('/xgapp.php') ||
        lower.contains('/getappapi')) {
      score += 50;
    }
    if (uri.path.isEmpty || uri.path == '/') score += 30;
    if (uri.query.isEmpty) score += 10;
    if (lower.endsWith('.json')) score += 20;
    return score;
  }
}

class _ParsedJarArchive {
  final Map<String, String> assets;
  final List<_DexImage> dexFiles;
  const _ParsedJarArchive({required this.assets, required this.dexFiles});
}

class _DexClassDef {
  final String descriptor;
  final int superclassIdx;
  final int classDataOff;
  final int staticValuesOff;
  const _DexClassDef({
    required this.descriptor,
    required this.superclassIdx,
    required this.classDataOff,
    required this.staticValuesOff,
  });
}

/// Pure-Dart read-only Dalvik Executable (`classes.dex`) structural reader.
class _DexImage {
  final Uint8List bytes;
  final ByteData view;
  final int stringIdsSize;
  final int stringIdsOff;
  final int typeIdsSize;
  final int typeIdsOff;
  final int classDefsSize;
  final int classDefsOff;

  final Map<int, String> _stringCache = {};
  List<_DexClassDef>? _classesCache;

  _DexImage._({
    required this.bytes,
    required this.view,
    required this.stringIdsSize,
    required this.stringIdsOff,
    required this.typeIdsSize,
    required this.typeIdsOff,
    required this.classDefsSize,
    required this.classDefsOff,
  });

  static _DexImage? tryParse(Uint8List bytes) {
    if (bytes.length < 0x70) return null;
    // Verify DEX magic `dex\n035\0` .. `dex\n041\0`.
    if (bytes[0] != 0x64 ||
        bytes[1] != 0x65 ||
        bytes[2] != 0x78 ||
        bytes[3] != 0x0A ||
        bytes[4] != 0x30 ||
        bytes[7] != 0x00) {
      return null;
    }
    final view = ByteData.sublistView(bytes);
    final headerSize = view.getUint32(0x24, Endian.little);
    final endianTag = view.getUint32(0x28, Endian.little);
    if (headerSize != 0x70 || endianTag != 0x12345678) return null;

    final stringIdsSize = view.getUint32(0x38, Endian.little);
    final stringIdsOff = view.getUint32(0x3C, Endian.little);
    final typeIdsSize = view.getUint32(0x40, Endian.little);
    final typeIdsOff = view.getUint32(0x44, Endian.little);
    final classDefsSize = view.getUint32(0x60, Endian.little);
    final classDefsOff = view.getUint32(0x64, Endian.little);

    if (stringIdsSize > JarDexInspector._maxStringIds ||
        typeIdsSize > JarDexInspector._maxTypeIds ||
        classDefsSize > JarDexInspector._maxClassDefs) {
      return null;
    }
    if (stringIdsSize > 0 &&
        (stringIdsOff < 0x70 ||
            stringIdsOff + stringIdsSize * 4 > bytes.length)) {
      return null;
    }
    if (typeIdsSize > 0 &&
        (typeIdsOff < 0x70 || typeIdsOff + typeIdsSize * 4 > bytes.length)) {
      return null;
    }
    if (classDefsSize > 0 &&
        (classDefsOff < 0x70 ||
            classDefsOff + classDefsSize * 32 > bytes.length)) {
      return null;
    }

    return _DexImage._(
      bytes: bytes,
      view: view,
      stringIdsSize: stringIdsSize,
      stringIdsOff: stringIdsOff,
      typeIdsSize: typeIdsSize,
      typeIdsOff: typeIdsOff,
      classDefsSize: classDefsSize,
      classDefsOff: classDefsOff,
    );
  }

  String? stringAt(int index) {
    if (index < 0 || index >= stringIdsSize) return null;
    final cached = _stringCache[index];
    if (cached != null) return cached;
    final dataOff = view.getUint32(stringIdsOff + index * 4, Endian.little);
    if (dataOff <= 0 || dataOff >= bytes.length) return null;
    final (_, start) = _readUleb128(dataOff);
    if (start < 0 || start >= bytes.length) return null;
    var end = start;
    final limit = start + JarDexInspector._maxSingleStringBytes < bytes.length
        ? start + JarDexInspector._maxSingleStringBytes
        : bytes.length;
    while (end < limit && bytes[end] != 0) {
      end++;
    }
    final decoded = utf8.decode(
      Uint8List.sublistView(bytes, start, end),
      allowMalformed: true,
    );
    _stringCache[index] = decoded;
    return decoded;
  }

  String? typeDescriptor(int typeIdx) {
    if (typeIdx < 0 || typeIdx >= typeIdsSize) return null;
    final descIdx = view.getUint32(typeIdsOff + typeIdx * 4, Endian.little);
    return stringAt(descIdx);
  }

  List<_DexClassDef> get _classes {
    final existing = _classesCache;
    if (existing != null) return existing;
    final list = <_DexClassDef>[];
    for (var i = 0; i < classDefsSize; i++) {
      final base = classDefsOff + i * 32;
      final classIdx = view.getUint32(base, Endian.little);
      final desc = typeDescriptor(classIdx);
      if (desc == null || desc.isEmpty) continue;
      list.add(
        _DexClassDef(
          descriptor: desc,
          superclassIdx: view.getUint32(base + 8, Endian.little),
          classDataOff: view.getUint32(base + 24, Endian.little),
          staticValuesOff: view.getUint32(base + 28, Endian.little),
        ),
      );
    }
    _classesCache = list;
    return list;
  }

  _DexClassDef? findClassByDescriptor(String descriptor) {
    for (final c in _classes) {
      if (c.descriptor == descriptor) return c;
    }
    return null;
  }

  List<_DexClassDef> findSpiderClasses(Set<String> candidateNamesLower) {
    final exactSpider = <_DexClassDef>[];
    final innerSpider = <_DexClassDef>[];
    final fallbackAnyPackage = <_DexClassDef>[];

    for (final def in _classes) {
      final desc = def.descriptor;
      if (!desc.startsWith('L') || !desc.endsWith(';')) continue;
      final slash = desc.lastIndexOf('/');
      final simple = desc
          .substring(slash >= 0 ? slash + 1 : 1, desc.length - 1)
          .toLowerCase();
      final isCatvodSpiderPkg =
          desc.toLowerCase().contains('/catvod/spider/') ||
              desc.toLowerCase().contains('/spider/');
      if (candidateNamesLower.contains(simple)) {
        if (isCatvodSpiderPkg) {
          exactSpider.add(def);
        } else {
          fallbackAnyPackage.add(def);
        }
      } else {
        final dollar = simple.indexOf(r'$');
        if (dollar > 0 &&
            candidateNamesLower.contains(simple.substring(0, dollar))) {
          if (isCatvodSpiderPkg) {
            innerSpider.add(def);
          }
        }
      }
    }
    if (exactSpider.isNotEmpty) return [...exactSpider, ...innerSpider];
    if (innerSpider.isNotEmpty) return innerSpider;
    return fallbackAnyPackage;
  }

  List<String> extractClassStrings(_DexClassDef def) {
    final results = <String>[];
    final seen = <String>{};
    void addIdx(int idx) {
      final s = stringAt(idx);
      if (s != null && s.isNotEmpty && seen.add(s)) {
        results.add(s);
      }
    }

    if (def.staticValuesOff > 0 && def.staticValuesOff < bytes.length) {
      _readEncodedArrayStrings(def.staticValuesOff, addIdx, 0);
    }
    if (def.classDataOff > 0 && def.classDataOff < bytes.length) {
      _readClassMethodConstStrings(def.classDataOff, addIdx);
    }
    return results;
  }

  (int value, int nextOffset) _readUleb128(int offset) {
    var result = 0;
    var shift = 0;
    var pos = offset;
    for (var i = 0; i < 5 && pos < bytes.length; i++) {
      final b = bytes[pos++];
      result |= (b & 0x7F) << shift;
      if ((b & 0x80) == 0) return (result, pos);
      shift += 7;
    }
    return (-1, bytes.length);
  }

  int _readEncodedArrayStrings(
    int offset,
    void Function(int stringIdx) onString,
    int depth,
  ) {
    if (depth > 4 || offset < 0 || offset >= bytes.length) return bytes.length;
    final (size, start) = _readUleb128(offset);
    if (size < 0 || size > 4096) return bytes.length;
    var pos = start;
    for (var i = 0; i < size && pos < bytes.length; i++) {
      pos = _readEncodedValue(pos, onString, depth);
    }
    return pos;
  }

  int _readEncodedValue(
    int offset,
    void Function(int stringIdx) onString,
    int depth,
  ) {
    if (offset < 0 || offset >= bytes.length) return bytes.length;
    final header = bytes[offset++];
    final valueType = header & 0x1F;
    final valueArg = (header >> 5) & 0x07;
    switch (valueType) {
      case 0x00: // VALUE_BYTE
        return offset + 1;
      case 0x02: // SHORT
      case 0x03: // CHAR
      case 0x04: // INT
      case 0x06: // LONG
      case 0x10: // FLOAT
      case 0x11: // DOUBLE
      case 0x15: // METHOD_TYPE
      case 0x16: // METHOD_HANDLE
      case 0x18: // TYPE
      case 0x19: // FIELD
      case 0x1A: // METHOD
      case 0x1B: // ENUM
        return offset + valueArg + 1;
      case 0x17: // VALUE_STRING
        final count = valueArg + 1;
        if (count <= 4 && offset + count <= bytes.length) {
          var idx = 0;
          for (var b = 0; b < count; b++) {
            idx |= bytes[offset + b] << (8 * b);
          }
          onString(idx);
        }
        return offset + count;
      case 0x1C: // VALUE_ARRAY
        return _readEncodedArrayStrings(offset, onString, depth + 1);
      case 0x1D: // VALUE_ANNOTATION
        if (depth > 4) return bytes.length;
        final (_, afterType) = _readUleb128(offset);
        final (count, start) = _readUleb128(afterType);
        if (count < 0 || count > 256) return bytes.length;
        var pos = start;
        for (var i = 0; i < count && pos < bytes.length; i++) {
          final (_, afterName) = _readUleb128(pos);
          pos = _readEncodedValue(afterName, onString, depth + 1);
        }
        return pos;
      case 0x1E: // VALUE_NULL
      case 0x1F: // VALUE_BOOLEAN
        return offset;
      default:
        return bytes.length;
    }
  }

  void _readClassMethodConstStrings(
    int classDataOff,
    void Function(int stringIdx) onString,
  ) {
    final (staticFieldsSize, p1) = _readUleb128(classDataOff);
    final (instanceFieldsSize, p2) = _readUleb128(p1);
    final (directMethodsSize, p3) = _readUleb128(p2);
    final (virtualMethodsSize, p4) = _readUleb128(p3);
    if (staticFieldsSize < 0 ||
        instanceFieldsSize < 0 ||
        directMethodsSize < 0 ||
        virtualMethodsSize < 0 ||
        staticFieldsSize + instanceFieldsSize > 4096 ||
        directMethodsSize + virtualMethodsSize > 4096) {
      return;
    }
    var pos = p4;
    final totalFields = staticFieldsSize + instanceFieldsSize;
    for (var i = 0; i < totalFields && pos < bytes.length; i++) {
      final (_, a) = _readUleb128(pos);
      final (_, b) = _readUleb128(a);
      pos = b;
    }
    final totalMethods = directMethodsSize + virtualMethodsSize;
    for (var i = 0; i < totalMethods && pos < bytes.length; i++) {
      final (_, a) = _readUleb128(pos);
      final (_, b) = _readUleb128(a);
      final (codeOff, c) = _readUleb128(b);
      pos = c;
      if (codeOff > 0 && codeOff + 16 <= bytes.length) {
        _scanCodeItemConstStrings(codeOff, onString);
      }
    }
  }

  void _scanCodeItemConstStrings(
    int codeOff,
    void Function(int stringIdx) onString,
  ) {
    final insnsSize = view.getUint32(codeOff + 12, Endian.little);
    final insnsStart = codeOff + 16;
    if (insnsSize == 0 ||
        insnsSize > 65536 ||
        insnsStart + insnsSize * 2 > bytes.length) {
      return;
    }
    int unitAt(int pc) => view.getUint16(insnsStart + pc * 2, Endian.little);

    var pc = 0;
    while (pc < insnsSize) {
      final unit = unitAt(pc);
      final opcode = unit & 0xFF;

      // Handle Dalvik pseudo-instruction data payloads (embedded after code).
      if (opcode == 0x00 && unit != 0x0000) {
        if (unit == 0x0100 && pc + 1 < insnsSize) {
          // packed-switch-payload: 4 + size * 2 units
          final size = unitAt(pc + 1);
          pc += 4 + size * 2;
          continue;
        }
        if (unit == 0x0200 && pc + 1 < insnsSize) {
          // sparse-switch-payload: 2 + size * 4 units
          final size = unitAt(pc + 1);
          pc += 2 + size * 4;
          continue;
        }
        if (unit == 0x0300 && pc + 3 < insnsSize) {
          // fill-array-data-payload: 4 + ceil((size * width) / 2) units
          final width = unitAt(pc + 1);
          final size = unitAt(pc + 2) | (unitAt(pc + 3) << 16);
          if (width == 0 || size < 0 || size > 1000000) break;
          pc += 4 + ((size * width + 1) ~/ 2);
          continue;
        }
      }

      if (opcode == 0x1A && pc + 1 < insnsSize) {
        // const-string vAA, string@BBBB
        onString(unitAt(pc + 1));
      } else if (opcode == 0x1B && pc + 2 < insnsSize) {
        // const-string/jumbo vAA, string@BBBBBBBB
        final idx = unitAt(pc + 1) | (unitAt(pc + 2) << 16);
        onString(idx);
      }

      final width = _dalvikOpcodeUnits[opcode];
      pc += width > 0 ? width : 1;
    }
  }

  /// Standard Dalvik bytecode instruction width in 16-bit code units (opcodes 0x00..0xFF).
  static const List<int> _dalvikOpcodeUnits = <int>[
    // 0x00..0x0F
    1, 1, 2, 3, 1, 2, 3, 1, 2, 3, 1, 1, 1, 1, 1, 1,
    // 0x10..0x1F
    1, 1, 1, 2, 3, 2, 2, 3, 5, 2, 2, 3, 2, 1, 1, 2,
    // 0x20..0x2F
    2, 1, 2, 2, 3, 3, 3, 1, 1, 2, 3, 3, 3, 2, 2, 2,
    // 0x30..0x3F
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1,
    // 0x40..0x4F
    1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    // 0x50..0x5F
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    // 0x60..0x6F
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 3,
    // 0x70..0x7F
    3, 3, 3, 1, 3, 3, 3, 3, 3, 1, 1, 1, 1, 1, 1, 1,
    // 0x80..0x8F
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    // 0x90..0x9F
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    // 0xA0..0xAF
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    // 0xB0..0xBF
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    // 0xC0..0xCF
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    // 0xD0..0xDF
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    // 0xE0..0xEF
    2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    // 0xF0..0xFF
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 4, 4, 3, 3, 2, 2,
  ];
}
