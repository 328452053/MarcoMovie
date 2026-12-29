package com.pilipala.marcomovie;

import android.content.ComponentCallbacks2;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Transparent PNG ClearLogo resolver for Android Mobile / Tablet hero & detail stages.
 *
 * <p>Provides:
 * <ul>
 *   <li>0ms synchronous RAM LRU lookup ({@link #peekMemory(LogoRequest)}, 6 MB byte-bounded,
 *       privacy-scope isolated).
 *   <li>Atomic 14-day local disk cache ({@code <cacheDir>/mobile_clearlogo_v2/}) skipped strictly
 *       in privacy mode.
 *   <li>SingleFlight deduplication, 5-minute negative cache (never poisoned on transient network
 *       errors or offline state), and bound-TMDB-ID / strict identity + language resolution.
 *   <li>Unified {@link MobileClearLogoAudit} pixel QA, tight margin trimming (+2px safety pad),
 *       and precomputed dark-backdrop optical adaptation bitmaps.
 * </ul>
 */
final class MobileClearLogoResolver {
    static final int MEMORY_CACHE_MAX_BYTES = 6 * 1024 * 1024;
    static final long DISK_TTL_MS = 14L * 24L * 3600L * 1000L;
    static final long NEGATIVE_TTL_MS = 5L * 60L * 1000L;
    private static final int MAX_LOGO_BYTES = 4 * 1024 * 1024;
    private static final int MAX_DECODE_PIXELS = 1_200_000;
    private static final int MAX_DISK_ENTRIES = 96;
    private static final String DISK_DIR_NAME = "mobile_clearlogo_v2";
    private static final String LEGACY_DISK_DIR_NAME = "mobile_clearlogo_v1";
    private static final java.util.concurrent.atomic.AtomicBoolean LEGACY_DIR_CLEANED =
            new java.util.concurrent.atomic.AtomicBoolean(false);

    static final class LogoRequest {
        final int boundTmdbId;
        final String mediaType;
        final String title;
        final String originalTitle;
        final String year;
        final String preferredLanguage;
        final String areaTag;
        final String directLogoUrl;
        final String doubanIdHint;
        final boolean isPrivate;
        final int maxWidthPx;
        final int maxHeightPx;

        LogoRequest(
                int boundTmdbId,
                String mediaType,
                String title,
                String originalTitle,
                String year,
                String preferredLanguage,
                String areaTag,
                String directLogoUrl,
                boolean isPrivate,
                int maxWidthPx,
                int maxHeightPx) {
            this(
                    boundTmdbId,
                    mediaType,
                    title,
                    originalTitle,
                    year,
                    preferredLanguage,
                    areaTag,
                    directLogoUrl,
                    "",
                    isPrivate,
                    maxWidthPx,
                    maxHeightPx);
        }

        LogoRequest(
                int boundTmdbId,
                String mediaType,
                String title,
                String originalTitle,
                String year,
                String preferredLanguage,
                String areaTag,
                String directLogoUrl,
                String doubanIdHint,
                boolean isPrivate,
                int maxWidthPx,
                int maxHeightPx) {
            this.boundTmdbId = Math.max(0, boundTmdbId);
            this.mediaType = MobileClearLogoAudit.normalizeMediaType(mediaType);
            this.title = title == null ? "" : title.trim();
            this.originalTitle = originalTitle == null ? "" : originalTitle.trim();
            String parsedYear = MobileClearLogoAudit.extractFourDigitYear(year);
            if (parsedYear.isEmpty()) {
                parsedYear = MobileClearLogoAudit.extractFourDigitYear(this.title);
            }
            this.year = parsedYear;
            this.preferredLanguage = preferredLanguage == null ? "" : preferredLanguage.trim();
            this.areaTag = areaTag == null ? "" : areaTag.trim();
            this.directLogoUrl = directLogoUrl == null ? "" : directLogoUrl.trim();
            this.doubanIdHint = doubanIdHint == null ? "" : doubanIdHint.trim();
            this.isPrivate = isPrivate;
            this.maxWidthPx = Math.max(0, maxWidthPx);
            this.maxHeightPx = Math.max(0, maxHeightPx);
        }

        String cacheKey() {
            String scope = isPrivate ? "priv" : "pub";
            String lang =
                    preferredLanguage.isEmpty()
                            ? "zh-cn"
                            : preferredLanguage.toLowerCase(Locale.ROOT);
            if (!directLogoUrl.isEmpty()) {
                return scope + "|url|" + directLogoUrl + "|" + lang;
            }
            if (boundTmdbId > 0 && !mediaType.isEmpty()) {
                return scope + "|tmdb:" + mediaType + ":" + boundTmdbId + "|" + lang;
            }
            String normTitle = MobileClearLogoAudit.normalizeForStrictCompare(title);
            if (normTitle.isEmpty()) normTitle = title.toLowerCase(Locale.ROOT);
            return scope + "|work|" + normTitle + "|" + year + "|" + mediaType + "|" + lang;
        }
    }

    static final class ResolvedLogo {
        final Bitmap bitmap;
        final Bitmap darkAdaptedBitmap;
        final String cacheKey;
        final int trimmedWidth;
        final int trimmedHeight;
        final float trimmedAspect;
        final float avgLuma;
        final int opticalTreatment;
        final String sourceTag;
        final boolean fromCache;

        ResolvedLogo(
                Bitmap bitmap,
                Bitmap darkAdaptedBitmap,
                String cacheKey,
                int trimmedWidth,
                int trimmedHeight,
                float trimmedAspect,
                float avgLuma,
                int opticalTreatment,
                String sourceTag,
                boolean fromCache) {
            this.bitmap = bitmap;
            this.darkAdaptedBitmap = darkAdaptedBitmap;
            this.cacheKey = cacheKey == null ? "" : cacheKey;
            this.trimmedWidth = Math.max(0, trimmedWidth);
            this.trimmedHeight = Math.max(0, trimmedHeight);
            this.trimmedAspect = trimmedAspect;
            this.avgLuma = avgLuma;
            this.opticalTreatment = opticalTreatment;
            this.sourceTag = sourceTag == null ? "" : sourceTag;
            this.fromCache = fromCache;
        }

        boolean isValid() {
            if (trimmedWidth <= 0 || trimmedHeight <= 0) return false;
            if (bitmap == null) return false;
            try {
                return !bitmap.isRecycled();
            } catch (Throwable ignored) {
                return true;
            }
        }

        ResolvedLogo asFromCache() {
            if (fromCache) return this;
            return new ResolvedLogo(
                    bitmap,
                    darkAdaptedBitmap,
                    cacheKey,
                    trimmedWidth,
                    trimmedHeight,
                    trimmedAspect,
                    avgLuma,
                    opticalTreatment,
                    sourceTag,
                    true);
        }

        int estimatedBytes() {
            int total = 0;
            if (bitmap != null) {
                try {
                    if (!bitmap.isRecycled()) total += Math.max(1, bitmap.getByteCount());
                } catch (Throwable ignored) {
                    total += Math.max(1, trimmedWidth * trimmedHeight * 4);
                }
            } else {
                total += Math.max(1, trimmedWidth * trimmedHeight * 4);
            }
            if (darkAdaptedBitmap != null && darkAdaptedBitmap != bitmap) {
                try {
                    if (!darkAdaptedBitmap.isRecycled()) {
                        total += Math.max(1, darkAdaptedBitmap.getByteCount());
                    }
                } catch (Throwable ignored) {
                    total += Math.max(1, trimmedWidth * trimmedHeight * 4);
                }
            }
            return Math.max(1, total);
        }
    }

    interface Callback {
        void onResolved(ResolvedLogo logo);
    }

    private static final class FixtureEntry {
        final Bitmap bitmap;
        final String sourceTag;

        FixtureEntry(Bitmap bitmap, String sourceTag) {
            this.bitmap = bitmap;
            this.sourceTag = sourceTag == null || sourceTag.isEmpty() ? "fixture" : sourceTag;
        }
    }

    static final class LogoCandidate {
        final String filePath;
        final int width;
        final int score;

        LogoCandidate(String filePath, int width, int score) {
            this.filePath = filePath;
            this.width = width;
            this.score = score;
        }
    }

    private static final class ByteLruCache<V> {
        private final LinkedHashMap<String, V> map = new LinkedHashMap<>(32, 0.75f, true);
        private int maxBytes;
        private int currentBytes;

        ByteLruCache(int maxBytes) {
            this.maxBytes = Math.max(256 * 1024, maxBytes);
        }

        synchronized V get(String key) {
            if (key == null) return null;
            return map.get(key);
        }

        synchronized void put(String key, V value, int sizeBytes) {
            if (key == null || value == null) return;
            V prev = map.put(key, value);
            if (prev != null) {
                currentBytes -= measure(prev);
            }
            currentBytes += Math.max(1, sizeBytes);
            trimToSizeLocked(maxBytes);
        }

        synchronized void remove(String key) {
            if (key == null) return;
            V prev = map.remove(key);
            if (prev != null) {
                currentBytes = Math.max(0, currentBytes - measure(prev));
            }
        }

        synchronized void trimToSize(int targetMaxBytes) {
            trimToSizeLocked(Math.max(0, targetMaxBytes));
        }

        synchronized void evictAll() {
            map.clear();
            currentBytes = 0;
        }

        synchronized int maxBytes() {
            return maxBytes;
        }

        private void trimToSizeLocked(int limit) {
            Iterator<Map.Entry<String, V>> it = map.entrySet().iterator();
            while (currentBytes > limit && it.hasNext()) {
                Map.Entry<String, V> eldest = it.next();
                it.remove();
                currentBytes = Math.max(0, currentBytes - measure(eldest.getValue()));
            }
        }

        private int measure(V v) {
            if (v instanceof ResolvedLogo) {
                return ((ResolvedLogo) v).estimatedBytes();
            }
            return 1;
        }
    }

    private static final ByteLruCache<ResolvedLogo> MEMORY_CACHE =
            new ByteLruCache<>(MEMORY_CACHE_MAX_BYTES);
    private static final ConcurrentHashMap<String, Long> NEGATIVE_UNTIL = new ConcurrentHashMap<>();
    private static final ConcurrentHashMap<String, FixtureEntry> FIXTURE_LOGOS =
            new ConcurrentHashMap<>();
    private static final SingleFlight<ResolvedLogo> IN_FLIGHT = new SingleFlight<>();
    private static final AtomicInteger NETWORK_FETCH_COUNT = new AtomicInteger(0);
    private static final AtomicInteger CACHE_HIT_COUNT = new AtomicInteger(0);
    private static final ExecutorService LOGO_POOL = createLogoPool();

    private static ExecutorService createLogoPool() {
        ThreadPoolExecutor pool =
                new ThreadPoolExecutor(
                        4,
                        4,
                        20L,
                        TimeUnit.SECONDS,
                        new LinkedBlockingQueue<Runnable>(),
                        r -> {
                            Thread t =
                                    new Thread(
                                            () -> {
                                                try {
                                                    android.os.Process.setThreadPriority(
                                                            android.os.Process
                                                                    .THREAD_PRIORITY_BACKGROUND);
                                                } catch (Throwable ignored) {
                                                }
                                                r.run();
                                            },
                                            "mobile-clearlogo-resolver");
                            t.setDaemon(true);
                            return t;
                        });
        pool.allowCoreThreadTimeOut(true);
        return pool;
    }

    private MobileClearLogoResolver() {}

    /**
     * 0ms synchronous memory LRU check. Increments {@link #getCacheHitCount()} on a valid hit and
     * performs zero disk or network I/O.
     */
    static ResolvedLogo peekMemory(LogoRequest req) {
        if (req == null) return null;
        String key = req.cacheKey();
        ResolvedLogo cached = MEMORY_CACHE.get(key);
        if (cached == null) return null;
        if (cached.bitmap != null && !cached.isValid()) {
            MEMORY_CACHE.remove(key);
            return null;
        }
        CACHE_HIT_COUNT.incrementAndGet();
        return cached.asFromCache();
    }

    static void resolveAsync(final MainActivity a, final LogoRequest req, final Callback cb) {
        if (req == null) {
            deliverResult(a, cb, null);
            return;
        }
        final String key = req.cacheKey();

        // 1. Synchronous RAM LRU hit -> 0ms, 0 network requests.
        ResolvedLogo memHit = peekMemory(req);
        if (memHit != null) {
            deliverResult(a, cb, memHit);
            return;
        }

        // 2. QA fixture registry -> always exercises real MobileClearLogoAudit + trim + optical.
        final FixtureEntry fixture = findFixture(req, key);
        if (fixture != null) {
            LOGO_POOL.execute(
                    () -> {
                        ResolvedLogo built =
                                auditAndBuildLogo(
                                        fixture.bitmap,
                                        key,
                                        fixture.sourceTag,
                                        false,
                                        false,
                                        false);
                        if (built != null) {
                            MEMORY_CACHE.put(key, built, built.estimatedBytes());
                            NEGATIVE_UNTIL.remove(key);
                        }
                        deliverResult(a, cb, built);
                    });
            return;
        }

        // 3. Negative miss cache (only populated on definitive non-network misses).
        if (isNegativeCached(key)) {
            deliverResult(a, cb, null);
            return;
        }

        if (a == null) {
            deliverResult(null, cb, null);
            return;
        }

        final boolean effectivePrivate = req.isPrivate || a.privateMode;
        if (effectivePrivate && req.directLogoUrl.isEmpty()) {
            deliverResult(a, cb, null);
            return;
        }

        final int ticket = a.generation;
        LOGO_POOL.execute(
                () -> {
                    if (a.isFinishing() || ticket != a.generation) return;
                    ResolvedLogo resolved = null;
                    try {
                        resolved =
                                IN_FLIGHT.get(
                                        key,
                                        () -> resolveSyncInternal(a, req, key, effectivePrivate));
                    } catch (Throwable e) {
                        AppLog.w("MobileClearLogoResolver", "resolveAsync failed", e);
                    }
                    if (a.isFinishing() || ticket != a.generation) return;
                    deliverResult(a, cb, resolved);
                });
    }

    private static void deliverResult(
            final MainActivity a, final Callback cb, final ResolvedLogo logo) {
        if (cb == null) return;
        if (a == null) {
            cb.onResolved(logo);
            return;
        }
        a.ui.post(
                () -> {
                    if (!a.isFinishing()) {
                        cb.onResolved(logo);
                    }
                });
    }

    private static ResolvedLogo resolveSyncInternal(
            MainActivity a, LogoRequest req, String key, boolean effectivePrivate) {
        // Re-check RAM inside SingleFlight so coalesced callers immediately reuse warm result.
        ResolvedLogo warm = peekMemory(req);
        if (warm != null) {
            return warm;
        }

        if (isNegativeCached(key)) {
            return null;
        }

        // 1. Atomic disk cache (14-day TTL) — strictly disabled in private mode!
        if (!effectivePrivate) {
            ResolvedLogo diskHit = readDiskCache(a, key, req.maxWidthPx, req.maxHeightPx);
            if (diskHit != null) {
                MEMORY_CACHE.put(key, diskHit, diskHit.estimatedBytes());
                CACHE_HIT_COUNT.incrementAndGet();
                return diskHit;
            }
        }

        boolean hadTransientError = false;

        // 2. Direct logo URL (explicitly provided on the work item, e.g., Emby/CMS logo).
        if (!req.directLogoUrl.isEmpty() && Cms.isHttp(req.directLogoUrl)) {
            NETWORK_FETCH_COUNT.incrementAndGet();
            try {
                byte[] bytes =
                        TmdbService.fetchImageBytesSync(
                                a, req.directLogoUrl, 4000, 6000, MAX_LOGO_BYTES);
                if (bytes != null && bytes.length > 64) {
                    Bitmap decoded = decodeArgb8888Bounded(bytes, req.maxWidthPx, req.maxHeightPx);
                    if (decoded != null) {
                        ResolvedLogo built =
                                auditAndBuildLogo(decoded, key, "direct", false, false, true);
                        if (built != null) {
                            MEMORY_CACHE.put(key, built, built.estimatedBytes());
                            if (!effectivePrivate) {
                                writeDiskCacheAtomically(a, key, built);
                            }
                            NEGATIVE_UNTIL.remove(key);
                            return built;
                        }
                    }
                }
            } catch (IOException io) {
                hadTransientError = true;
            } catch (Throwable ignored) {
            }
            if (effectivePrivate) {
                return null;
            }
        }

        // 3. TMDB official images API + keyless public gallery fallback (strictly disabled in
        // private mode!). Note: www.themoviedb.org public gallery has its own independent
        // transport health so api.themoviedb.org DNS poisoning on Mainland 5G never blocks it.
        if (!effectivePrivate && TmdbService.isPublicGalleryArtworkAllowed(a)) {
            int tmdbId = req.boundTmdbId;
            String mediaType = req.mediaType;
            String origTitle = req.originalTitle;
            String origLang = "";
            String resolvedYear = req.year;
            List<String> originCountries = Collections.emptyList();
            final boolean apiAllowed = TmdbService.isAllowedForArtwork(a);
            final boolean apiUsable = apiAllowed && !TmdbService.isDirectTransportCoolingDown(a);

            if (tmdbId <= 0 || mediaType.isEmpty()) {
                if (apiUsable) {
                    TmdbService.TmdbWorkMatch match =
                            TmdbService.searchBestWorkMatchSync(
                                    a,
                                    req.title,
                                    req.originalTitle,
                                    req.year,
                                    req.mediaType,
                                    req.doubanIdHint);
                    if (match != null) {
                        tmdbId = match.tmdbId;
                        mediaType = match.mediaType;
                        if (origTitle.isEmpty()) origTitle = match.originalTitle;
                        origLang = match.originalLanguage;
                        originCountries = match.originCountries;
                        if (resolvedYear.isEmpty()) resolvedYear = match.releaseYear;
                    }
                }
                if (tmdbId <= 0 || mediaType.isEmpty()) {
                    String[] pubHit =
                            TmdbService.searchPublicWorkMatchSync(
                                    a,
                                    req.title,
                                    origTitle,
                                    req.year,
                                    req.mediaType,
                                    req.doubanIdHint);
                    if (pubHit != null && pubHit.length >= 2) {
                        String pubMt = MobileClearLogoAudit.normalizeMediaType(pubHit[0]);
                        int pubId = 0;
                        try {
                            pubId = Integer.parseInt(pubHit[1]);
                        } catch (NumberFormatException ignored) {
                        }
                        if (pubId > 0 && !pubMt.isEmpty()) {
                            tmdbId = pubId;
                            mediaType = pubMt;
                        }
                    }
                }
            }

            if (tmdbId <= 0 || mediaType.isEmpty()) {
                ResolvedLogo mainlandFallback =
                        tryResolveMainlandClearLogoSync(a, req, key, effectivePrivate);
                if (mainlandFallback != null) {
                    cacheResolvedUnderAliases(req, key, 0, "", resolvedYear, mainlandFallback);
                    return mainlandFallback;
                }
                if (!hadTransientError
                        && !TmdbService.isPublicWebCoolingDown()
                        && (!apiAllowed || !TmdbService.isDirectTransportCoolingDown(a))) {
                    recordNegative(key);
                }
                return null;
            }

            boolean isTv = "tv".equals(mediaType);
            JSONObject imagesJson =
                    (apiUsable && !TmdbService.isDirectTransportCoolingDown(a))
                            ? TmdbService.fetchImagesJsonSync(a, tmdbId, isTv, origLang)
                            : null;
            JSONArray rawLogos = imagesJson == null ? null : imagesJson.optJSONArray("logos");

            boolean expectsChinese =
                    MobileClearLogoAudit.isChineseOriginWork(
                            req.title, origTitle, origLang, originCountries, req.areaTag);
            String prefLang =
                    req.preferredLanguage.isEmpty()
                            ? a.mobilePrefs().getString(Prefs.TMDB_LANGUAGE, "zh-CN")
                            : req.preferredLanguage;

            JSONArray effectiveLogos = rawLogos;
            if (effectiveLogos == null || effectiveLogos.length() == 0) {
                JSONArray pubLogos =
                        TmdbService.fetchPublicLogosJsonSync(a, tmdbId, isTv, prefLang);
                if (pubLogos != null && pubLogos.length() > 0) {
                    effectiveLogos = pubLogos;
                }
            } else if (apiUsable && needsChineseRegionDisambiguation(rawLogos, prefLang)) {
                JSONArray galleryLogos =
                        TmdbService.fetchPublicLogoLocaleMetadataSync(a, tmdbId, isTv, prefLang);
                if (galleryLogos != null && galleryLogos.length() > 0) {
                    effectiveLogos = mergeGalleryLocaleMetadata(rawLogos, galleryLogos);
                }
            }

            if (effectiveLogos == null || effectiveLogos.length() == 0) {
                ResolvedLogo mainlandFallback =
                        tryResolveMainlandClearLogoSync(a, req, key, effectivePrivate);
                if (mainlandFallback != null) {
                    cacheResolvedUnderAliases(
                            req, key, tmdbId, mediaType, resolvedYear, mainlandFallback);
                    return mainlandFallback;
                }
                if (!hadTransientError
                        && !TmdbService.isPublicWebCoolingDown()
                        && (!apiAllowed || !TmdbService.isDirectTransportCoolingDown(a))) {
                    recordNegative(key);
                }
                return null;
            }

            List<LogoCandidate> ranked = rankTmdbLogos(effectiveLogos, expectsChinese, prefLang);
            // Phase 2 fallback (iOS V25 parity): when a Chinese-origin or co-production work has
            // zero Chinese logos on TMDB, accept its official English/international ClearLogo.
            if (ranked.isEmpty() && expectsChinese) {
                ranked = rankTmdbLogos(effectiveLogos, false, prefLang);
            }
            int limit = Math.min(4, ranked.size());
            for (int i = 0; i < limit; i++) {
                LogoCandidate cand = ranked.get(i);
                String rawPath = cand.filePath;
                boolean wasSvg = rawPath.toLowerCase(Locale.ROOT).endsWith(".svg");
                String fetchPath =
                        wasSvg ? (rawPath.substring(0, rawPath.length() - 4) + ".png") : rawPath;
                String size =
                        (!wasSvg && cand.width > 0 && cand.width <= 1200) ? "original" : "w500";
                String url = TmdbService.imageUrl(a, fetchPath, size);
                if (url.isEmpty()) continue;

                NETWORK_FETCH_COUNT.incrementAndGet();
                try {
                    byte[] bytes =
                            TmdbService.fetchImageBytesSync(a, url, 4500, 7500, MAX_LOGO_BYTES);
                    if (bytes == null || bytes.length <= 64) {
                        String altSize = "original".equals(size) ? "w500" : "original";
                        String fallbackUrl = TmdbService.imageUrl(a, fetchPath, altSize);
                        if (!fallbackUrl.isEmpty() && !fallbackUrl.equals(url)) {
                            bytes =
                                    TmdbService.fetchImageBytesSync(
                                            a, fallbackUrl, 4500, 7500, MAX_LOGO_BYTES);
                        }
                    }
                    if (bytes == null || bytes.length <= 64) continue;
                    Bitmap decoded = decodeArgb8888Bounded(bytes, req.maxWidthPx, req.maxHeightPx);
                    if (decoded == null) continue;
                    ResolvedLogo built =
                            auditAndBuildLogo(decoded, key, "tmdb", false, false, true);
                    if (built != null) {
                        cacheResolvedUnderAliases(req, key, tmdbId, mediaType, resolvedYear, built);
                        writeDiskCacheAtomically(a, key, built);
                        NEGATIVE_UNTIL.remove(key);
                        return built;
                    }
                } catch (IOException io) {
                    hadTransientError = true;
                } catch (Throwable ignored) {
                }
            }
            ResolvedLogo mainlandFallback =
                    tryResolveMainlandClearLogoSync(a, req, key, effectivePrivate);
            if (mainlandFallback != null) {
                cacheResolvedUnderAliases(
                        req, key, tmdbId, mediaType, resolvedYear, mainlandFallback);
                return mainlandFallback;
            }
            if (!hadTransientError
                    && !TmdbService.isPublicWebCoolingDown()
                    && (!apiAllowed || !TmdbService.isDirectTransportCoolingDown(a))) {
                recordNegative(key);
            }
        }
        return null;
    }

    /**
     * Stores a resolved ClearLogo in RAM under both the caller's exact {@code cacheKey} and its
     * canonical TMDB ID / year-enriched work aliases so Frame 0 listing -> detailContent -> TMDB
     * enrichment transitions reuse the exact bitmap in 0ms without flashing or re-fetching.
     */
    private static void cacheResolvedUnderAliases(
            LogoRequest req,
            String primaryKey,
            int resolvedTmdbId,
            String resolvedMediaType,
            String resolvedYear,
            ResolvedLogo built) {
        if (built == null) return;
        int bytes = built.estimatedBytes();
        MEMORY_CACHE.put(primaryKey, built, bytes);
        NEGATIVE_UNTIL.remove(primaryKey);
        if (req == null) return;
        String scope = req.isPrivate ? "priv" : "pub";
        String lang =
                req.preferredLanguage.isEmpty()
                        ? "zh-cn"
                        : req.preferredLanguage.toLowerCase(Locale.ROOT);
        if (resolvedTmdbId > 0 && resolvedMediaType != null && !resolvedMediaType.isEmpty()) {
            String tmdbKey =
                    scope + "|tmdb:" + resolvedMediaType + ":" + resolvedTmdbId + "|" + lang;
            if (!tmdbKey.equals(primaryKey)) {
                MEMORY_CACHE.put(tmdbKey, built, bytes);
                NEGATIVE_UNTIL.remove(tmdbKey);
            }
        }
        String normTitle = MobileClearLogoAudit.normalizeForStrictCompare(req.title);
        if (!normTitle.isEmpty()) {
            String yr = (resolvedYear != null && !resolvedYear.isEmpty()) ? resolvedYear : req.year;
            String mt =
                    (resolvedMediaType != null && !resolvedMediaType.isEmpty())
                            ? resolvedMediaType
                            : req.mediaType;
            String[] extraKeys = {
                scope + "|work|" + normTitle + "|" + yr + "|" + mt + "|" + lang,
                scope + "|work|" + normTitle + "|" + yr + "||" + lang,
                scope + "|work|" + normTitle + "||" + mt + "|" + lang,
                scope + "|work|" + normTitle + "|||" + lang
            };
            for (String ek : extraKeys) {
                if (!ek.equals(primaryKey)) {
                    MEMORY_CACHE.put(ek, built, bytes);
                    NEGATIVE_UNTIL.remove(ek);
                }
            }
        }
    }

    /**
     * Mainland-direct ClearLogo fallback (e.g. official Bilibili OGV transparent PNG title logos)
     * for newly released Chinese dramas/anime missing TMDB logos or when direct TMDB is blocked.
     */
    private static ResolvedLogo tryResolveMainlandClearLogoSync(
            MainActivity a, LogoRequest req, String key, boolean effectivePrivate) {
        if (effectivePrivate || a == null || req == null || req.title.isEmpty()) return null;
        if (!MobileClearLogoAudit.containsCjk(req.title)) return null;
        List<String> urls =
                TmdbService.fetchMainlandClearLogoUrlsSync(a, req.title, req.year, req.mediaType);
        if (urls == null || urls.isEmpty()) return null;
        for (int i = 0; i < Math.min(2, urls.size()); i++) {
            String url = urls.get(i);
            if (url == null || url.isEmpty() || !Cms.isHttp(url)) continue;
            NETWORK_FETCH_COUNT.incrementAndGet();
            try {
                byte[] bytes = TmdbService.fetchImageBytesSync(a, url, 3200, 4800, MAX_LOGO_BYTES);
                if (bytes == null || bytes.length <= 64) continue;
                Bitmap decoded = decodeArgb8888Bounded(bytes, req.maxWidthPx, req.maxHeightPx);
                if (decoded == null) continue;
                ResolvedLogo built =
                        auditAndBuildLogo(decoded, key, "mainland-ogv", false, false, true);
                if (built != null) {
                    MEMORY_CACHE.put(key, built, built.estimatedBytes());
                    writeDiskCacheAtomically(a, key, built);
                    NEGATIVE_UNTIL.remove(key);
                    return built;
                }
            } catch (Throwable ignored) {
            }
        }
        return null;
    }

    /**
     * Returns {@code true} when TMDB's v3 {@code logos[]} contains multiple Chinese logos without
     * explicit regional tags ({@code iso_3166_1}) and none already carries the user's preferred
     * Chinese region (default {@code CN}), meaning we should consult TMDB's public logo gallery to
     * separate Simplified ({@code zh-CN}/{@code zh-SG}) from Traditional ({@code zh-TW}/{@code
     * zh-HK}) variants.
     */
    static boolean needsChineseRegionDisambiguation(JSONArray logos, String preferredLang) {
        if (logos == null || logos.length() < 2) return false;
        String prefNorm = MobileClearLogoAudit.normalizePreferredLangTag(preferredLang);
        if (!prefNorm.isEmpty() && !MobileClearLogoAudit.isChineseLanguageTag(prefNorm)) {
            return false;
        }
        String targetRegion = MobileClearLogoAudit.preferredRegionForLanguage(preferredLang);
        if (targetRegion.isEmpty()) targetRegion = "CN";
        int zhCount = 0;
        int unregionalizedZhCount = 0;
        for (int i = 0; i < logos.length(); i++) {
            JSONObject obj = logos.optJSONObject(i);
            if (obj == null) continue;
            String iso639 = Cms.optSafeString(obj, "iso_639_1", "");
            if (!MobileClearLogoAudit.isChineseLanguageTag(iso639)) continue;
            zhCount++;
            String iso3166 =
                    MobileClearLogoAudit.safeRegion(Cms.optSafeString(obj, "iso_3166_1", ""));
            if (iso3166.isEmpty() && iso639.replace('_', '-').contains("-")) {
                String[] parts = iso639.trim().replace('_', '-').split("-", -1);
                for (int j = 1; j < parts.length; j++) {
                    if (parts[j].length() == 2) {
                        iso3166 = MobileClearLogoAudit.safeRegion(parts[j]);
                        break;
                    }
                }
            }
            if (iso3166.isEmpty()) {
                unregionalizedZhCount++;
            } else if (targetRegion.equalsIgnoreCase(iso3166)) {
                return false;
            }
        }
        return zhCount >= 2 && unregionalizedZhCount >= 1;
    }

    /**
     * Annotates TMDB v3 {@code logos[]} entries with regional {@code iso_3166_1} tags recovered
     * from TMDB's public gallery without mutating the caller's cached JSON objects, and appends
     * any gallery logos missing from the API array.
     */
    static JSONArray mergeGalleryLocaleMetadata(JSONArray apiLogos, JSONArray galleryLogos) {
        if (galleryLogos == null || galleryLogos.length() == 0) return apiLogos;
        Map<String, JSONObject> galleryByPath = new LinkedHashMap<>();
        for (int i = 0; i < galleryLogos.length(); i++) {
            JSONObject g = galleryLogos.optJSONObject(i);
            if (g == null) continue;
            String fp = Cms.optSafeString(g, "file_path", "").trim();
            if (fp.isEmpty()) continue;
            String norm = (fp.startsWith("/") ? fp : ("/" + fp)).toLowerCase(Locale.ROOT);
            if (!galleryByPath.containsKey(norm)) {
                galleryByPath.put(norm, g);
            }
        }
        if (galleryByPath.isEmpty()) return apiLogos;

        JSONArray merged = new JSONArray();
        java.util.Set<String> seen = new java.util.LinkedHashSet<>();
        if (apiLogos != null) {
            for (int i = 0; i < apiLogos.length(); i++) {
                JSONObject orig = apiLogos.optJSONObject(i);
                if (orig == null) continue;
                try {
                    JSONObject copy = new JSONObject(orig.toString());
                    String fp = Cms.optSafeString(copy, "file_path", "").trim();
                    if (!fp.isEmpty()) {
                        String norm =
                                (fp.startsWith("/") ? fp : ("/" + fp)).toLowerCase(Locale.ROOT);
                        seen.add(norm);
                        JSONObject g = galleryByPath.get(norm);
                        if (g != null) {
                            String curReg =
                                    MobileClearLogoAudit.safeRegion(
                                            Cms.optSafeString(copy, "iso_3166_1", ""));
                            String galReg =
                                    MobileClearLogoAudit.safeRegion(
                                            Cms.optSafeString(g, "iso_3166_1", ""));
                            if (curReg.isEmpty() && !galReg.isEmpty()) {
                                copy.put("iso_3166_1", galReg);
                            }
                            String curLang =
                                    MobileClearLogoAudit.safeIso(
                                            Cms.optSafeString(copy, "iso_639_1", ""));
                            String galLang =
                                    MobileClearLogoAudit.safeIso(
                                            Cms.optSafeString(g, "iso_639_1", ""));
                            if (curLang.isEmpty() && !galLang.isEmpty()) {
                                copy.put("iso_639_1", galLang);
                            }
                            if (copy.optInt("width", 0) <= 0 && g.optInt("width", 0) > 0) {
                                copy.put("width", g.optInt("width", 0));
                            }
                            if (copy.optInt("height", 0) <= 0 && g.optInt("height", 0) > 0) {
                                copy.put("height", g.optInt("height", 0));
                            }
                        }
                    }
                    merged.put(copy);
                } catch (Exception ignored) {
                    merged.put(orig);
                }
            }
        }
        for (Map.Entry<String, JSONObject> entry : galleryByPath.entrySet()) {
            if (seen.contains(entry.getKey())) continue;
            try {
                merged.put(new JSONObject(entry.getValue().toString()));
            } catch (Exception ignored) {
            }
        }
        return merged;
    }

    static List<LogoCandidate> rankTmdbLogos(
            JSONArray logos, boolean expectsChinese, String preferredLang) {
        if (logos == null || logos.length() == 0) return Collections.emptyList();
        List<LogoCandidate> out = new ArrayList<>();
        for (int i = 0; i < logos.length(); i++) {
            JSONObject obj = logos.optJSONObject(i);
            if (obj == null) continue;
            String filePath = Cms.optSafeString(obj, "file_path", "").trim();
            if (filePath.isEmpty()) continue;
            String iso639 = Cms.optSafeString(obj, "iso_639_1", "");
            String iso3166 = Cms.optSafeString(obj, "iso_3166_1", "");
            int w = obj.optInt("width", 0);
            int h = obj.optInt("height", 0);
            double voteAvg = obj.optDouble("vote_average", 0.0d);
            int score =
                    MobileClearLogoAudit.scoreTmdbLogoCandidate(
                            iso639,
                            iso3166,
                            filePath,
                            w,
                            h,
                            voteAvg,
                            expectsChinese,
                            preferredLang);
            if (score >= 0) {
                out.add(new LogoCandidate(filePath, w, score));
            }
        }
        Collections.sort(out, (a, b) -> Integer.compare(b.score, a.score));
        return out;
    }

    private static Bitmap decodeArgb8888Bounded(byte[] bytes, int maxWidthPx, int maxHeightPx) {
        if (bytes == null || bytes.length <= 32) return null;
        try {
            BitmapFactory.Options bounds = new BitmapFactory.Options();
            bounds.inJustDecodeBounds = true;
            BitmapFactory.decodeByteArray(bytes, 0, bytes.length, bounds);
            int srcW = bounds.outWidth;
            int srcH = bounds.outHeight;
            if (srcW < MobileClearLogoAudit.MIN_SOURCE_WIDTH
                    || srcH < MobileClearLogoAudit.MIN_SOURCE_HEIGHT) {
                return null;
            }
            int targetW = maxWidthPx > 0 ? Math.max(480, maxWidthPx * 2) : 1080;
            int targetH = maxHeightPx > 0 ? Math.max(240, maxHeightPx * 2) : 480;
            int sample = 1;
            while ((srcW / (sample * 2)) >= targetW && (srcH / (sample * 2)) >= targetH) {
                sample *= 2;
            }
            while ((long) Math.max(1, srcW / sample) * (long) Math.max(1, srcH / sample)
                    > MAX_DECODE_PIXELS) {
                sample *= 2;
            }
            BitmapFactory.Options opts = new BitmapFactory.Options();
            opts.inJustDecodeBounds = false;
            opts.inSampleSize = sample;
            opts.inPreferredConfig = Bitmap.Config.ARGB_8888;
            return BitmapFactory.decodeByteArray(bytes, 0, bytes.length, opts);
        } catch (Throwable ignored) {
            return null;
        }
    }

    private static ResolvedLogo auditAndBuildLogo(
            Bitmap src,
            String cacheKey,
            String sourceTag,
            boolean strict,
            boolean fromCache,
            boolean recycleSourceIfReplaced) {
        if (src == null) return null;
        try {
            if (src.isRecycled()) return null;
            int w = src.getWidth();
            int h = src.getHeight();
            if (w < MobileClearLogoAudit.MIN_SOURCE_WIDTH
                    || h < MobileClearLogoAudit.MIN_SOURCE_HEIGHT) {
                if (recycleSourceIfReplaced) src.recycle();
                return null;
            }
            int[] pixels = new int[w * h];
            src.getPixels(pixels, 0, w, 0, 0, w, h);
            MobileClearLogoAudit.AuditResult audit =
                    MobileClearLogoAudit.inspectPixels(pixels, w, h, strict);
            if (!audit.accepted) {
                if (recycleSourceIfReplaced) src.recycle();
                return null;
            }

            Bitmap trimmed;
            if (audit.trimLeft == 0
                    && audit.trimTop == 0
                    && audit.trimmedWidth == w
                    && audit.trimmedHeight == h) {
                trimmed = src;
            } else {
                trimmed =
                        Bitmap.createBitmap(
                                src,
                                audit.trimLeft,
                                audit.trimTop,
                                audit.trimmedWidth,
                                audit.trimmedHeight);
                if (recycleSourceIfReplaced && trimmed != src) {
                    src.recycle();
                }
            }

            Bitmap darkAdapted = buildDarkAdaptedBitmap(trimmed, audit.opticalTreatment);
            return new ResolvedLogo(
                    trimmed,
                    darkAdapted,
                    cacheKey,
                    audit.trimmedWidth,
                    audit.trimmedHeight,
                    audit.trimmedAspect,
                    audit.avgLuma,
                    audit.opticalTreatment,
                    sourceTag,
                    fromCache);
        } catch (Throwable ignored) {
            return null;
        }
    }

    private static Bitmap buildDarkAdaptedBitmap(Bitmap trimmed, int opticalTreatment) {
        if (trimmed == null || trimmed.isRecycled()) return null;
        if (opticalTreatment != MobileClearLogoAudit.TREATMENT_MONOCHROME_DARK_INVERT
                && opticalTreatment != MobileClearLogoAudit.TREATMENT_DARK_COLOR_BOOST_GLOW) {
            return null;
        }
        try {
            int tw = trimmed.getWidth();
            int th = trimmed.getHeight();
            int[] px = new int[tw * th];
            trimmed.getPixels(px, 0, tw, 0, 0, tw, th);
            int[] transformed =
                    opticalTreatment == MobileClearLogoAudit.TREATMENT_MONOCHROME_DARK_INVERT
                            ? MobileClearLogoAudit.createWarmIvoryInvertedPixels(px)
                            : MobileClearLogoAudit.createGammaBoostedPixels(px);
            if (transformed == null) return null;
            return Bitmap.createBitmap(transformed, tw, th, Bitmap.Config.ARGB_8888);
        } catch (Throwable ignored) {
            return null;
        }
    }

    private static File diskDir(MainActivity a) {
        if (LEGACY_DIR_CLEANED.compareAndSet(false, true)) {
            try {
                File legacy = new File(a.getCacheDir(), LEGACY_DISK_DIR_NAME);
                if (legacy.isDirectory()) {
                    File[] oldFiles = legacy.listFiles();
                    if (oldFiles != null) {
                        for (File f : oldFiles) {
                            try {
                                f.delete();
                            } catch (Throwable ignored) {
                            }
                        }
                    }
                    legacy.delete();
                }
            } catch (Throwable ignored) {
            }
        }
        File dir = new File(a.getCacheDir(), DISK_DIR_NAME);
        if (!dir.exists()) dir.mkdirs();
        return dir;
    }

    private static ResolvedLogo readDiskCache(
            MainActivity a, String cacheKey, int maxWidthPx, int maxHeightPx) {
        try {
            File dir = diskDir(a);
            String hash = sha256Hex(cacheKey);
            File pngFile = new File(dir, hash + ".png");
            File metaFile = new File(dir, hash + ".json");
            if (!pngFile.isFile() || !metaFile.isFile()) return null;
            long now = System.currentTimeMillis();
            if (now - pngFile.lastModified() > DISK_TTL_MS
                    || now - metaFile.lastModified() > DISK_TTL_MS) {
                return null;
            }
            if (pngFile.length() <= 64L || pngFile.length() > MAX_LOGO_BYTES) return null;
            String metaRaw = readSmallTextFile(metaFile);
            if (metaRaw == null || metaRaw.isEmpty()) return null;
            JSONObject meta = new JSONObject(metaRaw);
            byte[] pngBytes = readAllBytes(pngFile);
            Bitmap bmp = decodeArgb8888Bounded(pngBytes, maxWidthPx, maxHeightPx);
            if (bmp == null) return null;
            int treatment =
                    meta.optInt("opticalTreatment", MobileClearLogoAudit.TREATMENT_STANDARD);
            float avgLuma = (float) meta.optDouble("avgLuma", 0.8d);
            String sourceTag = meta.optString("sourceTag", "disk");
            int tw = bmp.getWidth();
            int th = bmp.getHeight();
            float aspect = tw / (float) Math.max(1, th);
            Bitmap darkAdapted = buildDarkAdaptedBitmap(bmp, treatment);
            pngFile.setLastModified(now);
            metaFile.setLastModified(now);
            return new ResolvedLogo(
                    bmp,
                    darkAdapted,
                    cacheKey,
                    tw,
                    th,
                    aspect,
                    avgLuma,
                    treatment,
                    sourceTag,
                    true);
        } catch (Throwable ignored) {
            return null;
        }
    }

    private static void writeDiskCacheAtomically(
            MainActivity a, String cacheKey, ResolvedLogo logo) {
        if (a == null || a.privateMode || logo == null || logo.bitmap == null) return;
        try {
            if (logo.bitmap.isRecycled()) return;
            File dir = diskDir(a);
            String hash = sha256Hex(cacheKey);
            long tid = Thread.currentThread().getId();

            File pngTarget = new File(dir, hash + ".png");
            File pngTmp = new File(dir, hash + "." + tid + ".png.tmp");
            try (FileOutputStream out = new FileOutputStream(pngTmp)) {
                if (!logo.bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)) {
                    pngTmp.delete();
                    return;
                }
                out.flush();
            }
            if (!pngTmp.renameTo(pngTarget)) {
                pngTmp.delete();
                return;
            }

            JSONObject meta = new JSONObject();
            meta.put("trimmedWidth", logo.trimmedWidth);
            meta.put("trimmedHeight", logo.trimmedHeight);
            meta.put("trimmedAspect", (double) logo.trimmedAspect);
            meta.put("avgLuma", (double) logo.avgLuma);
            meta.put("opticalTreatment", logo.opticalTreatment);
            meta.put("sourceTag", logo.sourceTag);
            meta.put("savedAtMs", System.currentTimeMillis());

            File metaTarget = new File(dir, hash + ".json");
            File metaTmp = new File(dir, hash + "." + tid + ".json.tmp");
            try (FileOutputStream out = new FileOutputStream(metaTmp)) {
                out.write(meta.toString().getBytes(StandardCharsets.UTF_8));
                out.flush();
            }
            if (!metaTmp.renameTo(metaTarget)) {
                metaTmp.delete();
            }
            pruneDiskCacheIfNeeded(dir);
        } catch (Throwable ignored) {
        }
    }

    private static void pruneDiskCacheIfNeeded(File dir) {
        File[] files = dir.listFiles();
        if (files == null || files.length <= MAX_DISK_ENTRIES * 2) return;
        Arrays.sort(files, (x, y) -> Long.compare(x.lastModified(), y.lastModified()));
        int toDelete = files.length - MAX_DISK_ENTRIES * 2;
        for (int i = 0; i < toDelete; i++) {
            try {
                files[i].delete();
            } catch (Throwable ignored) {
            }
        }
    }

    private static FixtureEntry findFixture(LogoRequest req, String cacheKey) {
        if (FIXTURE_LOGOS.isEmpty() || req == null) return null;
        FixtureEntry hit = FIXTURE_LOGOS.get(cacheKey);
        if (hit != null) return hit;
        if (!req.directLogoUrl.isEmpty()) {
            hit = FIXTURE_LOGOS.get(req.directLogoUrl);
            if (hit != null) return hit;
        }
        if (req.boundTmdbId > 0 && !req.mediaType.isEmpty()) {
            hit = FIXTURE_LOGOS.get("tmdb:" + req.mediaType + ":" + req.boundTmdbId);
            if (hit != null) return hit;
        }
        if (!req.title.isEmpty()) {
            hit = FIXTURE_LOGOS.get(req.title);
            if (hit != null) return hit;
            hit = FIXTURE_LOGOS.get(req.title.toLowerCase(Locale.ROOT));
            if (hit != null) return hit;
        }
        return null;
    }

    private static boolean isNegativeCached(String key) {
        Long until = NEGATIVE_UNTIL.get(key);
        if (until == null) return false;
        if (until.longValue() > System.currentTimeMillis()) return true;
        NEGATIVE_UNTIL.remove(key, until);
        return false;
    }

    private static void recordNegative(String key) {
        if (NEGATIVE_UNTIL.size() > 256) NEGATIVE_UNTIL.clear();
        NEGATIVE_UNTIL.put(key, Long.valueOf(System.currentTimeMillis() + NEGATIVE_TTL_MS));
    }

    static void trimMemory(int level) {
        if (level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW
                || level >= ComponentCallbacks2.TRIM_MEMORY_MODERATE) {
            MEMORY_CACHE.evictAll();
        } else if (level >= ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) {
            MEMORY_CACHE.trimToSize(MEMORY_CACHE.maxBytes() / 2);
        }
    }

    static void clearAllCaches() {
        MEMORY_CACHE.evictAll();
        NEGATIVE_UNTIL.clear();
    }

    static void clearDiskCache(MainActivity a) {
        if (a == null) return;
        try {
            File dir = new File(a.getCacheDir(), DISK_DIR_NAME);
            File[] files = dir.listFiles();
            if (files != null) {
                for (File f : files) {
                    try {
                        f.delete();
                    } catch (Throwable ignored) {
                    }
                }
            }
        } catch (Throwable ignored) {
        }
    }

    static void registerFixtureLogo(String key, Bitmap bmp, String sourceTag) {
        if (key == null || key.trim().isEmpty() || bmp == null) return;
        String cleanKey = key.trim();
        FIXTURE_LOGOS.put(cleanKey, new FixtureEntry(bmp, sourceTag));
        MEMORY_CACHE.evictAll();
        NEGATIVE_UNTIL.clear();
    }

    static void clearFixtureLogos() {
        FIXTURE_LOGOS.clear();
        MEMORY_CACHE.evictAll();
        NEGATIVE_UNTIL.clear();
    }

    static int getNetworkFetchCount() {
        return NETWORK_FETCH_COUNT.get();
    }

    static int getCacheHitCount() {
        return CACHE_HIT_COUNT.get();
    }

    static void resetDiagnostics() {
        NETWORK_FETCH_COUNT.set(0);
        CACHE_HIT_COUNT.set(0);
    }

    /** Package-private test hook for pure-JVM warm-cache and zero-network assertions. */
    static void seedMemoryCacheForTest(LogoRequest req, ResolvedLogo logo) {
        if (req == null || logo == null) return;
        String key = req.cacheKey();
        MEMORY_CACHE.put(key, logo, logo.estimatedBytes());
        NEGATIVE_UNTIL.remove(key);
    }

    private static String sha256Hex(String s) {
        try {
            byte[] digest =
                    MessageDigest.getInstance("SHA-256").digest(s.getBytes(StandardCharsets.UTF_8));
            StringBuilder sb = new StringBuilder(32);
            for (int i = 0; i < 16; i++) {
                sb.append(String.format(Locale.US, "%02x", digest[i] & 0xff));
            }
            return sb.toString();
        } catch (Exception ignored) {
            return Integer.toHexString(s.hashCode());
        }
    }

    private static byte[] readAllBytes(File file) throws IOException {
        int len = (int) file.length();
        byte[] buf = new byte[len];
        try (FileInputStream in = new FileInputStream(file)) {
            int off = 0;
            while (off < len) {
                int r = in.read(buf, off, len - off);
                if (r < 0) break;
                off += r;
            }
            return off == len ? buf : null;
        }
    }

    private static String readSmallTextFile(File file) throws IOException {
        if (file.length() <= 0 || file.length() > 64 * 1024) return null;
        byte[] bytes = readAllBytes(file);
        return bytes == null ? null : new String(bytes, StandardCharsets.UTF_8);
    }
}
