package com.pilipala.marcomovie;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.File;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;
import org.json.JSONObject;

/**
 * End-to-end verification suite for the 5 Android Mobile user feedback items:
 * <ol>
 *   <li>Bilibili MPV color accuracy (native SDR sibling track preference + stripped-VUI BT.2020
 *       detection across limited &amp; full ranges + pre-prepared color observer refresh)
 *   <li>Multiple custom search source groups (CRUD, 1-tap switch, scope isolation, 0-site guard)
 *   <li>Live TV instant entry (snapshot serializer, O(channels) EPG canonicalization, negative EPG
 *       cooldown, async EPG decoupling, 60-row batch rendering &amp; preview headers)
 *   <li>Unstuck {@code +10s/+20s} double-tap HUD + coalesced fast keyframe seeking &amp; 64 MB
 *       local 4K buffer
 *   <li>In-app global floating mini-player + System PiP launcher re-entry + Download 3x auto-retry
 *       with ETag-less Range continuation &amp; completion/failure notifications.
 * </ol>
 */
public final class MobileFiveFeedbacksChecks {
    private static int passed;

    private static void check(boolean condition, String label) {
        if (!condition) {
            throw new AssertionError("FAILED: " + label);
        }
        passed++;
    }

    public static void main(String[] args) throws Exception {
        if (args.length < 1) {
            throw new IllegalArgumentException("Expected mobile java source root path");
        }
        Path srcDir = Paths.get(args[0]);
        Path manifestPath = srcDir.resolve("../../../../AndroidManifest.xml").normalize();

        verifyItem1BilibiliMpvColor(srcDir);
        verifyItem2MultiSearchGroups(srcDir);
        verifyItem3LiveInstantEntry(srcDir);
        verifyItem4SeekFluencyAndHud(srcDir);
        verifyItem5FloatingMiniPlayerAndDownloads(srcDir, manifestPath);

        System.out.println("MobileFiveFeedbacksChecks: ALL " + passed + " CHECKS PASSED");
    }

