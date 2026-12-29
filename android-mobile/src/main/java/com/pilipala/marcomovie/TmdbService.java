package com.pilipala.marcomovie;

import android.content.SharedPreferences;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.InetAddress;
import java.net.URI;
import java.net.URL;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.text.Normalizer;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.TimeUnit;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import javax.net.ssl.SSLSocketFactory;
import javax.net.ssl.TrustManager;
import javax.net.ssl.TrustManagerFactory;
import javax.net.ssl.X509TrustManager;
import org.json.JSONArray;
import org.json.JSONObject;
import org.jsoup.Jsoup;
import org.jsoup.nodes.Document;
import org.jsoup.nodes.Element;

/**
 * User-configured TMDB v3 metadata/artwork client + TheIntroDB automatic intro/outro timestamp
 * lookup. Supports custom API/image reverse proxies and disk caching; zero built-in keys.
 */
final class TmdbService {
    interface Callback<T> {
        void onResult(T value);
    }

    static final class EpisodeStill {
        final int episodeNumber;
        final String name;
        final String overview;
        final String stillUrl;
        final String airDate;
        final int runtimeMinutes;

        EpisodeStill(
                int episodeNumber,
                String name,
                String overview,
                String stillUrl,
                String airDate,
                int runtimeMinutes) {
            this.episodeNumber = episodeNumber;
            this.name = name;
            this.overview = overview;
            this.stillUrl = stillUrl;
            this.airDate = airDate;
            this.runtimeMinutes = runtimeMinutes;
        }
    }

    static final class CastCredit {
        final int personId;
        final String name;
        final String role;
        final String profileUrl;

        CastCredit(int personId, String name, String role, String profileUrl) {
            this.personId = personId;
            this.name = name == null ? "" : name.trim();
            this.role = role == null ? "" : role.trim();
            this.profileUrl = profileUrl == null ? "" : profileUrl.trim();
        }
    }

    static final class EnrichedMeta {
        final int tmdbId;
        final boolean isTv;
        final String title;
        final String originalTitle;
        final String originalLanguage;
        final List<String> originCountries;
        final String overview;
        final String posterUrl;
        final String backdropUrl;
        final double voteAverage;
        final String releaseYear;
        final String genres;
        final String castLine;
        final List<CastCredit> castCredits = new ArrayList<>();
        final Map<Integer, EpisodeStill> episodes = new HashMap<>();

        EnrichedMeta(
                int tmdbId,
                boolean isTv,
                String title,
                String overview,
                String posterUrl,
                String backdropUrl,
                double voteAverage,
                String releaseYear,
                String genres,
                String castLine) {
            this(
                    tmdbId,
                    isTv,
                    title,
                    "",
                    "",
                    Collections.<String>emptyList(),
                    overview,
                    posterUrl,
                    backdropUrl,
                    voteAverage,
                    releaseYear,
                    genres,
                    castLine);
        }

        EnrichedMeta(
                int tmdbId,
                boolean isTv,
                String title,
                String originalTitle,
                String originalLanguage,
                List<String> originCountries,
                String overview,
                String posterUrl,
                String backdropUrl,
                double voteAverage,
                String releaseYear,
                String genres,
                String castLine) {
            this.tmdbId = tmdbId;
            this.isTv = isTv;
            this.title = title;
            this.originalTitle = originalTitle == null ? "" : originalTitle;
            this.originalLanguage = originalLanguage == null ? "" : originalLanguage;
            this.originCountries =
                    originCountries == null || originCountries.isEmpty()
                            ? Collections.<String>emptyList()
                            : Collections.unmodifiableList(new ArrayList<>(originCountries));
            this.overview = overview;
            this.posterUrl = posterUrl;
            this.backdropUrl = backdropUrl;
            this.voteAverage = voteAverage;
            this.releaseYear = releaseYear;
            this.genres = genres;
            this.castLine = castLine;
        }
    }

    /** One millisecond interval from TheIntroDB ({@code endMs < 0} means open-ended to EOF). */
    static final class TimeRange {
        final long startMs;
        final long endMs;

        TimeRange(long startMs, long endMs) {
            this.startMs = startMs;
            this.endMs = endMs;
        }
    }

    static final class IntroTimestamps {
        final List<TimeRange> intros;
        final List<TimeRange> credits;
        final int introStartSec;
        final int introEndSec;
        final int outroStartSec;

        IntroTimestamps(int introStartSec, int introEndSec, int outroStartSec) {
            List<TimeRange> iList = new ArrayList<>();
            if (introEndSec > Math.max(0, introStartSec)) {
                iList.add(new TimeRange(Math.max(0, introStartSec) * 1000L, introEndSec * 1000L));
            }
            List<TimeRange> cList = new ArrayList<>();
            if (outroStartSec > 0) {
                cList.add(new TimeRange(outroStartSec * 1000L, -1L));
            }
            this.intros = Collections.unmodifiableList(iList);
            this.credits = Collections.unmodifiableList(cList);
            this.introStartSec = introStartSec;
            this.introEndSec = introEndSec;
            this.outroStartSec = outroStartSec;
        }

        IntroTimestamps(List<TimeRange> intros, List<TimeRange> credits) {
            List<TimeRange> cleanIntros =
                    intros == null ? new ArrayList<TimeRange>() : new ArrayList<>(intros);
            List<TimeRange> cleanCredits =
                    credits == null ? new ArrayList<TimeRange>() : new ArrayList<>(credits);
            this.intros = Collections.unmodifiableList(cleanIntros);
            this.credits = Collections.unmodifiableList(cleanCredits);
            if (!this.intros.isEmpty()) {
                TimeRange first = this.intros.get(0);
                this.introStartSec = (int) Math.max(0L, first.startMs / 1000L);
                this.introEndSec = (int) Math.max(0L, first.endMs / 1000L);
            } else {
                this.introStartSec = -1;
                this.introEndSec = -1;
            }
            if (!this.credits.isEmpty()) {
                this.outroStartSec = (int) Math.max(0L, this.credits.get(0).startMs / 1000L);
            } else {
                this.outroStartSec = -1;
            }
        }

        boolean isEmpty() {
            return intros.isEmpty() && credits.isEmpty();
        }
    }

    static final String DEFAULT_API_BASE = "https://api.themoviedb.org/3";
    static final String DEFAULT_IMAGE_BASE = "https://image.tmdb.org/t/p";
    static final String BUILTIN_DEFAULT_IMAGE_PROXY = "https://media.themoviedb.org";
    static final String BUILTIN_DEFAULT_IMAGE_BASE = "https://media.themoviedb.org/t/p";
    static final String BUILTIN_DEFAULT_WEB_BASE = "https://www.themoviedb.org";

    /**
     * Ready-to-deploy personal Cloudflare Worker reverse-proxy script (handles BOTH {@code /3/*}
     * API traffic and {@code /t/p/*} image CDN traffic on a single domain, zero third-party hosts).
     */
    static final String BUILTIN_CLOUDFLARE_WORKER_SCRIPT =
            "export default {\n"
                    + "  async fetch(request) {\n"
                    + "    const url = new URL(request.url);\n"
                    + "    const isImage = url.pathname.startsWith('/t/p/');\n"
                    + "    const upstream = isImage ? 'image.tmdb.org' : 'api.themoviedb.org';\n"
                    + "    const target = new URL(url.pathname + url.search, 'https://' + upstream);\n"
                    + "    const headers = new Headers(request.headers);\n"
                    + "    headers.set('Host', upstream);\n"
                    + "    headers.delete('cf-connecting-ip');\n"
                    + "    const resp = await fetch(target.toString(), {\n"
                    + "      method: request.method,\n"
                    + "      headers,\n"
                    + "      redirect: 'follow',\n"
                    + "      cf: isImage ? { cacheEverything: true, cacheTtl: 604800 } : undefined\n"
                    + "    });\n"
                    + "    const outHeaders = new Headers(resp.headers);\n"
                    + "    outHeaders.set('Access-Control-Allow-Origin', '*');\n"
                    + "    return new Response(resp.body, { status: resp.status, headers: outHeaders });\n"
                    + "  }\n"
                    + "};\n";

    private TmdbService() {}

    static boolean isConfigured(MainActivity a) {
        if (a == null || a.isTvDevice()) return false;
        if (!a.mobilePrefs().getBoolean(Prefs.TMDB_ENABLED, true)) return false;
        String key = a.secretsPrefs().getString(Prefs.SECRET_TMDB_API_KEY, "").trim();
        return !key.isEmpty();
    }

    static boolean isAllowedForArtwork(MainActivity a) {
        return a != null && !a.privateMode && isConfigured(a);
    }

    /**
     * Returns {@code true} whenever TMDB artwork enrichment is enabled and privacy mode is off —
     * including keyless installations using the built-in public read-only gallery + DoH mirror.
     */
    static boolean isPublicGalleryArtworkAllowed(MainActivity a) {
        if (a == null || a.privateMode || a.isTvDevice()) return false;
        return a.mobilePrefs().getBoolean(Prefs.TMDB_ENABLED, true);
    }

    /**
     * Builds a clean TMDB v3 {@code include_image_language} query parameter aligned 1:1 with iOS
     * {@code TmdbNetworkCoordinator.effectiveIncludeImageLanguage}: uses standard 2-letter ISO
     * codes ({@code zh,cn,tw,hk,null,en,ja,ko}) and appends the work's {@code originalLanguage}
     * (e.g. {@code es}, {@code fr}, {@code de}, {@code th}) so foreign releases always return
     * their official original-language ClearLogos alongside textless ({@code null}) key art.
     */
    static String buildIncludeImageLanguage(String preferredLang, String originalLanguage) {
        LinkedHashSet<String> parts = new LinkedHashSet<>();
        parts.add("zh");
        parts.add("cn");
        parts.add("tw");
        parts.add("hk");
        parts.add("null");
        parts.add("en");
        parts.add("ja");
        parts.add("ko");
        appendTwoLetterImageLang(parts, preferredLang);
        appendTwoLetterImageLang(parts, originalLanguage);
        StringBuilder sb = new StringBuilder();
        for (String p : parts) {
            if (sb.length() > 0) sb.append(',');
            sb.append(p);
        }
        return sb.toString();
    }

    private static void appendTwoLetterImageLang(Set<String> dest, String raw) {
        if (raw == null) return;
        String clean = raw.trim().toLowerCase(Locale.ROOT).replace('_', '-');
        if (clean.isEmpty() || "null".equals(clean) || "xx".equals(clean) || "und".equals(clean)) {
            return;
        }
        int dash = clean.indexOf('-');
        String base = dash > 0 ? clean.substring(0, dash) : clean;
        if (base.length() == 2
                && base.charAt(0) >= 'a'
                && base.charAt(0) <= 'z'
                && base.charAt(1) >= 'a'
                && base.charAt(1) <= 'z') {
            dest.add(base);
        }
    }

    static JSONObject fetchImagesJsonSync(MainActivity a, int tmdbId, boolean isTv) {
        return fetchImagesJsonSync(a, tmdbId, isTv, "");
    }

    static JSONObject fetchImagesJsonSync(
            MainActivity a, int tmdbId, boolean isTv, String originalLanguage) {
        if (!isAllowedForArtwork(a) || tmdbId <= 0) return null;
        try {
            String prefLang = a.mobilePrefs().getString(Prefs.TMDB_LANGUAGE, "zh-CN");
            String langs = buildIncludeImageLanguage(prefLang, originalLanguage);
            String path =
                    (isTv ? "/tv/" : "/movie/")
                            + tmdbId
                            + "/images?include_image_language="
                            + URLEncoder.encode(langs, "UTF-8");
            return getJson(a, path, 86400_000L);
        } catch (Exception e) {
            AppLog.w("TmdbService", "fetchImagesJsonSync failed", e);
            return null;
        }
    }

    static final class TmdbWorkMatch {
        final int tmdbId;
        final String mediaType;
        final String title;
        final String originalTitle;
        final String originalLanguage;
        final List<String> originCountries;
        final String releaseYear;
        final String posterPath;
        final String backdropPath;

        TmdbWorkMatch(
                int tmdbId,
                String mediaType,
                String title,
                String originalTitle,
                String originalLanguage,
                List<String> originCountries,
                String releaseYear,
                String posterPath,
                String backdropPath) {
            this.tmdbId = tmdbId;
            this.mediaType = mediaType == null ? "" : mediaType;
            this.title = title == null ? "" : title;
            this.originalTitle = originalTitle == null ? "" : originalTitle;
            this.originalLanguage = originalLanguage == null ? "" : originalLanguage;
            this.originCountries =
                    originCountries == null
                            ? Collections.<String>emptyList()
                            : Collections.unmodifiableList(new ArrayList<>(originCountries));
            this.releaseYear = releaseYear == null ? "" : releaseYear;
            this.posterPath = posterPath == null ? "" : posterPath;
            this.backdropPath = backdropPath == null ? "" : backdropPath;
        }
    }

    private static final Pattern TRANSLIT_HARRY_POTTER = Pattern.compile("哈利波特");
    private static final Pattern CN_CONJUNCTION_SPLIT =
            Pattern.compile("[：:·\\-—]|(?<=[\\u4e00-\\u9fa5]{2,8})[与之](?=[\\u4e00-\\u9fa5]{2,})");

    private static final Pattern GLUED_TRAILING_YEAR =
            Pattern.compile("(?<=[\\u4e00-\\u9fa5A-Za-z])\\s*(?:19|20)\\d{2}\\s*$");

    /**
     * Pure-JVM search query variant generator so titles missing TMDB's middle dot (e.g. {@code
     * 哈利波特与魔法石} vs {@code 哈利·波特与魔法石}), glued release years (e.g. {@code 新聊斋2026} ->
     * {@code 新聊斋} / {@code 聊斋}), regional subtitles, or foreign originals resolve reliably on
     * TMDB {@code /search/multi} and Mainland OGV platforms.
     */
    static List<String> buildTmdbSearchQueryVariants(String rawTitle, String originalTitle) {
        LinkedHashSet<String> variants = new LinkedHashSet<>();
        String cleanPrimary = cleanTitleForTmdbWorkSearch(rawTitle);
        if (!cleanPrimary.isEmpty()) {
            variants.add(cleanPrimary);
            String yearStripped = stripGluedTrailingYear(cleanPrimary);
            if (!yearStripped.isEmpty() && !yearStripped.equals(cleanPrimary)) {
                variants.add(yearStripped);
            }
            String baseForFurther = !yearStripped.isEmpty() ? yearStripped : cleanPrimary;
            String seasonStripped = MobileClearLogoAudit.stripSeasonQualifier(baseForFurther);
            if (!seasonStripped.isEmpty() && !seasonStripped.equals(baseForFurther)) {
                variants.add(seasonStripped);
            }
            if (TRANSLIT_HARRY_POTTER.matcher(baseForFurther).find()) {
                variants.add(TRANSLIT_HARRY_POTTER.matcher(baseForFurther).replaceAll("哈利·波特"));
            }
            Matcher splitM = CN_CONJUNCTION_SPLIT.matcher(baseForFurther);
            if (splitM.find() && splitM.start() >= 2) {
                String prefix = baseForFurther.substring(0, splitM.start()).trim();
                if (prefix.length() >= 2 && !prefix.equals(baseForFurther)) {
                    variants.add(prefix);
                    if (TRANSLIT_HARRY_POTTER.matcher(prefix).find()) {
                        variants.add(TRANSLIT_HARRY_POTTER.matcher(prefix).replaceAll("哈利·波特"));
                    }
                }
            }
            // Reboot/remake "新" prefix variant (e.g. "新聊斋2026" -> "聊斋")
            if (baseForFurther.startsWith("新")
                    && baseForFurther.length() >= 3
                    && MobileClearLogoAudit.containsCjk(baseForFurther)) {
                String unprefixed = baseForFurther.substring(1).trim();
                if (unprefixed.length() >= 2) {
                    variants.add(unprefixed);
                }
            }
        }
        String cleanOrig = originalTitle == null ? "" : originalTitle.trim();
        if (!cleanOrig.isEmpty()) {
            variants.add(cleanOrig);
        }
        return new ArrayList<>(variants);
    }

    static String stripGluedTrailingYear(String raw) {
        if (raw == null) return "";
        String s = raw.trim();
        if (s.isEmpty()) return "";
        String stripped = GLUED_TRAILING_YEAR.matcher(s).replaceAll("").trim();
        return stripped.length() >= 2 ? stripped : s;
    }

    private static String cleanTitleForTmdbWorkSearch(String rawTitle) {
        if (rawTitle == null || rawTitle.trim().isEmpty()) return "";
        SeasonParser.SeasonMeta sm = SeasonParser.parseSeasonMeta(rawTitle);
        String cleaned = EpisodeNameCleaner.cleanSearchTitle(sm.baseTitle);
        if (cleaned == null) return "";
        return stripGluedTrailingYear(cleaned.trim());
    }

    /**
     * Pure-JVM ordered-character &amp; prefix/suffix overlap score for cross-region Chinese titles
     * such as {@code 哈利波特与魔法石} vs TMDB Taiwan {@code 哈利波特：神秘的魔法石}.
     */
    static int scoreCrossRegionTitleSimilarity(String normWant, String normCand) {
        if (normWant == null || normCand == null) return 0;
        int wl = normWant.length();
        int cl = normCand.length();
        if (wl < 4 || cl < 4) return 0;
        int matched = 0;
        int ci = 0;
        for (int wi = 0; wi < wl && ci < cl; wi++) {
            char ch = normWant.charAt(wi);
            int found = normCand.indexOf(ch, ci);
            if (found >= 0) {
                matched++;
                ci = found + 1;
            }
        }
        // Check shared prefix + suffix strength (e.g. "哈利波特" + "魔法石" in "哈利波特神秘的魔法石")
        int commonPrefix = 0;
        int minLen = Math.min(wl, cl);
        while (commonPrefix < minLen
                && normWant.charAt(commonPrefix) == normCand.charAt(commonPrefix)) {
            commonPrefix++;
        }
        int commonSuffix = 0;
        while (commonSuffix < (minLen - commonPrefix)
                && normWant.charAt(wl - 1 - commonSuffix)
                        == normCand.charAt(cl - 1 - commonSuffix)) {
            commonSuffix++;
        }
        float wantCov = matched / (float) wl;
        float lenRatio = minLen / (float) Math.max(wl, cl);
        if (commonPrefix >= 2 && commonSuffix >= 2 && wantCov >= 0.72f && lenRatio >= 0.58f) {
            return 82;
        }
        if (wantCov >= 0.85f && lenRatio >= 0.62f) {
            return 74;
        }
        return 0;
    }

    /**
     * Returns true when a TMDB search hit contains the official Animation genre ID ({@code 16}).
     */
    static boolean hasAnimationGenreId(JSONObject item) {
        if (item == null) return false;
        JSONArray gids = item.optJSONArray("genre_ids");
        if (gids != null) {
            for (int i = 0; i < gids.length(); i++) {
                if (gids.optInt(i, -1) == 16) return true;
            }
        }
        JSONArray genres = item.optJSONArray("genres");
        if (genres != null) {
            for (int i = 0; i < genres.length(); i++) {
                JSONObject g = genres.optJSONObject(i);
                if (g != null && g.optInt("id", -1) == 16) return true;
            }
        }
        return false;
    }

    private static boolean hasAnyGenreMetadata(JSONObject item) {
        if (item == null) return false;
        JSONArray gids = item.optJSONArray("genre_ids");
        if (gids != null && gids.length() > 0) return true;
        JSONArray genres = item.optJSONArray("genres");
        return genres != null && genres.length() > 0;
    }

    static boolean isAnimeWork(Cms.Video video) {
        if (video == null) return false;
        return MobileDetailRoutePicker.classifyWorkMediaKind(video, "")
                == MobileDetailRoutePicker.WORK_KIND_ANIME;
    }

    static boolean isExplicitLiveActionWork(Cms.Video video) {
        if (video == null) return false;
        int kind = MobileDetailRoutePicker.classifyWorkMediaKind(video, "");
        return kind == MobileDetailRoutePicker.WORK_KIND_DRAMA
                || kind == MobileDetailRoutePicker.WORK_KIND_MOVIE;
    }

    static TmdbWorkMatch pickBestTmdbWorkCandidate(
            JSONArray results,
            String wantTitle,
            String wantOriginalTitle,
            String wantYear,
            String wantMediaType,
            boolean isPrimaryDirectQuery) {
        return pickBestTmdbWorkCandidate(
                results,
                wantTitle,
                wantOriginalTitle,
                wantYear,
                wantMediaType,
                isPrimaryDirectQuery,
                false,
                false);
    }

    /**
     * Pure-JVM candidate picker for TMDB {@code /search/multi} combining strict identity scoring,
     * Animation ({@code genre_ids=16}) vs Live-Action disambiguation, cross-region Chinese
     * subtitle similarity, re-release year disambiguation, and iOS-parity TMDB alias trust.
     */
    static TmdbWorkMatch pickBestTmdbWorkCandidate(
            JSONArray results,
            String wantTitle,
            String wantOriginalTitle,
            String wantYear,
            String wantMediaType,
            boolean isPrimaryDirectQuery,
            boolean preferAnime,
            boolean preferLiveAction) {
        if (results == null || results.length() == 0) return null;
        String wType = MobileClearLogoAudit.normalizeMediaType(wantMediaType);
        String normWant = MobileClearLogoAudit.normalizeForStrictCompare(wantTitle);
        String normWantOrig = MobileClearLogoAudit.normalizeForStrictCompare(wantOriginalTitle);
        int wYear = MobileClearLogoAudit.parseYearInt(wantYear);

        JSONObject bestStrict = null;
        int bestStrictScore = MobileClearLogoAudit.MIN_WORK_MATCH_SCORE - 1;

        JSONObject bestCrossOrRerelease = null;
        int bestCrossScore = 64;

        JSONObject bestAliasHit = null;
        double bestAliasScore = 44.0d;

        int limit = Math.min(14, results.length());
        for (int i = 0; i < limit; i++) {
            JSONObject item = results.optJSONObject(i);
            if (item == null) continue;
            String mt = resolveMultiItemMediaType(item);
            int id = item.optInt("id", 0);
            if (mt.isEmpty() || id <= 0) continue;
            if (!wType.isEmpty() && !wType.equals(mt)) continue;

            boolean itemHasAnim = hasAnimationGenreId(item);
            boolean itemHasGenres = hasAnyGenreMetadata(item);
            int kindAdjust = 0;
            if (preferAnime) {
                if (itemHasAnim) kindAdjust = 36;
                else if (itemHasGenres) kindAdjust = -85;
            } else if (preferLiveAction) {
                if (itemHasAnim) kindAdjust = -65;
            }

            String candTitle =
                    "tv".equals(mt) ? item.optString("name", "") : item.optString("title", "");
            String candOrig =
                    "tv".equals(mt)
                            ? item.optString("original_name", "")
                            : item.optString("original_title", "");
            String candDate =
                    "tv".equals(mt)
                            ? item.optString("first_air_date", "")
                            : item.optString("release_date", "");
            String candYear = candDate.length() >= 4 ? candDate.substring(0, 4) : "";
            int cYear = MobileClearLogoAudit.parseYearInt(candYear);

            // Hard reject Anime target matching an explicit non-anime TV drama/movie (e.g. 2026
            // anime 雪中悍刀行 vs 2021 live-action drama 雪中悍刀行)
            if (preferAnime && itemHasGenres && !itemHasAnim) {
                continue;
            }
            if (preferAnime && wYear > 0 && cYear > 0 && Math.abs(wYear - cYear) >= 3) {
                continue;
            }

            // 1. Strict MobileClearLogoAudit match (primary title OR known originalTitle)
            int strictScore =
                    MobileClearLogoAudit.scoreTmdbWorkMatch(
                                    wantTitle, wantYear, wType, candTitle, candOrig, candYear, mt)
                            + kindAdjust;
            if (!normWantOrig.isEmpty()) {
                int origScore =
                        MobileClearLogoAudit.scoreTmdbWorkMatch(
                                        wantOriginalTitle,
                                        wantYear,
                                        wType,
                                        candTitle,
                                        candOrig,
                                        candYear,
                                        mt)
                                + kindAdjust;
                if (origScore > strictScore) strictScore = origScore;
            }
            if (strictScore > bestStrictScore) {
                bestStrictScore = strictScore;
                bestStrict = item;
            }

            // 2. Cross-region Chinese subtitle similarity OR re-release year fallback for long
            // unambiguous titles (e.g. "哈利波特与魔法石" 2024 re-release vs 2001 original, or
            // "哈利波特：神秘的魔法石").
            String normCand = MobileClearLogoAudit.normalizeForStrictCompare(candTitle);
            String normCandOrig = MobileClearLogoAudit.normalizeForStrictCompare(candOrig);
            int baseTitleScore = 0;
            if (!normWant.isEmpty()
                    && (normWant.equals(normCand)
                            || (!normCandOrig.isEmpty() && normWant.equals(normCandOrig)))) {
                baseTitleScore = 90;
            } else {
                baseTitleScore =
                        Math.max(
                                scoreCrossRegionTitleSimilarity(normWant, normCand),
                                scoreCrossRegionTitleSimilarity(normWant, normCandOrig));
            }
            if (baseTitleScore >= 74) {
                int crossScore = baseTitleScore + kindAdjust;
                if (wYear > 0 && cYear > 0) {
                    int diff = Math.abs(wYear - cYear);
                    if (diff == 0) crossScore += 30;
                    else if (diff == 1) crossScore += 15;
                    else if ("movie".equals(mt) && normWant.length() >= 6 && cYear < wYear) {
                        // Classic theatrical re-release in China (e.g., 2001 movie re-released
                        // 2020/2024)
                        crossScore -= 12;
                    } else {
                        crossScore -= 45;
                    }
                }
                if (item.optInt("vote_count", 0) >= 50) crossScore += 8;
                if (crossScore > bestCrossScore) {
                    bestCrossScore = crossScore;
                    bestCrossOrRerelease = item;
                }
            }

            // 3. iOS-parity TMDB internal-alias trust: when searching TMDB directly with a Chinese
            // title (e.g. "以他人之名") whose primary TMDB display title hasn't been localized yet
            // (so TMDB returns "Proxies" / "En nombre de otro" at rank #0 with matching release
            // year), accept the unambiguous year-verified / top-ranked foreign hit.
            if (isPrimaryDirectQuery && i < 4) {
                boolean hasArtwork =
                        !Cms.optSafeString(item, "poster_path", "").isEmpty()
                                || !Cms.optSafeString(item, "backdrop_path", "").isEmpty();
                if (hasArtwork) {
                    double aliasScore = 0.0d;
                    if (wYear > 0 && cYear > 0) {
                        int diff = Math.abs(wYear - cYear);
                        if (diff == 0) aliasScore = 62.0d;
                        else if (diff == 1) aliasScore = 50.0d;
                        else aliasScore = -50.0d;
                    } else if (i == 0 && limit == 1) {
                        // Unique single TMDB search hit for exact query
                        aliasScore = 52.0d;
                    } else if (i == 0 && !MobileClearLogoAudit.containsCjk(candTitle)) {
                        // Top hit returned by TMDB for a CJK query whose primary title is non-CJK
                        // (TMDB matched our CJK query via alternative_titles / translations!)
                        aliasScore = 48.0d;
                    }
                    double pop = Math.max(0.0d, item.optDouble("popularity", 0.0d));
                    aliasScore +=
                            kindAdjust + Math.min(pop, 150.0d) * 0.04d + Math.max(0.0d, 3.0d - i);
                    if (aliasScore > bestAliasScore) {
                        bestAliasScore = aliasScore;
                        bestAliasHit = item;
                    }
                }
            }
        }

        JSONObject chosen =
                bestStrict != null
                        ? bestStrict
                        : (bestCrossOrRerelease != null ? bestCrossOrRerelease : bestAliasHit);
        if (chosen == null) return null;
        return toTmdbWorkMatch(chosen);
    }

