package com.pilipala.marcomovie;

import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Pure-JVM regression suite for the 5 Android Mobile fixes:
 *
 * <ol>
 *   <li>MPV cached playback freeze (~20 min): SDR initial vo=gpu, local cache=no &amp; TS lavf
 *       fflags, VideoFreezeWatchdog 2-stage recovery, and MediaDiskCache active-entry protection.
 *   <li>Home vertical scroll flicker/jitter: lightweight status bar polarity update, hero polarity
 *       hysteresis, posture relayout no-op guard, and non-relayout return-to-top visibility.
 *   <li>Series detail &amp; per-episode still scraping: CMS tag/episode parsing, season-aware smart
 *       TMDB matching, TMDB manual scrape candidates, episode number resolution, and still refresh.
 *   <li>Inline mini-player portrait short-drama aspect retention across episode switches.
 *   <li>Search page left source sidebar activation on standard Android phone widths.
 * </ol>
 */
public final class MobileBugfixWave2Checks {
    private static int passed;

    private static void check(boolean ok, String label) {
        if (!ok) throw new AssertionError("FAILED: " + label);
        passed++;
        System.out.println("PASS: " + label);
    }

    private static String readUtf8(File file) throws Exception {
        return new String(Files.readAllBytes(file.toPath()), StandardCharsets.UTF_8);
    }

    private static void writeBytes(File f, int size) throws Exception {
        byte[] data = new byte[size];
        try (FileOutputStream out = new FileOutputStream(f)) {
            out.write(data);
        }
    }

    private static void deleteTree(File f) {
        if (f == null || !f.exists()) return;
        if (f.isDirectory()) {
            File[] list = f.listFiles();
            if (list != null) {
                for (File child : list) deleteTree(child);
            }
        }
        f.delete();
    }

    public static void main(String[] args) throws Exception {
        File repoRoot = args != null && args.length > 0 ? new File(args[0]) : new File(".");
        File srcRoot = new File(repoRoot, "android-mobile/src/main/java/com/pilipala/marcomovie");

        checkBug1MpvAndDiskCache(srcRoot);
        checkBug2HomeFlicker(srcRoot);
        checkBug3SeriesAndEpisodeScrape(srcRoot);
        checkBug4InlinePortraitAspect(srcRoot);
        checkBug5SearchSidebar();
        checkDonationQrInApp(repoRoot, srcRoot);
        checkBug6AutoScrollCatalogPagination(srcRoot);

        System.out.println("ALL PASS (" + passed + " mobile bugfix wave-2 checks)");
    }

    private static String sha256Hex(File file) throws Exception {
        MessageDigest md = MessageDigest.getInstance("SHA-256");
        byte[] digest = md.digest(Files.readAllBytes(file.toPath()));
        StringBuilder sb = new StringBuilder(digest.length * 2);
        for (byte b : digest) {
            sb.append(String.format(java.util.Locale.ROOT, "%02x", b & 0xFF));
        }
        return sb.toString();
    }

    private static void checkDonationQrInApp(File repoRoot, File srcRoot) throws Exception {
        File wechatAsset =
                new File(
                        repoRoot,
                        "android-mobile/src/main/assets/" + MobileAuthorNotice.DONATE_WECHAT_ASSET);
        File alipayAsset =
                new File(
                        repoRoot,
                        "android-mobile/src/main/assets/" + MobileAuthorNotice.DONATE_ALIPAY_ASSET);
        check(
                wechatAsset.isFile()
                        && "bdd17706be7c0925cec3a93c3a5484a82a4a2cf2c1231ab23204b89254d0c045"
                                .equals(sha256Hex(wechatAsset))
                        && alipayAsset.isFile()
                        && "2c231a2f751c9640f9271da3941114967e1a78cc75d02919f6e5c3e4345a12a9"
                                .equals(sha256Hex(alipayAsset)),
                "Donate: bundled WeChat & Alipay QR assets exist and match official SHA-256 digests");
        check(
                "xx阳".equals(MobileAuthorNotice.DONATE_PAYEE_MASKED_NAME)
                        && MobileAuthorNotice.DONATE_PAYEE_VERIFY_TITLE.contains("xx阳")
                        && MobileAuthorNotice.DONATE_PAYEE_VERIFY_DETAIL.contains("xx阳")
                        && MobileAuthorNotice.DONATE_MESSAGE.contains("业余时间独立开发")
                        && MobileAuthorNotice.DONATE_MESSAGE.contains("同样珍贵")
                        && MobileAuthorNotice.DONATE_NOTICE_COMPACT.contains("永久免费")
                        && MobileAuthorNotice.DONATE_WECHAT_ASSET.equals(
                                MobileAuthorNotice.resolveDonateAssetPath(false))
                        && MobileAuthorNotice.DONATE_ALIPAY_ASSET.equals(
                                MobileAuthorNotice.resolveDonateAssetPath(true))
                        && MobileAuthorNotice.resolveDonateSaveFileName(false).endsWith(".jpg")
                        && MobileAuthorNotice.resolveDonateSaveFileName(true).endsWith(".jpg"),
                "Donate: preserves original heartfelt copy, payee xx阳 verification, and asset helpers");
        String noticeSrc = readUtf8(new File(srcRoot, "MobileAuthorNotice.java"));
        String settingsSrc = readUtf8(new File(srcRoot, "MobileSettingsScreen.java"));
        check(
                noticeSrc.contains("static void showDonationSheet(")
                        && noticeSrc.contains("buildPayeeVerifyBanner(")
                        && noticeSrc.contains("buildDonationQrShowcaseCard(")
                        && noticeSrc.contains("showZoomedQrDialog(")
                        && noticeSrc.contains("saveDonateQrToGallery(")
                        && settingsSrc.contains("MobileAuthorNotice.showDonationSheet(a)"),
                "Donate: in-app QR sheet, payee banner, zoom, gallery save and Settings entry wired");
    }

