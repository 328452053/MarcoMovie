package com.pilipala.marcomovie;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Targeted regression suite for Android Mobile detail overhaul:
 * 1. Streaming multi-source resolution (non-changeable + >16 sites + first-hit priority +
 *    background alternative discovery) and Ceramic cascading route picker (子仓 → 片源 → 线路) with
 *    default all-routes pull.
 * 2. Borderless custom-icon rating bar (zero pill boxes) + complete detail metadata (Year,
 *    localized TMDB/Douban Country/Region suppressing "未知", Category, and Genres).
 * 3. Unified Ceramic top bar buttons (no liquid glass) + smooth Detail <-> Inline Mini-Player
 *    entrance/exit transitions.
 */
public final class MobileDetailOverhaulChecks {
    private static int passed;
    private static int failed;

    private static void check(boolean cond, String label) {
        if (cond) {
            passed++;
            System.out.println("PASS: " + label);
        } else {
            failed++;
            System.out.println("FAIL: " + label);
        }
    }

    private static String readUtf8(File file) throws Exception {
        return new String(Files.readAllBytes(file.toPath()), StandardCharsets.UTF_8);
    }

    public static void main(String[] args) throws Exception {
        File srcRoot = new File(args[0]);
        test1_StreamingMultiSourceAndCascadingRoutePicker(srcRoot);
        test2_BorderlessRatingsAndCompleteMetadata(srcRoot);
        test3_CeramicTopBarAndSmoothInlineTransition(srcRoot);
        test4_IndependentHudSlotsToggleAndSearchResilience(srcRoot);
        System.out.println(
                "MobileDetailOverhaulChecks summary: passed=" + passed + " failed=" + failed);
        if (failed > 0) System.exit(1);
    }

    private static Cms.Video makePlayable(String id, String title, String... lineNames) {
        Cms.Video v = new Cms.Video();
        v.id = id;
        v.title = title;
        for (String ln : lineNames) {
            Cms.Line line = new Cms.Line();
            line.name = ln;
            Cms.Episode ep = new Cms.Episode();
            ep.name = "第1集";
            ep.url = "https://example.invalid/" + id + "/" + ln + ".m3u8";
            line.episodes.add(ep);
            v.lines.add(line);
        }
        return v;
    }