    private static String resolveMultiItemMediaType(JSONObject item) {
        String mt = MobileClearLogoAudit.normalizeMediaType(item.optString("media_type", ""));
        if (!mt.isEmpty()) return mt;
        if (item.has("first_air_date") || item.has("name")) return "tv";
        if (item.has("release_date") || item.has("title")) return "movie";
        return "";
    }

    private static TmdbWorkMatch toTmdbWorkMatch(JSONObject item) {
        if (item == null) return null;
        String mt = resolveMultiItemMediaType(item);
        int id = item.optInt("id", 0);
        if (id <= 0 || mt.isEmpty()) return null;
        boolean isTv = "tv".equals(mt);
        String title = Cms.optSafeString(item, isTv ? "name" : "title", "").trim();
        String origTitle =
                Cms.optSafeString(item, isTv ? "original_name" : "original_title", "").trim();
        String origLang = Cms.optSafeString(item, "original_language", "").trim();
        String date = Cms.optSafeString(item, isTv ? "first_air_date" : "release_date", "").trim();
        String year = date.length() >= 4 ? date.substring(0, 4) : "";
        String posterPath = Cms.optSafeString(item, "poster_path", "").trim();
        String backdropPath = Cms.optSafeString(item, "backdrop_path", "").trim();
        List<String> countries = new ArrayList<>();
        JSONArray arr = item.optJSONArray("origin_country");
        if (arr != null) {
            for (int i = 0; i < arr.length(); i++) {
                String c = arr.optString(i, "").trim().toUpperCase(Locale.ROOT);
                if (!c.isEmpty() && !"NULL".equals(c)) countries.add(c);
            }
        }
        return new TmdbWorkMatch(
                id, mt, title, origTitle, origLang, countries, year, posterPath, backdropPath);
    }

    /**
     * Resolves a work's TMDB ID, media type, and original language via TMDB {@code /search/multi}
     * with middle-dot/franchise variants and optional Douban original-title alias fallback (for
     * newly released foreign films such as {@code 以他人之名} -> {@code En nombre de otro} /
     * {@code Proxies} not yet indexed under their Chinese Douban title on TMDB).
     */
    static TmdbWorkMatch searchBestWorkMatchSync(
            MainActivity a,
            String rawTitle,
            String originalTitle,
            String year,
            String preferredMediaType,
            String doubanIdHint) {
        if (!isAllowedForArtwork(a)) return null;
        String effOrig = originalTitle == null ? "" : originalTitle.trim();
        if (effOrig.isEmpty()) {
            effOrig = MobileCuratedDiscovery.peekOriginalTitle(rawTitle, doubanIdHint);
        }
        List<String> queries = buildTmdbSearchQueryVariants(rawTitle, effOrig);
        if (queries.isEmpty()) return null;

        boolean anyNetworkSuccess = false;
        String normMt = MobileClearLogoAudit.normalizeMediaType(preferredMediaType);
        boolean directNoProxy = getApiProxy(a).isEmpty();
        for (int qi = 0; qi < queries.size(); qi++) {
            String q = queries.get(qi);
            JSONObject searchJson = searchMultiSync(a, q);
            if (searchJson == null) {
                // Short-circuit dead direct TMDB loops when transport already cooled down
                if (!anyNetworkSuccess && directNoProxy && isDirectTransportCoolingDown(a)) {
                    break;
                }
                continue;
            }
            anyNetworkSuccess = true;
            JSONArray results = searchJson.optJSONArray("results");
            TmdbWorkMatch hit =
                    pickBestTmdbWorkCandidate(results, rawTitle, effOrig, year, normMt, qi == 0);
            if (hit == null && !normMt.isEmpty()) {
                // Subscription-source CMS tags/episode counts frequently misclassify movie vs tv
                // (e.g. a 2-edition movie guessed as "tv" or a mini-series tagged "电影").
                hit = pickBestTmdbWorkCandidate(results, rawTitle, effOrig, year, "", qi == 0);
            }
            if (hit != null) return hit;
        }

        // Douban original-title alias bridge: when TMDB Chinese-title search returned 0 matches
        // for a foreign release (e.g. "以他人之名" -> "En nombre de otro" / "Proxies"), look up its
        // original foreign title / English alias from Douban Rexxar (cached 24h) and search TMDB.
        if (anyNetworkSuccess && !a.privateMode && MobileClearLogoAudit.containsCjk(rawTitle)) {
            List<String> aliases = fetchDoubanOriginalAliasesSync(a, doubanIdHint, rawTitle, year);
            for (String alias : aliases) {
                if (alias == null || alias.trim().isEmpty()) continue;
                String cleanAlias = alias.trim();
                if (queries.contains(cleanAlias)) continue;
                JSONObject aliasSearch = searchMultiSync(a, cleanAlias);
                if (aliasSearch == null) continue;
                JSONArray aliasResults = aliasSearch.optJSONArray("results");
                TmdbWorkMatch hit =
                        pickBestTmdbWorkCandidate(
                                aliasResults, cleanAlias, rawTitle, year, normMt, true);
                if (hit == null && !normMt.isEmpty()) {
                    hit =
                            pickBestTmdbWorkCandidate(
                                    aliasResults, cleanAlias, rawTitle, year, "", true);
                }
                if (hit != null) return hit;
            }
        }
        return null;
    }

    /**
     * Fetches foreign {@code original_title} and {@code aka[]} aliases from Douban's lightweight
     * Rexxar subject API (cached 24h in {@code tmdb_cache_v1}, skipped in privateMode) so brand-new
     * foreign releases on Douban charts (e.g. {@code 以他人之名} -> {@code En nombre de otro} /
     * {@code Proxies}) always match TMDB reliably.
     */
    static List<String> fetchDoubanOriginalAliasesSync(
            MainActivity a, String doubanIdHint, String rawTitle, String year) {
        if (a == null || a.privateMode) return Collections.emptyList();
        String cleanTitle = cleanTitleForTmdbWorkSearch(rawTitle);
        String cleanDbId = WatchHistory.sanitizeDoubanId(doubanIdHint);
        if (cleanDbId.isEmpty() && cleanTitle.isEmpty()) return Collections.emptyList();

        String cacheKey =
                "douban_alias_v1_"
                        + sha256(
                                cleanDbId
                                        + "|"
                                        + MobileClearLogoAudit.normalizeForStrictCompare(cleanTitle)
                                        + "|"
                                        + MobileClearLogoAudit.extractFourDigitYear(year));
        String cached = readCache(a, cacheKey, 86400_000L);
        if (cached != null) {
            return parseAliasJsonArray(cached);
        }

        LinkedHashSet<String> aliases = new LinkedHashSet<>();
        try {
            String resolvedDbId = cleanDbId;
            String subtype = "";
            if (resolvedDbId.isEmpty() && !cleanTitle.isEmpty()) {
                String sugUrl =
                        "https://movie.douban.com/j/subject_suggest?q="
                                + URLEncoder.encode(cleanTitle, "UTF-8");
                String sugBody = fetchDoubanBridgeJson(sugUrl, "https://movie.douban.com/");
                if (sugBody != null && sugBody.trim().startsWith("[")) {
                    JSONArray arr = new JSONArray(sugBody);
                    String wantNorm = MobileClearLogoAudit.normalizeForStrictCompare(cleanTitle);
                    String wantY = MobileClearLogoAudit.extractFourDigitYear(year);
                    for (int i = 0; i < Math.min(6, arr.length()); i++) {
                        JSONObject item = arr.optJSONObject(i);
                        if (item == null) continue;
                        String type = item.optString("type", "");
                        if ("celebrity".equalsIgnoreCase(type)) continue;
                        String t = item.optString("title", "").trim();
                        String subT = item.optString("sub_title", "").trim();
                        String y = item.optString("year", "").trim();
                        String id = WatchHistory.sanitizeDoubanId(item.optString("id", ""));
                        String tNorm = MobileClearLogoAudit.normalizeForStrictCompare(t);
                        boolean titleOk = !wantNorm.isEmpty() && wantNorm.equals(tNorm);
                        boolean yearOk = wantY.isEmpty() || y.isEmpty() || wantY.equals(y);
                        if (titleOk && yearOk) {
                            if (!subT.isEmpty() && !subT.equalsIgnoreCase(t)) {
                                aliases.add(subT);
                            }
                            if (resolvedDbId.isEmpty() && !id.isEmpty()) {
                                resolvedDbId = id;
                                subtype = type;
                            }
                            break;
                        }
                    }
                }
            }
            if (!resolvedDbId.isEmpty()) {
                String[] kinds =
                        "tv".equalsIgnoreCase(subtype)
                                ? new String[] {"tv", "movie"}
                                : new String[] {"movie", "tv"};
                for (String kind : kinds) {
                    String detUrl =
                            "https://m.douban.com/rexxar/api/v2/" + kind + "/" + resolvedDbId;
                    String detBody = fetchDoubanBridgeJson(detUrl, "https://m.douban.com/");
                    if (detBody != null && detBody.trim().startsWith("{")) {
                        JSONObject obj = new JSONObject(detBody);
                        String orig = obj.optString("original_title", "").trim();
                        if (!orig.isEmpty() && !orig.equalsIgnoreCase(cleanTitle)) {
                            aliases.add(orig);
                        }
                        JSONArray aka = obj.optJSONArray("aka");
                        if (aka != null) {
                            for (int i = 0; i < Math.min(6, aka.length()); i++) {
                                String alt = aka.optString(i, "").trim();
                                if (!alt.isEmpty() && !alt.equalsIgnoreCase(cleanTitle)) {
                                    // Prefer Latin/English or distinct regional aliases first
                                    aliases.add(alt);
                                }
                            }
                        }
                        if (!aliases.isEmpty()) break;
                    }
                }
            }
        } catch (Throwable ignored) {
        }

        // Put non-CJK (original/English) aliases ahead of CJK aliases for fastest TMDB resolution.
        List<String> ordered = new ArrayList<>(aliases.size());
        for (String s : aliases) {
            if (!MobileClearLogoAudit.containsCjk(s)) ordered.add(s);
        }
        for (String s : aliases) {
            if (MobileClearLogoAudit.containsCjk(s)) ordered.add(s);
        }
        try {
            JSONArray outArr = new JSONArray();
            for (int i = 0; i < Math.min(4, ordered.size()); i++) {
                outArr.put(ordered.get(i));
            }
            writeCache(a, cacheKey, outArr.toString());
        } catch (Throwable ignored) {
        }
        return ordered.size() > 4 ? ordered.subList(0, 4) : ordered;
    }

    private static List<String> parseAliasJsonArray(String raw) {
        if (raw == null || !raw.trim().startsWith("[")) return Collections.emptyList();
        try {
            JSONArray arr = new JSONArray(raw);
            List<String> out = new ArrayList<>(arr.length());
            for (int i = 0; i < arr.length(); i++) {
                String s = arr.optString(i, "").trim();
                if (!s.isEmpty()) out.add(s);
            }
            return out;
        } catch (Throwable ignored) {
            return Collections.emptyList();
        }
    }

    private static String fetchDoubanBridgeJson(String urlStr, String referer) {
        try {
            okhttp3.OkHttpClient c =
                    getTmdbOkHttpClient()
                            .newBuilder()
                            .connectTimeout(2500, TimeUnit.MILLISECONDS)
                            .readTimeout(3500, TimeUnit.MILLISECONDS)
                            .build();
            okhttp3.Request req =
                    new okhttp3.Request.Builder()
                            .url(urlStr)
                            .header("Accept", "application/json, text/plain, */*")
                            .header("Referer", referer)
                            .header(
                                    "User-Agent",
                                    "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)"
                                            + " AppleWebKit/605.1.15 (KHTML, like Gecko)"
                                            + " Version/18.0 Mobile/15E148 Safari/604.1")
                            .build();
            okhttp3.Call call = c.newCall(req);
            Runnable cancelHook = call::cancel;
            RequestScope.onCancel(cancelHook);
            try (okhttp3.Response resp = call.execute()) {
                if (!resp.isSuccessful() || resp.body() == null) return "";
                try (InputStream in = resp.body().byteStream()) {
                    byte[] bytes = readBoundedBytes(in, 256 * 1024);
                    return bytes == null ? "" : new String(bytes, StandardCharsets.UTF_8);
                }
            } finally {
                RequestScope.offCancel(cancelHook);
            }
        } catch (Throwable ignored) {
            return "";
        }
    }

    private static final String PUBLIC_WEB_HOST = "www.themoviedb.org";
    private static final int PUBLIC_GALLERY_MAX_HTML_BYTES = 768 * 1024;

    /**
     * Fetches regional language tags ({@code zh-CN}, {@code zh-SG}, {@code zh-TW}, {@code zh-HK})
     * for a title's Chinese logos from TMDB's official public logo gallery.
     *
     * <p>TMDB's v3 {@code /images} API omits {@code iso_3166_1} and returns every Simplified and
     * Traditional Chinese logo as bare {@code "zh"}. This helper recovers the exact regional tag
     * attached to each {@code file_path} so Simplified Chinese ({@code zh-CN}) logos reliably beat
     * Taiwan/HK Traditional variants ({@code zh-TW}/{@code zh-HK}). Cached for 24h in {@code
     * tmdb_cache_v1} (strictly skipped in private mode).
     */
    static JSONArray fetchPublicLogoLocaleMetadataSync(
            MainActivity a, int tmdbId, boolean isTv, String preferredLang) {
        if (!isAllowedForArtwork(a) || tmdbId <= 0) return null;
        String targetRegion = MobileClearLogoAudit.preferredRegionForLanguage(preferredLang);
        if (targetRegion.isEmpty()) targetRegion = "CN";
        String cacheKey =
                "tmdb_publogo_v1_" + (isTv ? "tv" : "movie") + "_" + tmdbId + "_" + targetRegion;
        if (!a.privateMode) {
            String cached = readCache(a, cacheKey, 86400_000L);
            if (cached != null) {
                try {
                    JSONArray arr = new JSONObject(cached).optJSONArray("logos");
                    if (arr != null) return arr;
                } catch (Exception ignored) {
                }
            }
        }
        try {
            JSONArray fetched =
                    fetchPublicLogoLocaleMetadataSync(
                            getTmdbOkHttpClient(), tmdbId, isTv, preferredLang);
            if (fetched != null && fetched.length() > 0 && !a.privateMode) {
                JSONObject wrapper = new JSONObject();
                wrapper.put("logos", fetched);
                writeCache(a, cacheKey, wrapper.toString());
            }
            return fetched;
        } catch (Exception e) {
            AppLog.w("TmdbService", "fetchPublicLogoLocaleMetadataSync failed", e);
            return null;
        }
    }

    /**
     * Pure-JVM testable core for TMDB public gallery logo region resolution. Supports both current
     * {@code li[data-image-kind=title_logo][data-language=zh-CN]} cards and legacy {@code
     * input[data-kind=title_logo][data-region=CN]} cards, plus regional pagination links.
     */
    static JSONArray fetchPublicLogoLocaleMetadataSync(
            okhttp3.OkHttpClient baseClient, int tmdbId, boolean isTv, String preferredLang)
            throws IOException {
        if (baseClient == null || tmdbId <= 0) return null;
        okhttp3.OkHttpClient client =
                baseClient
                        .newBuilder()
                        .followRedirects(false)
                        .followSslRedirects(false)
                        .connectTimeout(3000, TimeUnit.MILLISECONDS)
                        .readTimeout(4000, TimeUnit.MILLISECONDS)
                        .build();
        String mediaPath = (isTv ? "tv/" : "movie/") + tmdbId + "/images/logos";
        okhttp3.HttpUrl baseUrl =
                new okhttp3.HttpUrl.Builder()
                        .scheme("https")
                        .host(PUBLIC_WEB_HOST)
                        .addPathSegments(mediaPath)
                        .addQueryParameter("language", "zh-CN")
                        .addQueryParameter("image_language", "zh")
                        .build();
        String firstHtml = fetchPublicGalleryHtml(client, baseUrl);
        if (firstHtml == null || firstHtml.isEmpty()) return null;
        Document firstDoc = Jsoup.parse(firstHtml);
        Map<String, JSONObject> byPath = new java.util.LinkedHashMap<>();
        collectPublicLogoCards(firstDoc, "", byPath);

        String primaryRegion = MobileClearLogoAudit.preferredRegionForLanguage(preferredLang);
        if (primaryRegion.isEmpty()) primaryRegion = "CN";
        String[] fallbackRegions;
        if ("TW".equals(primaryRegion)) {
            fallbackRegions = new String[] {"TW", "HK"};
        } else if ("HK".equals(primaryRegion)) {
            fallbackRegions = new String[] {"HK", "TW"};
        } else {
            fallbackRegions = new String[] {"CN", "SG"};
        }

        if (!containsLogoForRegion(byPath, primaryRegion)) {
            for (String reg : fallbackRegions) {
                if (firstDoc.selectFirst("a[href*=image_region=" + reg + "]") == null) {
                    continue;
                }
                okhttp3.HttpUrl regUrl =
                        baseUrl.newBuilder().addQueryParameter("image_region", reg).build();
                try {
                    String regHtml = fetchPublicGalleryHtml(client, regUrl);
                    if (regHtml != null && !regHtml.isEmpty()) {
                        collectPublicLogoCards(Jsoup.parse(regHtml), reg, byPath);
                        if (containsLogoForRegion(byPath, reg)) {
                            break;
                        }
                    }
                } catch (IOException ignored) {
                }
            }
        }

        JSONArray out = new JSONArray();
        for (JSONObject entry : byPath.values()) {
            out.put(entry);
        }
        return out;
    }

    static JSONArray parsePublicLogoGalleryHtml(String html, String defaultRegion) {
        JSONArray out = new JSONArray();
        if (html == null || html.isEmpty()) return out;
        Map<String, JSONObject> byPath = new java.util.LinkedHashMap<>();
        collectPublicLogoCards(Jsoup.parse(html), defaultRegion, byPath);
        for (JSONObject entry : byPath.values()) {
            out.put(entry);
        }
        return out;
    }

    private static void collectPublicLogoCards(
            Document doc, String defaultRegion, Map<String, JSONObject> out) {
        collectPublicLogoCards(doc, defaultRegion, "", out);
    }

    private static void collectPublicLogoCards(
            Document doc, String defaultRegion, String defaultLang, Map<String, JSONObject> out) {
        if (doc == null || out == null) return;
        Element panel = doc.selectFirst("section.user_images .results");
        org.jsoup.select.Elements cards =
                panel != null
                        ? panel.select("ul.images.logos > li")
                        : doc.select("ul.images.logos > li");
        if (cards.isEmpty()) {
            cards = doc.select("ul.images.logos > li");
        }
        if (cards.isEmpty()) {
            cards = doc.select("li[data-image-kind=title_logo], section.user_images li.card");
        }
        String safeDefaultReg = MobileClearLogoAudit.safeRegion(defaultRegion);
        String safeDefaultLang = MobileClearLogoAudit.safeIso(defaultLang);
        for (Element card : cards) {
            if (card == null) continue;
            String rawLang = "";
            String rawRegion = "";
            String rawUrl = "";
            int width = 0;
            int height = 0;

            String imageKind = card.attr("data-image-kind").trim();
            if (!imageKind.isEmpty()) {
                if (!"title_logo".equalsIgnoreCase(imageKind)) continue;
                rawLang = card.attr("data-language");
                rawRegion = card.attr("data-region");
                rawUrl = card.attr("data-image-url");
                if (rawUrl == null || rawUrl.trim().isEmpty()) {
                    Element source = card.selectFirst(".image_content > a.image[href]");
                    if (source != null) rawUrl = source.attr("href");
                }
                width = parsePositiveInt(card.attr("data-image-width"));
                height = parsePositiveInt(card.attr("data-image-height"));
            } else {
                Element legacyTag = card.selectFirst("input[data-kind=title_logo][data-language]");
                if (legacyTag != null) {
                    rawLang = legacyTag.attr("data-language");
                    rawRegion = legacyTag.attr("data-region");
                    Element source = card.selectFirst(".image_content > a.image[href]");
                    if (source == null) continue;
                    rawUrl = source.attr("href");
                } else {
                    // Anonymous TMDB public /images/logos cards omit logged-in editor <input> tags
                    // and expose .png/.svg artwork via .image_content a[href*=/t/p/] or img[src].
                    Element source =
                            card.selectFirst(".image_content a[href*=/t/p/], a.image[href*=/t/p/]");
                    if (source != null) {
                        rawUrl = source.attr("href").trim();
                    }
                    if (rawUrl.isEmpty()) {
                        Element img = card.selectFirst("img[src*=/t/p/], img[data-src*=/t/p/]");
                        if (img != null) {
                            rawUrl = img.attr("src").trim();
                            if (rawUrl.isEmpty()) rawUrl = img.attr("data-src").trim();
                        }
                    }
                    if (rawUrl.isEmpty()) continue;
                    rawLang = card.attr("data-language");
                    rawRegion = card.attr("data-region");
                    if (rawLang == null || rawLang.trim().isEmpty()) {
                        rawLang = safeDefaultLang;
                    }
                    Matcher dm = PUBLIC_DIM_PATTERN.matcher(card.text());
                    if (dm.find()) {
                        width = parsePositiveInt(dm.group(1));
                        height = parsePositiveInt(dm.group(2));
                    }
                }
            }

            String filePath = extractTmdbLogoFilePath(rawUrl);
            if (filePath.isEmpty()) continue;

            String cleanLang = MobileClearLogoAudit.safeIso(rawLang).replace('_', '-');
            String iso639 = cleanLang;
            String iso3166 = MobileClearLogoAudit.safeRegion(rawRegion);
            if (cleanLang.contains("-")) {
                String[] parts = cleanLang.split("-", -1);
                iso639 = parts[0];
                for (int i = 1; i < parts.length; i++) {
                    if ("hans".equals(parts[i]) && iso3166.isEmpty()) {
                        iso3166 = "CN";
                    } else if ("hant".equals(parts[i]) && iso3166.isEmpty()) {
                        iso3166 = "TW";
                    } else if (parts[i].length() == 2 && iso3166.isEmpty()) {
                        iso3166 = MobileClearLogoAudit.safeRegion(parts[i]);
                    }
                }
            }
            if (iso3166.isEmpty() && !safeDefaultReg.isEmpty()) {
                iso3166 = safeDefaultReg;
            }
            if (iso639.isEmpty() && !iso3166.isEmpty()) {
                iso639 = "zh";
            }

            try {
                JSONObject existing = out.get(filePath);
                if (existing != null) {
                    if (existing.optString("iso_3166_1", "").isEmpty() && !iso3166.isEmpty()) {
                        existing.put("iso_3166_1", iso3166);
                    }
                    if (existing.optInt("width", 0) <= 0 && width > 0) {
                        existing.put("width", width);
                    }
                    if (existing.optInt("height", 0) <= 0 && height > 0) {
                        existing.put("height", height);
                    }
                    continue;
                }
                JSONObject item = new JSONObject();
                item.put("file_path", filePath);
                item.put("iso_639_1", iso639);
                if (!iso3166.isEmpty()) {
                    item.put("iso_3166_1", iso3166);
                }
                if (width > 0) item.put("width", width);
                if (height > 0) item.put("height", height);
                out.put(filePath, item);
            } catch (Exception ignored) {
            }
        }
    }