    private static void checkBug1MpvAndDiskCache(File srcRoot) throws Exception {
        // 1A: SDR starts on vo=gpu even when HDR tone-mapping pref is enabled
        check(
                "gpu".equals(MpvPlayer.selectInitialVo(true, false, false)),
                "Bug1: SDR starts on vo=gpu even with HDR tone-mapping preference enabled");
        check(
                "gpu-next".equals(MpvPlayer.selectInitialVo(true, false, true)),
                "Bug1: preflight HDR/Dolby Vision selects vo=gpu-next up front");
        check(
                "gpu-next".equals(MpvPlayer.selectInitialVo(false, true, false)),
                "Bug1: Anime4K shader selects vo=gpu-next up front");
        check(
                "gpu-next".equals(MpvPlayer.selectVo(true, false))
                        && "gpu".equals(MpvPlayer.selectVo(false, false)),
                "Bug1: legacy selectVo contract remains intact");

        // 1B: Local cached media uses zero-copy SDR hwdec, decoded loadfile paths, bounded async
        // cache with cache-pause=no, and B-frame-safe lavf fflags (no +igndts)
        check(
                "mediacodec,mediacodec-copy"
                                .equals(
                                        MpvPlayer.selectInitialHwdecMode(
                                                0, false, true, false, "", ""))
                        && "mediacodec-copy"
                                .equals(
                                        MpvPlayer.selectInitialHwdecMode(
                                                0, false, true, true, "", ""))
                        && "mediacodec-copy"
                                .equals(
                                        MpvPlayer.selectInitialHwdecMode(
                                                0, true, false, false, "", ""))
                        && "no".equals(
                                MpvPlayer.selectInitialHwdecMode(2, false, true, false, "", "")),
                "Bug1: SDR cached/online streams start on zero-copy mediacodec while HDR/Anime4K/SW keep copy/no");
        check(
                MpvPlayer.isLocalMediaUri("file:///storage/emulated/0/Android/data/cache/ep1.m3u8")
                        && MpvPlayer.isLocalMediaUri("/data/user/0/cache/video.ts")
                        && MpvPlayer.shouldDisableMpvCachePause("file:///cache/ep1.mp4")
                        && !MpvPlayer.shouldDisableMpvCachePause("https://cdn.example/ep1.mp4")
                        && MpvPlayer.resolveLocalDemuxerBufferBytes(true) == 16 * 1024 * 1024
                        && MpvPlayer.resolveLocalDemuxerBufferBytes(false) == 8 * 1024 * 1024,
                "Bug1: local cached media keeps bounded async demuxer cache with cache-pause=no");
        check(
                "/storage/emulated/0/Movies/逐玉 第01集+特典.hls/master.m3u8"
                                .equals(
                                        MpvPlayer.resolveMpvLoadTarget(
                                                "file:///storage/emulated/0/Movies/%E9%80%90%E7%8E%89%20%E7%AC%AC01%E9%9B%86+%E7%89%B9%E5%85%B8.hls/master.m3u8"))
                        && "https://cdn.example/video%201.m3u8"
                                .equals(
                                        MpvPlayer.resolveMpvLoadTarget(
                                                "https://cdn.example/video%201.m3u8")),
                "Bug1: file:// URIs with CJK/spaces/plus decode to raw local paths for FFmpeg HLS/file demuxers");
        check(
                "fflags=+genpts+discardcorrupt"
                        .equals(
                                MpvPlayer.resolveLavfDemuxerOptions(
                                        "file:///storage/emulated/0/offline/ep1/index.m3u8")),
                "Bug1: local cached HLS sets genpts+discardcorrupt without B-frame-breaking +igndts");
        check(
                "fflags=+genpts+discardcorrupt"
                        .equals(MpvPlayer.resolveLavfDemuxerOptions("/cache/offline/ep1.ts")),
                "Bug1: local cached MPEG-TS sets genpts+discardcorrupt without +igndts");
        check(
                "skip_estimate_duration_from_pts=1"
                                .equals(
                                        MpvPlayer.resolveLavfDemuxerOptions(
                                                "http://127.0.0.1:6677/proxy/movie.iso"))
                        && ""
                                .equals(
                                        MpvPlayer.resolveLavfDemuxerOptions(
                                                "https://cdn.example/ep1.mkv")),
                "Bug1: ISO and remote MKV lavf options preserved");

        // 1C: VideoFreezeWatchdog 2-stage detection & recovery
        MpvPlayer.VideoFreezeWatchdog wd = new MpvPlayer.VideoFreezeWatchdog();
        check(
                wd.evaluate(1000L, true, true, false, 1200.0, 24.0, true, 0L, true, false)
                        == MpvPlayer.VideoFreezeWatchdog.ACTION_NONE,
                "Bug1: watchdog baseline healthy tick returns NONE");
        check(
                wd.evaluate(3000L, true, true, false, 1202.0, 24.0, true, 0L, true, false)
                        == MpvPlayer.VideoFreezeWatchdog.ACTION_NONE,
                "Bug1: watchdog normal 24fps playback returns NONE");
        // Audio advances while video fps drops to 0.0 for >= 5s on vo=gpu-next
        check(
                wd.evaluate(5000L, true, true, false, 1204.0, 0.0, true, 12L, true, false)
                        == MpvPlayer.VideoFreezeWatchdog.ACTION_NONE,
                "Bug1: watchdog starts stall window at t=5s");
        check(
                wd.evaluate(8000L, true, true, false, 1207.0, 0.0, true, 25L, true, false)
                        == MpvPlayer.VideoFreezeWatchdog.ACTION_NONE,
                "Bug1: watchdog waits for 5s continuous stall before firing");
        check(
                wd.evaluate(10500L, true, true, false, 1209.5, 0.0, true, 40L, true, false)
                        == MpvPlayer.VideoFreezeWatchdog.ACTION_FALLBACK_VO_GPU,
                "Bug1: watchdog Stage 1 downgrades vo=gpu-next to vo=gpu");
        // Cooldown window ignores immediate tick
        check(
                wd.evaluate(13000L, true, true, false, 1212.0, 0.0, true, 55L, false, false)
                        == MpvPlayer.VideoFreezeWatchdog.ACTION_NONE,
                "Bug1: watchdog respects post-recovery cooldown");
        // Still frozen after cooldown -> Stage 2 escalates error for Media3 takeover
        check(
                wd.evaluate(17000L, true, true, false, 1216.0, 0.0, true, 70L, false, false)
                        == MpvPlayer.VideoFreezeWatchdog.ACTION_NONE,
                "Bug1: watchdog starts Stage 2 window after cooldown");
        check(
                wd.evaluate(22500L, true, true, false, 1221.5, 0.0, true, 100L, false, false)
                        == MpvPlayer.VideoFreezeWatchdog.ACTION_ESCALATE_ERROR,
                "Bug1: watchdog Stage 2 escalates to Media3 fallback if still frozen");

        // Paused or buffering (no time-pos advance) never triggers false positive
        MpvPlayer.VideoFreezeWatchdog wdPause = new MpvPlayer.VideoFreezeWatchdog();
        wdPause.evaluate(1000L, true, true, false, 100.0, 0.0, true, 0L, false, false);
        check(
                wdPause.evaluate(9000L, true, true, false, 100.0, 0.0, true, 0L, false, false)
                        == MpvPlayer.VideoFreezeWatchdog.ACTION_NONE,
                "Bug1: watchdog never false-triggers while buffering with stationary time-pos");

        // On vo=gpu directly, Stage 1 recycles VO
        MpvPlayer.VideoFreezeWatchdog wdGpu = new MpvPlayer.VideoFreezeWatchdog();
        wdGpu.evaluate(1000L, true, true, false, 500.0, 24.0, true, 0L, false, false);
        wdGpu.evaluate(3000L, true, true, false, 502.0, 0.0, true, 10L, false, false);
        check(
                wdGpu.evaluate(8500L, true, true, false, 507.5, 0.0, true, 45L, false, false)
                        == MpvPlayer.VideoFreezeWatchdog.ACTION_RECYCLE_VO,
                "Bug1: watchdog Stage 1 recycles vo when already on vo=gpu");

        // 1D: MediaDiskCache protects active session meta.json and prunes oldest blocks first
        File tempRoot = Files.createTempDirectory("marco-diskcache-active-").toFile();
        try {
            MediaDiskCache cache = new MediaDiskCache(tempRoot, 5000L);
            String proxyUrl =
                    cache.register(
                            "https://cdn.example/active-video.mp4",
                            Collections.<String, String>emptyMap());
            String sid = proxyUrl.substring(proxyUrl.indexOf("/kcache/") + 8);
            int q = sid.indexOf('?');
            if (q >= 0) sid = sid.substring(0, q);
            MediaDiskCache.Session activeSession = cache.getSession(sid);
            check(activeSession != null, "Bug1: registered MediaDiskCache session retrievable");

            File staleDir = new File(tempRoot, "stale_old_entry");
            staleDir.mkdirs();
            File staleMeta = new File(staleDir, "meta.json");
            writeBytes(staleMeta, 128);
            writeBytes(new File(staleDir, "b_0.bin"), 4000);
            staleMeta.setLastModified(1000L);

            File activeDir = new File(tempRoot, activeSession.cacheKey);
            activeDir.mkdirs();
            File activeMeta = new File(activeDir, "meta.json");
            writeBytes(activeMeta, 128);
            File b0 = new File(activeDir, "b_0.bin");
            File b1 = new File(activeDir, "b_1.bin");
            File b2 = new File(activeDir, "b_2.bin");
            File b3 = new File(activeDir, "b_3.bin");
            writeBytes(b0, 2000);
            writeBytes(b1, 2000);
            writeBytes(b2, 2000);
            writeBytes(b3, 2000);

            cache.trimIfNeeded();
            check(!staleDir.exists(), "Bug1: trimIfNeeded evicts inactive stale cache directory");
            check(
                    activeDir.isDirectory() && activeMeta.isFile(),
                    "Bug1: trimIfNeeded preserves active playback directory and meta.json");
            check(
                    !b0.exists() && !b1.exists() && b2.isFile() && b3.isFile(),
                    "Bug1: trimIfNeeded prunes oldest blocks first while keeping newest active blocks");
            check(
                    cache.totalCachedBytes() <= 5000L,
                    "Bug1: trimIfNeeded still honors maxBytes cap after active block pruning");
        } finally {
            deleteTree(tempRoot);
        }

        String mpvSrc = readUtf8(new File(srcRoot, "MpvPlayer.java"));
        check(
                mpvSrc.contains("MPVLib.setOptionString(\"framedrop\", \"vo\")")
                        && mpvSrc.contains("selectInitialVo(hdrToneMappingActive, anime4kActive")
                        && mpvSrc.contains("selectInitialHwdecMode(")
                        && mpvSrc.contains("rebindAttachedSurfaceVo(")
                        && mpvSrc.contains("hasValidAttachedSurface()")
                        && mpvSrc.contains("resolveMpvLoadTarget(mediaUri)")
                        && !mpvSrc.contains("+igndts")
                        && !mpvSrc.contains("largeViewportChange")
                        && mpvSrc.contains("MPVLib.observeProperty(\"estimated-vf-fps\"")
                        && mpvSrc.contains("MPVLib.observeProperty(\"vo-delayed-frame-count\"")
                        && mpvSrc.contains("MPV_VIDEO_FREEZE_DETECTED"),
                "Bug1: MpvPlayer wires framedrop, zero-copy SDR hwdec, decoded load target, safe EGL rebind, and freeze watchdog");
    }