    private static void test1_StreamingMultiSourceAndCascadingRoutePicker(File srcRoot)
            throws Exception {
        // 1A. Candidate collection retains non-changeable searchable sites AND >16 sites
        List<Cms.Site> allSites = new ArrayList<>();
        for (int i = 0; i < 24; i++) {
            Cms.Site s = new Cms.Site();
            s.key = "site_" + i;
            s.name = "片源" + i;
            s.type = 1;
            s.api = "https://example.invalid/src" + i + "/api.php/provide/vod";
            s.searchable = true;
            s.quickSearch = (i % 2 == 0);
            s.changeable = (i < 4); // only 4 changeable, 20 non-changeable searchable!
            allSites.add(s);
        }
        List<Cms.Site> collected =
                MobileDetailRoutePicker.collectSearchableCandidates(
                        allSites,
                        "site_2",
                        new LinkedHashSet<>(Collections.singletonList("site_1")),
                        "site_23");
        check(
                collected.size() == 23
                        && "site_2".equals(collected.get(0).key)
                        && collected.stream().anyMatch(s -> "site_20".equals(s.key)),
                "#1A: collectSearchableCandidates keeps all non-changeable sites & >16 sites (23/23) with preferred site first");

        // 1B. Title match scoring handles sequels, Roman numerals, year suffixes, and filters spam
        Cms.Video vExact = makePlayable("1", "泥面人 (2026)", "L1");
        Cms.Video vRoman = makePlayable("2", "沙丘Ⅱ", "L1");
        Cms.Video vSpam = makePlayable("3", "完全无关的热门广告", "L1");
        Cms.Video vComic = makePlayable("4", "沙丘2 动态漫", "L1");
        check(
                MobileDetailRoutePicker.computeDetailMatchScore("泥面人", vExact, "普通源") >= 80
                        && MobileDetailRoutePicker.computeDetailMatchScore("沙丘2", vRoman, "普通源")
                                >= 90
                        && MobileDetailRoutePicker.computeDetailMatchScore("沙丘2", vSpam, "普通源") == 0
                        && MobileDetailRoutePicker.computeDetailMatchScore("沙丘2", vComic, "普通源")
                                == 0,
                "#1B: computeDetailMatchScore matches year/Roman variants and rejects unrelated spam & dynamic comics");

        // 1C. CuratedSourceRace.streamFind delivers first hit immediately AND keeps streaming
        // others
        CuratedSourceRace.clearCache();
        List<Cms.Site> streamSites = allSites.subList(0, 5);
        ExecutorService coord = Executors.newSingleThreadExecutor();
        ExecutorService pool = Executors.newFixedThreadPool(5);
        try {
            final CountDownLatch firstLatch = new CountDownLatch(1);
            final CountDownLatch doneLatch = new CountDownLatch(1);
            final AtomicLong firstAtMs = new AtomicLong();
            final AtomicInteger streamedCount = new AtomicInteger();
            final List<CuratedSourceRace.Match> completedList =
                    Collections.synchronizedList(new ArrayList<>());
            final long startMs = System.currentTimeMillis();

            CuratedSourceRace.streamFind(
                    streamSites,
                    coord,
                    pool,
                    site -> {
                        if ("site_0".equals(site.key)) {
                            Thread.sleep(60);
                            return new CuratedSourceRace.Match(
                                    site, makePlayable("v0", "泥面人", "直链A", "直链B"), 100);
                        }
                        if ("site_1".equals(site.key)) {
                            Thread.sleep(240);
                            return new CuratedSourceRace.Match(
                                    site, makePlayable("v1", "泥面人", "夸克4K"), 95);
                        }
                        if ("site_2".equals(site.key)) {
                            Thread.sleep(380);
                            return new CuratedSourceRace.Match(
                                    site, makePlayable("v2", "泥面人", "高速线路"), 90);
                        }
                        Thread.sleep(100);
                        return null;
                    },
                    3000L,
                    5000L,
                    new CuratedSourceRace.StreamListener() {
                        @Override
                        public void onMatch(CuratedSourceRace.Match match, boolean isFirst) {
                            streamedCount.incrementAndGet();
                            if (isFirst) {
                                firstAtMs.set(System.currentTimeMillis() - startMs);
                                firstLatch.countDown();
                            }
                        }

                        @Override
                        public void onProgress(int completed, int total, int matchedCount) {}

                        @Override
                        public void onComplete(List<CuratedSourceRace.Match> allMatches) {
                            completedList.addAll(allMatches);
                            doneLatch.countDown();
                        }
                    });

            check(
                    firstLatch.await(2, TimeUnit.SECONDS) && firstAtMs.get() < 300,
                    "#1C: streamFind delivers first playable source immediately ("
                            + firstAtMs.get()
                            + "ms)");
            check(
                    doneLatch.await(3, TimeUnit.SECONDS)
                            && streamedCount.get() == 3
                            && completedList.size() == 3,
                    "#1C: streamFind continues discovering alternative sources without cancelling after first hit (3/3)");

            // Multi-match cache per depot
            for (CuratedSourceRace.Match m : completedList) {
                CuratedSourceRace.putMultiCached(11, "__current__", "泥面人", m);
            }
            List<CuratedSourceRace.Match> cached =
                    CuratedSourceRace.getAllCached(11, "__current__", "泥面人");
            check(
                    cached.size() == 3 && "site_0".equals(cached.get(0).site.key),
                    "#1C: multi-match cache stores & ranks all discovered playable sources per depot");
        } finally {
            coord.shutdownNow();
            pool.shutdownNow();
            CuratedSourceRace.clearCache();
        }

        // 1D. Cascading selection policy: sub-depot or source without specific line -> pull all
        // routes
        check(
                MobileDetailRoutePicker.resolveSelectionMode("depot:1", "", -1)
                                == MobileDetailRoutePicker.MODE_DEPOT_ALL_ROUTES
                        && MobileDetailRoutePicker.resolveSelectionMode("depot:1", "site_1", -1)
                                == MobileDetailRoutePicker.MODE_SOURCE_ALL_ROUTES
                        && MobileDetailRoutePicker.resolveSelectionMode("depot:1", "site_1", 2)
                                == MobileDetailRoutePicker.MODE_SPECIFIC_LINE,
                "#1D: resolveSelectionMode defaults to all-routes pull when choosing sub-depot or source without a line");

        // 1E. Static wiring checks
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String pickerSrc = readUtf8(new File(srcRoot, "MobileDetailRoutePicker.java"));
        check(
                detailSrc.contains("MobileDetailRoutePicker.showPopover(")
                        && detailSrc.contains("detail-inline-switch-route")
                        && !detailSrc.contains(
                                "sourceTopClickTarget.setOnClickListener(\n                            v -> a.crossSearch(")
                        && !detailSrc.contains("crossBtn.setOnClickListener(v -> a.crossSearch(")
                        && pickerSrc.contains("detail-route-popover")
                        && pickerSrc.contains("detail-route-depots")
                        && pickerSrc.contains("detail-route-sites")
                        && pickerSrc.contains("detail-route-lines")
                        && pickerSrc.contains("detail-route-pull-all"),
                "#1E wiring: Detail route switching opens Ceramic cascading popover instead of jumping to Search page");
    }

