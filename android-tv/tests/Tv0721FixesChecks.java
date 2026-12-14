package com.pilipala.marcomovie;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.util.*;
import org.json.*;

/**
 * End-to-end offline regression checks for Android TV 0.7.20 -> 0.7.21 user feedback and recent
 * GitHub issues (#266, #272, #274, #275, #282, #284, #286, #287, #293, #294, #295, #296, #297).
 */
public final class Tv0721FixesChecks {
    private static int passed;

    private static void check(boolean ok, String label) {
        if (!ok) throw new AssertionError("FAIL: " + label);
        passed++;
        System.out.println("PASS: " + label);
    }

    private static String readTvSource(String fileName) throws Exception {
        return new String(
                Files.readAllBytes(
                        Paths.get(
                                "android-tv/src/main/java/com/pilipala/marcomovie/" + fileName)),
                StandardCharsets.UTF_8);
    }

    private static void testDetailAllSourceSearchFocusStability() throws Exception {
        String src = readTvSource("TvDetailAllSourceSearchDialog.java");
        check(
                src.contains("setHasStableIds(true)")
                        && src.contains("DiffUtil.calculateDiff(")
                        && src.contains("suppressFocusTrack")
                        && src.contains("FOCUS_AFTER_DESCENDANTS")
                        && src.contains("restoreGridFocus("),
                "Item 1: TvDetailAllSourceSearchDialog uses DiffUtil stable IDs + focus recovery");
    }