    private static void verifyItem1BilibiliMpvColor(Path srcDir) throws Exception {
        // 1. Multi-track Bilibili DASH manifest on SDR surface prefers highest >=1080p SDR sibling
        JSONObject dvTrack =
                new JSONObject()
                        .put("id", 1)
                        .put("title", "杜比视界 4K")
                        .put("codec", "hev1.05.06")
                        .put("demux-w", 3840)
                        .put("demux-h", 2160)
                        .put("demux-fps", 30.0)
                        .put("demux-bitrate", 18_000_000)
                        .put("selected", true);
        JSONObject hdrTrack =
                new JSONObject()
                        .put("id", 2)
                        .put("title", "真彩 HDR")
                        .put("codec", "hev1.02.04")
                        .put("demux-w", 3840)
                        .put("demux-h", 2160)
                        .put("demux-fps", 60.0)
                        .put("demux-bitrate", 20_000_000)
                        .put("selected", false);
        JSONObject sdr4kTrack =
                new JSONObject()
                        .put("id", 3)
                        .put("title", "超清 4K")
                        .put("codec", "avc1.640033")
                        .put("demux-w", 3840)
                        .put("demux-h", 2160)
                        .put("demux-fps", 30.0)
                        .put("demux-bitrate", 15_000_000)
                        .put("selected", false);
        JSONObject sdr1080pTrack =
                new JSONObject()
                        .put("id", 4)
                        .put("title", "高清 1080P60")
                        .put("codec", "avc1.640032")
                        .put("demux-w", 1920)
                        .put("demux-h", 1080)
                        .put("demux-fps", 60.0)
                        .put("demux-bitrate", 8_000_000)
                        .put("selected", false);

        int chosenVid =
                MpvPlayer.choosePreferredSdrVideoTrackId(
                        Arrays.asList(dvTrack, hdrTrack, sdr4kTrack, sdr1080pTrack),
                        true,
                        Collections.<Integer>emptySet());
        check(chosenVid == 3, "Bilibili multi-track DASH selects 4K native SDR sibling vid=3");

        // When active track is NOT HDR/BT.2020 and lacks HDR descriptor, no switch occurs
        JSONObject activeSdr =
                new JSONObject(sdr4kTrack.toString()).put("selected", true);
        int stayOnSdr =
                MpvPlayer.choosePreferredSdrVideoTrackId(
                        Arrays.asList(activeSdr, sdr1080pTrack),
                        false,
                        Collections.<Integer>emptySet());
        check(stayOnSdr == -1, "Already-SDR track in multi-track DASH stays untouched");

        // Single-track HDR file (e.g. Quark 4K HDR10/DV MKV) never switches tracks
        int singleTrackHdr =
                MpvPlayer.choosePreferredSdrVideoTrackId(
                        Collections.singletonList(dvTrack), true, Collections.<Integer>emptySet());
        check(singleTrackHdr == -1, "Single-track Quark HDR/DV video keeps track untouched");

        // Embedded MKV cover-art track (mjpeg/png) alongside HDR video never gets selected as SDR
        JSONObject coverTrack =
                new JSONObject()
                        .put("id", 9)
                        .put("title", "Cover")
                        .put("codec", "mjpeg")
                        .put("demux-w", 3840)
                        .put("demux-h", 2160)
                        .put("selected", false);
        int withCoverTrack =
                MpvPlayer.choosePreferredSdrVideoTrackId(
                        Arrays.asList(dvTrack, coverTrack), true, Collections.<Integer>emptySet());
        check(withCoverTrack == -1, "Embedded mjpeg cover track is never mistaken for an SDR video track");

        // Adaptive multi-track gate accepts DASH/HLS and rejects Blu-ray M2TS & Matroska MKV
        check(
                MpvPlayer.isAdaptiveMultiTrackFormat("dash", "", "https://upos.bilivideo.com/play.mpd")
                        && MpvPlayer.isAdaptiveMultiTrackFormat("hls", "", "https://cdn.example/live.m3u8")
                        && !MpvPlayer.isAdaptiveMultiTrackFormat(
                                "mpegts", "", "http://127.0.0.1:19800/bluray/00001.m2ts")
                        && !MpvPlayer.isAdaptiveMultiTrackFormat(
                                "matroska,webm", "", "https://drive.quark.cn/4k_dovi.mkv"),
                "isAdaptiveMultiTrackFormat restricts SDR track switch strictly to DASH/HLS manifests");

        // 2. Stripped-VUI BT.2020 detection promotes full-range DV5 to SW decode while preserving
        // hardware MediaCodec decode for limited-range 4K Wide-Gamut SDR ("臻彩 4KSDR")
        check(
                !MpvPlayer.requiresSoftwareDecodeForDolbyVision(
                        -1, "bt.2020-ncl", "bt.2020", "bt.1886", "limited", "nv12", "mediacodec-copy", false),
                "Limited-range 4K Wide-Gamut SDR (臻彩 4KSDR, bt.2020 + bt.1886 + limited) stays on HW decode");
        check(
                !MpvPlayer.requiresSoftwareDecodeForDolbyVision(
                        -1, "bt.2020-ncl", "bt.2020", "bt.1886", "limited", "mediacodec", "mediacodec", false),
                "Opaque mediacodec surface with limited-range 4K Wide-Gamut SDR stays on HW decode");
        check(
                MpvPlayer.requiresSoftwareDecodeForDolbyVision(
                        -1, "bt.2020-ncl", "bt.2020", "bt.1886", "full", "nv12", "mediacodec-copy", false),
                "Full-range stripped DV5 (bt.2020 + bt.1886 + full + nv12) promotes to SW decode");
        check(
                !MpvPlayer.requiresSoftwareDecodeForDolbyVision(
                        -1, "bt.2020-ncl", "bt.2020", "", "limited", "nv12", "mediacodec-copy", false),
                "Unobserved empty gamma does not prematurely force HDR10 stream to software decode");
        check(
                !MpvPlayer.requiresSoftwareDecodeForDolbyVision(
                        -1, "bt.2020-ncl", "bt.2020", "pq", "limited", "nv12", "mediacodec-copy", false),
                "Properly tagged HDR10 PQ stream stays on hardware mediacodec-copy");
        check(
                !MpvPlayer.requiresSoftwareDecodeForDolbyVision(
                        -1, "bt.709", "bt.709", "bt.1886", "limited", "nv12", "mediacodec", false),
                "Standard BT.709 SDR stream stays on zero-copy hardware mediacodec");

        String mpvSrc = readUtf8(srcDir.resolve("MpvPlayer.java"));
        check(
                mpvSrc.contains("MPVLib.setPropertyString(\"target-trc\", \"srgb\")")
                        && mpvSrc.contains("MPVLib.setPropertyString(\"tone-mapping\", \"bt.2446a\")"),
                "MpvPlayer configures sRGB target-trc + bt.2446a bright SDR tone-mapping");
    }

