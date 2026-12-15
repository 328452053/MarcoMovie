package com.pilipala.marcomovie;

import android.content.Context;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Multi-platform ratings aggregator (TMDB, Douban, Bangumi, Trakt, IMDb / RottenTomatoes via
 * MDBList) and Airing / Follow Calendar client (Bangumi broadcast schedule + user Bangumi/Trakt
 * watching collection). Zero built-in credentials.
 */
final class TrackingRatingService {
    interface Callback<T> {
        void onResult(T value);
    }

    static final class MultiRating {
        double tmdb;
        double douban;
        double bangumi;
        double imdb;
        int rottenTomatoes;
        int rtAudience;
        int mdblistScore;
        int metacritic;
        double trakt;
        int resolvedTmdbId;
        String imdbId = "";
    }

    static final class MdblistSearchHit {
        final int tmdbId;
        final String imdbId;
        final int score;

        MdblistSearchHit(int tmdbId, String imdbId, int score) {
            this.tmdbId = tmdbId;
            this.imdbId = imdbId == null ? "" : imdbId.trim();
            this.score = score;
        }
    }

    private static final long MDBLIST_CACHE_TTL_MS = 24L * 60L * 60L * 1000L;
    private static final int MDBLIST_MEM_CACHE_MAX = 64;
    private static final Map<String, CachedMdblist> MDBLIST_MEM_CACHE =
            Collections.synchronizedMap(
                    new LinkedHashMap<String, CachedMdblist>(32, 0.75f, true) {
                        @Override
                        protected boolean removeEldestEntry(Map.Entry<String, CachedMdblist> e) {
                            return size() > MDBLIST_MEM_CACHE_MAX;
                        }
                    });

    private static final class CachedMdblist {
        final String rawJson;
        final long fetchedAtMs;

        CachedMdblist(String rawJson, long fetchedAtMs) {
            this.rawJson = rawJson;
            this.fetchedAtMs = fetchedAtMs;
        }
    }

    static final class CalendarEntry {
        final int weekday; // 1=Mon .. 7=Sun
        final String title;
        final String subtitle;
        final String posterUrl;
        final double rating;
        final String sourceBadge;

        CalendarEntry(
                int weekday,
                String title,
                String subtitle,
                String posterUrl,
                double rating,
                String sourceBadge) {
            this.weekday = weekday;
            this.title = title;
            this.subtitle = subtitle;
            this.posterUrl = posterUrl;
            this.rating = rating;
            this.sourceBadge = sourceBadge;
        }
    }

    private TrackingRatingService() {}

    static boolean hasMdblistKey(MainActivity a) {
        if (a == null) return false;
        return !a.secretsPrefs().getString(Prefs.SECRET_MDBLIST_API_KEY, "").trim().isEmpty();
    }

    static String mdblistStatusSummary(MainActivity a) {
        return hasMdblistKey(a) ? "已配置" : "未配置";
    }

    static String buildMdblistUrl(String baseUrl, String apiKey, int tmdbId, boolean isTv)
            throws Exception {
        String base =
                baseUrl == null || baseUrl.trim().isEmpty()
                        ? "https://api.mdblist.com/"
                        : baseUrl.trim();
        if (!base.endsWith("/") && !base.contains("?")) base = base + "/";
        return base
                + "?apikey="
                + URLEncoder.encode(apiKey == null ? "" : apiKey.trim(), "UTF-8")
                + "&tm="
                + tmdbId
                + "&m="
                + (isTv ? "show" : "movie");
    }

    static String buildMdblistImdbUrl(String baseUrl, String apiKey, String imdbId)
            throws Exception {
        String base =
                baseUrl == null || baseUrl.trim().isEmpty()
                        ? "https://api.mdblist.com/"
                        : baseUrl.trim();
        if (!base.endsWith("/") && !base.contains("?")) base = base + "/";
        return base
                + "?apikey="
                + URLEncoder.encode(apiKey == null ? "" : apiKey.trim(), "UTF-8")
                + "&i="
                + URLEncoder.encode(imdbId == null ? "" : imdbId.trim(), "UTF-8");
    }

