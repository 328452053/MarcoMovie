package com.pilipala.marcomovie;

import android.net.Uri;
import androidx.media3.common.Format;
import androidx.media3.common.MimeTypes;
import androidx.media3.common.util.ParsableByteArray;
import androidx.media3.datasource.ByteArrayDataSource;
import androidx.media3.datasource.DataSpec;
import androidx.media3.extractor.DefaultExtractorInput;
import androidx.media3.extractor.Extractor;
import androidx.media3.extractor.ExtractorOutput;
import androidx.media3.extractor.PositionHolder;
import androidx.media3.extractor.SeekMap;
import androidx.media3.extractor.TrackOutput;
import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * End-to-end regression suite for the 5 Android Mobile user feedback items:
 * <ol>
 *   <li>Module Management Bottom Sheet ({@link MobileModuleManagerSheet}, settings search index &amp;
 *       on-demand CatPaw/Python/JS/JAR runtime management)
 *   <li>Bilibili session-scoped playback reliability (active inline/mini/detail engine protection,
 *       ephemeral {@code detail_v1} cache bypass, script {@code /proxy} MPD sniff, CDN headers &amp;
 *       1-shot fresh detail retry)
 *   <li>Inline small-window player gestures ({@link PlayerGestureStateMachine} swipe seek,
 *       brightness/volume swipe, {@code >=350ms} long-press speed boost + lock, expanded SeekBar
 *       drag)
 *   <li>Engine consistency ({@code /hls.m3u8} &amp; {@code /seg.<ext>} routes, MPV
 *       {@code allowed_extensions=ALL}, 250ms surface-attach load deferral, TextureView pre-switch)
 *   <li>Blu-ray ISO Dual-Layer Dolby Vision Profile 7 -&gt; Profile 8.1 RPU conversion &amp; BDAV
 *       PID {@code 0x1011}+{@code 0x1015} merger.
 * </ol>
 */
public final class MobileUserFeedbacks2026Checks {
    private static int passed;

    private static void check(boolean condition, String label) {
        if (!condition) {
            throw new AssertionError("FAILED: " + label);
        }
        passed++;
    }

    public static void main(String[] args) throws Exception {
        if (args.length < 1) {
            throw new IllegalArgumentException("Expected android-mobile java source root");
        }
        Path srcDir = Paths.get(args[0]);

        verifyItem1MobileModuleManager(srcDir);
        verifyItem2MobileBilibiliReliability(srcDir);
        verifyItem3MobileInlineGesturesAndSeekBar(srcDir);
        verifyItem4MobileMpvEngineConsistency(srcDir);
        verifyItem5MobileDolbyVisionIsoProfile7To81();
        verifyItem6MobileSubscriptionRefreshEffectiveness(srcDir);
        verifyItem7ShortDramaReturnIntroHandoffAndInlineHudAutoHide(srcDir);
        verifyItem8SeamlessBranchingBlurayIsoMplsAndM2tsRestamper();
        verifyItem9CustomDanmakuApiCompatibilityAndProbe();
        verifyItem10BlurayIsoSubtitleLanguagesAndStyling();
        verifyItem11PlaybackInfoSheetLandscapeWindowBounds(srcDir);
        verifyItem12WalletLiftedCardNoEdgeClip(srcDir);
        verifyItem13MpvDolbyVisionVoGpuBlueScreenFix(srcDir);
        verifyItem14ContinueWatchingDanmakuImeAndPipCrash(srcDir);

        System.out.println("MobileUserFeedbacks2026Checks: ALL " + passed + " CHECKS PASSED");
    }