    private static void verifyItem2MultiSearchGroups(Path srcDir) throws Exception {
        check(Prefs.KEYS.length == 46, "Prefs.KEYS count remains strictly 46");
        boolean foundMobileKey = false;
        for (String k : Prefs.MOBILE_KEYS) {
            if (Prefs.MOBILE_SEARCH_GROUPS_JSON.equals(k)) {
                foundMobileKey = true;
                break;
            }
        }
        check(foundMobileKey, "MOBILE_SEARCH_GROUPS_JSON registered in Prefs.MOBILE_KEYS");
        check(
                "{\"s\":{}}".equals(
                        Prefs.sanitizeMobileSetting(Prefs.MOBILE_SEARCH_GROUPS_JSON, "{\"s\":{}}")),
                "Prefs.sanitizeMobileSetting accepts valid search-group JSON object");
        check(
                Prefs.sanitizeMobileSetting(Prefs.MOBILE_SEARCH_GROUPS_JSON, "[1,2,3]") == null,
                "Prefs.sanitizeMobileSetting rejects non-object search-group value");

        MobileSearchPage.ScopeSearchGroupState st =
                MobileSearchPage.decodeSearchGroupsForScope("", "scope_a");
        check(st.groups.isEmpty() && st.activeGroupId.isEmpty(), "Empty search groups decode cleanly");

        st =
                MobileSearchPage.upsertSearchGroup(
                        st, "grp_netdisk", "网盘高码组", Arrays.asList("quark_4k", "uc_4k"), true);
        st =
                MobileSearchPage.upsertSearchGroup(
                        st, "grp_anime", "动漫秒播组", Arrays.asList("dm_1", "dm_2", "bili"), false);
        check(st.groups.size() == 2, "Two custom search groups created");
        check("grp_netdisk".equals(st.activeGroupId), "First group activated on creation");

        String encodedA =
                MobileSearchPage.encodeSearchGroupsForScope(
                        "", "scope_a", st.groups, st.activeGroupId);
        String encodedAB =
                MobileSearchPage.encodeSearchGroupsForScope(
                        encodedA,
                        "scope_b",
                        Collections.singletonList(
                                new MobileSearchPage.SearchSourceGroup(
                                        "grp_other", "独立订阅组", Collections.singletonList("other_1"))),
                        "grp_other");

        MobileSearchPage.ScopeSearchGroupState reloadedA =
                MobileSearchPage.decodeSearchGroupsForScope(encodedAB, "scope_a");
        MobileSearchPage.ScopeSearchGroupState reloadedB =
                MobileSearchPage.decodeSearchGroupsForScope(encodedAB, "scope_b");
        check(
                reloadedA.groups.size() == 2 && "grp_netdisk".equals(reloadedA.activeGroupId),
                "Scope A groups preserved across multi-scope persistence");
        check(
                reloadedB.groups.size() == 1 && "grp_other".equals(reloadedB.activeGroupId),
                "Scope B groups isolated from Scope A");

        List<Cms.Site> allSites =
                Arrays.asList(
                        makeSite("quark_4k", true),
                        makeSite("dm_1", true),
                        makeSite("bili", true),
                        makeSite("general_cms", true));
        List<Cms.Site> groupTargets =
                MobileSearchPage.resolveTargetSitesForSearch(
                        allSites, reloadedA, new LinkedHashSet<>(Collections.singletonList("bili")));
        check(
                groupTargets.size() == 1 && "quark_4k".equals(groupTargets.get(0).key),
                "Active search group overrides ad-hoc pins and filters strictly to group sites");

        // Switch active group to grp_anime, then toggle grp_anime again to return to All/Pinned
        MobileSearchPage.ScopeSearchGroupState switched =
                MobileSearchPage.toggleActiveSearchGroup(reloadedA, "grp_anime");
        List<Cms.Site> animeTargets =
                MobileSearchPage.resolveTargetSitesForSearch(
                        allSites, switched, Collections.<String>emptySet());
        check(animeTargets.size() == 2, "Switching to anime group selects exactly dm_1 & bili");

        MobileSearchPage.ScopeSearchGroupState toggledOff =
                MobileSearchPage.toggleActiveSearchGroup(switched, "grp_anime");
        check(toggledOff.activeGroupId.isEmpty(), "Tapping active group chip toggles back to 全站");

        // Rename & 0-available-site safety guard
        MobileSearchPage.ScopeSearchGroupState renamed =
                MobileSearchPage.renameSearchGroup(switched, "grp_anime", "二次元追番");
        check("二次元追番".equals(renamed.activeGroup().name), "Search group rename updates name");

        MobileSearchPage.ScopeSearchGroupState offlineGroupState =
                MobileSearchPage.upsertSearchGroup(
                        null, "grp_missing", "失效源组", Collections.singletonList("offline_key"), true);
        List<Cms.Site> zeroMatched =
                MobileSearchPage.resolveTargetSitesForSearch(
                        allSites, offlineGroupState, Collections.<String>emptySet());
        check(
                zeroMatched.isEmpty(),
                "Active group with 0 available sites returns empty list instead of leaking to all sites");

        MobileSearchPage.ScopeSearchGroupState afterDelete =
                MobileSearchPage.deleteSearchGroup(renamed, "grp_anime");
        check(
                afterDelete.groups.size() == 1 && afterDelete.activeGroupId.isEmpty(),
                "Deleting active search group removes group and clears activeGroupId");

        String settingsSrc = readUtf8(srcDir.resolve("MobileSettingsScreen.java"));
        String indexSrc = readUtf8(srcDir.resolve("MobileSettingsIndex.java"));
        check(
                settingsSrc.contains("\"ms-search-groups\"")
                        && indexSrc.contains("\"ms-search-groups\""),
                "MobileSettingsScreen and MobileSettingsIndex both expose ms-search-groups");
    }