    static String buildMdblistSearchUrl(
            String baseUrl, String apiKey, String query, String year, boolean isTv)
            throws Exception {
        String base =
                baseUrl == null || baseUrl.trim().isEmpty()
                        ? "https://api.mdblist.com/"
                        : baseUrl.trim();
        if (!base.endsWith("/") && !base.contains("?")) base = base + "/";
        StringBuilder url = new StringBuilder();
        url.append(base)
                .append("?apikey=")
                .append(URLEncoder.encode(apiKey == null ? "" : apiKey.trim(), "UTF-8"))
                .append("&s=")
                .append(URLEncoder.encode(query == null ? "" : query.trim(), "UTF-8"))
                .append("&m=")
                .append(isTv ? "show" : "movie");
        if (year != null && year.trim().matches("(19|20)\\d{2}")) {
            url.append("&y=").append(year.trim());
        }
        return url.toString();
    }

    static MdblistSearchHit parseMdblistSearchFirst(String raw, String expectedYear, boolean isTv) {
        if (raw == null || !raw.trim().startsWith("{")) return null;
        try {
            JSONObject obj = new JSONObject(raw);
            JSONArray list = obj.optJSONArray("search");
            if (list == null || list.length() == 0) return null;
            String wantType = isTv ? "show" : "movie";
            int wantYear = 0;
            if (expectedYear != null && expectedYear.trim().matches("(19|20)\\d{2}")) {
                wantYear = Integer.parseInt(expectedYear.trim());
            }
            JSONObject best = null;
            int bestRank = Integer.MIN_VALUE;
            int limit = Math.min(list.length(), 8);
            for (int i = 0; i < limit; i++) {
                JSONObject item = list.optJSONObject(i);
                if (item == null) continue;
                int tm = item.optInt("tmdbid", 0);
                String im = Cms.optSafeString(item, "imdbid");
                if (tm <= 0 && !im.startsWith("tt")) continue;
                int rank = 100 - i * 4;
                String mt = Cms.optSafeString(item, "mediatype").toLowerCase(Locale.ROOT);
                if (wantType.equals(mt)) rank += 25;
                int yr = item.optInt("year", 0);
                if (wantYear > 0 && yr > 0) {
                    int diff = Math.abs(yr - wantYear);
                    if (diff == 0) rank += 25;
                    else if (diff == 1) rank += 12;
                    else if (diff > 3) rank -= 15;
                }
                if (item.optInt("score", 0) > 0) rank += 6;
                if (rank > bestRank) {
                    bestRank = rank;
                    best = item;
                }
            }
            if (best == null) return null;
            return new MdblistSearchHit(
                    best.optInt("tmdbid", 0),
                    Cms.optSafeString(best, "imdbid"),
                    best.optInt("score", 0));
        } catch (Exception ignored) {
            return null;
        }
    }

    static void parseMdblistResponse(String raw, MultiRating r) {
        if (raw == null || !raw.trim().startsWith("{") || r == null) return;
        try {
            JSONObject obj = new JSONObject(raw);
            int topScore = obj.optInt("score", 0);
            if (topScore <= 0) topScore = obj.optInt("score_average", 0);
            if (topScore >= 1 && topScore <= 100) {
                r.mdblistScore = topScore;
            }
            int tmdbId = obj.optInt("tmdbid", 0);
            if (tmdbId > 0) r.resolvedTmdbId = tmdbId;
            String imdbId = Cms.optSafeString(obj, "imdbid");
            if (!imdbId.isEmpty()) r.imdbId = imdbId;

            JSONArray ratings = obj.optJSONArray("ratings");
            if (ratings == null) return;
            for (int i = 0; i < ratings.length(); i++) {
                JSONObject item = ratings.optJSONObject(i);
                if (item == null) continue;
                String src = item.optString("source", "").toLowerCase(Locale.ROOT);
                double val = item.optDouble("value", 0.0);
                if (Double.isNaN(val) || val <= 0) {
                    double scoreField = item.optDouble("score", 0.0);
                    if (!Double.isNaN(scoreField) && scoreField > 0) val = scoreField;
                }
                if ("imdb".equals(src) && val > 0) {
                    r.imdb = val > 10 ? val / 10.0 : val;
                } else if ("tomatoes".equals(src) && val > 0) {
                    r.rottenTomatoes = Math.min(100, Math.max(1, (int) Math.round(val)));
                } else if ("tomatoesaudience".equals(src) && val > 0) {
                    r.rtAudience = Math.min(100, Math.max(1, (int) Math.round(val)));
                } else if ("metacritic".equals(src) && val > 0) {
                    r.metacritic = Math.min(100, Math.max(1, (int) Math.round(val)));
                } else if ("mdblist".equals(src) && val > 0) {
                    r.mdblistScore = Math.min(100, Math.max(1, (int) Math.round(val)));
                } else if ("trakt".equals(src) && val > 0) {
                    r.trakt = val > 10 ? val / 10.0 : val;
                } else if ("tmdb".equals(src) && val > 0 && r.tmdb <= 0) {
                    r.tmdb = val > 10 ? val / 10.0 : val;
                }
            }
        } catch (Exception ignored) {
        }
    }

