// SPDX-License-Identifier: GPL-3.0-only
package com.pilipala.marcomovie;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URI;
import java.net.URL;
import java.nio.charset.Charset;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Collections;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.Callable;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.zip.GZIPInputStream;
import java.util.zip.Inflater;
import java.util.zip.InflaterInputStream;
import javax.xml.parsers.DocumentBuilderFactory;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;
import org.json.JSONTokener;
import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;

/**
 * Clean-room Dandanplay Open API v2 compatible segmented/full-episode {@link DanmuProvider}.
 *
 * <p>Default server list is strictly empty (zero hardcoded third-party domains or API keys). Uses
 * built-in zero-dependency RFC 4648 Base64/Base64url and SHA-256 helpers for Android API 23 and
 * pure-JVM compatibility.
 */
public final class DandanplayProvider implements DanmuProvider {

    public static final String DEFAULT_SERVER_URLS = "";
    public static final int MAX_SERVERS = 8;
    public static final int DEFAULT_MAX_CONCURRENCY = 4;
    public static final int CONNECT_TIMEOUT_MS = 8000;
    public static final int READ_TIMEOUT_MS = 22000;
    public static final long DEFAULT_MIN_REQUEST_INTERVAL_MS = 200L;
    public static final long DEFAULT_RETRY_AFTER_MS = 2000L;
    public static final int WINDOW_DURATION_MS = 30000;
    public static final int MAX_WINDOW_ITEMS = 1500;
    public static final int MAX_FULL_EPISODE_ITEMS = 60000;
    public static final int MAX_PAYLOAD_BYTES = 24 * 1024 * 1024;
    public static final int MAX_TEXT_LENGTH = 180;
    public static final String BOUND_URI_PREFIX = "mmdanmu://v1?";
    public static final String DEFAULT_USER_AGENT =
            "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 "
                    + "(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36";

    public interface ConnectionOpener {
        HttpURLConnection open(URL url, boolean retryWithDoh) throws IOException;
    }

    private static volatile ConnectionOpener connectionOpener;

    public static void setConnectionOpener(ConnectionOpener opener) {
        connectionOpener = opener;
    }

    private static final Charset UTF_8 = Charset.forName("UTF-8");
    private static final char[] B64_STD =
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".toCharArray();
    private static final char[] B64_URL =
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_".toCharArray();
    private static final int[] B64_URL_DEC = new int[128];

    static {
        for (int i = 0; i < B64_URL_DEC.length; i++) B64_URL_DEC[i] = -1;
        for (int i = 0; i < B64_URL.length; i++) B64_URL_DEC[B64_URL[i]] = i;
    }

    public static final class BoundEpisode {
        public final String origin;
        public final String rawEpisodeId;

        public BoundEpisode(String origin, String rawEpisodeId) {
            this.origin = origin;
            this.rawEpisodeId = rawEpisodeId;
        }
    }

    public static final Comparator<DanmuItem> ITEM_ORDER =
            new Comparator<DanmuItem>() {
                @Override
                public int compare(DanmuItem a, DanmuItem b) {
                    if (a.timeMs != b.timeMs) {
                        return a.timeMs < b.timeMs ? -1 : 1;
                    }
                    return a.id.compareTo(b.id);
                }
            };

    interface RateLimitObserver {
        void onDispatchAcquired(String originKey, long monotonicMs);
    }

    private final List<String> configuredOrigins;
    private final Set<String> originWhitelist;
    private final String appId;
    private final String appSecret;
    private final int maxConcurrency;
    private final long minRequestIntervalMs;
    private final ConcurrentHashMap<String, Long> domainNextAllowedMs = new ConcurrentHashMap<>();
    private volatile RateLimitObserver rateLimitObserver;

    void setRateLimitObserver(RateLimitObserver observer) {
        this.rateLimitObserver = observer;
    }

    static long monotonicNowMs() {
        return System.nanoTime() / 1_000_000L;
    }

    public DandanplayProvider() {
        this(DEFAULT_SERVER_URLS, "", "", DEFAULT_MAX_CONCURRENCY, DEFAULT_MIN_REQUEST_INTERVAL_MS);
    }

    public DandanplayProvider(String multilineServerUrls, String appId, String appSecret) {
        this(
                multilineServerUrls,
                appId,
                appSecret,
                DEFAULT_MAX_CONCURRENCY,
                DEFAULT_MIN_REQUEST_INTERVAL_MS);
    }

    public DandanplayProvider(
            String multilineServerUrls,
            String appId,
            String appSecret,
            int maxConcurrency,
            long minRequestIntervalMs) {
        this.configuredOrigins = parseConfiguredOrigins(multilineServerUrls);
        this.originWhitelist = Collections.unmodifiableSet(new LinkedHashSet<>(configuredOrigins));
        this.appId = appId == null ? "" : appId.trim();
        this.appSecret = appSecret == null ? "" : appSecret.trim();
        this.maxConcurrency = Math.max(1, Math.min(5, maxConcurrency));
        this.minRequestIntervalMs = Math.max(0L, minRequestIntervalMs);
    }

    public List<String> getConfiguredOrigins() {
        return configuredOrigins;
    }

    // -------------------------------------------------------------------------
    // Zero-dependency RFC 4648 Base64 / Base64url (no padding) & SHA-256
    // -------------------------------------------------------------------------

    public static String base64UrlEncodeNoPad(byte[] input) {
        return encodeBase64(input, B64_URL, false);
    }

    public static String base64Encode(byte[] input) {
        return encodeBase64(input, B64_STD, true);
    }

    private static String encodeBase64(byte[] input, char[] alphabet, boolean pad) {
        if (input == null || input.length == 0) return "";
        StringBuilder out = new StringBuilder(((input.length + 2) / 3) * 4);
        int i = 0;
        while (i < input.length) {
            int b0 = input[i++] & 0xFF;
            boolean hasB1 = i < input.length;
            int b1 = hasB1 ? (input[i++] & 0xFF) : 0;
            boolean hasB2 = i < input.length;
            int b2 = hasB2 ? (input[i++] & 0xFF) : 0;
            int triple = (b0 << 16) | (b1 << 8) | b2;
            out.append(alphabet[(triple >>> 18) & 0x3F]);
            out.append(alphabet[(triple >>> 12) & 0x3F]);
            if (hasB1) {
                out.append(alphabet[(triple >>> 6) & 0x3F]);
            } else if (pad) {
                out.append('=');
            }
            if (hasB2) {
                out.append(alphabet[triple & 0x3F]);
            } else if (pad) {
                out.append('=');
            }
        }
        return out.toString();
    }

    public static byte[] base64UrlDecode(String encoded) throws IOException {
        if (encoded == null || encoded.isEmpty()) return new byte[0];
        int len = encoded.length();
        int rem = len % 4;
        if (rem == 1) {
            throw new IOException("Invalid base64url length");
        }
        int outLen = (len / 4) * 3 + (rem == 2 ? 1 : (rem == 3 ? 2 : 0));
        byte[] out = new byte[outLen];
        int outPos = 0;
        int i = 0;
        while (i < len) {
            int c0 = decodeB64UrlChar(encoded.charAt(i++));
            int c1 = decodeB64UrlChar(encoded.charAt(i++));
            int c2 = (i < len) ? decodeB64UrlChar(encoded.charAt(i++)) : -1;
            int c3 = (i < len) ? decodeB64UrlChar(encoded.charAt(i++)) : -1;
            out[outPos++] = (byte) ((c0 << 2) | (c1 >>> 4));
            if (c2 >= 0 && outPos < outLen) {
                out[outPos++] = (byte) (((c1 & 0x0F) << 4) | (c2 >>> 2));
            }
            if (c3 >= 0 && outPos < outLen) {
                out[outPos++] = (byte) (((c2 & 0x03) << 6) | c3);
            }
        }
        return out;
    }

    private static int decodeB64UrlChar(char ch) throws IOException {
        if (ch >= 128 || B64_URL_DEC[ch] < 0) {
            throw new IOException("Invalid base64url character: " + ch);
        }
        return B64_URL_DEC[ch];
    }