    private static void test2_BorderlessRatingsAndCompleteMetadata(File srcRoot) throws Exception {
        // 2A. Compact borderless score formatters + preserved full formatters
        check(
                "8.9".equals(MobileRatingBadges.formatCompactDoubanScore(8.9))
                        && "8.5".equals(MobileRatingBadges.formatCompactTmdbScore(8.5))
                        && "84".equals(MobileRatingBadges.formatCompactMdblistScore(84))
                        && "93%".equals(MobileRatingBadges.formatCompactRtScore(93))
                        && "7.3".equals(MobileRatingBadges.formatCompactImdbScore(7.3))
                        && "豆瓣 8.9".equals(MobileRatingBadges.formatDoubanScore(8.9)),
                "#2A: MobileRatingBadges provides compact borderless numeric scores while keeping full accessibility formatters");

        // 2B. TMDB ISO country localization
        check(
                "美国".equals(TmdbService.localizeCountryCode("US"))
                        && "中国大陆".equals(TmdbService.localizeCountryCode("CN"))
                        && "中国香港".equals(TmdbService.localizeCountryCode("HK"))
                        && "中国台湾".equals(TmdbService.localizeCountryCode("TW"))
                        && "英国".equals(TmdbService.localizeCountryCode("GB"))
                        && "日本".equals(TmdbService.localizeCountryCode("JP"))
                        && "韩国".equals(TmdbService.localizeCountryCode("KR"))
                        && "美国 / 英国".equals(TmdbService.localizeOriginCountryCsv("US,GB", 2)),
                "#2B: TmdbService localizes ISO 3166-1 country codes to Chinese names cleanly");

        // 2C. Douban Rexxar metadata extraction (arrays + card_subtitle fallback)
        JSONObject rexxarJson =
                new JSONObject()
                        .put("year", "2026")
                        .put("countries", new JSONArray().put("美国").put("英国"))
                        .put("genres", new JSONArray().put("恐怖").put("惊悚"))
                        .put("is_tv", false);
        ImmersivePoster.DoubanMeta dm1 =
                ImmersivePoster.DoubanMeta.fromRexxarJson(rexxarJson, false);
        check(
                dm1 != null
                        && "2026".equals(dm1.year)
                        && "美国 / 英国".equals(dm1.countries)
                        && "恐怖 / 惊悚".equals(dm1.genres)
                        && "电影".equals(dm1.category),
                "#2C: ImmersivePoster extracts year, countries, genres, and category from Douban Rexxar JSON");

        JSONObject cardSubJson =
                new JSONObject().put("card_subtitle", "2024 / 日本 / 动画 奇幻 / 导演").put("is_tv", true);
        ImmersivePoster.DoubanMeta dm2 =
                ImmersivePoster.DoubanMeta.fromRexxarJson(cardSubJson, true);
        check(
                dm2 != null
                        && "2024".equals(dm2.year)
                        && "日本".equals(dm2.countries)
                        && dm2.genres.contains("动画")
                        && "动漫".equals(dm2.category),
                "#2C: ImmersivePoster falls back to Douban card_subtitle for year/country/genre/anime category");

        // 2D. Unified DetailMetadata suppresses "未知" and fills Country, Category, and Genres
        Cms.Video cmsUnknown = new Cms.Video();
        cmsUnknown.title = "泥面人";
        cmsUnknown.year = "2026";
        cmsUnknown.area = "未知";
        cmsUnknown.tag = "电影";
        cmsUnknown.genre = "";

        MobileDetailScreen.DetailMetadata mTmdb =
                MobileDetailScreen.resolveDetailMetadata(
                        cmsUnknown, "2026", "US,GB", "恐怖 / 惊悚", true, false, "", "", "", "", 1);
        check(
                "2026".equals(mTmdb.year)
                        && "美国 / 英国".equals(mTmdb.country)
                        && !mTmdb.country.contains("未知")
                        && "电影".equals(mTmdb.category)
                        && Arrays.asList("恐怖", "惊悚").equals(mTmdb.genres),
                "#2D: resolveDetailMetadata replaces CMS '未知' area with localized TMDB countries + category + genres");

        MobileDetailScreen.DetailMetadata mDouban =
                MobileDetailScreen.resolveDetailMetadata(
                        cmsUnknown, "", "", "", false, false, "2026", "中国大陆", "剧情 / 悬疑", "电视剧", 24);
        check(
                "中国大陆".equals(mDouban.country)
                        && "电视剧".equals(mDouban.category)
                        && "剧情 · 悬疑".equals(mDouban.genresLine())
                        && "共24集".equals(mDouban.remarks),
                "#2D: resolveDetailMetadata backfills Country, Category, Genres from Douban when TMDB key absent");

        MobileDetailScreen.DetailMetadata mOnlyUnknown =
                MobileDetailScreen.resolveDetailMetadata(
                        cmsUnknown, "", "", "", false, false, "", "", "", "", 1);
        check(
                mOnlyUnknown.country.isEmpty() && MobileDetailScreen.isPlaceholderMeta("未知"),
                "#2D: resolveDetailMetadata omits placeholder '未知' cleanly when no upstream country exists");

        // 2E. Static wiring checks for borderless ratings & original icons
        String badgesSrc = readUtf8(new File(srcRoot, "MobileRatingBadges.java"));
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        int createStart = badgesSrc.indexOf("static LinearLayout createBadgePill(");
        int createEnd = badgesSrc.indexOf("private static int brandTintForKind(", createStart);
        String createBody =
                (createStart >= 0 && createEnd > createStart)
                        ? badgesSrc.substring(createStart, createEnd)
                        : "";
        check(
                createBody.contains("item.setBackground(null);")
                        && !createBody.contains("MobileTheme.outlinedBg(")
                        && badgesSrc.contains("drawImdbIcon")
                        && badgesSrc.contains("KIND_IMDB")
                        && detailSrc.contains("refreshHeroMeta.run()")
                        && detailSrc.contains("detail-hero-genres"),
                "#2E wiring: MobileRatingBadges renders borderless custom-icon ratings and MobileDetailScreen live-refreshes hero metadata");
    }