    /**
     * Tests user-provided MDBList API key against a stable known movie (TMDB #550). Never logs the
     * URL or API key. Returns {@code null} on success or a concise Chinese error message.
     */
    static String testMdblistConnectivity(String apiKey) {
        String key = apiKey == null ? "" : apiKey.trim();
        if (key.isEmpty()) return "请先填写 MDBList API Key";
        try {
            String url = buildMdblistUrl("https://api.mdblist.com/", key, 550, false);
            String raw = TmdbService.httpGet(url, Collections.emptyMap());
            if (raw == null || raw.trim().isEmpty()) {
                return "未收到 MDBList 响应，请检查网络";
            }
            String trimmed = raw.trim();
            if (!trimmed.startsWith("{")) {
                return "MDBList 返回内容异常，请稍后重试";
            }
            JSONObject obj = new JSONObject(trimmed);
            String err = Cms.optSafeString(obj, "error");
            if (!err.isEmpty()) {
                String lower = err.toLowerCase(Locale.ROOT);
                if (lower.contains("invalid") || lower.contains("key") || lower.contains("auth")) {
                    return "API Key 无效或未启用，请检查是否复制完整";
                }
                if (lower.contains("limit") || lower.contains("rate")) {
                    return "已达今日免费额度上限，次日自动恢复";
                }
                return "MDBList 校验失败，请检查密钥";
            }
            if (obj.has("response") && !obj.optBoolean("response", true)) {
                return "API Key 校验未通过，请核对密钥";
            }
            MultiRating probe = new MultiRating();
            parseMdblistResponse(trimmed, probe);
            if (probe.mdblistScore > 0
                    || probe.rottenTomatoes > 0
                    || probe.imdb > 0
                    || probe.tmdb > 0) {
                return null;
            }
            return "连接成功但未解析到评分数据，请确认密钥有效";
        } catch (Exception e) {
            return "网络无法访问 api.mdblist.com，请检查网络连接";
        }
    }

    static void clearMdblistCache(Context ctx) {
        MDBLIST_MEM_CACHE.clear();
        if (ctx == null) return;
        try {
            File dir = new File(ctx.getCacheDir(), "mdblist_ratings_v1");
            File[] files = dir.isDirectory() ? dir.listFiles() : null;
            if (files != null) {
                for (File f : files) {
                    if (f != null && f.isFile()) f.delete();
                }
            }
        } catch (Throwable ignored) {
        }
    }

    private static String readMdblistCache(Context ctx, String cacheKey) {
        long now = System.currentTimeMillis();
        CachedMdblist mem = MDBLIST_MEM_CACHE.get(cacheKey);
        if (mem != null && now - mem.fetchedAtMs < MDBLIST_CACHE_TTL_MS) {
            return mem.rawJson;
        }
        if (ctx == null) return null;
        try {
            File f = new File(new File(ctx.getCacheDir(), "mdblist_ratings_v1"), cacheKey + ".json");
            if (!f.isFile() || now - f.lastModified() >= MDBLIST_CACHE_TTL_MS || f.length() > 256 * 1024) {
                return null;
            }
            try (FileInputStream in = new FileInputStream(f)) {
                byte[] data = new byte[(int) f.length()];
                int off = 0;
                while (off < data.length) {
                    int n = in.read(data, off, data.length - off);
                    if (n < 0) break;
                    off += n;
                }
                String txt = new String(data, 0, off, StandardCharsets.UTF_8);
                if (txt.trim().startsWith("{")) {
                    MDBLIST_MEM_CACHE.put(cacheKey, new CachedMdblist(txt, f.lastModified()));
                    return txt;
                }
            }
        } catch (Throwable ignored) {
        }
        return null;
    }