    private static void testBuiltInDanmakuAndSteplessControls() throws Exception {
        // 1. DanmakuData multi-format parsing (5-tuple dmku/DPlayer, 3-tuple, XML 3-field, JSON obj)
        String dmkuJson =
                "{\"code\":0,\"data\":["
                        + "[12.5,\"right\",\"#ff8800\",\"u1\",\"弹幕五元组\"],"
                        + "[15.0,1,16777215,\"u2\",\"顶部数字模式\"],"
                        + "[20.0,\"#00ff00\",\"三元组\"],"
                        + "{\"timepoint\":8.2,\"type\":\"bottom\",\"color\":\"rgb(255,0,0)\",\"txt\":\"对象弹幕\"}"
                        + "]}";
        List<DanmakuData.Comment> parsedJson = DanmakuData.parse(dmkuJson);
        check(parsedJson.size() == 4, "Item 2: DanmakuData parses 5-tuple, DPlayer, 3-tuple, object JSON");
        check(
                parsedJson.get(0).time == 8200L
                        && parsedJson.get(0).mode == 4
                        && parsedJson.get(0).color == 0xFF0000
                        && "对象弹幕".equals(parsedJson.get(0).text),
                "Item 2: JSON object timepoint/type/rgb/txt parsed accurately");
        check(
                parsedJson.get(1).time == 12500L
                        && parsedJson.get(1).mode == 1
                        && parsedJson.get(1).color == 0xFF8800
                        && "弹幕五元组".equals(parsedJson.get(1).text),
                "Item 2: 5-tuple dmku [time,mode,color,author,text] parsed accurately");
        check(
                parsedJson.get(2).time == 15000L
                        && parsedJson.get(2).mode == 5
                        && "顶部数字模式".equals(parsedJson.get(2).text),
                "Item 2: DPlayer numeric mode 1 maps to top mode 5");
        List<DanmakuData.Comment> parsedXml =
                DanmakuData.parse("<i><d p=\"5.5,1,#123456\">三字段XML</d></i>");
        check(
                parsedXml.size() == 1
                        && parsedXml.get(0).time == 5500L
                        && parsedXml.get(0).color == 0x123456
                        && "三字段XML".equals(parsedXml.get(0).text),
                "Item 2: 3-field XML <d p=...> with hex color parsed accurately");

        // 2. MediaOptions multi-key + preservation
        JSONObject nestedPayload =
                new JSONObject()
                        .put("url", "https://cdn.example.test/play.m3u8")
                        .put(
                                "data",
                                new JSONObject()
                                        .put("danmu_url", "https://dm.example.test/ep1.xml"));
        check(
                "https://dm.example.test/ep1.xml".equals(MediaOptions.extractDanmakuUrl(nestedPayload)),
                "Item 2: MediaOptions extracts nested data.danmu_url");

        Cms.Site site = new Cms.Site();
        site.key = "s1";
        site.api = "https://src.example.test/api";
        Cms.Episode orig = new Cms.Episode();
        orig.name = "第1集";
        orig.url = "ep1";
        orig.media.put("danmaku", "https://dm.example.test/orig.xml");
        Cms.Episode resolved =
                MediaOptions.episode(
                        site,
                        orig,
                        new JSONObject().put("url", "https://cdn.example.test/ep1.m3u8"));
        check(
                "https://dm.example.test/orig.xml".equals(resolved.media.optString("danmaku")),
                "Item 2: MediaOptions.episode preserves original episode danmaku URL");

        // 3. Subscription config-level and site-level danmaku URL parsing
        String subJson =
                "{"
                        + "\"danmu_api\":\"https://danmu.example.test/api/v2\","
                        + "\"video\":{\"danmaku\":\"https://dm2.example.test\"},"
                        + "\"sites\":[{\"key\":\"k1\",\"name\":\"源1\",\"type\":1,"
                        + "\"api\":\"https://api.example.test/vod\",\"danmaku\":\"https://site-dm.example.test/d.xml\"}]"
                        + "}";
        Cms.Config parsedCfg = Cms.parseConfig(subJson, "https://sub.example.test/cfg.json");
        check(
                parsedCfg.danmakuUrls.contains("https://danmu.example.test/api/v2")
                        && parsedCfg.danmakuUrls.contains("https://dm2.example.test")
                        && "https://site-dm.example.test/d.xml".equals(parsedCfg.sites.get(0).danmakuUrl),
                "Item 2: Cms.parseConfig captures root, video-wrapper, and site danmaku URLs");

        // 4. DanmuOwnership active resolve call allows LocalProxy /action push during playerContent (#272)
        DanmuOwnership.Coordinator coord = new DanmuOwnership.Coordinator();
        DanmuOwnership.RequestContext ep1 =
                coord.beginResolve("s1", "v1", "l1", "第1集", "ep1", 0, false);
        coord.beginActiveResolveCall(ep1);
        DanmuOwnership.PushResolution push =
                coord.onPluginPush("https://dm.example.test/ep1.xml", null);
        coord.endActiveResolveCall(ep1);
        check(
                push.accepted && ep1.matches(push.owner),
                "#272: Active playerContent resolve attributes unbound LocalProxy danmaku push");

        // 5. FM-like fine stepless bounds (#272)
        check(
                DanmuSettingsPanel.clampMaxRows(1, true) == 1
                        && DanmuSettingsPanel.clampMaxRows(12, true) == 12
                        && Math.abs(DanmuSettingsPanel.clampFontSize(12f, true) - 12f) < 0.01f
                        && Math.abs(DanmuSettingsPanel.snapSpeed(0.35f) - 0.35f) < 0.01f
                        && Math.abs(DanmuSettingsPanel.snapArea(0.15f) - 0.15f) < 0.01f
                        && Math.abs(DanmuSettingsPanel.clampOpacity(0.15f) - 0.15f) < 0.01f,
                "#272: DanmuSettingsPanel supports fine 1-row, 12sp, 0.35x speed, 15% area/opacity");

        String proxySrc = readTvSource("LocalProxy.java");
        String pbSrc = readTvSource("PlaybackController.java");
        check(
                proxySrc.contains("!isProxyRoute")
                        && pbSrc.contains("a.activeLine = null;")
                        && pbSrc.contains("a.activeEpisode = null;"),
                "Item 2 & #272: LocalProxy guards /proxy?do=danmaku and releasePlayer resets activeLine/Episode");
    }

