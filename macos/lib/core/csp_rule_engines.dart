import 'dart:convert';
import 'dart:typed_data';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'cms_parser.dart';
import 'csp_bridge.dart';
import 'models.dart';
import 'wogg_netdisk_adapter.dart';

/// Declarative data-only rule engine for TVBox `csp_XBPQ`, `csp_XYQ`/`csp_XYQHiker`,
/// `csp_XP`/`csp_XPath*`, `csp_App*` (`AppYsV2`/`AppV2`/`AppGet`/`AppRJ`/`AppQi`/
/// `AppFox`/`AppShark`/`AppTT`/`Hxq`/etc.), jar-less `csp_T4`, configured
/// `csp_Alist`/`csp_WebDAV`, and adaptive HTTP `csp_*` sources without needing any external `.jar`.
class CspRuleEngines {
  static const String _desktopUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
  static const String _mobileUa =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 '
      '(KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';

  static final Map<String, Map<String, dynamic>> _ruleCache = {};
  static final Map<String, String> _appProtocolCache = {};
  static final Map<String, String> _adaptiveModeCache = {};

  static final RegExp _blockedRuleApiPattern = RegExp(
    r'^csp_(?:sixv|p2p|magnet|thunderbt|xunleibt|music(?:guard|spider)?$|wexaiyueyue|ainewguanying|ainewlibvio|soaipansoo|aipan1me|aidj|manjuai|duanjuai|book|maiduidui|sportai|sssp|fakeai115|local|unknown|unported|testpending|customandroid|wogg(?:guard|spider)?$|s_zps(?:guard|spider)?$|ucss(?:guard|spider)?$|bpanso(?:guard|spider)?$)',
    caseSensitive: false,
  );

  static String _stripApiSuffixes(String rawApi) {
    var s = rawApi.trim().toLowerCase();
    var prev = '';
    while (prev != s) {
      prev = s;
      s = s.replaceFirst(RegExp(r'(?:guard|spider)$'), '');
    }
    return s;
  }

  static bool isXbpqSite(CmsSite site) {
    if (site.type != 3 && site.type != 4) return false;
    final stem = _stripApiSuffixes(site.api);
    return RegExp(r'^csp_xbpq(?:v?\d+)?$').hasMatch(stem);
  }

  static bool isXyqSite(CmsSite site) {
    if (site.type != 3 && site.type != 4) return false;
    final stem = _stripApiSuffixes(site.api);
    return RegExp(r'^csp_xyq(?:hiker)?(?:v?\d+)?$').hasMatch(stem);
  }

  static bool isXpathSite(CmsSite site) {
    if (site.type != 3 && site.type != 4) return false;
    final stem = _stripApiSuffixes(site.api);
    return RegExp(r'^csp_(?:xp|xpath(?:filter|mac|macfilter)?)(?:v?\d+)?$')
        .hasMatch(stem);
  }

  static bool isAppApiSite(CmsSite site) {
    if (site.type != 3 && site.type != 4) return false;
    final lowerApi = site.api.trim().toLowerCase();
    if (_blockedRuleApiPattern.hasMatch(lowerApi)) return false;
    final stem = _stripApiSuffixes(lowerApi);
    return RegExp(
      r'^csp_(?:app[a-z0-9_]*|hxq[a-z0-9_]*|market[a-z0-9_]*|cms[a-z0-9_]*|maccms[a-z0-9_]*|vod[a-z0-9_]*|apple[a-z0-9_]*)$',
    ).hasMatch(stem);
  }

  static bool isT4RuleSite(CmsSite site) {
    if (site.type != 3 && site.type != 4) return false;
    final stem = _stripApiSuffixes(site.api);
    return RegExp(r'^csp_t4(?:v?\d+)?$').hasMatch(stem);
  }

  static bool isWebDavOrAlistSite(CmsSite site) {
    if (site.type != 3 && site.type != 4) return false;
    final stem = _stripApiSuffixes(site.api);
    return RegExp(r'^csp_(?:alist|webdav)(?:v?\d+)?$').hasMatch(stem);
  }

  static bool isHtmlVodFallbackSite(CmsSite site) {
    if (site.type != 3 || site.pluginReference.trim().isNotEmpty) return false;
    final lowerApi = site.api.trim().toLowerCase();
    if (_blockedRuleApiPattern.hasMatch(lowerApi)) return false;
    final stem = _stripApiSuffixes(lowerApi);
    return RegExp(
      r'^csp_(?:libvio|libo|newcz|czzy|czspp|cz01|changzhang|dm84|auete|bttwoo|bite|fy|fengyun|guazi|wencai|nuomi|nmys|haimian|jpys|jpj|jianpian|nmyswv|hmys|jumitv|rebo|juxiafan|duboku|ikanbot|hanxiaoquan|bobo|modu|qimiao|haokan|wexai[a-z0-9_]+|ainew(?:ikanbot|yiys))$',
    ).hasMatch(stem);
  }