    private static void writeMdblistCache(Context ctx, String cacheKey, String rawJson) {
        if (rawJson == null || !rawJson.trim().startsWith("{")) return;
        long now = System.currentTimeMillis();
        MDBLIST_MEM_CACHE.put(cacheKey, new CachedMdblist(rawJson, now));
        if (ctx == null) return;
        try {
            File dir = new File(ctx.getCacheDir(), "mdblist_ratings_v1");
            if (!dir.exists()) dir.mkdirs();
            File f = new File(dir, cacheKey + ".json");
            try (FileOutputStream out = new FileOutputStream(f, false)) {
                out.write(rawJson.getBytes(StandardCharsets.UTF_8));
            }
        } catch (Throwable ignored) {
        }
    }

    /**
     * Fetches MDBList + Rotten Tomatoes (+ IMDb / Trakt / TMDB) ratings for Detail pages. Uses
     * direct {@code tmdbId} when available, and gracefully falls back to MDBList title+year search
     * when TMDB API is not configured.
     */
    static void lookupMdblistAsync(
            final MainActivity a,
            final String rawTitle,
            final String originalTitle,
            final String year,
            final int tmdbId,
            final boolean isTv,
            final Callback<MultiRating> callback) {
        if (a == null || callback == null) return;
        final String mdbKey = a.secretsPrefs().getString(Prefs.SECRET_MDBLIST_API_KEY, "").trim();
        if (mdbKey.isEmpty()) {
            callback.onResult(new MultiRating());
            return;
        }
        final int ticket = a.generation;
        final String cleanPrimary =
                EpisodeNameCleaner.cleanSearchTitle(
                        SeasonParser.parseSeasonMeta(rawTitle == null ? "" : rawTitle).baseTitle);
        final String cleanOrig = originalTitle == null ? "" : originalTitle.trim();
        final String cleanYear = year == null ? "" : year.trim();
        final String cacheKey =
                tmdbId > 0
                        ? ((isTv ? "tv_" : "mv_") + tmdbId)
                        : ("q_"
                                + Integer.toHexString(
                                        ((isTv ? "tv|" : "mv|")
                                                        + cleanOrig
                                                        + "|"
                                                        + cleanPrimary
                                                        + "|"
                                                        + cleanYear)
                                                .toLowerCase(Locale.ROOT)
                                                .hashCode()));
        final Context cacheCtx = a.privateMode ? null : a.getApplicationContext();

        a.worker.execute(
                () -> {
                    final MultiRating r = new MultiRating();
                    try {
                        String cached = readMdblistCache(cacheCtx, cacheKey);
                        if (cached != null) {
                            parseMdblistResponse(cached, r);
                        } else {
                            String raw = null;
                            if (tmdbId > 0) {
                                String url =
                                        buildMdblistUrl(
                                                "https://api.mdblist.com/", mdbKey, tmdbId, isTv);
                                raw = TmdbService.httpGet(url, Collections.emptyMap());
                                if ((raw == null || !raw.trim().startsWith("{"))
                                        || raw.contains("\"response\":false")) {
                                    // Retry alternate media type in case source metadata mis-tagged
                                    // a miniseries or movie.
                                    String altUrl =
                                            buildMdblistUrl(
                                                    "https://api.mdblist.com/",
                                                    mdbKey,
                                                    tmdbId,
                                                    !isTv);
                                    String altRaw =
                                            TmdbService.httpGet(altUrl, Collections.emptyMap());
                                    if (altRaw != null
                                            && altRaw.trim().startsWith("{")
                                            && !altRaw.contains("\"response\":false")) {
                                        raw = altRaw;
                                    }
                                }
                            } else {
                                // Search fallback when TMDB API is not configured.
                                String[] queries =
                                        !cleanOrig.isEmpty() && !cleanOrig.equalsIgnoreCase(cleanPrimary)
                                                ? new String[] {cleanOrig, cleanPrimary}
                                                : new String[] {cleanPrimary};
                                MdblistSearchHit hit = null;
                                for (String q : queries) {
                                    if (q == null || q.trim().isEmpty()) continue;
                                    String sUrl =
                                            buildMdblistSearchUrl(
                                                    "https://api.mdblist.com/",
                                                    mdbKey,
                                                    q,
                                                    cleanYear,
                                                    isTv);
                                    String sRaw = TmdbService.httpGet(sUrl, Collections.emptyMap());
                                    hit = parseMdblistSearchFirst(sRaw, cleanYear, isTv);
                                    if (hit != null) break;
                                }
                                if (hit != null) {
                                    if (hit.tmdbId > 0) {
                                        String dUrl =
                                                buildMdblistUrl(
                                                        "https://api.mdblist.com/",
                                                        mdbKey,
                                                        hit.tmdbId,
                                                        isTv);
                                        raw = TmdbService.httpGet(dUrl, Collections.emptyMap());
                                    } else if (hit.imdbId.startsWith("tt")) {
                                        String dUrl =
                                                buildMdblistImdbUrl(
                                                        "https://api.mdblist.com/",
                                                        mdbKey,
                                                        hit.imdbId);
                                        raw = TmdbService.httpGet(dUrl, Collections.emptyMap());
                                    }
                                    if (hit.score >= 1 && hit.score <= 100) {
                                        r.mdblistScore = hit.score;
                                    }
                                }
                            }
                            if (raw != null
                                    && raw.trim().startsWith("{")
                                    && !raw.contains("\"error\"")) {
                                parseMdblistResponse(raw, r);
                                if (r.mdblistScore > 0
                                        || r.rottenTomatoes > 0
                                        || r.imdb > 0
                                        || r.tmdb > 0) {
                                    writeMdblistCache(cacheCtx, cacheKey, raw);
                                }
                            }
                        }
                    } catch (Exception ignored) {
                        // Never log URL or exception message that might carry apikey.
                    }
                    a.ui.post(
                            () -> {
                                if (!a.isFinishing() && ticket == a.generation) {
                                    callback.onResult(r);
                                }
                            });
                });
    }