    private static void testMissingLinksSearchSpeedAndMultiDepotSearch() throws Exception {
        // Pending line refinement
        Cms.Line legacyPlaceholder = new Cms.Line();
        legacyPlaceholder.name = "补链 待补链";
        Cms.Episode phEp = new Cms.Episode();
        phEp.name = "正片";
        phEp.url = "opaque-fixture-value";
        legacyPlaceholder.episodes.add(phEp);
        check(
                Cms.pendingLine(legacyPlaceholder),
                "Item 3: Single opaque placeholder under 待补链 remains pending");

        Cms.Line realMultiEp = new Cms.Line();
        realMultiEp.name = "夸克4K(部分待补链)";
        for (int i = 1; i <= 2; i++) {
            Cms.Episode ep = new Cms.Episode();
            ep.name = "第" + i + "集";
            ep.url = "opaque-ep-" + i;
            realMultiEp.episodes.add(ep);
        }
        check(
                !Cms.pendingLine(realMultiEp),
                "Item 3: Real multi-episode line with 待补链 in title is NOT falsely blocked");

        Cms.Line directHttp = new Cms.Line();
        directHttp.name = "待补链线路";
        Cms.Episode httpEp = new Cms.Episode();
        httpEp.name = "正片";
        httpEp.url = "https://cdn.example.test/video.m3u8";
        directHttp.episodes.add(httpEp);
        check(
                !Cms.pendingLine(directHttp),
                "Item 3: Direct HTTP stream under 待补链-named line is NOT falsely blocked");

        // Relative ext keys resolved against real origin, never corrupted against marco-tv-multi://
        String cfgJson =
                "{\"sites\":[{\"key\":\"s1\",\"name\":\"S1\",\"type\":3,\"api\":\"csp_Demo\","
                        + "\"ext\":{\"site\":\"./site.json\",\"token\":\"../tok.txt\"}}]}";
        Cms.Config resolved = Cms.parseConfig(cfgJson, "https://repo.example.test/sub/cfg.json");
        JSONObject extObj = (JSONObject) resolved.sites.get(0).ext;
        check(
                "https://repo.example.test/sub/site.json".equals(extObj.optString("site"))
                        && "https://repo.example.test/tok.txt".equals(extObj.optString("token")),
                "Item 3: Cms.resolveConfigExt resolves relative site/token fields cleanly");

        // Raw siteKey extraction for CspEngine
        check(
                "wogg".equals(CspEngine.rawSpiderSiteKey("wogg::a1b2c3d4"))
                        && "plain".equals(CspEngine.rawSpiderSiteKey("plain")),
                "Item 3: CspEngine.rawSpiderSiteKey strips TV ::8hex suffix");

        // RequestScope search fast-fail budget
        RequestScope scope = new RequestScope();
        scope.call(
                () -> {
                    RequestScope.configureSearchBudget(3000L, true);
                    check(
                            RequestScope.isSearchFastFail()
                                    && RequestScope.boundedTimeoutMs(11000, 1000) <= 3000,
                            "Item 3: RequestScope bounds timeouts during search fast-fail");
                    return null;
                });

        // Multi-depot search merge & deduplication (#293)
        Cms.Site base1 = new Cms.Site();
        base1.key = "wogg::11111111";
        base1.api = "csp_Wogg";
        base1.jar = "https://a.example.test/s.jar";
        base1.searchable = true;
        Cms.Site dupExtra = new Cms.Site();
        dupExtra.key = "depot2::wogg";
        dupExtra.api = "csp_Wogg";
        dupExtra.jar = "https://a.example.test/s.jar";
        dupExtra.searchable = true;
        Cms.Site uniqueExtra = new Cms.Site();
        uniqueExtra.key = "depot2::mogg";
        uniqueExtra.api = "csp_Mogg";
        uniqueExtra.jar = "https://b.example.test/s2.jar";
        uniqueExtra.searchable = true;
        List<Cms.Site> merged =
                GlobalSearchScreen.mergeDepotSites(
                        Collections.singletonList(base1), Arrays.asList(dupExtra, uniqueExtra));
        check(
                merged.size() == 2 && "depot2::mogg".equals(merged.get(1).key),
                "#293: Multi-depot search merges unique sibling sites and deduplicates identical routes");
    }