    private static void test3_CeramicTopBarAndSmoothInlineTransition(File srcRoot)
            throws Exception {
        MobileTheme.Palette light = MobileTheme.forState(false, 0);
        MobileTheme.Palette dark = MobileTheme.forState(true, 0);
        check(
                MobileTheme.ceramicControlInk(light) == 0xFF111827
                        && MobileTheme.ceramicControlInk(dark) == 0xFFF5F7FA
                        && MobileTheme.ceramicControlElevationDp(light) > 0f
                        && MobileTheme.ceramicControlElevationDp(dark) > 0f,
                "#3A: MobileTheme exposes Day/Night Ceramic control ink and HWUI shadow tokens");

        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String sheetSrc = readUtf8(new File(srcRoot, "InlineDetailSheet.java"));
        String inlineSrc = readUtf8(new File(srcRoot, "MobileInlinePlayer.java"));
        String themeSrc = readUtf8(new File(srcRoot, "MobileTheme.java"));
        check(
                themeSrc.contains("class CeramicChromeDrawable")
                        && detailSrc.contains("MobileTheme.ceramicControlBg(a, 999f)")
                        && !detailSrc.contains("a.glass(backBtn, 999)")
                        && !detailSrc.contains("MobileTheme.unifiedChromeBg("),
                "#3B wiring: MobileDetailScreen top bar is fully unified to Ceramic chrome with zero liquid glass");
        check(
                sheetSrc.contains("void open(View body, boolean animateEntrance)")
                        && inlineSrc.contains("void closeWithTransition()")
                        && detailSrc.contains(
                                "final boolean enteringInline = !lastPlayingInline && playingInline;")
                        && detailSrc.contains(
                                "inlineSheetRef[0].open(lowerBody, enteringInline && !reduced);"),
                "#3C wiring: Detail <-> Inline Mini-Player uses choreographed GPU entrance & exit transitions");
    }