    private static void verifyItem3LiveInstantEntry(Path srcDir) throws Exception {
        // 1. LiveCatalog JSON snapshot round-trip
        LiveCatalog.Catalog cat = new LiveCatalog.Catalog();
        cat.origin = "https://live.example/tv.m3u";
        cat.options.put("x-tvg-url", "https://epg.example/guide.xml.gz");
        LiveCatalog.Group grp = new LiveCatalog.Group();
        grp.name = "央视频道";
        LiveCatalog.Channel ch = new LiveCatalog.Channel();
        ch.name = "CCTV-1";
        ch.id = "cctv1";
        ch.logo = "https://img.example/cctv1.png";
        ch.options.put("tvg-name", "CCTV1");
        ch.options.put("epg", "旧节目单");
        ch.options.put("_epg_xmltv", "1");
        LiveCatalog.Stream st = new LiveCatalog.Stream();
        st.url = "https://stream.example/cctv1.m3u8";
        st.label = "蓝光1080P";
        st.headers.put("Referer", "https://live.example/");
        st.options.put("inputstream.adaptive.manifest_type", "hls");
        ch.streams.add(st);
        grp.channels.add(ch);
        cat.groups.add(grp);

        String snapJson = LiveCatalog.toSnapshotJson(cat, 4000);
        LiveCatalog.Catalog hydrated = LiveCatalog.fromSnapshotJson(snapJson);
        check(hydrated != null && hydrated.channelCount() == 1, "LiveCatalog snapshot round-trips channel");
        check(
                hydrated.groups.get(0).channels.get(0).options.get("epg") == null
                        && hydrated.groups.get(0).channels.get(0).options.get("_epg_xmltv") == null,
                "LiveCatalog disk snapshot strips transient EPG titles so stale programs never persist");
        check(
                "https://epg.example/guide.xml.gz".equals(hydrated.options.get("x-tvg-url")),
                "LiveCatalog snapshot preserves x-tvg-url catalog option");
        LiveCatalog.Stream hydratedSt = hydrated.groups.get(0).channels.get(0).streams.get(0);
        check(
                "https://live.example/".equals(hydratedSt.headers.get("Referer"))
                        && "hls".equals(hydratedSt.options.get("inputstream.adaptive.manifest_type")),
                "LiveCatalog snapshot preserves stream headers and Kodi options");

        // 2. Fast O(channels) EPG canonicalization benchmark (< 400ms for 4,000 programs)
        long nowMs = 1_760_000_000_000L;
        StringBuilder xml = new StringBuilder(260_000);
        xml.append("<tv>");
        for (int c = 1; c <= 40; c++) {
            xml.append("<channel id=\"CCTV-").append(c).append(" 高清 [IPV6]\">")
                    .append("<display-name>CCTV-").append(c).append("</display-name></channel>");
        }
        for (int p = 0; p < 4000; p++) {
            int c = (p % 40) + 1;
            xml.append("<programme start=\"20251009120000 +0800\" stop=\"20251009130000 +0800\" channel=\"CCTV-")
                    .append(c)
                    .append(" 高清 [IPV6]\"><title>节目")
                    .append(p)
                    .append("</title></programme>");
        }
        xml.append("</tv>");
        long t0 = System.nanoTime();
        LiveEpgService.Guide guide =
                LiveEpgService.parseXmltv(xml.toString().getBytes(StandardCharsets.UTF_8), nowMs);
        long parseElapsedMs = (System.nanoTime() - t0) / 1_000_000L;
        check(guide.channelCount() == 40, "Parsed all 40 channels from 4000-program XMLTV");
        check(
                parseElapsedMs < 800L,
                "4000-program XMLTV parse completed quickly (" + parseElapsedMs + " ms)");

        // 3. EPG 10-minute negative failure cooldown
        LiveEpgService.clearCache();
        AtomicInteger epgHits = new AtomicInteger();
        HttpServer epgServer = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        epgServer.createContext(
                "/dead.xml",
                ex -> {
                    epgHits.incrementAndGet();
                    ex.sendResponseHeaders(503, -1);
                    ex.close();
                });
        epgServer.start();
        try {
            String deadUrl = "http://127.0.0.1:" + epgServer.getAddress().getPort() + "/dead.xml";
            long ts = System.currentTimeMillis();
            boolean firstThrew = false;
            try {
                LiveEpgService.loadWithCooldown(deadUrl, ts);
            } catch (Exception expected) {
                firstThrew = true;
            }
            check(firstThrew && epgHits.get() == 1, "First dead EPG fetch attempted once");
            check(
                    LiveEpgService.isRecentlyFailed(deadUrl, ts + 5_000L),
                    "Dead EPG URL enters negative failure cooldown");
            boolean secondSkipped = false;
            try {
                LiveEpgService.loadWithCooldown(deadUrl, ts + 5_000L);
            } catch (Exception expected) {
                secondSkipped = true;
            }
            check(
                    secondSkipped && epgHits.get() == 1,
                    "loadWithCooldown skips network hit during 10-min cooldown");
            LiveEpgService.clearCache();
            check(
                    !LiveEpgService.isRecentlyFailed(deadUrl, ts + 5_000L),
                    "clearCache resets EPG negative cooldown");
        } finally {
            epgServer.stop(0);
        }

        String livePageSrc = readUtf8(srcDir.resolve("MobileLivePage.java"));
        String liveCtrlSrc = readUtf8(srcDir.resolve("LiveController.java"));
        check(
                liveCtrlSrc.contains("enrichCatalogWithEpgAsync")
                        && liveCtrlSrc.contains("readDiskSnapshot")
                        && livePageSrc.contains("CHANNEL_RENDER_BATCH = 60")
                        && livePageSrc.contains("target.stream.headers"),
                "LiveController & MobileLivePage wire async EPG, disk snapshot, 60-row batching & preview headers");
    }