    private static boolean containsLogoForRegion(Map<String, JSONObject> byPath, String region) {
        if (byPath == null || region == null || region.isEmpty()) return false;
        for (JSONObject item : byPath.values()) {
            if (item != null && region.equalsIgnoreCase(item.optString("iso_3166_1", ""))) {
                return true;
            }
        }
        return false;
    }

    static String extractTmdbLogoFilePath(String rawUrl) {
        if (rawUrl == null || rawUrl.trim().isEmpty()) return "";
        okhttp3.HttpUrl parsed = okhttp3.HttpUrl.parse(rawUrl.trim());
        if (parsed == null || !parsed.isHttps()) return "";
        String host = parsed.host().toLowerCase(Locale.ROOT);
        if (!"image.tmdb.org".equals(host) && !"media.themoviedb.org".equals(host)) {
            return "";
        }
        List<String> segs = parsed.pathSegments();
        if (segs.size() != 4 || !"t".equals(segs.get(0)) || !"p".equals(segs.get(1))) {
            return "";
        }
        String file = segs.get(3);
        if (file == null || file.length() < 5 || file.length() > 128) return "";
        String lower = file.toLowerCase(Locale.ROOT);
        if (!lower.endsWith(".png") && !lower.endsWith(".svg")) return "";
        for (int i = 0; i < file.length(); i++) {
            char c = file.charAt(i);
            boolean ok =
                    (c >= 'a' && c <= 'z')
                            || (c >= 'A' && c <= 'Z')
                            || (c >= '0' && c <= '9')
                            || c == '_'
                            || c == '-'
                            || c == '.';
            if (!ok) return "";
        }
        return "/" + file;
    }

    private static String fetchPublicGalleryHtml(
            okhttp3.OkHttpClient client, okhttp3.HttpUrl startUrl) throws IOException {
        try {
            return fetchPublicGalleryHtmlOnce(client, startUrl);
        } catch (IOException primaryErr) {
            String msg = primaryErr.getMessage();
            if (!client.interceptors().isEmpty()
                    || isHttpClientErrorMessage(msg)
                    || (msg != null
                            && (msg.contains("Disallowed")
                                    || msg.contains("Invalid")
                                    || msg.contains("Too many")
                                    || msg.contains("too large")))) {
                throw primaryErr;
            }
            okhttp3.OkHttpClient alt =
                    getTmdbSystemOkHttpClient()
                            .newBuilder()
                            .followRedirects(false)
                            .followSslRedirects(false)
                            .connectTimeout(client.connectTimeoutMillis(), TimeUnit.MILLISECONDS)
                            .readTimeout(client.readTimeoutMillis(), TimeUnit.MILLISECONDS)
                            .build();
            try {
                return fetchPublicGalleryHtmlOnce(alt, startUrl);
            } catch (IOException ignored) {
                throw primaryErr;
            }
        }
    }

    private static String fetchPublicGalleryHtmlOnce(
            okhttp3.OkHttpClient client, okhttp3.HttpUrl startUrl) throws IOException {
        okhttp3.HttpUrl url = startUrl;
        for (int hop = 0; hop < 3; hop++) {
            RequestScope.checkCurrent();
            if (url == null
                    || !url.isHttps()
                    || !PUBLIC_WEB_HOST.equalsIgnoreCase(url.host())
                    || url.port() != 443
                    || !url.username().isEmpty()
                    || !url.password().isEmpty()) {
                throw new IOException("Disallowed TMDB gallery URL");
            }
            okhttp3.Request req =
                    new okhttp3.Request.Builder()
                            .url(url)
                            .header("Accept", "text/html")
                            .header("Accept-Language", "zh-CN,en;q=0.5")
                            .header("User-Agent", Cms.USER_AGENT)
                            .build();
            okhttp3.Call call = client.newCall(req);
            Runnable cancelHook = call::cancel;
            RequestScope.onCancel(cancelHook);
            try (okhttp3.Response resp = call.execute()) {
                if (resp.isRedirect()) {
                    String loc = resp.header("Location");
                    okhttp3.HttpUrl next = loc == null ? null : url.resolve(loc);
                    if (next == null) throw new IOException("Invalid TMDB gallery redirect");
                    url = next;
                    continue;
                }
                if (!resp.isSuccessful()) {
                    throw new IOException("TMDB gallery HTTP " + resp.code());
                }
                okhttp3.ResponseBody body = resp.body();
                if (body == null) return "";
                long contentLen = body.contentLength();
                if (contentLen > PUBLIC_GALLERY_MAX_HTML_BYTES) {
                    throw new IOException("TMDB gallery response too large");
                }
                try (InputStream in = body.byteStream()) {
                    byte[] bytes = readBoundedBytes(in, PUBLIC_GALLERY_MAX_HTML_BYTES);
                    return bytes == null ? "" : new String(bytes, StandardCharsets.UTF_8);
                }
            } finally {
                RequestScope.offCancel(cancelHook);
            }
        }
        throw new IOException("Too many TMDB gallery redirects");
    }

    static JSONObject studioJson(MainActivity a, String path) throws Exception {
        if (!isAllowedForArtwork(a)) return null;
        return getJson(a, path, 86400_000L);
    }

    static JSONObject searchMultiSync(MainActivity a, String query) {
        if (!isAllowedForArtwork(a) || query == null || query.trim().isEmpty()) return null;
        try {
            String lang = a.mobilePrefs().getString(Prefs.TMDB_LANGUAGE, "zh-CN");
            String safeLang = (lang == null || lang.trim().isEmpty()) ? "zh-CN" : lang.trim();
            String path =
                    "/search/multi?language="
                            + URLEncoder.encode(safeLang, "UTF-8")
                            + "&include_adult=false&query="
                            + URLEncoder.encode(query.trim(), "UTF-8");
            return getJson(a, path, 86400_000L);
        } catch (Exception e) {
            AppLog.w("TmdbService", "searchMultiSync failed", e);
            return null;
        }
    }