    static void lookupRatingsAsync(
            final MainActivity a,
            final String rawTitle,
            final int tmdbId,
            final boolean isTv,
            final double knownTmdb,
            final double knownDouban,
            final Callback<MultiRating> callback) {
        if (a == null || rawTitle == null || callback == null) return;
        final int ticket = a.generation;
        final String cleanTitle =
                EpisodeNameCleaner.cleanSearchTitle(
                        SeasonParser.parseSeasonMeta(rawTitle).baseTitle);
        a.worker.execute(
                () -> {
                    final MultiRating r = new MultiRating();
                    r.tmdb = knownTmdb;
                    r.douban = knownDouban;

                    // 1. Bangumi subject rating lookup (official public API)
                    try {
                        String bgmUrl =
                                "https://api.bgm.tv/search/subject/"
                                        + URLEncoder.encode(cleanTitle, "UTF-8")
                                        + "?type=2&responseGroup=small&max_results=3";
                        Map<String, String> headers = new HashMap<>();
                        String bgmToken =
                                a.secretsPrefs().getString(Prefs.SECRET_BANGUMI_TOKEN, "").trim();
                        if (!bgmToken.isEmpty()) {
                            headers.put("Authorization", "Bearer " + bgmToken);
                        }
                        String raw = TmdbService.httpGet(bgmUrl, headers);
                        if (raw != null && raw.startsWith("{")) {
                            JSONArray list = new JSONObject(raw).optJSONArray("list");
                            if (list != null && list.length() > 0) {
                                JSONObject first = list.getJSONObject(0);
                                JSONObject ratingObj = first.optJSONObject("rating");
                                if (ratingObj != null) {
                                    r.bangumi = ratingObj.optDouble("score", 0.0);
                                }
                            }
                        }
                    } catch (Exception ignored) {
                    }

                    // 2. MDBList multi-score lookup when user configured SECRET_MDBLIST_API_KEY
                    String mdbKey =
                            a.secretsPrefs().getString(Prefs.SECRET_MDBLIST_API_KEY, "").trim();
                    if (!mdbKey.isEmpty() && tmdbId > 0) {
                        try {
                            String url =
                                    buildMdblistUrl(
                                            "https://api.mdblist.com/", mdbKey, tmdbId, isTv);
                            String raw = TmdbService.httpGet(url, Collections.emptyMap());
                            parseMdblistResponse(raw, r);
                        } catch (Exception ignored) {
                            // Never log URL or exception message that might carry apikey.
                        }
                    }

                    a.ui.post(
                            () -> {
                                if (!a.isFinishing() && ticket == a.generation) {
                                    callback.onResult(r);
                                }
                            });
                });
    }