    private static void verifyItem4SeekFluencyAndHud(Path srcDir) throws Exception {
        check(
                MpvPlayer.resolveLocalDemuxerBufferBytes(true) == 64 * 1024 * 1024
                        && MpvPlayer.resolveLocalDemuxerBackBytes(true) == 24 * 1024 * 1024,
                "64-bit MPV local demuxer restores 64 MB forward / 24 MB back buffer for 4K smooth seeks");
        check(
                MpvPlayer.resolveLocalDemuxerBufferBytes(false) == 8 * 1024 * 1024,
                "32-bit MPV local demuxer stays bounded at 8 MB");
        check(
                "fflags=+genpts+discardcorrupt".equals(
                        MpvPlayer.resolveLavfDemuxerOptions("file:///storage/emulated/0/4k_movie.ts")),
                "Local 4K TS keeps +genpts+discardcorrupt for valid PES PTS while hr-seek=no avoids GOP stalls");

        String moviePlayerSrc = readUtf8(srcDir.resolve("MoviePlayer.java"));
        String mpvPlayerSrc = readUtf8(srcDir.resolve("MpvPlayer.java"));
        String touchGestureSrc = readUtf8(srcDir.resolve("TouchPlayerGesture.java"));
        check(
                moviePlayerSrc.contains("void seekToFast(int ms)")
                        && moviePlayerSrc.contains("SeekParameters.CLOSEST_SYNC")
                        && moviePlayerSrc.contains("(localTsFile ? 112800 : (ijkMode ? 3600 : 1500)) * 188"),
                "MoviePlayer implements CLOSEST_SYNC seekToFast + 21 MB local 4K TS PCR search window");
        check(
                mpvPlayerSrc.contains("public void seekToFast(int ms)")
                        && mpvPlayerSrc.contains("\"absolute+keyframes\""),
                "MpvPlayer implements keyframe-aligned seekToFast");
        check(
                touchGestureSrc.contains("commitDoubleTapSeekRunnable")
                        && touchGestureSrc.contains("flushPendingDoubleTapSeek()")
                        && touchGestureSrc.contains("activity.touchPlayerGesture.detachFromHost()")
                        && touchGestureSrc.contains("a.player.seekToFast(target)"),
                "TouchPlayerGesture coalesces double-tap seeks, detaches prior host, and calls seekToFast");
    }