    /**
     * Normalizes a user-supplied TMDB API or image reverse proxy base URL (parity with TV edition):
     * auto-prepends "https://" when omitted, strips trailing slashes, and rejects invalid
     * schemes or malformed hosts. Returns {@code ""} for blank or invalid inputs.
     */
    static String normalizeProxyBase(String raw) {
        if (raw == null) return "";
        String s = raw.trim();
        if (s.isEmpty() || s.length() > 512) return "";
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (c <= 0x20 || c == 0x7f) return "";
        }
        String lower = s.toLowerCase(Locale.ROOT);
        if (!lower.startsWith("http://") && !lower.startsWith("https://")) {
            if (s.contains("://")) return "";
            s = "https://" + s;
        }
        while (s.endsWith("/")) s = s.substring(0, s.length() - 1);
        try {
            URI uri = URI.create(s);
            String host = uri.getHost();
            if (host == null || host.trim().isEmpty()) return "";
            return s;
        } catch (Exception ignored) {
            return "";
        }
    }

    /** Returns an error message if a non-blank proxy input is malformed, or {@code null} if valid. */
    static String validateProxyInput(String raw) {
        if (raw == null || raw.trim().isEmpty()) return null;
        return normalizeProxyBase(raw).isEmpty() ? "请输入有效的 http(s) 反代域名或地址" : null;
    }

    static String buildApiBase(String customApiProxy) {
        String proxy = normalizeProxyBase(customApiProxy);
        if (proxy.isEmpty()) return DEFAULT_API_BASE;
        if (proxy.endsWith("/3")) return proxy;
        return proxy + "/3";
    }

    static String buildImageBase(String customImageProxy) {
        String proxy = normalizeProxyBase(customImageProxy);
        if (proxy.isEmpty()) return DEFAULT_IMAGE_BASE;
        if (proxy.endsWith("/t/p") || proxy.contains("/t/p/")) return proxy;
        return proxy + "/t/p";
    }

    static String getApiProxy(MainActivity a) {
        if (a == null) return "";
        return normalizeProxyBase(a.mobilePrefs().getString(Prefs.TMDB_API_PROXY, ""));
    }

    static String getImageProxy(MainActivity a) {
        if (a == null) return "";
        return normalizeProxyBase(a.mobilePrefs().getString(Prefs.TMDB_IMAGE_PROXY, ""));
    }

    /**
     * Returns the active image base URL: user custom image proxy when configured, otherwise the
     * built-in default TMDB mirror ({@code https://media.themoviedb.org/t/p}) over Global DoH.
     */
    static String effectiveImageBase(MainActivity a) {
        String custom = getImageProxy(a);
        if (!custom.isEmpty()) return buildImageBase(custom);
        return BUILTIN_DEFAULT_IMAGE_BASE;
    }

    static String apiBase(MainActivity a) {
        return buildApiBase(getApiProxy(a));
    }

    static String imageUrl(MainActivity a, String path, String size) {
        if (path == null || path.isEmpty() || "null".equals(path)) return "";
        String base = a != null ? effectiveImageBase(a) : BUILTIN_DEFAULT_IMAGE_BASE;
        String sz = (size == null || size.trim().isEmpty()) ? "w500" : size.trim();
        return base + "/" + sz + (path.startsWith("/") ? path : ("/" + path));
    }

    static String rewriteImageUrl(MainActivity a, String rawUrl) {
        String custom = getImageProxy(a);
        if (!custom.isEmpty()) {
            return rewriteImageUrlWithProxy(rawUrl, custom);
        }
        return rewriteImageUrlWithProxy(rawUrl, BUILTIN_DEFAULT_IMAGE_PROXY);
    }

    static String rewriteImageUrlWithProxy(String rawUrl, String customImageProxy) {
        if (rawUrl == null || rawUrl.isEmpty()) return "";
        String proxy = normalizeProxyBase(customImageProxy);
        if (proxy.isEmpty()) return rawUrl;
        String lower = rawUrl.toLowerCase(Locale.ROOT);
        final String[] prefixes = {
            "https://image.tmdb.org/t/p",
            "http://image.tmdb.org/t/p",
            "https://media.themoviedb.org/t/p",
            "http://media.themoviedb.org/t/p"
        };
        String suffix = null;
        for (String prefix : prefixes) {
            if (lower.startsWith(prefix)) {
                suffix = rawUrl.substring(prefix.length());
                break;
            }
        }
        if (suffix == null) return rawUrl;
        return buildImageBase(proxy) + suffix;
    }

    static String statusSummary(MainActivity a) {
        if (a == null) return "内置默认反代";
        boolean enabled = a.mobilePrefs().getBoolean(Prefs.TMDB_ENABLED, true);
        if (!enabled) return "已停用";
        String key = a.secretsPrefs().getString(Prefs.SECRET_TMDB_API_KEY, "").trim();
        boolean hasCustomProxy = !getApiProxy(a).isEmpty() || !getImageProxy(a).isEmpty();
        if (key.isEmpty()) {
            return hasCustomProxy ? "免 Key · 自定义反代" : "免 Key · 内置默认反代";
        }
        return hasCustomProxy ? "已启用 · 自定义反代" : "已启用 · 内置默认反代";
    }

    static boolean isOfficialTmdbHost(String host) {
        if (host == null) return false;
        String h = host.toLowerCase(Locale.ROOT);
        return "api.themoviedb.org".equals(h)
                || "image.tmdb.org".equals(h)
                || "media.themoviedb.org".equals(h)
                || "www.themoviedb.org".equals(h);
    }

    private static final Pattern PUBLIC_MEDIA_FILE_PATTERN =
            Pattern.compile(
                    "/t/p/[^/\"'\\s]+(/[A-Za-z0-9_.-]+\\.(?:jpg|jpeg|png|webp))",
                    Pattern.CASE_INSENSITIVE);
    private static final Pattern PUBLIC_DIM_PATTERN =
            Pattern.compile("(\\d{3,4})\\s*[x×]\\s*(\\d{3,4})");

    /**
     * Pure-JVM hard-partitioned iOS-parity textless key-art selector:
     * strictly chooses the highest-quality textless ({@code iso_639_1 == null/""/"xx"}) poster or
     * backdrop BEFORE falling back to localized {@code zh}/{@code en} variants.
     */
    static String selectBestTextlessArtworkPath(
            JSONObject imagesJson, boolean preferBackdrop, boolean requirePureTextless) {
        if (imagesJson == null) return "";
        JSONArray arr = imagesJson.optJSONArray(preferBackdrop ? "backdrops" : "posters");
        if (arr == null || arr.length() == 0) return "";
        String bestTextless = "";
        double bestTextlessScore = Double.NEGATIVE_INFINITY;
        String bestLocalized = "";
        int bestLocalizedRank = -1;
        double bestLocalizedScore = Double.NEGATIVE_INFINITY;
        for (int i = 0; i < arr.length(); i++) {
            JSONObject item = arr.optJSONObject(i);
            if (item == null) continue;
            String fp = Cms.optSafeString(item, "file_path", "").trim();
            if (fp.isEmpty() || fp.toLowerCase(Locale.ROOT).endsWith(".svg")) continue;
            if (!fp.startsWith("/")) fp = "/" + fp;
            int w = item.optInt("width", 0);
            int h = item.optInt("height", 0);
            double ar = h > 0 ? ((double) w / h) : item.optDouble("aspect_ratio", 0.0d);
            if (preferBackdrop) {
                if (w > 0 && w < 780) continue;
                if (ar > 0.0d && (ar < 1.35d || ar > 2.45d)) continue;
            } else {
                if (w > 0 && w < 420) continue;
                if (ar > 0.0d && (ar < 0.50d || ar > 0.82d)) continue;
            }
            String rawIso =
                    Cms.optSafeString(item, "iso_639_1", "").trim().toLowerCase(Locale.ROOT);
            boolean isTextless = rawIso.isEmpty() || "xx".equals(rawIso) || "null".equals(rawIso);
            double pixels = Math.min((double) Math.max(0, w) * Math.max(0, h), 4_000_000.0d);
            double resScore = pixels > 0.0d ? (pixels / 4_000_000.0d) * 24.0d : 10.0d;
            double targetAr = preferBackdrop ? (16.0d / 9.0d) : (2.0d / 3.0d);
            double aspectScore =
                    ar > 0.0d
                            ? Math.max(0.0d, 36.0d - Math.abs(Math.log(ar / targetAr)) * 60.0d)
                            : 16.0d;
            double v = Math.max(0, item.optInt("vote_count", 0));
            double r = Math.max(0.0d, Math.min(10.0d, item.optDouble("vote_average", 0.0d)));
            double bayesian =
                    v <= 0.0d
                            ? (r * 0.4d)
                            : (((v / (v + 6.0d)) * r + (6.0d / (v + 6.0d)) * 5.0d) * 2.2d
                                    + Math.min(Math.log10(v + 1.0d) * 16.0d, 30.0d));
            // Slight positional bonus for earlier gallery entries when vote metadata is omitted
            double orderBonus = Math.max(0.0d, 4.0d - i * 0.15d);
            double quality = resScore + aspectScore + bayesian + orderBonus;
            if (isTextless) {
                if (quality > bestTextlessScore) {
                    bestTextlessScore = quality;
                    bestTextless = fp;
                }
            } else if (!requirePureTextless) {
                int langRank;
                if ("zh".equals(rawIso) || "cn".equals(rawIso) || rawIso.startsWith("zh-")) {
                    langRank = 3;
                } else if ("en".equals(rawIso) || rawIso.startsWith("en-")) {
                    langRank = 2;
                } else {
                    langRank = 1;
                }
                if (langRank > bestLocalizedRank
                        || (langRank == bestLocalizedRank && quality > bestLocalizedScore)) {
                    bestLocalizedRank = langRank;
                    bestLocalizedScore = quality;
                    bestLocalized = fp;
                }
            }
        }
        if (!bestTextless.isEmpty()) return bestTextless;
        return requirePureTextless ? "" : bestLocalized;
    }

    /**
     * Keyless read-only public {@code www.themoviedb.org} textless poster &amp; backdrop gallery
     * fetcher (mirrors iOS {@code TmdbNetworkCoordinator.fetchReadOnlyTmdbWebImagesJson}), running
     * through built-in Global DoH and cached 24h in {@code tmdb_cache_v1} (skipped in privateMode).
     */
    static JSONObject fetchPublicTextlessImagesJsonSync(
            MainActivity a,
            int boundTmdbId,
            String preferredMediaType,
            String rawTitle,
            String rawYear) {
        if (!isPublicGalleryArtworkAllowed(a)) return null;
        SeasonParser.SeasonMeta sm = SeasonParser.parseSeasonMeta(rawTitle == null ? "" : rawTitle);
        String cleanTitle = EpisodeNameCleaner.cleanSearchTitle(sm.baseTitle);
        if (cleanTitle == null) cleanTitle = "";
        cleanTitle = cleanTitle.trim();
        String year = MobileClearLogoAudit.extractFourDigitYear(rawYear);
        String normMt = MobileClearLogoAudit.normalizeMediaType(preferredMediaType);
        if (boundTmdbId <= 0 && cleanTitle.isEmpty()) return null;

        String cacheKey =
                "tmdb_pubart_v4_"
                        + sha256(
                                boundTmdbId
                                        + "|"
                                        + normMt
                                        + "|"
                                        + MobileClearLogoAudit.normalizeForStrictCompare(cleanTitle)
                                        + "|"
                                        + year);
        if (!a.privateMode) {
            String cached = readCache(a, cacheKey, 86400_000L);
            if (cached != null) {
                try {
                    return new JSONObject(cached);
                } catch (Exception ignored) {
                }
            }
        }
        if (isPublicWebCoolingDown()) return null;

        try {
            okhttp3.OkHttpClient client =
                    getTmdbOkHttpClient()
                            .newBuilder()
                            .followRedirects(false)
                            .followSslRedirects(false)
                            .connectTimeout(3200, TimeUnit.MILLISECONDS)
                            .readTimeout(4500, TimeUnit.MILLISECONDS)
                            .build();
            int tmdbId = boundTmdbId;
            String mediaType = normMt;
            if (tmdbId <= 0 || mediaType.isEmpty()) {
                String[] match = searchPublicWorkMatchSync(a, rawTitle, "", year, normMt, "");
                if (match != null && match.length >= 2) {
                    mediaType = MobileClearLogoAudit.normalizeMediaType(match[0]);
                    tmdbId = parsePositiveInt(match[1]);
                }
                if (tmdbId <= 0 || mediaType.isEmpty()) return null;
            }

            JSONArray posters = new JSONArray();
            JSONArray backdrops = new JSONArray();
            Set<String> seenPosters = new LinkedHashSet<>();
            Set<String> seenBackdrops = new LinkedHashSet<>();

            // 1. Strictly textless posters (image_language=xx)
            okhttp3.HttpUrl xxPostersUrl =
                    new okhttp3.HttpUrl.Builder()
                            .scheme("https")
                            .host(PUBLIC_WEB_HOST)
                            .addPathSegments(mediaType + "/" + tmdbId + "/images/posters")
                            .addQueryParameter("image_language", "xx")
                            .build();
            try {
                String html = fetchPublicGalleryHtml(client, xxPostersUrl);
                collectPublicGalleryMediaCards(html, false, true, seenPosters, posters);
            } catch (IOException ignored) {
            }

            // 2. Strictly textless backdrops (image_language=xx)
            okhttp3.HttpUrl xxBackdropsUrl =
                    new okhttp3.HttpUrl.Builder()
                            .scheme("https")
                            .host(PUBLIC_WEB_HOST)
                            .addPathSegments(mediaType + "/" + tmdbId + "/images/backdrops")
                            .addQueryParameter("image_language", "xx")
                            .build();
            try {
                String html = fetchPublicGalleryHtml(client, xxBackdropsUrl);
                collectPublicGalleryMediaCards(html, true, true, seenBackdrops, backdrops);
            } catch (IOException ignored) {
            }

            // 3. Fallback default posters page ONLY when zero textless posters exist
            if (posters.length() == 0) {
                okhttp3.HttpUrl defaultPostersUrl =
                        new okhttp3.HttpUrl.Builder()
                                .scheme("https")
                                .host(PUBLIC_WEB_HOST)
                                .addPathSegments(mediaType + "/" + tmdbId + "/images/posters")
                                .addQueryParameter("language", "zh-CN")
                                .build();
                try {
                    String html = fetchPublicGalleryHtml(client, defaultPostersUrl);
                    collectPublicGalleryMediaCards(html, false, false, seenPosters, posters);
                } catch (IOException ignored) {
                }
            }

            if (posters.length() == 0 && backdrops.length() == 0) return null;
            JSONObject synthesized = new JSONObject();
            synthesized.put("id", tmdbId);
            synthesized.put("media_type", mediaType);
            synthesized.put("posters", posters);
            synthesized.put("backdrops", backdrops);
            if (!a.privateMode) {
                writeCache(a, cacheKey, synthesized.toString());
            }
            return synthesized;
        } catch (Throwable e) {
            AppLog.w("TmdbService", "fetchPublicTextlessImagesJsonSync failed", e);
            return null;
        }
    }

    /**
     * Lightweight single-step keyless TMDB public work-ID resolver for ClearLogo lookup:
     * resolves {@code [mediaType, tmdbId]} from {@code www.themoviedb.org/search} (with
     * unconstrained mediaType retry + Douban original-title alias bridge) without wasting extra
     * poster/backdrop HTML requests or discarding matched IDs when posters are absent.
     */
    static String[] searchPublicWorkMatchSync(
            MainActivity a,
            String rawTitle,
            String originalTitle,
            String rawYear,
            String preferredMediaType,
            String doubanIdHint) {
        if (!isPublicGalleryArtworkAllowed(a)) return null;
        String cleanTitle = cleanTitleForTmdbWorkSearch(rawTitle);
        String effOrig = originalTitle == null ? "" : originalTitle.trim();
        if (effOrig.isEmpty()) {
            effOrig = MobileCuratedDiscovery.peekOriginalTitle(rawTitle, doubanIdHint);
        }
        if (cleanTitle.isEmpty() && effOrig.isEmpty()) return null;
        String year = MobileClearLogoAudit.extractFourDigitYear(rawYear);
        if (year.isEmpty()) year = MobileClearLogoAudit.extractFourDigitYear(rawTitle);
        String normMt = MobileClearLogoAudit.normalizeMediaType(preferredMediaType);

        String cacheKey =
                "tmdb_pubid_v2_"
                        + sha256(
                                MobileClearLogoAudit.normalizeForStrictCompare(cleanTitle)
                                        + "|"
                                        + MobileClearLogoAudit.normalizeForStrictCompare(effOrig)
                                        + "|"
                                        + year
                                        + "|"
                                        + normMt);
        if (!a.privateMode) {
            String cached = readCache(a, cacheKey, 86400_000L);
            if (cached != null) {
                try {
                    JSONObject o = new JSONObject(cached);
                    String cm = o.optString("mt", "");
                    String cid = o.optString("id", "");
                    if (!cm.isEmpty() && !cid.isEmpty()) {
                        return new String[] {cm, cid};
                    }
                    return null;
                } catch (Exception ignored) {
                }
            }
        }
        if (isPublicWebCoolingDown()) return null;

        try {
            okhttp3.OkHttpClient client =
                    getTmdbOkHttpClient()
                            .newBuilder()
                            .followRedirects(false)
                            .followSslRedirects(false)
                            .connectTimeout(3200, TimeUnit.MILLISECONDS)
                            .readTimeout(4500, TimeUnit.MILLISECONDS)
                            .build();
            List<String> pubQueries = buildTmdbSearchQueryVariants(rawTitle, effOrig);
            boolean anyHtml = false;
            String[] found = null;
            int qLimit = Math.min(3, pubQueries.size());
            for (int qi = 0; qi < qLimit && found == null; qi++) {
                String q = pubQueries.get(qi);
                if (q == null || q.isEmpty()) continue;
                okhttp3.HttpUrl searchUrl =
                        new okhttp3.HttpUrl.Builder()
                                .scheme("https")
                                .host(PUBLIC_WEB_HOST)
                                .addPathSegment("search")
                                .addQueryParameter("query", q)
                                .addQueryParameter("language", "zh-CN")
                                .build();
                String html;
                try {
                    html = fetchPublicGalleryHtml(client, searchUrl);
                } catch (IOException ioe) {
                    if (!anyHtml) {
                        recordPublicWebFailure();
                        return null;
                    }
                    continue;
                }
                if (html == null || html.isEmpty()) continue;
                recordPublicWebSuccess();
                anyHtml = true;
                found = parsePublicSearchWorkMatch(html, rawTitle, year, normMt);
                if (found == null && !normMt.isEmpty()) {
                    found = parsePublicSearchWorkMatch(html, rawTitle, year, "");
                }
            }
            if (found == null
                    && anyHtml
                    && !a.privateMode
                    && MobileClearLogoAudit.containsCjk(rawTitle)) {
                List<String> aliases =
                        fetchDoubanOriginalAliasesSync(a, doubanIdHint, rawTitle, year);
                for (int ai = 0; ai < Math.min(2, aliases.size()) && found == null; ai++) {
                    String alias = aliases.get(ai);
                    if (alias == null
                            || alias.trim().isEmpty()
                            || pubQueries.contains(alias.trim())) {
                        continue;
                    }
                    okhttp3.HttpUrl aliasUrl =
                            new okhttp3.HttpUrl.Builder()
                                    .scheme("https")
                                    .host(PUBLIC_WEB_HOST)
                                    .addPathSegment("search")
                                    .addQueryParameter("query", alias.trim())
                                    .addQueryParameter("language", "zh-CN")
                                    .build();
                    try {
                        String html = fetchPublicGalleryHtml(client, aliasUrl);
                        if (html == null || html.isEmpty()) continue;
                        found = parsePublicSearchWorkMatch(html, alias.trim(), year, normMt);
                        if (found == null && !normMt.isEmpty()) {
                            found = parsePublicSearchWorkMatch(html, alias.trim(), year, "");
                        }
                    } catch (IOException ignored) {
                    }
                }
            }
            if (found != null && !a.privateMode) {
                JSONObject o = new JSONObject();
                o.put("mt", found[0]);
                o.put("id", found[1]);
                writeCache(a, cacheKey, o.toString());
            }
            return found;
        } catch (Throwable e) {
            AppLog.w("TmdbService", "searchPublicWorkMatchSync failed", e);
            return null;
        }
    }

    /**
     * Pure-JVM HTML parser for {@code www.themoviedb.org/search} work cards. Supports both TMDB's
     * current 2026 Tailwind {@code div[data-object-id]} ({@code comp:media-card}) cards and legacy
     * {@code div.card.v4.tight} / {@code a.result} layouts, with cross-region title similarity and
     * rank-#0 year-verified TMDB internal-alias trust for unlocalized foreign titles.
     */
    static String[] parsePublicSearchWorkMatch(
            String html, String title, String year, String preferredMediaType) {
        if (html == null || html.isEmpty() || title == null || title.trim().isEmpty()) return null;
        Document doc = Jsoup.parse(html);
        org.jsoup.select.Elements cards =
                doc.select("div[data-object-id], div.card.v4.tight, div.search_results div.card");
        if (cards.isEmpty()) {
            cards =
                    doc.select(
                            "a[data-media-type][href^=/movie/], a[data-media-type][href^=/tv/],"
                                    + " a.result[href^=/movie/], a.result[href^=/tv/]");
        }
        String normMt = MobileClearLogoAudit.normalizeMediaType(preferredMediaType);
        String normWant = MobileClearLogoAudit.normalizeForStrictCompare(title);
        int wYear = MobileClearLogoAudit.parseYearInt(year);
        if (wYear <= 0) wYear = MobileClearLogoAudit.parseYearInt(title);

        int bestScore = MobileClearLogoAudit.MIN_WORK_MATCH_SCORE - 1;
        String bestType = "";
        String bestId = "";

        int bestCrossScore = 64;
        String bestCrossType = "";
        String bestCrossId = "";

        String aliasType = "";
        String aliasId = "";
        Set<String> seenIds = new LinkedHashSet<>();
        int cardIdx = 0;

        for (int i = 0; i < cards.size() && cardIdx < 18; i++) {
            Element el = cards.get(i);
            Element link =
                    "a".equalsIgnoreCase(el.tagName())
                            ? el
                            : el.selectFirst(
                                    "a.result[href^=/movie/], a.result[href^=/tv/],"
                                            + " a[data-media-type][href^=/movie/],"
                                            + " a[data-media-type][href^=/tv/],"
                                            + " a[href^=/movie/], a[href^=/tv/]");
            if (link == null) continue;
            String href = link.attr("href");
            if (href == null || href.isEmpty()) continue;
            String mt =
                    href.startsWith("/tv/") ? "tv" : (href.startsWith("/movie/") ? "movie" : "");
            if (mt.isEmpty()) continue;
            String rest = href.substring(mt.length() + 2);
            int endIdx = 0;
            while (endIdx < rest.length() && Character.isDigit(rest.charAt(endIdx))) endIdx++;
            if (endIdx <= 0) continue;
            String idStr = rest.substring(0, endIdx);
            if (!seenIds.add(mt + ":" + idStr)) continue;
            int rank = cardIdx++;

            String candTitle = "";
            String candOrig = "";
            Element h2 = el.selectFirst("h2");
            if (h2 != null) {
                org.jsoup.select.Elements h2Spans = h2.select("> span");
                if (h2Spans.size() >= 2) {
                    candTitle = h2Spans.get(0).text().trim();
                    candOrig = h2Spans.get(1).text().trim();
                } else if (h2Spans.size() == 1) {
                    candTitle = h2Spans.get(0).text().trim();
                } else {
                    candTitle = h2.text().trim();
                }
            }
            if (candOrig.isEmpty()) {
                Element origEl = el.selectFirst("span.title");
                if (origEl != null) candOrig = origEl.text().trim();
            }
            if (candOrig.startsWith("(") && candOrig.endsWith(")") && candOrig.length() > 2) {
                candOrig = candOrig.substring(1, candOrig.length() - 1).trim();
            }
            if (candTitle.isEmpty()) {
                Element img = el.selectFirst("img[alt]");
                if (img != null) candTitle = img.attr("alt").trim();
            }
            if (candTitle.isEmpty()) {
                candTitle = link.text().trim();
            }

            Element dateEl = el.selectFirst("span.release_date");
            String candYear =
                    MobileClearLogoAudit.extractFourDigitYear(
                            dateEl != null ? dateEl.text() : el.text());
            int cYear = MobileClearLogoAudit.parseYearInt(candYear);

            int score =
                    MobileClearLogoAudit.scoreTmdbWorkMatch(
                            title, year, normMt, candTitle, candOrig, candYear, mt);
            if (score > bestScore) {
                bestScore = score;
                bestType = mt;
                bestId = idStr;
            }

            // Cross-region Chinese title similarity (e.g. "哈利波特与魔法石" vs "哈利·波特与魔法石" /
            // "哈利波特：神秘的魔法石")
            if (normMt.isEmpty() || normMt.equals(mt)) {
                String normCand = MobileClearLogoAudit.normalizeForStrictCompare(candTitle);
                String normCandOrig = MobileClearLogoAudit.normalizeForStrictCompare(candOrig);
                int sim =
                        Math.max(
                                scoreCrossRegionTitleSimilarity(normWant, normCand),
                                scoreCrossRegionTitleSimilarity(normWant, normCandOrig));
                if (sim >= 74) {
                    int crossScore = sim;
                    if (wYear > 0 && cYear > 0) {
                        int diff = Math.abs(wYear - cYear);
                        if (diff == 0) crossScore += 30;
                        else if (diff == 1) crossScore += 15;
                        else if ("movie".equals(mt) && normWant.length() >= 6 && cYear < wYear) {
                            crossScore -= 12;
                        } else {
                            crossScore -= 45;
                        }
                    }
                    if (crossScore > bestCrossScore) {
                        bestCrossScore = crossScore;
                        bestCrossType = mt;
                        bestCrossId = idStr;
                    }
                }
            }

            // Rank-#0 TMDB internal-alias trust: when TMDB's own zh-CN search puts a foreign title
            // at #0 for a CJK query (e.g. "以他人之名" -> "Proxies (En nombre de otro)" 2026), trust
            // the top hit if mediaType matches (or unconstrained) and year matches within ±1.
            if (aliasId.isEmpty() && rank == 0 && (normMt.isEmpty() || normMt.equals(mt))) {
                boolean yearMatches = wYear > 0 && cYear > 0 && Math.abs(wYear - cYear) <= 1;
                boolean foreignTopHitForCjk =
                        wYear <= 0
                                && MobileClearLogoAudit.containsCjk(title)
                                && !candTitle.isEmpty()
                                && !MobileClearLogoAudit.containsCjk(candTitle);
                if (yearMatches || foreignTopHitForCjk) {
                    aliasType = mt;
                    aliasId = idStr;
                }
            }
        }
        if (!bestId.isEmpty()) return new String[] {bestType, bestId};
        if (!bestCrossId.isEmpty()) return new String[] {bestCrossType, bestCrossId};
        if (!aliasId.isEmpty()) return new String[] {aliasType, aliasId};
        return null;
    }

    /** Pure-JVM parser for TMDB public poster/backdrop gallery HTML cards. */
    static void collectPublicGalleryMediaCards(
            String html,
            boolean isBackdrop,
            boolean forceTextless,
            Set<String> seenPaths,
            JSONArray out) {
        if (html == null || html.isEmpty() || out == null) return;
        Document doc = Jsoup.parse(html);
        org.jsoup.select.Elements cards =
                doc.select(isBackdrop ? "ul.images.backdrops > li" : "ul.images.posters > li");
        if (cards.isEmpty()) {
            cards = doc.select("section.user_images li.card, ul.images > li");
        }
        for (Element card : cards) {
            if (card == null) continue;
            String rawUrl = card.attr("data-image-url").trim();
            if (rawUrl.isEmpty()) {
                Element aEl =
                        card.selectFirst(".image_content a[href*=/t/p/], a.image[href*=/t/p/]");
                if (aEl != null) rawUrl = aEl.attr("href").trim();
            }
            if (rawUrl.isEmpty()) {
                Element img = card.selectFirst("img[src*=/t/p/], img[data-src*=/t/p/]");
                if (img != null) {
                    rawUrl = img.attr("src").trim();
                    if (rawUrl.isEmpty()) rawUrl = img.attr("data-src").trim();
                }
            }
            Matcher m = PUBLIC_MEDIA_FILE_PATTERN.matcher(rawUrl);
            if (!m.find()) continue;
            String fp = m.group(1);
            if (fp == null || fp.isEmpty() || !seenPaths.add(fp)) continue;

            int w = parsePositiveInt(card.attr("data-image-width"));
            int h = parsePositiveInt(card.attr("data-image-height"));
            if (w <= 0 || h <= 0) {
                Matcher dm = PUBLIC_DIM_PATTERN.matcher(card.text());
                if (dm.find()) {
                    w = parsePositiveInt(dm.group(1));
                    h = parsePositiveInt(dm.group(2));
                }
            }
            if (w <= 0 || h <= 0) {
                w = isBackdrop ? 1920 : 1000;
                h = isBackdrop ? 1080 : 1500;
            }
            String lang =
                    forceTextless ? "" : MobileClearLogoAudit.safeIso(card.attr("data-language"));
            if (!forceTextless && lang.isEmpty()) {
                String cardText = card.text();
                if (cardText.contains("No Language") || cardText.contains("无语言")) {
                    lang = "";
                } else {
                    lang = "zh";
                }
            }
            try {
                JSONObject obj = new JSONObject();
                obj.put("file_path", fp);
                obj.put("width", w);
                obj.put("height", h);
                obj.put("aspect_ratio", h > 0 ? ((double) w / h) : (isBackdrop ? 1.778d : 0.667d));
                obj.put("iso_639_1", lang);
                obj.put("vote_average", 6.0d);
                obj.put("vote_count", 2);
                out.put(obj);
            } catch (Exception ignored) {
            }
        }
    }

    private static final Pattern PUBLIC_LOGO_TAB_LANG_PATTERN =
            Pattern.compile("(?i)(?:[?&])image_language=([a-z]{2}(?:-[a-z]{2})?)");

    /**
     * Pure-JVM parser for TMDB's public {@code /images/logos} language filter sidebar: returns
     * non-empty {@code image_language} tab codes (count &gt; 0) ordered by ClearLogo usefulness
     * ({@code en}, {@code xx}, {@code ja}, {@code ko}, then remaining languages), excluding {@code
     * zh} which the caller already fetched first.
     */
    static List<String> extractPublicLogoNonEmptyLanguageTabs(Document doc) {
        if (doc == null) return Collections.emptyList();
        final Map<String, Integer> counts = new java.util.LinkedHashMap<>();
        org.jsoup.select.Elements links = doc.select("a[href*=image_language=]");
        for (Element link : links) {
            if (link == null) continue;
            String href = link.attr("href");
            if (href == null || href.isEmpty()) continue;
            Matcher m = PUBLIC_LOGO_TAB_LANG_PATTERN.matcher(href);
            if (!m.find()) continue;
            String lang = m.group(1).toLowerCase(Locale.ROOT);
            if ("zh".equals(lang) || lang.startsWith("zh-")) continue;
            Element parent = link.parent();
            Element badge = link.selectFirst("span");
            if (badge == null && parent != null) {
                badge = parent.selectFirst("span");
            }
            int count = 0;
            if (badge != null) {
                count = parsePositiveInt(badge.text().replaceAll("[^0-9]", ""));
            }
            if (count <= 0) {
                String txt =
                        (parent != null ? parent.text() : link.text())
                                .replaceAll("[^0-9]+", " ")
                                .trim();
                if (!txt.isEmpty()) {
                    String[] parts = txt.split("\\s+");
                    count = parsePositiveInt(parts[parts.length - 1]);
                }
            }
            if (count > 0) {
                Integer prev = counts.get(lang);
                if (prev == null || count > prev) {
                    counts.put(lang, count);
                }
            }
        }
        if (counts.isEmpty()) return Collections.emptyList();
        List<String> out = new ArrayList<>(counts.keySet());
        Collections.sort(
                out,
                (a, b) -> {
                    int pa = publicLogoTabPriority(a);
                    int pb = publicLogoTabPriority(b);
                    if (pa != pb) return Integer.compare(pb, pa);
                    Integer cb = counts.get(b);
                    Integer ca = counts.get(a);
                    return Integer.compare(cb == null ? 0 : cb, ca == null ? 0 : ca);
                });
        return out;
    }

    private static int publicLogoTabPriority(String lang) {
        if ("en".equals(lang)) return 50;
        if ("xx".equals(lang)) return 45;
        if ("ja".equals(lang)) return 35;
        if ("ko".equals(lang)) return 30;
        return 10;
    }

    /**
     * Fetches public logo cards (both {@code zh} and non-empty fallback language tabs discovered
     * from TMDB's gallery sidebar, such as {@code xx}/{@code en}/{@code ja}/{@code ko}) from {@code
     * www.themoviedb.org/{movie|tv}/{id}/images/logos} so ClearLogos still resolve cleanly in
     * keyless mode or when v3 API returns an empty logo list.
     */
    static JSONArray fetchPublicLogosJsonSync(
            MainActivity a, int tmdbId, boolean isTv, String preferredLang) {
        if (!isPublicGalleryArtworkAllowed(a) || tmdbId <= 0 || isPublicWebCoolingDown()) {
            return null;
        }
        String cacheKey = "tmdb_publogos_all_v3_" + (isTv ? "tv" : "movie") + "_" + tmdbId;
        if (!a.privateMode) {
            String cached = readCache(a, cacheKey, 86400_000L);
            if (cached != null) {
                try {
                    JSONArray arr = new JSONObject(cached).optJSONArray("logos");
                    if (arr != null && arr.length() > 0) return arr;
                } catch (Exception ignored) {
                }
            }
        }
        try {
            okhttp3.OkHttpClient client =
                    getTmdbOkHttpClient()
                            .newBuilder()
                            .followRedirects(false)
                            .followSslRedirects(false)
                            .connectTimeout(3200, TimeUnit.MILLISECONDS)
                            .readTimeout(4500, TimeUnit.MILLISECONDS)
                            .build();
            Map<String, JSONObject> byPath = new java.util.LinkedHashMap<>();
            String mediaPath = (isTv ? "tv/" : "movie/") + tmdbId + "/images/logos";
            boolean zhFetchOk = false;
            Document zhDoc = null;
            okhttp3.HttpUrl zhUrl =
                    new okhttp3.HttpUrl.Builder()
                            .scheme("https")
                            .host(PUBLIC_WEB_HOST)
                            .addPathSegments(mediaPath)
                            .addQueryParameter("language", "zh-CN")
                            .addQueryParameter("image_language", "zh")
                            .build();
            try {
                String zhHtml = fetchPublicGalleryHtml(client, zhUrl);
                if (zhHtml != null && !zhHtml.isEmpty()) {
                    zhFetchOk = true;
                    recordPublicWebSuccess();
                    zhDoc = Jsoup.parse(zhHtml);
                    collectPublicLogoCards(zhDoc, "", "zh", byPath);
                }
            } catch (IOException ignored) {
            }
            // Skip extra round-trips whenever zh-CN already returned official logos; otherwise
            // follow TMDB's own non-empty language sidebar tabs (e.g. xx / en / ja / ko) so works
            // lacking zh or en tabs still resolve their official ClearLogo on the first fallback.
            if (byPath.isEmpty()) {
                List<String> nonEmptyTabs = extractPublicLogoNonEmptyLanguageTabs(zhDoc);
                for (int ti = 0; ti < Math.min(2, nonEmptyTabs.size()) && byPath.isEmpty(); ti++) {
                    String tabLang = nonEmptyTabs.get(ti);
                    okhttp3.HttpUrl tabUrl =
                            new okhttp3.HttpUrl.Builder()
                                    .scheme("https")
                                    .host(PUBLIC_WEB_HOST)
                                    .addPathSegments(mediaPath)
                                    .addQueryParameter("image_language", tabLang)
                                    .build();
                    try {
                        String tabHtml = fetchPublicGalleryHtml(client, tabUrl);
                        if (tabHtml != null && !tabHtml.isEmpty()) {
                            recordPublicWebSuccess();
                            collectPublicLogoCards(
                                    Jsoup.parse(tabHtml),
                                    "",
                                    "xx".equals(tabLang) ? "" : tabLang,
                                    byPath);
                        }
                    } catch (IOException ignored) {
                    }
                }
            }
            if (byPath.isEmpty()) {
                okhttp3.HttpUrl defUrl =
                        new okhttp3.HttpUrl.Builder()
                                .scheme("https")
                                .host(PUBLIC_WEB_HOST)
                                .addPathSegments(mediaPath)
                                .build();
                try {
                    String defHtml = fetchPublicGalleryHtml(client, defUrl);
                    if (defHtml != null && !defHtml.isEmpty()) {
                        recordPublicWebSuccess();
                        collectPublicLogoCards(Jsoup.parse(defHtml), "", "", byPath);
                    }
                } catch (IOException ignored) {
                    if (!zhFetchOk) {
                        recordPublicWebFailure();
                    }
                }
            }
            if (byPath.isEmpty()) return null;
            JSONArray out = new JSONArray();
            for (JSONObject entry : byPath.values()) {
                out.put(entry);
            }
            if (!a.privateMode) {
                JSONObject wrapper = new JSONObject();
                wrapper.put("logos", out);
                writeCache(a, cacheKey, wrapper.toString());
            }
            return out;
        } catch (Throwable e) {
            AppLog.w("TmdbService", "fetchPublicLogosJsonSync failed", e);
            return null;
        }
    }

    /**
     * Resolves a clean HD textless portrait poster URL via TMDB v3 API (if key configured) AND/OR
     * keyless {@code www.themoviedb.org} textless gallery, rewritten through the active image proxy
     * (built-in {@code media.themoviedb.org} mirror by default).
     */
    static String resolveBestTextlessPosterUrlSync(
            MainActivity a,
            int boundTmdbId,
            String mediaType,
            String rawTitle,
            String rawYear,
            String size) {
        if (!isPublicGalleryArtworkAllowed(a)) return "";
        String bestPath = "";
        int resolvedId = boundTmdbId;
        String resolvedMt = MobileClearLogoAudit.normalizeMediaType(mediaType);
        String resolvedOrigLang = "";
        if (isAllowedForArtwork(a) && !isDirectTransportCoolingDown(a)) {
            if (resolvedId <= 0 || resolvedMt.isEmpty()) {
                TmdbWorkMatch match =
                        searchBestWorkMatchSync(a, rawTitle, "", rawYear, resolvedMt, "");
                if (match != null) {
                    resolvedId = match.tmdbId;
                    resolvedMt = match.mediaType;
                    resolvedOrigLang = match.originalLanguage;
                }
            }
            if (resolvedId > 0 && !resolvedMt.isEmpty()) {
                JSONObject apiImgs =
                        fetchImagesJsonSync(
                                a, resolvedId, "tv".equals(resolvedMt), resolvedOrigLang);
                bestPath = selectBestTextlessArtworkPath(apiImgs, false, true);
                if (bestPath.isEmpty()) {
                    JSONObject pubImgs =
                            fetchPublicTextlessImagesJsonSync(
                                    a, resolvedId, resolvedMt, rawTitle, rawYear);
                    bestPath = selectBestTextlessArtworkPath(pubImgs, false, true);
                }
                if (bestPath.isEmpty()) {
                    bestPath = selectBestTextlessArtworkPath(apiImgs, false, false);
                }
            }
        }
        if (bestPath.isEmpty()) {
            JSONObject pubImgs =
                    fetchPublicTextlessImagesJsonSync(a, resolvedId, resolvedMt, rawTitle, rawYear);
            if (pubImgs != null) {
                bestPath = selectBestTextlessArtworkPath(pubImgs, false, true);
                if (bestPath.isEmpty()) {
                    bestPath = selectBestTextlessArtworkPath(pubImgs, false, false);
                }
            }
        }
        return bestPath.isEmpty()
                ? ""
                : imageUrl(a, bestPath, (size == null || size.isEmpty()) ? "w780" : size);
    }

    /**
     * Tests connectivity against {@code /configuration} using either the supplied custom API proxy
     * or direct official API with Dual-Stack Smart DNS (VPN Fake-IP + Global DoH). When {@code
     * rawApiKey} is empty, verifies BOTH the built-in keyless public gallery AND the TMDB API/image
     * edge reachability.
     */
    private static final int[] BILI_WBI_MIXIN_TAB = {
        46, 47, 18, 2, 53, 8, 23, 32, 15, 50, 10, 31, 58, 3, 45, 35,
        27, 43, 5, 49, 33, 9, 42, 19, 29, 28, 14, 39, 12, 38, 41, 13
    };

    private static volatile String cachedBiliWbiKey = "";
    private static volatile String cachedBiliBuvid3 = "";
    private static volatile long cachedBiliSessionAtMs = 0L;

    private static void ensureBilibiliWbiSession() {
        long now = System.currentTimeMillis();
        if (!cachedBiliWbiKey.isEmpty()
                && !cachedBiliBuvid3.isEmpty()
                && (now - cachedBiliSessionAtMs) < 6L * 3600_000L) {
            return;
        }
        try {
            if (cachedBiliBuvid3.isEmpty()) {
                String spiBody =
                        fetchMainlandBridgeJson(
                                "https://api.bilibili.com/x/frontend/finger/spi",
                                "https://www.bilibili.com/");
                if (spiBody != null && spiBody.trim().startsWith("{")) {
                    JSONObject data = new JSONObject(spiBody).optJSONObject("data");
                    String b3 = data == null ? "" : data.optString("b_3", "").trim();
                    if (!b3.isEmpty()) cachedBiliBuvid3 = b3;
                }
            }
            String navBody =
                    fetchMainlandBridgeJson(
                            "https://api.bilibili.com/x/web-interface/nav",
                            "https://www.bilibili.com/");
            if (navBody != null && navBody.trim().startsWith("{")) {
                JSONObject data = new JSONObject(navBody).optJSONObject("data");
                JSONObject wbi = data == null ? null : data.optJSONObject("wbi_img");
                if (wbi != null) {
                    String imgKey = extractBiliWbiStem(wbi.optString("img_url", ""));
                    String subKey = extractBiliWbiStem(wbi.optString("sub_url", ""));
                    String raw = imgKey + subKey;
                    if (raw.length() >= 59) {
                        StringBuilder sb = new StringBuilder(32);
                        for (int idx : BILI_WBI_MIXIN_TAB) {
                            if (idx < raw.length()) sb.append(raw.charAt(idx));
                        }
                        if (sb.length() == 32) {
                            cachedBiliWbiKey = sb.toString();
                            cachedBiliSessionAtMs = now;
                        }
                    }
                }
            }
        } catch (Throwable ignored) {
        }
    }

    private static String extractBiliWbiStem(String url) {
        if (url == null || url.isEmpty()) return "";
        int slash = url.lastIndexOf('/');
        String file = slash >= 0 ? url.substring(slash + 1) : url;
        int dot = file.indexOf('.');
        return dot > 0 ? file.substring(0, dot) : file;
    }

    private static String signBilibiliWbiQuery(Map<String, String> params) {
        String key = cachedBiliWbiKey;
        if (key == null || key.length() != 32) return "";
        try {
            java.util.TreeMap<String, String> sorted = new java.util.TreeMap<>(params);
            sorted.put("wts", String.valueOf(System.currentTimeMillis() / 1000L));
            StringBuilder q = new StringBuilder();
            for (Map.Entry<String, String> e : sorted.entrySet()) {
                if (q.length() > 0) q.append('&');
                String cleanVal =
                        e.getValue() == null ? "" : e.getValue().replaceAll("[!'()*]", "");
                q.append(URLEncoder.encode(e.getKey(), "UTF-8").replace("+", "%20"))
                        .append('=')
                        .append(URLEncoder.encode(cleanVal, "UTF-8").replace("+", "%20"));
            }
            byte[] md5 =
                    MessageDigest.getInstance("MD5")
                            .digest((q.toString() + key).getBytes(StandardCharsets.UTF_8));
            StringBuilder hex = new StringBuilder(32);
            for (byte b : md5) {
                hex.append(String.format(Locale.US, "%02x", b & 0xff));
            }
            return q.append("&w_rid=").append(hex).toString();
        } catch (Throwable ignored) {
            return "";
        }
    }

    private static void collectBilibiliExplicitLogoUrls(JSONObject obj, Set<String> dest) {
        if (obj == null || dest == null) return;
        final String[] logoKeys = {
            "title_logo", "word_logo", "horizontal_logo", "title_img", "logo", "logo_url"
        };
        for (String k : logoKeys) {
            Object val = obj.opt(k);
            if (val instanceof String) {
                String clean = normalizeBilibiliLogoUrl((String) val);
                if (!clean.isEmpty()) dest.add(clean);
            } else if (val instanceof JSONObject) {
                JSONObject sub = (JSONObject) val;
                for (String nk : new String[] {"url", "src", "img", "png", "logo"}) {
                    String clean = normalizeBilibiliLogoUrl(sub.optString(nk, ""));
                    if (!clean.isEmpty()) dest.add(clean);
                }
            }
        }
        for (String container : new String[] {"series", "media_info", "display_info"}) {
            JSONObject sub = obj.optJSONObject(container);
            if (sub != null) {
                for (String k : logoKeys) {
                    String clean = normalizeBilibiliLogoUrl(sub.optString(k, ""));
                    if (!clean.isEmpty()) dest.add(clean);
                }
            }
        }
        JSONArray seasons = obj.optJSONArray("seasons");
        if (seasons != null) {
            for (int i = 0; i < Math.min(6, seasons.length()); i++) {
                JSONObject s = seasons.optJSONObject(i);
                if (s == null) continue;
                for (String k : logoKeys) {
                    String clean = normalizeBilibiliLogoUrl(s.optString(k, ""));
                    if (!clean.isEmpty()) dest.add(clean);
                }
            }
        }
    }

    private static String normalizeBilibiliLogoUrl(String raw) {
        if (raw == null) return "";
        String u = raw.trim();
        if (u.isEmpty() || "null".equalsIgnoreCase(u)) return "";
        if (u.startsWith("//")) u = "https:" + u;
        if (u.startsWith("http://")) u = "https://" + u.substring(7);
        if (!Cms.isHttp(u)) return "";
        int atIdx = u.indexOf('@');
        if (atIdx > 12) {
            u = u.substring(0, atIdx);
        }
        String lower = u.toLowerCase(Locale.ROOT);
        if (lower.endsWith(".jpg")
                || lower.endsWith(".jpeg")
                || lower.endsWith(".gif")
                || lower.endsWith(".svg")) {
            return "";
        }
        return u;
    }

    static List<String> fetchMainlandClearLogoUrlsSync(
            MainActivity a, String rawTitle, String rawYear, String preferredMediaType) {
        if (a == null || a.privateMode) return Collections.emptyList();
        List<String> variants = buildTmdbSearchQueryVariants(rawTitle, "");
        if (variants.isEmpty()) return Collections.emptyList();
        String year = MobileClearLogoAudit.extractFourDigitYear(rawYear);
        if (year.isEmpty()) year = MobileClearLogoAudit.extractFourDigitYear(rawTitle);
        String normMt = MobileClearLogoAudit.normalizeMediaType(preferredMediaType);

        String cacheKey =
                "mainland_logo_v3_"
                        + sha256(
                                MobileClearLogoAudit.normalizeForStrictCompare(variants.get(0))
                                        + "|"
                                        + year
                                        + "|"
                                        + normMt);
        String cached = readCache(a, cacheKey, 86400_000L);
        if (cached != null) {
            List<String> cachedList = parseAliasJsonArray(cached);
            if (!cachedList.isEmpty()) return cachedList;
        }

        LinkedHashSet<String> urls = new LinkedHashSet<>();
        try {
            // Mainland-direct Bilibili OGV/PGC official transparent PNG title_logo lookup
            // using WBI-signed search + /pgc/view/web/season explicit logo fields.
            ensureBilibiliWbiSession();
            String[] searchTypes = {"media_ft", "media_bangumi"};
            int qLimit = Math.min(2, variants.size());
            String bestSeasonId = "";
            int bestScore = MobileClearLogoAudit.MIN_WORK_MATCH_SCORE - 1;
            for (int qi = 0; qi < qLimit && bestSeasonId.isEmpty(); qi++) {
                String q = variants.get(qi);
                if (q == null || q.isEmpty()) continue;
                for (String st : searchTypes) {
                    Map<String, String> params = new HashMap<>();
                    params.put("search_type", st);
                    params.put("keyword", q);
                    String signed = signBilibiliWbiQuery(params);
                    String searchUrl =
                            !signed.isEmpty()
                                    ? ("https://api.bilibili.com/x/web-interface/wbi/search/type?"
                                            + signed)
                                    : ("https://api.bilibili.com/x/web-interface/search/type?search_type="
                                            + st
                                            + "&keyword="
                                            + URLEncoder.encode(q, "UTF-8"));
                    String body =
                            fetchMainlandBridgeJson(searchUrl, "https://search.bilibili.com/");
                    if (body == null || !body.trim().startsWith("{")) continue;
                    JSONObject root = new JSONObject(body);
                    JSONObject data = root.optJSONObject("data");
                    JSONArray res = data == null ? null : data.optJSONArray("result");
                    if (res == null) continue;
                    for (int i = 0; i < Math.min(8, res.length()); i++) {
                        JSONObject item = res.optJSONObject(i);
                        if (item == null) continue;
                        String sid = String.valueOf(item.optLong("season_id", 0L));
                        if ("0".equals(sid)) continue;
                        String candTitle =
                                item.optString("title", "").replaceAll("<[^>]+>", "").trim();
                        String candOrig =
                                item.optString("org_title", "").replaceAll("<[^>]+>", "").trim();
                        String candYear = "";
                        long pubSec = item.optLong("pubtime", 0L);
                        if (pubSec > 86400L) {
                            java.util.Calendar cal =
                                    java.util.Calendar.getInstance(
                                            java.util.TimeZone.getTimeZone("Asia/Shanghai"));
                            cal.setTimeInMillis(pubSec * 1000L);
                            candYear = String.valueOf(cal.get(java.util.Calendar.YEAR));
                        }
                        int score =
                                MobileClearLogoAudit.scoreTmdbWorkMatch(
                                        rawTitle, year, "", candTitle, candOrig, candYear, "");
                        if (score > bestScore) {
                            bestScore = score;
                            bestSeasonId = sid;
                            collectBilibiliExplicitLogoUrls(item, urls);
                        }
                    }
                }
            }
            if (!bestSeasonId.isEmpty()) {
                String seasonUrl =
                        "https://api.bilibili.com/pgc/view/web/season?season_id=" + bestSeasonId;
                String seasonBody = fetchMainlandBridgeJson(seasonUrl, "https://www.bilibili.com/");
                if (seasonBody != null && seasonBody.trim().startsWith("{")) {
                    JSONObject res = new JSONObject(seasonBody).optJSONObject("result");
                    collectBilibiliExplicitLogoUrls(res, urls);
                }
            }
        } catch (Throwable ignored) {
        }

        List<String> out = new ArrayList<>(urls);
        if (!out.isEmpty()) {
            try {
                JSONArray arr = new JSONArray();
                for (String u : out) arr.put(u);
                writeCache(a, cacheKey, arr.toString());
            } catch (Throwable ignored) {
            }
        }
        return out;
    }

    private static String fetchMainlandBridgeJson(String urlStr, String referer) {
        HttpURLConnection conn = null;
        try {
            Cms.ensureApi23RootTrust();
            conn = ProxyAddress.openHttpConnection(new URL(urlStr));
            conn.setConnectTimeout(2200);
            conn.setReadTimeout(2800);
            conn.setRequestProperty("Accept", "application/json");
            conn.setRequestProperty("User-Agent", Cms.SAFARI_USER_AGENT);
            if (urlStr.contains("bilibili.com")) {
                String b3 =
                        !cachedBiliBuvid3.isEmpty()
                                ? cachedBiliBuvid3
                                : "M9K2P7X4-8B1C-4D3E-9F5A-6C7D8E9F0A1B12345infoc";
                conn.setRequestProperty("Cookie", "buvid3=" + b3 + "; b_nut=1700000000");
            }
            if (referer != null && !referer.isEmpty()) {
                conn.setRequestProperty("Referer", referer);
            }
            RequestScope.attach(conn);
            if (conn.getResponseCode() != 200) return null;
            try (InputStream in = conn.getInputStream()) {
                return Cms.read(in, 256 * 1024);
            }
        } catch (Throwable ignored) {
            return null;
        } finally {
            if (conn != null) {
                RequestScope.detach(conn);
                conn.disconnect();
            }
        }
    }

    static String testConnectivity(String rawApiKey, String rawApiProxy) {
        return testConnectivity(rawApiKey, rawApiProxy, "");
    }

    static String testConnectivity(String rawApiKey, String rawApiProxy, String rawImageProxy) {
        resetDirectTransportCooldown();
        String apiKey = rawApiKey == null ? "" : rawApiKey.trim();
        String proxyErr = validateProxyInput(rawApiProxy);
        if (proxyErr != null) return proxyErr;
        String imgProxyErr = validateProxyInput(rawImageProxy);
        if (imgProxyErr != null) return imgProxyErr;
        if (apiKey.isEmpty()) {
            // Stage 1: Verify keyless public gallery reachability (dual-stack auto-failover)
            try {
                okhttp3.HttpUrl probeUrl =
                        new okhttp3.HttpUrl.Builder()
                                .scheme("https")
                                .host(PUBLIC_WEB_HOST)
                                .addPathSegment("search")
                                .addQueryParameter("query", "Inception")
                                .build();
                okhttp3.OkHttpClient c =
                        getTmdbOkHttpClient()
                                .newBuilder()
                                .connectTimeout(4200, TimeUnit.MILLISECONDS)
                                .readTimeout(5500, TimeUnit.MILLISECONDS)
                                .build();
                String html = fetchPublicGalleryHtml(c, probeUrl);
                if (html != null && !html.isEmpty()) {
                    return null;
                }
            } catch (Exception ignored) {
                // Public search page occasionally blocks headless TLS; verify API/image edge below
            }
            // Stage 2: Verify TMDB API edge (HTTP 401/200 proves TLS + origin reachability)
            //          and image mirror reachability.
            boolean apiEdgeOk =
                    probeHttpReachable(buildApiBase(rawApiProxy) + "/configuration", true);
            String imgTarget =
                    normalizeProxyBase(rawImageProxy).isEmpty()
                            ? BUILTIN_DEFAULT_IMAGE_PROXY + "/t/p/"
                            : buildImageBase(rawImageProxy) + "/";
            boolean imgEdgeOk =
                    probeHttpReachable(imgTarget, false)
                            || (normalizeProxyBase(rawImageProxy).isEmpty()
                                    && probeHttpReachable(DEFAULT_IMAGE_BASE + "/", false));
            if (apiEdgeOk || imgEdgeOk) {
                return null;
            }
            return "直连/默认通道无法连通 TMDB（可能受 DNS 污染或防火墙阻断）。建议开启代理（已兼容 Fake-IP）或点击下方「复制 Cloudflare Worker 脚本」3 分钟免费自建专属反代";
        }
        try {
            String base = buildApiBase(rawApiProxy);
            Map<String, String> headers = new HashMap<>();
            String fullUrl;
            if (apiKey.length() > 64 || apiKey.startsWith("eyJ")) {
                fullUrl = base + "/configuration";
                headers.put("Authorization", "Bearer " + apiKey);
            } else {
                fullUrl = base + "/configuration?api_key=" + URLEncoder.encode(apiKey, "UTF-8");
            }
            String body = httpGet(fullUrl, headers);
            if (body != null
                    && body.contains("\"images\"")
                    && body.contains("\"secure_base_url\"")) {
                if (!normalizeProxyBase(rawImageProxy).isEmpty()) {
                    boolean imgOk = probeHttpReachable(buildImageBase(rawImageProxy) + "/", false);
                    if (!imgOk) {
                        return "API 连通成功，但自定义图片反代无法访问，请检查图片反代域名";
                    }
                }
                return null;
            }
            return "返回数据异常，请检查反代地址是否正确";
        } catch (Exception e) {
            String msg = e.getMessage();
            if (msg != null && msg.contains("HTTP 401")) {
                return "密钥无效或已过期 (HTTP 401)";
            }
            if (msg != null && msg.contains("HTTP 403")) {
                return "访问被拒绝 (HTTP 403)，请检查反代或密钥权限";
            }
            if (msg != null && msg.contains("HTTP 404")) {
                return "反代路径无效 (HTTP 404)，请确认反代指向 TMDB API";
            }
            if (e instanceof java.net.SocketTimeoutException) {
                return "连接超时（直连受阻）。建议点击下方「复制 Cloudflare Worker 脚本」自建专属反代，或开启代理后重试";
            }
            if (e instanceof java.net.UnknownHostException) {
                return "无法解析域名，请检查网络或自定义反代地址";
            }
            if (e instanceof javax.net.ssl.SSLException) {
                return "安全连接失败 (TLS/SSL)，可能触发 SNI 阻断，建议使用自建 Cloudflare Worker 反代";
            }
            return msg == null || msg.trim().isEmpty() ? "连接失败，请检查网络与反代设置" : ("连接失败：" + msg.trim());
        }
    }

    private static boolean probeHttpReachable(String urlStr, boolean expectTmdbApiStatus) {
        if (urlStr == null || urlStr.trim().isEmpty()) return false;
        okhttp3.OkHttpClient[] clients = {
            getTmdbOkHttpClient(), getTmdbSystemOkHttpClient(), getTmdbDohOnlyOkHttpClient()
        };
        for (okhttp3.OkHttpClient base : clients) {
            okhttp3.OkHttpClient probeClient =
                    base.newBuilder()
                            .connectTimeout(3200, TimeUnit.MILLISECONDS)
                            .readTimeout(4200, TimeUnit.MILLISECONDS)
                            .build();
            okhttp3.Request req =
                    new okhttp3.Request.Builder()
                            .url(urlStr)
                            .header("Accept", "*/*")
                            .header("User-Agent", Cms.USER_AGENT)
                            .build();
            okhttp3.Call call = probeClient.newCall(req);
            Runnable cancelHook = call::cancel;
            RequestScope.onCancel(cancelHook);
            try (okhttp3.Response resp = call.execute()) {
                int code = resp.code();
                if (expectTmdbApiStatus) {
                    // TMDB /3/configuration returns 200 (with key) or 401 (without key) from real
                    // API edge
                    if (code == 200 || code == 401) return true;
                } else {
                    if (code >= 200 && code < 500) return true;
                }
            } catch (Throwable ignored) {
            } finally {
                RequestScope.offCancel(cancelHook);
            }
        }
        return false;
    }

    private static final Pattern EXPLICIT_SEASON =
            Pattern.compile(
                    "(?i)^.+(?:第\\s*[一二三四五六七八九十百零两0-9]{1,4}\\s*季|\\b(?:Season\\s*|S)0*[1-9][0-9]?)\\s*[)）\\]】]?$");
    private static final Pattern NUMBERED_EPISODE =
            Pattern.compile("^第\\s*([一二三四五六七八九十百零两0-9]{1,5})\\s*[集话期](?:$|\\W).*");
    private static final Pattern ALT_NUMBERED_EPISODE =
            Pattern.compile("(?i)^(?:S\\d{1,2}\\s*[._ -]?)?EP?\\s*0*([1-9]\\d{0,3})(?:$|\\W).*");
    private static final Pattern BARE_EPISODE_NUMBER = Pattern.compile("^0*([1-9]\\d{0,2})$");
    private static final Pattern EPISODE_NOISE_LABEL =
            Pattern.compile(
                    "(?i).*(预告|花絮|彩蛋|特辑|番外|先导|特别篇|SP\\d*|OVA|PV|TC|TS|HD|BD|4K|1080P|720P).*");
    private static final Pattern TITLE_YEAR =
            Pattern.compile("^(.+?)\\s*[(（]((?:19|20)[0-9]{2})[)）]$");
    private static final Pattern REMARKS_SERIES_HINT =
            Pattern.compile("(?i)(?:更新至|全|共|连载至|第)\\s*\\d+\\s*[集话期]|连载中|更新中");
    private static final int STRICT_SEARCH_MAX_PAGES = 3;

    static final class StrictDetailQuery {
        final String title, type, year;
        final int season;

        StrictDetailQuery(String title, String type, String year, int season) {
            this.title = title;
            this.type = type;
            this.year = year;
            this.season = season;
        }
    }

    static final class SmartDetailQuery {
        final String title;
        final String fallbackTitle;
        final String preferredType;
        final String year;
        final int season;
        final boolean preferAnime;
        final boolean preferLiveAction;

        SmartDetailQuery(
                String title, String fallbackTitle, String preferredType, String year, int season) {
            this(title, fallbackTitle, preferredType, year, season, false, false);
        }

        SmartDetailQuery(
                String title,
                String fallbackTitle,
                String preferredType,
                String year,
                int season,
                boolean preferAnime,
                boolean preferLiveAction) {
            this.title = title == null ? "" : title;
            this.fallbackTitle = fallbackTitle == null ? "" : fallbackTitle;
            this.preferredType = preferredType == null ? "" : preferredType;
            this.year = year == null ? "" : year;
            this.season = Math.max(1, season);
            this.preferAnime = preferAnime;
            this.preferLiveAction = !preferAnime && preferLiveAction;
        }
    }

    static String classifyCmsTagKind(String rawTag) {
        if (rawTag == null) return "";
        String tag = rawTag.trim().toLowerCase(Locale.ROOT);
        if (tag.isEmpty()) return "";
        if ("movie".equals(tag) || "电影".equals(tag) || "电影片".equals(tag)) return "movie";
        if ("tv".equals(tag)
                || "剧集".equals(tag)
                || "电视剧".equals(tag)
                || "电视节目".equals(tag)
                || "连续剧".equals(tag)) {
            return "tv";
        }
        if (tag.contains("电视剧")
                || tag.contains("剧集")
                || tag.contains("连续剧")
                || tag.contains("短剧")
                || tag.contains("动漫")
                || tag.contains("日漫")
                || tag.contains("国漫")
                || tag.contains("美漫")
                || tag.contains("动画")
                || tag.contains("纪录片")
                || tag.contains("番剧")
                || tag.contains("综艺")
                || tag.endsWith("剧")
                || tag.endsWith("番")) {
            return "tv";
        }
        if (tag.contains("电影") || (tag.endsWith("片") && tag.length() >= 2 && !tag.contains("纪录"))) {
            return "movie";
        }
        return "";
    }

    private static int parseStrictEpisodeNumber(String rawName) {
        if (rawName == null) return -1;
        String label = rawName.trim();
        if (label.isEmpty()) return -1;
        Matcher m1 = NUMBERED_EPISODE.matcher(label);
        if (m1.matches()) {
            int n = SeasonParser.parseChineseNumber(m1.group(1));
            return n > 0 ? n : -1;
        }
        if (EPISODE_NOISE_LABEL.matcher(label).matches()) return -1;
        Matcher m2 = ALT_NUMBERED_EPISODE.matcher(label);
        if (m2.matches()) {
            int n = SeasonParser.parseChineseNumber(m2.group(1));
            return n > 0 ? n : -1;
        }
        Matcher m3 = BARE_EPISODE_NUMBER.matcher(label);
        if (m3.matches()) {
            int n = SeasonParser.parseChineseNumber(m3.group(1));
            return n > 0 ? n : -1;
        }
        return -1;
    }

    static StrictDetailQuery strictDetailQuery(Cms.Video video) {
        if (video == null || video.title == null || video.title.trim().isEmpty()) return null;
        String raw = video.title.trim();
        String year = video.year == null ? "" : video.year.trim();
        if (!year.matches("(?:19|20)[0-9]{2}")) year = "";
        Matcher yearSuffix = TITLE_YEAR.matcher(raw);
        if (yearSuffix.matches()) {
            if (!year.isEmpty() && !year.equals(yearSuffix.group(2))) return null;
            raw = yearSuffix.group(1).trim();
            year = yearSuffix.group(2);
        }
        String tagKind = classifyCmsTagKind(video.tag);
        boolean movie = "movie".equals(tagKind);
        boolean tv = "tv".equals(tagKind);
        boolean explicitSeason = EXPLICIT_SEASON.matcher(raw).matches();
        Set<Integer> episodeNumbers = new LinkedHashSet<>();
        for (Cms.Line line : video.lines) {
            if (line == null) continue;
            for (Cms.Episode ep : line.episodes) {
                if (ep != null && ep.name != null) {
                    int n = parseStrictEpisodeNumber(ep.name);
                    if (n > 0) episodeNumbers.add(n);
                }
            }
        }
        tv |= explicitSeason || episodeNumbers.size() >= 2;
        if (movie == tv) return null; // Unknown or contradictory kind; use manual search.
        SeasonParser.SeasonMeta season = explicitSeason ? SeasonParser.parseSeasonMeta(raw) : null;
        if (season != null && !season.explicit) return null;
        String title = season == null ? raw : season.baseTitle;
        return new StrictDetailQuery(
                title,
                tv ? "tv" : "movie",
                year,
                season == null ? 1 : Math.max(1, season.seasonNumber));
    }

    private static final Pattern EPISODE_SEASON_HINT =
            Pattern.compile("(?i)(?:^|[^A-Za-z0-9])S0*(\\d{1,2})\\s*E0*\\d{1,4}(?:[^0-9]|$)");
    private static final Pattern TRAILING_MEDIA_NOISE =
            Pattern.compile(
                    "(?i)(?:[\\s·._-]*(?:蓝光原盘|蓝光版?|原盘|高码版?|杜比视界|杜比全景声|臻彩|原画|"
                            + "未删减版?|加长版|导演剪辑版|国语中字|国粤双语|双语字幕|中文字幕|内封字幕|"
                            + "全\\d*集|更新至?\\d+集?))+$");
    private static final Pattern FINAL_SEASON_SUFFIX =
            Pattern.compile(
                    "(?i)(?:[\\s·:：\\-—]*(?:[（(\\[【]\\s*)?(?:最终季|完结篇|Final\\s+Season)(?:\\s*[)）\\]】])?)+$");
    private static final Pattern DELIMITED_YEAR_PATTERN =
            Pattern.compile(
                    "(?:[（(\\[【]\\s*((?:19|20)\\d{2})\\s*[)）\\]】]|\\s+((?:19|20)\\d{2})\\s*$)");

    static String extractDelimitedReleaseYear(String title) {
        if (title == null || title.trim().isEmpty()) return "";
        int maxPlausibleYear = java.util.Calendar.getInstance().get(java.util.Calendar.YEAR) + 2;
        Matcher m = DELIMITED_YEAR_PATTERN.matcher(title.trim());
        String found = "";
        while (m.find()) {
            String y = m.group(1) != null ? m.group(1) : m.group(2);
            if (y == null) continue;
            try {
                int yi = Integer.parseInt(y);
                if (yi >= 1900 && yi <= maxPlausibleYear) {
                    found = y;
                }
            } catch (NumberFormatException ignored) {
            }
        }
        return found;
    }

    static SmartDetailQuery buildSmartDetailQuery(Cms.Video video) {
        if (video == null || video.title == null || video.title.trim().isEmpty()) return null;
        String cleaned = EpisodeNameCleaner.cleanSearchTitle(video.title);
        if (cleaned.isEmpty()) cleaned = video.title.trim();
        for (int pass = 0; pass < 3; pass++) {
            String before = cleaned;
            String strippedNoise = TRAILING_MEDIA_NOISE.matcher(cleaned).replaceAll("").trim();
            if (!strippedNoise.isEmpty()) cleaned = strippedNoise;
            String strippedEd = SeasonParser.stripEditionTagsOnly(cleaned);
            if (!strippedEd.isEmpty()) cleaned = strippedEd;
            if (cleaned.equals(before)) break;
        }
        String year = video.year == null ? "" : video.year.trim();
        if (!year.matches("(?:19|20)[0-9]{2}")) {
            year = extractDelimitedReleaseYear(video.title);
        }
        Matcher yearSuffix = TITLE_YEAR.matcher(cleaned);
        if (yearSuffix.matches()) {
            String candidateYear = yearSuffix.group(2);
            int maxPlausibleYear =
                    java.util.Calendar.getInstance().get(java.util.Calendar.YEAR) + 2;
            try {
                int cy = Integer.parseInt(candidateYear);
                if (year.isEmpty() && cy >= 1900 && cy <= maxPlausibleYear) {
                    year = candidateYear;
                }
            } catch (NumberFormatException ignored) {
            }
            cleaned = yearSuffix.group(1).trim();
        }
        boolean finalSeasonHint = false;
        Matcher finalMatcher = FINAL_SEASON_SUFFIX.matcher(cleaned);
        if (finalMatcher.find()) {
            String strippedFinal = finalMatcher.replaceAll("").trim();
            if (!strippedFinal.isEmpty()) {
                cleaned = strippedFinal;
                finalSeasonHint = true;
            }
        }
        String tagKind = classifyCmsTagKind(video.tag);
        boolean bareSequelDigit = SeasonParser.isBareSequelDigitMatch(cleaned);
        SeasonParser.SeasonMeta sMeta = SeasonParser.parseSeasonMeta(cleaned);
        boolean validExplicitSeason =
                sMeta.explicit && sMeta.seasonNumber >= 1 && sMeta.seasonNumber <= 99;
        if (sMeta.explicit && sMeta.seasonNumber >= 1900 && sMeta.seasonNumber <= 2100) {
            int maxPlausibleYear =
                    java.util.Calendar.getInstance().get(java.util.Calendar.YEAR) + 2;
            if (sMeta.seasonNumber <= maxPlausibleYear) {
                if (year.isEmpty()) year = String.valueOf(sMeta.seasonNumber);
                if (!sMeta.baseTitle.trim().isEmpty()) cleaned = sMeta.baseTitle.trim();
            }
        }
        Set<Integer> episodeNumbers = new LinkedHashSet<>();
        int maxLineEps = 0;
        int epSeasonDetected = 0;
        for (Cms.Line line : video.lines) {
            if (line == null || line.episodes == null) continue;
            if (line.episodes.size() > maxLineEps) maxLineEps = line.episodes.size();
            for (Cms.Episode ep : line.episodes) {
                if (ep != null && ep.name != null) {
                    int n = parseStrictEpisodeNumber(ep.name);
                    if (n <= 0) {
                        n = EpisodeNameCleaner.extractTrailingEpisodeNumber(ep.name, video.title);
                    }
                    if (n > 0) episodeNumbers.add(n);
                    if ((!validExplicitSeason || bareSequelDigit) && epSeasonDetected == 0) {
                        Matcher sm = EPISODE_SEASON_HINT.matcher(ep.name);
                        if (sm.find()) {
                            try {
                                int sn = Integer.parseInt(sm.group(1));
                                if (sn >= 1 && sn <= 99) epSeasonDetected = sn;
                            } catch (NumberFormatException ignored) {
                            }
                        }
                    }
                }
            }
        }
        boolean remarksSeries =
                video.remarks != null && REMARKS_SERIES_HINT.matcher(video.remarks).find();
        boolean nonSeasonTvEvidence =
                "tv".equals(tagKind)
                        || finalSeasonHint
                        || epSeasonDetected > 0
                        || episodeNumbers.size() >= 2
                        || remarksSeries
                        || maxLineEps >= 4;
        if (bareSequelDigit && ("movie".equals(tagKind) || !nonSeasonTvEvidence)) {
            // Preserve movie sequel numbers (e.g. "流浪地球2", "战狼2", "哪吒2") instead of
            // misclassifying them as TV Season 2.
            validExplicitSeason = false;
        }
        String baseTitle =
                validExplicitSeason && !sMeta.baseTitle.trim().isEmpty()
                        ? sMeta.baseTitle.trim()
                        : cleaned;
        String strippedInnerEdition = SeasonParser.stripEditionTagsOnly(baseTitle);
        if (!strippedInnerEdition.isEmpty()) baseTitle = strippedInnerEdition;
        int season = validExplicitSeason ? sMeta.seasonNumber : 1;
        if (!validExplicitSeason && epSeasonDetected > 1) {
            season = epSeasonDetected;
        }
        boolean likelyTv = nonSeasonTvEvidence || validExplicitSeason;
        String preferredType = likelyTv ? "tv" : ("movie".equals(tagKind) ? "movie" : "");
        String fallbackTitle = "";
        int colonIdx = Math.max(baseTitle.indexOf('：'), baseTitle.indexOf(':'));
        if (colonIdx >= 2) {
            fallbackTitle = baseTitle.substring(0, colonIdx).trim();
        }
        if (baseTitle.isEmpty()) return null;
        boolean preferAnime = isAnimeWork(video);
        boolean preferLiveAction = !preferAnime && isExplicitLiveActionWork(video);
        return new SmartDetailQuery(
                baseTitle,
                fallbackTitle,
                preferredType,
                year,
                season,
                preferAnime,
                preferLiveAction);
    }

    private static String compactTitleKey(String raw) {
        if (raw == null) return "";
        return strictTitleKey(raw).replaceAll("[\\s·:：\\-—_（）()【】\\[\\]《》〈〉\"“”'’!！?？,，.。/]+", "");
    }

    /**
     * Pure-JVM high-confidence fallback matcher used when strict multi-search rejects real CMS
     * entries (e.g., Season 2 CMS year != TMDB Season 1 first_air_date, >3 result pages, or noisy
     * CMS title/tag). Never mutates source metadata and rejects low-confidence hits.
     */
    static JSONObject pickSmartDetailHit(
            SmartDetailQuery query, JSONArray results, String forcedMediaType) {
        if (query == null || results == null || results.length() == 0) return null;
        String wantStrict = strictTitleKey(query.title);
        String wantCompact = compactTitleKey(query.title);
        String wantFallbackCompact = compactTitleKey(query.fallbackTitle);
        if (wantCompact.isEmpty()) return null;
        int wantYearInt = 0;
        if (query.year.matches("(?:19|20)[0-9]{2}")) {
            try {
                wantYearInt = Integer.parseInt(query.year);
            } catch (NumberFormatException ignored) {
            }
        }

        JSONObject best = null;
        int bestScore = Integer.MIN_VALUE;
        for (int i = 0; i < results.length(); i++) {
            JSONObject item = results.optJSONObject(i);
            if (item == null) continue;
            String mediaType = item.optString("media_type", "").trim();
            if (mediaType.isEmpty() && forcedMediaType != null) mediaType = forcedMediaType;
            if (!"tv".equals(mediaType) && !"movie".equals(mediaType)) continue;
            if (item.optInt("id", 0) <= 0) continue;

            boolean itemTv = "tv".equals(mediaType);
            if (!query.preferredType.isEmpty() && !query.preferredType.equals(mediaType)) {
                continue;
            }
            String candTitle = item.optString(itemTv ? "name" : "title", "");
            String candOrig = item.optString(itemTv ? "original_name" : "original_title", "");
            String candDate = item.optString(itemTv ? "first_air_date" : "release_date", "");
            String candYear = MobileClearLogoAudit.extractFourDigitYear(candDate);

            String cStrict = strictTitleKey(candTitle);
            String cOrigStrict = strictTitleKey(candOrig);
            String cCompact = compactTitleKey(candTitle);
            String cOrigCompact = compactTitleKey(candOrig);

            int titleScore = 0;
            if (wantStrict.equals(cStrict) || wantStrict.equals(cOrigStrict)) {
                titleScore = 100;
            } else if (wantCompact.equals(cCompact) || wantCompact.equals(cOrigCompact)) {
                titleScore = 92;
            } else if (!wantFallbackCompact.isEmpty()
                    && (wantFallbackCompact.equals(cCompact)
                            || wantFallbackCompact.equals(cOrigCompact))) {
                titleScore = 80;
            } else {
                int auditScore =
                        MobileClearLogoAudit.scoreTmdbWorkMatch(
                                query.title,
                                query.season > 1 ? "" : query.year,
                                query.preferredType,
                                candTitle,
                                candOrig,
                                candYear,
                                mediaType);
                if (auditScore >= 55) {
                    titleScore = auditScore;
                }
            }
            if (titleScore <= 0) continue;

            int score = titleScore;
            if (!query.preferredType.isEmpty()) score += 15;

            boolean itemHasAnim = hasAnimationGenreId(item);
            boolean itemHasGenres = hasAnyGenreMetadata(item);
            if (query.preferAnime) {
                if (itemHasAnim) {
                    score += 40;
                } else if (itemHasGenres) {
                    // Reject live-action drama/movie when Anime was explicitly requested
                    // (e.g. 2026 Anime 雪中悍刀行 must never bind to 2021 Live-Action 雪中悍刀行)
                    continue;
                }
            } else if (query.preferLiveAction && itemHasAnim) {
                score -= 65;
            }

            if (wantYearInt > 0 && candYear.matches("(?:19|20)[0-9]{2}")) {
                try {
                    int candYearInt = Integer.parseInt(candYear);
                    int diff = wantYearInt - candYearInt;
                    if (itemTv && query.season > 1) {
                        // CMS year for Season 2+ is the season's air year, whereas TMDB
                        // first_air_date is always Season 1.
                        if (diff == 0) score += 18;
                        else if (diff > 0 && diff <= 15) score += 14;
                        else if (diff == -1) score += 6;
                        else score -= 45;
                    } else {
                        int absDiff = Math.abs(diff);
                        if (query.preferAnime && absDiff >= 3) {
                            continue;
                        }
                        if (absDiff == 0) score += 25;
                        else if (absDiff == 1) score += 12;
                        else if (absDiff == 2) score += 0;
                        else score -= 60;
                    }
                } catch (NumberFormatException ignored) {
                }
            }
            int voteCount = item.optInt("vote_count", 0);
            if (voteCount >= 100) score += 6;
            else if (voteCount >= 20) score += 4;
            else if (voteCount >= 3) score += 2;
            if (!item.optString("backdrop_path", "").isEmpty()) score += 2;

            if (score > bestScore) {
                bestScore = score;
                best = item;
            }
        }
        return bestScore >= 70 ? best : null;
    }

    private static String strictTitleKey(String raw) {
        if (raw == null) return "";
        return Normalizer.normalize(raw, Normalizer.Form.NFKC)
                .replaceAll("\\s+", " ")
                .trim()
                .toLowerCase(Locale.ROOT);
    }

    // Called only over a complete bounded result set. Different IDs are different works,
    // regardless of popularity or result position.
    static JSONObject pickStrictDetailHit(StrictDetailQuery query, JSONArray results) {
        if (query == null || results == null) return null;
        String wantTitle = strictTitleKey(query.title);
        if (wantTitle.isEmpty()) return null;
        boolean tv = "tv".equals(query.type);
        JSONObject hit = null;
        Set<Integer> incomplete = new LinkedHashSet<>();
        for (int i = 0; i < results.length(); i++) {
            JSONObject item = results.optJSONObject(i);
            if (item == null || !query.type.equals(item.optString("media_type"))) continue;
            int id = item.optInt("id");
            if (id <= 0) continue;
            if (!wantTitle.equals(strictTitleKey(item.optString(tv ? "name" : "title")))
                    && !wantTitle.equals(
                            strictTitleKey(
                                    item.optString(tv ? "original_name" : "original_title"))))
                continue;
            if (!query.year.isEmpty()) {
                String date = item.optString(tv ? "first_air_date" : "release_date");
                String year =
                        date.matches("(?:19|20)[0-9]{2}-[0-9]{2}-[0-9]{2}")
                                ? date.substring(0, 4)
                                : "";
                if (year.isEmpty()) {
                    incomplete.add(id);
                    continue;
                }
                if (!query.year.equals(year)) continue;
            }
            if (hit != null && hit.optInt("id") != id) return null;
            hit = item;
        }
        if (hit != null
                && (incomplete.isEmpty()
                        || (incomplete.size() == 1 && incomplete.contains(hit.optInt("id")))))
            return hit;
        return null;
    }

    interface StrictSearchPage {
        JSONObject load(int page) throws Exception;
    }

    static JSONArray fetchStrictSearch(StrictSearchPage load) throws Exception {
        JSONArray all = new JSONArray();
        int pages = 1;
        for (int page = 1; page <= pages; page++) {
            JSONObject response = load.load(page);
            if (response == null) return null;
            if (page == 1) pages = response.optInt("total_pages", -1);
            if (pages < 1
                    || pages > STRICT_SEARCH_MAX_PAGES
                    || response.optInt("total_pages", -1) != pages
                    || response.optInt("page", -1) != page) return null;
            JSONArray batch = response.optJSONArray("results");
            if (batch == null) return null;
            for (int n = 0; n < batch.length(); n++) all.put(batch.opt(n));
        }
        return all;
    }

    /**
     * Detail enrichment for a CMS video: tries strict bounded matching first, then falls back to
     * season-aware dedicated TV/Movie TMDB search so real CMS titles, regional tags, and Season 2+
     * series reliably receive TMDB details and per-episode stills without mutating source data.
     */
    static void enrichDetailAsync(
            MainActivity a, Cms.Video video, Callback<EnrichedMeta> callback) {
        if (a == null || callback == null) return;
        StrictDetailQuery strict = strictDetailQuery(video);
        SmartDetailQuery smart = buildSmartDetailQuery(video);
        int ticket = a.generation;
        TvSearchContext scope = new TvSearchContext(a.config, a.privateMode, a.engineEpoch);
        if (!isAllowedForArtwork(a) || (strict == null && smart == null)) {
            postStrictDetail(a, ticket, scope, callback, null);
            return;
        }
        String rawTitle = video != null && video.title != null ? video.title : "";
        int season = strict != null ? strict.season : (smart != null ? smart.season : 1);
        enrichDetailAsync(a, rawTitle, season, callback, strict, smart, scope);
    }

    /**
     * Enriches a manually bound work (TMDB, Douban, or Bangumi) with TMDB details and per-episode
     * stills so binding a work enhances rather than disables episode still scraping.
     */
    static void enrichDetailByBindingAsync(
            final MainActivity a,
            final JSONObject binding,
            final Cms.Video fallbackVideo,
            final Callback<EnrichedMeta> callback) {
        if (a == null || binding == null || callback == null) return;
        final int ticket = a.generation;
        final TvSearchContext scope = new TvSearchContext(a.config, a.privateMode, a.engineEpoch);
        if (!isAllowedForArtwork(a)) {
            postStrictDetail(a, ticket, scope, callback, null);
            return;
        }
        final String provider = binding.optString("provider", "").trim();
        final String boundKind = binding.optString("kind", "").trim();
        final boolean boundIsTv = !"movie".equals(boundKind);
        final String boundTitle =
                binding.optString(
                        "title",
                        fallbackVideo != null && fallbackVideo.title != null
                                ? fallbackVideo.title
                                : "");
        final String boundYear = binding.optString("year", "").trim();
        final int explicitSeason = binding.optInt("season", 0);
        final SeasonParser.SeasonMeta sMeta =
                SeasonParser.parseSeasonMeta(
                        fallbackVideo != null && fallbackVideo.title != null
                                ? fallbackVideo.title
                                : boundTitle);
        final int targetSeason =
                Math.max(1, explicitSeason > 0 ? explicitSeason : sMeta.seasonNumber);
        final int explicitTmdbId =
                "tmdb".equals(provider)
                        ? parsePositiveInt(binding.optString("id", ""))
                        : binding.optInt("tmdbId", 0);
        if (explicitTmdbId > 0) {
            final String lang = a.mobilePrefs().getString(Prefs.TMDB_LANGUAGE, "zh-CN");
            a.submitPage(
                    () -> {
                        try {
                            if (a.isFinishing()
                                    || ticket != a.generation
                                    || !scope.matchesSession(a.config, a.privateMode)) {
                                return;
                            }
                            EnrichedMeta meta =
                                    fetchEnrichedMetaSync(
                                            a, explicitTmdbId, boundIsTv, targetSeason, lang, null);
                            postStrictDetail(a, ticket, scope, callback, meta);
                        } catch (Exception e) {
                            AppLog.w("TmdbService", "enrichDetailByBindingAsync failed", e);
                            postStrictDetail(a, ticket, scope, callback, null);
                        }
                    });
            return;
        }
        SeasonParser.SeasonMeta boundMeta = SeasonParser.parseSeasonMeta(boundTitle);
        String cleanTitle =
                boundMeta.explicit && !boundMeta.baseTitle.isEmpty()
                        ? boundMeta.baseTitle
                        : EpisodeNameCleaner.cleanSearchTitle(boundTitle);
        if (cleanTitle.isEmpty()) {
            postStrictDetail(a, ticket, scope, callback, null);
            return;
        }
        String prefType = "movie".equals(boundKind) ? "movie" : "tv";
        SmartDetailQuery smart =
                new SmartDetailQuery(cleanTitle, "", prefType, boundYear, targetSeason);
        enrichDetailAsync(a, boundTitle, targetSeason, callback, null, smart, scope);
    }

    private static int parsePositiveInt(String raw) {
        if (raw == null || raw.trim().isEmpty()) return 0;
        try {
            int n = Integer.parseInt(raw.trim());
            return n > 0 ? n : 0;
        } catch (NumberFormatException ignored) {
            return 0;
        }
    }

    static JSONObject fetchDetailSync(MainActivity a, int tmdbId, boolean isTv, String lang) {
        if (!isAllowedForArtwork(a) || tmdbId <= 0) return null;
        String safeLang = (lang == null || lang.trim().isEmpty()) ? "zh-CN" : lang.trim();
        try {
            return getJson(
                    a,
                    (isTv ? "/tv/" : "/movie/")
                            + tmdbId
                            + "?language="
                            + URLEncoder.encode(safeLang, "UTF-8")
                            + "&append_to_response=credits",
                    86400_000L);
        } catch (Exception e) {
            AppLog.w("TmdbService", "fetchDetailSync failed", e);
            return null;
        }
    }

    private static final Pattern GENERIC_EPISODE_TITLE =
            Pattern.compile(
                    "(?i)^(?:第\\s*[一二两三四五六七八九十百零〇0-9]+\\s*[集话期]|Episode\\s*\\d+|EP?\\s*0*\\d+|\\d+)$");

    static boolean isGenericEpisodeTitle(String raw) {
        if (raw == null) return true;
        String s = raw.trim();
        return s.isEmpty()
                || "null".equalsIgnoreCase(s)
                || GENERIC_EPISODE_TITLE.matcher(s).matches();
    }

    static String mergeEpisodeTitleText(String current, String fallback) {
        String cur = current == null ? "" : current.trim();
        String fb = fallback == null ? "" : fallback.trim();
        if (!isGenericEpisodeTitle(cur)) return cur;
        if (!isGenericEpisodeTitle(fb)) return fb;
        return !cur.isEmpty() ? cur : fb;
    }

    private static boolean needsEpisodeBackfill(Map<Integer, EpisodeStill> map) {
        if (map == null || map.isEmpty()) return false;
        for (EpisodeStill ep : map.values()) {
            if (ep == null) continue;
            if (ep.stillUrl == null
                    || ep.stillUrl.trim().isEmpty()
                    || ep.overview == null
                    || ep.overview.trim().isEmpty()
                    || isGenericEpisodeTitle(ep.name)) {
                return true;
            }
        }
        return false;
    }

    private static void mergeBackfillEpisodes(
            MainActivity a, Map<Integer, EpisodeStill> out, JSONArray fallbackEps) {
        if (out == null || fallbackEps == null) return;
        for (int i = 0; i < fallbackEps.length(); i++) {
            JSONObject fbObj = fallbackEps.optJSONObject(i);
            if (fbObj == null) continue;
            int epNum = fbObj.optInt("episode_number", i + 1);
            EpisodeStill cur = out.get(epNum);
            String fbStill = imageUrl(a, Cms.optSafeString(fbObj, "still_path", ""), "w300");
            String fbName = Cms.optSafeString(fbObj, "name", "").trim();
            String fbOverview = Cms.optSafeString(fbObj, "overview", "").trim();
            String fbAirDate = Cms.optSafeString(fbObj, "air_date", "").trim();
            int fbRuntime = fbObj.optInt("runtime", 0);
            if (cur == null) {
                out.put(
                        epNum,
                        new EpisodeStill(epNum, fbName, fbOverview, fbStill, fbAirDate, fbRuntime));
            } else {
                String mergedStill =
                        cur.stillUrl != null && !cur.stillUrl.isEmpty() ? cur.stillUrl : fbStill;
                String mergedName = mergeEpisodeTitleText(cur.name, fbName);
                String mergedOverview =
                        cur.overview != null && !cur.overview.isEmpty() ? cur.overview : fbOverview;
                String mergedAirDate =
                        cur.airDate != null && !cur.airDate.isEmpty() ? cur.airDate : fbAirDate;
                int mergedRuntime = cur.runtimeMinutes > 0 ? cur.runtimeMinutes : fbRuntime;
                out.put(
                        epNum,
                        new EpisodeStill(
                                epNum,
                                mergedName,
                                mergedOverview,
                                mergedStill,
                                mergedAirDate,
                                mergedRuntime));
            }
        }
    }

    static Map<Integer, EpisodeStill> fetchSeasonEpisodesSync(
            MainActivity a, int tmdbId, int targetSeason, String lang) {
        Map<Integer, EpisodeStill> out = new HashMap<>();
        if (!isAllowedForArtwork(a) || tmdbId <= 0) return out;
        String safeLang = (lang == null || lang.trim().isEmpty()) ? "zh-CN" : lang.trim();
        int usedSeason = Math.max(1, targetSeason);
        try {
            JSONObject seasonJson =
                    getJson(
                            a,
                            "/tv/"
                                    + tmdbId
                                    + "/season/"
                                    + usedSeason
                                    + "?language="
                                    + URLEncoder.encode(safeLang, "UTF-8"),
                            86400_000L);
            JSONArray eps = seasonJson == null ? null : seasonJson.optJSONArray("episodes");
            if (eps == null || eps.length() == 0) return out;

            for (int i = 0; i < eps.length(); i++) {
                JSONObject epObj = eps.optJSONObject(i);
                if (epObj == null) continue;
                int epNum = epObj.optInt("episode_number", i + 1);
                String epName = Cms.optSafeString(epObj, "name", "").trim();
                String epOverview = Cms.optSafeString(epObj, "overview", "").trim();
                String stillPath = Cms.optSafeString(epObj, "still_path", "").trim();
                String airDate = Cms.optSafeString(epObj, "air_date", "").trim();
                out.put(
                        epNum,
                        new EpisodeStill(
                                epNum,
                                epName,
                                epOverview,
                                imageUrl(a, stillPath, "w300"),
                                airDate,
                                epObj.optInt("runtime", 0)));
            }
            // Only backfill missing fields (never overwriting non-empty zh-CN text):
            // 1) zh-TW for Chinese works missing Simplified episode overviews/titles;
            // 2) en-US for remaining missing stills, titles, or overviews.
            if (needsEpisodeBackfill(out)
                    && safeLang.toLowerCase(Locale.ROOT).startsWith("zh")
                    && !"zh-TW".equalsIgnoreCase(safeLang)) {
                try {
                    JSONObject twSeason =
                            getJson(
                                    a,
                                    "/tv/" + tmdbId + "/season/" + usedSeason + "?language=zh-TW",
                                    86400_000L);
                    mergeBackfillEpisodes(
                            a, out, twSeason == null ? null : twSeason.optJSONArray("episodes"));
                } catch (Exception ignored) {
                }
            }
            if (needsEpisodeBackfill(out) && !"en-US".equalsIgnoreCase(safeLang)) {
                try {
                    JSONObject enSeason =
                            getJson(
                                    a,
                                    "/tv/" + tmdbId + "/season/" + usedSeason + "?language=en-US",
                                    86400_000L);
                    mergeBackfillEpisodes(
                            a, out, enSeason == null ? null : enSeason.optJSONArray("episodes"));
                } catch (Exception ignored) {
                }
            }
        } catch (Exception ignored) {
        }
        return out;
    }

    private static EnrichedMeta fetchEnrichedMetaSync(
            MainActivity a, int id, boolean isTv, int targetSeason, String lang, JSONObject hit)
            throws Exception {
        String safeLang = (lang == null || lang.trim().isEmpty()) ? "zh-CN" : lang.trim();
        JSONObject detail =
                getJson(
                        a,
                        (isTv ? "/tv/" : "/movie/")
                                + id
                                + "?language="
                                + URLEncoder.encode(safeLang, "UTF-8")
                                + "&append_to_response=credits",
                        86400_000L);
        if (detail != null && detail.optInt("id", id) != id) {
            return null;
        }
        if (detail == null) detail = hit;
        if (detail == null) return null;

        String title =
                detail.optString(
                        isTv ? "name" : "title",
                        hit != null ? hit.optString(isTv ? "name" : "title", "") : "");
        String originalTitle =
                detail.optString(
                        isTv ? "original_name" : "original_title",
                        hit != null
                                ? hit.optString(isTv ? "original_name" : "original_title", "")
                                : "");
        String originalLanguage =
                detail.optString(
                        "original_language",
                        hit != null ? hit.optString("original_language", "") : "");
        List<String> originCountries = extractOriginCountries(detail, hit);
        String overview = detail.optString("overview", "").trim();
        if (overview.isEmpty() && !"en-US".equalsIgnoreCase(safeLang)) {
            try {
                JSONObject enDetail =
                        getJson(
                                a,
                                (isTv ? "/tv/" : "/movie/") + id + "?language=en-US",
                                86400_000L);
                if (enDetail != null) {
                    overview = enDetail.optString("overview", "").trim();
                }
            } catch (Exception ignored) {
            }
        }
        String poster = imageUrl(a, detail.optString("poster_path", ""), "w780");
        String backdrop = imageUrl(a, detail.optString("backdrop_path", ""), "w1280");
        double vote = detail.optDouble("vote_average", 0.0);
        String date = detail.optString(isTv ? "first_air_date" : "release_date", "");
        String year = date.length() >= 4 ? date.substring(0, 4) : "";

        StringBuilder genreSb = new StringBuilder();
        JSONArray genresArr = detail.optJSONArray("genres");
        if (genresArr != null) {
            for (int i = 0; i < Math.min(3, genresArr.length()); i++) {
                String g = genresArr.getJSONObject(i).optString("name", "");
                if (!g.isEmpty()) {
                    if (genreSb.length() > 0) genreSb.append(" · ");
                    genreSb.append(g);
                }
            }
        }

        StringBuilder castSb = new StringBuilder();
        List<CastCredit> structuredCredits = new ArrayList<>();
        java.util.HashSet<String> seenCreditNames = new java.util.HashSet<>();
        JSONObject credits = detail.optJSONObject("credits");
        JSONArray crewArr = credits == null ? null : credits.optJSONArray("crew");
        if (crewArr != null) {
            int dirCount = 0;
            for (int i = 0; i < crewArr.length() && dirCount < 2; i++) {
                JSONObject cr = crewArr.optJSONObject(i);
                if (cr == null) continue;
                String job = cr.optString("job", "");
                if (!"Director".equalsIgnoreCase(job)) continue;
                String nm = cr.optString("name", "").trim();
                if (nm.isEmpty() || !seenCreditNames.add(nm)) continue;
                String prof = imageUrl(a, cr.optString("profile_path", ""), "w500");
                structuredCredits.add(new CastCredit(cr.optInt("id", 0), nm, "导演", prof));
                dirCount++;
            }
        }
        JSONArray castArr = credits == null ? null : credits.optJSONArray("cast");
        if (castArr != null) {
            for (int i = 0; i < Math.min(16, castArr.length()); i++) {
                JSONObject co = castArr.optJSONObject(i);
                if (co == null) continue;
                String c = co.optString("name", "").trim();
                if (c.isEmpty()) continue;
                if (i < 5) {
                    if (castSb.length() > 0) castSb.append(" / ");
                    castSb.append(c);
                }
                if (seenCreditNames.add(c)) {
                    String ch = co.optString("character", "").trim();
                    String prof = imageUrl(a, co.optString("profile_path", ""), "w500");
                    structuredCredits.add(
                            new CastCredit(
                                    co.optInt("id", 0),
                                    c,
                                    ch.isEmpty() ? "主演" : ("饰 " + ch),
                                    prof));
                }
            }
        }

        EnrichedMeta meta =
                new EnrichedMeta(
                        id,
                        isTv,
                        title,
                        originalTitle,
                        originalLanguage,
                        originCountries,
                        overview,
                        poster,
                        backdrop,
                        vote,
                        year,
                        genreSb.toString(),
                        castSb.toString());
        meta.castCredits.addAll(structuredCredits);
        if (isTv) {
            meta.episodes.putAll(fetchSeasonEpisodesSync(a, id, targetSeason, safeLang));
        }
        return meta;
    }

    private static JSONObject searchSmartHitSync(
            MainActivity a, SmartDetailQuery smart, String lang) throws Exception {
        if (smart == null || smart.title.isEmpty()) return null;
        String safeLang = (lang == null || lang.trim().isEmpty()) ? "zh-CN" : lang.trim();
        String endpoint =
                "tv".equals(smart.preferredType)
                        ? "/search/tv"
                        : ("movie".equals(smart.preferredType) ? "/search/movie" : "/search/multi");
        String forcedType =
                "tv".equals(smart.preferredType)
                        ? "tv"
                        : ("movie".equals(smart.preferredType) ? "movie" : "");
        String path =
                endpoint
                        + "?language="
                        + URLEncoder.encode(safeLang, "UTF-8")
                        + "&include_adult=false&query="
                        + URLEncoder.encode(smart.title, "UTF-8");
        JSONObject json = getJson(a, path, 86400_000L);
        JSONArray results = json == null ? null : json.optJSONArray("results");
        JSONObject hit = pickSmartDetailHit(smart, results, forcedType);
        if (hit != null) {
            if (!hit.has("media_type") && !forcedType.isEmpty()) {
                hit.put("media_type", forcedType);
            }
            return hit;
        }
        if (!smart.fallbackTitle.isEmpty() && !smart.fallbackTitle.equals(smart.title)) {
            String fbPath =
                    endpoint
                            + "?language="
                            + URLEncoder.encode(safeLang, "UTF-8")
                            + "&include_adult=false&query="
                            + URLEncoder.encode(smart.fallbackTitle, "UTF-8");
            JSONObject fbJson = getJson(a, fbPath, 86400_000L);
            JSONArray fbResults = fbJson == null ? null : fbJson.optJSONArray("results");
            hit = pickSmartDetailHit(smart, fbResults, forcedType);
            if (hit != null) {
                if (!hit.has("media_type") && !forcedType.isEmpty()) {
                    hit.put("media_type", forcedType);
                }
                return hit;
            }
        }
        if (!"/search/multi".equals(endpoint)) {
            String multiPath =
                    "/search/multi?language="
                            + URLEncoder.encode(safeLang, "UTF-8")
                            + "&include_adult=false&query="
                            + URLEncoder.encode(smart.title, "UTF-8");
            JSONObject multiJson = getJson(a, multiPath, 86400_000L);
            JSONArray multiResults = multiJson == null ? null : multiJson.optJSONArray("results");
            hit = pickSmartDetailHit(smart, multiResults, "");
            if (hit != null) return hit;
            if (!smart.preferredType.isEmpty()
                    && smart.season <= 1
                    && multiResults != null
                    && multiResults.length() > 0) {
                // Allow exact title + year + animation-genre cross-type bind when CMS mislabels
                // an anime special / OVA movie under "动漫" (tv) or a mini-series under "电影".
                SmartDetailQuery anyTypeQuery =
                        new SmartDetailQuery(
                                smart.title,
                                smart.fallbackTitle,
                                "",
                                smart.year,
                                smart.season,
                                smart.preferAnime,
                                smart.preferLiveAction);
                hit = pickSmartDetailHit(anyTypeQuery, multiResults, "");
                if (hit != null) return hit;
            }
        }
        return null;
    }

    private static void postStrictDetail(
            MainActivity a,
            int ticket,
            TvSearchContext scope,
            Callback<EnrichedMeta> callback,
            EnrichedMeta meta) {
        a.ui.post(
                () -> {
                    if (!a.isFinishing()
                            && !a.isDestroyed()
                            && ticket == a.generation
                            && scope.matches(a.config, a.privateMode, a.engineEpoch)) {
                        callback.onResult(meta);
                    }
                });
    }

    static void enrichDetailAsync(
            final MainActivity a,
            final String rawTitle,
            final int seasonNumber,
            final Callback<EnrichedMeta> callback) {
        enrichDetailAsync(a, rawTitle, seasonNumber, callback, null, null, null);
    }

    private static void enrichDetailAsync(
            final MainActivity a,
            final String rawTitle,
            final int seasonNumber,
            final Callback<EnrichedMeta> callback,
            final StrictDetailQuery strict,
            final SmartDetailQuery smart,
            final TvSearchContext scope) {
        if (a == null
                || a.privateMode
                || !isConfigured(a)
                || rawTitle == null
                || callback == null) {
            return;
        }
        final int ticket = a.generation;
        final SeasonParser.SeasonMeta sMeta = SeasonParser.parseSeasonMeta(rawTitle);
        final String query =
                strict != null
                        ? strict.title
                        : (smart != null && !smart.title.isEmpty()
                                ? smart.title
                                : EpisodeNameCleaner.cleanSearchTitle(sMeta.baseTitle));
        if (query.isEmpty()) return;
        int parsedSafeSeason =
                (sMeta.explicit && sMeta.seasonNumber >= 1 && sMeta.seasonNumber <= 99)
                        ? sMeta.seasonNumber
                        : 1;
        final int targetSeason = Math.max(1, seasonNumber > 0 ? seasonNumber : parsedSafeSeason);
        final String lang = a.mobilePrefs().getString(Prefs.TMDB_LANGUAGE, "zh-CN");
        final String wantYear = extractDelimitedReleaseYear(rawTitle);
        final String wantType = (seasonNumber > 1 || parsedSafeSeason > 1) ? "tv" : "";

        a.submitPage(
                () -> {
                    try {
                        String searchPath =
                                "/search/multi?language="
                                        + URLEncoder.encode(lang, "UTF-8")
                                        + "&query="
                                        + URLEncoder.encode(query, "UTF-8");
                        JSONObject hit = null;
                        if (strict != null) {
                            hit =
                                    pickStrictDetailHit(
                                            strict,
                                            fetchStrictSearch(
                                                    page -> {
                                                        if (a.isFinishing()
                                                                || ticket != a.generation
                                                                || (scope != null
                                                                        && !scope.matchesSession(
                                                                                a.config,
                                                                                a.privateMode)))
                                                            return null;
                                                        return getJson(
                                                                a,
                                                                searchPath + "&page=" + page,
                                                                86400_000L);
                                                    }));
                        }
                        if (hit == null && smart != null) {
                            if (a.isFinishing()
                                    || ticket != a.generation
                                    || (scope != null
                                            && !scope.matchesSession(a.config, a.privateMode))) {
                                return;
                            }
                            hit = searchSmartHitSync(a, smart, lang);
                        }
                        if (hit == null && strict == null && smart == null) {
                            JSONObject searchJson = getJson(a, searchPath, 86400_000L);
                            JSONArray results =
                                    searchJson == null ? null : searchJson.optJSONArray("results");
                            if (results == null || results.length() == 0) return;
                            int bestScore = Integer.MIN_VALUE;
                            for (int i = 0; i < results.length(); i++) {
                                JSONObject item = results.optJSONObject(i);
                                if (item == null) continue;
                                String mediaType = item.optString("media_type", "");
                                if (!"movie".equals(mediaType) && !"tv".equals(mediaType)) continue;
                                boolean itemIsTv = "tv".equals(mediaType);
                                String candTitle = item.optString(itemIsTv ? "name" : "title", "");
                                String candOrig =
                                        item.optString(
                                                itemIsTv ? "original_name" : "original_title", "");
                                String candDate =
                                        item.optString(
                                                itemIsTv ? "first_air_date" : "release_date", "");
                                String candYear =
                                        MobileClearLogoAudit.extractFourDigitYear(candDate);
                                int score =
                                        MobileClearLogoAudit.scoreTmdbWorkMatch(
                                                query, wantYear, wantType, candTitle, candOrig,
                                                candYear, mediaType);
                                if (score >= 45 && score > bestScore) {
                                    bestScore = score;
                                    hit = item;
                                }
                            }
                        }
                        if (hit == null) {
                            if (scope != null) {
                                postStrictDetail(a, ticket, scope, callback, null);
                            }
                            return;
                        }
                        if (scope != null && !scope.matchesSession(a.config, a.privateMode)) return;

                        boolean isTv = "tv".equals(hit.optString("media_type", "tv"));
                        int id = hit.optInt("id", 0);
                        if (id <= 0) {
                            if (scope != null) {
                                postStrictDetail(a, ticket, scope, callback, null);
                            }
                            return;
                        }
                        final EnrichedMeta meta =
                                fetchEnrichedMetaSync(a, id, isTv, targetSeason, lang, hit);
                        if (scope != null) {
                            postStrictDetail(a, ticket, scope, callback, meta);
                            return;
                        }
                        if (meta == null) return;
                        a.ui.post(
                                () -> {
                                    if (!a.isFinishing() && ticket == a.generation) {
                                        callback.onResult(meta);
                                    }
                                });
                    } catch (Exception e) {
                        if (scope != null) {
                            postStrictDetail(a, ticket, scope, callback, null);
                        } else {
                            AppLog.w("TmdbService", "enrichDetailAsync failed", e);
                        }
                    }
                });
    }

    /**
     * Parses TheIntroDB v4 (array-based {@code intro[]}/{@code credits[]} in milliseconds) and
     * legacy v1/v2 single-object responses into normalized millisecond {@link TimeRange} lists.
     *
     * <ul>
     *   <li>{@code intro[]}: {@code start_ms == null} defaults to {@code 0}; {@code end_ms == null}
     *       or {@code end_ms <= start_ms} is skipped (unskippable).
     *   <li>{@code credits[]}: {@code start_ms == null} or {@code <= 0} is skipped; {@code end_ms
     *       == null} means until EOF ({@code -1L}).
     * </ul>
     */
    static IntroTimestamps parseIntroDbResponse(String raw) {
        if (raw == null || raw.trim().isEmpty()) return null;
        try {
            JSONObject obj = new JSONObject(raw);
            String kind = obj.optString("kind", "").trim();
            if (!kind.isEmpty() && !"media".equalsIgnoreCase(kind)) {
                return null;
            }
            List<TimeRange> intros = new ArrayList<>();
            List<TimeRange> credits = new ArrayList<>();

            // Official v4 arrays: intro[], credits[]
            parseRanges(obj.optJSONArray("intro"), true, intros);
            if (intros.isEmpty()) {
                parseSingleRange(obj.optJSONObject("intro"), true, intros);
            }
            parseRanges(obj.optJSONArray("credits"), false, credits);
            if (credits.isEmpty()) {
                parseRanges(obj.optJSONArray("outro"), false, credits);
            }
            if (credits.isEmpty()) {
                parseSingleRange(obj.optJSONObject("credits"), false, credits);
            }
            if (credits.isEmpty()) {
                parseSingleRange(obj.optJSONObject("outro"), false, credits);
            }

            if (intros.isEmpty() && credits.isEmpty()) {
                return null;
            }
            return new IntroTimestamps(intros, credits);
        } catch (Exception ignored) {
            return null;
        }
    }

    private static void parseRanges(JSONArray arr, boolean isIntro, List<TimeRange> dest) {
        if (arr == null) return;
        for (int i = 0; i < arr.length(); i++) {
            parseSingleRange(arr.optJSONObject(i), isIntro, dest);
        }
    }

    private static void parseSingleRange(JSONObject item, boolean isIntro, List<TimeRange> dest) {
        if (item == null) return;
        long startMs = readTimestampMs(item, "start_ms", "start");
        long endMs = readTimestampMs(item, "end_ms", "end");
        if (isIntro) {
            long effStart = startMs < 0L ? 0L : startMs;
            if (endMs <= effStart) {
                return;
            }
            dest.add(new TimeRange(effStart, endMs));
        } else {
            if (startMs <= 0L) {
                return;
            }
            long effEnd = endMs < 0L ? -1L : endMs;
            if (effEnd >= 0L && effEnd <= startMs) {
                return;
            }
            dest.add(new TimeRange(startMs, effEnd));
        }
    }

    private static long readTimestampMs(JSONObject obj, String msKey, String secKey) {
        if (obj.has(msKey) && !obj.isNull(msKey)) {
            long v = obj.optLong(msKey, -1L);
            return v >= 0L ? v : -1L;
        }
        if (obj.has(secKey) && !obj.isNull(secKey)) {
            double sec = obj.optDouble(secKey, -1.0);
            if (!Double.isNaN(sec) && !Double.isInfinite(sec) && sec >= 0.0) {
                return Math.round(sec * 1000.0);
            }
        }
        return -1L;
    }

    /** Queries TheIntroDB v4 for community intro/credits timestamps using a matched TMDB ID. */
    static void lookupIntroDbAsync(
            final MainActivity a,
            final int tmdbId,
            final boolean isTv,
            final int season,
            final int episode,
            final Callback<IntroTimestamps> callback) {
        if (a == null
                || a.isTvDevice()
                || tmdbId <= 0
                || callback == null
                || !a.mobilePrefs().getBoolean(Prefs.THEINTRODB_AUTO_SKIP, true)) {
            return;
        }
        final int ticket = a.generation;
        a.worker.execute(
                () -> {
                    try {
                        String query =
                                "?tmdb_id="
                                        + tmdbId
                                        + (isTv
                                                ? ("&season="
                                                        + Math.max(1, season)
                                                        + "&episode="
                                                        + Math.max(1, episode))
                                                : "");
                        String v4Url = "https://api.theintrodb.org/v4/media" + query;
                        String cacheKey = "introdb_v4_" + sha256(v4Url);
                        String raw = readCache(a, cacheKey, 7L * 86400_000L);
                        if (raw == null) {
                            try {
                                raw = httpGet(v4Url, Collections.emptyMap());
                            } catch (Exception v4Err) {
                                // Fallback to frozen legacy v2 wrapper if v4 endpoint rejects query
                                try {
                                    raw =
                                            httpGet(
                                                    "https://api.theintrodb.org/v2/media" + query,
                                                    Collections.emptyMap());
                                } catch (Exception ignored) {
                                    raw = null;
                                }
                            }
                            if (raw != null && !raw.isEmpty()) writeCache(a, cacheKey, raw);
                        }
                        final IntroTimestamps ts = parseIntroDbResponse(raw);
                        if (ts != null && !ts.isEmpty()) {
                            a.ui.post(
                                    () -> {
                                        if (!a.isFinishing()
                                                && !a.isDestroyed()
                                                && ticket == a.generation) {
                                            callback.onResult(ts);
                                        }
                                    });
                        }
                    } catch (Exception ignored) {
                    }
                });
    }

    private static volatile okhttp3.OkHttpClient tmdbOkClient;
    private static volatile okhttp3.OkHttpClient tmdbSystemOkClient;
    private static volatile okhttp3.OkHttpClient tmdbDohOnlyOkClient;
    private static volatile int consecutiveDirectTmdbFails = 0;
    private static volatile long directTmdbCooldownUntilMs = 0L;
    private static volatile int consecutivePublicWebFails = 0;
    private static volatile long publicWebCooldownUntilMs = 0L;
    private static final long DIRECT_TMDB_COOLDOWN_MS = 45_000L;

    static boolean isDirectTransportCoolingDown(MainActivity a) {
        if (a != null && !getApiProxy(a).isEmpty()) return false;
        return System.currentTimeMillis() < directTmdbCooldownUntilMs;
    }

    /**
     * Tracks {@code www.themoviedb.org} public-gallery transport health independently from {@code
     * api.themoviedb.org} so API DNS poisoning on Mainland 5G never blocks reachable public web
     * ClearLogo / textless-poster fetches.
     */
    static boolean isPublicWebCoolingDown() {
        return System.currentTimeMillis() < publicWebCooldownUntilMs;
    }

    static void resetDirectTransportCooldown() {
        consecutiveDirectTmdbFails = 0;
        directTmdbCooldownUntilMs = 0L;
        consecutivePublicWebFails = 0;
        publicWebCooldownUntilMs = 0L;
    }

    private static void recordDirectTransportSuccess() {
        consecutiveDirectTmdbFails = 0;
        directTmdbCooldownUntilMs = 0L;
    }

    private static void recordDirectTransportFailure() {
        int fails = ++consecutiveDirectTmdbFails;
        if (fails >= 2) {
            directTmdbCooldownUntilMs = System.currentTimeMillis() + DIRECT_TMDB_COOLDOWN_MS;
        }
    }

    private static void recordPublicWebSuccess() {
        consecutivePublicWebFails = 0;
        publicWebCooldownUntilMs = 0L;
    }

    private static void recordPublicWebFailure() {
        int fails = ++consecutivePublicWebFails;
        if (fails >= 2) {
            publicWebCooldownUntilMs = System.currentTimeMillis() + DIRECT_TMDB_COOLDOWN_MS;
        }
    }

    private static final Map<String, String> ISO_COUNTRY_ZH = buildIsoCountryZhMap();

    private static Map<String, String> buildIsoCountryZhMap() {
        Map<String, String> m = new HashMap<>();
        m.put("CN", "中国大陆");
        m.put("HK", "中国香港");
        m.put("TW", "中国台湾");
        m.put("MO", "中国澳门");
        m.put("US", "美国");
        m.put("GB", "英国");
        m.put("UK", "英国");
        m.put("JP", "日本");
        m.put("KR", "韩国");
        m.put("KP", "朝鲜");
        m.put("FR", "法国");
        m.put("DE", "德国");
        m.put("IT", "意大利");
        m.put("ES", "西班牙");
        m.put("CA", "加拿大");
        m.put("AU", "澳大利亚");
        m.put("NZ", "新西兰");
        m.put("IN", "印度");
        m.put("TH", "泰国");
        m.put("RU", "俄罗斯");
        m.put("SU", "苏联");
        m.put("SE", "瑞典");
        m.put("DK", "丹麦");
        m.put("NO", "挪威");
        m.put("FI", "芬兰");
        m.put("NL", "荷兰");
        m.put("BE", "比利时");
        m.put("CH", "瑞士");
        m.put("AT", "奥地利");
        m.put("IE", "爱尔兰");
        m.put("PL", "波兰");
        m.put("CZ", "捷克");
        m.put("MX", "墨西哥");
        m.put("BR", "巴西");
        m.put("AR", "阿根廷");
        m.put("CO", "哥伦比亚");
        m.put("CL", "智利");
        m.put("SG", "新加坡");
        m.put("MY", "马来西亚");
        m.put("ID", "印度尼西亚");
        m.put("PH", "菲律宾");
        m.put("VN", "越南");
        m.put("TR", "土耳其");
        m.put("IR", "伊朗");
        m.put("IL", "以色列");
        m.put("ZA", "南非");
        m.put("EG", "埃及");
        m.put("UA", "乌克兰");
        m.put("PT", "葡萄牙");
        m.put("GR", "希腊");
        m.put("HU", "匈牙利");
        m.put("RO", "罗马尼亚");
        m.put("IS", "冰岛");
        m.put("SA", "沙特阿拉伯");
        m.put("AE", "阿联酋");
        m.put("NG", "尼日利亚");
        return Collections.unmodifiableMap(m);
    }

    /** Localizes a TMDB ISO 3166-1 alpha-2 country code (e.g. {@code "US"} -&gt; {@code "美国"}). */
    static String localizeCountryCode(String rawCode) {
        if (rawCode == null) return "";
        String clean = rawCode.trim();
        if (clean.isEmpty() || "null".equalsIgnoreCase(clean)) return "";
        String upper = clean.toUpperCase(Locale.ROOT);
        String mapped = ISO_COUNTRY_ZH.get(upper);
        if (mapped != null) return mapped;
        if (upper.length() == 2
                && upper.charAt(0) >= 'A'
                && upper.charAt(0) <= 'Z'
                && upper.charAt(1) >= 'A'
                && upper.charAt(1) <= 'Z') {
            String display = new Locale("", upper).getDisplayCountry(Locale.SIMPLIFIED_CHINESE);
            if (display != null && !display.trim().isEmpty() && !display.equalsIgnoreCase(upper)) {
                return display.trim();
            }
        }
        return clean;
    }

    /** Joins localized country/region names from ISO codes or comma-separated country tokens. */
    static String localizeOriginCountries(List<String> codes, int maxCount) {
        if (codes == null || codes.isEmpty()) return "";
        int limit = Math.max(1, maxCount);
        Set<String> seen = new LinkedHashSet<>();
        StringBuilder sb = new StringBuilder();
        for (String code : codes) {
            String loc = localizeCountryCode(code);
            if (loc.isEmpty() || !seen.add(loc)) continue;
            if (sb.length() > 0) sb.append(" / ");
            sb.append(loc);
            if (seen.size() >= limit) break;
        }
        return sb.toString();
    }

    static String localizeOriginCountryCsv(String csv, int maxCount) {
        if (csv == null || csv.trim().isEmpty()) return "";
        String[] parts = csv.split("[,/，、;；]+");
        List<String> list = new ArrayList<>(parts.length);
        for (String part : parts) {
            if (part != null && !part.trim().isEmpty()) list.add(part.trim());
        }
        return localizeOriginCountries(list, maxCount);
    }

    private static List<String> extractOriginCountries(JSONObject detail, JSONObject fallback) {
        LinkedHashSet<String> out = new LinkedHashSet<>();
        collectCountryCodes(detail, out);
        if (out.isEmpty() && fallback != null && fallback != detail) {
            collectCountryCodes(fallback, out);
        }
        return out.isEmpty() ? Collections.<String>emptyList() : new ArrayList<>(out);
    }

    private static void collectCountryCodes(JSONObject obj, Set<String> dest) {
        if (obj == null) return;
        JSONArray origin = obj.optJSONArray("origin_country");
        if (origin != null) {
            for (int i = 0; i < origin.length(); i++) {
                String c = origin.optString(i, "").trim().toUpperCase(Locale.ROOT);
                if (!c.isEmpty() && !"NULL".equals(c)) dest.add(c);
            }
        }
        if (dest.isEmpty()) {
            JSONArray prod = obj.optJSONArray("production_countries");
            if (prod != null) {
                for (int i = 0; i < prod.length(); i++) {
                    JSONObject item = prod.optJSONObject(i);
                    if (item == null) continue;
                    String iso = item.optString("iso_3166_1", "").trim().toUpperCase(Locale.ROOT);
                    if (!iso.isEmpty() && !"NULL".equals(iso)) dest.add(iso);
                }
            }
        }
    }

    static boolean shouldUseDohForHost(String host) {
        if (host == null || host.isEmpty()) return false;
        String lower = host.toLowerCase(Locale.ROOT);
        return lower.equals("api.themoviedb.org")
                || lower.equals("image.tmdb.org")
                || lower.endsWith(".themoviedb.org")
                || lower.endsWith(".tmdb.org");
    }

    /**
     * Detects RFC 2544 benchmark range {@code 198.18.0.0/15} used by Clash / Mihomo / Sing-box /
     * Surge TUN Fake-IP VPN tunnels. When system DNS returns a Fake-IP, bypassing system DNS via
     * external DoH breaks VPN routing; keeping the Fake-IP lets the VPN tunnel TMDB cleanly.
     */
    static boolean isLikelyFakeIpAddress(InetAddress addr) {
        if (addr == null) return false;
        byte[] b = addr.getAddress();
        if (b != null && b.length == 4) {
            int b0 = b[0] & 0xFF;
            int b1 = b[1] & 0xFF;
            return b0 == 198 && (b1 == 18 || b1 == 19);
        }
        return false;
    }

    /** Detects common DNS-poisoned sinkhole IPs returned for TMDB domains on direct networks. */
    static boolean isLikelyPoisonedTmdbIp(InetAddress addr) {
        return Cms.isKnownSinkholeIp(addr);
    }

    static boolean containsFakeIp(List<InetAddress> addrs) {
        if (addrs == null) return false;
        for (InetAddress ip : addrs) {
            if (isLikelyFakeIpAddress(ip)) return true;
        }
        return false;
    }

    static List<InetAddress> filterCleanTmdbAddresses(List<InetAddress> raw) {
        if (raw == null || raw.isEmpty()) return Collections.emptyList();
        List<InetAddress> clean = new ArrayList<>(raw.size());
        for (InetAddress ip : raw) {
            if (ip != null && (isLikelyFakeIpAddress(ip) || !isLikelyPoisonedTmdbIp(ip))) {
                clean.add(ip);
            }
        }
        return clean;
    }

    private static boolean isHttpClientErrorMessage(String msg) {
        if (msg == null) return false;
        return msg.contains("HTTP 401")
                || msg.contains("HTTP 403")
                || msg.contains("HTTP 404")
                || msg.contains("HTTP 410");
    }

    private static okhttp3.OkHttpClient buildTmdbClientWithDns(okhttp3.Dns dns) {
        Cms.ensureApi23RootTrust();
        okhttp3.OkHttpClient.Builder b =
                new okhttp3.OkHttpClient.Builder()
                        .dns(dns)
                        .connectTimeout(3500, TimeUnit.MILLISECONDS)
                        .readTimeout(10000, TimeUnit.MILLISECONDS)
                        .writeTimeout(6000, TimeUnit.MILLISECONDS)
                        .followRedirects(true)
                        .followSslRedirects(true)
                        .retryOnConnectionFailure(true)
                        .connectionPool(new okhttp3.ConnectionPool(6, 3, TimeUnit.MINUTES));
        int sdk = 0;
        try {
            sdk = Class.forName("android.os.Build$VERSION").getField("SDK_INT").getInt(null);
        } catch (Throwable ignored) {
        }
        if (sdk >= 14 && sdk < 24) {
            try {
                SSLSocketFactory compat = Cms.buildCompositeIsrgSocketFactory();
                if (compat != null) {
                    TrustManagerFactory tmf =
                            TrustManagerFactory.getInstance(
                                    TrustManagerFactory.getDefaultAlgorithm());
                    tmf.init((java.security.KeyStore) null);
                    for (TrustManager tm : tmf.getTrustManagers()) {
                        if (tm instanceof X509TrustManager) {
                            b.sslSocketFactory(compat, (X509TrustManager) tm);
                            break;
                        }
                    }
                }
            } catch (Throwable ignored) {
            }
        }
        return b.build();
    }

    /**
     * Smart Dual-Stack TMDB OkHttp client:
     * <ol>
     *   <li>If {@link okhttp3.Dns#SYSTEM} returns a VPN Fake-IP ({@code 198.18.0.0/15}), honors it
     *       immediately so TUN proxies intercept TMDB traffic natively.
     *   <li>Otherwise on direct networks, resolves via Global DoH filtered against poisoned
     *       sinkhole IPs, falling back cleanly to filtered System DNS.
     * </ol>
     */
    private static okhttp3.OkHttpClient getTmdbOkHttpClient() {
        okhttp3.OkHttpClient existing = tmdbOkClient;
        if (existing != null) return existing;
        synchronized (TmdbService.class) {
            if (tmdbOkClient != null) return tmdbOkClient;
            okhttp3.Dns smartDns =
                    hostname -> {
                        if (!shouldUseDohForHost(hostname)) {
                            return okhttp3.Dns.SYSTEM.lookup(hostname);
                        }
                        List<InetAddress> sysAddrs = null;
                        try {
                            sysAddrs = okhttp3.Dns.SYSTEM.lookup(hostname);
                            if (containsFakeIp(sysAddrs)) {
                                return sysAddrs;
                            }
                        } catch (Throwable ignored) {
                        }
                        List<InetAddress> rawDoh = Cms.resolveViaGlobalDoh(hostname);
                        List<InetAddress> doh = filterCleanTmdbAddresses(rawDoh);
                        if (!doh.isEmpty()) {
                            return doh;
                        }
                        List<InetAddress> cleanSys = filterCleanTmdbAddresses(sysAddrs);
                        if (!cleanSys.isEmpty()) {
                            return cleanSys;
                        }
                        // Every IP returned by both DoH and System DNS is a proven GFW sinkhole
                        // (e.g. 157.240.x.x / 179.60.193.x / 174.37.54.20 for api.themoviedb.org
                        // on strict Mainland 5G without VPN). Fail fast instead of hanging 3.5s on
                        // dead sinkhole handshakes so www.themoviedb.org public gallery runs
                        // immediately.
                        if ((rawDoh != null && !rawDoh.isEmpty())
                                || (sysAddrs != null && !sysAddrs.isEmpty())) {
                            throw new java.net.UnknownHostException(
                                    "All resolved IPs for " + hostname + " are sinkhole-poisoned");
                        }
                        return okhttp3.Dns.SYSTEM.lookup(hostname);
                    };
            tmdbOkClient = buildTmdbClientWithDns(smartDns);
            return tmdbOkClient;
        }
    }

    private static okhttp3.OkHttpClient getTmdbSystemOkHttpClient() {
        okhttp3.OkHttpClient existing = tmdbSystemOkClient;
        if (existing != null) return existing;
        synchronized (TmdbService.class) {
            if (tmdbSystemOkClient != null) return tmdbSystemOkClient;
            tmdbSystemOkClient = buildTmdbClientWithDns(okhttp3.Dns.SYSTEM);
            return tmdbSystemOkClient;
        }
    }

    private static okhttp3.OkHttpClient getTmdbDohOnlyOkHttpClient() {
        okhttp3.OkHttpClient existing = tmdbDohOnlyOkClient;
        if (existing != null) return existing;
        synchronized (TmdbService.class) {
            if (tmdbDohOnlyOkClient != null) return tmdbDohOnlyOkClient;
            okhttp3.Dns dohOnly =
                    hostname -> {
                        if (shouldUseDohForHost(hostname)) {
                            List<InetAddress> doh =
                                    filterCleanTmdbAddresses(Cms.resolveViaGlobalDoh(hostname));
                            if (!doh.isEmpty()) return doh;
                        }
                        return okhttp3.Dns.SYSTEM.lookup(hostname);
                    };
            tmdbDohOnlyOkClient = buildTmdbClientWithDns(dohOnly);
            return tmdbDohOnlyOkClient;
        }
    }

    private static String executeTmdbOkHttpGet(
            okhttp3.OkHttpClient client, URL u, Map<String, String> headers) throws Exception {
        okhttp3.Request.Builder rb =
                new okhttp3.Request.Builder()
                        .url(u)
                        .header("Accept", "application/json")
                        .header("User-Agent", Cms.USER_AGENT);
        if (headers != null) {
            for (Map.Entry<String, String> e : headers.entrySet()) {
                if (e.getKey() != null && e.getValue() != null) {
                    rb.header(e.getKey(), e.getValue());
                }
            }
        }
        okhttp3.Call call = client.newCall(rb.build());
        Runnable cancelHook = call::cancel;
        RequestScope.onCancel(cancelHook);
        try (okhttp3.Response resp = call.execute()) {
            int code = resp.code();
            if (code < 200 || code >= 300) {
                throw new IOException("HTTP " + code);
            }
            okhttp3.ResponseBody rbBody = resp.body();
            if (rbBody == null) return "";
            byte[] bytes = rbBody.bytes();
            if (bytes.length > 1024 * 1024) {
                throw new IOException("Response too large");
            }
            return new String(bytes, StandardCharsets.UTF_8);
        } finally {
            RequestScope.offCancel(cancelHook);
        }
    }

    private static JSONObject getJson(MainActivity a, String pathAndQuery, long maxAgeMs)
            throws Exception {
        SharedPreferences secrets = a.secretsPrefs();
        String apiKey = secrets.getString(Prefs.SECRET_TMDB_API_KEY, "").trim();
        if (apiKey.isEmpty()) return null;

        String cacheKey = "tmdb_" + sha256(pathAndQuery);
        if (!a.privateMode) {
            String cached = readCache(a, cacheKey, maxAgeMs);
            if (cached != null) return new JSONObject(cached);
        }

        String base = apiBase(a);
        Map<String, String> headers = new HashMap<>();
        String fullUrl;
        if (apiKey.length() > 64 || apiKey.startsWith("eyJ")) {
            // TMDB v4 Read Access Bearer Token
            fullUrl = base + pathAndQuery;
            headers.put("Authorization", "Bearer " + apiKey);
        } else {
            String sep = pathAndQuery.contains("?") ? "&" : "?";
            fullUrl = base + pathAndQuery + sep + "api_key=" + URLEncoder.encode(apiKey, "UTF-8");
        }
        String body = httpGet(fullUrl, headers);
        if (body == null || body.isEmpty()) return null;
        JSONObject parsed = new JSONObject(body);
        if (!a.privateMode) {
            writeCache(a, cacheKey, body);
        }
        return parsed;
    }

    static String httpGet(String urlStr, Map<String, String> headers) throws Exception {
        URL u = new URL(urlStr);
        if (shouldUseDohForHost(u.getHost())) {
            boolean coolingDown = System.currentTimeMillis() < directTmdbCooldownUntilMs;
            try {
                String res = executeTmdbOkHttpGet(getTmdbOkHttpClient(), u, headers);
                recordDirectTransportSuccess();
                return res;
            } catch (Exception primaryErr) {
                if (isHttpClientErrorMessage(primaryErr.getMessage())) {
                    recordDirectTransportSuccess();
                    throw primaryErr;
                }
                if (coolingDown) {
                    throw primaryErr;
                }
                // Skip retrying System DNS if it returns only known GFW-poisoned sinkhole IPs
                // (no Fake-IP), avoiding an extra 3.5s hang before public-web fallback runs.
                boolean sysHasCleanOrFake = false;
                try {
                    List<InetAddress> sysCheck = okhttp3.Dns.SYSTEM.lookup(u.getHost());
                    sysHasCleanOrFake = !filterCleanTmdbAddresses(sysCheck).isEmpty();
                } catch (Throwable ignored) {
                }
                if (sysHasCleanOrFake) {
                    try {
                        String res = executeTmdbOkHttpGet(getTmdbSystemOkHttpClient(), u, headers);
                        recordDirectTransportSuccess();
                        return res;
                    } catch (Exception secondErr) {
                        if (isHttpClientErrorMessage(secondErr.getMessage())) {
                            recordDirectTransportSuccess();
                            throw secondErr;
                        }
                    }
                }
                recordDirectTransportFailure();
                throw primaryErr;
            }
        }
        Cms.ensureApi23RootTrust();
        HttpURLConnection conn = ProxyAddress.openHttpConnection(u);
        conn.setConnectTimeout(10000);
        conn.setReadTimeout(15000);
        conn.setRequestProperty("Accept", "application/json");
        conn.setRequestProperty("User-Agent", Cms.USER_AGENT);
        if (headers != null) {
            for (Map.Entry<String, String> e : headers.entrySet()) {
                conn.setRequestProperty(e.getKey(), e.getValue());
            }
        }
        RequestScope.attach(conn);
        try {
            int code = conn.getResponseCode();
            if (code < 200 || code >= 300) {
                throw new IOException("HTTP " + code);
            }
            try (InputStream in = conn.getInputStream()) {
                return Cms.read(in, 512 * 1024);
            }
        } finally {
            RequestScope.detach(conn);
            conn.disconnect();
        }
    }

    /**
     * Fetches image bytes with TMDB DoH + API 23 TLS support via OkHttp3, or general HTTP(S)
     * redirect & artwork header support for direct CMS/Emby URLs. Returns {@code null} on
     * definitive HTTP 404/410; throws {@link IOException} on transient network/timeout errors.
     */
    static byte[] fetchImageBytesSync(
            MainActivity a, String rawUrl, int connectMs, int readMs, int maxBytes)
            throws IOException {
        if (rawUrl == null || rawUrl.trim().isEmpty()) return null;
        Cms.ImageRequest source = Cms.imageRequest(rawUrl.trim());
        String resolvedUrl;
        try {
            resolvedUrl = Cms.normalizeHttp(source.url);
        } catch (Exception e) {
            throw new IOException("Invalid image URL", e);
        }
        if (resolvedUrl.startsWith("//")) resolvedUrl = "https:" + resolvedUrl;
        if (a != null) resolvedUrl = rewriteImageUrl(a, resolvedUrl);
        if (a != null && resolvedUrl.startsWith("catpaw://")) {
            try {
                resolvedUrl = new com.pilipala.catpaw.CatPawHost(a).resolve(resolvedUrl);
            } catch (Exception e) {
                throw new IOException("catpaw resolve failed", e);
            }
        }
        if (!Cms.isHttp(resolvedUrl)) return null;

        URL initialUrl = new URL(resolvedUrl);
        if (shouldUseDohForHost(initialUrl.getHost())) {
            okhttp3.OkHttpClient primaryClient =
                    getTmdbOkHttpClient()
                            .newBuilder()
                            .connectTimeout(connectMs, TimeUnit.MILLISECONDS)
                            .readTimeout(readMs, TimeUnit.MILLISECONDS)
                            .build();
            okhttp3.OkHttpClient fallbackClient =
                    getTmdbSystemOkHttpClient()
                            .newBuilder()
                            .connectTimeout(connectMs, TimeUnit.MILLISECONDS)
                            .readTimeout(readMs, TimeUnit.MILLISECONDS)
                            .build();
            okhttp3.OkHttpClient[] clients = {primaryClient, fallbackClient};
            IOException firstErr = null;
            String[] candidateUrls =
                    buildTmdbImageFailoverUrls(resolvedUrl, a != null ? getImageProxy(a) : "");
            for (okhttp3.OkHttpClient client : clients) {
                for (String candUrl : candidateUrls) {
                    okhttp3.Request.Builder rb =
                            new okhttp3.Request.Builder()
                                    .url(candUrl)
                                    .header("Accept", "image/png,image/webp,image/jpeg,*/*;q=0.8")
                                    .header("User-Agent", Cms.USER_AGENT);
                    for (Map.Entry<String, String> h : source.headers.entrySet()) {
                        if (h.getKey() != null && h.getValue() != null) {
                            rb.header(h.getKey(), h.getValue());
                        }
                    }
                    okhttp3.Call call = client.newCall(rb.build());
                    Runnable cancelHook = call::cancel;
                    RequestScope.onCancel(cancelHook);
                    try (okhttp3.Response resp = call.execute()) {
                        int code = resp.code();
                        if (code == 404 || code == 410) return null;
                        if (code < 200 || code >= 300) {
                            firstErr = new IOException("HTTP " + code);
                            continue;
                        }
                        okhttp3.ResponseBody body = resp.body();
                        if (body == null) continue;
                        try (InputStream in = body.byteStream()) {
                            byte[] bytes = readBoundedBytes(in, maxBytes);
                            if (bytes != null) return bytes;
                        }
                    } catch (IOException ioe) {
                        firstErr = ioe;
                    } finally {
                        RequestScope.offCancel(cancelHook);
                    }
                }
            }
            if (firstErr != null) throw firstErr;
            return null;
        }

        Cms.ensureApi23RootTrust();
        String currentUrl = resolvedUrl;
        for (int hop = 0; hop < 4; hop++) {
            HttpURLConnection conn = null;
            try {
                URL u = new URL(currentUrl);
                conn = ProxyAddress.openHttpConnection(u);
                conn.setInstanceFollowRedirects(false);
                conn.setConnectTimeout(connectMs);
                conn.setReadTimeout(readMs);
                conn.setRequestProperty("Accept", "image/png,image/webp,image/jpeg,*/*;q=0.8");
                conn.setRequestProperty("User-Agent", Cms.USER_AGENT);
                for (Map.Entry<String, String> h : source.headers.entrySet()) {
                    if (h.getKey() != null && h.getValue() != null) {
                        conn.setRequestProperty(h.getKey(), h.getValue());
                    }
                }
                String fragment = u.getRef();
                if (a != null && fragment != null && fragment.startsWith("mm-emby=")) {
                    try {
                        MobileEmbyLibrary library =
                                MobileEmbyAccounts.open(
                                        a, "emby://account/" + fragment.substring(8));
                        for (Map.Entry<String, String> h :
                                library.imageHeaders(currentUrl).entrySet()) {
                            conn.setRequestProperty(h.getKey(), h.getValue());
                        }
                    } catch (Throwable ignored) {
                    }
                }
                ImageLoader.applyArtworkHeaders(conn, currentUrl, source.headers);
                String curHost = u.getHost();
                if (curHost != null
                        && curHost.toLowerCase(Locale.ROOT).endsWith(".hdslb.com")
                        && !source.headers.containsKey("Referer")) {
                    conn.setRequestProperty("Referer", "https://www.bilibili.com/");
                }
                RequestScope.attach(conn);
                int code = conn.getResponseCode();
                if (code >= 300 && code < 400 && code != 304) {
                    String loc = conn.getHeaderField("Location");
                    if (loc == null || loc.trim().isEmpty()) return null;
                    currentUrl = new URL(u, loc.trim()).toString();
                    continue;
                }
                if (code == 404 || code == 410) return null;
                if (code < 200 || code >= 300) {
                    throw new IOException("HTTP " + code);
                }
                try (InputStream in = conn.getInputStream()) {
                    return readBoundedBytes(in, maxBytes);
                }
            } finally {
                if (conn != null) {
                    RequestScope.detach(conn);
                    conn.disconnect();
                }
            }
        }
        return null;
    }

    static byte[] fetchImageBytesWithDoh(String urlStr, Map<String, String> headers, int maxBytes) {
        try {
            URL url = new URL(urlStr);
            if (!isOfficialTmdbHost(url.getHost())) return null;
            List<InetAddress> dohIps =
                    Cms.selectDohRaceCandidates(Cms.resolveViaGlobalDoh(url.getHost()), 2);
            for (InetAddress ip : dohIps) {
                HttpURLConnection conn = null;
                try {
                    conn = Cms.openConnectionWithOverride(url, ip, false);
                    conn.setConnectTimeout(4500);
                    conn.setReadTimeout(6000);
                    conn.setRequestProperty("User-Agent", Cms.USER_AGENT);
                    if (headers != null) {
                        for (Map.Entry<String, String> e : headers.entrySet()) {
                            conn.setRequestProperty(e.getKey(), e.getValue());
                        }
                    }
                    RequestScope.attach(conn);
                    if (conn.getResponseCode() != 200) continue;
                    try (InputStream in = conn.getInputStream()) {
                        ByteArrayOutputStream out = new ByteArrayOutputStream();
                        byte[] buf = new byte[8192];
                        int n;
                        while ((n = in.read(buf)) != -1) {
                            RequestScope.checkCurrent();
                            if (out.size() + n > maxBytes) return null;
                            out.write(buf, 0, n);
                        }
                        byte[] bytes = out.toByteArray();
                        if (bytes.length > 128) return bytes;
                    }
                } catch (Throwable ignored) {
                } finally {
                    if (conn != null) {
                        RequestScope.detach(conn);
                        conn.disconnect();
                    }
                }
            }
        } catch (Throwable ignored) {
        }
        return null;
    }

    private static String[] buildTmdbImageFailoverUrls(String resolvedUrl, String customProxy) {
        if (resolvedUrl == null || resolvedUrl.isEmpty()) return new String[0];
        if (customProxy != null && !customProxy.trim().isEmpty()) {
            return new String[] {resolvedUrl};
        }
        String lower = resolvedUrl.toLowerCase(Locale.ROOT);
        if (lower.startsWith("https://media.themoviedb.org/t/p/")) {
            // media.themoviedb.org/t/p/* 301-redirects to image.tmdb.org/t/p/*; dial
            // image.tmdb.org directly first (saves a TLS + HTTP round-trip) with media mirror
            // failover.
            return new String[] {
                "https://image.tmdb.org"
                        + resolvedUrl.substring("https://media.themoviedb.org".length()),
                resolvedUrl
            };
        }
        if (lower.startsWith("https://image.tmdb.org/t/p/")) {
            return new String[] {
                resolvedUrl,
                "https://media.themoviedb.org"
                        + resolvedUrl.substring("https://image.tmdb.org".length())
            };
        }
        return new String[] {resolvedUrl};
    }

    private static byte[] readBoundedBytes(InputStream in, int maxBytes) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] buf = new byte[8192];
        int n;
        while ((n = in.read(buf)) != -1) {
            RequestScope.checkCurrent();
            if (out.size() + n > maxBytes) {
                throw new IOException("Image exceeds max size");
            }
            out.write(buf, 0, n);
        }
        byte[] data = out.toByteArray();
        return data.length > 0 ? data : null;
    }

    private static File cacheDir(MainActivity a) {
        File d = new File(a.getCacheDir(), "tmdb_cache_v1");
        if (!d.exists()) d.mkdirs();
        return d;
    }

    private static String readCache(MainActivity a, String key, long maxAgeMs) {
        File f = new File(cacheDir(a), key + ".json");
        if (!f.exists() || System.currentTimeMillis() - f.lastModified() > maxAgeMs) return null;
        try (InputStream in = new FileInputStream(f)) {
            return Cms.read(in, 512 * 1024);
        } catch (Exception ignored) {
            return null;
        }
    }

    private static void writeCache(MainActivity a, String key, String data) {
        if (a == null || a.privateMode || data == null) return;
        File dir = cacheDir(a);
        File target = new File(dir, key + ".json");
        File tmp = new File(dir, key + "." + Thread.currentThread().getId() + ".tmp");
        try (OutputStream out = new FileOutputStream(tmp)) {
            out.write(data.getBytes(StandardCharsets.UTF_8));
            out.flush();
        } catch (Exception ignored) {
            try {
                tmp.delete();
            } catch (Throwable ignored2) {
            }
            return;
        }
        if (!tmp.renameTo(target)) {
            try (OutputStream out = new FileOutputStream(target)) {
                out.write(data.getBytes(StandardCharsets.UTF_8));
            } catch (Exception ignored) {
            } finally {
                try {
                    tmp.delete();
                } catch (Throwable ignored2) {
                }
            }
        }
    }

    static long cacheBytes(MainActivity a) {
        File d = new File(a.getCacheDir(), "tmdb_cache_v1");
        File[] files = d.listFiles();
        long sum = 0;
        if (files != null) for (File f : files) sum += f.length();
        return sum;
    }

    static void clearCache(MainActivity a) {
        if (a == null) return;
        File d = new File(a.getCacheDir(), "tmdb_cache_v1");
        File[] files = d.listFiles();
        if (files != null) for (File f : files) f.delete();
    }

    /**
     * Unified artwork cache invalidation invoked whenever the user saves/removes their TMDB API
     * key or reverse-proxy mirrors in Settings: purges stale pre-key Douban/CMS fallback posters,
     * ClearLogo negative caches, and bumps Home's revision so returning to Home immediately loads
     * HD textless TMDB posters and official ClearLogos.
     */
    static void invalidateAllArtworkCaches(MainActivity a) {
        resetDirectTransportCooldown();
        clearCache(a);
        MobileHeroArtworkResolver.clearAllCaches();
        MobileClearLogoResolver.clearAllCaches();
        MobileClearLogoResolver.clearDiskCache(a);
        ImageLoader.clearHeroArtworkCaches(a);
        MobileHomeSections.bumpRevision();
    }

    private static String sha256(String s) {
        try {
            byte[] d = MessageDigest.getInstance("SHA-256").digest(s.getBytes("UTF-8"));
            StringBuilder sb = new StringBuilder(32);
            for (int i = 0; i < 16; i++) {
                sb.append(String.format(Locale.US, "%02x", d[i] & 0xff));
            }
            return sb.toString();
        } catch (Exception e) {
            return Integer.toHexString(s.hashCode());
        }
    }
}