    private static void checkBug2HomeFlicker(File srcRoot) throws Exception {
        // Hysteresis around 0.38..0.46 of heroHeight (1000px -> 380..460px deadband)
        check(
                MobileHomePage.computeHeroHeaderOverState(400, 1000, null)
                        && !MobileHomePage.computeHeroHeaderOverState(450, 1000, null),
                "Bug2: initial hero header polarity splits cleanly at 44%");
        check(
                MobileHomePage.computeHeroHeaderOverState(450, 1000, Boolean.TRUE)
                        && !MobileHomePage.computeHeroHeaderOverState(460, 1000, Boolean.TRUE),
                "Bug2: scrolling down stays overHero across 44%..45.9% hysteresis band");
        check(
                !MobileHomePage.computeHeroHeaderOverState(400, 1000, Boolean.FALSE)
                        && MobileHomePage.computeHeroHeaderOverState(379, 1000, Boolean.FALSE),
                "Bug2: scrolling up waits until <38% before flipping back to overHero");

        // Posture relayout guard skips redundant hero teardown when dimensions did not change
        check(
                !MobileHomePage.shouldRebuildHeroForPosture(
                        MobilePostureLayout.HeroLayoutMode.PORTRAIT_CENTERED,
                        1080,
                        1320,
                        MobilePostureLayout.HeroLayoutMode.PORTRAIT_CENTERED,
                        1080,
                        1321),
                "Bug2: posture relayout skips hero teardown when mode and size are unchanged");
        check(
                MobileHomePage.shouldRebuildHeroForPosture(
                                MobilePostureLayout.HeroLayoutMode.PORTRAIT_CENTERED,
                                1080,
                                1320,
                                MobilePostureLayout.HeroLayoutMode.BOOK_LEFT_ART_RIGHT_DECK,
                                1080,
                                1320)
                        && MobileHomePage.shouldRebuildHeroForPosture(
                                MobilePostureLayout.HeroLayoutMode.PORTRAIT_CENTERED,
                                1080,
                                1320,
                                MobilePostureLayout.HeroLayoutMode.PORTRAIT_CENTERED,
                                1080,
                                1500),
                "Bug2: posture relayout still rebuilds hero on real mode or dimension change");

        String homeSrc = readUtf8(new File(srcRoot, "MobileHomePage.java"));
        String mainSrc = readUtf8(new File(srcRoot, "MainActivity.java"));
        String shellSrc = readUtf8(new File(srcRoot, "MobileRootShell.java"));
        check(
                !homeSrc.contains("a.applyMobileSystemBars(")
                        && homeSrc.contains("a.updateMobileStatusBarIconPolarity("),
                "Bug2: MobileHomePage scroll listeners use lightweight updateMobileStatusBarIconPolarity");
        check(
                mainSrc.contains(
                        "void updateMobileStatusBarIconPolarity(boolean forceLightStatusIcons)"),
                "Bug2: MainActivity exposes lightweight status bar icon polarity updater");
        check(
                !shellSrc.contains("toTop.setVisibility(View.GONE)")
                        && shellSrc.contains("scrollActivePageToTop"),
                "Bug2: MobileRootShell avoids mid-fling return-to-top GONE relayout (delegated to Dynamic Pill Brand card)");
    }