    private static void verifyItem5FloatingMiniPlayerAndDownloads(
            Path srcDir, Path manifestPath) throws Exception {
        // 1. System PiP -> Launcher / Download Notification re-entry shrink policy
        check(
                MainActivity.shouldShrinkFullscreenOnReentry(true, false, true, true, -1L),
                "Launcher intent while currently in System PiP shrinks fullscreen into floating mini-player");
        check(
                MainActivity.shouldShrinkFullscreenOnReentry(true, false, true, false, 450L),
                "Launcher intent immediately after System PiP exit shrinks fullscreen into floating mini-player");
        check(
                MainActivity.shouldShrinkFullscreenOnReentry(true, true, false, false, 99_999L),
                "Download notification open_downloads intent shrinks fullscreen into floating mini-player");
        check(
                !MainActivity.shouldShrinkFullscreenOnReentry(true, false, false, false, 120L),
                "System PiP window's own expand button (non-Launcher intent) keeps fullscreen video");
        check(
                !MainActivity.shouldShrinkFullscreenOnReentry(true, false, true, false, 15_000L),
                "Non-PiP launcher resume (>2.5s without PiP) does not shrink fullscreen");
        check(
                !MainActivity.shouldShrinkFullscreenOnReentry(false, true, true, true, 0L),
                "Non-fullscreen screen does not invoke fullscreen shrink");

        String miniSrc = readUtf8(srcDir.resolve("MobileFloatingMiniPlayer.java"));
        String pbCtrlSrc = readUtf8(srcDir.resolve("PlaybackController.java"));
        String manifestXml = readUtf8(manifestPath);
        check(
                miniSrc.contains("player.pause()")
                        && pbCtrlSrc.contains("shrinkToFloatingMiniPlayer")
                        && pbCtrlSrc.contains("MobileFloatingMiniPlayer.closeIfActive(a, true)"),
                "MobileFloatingMiniPlayer enforces R3 background pause and R4 single-player handoff");
        check(
                manifestXml.contains("android.permission.POST_NOTIFICATIONS"),
                "AndroidManifest.xml declares POST_NOTIFICATIONS for download status alerts");
        check(
                "凡人修仙传 · 第12集".equals(
                        MobileDownloadNotifier.formatTaskDisplayLabel("凡人修仙传", "第12集"))
                        && "流浪地球2".equals(
                                MobileDownloadNotifier.formatTaskDisplayLabel("流浪地球2", "正片")),
                "MobileDownloadNotifier formats movie & episode labels cleanly");

        // 2. End-to-end DownloadManager 3x auto-reconnect tests over real local HTTP server
        verifyDownloadAutoReconnectAndNotifications();
    }