    private static void testEpisodeScrapingAndSeekPreview() throws Exception {
        // Item 4: public netdisk catalog spider allowed for episode metadata, local/private still blocked
        Cms.Site netdiskCatalog = new Cms.Site();
        netdiskCatalog.key = "wogg";
        netdiskCatalog.name = "玩偶哥哥";
        netdiskCatalog.api = "csp_Wogg";
        check(
                netdiskCatalog.isNetdiskSite()
                        && TvEpisodeMetadata.externalAllowed(false, false, true, netdiskCatalog)
                        && !TvEpisodeMetadata.externalAllowed(true, false, true, netdiskCatalog)
                        && !TvEpisodeMetadata.externalAllowed(false, false, false, netdiskCatalog),
                "Item 4: Public netdisk catalog spiders are allowed for episode metadata scraping (while private/disabled remain blocked)");

        // Item 5: Playback-authorized seek preview media & AES-128 HLS parsing
        check(
                TvPreviewRangeFile.isPlaybackMedia(
                                "http://192.168.1.5:8096/Videos/42/stream?api_key=abc", "")
                        && TvPreviewRangeFile.isPlaybackMedia(
                                "https://dl.quark.example.test/download/999?auth=xyz", "video/mp4")
                        && TvPreviewRangeFile.isPlaybackMedia(
                                "http://127.0.0.1:9978/proxy?do=file", ""),
                "Item 5: TvPreviewRangeFile.isPlaybackMedia accepts Emby, cloud MIME, and LocalProxy URLs");

        TvPreviewRangeFile.Budget pbBudget =
                TvPreviewRangeFile.Budget.forPlayback(
                        "MarcoMovie-Test", true, Collections.<String, String>emptyMap(), null);
        check(
                pbBudget.followRedirects && pbBudget.playbackMode && pbBudget.maxRequests >= 20,
                "Item 5: Playback seek budget allows redirects and >=20 range requests");

        String hlsManifest =
                "#EXTM3U\n"
                        + "#EXT-X-VERSION:3\n"
                        + "#EXT-X-TARGETDURATION:6\n"
                        + "#EXT-X-KEY:METHOD=AES-128,URI=\"https://key.example.test/k.key\",IV=0x00000000000000000000000000000001\n"
                        + "#EXTINF:6.0,\n"
                        + "https://cdn-other.example.test/seg0.ts?token=abc\n"
                        + "#EXTINF:6.0,\n"
                        + "https://cdn-other.example.test/seg1.ts?token=def\n"
                        + "#EXT-X-ENDLIST\n";
        TvPreviewHlsIndex hls =
                TvPreviewHlsIndex.parseForPlayback(
                        java.net.URI.create("https://origin.example.test/play/index.m3u8"),
                        hlsManifest);
        check(
                hls != null
                        && hls.segments.size() == 2
                        && hls.segments.get(0).keyUri != null
                        && "https://key.example.test/k.key"
                                .equals(hls.segments.get(0).keyUri.toString())
                        && hls.segments.get(0).iv != null
                        && hls.segments.get(0).iv.length == 16,
                "Item 5: TvPreviewHlsIndex.parseForPlayback supports cross-host CDN and AES-128 keys");
    }