    private static void test4_IndependentHudSlotsToggleAndSearchResilience(File srcRoot)
            throws Exception {
        // 4A. Fixed independent HUD slot geometry: each telemetry field has its own locked box
        int allMask =
                Prefs.HUD_PROGRESS
                        | Prefs.HUD_NET_SPEED
                        | Prefs.HUD_RESOLUTION
                        | Prefs.HUD_BATTERY
                        | Prefs.HUD_CLOCK;
        MobilePlayerOverlay.TelemetrySlotBounds vodBounds =
                MobilePlayerOverlay.computeIndependentSlotBounds(
                        allMask, false, 180, 140, 80, 96, 88, 16);
        MobilePlayerOverlay.TelemetrySlotBounds vodBoundsAfterSpeedSpike =
                MobilePlayerOverlay.computeIndependentSlotBounds(
                        allMask, false, 180, 140, 80, 96, 88, 16);
        check(
                vodBounds.progressLeftPx == 0
                        && vodBounds.progressWidthPx == 180
                        && vodBounds.netSpeedLeftPx == 196
                        && vodBounds.resolutionLeftPx == 352
                        && vodBounds.batteryLeftPx == 448
                        && vodBounds.clockLeftPx == 560
                        && vodBounds.totalWidthPx == 648
                        && vodBounds.clockLeftPx == vodBoundsAfterSpeedSpike.clockLeftPx
                        && vodBounds.batteryLeftPx == vodBoundsAfterSpeedSpike.batteryLeftPx
                        && vodBounds.totalWidthPx == vodBoundsAfterSpeedSpike.totalWidthPx,
                "#4A: Independent telemetry slot bounds keep non-overlapping fixed coordinates for all 5 fields");

        MobilePlayerOverlay.TelemetrySlotBounds liveBounds =
                MobilePlayerOverlay.computeIndependentSlotBounds(
                        allMask, true, 180, 140, 80, 96, 88, 16);
        check(
                liveBounds.progressLeftPx == -1
                        && liveBounds.netSpeedLeftPx == 0
                        && liveBounds.resolutionLeftPx == 156
                        && liveBounds.batteryLeftPx == 252
                        && liveBounds.clockLeftPx == 364,
                "#4A: Live playback omits progress slot cleanly while keeping remaining slots independent");

        check(
                "4K".equals(MobilePlayerOverlay.formatCompactResolution("4K 3840 × 2160"))
                        && "2K".equals(MobilePlayerOverlay.formatCompactResolution("2560x1440"))
                        && "1080P"
                                .equals(
                                        MobilePlayerOverlay.formatCompactResolution(
                                                "1080P 1920 × 1080"))
                        && "720P".equals(MobilePlayerOverlay.formatCompactResolution("1280 × 720"))
                        && "".equals(MobilePlayerOverlay.formatCompactResolution("分辨率未知"))
                        && MobilePlayerOverlay.computeWatermarkTopOffsetForPinnedBadges(
                                        MobilePlayerOverlay.WATERMARK_POS_TOP_LEFT, true, 48, 6)
                                == 54
                        && MobilePlayerOverlay.computeWatermarkTopOffsetForPinnedBadges(
                                        MobilePlayerOverlay.WATERMARK_POS_BOTTOM_LEFT, true, 48, 6)
                                == 0,
                "#4A: Compact resolution formatter and pinned-badge watermark clearance verified");

        // 4B. Independent toggle for showing floating telemetry after HUD hides + Prefs bitmask 63
        check(
                MobilePlayerOverlay.isKeepVisibleAfterHudHide(false)
                        && !MobilePlayerOverlay.isKeepVisibleAfterHudHide(true)
                        && !MobilePlayerOverlay.shouldShowCornerHud(
                                false, allMask, false, false, false, true)
                        && !MobilePlayerOverlay.shouldShowCornerHud(
                                false, allMask, false, true, false, true)
                        && MobilePlayerOverlay.shouldShowCornerHud(
                                true, allMask, false, true, false, true)
                        && MobilePlayerOverlay.shouldShowCornerHud(
                                false, allMask, false, false, false, false)
                        && Integer.valueOf(63)
                                .equals(Prefs.sanitizeMobileSetting(Prefs.PLAYER_CORNER_HUD, 63))
                        && Integer.valueOf(63)
                                .equals(
                                        Prefs.sanitizeMobileSetting(
                                                Prefs.PLAYER_CORNER_HUD_SAVED_MASK, 63)),
                "#4B: HUD-hidden persistence switch & Prefs bitmask range [0..63] (with HUD_PROGRESS=32) verified");

        String overlaySrc = readUtf8(new File(srcRoot, "MobilePlayerOverlay.java"));
        String chromeSrc = readUtf8(new File(srcRoot, "PlayerChrome.java"));
        String controlsSrc = readUtf8(new File(srcRoot, "PlaybackControls.java"));
        String settingsSrc = readUtf8(new File(srcRoot, "MobileSettingsScreen.java"));
        String indexSrc = readUtf8(new File(srcRoot, "MobileSettingsIndex.java"));
        check(
                overlaySrc.contains("applyFixedTelemetrySlotWidths(")
                        && overlaySrc.contains("Prefs.PLAYER_CORNER_HUD_FOLLOW_CONTROLS")
                        && !overlaySrc.contains(
                                "adjustingPosition,\n                        false))")
                        && chromeSrc.contains("mobileNarrowStatusHost")
                        && chromeSrc.contains("mobileResolutionView")
                        && chromeSrc.contains("mobileBatterySlot")
                        && chromeSrc.contains("&& !followControlsHide")
                        && controlsSrc.contains("\"HUD 隐藏后保持显示\"")
                        && settingsSrc.contains("\"HUD 隐藏后保持显示\"")
                        && indexSrc.contains("hud隐藏后"),
                "#4B wiring: Fixed HUD slots, narrow-screen HUD docking, persistentClock gating, and HUD-hidden toggle wired across Player & Settings");

        // 4C. Search reliability: no negative empty-result caching, honor SEARCH_TIMEOUT, empty
        // JSON list detection, and searchFast UA/DoH resilience
        List<Cms.Video> oneHit = Collections.singletonList(makePlayable("v1", "泥面人", "高速线路"));
        check(
                !MobileSearchPage.shouldCacheSiteSearchResult(null)
                        && !MobileSearchPage.shouldCacheSiteSearchResult(Collections.emptyList())
                        && MobileSearchPage.shouldCacheSiteSearchResult(oneHit)
                        && MobileSearchPage.computePerSourceTimeoutMs(12, 80) == 12_000L
                        && MobileSearchPage.computePerSourceTimeoutMs(25, 80) == 25_000L
                        && MobileSearchPage.computePerSourceTimeoutMs(5, 80) == 10_000L,
                "#4C: MobileSearchPage skips negative empty-result caching and honors configured SEARCH_TIMEOUT");

        check(
                CspEngine.isBlankOrEmptyPayload(null)
                        && CspEngine.isBlankOrEmptyPayload("")
                        && CspEngine.isBlankOrEmptyPayload("   ")
                        && CspEngine.isBlankOrEmptyPayload("{\"list\":[]}")
                        && CspEngine.isBlankOrEmptyPayload("{\"code\":1,\"list\":[]}")
                        && !CspEngine.isBlankOrEmptyPayload(
                                "{\"list\":[{\"vod_id\":\"1\",\"vod_name\":\"泥面人\"}]}"),
                "#4C: CspEngine.isBlankOrEmptyPayload treats empty JSON list payloads as empty so !quick / 3-arg fallback executes");

        String cmsSrc = readUtf8(new File(srcRoot, "Cms.java"));
        String searchSrc = readUtf8(new File(srcRoot, "MobileSearchPage.java"));
        check(
                cmsSrc.contains("new String[] {MOBILE_USER_AGENT, TVBOX_USER_AGENT}")
                        && cmsSrc.contains("RequestScope.boundedTimeoutMs(9000, 2000)")
                        && searchSrc.contains("if (shouldCacheSiteSearchResult(immutable))"),
                "#4C wiring: Cms searchFast preserves TVBOX_USER_AGENT & 9s read budget, MobileSearchPage guards SITE_SEARCH_CACHE");
    }
}