    private static void verifyItem1MobileModuleManager(Path srcDir) throws Exception {
        Cms.Config cfg =
                Cms.parseConfig(
                        "{"
                                + "\"spider\":\"https://example.com/spider.jar;md5;0123456789abcdef0123456789abcdef\","
                                + "\"sites\":["
                                + "{\"key\":\"cp1\",\"name\":\"猫源站\",\"type\":3,\"api\":\"catpaw://0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef/site\"},"
                                + "{\"key\":\"py1\",\"name\":\"B站Py\",\"type\":3,\"api\":\"https://example.com/bili.py\"},"
                                + "{\"key\":\"dr1\",\"name\":\"DRPY站\",\"type\":3,\"api\":\"csp_Drpy\",\"ext\":\"https://example.com/rule.js\"},"
                                + "{\"key\":\"jar1\",\"name\":\"JAR站\",\"type\":3,\"api\":\"csp_AppYsV2\"},"
                                + "{\"key\":\"cms1\",\"name\":\"直连站\",\"type\":1,\"api\":\"https://example.com/api.php/provide/vod/\"}"
                                + "]}",
                        "https://example.com/config.json");
        MobileModuleManagerSheet.RequirementSummary req =
                MobileModuleManagerSheet.analyzeConfigRequirements(cfg);
        check(
                req.totalSites == 5
                        && req.catpawSites == 1
                        && req.pythonSites == 1
                        && req.jsDrpySites == 1
                        && req.jarSpiderSites == 1
                        && req.distinctJarDeclarations == 1,
                "MobileModuleManagerSheet classifies CatPaw, Python, JS/DRPY and JAR sites");

        List<MobileSettingsIndex.Entry> hitsCat = MobileSettingsIndex.search("猫源", false, false);
        List<MobileSettingsIndex.Entry> hitsMod = MobileSettingsIndex.search("模块管理", false, false);
        boolean foundCat = false;
        boolean foundMod = false;
        for (MobileSettingsIndex.Entry e : hitsCat) {
            if ("ms-module-manager".equals(e.key)) foundCat = true;
        }
        for (MobileSettingsIndex.Entry e : hitsMod) {
            if ("ms-module-manager".equals(e.key)) foundMod = true;
        }
        check(foundCat && foundMod, "MobileSettingsIndex finds ms-module-manager by 猫源 and 模块管理");

        String settingsSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileSettingsScreen.java")),
                        StandardCharsets.UTF_8);
        String pickerSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("SourcePicker.java")),
                        StandardCharsets.UTF_8);
        check(
                settingsSrc.contains("ms-module-manager")
                        && pickerSrc.contains("source-mobile-module-manager"),
                "MobileSettingsScreen and SourcePicker expose 模块管理 entry points");
    }

    private static void verifyItem2MobileBilibiliReliability(Path srcDir) throws Exception {
        Cms.Site biliSite = new Cms.Site();
        biliSite.key = "bili_js";
        biliSite.name = "B站影视";
        biliSite.api = "https://example.com/bili.js";
        check(
                SourceController.isEphemeralDetailSite(biliSite),
                "Mobile Bilibili site bypasses stale detail_v1 disk cache");
        check(
                SourceController.hasEphemeralDetailUrls(
                        "{\"list\":[{\"vod_play_url\":\"P1$http://127.0.0.1:19876/proxy?do=bili&siteKey=11223344\"}]}"),
                "Mobile loopback /proxy detail URLs bypass detail_v1 disk cache");
        check(
                !MoviePlayer.isBinaryNetdiskLoopbackProxy(
                        "http://127.0.0.1:19876/proxy?do=bili&bvid=BV1xx"),
                "Mobile loopback /proxy?do=bili is eligible for sniffMime DASH <MPD> detection");
        check(
                MoviePlayer.isBinaryNetdiskLoopbackProxy(
                        "http://127.0.0.1:19876/proxy?do=baidu&fsid=1"),
                "Mobile binary netdisk /proxy?do=baidu stays excluded from sniffMime");

        Map<String, String> headers = new HashMap<>();
        MoviePlayer.applyDefaultOriginHeaders(
                "https://cn-gdgz-fx-01-01.bilivideo.com/upgcxcode/99/88/77.m4s?upsig=123", headers);
        check(
                "https://www.bilibili.com/".equals(headers.get("Referer"))
                        && headers.get("User-Agent") != null,
                "Mobile auto-injects Bilibili Referer and User-Agent on bilivideo CDN");
        check(
                !MediaDiskCache.isCacheableDirectUrl(
                        "https://cn-gdgz-fx-01-01.bilivideo.com/upgcxcode/99/88/77.m4s", ""),
                "Mobile excludes signed bilivideo URLs from MediaDiskCache");

        String inlineSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileInlinePlayer.java")),
                        StandardCharsets.UTF_8);
        String pbCtrlSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("PlaybackController.java")),
                        StandardCharsets.UTF_8);
        check(
                inlineSrc.contains("_freshDetailRetried")
                        && inlineSrc.contains("SourceController.invalidateCachedDetail")
                        && !pbCtrlSrc.contains(
                                "BiliPlayback.offer(a, site, line, ep, () -> resolvePlayer"),
                "Mobile removes pre-play BiliPlayback block and wires 1-shot fresh detail retry");
    }

    private static void verifyItem3MobileInlineGesturesAndSeekBar(Path srcDir) throws Exception {
        final float[] boostedSpeed = {0f};
        final float[] restoredSpeed = {0f};
        PlayerGestureStateMachine sm =
                new PlayerGestureStateMachine(
                        new PlayerGestureStateMachine.ListenerAdapter() {
                            @Override
                            public void onSpeedBoostStart(float speed, int detentIndex) {
                                boostedSpeed[0] = speed;
                            }

                            @Override
                            public void onSpeedBoostEnd(float restored, boolean cancelled) {
                                restoredSpeed[0] = restored;
                            }
                        });
        PlayerGestureStateMachine.Env env = new PlayerGestureStateMachine.Env();
        env.density = 2.0f;
        env.screenWidthPx = 800;
        env.screenHeightPx = 450;
        env.systemGestureInsetLeftPx = 16;
        env.systemGestureInsetRightPx = 16;
        env.systemInsetTopPx = 8;
        env.systemInsetBottomPx = 8;
        env.prepared = true;
        env.playing = true;
        env.durationMs = 120_000;
        env.userNormalSpeed = 1.0f;

        sm.onPointerDown(0, 1, 400f, 220f, 1000L, env);
        sm.onPointerMove(0, 1, 480f, 222f, 1040L, env);
        check(
                sm.getState() == PlayerGestureStateMachine.State.HORIZONTAL_SEEK,
                "Horizontal swipe in small-window player enters HORIZONTAL_SEEK");
        sm.onPointerUp(0, 480f, 222f, 1080L, env);

        sm.onPointerDown(0, 1, 700f, 220f, 2000L, env);
        sm.onPointerMove(0, 1, 702f, 130f, 2040L, env);
        check(
                sm.getState() == PlayerGestureStateMachine.State.VERTICAL_VOLUME,
                "Vertical right-side swipe in small-window player enters VERTICAL_VOLUME");
        sm.onPointerUp(0, 702f, 130f, 2080L, env);

        sm.onPointerDown(0, 1, 400f, 220f, 3000L, env);
        sm.onTick(3380L);
        check(
                sm.getState() == PlayerGestureStateMachine.State.LONG_PRESS_SPEED
                        && boostedSpeed[0] >= 1.9f,
                "350ms hold in small-window player enters LONG_PRESS_SPEED boost");
        sm.onPointerUp(0, 400f, 220f, 3500L, env);
        check(
                sm.getState() == PlayerGestureStateMachine.State.IDLE
                        && Math.abs(restoredSpeed[0] - 1.0f) < 0.01f,
                "Releasing long-press restores normal playback speed in small-window player");

        String inlineSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileInlinePlayer.java")),
                        StandardCharsets.UTF_8);
        check(
                inlineSrc.contains("class InlineGestureController")
                        && inlineSrc.contains("onSpeedBoostStart")
                        && inlineSrc.contains("TouchDelegate")
                        && inlineSrc.contains("requestDisallowInterceptTouchEvent(true)"),
                "MobileInlinePlayer wires InlineGestureController, long-press speed boost, and draggable SeekBar");
    }

    private static void verifyItem4MobileMpvEngineConsistency(Path srcDir) throws Exception {
        String playlist = HlsStreamProxy.register("https://vod.example.com/index.m3u8", null, true);
        check(
                playlist.contains("/hls.m3u8?")
                        && HlsStreamProxy.isHlsPlaylistPath("/hls.m3u8")
                        && HlsStreamProxy.isHlsSegmentPath("/seg.ts")
                        && "/seg.ts"
                                .equals(
                                        HlsStreamProxy.segmentRouteForUrl(
                                                "https://cdn.example.com/fake.png", false))
                        && "allowed_extensions=ALL"
                                .equals(MpvPlayer.resolveLavfDemuxerOptions(playlist))
                        && ""
                                .equals(
                                        MpvPlayer.resolveLavfDemuxerOptions(
                                                "file:///sdcard/local.mp4")),
                "Mobile HlsStreamProxy /hls.m3u8 + MpvPlayer allowed_extensions=ALL work together");

        String mpvSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MpvPlayer.java")),
                        StandardCharsets.UTF_8);
        String liveSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileLivePage.java")),
                        StandardCharsets.UTF_8);
        check(
                mpvSrc.contains("SURFACE_WAIT_FOR_LOAD_MS")
                        && liveSrc.contains("previewEngineMatchesPref"),
                "Mobile MpvPlayer defers loadfile until Surface attach and Live preview honors selected engine");
    }

    private static void verifyItem5MobileDolbyVisionIsoProfile7To81() throws Exception {
        byte[] p7Rbsp = buildProfile7MelRpuRbsp();
        byte[] p7AnnexB = DolbyVisionRpuConverter.wrapRbspAsAnnexBUnspec62(p7Rbsp);
        byte[] p81AnnexB =
                DolbyVisionRpuConverter.extractAndConvertRpuFromAnnexB(
                        p7AnnexB, 0, p7AnnexB.length);
        check(
                p81AnnexB != null && ((p81AnnexB[4] >> 1) & 0x3F) == 62,
                "Mobile DolbyVisionRpuConverter converts Profile 7 RPU to Profile 8.1 Annex-B NAL");

        byte[] m2ts = buildDualLayerM2ts(p7AnnexB);
        CapturingOut out = new CapturingOut();
        BdavM2tsExtractor extractor =
                new BdavM2tsExtractor(
                        androidx.media3.extractor.text.SubtitleParser.Factory.UNSUPPORTED);
        extractor.init(out);
        ByteArrayDataSource ds = new ByteArrayDataSource(m2ts);
        ds.open(new DataSpec(Uri.parse("http://127.0.0.1/mobile_uhd.m2ts")));
        DefaultExtractorInput input = new DefaultExtractorInput(ds, 0, m2ts.length);
        PositionHolder pos = new PositionHolder();
        int loops = 0;
        while (loops++ < 256) {
            int res = extractor.read(input, pos);
            if (res == Extractor.RESULT_END_OF_INPUT) break;
            if (res == Extractor.RESULT_SEEK) {
                long seekPos = pos.position;
                ByteArrayDataSource seekDs = new ByteArrayDataSource(m2ts);
                seekDs.open(
                        new DataSpec(
                                Uri.parse("http://127.0.0.1/mobile_uhd.m2ts"),
                                seekPos,
                                m2ts.length - seekPos));
                input = new DefaultExtractorInput(seekDs, seekPos, m2ts.length);
            }
        }

        CapturingTrack bl = out.tracks.get(0x1011);
        check(
                bl != null
                        && bl.format != null
                        && MimeTypes.VIDEO_DOLBY_VISION.equals(bl.format.sampleMimeType)
                        && bl.format.codecs != null
                        && bl.format.codecs.startsWith("dvhe.08.")
                        && !bl.samples.isEmpty(),
                "Mobile BdavM2tsExtractor merges PID 0x1011 + 0x1015 into video/dolby-vision dvhe.08.*");
    }

    private static byte[] buildMinimalDexJar(String marker) throws Exception {
        ByteArrayOutputStream bos = new ByteArrayOutputStream();
        try (java.util.zip.ZipOutputStream zos = new java.util.zip.ZipOutputStream(bos)) {
            zos.putNextEntry(new java.util.zip.ZipEntry("classes.dex"));
            zos.write(("dex\n035\0" + marker).getBytes(StandardCharsets.UTF_8));
            zos.closeEntry();
        }
        return bos.toByteArray();
    }

    private static void verifyItem6MobileSubscriptionRefreshEffectiveness(Path srcDir)
            throws Exception {
        // 1. Live loopback HTTP verification for Cms.fetchFreshImport + CspEngine spider.jar
        // refresh
        final java.util.concurrent.atomic.AtomicReference<String> lastCacheControl =
                new java.util.concurrent.atomic.AtomicReference<>("");
        final java.util.concurrent.atomic.AtomicReference<String> lastPragma =
                new java.util.concurrent.atomic.AtomicReference<>("");
        final java.util.concurrent.atomic.AtomicReference<byte[]> activeJarPayload =
                new java.util.concurrent.atomic.AtomicReference<>(buildMinimalDexJar("mob_jar_v1"));
        final java.util.concurrent.atomic.AtomicBoolean failJar503 =
                new java.util.concurrent.atomic.AtomicBoolean(false);

        try (java.net.ServerSocket server =
                new java.net.ServerSocket(0, 16, java.net.InetAddress.getByName("127.0.0.1"))) {
            final int port = server.getLocalPort();
            Thread acceptLoop =
                    new Thread(
                            () -> {
                                while (!server.isClosed()) {
                                    try (java.net.Socket sock = server.accept()) {
                                        sock.setSoTimeout(3000);
                                        java.io.BufferedReader reader =
                                                new java.io.BufferedReader(
                                                        new java.io.InputStreamReader(
                                                                sock.getInputStream(),
                                                                StandardCharsets.US_ASCII));
                                        String reqLine = reader.readLine();
                                        if (reqLine == null) continue;
                                        String cc = "";
                                        String pragma = "";
                                        String line;
                                        while ((line = reader.readLine()) != null
                                                && !line.isEmpty()) {
                                            int colon = line.indexOf(':');
                                            if (colon > 0) {
                                                String h = line.substring(0, colon).trim();
                                                String v = line.substring(colon + 1).trim();
                                                if ("Cache-Control".equalsIgnoreCase(h)) cc = v;
                                                else if ("Pragma".equalsIgnoreCase(h)) pragma = v;
                                            }
                                        }
                                        lastCacheControl.set(cc);
                                        lastPragma.set(pragma);
                                        java.io.OutputStream out = sock.getOutputStream();
                                        if (reqLine.contains("/spider.jar")) {
                                            if (failJar503.get()) {
                                                out.write(
                                                        "HTTP/1.1 503 Service Unavailable\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                                                                .getBytes(
                                                                        StandardCharsets.US_ASCII));
                                            } else {
                                                byte[] body = activeJarPayload.get();
                                                String hdr =
                                                        "HTTP/1.1 200 OK\r\nContent-Type: application/java-archive\r\nContent-Length: "
                                                                + body.length
                                                                + "\r\nConnection: close\r\n\r\n";
                                                out.write(hdr.getBytes(StandardCharsets.US_ASCII));
                                                out.write(body);
                                            }
                                        } else {
                                            byte[] body =
                                                    "{\"sites\":[{\"key\":\"m1\",\"name\":\"移动端鲜活源\",\"type\":1,\"api\":\"https://vod.example.com/api\"}]}"
                                                            .getBytes(StandardCharsets.UTF_8);
                                            String hdr =
                                                    "HTTP/1.1 200 OK\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: "
                                                            + body.length
                                                            + "\r\nConnection: close\r\n\r\n";
                                            out.write(hdr.getBytes(StandardCharsets.US_ASCII));
                                            out.write(body);
                                        }
                                        out.flush();
                                    } catch (Throwable ignored) {
                                    }
                                }
                            },
                            "mobile-refresh-test-http");
            acceptLoop.setDaemon(true);
            acceptLoop.start();

            String freshBody = Cms.fetchFreshImport("http://127.0.0.1:" + port + "/sub.json");
            check(
                    freshBody.contains("移动端鲜活源")
                            && lastCacheControl.get().toLowerCase().contains("no-cache")
                            && "no-cache".equalsIgnoreCase(lastPragma.get()),
                    "Mobile Cms.fetchFreshImport sends Cache-Control: no-cache and Pragma: no-cache");

            Path tmpRoot = Files.createTempDirectory("mobile-sub-refresh-test");
            java.io.File filesDir = tmpRoot.resolve("files").toFile();
            filesDir.mkdirs();
            String jarUrl = "http://127.0.0.1:" + port + "/spider.jar";
            java.io.File jarV1 = CspEngine.obtainFromFilesDir(null, filesDir, null, false, jarUrl);
            String shaV1 = CspEngine.digest(jarV1, "SHA-256");

            activeJarPayload.set(buildMinimalDexJar("mob_jar_v2_updated"));
            int invalidated = CspEngine.invalidateHttpJarSelectorsForRefresh(filesDir);
            java.io.File jarV2 = CspEngine.obtainFromFilesDir(null, filesDir, null, false, jarUrl);
            String shaV2 = CspEngine.digest(jarV2, "SHA-256");
            check(
                    invalidated == 1
                            && !shaV1.equals(shaV2)
                            && lastCacheControl.get().toLowerCase().contains("no-cache"),
                    "Mobile CspEngine.invalidateHttpJarSelectorsForRefresh re-downloads updated spider.jar");

            CspEngine.invalidateHttpJarSelectorsForRefresh(filesDir);
            failJar503.set(true);
            java.io.File fallbackJar =
                    CspEngine.obtainFromFilesDir(null, filesDir, null, false, jarUrl);
            check(
                    shaV2.equals(CspEngine.digest(fallbackJar, "SHA-256")),
                    "Mobile CspEngine restores last-good cached JAR if spider host returns 503");

            // 2. Volatile cache purge verification
            java.io.File cacheDir = tmpRoot.resolve("cache").toFile();
            for (String sub :
                    new String[] {"home_snap_v1", "detail_v1", "js-modules", "python-spiders"}) {
                java.io.File d = new java.io.File(cacheDir, sub);
                d.mkdirs();
                Files.write(
                        new java.io.File(d, "cached.dat").toPath(),
                        "stale".getBytes(StandardCharsets.UTF_8));
            }
            SourceController.purgeVolatileRefreshCaches(cacheDir);
            check(
                    !new java.io.File(cacheDir, "home_snap_v1").exists()
                            && !new java.io.File(cacheDir, "detail_v1").exists()
                            && !new java.io.File(cacheDir, "js-modules").exists()
                            && !new java.io.File(cacheDir, "python-spiders").exists(),
                    "Mobile purgeVolatileRefreshCaches clears home snapshots, details, JS, and Python caches");

            // 3A. Multi-warehouse (多仓) active child depot preservation + new depot sync
            java.io.File libDir = tmpRoot.resolve("mob-lib").toFile();
            libDir.mkdirs();
            ConfigLibrary lib = new ConfigLibrary(libDir);
            final String rootUrl = "https://duocang.example.com/root.json";
            final String c1Url = "https://duocang.example.com/child1.json";
            final String c2Url = "https://duocang.example.com/child2.json";
            final String c3Url = "https://duocang.example.com/child3.json";

            final Map<String, String> remote = new HashMap<>();
            remote.put(
                    rootUrl,
                    "{\"urls\":[{\"name\":\"一仓\",\"url\":\""
                            + c1Url
                            + "\"},{\"name\":\"二仓\",\"url\":\""
                            + c2Url
                            + "\"}]}");
            remote.put(
                    c1Url,
                    "{\"spider\":\"./c1.jar\",\"sites\":[{\"key\":\"c1_a\",\"name\":\"一仓线路\",\"type\":1,\"api\":\"https://c1.example.com/api\"}]}");
            remote.put(
                    c2Url,
                    "{\"spider\":\"./c2_v1.jar\",\"sites\":[{\"key\":\"c2_a\",\"name\":\"二仓旧线路\",\"type\":1,\"api\":\"https://c2.example.com/api\"}]}");

            Cms.Config initialRoot =
                    Cms.parseConfigWithFetcher(remote.get(rootUrl), rootUrl, remote::get);
            Cms.Config selectedC2 =
                    Cms.parseConfigWithFetcher(remote.get(c2Url), c2Url, remote::get);
            Cms.Config switchedActive =
                    SourcePicker.retainDepotsAfterMerge(selectedC2, c2Url, initialRoot);
            lib.remember(switchedActive.raw, rootUrl, "主力多仓", "c2_a", 1000L);

            // Upstream adds child3 to root.json AND updates child2.json
            remote.put(
                    rootUrl,
                    "{\"urls\":[{\"name\":\"一仓\",\"url\":\""
                            + c1Url
                            + "\"},{\"name\":\"二仓\",\"url\":\""
                            + c2Url
                            + "\"},{\"name\":\"三仓新增\",\"url\":\""
                            + c3Url
                            + "\"}]}");
            remote.put(
                    c2Url,
                    "{\"spider\":\"./c2_v2.jar\",\"sites\":[{\"key\":\"c2_a\",\"name\":\"二仓新线路\",\"type\":1,\"api\":\"https://c2.example.com/api_v2\"},{\"key\":\"c2_b\",\"name\":\"二仓新线路2\",\"type\":1,\"api\":\"https://c2.example.com/api_b\"}]}");
            remote.put(
                    c3Url,
                    "{\"sites\":[{\"key\":\"c3_a\",\"name\":\"三仓线路\",\"type\":1,\"api\":\"https://c3.example.com/api\"}]}");

            SubscriptionManager.RefreshSummary sumA =
                    SubscriptionManager.refreshDueSubscriptions(
                            lib, rootUrl, switchedActive.raw, 5000L, true, remote::get);
            Cms.Config refreshedA =
                    Cms.parseConfig(sumA.updatedActiveRaw, sumA.updatedActiveOrigin);
            check(
                    sumA.activeChanged
                            && sumA.updatedCount == 1
                            && refreshedA.sites.size() == 2
                            && "二仓新线路".equals(refreshedA.sites.get(0).name)
                            && refreshedA.spider.endsWith("/c2_v2.jar")
                            && refreshedA.depots != null
                            && refreshedA.depots.length() == 3,
                    "Mobile multi-warehouse refresh keeps chosen child2, applies child2 updates, and syncs newly added child3 depot");

            // 3B. Merged sub-warehouse config (merged://) picks up new parent depot even when
            // existing merged member child1+child2 did not change
            java.io.File libDirB = tmpRoot.resolve("mob-lib-merged").toFile();
            libDirB.mkdirs();
            ConfigLibrary libB = new ConfigLibrary(libDirB);
            SubscriptionManager.MergedResult merged12 =
                    SubscriptionManager.mergeSources(
                            Arrays.asList(
                                    new SubscriptionManager.SourceBundle(
                                            "一仓", c1Url, remote.get(c1Url), 1000L),
                                    new SubscriptionManager.SourceBundle(
                                            "二仓", c2Url, remote.get(c2Url), 1000L)));
            // Start with only 2 depots in _marco_depots while remote rootUrl now has 3 depots
            Cms.Config mergedWithOld2Depots =
                    SourcePicker.retainDepotsAfterMerge(
                            merged12.config, merged12.origin, initialRoot);
            libB.remember(remote.get(c1Url), c1Url, "一仓", "", 1000L);
            libB.remember(remote.get(c2Url), c2Url, "二仓", "", 1000L);
            SubscriptionManager.RefreshSummary sumB =
                    SubscriptionManager.refreshDueSubscriptions(
                            libB,
                            merged12.origin,
                            mergedWithOld2Depots.raw,
                            6000L,
                            true,
                            remote::get);
            Cms.Config refreshedB =
                    Cms.parseConfig(sumB.updatedActiveRaw, sumB.updatedActiveOrigin);
            check(
                    sumB.activeChanged
                            && refreshedB.depots != null
                            && refreshedB.depots.length() == 3,
                    "Mobile merged sub-warehouse refresh syncs newly added parent warehouse depots");
        }

        // 4. MobileRootShell & SourceController structural wiring checks
        String scSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("SourceController.java")),
                        StandardCharsets.UTF_8);
        String shellSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileRootShell.java")),
                        StandardCharsets.UTF_8);
        String pickerSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("SourcePicker.java")),
                        StandardCharsets.UTF_8);
        check(
                !scSrc.contains("a.engineEpoch == snapshotEpoch")
                        && scSrc.contains("MobileRootShell.refreshAfterSubscriptionUpdate(a)")
                        && scSrc.contains("purgeVolatileRefreshCaches(a)")
                        && scSrc.contains("invalidateHttpJarSelectorsForRefresh(a)")
                        && shellSrc.contains("static void refreshAfterSubscriptionUpdate")
                        && pickerSrc.contains("↻ 刷新订阅"),
                "Mobile SourceController avoids engineEpoch false-drop, invalidates MobileRootShell warmShell, and exposes quick refresh in depot sheet");
    }

    private static byte[] buildProfile7MelRpuRbsp() {
        SimpleBitWriter bw = new SimpleBitWriter();
        bw.writeBits(8, 25);
        bw.writeBits(6, 2);
        bw.writeBits(11, 0);
        bw.writeBits(4, 1);
        bw.writeBits(4, 6);
        bw.writeBit(true);
        bw.writeBit(false);
        bw.writeBits(2, 0);
        bw.writeUe(23);
        bw.writeBits(2, 1);
        bw.writeBit(false);
        bw.writeUe(2);
        bw.writeUe(2);
        bw.writeUe(4);
        bw.writeBit(false);
        bw.writeBits(3, 0);
        bw.writeBit(true);
        bw.writeBit(true);
        bw.writeBit(true);
        bw.writeBit(false);
        bw.writeUe(0);
        bw.writeUe(0);
        bw.writeUe(0);
        for (int cmp = 0; cmp < 3; cmp++) {
            bw.writeUe(0);
            bw.writeBits(10, 0);
            bw.writeBits(10, 1023);
        }
        bw.writeUe(0);
        bw.writeUe(0);
        for (int cmp = 0; cmp < 3; cmp++) {
            bw.writeUe(0);
            bw.writeUe(0);
            bw.writeBit(false);
            bw.writeSe(0L);
            bw.writeBitsLong(23, 0L);
            bw.writeSe(1L);
            bw.writeBitsLong(23, 0L);
        }
        bw.writeUe(0);
        bw.writeUe(0);
        bw.writeUe(0);
        for (int i = 0; i < 9; i++) bw.writeBits(16, i % 4 == 0 ? 8192 : 0);
        for (int i = 0; i < 3; i++) bw.writeBitsLong(32, 0L);
        for (int i = 0; i < 9; i++) bw.writeBits(16, i % 4 == 0 ? 4096 : 0);
        bw.writeBits(16, 0);
        bw.writeBits(16, 0);
        bw.writeBits(16, 0);
        bw.writeBitsLong(32, 0L);
        bw.writeBits(5, 1);
        bw.writeBits(2, 0);
        bw.writeBits(2, 0);
        bw.writeBits(2, 1);
        bw.writeBits(12, 50);
        bw.writeBits(12, 3079);
        bw.writeBits(10, 0);
        bw.writeUe(0);
        bw.alignToByte();

        byte[] body = bw.toByteArray();
        int crc = DolbyVisionRpuConverter.computeCrc32Mpeg2(body, 1, body.length - 1);
        byte[] full = new byte[body.length + 5];
        System.arraycopy(body, 0, full, 0, body.length);
        full[body.length] = (byte) ((crc >>> 24) & 0xFF);
        full[body.length + 1] = (byte) ((crc >>> 16) & 0xFF);
        full[body.length + 2] = (byte) ((crc >>> 8) & 0xFF);
        full[body.length + 3] = (byte) (crc & 0xFF);
        full[body.length + 4] = (byte) 0x80;
        return full;
    }

    private static byte[] buildDualLayerM2ts(byte[] elRpuAnnexB) {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        out.write(makePsiPacket(0x0000, 0, buildPat(0x0100)), 0, 192);
        out.write(makePsiPacket(0x0100, 0, buildPmt()), 0, 192);

        byte[] bl1 =
                concat(
                        new byte[] {0, 0, 0, 1, 0x46, 0x01, (byte) 0x80},
                        buildMinimalHevcVps(),
                        buildMinimalHevcSps(),
                        new byte[] {0, 0, 0, 1, 0x44, 0x01, (byte) 0xC1, 0x73, (byte) 0xD1, 0x24},
                        new byte[] {
                            0,
                            0,
                            0,
                            1,
                            0x26,
                            0x01,
                            (byte) 0xAF,
                            0x08,
                            0x44,
                            0x22,
                            0x11,
                            0x22,
                            0x33,
                            0x44,
                            (byte) 0x80
                        });
        byte[] el1 = concat(new byte[] {0, 0, 0, 1, 0x46, 0x01, (byte) 0x80}, elRpuAnnexB);
        Map<Integer, Integer> ccByPid = new HashMap<>();
        writePes(out, 0x1015, 90000L, el1, ccByPid);
        writePes(out, 0x1011, 90000L, bl1, ccByPid);

        byte[] bl2 =
                concat(
                        new byte[] {0, 0, 0, 1, 0x46, 0x01, (byte) 0x80},
                        new byte[] {
                            0,
                            0,
                            0,
                            1,
                            0x02,
                            0x01,
                            (byte) 0xD0,
                            0x11,
                            0x22,
                            0x33,
                            0x44,
                            0x55,
                            0x66,
                            0x77,
                            (byte) 0x80
                        });
        byte[] el2 = concat(new byte[] {0, 0, 0, 1, 0x46, 0x01, (byte) 0x80}, elRpuAnnexB);
        writePes(out, 0x1015, 93750L, el2, ccByPid);
        writePes(out, 0x1011, 93750L, bl2, ccByPid);

        byte[] bl3 =
                concat(
                        new byte[] {0, 0, 0, 1, 0x46, 0x01, (byte) 0x80},
                        new byte[] {
                            0,
                            0,
                            0,
                            1,
                            0x02,
                            0x01,
                            (byte) 0xD0,
                            0x11,
                            0x22,
                            0x33,
                            0x44,
                            0x55,
                            0x66,
                            0x77,
                            (byte) 0x80
                        },
                        new byte[] {0, 0, 0, 1, 0x46, 0x01, (byte) 0x80});
        byte[] el3 = concat(new byte[] {0, 0, 0, 1, 0x46, 0x01, (byte) 0x80}, elRpuAnnexB);
        writePes(out, 0x1015, 97500L, el3, ccByPid);
        writePes(out, 0x1011, 97500L, bl3, ccByPid);
        for (int i = 0; i < 8; i++) {
            out.write(makePsiPacket(0x1FFF, i & 0x0F, new byte[0]), 0, 192);
        }
        return out.toByteArray();
    }

    private static byte[] makePsiPacket(int pid, int cc, byte[] sectionWithPointer) {
        byte[] payload = new byte[184];
        Arrays.fill(payload, (byte) 0xFF);
        System.arraycopy(
                sectionWithPointer, 0, payload, 0, Math.min(184, sectionWithPointer.length));
        return makePacket(pid, sectionWithPointer.length > 0, cc, payload);
    }

    private static byte[] buildMinimalHevcVps() {
        SimpleBitWriter bw = new SimpleBitWriter();
        bw.writeBits(4, 0);
        bw.writeBits(2, 3);
        bw.writeBits(6, 0);
        bw.writeBits(3, 0);
        bw.writeBit(true);
        bw.writeBits(16, 0xFFFF);
        bw.writeBits(2, 0);
        bw.writeBit(true);
        bw.writeBits(5, 2);
        bw.writeBitsLong(32, 0x20000000L);
        bw.writeBits(16, 0xB000);
        bw.writeBitsLong(32, 0L);
        bw.writeBits(8, 153);
        bw.writeBit(false);
        bw.writeUe(1);
        bw.writeUe(0);
        bw.writeUe(0);
        bw.writeBits(6, 0);
        bw.writeUe(0);
        bw.writeBit(false);
        bw.writeBit(false);
        bw.writeBit(true);
        bw.alignToByte();
        return wrapHevcNal(32, bw.toByteArray());
    }

    private static byte[] buildMinimalHevcSps() {
        SimpleBitWriter bw = new SimpleBitWriter();
        bw.writeBits(4, 0);
        bw.writeBits(3, 0);
        bw.writeBit(true);
        bw.writeBits(2, 0);
        bw.writeBit(true);
        bw.writeBits(5, 2);
        bw.writeBitsLong(32, 0x20000000L);
        bw.writeBits(16, 0xB000);
        bw.writeBitsLong(32, 0L);
        bw.writeBits(8, 153);
        bw.writeUe(0);
        bw.writeUe(1);
        bw.writeUe(3840);
        bw.writeUe(2160);
        bw.writeBit(false);
        bw.writeUe(2);
        bw.writeUe(2);
        bw.writeUe(4);
        bw.writeBit(false);
        bw.writeUe(1);
        bw.writeUe(0);
        bw.writeUe(0);
        bw.writeUe(0);
        bw.writeUe(3);
        bw.writeUe(0);
        bw.writeUe(3);
        bw.writeUe(2);
        bw.writeUe(2);
        bw.writeBit(false);
        bw.writeBit(false);
        bw.writeBit(true);
        bw.writeBit(false);
        bw.writeUe(0);
        bw.writeBit(false);
        bw.writeBit(true);
        bw.writeBit(true);
        bw.writeBit(false);
        bw.writeBit(false);
        bw.writeBit(true);
        bw.alignToByte();
        return wrapHevcNal(33, bw.toByteArray());
    }

    private static byte[] wrapHevcNal(int nalType, byte[] rbsp) {
        ByteArrayOutputStream out = new ByteArrayOutputStream(rbsp.length + 12);
        out.write(0x00);
        out.write(0x00);
        out.write(0x00);
        out.write(0x01);
        out.write((nalType << 1) & 0x7E);
        out.write(0x01);
        int zeroRun = 0;
        for (int i = 0; i < rbsp.length; i++) {
            int b = rbsp[i] & 0xFF;
            if (zeroRun >= 2 && b <= 0x03) {
                out.write(0x03);
                zeroRun = 0;
            }
            out.write(b);
            zeroRun = (b == 0) ? (zeroRun + 1) : 0;
        }
        return out.toByteArray();
    }

    private static byte[] buildPat(int pmtPid) {
        ByteArrayOutputStream sec = new ByteArrayOutputStream();
        sec.write(0x00);
        sec.write(0x00);
        int sectionLen = 13;
        sec.write(0xB0 | ((sectionLen >> 8) & 0x0F));
        sec.write(sectionLen & 0xFF);
        sec.write(0x00);
        sec.write(0x01);
        sec.write(0xC1);
        sec.write(0x00);
        sec.write(0x00);
        sec.write(0x00);
        sec.write(0x01);
        sec.write(0xE0 | ((pmtPid >> 8) & 0x1F));
        sec.write(pmtPid & 0xFF);
        byte[] pre = sec.toByteArray();
        int crc = DolbyVisionRpuConverter.computeCrc32Mpeg2(pre, 1, pre.length - 1);
        sec.write((crc >>> 24) & 0xFF);
        sec.write((crc >>> 16) & 0xFF);
        sec.write((crc >>> 8) & 0xFF);
        sec.write(crc & 0xFF);
        return sec.toByteArray();
    }

    private static byte[] buildPmt() {
        byte[] progDesc = new byte[] {0x05, 0x04, 'H', 'D', 'M', 'V'};
        byte[] elDesc = new byte[] {0x05, 0x04, 'D', 'O', 'V', 'I'};
        int sectionLen = 9 + progDesc.length + 5 + (5 + elDesc.length) + 4;
        ByteArrayOutputStream sec = new ByteArrayOutputStream();
        sec.write(0x00);
        sec.write(0x02);
        sec.write(0xB0 | ((sectionLen >> 8) & 0x0F));
        sec.write(sectionLen & 0xFF);
        sec.write(0x00);
        sec.write(0x01);
        sec.write(0xC1);
        sec.write(0x00);
        sec.write(0x00);
        sec.write(0xE0 | ((0x1011 >> 8) & 0x1F));
        sec.write(0x1011 & 0xFF);
        sec.write(0xF0);
        sec.write(progDesc.length);
        sec.write(progDesc, 0, progDesc.length);
        sec.write(0x24);
        sec.write(0xE0 | ((0x1011 >> 8) & 0x1F));
        sec.write(0x1011 & 0xFF);
        sec.write(0xF0);
        sec.write(0x00);
        sec.write(0x24);
        sec.write(0xE0 | ((0x1015 >> 8) & 0x1F));
        sec.write(0x1015 & 0xFF);
        sec.write(0xF0);
        sec.write(elDesc.length);
        sec.write(elDesc, 0, elDesc.length);
        byte[] pre = sec.toByteArray();
        int crc = DolbyVisionRpuConverter.computeCrc32Mpeg2(pre, 1, pre.length - 1);
        sec.write((crc >>> 24) & 0xFF);
        sec.write((crc >>> 16) & 0xFF);
        sec.write((crc >>> 8) & 0xFF);
        sec.write(crc & 0xFF);
        return sec.toByteArray();
    }

    private static void writePes(
            ByteArrayOutputStream out,
            int pid,
            long pts,
            byte[] payload,
            Map<Integer, Integer> ccByPid) {
        byte[] hdr = new byte[14];
        hdr[2] = 0x01;
        hdr[3] = (byte) 0xE0;
        hdr[6] = (byte) 0x80;
        hdr[7] = (byte) 0x80;
        hdr[8] = 0x05;
        hdr[9] = (byte) (0x21 | (((pts >>> 30) & 0x07) << 1));
        hdr[10] = (byte) ((pts >>> 22) & 0xFF);
        hdr[11] = (byte) (0x01 | (((pts >>> 15) & 0x7F) << 1));
        hdr[12] = (byte) ((pts >>> 7) & 0xFF);
        hdr[13] = (byte) (0x01 | ((pts & 0x7F) << 1));
        byte[] pes = concat(hdr, payload);
        int off = 0;
        Integer cur = ccByPid.get(pid);
        int cc = cur == null ? 0 : cur;
        while (off < pes.length) {
            int n = Math.min(184, pes.length - off);
            byte[] slice = new byte[n];
            System.arraycopy(pes, off, slice, 0, n);
            out.write(makePacket(pid, off == 0, cc, slice), 0, 192);
            off += n;
            cc = (cc + 1) & 0x0F;
        }
        ccByPid.put(pid, cc);
    }

    private static byte[] makePacket(int pid, boolean pusi, int cc, byte[] payload) {
        byte[] pkt = new byte[192];
        pkt[4] = 0x47;
        pkt[5] = (byte) ((pusi ? 0x40 : 0x00) | ((pid >> 8) & 0x1F));
        pkt[6] = (byte) (pid & 0xFF);
        if (payload.length == 184) {
            pkt[7] = (byte) (0x10 | (cc & 0x0F));
            System.arraycopy(payload, 0, pkt, 8, 184);
        } else {
            int stuff = 184 - payload.length;
            pkt[7] = (byte) (0x30 | (cc & 0x0F));
            pkt[8] = (byte) (stuff - 1);
            if (stuff >= 2) {
                pkt[9] = 0x00;
                for (int i = 10; i < 8 + stuff; i++) pkt[i] = (byte) 0xFF;
            }
            System.arraycopy(payload, 0, pkt, 8 + stuff, payload.length);
        }
        return pkt;
    }

    private static byte[] concat(byte[]... arrays) {
        int len = 0;
        for (byte[] a : arrays) len += a.length;
        byte[] res = new byte[len];
        int p = 0;
        for (byte[] a : arrays) {
            System.arraycopy(a, 0, res, p, a.length);
            p += a.length;
        }
        return res;
    }

    private static final class SimpleBitWriter {
        private byte[] buf = new byte[128];
        private int bitPos;

        private void ensure(int extra) {
            int need = (bitPos + extra + 7) >>> 3;
            if (need > buf.length) buf = Arrays.copyOf(buf, Math.max(need, buf.length * 2));
        }

        void writeBit(boolean b) {
            ensure(1);
            if (b) buf[bitPos >>> 3] |= (byte) (1 << (7 - (bitPos & 7)));
            bitPos++;
        }

        void writeBits(int n, int value) {
            ensure(n);
            for (int i = n - 1; i >= 0; i--) {
                if (((value >>> i) & 1) != 0) {
                    buf[bitPos >>> 3] |= (byte) (1 << (7 - (bitPos & 7)));
                }
                bitPos++;
            }
        }

        void writeBitsLong(int n, long value) {
            ensure(n);
            for (int i = n - 1; i >= 0; i--) {
                if (((value >>> i) & 1L) != 0L) {
                    buf[bitPos >>> 3] |= (byte) (1 << (7 - (bitPos & 7)));
                }
                bitPos++;
            }
        }

        void writeUe(long val) {
            long code = val + 1L;
            int bits = 63 - Long.numberOfLeadingZeros(code);
            for (int i = 0; i < bits; i++) writeBit(false);
            writeBit(true);
            if (bits > 0) writeBitsLong(bits, code - (1L << bits));
        }

        void writeSe(long val) {
            long codeNum = val <= 0L ? (-2L * val) : (2L * val - 1L);
            writeUe(codeNum);
        }

        void alignToByte() {
            int rem = bitPos & 7;
            if (rem != 0) {
                ensure(8 - rem);
                bitPos += (8 - rem);
            }
        }

        byte[] toByteArray() {
            return Arrays.copyOf(buf, (bitPos + 7) >>> 3);
        }
    }

    private static final class CapturingOut implements ExtractorOutput {
        final Map<Integer, CapturingTrack> tracks = new HashMap<>();

        @Override
        public TrackOutput track(int id, int type) {
            CapturingTrack t = tracks.get(id);
            if (t == null) {
                t = new CapturingTrack();
                tracks.put(id, t);
            }
            return t;
        }

        @Override
        public void endTracks() {}

        @Override
        public void seekMap(SeekMap seekMap) {}
    }

    private static final class CapturingTrack implements TrackOutput {
        Format format;
        final ByteArrayOutputStream pending = new ByteArrayOutputStream();
        final List<byte[]> samples = new ArrayList<>();

        @Override
        public void format(Format format) {
            this.format = format;
        }

        @Override
        public int sampleData(
                androidx.media3.common.DataReader input,
                int length,
                boolean allowEndOfInput,
                int sampleDataPart)
                throws java.io.IOException {
            byte[] buf = new byte[length];
            int n = input.read(buf, 0, length);
            if (n < 0) return androidx.media3.common.C.RESULT_END_OF_INPUT;
            pending.write(buf, 0, n);
            return n;
        }

        @Override
        public void sampleData(ParsableByteArray data, int length, int sampleDataPart) {
            byte[] buf = new byte[length];
            data.readBytes(buf, 0, length);
            pending.write(buf, 0, length);
        }

        @Override
        public void sampleMetadata(
                long timeUs, int flags, int size, int offset, CryptoData cryptoData) {
            byte[] all = pending.toByteArray();
            pending.reset();
            if (all.length >= size) {
                byte[] sample = new byte[size];
                System.arraycopy(all, 0, sample, 0, size);
                samples.add(sample);
                if (all.length > size) pending.write(all, size, all.length - size);
            }
        }
    }

    private static void verifyItem7ShortDramaReturnIntroHandoffAndInlineHudAutoHide(Path srcDir)
            throws Exception {
        // 1. Video 2 regression: switching from inline mini-player (05:33) to fullscreen on a
        // 24:48 episode when manual SKIP_INTRO is set must NEVER seek to 20:00 (1,200,000 ms).
        final long dur24m48s = (24L * 60L + 48L) * 1000L;
        final long pos5m33s = (5L * 60L + 33L) * 1000L;
        TmdbService.IntroTimestamps communityTs =
                TmdbService.parseIntroDbResponse(
                        "{\"intro\":[{\"start_ms\":0,\"end_ms\":90000}],"
                                + "\"credits\":[{\"start_ms\":1400000,\"end_ms\":null}]}");
        IntroSkipEvaluator fsEval = new IntroSkipEvaluator();
        fsEval.resetForCommunityOnly(1L, true, false);
        fsEval.applyCommunityTimestamps(1L, communityTs);
        check(
                fsEval.evaluate(pos5m33s, dur24m48s, true, true).action
                                == IntroSkipEvaluator.ACTION_NONE
                        && fsEval.evaluate(10_000L, dur24m48s, true, true).action
                                == IntroSkipEvaluator.ACTION_NONE
                        && fsEval.evaluate(1_405_000L, dur24m48s, true, true).action
                                == IntroSkipEvaluator.ACTION_NEXT_EPISODE,
                "Fullscreen community-only evaluator never jumps to 20:00 when manual intro is set, blocks community intro, and preserves community credits");

        IntroSkipEvaluator fsOutroSet = new IntroSkipEvaluator();
        fsOutroSet.resetForCommunityOnly(2L, false, true);
        fsOutroSet.applyCommunityTimestamps(2L, communityTs);
        final long dur63m08s = (63L * 60L + 8L) * 1000L;
        final long pos43m08s = (43L * 60L + 8L) * 1000L; // dur - 20:00 (Video 3 exact point)
        IntroSkipEvaluator.Decision communityIntroHit =
                fsOutroSet.evaluate(10_000L, dur24m48s, true, true);
        check(
                fsOutroSet.resolveEffectiveEndMs(dur24m48s) == dur24m48s
                        && fsOutroSet.evaluate(pos43m08s, dur63m08s, true, true).action
                                == IntroSkipEvaluator.ACTION_NONE
                        && communityIntroHit.action == IntroSkipEvaluator.ACTION_SEEK
                        && communityIntroHit.targetMs == 90_000L
                        && fsOutroSet.evaluate(1_405_000L, dur24m48s, true, true).action
                                == IntroSkipEvaluator.ACTION_NONE,
                "Fullscreen community-only evaluator never triggers premature outro skip at dur-20:00 or subtracts 20:00 from effectiveEndMs when manual outro is set");

        fsOutroSet.setCommunityBlocks(true, true);
        IntroSkipEvaluator fsDynamic = new IntroSkipEvaluator();
        fsDynamic.resetForCommunityOnly(3L, false, false);
        fsDynamic.applyCommunityTimestamps(3L, communityTs);
        fsDynamic.setCommunityBlocks(true, true);
        check(
                fsDynamic.evaluate(10_000L, dur24m48s, true, true).action
                                == IntroSkipEvaluator.ACTION_NONE
                        && fsDynamic.evaluate(1_405_000L, dur24m48s, true, true).action
                                == IntroSkipEvaluator.ACTION_NONE,
                "setCommunityBlocks suppresses already-fetched community timestamps when user sets manual skip mid-playback");

        String overlaySrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobilePlayerOverlay.java")),
                        StandardCharsets.UTF_8);
        check(
                !overlaySrc.contains("Integer.MAX_VALUE / 2000")
                        && overlaySrc.contains("skipEvaluator.resetForCommunityOnly("),
                "MobilePlayerOverlay removes broken Integer.MAX_VALUE/2000 sentinel and uses resetForCommunityOnly");

        // 2. Inline mini-player HUD auto-hide policy & scrim hide wiring.
        check(
                MobileInlinePlayer.shouldAutoHideInlineChrome(
                                false, false, false, true, true, true, false, false)
                        && !MobileInlinePlayer.shouldAutoHideInlineChrome(
                                false, false, false, true, true, false, false, false)
                        && !MobileInlinePlayer.shouldAutoHideInlineChrome(
                                false, false, false, true, true, true, true, false)
                        && !MobileInlinePlayer.shouldAutoHideInlineChrome(
                                false, false, false, true, true, true, false, true)
                        && !MobileInlinePlayer.shouldAutoHideInlineChrome(
                                false, true, false, true, true, true, false, false)
                        && !MobileInlinePlayer.shouldAutoHideInlineChrome(
                                false, false, false, false, true, true, false, false),
                "MobileInlinePlayer.shouldAutoHideInlineChrome hides only during active non-seeking, non-loading inline playback");

        String inlineSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileInlinePlayer.java")),
                        StandardCharsets.UTF_8);
        check(
                MobileInlinePlayer.INLINE_CHROME_AUTO_HIDE_MS >= 2500L
                        && inlineSrc.contains("inlineTopScrim.setVisibility(vis)")
                        && inlineSrc.contains("inlineBottomScrim.setVisibility(vis)")
                        && inlineSrc.contains("scheduleInlineChromeAutoHide()")
                        && inlineSrc.contains("skipEvaluator.suppressManualIntro()"),
                "MobileInlinePlayer wires HUD + scrim auto-hide timer and suppresses manual intro re-trigger on live handoff adoption");

        // 3. Video 1 regression: short-drama portrait return to detail inline sheet must never
        // leave InlineDetailSheet.panel frozen at alpha=0.38 / scale=0.93x0.88.
        String sheetSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("InlineDetailSheet.java")),
                        StandardCharsets.UTF_8);
        String detailSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileDetailScreen.java")),
                        StandardCharsets.UTF_8);
        check(
                sheetSrc.contains("} else if (!enterAnimActive) {")
                        && sheetSrc.contains("resetPanelTransform();")
                        && detailSrc.contains("host.inlineSlot.setVisibility(View.VISIBLE);")
                        && detailSrc.contains("host.lastPlayingInline = true;"),
                "InlineDetailSheet preserves/resets entrance transform across pre-VSYNC relayouts and MobileDetailScreen resumes inline return directly without poster bleed");
    }

    private static void verifyItem8SeamlessBranchingBlurayIsoMplsAndM2tsRestamper()
            throws Exception {
        // Reproduce The Incredibles (2004) 4K UHD seamless-branching ISO layout:
        // - 00001.MPLS: single clip 00002 (330s = 05:30) whose low 16 bits of OUT_time exceed
        //   IN_time (the exact binary pattern that hijacked the old base+14/base+18 offset bug).
        // - 00800.MPLS: 3 feature PlayItems (45s + 330s + 6544s = 6919s = 1:55:19) + 1 trailing
        //   infinite still_mode=0x02 menu background PlayItem that must be ignored.
        // - Each .m2ts clip resets internal 90kHz PCR_base / PTS / DTS back to 54,000,000 (600s).
        final long inTicks45k = 27_000_000L; // 600.0s in 45kHz (0x019BFCC0)
        byte[] clip1 = buildTestBdavM2tsPacket192(54_000_000L, 54_003_600L, 54_000_000L);
        byte[] clip2 = buildTestBdavM2tsPacket192(54_000_000L, 54_003_600L, 54_000_000L);
        byte[] clip3 = buildTestBdavM2tsPacket192(54_000_000L, 54_003_600L, 54_000_000L);
        byte[] clipMenuStill = buildTestBdavM2tsPacket192(54_000_000L, 54_003_600L, 54_000_000L);

        // 330s * 45000 = 14,850,000 -> out = 41,850,000 (0x027E9490; 0x9490 < 0xFCC0; add +1s =
        // 41,895,000 = 0x027F4458; choose 329.5s = 14,827,500 -> 0x027E3CB8, or in=0x019B0100,
        // out=0x019B0100 + 330*45000 = 0x027D98D0 where 0x98D0 > 0x0100!).
        final long singleIn45k = 0x019B0100L;
        byte[] shortSingleMpls =
                buildMplsWithStillFlag(
                        new String[] {"00002"},
                        new long[] {singleIn45k},
                        new long[] {singleIn45k + 330L * 45_000L},
                        new int[] {0});
        byte[] featureSeamlessMpls =
                buildMplsWithStillFlag(
                        new String[] {"00001", "00002", "00003", "00099"},
                        new long[] {inTicks45k, inTicks45k, inTicks45k, inTicks45k},
                        new long[] {
                            inTicks45k + 45L * 45_000L,
                            inTicks45k + 330L * 45_000L,
                            inTicks45k + 6544L * 45_000L,
                            inTicks45k + 7200L * 45_000L
                        },
                        new int[] {0, 0, 0, 0x02});

        byte[] isoBytes =
                buildMultiClipIso9660(
                        shortSingleMpls, featureSeamlessMpls, clip1, clip2, clip3, clipMenuStill);
        Path tmpIso = Files.createTempFile("incredibles-seamless-test-", ".iso");
        String leaseId = "";
        try {
            Files.write(tmpIso, isoBytes);
            BlurayIsoProxy.Lease lease =
                    BlurayIsoProxy.shared()
                            .open(
                                    tmpIso.toFile().getAbsolutePath(),
                                    java.util.Collections.<String, String>emptyMap());
            leaseId = lease.id;
            check(
                    "00800.MPLS".equalsIgnoreCase(lease.resolution.playlistName)
                            && lease.resolution.files.size() == 3
                            && Math.abs(lease.resolution.durationSeconds - 6919.0) < 0.01
                            && lease.resolution.totalBytes == 3L * 192L,
                    "BlurayIsoProxy selects 1:55:19 (6919s) seamless-branching 00800.MPLS over 05:30 single-clip playlist and skips still_mode=0x02 menu item");

            String url = BlurayIsoProxy.activeLeaseUrlById(lease.id);
            byte[] fullStream = httpGetBytes(url, null);
            ByteArrayOutputStream unaligned = new ByteArrayOutputStream();
            for (int pos = 0; pos < fullStream.length; pos += 73) {
                int end = Math.min(fullStream.length - 1, pos + 72);
                byte[] part = httpGetBytes(url, "bytes=" + pos + "-" + end);
                unaligned.write(part);
            }
            check(
                    Arrays.equals(fullStream, unaligned.toByteArray()),
                    "BlurayIsoProxy M2TS restamper produces bit-identical bytes across arbitrary unaligned 73-byte HTTP 206 Range slices");

            long pcr0 = readPcrBase90k(fullStream, 0);
            long pcr1 = readPcrBase90k(fullStream, 192);
            long pcr2 = readPcrBase90k(fullStream, 384);
            long pts0 = readPesTs90k(fullStream, 0, true);
            long pts1 = readPesTs90k(fullStream, 192, true);
            long pts2 = readPesTs90k(fullStream, 384, true);
            long dts2 = readPesTs90k(fullStream, 384, false);
            boolean discClearedOnSubsequentClips =
                    ((fullStream[192 + 4 + 5] & 0x80) == 0)
                            && ((fullStream[384 + 4 + 5] & 0x80) == 0);
            check(
                    pcr0 == 54_000_000L
                            && pcr1 == 54_000_000L + 45L * 90_000L
                            && pcr2 == 54_000_000L + 375L * 90_000L
                            && pts0 == 54_003_600L
                            && pts1 == 54_003_600L + 45L * 90_000L
                            && pts2 == 54_003_600L + 375L * 90_000L
                            && dts2 == 54_000_000L + 375L * 90_000L
                            && discClearedOnSubsequentClips,
                    "BlurayIsoProxy restamps multi-clip BDAV 192B M2TS PCR_base, PTS, and DTS monotonically (+0s, +45s, +375s) and clears discontinuity flags");
        } finally {
            if (!leaseId.isEmpty()) {
                BlurayIsoProxy.releaseLeaseIfActive(leaseId);
            }
            Files.deleteIfExists(tmpIso);
        }
    }

    private static void verifyItem9CustomDanmakuApiCompatibilityAndProbe() throws Exception {
        try (java.net.ServerSocket ss =
                new java.net.ServerSocket(0, 16, java.net.InetAddress.getByName("127.0.0.1"))) {
            final int port = ss.getLocalPort();
            final java.util.concurrent.atomic.AtomicReference<String> seenUa =
                    new java.util.concurrent.atomic.AtomicReference<>("");
            Thread server =
                    new Thread(
                            () -> {
                                while (!ss.isClosed()) {
                                    try (java.net.Socket sock = ss.accept()) {
                                        sock.setSoTimeout(3000);
                                        java.io.BufferedReader br =
                                                new java.io.BufferedReader(
                                                        new java.io.InputStreamReader(
                                                                sock.getInputStream(),
                                                                StandardCharsets.ISO_8859_1));
                                        String reqLine = br.readLine();
                                        if (reqLine == null) continue;
                                        String line;
                                        while ((line = br.readLine()) != null && !line.isEmpty()) {
                                            if (line.toLowerCase(java.util.Locale.ROOT)
                                                    .startsWith("user-agent:")) {
                                                seenUa.set(line.substring(11).trim());
                                            }
                                        }
                                        String target = reqLine.split(" ")[1];
                                        String status = "200 OK";
                                        String extraHdr = "";
                                        String body = "{}";
                                        if (target.startsWith("/87654321/api/v2/search/episodes")) {
                                            status = "404 Not Found";
                                            body = "{\"errorMessage\":\"Not Found\"}";
                                        } else if (target.startsWith(
                                                "/87654321/api/v2/search/anime")) {
                                            status = "302 Found";
                                            extraHdr =
                                                    "Location: http://127.0.0.1:"
                                                            + port
                                                            + "/worker-87654321/api/v2/search/anime\r\n";
                                            body = "";
                                        } else if (target.startsWith(
                                                "/worker-87654321/api/v2/search/anime")) {
                                            body =
                                                    "{\"errorCode\":0,\"success\":true,\"animes\":[{\"animeId\":101,\"animeTitle\":\"超人总动员\",\"typeDescription\":\"电影\"}]}";
                                        } else if (target.startsWith(
                                                "/87654321/api/v2/bangumi/101")) {
                                            body =
                                                    "{\"errorCode\":0,\"success\":true,\"bangumi\":{\"animeTitle\":\"超人总动员\",\"episodes\":[{\"episodeId\":1001,\"episodeTitle\":\"正片\",\"episodeNumber\":\"1\"}]}}";
                                        } else if (target.startsWith(
                                                "/87654321/api/v2/comment/1001")) {
                                            body =
                                                    "{\"count\":2,\"comments\":[{\"cid\":1,\"p\":\"12.50,1,16777215,[danmu]\",\"m\":\"超人总动员来了\"},{\"cid\":2,\"p\":\"48.00,5,16711680,[danmu]\",\"m\":\"名场面\"}]}";
                                        } else if (target.startsWith("/ssrf-redirect/")) {
                                            status = "302 Found";
                                            extraHdr =
                                                    "Location: http://10.0.2.2/latest/meta-data/\r\n";
                                            body = "";
                                        } else {
                                            status = "404 Not Found";
                                            body = "{\"errorMessage\":\"missing\"}";
                                        }
                                        byte[] bodyBytes = body.getBytes(StandardCharsets.UTF_8);
                                        String head =
                                                "HTTP/1.1 "
                                                        + status
                                                        + "\r\n"
                                                        + extraHdr
                                                        + "Content-Type: application/json; charset=utf-8\r\n"
                                                        + "Content-Length: "
                                                        + bodyBytes.length
                                                        + "\r\nConnection: close\r\n\r\n";
                                        java.io.OutputStream out = sock.getOutputStream();
                                        out.write(head.getBytes(StandardCharsets.ISO_8859_1));
                                        out.write(bodyBytes);
                                        out.flush();
                                    } catch (Throwable ignored) {
                                    }
                                }
                            },
                            "danmu-api-compat-test");
            server.setDaemon(true);
            server.start();

            String rawInputUrl = "http://127.0.0.1:" + port + "/87654321/api/v2/search/anime/";
            String normalized = DandanplayProvider.normalizeOriginOrNull(rawInputUrl);
            check(
                    ("http://127.0.0.1:" + port + "/87654321").equals(normalized)
                            && DandanplayProvider.normalizeOriginOrNull(
                                            "http://127.0.0.1:" + port + "/87654321?evil=1")
                                    == null,
                    "DandanplayProvider.normalizeOriginOrNull strips /api/v2/... suffix while preserving /87654321 token subpath and rejecting query injection");

            // SSRF guard: off-origin redirect to link-local metadata IP must be blocked
            DanmuSourceManager.ProbeResult probeSsrf =
                    DanmuSourceManager.probeNewDanmuService(
                            "http://127.0.0.1:" + port + "/ssrf-redirect", "超人总动员");
            check(
                    !probeSsrf.ok,
                    "DandanplayProvider blocks cross-origin SSRF redirects to link-local metadata IPs");

            DanmuSourceManager.ProbeResult probeOk =
                    DanmuSourceManager.probeNewDanmuService(rawInputUrl, "超人总动员");
            DanmuSourceManager.ProbeResult probe404 =
                    DanmuSourceManager.probeNewDanmuService(
                            "http://127.0.0.1:" + port + "/404only", "超人总动员");
            check(
                    probeOk.ok
                            && seenUa.get().contains("Mozilla/5.0")
                            && !probe404.ok
                            && "HTTP 404".equals(probe404.statusTag),
                    "DanmuSourceManager probes /api/v2/search/anime fallback with browser User-Agent + 302 redirect and distinguishes HTTP 404 from timeout");

            List<OnlineSubtitleDanmakuService.DanmakuSource> bench =
                    OnlineSubtitleDanmakuService.benchmarkSourcesSync(
                            Arrays.asList(
                                    new OnlineSubtitleDanmakuService.DanmakuSource(
                                            "huangxd", normalized, true, -1L),
                                    new OnlineSubtitleDanmakuService.DanmakuSource(
                                            "dead404",
                                            "http://127.0.0.1:" + port + "/404only",
                                            true,
                                            -1L)),
                            "超人总动员",
                            "",
                            "");
            check(
                    bench.size() == 2
                            && "huangxd".equals(bench.get(0).name)
                            && bench.get(0).latencyMs < 9999L
                            && "HTTP 404".equals(bench.get(1).statusText),
                    "OnlineSubtitleDanmakuService.benchmarkSourcesSync ranks /search/anime-only danmu_api healthy and records exact HTTP 404 statusText");

            DandanplayProvider provider = new DandanplayProvider(normalized, "", "");
            DanmuProvider.MatchQuery q =
                    new DanmuProvider.MatchQuery(
                            "超人总动员", "[59.6GB][超人总动员 2004][4K DIY简繁中字].iso", 0, 1, 6919L);
            List<DanmuProvider.Candidate> candidates = provider.matchOrSearch(q, null);
            DanmuProvider.EpisodeSession session =
                    !candidates.isEmpty()
                            ? provider.openSession(candidates.get(0).boundEpisodeId, null)
                            : null;
            check(
                    !candidates.isEmpty() && session != null && session.preloadComments.size() == 2,
                    "DandanplayProvider Stage-3 (/search/anime -> /bangumi/{id}) matches episode and loads comments when /search/episodes returns 404");
        }
    }

    private static void verifyItem10BlurayIsoSubtitleLanguagesAndStyling() throws Exception {
        // 1. Parse official BD-ROM MPLS PlayItem STN_table mapping PID 0x1100 (TrueHD eng),
        // 0x1200 (PGS eng), 0x1201 (PGS chi), 0x1202 (PGS zho)
        ByteArrayOutputStream stn = new ByteArrayOutputStream();
        stn.write(0);
        stn.write(0); // reserved
        stn.write(0); // num_video
        stn.write(1); // num_audio
        stn.write(3); // num_pg
        stn.write(0);
        stn.write(0);
        stn.write(0);
        stn.write(0); // ig, sec_audio, sec_video, pip_pg
        for (int r = 0; r < 5; r++) stn.write(0);
        // Audio PID 0x1100 -> eng (codingType 0x83 TrueHD)
        stn.write(new byte[] {5, 1, 0x11, 0x00, 0, 0});
        stn.write(new byte[] {5, (byte) 0x83, 0x61, 'e', 'n', 'g'});
        // PG PID 0x1200 -> eng, 0x1201 -> chi, 0x1202 -> zho (codingType 0x90 PGS)
        stn.write(new byte[] {5, 1, 0x12, 0x00, 0, 0});
        stn.write(new byte[] {4, (byte) 0x90, 'e', 'n', 'g'});
        stn.write(new byte[] {5, 1, 0x12, 0x01, 0, 0});
        stn.write(new byte[] {4, (byte) 0x90, 'c', 'h', 'i'});
        stn.write(new byte[] {5, 1, 0x12, 0x02, 0, 0});
        stn.write(new byte[] {4, (byte) 0x90, 'z', 'h', 'o'});
        byte[] stnPayload = stn.toByteArray();

        int itemLen = 32 + 2 + stnPayload.length;
        byte[] mpls = new byte[64 + 10 + 2 + itemLen];
        System.arraycopy("MPLS".getBytes(StandardCharsets.ISO_8859_1), 0, mpls, 0, 4);
        putBe32(mpls, 8, 64);
        mpls[64 + 7] = 1; // 1 PlayItem
        int pos = 64 + 10;
        mpls[pos] = (byte) ((itemLen >>> 8) & 0xFF);
        mpls[pos + 1] = (byte) (itemLen & 0xFF);
        int base = pos + 2;
        System.arraycopy("00001".getBytes(StandardCharsets.ISO_8859_1), 0, mpls, base, 5);
        System.arraycopy("M2TS".getBytes(StandardCharsets.ISO_8859_1), 0, mpls, base + 5, 4);
        putBe32(mpls, base + 12, 27_000_000L);
        putBe32(mpls, base + 16, 27_000_000L + 3600L * 45_000L);
        mpls[base + 32] = (byte) ((stnPayload.length >>> 8) & 0xFF);
        mpls[base + 33] = (byte) (stnPayload.length & 0xFF);
        System.arraycopy(stnPayload, 0, mpls, base + 34, stnPayload.length);

        BlurayIsoProxy.ParsedMplsPlaylist parsed =
                BlurayIsoProxy.ParsedMplsPlaylist.parse("00800.MPLS", mpls);
        check(
                parsed != null
                        && "eng".equals(parsed.pidLanguages.get(0x1100))
                        && "eng".equals(parsed.pidLanguages.get(0x1200))
                        && "chi".equals(parsed.pidLanguages.get(0x1201))
                        && "zho".equals(parsed.pidLanguages.get(0x1202)),
                "BlurayIsoProxy.ParsedMplsPlaylist extracts audio & PGS subtitle ISO-639-2 languages from MPLS STN_table");

        // 2. MpvPlayer.formatMpvTrackLabel + disambiguateDuplicateTrackLabels turns nameless BDAV
        // PGS tracks into localized numbered labels ("英语 · PGS 图形", "✓ 中文 #1 · PGS 图形", "中文 #2 ·
        // PGS 图形")
        org.json.JSONObject t0 =
                new org.json.JSONObject()
                        .put("id", 1)
                        .put("src-id", 0x1200)
                        .put("codec", "hdmv_pgs_subtitle")
                        .put("image", true)
                        .put("selected", false);
        org.json.JSONObject t1 =
                new org.json.JSONObject()
                        .put("id", 2)
                        .put("src-id", 0x1201)
                        .put("codec", "hdmv_pgs_subtitle")
                        .put("image", true)
                        .put("selected", true);
        org.json.JSONObject t2 =
                new org.json.JSONObject()
                        .put("id", 3)
                        .put("src-id", 0x1202)
                        .put("codec", "hdmv_pgs_subtitle")
                        .put("image", true)
                        .put("selected", false);
        List<String> formatted =
                MoviePlayer.disambiguateDuplicateTrackLabels(
                        Arrays.asList(
                                MpvPlayer.formatMpvTrackLabel(
                                        t0,
                                        0,
                                        0,
                                        androidx.media3.common.C.TRACK_TYPE_TEXT,
                                        parsed.pidLanguages),
                                MpvPlayer.formatMpvTrackLabel(
                                        t1,
                                        1,
                                        1,
                                        androidx.media3.common.C.TRACK_TYPE_TEXT,
                                        parsed.pidLanguages),
                                MpvPlayer.formatMpvTrackLabel(
                                        t2,
                                        2,
                                        2,
                                        androidx.media3.common.C.TRACK_TYPE_TEXT,
                                        parsed.pidLanguages)));
        check(
                "英语 · PGS 图形".equals(formatted.get(0))
                        && "✓ 中文 #1 · PGS 图形".equals(formatted.get(1))
                        && "中文 #2 · PGS 图形".equals(formatted.get(2)),
                "MpvPlayer formats BDAV ISO PGS subtitle languages via STN_table PIDs and numbers duplicate Chinese tracks");

        // 3. MpvPlayer ASS outline weight override sync + IG (0x1400) / Secondary Audio (0x1A00)
        // ordinal isolation & 'zzz'/'und' fallback
        Map<String, String> assOpts = MpvPlayer.buildMpvSubtitleOptions(50, 24, 1, 80, 0);
        check(
                assOpts.get("sub-ass-style-overrides").contains("Outline="),
                "MpvPlayer.buildMpvSubtitleOptions syncs Outline thickness into sub-ass-style-overrides when weight/style is customized");

        Map<Integer, String> mixedPids = new java.util.LinkedHashMap<>();
        mixedPids.put(0x1100, "zho");
        mixedPids.put(0x1200, "zho");
        mixedPids.put(0x1400, "eng"); // IG popup menu must never match TRACK_TYPE_TEXT
        mixedPids.put(0x1A00, "jpn"); // Secondary Audio must match TRACK_TYPE_AUDIO ord=1
        mixedPids.put(0x1800, "kor"); // TextST must match TRACK_TYPE_TEXT ord=1
        String subOrd1 =
                MpvPlayer.formatMpvTrackLabel(
                        new org.json.JSONObject()
                                .put("lang", "zzz")
                                .put("codec", "hdmv_text_subtitle"),
                        1,
                        1,
                        androidx.media3.common.C.TRACK_TYPE_TEXT,
                        mixedPids);
        String audOrd1 =
                MpvPlayer.formatMpvTrackLabel(
                        new org.json.JSONObject().put("lang", "zzz").put("codec", "eac3"),
                        1,
                        1,
                        androidx.media3.common.C.TRACK_TYPE_AUDIO,
                        mixedPids);
        check(
                "韩语 · TextST".equals(subOrd1) && "日语 · EAC3".equals(audOrd1),
                "MpvPlayer ordinal fallback skips IG 0x1400, maps Secondary Audio 0x1A00 to AUDIO, and overrides 'zzz'");
    }

    private static void verifyItem11PlaybackInfoSheetLandscapeWindowBounds(Path srcDir)
            throws Exception {
        // 1. Landscape phone (2664x1200 @ 3.275x): dialog must recognize landscape, stay strictly
        // inside 1200px height (never inheriting portrait 2664*0.80 = 2131px!), and use wide 2-col
        // Bento width.
        MobilePlaybackDetailsSheet.DialogBounds landPhone =
                MobilePlaybackDetailsSheet.computeDialogBounds(2664, 1200, 121, 78, 3.275f);
        check(
                landPhone.landscape
                        && landPhone.height <= 1200 - Math.round(12f * 3.275f)
                        && landPhone.height >= 900
                        && landPhone.width >= 2000
                        && landPhone.width < 2664
                        && landPhone.gravity == android.view.Gravity.CENTER
                        && landPhone.y == 0,
                "MobilePlaybackDetailsSheet landscape 2664x1200 dialog stays bounded inside physical height and enables 2-col Bento width");

        // 2. Short landscape (1280x720) & tiny split-screen (1000x360): height never overflows
        // window
        MobilePlaybackDetailsSheet.DialogBounds shortLand =
                MobilePlaybackDetailsSheet.computeDialogBounds(1280, 720, 48, 48, 2.0f);
        MobilePlaybackDetailsSheet.DialogBounds tinySplit =
                MobilePlaybackDetailsSheet.computeDialogBounds(1000, 360, 48, 48, 2.0f);
        check(
                shortLand.landscape
                        && shortLand.height < 720
                        && tinySplit.landscape
                        && tinySplit.height > 0
                        && tinySplit.height <= 360 - 24,
                "MobilePlaybackDetailsSheet clamps height safely below window height even on short landscape & split-screen");

        // 3. Portrait phone (1200x2664 @ 3.275x): bottom-anchored, respects status & nav bar insets
        MobilePlaybackDetailsSheet.DialogBounds portPhone =
                MobilePlaybackDetailsSheet.computeDialogBounds(1200, 2664, 121, 78, 3.275f);
        check(
                !portPhone.landscape
                        && portPhone.width < 1200
                        && portPhone.height + portPhone.y + 121 < 2664
                        && portPhone.y >= 78,
                "MobilePlaybackDetailsSheet portrait 1200x2664 sheet stays inside status/nav safe area");

        // 4. Source wiring: live windowWidth/windowHeight + post-show setLayout & DecorView zeroing
        String detailsSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobilePlaybackDetailsSheet.java")),
                        StandardCharsets.UTF_8);
        String danmuSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("DanmuSettingsPanel.java")),
                        StandardCharsets.UTF_8);
        check(
                detailsSrc.contains("resolveLiveWindowSize(a)")
                        && detailsSrc.contains("w.setLayout(bounds.width, bounds.height)")
                        && detailsSrc.contains("decor.setPadding(0, 0, 0, 0)")
                        && !detailsSrc.contains("dm.widthPixels > dm.heightPixels")
                        && !danmuSrc.contains("dm.widthPixels > dm.heightPixels"),
                "MobilePlaybackDetailsSheet and DanmuSettingsPanel derive orientation & bounds from live MainActivity window dimensions");
    }

    private static void verifyItem12WalletLiftedCardNoEdgeClip(Path srcDir) throws Exception {
        // 1. Portrait phone (1200px wide, cardW=1102px, maxPadH=37px, outerMargin=37px, inset=6px)
        MobileWalletCardDeck.PopupPanelMetrics phone =
                MobileWalletCardDeck.computePopupPanelMetrics(1200, 1102, 37, 37, 6);
        int phoneViewportW = phone.panelW - phone.panelPadH * 2;
        check(
                phone.panelW <= 1200
                        && phone.contentW == 1102
                        && phone.scrollSideInset > 0
                        && phoneViewportW >= phone.contentW + phone.scrollSideInset * 2,
                "Wallet lifted card popup on 1200px phone keeps ScrollView wider than action buttons with unclipped side inset");

        // 2. Narrow split-screen (600px wide, cardW=580px): contentW shrinks cleanly inside
        // viewport
        MobileWalletCardDeck.PopupPanelMetrics narrow =
                MobileWalletCardDeck.computePopupPanelMetrics(600, 580, 36, 36, 6);
        int narrowViewportW = narrow.panelW - narrow.panelPadH * 2;
        check(
                narrow.panelW < 600
                        && narrow.contentW > 0
                        && narrowViewportW >= narrow.contentW + narrow.scrollSideInset * 2,
                "Wallet lifted card popup on narrow split-screen never overflows ScrollView horizontally");

        // 3. Wide tablet/landscape (2400px wide, cardW=1296px): full 12dp concentric padding
        // preserved
        MobileWalletCardDeck.PopupPanelMetrics wide =
                MobileWalletCardDeck.computePopupPanelMetrics(2400, 1296, 36, 36, 6);
        check(
                wide.panelW == 1296 + 72
                        && wide.contentW == 1296
                        && wide.panelPadH + wide.scrollSideInset == 36,
                "Wallet lifted card popup on tablet/landscape preserves full 12dp concentric framing");

        String walletSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileWalletCardDeck.java")),
                        StandardCharsets.UTF_8);
        check(
                walletSrc.contains("computePopupPanelMetrics(")
                        && walletSrc.contains(
                                "detailInnerCol.setPadding(scrollSideInset, a.dp(12), scrollSideInset, a.dp(10))")
                        && walletSrc.contains(
                                "detailInnerCol.addView(bodyCard, new LinearLayout.LayoutParams(-1, -2))"),
                "MobileWalletCardDeck wires computePopupPanelMetrics and MATCH_PARENT width for lifted action tiles and body card");
    }

    private static void verifyItem13MpvDolbyVisionVoGpuBlueScreenFix(Path srcDir) throws Exception {
        Path assetsDir = srcDir.getParent().getParent().getParent().getParent().resolve("assets");
        String forcePqSrc =
                new String(
                        Files.readAllBytes(
                                assetsDir.resolve(MpvPlayer.DOVI_P5_FORCE_IPT_SHADER_ASSET)),
                        StandardCharsets.UTF_8);
        String forceSdrSrc =
                new String(
                        Files.readAllBytes(
                                assetsDir.resolve(MpvPlayer.DOVI_P5_FORCE_IPT_SDR_SHADER_ASSET)),
                        StandardCharsets.UTF_8);
        String guardSrc =
                new String(
                        Files.readAllBytes(assetsDir.resolve(MpvPlayer.DOVI_P5_SHADER_ASSET)),
                        StandardCharsets.UTF_8);

        String forcePqCode = forcePqSrc.replaceAll("(?m)^\\s*//.*$", "");
        String forceSdrCode = forceSdrSrc.replaceAll("(?m)^\\s*//.*$", "");
        String guardCode = guardSrc.replaceAll("(?m)^\\s*//.*$", "");

        // 1. vo=gpu-compatible ForceIPT shaders must NEVER call libplacebo-only linearize()
        //    (which triggers gl_sc_error_state -> solid RGB(0,13,128) blue screen in vo=gpu)
        check(
                !forcePqCode.contains("linearize(")
                        && !forceSdrCode.contains("linearize(")
                        && !forcePqCode.contains("textureLod(")
                        && !forceSdrCode.contains("textureLod(")
                        && forcePqCode.contains("texture(HOOKED_raw, HOOKED_pos)")
                        && forceSdrCode.contains("texture(HOOKED_raw, HOOKED_pos)")
                        && guardCode.contains("#ifdef linearize"),
                "Dolby Vision ForceIPT shaders omit libplacebo-only linearize() and textureLod() so vo=gpu compiles without blue screen");

        // 2. Profile 7 & Profile 8 with colormatrix=dolbyvision must NOT mount Profile 5 IPT shader
        // on vo=gpu
        check(
                MpvPlayer.resolveDolbyVisionP5ShaderMode(7, "dolbyvision", "pq", "no", "gpu")
                                == MpvPlayer.DOVI_SHADER_NONE
                        && MpvPlayer.resolveDolbyVisionP5ShaderMode(
                                        8, "dolbyvision", "pq", "no", "gpu")
                                == MpvPlayer.DOVI_SHADER_NONE
                        && MpvPlayer.resolveDolbyVisionP5ShaderMode(
                                        5, "dolbyvision", "pq", "no", "gpu")
                                == MpvPlayer.DOVI_SHADER_FORCE_IPT
                        && MpvPlayer.resolveDolbyVisionP5ShaderMode(
                                        -1, "dolbyvision", "pq", "no", "gpu")
                                == MpvPlayer.DOVI_SHADER_FORCE_IPT
                        && MpvPlayer.resolveDolbyVisionP5ShaderMode(
                                        5, "dolbyvision", "pq", "no", "gpu-next")
                                == MpvPlayer.DOVI_SHADER_PASSTHROUGH_GUARD,
                "resolveDolbyVisionP5ShaderMode skips Profile 7/8 on vo=gpu while keeping Profile 5 ForceIPT and gpu-next pass-through guard");

        // 3. Downstream PQ vs SDR ForceIPT shader selection & cache version bump
        check(
                "/pq.glsl"
                                .equals(
                                        MpvPlayer.resolveForceIptShaderPath(
                                                "pq", "/pq.glsl", "/sdr.glsl"))
                        && "/pq.glsl"
                                .equals(
                                        MpvPlayer.resolveForceIptShaderPath(
                                                "smpte2084", "/pq.glsl", "/sdr.glsl"))
                        && "/sdr.glsl"
                                .equals(
                                        MpvPlayer.resolveForceIptShaderPath(
                                                "bt.1886", "/pq.glsl", "/sdr.glsl"))
                        && "/sdr.glsl"
                                .equals(
                                        MpvPlayer.resolveForceIptShaderPath(
                                                "", "/pq.glsl", "/sdr.glsl")),
                "resolveForceIptShaderPath routes PQ/HLG streams to PQ shader and BT.1886/empty streams to SDR shader");

        String mpvSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MpvPlayer.java")),
                        StandardCharsets.UTF_8);
        check(
                mpvSrc.contains("DolbyVision_P5_ForceIPT_v2.glsl")
                        && mpvSrc.contains("DolbyVision_P5_IPT_v3.glsl")
                        && mpvSrc.contains("DolbyVision_P5_ForceIPT_SDR_v1.glsl")
                        && mpvSrc.contains(
                                "syncDolbyVisionFallbackShader();\n            MPVLib.setPropertyString(\"vo\", targetVo);"),
                "MpvPlayer bumps cached shader filenames and syncs glsl-shaders inside rebindAttachedSurfaceVo while vo=null");
    }

    private static void verifyItem14ContinueWatchingDanmakuImeAndPipCrash(Path srcDir)
            throws Exception {
        // 1. Continue-watching poster integrity: colliding numeric vod_id across different titles
        //    must NEVER copy posters, carry stale TMDB/Douban IDs, or cross-delete unrelated works.
        WatchHistory.Entry santiNoPoster = new WatchHistory.Entry();
        santiNoPoster.site = "cms_a";
        santiNoPoster.id = "10086";
        santiNoPoster.title = "三体第一季";
        santiNoPoster.poster = "";
        santiNoPoster.updated = 2_000_000L;

        WatchHistory.Entry xinsuWithPoster = new WatchHistory.Entry();
        xinsuWithPoster.site = "cms_a::deadbeef";
        xinsuWithPoster.id = "10086";
        xinsuWithPoster.title = "心诉";
        xinsuWithPoster.poster = "https://img.example/xinsu.jpg";
        xinsuWithPoster.tmdbKey = "tv:99999";
        xinsuWithPoster.updated = 1_000_000L;

        WatchHistory.Entry santiTvSibling = new WatchHistory.Entry();
        santiTvSibling.site = "cms_a::12345678";
        santiTvSibling.id = "10086";
        santiTvSibling.title = "三体第一季";
        santiTvSibling.poster = "https://img.example/santi.jpg";
        santiTvSibling.updated = 1_500_000L;

        List<WatchHistory.Entry> collapsed =
                WatchHistory.collapseCrossDeviceDuplicates(
                        Arrays.asList(santiNoPoster, xinsuWithPoster, santiTvSibling), null);
        check(
                collapsed.size() == 2
                        && "三体第一季".equals(collapsed.get(0).title)
                        && "https://img.example/santi.jpg".equals(collapsed.get(0).poster)
                        && "心诉".equals(collapsed.get(1).title)
                        && "https://img.example/xinsu.jpg".equals(collapsed.get(1).poster),
                "collapseCrossDeviceDuplicates merges only matching works and never backfills unrelated posters on colliding vod_id");

        List<String> dupKeys =
                WatchHistory.matchingDuplicateKeys(
                        Arrays.asList(santiNoPoster, xinsuWithPoster, santiTvSibling),
                        santiNoPoster,
                        null);
        check(
                dupKeys.contains(santiNoPoster.key())
                        && dupKeys.contains(santiTvSibling.key())
                        && !dupKeys.contains(xinsuWithPoster.key()),
                "matchingDuplicateKeys excludes different titles sharing a colliding vod_id");

        // Reused CMS vod_id in upsert(), buildPlaybackEntry(), CrossSourceHistoryMerger & CloudSync
        // must not carry stale poster/tmdb/douban metadata across different titles
        WatchHistory.Entry oldReused = new WatchHistory.Entry();
        oldReused.site = "cms_a";
        oldReused.id = "42";
        oldReused.title = "心诉";
        oldReused.poster = "https://img.example/xinsu.jpg";
        oldReused.tmdbKey = "tv:77777";
        oldReused.doubanId = "1234567";
        oldReused.updated = 1_000_000L;
        String rawHist = WatchHistory.upsert("[]", oldReused);

        WatchHistory.Entry newReused = new WatchHistory.Entry();
        newReused.site = "cms_a";
        newReused.id = "42";
        newReused.title = "三体第一季";
        newReused.poster = "";
        newReused.updated = 2_000_000L;
        List<WatchHistory.Entry> afterUpsert =
                WatchHistory.read(WatchHistory.upsert(rawHist, newReused));
        check(
                afterUpsert.size() == 1
                        && "".equals(afterUpsert.get(0).poster)
                        && "".equals(afterUpsert.get(0).tmdbKey)
                        && "".equals(afterUpsert.get(0).doubanId),
                "WatchHistory.upsert does not carry stale poster/tmdb/douban metadata across different titles reusing a vod_id");

        WatchHistory.Entry builtReused =
                WatchHistory.buildPlaybackEntry(
                        "cms_a",
                        "42",
                        "三体第一季",
                        "",
                        "主线",
                        "line_1",
                        "",
                        "第7集",
                        "https://play.example/ep7",
                        6,
                        695_000,
                        3_556_000,
                        2_000_000L,
                        oldReused,
                        "",
                        "",
                        "");
        check(
                "".equals(builtReused.tmdbKey) && "".equals(builtReused.doubanId),
                "WatchHistory.buildPlaybackEntry never stamps an unrelated reused-id bookmark's tmdb/douban IDs");

        // Same work with matching TMDB ID or CMS serial suffix updates MUST remain compatible
        WatchHistory.Entry serialV1 = new WatchHistory.Entry();
        serialV1.site = "cms_a";
        serialV1.id = "100";
        serialV1.title = "三体 更新至10集";
        serialV1.poster = "https://img.example/santi.jpg";
        serialV1.tmdbKey = "tv:197067";
        serialV1.doubanId = "26647087";
        serialV1.updated = 1_000_000L;
        WatchHistory.Entry serialV2 = new WatchHistory.Entry();
        serialV2.site = "cms_a";
        serialV2.id = "100";
        serialV2.title = "三体 全30集";
        serialV2.poster = "";
        serialV2.updated = 2_000_000L;
        WatchHistory.Entry serialTmdbSibling = new WatchHistory.Entry();
        serialTmdbSibling.site = "cms_a::deadbeef";
        serialTmdbSibling.id = "100";
        serialTmdbSibling.title = "三体 第1季";
        serialTmdbSibling.tmdbKey = "tv:197067";
        serialTmdbSibling.updated = 1_500_000L;
        WatchHistory.Entry season1 = new WatchHistory.Entry();
        season1.site = "cms_a";
        season1.id = "100";
        season1.title = "庆余年 第一季";
        season1.tmdbKey = "tv:96228";
        season1.doubanId = "25853071";
        WatchHistory.Entry season2 = new WatchHistory.Entry();
        season2.site = "cms_a";
        season2.id = "100";
        season2.title = "庆余年 第二季";
        season2.tmdbKey = "tv:96228";
        season2.doubanId = "34937650";
        check(
                WatchHistory.areEntriesSameWork(serialV1, serialV2)
                        && WatchHistory.areEntriesSameWork(serialV1, serialTmdbSibling)
                        && !WatchHistory.areEntriesSameWork(season1, season2)
                        && !CloudSync.areCrossDeviceHistoryEntriesCompatible(oldReused, newReused),
                "areEntriesSameWork matches CMS serial suffixes & shared TMDB IDs while blocking conflicting doubanId seasons and same-key unrelated works in CloudSync");

        // Douban/TMDB/Bangumi poster title matching rejects unrelated & single-char covers
        String unrelatedDoubanJson =
                "{\"subjects\":{\"items\":[{\"target_type\":\"tv\",\"target\":{\"title\":\"心诉\",\"year\":\"2026\",\"cover_url\":\"https://img1.doubanio.com/view/photo/s_ratio_poster/public/p12345.jpg\"}}]}}";
        check(
                ""
                                .equals(
                                        ImageLoader.parseDoubanSearchItemsForPoster(
                                                unrelatedDoubanJson, "三体第一季", "三体", "2023"))
                        && !ImageLoader.posterTitleMatches("三", "三体第一季")
                        && !ImageLoader.posterTitleMatches("", "三体第一季")
                        && ImageLoader.posterTitleMatches("三体", "三体第一季"),
                "ImageLoader poster title matching rejects unrelated, empty, and single-char covers");

        String homeSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileHomePage.java")),
                        StandardCharsets.UTF_8);
        String transSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobilePosterTransition.java")),
                        StandardCharsets.UTF_8);
        String pillSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileDynamicPill.java")),
                        StandardCharsets.UTF_8);
        String histGallerySrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileHistoryGalleryPage.java")),
                        StandardCharsets.UTF_8);
        String imgSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("ImageLoader.java")),
                        StandardCharsets.UTF_8);
        check(
                homeSrc.contains("ImageLoader.detachImageViews(parent);")
                        && homeSrc.contains("refreshHomeHistoryInPlaceAndPill()")
                        && transSrc.contains("slotForTab(MobileRootShell.TAB_HOME)")
                        && histGallerySrc.contains("ImageLoader.detachImageViews(contentCol);")
                        && imgSrc.contains("iv.setTag(null);")
                        && pillSrc.contains(
                                "cachedResumePosterUrl = \"\";\n"
                                        + "                    resumePosterView.setTag(null);\n"
                                        + "                    resumePosterView.setImageDrawable(null);"),
                "Home/History detach+tag-clear, transition slot target, and dynamic pill empty/null-history poster clear are wired");

        // 2. Fullscreen landscape manual danmaku search IME height compaction
        //    Reproduces 2000x929 phone landscape with 534px IME (~194dp) and 0px hidden status bar
        check(
                MobileBottomSheet.shouldUseCompactImeLayout(929, 534, 0, 660)
                        && !MobileBottomSheet.shouldUseCompactImeLayout(2400, 750, 100, 660)
                        && !MobileBottomSheet.shouldUseCompactImeLayout(929, 0, 0, 660),
                "shouldUseCompactImeLayout triggers strictly when IME leaves tight vertical budget");
        check(
                MobileBottomSheet.computeImeSheetMaxHeightPx(929, 534, 0, 0, 11) == 384
                        && MobileBottomSheet.computeImeSheetMaxHeightPx(929, 534, 100, 140, 11)
                                < 200,
                "computeImeSheetMaxHeightPx gives ~384px usable sheet height in 929px fullscreen landscape once redundant bottomMargin & statusBar are reclaimed");

        String sheetSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileBottomSheet.java")),
                        StandardCharsets.UTF_8);
        String danmuMgrSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("DanmuSourceManager.java")),
                        StandardCharsets.UTF_8);
        check(
                sheetSrc.contains("shouldUseCompactImeLayout(")
                        && sheetSrc.contains("computeImeSheetMaxHeightPx(")
                        && sheetSrc.contains("setImeActive(ime > 0)")
                        && sheetSrc.contains("Math.max(1, effectiveMax - chromeH)")
                        && !sheetSrc.contains(
                                "if (fullscreenPlayerHost) {\n                w.addFlags(WindowManager.LayoutParams.FLAG_FULLSCREEN);")
                        && sheetSrc.contains("android.view.WindowInsets.Type.statusBars()")
                        && danmuMgrSrc.contains("titleEt.setImeOptions(searchImeOpts);")
                        && danmuMgrSrc.contains(
                                "et.setImeOptions(android.view.inputmethod.EditorInfo.IME_FLAG_NO_EXTRACT_UI);"),
                "MobileBottomSheet & DanmuSourceManager preserve API 23-29 IME resize, clamp remaining>=1, and scope IME_ACTION_SEARCH to manual match inputs");

        // 3. System PiP on API 31-37 home gesture + floating mini-player double-tap NPE fix
        check(
                MobilePlaybackPolicy.enterOnLeave(31, true)
                        && MobilePlaybackPolicy.enterOnLeave(37, true)
                        && !MobilePlaybackPolicy.enterOnLeave(37, false)
                        && !MobilePlaybackPolicy.enterOnLeave(25, true),
                "MobilePlaybackPolicy.enterOnLeave allows onUserLeaveHint PiP fallback on API 26..37+");

        String mainSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MainActivity.java")),
                        StandardCharsets.UTF_8);
        String miniSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("MobileFloatingMiniPlayer.java")),
                        StandardCharsets.UTF_8);
        int detectorIdx = miniSrc.indexOf("detector.onTouchEvent(event);");
        int guardIdx =
                miniSrc.indexOf(
                        "if (inSystemPip || closed || cardView == null) return true;",
                        Math.max(0, detectorIdx));
        int cancelIdx = miniSrc.indexOf("cardView.animate().cancel();", Math.max(0, detectorIdx));
        check(
                mainSrc.contains("!isInPipModeSafe()")
                        && mainSrc.contains("sanitizePipSourceRectHint(")
                        && mainSrc.contains("catch (IllegalArgumentException badHint)")
                        && detectorIdx >= 0
                        && guardIdx > detectorIdx
                        && cancelIdx > guardIdx,
                "MainActivity falls back to enterAppPip on onUserLeaveHint with safe sourceRectHint retry, and MobileFloatingMiniPlayer guards null cardView after detector.onTouchEvent");
    }

    private static byte[] buildTestBdavM2tsPacket192(long pcrBase90k, long pts90k, long dts90k) {
        byte[] pkt = new byte[192];
        Arrays.fill(pkt, (byte) 0xFF);
        int ts = 4;
        pkt[ts] = 0x47;
        pkt[ts + 1] = (byte) (0x40 | 0x10); // PUSI=1, PID=0x1011
        pkt[ts + 2] = 0x11;
        pkt[ts + 3] = 0x30; // adaptation + payload
        pkt[ts + 4] = 7; // adaptation_field_length
        pkt[ts + 5] = (byte) 0x90; // discontinuity_indicator=1, PCR_flag=1
        pkt[ts + 6] = (byte) ((pcrBase90k >>> 25) & 0xFF);
        pkt[ts + 7] = (byte) ((pcrBase90k >>> 17) & 0xFF);
        pkt[ts + 8] = (byte) ((pcrBase90k >>> 9) & 0xFF);
        pkt[ts + 9] = (byte) ((pcrBase90k >>> 1) & 0xFF);
        pkt[ts + 10] = (byte) ((((int) (pcrBase90k & 1L)) << 7) | 0x7E);
        pkt[ts + 11] = 0x00;

        int pes = ts + 12;
        pkt[pes] = 0x00;
        pkt[pes + 1] = 0x00;
        pkt[pes + 2] = 0x01;
        pkt[pes + 3] = (byte) 0xE0; // video stream
        pkt[pes + 4] = 0x00;
        pkt[pes + 5] = 0x20;
        pkt[pes + 6] = (byte) 0x80;
        pkt[pes + 7] = (byte) 0xC0; // PTS + DTS
        pkt[pes + 8] = 10;
        encodePesTs5(pkt, pes + 9, 0x30, pts90k);
        encodePesTs5(pkt, pes + 14, 0x10, dts90k);
        return pkt;
    }

    private static void encodePesTs5(byte[] b, int p, int prefixNib, long ts33) {
        b[p] = (byte) (prefixNib | (((int) (ts33 >>> 29)) & 0x0E) | 0x01);
        b[p + 1] = (byte) ((ts33 >>> 22) & 0xFF);
        b[p + 2] = (byte) ((((int) (ts33 >>> 14)) & 0xFE) | 0x01);
        b[p + 3] = (byte) ((ts33 >>> 7) & 0xFF);
        b[p + 4] = (byte) ((((int) (ts33 << 1)) & 0xFE) | 0x01);
    }

    private static long readPcrBase90k(byte[] b, int pktOff) {
        int p = pktOff + 4 + 6;
        return (((long) (b[p] & 0xFF)) << 25)
                | (((long) (b[p + 1] & 0xFF)) << 17)
                | (((long) (b[p + 2] & 0xFF)) << 9)
                | (((long) (b[p + 3] & 0xFF)) << 1)
                | (((long) (b[p + 4] & 0x80)) >>> 7);
    }

    private static long readPesTs90k(byte[] b, int pktOff, boolean pts) {
        int p = pktOff + 4 + 12 + (pts ? 9 : 14);
        return (((long) (b[p] & 0x0E)) << 29)
                | (((long) (b[p + 1] & 0xFF)) << 22)
                | (((long) (b[p + 2] & 0xFE)) << 14)
                | (((long) (b[p + 3] & 0xFF)) << 7)
                | (((long) (b[p + 4] & 0xFE)) >>> 1);
    }

    private static byte[] buildMplsWithStillFlag(
            String[] clips, long[] inTicks, long[] outTicks, int[] stillModes) {
        ByteArrayOutputStream itemsBuf = new ByteArrayOutputStream();
        for (int i = 0; i < clips.length; i++) {
            byte[] item = new byte[34];
            item[0] = 0;
            item[1] = 32; // itemLen = 32
            byte[] c = clips[i].getBytes(StandardCharsets.ISO_8859_1);
            System.arraycopy(c, 0, item, 2, Math.min(5, c.length));
            byte[] codec = "M2TS".getBytes(StandardCharsets.ISO_8859_1);
            System.arraycopy(codec, 0, item, 7, 4);
            putBe32(item, 14, inTicks[i]); // base(2) + 12 = 14
            putBe32(item, 18, outTicks[i]); // base(2) + 16 = 18
            item[31] = (byte) (stillModes[i] & 0xFF); // base(2) + 29 = 31
            itemsBuf.write(item, 0, item.length);
        }
        byte[] items = itemsBuf.toByteArray();
        byte[] mpls = new byte[64 + 10 + items.length];
        mpls[0] = 'M';
        mpls[1] = 'P';
        mpls[2] = 'L';
        mpls[3] = 'S';
        putBe32(mpls, 8, 64);
        mpls[64 + 6] = (byte) ((clips.length >>> 8) & 0xFF);
        mpls[64 + 7] = (byte) (clips.length & 0xFF);
        System.arraycopy(items, 0, mpls, 64 + 10, items.length);
        return mpls;
    }

    private static void putBe32(byte[] b, int off, long val) {
        b[off] = (byte) ((val >>> 24) & 0xFF);
        b[off + 1] = (byte) ((val >>> 16) & 0xFF);
        b[off + 2] = (byte) ((val >>> 8) & 0xFF);
        b[off + 3] = (byte) (val & 0xFF);
    }

    private static void putLe32(byte[] b, int off, long val) {
        b[off] = (byte) (val & 0xFF);
        b[off + 1] = (byte) ((val >>> 8) & 0xFF);
        b[off + 2] = (byte) ((val >>> 16) & 0xFF);
        b[off + 3] = (byte) ((val >>> 24) & 0xFF);
    }

    private static int writeIsoRec(
            byte[] buf, int pos, String name, boolean isDir, int sector, int size) {
        byte[] nb = name.getBytes(StandardCharsets.ISO_8859_1);
        int len = 33 + nb.length + ((nb.length & 1) == 0 ? 1 : 0);
        buf[pos] = (byte) len;
        putLe32(buf, pos + 2, sector);
        putLe32(buf, pos + 10, size);
        buf[pos + 25] = (byte) (isDir ? 0x02 : 0x00);
        buf[pos + 32] = (byte) nb.length;
        System.arraycopy(nb, 0, buf, pos + 33, nb.length);
        return pos + len;
    }

    private static byte[] buildMultiClipIso9660(
            byte[] mpls1, byte[] mpls800, byte[] c1, byte[] c2, byte[] c3, byte[] c99) {
        final int sec = 2048;
        byte[] img = new byte[48 * sec];
        int pvd = 16 * sec;
        img[pvd] = 1;
        System.arraycopy("CD001".getBytes(StandardCharsets.ISO_8859_1), 0, img, pvd + 1, 5);
        img[pvd + 128] = 0;
        img[pvd + 129] = 8; // 2048 LE
        putLe32(img, pvd + 156 + 2, 18);
        putLe32(img, pvd + 156 + 10, sec);
        img[17 * sec] = (byte) 255;
        System.arraycopy("CD001".getBytes(StandardCharsets.ISO_8859_1), 0, img, 17 * sec + 1, 5);
        writeIsoRec(img, 18 * sec, "BDMV", true, 19, sec);
        int p19 = writeIsoRec(img, 19 * sec, "PLAYLIST", true, 20, sec);
        writeIsoRec(img, p19, "STREAM", true, 21, sec);

        int p20 = writeIsoRec(img, 20 * sec, "00001.MPLS;1", false, 22, mpls1.length);
        writeIsoRec(img, p20, "00800.MPLS;1", false, 23, mpls800.length);
        System.arraycopy(mpls1, 0, img, 22 * sec, mpls1.length);
        System.arraycopy(mpls800, 0, img, 23 * sec, mpls800.length);

        int p21 = writeIsoRec(img, 21 * sec, "00001.M2TS;1", false, 24, c1.length);
        p21 = writeIsoRec(img, p21, "00002.M2TS;1", false, 25, c2.length);
        p21 = writeIsoRec(img, p21, "00003.M2TS;1", false, 26, c3.length);
        writeIsoRec(img, p21, "00099.M2TS;1", false, 27, c99.length);
        System.arraycopy(c1, 0, img, 24 * sec, c1.length);
        System.arraycopy(c2, 0, img, 25 * sec, c2.length);
        System.arraycopy(c3, 0, img, 26 * sec, c3.length);
        System.arraycopy(c99, 0, img, 27 * sec, c99.length);
        return img;
    }

    private static byte[] httpGetBytes(String url, String rangeHeader) throws Exception {
        java.net.HttpURLConnection conn =
                (java.net.HttpURLConnection) new java.net.URL(url).openConnection();
        conn.setConnectTimeout(3000);
        conn.setReadTimeout(3000);
        if (rangeHeader != null) conn.setRequestProperty("Range", rangeHeader);
        try (java.io.InputStream in = conn.getInputStream()) {
            ByteArrayOutputStream bos = new ByteArrayOutputStream();
            byte[] buf = new byte[512];
            int n;
            while ((n = in.read(buf)) != -1) {
                bos.write(buf, 0, n);
            }
            return bos.toByteArray();
        } finally {
            conn.disconnect();
        }
    }
}