    private static void testRecentGithubIssues(File tempRoot) throws Exception {
        // #297: Sub-repo self-healing when parent warehouse is disabled after merging child depots
        File msDir = new File(tempRoot, "ms297");
        msDir.mkdirs();
        ConfigLibrary lib = new ConfigLibrary(msDir);
        TvMultiSourceStore store = new TvMultiSourceStore(msDir);
        String parentRaw =
                "{"
                        + "\"_marco_warehouse\":\"https://wh.example.test/dc.json\","
                        + "\"_marco_depots\":["
                        + "{\"name\":\"子仓A\",\"url\":\"https://wh.example.test/a.json\"},"
                        + "{\"name\":\"子仓B\",\"url\":\"https://wh.example.test/b.json\"}"
                        + "],"
                        + "\"sites\":[{\"key\":\"p1\",\"name\":\"P1\",\"type\":1,\"api\":\"https://p.example.test/api\"}]"
                        + "}";
        String childRaw =
                "{\"sites\":[{\"key\":\"c1\",\"name\":\"C1\",\"type\":1,\"api\":\"https://c.example.test/api\"}]}";
        TvMultiSourceStore.SubscriptionRecord parentRec =
                store.registerSubscription(
                        lib, parentRaw, "https://wh.example.test/dc.json", "总仓", true, 1000L);
        TvMultiSourceStore.SubscriptionRecord childRec =
                store.registerSubscription(
                        lib, childRaw, "https://wh.example.test/a.json", "子仓A", true, 2000L);
        store.enableOnlySubscriptions(Collections.singleton(childRec.id));
        TvMultiSourceStore.EffectiveBuild healed =
                store.buildEffectiveConfig(lib, "", (cfg, s) -> true);
        check(
                healed.config != null
                        && healed.config.depots != null
                        && healed.config.depots.length() == 2,
                "#297: TvMultiSourceStore self-heals multi-warehouse depots when parent sub is disabled");

        // #296 / #274 / #266: Cross-device WatchHistory dedupe + foreign ::8hex site resolution
        WatchHistory.Entry tvEntry = new WatchHistory.Entry();
        tvEntry.site = "c1::deadbeef";
        tvEntry.id = "vid100";
        tvEntry.title = "庆余年";
        tvEntry.poster = "https://img.example.test/p.jpg";
        tvEntry.position = 10000;
        tvEntry.updated = 1000L;

        WatchHistory.Entry mobileEntry = new WatchHistory.Entry();
        mobileEntry.site = "c1";
        mobileEntry.id = "vid100";
        mobileEntry.title = "庆余年";
        mobileEntry.poster = "";
        mobileEntry.position = 45000;
        mobileEntry.updated = 2000L;

        List<WatchHistory.Entry> collapsed =
                WatchHistory.collapseCrossDeviceDuplicates(
                        Arrays.asList(tvEntry, mobileEntry), healed.config.sites);
        check(
                collapsed.size() == 1
                        && collapsed.get(0).position == 45000
                        && "https://img.example.test/p.jpg".equals(collapsed.get(0).poster),
                "#296: WatchHistory collapses TV/Mobile duplicates keeping newer progress & backfilling poster");

        List<String> dupKeys =
                WatchHistory.matchingDuplicateKeys(
                        Arrays.asList(tvEntry, mobileEntry), collapsed.get(0), healed.config.sites);
        check(
                dupKeys.size() == 2,
                "#296: matchingDuplicateKeys collects both sibling keys for synchronized deletion");

        TvMultiSourceStore.SiteResolution foreignRes =
                store.resolveStoredSiteKey("c1::deadbeef", healed.config, lib);
        check(
                foreignRes.status == TvMultiSourceStore.SiteResolution.STATUS_ENABLED
                        && foreignRes.activeSite != null
                        && "https://c.example.test/api".equals(foreignRes.activeSite.api),
                "#296/#266: Foreign TV ::8hex site key resolves cleanly to local subscription");

        // #282: NodeRuntime ARMv7 CPU feature preflight + crash-guard sentinel
        check(
                com.pilipala.catpaw.NodeRuntime.checkArm32CpuFeaturesSupported(
                                "Features\t: half thumb fastmult vfp edsp neon vfpv3 tls\n")
                        && com.pilipala.catpaw.NodeRuntime.checkArm32CpuFeaturesSupported(
                                "Features\t: fp asimd evtstrm aes pmull\n")
                        && !com.pilipala.catpaw.NodeRuntime.checkArm32CpuFeaturesSupported(
                                "Features\t: swp half thumb fastmult vfp edsp\n"),
                "#282: NodeRuntime ARM32 CPU preflight detects missing NEON/VFPv3");

        File nodeRoot = new File(tempRoot, "node282");
        nodeRoot.mkdirs();
        com.pilipala.catpaw.NodeRuntime.recordBootAttemptOrThrow(null, nodeRoot.getAbsolutePath());
        boolean threwOnCrashLoop = false;
        try {
            com.pilipala.catpaw.NodeRuntime.recordBootAttemptOrThrow(
                    null, nodeRoot.getAbsolutePath());
        } catch (com.pilipala.catpaw.NodeRuntime.RuntimeUnavailableException expected) {
            threwOnCrashLoop = true;
        }
        check(
                threwOnCrashLoop,
                "#282: Unfinished starting sentinel trips crash-guard on next launch");

        com.pilipala.catpaw.NodeRuntime.markHealthy(null, nodeRoot.getAbsolutePath());
        com.pilipala.catpaw.NodeRuntime.recordBootAttemptOrThrow(null, nodeRoot.getAbsolutePath());
        check(true, "#282: Healthy sentinel allows subsequent Node boots cleanly");

        // Structural guards for #295, #294, #287, #286, #284, #275
        String movieSrc = readTvSource("MoviePlayer.java");
        String loadCtrlSrc = readTvSource("TvExoLoadControl.java");
        String mpvSrc = readTvSource("MpvPlayer.java");
        String chromeSrc = readTvSource("PlayerChrome.java");
        String mainSrc = readTvSource("MainActivity.java");
        String searchSrc = readTvSource("GlobalSearchScreen.java");
        String cspSrc = readTvSource("CspEngine.java");

        check(
                movieSrc.contains("if (ijkMode || liveStream)")
                        && movieSrc.contains("setTunnelingEnabled(false)")
                        && mpvSrc.contains("\"mediacodec-copy\""),
                "#295: IPTV 1080i enables resilient TS flags, disables live tunneling, and uses mediacodec-copy in MPV");
        check(
                loadCtrlSrc.contains("if (!shouldContinueLoading(p))")
                        && movieSrc.contains("setStuckPlayingDetectionTimeoutMs(30_000)")
                        && movieSrc.contains("isStuckPlayerCause("),
                "#294: TvExoLoadControl breaks rebuffer deadlock and MoviePlayer raises stuck detection timeouts");

        int syncVoIdx = mpvSrc.indexOf("private void syncVoConfiguredState()");
        int syncDimEnd = mpvSrc.indexOf("private void handleEndFile()");
        String syncSlice = mpvSrc.substring(syncVoIdx, syncDimEnd).replaceAll("(?m)//.*$", "");
        check(
                !syncSlice.contains("MPVLib.getProperty"),
                "#287: MpvPlayer syncVoConfiguredState/syncVideoDimensions/handleFileLoaded never call synchronous MPVLib.getProperty*");

        check(
                chromeSrc.contains("modernArtisticTitle")
                        && mainSrc.contains("boolean retainedOnCurrent")
                        && searchSrc.contains("if (retainedRoot == null || retainedBody == null)")
                        && mainSrc.contains("catch (android.content.ActivityNotFoundException")
                        && cspSrc.contains("catch (android.content.ActivityNotFoundException"),
                "#286, #284, #275: Artistic title restored, search resume guarded, and startActivity protected");
    }