    public static byte[] sha256(byte[] input) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            return digest.digest(input == null ? new byte[0] : input);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 unavailable", e);
        }
    }

    public static String computeOpenApiSignature(
            String appId, long timestampSec, String urlPath, String appSecret) {
        String path = (urlPath == null || urlPath.isEmpty()) ? "/" : urlPath;
        String payload = appId + timestampSec + path + appSecret;
        return base64Encode(sha256(payload.getBytes(UTF_8)));
    }

    // -------------------------------------------------------------------------
    // Origin Normalization, Percent Encoding & SourceBoundEpisodeId (SSRF Guard)
    // -------------------------------------------------------------------------

    public static List<String> parseConfiguredOrigins(String multilineUrls) {
        if (multilineUrls == null || multilineUrls.trim().isEmpty()) {
            return Collections.emptyList();
        }
        LinkedHashSet<String> set = new LinkedHashSet<>();
        String[] lines = multilineUrls.split("\\r?\\n");
        for (String line : lines) {
            if (set.size() >= MAX_SERVERS) break;
            String normalized = normalizeOriginOrNull(line);
            if (normalized != null) {
                set.add(normalized);
            }
        }
        return Collections.unmodifiableList(new ArrayList<>(set));
    }

    public static String normalizeOriginOrNull(String raw) {
        if (raw == null) return null;
        String trimmed = raw.trim();
        if (trimmed.isEmpty()) return null;
        while (trimmed.endsWith("/")
                || (trimmed.endsWith("?") && trimmed.indexOf('?') == trimmed.length() - 1)
                || (trimmed.endsWith("#") && trimmed.indexOf('#') == trimmed.length() - 1)) {
            trimmed = trimmed.substring(0, trimmed.length() - 1).trim();
        }
        if (trimmed.isEmpty()) return null;
        try {
            URI uri = URI.create(trimmed);
            String scheme = uri.getScheme();
            if (scheme == null) return null;
            String lowerScheme = scheme.toLowerCase(Locale.ROOT);
            if (!"http".equals(lowerScheme) && !"https".equals(lowerScheme)) {
                return null;
            }
            if (uri.getRawUserInfo() != null) return null;
            if (uri.getRawQuery() != null || uri.getRawFragment() != null) return null;
            String host = uri.getHost();
            if (host == null || host.isEmpty()) return null;
            int port = uri.getPort();
            String path = uri.getRawPath();
            if (path == null) path = "";
            while (path.endsWith("/")) {
                path = path.substring(0, path.length() - 1);
            }
            // Strip accidental /api/v2 or /api/v2/... suffix while preserving /{TOKEN} prefixes.
            String lowerPath = path.toLowerCase(Locale.ROOT);
            int searchFrom = 0;
            while (searchFrom < lowerPath.length()) {
                int apiV2Idx = lowerPath.indexOf("/api/v2", searchFrom);
                if (apiV2Idx < 0) break;
                if (apiV2Idx + 7 == lowerPath.length() || lowerPath.charAt(apiV2Idx + 7) == '/') {
                    path = path.substring(0, apiV2Idx);
                    while (path.endsWith("/")) {
                        path = path.substring(0, path.length() - 1);
                    }
                    break;
                }
                searchFrom = apiV2Idx + 7;
            }
            StringBuilder sb = new StringBuilder();
            sb.append(lowerScheme).append("://").append(host.toLowerCase(Locale.ROOT));
            if (port != -1
                    && !(("http".equals(lowerScheme) && port == 80)
                            || ("https".equals(lowerScheme) && port == 443))) {
                sb.append(':').append(port);
            }
            sb.append(path);
            return sb.toString();
        } catch (IllegalArgumentException e) {
            return null;
        }
    }

    public static String percentEncode(String value) {
        if (value == null || value.isEmpty()) return "";
        byte[] bytes = value.getBytes(UTF_8);
        StringBuilder sb = new StringBuilder(bytes.length * 2);
        for (byte b : bytes) {
            int v = b & 0xFF;
            if ((v >= 'A' && v <= 'Z')
                    || (v >= 'a' && v <= 'z')
                    || (v >= '0' && v <= '9')
                    || v == '-'
                    || v == '_'
                    || v == '.'
                    || v == '~') {
                sb.append((char) v);
            } else {
                sb.append('%');
                sb.append(Character.toUpperCase(Character.forDigit((v >>> 4) & 0xF, 16)));
                sb.append(Character.toUpperCase(Character.forDigit(v & 0xF, 16)));
            }
        }
        return sb.toString();
    }

    public static String percentDecode(String encoded) throws IOException {
        if (encoded == null || encoded.isEmpty()) return "";
        ByteArrayOutputStream out = new ByteArrayOutputStream(encoded.length());
        int len = encoded.length();
        for (int i = 0; i < len; i++) {
            char ch = encoded.charAt(i);
            if (ch == '%') {
                if (i + 2 >= len) throw new IOException("Truncated percent escape");
                int hi = Character.digit(encoded.charAt(i + 1), 16);
                int lo = Character.digit(encoded.charAt(i + 2), 16);
                if (hi < 0 || lo < 0) throw new IOException("Invalid percent escape");
                out.write((hi << 4) | lo);
                i += 2;
            } else {
                byte[] utf8 = String.valueOf(ch).getBytes(UTF_8);
                out.write(utf8, 0, utf8.length);
            }
        }
        return new String(out.toByteArray(), UTF_8);
    }

    public static String encodeBoundEpisodeId(String origin, String rawEpisodeId)
            throws IOException {
        String normOrigin = normalizeOriginOrNull(origin);
        if (normOrigin == null) {
            throw new IOException("无效弹幕服务地址: " + origin);
        }
        if (rawEpisodeId == null || rawEpisodeId.trim().isEmpty()) {
            throw new IOException("剧集弹幕标识不能为空");
        }
        String src = base64UrlEncodeNoPad(normOrigin.getBytes(UTF_8));
        String ep = percentEncode(rawEpisodeId.trim());
        return BOUND_URI_PREFIX + "src=" + src + "&ep=" + ep;
    }

    public static BoundEpisode decodeBoundEpisodeId(
            String boundEpisodeId, Collection<String> allowedOrigins) throws IOException {
        if (boundEpisodeId == null || !boundEpisodeId.startsWith(BOUND_URI_PREFIX)) {
            throw new IOException("非法的来源绑定弹幕标识");
        }
        String query = boundEpisodeId.substring(BOUND_URI_PREFIX.length());
        String srcParam = null;
        String epParam = null;
        for (String pair : query.split("&")) {
            int eq = pair.indexOf('=');
            if (eq <= 0) continue;
            String k = pair.substring(0, eq);
            String v = pair.substring(eq + 1);
            if ("src".equals(k)) srcParam = v;
            else if ("ep".equals(k)) epParam = v;
        }
        if (srcParam == null || srcParam.isEmpty() || epParam == null || epParam.isEmpty()) {
            throw new IOException("来源绑定弹幕标识缺少 src 或 ep 参数");
        }
        String decodedOrigin = new String(base64UrlDecode(srcParam), UTF_8);
        String normOrigin = normalizeOriginOrNull(decodedOrigin);
        if (normOrigin == null) {
            throw new IOException("弹幕来源地址协议非法: " + decodedOrigin);
        }
        if (allowedOrigins == null || !allowedOrigins.contains(normOrigin)) {
            throw new IOException("弹幕来源地址不在用户白名单内: " + normOrigin);
        }
        String rawEp = percentDecode(epParam);
        if (rawEp.trim().isEmpty()) {
            throw new IOException("弹幕剧集标识为空");
        }
        return new BoundEpisode(normOrigin, rawEp);
    }

    private String validateSegmentUrl(String rawUrl, String boundOrigin) throws IOException {
        if (rawUrl == null || rawUrl.trim().isEmpty()) {
            throw new IOException("分片弹幕地址为空");
        }
        String candidate = rawUrl.trim();
        URI resolved;
        try {
            URI base = URI.create(boundOrigin + "/");
            resolved = base.resolve(candidate);
        } catch (IllegalArgumentException e) {
            throw new IOException("无效分片地址: " + candidate, e);
        }
        String scheme = resolved.getScheme();
        if (scheme == null
                || (!"http".equalsIgnoreCase(scheme) && !"https".equalsIgnoreCase(scheme))) {
            throw new IOException("不支持的分片协议: " + scheme);
        }
        if (resolved.getRawUserInfo() != null) {
            throw new IOException("分片地址禁止携带登录凭据");
        }
        if (!isUrlOriginAllowed(resolved, boundOrigin)) {
            throw new IOException("分片地址不在已配置服务白名单内: " + resolved.getHost());
        }
        return resolved.toString();
    }

    private boolean isUrlOriginAllowed(URI uri, String boundOrigin) {
        String host = uri.getHost();
        if (host == null || host.isEmpty()) return false;
        String targetScheme = uri.getScheme().toLowerCase(Locale.ROOT);
        int targetPort = effectivePort(targetScheme, uri.getPort());
        String targetHost = host.toLowerCase(Locale.ROOT);
        if (matchesOriginHostPort(boundOrigin, targetScheme, targetHost, targetPort)) {
            return true;
        }
        for (String allowed : originWhitelist) {
            if (matchesOriginHostPort(allowed, targetScheme, targetHost, targetPort)) {
                return true;
            }
        }
        return false;
    }

    private static boolean matchesOriginHostPort(
            String normalizedOrigin, String scheme, String host, int port) {
        if (normalizedOrigin == null || normalizedOrigin.isEmpty()) return false;
        URI o = URI.create(normalizedOrigin);
        String oScheme = o.getScheme().toLowerCase(Locale.ROOT);
        String oHost = o.getHost().toLowerCase(Locale.ROOT);
        int oPort = effectivePort(oScheme, o.getPort());
        return oScheme.equals(scheme) && oHost.equals(host) && oPort == port;
    }

    private static int effectivePort(String scheme, int port) {
        if (port > 0) return port;
        return "https".equalsIgnoreCase(scheme) ? 443 : 80;
    }

    // -------------------------------------------------------------------------
    // DanmuProvider 3-Stage Protocol
    // -------------------------------------------------------------------------

    @Override
    public List<Candidate> matchOrSearch(final MatchQuery query, final CancellationToken token)
            throws IOException {
        if (token != null) token.throwIfCancelled();
        if (configuredOrigins.isEmpty() || query == null) {
            return Collections.emptyList();
        }
        final int threads = Math.min(maxConcurrency, configuredOrigins.size());
        ExecutorService pool = Executors.newFixedThreadPool(threads);
        List<Future<List<Candidate>>> futures = new ArrayList<>();
        try {
            for (final String origin : configuredOrigins) {
                futures.add(
                        pool.submit(
                                new Callable<List<Candidate>>() {
                                    @Override
                                    public List<Candidate> call() {
                                        try {
                                            return matchOrSearchSingleOrigin(origin, query, token);
                                        } catch (Exception ignored) {
                                            return Collections.emptyList();
                                        }
                                    }
                                }));
            }
            List<Candidate> merged = new ArrayList<>();
            Set<String> seenBoundIds = new LinkedHashSet<>();
            for (Future<List<Candidate>> future : futures) {
                if (token != null && token.isCancelled()) {
                    future.cancel(true);
                    continue;
                }
                try {
                    List<Candidate> part = future.get();
                    for (Candidate c : part) {
                        if (seenBoundIds.add(c.boundEpisodeId)) {
                            merged.add(c);
                        }
                    }
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                    throw new CancelledException("matchOrSearch interrupted");
                } catch (ExecutionException ignored) {
                }
            }
            if (token != null) token.throwIfCancelled();
            Collections.sort(
                    merged,
                    new Comparator<Candidate>() {
                        @Override
                        public int compare(Candidate a, Candidate b) {
                            return Double.compare(b.confidence, a.confidence);
                        }
                    });
            return merged;
        } finally {
            pool.shutdownNow();
        }
    }

    private List<Candidate> matchOrSearchSingleOrigin(
            String origin, MatchQuery query, CancellationToken token) throws IOException {
        if (token != null) token.throwIfCancelled();
        IOException lastErr = null;
        List<Candidate> matched = Collections.emptyList();
        try {
            matched = tryMatchEndpoint(origin, query, token);
        } catch (CancelledException ce) {
            throw ce;
        } catch (IOException e) {
            lastErr = e;
        }
        double topConf = 0.0;
        for (Candidate c : matched) {
            if (c.confidence > topConf) topConf = c.confidence;
        }
        if (!matched.isEmpty() && topConf >= 0.55) {
            return matched;
        }
        List<Candidate> searched = Collections.emptyList();
        try {
            searched = trySearchEpisodesEndpoint(origin, query, token);
        } catch (CancelledException ce) {
            throw ce;
        } catch (IOException e) {
            lastErr = e;
        }
        List<Candidate> combined = new ArrayList<>(matched.size() + searched.size());
        Set<String> seen = new LinkedHashSet<>();
        for (Candidate c : matched) {
            if (seen.add(c.boundEpisodeId)) combined.add(c);
        }
        for (Candidate c : searched) {
            if (seen.add(c.boundEpisodeId)) combined.add(c);
        }
        if (!combined.isEmpty()) {
            sortCandidatesByConfidence(combined);
            return combined;
        }
        // Stage-3 fallback: GET /api/v2/search/anime?keyword=... -> GET /api/v2/bangumi/{animeId}
        // for custom servers (e.g. huangxd-/danmu_api) that return 404 on /search/episodes.
        try {
            List<Candidate> stage3 = trySearchAnimeThenBangumi(origin, query, token);
            if (!stage3.isEmpty()) {
                return stage3;
            }
        } catch (CancelledException ce) {
            throw ce;
        } catch (IOException e) {
            if (lastErr == null) lastErr = e;
        }
        if (lastErr != null
                && !(lastErr instanceof HttpStatusException
                        && (((HttpStatusException) lastErr).statusCode == 404
                                || ((HttpStatusException) lastErr).statusCode == 405))) {
            throw lastErr;
        }
        return Collections.emptyList();
    }

    static void sortCandidatesByConfidence(List<Candidate> list) {
        if (list == null || list.size() <= 1) return;
        Collections.sort(
                list,
                new Comparator<Candidate>() {
                    @Override
                    public int compare(Candidate a, Candidate b) {
                        return Double.compare(b.confidence, a.confidence);
                    }
                });
    }

    /**
     * Extracts explicit season number from an anime or episode title (standalone; no external
     * helper dependency). Returns {@code 0} when no explicit season marker is present.
     */
    static int extractSeasonFromTitle(String title) {
        if (title == null || title.trim().isEmpty()) return 0;
        String s = title.trim();
        Matcher cnNum = Pattern.compile("第\\s*(\\d{1,2})\\s*[季部]").matcher(s);
        if (cnNum.find()) {
            try {
                return Integer.parseInt(cnNum.group(1));
            } catch (NumberFormatException ignored) {
            }
        }
        Matcher cnWord = Pattern.compile("第\\s*([一二三四五六七八九十两]{1,3})\\s*[季部]").matcher(s);
        if (cnWord.find()) {
            int val = parseSmallChineseNum(cnWord.group(1));
            if (val > 0) return val;
        }
        Matcher enSeason = Pattern.compile("(?i)(?:season|series)\\s*0?(\\d{1,2})\\b").matcher(s);
        if (enSeason.find()) {
            try {
                return Integer.parseInt(enSeason.group(1));
            } catch (NumberFormatException ignored) {
            }
        }
        Matcher sTag =
                Pattern.compile(
                                "(?i)(?:^|[\\s.\\[_\\-·(（])S0?(\\d{1,2})(?:E\\d+|[\\s.\\]_\\-·)）]|$)")
                        .matcher(s);
        if (sTag.find()) {
            try {
                return Integer.parseInt(sTag.group(1));
            } catch (NumberFormatException ignored) {
            }
        }
        Matcher trailingDigit = Pattern.compile("[\\u4e00-\\u9fff\\s](\\d{1,2})$").matcher(s);
        if (trailingDigit.find()) {
            try {
                int v = Integer.parseInt(trailingDigit.group(1));
                if (v >= 2 && v <= 20) return v;
            } catch (NumberFormatException ignored) {
            }
        }
        return 0;
    }

    private static int parseSmallChineseNum(String raw) {
        if (raw == null || raw.isEmpty()) return 0;
        if ("十".equals(raw)) return 10;
        if (raw.length() == 1) return chineseDigit(raw.charAt(0));
        if (raw.length() == 2 && raw.charAt(0) == '十') {
            int ones = chineseDigit(raw.charAt(1));
            return ones > 0 ? 10 + ones : 0;
        }
        if (raw.length() == 2 && raw.charAt(1) == '十') {
            int tens = chineseDigit(raw.charAt(0));
            return tens > 0 ? tens * 10 : 0;
        }
        if (raw.length() == 3 && raw.charAt(1) == '十') {
            int tens = chineseDigit(raw.charAt(0));
            int ones = chineseDigit(raw.charAt(2));
            return (tens > 0 && ones > 0) ? tens * 10 + ones : 0;
        }
        return 0;
    }

    private static int chineseDigit(char c) {
        switch (c) {
            case '一':
                return 1;
            case '二':
            case '两':
                return 2;
            case '三':
                return 3;
            case '四':
                return 4;
            case '五':
                return 5;
            case '六':
                return 6;
            case '七':
                return 7;
            case '八':
                return 8;
            case '九':
                return 9;
            default:
                return 0;
        }
    }

    static int extractEpisodeFromTitle(String epTitle) {
        if (epTitle == null || epTitle.trim().isEmpty()) return 0;
        String s = epTitle.trim();
        Matcher m1 = Pattern.compile("第\\s*0*(\\d{1,4})\\s*[集话話期回]").matcher(s);
        if (m1.find()) {
            try {
                return Integer.parseInt(m1.group(1));
            } catch (NumberFormatException ignored) {
            }
        }
        Matcher m2 =
                Pattern.compile("(?i)(?:^|[\\s\\[_\\-S\\d])E(?:P)?\\s*0*(\\d{1,4})\\b").matcher(s);
        if (m2.find()) {
            try {
                return Integer.parseInt(m2.group(1));
            } catch (NumberFormatException ignored) {
            }
        }
        Matcher m3 = Pattern.compile("^0*(\\d{1,4})(?:[\\s\\.\\-:]|$)").matcher(s);
        if (m3.find()) {
            try {
                return Integer.parseInt(m3.group(1));
            } catch (NumberFormatException ignored) {
            }
        }
        return 0;
    }

    static double adjustCandidateConfidence(
            double baseConf, MatchQuery query, String animeTitle, String epTitle) {
        double score = baseConf;
        if (query == null) return score;
        int wantSeason =
                query.seasonNumber > 0 ? query.seasonNumber : extractSeasonFromTitle(query.title);
        if (wantSeason == 0) {
            wantSeason = extractSeasonFromTitle(query.episodeTitle);
        }
        int candSeason = extractSeasonFromTitle(animeTitle);
        if (candSeason == 0) {
            candSeason = extractSeasonFromTitle(epTitle);
        }
        if (wantSeason >= 2) {
            if (candSeason == wantSeason) {
                score += 0.22;
            } else if (candSeason > 0) {
                score -= 0.55;
            } else {
                // Unmarked title almost always represents Season 1 when user asks for Season >= 2.
                score -= 0.40;
            }
        } else if (wantSeason == 1) {
            if (candSeason >= 2) {
                score -= 0.45;
            } else {
                score += 0.05;
            }
        }
        if (query.episodeIndex > 0) {
            int candEp = extractEpisodeFromTitle(epTitle);
            if (candEp == query.episodeIndex) {
                score += 0.08;
            } else if (candEp > 0) {
                score -= 0.25;
            }
        }
        return Math.max(0.05, Math.min(1.0, score));
    }

    private List<Candidate> tryMatchEndpoint(
            String origin, MatchQuery query, CancellationToken token) throws IOException {
        String fileName = buildCleanFileName(query);
        if (fileName.isEmpty()) return Collections.emptyList();
        JSONObject payload = new JSONObject();
        try {
            payload.put("fileName", fileName);
            payload.put("fileHash", "");
            payload.put("fileSize", 0);
            payload.put("videoDuration", query.durationSec);
            payload.put("matchMode", "fileNameOnly");
        } catch (JSONException e) {
            throw new IOException("Failed to build match payload", e);
        }
        String response =
                executeHttp(origin, origin + "/api/v2/match", "POST", payload.toString(), token);
        try {
            JSONObject root = new JSONObject(response);
            JSONArray matches = root.optJSONArray("matches");
            if (matches == null || matches.length() == 0) return Collections.emptyList();
            boolean exact = root.optBoolean("isMatched", false);
            List<Candidate> out = new ArrayList<>();
            for (int i = 0; i < matches.length(); i++) {
                JSONObject m = matches.optJSONObject(i);
                if (m == null) continue;
                String epId = stringifyId(m.opt("episodeId"));
                if (epId.isEmpty()) continue;
                String animeId = stringifyId(m.opt("animeId"));
                String animeTitle = m.optString("animeTitle", "").trim();
                String epTitle = m.optString("episodeTitle", "").trim();
                double baseConf =
                        m.has("confidence")
                                ? m.optDouble("confidence", exact ? 1.0 : 0.85)
                                : (exact ? 1.0 : 0.85);
                double conf = adjustCandidateConfidence(baseConf, query, animeTitle, epTitle);
                out.add(
                        new Candidate(
                                origin,
                                animeId,
                                animeTitle,
                                encodeBoundEpisodeId(origin, epId),
                                epTitle,
                                conf));
            }
            sortCandidatesByConfidence(out);
            return out;
        } catch (JSONException e) {
            return Collections.emptyList();
        }
    }

    private List<Candidate> trySearchEpisodesEndpoint(
            String origin, MatchQuery query, CancellationToken token) throws IOException {
        String cleanTitle = cleanTitle(query.title);
        if (cleanTitle.isEmpty()) return Collections.emptyList();
        int wantSeason =
                query.seasonNumber > 0 ? query.seasonNumber : extractSeasonFromTitle(query.title);
        if (wantSeason == 0) {
            wantSeason = extractSeasonFromTitle(query.episodeTitle);
        }
        List<Candidate> out = fetchSearchEpisodesOnce(origin, cleanTitle, query, token);
        if (wantSeason >= 2 && extractSeasonFromTitle(cleanTitle) != wantSeason) {
            boolean hasStrongSeasonHit = false;
            for (Candidate c : out) {
                if (extractSeasonFromTitle(c.animeTitle) == wantSeason
                        || extractSeasonFromTitle(c.episodeTitle) == wantSeason) {
                    hasStrongSeasonHit = true;
                    break;
                }
            }
            if (!hasStrongSeasonHit) {
                try {
                    List<Candidate> seasonExtra =
                            fetchSearchEpisodesOnce(
                                    origin, cleanTitle + " 第" + wantSeason + "季", query, token);
                    Set<String> seen = new LinkedHashSet<>();
                    for (Candidate c : out) seen.add(c.boundEpisodeId);
                    for (Candidate c : seasonExtra) {
                        if (seen.add(c.boundEpisodeId)) out.add(c);
                    }
                } catch (IOException ignored) {
                }
            }
        }
        sortCandidatesByConfidence(out);
        return out;
    }

    private List<Candidate> fetchSearchEpisodesOnce(
            String origin, String searchAnime, MatchQuery query, CancellationToken token)
            throws IOException {
        StringBuilder url =
                new StringBuilder(origin)
                        .append("/api/v2/search/episodes?anime=")
                        .append(percentEncode(searchAnime));
        if (query.episodeIndex > 0) {
            url.append("&episode=").append(query.episodeIndex);
        }
        String response = executeHttp(origin, url.toString(), "GET", null, token);
        try {
            JSONObject root = new JSONObject(response);
            JSONArray animes = root.optJSONArray("animes");
            if (animes == null) return new ArrayList<>();
            List<Candidate> out = new ArrayList<>();
            for (int i = 0; i < animes.length(); i++) {
                JSONObject anime = animes.optJSONObject(i);
                if (anime == null) continue;
                String animeId = stringifyId(anime.opt("animeId"));
                String animeTitle = anime.optString("animeTitle", "");
                JSONArray episodes = anime.optJSONArray("episodes");
                if (episodes == null) continue;
                for (int j = 0; j < episodes.length(); j++) {
                    JSONObject ep = episodes.optJSONObject(j);
                    if (ep == null) continue;
                    String epId = stringifyId(ep.opt("episodeId"));
                    if (epId.isEmpty()) continue;
                    String rawEpNum = stringifyId(ep.opt("episodeNumber"));
                    if (rawEpNum.isEmpty()) rawEpNum = stringifyId(ep.opt("episodeIndex"));
                    if (rawEpNum.isEmpty()) rawEpNum = stringifyId(ep.opt("sort"));
                    String epTitle = enrichEpisodeTitle(ep.optString("episodeTitle", ""), rawEpNum);
                    double conf = adjustCandidateConfidence(0.70, query, animeTitle, epTitle);
                    out.add(
                            new Candidate(
                                    origin,
                                    animeId,
                                    animeTitle,
                                    encodeBoundEpisodeId(origin, epId),
                                    epTitle,
                                    conf));
                }
            }
            return out;
        } catch (JSONException e) {
            return new ArrayList<>();
        }
    }

    private static String enrichEpisodeTitle(String epTitle, String rawEpNum) {
        String title = epTitle == null ? "" : epTitle.trim();
        String num = rawEpNum == null ? "" : rawEpNum.trim();
        if (num.isEmpty() || extractEpisodeFromTitle(title) > 0) return title;
        if (num.matches("\\d+")) {
            return title.isEmpty() ? ("第" + num + "集") : ("第" + num + "集 " + title);
        }
        return title.isEmpty() ? num : (num + " " + title);
    }

    private List<Candidate> trySearchAnimeThenBangumi(
            String origin, MatchQuery query, CancellationToken token) throws IOException {
        if (query == null) return Collections.emptyList();
        String clean = cleanTitle(query.title);
        if (clean.isEmpty()) clean = cleanTitle(query.episodeTitle);
        if (clean.isEmpty()) return Collections.emptyList();

        int wantSeason =
                query.seasonNumber > 0 ? query.seasonNumber : extractSeasonFromTitle(query.title);
        if (wantSeason == 0) {
            wantSeason = extractSeasonFromTitle(query.episodeTitle);
        }
        LinkedHashSet<String> keywords = new LinkedHashSet<>();
        keywords.add(clean);
        if (wantSeason >= 2 && extractSeasonFromTitle(clean) != wantSeason) {
            keywords.add(clean + " 第" + wantSeason + "季");
        }
        int sp = clean.indexOf(' ');
        if (sp >= 2) {
            keywords.add(clean.substring(0, sp).trim());
        }

        List<Candidate> out = new ArrayList<>();
        Set<String> seen = new LinkedHashSet<>();
        for (String kw : keywords) {
            if (token != null) token.throwIfCancelled();
            String url = origin + "/api/v2/search/anime?keyword=" + percentEncode(kw);
            String response = executeHttp(origin, url, "GET", null, token);
            JSONArray animes;
            try {
                JSONObject root = new JSONObject(response);
                animes = root.optJSONArray("animes");
                if (animes == null) animes = root.optJSONArray("data");
            } catch (JSONException ignored) {
                continue;
            }
            if (animes == null || animes.length() == 0) continue;

            List<JSONObject> ranked = new ArrayList<>();
            for (int i = 0; i < animes.length(); i++) {
                JSONObject aObj = animes.optJSONObject(i);
                if (aObj == null) continue;
                String aid = stringifyId(aObj.opt("animeId"));
                if (aid.isEmpty()) continue;
                ranked.add(aObj);
            }
            Collections.sort(
                    ranked,
                    new Comparator<JSONObject>() {
                        @Override
                        public int compare(JSONObject a, JSONObject b) {
                            double sa =
                                    adjustCandidateConfidence(
                                            0.70, query, a.optString("animeTitle", ""), "");
                            double sb =
                                    adjustCandidateConfidence(
                                            0.70, query, b.optString("animeTitle", ""), "");
                            return Double.compare(sb, sa);
                        }
                    });
            int limit = Math.min(3, ranked.size());
            for (int i = 0; i < limit; i++) {
                if (token != null) token.throwIfCancelled();
                JSONObject hit = ranked.get(i);
                String aid = stringifyId(hit.opt("animeId"));
                String hitTitle = hit.optString("animeTitle", "").trim();
                String bangumiBody;
                try {
                    bangumiBody =
                            executeHttp(
                                    origin,
                                    origin + "/api/v2/bangumi/" + percentEncode(aid),
                                    "GET",
                                    null,
                                    token);
                } catch (CancelledException ce) {
                    throw ce;
                } catch (IOException ignored) {
                    continue;
                }
                try {
                    JSONObject bRoot = new JSONObject(bangumiBody);
                    JSONObject bangumi = bRoot.optJSONObject("bangumi");
                    String animeTitle =
                            bangumi != null
                                    ? bangumi.optString("animeTitle", hitTitle)
                                    : bRoot.optString("animeTitle", hitTitle);
                    JSONArray episodes =
                            bangumi != null
                                    ? bangumi.optJSONArray("episodes")
                                    : bRoot.optJSONArray("episodes");
                    if (episodes == null) continue;
                    for (int j = 0; j < episodes.length(); j++) {
                        JSONObject ep = episodes.optJSONObject(j);
                        if (ep == null) continue;
                        String epId = stringifyId(ep.opt("episodeId"));
                        if (epId.isEmpty()) continue;
                        String rawEpNum = stringifyId(ep.opt("episodeNumber"));
                        if (rawEpNum.isEmpty()) rawEpNum = stringifyId(ep.opt("episodeIndex"));
                        if (rawEpNum.isEmpty()) rawEpNum = stringifyId(ep.opt("sort"));
                        String epTitle =
                                enrichEpisodeTitle(ep.optString("episodeTitle", ""), rawEpNum);
                        if (query.episodeIndex > 0) {
                            int candEp = extractEpisodeFromTitle(epTitle);
                            if (candEp > 0 && candEp != query.episodeIndex) continue;
                        }
                        String boundId = encodeBoundEpisodeId(origin, epId);
                        if (!seen.add(boundId)) continue;
                        double conf = adjustCandidateConfidence(0.72, query, animeTitle, epTitle);
                        out.add(new Candidate(origin, aid, animeTitle, boundId, epTitle, conf));
                    }
                } catch (JSONException ignored) {
                }
            }
            if (!out.isEmpty()) {
                sortCandidatesByConfidence(out);
                return out;
            }
        }
        return out;
    }

    @Override
    public List<Candidate> listEpisodes(
            String sourceOrigin, String animeId, CancellationToken token) throws IOException {
        if (token != null) token.throwIfCancelled();
        String normOrigin = normalizeOriginOrNull(sourceOrigin);
        if (normOrigin == null || !originWhitelist.contains(normOrigin)) {
            throw new IOException("弹幕来源不在白名单内: " + sourceOrigin);
        }
        if (animeId == null || animeId.trim().isEmpty()) {
            return Collections.emptyList();
        }
        String url = normOrigin + "/api/v2/bangumi/" + percentEncode(animeId.trim());
        String response = executeHttp(normOrigin, url, "GET", null, token);
        try {
            JSONObject root = new JSONObject(response);
            JSONObject bangumi = root.optJSONObject("bangumi");
            String animeTitle =
                    bangumi != null
                            ? bangumi.optString("animeTitle", "")
                            : root.optString("animeTitle", "");
            JSONArray episodes =
                    bangumi != null
                            ? bangumi.optJSONArray("episodes")
                            : root.optJSONArray("episodes");
            if (episodes == null) return Collections.emptyList();
            List<Candidate> out = new ArrayList<>();
            for (int i = 0; i < episodes.length(); i++) {
                JSONObject ep = episodes.optJSONObject(i);
                if (ep == null) continue;
                String epId = stringifyId(ep.opt("episodeId"));
                if (epId.isEmpty()) continue;
                String epTitle = ep.optString("episodeTitle", "");
                out.add(
                        new Candidate(
                                normOrigin,
                                animeId.trim(),
                                animeTitle,
                                encodeBoundEpisodeId(normOrigin, epId),
                                epTitle,
                                1.0));
            }
            return out;
        } catch (JSONException e) {
            throw new IOException("解析剧集弹幕列表失败", e);
        }
    }

    @Override
    public EpisodeSession openSession(String boundEpisodeId, CancellationToken token)
            throws IOException {
        if (token != null) token.throwIfCancelled();
        BoundEpisode bound = decodeBoundEpisodeId(boundEpisodeId, originWhitelist);
        String url =
                bound.origin
                        + "/api/v2/comment/"
                        + percentEncode(bound.rawEpisodeId)
                        + "?withRelated=true&chConvert=0";
        String response = executeHttp(bound.origin, url, "GET", null, token);
        String trimmed = response == null ? "" : response.trim();
        if (trimmed.startsWith("{")) {
            try {
                JSONObject root = new JSONObject(trimmed);
                JSONArray segArray = root.optJSONArray("segments");
                if (segArray != null && segArray.length() > 0) {
                    List<SegmentDescriptor> segments = new ArrayList<>();
                    for (int i = 0; i < segArray.length(); i++) {
                        JSONObject s = segArray.optJSONObject(i);
                        if (s == null) continue;
                        long startMs =
                                s.has("startMs")
                                        ? s.optLong("startMs", 0L)
                                        : Math.round(s.optDouble("startSec", 0.0) * 1000.0);
                        long endMs =
                                s.has("endMs")
                                        ? s.optLong("endMs", startMs)
                                        : Math.round(s.optDouble("endSec", 0.0) * 1000.0);
                        String rawSegUrl = s.optString("segmentUrl", s.optString("url", ""));
                        if (endMs <= startMs || rawSegUrl.isEmpty()) continue;
                        String validatedUrl = validateSegmentUrl(rawSegUrl, bound.origin);
                        segments.add(new SegmentDescriptor(startMs, endMs, validatedUrl));
                    }
                    if (!segments.isEmpty()) {
                        return new EpisodeSession(
                                boundEpisodeId, true, segments, Collections.<DanmuItem>emptyList());
                    }
                }
            } catch (JSONException ignored) {
            }
        }
        List<DanmuItem> full = parseDanmuPayload(trimmed, MAX_FULL_EPISODE_ITEMS);
        return new EpisodeSession(
                boundEpisodeId, false, Collections.<SegmentDescriptor>emptyList(), full);
    }

    @Override
    public List<DanmuItem> fetchWindow(
            EpisodeSession session, int windowIndex, CancellationToken token) throws IOException {
        if (token != null) token.throwIfCancelled();
        if (session == null) return Collections.emptyList();
        if (windowIndex < 0) {
            throw new IllegalArgumentException("windowIndex must be >= 0");
        }
        long windowStartMs = (long) windowIndex * WINDOW_DURATION_MS;
        long windowEndMs = windowStartMs + WINDOW_DURATION_MS;

        if (!session.segmented) {
            return sliceWindow(session.preloadComments, windowStartMs, windowEndMs);
        }

        BoundEpisode bound = decodeBoundEpisodeId(session.boundEpisodeId, originWhitelist);
        List<SegmentDescriptor> overlapping = new ArrayList<>();
        for (SegmentDescriptor seg : session.segments) {
            // Strict half-open intersection: [seg.startMs, seg.endMs) ∩ [windowStartMs,
            // windowEndMs)
            if (seg.startMs < windowEndMs && seg.endMs > windowStartMs) {
                overlapping.add(seg);
            }
        }
        if (overlapping.isEmpty()) {
            return Collections.emptyList();
        }
        List<DanmuItem> collected = new ArrayList<>();
        for (SegmentDescriptor seg : overlapping) {
            if (token != null) token.throwIfCancelled();
            String validUrl = validateSegmentUrl(seg.segmentUrl, bound.origin);
            String body = executeHttp(bound.origin, validUrl, "GET", null, token);
            List<DanmuItem> parsed = parseDanmuPayload(body, MAX_FULL_EPISODE_ITEMS);
            for (DanmuItem item : parsed) {
                if (item.timeMs >= windowStartMs && item.timeMs < windowEndMs) {
                    collected.add(item);
                }
            }
        }
        return sortDedupAndCap(collected, MAX_WINDOW_ITEMS);
    }

    private static List<DanmuItem> sliceWindow(
            List<DanmuItem> sortedComments, long windowStartMs, long windowEndMs) {
        if (sortedComments == null || sortedComments.isEmpty()) return Collections.emptyList();
        int lo = 0;
        int hi = sortedComments.size();
        while (lo < hi) {
            int mid = (lo + hi) >>> 1;
            if (sortedComments.get(mid).timeMs < windowStartMs) lo = mid + 1;
            else hi = mid;
        }
        List<DanmuItem> out = new ArrayList<>();
        for (int i = lo; i < sortedComments.size() && out.size() < MAX_WINDOW_ITEMS; i++) {
            DanmuItem item = sortedComments.get(i);
            if (item.timeMs >= windowEndMs) break;
            if (item.timeMs >= windowStartMs) {
                out.add(item);
            }
        }
        return out;
    }

    // -------------------------------------------------------------------------
    // HTTP Transport, Rate Limiting, Optional Signature & Cancellation
    // -------------------------------------------------------------------------

    /**
     * Enforces per-origin monotonic rate limiting ({@link #minRequestIntervalMs} minimum spacing
     * between consecutive dispatch acquisitions AND post-response cooldown floor, plus full HTTP
     * 429 {@code Retry-After} backoff). Uses monotonic {@link System#nanoTime()} to avoid
     * wall-clock skew.
     */
    private void awaitDomainRateLimit(String rateLimitKey, CancellationToken token)
            throws IOException {
        if (minRequestIntervalMs <= 0L && !domainNextAllowedMs.containsKey(rateLimitKey)) return;
        while (true) {
            if (token != null) token.throwIfCancelled();
            long now = monotonicNowMs();
            Long allowedAt = domainNextAllowedMs.get(rateLimitKey);
            long remainingMs = allowedAt == null ? 0L : (allowedAt.longValue() - now);
            if (remainingMs <= 0L) {
                long next = now + minRequestIntervalMs;
                boolean acquired =
                        allowedAt == null
                                ? domainNextAllowedMs.putIfAbsent(rateLimitKey, next) == null
                                : domainNextAllowedMs.replace(rateLimitKey, allowedAt, next);
                if (acquired) {
                    RateLimitObserver observer = rateLimitObserver;
                    if (observer != null) {
                        observer.onDispatchAcquired(rateLimitKey, now);
                    }
                    return;
                }
                continue;
            }
            long sleepMs = Math.min(remainingMs, 50L);
            try {
                Thread.sleep(Math.max(1L, sleepMs));
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                throw new CancelledException("Rate-limit wait interrupted");
            }
        }
    }

    private void advanceDomainNextAllowed(String rateLimitKey, long delayMs) {
        if (delayMs <= 0L) return;
        long deadline = monotonicNowMs() + delayMs;
        while (true) {
            Long prev = domainNextAllowedMs.get(rateLimitKey);
            if (prev == null) {
                if (domainNextAllowedMs.putIfAbsent(rateLimitKey, deadline) == null) return;
            } else if (prev.longValue() - deadline >= 0L) {
                return;
            } else if (domainNextAllowedMs.replace(rateLimitKey, prev, deadline)) {
                return;
            }
        }
    }

    private void recordBackoff(String rateLimitKey, long retryAfterMs) {
        advanceDomainNextAllowed(rateLimitKey, Math.max(minRequestIntervalMs, retryAfterMs));
    }

    private static HttpURLConnection openConnection(URL url, boolean retryWithDoh)
            throws IOException {
        ConnectionOpener opener = connectionOpener;
        if (opener != null) {
            return opener.open(url, retryWithDoh);
        }
        return (HttpURLConnection) url.openConnection();
    }

    private static final class UntrustedRedirectException extends IOException {
        UntrustedRedirectException(String message) {
            super(message);
        }
    }

    private static boolean isRetryableNetworkFailure(IOException err) {
        if (err instanceof CancelledException
                || err instanceof HttpStatusException
                || err instanceof UntrustedRedirectException) {
            return false;
        }
        return err instanceof java.net.UnknownHostException
                || err instanceof java.net.ConnectException
                || err instanceof java.net.SocketTimeoutException
                || err instanceof javax.net.ssl.SSLException;
    }

    private String resolveApiRedirectUrl(String rawLocation, String currentUrlStr, String originKey)
            throws IOException {
        if (rawLocation == null || rawLocation.trim().isEmpty()) {
            throw new UntrustedRedirectException("弹幕重定向缺少 Location");
        }
        URI resolved;
        try {
            resolved = URI.create(currentUrlStr).resolve(rawLocation.trim());
        } catch (IllegalArgumentException e) {
            throw new UntrustedRedirectException("无效重定向地址: " + rawLocation);
        }
        String scheme = resolved.getScheme();
        if (scheme == null
                || (!"http".equalsIgnoreCase(scheme) && !"https".equalsIgnoreCase(scheme))) {
            throw new UntrustedRedirectException("不支持的重定向协议: " + scheme);
        }
        if (resolved.getRawUserInfo() != null) {
            throw new UntrustedRedirectException("重定向地址禁止携带登录凭据");
        }
        if (isUrlOriginAllowed(resolved, originKey)) {
            return resolved.toString();
        }
        // Reject literal private/loopback/link-local/IPv6-embedded IPv4 SSRF targets immediately,
        // while deferring DNS resolution of public domain names into executeHttpInternal so a
        // DNS-poisoned redirect target (e.g. *.workers.dev) can fall back cleanly to DoH.
        String host = resolved.getHost();
        if (isLiteralBlockedHost(host)) {
            throw new UntrustedRedirectException("弹幕重定向目标不受信任: " + host);
        }
        return resolved.toString();
    }

    private static boolean isPrivateOrLoopbackIpv4(int b0, int b1) {
        return b0 == 0
                || b0 == 10
                || b0 == 127
                || (b0 == 169 && b1 == 254)
                || (b0 == 172 && b1 >= 16 && b1 <= 31)
                || (b0 == 192 && b1 == 168)
                || (b0 == 100 && b1 >= 64 && b1 <= 127)
                || b0 >= 224;
    }

    private static boolean isPrivateOrLoopbackInetAddress(java.net.InetAddress addr) {
        if (addr == null) return true;
        if (addr.isAnyLocalAddress()
                || addr.isLoopbackAddress()
                || addr.isLinkLocalAddress()
                || addr.isSiteLocalAddress()
                || addr.isMulticastAddress()) {
            return true;
        }
        byte[] raw = addr.getAddress();
        if (raw.length == 4) {
            return isPrivateOrLoopbackIpv4(raw[0] & 0xFF, raw[1] & 0xFF);
        }
        if (raw.length == 16) {
            int b0 = raw[0] & 0xFF;
            int b1 = raw[1] & 0xFF;
            // IPv6 ULA fc00::/7 or link-local fe80::/10
            if ((b0 & 0xFE) == 0xFC || (b0 == 0xFE && (b1 & 0xC0) == 0x80)) {
                return true;
            }
            // 6to4 2002::/16 embeds IPv4 in bytes 2..5
            if (b0 == 0x20 && b1 == 0x02) {
                return isPrivateOrLoopbackIpv4(raw[2] & 0xFF, raw[3] & 0xFF);
            }
            // NAT64 well-known prefix 64:ff9b::/96 embeds IPv4 in bytes 12..15
            if (b0 == 0x00
                    && b1 == 0x64
                    && (raw[2] & 0xFF) == 0xFF
                    && (raw[3] & 0xFF) == 0x9B
                    && raw[4] == 0
                    && raw[5] == 0
                    && raw[6] == 0
                    && raw[7] == 0
                    && raw[8] == 0
                    && raw[9] == 0
                    && raw[10] == 0
                    && raw[11] == 0) {
                return isPrivateOrLoopbackIpv4(raw[12] & 0xFF, raw[13] & 0xFF);
            }
            // IPv4-mapped (::ffff:a.b.c.d) and IPv4-compatible (::a.b.c.d)
            boolean zeroPrefix10 = true;
            for (int i = 0; i < 10; i++) {
                if (raw[i] != 0) {
                    zeroPrefix10 = false;
                    break;
                }
            }
            if (zeroPrefix10
                    && (((raw[10] & 0xFF) == 0xFF && (raw[11] & 0xFF) == 0xFF)
                            || (raw[10] == 0 && raw[11] == 0))) {
                return isPrivateOrLoopbackIpv4(raw[12] & 0xFF, raw[13] & 0xFF);
            }
        }
        return false;
    }

    private static boolean isLiteralBlockedHost(String host) {
        if (host == null || host.trim().isEmpty()) return true;
        String h = host.trim().toLowerCase(Locale.ROOT);
        if (h.startsWith("[") && h.endsWith("]")) {
            h = h.substring(1, h.length() - 1);
        }
        if (h.isEmpty()
                || "localhost".equals(h)
                || h.endsWith(".localhost")
                || "0.0.0.0".equals(h)) {
            return true;
        }
        if (h.indexOf(':') >= 0) {
            try {
                return isPrivateOrLoopbackInetAddress(java.net.InetAddress.getByName(h));
            } catch (Exception e) {
                return true;
            }
        }
        // Numeric IPv4 (dotted decimal, hex, octal, or single-integer shorthand)
        if (h.matches("^[0-9a-fx.]+$")
                && (h.indexOf('.') >= 0 || h.startsWith("0x") || h.matches("^\\d+$"))) {
            String[] parts = h.split("\\.");
            boolean allNum = parts.length >= 1 && parts.length <= 4;
            long[] vals = new long[parts.length];
            for (int i = 0; allNum && i < parts.length; i++) {
                String p = parts[i];
                if (p.isEmpty()) {
                    allNum = false;
                    break;
                }
                try {
                    if (p.startsWith("0x")) vals[i] = Long.parseLong(p.substring(2), 16);
                    else if (p.length() > 1 && p.charAt(0) == '0') vals[i] = Long.parseLong(p, 8);
                    else vals[i] = Long.parseLong(p, 10);
                } catch (NumberFormatException e) {
                    allNum = false;
                }
            }
            if (allNum) {
                long ip32 = -1L;
                if (parts.length == 1 && vals[0] >= 0 && vals[0] <= 0xFFFFFFFFL) {
                    ip32 = vals[0];
                } else if (parts.length == 2 && vals[0] <= 0xFF && vals[1] <= 0xFFFFFFL) {
                    ip32 = (vals[0] << 24) | vals[1];
                } else if (parts.length == 3
                        && vals[0] <= 0xFF
                        && vals[1] <= 0xFF
                        && vals[2] <= 0xFFFFL) {
                    ip32 = (vals[0] << 24) | (vals[1] << 16) | vals[2];
                } else if (parts.length == 4
                        && vals[0] <= 0xFF
                        && vals[1] <= 0xFF
                        && vals[2] <= 0xFF
                        && vals[3] <= 0xFF) {
                    ip32 = (vals[0] << 24) | (vals[1] << 16) | (vals[2] << 8) | vals[3];
                }
                if (ip32 < 0L) return true;
                int b0 = (int) ((ip32 >>> 24) & 0xFF);
                int b1 = (int) ((ip32 >>> 16) & 0xFF);
                return isPrivateOrLoopbackIpv4(b0, b1);
            }
        }
        return false;
    }

    String executeProbeGet(
            String originKey,
            String urlString,
            int connectTimeoutMs,
            int readTimeoutMs,
            CancellationToken token)
            throws IOException {
        return executeHttpInternal(
                originKey, urlString, "GET", null, connectTimeoutMs, readTimeoutMs, token, false);
    }

    private String executeHttp(
            String originKey,
            String urlString,
            String method,
            String jsonBody,
            CancellationToken token)
            throws IOException {
        return executeHttpInternal(
                originKey,
                urlString,
                method,
                jsonBody,
                CONNECT_TIMEOUT_MS,
                READ_TIMEOUT_MS,
                token,
                true);
    }

    private String executeHttpInternal(
            String originKey,
            String urlString,
            String method,
            String jsonBody,
            int connectTimeoutMs,
            int readTimeoutMs,
            CancellationToken token,
            boolean enforceRateLimit)
            throws IOException {
        if (token != null) token.throwIfCancelled();
        if (enforceRateLimit) {
            awaitDomainRateLimit(originKey, token);
        }

        String currentUrlStr = urlString;
        boolean dohRetried = false;
        for (int redirect = 0; redirect < 5; redirect++) {
            if (token != null) token.throwIfCancelled();
            URI uri;
            try {
                uri = URI.create(currentUrlStr);
            } catch (IllegalArgumentException e) {
                throw new IOException("非法请求地址: " + currentUrlStr, e);
            }
            HttpURLConnection conn = null;
            Runnable cancelHook = null;
            try {
                boolean allowedOrigin = isUrlOriginAllowed(uri, originKey);
                if (!allowedOrigin) {
                    String redirectHost = uri.getHost();
                    if (isLiteralBlockedHost(redirectHost)) {
                        throw new UntrustedRedirectException("弹幕重定向目标不受信任: " + redirectHost);
                    }
                    if (!dohRetried || connectionOpener == null) {
                        java.net.InetAddress[] addrs =
                                java.net.InetAddress.getAllByName(redirectHost);
                        if (addrs == null || addrs.length == 0) {
                            throw new java.net.UnknownHostException(redirectHost);
                        }
                        for (java.net.InetAddress addr : addrs) {
                            if (isPrivateOrLoopbackInetAddress(addr)) {
                                throw new UntrustedRedirectException(
                                        "弹幕重定向解析目标不受信任: " + redirectHost);
                            }
                        }
                    }
                }
                final HttpURLConnection opened = openConnection(new URL(currentUrlStr), dohRetried);
                conn = opened;
                cancelHook =
                        new Runnable() {
                            @Override
                            public void run() {
                                try {
                                    opened.disconnect();
                                } catch (Throwable ignored) {
                                }
                            }
                        };
                if (token != null) token.onCancel(cancelHook);
                conn.setInstanceFollowRedirects(false);
                conn.setConnectTimeout(connectTimeoutMs);
                conn.setReadTimeout(readTimeoutMs);
                conn.setRequestMethod(method);
                conn.setRequestProperty(
                        "Accept", "application/json, application/xml, text/xml, */*");
                conn.setRequestProperty("Accept-Encoding", "gzip, deflate");
                conn.setRequestProperty("User-Agent", DEFAULT_USER_AGENT);
                boolean sameConfiguredOrigin =
                        uri.getHost() != null
                                && matchesOriginHostPort(
                                        originKey,
                                        uri.getScheme(),
                                        uri.getHost().toLowerCase(Locale.ROOT),
                                        effectivePort(uri.getScheme(), uri.getPort()));
                if (sameConfiguredOrigin && !appId.isEmpty() && !appSecret.isEmpty()) {
                    long ts = System.currentTimeMillis() / 1000L;
                    String rawPath = uri.getRawPath();
                    String path = (rawPath == null || rawPath.isEmpty()) ? "/" : rawPath;
                    String sig = computeOpenApiSignature(appId, ts, path, appSecret);
                    conn.setRequestProperty("X-AppId", appId);
                    conn.setRequestProperty("X-Timestamp", String.valueOf(ts));
                    conn.setRequestProperty("X-Signature", sig);
                }
                if ("POST".equals(method) && jsonBody != null) {
                    byte[] payloadBytes = jsonBody.getBytes(UTF_8);
                    conn.setDoOutput(true);
                    conn.setRequestProperty("Content-Type", "application/json; charset=UTF-8");
                    conn.setFixedLengthStreamingMode(payloadBytes.length);
                    try (OutputStream os = conn.getOutputStream()) {
                        os.write(payloadBytes);
                    }
                }
                int status = conn.getResponseCode();
                if (token != null) token.throwIfCancelled();

                if (status == 301
                        || status == 302
                        || status == 303
                        || status == 307
                        || status == 308) {
                    String location = conn.getHeaderField("Location");
                    currentUrlStr = resolveApiRedirectUrl(location, currentUrlStr, originKey);
                    if (status == 303) {
                        method = "GET";
                        jsonBody = null;
                    }
                    continue;
                }
                if (status == 429) {
                    long retryAfterMs = parseRetryAfterMs(conn.getHeaderField("Retry-After"));
                    if (enforceRateLimit) {
                        recordBackoff(originKey, retryAfterMs);
                    }
                    throw new HttpStatusException(429, "弹幕请求被限流 (HTTP 429)", retryAfterMs);
                }
                if (status == 410) {
                    throw new HttpStatusException(410, "弹幕分片已过期 (HTTP 410)");
                }
                if (status < 200 || status >= 300) {
                    throw new HttpStatusException(status, "弹幕服务返回 HTTP " + status);
                }
                try (InputStream in = conn.getInputStream()) {
                    return readDecodedBody(in, conn.getContentEncoding(), token);
                }
            } catch (IOException e) {
                if (token != null && token.isCancelled()) {
                    throw new CancelledException("Danmu HTTP request cancelled");
                }
                if (!dohRetried && connectionOpener != null && isRetryableNetworkFailure(e)) {
                    dohRetried = true;
                    redirect--;
                    continue;
                }
                throw e;
            } finally {
                if (token != null && cancelHook != null) token.removeCancelHook(cancelHook);
                // Refresh post-response monotonic cooldown floor so slow cold-start TCP/TLS
                // handshakes on request N cannot cause request N+1 to burst onto the upstream
                // server below minRequestIntervalMs (never shortens an active 429 Retry-After).
                if (enforceRateLimit
                        && minRequestIntervalMs > 0L
                        && (token == null || !token.isCancelled())) {
                    advanceDomainNextAllowed(originKey, minRequestIntervalMs);
                }
                if (conn != null) {
                    conn.disconnect();
                }
            }
        }
        throw new IOException("弹幕重定向次数过多");
    }

    public static long parseRetryAfterMs(String headerValue) {
        if (headerValue == null || headerValue.trim().isEmpty()) {
            return DEFAULT_RETRY_AFTER_MS;
        }
        try {
            long sec = Long.parseLong(headerValue.trim());
            if (sec > 0) {
                return Math.min(60000L, sec * 1000L);
            }
        } catch (NumberFormatException ignored) {
        }
        return DEFAULT_RETRY_AFTER_MS;
    }

    private static String readDecodedBody(
            InputStream rawStream, String contentEncoding, CancellationToken token)
            throws IOException {
        byte[] raw = readBounded(rawStream, MAX_PAYLOAD_BYTES, token);
        if (raw.length == 0) return "";
        String enc = contentEncoding == null ? "" : contentEncoding.toLowerCase(Locale.ROOT);
        if (enc.contains("gzip")
                || (raw.length >= 2 && (raw[0] & 0xFF) == 0x1F && (raw[1] & 0xFF) == 0x8B)) {
            try (InputStream gz = new GZIPInputStream(new ByteArrayInputStream(raw))) {
                return new String(readBounded(gz, MAX_PAYLOAD_BYTES, token), UTF_8);
            } catch (IOException ignored) {
            }
        }
        if (enc.contains("deflate")) {
            for (boolean nowrap : new boolean[] {true, false}) {
                Inflater inflater = new Inflater(nowrap);
                try (InputStream inf =
                        new InflaterInputStream(new ByteArrayInputStream(raw), inflater)) {
                    return new String(readBounded(inf, MAX_PAYLOAD_BYTES, token), UTF_8);
                } catch (IOException ignored) {
                } finally {
                    inflater.end();
                }
            }
        }
        return new String(raw, UTF_8);
    }

    private static byte[] readBounded(InputStream in, int maxBytes, CancellationToken token)
            throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] buf = new byte[8192];
        int total = 0;
        int n;
        while ((n = in.read(buf)) != -1) {
            if (token != null) token.throwIfCancelled();
            total += n;
            if (total > maxBytes) {
                throw new IOException("弹幕响应体积超过 8 MB 上限");
            }
            out.write(buf, 0, n);
        }
        return out.toByteArray();
    }

    // -------------------------------------------------------------------------
    // Standard Danmu Payload Normalization (JSON / Simplified Array / XML)
    // -------------------------------------------------------------------------

    public static List<DanmuItem> parseDanmuPayload(String body, int maxItems) throws IOException {
        if (body == null) return Collections.emptyList();
        if (body.length() > MAX_PAYLOAD_BYTES) {
            throw new IOException("弹幕内容超过 8 MB 上限");
        }
        String content = body.trim();
        if (content.startsWith("\uFEFF")) {
            content = content.substring(1).trim();
        }
        if (content.isEmpty()) return Collections.emptyList();

        List<DanmuItem> parsed = new ArrayList<>();
        if (content.startsWith("<")) {
            parseXmlPayload(content, parsed, maxItems);
        } else {
            parseJsonPayload(content, parsed, maxItems);
        }
        return sortDedupAndCap(parsed, maxItems);
    }

    private static void parseXmlPayload(String content, List<DanmuItem> out, int maxItems)
            throws IOException {
        String upper = content.toUpperCase(Locale.ROOT);
        if (upper.contains("<!DOCTYPE") || upper.contains("<!ENTITY")) {
            throw new IOException("弹幕 XML 禁止包含外部实体 (DOCTYPE/ENTITY)");
        }
        String sanitized = stripIllegalXmlChars(content);
        try {
            DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
            factory.setExpandEntityReferences(false);
            Document doc =
                    factory.newDocumentBuilder()
                            .parse(new ByteArrayInputStream(sanitized.getBytes(UTF_8)));
            NodeList nodes = doc.getElementsByTagName("d");
            int limit = Math.min(maxItems * 2, nodes.getLength());
            for (int i = 0; i < limit; i++) {
                Element el = (Element) nodes.item(i);
                parseXmlElement(el.getAttribute("p"), el.getTextContent(), out);
            }
        } catch (Exception domErr) {
            Matcher m =
                    Pattern.compile(
                                    "<d\\b[^>]*\\bp\\s*=\\s*[\"']([^\"']+)[\"'][^>]*>([\\s\\S]*?)</d>",
                                    Pattern.CASE_INSENSITIVE)
                            .matcher(sanitized);
            int count = 0;
            while (m.find() && count < maxItems * 2) {
                count++;
                parseXmlElement(m.group(1), unescapeXml(m.group(2)), out);
            }
            if (count == 0
                    && !sanitized.contains("<i")
                    && !sanitized.contains("<packet")
                    && !sanitized.contains("<danmaku")) {
                throw new IOException("无法解析 XML 弹幕内容", domErr);
            }
        }
    }

    private static void parseXmlElement(String pAttr, String rawText, List<DanmuItem> out) {
        if (pAttr == null) return;
        String[] p = pAttr.split(",");
        if (p.length < 4) return;
        try {
            long timeMs = Math.round(Double.parseDouble(p[0].trim()) * 1000.0);
            int mode = normalizeMode(Integer.parseInt(p[1].trim()));
            int color = Integer.parseInt(p[3].trim()) & 0xFFFFFF;
            String id = p.length >= 8 ? p[7].trim() : "";
            addNormalized(out, id, timeMs, mode, color, rawText);
        } catch (NumberFormatException ignored) {
        }
    }

    private static void parseJsonPayload(String content, List<DanmuItem> out, int maxItems)
            throws IOException {
        Object root;
        try {
            root = new JSONTokener(content).nextValue();
        } catch (JSONException e) {
            throw new IOException("无法解析 JSON 弹幕内容", e);
        }
        JSONArray list = null;
        if (root instanceof JSONArray) {
            list = (JSONArray) root;
        } else if (root instanceof JSONObject) {
            JSONObject obj = (JSONObject) root;
            for (String key :
                    new String[] {"comments", "danmuku", "danmaku", "danmu", "data", "list"}) {
                list = obj.optJSONArray(key);
                if (list != null) break;
            }
            if (list == null) {
                JSONObject inner = obj.optJSONObject("data");
                if (inner != null) {
                    for (String key :
                            new String[] {"comments", "danmuku", "danmaku", "danmu", "list"}) {
                        list = inner.optJSONArray(key);
                        if (list != null) break;
                    }
                }
            }
        }
        if (list == null) return;
        int limit = Math.min(maxItems * 2, list.length());
        for (int i = 0; i < limit; i++) {
            Object entry = list.opt(i);
            if (entry instanceof JSONArray) {
                JSONArray a = (JSONArray) entry;
                if (a.length() < 4) continue;
                try {
                    long timeMs = Math.round(a.getDouble(0) * 1000.0);
                    int mode = normalizeMode(a.optInt(1, 1));
                    int color = a.optInt(2, 0xFFFFFF) & 0xFFFFFF;
                    String text = a.optString(3, "");
                    String id = a.length() > 4 ? stringifyId(a.opt(4)) : "";
                    addNormalized(out, id, timeMs, mode, color, text);
                } catch (Exception ignored) {
                }
            } else if (entry instanceof JSONObject) {
                JSONObject o = (JSONObject) entry;
                try {
                    String id = stringifyId(o.has("cid") ? o.opt("cid") : o.opt("id"));
                    long timeMs;
                    if (o.has("timeMs")) {
                        timeMs = o.optLong("timeMs", -1L);
                    } else {
                        timeMs = Math.round(o.optDouble("time", o.optDouble("t", 0.0)) * 1000.0);
                    }
                    int mode = normalizeMode(o.optInt("mode", 1));
                    int color = o.optInt("color", o.optInt("rgbColor", 0xFFFFFF)) & 0xFFFFFF;
                    String text = o.optString("m", o.optString("text", o.optString("content", "")));
                    if (o.has("p")) {
                        String pStr = o.optString("p", "");
                        String[] p = pStr.split(",");
                        if (p.length >= 1 && !p[0].trim().isEmpty()) {
                            timeMs = Math.round(Double.parseDouble(p[0].trim()) * 1000.0);
                        }
                        if (p.length >= 3) {
                            mode = normalizeMode(Integer.parseInt(p[1].trim()));
                            color = Integer.parseInt(p[2].trim()) & 0xFFFFFF;
                        } else if (p.length == 2) {
                            mode = normalizeMode(Integer.parseInt(p[1].trim()));
                        }
                    }
                    addNormalized(out, id, timeMs, mode, color, text);
                } catch (Exception ignored) {
                }
            }
        }
    }

    private static void addNormalized(
            List<DanmuItem> out,
            String rawId,
            long timeMs,
            int mode,
            int rgbColor,
            String rawText) {
        if (timeMs < 0 || rawText == null) return;
        String clean = sanitizeText(rawText);
        if (clean.isEmpty()) return;
        String id =
                (rawId == null || rawId.trim().isEmpty())
                        ? syntheticId(timeMs, mode, rgbColor, clean)
                        : rawId.trim();
        out.add(new DanmuItem(id, timeMs, mode, rgbColor & 0xFFFFFF, clean));
    }

    private static String sanitizeText(String raw) {
        StringBuilder sb = new StringBuilder(Math.min(raw.length(), MAX_TEXT_LENGTH));
        for (int i = 0; i < raw.length(); i++) {
            char ch = raw.charAt(i);
            if (ch < 0x20 || ch == 0x7F) {
                sb.append(' ');
            } else {
                sb.append(ch);
            }
            if (sb.length() >= MAX_TEXT_LENGTH) break;
        }
        String trimmed = sb.toString().trim();
        return trimmed.length() > MAX_TEXT_LENGTH ? trimmed.substring(0, MAX_TEXT_LENGTH) : trimmed;
    }

    private static String syntheticId(long timeMs, int mode, int color, String text) {
        return "h_"
                + timeMs
                + "_"
                + mode
                + "_"
                + (color & 0xFFFFFF)
                + "_"
                + Integer.toHexString(text.hashCode());
    }

    public static int normalizeMode(int mode) {
        if (mode == 4 || mode == 5) return mode;
        return 1;
    }

    public static List<DanmuItem> sortDedupAndCap(List<DanmuItem> items, int maxItems) {
        if (items == null || items.isEmpty()) return Collections.emptyList();
        List<DanmuItem> sorted = new ArrayList<>(items);
        Collections.sort(sorted, ITEM_ORDER);
        Map<String, DanmuItem> dedup = new LinkedHashMap<>();
        for (DanmuItem item : sorted) {
            if (!dedup.containsKey(item.id)) {
                dedup.put(item.id, item);
                if (dedup.size() >= maxItems) break;
            }
        }
        return new ArrayList<>(dedup.values());
    }

    private static String buildCleanFileName(MatchQuery query) {
        String t = cleanTitle(query.title);
        if (t.isEmpty()) return "";
        if (query.seasonNumber > 0 && query.episodeIndex > 0) {
            String sStr =
                    query.seasonNumber < 10
                            ? ("S0" + query.seasonNumber)
                            : ("S" + query.seasonNumber);
            String eStr =
                    query.episodeIndex < 10
                            ? ("E0" + query.episodeIndex)
                            : ("E" + query.episodeIndex);
            return t + " " + sStr + eStr;
        }
        if (query.episodeIndex > 0) {
            return t
                    + " E"
                    + (query.episodeIndex < 10 ? "0" + query.episodeIndex : query.episodeIndex);
        }
        if (query.seasonNumber > 0) {
            return t
                    + " S"
                    + (query.seasonNumber < 10 ? "0" + query.seasonNumber : query.seasonNumber);
        }
        String ep = cleanTitle(query.episodeTitle);
        if (!ep.isEmpty() && !ep.equalsIgnoreCase(t)) {
            return t + " " + ep;
        }
        return t;
    }

    private static final Pattern FILE_SIZE_BRACKET_PAT =
            Pattern.compile("(?i)[\\[【(（]\\s*\\d+(?:\\.\\d+)?\\s*[kmgtp]i?b?\\s*[\\]】)）]");
    private static final Pattern CONTAINER_EXT_TAIL_PAT =
            Pattern.compile("(?i)\\.(?:mkv|mp4|avi|mov|ts|m2ts|flv|webm|rmvb|wmv|m4v|iso)\\s*$");
    private static final Pattern RELEASE_BRACKET_NOISE_PAT =
            Pattern.compile(
                    "(?i)[\\[【(（][^\\]】)）]*(?:4k|8k|2k|1080p|2160p|720p|hdr|dovi|杜比|蓝光|原盘|diy|简繁|中字|中英|双语|国语|粤语|特效|更新|全\\d+集|完结|连载|web-?dl|bluray|remux)[^\\]】)）]*[\\]】)）]");
    private static final Pattern INLINE_EP_SPEC_TAIL_PAT =
            Pattern.compile(
                    "(?i)[._\\s\\-]+(?:s0*\\d{1,2}[._\\s\\-]*e(?:p)?\\.?\\s*\\d{1,4}|2160p|1080p|720p|4k|8k|web-?dl|webrip|bluray|bdrip|remux|h\\.?26[45]|x26[45]|hevc|hdr\\d*|dovi)\\b.*$");
    private static final Pattern LEADING_FANSUB_BRACKETS_PAT =
            Pattern.compile("^(?:\\s*[\\[【][^\\]】]{1,28}[\\]】]\\s*)+");
    private static final Pattern TRAILING_META_BRACKETS_PAT =
            Pattern.compile("(?:\\s*[\\[【(（][^\\]】)）]{1,36}[\\]】)）])+\\s*$");
    private static final Pattern TRAILING_ANIME_EP_DASH_PAT =
            Pattern.compile("(?i)\\s+-\\s+\\d{1,4}(?:v\\d)?(?:\\s*(?:end|完))?\\s*$");

    static String cleanTitle(String raw) {
        if (raw == null) return "";
        String working = raw.replaceAll("[\\p{Cntrl}]+", " ").trim();
        if (working.isEmpty()) return "";
        working = CONTAINER_EXT_TAIL_PAT.matcher(working).replaceAll("");
        working = FILE_SIZE_BRACKET_PAT.matcher(working).replaceAll(" ");
        working = RELEASE_BRACKET_NOISE_PAT.matcher(working).replaceAll(" ");
        String noTrailBrackets = TRAILING_META_BRACKETS_PAT.matcher(working).replaceAll("").trim();
        if (!noTrailBrackets.isEmpty()) working = noTrailBrackets;
        String noLeadGroup = LEADING_FANSUB_BRACKETS_PAT.matcher(working).replaceAll("").trim();
        if (!noLeadGroup.isEmpty()) working = noLeadGroup;
        String noTrailAfterLead = TRAILING_META_BRACKETS_PAT.matcher(working).replaceAll("").trim();
        if (!noTrailAfterLead.isEmpty()) working = noTrailAfterLead;
        String noEpDash = TRAILING_ANIME_EP_DASH_PAT.matcher(working).replaceAll("").trim();
        if (!noEpDash.isEmpty()) working = noEpDash;
        String noSpec = INLINE_EP_SPEC_TAIL_PAT.matcher(working).replaceAll("").trim();
        if (!noSpec.isEmpty()) working = noSpec;
        // Unwrap only if the entire remaining title is enclosed in a single outer [Title] / 【Title】
        if ((working.startsWith("[")
                        && working.endsWith("]")
                        && working.indexOf(']') == working.length() - 1)
                || (working.startsWith("【")
                        && working.endsWith("】")
                        && working.indexOf('】') == working.length() - 1)) {
            String inner = working.substring(1, working.length() - 1).trim();
            if (!inner.isEmpty()) working = inner;
        }
        String cleaned =
                working.replaceAll("^[._\\-\\s]+|[._\\-\\s]+$", "")
                        .replace('.', ' ')
                        .replaceAll("\\s+", " ")
                        .trim();
        return cleaned.isEmpty()
                ? raw.replaceAll("[\\p{Cntrl}]+", " ").replaceAll("\\s+", " ").trim()
                : cleaned;
    }

    private static String stringifyId(Object val) {
        if (val == null || val == JSONObject.NULL) return "";
        return String.valueOf(val).trim();
    }

    private static String stripIllegalXmlChars(String s) {
        StringBuilder sb = new StringBuilder(s.length());
        for (int i = 0; i < s.length(); i++) {
            char ch = s.charAt(i);
            if (ch == 0x9
                    || ch == 0xA
                    || ch == 0xD
                    || (ch >= 0x20 && ch <= 0xD7FF)
                    || (ch >= 0xE000 && ch <= 0xFFFD)) {
                sb.append(ch);
            }
        }
        return sb.toString();
    }

    private static String unescapeXml(String raw) {
        if (raw == null || raw.isEmpty()) return "";
        String s = raw.trim();
        if (s.startsWith("<![CDATA[") && s.endsWith("]]>")) {
            s = s.substring(9, s.length() - 3);
        }
        return s.replace("&amp;", "&")
                .replace("&lt;", "<")
                .replace("&gt;", ">")
                .replace("&quot;", "\"")
                .replace("&apos;", "'")
                .replace("&#39;", "'");
    }
}