    private static void checkBug3SeriesAndEpisodeScrape(File srcRoot) throws Exception {
        // 3A: CMS Chinese category tags
        check(
                "tv".equals(TmdbService.classifyCmsTagKind("国产剧"))
                        && "tv".equals(TmdbService.classifyCmsTagKind("美剧"))
                        && "tv".equals(TmdbService.classifyCmsTagKind("韩剧"))
                        && "tv".equals(TmdbService.classifyCmsTagKind("国产动漫"))
                        && "tv".equals(TmdbService.classifyCmsTagKind("大陆综艺"))
                        && "tv".equals(TmdbService.classifyCmsTagKind("爽文短剧"))
                        && "movie".equals(TmdbService.classifyCmsTagKind("科幻片"))
                        && "movie".equals(TmdbService.classifyCmsTagKind("动作片"))
                        && "".equals(TmdbService.classifyCmsTagKind("")),
                "Bug3: CMS regional/genre tags classify accurately into tv/movie");

        // 3B: Strict query recognizes real CMS Chinese tags & EP01/EP02 lines while rejecting
        // 1080p/4K
        Cms.Video cnDrama = new Cms.Video();
        cnDrama.title = "庆余年 第二季 [4K]";
        cnDrama.tag = "国产剧";
        cnDrama.year = "2024";
        cnDrama.remarks = "全36集";
        Cms.Line dramaLine = new Cms.Line();
        Cms.Episode ep1 = new Cms.Episode();
        ep1.name = "EP01";
        Cms.Episode ep2 = new Cms.Episode();
        ep2.name = "EP02";
        dramaLine.episodes.add(ep1);
        dramaLine.episodes.add(ep2);
        cnDrama.lines.add(dramaLine);

        TmdbService.SmartDetailQuery smart = TmdbService.buildSmartDetailQuery(cnDrama);
        check(
                smart != null
                        && "庆余年".equals(smart.title)
                        && "tv".equals(smart.preferredType)
                        && smart.season == 2
                        && "2024".equals(smart.year),
                "Bug3: buildSmartDetailQuery strips [4K], extracts base title and Season 2");

        // Season 2 CMS year (2024) matches TMDB Season 1 first_air_date (2019-11-26)
        JSONObject qynTmdb =
                new JSONObject()
                        .put("id", 95594)
                        .put("name", "庆余年")
                        .put("original_name", "庆余年")
                        .put("first_air_date", "2019-11-26")
                        .put("vote_count", 180)
                        .put("backdrop_path", "/qyn_bg.jpg");
        JSONObject unrelated =
                new JSONObject()
                        .put("id", 99999)
                        .put("name", "完全不相关剧集")
                        .put("first_air_date", "2024-05-01")
                        .put("vote_count", 500);
        JSONObject picked =
                TmdbService.pickSmartDetailHit(
                        smart, new JSONArray().put(unrelated).put(qynTmdb), "tv");
        check(
                picked == qynTmdb,
                "Bug3: smart matcher accepts Season 2 CMS year against TMDB Season 1 first_air_date");

        // Rejects unrelated low-confidence hits
        JSONObject garbage =
                TmdbService.pickSmartDetailHit(smart, new JSONArray().put(unrelated), "tv");
        check(garbage == null, "Bug3: smart matcher rejects unrelated candidates");

        // 3C: Episode number parsing for reversed/offset/named episodes
        Cms.Episode reversedEp = new Cms.Episode();
        reversedEp.name = "第36集";
        Cms.Episode s02e05 = new Cms.Episode();
        s02e05.name = "S02E05 决战";
        Cms.Episode previewEp = new Cms.Episode();
        previewEp.name = "第5集 预告";
        Cms.Episode bareEp = new Cms.Episode();
        bareEp.name = "04";
        Cms.Episode movieEp = new Cms.Episode();
        movieEp.name = "HD正片";
        check(
                MobileDetailScreen.resolveEpisodeNumberForStill(reversedEp, 0, 0) == 36
                        && MobileDetailScreen.resolveEpisodeNumberForStill(s02e05, 0, 1) == 6
                        && MobileDetailScreen.resolveEpisodeNumberForStill(bareEp, 9, 0) == 4
                        && MobileDetailScreen.resolveEpisodeNumberForStill(previewEp, 4, 0) == -1
                        && MobileDetailScreen.resolveEpisodeNumberForStill(movieEp, 0, 0) == 1,
                "Bug3: resolveEpisodeNumberForStill maps reversed, SxxExx+offset, bare, and skips previews");

        Map<Integer, TmdbService.EpisodeStill> epMap = new HashMap<>();
        epMap.put(
                36,
                new TmdbService.EpisodeStill(
                        36, "大结局", "剧情", "https://image.tmdb.org/t/p/w300/ep36.jpg", "", 45));
        JSONObject boundWork =
                new JSONObject()
                        .put(
                                "episodeStills",
                                new JSONObject()
                                        .put("4", "https://image.tmdb.org/t/p/w300/ep4.jpg"));
        check(
                "https://image.tmdb.org/t/p/w300/ep36.jpg"
                                .equals(
                                        MobileDetailScreen.resolveEpisodeStillUrl(
                                                36, epMap, boundWork))
                        && "https://image.tmdb.org/t/p/w300/ep4.jpg"
                                .equals(
                                        MobileDetailScreen.resolveEpisodeStillUrl(
                                                4, epMap, boundWork))
                        && MobileDetailScreen.resolveEpisodeStillUrl(-1, epMap, boundWork)
                                .isEmpty(),
                "Bug3: resolveEpisodeStillUrl uses live TMDB map and boundWork episodeStills fallback");

        // 3D: MobileScrapeDialog parses TMDB candidates cleanly
        List<JSONObject> tmdbCandidates = new ArrayList<>();
        MobileScrapeDialog.parseTmdb(
                null,
                new JSONObject()
                        .put(
                                "results",
                                new JSONArray()
                                        .put(
                                                new JSONObject()
                                                        .put("id", 95594)
                                                        .put("media_type", "tv")
                                                        .put("name", "庆余年")
                                                        .put("first_air_date", "2019-11-26")
                                                        .put("poster_path", "/p.jpg")
                                                        .put("overview", "范闲的故事"))
                                        .put(
                                                new JSONObject()
                                                        .put("id", 11)
                                                        .put("media_type", "person")
                                                        .put("name", "张若昀"))),
                tmdbCandidates);
        check(
                tmdbCandidates.size() == 1
                        && "tmdb".equals(tmdbCandidates.get(0).optString("provider"))
                        && "tv".equals(tmdbCandidates.get(0).optString("kind"))
                        && "2019".equals(tmdbCandidates.get(0).optString("year"))
                        && MobileScrapeDialog.label(tmdbCandidates.get(0)).contains("TMDB"),
                "Bug3: MobileScrapeDialog parses TMDB candidates and formats TMDB source label");

        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String chromeSrc = readUtf8(new File(srcRoot, "PlayerChrome.java"));
        String controlsSrc = readUtf8(new File(srcRoot, "PlaybackControls.java"));
        check(
                detailSrc.contains("refreshEpisodeTmdbStills(")
                        && detailSrc.contains("TmdbService.enrichDetailByBindingAsync(")
                        && detailSrc.contains("refreshSynopsisFromTmdb[0].run()")
                        && detailSrc.contains("holder.bindMetadata(")
                        && detailSrc.contains("ep-card-overview:")
                        && detailSrc.contains("showEpisodeSynopsisSheet(")
                        && chromeSrc.contains("MobileDetailScreen.resolveActiveEpisodeTitle(")
                        && controlsSrc.contains("MobileDetailScreen.resolveActiveEpisodeTitle("),
                "Bug3: MobileDetailScreen live-refreshes episode titles/overviews/stills and PlayerChrome/PlaybackControls surface them");

        // 3E: Netdisk filenames + per-episode title/overview scraping & Bangumi overview extraction
        Cms.Episode kdEp = new Cms.Episode();
        kdEp.name = "【韩剧】 12";
        Cms.Episode netdiskEp = new Cms.Episode();
        netdiskEp.name = "[1.74GB] F- 07.mp4";
        Cms.Episode mkvEp = new Cms.Episode();
        mkvEp.name = "我的有罪之人.S01E03.2160p.mkv";
        check(
                MobileDetailScreen.resolveEpisodeNumberForStill(kdEp, 0, 0) == 12
                        && MobileDetailScreen.resolveEpisodeNumberForStill(netdiskEp, 0, 0) == 7
                        && MobileDetailScreen.resolveEpisodeNumberForStill(mkvEp, 0, 0) == 3,
                "Bug3E: resolveEpisodeNumberForStill extracts real episode numbers from netdisk filenames");

        check(
                TmdbService.isGenericEpisodeTitle("第 1 集")
                        && TmdbService.isGenericEpisodeTitle("Episode 1")
                        && !TmdbService.isGenericEpisodeTitle("暴露危机")
                        && "暴露危机".equals(TmdbService.mergeEpisodeTitleText("暴露危机", "Episode 1"))
                        && "暴露危机".equals(TmdbService.mergeEpisodeTitleText("第 1 集", "暴露危机"))
                        && "第 1 集".equals(TmdbService.mergeEpisodeTitleText("第 1 集", "Episode 1")),
                "Bug3E: TmdbService preserves real zh-CN titles and upgrades generic placeholders cleanly");

        Map<Integer, TmdbService.EpisodeStill> richMap = new HashMap<>();
        richMap.put(
                1,
                new TmdbService.EpisodeStill(
                        1,
                        "暴露危机",
                        "泰刚集团下任接班人尹伊俊常务的秘书被发现遭人杀害。",
                        "https://image.tmdb.org/t/p/w300/ep1.jpg",
                        "2026-10-19",
                        62));
        String epTitle1 =
                MobileDetailScreen.resolveEpisodeDisplayTitle(
                        1, "第 1 集 · 【韩剧】 01", true, richMap, null, "我的有罪之人", "【韩剧】 01");
        String epOv1 =
                MobileDetailScreen.resolveEpisodeDisplayOverview(
                        1, richMap, null, "我的有罪之人", "【韩剧】 01");
        String subMeta1 =
                MobileDetailScreen.formatEpisodeCardSubMeta(
                        "2026 · ", 1, 1, true, "4K", richMap.get(1));
        JSONObject bgmOvs =
                MobileScrapeDialog.episodeOverviews(
                        new JSONObject()
                                .put(
                                        "data",
                                        new JSONArray()
                                                .put(
                                                        new JSONObject()
                                                                .put("type", 0)
                                                                .put("ep", 2)
                                                                .put("name_cn", "双面人生")
                                                                .put("desc", "白天秘书夜晚刑警"))));
        JSONObject boundWithOv =
                new JSONObject()
                        .put("kind", "tv")
                        .put("title", "我的有罪之人")
                        .put("episodeOverviews", bgmOvs);
        check(
                "暴露危机".equals(epTitle1)
                        && epOv1.contains("尹伊俊")
                        && "第1集 · 62分钟 · 4K".equals(subMeta1)
                        && "白天秘书夜晚刑警".equals(bgmOvs.optString("2"))
                        && "白天秘书夜晚刑警"
                                .equals(
                                        MobileSeriesScrape.episodeOverview(
                                                boundWithOv, "我的有罪之人", "第2集")),
                "Bug3E: resolves per-episode titles, synopses, runtimes, and Bangumi overviews end-to-end");
    }