    /**
     * Loads the weekly broadcast & personal watching calendar (Bangumi weekly schedule + optional
     * user Bangumi watching collection + optional Trakt show calendar).
     */
    static void fetchFollowCalendarAsync(
            final MainActivity a, final Callback<List<CalendarEntry>> callback) {
        if (a == null || callback == null) return;
        final int ticket = a.generation;
        a.worker.execute(
                () -> {
                    final List<CalendarEntry> out = new ArrayList<>();
                    Map<Integer, String> watching = new HashMap<>();
                    // 1. User's personal Trakt watching calendar if configured
                    String traktToken =
                            a.secretsPrefs().getString(Prefs.SECRET_TRAKT_TOKEN, "").trim();
                    String traktClient =
                            a.secretsPrefs().getString(Prefs.SECRET_TRAKT_CLIENT_ID, "").trim();
                    if (!traktToken.isEmpty() && !traktClient.isEmpty()) {
                        try {
                            Map<String, String> headers = new HashMap<>();
                            headers.put("Authorization", "Bearer " + traktToken);
                            headers.put("trakt-api-version", "2");
                            headers.put("trakt-api-key", traktClient);
                            String raw =
                                    TmdbService.httpGet(
                                            "https://api.trakt.tv/calendars/my/shows/"
                                                    + weekStart()
                                                    + "/7?extended=full",
                                            headers);
                            if (raw != null && raw.startsWith("[")) {
                                JSONArray arr = new JSONArray(raw);
                                for (int i = 0; i < arr.length(); i++) {
                                    JSONObject row = arr.getJSONObject(i);
                                    JSONObject show = row.optJSONObject("show");
                                    JSONObject ep = row.optJSONObject("episode");
                                    int weekday =
                                            airWeekday(
                                                    row.optString("first_aired"),
                                                    java.util.TimeZone.getDefault());
                                    if (show == null || weekday == 0) continue;
                                    String title = show.optString("title", "");
                                    String sub =
                                            ep == null
                                                    ? ""
                                                    : String.format(
                                                            Locale.US,
                                                            "S%02dE%02d %s",
                                                            ep.optInt("season", 1),
                                                            ep.optInt("number", 1),
                                                            ep.optString("title", ""));
                                    out.add(
                                            new CalendarEntry(
                                                    weekday,
                                                    title,
                                                    sub.trim(),
                                                    "",
                                                    show.optDouble("rating", 0.0),
                                                    "Trakt 追剧"));
                                }
                            }
                        } catch (Exception ignored) {
                        }
                    }

                    // 2. User's Bangumi watching collection if username configured
                    String bgmUser =
                            a.secretsPrefs().getString(Prefs.SECRET_BANGUMI_USERNAME, "").trim();
                    if (!bgmUser.isEmpty()) {
                        try {
                            Map<String, String> headers = new HashMap<>();
                            String bgmToken =
                                    a.secretsPrefs()
                                            .getString(Prefs.SECRET_BANGUMI_TOKEN, "")
                                            .trim();
                            if (!bgmToken.isEmpty()) {
                                headers.put("Authorization", "Bearer " + bgmToken);
                            }
                            String raw =
                                    TmdbService.httpGet(
                                            "https://api.bgm.tv/v0/users/"
                                                    + URLEncoder.encode(bgmUser, "UTF-8")
                                                    + "/collections?subject_type=2&type=3&limit=24",
                                            headers);
                            if (raw != null && raw.startsWith("{")) {
                                JSONArray data = new JSONObject(raw).optJSONArray("data");
                                if (data != null) {
                                    for (int i = 0; i < data.length(); i++) {
                                        JSONObject item = data.getJSONObject(i);
                                        JSONObject subj = item.optJSONObject("subject");
                                        if (subj == null) continue;
                                        int epStatus = item.optInt("ep_status", 0);
                                        int epsTotal = subj.optInt("eps", 0);
                                        String sub =
                                                "已看 "
                                                        + epStatus
                                                        + (epsTotal > 0 ? (" / " + epsTotal) : "")
                                                        + " 话";
                                        watching.put(
                                                subj.optInt("id", item.optInt("subject_id")), sub);
                                    }
                                }
                            }
                        } catch (Exception ignored) {
                        }
                    }

                    // 3. Weekly broadcast schedule from Bangumi /calendar
                    try {
                        String raw =
                                Cms.fetchNonHtml(
                                        "https://api.bgm.tv/calendar",
                                        Collections.singletonMap(
                                                "User-Agent",
                                                "Pilipala9919/MarcoMovie (https://github.com/Pilipala9919/MarcoMovie)"));
                        if (raw != null && raw.startsWith("[")) {
                            JSONArray days = new JSONArray(raw);
                            for (int d = 0; d < days.length(); d++) {
                                JSONObject dayObj = days.getJSONObject(d);
                                JSONObject wk = dayObj.optJSONObject("weekday");
                                int dayId = wk == null ? (d + 1) : wk.optInt("id", d + 1);
                                JSONArray items = dayObj.optJSONArray("items");
                                if (items == null) continue;
                                for (int i = 0; i < items.length(); i++) {
                                    JSONObject it = items.getJSONObject(i);
                                    String cn = it.optString("name_cn", "").trim();
                                    String name =
                                            cn.isEmpty() ? it.optString("name", "").trim() : cn;
                                    if (name.isEmpty()) continue;
                                    JSONObject images = it.optJSONObject("images");
                                    String pic =
                                            images == null
                                                    ? ""
                                                    : images.optString(
                                                            "common",
                                                            images.optString("medium", ""));
                                    JSONObject rating = it.optJSONObject("rating");
                                    double score =
                                            rating == null ? 0.0 : rating.optDouble("score", 0.0);
                                    String progress = watching.get(it.optInt("id"));
                                    out.add(
                                            new CalendarEntry(
                                                    dayId,
                                                    name,
                                                    progress == null ? "每周放送" : progress,
                                                    pic,
                                                    score,
                                                    progress == null ? "每日放送" : "Bangumi 在看"));
                                }
                            }
                        }
                    } catch (Exception e) {
                        AppLog.w("TrackingRating", "calendar fetch failed", e);
                    }

                    a.ui.post(
                            () -> {
                                if (!a.isFinishing() && ticket == a.generation) {
                                    callback.onResult(out);
                                }
                            });
                });
    }

    static int airWeekday(String utc, java.util.TimeZone local) {
        if (utc == null || !utc.matches("\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(?:\\.\\d+)?Z"))
            return 0;
        java.text.SimpleDateFormat parser =
                new java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US);
        parser.setTimeZone(java.util.TimeZone.getTimeZone("UTC"));
        parser.setLenient(false);
        try {
            Calendar c = Calendar.getInstance(local);
            c.setTime(parser.parse(utc.substring(0, 19)));
            return (c.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1;
        } catch (java.text.ParseException e) {
            return 0;
        }
    }

    private static String weekStart() {
        Calendar monday = Calendar.getInstance();
        monday.add(Calendar.DATE, 1 - todayWeekday());
        return new java.text.SimpleDateFormat("yyyy-MM-dd", Locale.US).format(monday.getTime());
    }

    static int todayWeekday() {
        int dow = Calendar.getInstance().get(Calendar.DAY_OF_WEEK);
        return dow == Calendar.SUNDAY ? 7 : (dow - 1);
    }
}