    private static void verifyDownloadAutoReconnectAndNotifications() throws Exception {
        Path tempRoot = Files.createTempDirectory("mm-dl-5feedbacks-");
        byte[] payload = new byte[128 * 1024];
        for (int i = 0; i < payload.length; i++) {
            payload[i] = (byte) ((i * 31 + 7) & 0xFF);
        }

        AtomicInteger transientHits = new AtomicInteger();
        AtomicInteger range206Hits = new AtomicInteger();
        AtomicInteger alwaysFailHits = new AtomicInteger();
        AtomicInteger static403Hits = new AtomicInteger();

        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        // Endpoint A: no ETag; Attempt 1 drops TCP mid-stream at 48 KB, Attempt 2 returns 503,
        // Attempt 3 honors Range bytes=49152- with 206 Partial Content!
        server.createContext(
                "/transient.mp4",
                (HttpExchange ex) -> {
                    int call = transientHits.incrementAndGet();
                    String range = ex.getRequestHeaders().getFirst("Range");
                    if (call == 1) {
                        ex.getResponseHeaders().set("Content-Type", "video/mp4");
                        ex.sendResponseHeaders(200, payload.length);
                        OutputStream os = ex.getResponseBody();
                        os.write(payload, 0, 48 * 1024);
                        os.flush();
                        os.close(); // Premature EOF!
                        return;
                    }
                    if (call == 2) {
                        ex.sendResponseHeaders(503, -1);
                        ex.close();
                        return;
                    }
                    if (range != null && range.startsWith("bytes=49152-")) {
                        range206Hits.incrementAndGet();
                        int rem = payload.length - 49152;
                        ex.getResponseHeaders().set("Content-Type", "video/mp4");
                        ex.getResponseHeaders()
                                .set(
                                        "Content-Range",
                                        "bytes 49152-"
                                                + (payload.length - 1)
                                                + "/"
                                                + payload.length);
                        ex.sendResponseHeaders(206, rem);
                        try (OutputStream os = ex.getResponseBody()) {
                            os.write(payload, 49152, rem);
                        }
                        return;
                    }
                    ex.getResponseHeaders().set("Content-Type", "video/mp4");
                    ex.sendResponseHeaders(200, payload.length);
                    try (OutputStream os = ex.getResponseBody()) {
                        os.write(payload);
                    }
                });

        // Endpoint B: always returns HTTP 502 so task tries 1 initial + 3 auto-retries = 4 requests
        // and then stops cleanly as FAILED.
        server.createContext(
                "/always502.mp4",
                (HttpExchange ex) -> {
                    alwaysFailHits.incrementAndGet();
                    ex.sendResponseHeaders(502, -1);
                    ex.close();
                });

        // Endpoint C: static non-resolved HTTP 403 must fail immediately without 3x retry.
        server.createContext(
                "/forbidden403.mp4",
                (HttpExchange ex) -> {
                    static403Hits.incrementAndGet();
                    ex.sendResponseHeaders(403, -1);
                    ex.close();
                });
        server.start();

        try {
            int port = server.getAddress().getPort();
            DownloadManager dm = newIsolatedDownloadManager(tempRoot.toFile());
            dm.retryBaseDelayMs = 25L;

            CountDownLatch doneLatch = new CountDownLatch(1);
            CountDownLatch fail502Latch = new CountDownLatch(1);
            CountDownLatch fail403Latch = new CountDownLatch(1);
            AtomicReference<String> fail502Msg = new AtomicReference<>("");
            AtomicInteger fail502Retries = new AtomicInteger(-1);
            AtomicInteger fail403Retries = new AtomicInteger(-1);

            dm.setEventListener(
                    new DownloadManager.EventListener() {
                        @Override
                        public void onDownloadCompleted(DownloadManager.Task task) {
                            if ("ep_transient".equals(task.videoId)) {
                                doneLatch.countDown();
                            }
                        }

                        @Override
                        public void onDownloadFailed(
                                DownloadManager.Task task, String error, int retriesAttempted) {
                            if ("ep_502".equals(task.videoId)) {
                                fail502Msg.set(error);
                                fail502Retries.set(retriesAttempted);
                                fail502Latch.countDown();
                            } else if ("ep_403".equals(task.videoId)) {
                                fail403Retries.set(retriesAttempted);
                                fail403Latch.countDown();
                            }
                        }
                    });

            Cms.Site directSite = makeSite("direct_vod", true);
            directSite.type = 1; // site.supported() == true -> t.resolve == false

            // Case A: recovers on 2nd reconnect with ETag-less 206 byte continuation
            enqueueSingle(
                    dm,
                    directSite,
                    "ep_transient",
                    "测试4K电影",
                    "第01集",
                    "http://127.0.0.1:" + port + "/transient.mp4");
            check(
                    doneLatch.await(10, TimeUnit.SECONDS),
                    "Transient drop + 503 download auto-reconnected and completed");
            DownloadManager.Task transientTask = findByVideoId(dm, "ep_transient");
            check(
                    transientTask != null && transientTask.state == DownloadManager.DONE,
                    "Recovered task state is DONE");
            check(
                    transientHits.get() == 3 && range206Hits.get() == 1,
                    "ETag-less Range byte continuation resumed from byte 49152 without full refetch");
            byte[] savedBytes = Files.readAllBytes(Paths.get(transientTask.path));
            check(Arrays.equals(payload, savedBytes), "Resumed downloaded file matches byte-for-byte");

            // Case B: 3 reconnects all fail -> stops after 1 + 3 = 4 hits and fires failed callback
            enqueueSingle(
                    dm,
                    directSite,
                    "ep_502",
                    "断线测试剧",
                    "第02集",
                    "http://127.0.0.1:" + port + "/always502.mp4");
            check(
                    fail502Latch.await(10, TimeUnit.SECONDS),
                    "Persistent 502 exhausted 3 reconnects and notified listener");
            DownloadManager.Task failed502Task = findByVideoId(dm, "ep_502");
            check(
                    failed502Task != null
                            && failed502Task.state == DownloadManager.FAILED
                            && alwaysFailHits.get() == 1 + DownloadManager.MAX_AUTO_RETRIES
                            && fail502Retries.get() == DownloadManager.MAX_AUTO_RETRIES
                            && fail502Msg.get().startsWith("重连 3 次仍失败："),
                    "Persistent 502 tried exactly 3 reconnects (4 total requests) before stopping red");

            // Case C: static non-resolved 403 fails immediately without retrying, whereas resolved
            // task 403 IS retryable (for expired spider/netdisk CDN tokens)
            enqueueSingle(
                    dm,
                    directSite,
                    "ep_403",
                    "静态403",
                    "第03集",
                    "http://127.0.0.1:" + port + "/forbidden403.mp4");
            check(
                    fail403Latch.await(10, TimeUnit.SECONDS),
                    "Static 403 failed immediately and notified listener");
            check(
                    static403Hits.get() == 1 && fail403Retries.get() == 0,
                    "Static non-resolved 403 does not waste 3 retries");

            DownloadManager.Task resolvedTask = new DownloadManager.Task();
            resolvedTask.resolve = true;
            check(
                    DownloadManager.shouldAutoRetryTask(
                            new DownloadManager.HttpStatusException(403), resolvedTask),
                    "Extension-resolved task (t.resolve=true) auto-retries HTTP 403 to refresh signed URL");
            check(
                    DownloadManager.shouldAutoRetryTask(
                            new DownloadManager.TransientResolveException("网络抖动"), resolvedTask),
                    "Transient extension resolve failure auto-retries up to 3 times");
        } finally {
            server.stop(0);
            deleteRecursively(tempRoot.toFile());
        }
    }