    private static void checkBug4InlinePortraitAspect(File srcRoot) throws Exception {
        // Episode 1 portrait short drama (720x1280) inside 1080x607 half-screen inline stage
        VideoAspectPolicy.LayoutPlan ep1 =
                MobileInlinePlayer.resolveInlineAspectPlan(
                        1080, 607, 720, 1280, VideoAspectPolicy.MODE_FIT, false, true, 1080, 607);
        check(
                ep1 != null && ep1.viewWidth == 341 && ep1.viewHeight == 607,
                "Bug4: portrait short drama Episode 1 fits cleanly at 341x607 inside 1080x607 stage");

        // Episode switch transient: inlineVideoWidth/Height reset to 0 before onVideoSizeChanged
        VideoAspectPolicy.LayoutPlan switching =
                MobileInlinePlayer.resolveInlineAspectPlan(
                        1080,
                        607,
                        0,
                        0,
                        VideoAspectPolicy.MODE_FIT,
                        false,
                        true,
                        ep1.viewWidth,
                        ep1.viewHeight);
        check(
                switching != null && switching.viewWidth == 341 && switching.viewHeight == 607,
                "Bug4: switching episodes preserves 341x607 instead of stretching to 1080x607");

        // Once Episode 2 reports its real portrait dimensions -> exact 341x607
        VideoAspectPolicy.LayoutPlan ep2Portrait =
                MobileInlinePlayer.resolveInlineAspectPlan(
                        1080, 607, 720, 1280, VideoAspectPolicy.MODE_FIT, false, true, 341, 607);
        check(
                ep2Portrait != null
                        && ep2Portrait.viewWidth == 341
                        && ep2Portrait.viewHeight == 607,
                "Bug4: Episode 2 portrait dimensions lock exact 341x607 aspect");

        // Switching to a landscape episode (1280x720) snaps cleanly back to full 16:9 width
        VideoAspectPolicy.LayoutPlan ep2Landscape =
                MobileInlinePlayer.resolveInlineAspectPlan(
                        1080, 607, 1280, 720, VideoAspectPolicy.MODE_FIT, false, true, 341, 607);
        check(
                ep2Landscape != null
                        && Math.abs(ep2Landscape.viewWidth - 1080) <= 1
                        && ep2Landscape.viewHeight == 607,
                "Bug4: switching from portrait to landscape snaps cleanly to 16:9 stage width");

        // Explicit stretch mode still fills stage
        VideoAspectPolicy.LayoutPlan stretched =
                MobileInlinePlayer.resolveInlineAspectPlan(
                        1080,
                        607,
                        0,
                        0,
                        VideoAspectPolicy.MODE_FILL_STRETCH,
                        false,
                        true,
                        341,
                        607);
        check(
                stretched != null && stretched.viewWidth == 1080 && stretched.viewHeight == 607,
                "Bug4: MODE_FILL_STRETCH still expands intentionally");

        String inlineSrc = readUtf8(new File(srcRoot, "MobileInlinePlayer.java"));
        String movieSrc = readUtf8(new File(srcRoot, "MoviePlayer.java"));
        check(
                inlineSrc.contains("videoArea.isInLayout() || surfaceView.isInLayout()")
                        && inlineSrc.contains("videoArea.post(this::applyInlineAspect);")
                        && inlineSrc.contains("mp.setSurfaceSize(liveW, liveH);")
                        && inlineSrc.indexOf("mp.setSurfaceSize(liveW, liveH);")
                                < inlineSrc.indexOf("mp.setSurface(renderSurface);"),
                "Bug4: MobileInlinePlayer sets surfaceSize before setSurface and guards layout churn");
        check(
                movieSrc.contains("private void notifyCurrentVideoSizeIfValid()")
                        && movieSrc.contains("notifyCurrentVideoSizeIfValid();"),
                "Bug4: MoviePlayer replays valid video size on listener bind, STATE_READY, and first frame");
    }