  static Map<String, dynamic>? _tryDecodeJsonExtObject(String rawExt) {
    final trimmed = rawExt.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('{')) {
      try {
        return parseLenientJsonObject(trimmed);
      } catch (_) {
        return null;
      }
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      final compact = trimmed.replaceAll(RegExp(r'\s+'), '');
      if (compact.length >= 16 &&
          RegExp(r'^[A-Za-z0-9+/_-]+={0,2}$').hasMatch(compact)) {
        var b64 = compact.replaceAll('-', '+').replaceAll('_', '/');
        while (b64.length % 4 != 0) {
          b64 += '=';
        }
        try {
          final decoded =
              utf8.decode(base64Decode(b64), allowMalformed: true).trim();
          if (decoded.startsWith('{')) {
            return parseLenientJsonObject(decoded);
          }
        } catch (_) {}
      }
    }
    return null;
  }

  static String? _detectRuleKindFromMap(
    Map<String, dynamic> map, {
    String rawExt = '',
  }) {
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
        map.containsKey('dtUrl')) {
      return 'xpath';
    }
    if ((map.containsKey('dataKey') || map.containsKey('dataIv')) &&
        (rawExt.isEmpty || _extractHttpUrlFromExt(rawExt).isNotEmpty)) {
      return 'app';
    }
    return null;
  }

  static String? _detectInlineRuleKind(String rawExt) {
    final map = _tryDecodeJsonExtObject(rawExt);
    if (map == null) return null;
    return _detectRuleKindFromMap(map, rawExt: rawExt);
  }

  static String _normalizeUrlToken(String raw) {
    var v = raw.trim();
    if (v.isEmpty) return '';
    if (v.startsWith('//')) v = 'https:$v';
    if (!v.contains('://') &&
        RegExp(r'^[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}(?::\d+)?(?:/[^\s]*)?$')
            .hasMatch(v)) {
      v = 'https://$v';
    }
    final uri = Uri.tryParse(v);
    if (uri == null ||
        !const {'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return '';
    }
    return uri.toString();
  }

  static String _extractHttpUrlFromExt(String rawExt) {
    final trimmed = rawExt.trim();
    if (trimmed.isEmpty) return '';
    final map = _tryDecodeJsonExtObject(trimmed);
    if (map != null) {
      for (final key in const [
        'url',
        'api',
        'host',
        'site',
        'siteUrl',
        'site_url',
        'domain',
        'server',
        'baseUrl',
        'base_url',
        'json',
        'rule',
        'config',
      ]) {
        final rawVal = map[key];
        if (rawVal is String) {
          final norm = _normalizeUrlToken(rawVal);
          if (norm.isNotEmpty) return norm;
        } else if (rawVal is List) {
          for (final item in rawVal) {
            if (item is String) {
              final norm = _normalizeUrlToken(item);
              if (norm.isNotEmpty) return norm;
            }
          }
        }
      }
      if (map['drives'] is List) {
        for (final d in map['drives'] as List) {
          if (d is Map) {
            final norm = _normalizeUrlToken('${d['server'] ?? d['url'] ?? ''}');
            if (norm.isNotEmpty) return norm;
          }
        }
      }
      return '';
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final firstPart = trimmed.split(RegExp(r'\$\$\$|\$|\s')).first;
      return _normalizeUrlToken(firstPart);
    }
    // Support `$` / `$$$` delimited strings like `token$url` or `url$key$iv`.
    for (final seg in trimmed.split(RegExp(r'\$\$\$|\$|[\s,;]+'))) {
      final norm = _normalizeUrlToken(seg);
      if (norm.isNotEmpty) return norm;
    }
    // Base64-encoded plain URL or `$`-delimited URL
    final compact = trimmed.replaceAll(RegExp(r'\s+'), '');
    if (compact.length >= 16 &&
        RegExp(r'^[A-Za-z0-9+/_-]+={0,2}$').hasMatch(compact)) {
      var b64 = compact.replaceAll('-', '+').replaceAll('_', '/');
      while (b64.length % 4 != 0) {
        b64 += '=';
      }
      try {
        final decoded =
            utf8.decode(base64Decode(b64), allowMalformed: true).trim();
        for (final seg in decoded.split(RegExp(r'\$\$\$|\$|[\s,;]+'))) {
          final norm = _normalizeUrlToken(seg);
          if (norm.isNotEmpty) return norm;
        }
      } catch (_) {}
    }
    return '';
  }

  static List<({String name, String server})> _extractAlistDrivesFromExt(
    String rawExt,
  ) {
    final drives = <({String name, String server})>[];
    final map = _tryDecodeJsonExtObject(rawExt);
    if (map != null && map['drives'] is List) {
      for (final d in map['drives'] as List) {
        if (d is Map) {
          final server = _normalizeUrlToken('${d['server'] ?? d['url'] ?? ''}');
          if (server.isNotEmpty) {
            final name = (d['name'] ?? '网盘 ${drives.length + 1}').toString().trim();
            drives.add((name: name.isEmpty ? '网盘 ${drives.length + 1}' : name, server: server));
          }
        }
      }
      if (drives.isNotEmpty) return drives;
    }
    final trimmed = rawExt.trim();
    if (trimmed.contains(r'$') && !trimmed.startsWith('{')) {
      for (final part in trimmed.split('#')) {
        final idx = part.indexOf(r'$');
        if (idx > 0) {
          final name = part.substring(0, idx).trim();
          final server = _normalizeUrlToken(part.substring(idx + 1).trim());
          if (server.isNotEmpty) {
            drives.add((name: name.isEmpty ? '网盘 ${drives.length + 1}' : name, server: server));
          }
        }
      }
      if (drives.isNotEmpty) return drives;
    }
    final single = _extractHttpUrlFromExt(rawExt);
    if (single.isNotEmpty) {
      drives.add((name: '根目录', server: single));
    }
    return drives;
  }

  static bool supportsExplicitRule(CmsSite site) {
    if ((site.type != 3 && site.type != 4) || site.ext.trim().isEmpty) {
      return false;
    }
    final lowerApi = site.api.trim().toLowerCase();
    if (_blockedRuleApiPattern.hasMatch(lowerApi)) return false;
    if (isXbpqSite(site) || isXyqSite(site) || isXpathSite(site)) return true;
    if (isAppApiSite(site)) {
      return _extractHttpUrlFromExt(site.ext).isNotEmpty;
    }
    if (isT4RuleSite(site)) {
      return _extractHttpUrlFromExt(site.ext).isNotEmpty;
    }
    if (isWebDavOrAlistSite(site)) {
      return _extractAlistDrivesFromExt(site.ext).isNotEmpty;
    }
    if (isHtmlVodFallbackSite(site)) {
      return _extractHttpUrlFromExt(site.ext).isNotEmpty;
    }
    if (lowerApi.startsWith('csp_') && _detectInlineRuleKind(site.ext) != null) {
      return true;
    }
    return false;
  }

  /// True for any non-blocked `type: 3/4` `csp_*` site carrying an explicit
  /// HTTP(S) URL in `ext` (plain URL, remote `.json` rule URL, JSON `siteUrl`/
  /// `url`/`host`/`api`, or Base64 URL) that isn't a script/JAR file or a
  /// built-in utility/blocked plugin.
  static bool isAdaptiveHttpCspSite(CmsSite site) {
    if ((site.type != 3 && site.type != 4) || site.ext.trim().isEmpty) {
      return false;
    }
    if (site.key == 'html' && site.name == 'HTML') return false;
    final lowerApi = site.api.trim().toLowerCase();
    if (!lowerApi.startsWith('csp_') || _blockedRuleApiPattern.hasMatch(lowerApi)) {
      return false;
    }
    if (site.isJavaScriptSource || site.isDrpySource || site.isPythonSource) {
      return false;
    }
    if (CspBridge.isLocalUtilitySite(site) ||
        CspBridge.isDoubanSite(site) ||
        CspBridge.isMyDriveSite(site) ||
        CspBridge.isBiliSite(site) ||
        CspBridge.isTuxiaobeiSite(site) ||
        CspBridge.isFirstAidSite(site) ||
        CspBridge.isHuyaSite(site) ||
        CspBridge.isDouyuSite(site)) {
      return false;
    }
    final url = _extractHttpUrlFromExt(site.ext);
    if (url.isEmpty) return false;
    final path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
    if (path.endsWith('.jar') ||
        path.endsWith('.js') ||
        path.endsWith('.mjs') ||
        path.endsWith('.py')) {
      return false;
    }
    return true;
  }

  static bool supports(CmsSite site) =>
      supportsExplicitRule(site) || isAdaptiveHttpCspSite(site);

  static String _cacheKey(CmsSite site) => jsonEncode([
        site.subscriptionId,
        site.sourceKey,
        site.isEffectivelyPrivate,
        site.api.toLowerCase(),
        site.ext,
      ]);

  /// Strips `//` and `/* ... */` comments and trailing commas outside string
  /// literals, which are commonplace in community `XBPQ` and `XYQ` JSON rules.
  static Map<String, dynamic> parseLenientJsonObject(String raw) {
    final text = raw.replaceFirst('\uFEFF', '').trim();
    if (text.isEmpty) throw const FormatException('规则内容为空');
    try {
      final direct = jsonDecode(text);
      if (direct is Map) {
        return direct.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {}

    final sb = StringBuffer();
    var inStr = false;
    var escaped = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (inStr) {
        sb.write(ch);
        if (escaped) {
          escaped = false;
        } else if (ch == r'\') {
          escaped = true;
        } else if (ch == '"') {
          inStr = false;
        }
        continue;
      }
      if (ch == '"') {
        inStr = true;
        sb.write(ch);
        continue;
      }
      if (ch == '/' && i + 1 < text.length) {
        final next = text[i + 1];
        if (next == '/') {
          i += 2;
          while (i < text.length && text[i] != '\n') {
            i++;
          }
          sb.write('\n');
          continue;
        }
        if (next == '*') {
          i += 2;
          while (i + 1 < text.length && !(text[i] == '*' && text[i + 1] == '/')) {
            i++;
          }
          i++;
          continue;
        }
      }
      sb.write(ch);
    }
    final cleaned = sb
        .toString()
        .replaceAllMapped(RegExp(r',\s*([}\]])'), (m) => m.group(1)!);
    final decoded = jsonDecode(cleaned);
    if (decoded is! Map) throw const FormatException('规则格式不是 JSON 对象');
    return decoded.map((k, v) => MapEntry(k.toString(), v));
  }

  static Future<Map<String, dynamic>> _loadRule(
    CmsSite site,
    CspHttpTextFetcher fetchText,
  ) async {
    final key = _cacheKey(site);
    final cached = _ruleCache[key];
    if (cached != null) return cached;

    var ext = site.ext.trim();
    if (ext.isEmpty) throw const FormatException('缺少规则扩展配置');

    Map<String, dynamic>? rule;
    if (ext.startsWith('{')) {
      final parsed = parseLenientJsonObject(ext);
      final remoteUrl =
          (parsed['url'] ?? parsed['rule'] ?? parsed['json'] ?? '').toString().trim();
      if ((remoteUrl.startsWith('http://') || remoteUrl.startsWith('https://')) &&
          parsed.length <= 3 &&
          !parsed.containsKey('分类url') &&
          !parsed.containsKey('分类链接') &&
          !parsed.containsKey('cateUrl')) {
        final remoteRaw = await fetchText(remoteUrl, headers: site.headers);
        rule = {
          ...parseLenientJsonObject(remoteRaw),
          ...parsed,
        };
      } else {
        rule = parsed;
      }
    } else if (ext.startsWith('http://') || ext.startsWith('https://')) {
      final remoteRaw = await fetchText(ext, headers: site.headers);
      rule = parseLenientJsonObject(remoteRaw);
    } else {
      try {
        var b64 = ext.replaceAll('-', '+').replaceAll('_', '/');
        while (b64.length % 4 != 0) {
          b64 += '=';
        }
        final decoded = utf8.decode(base64Decode(b64), allowMalformed: true).trim();
        if (decoded.startsWith('{')) {
          rule = parseLenientJsonObject(decoded);
        } else if (decoded.startsWith('http://') || decoded.startsWith('https://')) {
          final remoteRaw = await fetchText(decoded, headers: site.headers);
          rule = parseLenientJsonObject(remoteRaw);
        }
      } catch (_) {}
    }

    if (rule == null) throw const FormatException('无法解析规则扩展配置');
    if (_ruleCache.length >= 64) {
      _ruleCache.remove(_ruleCache.keys.first);
    }
    _ruleCache[key] = rule;
    return rule;
  }

  static void _checkChallenge(String html) {
    if (html.isEmpty) return;
    if (RegExp(
          r'(?:SafeLineChallenge|__cdn_pow|sl-challenge-jwt|Checking your browser|challenges\.cloudflare\.com|<title>\s*Just a moment\.\.\.\s*</title>|cf-turnstile|系统安全验证|正在验证您的浏览器|人机验证|verify you are human|请完成滑块验证)',
          caseSensitive: false,
        ).hasMatch(html) ||
        RegExp(r'<input[^>]+(?:name|id)=["\x27]?(?:verify|validate|captcha)',
                caseSensitive: false)
            .hasMatch(html)) {
      throw const FormatException('该站点启用了人机验证，请稍后重试或切换其他片源');
    }
  }

  static Map<String, String> _headersForRule(
    CmsSite site,
    Map<String, dynamic> rule, {
    String? refererOrigin,
  }) {
    final out = <String, String>{
      'User-Agent': _desktopUa,
      ...site.headers,
    };
    final rawUa = (rule['请求头'] ??
            rule['请求头参数'] ??
            rule['ua'] ??
            rule['User-Agent'] ??
            '')
        .toString()
        .trim();
    if (rawUa == '手机' || rawUa.toLowerCase() == 'mobile' || rawUa == 'MOBILE_UA') {
      out['User-Agent'] = _mobileUa;
    } else if (rawUa == '电脑' || rawUa.toLowerCase() == 'pc' || rawUa == 'PC_UA') {
      out['User-Agent'] = _desktopUa;
    } else if (rawUa.contains('#')) {
      for (final part in rawUa.split('#')) {
        final sep = part.indexOf(r'$');
        if (sep > 0) {
          out[part.substring(0, sep).trim()] = part.substring(sep + 1).trim();
        }
      }
    } else if (rawUa.startsWith('Mozilla/') || rawUa.startsWith('okhttp/')) {
      out['User-Agent'] = rawUa;
    }
    if (refererOrigin != null &&
        refererOrigin.startsWith('http') &&
        !out.keys.any((k) => k.toLowerCase() == 'referer')) {
      out['Referer'] = refererOrigin.endsWith('/') ? refererOrigin : '$refererOrigin/';
    }
    return out;
  }

  static String _originOf(Map<String, dynamic> rule) {
    for (final k in const [
      '主页url',
      '首页推荐链接',
      'homeUrl',
      '分类url',
      '分类链接',
      'cateUrl',
      '搜索url',
      '搜索链接',
      'searchUrl',
      'url',
      'siteUrl',
      'site',
      'host',
      'domain',
    ]) {
      final raw = (rule[k] ?? '').toString().trim();
      final m = RegExp(r'^(https?://[^/?#\s\[]+)', caseSensitive: false).firstMatch(raw);
      if (m != null) return m.group(1)!;
    }
    return '';
  }

  static String _resolveHref(String baseOrigin, String raw, {String prefix = '', String suffix = ''}) {
    var v = raw.trim();
    if (v.isEmpty) return '';
    if (prefix.isNotEmpty && !v.startsWith('http://') && !v.startsWith('https://')) {
      v = '$prefix$v';
    }
    if (suffix.isNotEmpty && !v.endsWith(suffix)) {
      v = '$v$suffix';
    }
    if (v.startsWith('//')) return 'https:$v';
    if (v.startsWith('http://') || v.startsWith('https://')) return v;
    if (baseOrigin.isEmpty) return v;
    try {
      return Uri.parse(baseOrigin.endsWith('/') ? baseOrigin : '$baseOrigin/')
          .resolve(v)
          .toString();
    } catch (_) {
      return v;
    }
  }

  static String _safePic(String baseOrigin, String raw) {
    final resolved = _resolveHref(baseOrigin, raw);
    if (resolved.isEmpty || CmsParser.isBrokenPosterUrl(resolved)) return '';
    if (resolved.contains('sogoucdn.com') || resolved.contains('imagehub.cc')) {
      return '';
    }
    return resolved.startsWith('http://') || resolved.startsWith('https://')
        ? resolved
        : '';
  }

  static String _stripHtml(String input) {
    return input
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&#39;', "'")
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _expandUrlTemplate(
    String template, {
    String cateId = '',
    int page = 1,
    String wd = '',
    String area = '',
    String year = '',
    String clazz = '',
    String by = '',
  }) {
    var raw = template.trim();
    String? firstPageAlt;
    final fpMatch = RegExp(r'\[firstPage=([^\]]+)\]').firstMatch(raw);
    if (fpMatch != null) {
      firstPageAlt = fpMatch.group(1)!;
      raw = raw.replaceRange(fpMatch.start, fpMatch.end, '');
    }
    if (page == 1 && firstPageAlt != null && firstPageAlt.trim().isNotEmpty) {
      raw = firstPageAlt.trim();
    }
    // Handle `;;...` XBPQ suffix flags
    final semiIdx = raw.indexOf(';;');
    if (semiIdx >= 0) raw = raw.substring(0, semiIdx);

    // Handle `[||fallback]` or `{catePg}` page-1 brackets like `[-{catePg}]`
    raw = raw.replaceAllMapped(RegExp(r'\[([^\[\]]*\{catePg\}[^\[\]]*)\]'), (m) {
      if (page <= 1) return '';
      return m.group(1)!.replaceAll('{catePg}', '$page');
    });

    return raw
        .replaceAll('{cateId}', Uri.encodeComponent(cateId))
        .replaceAll('{catePg}', '$page')
        .replaceAll('{pg}', '$page')
        .replaceAll('{wd}', Uri.encodeQueryComponent(wd))
        .replaceAll('{area}', Uri.encodeComponent(area))
        .replaceAll('{year}', Uri.encodeComponent(year))
        .replaceAll('{class}', Uri.encodeComponent(clazz))
        .replaceAll('{by}', Uri.encodeComponent(by));
  }

  // ---------------------------------------------------------------------------
  // Entry points called from CspBridge
  // ---------------------------------------------------------------------------

  static Future<(List<CmsCategory>, CmsListing)> fetchHome(
    CmsSite site,
    CspHttpTextFetcher fetchText,
  ) async {
    if (isT4RuleSite(site)) {
      return _t4Home(site, fetchText);
    }
    if (isWebDavOrAlistSite(site)) {
      return _alistHome(site, fetchText);
    }
    if (isAppApiSite(site)) {
      return _appHome(site, fetchText);
    }
    if (isHtmlVodFallbackSite(site)) {
      return _htmlVodHome(site, fetchText);
    }
    final inlineKind = _detectInlineRuleKind(site.ext);
    if (inlineKind == 'app' && !isXbpqSite(site) && !isXyqSite(site) && !isXpathSite(site)) {
      return _appHome(site, fetchText);
    }
    if (isXbpqSite(site) ||
        isXyqSite(site) ||
        isXpathSite(site) ||
        inlineKind != null) {
      final rule = await _loadRule(site, fetchText);
      if (isXbpqSite(site) || inlineKind == 'xbpq') {
        return _xbpqHome(site, rule, fetchText);
      }
      if (isXyqSite(site) || inlineKind == 'xyq') {
        return _xyqHome(site, rule, fetchText);
      }
      if (isXpathSite(site) || inlineKind == 'xpath') {
        return _xpathHome(site, rule, fetchText);
      }
    }
    if (isAdaptiveHttpCspSite(site)) {
      return _dispatchAdaptiveHttpCspHome(site, fetchText);
    }
    throw const FormatException('不支持的规则类型');
  }

  static Future<CmsListing> fetchCategory(
    CmsSite site,
    String categoryId,
    int page,
    CspHttpTextFetcher fetchText, {
    CmsFilter? filter,
  }) async {
    if (isT4RuleSite(site)) {
      return _t4Category(site, categoryId, page, fetchText, filter: filter);
    }
    if (isWebDavOrAlistSite(site)) {
      return _alistCategory(site, categoryId, page, fetchText);
    }
    if (isAppApiSite(site)) {
      return _appCategory(site, categoryId, page, fetchText, filter: filter);
    }
    if (isHtmlVodFallbackSite(site)) {
      return _htmlVodCategory(site, categoryId, page, fetchText);
    }
    final inlineKind = _detectInlineRuleKind(site.ext);
    if (inlineKind == 'app' && !isXbpqSite(site) && !isXyqSite(site) && !isXpathSite(site)) {
      return _appCategory(site, categoryId, page, fetchText, filter: filter);
    }
    if (isXbpqSite(site) ||
        isXyqSite(site) ||
        isXpathSite(site) ||
        inlineKind != null) {
      final rule = await _loadRule(site, fetchText);
      if (isXbpqSite(site) || inlineKind == 'xbpq') {
        return _xbpqCategory(site, rule, categoryId, page, fetchText, filter: filter);
      }
      if (isXyqSite(site) || inlineKind == 'xyq') {
        return _xyqCategory(site, rule, categoryId, page, fetchText, filter: filter);
      }
      if (isXpathSite(site) || inlineKind == 'xpath') {
        return _xpathCategory(site, rule, categoryId, page, fetchText);
      }
    }
    if (isAdaptiveHttpCspSite(site)) {
      return _dispatchAdaptiveHttpCspCategory(
        site,
        categoryId,
        page,
        fetchText,
        filter: filter,
      );
    }
    return const CmsListing();
  }

  static Future<CmsListing> fetchSearch(
    CmsSite site,
    String keyword,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final kw = keyword.trim();
    if (kw.isEmpty) return const CmsListing();
    if (isT4RuleSite(site)) {
      return _t4Search(site, kw, page, fetchText);
    }
    if (isWebDavOrAlistSite(site)) {
      return _alistSearch(site, kw, page, fetchText);
    }
    if (isAppApiSite(site)) {
      return _appSearch(site, kw, page, fetchText);
    }
    if (isHtmlVodFallbackSite(site)) {
      return _htmlVodSearch(site, kw, page, fetchText);
    }
    final inlineKind = _detectInlineRuleKind(site.ext);
    if (inlineKind == 'app' && !isXbpqSite(site) && !isXyqSite(site) && !isXpathSite(site)) {
      return _appSearch(site, kw, page, fetchText);
    }
    if (isXbpqSite(site) ||
        isXyqSite(site) ||
        isXpathSite(site) ||
        inlineKind != null) {
      final rule = await _loadRule(site, fetchText);
      if (isXbpqSite(site) || inlineKind == 'xbpq') {
        return _xbpqSearch(site, rule, kw, page, fetchText);
      }
      if (isXyqSite(site) || inlineKind == 'xyq') {
        return _xyqSearch(site, rule, kw, page, fetchText);
      }
      if (isXpathSite(site) || inlineKind == 'xpath') {
        return _xpathSearch(site, rule, kw, page, fetchText);
      }
    }
    if (isAdaptiveHttpCspSite(site)) {
      return _dispatchAdaptiveHttpCspSearch(site, kw, page, fetchText);
    }
    return const CmsListing();
  }

  static Future<CmsVideo> fetchDetail(
    CmsSite site,
    CmsVideo fallback,
    CspHttpTextFetcher fetchText,
  ) async {
    if (isT4RuleSite(site)) {
      return _t4Detail(site, fallback, fetchText);
    }
    if (isWebDavOrAlistSite(site)) {
      return _alistDetail(site, fallback, fetchText);
    }
    if (isAppApiSite(site)) {
      return _appDetail(site, fallback, fetchText);
    }
    if (isHtmlVodFallbackSite(site)) {
      return _htmlVodDetail(site, fallback, fetchText);
    }
    final inlineKind = _detectInlineRuleKind(site.ext);
    if (inlineKind == 'app' && !isXbpqSite(site) && !isXyqSite(site) && !isXpathSite(site)) {
      return _appDetail(site, fallback, fetchText);
    }
    if (isXbpqSite(site) ||
        isXyqSite(site) ||
        isXpathSite(site) ||
        inlineKind != null) {
      final rule = await _loadRule(site, fetchText);
      if (isXbpqSite(site) || inlineKind == 'xbpq') {
        return _xbpqDetail(site, rule, fallback, fetchText);
      }
      if (isXyqSite(site) || inlineKind == 'xyq') {
        return _xyqDetail(site, rule, fallback, fetchText);
      }
      if (isXpathSite(site) || inlineKind == 'xpath') {
        return _xpathDetail(site, rule, fallback, fetchText);
      }
    }
    if (isAdaptiveHttpCspSite(site)) {
      return _dispatchAdaptiveHttpCspDetail(site, fallback, fetchText);
    }
    return fallback;
  }

  static Future<CmsEpisode> resolveEpisodeForPlayback(
    CmsSite site,
    CmsEpisode episode,
    CspHttpTextFetcher fetchText,
  ) async {
    final rawUrl = episode.url.trim();
    if (rawUrl.startsWith('mmt4rule://play?')) {
      return _t4ResolvePlay(site, episode, fetchText);
    }
    if (RegExp(r'^https?://[^?#]+\.(?:m3u8?|mp4|flv|mkv|webm|ts)(?:[?#]|$)',
            caseSensitive: false)
        .hasMatch(rawUrl)) {
      return episode;
    }
    final adaptiveMode = _adaptiveModeCache[_cacheKey(site)];
    if (isAppApiSite(site) || adaptiveMode == 'app') {
      final resolved = await _appResolvePlayback(site, episode, fetchText);
      if (resolved.url != episode.url) return resolved;
    }
    if (!rawUrl.startsWith('http://') && !rawUrl.startsWith('https://')) {
      return episode;
    }
    try {
      final useDirectHtmlHeaders = isHtmlVodFallbackSite(site) ||
          (isAdaptiveHttpCspSite(site) &&
              adaptiveMode != 'xbpq' &&
              adaptiveMode != 'xyq' &&
              adaptiveMode != 'xpath');
      final Map<String, dynamic>? rule =
          useDirectHtmlHeaders ? null : await _loadRule(site, fetchText);
      final origin = rule == null
          ? _extractHttpUrlFromExt(site.ext)
          : _originOf(rule);
      final headers = rule == null
          ? {'User-Agent': _desktopUa, ...site.headers}
          : _headersForRule(site, rule, refererOrigin: origin);
      final html = await fetchText(rawUrl, headers: headers);
      _checkChallenge(html);
      final mediaUrl = _extractPlayerMediaUrl(html, origin);
      if (mediaUrl.isNotEmpty) {
        return CmsEpisode(
          name: episode.name,
          url: mediaUrl,
          headers: {
            ...headers,
            ...episode.headers,
          },
        );
      }
      final shareDetail = WoggNetdiskAdapter.parseDetail(
        html,
        Uri.tryParse(rawUrl) ?? Uri.parse(origin),
        CmsVideo(id: rawUrl, title: episode.name),
      );
      if (shareDetail.lines.isNotEmpty &&
          shareDetail.lines.first.episodes.isNotEmpty) {
        return shareDetail.lines.first.episodes.first;
      }
    } catch (_) {}
    return episode;
  }

  static String _extractPlayerMediaUrl(String html, String origin) {
    final m = RegExp(
      r'var\s+player_(?:aaaa|data)\s*=\s*(\{[\s\S]*?\})\s*(?:;|<|\r|\n|$)',
      caseSensitive: false,
    ).firstMatch(html);
    if (m != null) {
      try {
        final obj = jsonDecode(m.group(1)!);
        if (obj is Map && obj['url'] != null) {
          var u = obj['url'].toString().trim();
          final enc = int.tryParse('${obj['encrypt'] ?? 0}') ?? 0;
          if (enc == 1) {
            u = Uri.decodeFull(u);
          } else if (enc == 2) {
            u = Uri.decodeFull(
              utf8.decode(base64Decode(u), allowMalformed: true),
            );
          }
          if (u.startsWith('http://') || u.startsWith('https://') || u.startsWith('//')) {
            return _resolveHref(origin, u);
          }
        }
      } catch (_) {}
    }
    final direct = RegExp(
      r'''["'](https?:\\/\\/|https?://)([^"'\s<>]+\.(?:m3u8|mp4)[^"'\s<>]*)["']''',
      caseSensitive: false,
    ).firstMatch(html);
    if (direct != null) {
      return '${direct.group(1)}${direct.group(2)}'.replaceAll(r'\/', '/');
    }
    return '';
  }

  // ===========================================================================
  // 1. XBPQ Engine (`before&&after` substring rules)
  // ===========================================================================

  static String _xbpqBetween(String source, String rule, {bool stripTags = false}) {
    if (source.isEmpty || rule.isEmpty) return '';
    // Support `||` fallback rules in XBPQ
    for (final alt in rule.split('||')) {
      final r = alt.trim();
      if (r.isEmpty) continue;
      final val = _xbpqSingleBetween(source, r);
      if (val.isNotEmpty) {
        return stripTags ? _stripHtml(val) : val.trim();
      }
    }
    return '';
  }

  static String _xbpqSingleBetween(String source, String rule) {
    // Strip `[替换:old>>new]` or `[不包含:...]` modifiers at end
    var core = rule;
    final replacements = <(String, String)>[];
    core = core.replaceAllMapped(RegExp(r'\[替换:([^\]]+)\]'), (m) {
      for (final seg in m.group(1)!.split('#')) {
        final idx = seg.indexOf('>>');
        if (idx >= 0) {
          replacements.add((seg.substring(0, idx), seg.substring(idx + 2)));
        }
      }
      return '';
    });
    core = core.replaceAll(RegExp(r'\[[^\]]*\]'), '');
    final parts = core.split('&&');
    String extracted = '';
    if (parts.length == 1) {
      extracted = source;
    } else if (parts.length == 2) {
      final left = parts[0];
      final right = parts[1];
      if (left.isEmpty) {
        final end = right.isEmpty ? source.length : source.indexOf(right);
        extracted = end < 0 ? '' : source.substring(0, end);
      } else {
        var searchFrom = 0;
        while (searchFrom < source.length) {
          final start = source.indexOf(left, searchFrom);
          if (start < 0) break;
          final afterLeft = start + left.length;
          final end = right.isEmpty
              ? source.length
              : source.indexOf(right, afterLeft);
          if (end < 0) break;
          final candidate = source.substring(afterLeft, end);
          if (candidate.trim().isNotEmpty) {
            extracted = candidate;
            break;
          }
          searchFrom = afterLeft;
        }
      }
    } else {
      var cur = source;
      for (var i = 0; i < parts.length - 1; i++) {
        final left = parts[i];
        final right = parts[i + 1];
        final start = left.isEmpty ? 0 : cur.indexOf(left);
        if (start < 0) {
          extracted = '';
          break;
        }
        final afterLeft = start + left.length;
        if (i == parts.length - 2) {
          final end = right.isEmpty ? cur.length : cur.indexOf(right, afterLeft);
          if (end < 0) {
            extracted = '';
            break;
          }
          extracted = cur.substring(afterLeft, end);
        } else {
          cur = cur.substring(afterLeft);
        }
      }
    }
    for (final rep in replacements) {
      extracted = extracted.replaceAll(rep.$1, rep.$2);
    }
    return extracted;
  }

  static List<String> _xbpqSplitArray(String source, String arrayRule) {
    if (source.isEmpty) return const [];
    if (arrayRule.isEmpty) {
      return _xbpqSplitByPair(source, '<li', '</li>');
    }
    for (final alt in arrayRule.split('||')) {
      final clean = alt.replaceAll(RegExp(r'\[[^\]]*\]'), '').trim();
      if (clean.isEmpty) continue;
      final parts = clean.split('&&');
      final left = parts[0];
      final right = parts.length > 1 ? parts[1] : '';
      final items = _xbpqSplitByPair(source, left, right);
      if (items.isNotEmpty) return items;
    }
    return const [];
  }

  static List<String> _xbpqSplitByPair(String source, String left, String right) {
    if (left.isEmpty) return [source];
    final out = <String>[];
    var pos = 0;
    while (pos < source.length) {
      final s = source.indexOf(left, pos);
      if (s < 0) break;
      final contentStart = s + left.length;
      if (right.isEmpty) {
        final nextS = source.indexOf(left, contentStart);
        out.add(source.substring(s, nextS < 0 ? source.length : nextS));
        pos = nextS < 0 ? source.length : nextS;
      } else {
        final e = source.indexOf(right, contentStart);
        if (e < 0) break;
        out.add(source.substring(s, e + right.length));
        pos = e + right.length;
      }
      if (out.length >= 200) break;
    }
    return out;
  }

  static List<CmsCategory> _xbpqParseCategories(Map<String, dynamic> rule, String homeHtml) {
    final cats = <CmsCategory>[];
    final manual = (rule['分类'] ?? '').toString().trim();
    if (manual.isNotEmpty) {
      if (manual.contains(r'$')) {
        for (final seg in manual.split('#')) {
          final p = seg.trim().split(r'$');
          if (p.length >= 2 && p[0].trim().isNotEmpty && p[1].trim().isNotEmpty) {
            cats.add(CmsCategory(id: p[1].trim(), name: p[0].trim()));
          }
        }
      } else if (manual.contains('&') && (rule['分类值'] ?? '').toString().trim().isNotEmpty) {
        final names = manual.split('&');
        final vals = rule['分类值'].toString().trim().split('&');
        for (var i = 0; i < names.length && i < vals.length; i++) {
          if (names[i].trim().isNotEmpty && vals[i].trim().isNotEmpty) {
            cats.add(CmsCategory(id: vals[i].trim(), name: names[i].trim()));
          }
        }
      }
    }
    if (cats.isEmpty && homeHtml.isNotEmpty) {
      final arrRule = (rule['分类数组'] ?? '').toString().trim();
      if (arrRule.isNotEmpty) {
        final blocks = _xbpqSplitArray(homeHtml, arrRule);
        final titleR = (rule['分类标题'] ?? '>&&</a').toString();
        final idR = (rule['分类ID'] ?? 'href="&&"').toString();
        for (final b in blocks) {
          final name = _xbpqBetween(b, titleR, stripTags: true);
          final id = _xbpqBetween(b, idR);
          if (name.isNotEmpty && id.isNotEmpty) {
            cats.add(CmsCategory(id: id, name: name));
          }
        }
      }
    }
    if (cats.isEmpty) {
      return const [
        CmsCategory(id: '1', name: '电影'),
        CmsCategory(id: '2', name: '电视剧'),
        CmsCategory(id: '3', name: '综艺'),
        CmsCategory(id: '4', name: '动漫'),
      ];
    }
    return cats;
  }

  static List<CmsVideo> _xbpqParseVideos(
    String html,
    Map<String, dynamic> rule,
    String origin, {
    bool isSearch = false,
  }) {
    var scope = html;
    final secondR = (isSearch ? (rule['搜索二次截取'] ?? '') : (rule['二次截取'] ?? ''))
        .toString()
        .trim();
    if (secondR.isNotEmpty) {
      final sub = _xbpqBetween(scope, secondR);
      if (sub.isNotEmpty) scope = sub;
    }
    final arrR = (isSearch
            ? (rule['搜索数组'] ?? rule['数组'] ?? '<a&&</a>')
            : (rule['数组'] ?? 'class="module-item"&&</div>||<li&&</li>'))
        .toString();
    final titleR = (isSearch
            ? (rule['搜索标题'] ?? rule['标题'] ?? 'title="&&"||alt="&&"')
            : (rule['标题'] ?? 'title="&&"||alt="&&"'))
        .toString();
    final picR = (isSearch
            ? (rule['搜索图片'] ?? rule['图片'] ?? 'data-original="&&"||data-src="&&"||src="&&"')
            : (rule['图片'] ?? 'data-original="&&"||data-src="&&"||src="&&"'))
        .toString();
    final remR = (isSearch
            ? (rule['搜索副标题'] ?? rule['副标题'] ?? '')
            : (rule['副标题'] ?? 'module-item-note">&&<||pic-text">&&<'))
        .toString();
    final linkR = (isSearch
            ? (rule['搜索链接'] ?? rule['链接'] ?? 'href="&&"')
            : (rule['链接'] ?? 'href="&&"'))
        .toString();
    final linkPre = (isSearch
            ? (rule['搜索链接前缀'] ?? rule['链接前缀'] ?? '')
            : (rule['链接前缀'] ?? ''))
        .toString();
    final linkSuf = (isSearch
            ? (rule['搜索链接后缀'] ?? rule['链接后缀'] ?? '')
            : (rule['链接后缀'] ?? ''))
        .toString();

    final blocks = _xbpqSplitArray(scope, arrR);
    final out = <CmsVideo>[];
    final seen = <String>{};
    for (final b in blocks) {
      final title = _xbpqBetween(b, titleR, stripTags: true);
      final rawLink = _xbpqBetween(b, linkR);
      if (title.isEmpty || rawLink.isEmpty) continue;
      final id = _resolveHref(origin, rawLink, prefix: linkPre, suffix: linkSuf);
      if (!seen.add(id)) continue;
      final pic = _safePic(origin, _xbpqBetween(b, picR));
      final rem = remR.isEmpty ? '' : _xbpqBetween(b, remR, stripTags: true);
      out.add(CmsVideo(id: id, title: title, poster: pic, remarks: rem));
    }
    return out;
  }

  static Future<(List<CmsCategory>, CmsListing)> _xbpqHome(
    CmsSite site,
    Map<String, dynamic> rule,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    final homeUrl = _resolveHref(origin, (rule['主页url'] ?? origin).toString());
    String homeHtml = '';
    if (homeUrl.startsWith('http')) {
      try {
        homeHtml = await fetchText(homeUrl, headers: headers);
        _checkChallenge(homeHtml);
      } catch (e) {
        if (e is FormatException) rethrow;
      }
    }
    final cats = _xbpqParseCategories(rule, homeHtml);
    var videos = homeHtml.isEmpty ? const <CmsVideo>[] : _xbpqParseVideos(homeHtml, rule, origin);
    if (videos.isEmpty && cats.isNotEmpty) {
      final firstCat = await _xbpqCategory(site, rule, cats.first.id, 1, fetchText);
      videos = firstCat.videos;
    }
    return (cats, CmsListing(page: 1, pageCount: videos.isEmpty ? 1 : 2, videos: videos));
  }

  static Future<CmsListing> _xbpqCategory(
    CmsSite site,
    Map<String, dynamic> rule,
    String categoryId,
    int page,
    CspHttpTextFetcher fetchText, {
    CmsFilter? filter,
  }) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    final tpl = (rule['分类url'] ?? '').toString().trim();
    if (tpl.isEmpty) return const CmsListing();
    final url = _resolveHref(
      origin,
      _expandUrlTemplate(
        tpl,
        cateId: categoryId,
        page: page < 1 ? 1 : page,
        area: filter != null && filter.area != '全部' ? filter.area : '',
        year: filter != null && filter.year != '全部' ? filter.year : '',
        clazz: filter != null && filter.genreLabel != '全部' ? filter.genreLabel : '',
      ),
    );
    if (!url.startsWith('http')) return const CmsListing();
    final html = await fetchText(url, headers: headers);
    _checkChallenge(html);
    final videos = _xbpqParseVideos(html, rule, origin);
    return CmsListing(
      page: page < 1 ? 1 : page,
      pageCount: videos.isNotEmpty ? page + 1 : page,
      videos: videos,
      sourceFiltered: filter?.hasSubFilter ?? false,
    );
  }

  static Future<CmsListing> _xbpqSearch(
    CmsSite site,
    Map<String, dynamic> rule,
    String keyword,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    var tpl = (rule['搜索url'] ?? '').toString().trim();
    if (tpl.isEmpty && origin.isNotEmpty) {
      tpl = '$origin/index.php/vod/search.html?wd={wd}';
    }
    if (tpl.isEmpty) return const CmsListing();
    final url = _resolveHref(
      origin,
      _expandUrlTemplate(tpl, wd: keyword, page: page < 1 ? 1 : page),
    );
    if (!url.startsWith('http')) return const CmsListing();
    final raw = await fetchText(url, headers: headers);
    _checkChallenge(raw);
    if ('${rule['搜索模式'] ?? ''}' == '0' || raw.trimLeft().startsWith('{')) {
      try {
        final doc = jsonDecode(raw);
        final list = (doc is Map ? (doc['list'] ?? doc['data']) : null);
        if (list is List) {
          final pre = (rule['搜索链接前缀'] ?? rule['链接前缀'] ?? '$origin/index.php/vod/detail/id/').toString();
          final suf = (rule['搜索链接后缀'] ?? rule['链接后缀'] ?? '.html').toString();
          final videos = <CmsVideo>[];
          for (final it in list.whereType<Map>()) {
            final id = (it['id'] ?? it['vod_id'] ?? '').toString().trim();
            final name = (it['name'] ?? it['vod_name'] ?? '').toString().trim();
            if (id.isEmpty || name.isEmpty) continue;
            videos.add(CmsVideo(
              id: _resolveHref(origin, id, prefix: pre, suffix: suf),
              title: name,
              poster: _safePic(origin, (it['pic'] ?? it['vod_pic'] ?? '').toString()),
            ));
          }
          if (videos.isNotEmpty) return CmsListing(page: 1, pageCount: 1, videos: videos);
        }
      } catch (_) {}
    }
    final videos = _xbpqParseVideos(raw, rule, origin, isSearch: true);
    return CmsListing(page: page, pageCount: 1, videos: videos);
  }

  static Future<CmsVideo> _xbpqDetail(
    CmsSite site,
    Map<String, dynamic> rule,
    CmsVideo fallback,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    final detailUrl = _resolveHref(origin, fallback.id);
    if (!detailUrl.startsWith('http')) return fallback;
    final html = await fetchText(detailUrl, headers: headers);
    _checkChallenge(html);

    final tabR = (rule['线路数组'] ?? 'class="module-tab-item&&</div>||data-dropdown-value=&&</div>').toString();
    final tabTitleR = (rule['线路标题'] ?? '<span>&&</span>||>&&<').toString();
    final playArrR = (rule['播放数组'] ?? 'class="module-play-list"&&</div>||class="stui-content__playlist&&</ul>').toString();
    final epItemR = (rule['播放列表'] ?? '<a&&/a>').toString();
    final epTitleR = (rule['播放标题'] ?? '>&&<').toString();
    final epLinkR = (rule['播放链接'] ?? 'href="&&"').toString();
    final epPre = (rule['播放链接前缀'] ?? '').toString();
    final epSuf = (rule['播放链接后缀'] ?? '').toString();

    final tabBlocks = _xbpqSplitArray(html, tabR);
    final tabNames = [
      for (final tb in tabBlocks) _xbpqBetween(tb, tabTitleR, stripTags: true),
    ].where((s) => s.isNotEmpty).toList();

    final playBlocks = _xbpqSplitArray(html, playArrR);
    final lines = <CmsLine>[];
    for (var i = 0; i < playBlocks.length; i++) {
      final epBlocks = _xbpqSplitArray(playBlocks[i], epItemR);
      final episodes = <CmsEpisode>[];
      for (var j = 0; j < epBlocks.length; j++) {
        final rawHref = _xbpqBetween(epBlocks[j], epLinkR);
        if (rawHref.isEmpty ||
            rawHref.startsWith('javascript:') ||
            rawHref.startsWith('magnet:')) {
          continue;
        }
        final epName = _xbpqBetween(epBlocks[j], epTitleR, stripTags: true);
        final epUrl = _resolveHref(origin, rawHref, prefix: epPre, suffix: epSuf);
        episodes.add(CmsEpisode(
          name: epName.isEmpty ? '第${j + 1}集' : epName,
          url: epUrl,
          headers: headers,
        ));
      }
      if (episodes.isNotEmpty) {
        lines.add(CmsLine(
          name: i < tabNames.length ? tabNames[i] : '线路 ${i + 1}',
          episodes: episodes,
        ));
      }
    }

    final descR = (rule['简介'] ?? 'class="video-info-content">&&</div>||name="description" content="&&"').toString();
    final yearR = (rule['影片年代'] ?? '').toString();
    final areaR = (rule['影片地区'] ?? '').toString();
    final actorR = (rule['主演'] ?? '').toString();
    final desc = _xbpqBetween(html, descR, stripTags: true);
    final year = yearR.isEmpty ? '' : _xbpqBetween(html, yearR, stripTags: true);
    final area = areaR.isEmpty ? '' : _xbpqBetween(html, areaR, stripTags: true);
    final actor = actorR.isEmpty ? '' : _xbpqBetween(html, actorR, stripTags: true);

    return CmsVideo(
      id: fallback.id,
      title: fallback.title,
      poster: fallback.poster,
      remarks: fallback.remarks,
      year: year.isEmpty ? fallback.year : year,
      area: area.isEmpty ? fallback.area : area,
      actor: actor.isEmpty ? fallback.actor : actor,
      description: desc.isEmpty ? fallback.description : desc,
      tag: fallback.tag,
      lines: lines.isEmpty ? fallback.lines : lines,
    );
  }

  // ===========================================================================
  // 2. XYQ Engine (JSoup CSS + `&&` attribute extraction)
  // ===========================================================================

  static bool _elementMatchesSimpleSelector(dom.Element el, String sel) {
    final s = sel.trim();
    if (s.isEmpty) return false;
    if (RegExp(r'^[a-zA-Z][a-zA-Z0-9_-]*$').hasMatch(s)) {
      return el.localName?.toLowerCase() == s.toLowerCase();
    }
    if (s.startsWith('#') && !s.contains(' ') && !s.contains('.')) {
      return el.id == s.substring(1);
    }
    if (!s.contains(' ') && !s.contains('>') && !s.contains('[')) {
      final parts = s.split('.');
      final tag = parts.first.trim();
      if (tag.isNotEmpty && el.localName?.toLowerCase() != tag.toLowerCase()) {
        return false;
      }
      for (var i = 1; i < parts.length; i++) {
        final cls = parts[i].trim();
        if (cls.isNotEmpty && !el.classes.contains(cls)) return false;
      }
      return parts.length > 1 || tag.isNotEmpty;
    }
    return false;
  }

  static String _jsoupSelectValue(dom.Element root, String expr) {
    if (expr.trim().isEmpty) return '';
    for (final alt in expr.split('||')) {
      final clean = alt.trim().replaceFirst(RegExp(r'^body&&'), '');
      if (clean.isEmpty) continue;
      final parts = clean.split('&&');
      dom.Element? target = root;
      for (var i = 0; i < parts.length - 1; i++) {
        final sel = _normalizeCssSelector(parts[i]);
        if (sel.isEmpty) continue;
        dom.Element? matched;
        try {
          matched = target?.querySelector(sel);
        } catch (_) {
          matched = null;
        }
        if (matched == null &&
            target != null &&
            _elementMatchesSimpleSelector(target, sel)) {
          matched = target;
        }
        target = matched;
        if (target == null) break;
      }
      if (target == null) continue;
      final attr = parts.last.trim();
      String val = '';
      if (attr.isEmpty || attr.toLowerCase() == 'text') {
        val = target.text.trim();
      } else if (attr.toLowerCase() == 'html') {
        val = target.innerHtml.trim();
      } else {
        val = (target.attributes[attr] ?? '').trim();
      }
      if (val.isNotEmpty) return val;
    }
    return '';
  }

  static String _normalizeCssSelector(String sel) {
    return sel
        .trim()
        .replaceAllMapped(RegExp(r':eq\((\d+)\)'), (m) => ':nth-child(${int.parse(m.group(1)!) + 1})');
  }

  static List<dom.Element> _jsoupSelectAll(dom.Element root, String expr) {
    for (final alt in expr.split('||')) {
      final clean = _normalizeCssSelector(alt.replaceFirst(RegExp(r'^body&&'), ''));
      if (clean.isEmpty) continue;
      final parts = clean.split('&&');
      List<dom.Element> current = [root];
      for (final p in parts) {
        final sel = _normalizeCssSelector(p);
        if (sel.isEmpty) continue;
        final next = <dom.Element>[];
        for (final el in current) {
          try {
            next.addAll(el.querySelectorAll(sel));
          } catch (_) {}
        }
        current = next;
        if (current.isEmpty) break;
      }
      if (current.isNotEmpty) return current;
    }
    return const [];
  }

  static List<CmsVideo> _xyqParseVideos(
    String html,
    Map<String, dynamic> rule,
    String origin, {
    bool isSearch = false,
    bool isHome = false,
  }) {
    String pick(List<String> keys, String fallback) {
      for (final k in keys) {
        final v = (rule[k] ?? '').toString().trim();
        if (v.isNotEmpty) return v;
      }
      return fallback;
    }

    final listSel = isSearch
        ? pick(['搜索列表数组规则', '分类列表数组规则', '列表数组规则'], '')
        : isHome
            ? pick(['首页片单列表数组规则', '首页列表数组规则', '分类列表数组规则', '列表数组规则'], '')
            : pick(['分类列表数组规则', '列表数组规则'], '');
    if (listSel.isEmpty) return const [];
    final doc = html_parser.parse(html);
    final body = doc.body;
    if (body == null) return const [];

    final nodes = _jsoupSelectAll(body, listSel);
    final titleR = isSearch
        ? pick(['搜索片单标题', '分类片单标题', '标题规则'], 'a&&title||a&&Text')
        : isHome
            ? pick(['首页片单标题', '分类片单标题', '标题规则'], 'a&&title||a&&Text')
            : pick(['分类片单标题', '标题规则'], 'a&&title||a&&Text');
    final picR = isSearch
        ? pick(['搜索片单图片', '分类片单图片', '图片规则'],
            'img&&data-original||img&&data-src||img&&src')
        : isHome
            ? pick(['首页片单图片', '分类片单图片', '图片规则'],
                'img&&data-original||img&&data-src||img&&src')
            : pick(['分类片单图片', '图片规则'],
                'img&&data-original||img&&data-src||img&&src');
    final remR = isSearch
        ? pick(['搜索片单副标题', '分类片单副标题', '集数规则'], '')
        : isHome
            ? pick(['首页片单副标题', '分类片单副标题', '集数规则'], '')
            : pick(['分类片单副标题', '集数规则'], '');
    final linkR = isSearch
        ? pick(['搜索片单链接', '分类片单链接', '链接规则'], 'a&&href')
        : isHome
            ? pick(['首页片单链接', '分类片单链接', '链接规则'], 'a&&href')
            : pick(['分类片单链接', '链接规则'], 'a&&href');
    final pre = isSearch
        ? pick(['搜索片单链接加前缀', '分类片单链接加前缀', '链接前缀'], '')
        : isHome
            ? pick(['首页片单链接加前缀', '分类片单链接加前缀', '链接前缀'], '')
            : pick(['分类片单链接加前缀', '链接前缀'], '');
    final suf = isSearch
        ? pick(['搜索片单链接加后缀', '分类片单链接加后缀', '链接后缀'], '')
        : isHome
            ? pick(['首页片单链接加后缀', '分类片单链接加后缀', '链接后缀'], '')
            : pick(['分类片单链接加后缀', '链接后缀'], '');

    final out = <CmsVideo>[];
    final seen = <String>{};
    for (final el in nodes) {
      final title = _stripHtml(_jsoupSelectValue(el, titleR));
      final rawHref = _jsoupSelectValue(el, linkR);
      if (title.isEmpty || rawHref.isEmpty) continue;
      final id = _resolveHref(origin, rawHref, prefix: pre, suffix: suf);
      if (!seen.add(id)) continue;
      final pic = _safePic(origin, _jsoupSelectValue(el, picR));
      final rem = remR.isEmpty ? '' : _stripHtml(_jsoupSelectValue(el, remR));
      out.add(CmsVideo(id: id, title: title, poster: pic, remarks: rem));
    }
    return out;
  }

  static Future<(List<CmsCategory>, CmsListing)> _xyqHome(
    CmsSite site,
    Map<String, dynamic> rule,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    final cats = <CmsCategory>[];
    final rawNames = (rule['分类名称'] ?? '').toString().trim();
    final rawVals = (rule['分类值'] ?? rule['分类名称替换词'] ?? '').toString().trim();
    final names = rawNames.isEmpty ? const <String>[] : rawNames.split('&');
    final vals = rawVals.isEmpty ? const <String>[] : rawVals.split('&');
    for (var i = 0; i < names.length; i++) {
      final n = names[i].trim();
      final v = i < vals.length && vals[i].trim().isNotEmpty ? vals[i].trim() : n;
      if (n.isNotEmpty && v.isNotEmpty) {
        cats.add(CmsCategory(id: v, name: n));
      }
    }
    if (cats.isEmpty) {
      cats.addAll(const [
        CmsCategory(id: '1', name: '电影'),
        CmsCategory(id: '2', name: '电视剧'),
        CmsCategory(id: '3', name: '综艺'),
        CmsCategory(id: '4', name: '动漫'),
      ]);
    }

    var videos = const <CmsVideo>[];
    final homeUrl = _resolveHref(origin, (rule['首页推荐链接'] ?? origin).toString());
    if (homeUrl.startsWith('http')) {
      try {
        final html = await fetchText(homeUrl, headers: headers);
        _checkChallenge(html);
        videos = _xyqParseVideos(html, rule, origin, isHome: true);
      } catch (e) {
        if (e is FormatException) rethrow;
      }
    }
    if (videos.isEmpty && cats.isNotEmpty) {
      videos = (await _xyqCategory(site, rule, cats.first.id, 1, fetchText)).videos;
    }
    return (cats, CmsListing(page: 1, pageCount: videos.isEmpty ? 1 : 2, videos: videos));
  }

  static Future<CmsListing> _xyqCategory(
    CmsSite site,
    Map<String, dynamic> rule,
    String categoryId,
    int page,
    CspHttpTextFetcher fetchText, {
    CmsFilter? filter,
  }) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    final tpl = (rule['分类链接'] ?? '').toString().trim();
    if (tpl.isEmpty) return const CmsListing();
    final url = _resolveHref(
      origin,
      _expandUrlTemplate(
        tpl,
        cateId: categoryId,
        page: page < 1 ? 1 : page,
        area: filter != null && filter.area != '全部' ? filter.area : '',
        year: filter != null && filter.year != '全部' ? filter.year : '',
        clazz: filter != null && filter.genreLabel != '全部' ? filter.genreLabel : '',
      ),
    );
    if (!url.startsWith('http')) return const CmsListing();
    final html = await fetchText(url, headers: headers);
    _checkChallenge(html);
    final videos = _xyqParseVideos(html, rule, origin);
    return CmsListing(
      page: page < 1 ? 1 : page,
      pageCount: videos.isNotEmpty ? page + 1 : page,
      videos: videos,
    );
  }

  static Future<CmsListing> _xyqSearch(
    CmsSite site,
    Map<String, dynamic> rule,
    String keyword,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    final tpl = (rule['搜索链接'] ?? '').toString().trim();
    if (tpl.isEmpty) return const CmsListing();
    final url = _resolveHref(
      origin,
      _expandUrlTemplate(tpl.split(';').first, wd: keyword, page: page < 1 ? 1 : page),
    );
    if (!url.startsWith('http')) return const CmsListing();
    final html = await fetchText(url, headers: headers);
    _checkChallenge(html);
    if (html.trimLeft().startsWith('{')) {
      try {
        final decoded = jsonDecode(html);
        final list = decoded is Map ? (decoded['list'] ?? decoded['data']) : null;
        if (list is List) {
          final pre = (rule['搜索片单链接加前缀'] ?? rule['链接前缀'] ?? '').toString();
          final suf = (rule['搜索片单链接加后缀'] ?? rule['链接后缀'] ?? '').toString();
          final videos = <CmsVideo>[];
          for (final item in list.whereType<Map>()) {
            final title = (item['name'] ?? item['vod_name'] ?? '').toString().trim();
            final rawId = (item['id'] ?? item['vod_id'] ?? '').toString().trim();
            if (title.isEmpty || rawId.isEmpty) continue;
            videos.add(CmsVideo(
              id: _resolveHref(origin, rawId, prefix: pre, suffix: suf),
              title: title,
              poster: _safePic(origin, (item['pic'] ?? item['vod_pic'] ?? '').toString()),
              remarks: (item['remarks'] ?? item['vod_remarks'] ?? '').toString().trim(),
            ));
          }
          if (videos.isNotEmpty) {
            return CmsListing(page: page, pageCount: 1, videos: videos);
          }
        }
      } catch (_) {}
    }
    final videos = _xyqParseVideos(html, rule, origin, isSearch: true);
    return CmsListing(page: page, pageCount: 1, videos: videos);
  }

  static Future<CmsVideo> _xyqDetail(
    CmsSite site,
    Map<String, dynamic> rule,
    CmsVideo fallback,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    final url = _resolveHref(origin, fallback.id);
    if (!url.startsWith('http')) return fallback;
    final html = await fetchText(url, headers: headers);
    _checkChallenge(html);
    final doc = html_parser.parse(html);
    final body = doc.body;
    if (body == null) return fallback;

    final tabSel = (rule['线路列表数组规则'] ?? '.module-tab-item').toString();
    final tabTitleR = (rule['线路标题'] ?? 'Text').toString();
    final playSel = (rule['播放列表数组规则'] ?? '.module-play-list').toString();
    final epSel = (rule['选集列表数组规则'] ?? 'a').toString();
    final epTitleR = (rule['选集标题'] ?? 'a&&Text').toString();
    final epLinkR = (rule['选集链接'] ?? 'a&&href').toString();
    final epPre = (rule['选集链接加前缀'] ?? '').toString();
    final epSuf = (rule['选集链接加后缀'] ?? '').toString();

    final tabEls = _jsoupSelectAll(body, tabSel);
    final tabNames = [
      for (final t in tabEls) _stripHtml(_jsoupSelectValue(t, tabTitleR)),
    ].where((s) => s.isNotEmpty).toList();

    final playEls = _jsoupSelectAll(body, playSel);
    final lines = <CmsLine>[];
    for (var i = 0; i < playEls.length; i++) {
      final epEls = _jsoupSelectAll(playEls[i], epSel);
      final episodes = <CmsEpisode>[];
      for (var j = 0; j < epEls.length; j++) {
        final rawHref = _jsoupSelectValue(epEls[j], epLinkR);
        if (rawHref.isEmpty ||
            rawHref.startsWith('javascript:') ||
            rawHref.startsWith('magnet:')) {
          continue;
        }
        final epName = _stripHtml(_jsoupSelectValue(epEls[j], epTitleR));
        episodes.add(CmsEpisode(
          name: epName.isEmpty ? '第${j + 1}集' : epName,
          url: _resolveHref(origin, rawHref, prefix: epPre, suffix: epSuf),
          headers: headers,
        ));
      }
      if (episodes.isNotEmpty) {
        lines.add(CmsLine(
          name: i < tabNames.length ? tabNames[i] : '线路 ${i + 1}',
          episodes: episodes,
        ));
      }
    }

    final descSel = (rule['简介详情'] ?? rule['详情内容'] ?? '.video-info-content&&Text').toString();
    final yearSel = (rule['年代详情'] ?? '').toString();
    final areaSel = (rule['地区详情'] ?? '').toString();
    final actorSel = (rule['演员详情'] ?? '').toString();
    final desc = _stripHtml(_jsoupSelectValue(body, descSel));
    final year = yearSel.isEmpty ? '' : _stripHtml(_jsoupSelectValue(body, yearSel));
    final area = areaSel.isEmpty ? '' : _stripHtml(_jsoupSelectValue(body, areaSel));
    final actor = actorSel.isEmpty ? '' : _stripHtml(_jsoupSelectValue(body, actorSel));
    return CmsVideo(
      id: fallback.id,
      title: fallback.title,
      poster: fallback.poster,
      remarks: fallback.remarks,
      year: year.isEmpty ? fallback.year : year,
      area: area.isEmpty ? fallback.area : area,
      actor: actor.isEmpty ? fallback.actor : actor,
      description: desc.isEmpty ? fallback.description : desc,
      tag: fallback.tag,
      lines: lines.isEmpty ? fallback.lines : lines,
    );
  }

  // ===========================================================================
  // 3. XPath Engine (lightweight XPath -> package:html DOM conversion)
  // ===========================================================================

  static (String, String) _xpathToCssAndAttr(String rawXpath) {
    var xp = rawXpath.trim();
    if (xp.isEmpty) return ('', 'text');
    // Unwrap `concat('prefix', //xpath)` if simple
    final concatM = RegExp(r'^concat\((.+)\)$').firstMatch(xp);
    if (concatM != null) {
      for (final piece in concatM.group(1)!.split(',')) {
        final t = piece.trim();
        if (t.startsWith('/') || t.startsWith('.')) {
          xp = t;
          break;
        }
      }
    }
    var attr = 'text';
    if (xp.endsWith('/text()')) {
      xp = xp.substring(0, xp.length - 7);
      attr = 'text';
    } else {
      final attrM = RegExp(r'/@([A-Za-z0-9_:-]+)$').firstMatch(xp);
      if (attrM != null) {
        attr = attrM.group(1)!;
        xp = xp.substring(0, attrM.start);
      }
    }
    xp = xp.replaceFirst(RegExp(r'^\.?//+'), '');
    final steps = xp.split(RegExp(r'/+'));
    final cssParts = <String>[];
    for (var s in steps) {
      if (s.isEmpty || s == '.') continue;
      // Convert `tag[contains(@class, 'foo')]` -> `tag.foo`
      s = s.replaceAllMapped(
        RegExp(r'''\[\s*contains\(\s*@class\s*,\s*['"]([^'"]+)['"]\s*\)\s*\]'''),
        (m) => '.${m.group(1)!.trim().split(RegExp(r'\s+')).join('.')}',
      );
      // Convert `tag[@class='foo bar']` -> `tag.foo.bar`
      s = s.replaceAllMapped(
        RegExp(r'''\[\s*@class\s*=\s*['"]([^'"]+)['"]\s*\]'''),
        (m) => '.${m.group(1)!.trim().split(RegExp(r'\s+')).join('.')}',
      );
      // Convert `tag[@id='foo']` -> `tag#foo`
      s = s.replaceAllMapped(
        RegExp(r'''\[\s*@id\s*=\s*['"]([^'"]+)['"]\s*\]'''),
        (m) => '#${m.group(1)!.trim()}',
      );
      // Convert `tag[1]` -> `tag:nth-of-type(1)`
      s = s.replaceAllMapped(
        RegExp(r'\[(\d+)\]'),
        (m) => ':nth-of-type(${m.group(1)})',
      );
      // Convert remaining `[@attr='val']` -> `[attr="val"]`
      s = s.replaceAllMapped(
        RegExp(r'''\[\s*@([A-Za-z0-9_:-]+)\s*=\s*['"]([^'"]+)['"]\s*\]'''),
        (m) => '[${m.group(1)}="${m.group(2)}"]',
      );
      if (s == '*') s = '';
      if (s.isNotEmpty) cssParts.add(s);
    }
    return (cssParts.join(' '), attr);
  }

  static List<dom.Element> _xpathNodes(dom.Element root, String rawXpath) {
    final (css, _) = _xpathToCssAndAttr(rawXpath);
    if (css.isEmpty) return const [];
    try {
      return root.querySelectorAll(css);
    } catch (_) {
      return const [];
    }
  }

  static String _xpathString(dom.Element root, String rawXpath, {String regexGroup = ''}) {
    if (rawXpath.trim().isEmpty) return '';
    final (css, attr) = _xpathToCssAndAttr(rawXpath);
    dom.Element? el = root;
    if (css.isNotEmpty) {
      try {
        el = root.querySelector(css);
      } catch (_) {
        el = null;
      }
    }
    if (el == null) return '';
    var val = attr == 'text' ? el.text.trim() : (el.attributes[attr] ?? '').trim();
    if (val.isNotEmpty && regexGroup.trim().isNotEmpty) {
      final m = RegExp(regexGroup.trim()).firstMatch(val);
      if (m != null && m.groupCount >= 1) val = m.group(1) ?? val;
    }
    return val;
  }

  static List<CmsVideo> _xpathParseVideos(
    String html,
    Map<String, dynamic> rule,
    String origin, {
    required String prefixKey,
  }) {
    final nodeXp = (rule['${prefixKey}VodNode'] ?? rule['scVodNode'] ?? rule['homeVodNode'] ?? '').toString();
    if (nodeXp.trim().isEmpty) return const [];
    final doc = html_parser.parse(html);
    final body = doc.body;
    if (body == null) return const [];

    final nodes = _xpathNodes(body, nodeXp);
    final nameXp = (rule['${prefixKey}VodName'] ?? rule['scVodName'] ?? rule['homeVodName'] ?? '').toString();
    final idXp = (rule['${prefixKey}VodId'] ?? rule['scVodId'] ?? rule['homeVodId'] ?? '').toString();
    final idR = (rule['${prefixKey}VodIdR'] ?? rule['scVodIdR'] ?? rule['homeVodIdR'] ?? '').toString();
    final imgXp = (rule['${prefixKey}VodImg'] ?? rule['scVodImg'] ?? rule['homeVodImg'] ?? '').toString();
    final markXp = (rule['${prefixKey}VodMark'] ?? rule['scVodMark'] ?? rule['homeVodMark'] ?? '').toString();

    final out = <CmsVideo>[];
    for (final el in nodes) {
      final title = _stripHtml(_xpathString(el, nameXp));
      final id = _xpathString(el, idXp, regexGroup: idR);
      if (title.isEmpty || id.isEmpty) continue;
      final pic = _safePic(origin, _xpathString(el, imgXp));
      final rem = _stripHtml(_xpathString(el, markXp));
      out.add(CmsVideo(id: id, title: title, poster: pic, remarks: rem));
    }
    return out;
  }

  static Future<(List<CmsCategory>, CmsListing)> _xpathHome(
    CmsSite site,
    Map<String, dynamic> rule,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    final cats = <CmsCategory>[];
    final manual = rule['cateManual'];
    if (manual is Map) {
      manual.forEach((k, v) {
        final n = k.toString().trim();
        final id = v.toString().trim();
        if (n.isNotEmpty && id.isNotEmpty) cats.add(CmsCategory(id: id, name: n));
      });
    }
    var videos = const <CmsVideo>[];
    final homeUrl = _resolveHref(origin, (rule['homeUrl'] ?? origin).toString());
    if (homeUrl.startsWith('http')) {
      try {
        final html = await fetchText(homeUrl, headers: headers);
        _checkChallenge(html);
        videos = _xpathParseVideos(html, rule, origin, prefixKey: 'home');
      } catch (e) {
        if (e is FormatException) rethrow;
      }
    }
    if (videos.isEmpty && cats.isNotEmpty) {
      videos = (await _xpathCategory(site, rule, cats.first.id, 1, fetchText)).videos;
    }
    return (cats, CmsListing(page: 1, pageCount: videos.isEmpty ? 1 : 2, videos: videos));
  }

  static Future<CmsListing> _xpathCategory(
    CmsSite site,
    Map<String, dynamic> rule,
    String categoryId,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    final tpl = (rule['cateUrl'] ?? '').toString().trim();
    if (tpl.isEmpty) return const CmsListing();
    final url = _resolveHref(
      origin,
      _expandUrlTemplate(tpl, cateId: categoryId, page: page < 1 ? 1 : page),
    );
    if (!url.startsWith('http')) return const CmsListing();
    final html = await fetchText(url, headers: headers);
    _checkChallenge(html);
    final videos = _xpathParseVideos(html, rule, origin, prefixKey: 'cate');
    return CmsListing(
      page: page < 1 ? 1 : page,
      pageCount: videos.isNotEmpty ? page + 1 : page,
      videos: videos,
    );
  }

  static Future<CmsListing> _xpathSearch(
    CmsSite site,
    Map<String, dynamic> rule,
    String keyword,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    final tpl = (rule['searchUrl'] ?? '').toString().trim();
    if (tpl.isEmpty) return const CmsListing();
    final url = _resolveHref(
      origin,
      tpl.replaceAll('{wd}', Uri.encodeQueryComponent(keyword)).replaceAll('{pg}', '$page'),
    );
    if (!url.startsWith('http')) return const CmsListing();
    final raw = await fetchText(url, headers: headers);
    _checkChallenge(raw);
    if ('${rule['scVodNode'] ?? ''}'.startsWith('json:') || raw.trimLeft().startsWith('{')) {
      try {
        final doc = jsonDecode(raw);
        final list = doc is Map ? (doc['list'] ?? doc['data']) : null;
        if (list is List) {
          final videos = <CmsVideo>[];
          for (final it in list.whereType<Map>()) {
            final id = (it['id'] ?? it['vod_id'] ?? '').toString().trim();
            final name = (it['name'] ?? it['vod_name'] ?? '').toString().trim();
            if (id.isNotEmpty && name.isNotEmpty) {
              videos.add(CmsVideo(
                id: id,
                title: name,
                poster: _safePic(origin, (it['pic'] ?? it['vod_pic'] ?? '').toString()),
              ));
            }
          }
          if (videos.isNotEmpty) return CmsListing(page: 1, pageCount: 1, videos: videos);
        }
      } catch (_) {}
    }
    final videos = _xpathParseVideos(raw, rule, origin, prefixKey: 'sc');
    return CmsListing(page: page, pageCount: 1, videos: videos);
  }

  static Future<CmsVideo> _xpathDetail(
    CmsSite site,
    Map<String, dynamic> rule,
    CmsVideo fallback,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _originOf(rule);
    final headers = _headersForRule(site, rule, refererOrigin: origin);
    final dtTpl = (rule['dtUrl'] ?? '{vid}').toString();
    final detailUrl = _resolveHref(origin, dtTpl.replaceAll('{vid}', fallback.id));
    if (!detailUrl.startsWith('http')) return fallback;
    final html = await fetchText(detailUrl, headers: headers);
    _checkChallenge(html);
    final doc = html_parser.parse(html);
    final body = doc.body;
    if (body == null) return fallback;

    final fromNodes = _xpathNodes(body, (rule['dtFromNode'] ?? '').toString());
    final fromNameXp = (rule['dtFromName'] ?? '/text()').toString();
    final tabNames = [
      for (final f in fromNodes) _stripHtml(_xpathString(f, fromNameXp)),
    ].where((s) => s.isNotEmpty).toList();

    final urlNodes = _xpathNodes(body, (rule['dtUrlNode'] ?? '').toString());
    final subXp = (rule['dtUrlSubNode'] ?? '//a').toString();
    final idXp = (rule['dtUrlId'] ?? '/@href').toString();
    final idR = (rule['dtUrlIdR'] ?? '').toString();
    final epNameXp = (rule['dtUrlName'] ?? '/text()').toString();
    final playTpl = (rule['playUrl'] ?? '{playUrl}').toString();

    final lines = <CmsLine>[];
    for (var i = 0; i < urlNodes.length; i++) {
      final epEls = _xpathNodes(urlNodes[i], subXp);
      final episodes = <CmsEpisode>[];
      for (var j = 0; j < epEls.length; j++) {
        final pid = _xpathString(epEls[j], idXp, regexGroup: idR);
        if (pid.isEmpty || pid.startsWith('javascript:')) continue;
        final epName = _stripHtml(_xpathString(epEls[j], epNameXp));
        final epUrl = _resolveHref(origin, playTpl.replaceAll('{playUrl}', pid));
        episodes.add(CmsEpisode(
          name: epName.isEmpty ? '第${j + 1}集' : epName,
          url: epUrl,
          headers: headers,
        ));
      }
      if (episodes.isNotEmpty) {
        lines.add(CmsLine(
          name: i < tabNames.length ? tabNames[i] : '线路 ${i + 1}',
          episodes: episodes,
        ));
      }
    }

    final desc = _stripHtml(_xpathString(body, (rule['dtDesc'] ?? '').toString()));
    return CmsVideo(
      id: fallback.id,
      title: fallback.title,
      poster: fallback.poster,
      remarks: fallback.remarks,
      year: fallback.year,
      area: fallback.area,
      actor: fallback.actor,
      description: desc.isEmpty ? fallback.description : desc,
      tag: fallback.tag,
      lines: lines.isEmpty ? fallback.lines : lines,
    );
  }

  // ===========================================================================
  // 4. App API Engine (`AppYsV2`, `AppV2`, `AppGet`, `AppRJ`, `AppQi`, `AppFox`,
  //    `AppShark`, `AppTT`, `Hxq`, `Market`, etc. — zero JAR dependency)
  // ===========================================================================

  static Future<({
    String baseUrl,
    String dataKey,
    String dataIv,
    String parseUrl,
    Map<String, String> headers,
  })> _loadAppConfig(CmsSite site, CspHttpTextFetcher fetchText) async {
    var baseUrl = '';
    var dataKey = '';
    var dataIv = '';
    var parseUrl = '';
    final headers = <String, String>{...site.headers};

    void absorbMap(Map<String, dynamic> map) {
      if (baseUrl.isEmpty) {
        for (final k in const [
          'url',
          'api',
          'host',
          'site',
          'siteUrl',
          'site_url',
          'domain',
          'server',
          'baseUrl',
          'base_url',
        ]) {
          final v = map[k];
          if (v is String) {
            final norm = _normalizeUrlToken(v);
            if (norm.isNotEmpty) {
              baseUrl = norm;
              break;
            }
          }
        }
      }
      if (dataKey.isEmpty) {
        dataKey = (map['dataKey'] ?? map['aesKey'] ?? map['key'] ?? '')
            .toString()
            .trim();
      }
      if (dataIv.isEmpty) {
        dataIv = (map['dataIv'] ?? map['aesIv'] ?? map['iv'] ?? '')
            .toString()
            .trim();
      }
      if (parseUrl.isEmpty) {
        parseUrl = (map['parseUrl'] ?? map['parse'] ?? map['jx'] ?? '')
            .toString()
            .trim();
      }
      final ua = (map['ua'] ?? map['User-Agent'] ?? '').toString().trim();
      if (ua.isNotEmpty) headers['User-Agent'] = ua;
      if (map['headers'] is Map) {
        (map['headers'] as Map).forEach((k, v) {
          if (k != null && v != null) {
            headers[k.toString()] = v.toString();
          }
        });
      }
    }

    final ext = site.ext.trim();
    final jsonExt = _tryDecodeJsonExtObject(ext);
    if (jsonExt != null) {
      absorbMap(jsonExt);
    } else {
      final parts = ext.split(RegExp(r'\$\$\$|\$'));
      for (final p in parts) {
        final norm = _normalizeUrlToken(p);
        if (norm.isNotEmpty && baseUrl.isEmpty) {
          baseUrl = norm;
        } else if (baseUrl.isNotEmpty && p.trim().length == 16) {
          if (dataKey.isEmpty) {
            dataKey = p.trim();
          } else if (dataIv.isEmpty) {
            dataIv = p.trim();
          }
        }
      }
      if (baseUrl.isEmpty) {
        baseUrl = _extractHttpUrlFromExt(ext);
      }
    }

    // If `ext` points to a remote `.json` config file, load it once.
    final parsedUri = Uri.tryParse(baseUrl);
    if (parsedUri != null &&
        parsedUri.path.toLowerCase().endsWith('.json') &&
        !parsedUri.path.toLowerCase().contains('provide/vod')) {
      try {
        final remoteText = await fetchText(baseUrl, headers: headers);
        final remoteMap = parseLenientJsonObject(remoteText);
        baseUrl = '';
        absorbMap(remoteMap);
      } catch (_) {}
    }

    if (baseUrl.isEmpty) {
      throw const FormatException('缺少 App 接口地址配置');
    }
    return (
      baseUrl: baseUrl,
      dataKey: dataKey,
      dataIv: dataIv,
      parseUrl: parseUrl,
      headers: headers,
    );
  }

  static Uint8List _aesKey16(String keyStr) {
    final src = utf8.encode(keyStr);
    final out = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      out[i] = i < src.length ? (src[i] & 0xFF) : 0x30;
    }
    return out;
  }

  static String _unwrapAppPayload(
    String raw, {
    required String dataKey,
    required String dataIv,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.startsWith('<')) return trimmed;
    if (dataKey.isEmpty) return trimmed;
    try {
      final decoded = jsonDecode(CmsParser.stripJsonComments(trimmed));
      if (decoded is Map && decoded['data'] is String) {
        final cipherText = (decoded['data'] as String).trim();
        if (cipherText.length >= 16 &&
            !cipherText.startsWith('{') &&
            !cipherText.startsWith('[')) {
          var b64 = cipherText.replaceAll('-', '+').replaceAll('_', '/');
          while (b64.length % 4 != 0) {
            b64 += '=';
          }
          final plainBytes = CmsParser.aes128CbcDecryptBytes(
            base64Decode(b64),
            _aesKey16(dataKey),
            _aesKey16(dataIv.isNotEmpty ? dataIv : dataKey),
          );
          if (plainBytes != null && plainBytes.isNotEmpty) {
            final plainText = utf8.decode(plainBytes, allowMalformed: true).trim();
            final inner = jsonDecode(CmsParser.stripJsonComments(plainText));
            final mutable = Map<String, dynamic>.from(decoded);
            mutable['data'] = inner;
            return jsonEncode(mutable);
          }
        }
      }
    } catch (_) {}
    return trimmed;
  }

  static Uri _appUri(
    String baseUrl,
    Map<String, String> params, {
    String subPath = '',
  }) {
    final base = Uri.parse(baseUrl);
    final nextPath = subPath.isEmpty
        ? base.path
        : '${base.path.endsWith('/') ? base.path : '${base.path}/'}$subPath';
    return base.replace(
      path: nextPath,
      queryParameters: {
        ...base.queryParameters,
        ...params,
      },
    );
  }

  static (List<CmsCategory>, CmsListing) _parseAppHomeJson(String raw) {
    final cats = CmsParser.parseCategories(raw);
    var listing = CmsParser.parseListing(raw);
    if (cats.isNotEmpty && listing.videos.isNotEmpty) {
      return (cats, listing);
    }
    try {
      final decoded = jsonDecode(CmsParser.stripJsonComments(raw));
      if (decoded is Map) {
        final data = decoded['data'];
        if (data is Map) {
          final parsedCats = cats.isNotEmpty
              ? cats
              : CmsParser.parseCategories(jsonEncode({
                  'class': data['type_list'] ??
                      data['typelist'] ??
                      data['class'] ??
                      data['list'],
                }));
          final rawVods = data['recommend_list'] ??
              data['vod_list'] ??
              data['list'] ??
              data['videos'];
          if (listing.videos.isEmpty && rawVods is List) {
            listing = CmsParser.parseListing(jsonEncode({'list': rawVods}));
          }
          return (parsedCats, listing);
        }
      }
    } catch (_) {}
    return (cats, listing);
  }

  static Future<(List<CmsCategory>, CmsListing)> _appHome(
    CmsSite site,
    CspHttpTextFetcher fetchText,
  ) async {
    final cfg = await _loadAppConfig(site, fetchText);
    final lowerUrl = cfg.baseUrl.toLowerCase();
    final stem = _stripApiSuffixes(site.api);
    final key = _cacheKey(site);

    if (lowerUrl.contains('api.php/v1.vod')) {
      final results = await Future.wait([
        fetchText(
          _appUri(cfg.baseUrl, {}, subPath: 'types').toString(),
          headers: cfg.headers,
        ),
        fetchText(
          _appUri(cfg.baseUrl, {'limit': '20', 'page': '1'}).toString(),
          headers: cfg.headers,
        ),
      ]);
      _appProtocolCache[key] = 'v1vod';
      return (
        CmsParser.parseCategories(_unwrapAppPayload(results[0], dataKey: cfg.dataKey, dataIv: cfg.dataIv)),
        CmsParser.parseListing(_unwrapAppPayload(results[1], dataKey: cfg.dataKey, dataIv: cfg.dataIv)),
      );
    }

    if (lowerUrl.contains('api.php/app') || lowerUrl.contains('xgapp.php')) {
      final results = await Future.wait([
        fetchText(
          _appUri(cfg.baseUrl, {}, subPath: 'nav').toString(),
          headers: cfg.headers,
        ),
        fetchText(
          _appUri(cfg.baseUrl, {'pg': '1'}, subPath: 'video').toString(),
          headers: cfg.headers,
        ),
      ]);
      _appProtocolCache[key] = 'appv2';
      return (
        CmsParser.parseCategories(_unwrapAppPayload(results[0], dataKey: cfg.dataKey, dataIv: cfg.dataIv)),
        CmsParser.parseListing(_unwrapAppPayload(results[1], dataKey: cfg.dataKey, dataIv: cfg.dataIv)),
      );
    }

    // Try AppGet protocol first for `csp_AppGet*`, `getappapi`, or AES `dataKey` configs.
    if (stem.startsWith('csp_appget') ||
        lowerUrl.contains('getappapi') ||
        cfg.dataKey.isNotEmpty) {
      try {
        final initUrl = lowerUrl.contains('getappapi')
            ? cfg.baseUrl
            : _appUri(cfg.baseUrl, {}, subPath: 'api.php/getappapi.index/initV119')
                .toString();
        final raw = await fetchText(initUrl, headers: cfg.headers);
        final unwrapped =
            _unwrapAppPayload(raw, dataKey: cfg.dataKey, dataIv: cfg.dataIv);
        final (cats, listing) = _parseAppHomeJson(unwrapped);
        if (cats.isNotEmpty || listing.videos.isNotEmpty) {
          _appProtocolCache[key] = 'appget';
          return (cats, listing);
        }
      } catch (_) {}
    }

    // Standard MacCMS JSON endpoint (`ac=list` + `ac=detail`)
    try {
      final results = await Future.wait([
        fetchText(
          _appUri(cfg.baseUrl, {'ac': 'list'}).toString(),
          headers: cfg.headers,
        ),
        fetchText(
          _appUri(cfg.baseUrl, {'ac': 'detail'}).toString(),
          headers: cfg.headers,
        ),
      ]);
      final rawCats =
          _unwrapAppPayload(results[0], dataKey: cfg.dataKey, dataIv: cfg.dataIv);
      final rawList =
          _unwrapAppPayload(results[1], dataKey: cfg.dataKey, dataIv: cfg.dataIv);
      final cats = CmsParser.parseCategories(rawCats);
      final listing = CmsParser.parseListing(rawList);
      if (cats.isNotEmpty || listing.videos.isNotEmpty) {
        _appProtocolCache[key] = 'maccms';
        return (cats, listing);
      }
    } catch (_) {}

    // Fallback to AppV2 `/api.php/app/nav` + `/video`
    try {
      final appBase = lowerUrl.contains('api.php')
          ? cfg.baseUrl
          : _appUri(cfg.baseUrl, {}, subPath: 'api.php/app').toString();
      final results = await Future.wait([
        fetchText(
          _appUri(appBase, {}, subPath: 'nav').toString(),
          headers: cfg.headers,
        ),
        fetchText(
          _appUri(appBase, {'pg': '1'}, subPath: 'video').toString(),
          headers: cfg.headers,
        ),
      ]);
      final cats = CmsParser.parseCategories(
          _unwrapAppPayload(results[0], dataKey: cfg.dataKey, dataIv: cfg.dataIv));
      final listing = CmsParser.parseListing(
          _unwrapAppPayload(results[1], dataKey: cfg.dataKey, dataIv: cfg.dataIv));
      if (cats.isNotEmpty || listing.videos.isNotEmpty) {
        _appProtocolCache[key] = 'appv2';
        return (cats, listing);
      }
    } catch (_) {}

    throw const FormatException('无法连接该 App 片源接口');
  }

  static Future<CmsListing> _appCategory(
    CmsSite site,
    String categoryId,
    int page,
    CspHttpTextFetcher fetchText, {
    CmsFilter? filter,
  }) async {
    final cfg = await _loadAppConfig(site, fetchText);
    final pg = (page < 1 ? 1 : page).toString();
    final proto = _appProtocolCache[_cacheKey(site)] ??
        (cfg.baseUrl.toLowerCase().contains('api.php/v1.vod')
            ? 'v1vod'
            : (cfg.baseUrl.toLowerCase().contains('api.php/app') ||
                    cfg.baseUrl.toLowerCase().contains('xgapp.php'))
                ? 'appv2'
                : (_stripApiSuffixes(site.api).startsWith('csp_appget') ||
                        cfg.dataKey.isNotEmpty)
                    ? 'appget'
                    : 'maccms');
    final extra = <String, String>{
      if (filter != null && filter.area.isNotEmpty && filter.area != '全部')
        'area': filter.area,
      if (filter != null && filter.year.isNotEmpty && filter.year != '全部')
        'year': filter.year,
      if (filter != null &&
          filter.genreLabel.isNotEmpty &&
          filter.genreLabel != '全部')
        'class': filter.genreLabel,
    };

    final Uri uri;
    if (proto == 'v1vod') {
      uri = _appUri(cfg.baseUrl, {
        'page': pg,
        'limit': '20',
        if (categoryId.isNotEmpty) 'type': categoryId,
        if (categoryId.isNotEmpty) 'tid': categoryId,
        ...extra,
      });
    } else if (proto == 'appv2') {
      final appBase = cfg.baseUrl.toLowerCase().contains('api.php') ||
              cfg.baseUrl.toLowerCase().contains('xgapp.php')
          ? cfg.baseUrl
          : _appUri(cfg.baseUrl, {}, subPath: 'api.php/app').toString();
      uri = _appUri(
        appBase,
        {'pg': pg, if (categoryId.isNotEmpty) 'tid': categoryId, ...extra},
        subPath: 'video',
      );
    } else if (proto == 'appget') {
      uri = _appUri(
        cfg.baseUrl,
        {
          'type_id': categoryId,
          'page': pg,
          ...extra,
        },
        subPath: 'api.php/getappapi.index/typeFilterVodList',
      );
    } else {
      uri = _appUri(cfg.baseUrl, {
        'ac': 'detail',
        'pg': pg,
        if (categoryId.isNotEmpty) 't': categoryId,
        ...extra,
      });
    }
    final raw = await fetchText(uri.toString(), headers: cfg.headers);
    final unwrapped =
        _unwrapAppPayload(raw, dataKey: cfg.dataKey, dataIv: cfg.dataIv);
    return CmsParser.parseListing(unwrapped);
  }

  static Future<CmsListing> _appSearch(
    CmsSite site,
    String keyword,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final cfg = await _loadAppConfig(site, fetchText);
    final pg = (page < 1 ? 1 : page).toString();
    final proto = _appProtocolCache[_cacheKey(site)] ??
        (cfg.baseUrl.toLowerCase().contains('api.php/v1.vod')
            ? 'v1vod'
            : (cfg.baseUrl.toLowerCase().contains('api.php/app') ||
                    cfg.baseUrl.toLowerCase().contains('xgapp.php'))
                ? 'appv2'
                : (_stripApiSuffixes(site.api).startsWith('csp_appget') ||
                        cfg.dataKey.isNotEmpty)
                    ? 'appget'
                    : 'maccms');
    final Uri uri;
    if (proto == 'v1vod') {
      uri = _appUri(cfg.baseUrl, {'wd': keyword, 'page': pg, 'limit': '20'});
    } else if (proto == 'appv2') {
      final appBase = cfg.baseUrl.toLowerCase().contains('api.php') ||
              cfg.baseUrl.toLowerCase().contains('xgapp.php')
          ? cfg.baseUrl
          : _appUri(cfg.baseUrl, {}, subPath: 'api.php/app').toString();
      uri = _appUri(appBase, {'text': keyword, 'pg': pg}, subPath: 'search');
    } else if (proto == 'appget') {
      uri = _appUri(
        cfg.baseUrl,
        {'keywords': keyword, 'page': pg},
        subPath: 'api.php/getappapi.index/searchList',
      );
    } else {
      uri = _appUri(cfg.baseUrl, {'ac': 'detail', 'wd': keyword, 'pg': pg});
    }
    final raw = await fetchText(uri.toString(), headers: cfg.headers);
    final unwrapped =
        _unwrapAppPayload(raw, dataKey: cfg.dataKey, dataIv: cfg.dataIv);
    return CmsParser.parseListing(unwrapped);
  }

  static Future<CmsVideo> _appDetail(
    CmsSite site,
    CmsVideo fallback,
    CspHttpTextFetcher fetchText,
  ) async {
    final cfg = await _loadAppConfig(site, fetchText);
    final proto = _appProtocolCache[_cacheKey(site)] ??
        (cfg.baseUrl.toLowerCase().contains('api.php/v1.vod')
            ? 'v1vod'
            : (cfg.baseUrl.toLowerCase().contains('api.php/app') ||
                    cfg.baseUrl.toLowerCase().contains('xgapp.php'))
                ? 'appv2'
                : (_stripApiSuffixes(site.api).startsWith('csp_appget') ||
                        cfg.dataKey.isNotEmpty)
                    ? 'appget'
                    : 'maccms');
    final Uri uri;
    if (proto == 'v1vod') {
      uri = _appUri(cfg.baseUrl, {'vod_id': fallback.id}, subPath: 'detail');
    } else if (proto == 'appv2') {
      final appBase = cfg.baseUrl.toLowerCase().contains('api.php') ||
              cfg.baseUrl.toLowerCase().contains('xgapp.php')
          ? cfg.baseUrl
          : _appUri(cfg.baseUrl, {}, subPath: 'api.php/app').toString();
      uri = _appUri(appBase, {'id': fallback.id}, subPath: 'video_detail');
    } else if (proto == 'appget') {
      uri = _appUri(
        cfg.baseUrl,
        {'vod_id': fallback.id},
        subPath: 'api.php/getappapi.index/vodDetail',
      );
    } else {
      uri = _appUri(cfg.baseUrl, {'ac': 'detail', 'ids': fallback.id});
    }
    final raw = await fetchText(uri.toString(), headers: cfg.headers);
    final unwrapped =
        _unwrapAppPayload(raw, dataKey: cfg.dataKey, dataIv: cfg.dataIv);
    var listing = CmsParser.parseListing(unwrapped);
    if (listing.videos.isEmpty) {
      try {
        final decoded = jsonDecode(CmsParser.stripJsonComments(unwrapped));
        final data = decoded is Map ? decoded['data'] : null;
        if (data is Map && data['vod'] is Map) {
          final vod = Map<String, dynamic>.from(data['vod'] as Map);
          if (data['vod_play_list'] != null && vod['vod_play_list'] == null) {
            vod['vod_play_list'] = data['vod_play_list'];
          }
          listing = CmsParser.parseListing(jsonEncode({'list': [vod]}));
        }
      } catch (_) {}
    }
    if (listing.videos.isEmpty) return fallback;
    final v = listing.videos.first;
    return CmsVideo(
      id: v.id.isEmpty ? fallback.id : v.id,
      title: v.title.isEmpty ? fallback.title : v.title,
      poster: CmsParser.isBrokenPosterUrl(v.poster) ? fallback.poster : v.poster,
      remarks: v.remarks.isEmpty ? fallback.remarks : v.remarks,
      year: v.year.isEmpty ? fallback.year : v.year,
      area: v.area.isEmpty ? fallback.area : v.area,
      actor: v.actor.isEmpty ? fallback.actor : v.actor,
      description: v.description.isEmpty ? fallback.description : v.description,
      tag: v.tag.isEmpty ? fallback.tag : v.tag,
      doubanScore: v.doubanScore ?? fallback.doubanScore,
      rtScore: v.rtScore ?? fallback.rtScore,
      lines: v.lines.isEmpty ? fallback.lines : v.lines,
    );
  }

  static Future<CmsEpisode> _appResolvePlayback(
    CmsSite site,
    CmsEpisode episode,
    CspHttpTextFetcher fetchText,
  ) async {
    try {
      final cfg = await _loadAppConfig(site, fetchText);
      if (cfg.parseUrl.startsWith('http://') ||
          cfg.parseUrl.startsWith('https://')) {
        final target = '${cfg.parseUrl}${Uri.encodeComponent(episode.url)}';
        final raw = await fetchText(target, headers: cfg.headers);
        final unwrapped =
            _unwrapAppPayload(raw, dataKey: cfg.dataKey, dataIv: cfg.dataIv);
        final decoded = jsonDecode(CmsParser.stripJsonComments(unwrapped));
        if (decoded is Map) {
          final inner = decoded['data'] is Map ? decoded['data'] as Map : decoded;
          final resolvedUrl = (inner['url'] ?? '').toString().trim();
          if (resolvedUrl.startsWith('http://') ||
              resolvedUrl.startsWith('https://')) {
            return CmsEpisode(
              name: episode.name,
              url: resolvedUrl,
              headers: {...cfg.headers, ...episode.headers},
            );
          }
        }
      }
    } catch (_) {}
    return episode;
  }

  // ===========================================================================
  // 5. Jar-less HTTP T4 (`csp_T4*` with URL ext and no JAR)
  // ===========================================================================

  static Future<(List<CmsCategory>, CmsListing)> _t4Home(
    CmsSite site,
    CspHttpTextFetcher fetchText,
  ) async {
    final base = _extractHttpUrlFromExt(site.ext);
    if (base.isEmpty) throw const FormatException('T4 站点缺少接口地址');
    final raw = await fetchText(
      _appUri(base, {'filter': 'true'}).toString(),
      headers: site.headers,
    );
    final cats = CmsParser.parseCategories(raw);
    var listing = CmsParser.parseListing(raw);
    if (listing.videos.isEmpty && cats.isNotEmpty) {
      listing = await _t4Category(site, cats.first.id, 1, fetchText);
    }
    return (cats, listing);
  }

  static Future<CmsListing> _t4Category(
    CmsSite site,
    String categoryId,
    int page,
    CspHttpTextFetcher fetchText, {
    CmsFilter? filter,
  }) async {
    final base = _extractHttpUrlFromExt(site.ext);
    if (base.isEmpty) return const CmsListing();
    final filters = <String, String>{
      if (filter != null &&
          filter.genreLabel.isNotEmpty &&
          filter.genreLabel != '全部')
        'class': filter.genreLabel,
      if (filter != null && filter.area.isNotEmpty && filter.area != '全部')
        'area': filter.area,
      if (filter != null && filter.year.isNotEmpty && filter.year != '全部')
        'year': filter.year,
    };
    final raw = await fetchText(
      _appUri(base, {
        'ac': 'detail',
        't': categoryId,
        'pg': '${page < 1 ? 1 : page}',
        if (filters.isNotEmpty)
          'ext': base64Url.encode(utf8.encode(jsonEncode(filters))),
      }).toString(),
      headers: site.headers,
    );
    return CmsParser.parseListing(raw);
  }

  static Future<CmsListing> _t4Search(
    CmsSite site,
    String keyword,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final base = _extractHttpUrlFromExt(site.ext);
    if (base.isEmpty) return const CmsListing();
    final raw = await fetchText(
      _appUri(base, {
        'wd': keyword,
        'quick': 'false',
        'pg': '${page < 1 ? 1 : page}',
      }).toString(),
      headers: site.headers,
    );
    return CmsParser.parseListing(raw);
  }

  static Future<CmsVideo> _t4Detail(
    CmsSite site,
    CmsVideo fallback,
    CspHttpTextFetcher fetchText,
  ) async {
    final base = _extractHttpUrlFromExt(site.ext);
    if (base.isEmpty) return fallback;
    final raw = await fetchText(
      _appUri(base, {'ac': 'detail', 'ids': fallback.id}).toString(),
      headers: site.headers,
    );
    final listing = CmsParser.parseListing(raw);
    if (listing.videos.isEmpty) return fallback;
    final v = listing.videos.first;
    final wrappedLines = <CmsLine>[
      for (final line in v.lines)
        CmsLine(
          name: line.name,
          episodes: [
            for (final ep in line.episodes)
              ep.isDirectPlayable || ep.url.startsWith('mmshare://')
                  ? ep
                  : CmsEpisode(
                      name: ep.name,
                      url: Uri(
                        scheme: 'mmt4rule',
                        host: 'play',
                        queryParameters: {'flag': line.name, 'id': ep.url},
                      ).toString(),
                      headers: ep.headers,
                    ),
          ],
        ),
    ];
    return CmsVideo(
      id: v.id.isEmpty ? fallback.id : v.id,
      title: v.title.isEmpty ? fallback.title : v.title,
      poster: CmsParser.isBrokenPosterUrl(v.poster) ? fallback.poster : v.poster,
      remarks: v.remarks.isEmpty ? fallback.remarks : v.remarks,
      year: v.year.isEmpty ? fallback.year : v.year,
      area: v.area.isEmpty ? fallback.area : v.area,
      actor: v.actor.isEmpty ? fallback.actor : v.actor,
      description: v.description.isEmpty ? fallback.description : v.description,
      tag: v.tag.isEmpty ? fallback.tag : v.tag,
      lines: wrappedLines.isEmpty ? fallback.lines : wrappedLines,
    );
  }

  static Future<CmsEpisode> _t4ResolvePlay(
    CmsSite site,
    CmsEpisode episode,
    CspHttpTextFetcher fetchText,
  ) async {
    final base = _extractHttpUrlFromExt(site.ext);
    if (base.isEmpty) return episode;
    final params = Uri.parse(episode.url).queryParameters;
    final raw = await fetchText(
      _appUri(base, {
        'play': params['id'] ?? '',
        'flag': params['flag'] ?? '',
      }).toString(),
      headers: site.headers,
    );
    final decoded = jsonDecode(CmsParser.stripJsonComments(raw));
    if (decoded is Map) {
      final url = (decoded['url'] ?? '').toString().trim();
      if (url.isNotEmpty) {
        final hdrs = <String, String>{...site.headers};
        if (decoded['header'] is Map) {
          (decoded['header'] as Map).forEach((k, v) {
            if (k != null && v != null) hdrs[k.toString()] = v.toString();
          });
        }
        return CmsEpisode(name: episode.name, url: url, headers: hdrs);
      }
    }
    return episode;
  }

  // ===========================================================================
  // 6. Configured AList / WebDAV Engine (`csp_Alist*`, `csp_WebDAV*`)
  // ===========================================================================

  static Future<(List<CmsCategory>, CmsListing)> _alistHome(
    CmsSite site,
    CspHttpTextFetcher fetchText,
  ) async {
    final drives = _extractAlistDrivesFromExt(site.ext);
    if (drives.isEmpty) {
      throw const FormatException('请先配置 AList / WebDAV 服务器地址');
    }
    final cats = [
      for (final d in drives) CmsCategory(id: d.server, name: d.name),
    ];
    final listing = await _alistCategory(site, cats.first.id, 1, fetchText);
    return (cats, listing);
  }

  static Future<CmsListing> _alistCategory(
    CmsSite site,
    String categoryId,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final server = _normalizeUrlToken(categoryId);
    if (server.isEmpty) return const CmsListing();
    final target = _appUri(server, {'path': '/', 'page': '$page'},
        subPath: 'api/fs/list');
    try {
      final raw = await fetchText(target.toString(), headers: site.headers);
      if (raw.trimLeft().startsWith('{')) {
        final decoded = jsonDecode(CmsParser.stripJsonComments(raw));
        final content = decoded is Map && decoded['data'] is Map
            ? (decoded['data'] as Map)['content']
            : null;
        if (content is List) {
          final videos = <CmsVideo>[];
          for (final item in content.whereType<Map>()) {
            final name = (item['name'] ?? '').toString().trim();
            if (name.isEmpty) continue;
            final rawUrl = (item['raw_url'] ?? '').toString().trim();
            final isDir = item['is_dir'] == true;
            if (isDir) continue;
            final fullUrl = rawUrl.isNotEmpty
                ? rawUrl
                : _appUri(server, {}, subPath: 'd/${Uri.encodeComponent(name)}')
                    .toString();
            videos.add(CmsVideo(
              id: fullUrl,
              title: name,
              poster: (item['thumb'] ?? '').toString().trim(),
              lines: [
                CmsLine(
                  name: '直连',
                  episodes: [
                    CmsEpisode(name: name, url: fullUrl, headers: site.headers),
                  ],
                ),
              ],
            ));
          }
          return CmsListing(page: page, pageCount: 1, videos: videos);
        }
      }
    } catch (_) {}
    return const CmsListing();
  }

  static Future<CmsListing> _alistSearch(
    CmsSite site,
    String keyword,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final drives = _extractAlistDrivesFromExt(site.ext);
    if (drives.isEmpty) return const CmsListing();
    final listing = await _alistCategory(site, drives.first.server, 1, fetchText);
    final kw = keyword.toLowerCase();
    return CmsListing(
      page: 1,
      pageCount: 1,
      videos: listing.videos
          .where((v) => v.title.toLowerCase().contains(kw))
          .toList(growable: false),
    );
  }

  static Future<CmsVideo> _alistDetail(
    CmsSite site,
    CmsVideo fallback,
    CspHttpTextFetcher fetchText,
  ) async {
    if (fallback.lines.isNotEmpty) return fallback;
    if (fallback.id.startsWith('http://') || fallback.id.startsWith('https://')) {
      return CmsVideo(
        id: fallback.id,
        title: fallback.title,
        poster: fallback.poster,
        lines: [
          CmsLine(
            name: '直连',
            episodes: [
              CmsEpisode(
                name: fallback.title.isEmpty ? '正片' : fallback.title,
                url: fallback.id,
                headers: site.headers,
              ),
            ],
          ),
        ],
      );
    }
    return fallback;
  }

  // ===========================================================================
  // 7. Generic MacCMS HTML VOD Fallback (jar-less Guard VOD & adaptive HTML)
  // ===========================================================================

  static Future<(List<CmsCategory>, CmsListing)> _htmlVodHome(
    CmsSite site,
    CspHttpTextFetcher fetchText, {
    String? prefetchedHtml,
  }) async {
    final origin = _extractHttpUrlFromExt(site.ext);
    if (origin.isEmpty) throw const FormatException('站点缺少地址配置');
    final headers = {'User-Agent': _desktopUa, ...site.headers};
    final raw = prefetchedHtml ?? await fetchText(origin, headers: headers);
    _checkChallenge(raw);
    if (raw.trimLeft().startsWith('{')) {
      return _parseAppHomeJson(raw);
    }
    final doc = html_parser.parse(raw);
    final cats = <CmsCategory>[];
    final seenCat = <String>{};
    for (final a in doc.querySelectorAll('a[href]')) {
      final href = (a.attributes['href'] ?? '').trim();
      final m = RegExp(
        r'/(?:vodtype|vodshow|type|show|vod/type/id)/(\d+)',
      ).firstMatch(href);
      if (m != null) {
        final id = m.group(1)!;
        final name = a.text.trim();
        if (name.isNotEmpty && name.length <= 16 && seenCat.add(id)) {
          cats.add(CmsCategory(id: id, name: name));
        }
      }
    }
    final videos = _parseGenericHtmlCards(doc, origin);
    return (
      cats.isEmpty
          ? const [
              CmsCategory(id: '1', name: '电影'),
              CmsCategory(id: '2', name: '剧集'),
              CmsCategory(id: '3', name: '综艺'),
              CmsCategory(id: '4', name: '动漫'),
            ]
          : cats,
      CmsListing(page: 1, pageCount: videos.isEmpty ? 1 : 2, videos: videos),
    );
  }

  static List<CmsVideo> _parseGenericHtmlCards(dom.Document doc, String origin) {
    final out = <CmsVideo>[];
    final seen = <String>{};
    for (final a in doc.querySelectorAll('a[href]')) {
      final href = (a.attributes['href'] ?? '').trim();
      if (!RegExp(r'/(?:voddetail|vod/detail|detail|movie|subject|video)[/\-]')
          .hasMatch(href)) {
        continue;
      }
      final id = _resolveHref(origin, href);
      if (!seen.add(id)) continue;
      final img = a.querySelector('img') ?? a.parent?.querySelector('img');
      final title = _stripHtml(
        (a.attributes['title'] ?? img?.attributes['alt'] ?? a.text).trim(),
      );
      if (title.isEmpty) continue;
      final pic = _safePic(
        origin,
        img?.attributes['data-original'] ??
            img?.attributes['data-src'] ??
            img?.attributes['src'] ??
            '',
      );
      out.add(CmsVideo(id: id, title: title, poster: pic));
    }
    return out;
  }

  static Future<CmsListing> _htmlVodCategory(
    CmsSite site,
    String categoryId,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _extractHttpUrlFromExt(site.ext);
    if (origin.isEmpty) return const CmsListing();
    final headers = {'User-Agent': _desktopUa, ...site.headers};
    final candidates = <String>[
      _resolveHref(origin, '/vodtype/$categoryId-$page.html'),
      _resolveHref(origin, '/vodshow/$categoryId--------$page---.html'),
      _resolveHref(origin, '/index.php/vod/type/id/$categoryId/page/$page.html'),
    ];
    for (final url in candidates) {
      try {
        final raw = await fetchText(url, headers: headers);
        _checkChallenge(raw);
        if (raw.trimLeft().startsWith('{')) {
          final parsed = CmsParser.parseListing(raw);
          if (parsed.videos.isNotEmpty) return parsed;
          continue;
        }
        final videos = _parseGenericHtmlCards(html_parser.parse(raw), origin);
        if (videos.isNotEmpty) {
          return CmsListing(
            page: page,
            pageCount: page + 1,
            videos: videos,
          );
        }
      } on FormatException {
        rethrow;
      } catch (_) {}
    }
    return CmsListing(page: page, pageCount: page, videos: const []);
  }

  static Future<CmsListing> _htmlVodSearch(
    CmsSite site,
    String keyword,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _extractHttpUrlFromExt(site.ext);
    if (origin.isEmpty) return const CmsListing();
    final headers = {'User-Agent': _desktopUa, ...site.headers};
    final encoded = Uri.encodeQueryComponent(keyword);
    final candidates = <String>[
      _resolveHref(origin, '/vodsearch/-------------.html?wd=$encoded'),
      _resolveHref(origin, '/index.php/vod/search.html?wd=$encoded&page=$page'),
      _resolveHref(origin, '/search?wd=$encoded&page=$page'),
    ];
    for (final url in candidates) {
      try {
        final raw = await fetchText(url, headers: headers);
        _checkChallenge(raw);
        if (raw.trimLeft().startsWith('{')) {
          final parsed = CmsParser.parseListing(raw);
          if (parsed.videos.isNotEmpty) return parsed;
          continue;
        }
        final videos = _parseGenericHtmlCards(html_parser.parse(raw), origin);
        if (videos.isNotEmpty) {
          return CmsListing(page: page, pageCount: 1, videos: videos);
        }
      } on FormatException {
        rethrow;
      } catch (_) {}
    }
    return CmsListing(page: page, pageCount: 1, videos: const []);
  }

  static Future<CmsVideo> _htmlVodDetail(
    CmsSite site,
    CmsVideo fallback,
    CspHttpTextFetcher fetchText,
  ) async {
    final origin = _extractHttpUrlFromExt(site.ext);
    final detailUrl = _resolveHref(origin, fallback.id);
    if (!detailUrl.startsWith('http')) return fallback;
    final headers = {'User-Agent': _desktopUa, ...site.headers};
    final raw = await fetchText(detailUrl, headers: headers);
    _checkChallenge(raw);
    if (raw.trimLeft().startsWith('{')) {
      final list = CmsParser.parseListing(raw);
      return list.videos.isEmpty ? fallback : list.videos.first;
    }
    final doc = html_parser.parse(raw);
    final playLists = doc.querySelectorAll(
      '.module-play-list, .stui-content__playlist, .myui-content__list, '
      '.hl-plays-list, .play-list, .playlist, .vod-play-list, #playlist',
    );
    final lines = <CmsLine>[];
    for (var i = 0; i < playLists.length; i++) {
      final eps = <CmsEpisode>[];
      for (final a in playLists[i].querySelectorAll('a[href]')) {
        final href = (a.attributes['href'] ?? '').trim();
        if (href.isEmpty || href.startsWith('javascript:')) continue;
        final name = a.text.trim();
        eps.add(CmsEpisode(
          name: name.isEmpty ? '第${eps.length + 1}集' : name,
          url: _resolveHref(origin, href),
          headers: headers,
        ));
      }
      if (eps.isNotEmpty) {
        lines.add(CmsLine(name: '线路 ${i + 1}', episodes: eps));
      }
    }
    if (lines.isEmpty) {
      final loosePlayEps = <CmsEpisode>[];
      final seenPlay = <String>{};
      for (final a in doc.querySelectorAll('a[href]')) {
        final href = (a.attributes['href'] ?? '').trim();
        if (!RegExp(r'/(?:vodplay|vod/play|play)[/\-]').hasMatch(href)) {
          continue;
        }
        final resolved = _resolveHref(origin, href);
        if (!seenPlay.add(resolved)) continue;
        final name = a.text.trim();
        loosePlayEps.add(CmsEpisode(
          name: name.isEmpty ? '第${loosePlayEps.length + 1}集' : name,
          url: resolved,
          headers: headers,
        ));
      }
      if (loosePlayEps.isNotEmpty) {
        lines.add(CmsLine(name: '在线播放', episodes: loosePlayEps));
      }
    }
    // Check inline `player_aaaa` or direct `.m3u8`/`.mp4` stream right on detail page.
    if (lines.isEmpty) {
      final directMedia = _extractPlayerMediaUrl(raw, origin);
      if (directMedia.isNotEmpty) {
        lines.add(CmsLine(
          name: '直连线路',
          episodes: [
            CmsEpisode(
              name: fallback.title.isEmpty ? '正片' : fallback.title,
              url: directMedia,
              headers: headers,
            ),
          ],
        ));
      }
    }
    // Also extract any of the 10 supported cloud drive share links embedded on the page.
    final detailUri = Uri.tryParse(detailUrl) ?? Uri.parse(origin);
    final shareParsed = WoggNetdiskAdapter.parseDetail(raw, detailUri, fallback);
    if (shareParsed.lines.isNotEmpty) {
      lines.addAll(shareParsed.lines);
    }
    return CmsVideo(
      id: fallback.id,
      title: fallback.title.isEmpty ? shareParsed.title : fallback.title,
      poster: fallback.poster.isEmpty ? shareParsed.poster : fallback.poster,
      remarks: fallback.remarks,
      year: fallback.year,
      area: fallback.area,
      actor: fallback.actor,
      description: fallback.description.isEmpty
          ? shareParsed.description
          : fallback.description,
      tag: fallback.tag,
      lines: lines.isEmpty ? fallback.lines : lines,
    );
  }

  // ===========================================================================
  // 8. Adaptive HTTP CSP Engine (remote JSON rules / T4 / MacCMS / App / HTML)
  // ===========================================================================

  static void _cacheAdaptiveMode(String key, String mode) {
    if (_adaptiveModeCache.length >= 64) {
      _adaptiveModeCache.remove(_adaptiveModeCache.keys.first);
    }
    _adaptiveModeCache[key] = mode;
  }

  static Future<({
    String mode,
    Map<String, dynamic>? rule,
    String? prefetchedRaw,
  })> _probeAdaptiveHttpCsp(
    CmsSite site,
    CspHttpTextFetcher fetchText,
  ) async {
    final key = _cacheKey(site);
    final cachedMode = _adaptiveModeCache[key];
    if (cachedMode != null) {
      return (mode: cachedMode, rule: _ruleCache[key], prefetchedRaw: null);
    }

    final url = _extractHttpUrlFromExt(site.ext);
    if (url.isEmpty) {
      throw const FormatException('站点缺少地址配置');
    }
    final lowerUrl = url.toLowerCase();
    final path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
    final extMap = _tryDecodeJsonExtObject(site.ext);
    if (extMap != null &&
        (extMap.containsKey('dataKey') || extMap.containsKey('dataIv'))) {
      _cacheAdaptiveMode(key, 'app');
      return (mode: 'app', rule: null, prefetchedRaw: null);
    }
    if (lowerUrl.contains('/api.php/app') ||
        lowerUrl.contains('/xgapp.php') ||
        lowerUrl.contains('/api.php/v1.vod') ||
        lowerUrl.contains('/getappapi')) {
      _cacheAdaptiveMode(key, 'app');
      return (mode: 'app', rule: null, prefetchedRaw: null);
    }
    if (lowerUrl.contains('/provide/vod')) {
      _cacheAdaptiveMode(key, 'app');
      return (mode: 'app', rule: null, prefetchedRaw: null);
    }

    final headers = {'User-Agent': _desktopUa, ...site.headers};
    final raw = await fetchText(url, headers: headers);
    _checkChallenge(raw);
    final trimmed = raw.trimLeft();

    if (trimmed.startsWith('{') || path.endsWith('.json')) {
      try {
        final parsed = parseLenientJsonObject(raw);
        final ruleKind = _detectRuleKindFromMap(parsed);
        if (ruleKind == 'xbpq' || ruleKind == 'xyq' || ruleKind == 'xpath') {
          if (_ruleCache.length >= 64) {
            _ruleCache.remove(_ruleCache.keys.first);
          }
          _ruleCache[key] = parsed;
          _cacheAdaptiveMode(key, ruleKind!);
          return (mode: ruleKind, rule: parsed, prefetchedRaw: null);
        }
        if (ruleKind == 'app' ||
            (parsed['data'] is Map &&
                ((parsed['data'] as Map).containsKey('type_list') ||
                    (parsed['data'] as Map).containsKey('recommend_list')))) {
          _cacheAdaptiveMode(key, 'app');
          return (mode: 'app', rule: null, prefetchedRaw: raw);
        }
        if (parsed.containsKey('class') ||
            parsed.containsKey('list') ||
            parsed['data'] is List ||
            (parsed['data'] is Map &&
                (parsed['data'] as Map).containsKey('list'))) {
          _cacheAdaptiveMode(key, 't4');
          return (mode: 't4', rule: null, prefetchedRaw: raw);
        }
      } catch (_) {}
    }

    _cacheAdaptiveMode(key, 'html');
    return (mode: 'html', rule: null, prefetchedRaw: raw);
  }

  static Future<(List<CmsCategory>, CmsListing)> _dispatchAdaptiveHttpCspHome(
    CmsSite site,
    CspHttpTextFetcher fetchText,
  ) async {
    final probed = await _probeAdaptiveHttpCsp(site, fetchText);
    switch (probed.mode) {
      case 'xbpq':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xbpqHome(site, rule, fetchText);
      case 'xyq':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xyqHome(site, rule, fetchText);
      case 'xpath':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xpathHome(site, rule, fetchText);
      case 'app':
        if (probed.prefetchedRaw != null) {
          final parsed = _parseAppHomeJson(probed.prefetchedRaw!);
          if (parsed.$1.isNotEmpty || parsed.$2.videos.isNotEmpty) {
            return parsed;
          }
        }
        return _appHome(site, fetchText);
      case 't4':
        if (probed.prefetchedRaw != null) {
          final cats = CmsParser.parseCategories(probed.prefetchedRaw!);
          var listing = CmsParser.parseListing(probed.prefetchedRaw!);
          if (listing.videos.isEmpty && cats.isNotEmpty) {
            listing = await _t4Category(site, cats.first.id, 1, fetchText);
          }
          if (cats.isNotEmpty || listing.videos.isNotEmpty) {
            return (cats, listing);
          }
        }
        return _t4Home(site, fetchText);
      default:
        return _htmlVodHome(
          site,
          fetchText,
          prefetchedHtml: probed.prefetchedRaw,
        );
    }
  }

  static Future<CmsListing> _dispatchAdaptiveHttpCspCategory(
    CmsSite site,
    String categoryId,
    int page,
    CspHttpTextFetcher fetchText, {
    CmsFilter? filter,
  }) async {
    final probed = await _probeAdaptiveHttpCsp(site, fetchText);
    switch (probed.mode) {
      case 'xbpq':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xbpqCategory(site, rule, categoryId, page, fetchText, filter: filter);
      case 'xyq':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xyqCategory(site, rule, categoryId, page, fetchText, filter: filter);
      case 'xpath':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xpathCategory(site, rule, categoryId, page, fetchText);
      case 'app':
        return _appCategory(site, categoryId, page, fetchText, filter: filter);
      case 't4':
        return _t4Category(site, categoryId, page, fetchText, filter: filter);
      default:
        return _htmlVodCategory(site, categoryId, page, fetchText);
    }
  }

  static Future<CmsListing> _dispatchAdaptiveHttpCspSearch(
    CmsSite site,
    String keyword,
    int page,
    CspHttpTextFetcher fetchText,
  ) async {
    final probed = await _probeAdaptiveHttpCsp(site, fetchText);
    switch (probed.mode) {
      case 'xbpq':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xbpqSearch(site, rule, keyword, page, fetchText);
      case 'xyq':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xyqSearch(site, rule, keyword, page, fetchText);
      case 'xpath':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xpathSearch(site, rule, keyword, page, fetchText);
      case 'app':
        return _appSearch(site, keyword, page, fetchText);
      case 't4':
        return _t4Search(site, keyword, page, fetchText);
      default:
        return _htmlVodSearch(site, keyword, page, fetchText);
    }
  }

  static Future<CmsVideo> _dispatchAdaptiveHttpCspDetail(
    CmsSite site,
    CmsVideo fallback,
    CspHttpTextFetcher fetchText,
  ) async {
    final probed = await _probeAdaptiveHttpCsp(site, fetchText);
    switch (probed.mode) {
      case 'xbpq':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xbpqDetail(site, rule, fallback, fetchText);
      case 'xyq':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xyqDetail(site, rule, fallback, fetchText);
      case 'xpath':
        final rule = probed.rule ?? await _loadRule(site, fetchText);
        return _xpathDetail(site, rule, fallback, fetchText);
      case 'app':
        return _appDetail(site, fallback, fetchText);
      case 't4':
        return _t4Detail(site, fallback, fetchText);
      default:
        return _htmlVodDetail(site, fallback, fetchText);
    }
  }
}