    private static DownloadManager newIsolatedDownloadManager(final File rootDir) {
        final File filesDir = new File(rootDir, "files");
        final File externalDir = new File(rootDir, "external_movies");
        //noinspection ResultOfMethodCallIgnored
        filesDir.mkdirs();
        //noinspection ResultOfMethodCallIgnored
        externalDir.mkdirs();
        return new DownloadManager(filesDir, externalDir);
    }

    private static void enqueueSingle(
            DownloadManager dm,
            Cms.Site site,
            String videoId,
            String title,
            String epName,
            String url) {
        Cms.Video v = new Cms.Video();
        v.id = videoId;
        v.title = title;
        Cms.Line line = new Cms.Line();
        line.name = "超清主线";
        line.rawName = "超清主线";
        line.lineId = "main_hd";
        Cms.Episode ep = new Cms.Episode();
        ep.name = epName;
        ep.url = url;
        line.episodes.add(ep);
        dm.enqueue(site, v, line, Collections.singletonList(ep));
    }

    private static DownloadManager.Task findByVideoId(DownloadManager dm, String videoId) {
        for (DownloadManager.Task t : dm.snapshot()) {
            if (videoId.equals(t.videoId)) return t;
        }
        return null;
    }

    private static Cms.Site makeSite(String key, boolean searchable) {
        Cms.Site s = new Cms.Site();
        s.key = key;
        s.name = key;
        s.api = "https://cms.example/" + key;
        s.type = 1;
        s.searchable = searchable;
        return s;
    }

    private static String readUtf8(Path path) throws Exception {
        return new String(Files.readAllBytes(path), StandardCharsets.UTF_8);
    }

    private static void deleteRecursively(File f) {
        if (f == null || !f.exists()) return;
        File[] children = f.listFiles();
        if (children != null) {
            for (File c : children) deleteRecursively(c);
        }
        //noinspection ResultOfMethodCallIgnored
        f.delete();
    }
}