    private static void checkBug5SearchSidebar() {
        check(
                MobileLargeScreenPolicy.searchSidebarDp(328, true) == 84,
                "Bug5: 360dp phone (stageDp=328) activates 84dp left search sidebar");
        check(
                MobileLargeScreenPolicy.searchSidebarDp(352, true) == 96
                        && MobileLargeScreenPolicy.searchSidebarDp(360, true) == 96,
                "Bug5: 384dp-392dp phones activate 96dp left search sidebar");
        check(
                MobileLargeScreenPolicy.searchSidebarDp(640, true) == 124
                        && MobileLargeScreenPolicy.searchSidebarDp(900, true) == 156,
                "Bug5: foldable and tablet widths keep 124dp/156dp left sidebar");
        check(
                MobileLargeScreenPolicy.searchSidebarDp(360, false) == 0
                        && MobileLargeScreenPolicy.searchSidebarDp(900, false) == 0,
                "Bug5: disabling search sidebar preference hides left rail on all widths");
        check(
                MobileLargeScreenPolicy.searchSidebarDp(260, true) == 0,
                "Bug5: extreme narrow multi-window sliver (<280dp) falls back to top filter bar");
        check(
                MobileLargeScreenPolicy.searchColumns(328 - 84 - 4, 1f) == 2,
                "Bug5: 360dp phone with 84dp sidebar still renders 2 poster columns cleanly");
    }