    private static void testLiveSpecsEpgAndClearLogoModifiers() throws Exception {
        // 1. Live channel title resolution & interlace extraction into detail panel
        ChannelVm.TitleSpec s1 = ChannelVm.parseTitleSpec("CCTV-1 综合 1080i");
        check(
                "CCTV-1 综合".equals(s1.title)
                        && s1.tags.equals(Arrays.asList("1080i", "隔行"))
                        && "1080i · 隔行".equals(s1.badge),
                "Live title spec extracts 1080i + 隔行 cleanly from channel title");

        ChannelVm.TitleSpec s2 = ChannelVm.parseTitleSpec("CCTV-1 综合 [1920x1080 50fps 隔行]");
        check(
                "CCTV-1 综合".equals(s2.title)
                        && s2.tags.equals(Arrays.asList("1920×1080", "隔行", "50fps")),
                "Live title spec extracts bracketed pixel resolution, fps, and interlace");

        ChannelVm.TitleSpec s3 = ChannelVm.parseTitleSpec("CCTV-5 体育 1080i50");
        check(
                "CCTV-5 体育".equals(s3.title)
                        && s3.tags.equals(Arrays.asList("1080i", "隔行", "50fps")),
                "Live title spec extracts 1080i50 into 1080i + 隔行 + 50fps");

        ChannelVm.TitleSpec s4 = ChannelVm.parseTitleSpec("CCTV-4 (欧洲) [1080i 隔行]");
        check(
                "CCTV-4 (欧洲)".equals(s4.title) && s4.tags.equals(Arrays.asList("1080i", "隔行")),
                "Live title spec preserves regional bracket while stripping spec bracket");

        ChannelVm.TitleSpec s5 = ChannelVm.parseTitleSpec("CCTV-4K 超高清 2160p 50fps");
        check(
                "CCTV-4K 超高清".equals(s5.title) && s5.tags.equals(Arrays.asList("2160P", "50fps")),
                "Live title spec preserves dedicated CCTV-4K channel identity");

        ChannelVm.TitleSpec s6 = ChannelVm.parseTitleSpec("测试台");
        check(
                "测试台".equals(s6.title) && s6.tags.isEmpty() && s6.badge.isEmpty(),
                "Live title spec leaves plain channel names untouched");

        String epgCardSrc = readTvSource("TvLiveEpgCard.java");
        String osdSrc = readTvSource("TvLiveOsd.java");
        check(
                epgCardSrc.contains("SpecFlowLayout")
                        && epgCardSrc.contains("live-epg-card-specs")
                        && epgCardSrc.contains("vm.specTags")
                        && osdSrc.contains("live-banner-spec")
                        && osdSrc.contains("shown.specBadge"),
                "Live detail card and bottom-left playback OSD wire extracted resolution/interlace specs");

        // 2. Live EPG discovery, XMLTV hardening, and DIYP per-channel JSON EPG
        List<LiveCatalog.Source> liveSources =
                LiveCatalog.sources(
                        "{\"lives\":[{\"name\":\"测试直播\",\"epg\":\"./epg.xml.gz\",\"groups\":[{\"name\":\"央视\",\"channels\":[{\"name\":\"CCTV-1 综合 1080i 隔行\",\"url\":\"http://127.0.0.1/live.m3u8\"}]}]}]}",
                        "https://iptv.example.test/sub/config.json");
        LiveCatalog.Catalog loadedCat = LiveCatalog.load(liveSources.get(0));
        check(
                "https://iptv.example.test/sub/epg.xml.gz".equals(LiveCatalog.declaredEpgUrl(loadedCat)),
                "LiveCatalog inherits TVBox JSON epg field and resolves relative URL");

        long epgNow = LiveEpgService.parseXmltvTime("20261214111500Z");
        check(
                epgNow == java.time.Instant.parse("2026-12-14T11:15:00Z").toEpochMilli(),
                "LiveEpgService.parseXmltvTime respects UTC Z suffix");

        String trickyXml =
                "<?xml version=\"1.0\" encoding=\"GBK\"?><tv>"
                        + "<channel id=\"empty\"/><channel id=\"fh\"><display-name> 鳳凰中文 </display-name></channel>"
                        + "<programme channel=\"fh\" start=\"20261214110000Z\"><title> <![CDATA[凤凰正点播报]]> </title></programme>"
                        + "<programme channel=\"fh\" start=\"20261214120000Z\" stop=\"20261214130000Z\"><title>午间特快</title></programme>"
                        + "</tv>";
        java.io.ByteArrayOutputStream gz1 = new java.io.ByteArrayOutputStream();
        try (java.util.zip.GZIPOutputStream z = new java.util.zip.GZIPOutputStream(gz1)) {
            z.write(trickyXml.getBytes("GBK"));
        }
        java.io.ByteArrayOutputStream gz2 = new java.io.ByteArrayOutputStream();
        try (java.util.zip.GZIPOutputStream z = new java.util.zip.GZIPOutputStream(gz2)) {
            z.write(gz1.toByteArray());
        }
        LiveEpgService.Guide doubleGzGuide = LiveEpgService.parseXmltv(gz2.toByteArray(), epgNow);
        LiveEpgService.Program fhNow =
                doubleGzGuide.currentProgram("", "", "凤凰中文HD 1080i 隔行", epgNow);
        check(
                fhNow != null
                        && "凤凰正点播报".equals(fhNow.title)
                        && fhNow.stopMs == LiveEpgService.parseXmltvTime("20261214120000Z"),
                "LiveEpgService decodes double-gzipped GBK XMLTV with self-closing channel, CDATA, missing stop, and Trad/Simp matching");

        String diypTemplate = "https://epg.example.test/api/diyp/?ch={name}&date={date}";
        check(
                LiveEpgService.isPerChannelEpgUrl(diypTemplate)
                        && diypTemplate.equals(
                                LiveEpgService.normalizeEpgUrlForStorage(diypTemplate)),
                "LiveEpgService detects DIYP template and preserves {name}/{date} placeholders");

        List<LiveEpgService.Program> diypProgs =
                LiveEpgService.parseDiypJson(
                        "{\"channel_name\":\"CCTV1\",\"date\":\"2026-12-14\",\"epg_data\":["
                                + "{\"start\":\"19:00\",\"end\":\"19:30\",\"title\":\"新闻联播\"},"
                                + "{\"start\":\"23:30\",\"end\":\"00:15\",\"title\":\"午夜新闻\"}"
                                + "]}",
                        "2026-12-14",
                        java.util.TimeZone.getTimeZone("GMT+08:00"));
        check(
                diypProgs.size() == 2
                        && "新闻联播".equals(diypProgs.get(0).title)
                        && diypProgs.get(1).stopMs > diypProgs.get(1).startMs,
                "LiveEpgService.parseDiypJson parses DIYP JSON and handles midnight rollover");

        com.sun.net.httpserver.HttpServer epgMock =
                com.sun.net.httpserver.HttpServer.create(
                        new java.net.InetSocketAddress("127.0.0.1", 0), 0);
        epgMock.createContext(
                "/diyp",
                ex -> {
                    String body =
                            "{\"channel_name\":\"CCTV1\",\"date\":\"2026-12-14\",\"epg_data\":[{\"start\":\"19:00\",\"end\":\"19:30\",\"title\":\"新闻联播\"}]}";
                    byte[] raw = body.getBytes(StandardCharsets.UTF_8);
                    ex.sendResponseHeaders(200, raw.length);
                    try (java.io.OutputStream os = ex.getResponseBody()) {
                        os.write(raw);
                    }
                });
        epgMock.createContext(
                "/bad.xml",
                ex -> {
                    ex.sendResponseHeaders(502, -1);
                    ex.close();
                });
        epgMock.createContext(
                "/good.xml",
                ex -> {
                    byte[] raw =
                            ("<tv><channel id=\"c1\"><display-name>CCTV-1</display-name></channel>"
                                            + "<programme channel=\"c1\" start=\"20261214110000Z\" stop=\"20261214120000Z\"><title>新闻联播</title></programme></tv>")
                                    .getBytes(StandardCharsets.UTF_8);
                    ex.sendResponseHeaders(200, raw.length);
                    try (java.io.OutputStream os = ex.getResponseBody()) {
                        os.write(raw);
                    }
                });
        epgMock.start();
        try {
            String base = "http://127.0.0.1:" + epgMock.getAddress().getPort();
            List<LiveEpgService.Program> fetchedDiyp =
                    LiveEpgService.fetchChannelPrograms(
                            base + "/diyp?ch={name}&date={date}",
                            "",
                            "",
                            "CCTV-1 综合 1080i 隔行",
                            epgNow,
                            Collections.emptyMap());
            check(
                    fetchedDiyp.size() == 1 && "新闻联播".equals(fetchedDiyp.get(0).title),
                    "LiveEpgService.fetchChannelPrograms fetches DIYP JSON EPG over HTTP");

            LiveEpgService.Guide fallbackGuide =
                    LiveEpgService.refresh(
                            base + "/bad.xml," + base + "/good.xml",
                            Collections.emptyMap(),
                            null,
                            epgNow);
            check(
                    fallbackGuide != null
                            && fallbackGuide.currentProgram("", "", "CCTV-1 1080i", epgNow) != null,
                    "LiveEpgService.refresh falls back to second mirror URL when first fails");
        } finally {
            epgMock.stop(0);
        }

        // 3. ClearLogo artistic title release & line modifier filtering
        check(
                "疾风劲草".equals(ImmersivePoster.normalizeTitleForBackdrop("疾风劲草 2026 4K 臻彩"))
                        && "2026".equals(ImmersivePoster.extractYearFallback("", "疾风劲草 2026 4K 臻彩")),
                "ClearLogo normalizer strips 2026 4K 臻彩 and extracts fallback year 2026");
        check(
                "疾风劲草"
                                .equals(
                                        ImmersivePoster.normalizeTitleForBackdrop(
                                                "疾风劲草 2026 4K 臻彩视听 杜比全景声"))
                        && "疾风劲草"
                                .equals(
                                        ImmersivePoster.normalizeTitleForBackdrop(
                                                "疾风劲草2026 4K臻彩MAX"))
                        && "疾风劲草"
                                .equals(
                                        ImmersivePoster.normalizeTitleForBackdrop(
                                                "夸克网盘-疾风劲草_2026_2160P_60fps_H.265_DDP5.1_Atmos"))
                        && "疾风劲草"
                                .equals(
                                        ImmersivePoster.normalizeTitleForBackdrop(
                                                "疾风劲草 - 夸克4K臻彩线路"))
                        && "庆余年 第二季"
                                .equals(
                                        ImmersivePoster.normalizeTitleForBackdrop(
                                                "【4K臻彩】庆余年 第二季 2024 HDR10+ 60帧 臻享 高码 更新至36集")),
                "ClearLogo normalizer strips branded quality, codec, cloud-drive, and line modifiers while keeping season");
        check(
                "请回答1988"
                                .equals(
                                        ImmersivePoster.normalizeTitleForBackdrop(
                                                "请回答1988 1080P 蓝光 中字"))
                        && "唐人街探案1900"
                                .equals(
                                        ImmersivePoster.normalizeTitleForBackdrop(
                                                "唐人街探案1900 2025 4K 臻彩"))
                        && "银翼杀手 2049"
                                .equals(
                                        ImmersivePoster.normalizeTitleForBackdrop(
                                                "银翼杀手 2049 4K HDR 杜比视界"))
                        && "极速追杀"
                                .equals(
                                        ImmersivePoster.normalizeTitleForBackdrop(
                                                "极速追杀 2014 4K 蓝光"))
                        && "原声带"
                                .equals(ImmersivePoster.normalizeTitleForBackdrop("原声带 2022 1080P"))
                        && "FROM 第二季".equals(ImmersivePoster.normalizeTitleForBackdrop("FROM 第二季"))
                        && "1923".equals(ImmersivePoster.normalizeTitleForBackdrop("1923")),
                "ClearLogo normalizer preserves integral year titles and real words inside titles");
    }

    public static void main(String[] args) throws Exception {
        File tempRoot = new File(args[0]);
        testDetailAllSourceSearchFocusStability();
        testBuiltInDanmakuAndSteplessControls();
        testMissingLinksSearchSpeedAndMultiDepotSearch();
        testEpisodeScrapingAndSeekPreview();
        testRecentGithubIssues(tempRoot);
        testLiveSpecsEpgAndClearLogoModifiers();
        System.out.println("Tv0721FixesChecks OK: " + passed + " checks passed");
    }
}