    private static void checkBug6AutoScrollCatalogPagination(File srcRoot) throws Exception {
        // 1. Cms.listing parses explicit pagecount, total/limit fallback, XML recordcount/pagesize, and omitted pagecount
        Cms.Listing explicitJson =
                Cms.listing("{\"page\":1,\"pagecount\":5,\"list\":[{\"vod_id\":\"1\",\"vod_name\":\"片1\"}]}");
        Cms.Listing derivedJson =
                Cms.listing("{\"page\":1,\"total\":95,\"limit\":20,\"list\":[{\"vod_id\":\"2\",\"vod_name\":\"片2\"}]}");
        Cms.Listing omittedJson =
                Cms.listing("{\"page\":1,\"list\":[{\"vod_id\":\"3\",\"vod_name\":\"片3\"}]}");
        Cms.Listing derivedXml =
                Cms.listing(
                        "<?xml version=\"1.0\"?><rss><list page=\"1\" recordcount=\"45\" pagesize=\"20\">"
                                + "<video><id>x1</id><name>片X</name></video></list></rss>");
        check(
                explicitJson.pageCount == 5
                        && explicitJson.hasExplicitPageCount
                        && derivedJson.pageCount == 5
                        && derivedJson.hasExplicitPageCount
                        && omittedJson.pageCount == 1
                        && !omittedJson.hasExplicitPageCount
                        && derivedXml.pageCount == 3
                        && derivedXml.hasExplicitPageCount,
                "Bug6: Cms.listing parses explicit pagecount, derives pages from total/limit & XML recordcount/pagesize, and flags omitted pagecount");

        // 2. resolveHomeListingWithOrigin remembers first-category fallback ID for seamless page 2+ on 推荐
        SourceEngine fallbackEng =
                new SourceEngine() {
                    @Override
                    public String home() {
                        return "{\"class\":[{\"type_id\":\"cat_movie\",\"type_name\":\"电影\"}]}";
                    }

                    @Override
                    public String category(String categoryId, int page) {
                        return "{\"page\":"
                                + page
                                + ",\"pagecount\":12,\"list\":[{\"vod_id\":\"m1\",\"vod_name\":\"示例电影\",\"vod_pic\":\"https://img.example/1.jpg\"}]}";
                    }

                    @Override
                    public String detail(String videoId) {
                        return "{\"list\":[]}";
                    }

                    @Override
                    public String search(String keyword, int page) {
                        return "{\"list\":[]}";
                    }

                    @Override
                    public boolean requiresExternalRuntime() {
                        return false;
                    }
                };
        String fbHomeRaw = fallbackEng.home();
        MobileHomePage.ResolvedHomeListing resolved =
                MobileHomePage.resolveHomeListingWithOrigin(
                        fallbackEng, fbHomeRaw, Cms.categories(fbHomeRaw));
        check(
                resolved.fromFirstCategoryFallback
                        && "cat_movie".equals(resolved.effectiveCategoryId)
                        && resolved.listing.pageCount == 12
                        && resolved.listing.videos.size() == 1,
                "Bug6: resolveHomeListingWithOrigin captures first-category fallback ID for infinite pagination on 推荐");

        // 3. Auto-pagination decision gate & bottom scroll proximity
        check(
                MobileHomePage.canAutoLoadNextPage(false, true, false, false, false, 1, 5, true, false, 20)
                        && !MobileHomePage.canAutoLoadNextPage(false, true, false, false, false, 5, 5, true, false, 20)
                        && MobileHomePage.canAutoLoadNextPage(false, true, false, false, false, 1, 1, false, true, 12)
                        && !MobileHomePage.canAutoLoadNextPage(false, true, false, false, false, 1, 1, false, false, 12)
                        && !MobileHomePage.canAutoLoadNextPage(true, true, false, false, false, 1, 5, true, true, 20)
                        && !MobileHomePage.canAutoLoadNextPage(false, true, true, false, false, 1, 5, true, true, 20)
                        && !MobileHomePage.canAutoLoadNextPage(false, true, false, true, false, 1, 5, true, true, 20)
                        && !MobileHomePage.canAutoLoadNextPage(false, true, false, false, true, 1, 5, true, true, 20),
                "Bug6: canAutoLoadNextPage gates explicit pages, implicit spider probing, config sites, in-flight, exhausted, and failed states");

        check(
                !MobileHomePage.isNearScrollBottom(0, 800, 3000, 400)
                        && MobileHomePage.isNearScrollBottom(1900, 800, 3000, 400)
                        && MobileHomePage.isNearScrollBottom(0, 1400, 1100, 400)
                        && !MobileHomePage.isNearScrollBottom(0, 0, 3000, 400),
                "Bug6: isNearScrollBottom triggers near bottom and fills short viewports on tall tablets");

        // 4. Cross-page deduplication stops looping spiders immediately
        java.util.Set<String> seen = new java.util.HashSet<>();
        Cms.Video v1 = new Cms.Video();
        v1.id = "v1";
        v1.title = "片一";
        Cms.Video v2 = new Cms.Video();
        v2.id = "v2";
        v2.title = "片二";
        Cms.Video v1Dup = new Cms.Video();
        v1Dup.id = "v1";
        v1Dup.title = "片一";
        List<Cms.Video> page1Fresh =
                MobileHomePage.filterUnseenVideos(java.util.Arrays.asList(v1, v2), seen);
        List<Cms.Video> page2Repeat =
                MobileHomePage.filterUnseenVideos(java.util.Arrays.asList(v1Dup, v2), seen);
        check(
                page1Fresh.size() == 2 && page2Repeat.isEmpty(),
                "Bug6: filterUnseenVideos deduplicates cross-page repeats so looping sources stop paginating");

        // 5. Static wiring: no manual Load More buttons in MobileHomePage or PersonalNetdiskBrowser
        String homeSrc = readUtf8(new File(srcRoot, "MobileHomePage.java"));
        String netdiskSrc = readUtf8(new File(srcRoot, "PersonalNetdiskBrowser.java"));
        check(
                !homeSrc.contains("\"加载更多影片\"")
                        && !homeSrc.contains("\"加载更多 (\"")
                        && homeSrc.contains("maybeAutoLoadNextPageRef[0].run()")
                        && homeSrc.contains("\"grid-row-spacer\"")
                        && !netdiskSrc.contains("\"加载下一页（当前第 \"")
                        && netdiskSrc.contains("MobileHomePage.isNearScrollBottom("),
                "Bug6 wiring: MobileHomePage & PersonalNetdiskBrowser auto-paginate on downward scroll without manual load-more buttons and preserve flush multi-column rows");
    }
}
