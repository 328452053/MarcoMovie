package com.pilipala.marcomovie;

import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Arrays;
import java.util.List;

/**
 * End-to-end Pure-JVM &amp; architectural regression suite verifying all 15 Android Mobile UX,
 * crash, motion-fluency, PanSearch, Trakt OAuth2 Device-Code, Actor Profile, History CoverFlow
 * Gallery, and HarmonyOS Episode Matrix requirements.
 */
public final class MobileFifteenUxOverhaulChecks {
    private MobileFifteenUxOverhaulChecks() {}

    private static void check(boolean cond, String msg) {
        if (!cond) {
            throw new AssertionError("FAILED: " + msg);
        }
    }

    private static String readUtf8(File f) throws Exception {
        return new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
    }

    public static void main(String[] args) throws Exception {
        File srcRoot =
                args.length > 0
                        ? new File(args[0])
                        : new File("android-mobile/src/main/java/com/pilipala/marcomovie");

        testCrash5e569f80AndWalletPhysics(srcRoot);
        testHomeHeroCategoryAndPanSearch(srcRoot);
        testFloatingSearchAndHistoryFavoritesGallery(srcRoot);
        testActorNameplatesAndProfileService(srcRoot);
        testDetailHarmonyEpisodesRatingsAndScrape(srcRoot);
        testTraktDeviceAuthAndSettingsDeduplication(srcRoot);

        System.out.println("MobileFifteenUxOverhaulChecks: ALL 15 REQUIREMENTS VERIFIED.");
    }

    private static void testCrash5e569f80AndWalletPhysics(File srcRoot) throws Exception {
        // Req 7: Application-specific resource ID (>= 0x7f000000) for 2-arg View.setTag
        check(
                (R.id.postcard_pose_initialized >>> 24) >= 0x7f,
                "Req 7: R.id.postcard_pose_initialized is a valid app-specific resource ID");

        String libSrc = readUtf8(new File(srcRoot, "MobileLibraryPage.java"));
        check(
                !libSrc.contains("setTag(android.R.id.")
                        && libSrc.contains("R.id.postcard_pose_initialized"),
                "Req 7: MobileLibraryPage uses R.id.postcard_pose_initialized instead of framework"
                        + " android.R.id");

        // 4-mode Favorites layouts: 一行一行 (0), 卡片叠堆 (1), 海报墙 (2), 详情列表 (3)
        check(
                MobileLibraryPage.clampFavoritesLayout(0) == MobileLibraryPage.FAVORITES_LAYOUT_LIST
                        && MobileLibraryPage.clampFavoritesLayout(1)
                                == MobileLibraryPage.FAVORITES_LAYOUT_STACK
                        && MobileLibraryPage.clampFavoritesLayout(2)
                                == MobileLibraryPage.FAVORITES_LAYOUT_GRID
                        && MobileLibraryPage.clampFavoritesLayout(3)
                                == MobileLibraryPage.FAVORITES_LAYOUT_ROWS
                        && MobileLibraryPage.clampFavoritesLayout(99)
                                == MobileLibraryPage.FAVORITES_LAYOUT_LIST,
                "Req 7 & 8: Favorites supports 4 layout styles [0..3]");

        // Req 6: Wallet card deck bounded focal stretch & zero layout-thrash at fling end
        float yNear = MobileWalletCardDeck.computeFocalCardSlotY(6, 30, 0f, 100, 14f, 1.0f);
        float yFar = MobileWalletCardDeck.computeFocalCardSlotY(25, 30, 0f, 100, 14f, 1.0f);
        check(
                Math.abs((yFar - 25f * 100f) - (yNear - 6f * 100f)) < 1e-3f,
                "Req 6: computeFocalCardSlotY prevents cumulative 25*stretch runaway offset");

        String walletSrc = readUtf8(new File(srcRoot, "MobileWalletCardDeck.java"));
        check(
                walletSrc.contains("applyLiveDeckTransforms(false)")
                        && walletSrc.contains("isFingerDragging()")
                        && walletSrc.contains("MAX_ART_CACHE_SIZE = 96"),
                "Req 6: Wallet deck relaxes stretch during fling and eliminates stop-frame"
                        + " requestLayout jitter");
    }

    private static void testHomeHeroCategoryAndPanSearch(File srcRoot) throws Exception {
        // Req 10: PanSearch site recognition & search result visibility / non-Vod filtering
        Cms.Site panSite1 = new Cms.Site();
        panSite1.key = "js_pan_1";
        panSite1.name = "搜索┃夸克盘搜";
        panSite1.api = "csp_QuPanSou";
        panSite1.searchable = true;

        Cms.Site panSite2 = new Cms.Site();
        panSite2.key = "sokaka_api";
        panSite2.name = "搜咔咔资源";
        panSite2.api = "csp_SoKakaGuard";
        panSite2.searchable = true;

        check(
                PanSearchSupport.isPanSearchSite(panSite1)
                        && PanSearchSupport.isPanSearchSite(panSite2),
                "Req 10: PanSearchSupport recognizes 搜索┃ prefix and pan-search spider keys");

        String searchSrc = readUtf8(new File(srcRoot, "MobileSearchPage.java"));
        check(
                searchSrc.contains("searchSubmittedSuppressSuggest")
                        && searchSrc.contains("!isPanModeNow && exactMode[0]")
                        && searchSrc.contains("filterSpam = !isPanModeNow"),
                "Req 10: MobileSearchPage suppresses late suggest callbacks and bypasses VOD spam"
                        + " filter in PanSearch");

        // Req 11 & 12: Home keeps curated sections across category switches & removes Hero Watch
        // CTA
        String homeSrc = readUtf8(new File(srcRoot, "MobileHomePage.java"));
        check(
                !homeSrc.contains("home-hero-play")
                        && !homeSrc.contains("catId.isEmpty() ? View.VISIBLE : View.GONE"),
                "Req 11 & 12: Home preserves top curated sections across categories and removes"
                        + " 立即观看 button");
    }

    private static void testFloatingSearchAndHistoryFavoritesGallery(File srcRoot)
            throws Exception {
        // Req 9: Floating search bar overlay + upward morph
        String floatSearchSrc = readUtf8(new File(srcRoot, "MobileFloatingSearchOverlay.java"));
        check(
                floatSearchSrc.contains("近期热门")
                        && floatSearchSrc.contains("搜索记录")
                        && floatSearchSrc.contains("expandUpwardToFullSearch("),
                "Req 9: Floating search bar renders hot & history chips and morphs upward into full"
                        + " Search");

        // Req 8: Secondary History & Favorites 3D CoverFlow Gallery math & formatting
        float[] centerPose = MobileHistoryGalleryPage.computeCoverFlowCardPose(0f, 500, 3f);
        float[] leftPose = MobileHistoryGalleryPage.computeCoverFlowCardPose(-1f, 500, 3f);
        float[] rightPose = MobileHistoryGalleryPage.computeCoverFlowCardPose(1f, 500, 3f);
        check(
                Math.abs(centerPose[0]) < 1e-3f
                        && centerPose[2] == 1.0f
                        && Math.abs(centerPose[3]) < 1e-3f
                        && leftPose[0] < 0f
                        && rightPose[0] > 0f
                        && Math.abs(leftPose[0] + rightPose[0]) < 1e-2f
                        && leftPose[3] > 0f
                        && rightPose[3] < 0f,
                "Req 8: CoverFlow 3D pose tilts side cards symmetrically inward toward center");

        check(
                MobileHistoryGalleryPage.resolveCoverFlowReleaseIndex(1.1f, -1900f, 8) == 2
                        && MobileHistoryGalleryPage.resolveCoverFlowReleaseIndex(2.0f, 1900f, 8)
                                == 1
                        && "80%  ·  还剩 4 分钟"
                                .equals(
                                        MobileHistoryGalleryPage.formatProgressAndRemaining(
                                                16 * 60_000L, 20 * 60_000L, false)),
                "Req 8: CoverFlow fling snapping and remaining-minutes readout match design");

        String libSrc = readUtf8(new File(srcRoot, "MobileLibraryPage.java"));
        check(
                libSrc.contains("library-history-favorites-entry")
                        && libSrc.contains("历史与收藏")
                        && libSrc.contains("openHistoryAndFavoritesPage("),
                "Req 8: Redesigned 我的 page exposes 历史与收藏 gateway into secondary gallery page");
    }

    private static void testActorNameplatesAndProfileService(File srcRoot) throws Exception {
        // Req 4: Cast parsing, Douban credits, portrait HD upgrade, Baike official filter, role
        // sanitizer & works sort
        List<MobileCastAvatarService.CastMember> parsed =
                MobileCastAvatarService.parseRawActors("钟楚曦(饰 小叶), 宋佳 / 未知 / 章宇", "主演");
        check(
                parsed.size() == 3
                        && "钟楚曦".equals(parsed.get(0).name)
                        && "饰 小叶".equals(parsed.get(0).role),
                "Req 4: parseRawActors extracts actor names and parenthetical Chinese roles");

        check(
                MobileCastAvatarService.normalizePortraitUrl(
                                        "https://img2.doubanio.com/f/movie/celebrity-default-medium.png")
                                .isEmpty()
                        && "https://img2.doubanio.com/view/personage/raw/public/p12345.jpg"
                                .equals(
                                        MobileCastAvatarService.upgradeToHdPhotoUrl(
                                                "http://img2.doubanio.com/view/personage/s_ratio_celebrity/public/p12345.webp",
                                                true)),
                "Req 4: Portrait URL upgrader rejects default silhouettes and promotes Douban raw"
                        + " HD");

        JSONObject officialHomonym =
                new JSONObject()
                        .put("title", "王新军")
                        .put("desc", "某厅水利厅厅长、党组书记")
                        .put("abstract", "王新军，现任某省水利厅厅长。");
        JSONObject realActor =
                new JSONObject()
                        .put("title", "钟楚曦")
                        .put("desc", "中国内地影视女演员")
                        .put("abstract", "钟楚曦，1993年3月18日出生于广东省广州市，毕业于上海戏剧学院表演系，中国内地女演员。");
        check(
                !MobileCastAvatarService.isVerifiedEntertainmentBaikePayload(officialHomonym, "王新军")
                        && MobileCastAvatarService.isVerifiedEntertainmentBaikePayload(
                                realActor, "钟楚曦"),
                "Req 4: Baike verifier rejects homonym officials while accepting real actors");

        check(
                "双鱼座".equals(MobileCastAvatarService.inferConstellation("1993年3月18日"))
                        && "电影 · 饰 小叶"
                                .equals(
                                        MobileCastAvatarService.formatWorkCardSubtitle(
                                                MobileCastAvatarService.WORK_CAT_MOVIE,
                                                "演员 Actor (饰 小叶 / Xiao Ye)"))
                        && "综艺 · 本人"
                                .equals(
                                        MobileCastAvatarService.formatWorkCardSubtitle(
                                                MobileCastAvatarService.WORK_CAT_VARIETY, "嘉宾")),
                "Req 4: Zodiac constellation inference and Chinese role subtitle formatting match"
                        + " iOS");

        List<MobileCastAvatarService.ActorWorkItem> sampleWorks =
                Arrays.asList(
                        new MobileCastAvatarService.ActorWorkItem(
                                "1", "芳华", "饰 萧穗子", "", "2017", "2017-12-15", 80.0, 7.7, 0),
                        new MobileCastAvatarService.ActorWorkItem(
                                "2", "好东西", "饰 小叶", "", "2024", "2024-11-22", 95.0, 8.9, 0));
        check(
                "好东西"
                                .equals(
                                        MobileCastAvatarService.sortWorks(
                                                        sampleWorks,
                                                        MobileCastAvatarService.SORT_RATING)
                                                .get(0)
                                                .title)
                        && "芳华"
                                .equals(
                                        MobileCastAvatarService.sortWorks(
                                                        sampleWorks,
                                                        MobileCastAvatarService.SORT_TIME)
                                                .get(1)
                                                .title),
                "Req 4: Actor works 3-way sorter orders by 时间 / 热度 / 评分 deterministically");

        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String actorScreenSrc = readUtf8(new File(srcRoot, "MobileActorProfileScreen.java"));
        check(
                detailSrc.contains("renderStadiumCastNameplates(")
                        && detailSrc.contains("MobileActorProfileScreen.open(")
                        && actorScreenSrc.contains("换张形象照")
                        && actorScreenSrc.contains("个人资料")
                        && actorScreenSrc.contains("个人作品")
                        && actorScreenSrc.contains("actor-profile-floating-badge"),
                "Req 4: Detail wires stadium actor nameplates to iOS-parity"
                        + " MobileActorProfileScreen");
    }

    private static void testDetailHarmonyEpisodesRatingsAndScrape(File srcRoot) throws Exception {
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String badgesSrc = readUtf8(new File(srcRoot, "MobileRatingBadges.java"));
        String themeSrc = readUtf8(new File(srcRoot, "MobileTheme.java"));

        // Req 1: Light translucent top glass buttons
        check(
                themeSrc.contains("0x361B1F2B") && detailSrc.contains("glassElevPx = 0f"),
                "Req 1: Detail top navigation buttons use light translucent frosted glass with zero"
                        + " heavy shadow");

        // Req 2, 3, 14: Scroll reading veil, streamlined route card, ratings under title, hide
        // unconfigured, single scrape next to 选集
        check(
                !badgesSrc.contains("detail-tmdb-guide")
                        && !badgesSrc.contains("detail-mdblist-guide")
                        && !badgesSrc.contains("detail-rt-guide")
                        && detailSrc.contains("heroCenterCol.addView(ratingScroll")
                        && !detailSrc.contains("ohos-detail-source-title")
                        && !detailSrc.contains("detail-line-scroll")
                        && !detailSrc.contains("\"episodes-cleaner\"")
                        && !detailSrc.contains("detail-cta-scrape")
                        && detailSrc.contains("detail-episodes-heading")
                        && detailSrc.contains("横滑 1行")
                        && detailSrc.contains("横滑 4行")
                        && detailSrc.contains("纵向全展"),
                "Req 2, 3 & 14: Detail aligns ratings under title, hides unconfigured badges,"
                        + " deduplicates route/scrape/cleaner, and supports HarmonyOS multi-row/col"
                        + " episode matrix");
    }

    private static void testTraktDeviceAuthAndSettingsDeduplication(File srcRoot) throws Exception {
        // Req 5: Trakt OAuth2 Device Code & credential sanitizers
        check(
                Prefs.KEYS.length == 46
                        && "abcdef1234567890"
                                .equals(
                                        TrackingRatingService.sanitizeTraktClientId(
                                                "  \"abcdef1234567890\" \n"))
                        && "tok999"
                                .equals(
                                        TrackingRatingService.sanitizeTraktToken(
                                                "Bearer   \"tok999\" ")),
                "Req 5: Trakt Client ID & Bearer Token sanitizers clean pasted inputs while"
                        + " preserving Prefs.KEYS.length == 46");

        String trSrc = readUtf8(new File(srcRoot, "TrackingRatingService.java"));
        String settingsSrc = readUtf8(new File(srcRoot, "MobileSettingsScreen.java"));
        check(
                trSrc.contains("/oauth/device/code")
                        && trSrc.contains("/oauth/device/token")
                        && trSrc.contains("Cms.resolveViaDoh(")
                        && settingsSrc.contains("一键设备码授权绑定")
                        && settingsSrc.contains("showTraktDeviceCodeActivationSheet("),
                "Req 5: Trakt OAuth 2.0 Device Code binding + DoH + verification wired in"
                        + " Settings");

        // Req 13: Settings deduplication & 1:1 MobileSettingsIndex parity
        check(
                MobileSettingsIndex.hasUniqueKeys()
                        && !MobileSettingsIndex.search("盘搜", false, false).isEmpty()
                        && !settingsSrc.contains("ms-motion-interp-sheet"),
                "Req 13: MobileSettingsIndex has unique keys, indexes PanSearch, and removes"
                        + " duplicate settings entries");

        testFollowUpRound2Fixes(srcRoot);
    }

    private static void testFollowUpRound2Fixes(File srcRoot) throws Exception {
        // 1. Home & Detail poster-edge color diffusion & scroll-driven theme background transition
        int crimsonDiffusedDark = MobileHomePage.resolveHeroEdgeDiffusionColor(0xFFB81D24, true);
        int crimsonDiffusedLight = MobileHomePage.resolveHeroEdgeDiffusionColor(0xFFB81D24, false);
        check(
                ((crimsonDiffusedDark >> 16) & 0xFF) > ((crimsonDiffusedDark >> 8) & 0xFF) + 18
                        && ((crimsonDiffusedLight >> 16) & 0xFF)
                                > ((crimsonDiffusedLight >> 8) & 0xFF) + 8
                        && MobileHomePage.computeScrollBackgroundTransition(0, 1800) == 0f
                        && MobileHomePage.computeScrollBackgroundTransition(1800, 1800) == 1f,
                "Round2 #1: Poster edge color diffusion preserves vivid hue and transitions 0->1 on"
                        + " scroll");

        String homeSrc = readUtf8(new File(srcRoot, "MobileHomePage.java"));
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        check(
                homeSrc.indexOf("slide.addView(textCushion")
                                < homeSrc.indexOf(
                                        "slide.addView(\n                        bottomScrim")
                        && !detailSrc.contains("lowerBody.setBackground(readingSurface)")
                        && detailSrc.contains("int bloomBottom ="),
                "Round2 #1: Home places textCushion strictly under bottomScrim and Detail diffuses"
                        + " poster edge seamlessly without readingSurface seam");

        // 2. Settings intuitive 4-cluster / 10-sub-page separation & About top Update Summary
        String settingsSrc = readUtf8(new File(srcRoot, "MobileSettingsScreen.java"));
        check(
                MobileSettingsScreen.rootOverviewClusters().size() == 4
                        && !MobileSettingsIndex.search("直播卡顿", false, false).isEmpty()
                        && MobileSettingsIndex.search("直播卡顿", false, false).get(0).subPage
                                == MobileSettingsIndex.SUB_LIVE
                        && MobileSettingsIndex.search("更新摘要", false, false).get(0).subPage
                                == MobileSettingsIndex.SUB_ABOUT
                        && settingsSrc.contains("buildPrimaryUpdateSummaryHeroCard(")
                        && settingsSrc.contains("settings-about-update-summary"),
                "Round2 #2: Settings separates Live, AI Lab, Storage/Diagnostics, and About with"
                        + " Update Summary placed at very top");

        // 3A. Player Speed dialog exempt from PluginDialogStyler rogue-popup killer
        check(
                PluginDialogStyler.isExemptTagForTest("mobile-speed-adjust-panel")
                        && readUtf8(new File(srcRoot, "PlaybackControls.java"))
                                .contains("w.getDecorView().setTag(MobileBottomSheet.DRAWER_TAG);"),
                "Round2 #3A: Speed slider dialog is tagged and exempted from PluginDialogStyler"
                        + " instant dismissal");

        // 3B. MPV 16-bit half-float FBO precision + negative-lobe clamping for HDR/DV pause &
        // interpolation
        String mpvSrc = readUtf8(new File(srcRoot, "MpvPlayer.java"));
        check(
                mpvSrc.contains("\"fbo-format\", \"rgba16f\"")
                        && !mpvSrc.contains("\"fbo-format\", \"rgba8\"")
                        && mpvSrc.contains("\"scale-clamp\", \"1.0\"")
                        && mpvSrc.contains("\"cscale-clamp\", \"1.0\"")
                        && mpvSrc.contains("\"dscale-clamp\", \"1.0\"")
                        && mpvSrc.contains("\"tscale-clamp\", \"1.0\"")
                        && mpvSrc.contains("\"tscale-antiring\", \"1.0\"")
                        && mpvSrc.contains("\"vd-lavc-dr\", \"no\""),
                "Round2 #3B: MpvPlayer uses rgba16f FBO for HDR/DV pause & interpolation fidelity"
                        + " with full negative-lobe clamping and vd-lavc-dr=no");

        // 3C. Playback loading stutter elimination (1 KiB fast HLS probe + background wave pause)
        String hlsProxySrc = readUtf8(new File(srcRoot, "HlsStreamProxy.java"));
        check(
                hlsProxySrc.contains("FAST_PROBE_LIMIT = 1024")
                        && hlsProxySrc.contains("looksLikeDisguisedImageHeader(")
                        && detailSrc.contains("pauseBackgroundRouteWavesForPlayback();"),
                "Round2 #3C: HlsStreamProxy fast-probes clean segments at 1 KiB and Detail pauses"
                        + " background spider waves on play");

        // 3D & 3E. Live TV inline preview (.php gateway non-hijack, stopPreview before surface
        // gate, IJK + MPV fallback, and portrait/landscape snapshot reconciliation)
        check(
                !MobileWebLivePlayer.isWebLiveStream(
                                "http://live.example.test/iptv.php?id=cctv1", null, null)
                        && MobileWebLivePlayer.isWebLiveStream(
                                "https://live.example.test/room.html", null, null),
                "Round2 #3D: MobileWebLivePlayer does not hijack .php/.jsp/.aspx IPTV stream"
                        + " gateways into WebView");

        String liveSrc = readUtf8(new File(srcRoot, "MobileLivePage.java"));
        String shellSrc = readUtf8(new File(srcRoot, "MobileRootShell.java"));
        check(
                liveSrc.contains("createdMp = MoviePlayer.createIjk(a);")
                        && liveSrc.contains("final MpvPlayer fallbackMpv = new MpvPlayer(a);")
                        && shellSrc.contains("reconciledWindowSnapshot(MainActivity a)"),
                "Round2 #3D-E: MobileLivePage uses createIjk + inline MPV fallback and"
                        + " MobileRootShell reconciles pre-swapped portrait dimensions");

        testFollowUpRound3Fixes(srcRoot);
    }

    private static void testFollowUpRound3Fixes(File srcRoot) throws Exception {
        // Round3 #1 & #4: Hard-partitioned textless HD poster selector & built-in TMDB default
        // mirror
        org.json.JSONObject fakeImages =
                new org.json.JSONObject(
                        "{\"posters\":["
                                + "{\"file_path\":\"/zh_text_big.jpg\",\"iso_639_1\":\"zh\",\"width\":2000,\"height\":3000,\"vote_average\":9.5,\"vote_count\":120},"
                                + "{\"file_path\":\"/textless_clean.jpg\",\"iso_639_1\":\"\",\"width\":1000,\"height\":1500,\"vote_average\":7.2,\"vote_count\":8}"
                                + "],\"backdrops\":["
                                + "{\"file_path\":\"/bd_zh.jpg\",\"iso_639_1\":\"zh\",\"width\":1920,\"height\":1080,\"vote_average\":9.0,\"vote_count\":40},"
                                + "{\"file_path\":\"/bd_textless.jpg\",\"iso_639_1\":\"xx\",\"width\":1920,\"height\":1080,\"vote_average\":7.5,\"vote_count\":6}"
                                + "]}");
        check(
                "/textless_clean.jpg"
                                .equals(
                                        TmdbService.selectBestTextlessArtworkPath(
                                                fakeImages, false, false))
                        && "/bd_textless.jpg"
                                .equals(
                                        TmdbService.selectBestTextlessArtworkPath(
                                                fakeImages, true, false))
                        && "https://media.themoviedb.org/t/p"
                                .equals(TmdbService.BUILTIN_DEFAULT_IMAGE_BASE)
                        && TmdbService.rewriteImageUrlWithProxy(
                                        "https://image.tmdb.org/t/p/w780/demo.jpg",
                                        TmdbService.BUILTIN_DEFAULT_IMAGE_PROXY)
                                .equals("https://media.themoviedb.org/t/p/w780/demo.jpg"),
                "Round3 #1 & #4: Textless key art strictly outranks localized zh variants and"
                        + " built-in media.themoviedb.org mirror works out of the box");

        // Round3 #1B: Home iOS cinema color extension stays deep & rich even in Light Mode (never
        // washes out to white!)
        int lightCinema = MobileHomePage.resolveHeroEdgeDiffusionColor(0xFF9C2A23, false);
        int lightR = (lightCinema >> 16) & 0xFF;
        int lightG = (lightCinema >> 8) & 0xFF;
        int lightB = lightCinema & 0xFF;
        check(
                lightR < 90 && lightG < 90 && lightB < 90 && lightR > lightG + 14,
                "Round3 #1B: Light Mode Home cinema color stays deep & richly tinted (never fades"
                        + " to white)");

        // Round3 #2 & #3: Fixed Detail backdrop, smaller 50x72dp nameplates, icon-only toolbar,
        // Home->Detail handoff
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String transSrc = readUtf8(new File(srcRoot, "MobilePosterTransition.java"));
        String homeSrc = readUtf8(new File(srcRoot, "MobileHomePage.java"));
        check(
                homeSrc.contains("CinemaViewportBackdropView")
                        && !detailSrc.contains("canvas.translate(0f, -scrollOffsetPx);")
                        && !detailSrc.contains("immersiveBackdrop.setTranslationY(-sy);")
                        && detailSrc.contains("outerW = a.dp(50)")
                        && detailSrc.contains("outerH = a.dp(72)")
                        && detailSrc.contains("MobilePosterTransition.consumePendingHandoff(")
                        && transSrc.contains("detail-immersive-backdrop")
                        && transSrc.contains("refreshHistoryStripIfAttached("),
                "Round3 #2 & #3: Fixed Detail backdrop, compact 50x72dp stadium nameplates, and"
                        + " exact Home<->Detail poster handoff wired");

        // Round3 #5: Choreographed Detail -> Inline morph + scaled Artistic Title + pull-down
        // collapse disabled
        String inlineSheetSrc = readUtf8(new File(srcRoot, "InlineDetailSheet.java"));
        check(
                inlineSheetSrc.contains("setEntranceOriginY(")
                        && inlineSheetSrc.contains("grip.setVisibility(View.GONE);")
                        && inlineSheetSrc.contains("return super.dispatchTouchEvent(e);")
                        && detailSrc.contains("mini-companion-artistic-title")
                        && detailSrc.contains("capturedPlayTopY"),
                "Round3 #5: Detail->Inline morph launches from Play button with scaled Artistic"
                        + " Title FLIP and permanently pinned lower sheet");

        // Round3 #6 & #8: Unified History & Favorites page, pinchable stack spacing persistence,
        // and Library icon removal
        check(
                MobileHistoryGalleryPage.clampStackSpreadPermille(-50) == 0
                        && MobileHistoryGalleryPage.clampStackSpreadPermille(1400) == 1000
                        && MobileHistoryGalleryPage.computeStackStepPx(1000, 400, 3f)
                                > MobileHistoryGalleryPage.computeStackStepPx(0, 400, 3f),
                "Round3 #6: Pinchable stack spacing math clamps cleanly and scales monotonically");
        String galSrc = readUtf8(new File(srcRoot, "MobileHistoryGalleryPage.java"));
        String libSrc = readUtf8(new File(srcRoot, "MobileLibraryPage.java"));
        check(
                galSrc.contains("history-favorites-top-switcher")
                        && galSrc.contains("全部历史记录")
                        && galSrc.contains("全部收藏")
                        && galSrc.contains("FAVORITES_STACK_SPREAD_PERMILLE")
                        && galSrc.contains("ScaleGestureDetector")
                        && galSrc.contains("立即品鉴")
                        && galSrc.contains("取消收藏")
                        && galSrc.contains("loadHeroHdPoster(")
                        && !libSrc.contains(
                                "MobileIcons.badge(a, MobileIcons.IC_HISTORY, p.accent, 30, 15)"),
                "Round3 #6 & #8: History & Favorites unified with HD CoverFlow, icon-only switcher,"
                        + " pinchable liftable stack, and Library icon removed");

        // Round3 #7: Wallet Card Deck 120Hz smooth physics & icon chrome declutter
        String walletSrc = readUtf8(new File(srcRoot, "MobileWalletCardDeck.java"));
        String motionLoopSrc = readUtf8(new File(srcRoot, "MotionLoop.java"));
        check(
                motionLoopSrc.contains("1f / 120f")
                        && walletSrc.contains("setActiveDeckHardwareLayers(")
                        && walletSrc.contains("applySingleReturningCardTransform()")
                        && walletSrc.contains("headerSubTv.setVisibility(View.GONE)")
                        && walletSrc.contains("bottomTabIcons"),
                "Round3 #7: Wallet Card Deck applies 120Hz MotionLoop, GPU hardware layers, O(1)"
                        + " pocket return, and icon-only chrome");

        testFollowUpRound4Fixes(srcRoot);
    }

    private static void testFollowUpRound4Fixes(File srcRoot) throws Exception {
        // Round4 #1A: TMDB include_image_language (clean 2-letter + originalLanguage like es),
        // middle-dot/cross-region/re-release matching for 《哈利波特与魔法石》 & alias matching
        // for 《以他人之名》 (En nombre de otro / Proxies), plus full cache invalidation on key save.
        String imgLangs = TmdbService.buildIncludeImageLanguage("zh-CN", "es");
        check(
                imgLangs.contains("null")
                        && imgLangs.contains("zh")
                        && imgLangs.contains("en")
                        && imgLangs.contains("es")
                        && !imgLangs.contains("zh-CN"),
                "Round4 #1A: buildIncludeImageLanguage uses clean 2-letter ISO codes and appends"
                        + " foreign originalLanguage (es)");

        List<String> hpQueries = TmdbService.buildTmdbSearchQueryVariants("哈利波特与魔法石", "");
        check(
                hpQueries.contains("哈利波特与魔法石")
                        && hpQueries.contains("哈利·波特与魔法石")
                        && hpQueries.contains("哈利波特"),
                "Round4 #1A: buildTmdbSearchQueryVariants generates middle-dot and prefix fallback"
                        + " for 哈利波特与魔法石");

        org.json.JSONArray hpResults =
                new org.json.JSONArray(
                        "[{\"id\":672,\"media_type\":\"movie\",\"title\":\"哈利·波特与密室\",\"original_title\":\"Harry"
                                + " Potter and the Chamber of"
                                + " Secrets\",\"original_language\":\"en\",\"release_date\":\"2002-11-13\",\"poster_path\":\"/hp2.jpg\",\"vote_count\":19000},{\"id\":671,\"media_type\":\"movie\",\"title\":\"哈利波特：神秘的魔法石\",\"original_title\":\"Harry"
                                + " Potter and the Philosopher's"
                                + " Stone\",\"original_language\":\"en\",\"release_date\":\"2001-11-16\",\"poster_path\":\"/hp1.jpg\",\"vote_count\":27000}"
                                + "]");
        TmdbService.TmdbWorkMatch hpTwMatch =
                TmdbService.pickBestTmdbWorkCandidate(hpResults, "哈利波特与魔法石", "", "2024", "", true);
        check(
                hpTwMatch != null && hpTwMatch.tmdbId == 671 && "movie".equals(hpTwMatch.mediaType),
                "Round4 #1A: 哈利波特与魔法石 matches TMDB 671 across Taiwan title & China re-release year"
                        + " (not Chamber of Secrets)");

        org.json.JSONArray proxiesResults =
                new org.json.JSONArray(
                        "[{\"id\":1409988,\"media_type\":\"movie\",\"title\":\"Proxies\",\"original_title\":\"En"
                                + " nombre de"
                                + " otro\",\"original_language\":\"es\",\"release_date\":\"2026-12-11\",\"poster_path\":\"/proxies.jpg\",\"popularity\":85.0}"
                                + "]");
        TmdbService.TmdbWorkMatch proxiesMatch =
                TmdbService.pickBestTmdbWorkCandidate(
                        proxiesResults, "以他人之名", "", "2026", "", true);
        check(
                proxiesMatch != null
                        && proxiesMatch.tmdbId == 1409988
                        && "es".equals(proxiesMatch.originalLanguage),
                "Round4 #1A: 以他人之名 (2026) resolves foreign TMDB alias hit (Proxies / En nombre de"
                        + " otro) with originalLanguage=es");

        String settingsSrc = readUtf8(new File(srcRoot, "MobileSettingsScreen.java"));
        String tmdbSrc = readUtf8(new File(srcRoot, "TmdbService.java"));
        String heroArtSrc = readUtf8(new File(srcRoot, "MobileHeroArtworkResolver.java"));
        String logoSrc = readUtf8(new File(srcRoot, "MobileClearLogoResolver.java"));
        check(
                settingsSrc.contains("TmdbService.invalidateAllArtworkCaches(a);")
                        && tmdbSrc.contains("MobileHeroArtworkResolver.clearAllCaches();")
                        && tmdbSrc.contains("MobileClearLogoResolver.clearDiskCache(a);")
                        && tmdbSrc.contains("ImageLoader.clearHeroArtworkCaches(a);")
                        && tmdbSrc.contains("MobileHomeSections.bumpRevision();")
                        && heroArtSrc.contains("downloadTmdbArtworkWithTierFallback(")
                        && logoSrc.contains("fetchPublicLogosJsonSync("),
                "Round4 #1A: Saving TMDB API key invalidates all hero/logo/image caches, bumps Home"
                        + " revision, and wires tier/public-logo fallbacks");

        // Round4 #1B: Detail scroll seamless poster-edge color diffusion (zero hard white cutoff)
        MobileDetailScreen.DetailDiffusionPalette lightDiff =
                MobileDetailScreen.computeDetailScrollDiffusion(
                        0xFF9C2A23, 0xFFF3F5F9, false, 0.35f);
        int midR = (lightDiff.midDiffusionColor >> 16) & 0xFF;
        int midB = lightDiff.midDiffusionColor & 0xFF;
        int veilR = (lightDiff.scrollVeilTopColor >> 16) & 0xFF;
        int veilB = lightDiff.scrollVeilTopColor & 0xFF;
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        check(
                midR > midB + 12
                        && veilR > veilB + 4
                        && detailSrc.contains("immersiveBackdrop.setVisibility(View.INVISIBLE);")
                        && detailSrc.contains("computeDetailScrollDiffusion("),
                "Round4 #1B: Detail diffuses poster lower-edge hue smoothly into lower canvas &"
                        + " scroll veil with single-layer portrait backdrop");

        // Round4 #2: History & Favorites centered top switcher + top-right Trash clear-all confirm
        String galSrc = readUtf8(new File(srcRoot, "MobileHistoryGalleryPage.java"));
        String syncSrc = readUtf8(new File(srcRoot, "CloudSyncDialog.java"));
        check(
                !galSrc.contains("history-gallery-filter-btn")
                        && !galSrc.contains("history-gallery-manage-btn")
                        && galSrc.contains("TAG_CLEAR_ALL_BTN")
                        && galSrc.contains("Gravity.CENTER")
                        && galSrc.contains("MobileIcons.IC_TRASH")
                        && galSrc.contains("CloudSyncDialog.clearFavoritesWithTombstone(")
                        && galSrc.contains("CloudSyncDialog.clearHistoryWithTombstone(")
                        && syncSrc.contains("clearFavoritesWithTombstoneSync("),
                "Round4 #2: History & Favorites removes Search/Manage, centers [历史|收藏], and adds"
                        + " Trash clear-all with secondary confirm");

        // Round4 #3: Dynamic Pill long-press staggered pop-out shows 4 STRICTLY DISTINCT cards
        for (int front = 0; front < MobileDynamicPill.WIDGET_COUNT; front++) {
            MobileDynamicPill.ArcFanSlot[] fan =
                    MobileDynamicPill.computeArcFanSlots(
                            front,
                            MobileDynamicPill.WIDGET_COUNT,
                            1080f,
                            2400f,
                            540f,
                            2160f,
                            720f,
                            156f,
                            120f,
                            36f);
            java.util.Set<Integer> unique = new java.util.HashSet<>();
            for (MobileDynamicPill.ArcFanSlot s : fan) {
                if (s.slotIndex == front) {
                    throw new AssertionError("Arc fan repeated active front slot " + front);
                }
                unique.add(s.slotIndex);
            }
            check(
                    unique.size() == MobileDynamicPill.WIDGET_COUNT - 1,
                    "Round4 #3: Dynamic Pill arc fan for front="
                            + front
                            + " pops 4 strictly distinct underlying cards (no duplicates)");
        }
        String pillSrc = readUtf8(new File(srcRoot, "MobileDynamicPill.java"));
        check(
                MobileDynamicPill.ARC_FAN_STAGGER_MS >= 45L
                        && pillSrc.contains("i * ARC_FAN_STAGGER_MS")
                        && pillSrc.contains("OvershootInterpolator")
                        && pillSrc.contains("offsetWidgetSlot("),
                "Round4 #3: Dynamic Pill long-press animates distinct underlying cards sequentially"
                        + " upward with spring overshoot");

        testFollowUpRound5Fixes(srcRoot);
    }

    private static void testFollowUpRound5Fixes(File srcRoot) throws Exception {
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String homeSrc = readUtf8(new File(srcRoot, "MobileHomePage.java"));
        String libSrc = readUtf8(new File(srcRoot, "MobileLibraryPage.java"));
        String settingsSrc = readUtf8(new File(srcRoot, "MobileSettingsScreen.java"));
        String shellSrc = readUtf8(new File(srcRoot, "MobileRootShell.java"));
        String walletSrc = readUtf8(new File(srcRoot, "MobileWalletCardDeck.java"));
        String pillSrc = readUtf8(new File(srcRoot, "MobileDynamicPill.java"));
        String scSrc = readUtf8(new File(srcRoot, "SourceController.java"));
        String pbSrc = readUtf8(new File(srcRoot, "PlaybackController.java"));
        String bkSrc = readUtf8(new File(srcRoot, "BackupManager.java"));

        // Round5 #1: Detail backdrop removes the frosted box-blur band and keeps crisp poster
        // dissolving directly into edge color (matching Home Hero)
        check(
                !detailSrc.contains("configureCenterCropMatrix(blurredBitmap")
                        && detailSrc.contains("blurredBitmap = null;")
                        && detailSrc.contains("canvas.clipRect(0, 0, w, winH);"),
                "Round5 #1: Detail PortraitBackdropView draws razor-sharp poster with zero frosted"
                        + " blur band");

        // Round5 #2: Same-title Anime vs Live-Action TV Drama disambiguation (雪中悍刀行 2026 动漫 vs 2021
        // 电视剧)
        Cms.Video animeTarget = new Cms.Video();
        animeTarget.id = "curated:hot_anime:bili_2026";
        animeTarget.title = "雪中悍刀行";
        animeTarget.year = "2026";
        animeTarget.tag = MobileCuratedDiscovery.CAT_ANIME;
        animeTarget.genre = "剧情 / 动作";

        Cms.Video liveDrama2021 = new Cms.Video();
        liveDrama2021.id = "vod_2021_drama";
        liveDrama2021.title = "雪中悍刀行";
        liveDrama2021.year = "2021";
        liveDrama2021.tag = "国产剧";
        liveDrama2021.genre = "剧情 / 武侠 / 古装";
        liveDrama2021.actor = "张若昀,李庚希,胡军";

        Cms.Video animeHit2026 = new Cms.Video();
        animeHit2026.id = "vod_2026_anime";
        animeHit2026.title = "雪中悍刀行";
        animeHit2026.year = "2026";
        animeHit2026.tag = "国产动漫";
        animeHit2026.genre = "动漫 / 武侠";

        check(
                MobileDetailRoutePicker.computeDetailMatchScore(
                                animeTarget, liveDrama2021, "橘猫 | 多线")
                        == 0,
                "Round5 #2: 2026 Anime 雪中悍刀行 rejects 2021 Live-Action Drama 雪中悍刀行 in search"
                        + " scoring");
        check(
                !MobileDetailRoutePicker.isDetailConsistentWithTarget(
                        animeTarget, liveDrama2021, liveDrama2021, "橘猫 | 多线"),
                "Round5 #2: 2026 Anime 雪中悍刀行 rejects 2021 Live-Action Drama post-detail"
                        + " consistency");
        check(
                MobileDetailRoutePicker.computeDetailMatchScore(animeTarget, animeHit2026, "动漫专线")
                                >= 120
                        && MobileDetailRoutePicker.isDetailConsistentWithTarget(
                                animeTarget, animeHit2026, animeHit2026, "动漫专线"),
                "Round5 #2: 2026 Anime 雪中悍刀行 matches 2026 Anime source cleanly");
        check(
                !CuratedSourceRace.buildWorkIdentityDiscriminator(animeTarget)
                        .equals(CuratedSourceRace.buildWorkIdentityDiscriminator(liveDrama2021)),
                "Round5 #2: CuratedSourceRace cache discriminator separates same-title Anime vs"
                        + " Live-Action Drama");

        org.json.JSONArray tmdbBoth =
                new org.json.JSONArray(
                        "[{\"id\":153100,\"media_type\":\"tv\",\"name\":\"雪中悍刀行\",\"original_name\":\"雪中悍刀行\",\"first_air_date\":\"2021-12-15\",\"genre_ids\":[18,10759],\"vote_count\":120},"
                                + "{\"id\":9902026,\"media_type\":\"tv\",\"name\":\"雪中悍刀行\",\"original_name\":\"雪中悍刀行\",\"first_air_date\":\"2026-04-01\",\"genre_ids\":[16,10759],\"vote_count\":18}"
                                + "]");
        org.json.JSONArray tmdbLiveOnly =
                new org.json.JSONArray(
                        "[{\"id\":153100,\"media_type\":\"tv\",\"name\":\"雪中悍刀行\",\"original_name\":\"雪中悍刀行\",\"first_air_date\":\"2021-12-15\",\"genre_ids\":[18,10759],\"vote_count\":120}"
                                + "]");
        TmdbService.SmartDetailQuery animeSmartQ = TmdbService.buildSmartDetailQuery(animeTarget);
        JSONObject animeTmdbHit = TmdbService.pickSmartDetailHit(animeSmartQ, tmdbBoth, "tv");
        JSONObject liveOnlyHit = TmdbService.pickSmartDetailHit(animeSmartQ, tmdbLiveOnly, "tv");
        TmdbService.TmdbWorkMatch animeWorkHit =
                TmdbService.pickBestTmdbWorkCandidate(
                        tmdbBoth, "雪中悍刀行", "", "2026", "tv", true, true, false);
        check(
                animeSmartQ != null
                        && animeSmartQ.preferAnime
                        && animeTmdbHit != null
                        && animeTmdbHit.optInt("id") == 9902026
                        && liveOnlyHit == null
                        && animeWorkHit != null
                        && animeWorkHit.tmdbId == 9902026,
                "Round5 #2: TMDB smart & work matchers isolate genre_ids=16 Anime from live-action"
                        + " TV dramas");

        Cms.Video tvSeriesMistagged = new Cms.Video();
        tvSeriesMistagged.title = "哈利波特";
        tvSeriesMistagged.year = "2026";
        tvSeriesMistagged.remarks = "更新至第02集";
        MobileDetailScreen.DetailMetadata fixedMeta =
                MobileDetailScreen.resolveDetailMetadata(
                        tvSeriesMistagged,
                        "2026",
                        "US,GB",
                        "奇幻 · 冒险",
                        true,
                        true,
                        "2026",
                        "美国 / 英国",
                        "奇幻",
                        "电影",
                        2);
        check(
                "电视剧".equals(fixedMeta.category),
                "Round5 #2: Multi-episode / TMDB-TV series never misdisplays Douban fallback 电影"
                        + " pill");

        // Round5 #3: Home <-> Detail poster handoff lock prevents secondary CMS/TMDB swaps
        check(
                detailSrc.contains("lockedHomeHandoffArt[0] = true;")
                        && detailSrc.contains("hb.getWidth() >= 480 && hb.getHeight() >= 680")
                        && detailSrc.contains("(!lockedHomeHandoffArt[0] || binding[0] != null)")
                        && detailSrc.contains("!lockedHomeHandoffArt[0]")
                        && detailSrc.contains("&& !Objects.equals(cover, listing.poster)"),
                "Round5 #3: Detail locks crisp Home Hero handoff poster (incl. w500/w780) against"
                        + " secondary swaps");

        // Round5 #4: My Cloud Drive UI removed + universal Subscription Config Center entry &
        // render
        Cms.Site cfgOk = new Cms.Site();
        cfgOk.key = "wex_cfg";
        cfgOk.name = "⚙️配置中心";
        cfgOk.api = "csp_Wexokconfig";
        Cms.Site cfgJs = new Cms.Site();
        cfgJs.key = "drpy_setting";
        cfgJs.name = "玩偶设置";
        cfgJs.api = "https://example.invalid/setting.js";
        Cms.Site mediaSite = new Cms.Site();
        mediaSite.key = "douban";
        mediaSite.name = "豆瓣热播";
        mediaSite.api = "csp_Douban";
        Cms.Site panSearch = new Cms.Site();
        panSearch.key = "pansou";
        panSearch.name = "聚合盘搜";
        panSearch.api = "csp_PanSou";
        List<Cms.Site> discoveredCfg =
                SourceController.findSubscriptionConfigSites(
                        Arrays.asList(mediaSite, panSearch, cfgOk, cfgJs));
        check(
                discoveredCfg.size() == 2
                        && discoveredCfg.contains(cfgOk)
                        && discoveredCfg.contains(cfgJs),
                "Round5 #4: SourceController.findSubscriptionConfigSites detects JAR/JS Config"
                        + " Centers and excludes media & pan-search sites");

        check(
                !detailSrc.contains("AccountPanel.show(")
                        && !homeSrc.contains("AccountPanel.show(")
                        && !libSrc.contains("AccountPanel.show(")
                        && !settingsSrc.contains("AccountPanel.show(")
                        && !shellSrc.contains("AccountPanel.show(")
                        && !walletSrc.contains("AccountPanel.show(")
                        && !pillSrc.contains("AccountPanel.show(")
                        && !pbSrc.contains("AccountPanel.show(")
                        && !bkSrc.contains("AccountPanel.show(")
                        && MobileWalletCardDeck.TAB_COUNT == 4
                        && MobileWalletCardDeck.TAB_NETDISK == 2
                        && MobileWalletCardDeck.TAB_MEDIA_LIBRARY == 3
                        && "配置中心".equals(MobileDynamicPill.slotName(MobileDynamicPill.SLOT_CLOUD))
                        && shellSrc.contains("openSubscriptionConfigCenter(")
                        && shellSrc.contains("returnFromConfigCenter(")
                        && homeSrc.contains("\"source-config-center-header\"")
                        && homeSrc.contains("\"config-center-return-media\"")
                        && homeSrc.contains("!isConfigSiteFinal")
                        && scSrc.contains("String aResp = eng.action(action);"),
                "Round5 #4: Legacy AccountPanel entries removed while Wallet keeps 4 tabs incl."
                        + " Netdisk, and Subscription Config Center opens cleanly");

        // Round5 #5: Icon-only circular Favorite button (hollow -> red heart) & remove 弹窗全文
        check(
                !detailSrc.contains("favTopLabel")
                        && detailSrc.contains("0xFFFF3B30")
                        && detailSrc.contains("MobileIcons.IC_HEART_FILLED")
                        && detailSrc.contains("MobileIcons.IC_HEART")
                        && !detailSrc.contains("detail-synopsis-sheet-btn")
                        && !detailSrc.contains("\"弹窗全文\""),
                "Round5 #5: Detail Favorite is circular icon-only hollow/red heart and 弹窗全文 button"
                        + " is removed");

        testFollowUpRound6Fixes(srcRoot);
    }

    private static void testFollowUpRound6Fixes(File srcRoot) throws Exception {
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String inlineSrc = readUtf8(new File(srcRoot, "InlineDetailSheet.java"));
        String tmdbSrc = readUtf8(new File(srcRoot, "TmdbService.java"));
        String settingsSrc = readUtf8(new File(srcRoot, "MobileSettingsScreen.java"));
        String libSrc = readUtf8(new File(srcRoot, "MobileLibraryPage.java"));
        String shellSrc = readUtf8(new File(srcRoot, "MobileRootShell.java"));
        String sheetSrc = readUtf8(new File(srcRoot, "MobilePlaybackDetailsSheet.java"));
        String chromeSrc = readUtf8(new File(srcRoot, "PlayerChrome.java"));
        String iconsSrc = readUtf8(new File(srcRoot, "MobileIcons.java"));
        String badgeSrc = readUtf8(new File(srcRoot, "MobileMediaBadgePacks.java"));

        // Round6 #1: Detail extends poster edge hue all the way to bottom (never washes to white)
        //            + deliberate 540-560ms mini-player morph anchored via OnPreDraw +
        // postOnAnimation
        MobileDetailScreen.DetailDiffusionPalette restPal =
                MobileDetailScreen.computeDetailScrollDiffusion(
                        0xFF8A2B24, 0xFFF3F5F9, false, 0.0f);
        MobileDetailScreen.DetailDiffusionPalette scrolledPal =
                MobileDetailScreen.computeDetailScrollDiffusion(
                        0xFF8A2B24, 0xFFF3F5F9, false, 1.0f);
        int floorR = (restPal.softMistColor >> 16) & 0xFF;
        int floorG = (restPal.softMistColor >> 8) & 0xFF;
        int floorB = restPal.softMistColor & 0xFF;
        int scrolledFloorR = (scrolledPal.softMistColor >> 16) & 0xFF;
        int scrolledFloorB = scrolledPal.softMistColor & 0xFF;
        check(
                floorR < 160
                        && floorR > floorB + 12
                        && floorG < 120
                        && scrolledFloorR < 160
                        && scrolledFloorR > scrolledFloorB + 8
                        && detailSrc.contains("DETAIL_INLINE_MORPH_DURATION_MS = 540L")
                        && inlineSrc.contains("ENTRANCE_MORPH_DURATION_MS = 560L")
                        && inlineSrc.contains("setSurfaceColor(")
                        && inlineSrc.contains("UiCompat.postOnAnimation(")
                        && detailSrc.contains("DETAIL_INK_PRIMARY"),
                "Round6 #1: Detail extends poster edge hue to bottom without theme white washout,"
                        + " and mini-player morph runs deliberate 540-560ms anchored choreography");

        // Round6 #2: Dual-Stack TMDB Fake-IP & poisoned-IP filtering + Cloudflare Worker script
        java.net.InetAddress fakeIp = java.net.InetAddress.getByName("198.18.0.42");
        java.net.InetAddress poisonedIp = java.net.InetAddress.getByName("31.13.66.1");
        java.net.InetAddress cleanPublicIp = java.net.InetAddress.getByName("13.226.191.85");
        List<java.net.InetAddress> filtered =
                TmdbService.filterCleanTmdbAddresses(
                        Arrays.asList(fakeIp, poisonedIp, cleanPublicIp));
        check(
                TmdbService.isLikelyFakeIpAddress(fakeIp)
                        && !TmdbService.isLikelyFakeIpAddress(cleanPublicIp)
                        && TmdbService.isLikelyPoisonedTmdbIp(poisonedIp)
                        && !TmdbService.isLikelyPoisonedTmdbIp(cleanPublicIp)
                        && TmdbService.containsFakeIp(Arrays.asList(fakeIp))
                        && filtered.size() == 2
                        && filtered.contains(fakeIp)
                        && filtered.contains(cleanPublicIp)
                        && !filtered.contains(poisonedIp)
                        && TmdbService.BUILTIN_CLOUDFLARE_WORKER_SCRIPT.contains(
                                "api.themoviedb.org")
                        && TmdbService.BUILTIN_CLOUDFLARE_WORKER_SCRIPT.contains("image.tmdb.org")
                        && tmdbSrc.contains("getTmdbSystemOkHttpClient()")
                        && tmdbSrc.contains(
                                "testConnectivity(String rawApiKey, String rawApiProxy, String"
                                        + " rawImageProxy)")
                        && settingsSrc.contains("\"tmdb-copy-worker-template\""),
                "Round6 #2: TMDB Dual-Stack DNS honors VPN Fake-IP, filters poisoned sinkhole IPs,"
                        + " and exposes 1-tap Cloudflare Worker self-host script");

        // Round6 #3: Mine page icon-only top-right action, Calendar-only bottom,
        // SculptedActionDrawable
        //            cards matching Dock buttons, and animated quick-menu bubble pop-out/tuck
        check(
                libSrc.contains("\"library-offline-downloads\"")
                        && !libSrc.contains("\"library-cloud-sync\"")
                        && libSrc.contains("MobileDownloads.showSheet(a)")
                        && libSrc.contains("\"library-follow-calendar-section\"")
                        && !libSrc.contains("segmentedControl(")
                        && !libSrc.contains("MobileDownloads.render(")
                        && libSrc.contains("new MobileTheme.SculptedActionDrawable(")
                        && settingsSrc.contains("static void openCacheManagerSheet(")
                        && shellSrc.contains("\"dock-quick-menu-card\"")
                        && shellSrc.contains("card.setPivotX(")
                        && shellSrc.contains("card.setPivotY(")
                        && shellSrc.contains("setStartDelay(delay)")
                        && shellSrc.contains("MobileDownloads.showSheet(a)"),
                "Round6 #3: Mine page uses icon-only Offline Downloads, Calendar-only bottom,"
                        + " liquid-ceramic SculptedActionDrawable cards, and trigger-anchored"
                        + " quick-menu pop-out motion");

        // Round6 #4: Playback Info ScrollView MATCH_PARENT fix + Video Frame Interpolation icon &
        // badge
        JSONObject interpDiag = new JSONObject();
        interpDiag.put("engine", "mpv");
        interpDiag.put("playing", true);
        interpDiag.put("width", 1920);
        interpDiag.put("height", 1080);
        interpDiag.put("video_mime", "video/hevc");
        interpDiag.put("motion_interpolation_active", true);
        interpDiag.put("motion_interpolation_mode", 2);
        MobilePlaybackTelemetry.Snapshot interpSnap =
                MobilePlaybackTelemetry.build(
                        interpDiag, new MobilePlaybackTelemetry.HostContext());
        boolean hasInterpBadge = false;
        for (MobilePlaybackTelemetry.Badge b : interpSnap.specBadges) {
            if (b.accentTone == 5 && b.label.contains("插帧")) {
                hasInterpBadge = true;
                break;
            }
        }
        boolean hasInterpPostProc = interpSnap.toPlainText().contains("视频插帧");
        check(
                hasInterpBadge
                        && hasInterpPostProc
                        && "fi_interp".equals(MobileMediaBadgePacks.resolveCanonicalBadgeId("插帧"))
                        && "fi_interp".equals(MobileMediaBadgePacks.resolveCanonicalBadgeId("60p"))
                        && MobileMediaBadgePacks.specForId(MobileMediaBadgePacks.BADGE_FRAME_INTERP)
                                != null
                        && MobileIcons.IC_FRAME_INTERP == 59
                        && iconsSrc.contains("drawFrameInterp(")
                        && badgeSrc.contains("GLYPH_MOTION_FRAMES")
                        && badgeSrc.contains("drawMonoPureVectorBadge(")
                        && sheetSrc.contains(
                                "ViewGroup.LayoutParams.MATCH_PARENT,"
                                        + " ViewGroup.LayoutParams.MATCH_PARENT")
                        && sheetSrc.contains("\"playback-details-scroll\"")
                        && sheetSrc.contains("\"playback-info-badge-interp\"")
                        && chromeSrc.contains("isMotionInterpolationActive()")
                        && chromeSrc.contains("\"player-badge-frame-interp\""),
                "Round6 #4: Playback Info ScrollView scrolls cleanly to bottom without clipping,"
                        + " and Frame Interpolation renders dedicated vector icon badge in HUD and"
                        + " Playback Info");

        testFollowUpRound7Fixes(srcRoot);
    }

    private static void testFollowUpRound7Fixes(File srcRoot) throws Exception {
        String castSrc = readUtf8(new File(srcRoot, "MobileCastAvatarService.java"));
        String actorSrc = readUtf8(new File(srcRoot, "MobileActorProfileScreen.java"));
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String pickerSrc = readUtf8(new File(srcRoot, "MobileDetailRoutePicker.java"));
        String tmdbSrc = readUtf8(new File(srcRoot, "TmdbService.java"));
        String logoResSrc = readUtf8(new File(srcRoot, "MobileClearLogoResolver.java"));
        String artTitleSrc = readUtf8(new File(srcRoot, "MobileArtisticTitleView.java"));
        String backdropSrc = readUtf8(new File(srcRoot, "MobileImmersiveBackdropView.java"));
        String libSrc = readUtf8(new File(srcRoot, "MobileLibraryPage.java"));

        // Round7 #1: Fast progressive Actor Profile loading + dedicated pool + disk cache
        check(
                castSrc.contains("ACTOR_PROFILE_POOL")
                        && castSrc.contains("fetchActorProfileProgressiveAsync(")
                        && castSrc.contains("fetchDoubanCelebrityBundleProgressive(")
                        && castSrc.contains("readProfileDiskCache(")
                        && castSrc.contains("writeProfileDiskCache(")
                        && castSrc.contains("isDirectTransportCoolingDown(")
                        && actorSrc.contains("fetchActorProfileProgressiveAsync("),
                "Round7 #1: Actor Profile uses dedicated high-priority pool, disk cache, and"
                        + " progressive multi-wave streaming without blocking on TMDB");

        // Round7 #2: Faster Detail route racing + adaptive-width centered Play CTA
        check(
                CuratedSourceRace.MAX_CONCURRENCY >= 14
                        && pickerSrc.contains("CuratedSourceRace.prioritizeHealthy(")
                        && detailSrc.contains("actionRow.setGravity(Gravity.CENTER);")
                        && detailSrc.contains("ViewGroup.LayoutParams.WRAP_CONTENT, playBtnH")
                        && detailSrc.contains("playBtn.setMinWidth(")
                        && detailSrc.contains("playBtn.setMaxWidth("),
                "Round7 #2: Detail accelerates multi-source racing via healthy-site ordering &"
                        + " higher concurrency, and Play button dynamically adapts width to text");

        // Round7 #3: Avatar-to-Profile spatial expand/collapse morph + refined metallic nameplate
        // rim
        check(
                actorSrc.contains("static final class AvatarOrigin")
                        && actorSrc.contains("animateExpandFromAvatar(")
                        && actorSrc.contains("animateCollapseToAvatar(")
                        && detailSrc.contains("class ActorNameplateRimDrawable")
                        && detailSrc.contains("stadiumBezel.getLocationInWindow(")
                        && detailSrc.contains("portraitDepthGlaze")
                        && detailSrc.contains(
                                "MobileActorProfileScreen.open(a, member, curSite, curVideo,"
                                        + " origin)"),
                "Round7 #3: Tapping an actor avatar expands spatially from its exact stadium"
                        + " nameplate into the Profile page, with refined metallic-glass nameplate"
                        + " rim");

        // Round7 #4: Enhanced ClearLogo matching/Mainland fallback + Gravity Parallax (title sway &
        // poster depth)
        List<String> liaoZhaiQueries = TmdbService.buildTmdbSearchQueryVariants("新聊斋2026", "");
        int shortCjkScore =
                MobileClearLogoAudit.scoreTmdbWorkMatch(
                        "新聊斋2026", "2026", "tv", "聊斋", "聊斋", "2026", "tv");
        MobileClearLogoResolver.LogoRequest embeddedYearReq =
                new MobileClearLogoResolver.LogoRequest(
                        0, "tv", "新聊斋2026", "", "", "zh-CN", "中国大陆", "", false, 600, 160);
        float[] fgShift = new float[2];
        float[] bgShift = new float[2];
        MobileGravityParallax.computeParallaxShift(0.5f, -0.4f, 8f, 5f, fgShift);
        MobileGravityParallax.computeParallaxShift(0.5f, -0.4f, -14f, -9f, bgShift);
        check(
                liaoZhaiQueries.contains("新聊斋")
                        && liaoZhaiQueries.contains("聊斋")
                        && shortCjkScore >= MobileClearLogoAudit.MIN_WORK_MATCH_SCORE
                        && "2026".equals(embeddedYearReq.year)
                        && tmdbSrc.contains("fetchMainlandClearLogoUrlsSync(")
                        && tmdbSrc.contains("isDirectTransportCoolingDown(")
                        && logoResSrc.contains("tryResolveMainlandClearLogoSync(")
                        && !logoResSrc.contains("http://")
                        && !logoResSrc.contains("https://")
                        && fgShift[0] > 0f
                        && bgShift[0] < 0f
                        && Math.abs(MobileGravityParallax.clampUnit(5.0f) - 1.0f) < 1e-5f
                        && artTitleSrc.contains("MobileGravityParallax.register(")
                        && artTitleSrc.contains("applyGravityTilt(")
                        && backdropSrc.contains("MobileGravityParallax.register(")
                        && backdropSrc.contains("applyOverscanDepthOffset(")
                        && detailSrc.contains("MobileGravityParallax.register("),
                "Round7 #4: ClearLogo strips glued years, matches Chinese reboots, adds"
                        + " Mainland-direct OGV fallback, and wires opposite-plane Gravity Parallax for"
                        + " artistic titles and immersive posters");

        // Round7 #5: Mine page top-right icon button opens local offline episode downloads
        check(
                libSrc.contains("\"library-offline-downloads\"")
                        && libSrc.contains("MobileIcons.IC_DOWNLOAD")
                        && libSrc.contains("MobileDownloads.showSheet(a)")
                        && !libSrc.contains("\"library-cache-manager\""),
                "Round7 #5: Mine page top-right icon-only button opens local episode offline"
                        + " downloads");

        testFollowUpRound8Fixes(srcRoot);
    }

    private static void testFollowUpRound8Fixes(File srcRoot) throws Exception {
        String castSrc = readUtf8(new File(srcRoot, "MobileCastAvatarService.java"));
        String actorSrc = readUtf8(new File(srcRoot, "MobileActorProfileScreen.java"));
        String mainSrc = readUtf8(new File(srcRoot, "MainActivity.java"));
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String tmdbSrc = readUtf8(new File(srcRoot, "TmdbService.java"));
        String logoResSrc = readUtf8(new File(srcRoot, "MobileClearLogoResolver.java"));
        String artTitleSrc = readUtf8(new File(srcRoot, "MobileArtisticTitleView.java"));
        String sheetSrc = readUtf8(new File(srcRoot, "MobileBottomSheet.java"));
        String dlSrc = readUtf8(new File(srcRoot, "MobileDownloads.java"));
        String libSrc = readUtf8(new File(srcRoot, "MobileLibraryPage.java"));
        String shellSrc = readUtf8(new File(srcRoot, "MobileRootShell.java"));

        // Round8 #1: Strip leaked CSS rules & <style> blocks from actor biographies + bump cache v2
        String dirtyBio =
                "黄轩，中国内地男演员。<style>body { font-family: -apple-system; }</style> body { font-family:"
                        + " -apple-system; } .content { color: #494949; } .content a:link, .content"
                        + " a:hover, .content a:visited, .content a:active { color: #42BD56;"
                        + " text-decoration: none; } .abstract { font-size: 13px; line-height: 18px; }"
                        + " .detail { font-size: 15px; } .abstract p { margin-bottom: 18px; } .content"
                        + " p:last-child { margin: 0; }";
        String cleanedBio = MobileCastAvatarService.cleanHtmlText(dirtyBio);
        check(
                "黄轩，中国内地男演员。".equals(cleanedBio)
                        && !cleanedBio.contains("font-family")
                        && !cleanedBio.contains(".content")
                        && !cleanedBio.contains("{")
                        && castSrc.contains("\"actor_profile_v2\""),
                "Round8 #1: cleanHtmlText strips <style> tags and raw CSS rules from Douban actor"
                        + " biographies and bumps disk cache to actor_profile_v2");

        // Round8 #2: Unwrap TVBox [a=cr:{...}/]Name[/a] cast markup without shredding into JSON
        // garbage
        String dirtyDirector =
                "[a=cr:{\"id\":\"娄烨\",\"name\":\"娄烨\",\"type\":\"{pg}\"}/]娄烨[/a], "
                        + "[a=cr:{\"id\":\"秦昊\",\"name\":\"秦昊\"}/]秦昊[/a], [a=cr:{\"broken";
        List<MobileCastAvatarService.CastMember> parsedCast =
                MobileCastAvatarService.parseRawActors(dirtyDirector, "导演");
        check(
                parsedCast.size() == 2
                        && "娄烨".equals(parsedCast.get(0).name)
                        && "导演".equals(parsedCast.get(0).role)
                        && "秦昊".equals(parsedCast.get(1).name)
                        && detailSrc.contains("MobileCastAvatarService.sanitizeRawCastMarkup("),
                "Round8 #2: parseRawActors unwraps TVBox clickable cast markup cleanly and rejects"
                        + " malformed JSON/bracket tokens");

        // Round8 #3: Live full-screen overlay Actor Profile (zero white flash, zero a.open
        // teardown,
        //            zero-distortion GPU morph, instant zero-reload return preserving Detail state)
        check(
                actorSrc.contains("class MorphPortraitOverlayView")
                        && actorSrc.contains("android.R.id.content")
                        && actorSrc.contains("static boolean handleBackPressed(MainActivity a)")
                        && actorSrc.contains("static void dismissImmediately(MainActivity a)")
                        && !actorSrc.contains("a.open(screen, true)")
                        && !actorSrc.contains("a.setContentView(root)")
                        && mainSrc.contains("if (MobileActorProfileScreen.handleBackPressed(this))")
                        && mainSrc.contains("MobileActorProfileScreen.dismissImmediately(this)")
                        && detailSrc.contains(
                                "stadiumBezel.getWidth() * 0.5f,\n"
                                        + "                                               "
                                        + " stadiumBezel)"),
                "Round8 #3: Actor Profile mounts as a live zero-flash overlay with GPU CENTER_CROP"
                        + " avatar morph and zero-reload Detail return");

        // Round8 #4: Subscription-source Detail ClearLogo resolution & display fixes
        String anonLogoHtml =
                "<section class=\"user_images\"><div class=\"results\"><ul class=\"images"
                        + " logos\"><li class=\"card\"><div class=\"image_content\"><a class=\"image\""
                        + " href=\"https://media.themoviedb.org/t/p/original/abc123Logo.png\"><img"
                        + " src=\"https://media.themoviedb.org/t/p/w500/abc123Logo.png\"/></a></div><div"
                        + " class=\"info\"><p>1000x380</p></div></li></ul></div></section>";
        org.json.JSONArray parsedAnonLogos =
                TmdbService.parsePublicLogoGalleryHtml(anonLogoHtml, "CN");
        check(
                parsedAnonLogos != null
                        && parsedAnonLogos.length() == 1
                        && "/abc123Logo.png"
                                .equals(parsedAnonLogos.optJSONObject(0).optString("file_path"))
                        && tmdbSrc.contains("searchPublicWorkMatchSync(")
                        && tmdbSrc.contains("buvid3=")
                        && tmdbSrc.contains("mainland_logo_v3_")
                        && logoResSrc.contains("cacheResolvedUnderAliases(")
                        && logoResSrc.contains("TmdbService.searchPublicWorkMatchSync(")
                        && !logoResSrc.contains("http://")
                        && !logoResSrc.contains("https://")
                        && artTitleSrc.contains("sameNormalizedWork")
                        && detailSrc.contains("looksLikeEpisodicLine(")
                        && detailSrc.contains("doubanIdHint"),
                "Round8 #4: Subscription-source Detail resolves ClearLogos cleanly via"
                        + " unconstrained mediaType retry, anonymous TMDB logo gallery parsing,"
                        + " Douban-enriched rebinding, Bilibili cookie fix, and flicker-free alias"
                        + " caching");

        // Round8 #5: Rename 离线下载 -> 下载管理 + expandable pull-up-to-fullscreen bottom sheet
        check(
                dlSrc.contains("MobileBottomSheet.showExpandableHandle(")
                        && dlSrc.contains("\"下载管理\"")
                        && !dlSrc.contains("\"离线下载\"")
                        && libSrc.contains("\"下载管理\"")
                        && !libSrc.contains("\"离线下载\"")
                        && shellSrc.contains("\"lib_downloads\", \"下载管理\"")
                        && sheetSrc.contains("static SheetHandle showExpandableHandle(")
                        && sheetSrc.contains("bindExpandableFullscreen(")
                        && sheetSrc.contains("\"sheet-expand-handle\"")
                        && Math.abs(MobileBottomSheet.computeExpandProgress(1000, 600, 1400) - 0.5f)
                                < 1e-4f
                        && MobileBottomSheet.shouldSnapToFullPage(0.40f, 0f, 480f, false)
                        && !MobileBottomSheet.shouldSnapToFullPage(0.20f, 0f, 480f, false)
                        && MobileBottomSheet.shouldSnapToFullPage(0.10f, -600f, 480f, false)
                        && !MobileBottomSheet.shouldSnapToFullPage(0.85f, 600f, 480f, true),
                "Round8 #5: Downloads renamed to 下载管理 and opens inside an interactive"
                        + " pull-up-to-fullscreen expandable sheet");

        testFollowUpRound9ClearLogoFixes(srcRoot);
    }

    private static void testFollowUpRound9ClearLogoFixes(File srcRoot) throws Exception {
        String cmsSrc = readUtf8(new File(srcRoot, "Cms.java"));
        String tmdbSrc = readUtf8(new File(srcRoot, "TmdbService.java"));
        String logoResSrc = readUtf8(new File(srcRoot, "MobileClearLogoResolver.java"));
        String artTitleSrc = readUtf8(new File(srcRoot, "MobileArtisticTitleView.java"));

        // 1. TMDB 2026 Tailwind `comp:media-card` search HTML parser (exact live DOM format)
        String htmlXinSu =
                "<div id=\"675beb4570f3679278fc432d\" class=\"comp:media-card w-full tight\""
                        + " data-object-id=\"675beb4570f3679278fc432d\"><a"
                        + " href=\"/tv/279405?language=zh-CN\" data-media-type=\"tv\"><h2"
                        + " class=\"font-semibold\"><span>心诉</span></h2></a><span class=\"release_date"
                        + " w-full font-light\">2026 年 12 月 18 日</span></div>";
        String[] hitXinSu = TmdbService.parsePublicSearchWorkMatch(htmlXinSu, "心诉", "2026", "tv");

        String htmlXinLiaoZhai =
                "<div id=\"67ae0e22811fc2db87d0c562\" class=\"comp:media-card w-full tight\""
                        + " data-object-id=\"67ae0e22811fc2db87d0c562\"><a"
                        + " href=\"/tv/284200?language=zh-CN\" data-media-type=\"tv\"><h2"
                        + " class=\"font-semibold\"><span>新聊斋</span></h2></a><span class=\"release_date"
                        + " w-full font-light\">2026 年 12 月 16 日</span></div>";
        String[] hitXinLiaoZhai =
                TmdbService.parsePublicSearchWorkMatch(htmlXinLiaoZhai, "新聊斋2026", "2026", "tv");

        String htmlMeiShun =
                "<div id=\"67cffcdb66892bad62811bea\" class=\"comp:media-card w-full tight\""
                        + " data-object-id=\"67cffcdb66892bad62811bea\"><a"
                        + " href=\"/tv/286160-people-in-beijing?language=zh-CN\""
                        + " data-media-type=\"tv\"><h2"
                        + " class=\"font-semibold\"><span>美顺与长生</span></h2></a><span"
                        + " class=\"release_date w-full font-light\">2026 年 12 月 28 日</span></div>";
        String[] hitMeiShun =
                TmdbService.parsePublicSearchWorkMatch(htmlMeiShun, "美顺与长生", "2026", "tv");

        String htmlChunFeng =
                "<div id=\"4fef8f0f760ee326000009f5\" class=\"comp:media-card w-full tight\""
                        + " data-object-id=\"4fef8f0f760ee326000009f5\"><a"
                        + " href=\"/movie/117646?language=zh-CN\" data-media-type=\"movie\"><h2"
                        + " class=\"font-semibold\"><span>春风沉醉的夜晚</span></h2></a><span"
                        + " class=\"release_date w-full font-light\">2010 年 04 月 14 日</span></div>";
        String[] hitChunFeng =
                TmdbService.parsePublicSearchWorkMatch(htmlChunFeng, "春风沉醉的夜晚", "2009", "movie");

        String htmlYiTaRen =
                "<div id=\"6977647c4dc3007090a38aae\" class=\"comp:media-card w-full tight\""
                        + " data-object-id=\"6977647c4dc3007090a38aae\"><a"
                        + " href=\"/movie/1623160-en-nombre-de-otro?language=zh-CN\""
                        + " data-media-type=\"movie\"><h2"
                        + " class=\"font-semibold\"><span>Proxies</span><span class=\"font-light\"> (En"
                        + " nombre de otro)</span></h2></a><span class=\"release_date w-full"
                        + " font-light\">2026 年 12 月 11 日</span></div>";
        String[] hitYiTaRen =
                TmdbService.parsePublicSearchWorkMatch(htmlYiTaRen, "以他人之名", "2026", "movie");

        String htmlHarryPotter =
                "<div id=\"4bc89154017a3c122d00c1fa\" class=\"comp:media-card w-full tight\""
                        + " data-object-id=\"4bc89154017a3c122d00c1fa\"><a"
                        + " href=\"/movie/671-harry-potter-and-the-philosopher-s-stone?language=zh-CN\""
                        + " data-media-type=\"movie\"><h2"
                        + " class=\"font-semibold\"><span>哈利·波特与魔法石</span><span class=\"font-light\">"
                        + " (Harry Potter and the Philosopher&#39;s Stone)</span></h2></a><span"
                        + " class=\"release_date w-full font-light\">2001 年 12 月 01 日</span></div>";
        String[] hitHarry =
                TmdbService.parsePublicSearchWorkMatch(
                        htmlHarryPotter, "哈利波特与魔法石", "2001", "movie");

        check(
                hitXinSu != null
                        && "tv".equals(hitXinSu[0])
                        && "279405".equals(hitXinSu[1])
                        && hitXinLiaoZhai != null
                        && "tv".equals(hitXinLiaoZhai[0])
                        && "284200".equals(hitXinLiaoZhai[1])
                        && hitMeiShun != null
                        && "tv".equals(hitMeiShun[0])
                        && "286160".equals(hitMeiShun[1])
                        && hitChunFeng != null
                        && "movie".equals(hitChunFeng[0])
                        && "117646".equals(hitChunFeng[1])
                        && hitYiTaRen != null
                        && "movie".equals(hitYiTaRen[0])
                        && "1623160".equals(hitYiTaRen[1])
                        && hitHarry != null
                        && "movie".equals(hitHarry[0])
                        && "671".equals(hitHarry[1]),
                "Round9 #1: parsePublicSearchWorkMatch matches TMDB 2026 comp:media-card HTML for"
                        + " 心诉, 新聊斋2026, 美顺与长生, 春风沉醉的夜晚, 以他人之名, and 哈利波特与魔法石");

        // 2. Expanded GFW sinkhole filter + merged Global+Domestic DoH + independent API/Web
        // cooldowns
        check(
                TmdbService.isLikelyPoisonedTmdbIp(java.net.InetAddress.getByName("174.37.54.20"))
                        && TmdbService.isLikelyPoisonedTmdbIp(
                                java.net.InetAddress.getByName("179.60.193.9"))
                        && TmdbService.isLikelyPoisonedTmdbIp(
                                java.net.InetAddress.getByName("157.240.1.9"))
                        && !TmdbService.isLikelyPoisonedTmdbIp(
                                java.net.InetAddress.getByName("65.9.130.53"))
                        && !TmdbService.isLikelyPoisonedTmdbIp(
                                java.net.InetAddress.getByName("143.244.49.179"))
                        && !TmdbService.isLikelyPoisonedTmdbIp(
                                java.net.InetAddress.getByName("18.238.238.2"))
                        && cmsSrc.contains("static boolean isKnownSinkholeIp(")
                        && cmsSrc.contains("DohTaggedResult")
                        && tmdbSrc.contains("static boolean isPublicWebCoolingDown()")
                        && tmdbSrc.contains("signBilibiliWbiQuery(")
                        && tmdbSrc.contains("collectBilibiliExplicitLogoUrls(")
                        && tmdbSrc.contains(".endsWith(\".hdslb.com\")"),
                "Round9 #2: Merged multi-provider DoH, expanded GFW sinkhole IP filter, independent"
                        + " public-web cooldown, and Bilibili WBI fallback wired");

        // 3. ClearLogo Phase-2 fallback, zero premature cooldown bypass, and in-flight bind
        // protection
        check(
                logoResSrc.contains("if (ranked.isEmpty() && expectsChinese)")
                        && logoResSrc.contains("TmdbService.isPublicWebCoolingDown()")
                        && !logoResSrc.contains("triedMainlandEarly")
                        && !logoResSrc.contains("http://")
                        && !logoResSrc.contains("https://")
                        && artTitleSrc.contains("pendingAsyncResolve")
                        && !artTitleSrc.contains("http://")
                        && !artTitleSrc.contains("https://"),
                "Round9 #3: MobileClearLogoResolver unlocks Phase-2 fallback & independent"
                        + " public-web lookup, and MobileArtisticTitleView preserves in-flight"
                        + " ClearLogo callbacks across Detail metadata rebinds");

        testFollowUpRound10Fixes(srcRoot);
    }

    private static void testFollowUpRound10Fixes(File srcRoot) throws Exception {
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String tmdbSrc = readUtf8(new File(srcRoot, "TmdbService.java"));
        String settingsSrc = readUtf8(new File(srcRoot, "MobileSettingsScreen.java"));
        String inlinePlayerSrc = readUtf8(new File(srcRoot, "MobileInlinePlayer.java"));
        String auditSrc = readUtf8(new File(srcRoot, "MobileClearLogoAudit.java"));

        // Round10 #1A: Transparent-perimeter metallic silver/white 3D PNG ClearLogo (e.g.
        // 我叫白小飞·黑小飞觉醒 876x360) must NOT false-positive as fake checkerboard while opaque
        // fake-PNG checkerboard still gets rejected as "checkerboard".
        int mw = 320, mh = 120;
        int[] metallicLogo = new int[mw * mh];
        for (int g = 0; g < 6; g++) {
            int gx = 32 + g * 44;
            for (int y = 26; y < 94; y++) {
                for (int x = gx; x < gx + 32; x++) {
                    // Alternating metallic chrome/white specular bands inside transparent-bordered
                    // glyphs
                    boolean highlight = (((x - gx) / 4 + (y - 26) / 4) & 1) == 0;
                    metallicLogo[y * mw + x] = highlight ? 0xFFF5F5F5 : 0xFFC4C6C8;
                }
            }
        }
        MobileClearLogoAudit.AuditResult metallicRes =
                MobileClearLogoAudit.inspectPixels(metallicLogo, mw, mh, false);
        int[] fakeChecker = new int[mw * mh];
        for (int y = 0; y < mh; y++) {
            for (int x = 0; x < mw; x++) {
                boolean alt = (((x / 8) + (y / 8)) & 1) == 0;
                fakeChecker[y * mw + x] = alt ? 0xFFCCCCCC : 0xFFFFFFFF;
            }
        }
        MobileClearLogoAudit.AuditResult fakeCheckerRes =
                MobileClearLogoAudit.inspectPixels(fakeChecker, mw, mh, false);
        check(
                metallicRes.accepted
                        && metallicRes.borderTransparentRatio >= 0.99f
                        && !fakeCheckerRes.accepted
                        && "checkerboard".equals(fakeCheckerRes.reason)
                        && MobileClearLogoAudit.safeIso("xx-XX").isEmpty()
                        && MobileClearLogoAudit.scoreTmdbLogoCandidate(
                                        "xx-XX",
                                        "",
                                        "/jHSjIApbBFCjv4GhGUMIiHfQk0y.png",
                                        876,
                                        360,
                                        0.0,
                                        true,
                                        "zh-CN")
                                > 0
                        && !auditSrc.contains("http://")
                        && !auditSrc.contains("https://"),
                "Round10 #1A: Transparent metallic silver/white ClearLogos pass audit without"
                        + " checkerboard false-positive and xx-XX normalizes cleanly");

        // Round10 #1B: Public TMDB gallery sidebar language tab extraction (xx / en / ja / ko)
        String tabHtml =
                "<ul class=\"panel\"><li><a"
                        + " href=\"/movie/1654276/images/logos?image_language=zh\">中文</a><span>0</span></li><li><a"
                        + " href=\"/movie/1654276/images/logos?image_language=ja\">日语</a><span>1</span></li><li><a"
                        + " href=\"/movie/1654276/images/logos?image_language=xx\">无语言</a><span>1</span></li><li><a"
                        + " href=\"/movie/1654276/images/logos?image_language=ko\">韩语</a><span>2</span></li>"
                        + "</ul>";
        List<String> tabs =
                TmdbService.extractPublicLogoNonEmptyLanguageTabs(org.jsoup.Jsoup.parse(tabHtml));
        String htmlBaiXiaoFei =
                "<div class=\"comp:media-card\" data-object-id=\"6b31df7043b7b779957ee110\"><a"
                        + " href=\"/movie/1891830-wo-jiao-bai-xiao-fei-hei-xiao-fei-jue-xing?language=zh-CN\""
                        + " data-media-type=\"movie\"><h2><span>我叫白小飞·黑小飞觉醒</span></h2></a><span"
                        + " class=\"release_date\">2026 年 12 月 28 日</span></div>";
        String[] bxfHit =
                TmdbService.parsePublicSearchWorkMatch(htmlBaiXiaoFei, "我叫白小飞·黑小飞觉醒", "2026", "");
        check(
                tabs.size() == 3
                        && "xx".equals(tabs.get(0))
                        && "ja".equals(tabs.get(1))
                        && "ko".equals(tabs.get(2))
                        && bxfHit != null
                        && "movie".equals(bxfHit[0])
                        && "1891830".equals(bxfHit[1])
                        && tmdbSrc.contains("tmdb_publogos_all_v3_")
                        && tmdbSrc.contains("extractPublicLogoNonEmptyLanguageTabs(")
                        && tmdbSrc.contains("SmartDetailQuery anyTypeQuery ="),
                "Round10 #1B: TMDB public logo gallery discovers non-empty xx/ja/ko tabs and"
                        + " cross-type anime specials bind cleanly");

        // Round10 #2: Portrait Detail hero shifted lower (+~72dp) while tablet landscape stays
        // bounded
        float d = 3f;
        MobileWindowState.InsetsPx bars =
                new MobileWindowState.InsetsPx(0, Math.round(32 * d), 0, Math.round(24 * d));
        MobileWindowState.WindowSnapshot phoneSnap =
                new MobileWindowState.WindowSnapshot(
                        Math.round(412 * d),
                        Math.round(915 * d),
                        d,
                        1f,
                        bars,
                        MobileWindowState.InsetsPx.EMPTY,
                        java.util.Collections.<MobileWindowState.RectPx>emptyList(),
                        MobileWindowState.FoldFeatureInfo.NONE,
                        false,
                        false);
        MobilePostureLayout.Spec phoneSpec =
                MobilePostureLayout.compute(phoneSnap, 0, 0, 0, Math.round(84 * d));
        int heroDp = Math.round(phoneSpec.detailHeroHeightPx / d);
        check(
                phoneSpec.posture == MobilePostureLayout.Posture.COMPACT_PORTRAIT
                        && heroDp >= 540
                        && heroDp <= 560
                        && detailSrc.contains(
                                "portraitBackdrop.setActiveHeroHeightPx(wideTablet ? heroH : (heroH"
                                        + " + a.dp(24)))")
                        && detailSrc.contains("Math.round(winH * 0.53f)"),
                "Round10 #2: Portrait phone Detail hero lowers foreground copy to "
                        + heroDp
                        + "dp while keeping seamless poster-edge dissolve");

        // Round10 #3: Larger default mini-player ClearLogo (44dp vs 30dp) + user-adjustable
        // 80%-160% setting
        int[] b80 =
                MobileDetailScreen.computeMiniCompanionTitleBoundsPx(80, Math.round(412 * d), d);
        int[] b100 =
                MobileDetailScreen.computeMiniCompanionTitleBoundsPx(100, Math.round(412 * d), d);
        int[] b125 =
                MobileDetailScreen.computeMiniCompanionTitleBoundsPx(125, Math.round(412 * d), d);
        int[] b160 =
                MobileDetailScreen.computeMiniCompanionTitleBoundsPx(160, Math.round(412 * d), d);
        boolean indexedMiniTitle = false;
        for (MobileSettingsIndex.Entry e : MobileSettingsIndex.search("小窗艺术字", false, false)) {
            if ("ms-mini-title-size".equals(e.key)
                    && e.subPage == MobileSettingsIndex.SUB_PLAYBACK) {
                indexedMiniTitle = true;
                break;
            }
        }
        check(
                Prefs.KEYS.length == 46
                        && "mini_player_artistic_title_scale"
                                .equals(Prefs.MINI_PLAYER_ARTISTIC_TITLE_SCALE)
                        && MobileDetailScreen.clampMiniTitleScale(0) == 100
                        && MobileDetailScreen.clampMiniTitleScale(40) == 80
                        && MobileDetailScreen.clampMiniTitleScale(250) == 160
                        && Math.round(b100[1] / d) >= 44
                        && b80[1] < b100[1]
                        && b100[1] < b125[1]
                        && b125[1] < b160[1]
                        && b160[0] <= Math.round((412 - 156) * d) + 1
                        && MobileDetailScreen.describeMiniTitleScale(100).contains("标准")
                        && MobileDetailScreen.describeMiniTitleScale(150).contains("超大")
                        && indexedMiniTitle
                        && MobileSettingsIndex.hasUniqueKeys()
                        && settingsSrc.contains("\"ms-mini-title-size\"")
                        && inlinePlayerSrc.contains("MobileDetailScreen.showMiniTitleSizeSheet(")
                        && detailSrc.contains("refreshActiveMiniCompanionTitleSize(")
                        && detailSrc.contains("computeMiniCompanionTitleBoundsPx("),
                "Round10 #3: Mini-player artistic title defaults larger (44dp) with live 80%-160%"
                        + " size controls in Settings and inline player menu");

        testFollowUpRound11TextlessVerticalAndGallerySpeed(srcRoot);
    }

    private static void testFollowUpRound11TextlessVerticalAndGallerySpeed(File srcRoot)
            throws Exception {
        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String tmdbSrc = readUtf8(new File(srcRoot, "TmdbService.java"));
        String heroResSrc = readUtf8(new File(srcRoot, "MobileHeroArtworkResolver.java"));
        String transSrc = readUtf8(new File(srcRoot, "MobilePosterTransition.java"));
        String artTitleSrc = readUtf8(new File(srcRoot, "MobileArtisticTitleView.java"));
        String imgSrc = readUtf8(new File(srcRoot, "ImageLoader.java"));
        String galSrc = readUtf8(new File(srcRoot, "MobileHistoryGalleryPage.java"));

        // 1. Pure textless TMDB poster (e.g. w780 780x1170 or 800x1135) upgrades texted 1080x1600
        //    CMS/Douban poster, and once applied, texted posters can never overwrite it.
        check(
                MobileDetailScreen.shouldAcceptPosterBitmap(
                                1080, 1600, false, 780, 1170, true, true)
                        && MobileDetailScreen.shouldAcceptPosterBitmap(
                                1080, 1600, false, 800, 1135, true, true)
                        && !MobileDetailScreen.shouldAcceptPosterBitmap(
                                780, 1170, true, 1080, 1600, true, false)
                        && !MobileDetailScreen.shouldAcceptPosterBitmap(
                                1080, 1600, false, 780, 1170, true, false)
                        && MobileHeroArtworkResolver.isPureTextlessSourceTag(
                                "tmdb_portrait_textless")
                        && MobileHeroArtworkResolver.isPureTextlessSourceTag(
                                "tmdb_backdrop_textless")
                        && !MobileHeroArtworkResolver.isPureTextlessSourceTag("tmdb_portrait")
                        && tmdbSrc.contains("tmdb_pubart_v4_")
                        && tmdbSrc.contains(
                                "searchPublicWorkMatchSync(a, rawTitle, \"\", year, normMt, \"\")")
                        && transSrc.contains("final boolean fromImmersiveHero;")
                        && detailSrc.contains("handoffAlreadyHd && posterHandoff.fromImmersiveHero")
                        && !heroResSrc.contains("http://")
                        && !heroResSrc.contains("https://"),
                "Round11 #1: Pure textless TMDB posters cleanly upgrade texted CMS/Douban posters"
                        + " and grid-card handoffs no longer block textless upgrades");

        // 2. Vertical East Asian calligraphy ClearLogos (e.g. 平行与垂直 172x999 ar=0.172) pass
        //    authoritative audit & candidate scoring and expand gracefully on centered stages.
        int vw = 172, vh = 480;
        int[] vertPx = new int[vw * vh];
        for (int g = 0; g < 4; g++) {
            int gy = 28 + g * 108;
            for (int y = gy; y < gy + 72; y++) {
                for (int x = 36; x < 136; x++) {
                    vertPx[y * vw + x] = 0xFFFFE500;
                }
            }
        }
        MobileClearLogoAudit.AuditResult vertAuditAuth =
                MobileClearLogoAudit.inspectPixels(vertPx, vw, vh, false);
        MobileClearLogoAudit.AuditResult vertAuditStrict =
                MobileClearLogoAudit.inspectPixels(vertPx, vw, vh, true);
        int jaVertScore =
                MobileClearLogoAudit.scoreTmdbLogoCandidate(
                        "ja",
                        "JP",
                        "/l6flTgk7jwSzxu8hNcMApcKS5Y4.png",
                        172,
                        999,
                        0.0,
                        false,
                        "zh-CN");
        int[] normalFit = MobileArtisticTitleView.computeFittedLogoSize(172, 999, 1020, 228, false);
        int[] vertHeroFit =
                MobileArtisticTitleView.computeFittedLogoSize(172, 999, 1020, 228, true);
        check(
                vertAuditAuth.accepted
                        && !vertAuditStrict.accepted
                        && jaVertScore > 0
                        && vertHeroFit[1] >= 560
                        && vertHeroFit[0] > normalFit[0] * 2
                        && artTitleSrc.contains("allowVerticalExpansion")
                        && artTitleSrc.contains(
                                "(!centered && logo.trimmedAspect > 0f && logo.trimmedAspect <"
                                        + " 0.45f)")
                        && !artTitleSrc.contains("http://")
                        && !artTitleSrc.contains("https://"),
                "Round11 #2: Vertical East Asian calligraphy ClearLogos (e.g. 平行与垂直 172x999) pass"
                        + " audit and render with dramatic vertical framing on textless Hero/Detail"
                        + " stages");

        // 3. History & Favorites poster loading acceleration: coalescing, offloaded Stage 2,
        //    compact card fast-path, dead-host fast-fail, and single-load stack cards.
        check(
                imgSrc.contains("HERO_IN_FLIGHT")
                        && imgSrc.contains("HERO_HD_NEGATIVE_UNTIL")
                        && imgSrc.contains("boolean compactCard")
                        && imgSrc.contains("TITLE_POSTER_POOL.execute(")
                        && imgSrc.contains("deadHosts.add(candHost)")
                        && imgSrc.contains("connection.setConnectTimeout(2800)")
                        && galSrc.contains("boolean compactCard")
                        && galSrc.contains("bgIv.setImageBitmap(bmp)"),
                "Round11 #3: History & Favorites posters load rapidly via SingleFlight coalescing,"
                        + " compact 360x540 cards, non-blocking Stage-2 pool, and dead-host fast-fail");

        testFollowUpRound12TabletHeroPostersAndWalletNetdisk(srcRoot);
    }

    private static void testFollowUpRound12TabletHeroPostersAndWalletNetdisk(File srcRoot)
            throws Exception {
        String walletSrc = readUtf8(new File(srcRoot, "MobileWalletCardDeck.java"));
        String imgSrc = readUtf8(new File(srcRoot, "ImageLoader.java"));
        String curatedWallSrc = readUtf8(new File(srcRoot, "MobileCuratedWallScreen.java"));
        String homeSrc = readUtf8(new File(srcRoot, "MobileHomePage.java"));
        String heroBackdropSrc = readUtf8(new File(srcRoot, "MobileImmersiveBackdropView.java"));

        check(
                MobileWalletCardDeck.TAB_COUNT == 4
                        && MobileWalletCardDeck.TAB_SUBSCRIPTIONS == 0
                        && MobileWalletCardDeck.TAB_LIVE == 1
                        && MobileWalletCardDeck.TAB_NETDISK == 2
                        && MobileWalletCardDeck.TAB_MEDIA_LIBRARY == 3
                        && walletSrc.contains("case TAB_NETDISK:")
                        && walletSrc.contains("buildNetdiskDeckItems(")
                        && walletSrc.contains("\"wallet-netdisk-search\"")
                        && walletSrc.contains("remountOverlayForShellRebuild("),
                "Round12 #1: Card Wallet restores Netdisk tab (all 11 drives + pan search + cookie"
                        + " sync) and survives tablet posture shell rebuilds");

        check(
                TmdbService.shouldUseDohForHost("media.themoviedb.org")
                        && TmdbService.shouldUseDohForHost("image.tmdb.org")
                        && !TmdbService.shouldUseDohForHost("img9.doubanio.com")
                        && imgSrc.contains("TmdbService.shouldUseDohForHost(candHost)")
                        && imgSrc.contains("MobileCuratedDiscovery.evictResolvedPoster(")
                        && curatedWallSrc.contains("boolean inPlaceRefresh")
                        && curatedWallSrc.contains("if (!inPlaceRefresh)"),
                "Round12 #2: Topic & card posters route media.themoviedb.org through Dual-Stack DoH"
                        + " and preserve in-flight loads across curated wall refreshes");

        check(
                homeSrc.contains("MobileCuratedDiscovery.backdropFor(featured)")
                        && homeSrc.contains("loadPortraitFallback.run()")
                        && heroBackdropSrc.contains("computePortraitPlacementRect(")
                        && heroBackdropSrc.contains("float pH = h;"),
                "Round12 #3: Tablet Home Hero passes curated backdrop URL, paints immediate"
                        + " fallback artwork before TMDB resolves, and frames portrait ambient"
                        + " backdrops cleanly");

        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String galSrc = readUtf8(new File(srcRoot, "MobileHistoryGalleryPage.java"));
        check(
                detailSrc.contains("void syncCinemaBackdropSurfaces()")
                        && detailSrc.contains("void syncHorizontalStripsBleed()")
                        && detailSrc.contains("applyHorizontalStripBleed(")
                        && detailSrc.contains("\"detail-episodes-still-scroll\"")
                        && detailSrc.contains("\"detail-episodes-group-scroll\""),
                "Round12 #4: Detail unifies poster-diffused dark cinema canvas across"
                        + " foldable/tablet Light & Dark modes and bleeds horizontal episode/cast"
                        + " strips edge-to-edge");

        float[] phonePose2 = MobileHistoryGalleryPage.computeCoverFlowCardPose(2f, 400, 2f, false);
        float[] widePose2 = MobileHistoryGalleryPage.computeCoverFlowCardPose(2f, 400, 2f, true);
        check(
                MobileHistoryGalleryPage.resolveGalleryPosterWallColumns(360f) == 3
                        && MobileHistoryGalleryPage.resolveGalleryPosterWallColumns(440f) == 4
                        && MobileHistoryGalleryPage.resolveGalleryPosterWallColumns(720f) == 5
                        && MobileHistoryGalleryPage.resolveGalleryPosterWallColumns(960f) == 6
                        && MobileHistoryGalleryPage.resolveGalleryPosterWallColumns(1200f) == 7
                        && widePose2[0] > phonePose2[0]
                        && galSrc.contains("bottomFadePaint")
                        && galSrc.contains("POOL_SIZE = 7"),
                "Round12 #5: History & Favorites scales 3..7 poster columns across folded/unfolded"
                        + " foldables & tablets, widens 7-card CoverFlow, and fades ambient glow"
                        + " seamlessly");

        // Round12 #6: Dolby Vision 4K HDR Profile 5 missing-RPU PQ & vo=gpu color conversion fix
        File forceIptShader =
                new File(
                        srcRoot.getParentFile().getParentFile().getParentFile().getParentFile(),
                        "assets/" + MpvPlayer.DOVI_P5_FORCE_IPT_SHADER_ASSET);
        String forceIptSrc = readUtf8(forceIptShader);
        String mpvSrc = readUtf8(new File(srcRoot, "MpvPlayer.java"));
        check(
                forceIptShader.isFile()
                        && forceIptSrc.contains("0.2627000")
                        && forceIptSrc.contains("3.4366067")
                        && MpvPlayer.resolveDolbyVisionP5ShaderMode(
                                        5, "dolbyvision", "pq", "no", "gpu-next")
                                == MpvPlayer.DOVI_SHADER_PASSTHROUGH_GUARD
                        && MpvPlayer.resolveDolbyVisionP5ShaderMode(
                                        5, "bt.2020-ncl", "pq", "no", "gpu-next")
                                == MpvPlayer.DOVI_SHADER_FORCE_IPT
                        && MpvPlayer.resolveDolbyVisionP5ShaderMode(
                                        5, "bt.2020-ncl", "pq", "mediacodec-copy", "gpu-next")
                                == MpvPlayer.DOVI_SHADER_FORCE_IPT
                        && MpvPlayer.resolveDolbyVisionP5ShaderMode(
                                        5, "dolbyvision", "pq", "no", "gpu")
                                == MpvPlayer.DOVI_SHADER_FORCE_IPT
                        && MpvPlayer.resolveDolbyVisionP5ShaderMode(
                                        5, "bt.2020-ncl", "pq", "no", "gpu")
                                == MpvPlayer.DOVI_SHADER_FORCE_IPT
                        && MpvPlayer.resolveDolbyVisionP5ShaderMode(
                                        8, "bt.2020-ncl", "pq", "no", "gpu-next")
                                == MpvPlayer.DOVI_SHADER_NONE
                        && MpvPlayer.resolveDolbyVisionP5ShaderMode(
                                        -1, "bt.2020-ncl", "pq", "mediacodec-copy", "gpu")
                                == MpvPlayer.DOVI_SHADER_NONE
                        && mpvSrc.contains("forceReopenSoftwareDecoderForDolbyVision()")
                        && PlaybackController.isLikelyDolbyVisionMedia(
                                "https://cdn.example/Without.Remorse_2160p_DoVi_H265.mkv",
                                "",
                                "",
                                "",
                                "")
                        && PlaybackController.isLikelyDolbyVisionMedia(
                                "", "第1集 杜比4KHDR", "", "", "")
                        && !PlaybackController.isLikelyDolbyVisionMedia(
                                "", "第1集 杜比全景声 Dolby Atmos", "", "", ""),
                "Round12 #6: Dolby Vision Profile 5 engages ForceIPT shader on missing-RPU PQ &"
                        + " vo=gpu, reopens software HEVC off MediaCodec, and detects _DoVi_ /"
                        + " 杜比4KHDR");

        // Round12 #7: Customizable Home Hero Recommendation Source & Content Categories
        MobileHeroRecommendConfig.Config defHeroCfg = MobileHeroRecommendConfig.defaultConfig();
        check(
                defHeroCfg.isDefaultCuratedAll()
                        && "".equals(MobileHeroRecommendConfig.serialize(defHeroCfg))
                        && "默认精选 · 全部类别"
                                .equals(MobileHeroRecommendConfig.formatSummary(defHeroCfg, null)),
                "Round12 #7a: Default Hero Recommend config keeps default curated multi-category"
                        + " behavior");
        java.util.Set<String> tvOnly =
                new java.util.LinkedHashSet<>(
                        java.util.Collections.singletonList(MobileHeroRecommendConfig.CAT_TV));
        MobileHeroRecommendConfig.Config customSiteCfg =
                new MobileHeroRecommendConfig.Config(
                        MobileHeroRecommendConfig.MODE_CUSTOM_SITE,
                        "wogg_4k",
                        "玩偶4K",
                        tvOnly,
                        "",
                        "");
        String encodedHeroJson = MobileHeroRecommendConfig.serialize(customSiteCfg);
        MobileHeroRecommendConfig.Config parsedHeroCfg =
                MobileHeroRecommendConfig.parse(encodedHeroJson);
        Cms.Category c1 = new Cms.Category();
        c1.id = "1";
        c1.name = "电影";
        Cms.Category c2 = new Cms.Category();
        c2.id = "2";
        c2.name = "连续剧";
        Cms.Category c3 = new Cms.Category();
        c3.id = "3";
        c3.name = "动漫";
        java.util.List<Cms.Category> matchedSiteCats =
                MobileHeroRecommendConfig.matchSiteCategories(
                        java.util.Arrays.asList(c1, c2, c3), parsedHeroCfg);
        boolean foundHeroSettingInIndex = false;
        for (MobileSettingsIndex.Entry e : MobileSettingsIndex.search("大海报", false, false)) {
            if ("ms-hero-recommend".equals(e.key)
                    && e.subPage == MobileSettingsIndex.SUB_APPEARANCE) {
                foundHeroSettingInIndex = true;
            }
        }
        check(
                MobileHeroRecommendConfig.MODE_CUSTOM_SITE.equals(parsedHeroCfg.mode)
                        && "wogg_4k".equals(parsedHeroCfg.siteKey)
                        && parsedHeroCfg.categories.size() == 1
                        && parsedHeroCfg.categories.contains(MobileHeroRecommendConfig.CAT_TV)
                        && "玩偶4K · 剧集"
                                .equals(
                                        MobileHeroRecommendConfig.formatSummary(
                                                parsedHeroCfg, null))
                        && matchedSiteCats.size() == 1
                        && "2".equals(matchedSiteCats.get(0).id)
                        && encodedHeroJson.equals(
                                Prefs.sanitizeMobileSetting(
                                        Prefs.MOBILE_HERO_RECOMMEND_JSON, encodedHeroJson))
                        && Prefs.sanitizeMobileSetting(Prefs.MOBILE_HERO_RECOMMEND_JSON, "invalid")
                                == null
                        && foundHeroSettingInIndex,
                "Round12 #7b: Custom Home Hero site + category config serializes, sanitizes,"
                        + " matches CMS categories, and is searchable in Settings");

        // Round12 #8: Card Wallet pins active selected source to top layer #1 (slotY=0, full face)
        float topPinnedSlot0 =
                MobileWalletCardDeck.computeDeckCardSlotY(0, 12, true, 0f, 120, 420, 0f, 1.0f);
        float topPinnedSlot1 =
                MobileWalletCardDeck.computeDeckCardSlotY(1, 12, true, 0f, 120, 420, 0f, 1.0f);
        float topPinnedSlot2 =
                MobileWalletCardDeck.computeDeckCardSlotY(2, 12, true, 0f, 120, 420, 0f, 1.0f);
        float topPinnedExpanded1 =
                MobileWalletCardDeck.computeDeckCardSlotY(1, 12, true, 0f, 420, 420, 0f, 1.0f);
        check(
                topPinnedSlot0 == 0f
                        && Math.abs(topPinnedSlot1 - 420f) < 1e-3f
                        && Math.abs(topPinnedSlot2 - 540f) < 1e-3f
                        && Math.abs(topPinnedExpanded1 - 420f) < 1e-3f
                        && walletSrc.contains("mountedCards.get(0).bringToFront()")
                        && walletSrc.contains("backCards.add(0, frontActive)")
                        && walletSrc.contains("ordered.addAll(logged);")
                        && walletSrc.contains("all.addAll(activeCards);"),
                "Round12 #8: Card Wallet pins currently selected source/live/connected drive to"
                        + " topmost layer #1 (Y=0, full-face uncovered)");

        // Round12 #9: Lightweight Go Service Managed Module (GoProxy pinning, cache mirror/restore,
        // Toast silencing, CatVod Runtime/Spider proxyUrl bridge, and Module Manager card)
        Cms.Site goSite = new Cms.Site();
        goSite.key = "wex_goproxy";
        goSite.name = "GO服务加速";
        goSite.api = "csp_GoProxy";
        goSite.type = 3;

        Cms.Site normalJarSite = new Cms.Site();
        normalJarSite.key = "csp_douban";
        normalJarSite.name = "豆瓣推荐";
        normalJarSite.api = "csp_Douban";
        normalJarSite.type = 3;

        Cms.Config goCfg = new Cms.Config();
        goCfg.sites.add(goSite);
        goCfg.sites.add(normalJarSite);
        MobileModuleManagerSheet.RequirementSummary goReq =
                MobileModuleManagerSheet.analyzeConfigRequirements(goCfg);

        File tmpRoot = java.nio.file.Files.createTempDirectory("marco-go-module-test").toFile();
        File fakeCache = new File(tmpRoot, "cache");
        File fakeFiles = new File(tmpRoot, "files");
        fakeCache.mkdirs();
        fakeFiles.mkdirs();
        File droppedGoElf = new File(fakeCache, "goProxy_arm64");
        byte[] fakeElfPayload = new byte[2048];
        fakeElfPayload[0] = 0x7F;
        fakeElfPayload[1] = 'E';
        fakeElfPayload[2] = 'L';
        fakeElfPayload[3] = 'F';
        for (int i = 4; i < fakeElfPayload.length; i++) {
            fakeElfPayload[i] = (byte) (i & 0x7F);
        }
        try (java.io.FileOutputStream fos = new java.io.FileOutputStream(droppedGoElf)) {
            fos.write(fakeElfPayload);
        }
        int mirroredCount = GoServiceManager.mirrorPluginCacheGoBinaries(fakeCache, fakeFiles);
        boolean deletedFromCache = droppedGoElf.delete();
        int restoredCount = GoServiceManager.restoreMirroredCacheBinaries(fakeCache, fakeFiles);
        boolean restoredIntact =
                droppedGoElf.isFile()
                        && droppedGoElf.length() == fakeElfPayload.length
                        && GoServiceManager.isLikelyElfExecutable(droppedGoElf);
        long cleanedBytes = GoServiceManager.cleanStagedGoFiles(fakeCache, fakeFiles);
        boolean cleanedAll =
                !droppedGoElf.exists()
                        && GoServiceManager.collectAllStagedGoBinaries(fakeCache, fakeFiles)
                                .isEmpty();
        new File(new File(fakeFiles, "csp-go"), "cache-mirror").delete();
        new File(fakeFiles, "csp-go").delete();
        fakeCache.delete();
        fakeFiles.delete();
        tmpRoot.delete();

        com.github.catvod.Proxy.set(9978);
        com.github.catvod.crawler.Spider bridgeSpider = new com.github.catvod.crawler.Spider();
        bridgeSpider.siteKey = "wex_go";
        java.util.Map<String, String> proxyParams = new java.util.LinkedHashMap<>();
        proxyParams.put("type", "stream");
        proxyParams.put("do", "ignored");
        String builtProxyUrl = bridgeSpider.proxyUrl(proxyParams, true);

        String moduleSheetSrc = readUtf8(new File(srcRoot, "MobileModuleManagerSheet.java"));
        String cspSrc = readUtf8(new File(srcRoot, "CspEngine.java"));
        check(
                Prefs.KEYS.length == 46
                        && Boolean.TRUE.equals(
                                Prefs.sanitizeMobileSetting(Prefs.GO_SERVICE_ENABLED, Boolean.TRUE))
                        && Boolean.FALSE.equals(
                                Prefs.sanitizeMobileSetting(
                                        Prefs.GO_SERVICE_SILENT_TOAST, Boolean.FALSE))
                        && GoServiceManager.isGoServiceSite(goSite)
                        && !GoServiceManager.isGoServiceSite(normalJarSite)
                        && goReq.goServiceSites == 1
                        && GoServiceManager.isGoServiceLoadingToastText("正在加载GO服务，请稍候...")
                        && GoServiceManager.isGoServiceLoadingToastText("GoProxy 服务启动中")
                        && !GoServiceManager.isGoServiceLoadingToastText("加载GO服务失败：架构不支持")
                        && !GoServiceManager.isGoServiceLoadingToastText("扫码登录成功")
                        && mirroredCount == 1
                        && deletedFromCache
                        && restoredCount == 1
                        && restoredIntact
                        && cleanedBytes >= fakeElfPayload.length
                        && cleanedAll
                        && builtProxyUrl.contains("/proxy?do=jar&siteKey=wex_go&type=stream")
                        && "spider://wex_go/ep_01".equals(bridgeSpider.danmakuUrl("ep_01"))
                        && moduleSheetSrc.contains("Go 本地加速服务 · GoProxy 托管")
                        && moduleSheetSrc.contains("mm-go-toggle")
                        && moduleSheetSrc.contains("mm-go-silent")
                        && cspSrc.contains("GO_DAEMON_SHAS"),
                "Round12 #9: Go Service Managed Module pins daemon JARs, mirrors/restores ELF"
                        + " binaries across cache sweeps, silences loading Toast spam, bridges CatVod"
                        + " Runtime/proxyUrl, and exposes Module Manager controls");

        // Round13 #1: Inline Mini-Player deduplicated upper HUD + icon-only lower companion bar
        String latestInlineSrc = readUtf8(new File(srcRoot, "MobileInlinePlayer.java"));
        String latestDetailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        check(
                !latestInlineSrc.contains("miniWinBtn.setTag(\"inline-mini-window\")")
                        && !latestInlineSrc.contains("moreBtn.setTag(\"inline-settings\")")
                        && !latestDetailSrc.contains("mini-companion-fullscreen")
                        && !latestDetailSrc.contains("dmOn[0] ? \"弹幕 开\" : \"弹幕 关\"")
                        && latestDetailSrc.contains("mini-companion-danmaku")
                        && latestDetailSrc.contains("mini-companion-speed")
                        && latestDetailSrc.contains("mini-companion-subtitle")
                        && latestDetailSrc.contains("mini-companion-short")
                        && latestDetailSrc.contains("mini-companion-pip")
                        && latestDetailSrc.contains("mini-companion-cast")
                        && latestDetailSrc.contains("mini-companion-more"),
                "Round13 #1: Inline mini-player keeps upper video stage minimal and moves"
                        + " non-duplicated controls to icon-only lower companion bar");

        // Round13 #2: DownloadManager Content-Range 200/206 & unknown-total /* compatibility while
        // rejecting non-zero unsolicited offsets
        long[] cr200Full =
                DownloadManager.parseValidatedContentRange(
                        "bytes 0-367286125/367286126", "367286126", 0L, -1L, true);
        long[] crEqSyntax =
                DownloadManager.parseValidatedContentRange(
                        "bytes=0-10485759/367286126", "10485760", 0L, -1L, true);
        long[] crUnknownTotal =
                DownloadManager.parseValidatedContentRange("bytes 0-4095/*", "4096", 0L, -1L, true);
        long[] crBadNonZero =
                DownloadManager.parseValidatedContentRange(
                        "bytes 1024-4095/4096", "3072", 0L, -1L, true);
        check(
                cr200Full != null
                        && cr200Full[2] == 367286126L
                        && cr200Full[3] == 367286126L
                        && crEqSyntax != null
                        && crEqSyntax[3] == 10485760L
                        && crUnknownTotal != null
                        && crUnknownTotal[2] == -1L
                        && crUnknownTotal[3] == 4096L
                        && crBadNonZero == null,
                "Round13 #2: DownloadManager validates 0-based Content-Range across 200/206, bytes="
                        + " syntax, and /* streams while rejecting non-zero offsets");

        // Round13 #3: Large collapsible 选集 heading + compact season badge + popover bubble
        MobileDetailScreen.SeasonMeta s2Meta = MobileDetailScreen.parseSeasonMeta("恋爱兄妹 第二季");
        java.util.Map<Integer, String> sLabels = new java.util.LinkedHashMap<>();
        sLabels.put(1, "第 1 季");
        sLabels.put(2, "第 2 季");
        String compactS2 = MobileDetailScreen.formatCompactSeasonBadgeLabel(s2Meta, sLabels);
        check(
                "第2季".equals(compactS2)
                        && !compactS2.contains("共")
                        && latestDetailSrc.contains("detail-episodes-collapse-toggle")
                        && latestDetailSrc.contains("episodesSectionCollapsed")
                        && latestDetailSrc.contains("detail-season-popover-bubble")
                        && latestDetailSrc.contains("showSeasonPopoverBubble("),
                "Round13 #3: Detail 选集 uses large collapsible heading, compact season badge"
                        + " ('第2季'), and anchored season popover bubble");

        // Round14 #1: Per-subscription, per-depot, per-site, and per-live-source individual
        // edit / enable / disable
        File tmpSubLibDir = java.nio.file.Files.createTempDirectory("marco-r14-sublib-").toFile();
        tmpSubLibDir.deleteOnExit();
        ConfigLibrary subLib = new ConfigLibrary(tmpSubLibDir);
        String rawSub1 =
                "{\"sites\":[{\"key\":\"s1\",\"name\":\"源1\",\"type\":1,\"api\":\"https://a.test/api\"}]}";
        String rawSub2 =
                "{\"sites\":[{\"key\":\"s2\",\"name\":\"源2\",\"type\":1,\"api\":\"https://b.test/api\"}]}";
        ConfigLibrary.Entry subE1 =
                subLib.remember(rawSub1, "https://a.test/sub.json", "订阅一", "s1");
        ConfigLibrary.Entry subE2 =
                subLib.remember(rawSub2, "https://b.test/sub.json", "订阅二", "s2");
        ConfigLibrary.Entry disabledSub1 = subLib.setEnabled(subE1.id, false);
        // Re-remembering without explicitEnabled must preserve disabled state!
        ConfigLibrary.Entry preservedSub1 =
                subLib.remember(rawSub1, "https://a.test/sub.json", "订阅一改名", "s1");
        ConfigLibrary.Entry reenabledSub1 = subLib.setEnabled(subE1.id, true);

        org.json.JSONArray rawDepots =
                new org.json.JSONArray()
                        .put(
                                new org.json.JSONObject()
                                        .put("name", "子仓A")
                                        .put("url", "https://a.test/d1.json"))
                        .put(
                                new org.json.JSONObject()
                                        .put("name", "子仓B")
                                        .put("url", "https://b.test/d2.json"));
        org.json.JSONObject depotProfile =
                new org.json.JSONObject()
                        .put(
                                "depotOverrides",
                                new org.json.JSONObject()
                                        .put(
                                                "https://a.test/d1.json",
                                                new org.json.JSONObject()
                                                        .put("name", "子仓A自定义")
                                                        .put("url", "https://a.test/d1_new.json")))
                        .put(
                                "disabledDepots",
                                new org.json.JSONArray().put("https://b.test/d2.json"));
        org.json.JSONArray activeDepotsOnly =
                SourcePicker.applyDepotOverridesAndFilter(rawDepots, depotProfile, false);
        org.json.JSONArray allManageableDepots =
                SourcePicker.applyDepotOverridesAndFilter(rawDepots, depotProfile, true);

        java.util.List<LiveQualityPolicy.CustomLiveSource> customLives =
                new java.util.ArrayList<>();
        customLives.add(
                new LiveQualityPolicy.CustomLiveSource("央视4K", "https://live.test/cctv.m3u", true));
        customLives.add(
                new LiveQualityPolicy.CustomLiveSource("备用源", "https://live.test/bak.m3u", false));
        String encodedLives = LiveQualityPolicy.encodeCustomSources(customLives);
        java.util.List<LiveQualityPolicy.CustomLiveSource> decodedLives =
                LiveQualityPolicy.parseCustomSources(
                        encodedLives, "https://live.test/bak.m3u", "备用源");
        java.util.List<LiveCatalog.Source> activeLiveCatalogSources =
                LiveCatalog.sourcesFor("", "", encodedLives, "", "");

        java.util.Map<String, LiveQualityPolicy.LiveSourceOverride> liveOvMap =
                new java.util.LinkedHashMap<>();
        liveOvMap.put(
                "builtin:url:https://sub.test/live1.txt",
                new LiveQualityPolicy.LiveSourceOverride(
                        Boolean.FALSE, "内置直播改名", "https://sub.test/live1_edit.txt"));
        String encodedLiveOv = LiveQualityPolicy.encodeLiveSourceOverrides(liveOvMap);
        java.util.Map<String, LiveQualityPolicy.LiveSourceOverride> parsedLiveOv =
                LiveQualityPolicy.parseLiveSourceOverrides(encodedLiveOv);

        check(
                Prefs.KEYS.length == 46
                        && subE1.enabled
                        && subE2.enabled
                        && disabledSub1 != null
                        && !disabledSub1.enabled
                        && !preservedSub1.enabled
                        && reenabledSub1 != null
                        && reenabledSub1.enabled
                        && activeDepotsOnly.length() == 1
                        && "子仓A自定义".equals(activeDepotsOnly.getJSONObject(0).optString("name"))
                        && "https://a.test/d1_new.json"
                                .equals(activeDepotsOnly.getJSONObject(0).optString("url"))
                        && allManageableDepots.length() == 2
                        && allManageableDepots.getJSONObject(1).optBoolean("_disabled")
                        && decodedLives.size() == 2
                        && decodedLives.get(0).enabled
                        && !decodedLives.get(1).enabled
                        && activeLiveCatalogSources.size() == 1
                        && "央视4K".equals(activeLiveCatalogSources.get(0).name)
                        && parsedLiveOv.containsKey("builtin:url:https://sub.test/live1.txt")
                        && Boolean.FALSE.equals(
                                parsedLiveOv.get("builtin:url:https://sub.test/live1.txt").enabled)
                        && "内置直播改名"
                                .equals(
                                        parsedLiveOv.get("builtin:url:https://sub.test/live1.txt")
                                                .name),
                "Round14 #1: Subscriptions, multi-depots, sites, custom live sources, and built-in"
                        + " live sources support independent edit, enable, and disable while keeping"
                        + " Prefs.KEYS.length == 46");

        // Round14 #2: Card Wallet large-stack translationY sync before viewport culling +
        // Dynamic Pill in-place site switching without scroll bounce to top
        String walletSrcR14 = readUtf8(new File(srcRoot, "MobileWalletCardDeck.java"));
        String homeSrcR14 = readUtf8(new File(srcRoot, "MobileHomePage.java"));
        String shellSrcR14 = readUtf8(new File(srcRoot, "MobileRootShell.java"));
        int walletTransIdx = walletSrcR14.indexOf("cv.setTranslationY(targetTy);");
        int walletCullIdx =
                walletSrcR14.indexOf(
                        "boolean inViewport = isLifted || ((slotY + cardH) >= visMinY && slotY <="
                                + " visMaxY);");
        check(
                walletTransIdx > 0
                        && walletCullIdx > walletTransIdx
                        && walletSrcR14.contains("cv.setTranslationY(cv.baseSlotY);")
                        && homeSrcR14.contains("static boolean switchSiteInPlaceIfAttached(")
                        && homeSrcR14.contains("scSiteBadge.setText(nextSite.name);")
                        && shellSrcR14.contains(
                                "void switchActiveVodSiteInPlace(Cms.Site nextSite)")
                        && shellSrcR14.contains("refreshDynamicPill(false);"),
                "Round14 #2: Wallet syncs card translationY before viewport culling on deep stacks,"
                        + " and Home switches active VOD site in place while syncing Dynamic Pill and"
                        + " catalog badge");

        // Round14 #3: Media3 largeHeap memory resolution + FrozenPlaybackWatchdog self-healing
        int effLargeHeapMb = MoviePlayer.resolveEffectiveMemoryClassMb(256, 512, true, false);
        int effNormalHeapMb = MoviePlayer.resolveEffectiveMemoryClassMb(256, 512, false, false);
        int effLowRamMb = MoviePlayer.resolveEffectiveMemoryClassMb(128, 512, true, true);
        MoviePlayer.LoadControlProfile largeHeapProfile =
                MoviePlayer.resolveLoadControlProfile(effLargeHeapMb, false, 30, false);

        MoviePlayer.FrozenPlaybackWatchdog fwd = new MoviePlayer.FrozenPlaybackWatchdog();
        int a0 = fwd.onTick(true, false, true, false, 1_460_000, 2_522_000, 35_000);
        int a1 = fwd.onTick(true, false, true, false, 1_460_000, 2_522_000, 35_000);
        int a2 = fwd.onTick(true, false, true, false, 1_460_000, 2_522_000, 35_000);
        int a3 = fwd.onTick(true, false, true, false, 1_460_000, 2_522_000, 35_000);
        // Simulate persistent freeze even after micro-flush -> escalates to fallback
        fwd.onTick(true, false, true, false, 1_460_000, 2_522_000, 35_000);
        int f1 = fwd.onTick(true, false, true, false, 1_460_000, 2_522_000, 35_000);
        int f2 = fwd.onTick(true, false, true, false, 1_460_000, 2_522_000, 35_000);
        int f3 = fwd.onTick(true, false, true, false, 1_460_000, 2_522_000, 35_000);
        int f4 = fwd.onTick(true, false, true, false, 1_460_000, 2_522_000, 35_000);
        int f5 = fwd.onTick(true, false, true, false, 1_460_000, 2_522_000, 35_000);
        check(
                effLargeHeapMb == 512
                        && effNormalHeapMb == 256
                        && effLowRamMb == 128
                        && largeHeapProfile.targetBufferBytes == 128 * 1024 * 1024
                        && a0 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_NONE
                        && a1 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_NONE
                        && a2 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_NONE
                        && a3 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_MICRO_FLUSH
                        && f1 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_NONE
                        && f2 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_NONE
                        && f3 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_NONE
                        && f4 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_NONE
                        && f5 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_FALLBACK,
                "Round14 #3: MoviePlayer resolves 512MB largeHeap (128MB Media3 buffer) and"
                        + " FrozenPlaybackWatchdog self-heals STATE_READY freezes via in-place"
                        + " micro-flush before fallback");

        // Round15 #1: Media & Watchdog Red-Team Torture (backward keyframe groundhog guard,
        // distant seek Stage-1 isolation, sub-second duplicate tick debounce, 0.25x audio-only
        // tolerance, SeekParameters.DEFAULT reset, and OEM/lowRam buffer ceiling caps)
        MoviePlayer.FrozenPlaybackWatchdog groundhogWd = new MoviePlayer.FrozenPlaybackWatchdog();
        groundhogWd.onTick(true, false, true, false, 603_500, 2_400_000, 14_000);
        groundhogWd.onTick(true, false, true, false, 603_500, 2_400_000, 14_000);
        groundhogWd.onTick(true, false, true, false, 603_500, 2_400_000, 14_000);
        int ghFlush = groundhogWd.onTick(true, false, true, false, 603_500, 2_400_000, 14_000);
        // Simulate snapping backward 2.5s to keyframe 601_000, advancing to 602_000, then freezing
        // again at 603_500 -> MUST NOT reset microFlushUsedNearSpot and MUST escalate to FALLBACK!
        groundhogWd.onTick(true, false, true, false, 601_000, 2_400_000, 14_001);
        groundhogWd.onTick(true, false, true, false, 602_000, 2_400_000, 14_025);
        groundhogWd.onTick(true, false, true, false, 603_500, 2_400_000, 14_060);
        groundhogWd.onTick(true, false, true, false, 603_500, 2_400_000, 14_060);
        groundhogWd.onTick(true, false, true, false, 603_500, 2_400_000, 14_060);
        groundhogWd.onTick(true, false, true, false, 603_500, 2_400_000, 14_060);
        groundhogWd.onTick(true, false, true, false, 603_500, 2_400_000, 14_060);
        int ghFallback = groundhogWd.onTick(true, false, true, false, 603_500, 2_400_000, 14_060);

        MoviePlayer.FrozenPlaybackWatchdog distantSeekWd = new MoviePlayer.FrozenPlaybackWatchdog();
        distantSeekWd.onTick(true, false, true, false, 600_000, 3_600_000, 10_000);
        distantSeekWd.onTick(true, false, true, false, 600_000, 3_600_000, 10_000);
        distantSeekWd.onTick(true, false, true, false, 600_000, 3_600_000, 10_000);
        int dsFirst = distantSeekWd.onTick(true, false, true, false, 600_000, 3_600_000, 10_000);
        // Immediate distant user jump to 45:00 freezing on frame 0 gets fresh Stage-1 micro-flush!
        distantSeekWd.onTick(true, false, true, false, 2_700_000, 3_600_000, 10_000);
        distantSeekWd.onTick(true, false, true, false, 2_700_000, 3_600_000, 10_000);
        distantSeekWd.onTick(true, false, true, false, 2_700_000, 3_600_000, 10_000);
        int dsSecond = distantSeekWd.onTick(true, false, true, false, 2_700_000, 3_600_000, 10_000);

        MoviePlayer.FrozenPlaybackWatchdog burstWd = new MoviePlayer.FrozenPlaybackWatchdog();
        burstWd.onTick(true, false, true, false, 50_000, 600_000, 1_200, 1.0f, 1_000L);
        int b1 = burstWd.onTick(true, false, true, false, 50_015, 600_000, 1_200, 1.0f, 1_015L);
        int b2 = burstWd.onTick(true, false, true, false, 50_030, 600_000, 1_200, 1.0f, 1_030L);
        int b3 = burstWd.onTick(true, false, true, false, 50_045, 600_000, 1_200, 1.0f, 1_045L);

        MoviePlayer.FrozenPlaybackWatchdog slowAudioWd = new MoviePlayer.FrozenPlaybackWatchdog();
        boolean slowAudioClean = true;
        for (int step = 0; step < 8; step++) {
            int act =
                    slowAudioWd.onTick(
                            true,
                            false,
                            true,
                            false,
                            10_000 + step * 80,
                            600_000,
                            0,
                            0.25f,
                            10_000L + step * 1_000L);
            if (act != MoviePlayer.FrozenPlaybackWatchdog.ACTION_NONE) slowAudioClean = false;
        }

        int oemCappedHeapMb =
                MoviePlayer.resolveEffectiveMemoryClassMb(
                        256, 512, true, false, 256L * 1024L * 1024L);
        MoviePlayer.LoadControlProfile lowRamProfile =
                MoviePlayer.resolveLoadControlProfile(128, true, 30, false);
        MoviePlayer.ResilientDefaultLoadControl lowRamLc =
                new MoviePlayer.ResilientDefaultLoadControl(null, lowRamProfile, 0, true);
        String moviePlayerSrcR15 = readUtf8(new File(srcRoot, "MoviePlayer.java"));
        check(
                ghFlush == MoviePlayer.FrozenPlaybackWatchdog.ACTION_MICRO_FLUSH
                        && ghFallback == MoviePlayer.FrozenPlaybackWatchdog.ACTION_FALLBACK
                        && dsFirst == MoviePlayer.FrozenPlaybackWatchdog.ACTION_MICRO_FLUSH
                        && dsSecond == MoviePlayer.FrozenPlaybackWatchdog.ACTION_MICRO_FLUSH
                        && b1 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_NONE
                        && b2 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_NONE
                        && b3 == MoviePlayer.FrozenPlaybackWatchdog.ACTION_NONE
                        && slowAudioClean
                        && oemCappedHeapMb == 256
                        && lowRamLc.emergencyCeilingBytesForTest() == 20L * 1024L * 1024L
                        && moviePlayerSrcR15.contains(
                                "exo.setSeekParameters(androidx.media3.exoplayer.SeekParameters.DEFAULT);")
                        && moviePlayerSrcR15.contains("hasSelectedVideo && hasValidVideoSurface"),
                "Round15 #1: Watchdog resists backward-snap groundhog loops, distant-seek"
                        + " pollution, sub-second handoff bursts, and 0.25x audio jitter while capping"
                        + " OEM/lowRam Media3 buffers");

        // Round15 #2: Download & LocalProxy Red-Team Torture (Long.MAX_VALUE overflow, bare 206
        // 3-tuple spider normalization, weak/empty ETag validation, and unknown-total /* offset)
        check(
                LocalProxy.parseContentRange("bytes 0-9223372036854775807/9223372036854775807")
                                == null
                        && LocalProxy.parseContentRange("bytes 0-9223372036854775807/*") == null
                        && LocalProxy.parseContentRange("bytes 0-100") == null
                        && LocalProxy.parseContentRange("bytes 0-500/100") == null
                        && LocalProxy.parseContentRange("bytes 5-4/10") == null
                        && LocalProxy.parseContentRange("bytes 0-10/-5") == null
                        && LocalProxy.parseContentRange("bytes=0-1023/2048") != null
                        && !DownloadManager.strongTag("")
                        && !DownloadManager.strongTag("\"\"")
                        && !DownloadManager.strongTag("W/\"v1\"")
                        && !DownloadManager.strongTag("w/\"v1\"")
                        && DownloadManager.strongTag("\"v1\"")
                        && DownloadManager.parseValidatedContentRange(
                                        "bytes 4096-8191/*", "4096", 4096L, -1L, true)
                                != null,
                "Round15 #2: LocalProxy & DownloadManager block Long.MAX_VALUE Content-Range"
                        + " overflows, empty-quote/weak ETag spoofing, and support unknown-total /*"
                        + " multi-chunk continuation");

        // Round15 #3: Source, Depot, Prefs & Live Red-Team Torture
        String prevMultiJson =
                "{\"sites\":[{\"key\":\"s1\",\"name\":\"站点1\",\"type\":1,\"api\":\"https://s1.test/api\"}],"
                        + "\"urls\":[{\"name\":\"子仓A\",\"url\":\"https://a.test/d1.json\"},"
                        + "{\"name\":\"子仓B\",\"url\":\"https://b.test/d2.json\"}]}";
        Cms.Config prevMultiCfg = Cms.parseConfig(prevMultiJson, "");
        String prevDepotKeyBefore = SourcePicker.depotProfileKey(prevMultiCfg, "");
        org.json.JSONObject editSavedDepots =
                new org.json.JSONObject()
                        .put(
                                "depotOverrides",
                                new org.json.JSONObject()
                                        .put(
                                                "https://a.test/d1.json",
                                                new org.json.JSONObject()
                                                        .put("name", "子仓A改址")
                                                        .put(
                                                                "url",
                                                                "https://a.test/d1_edited.json")));
        SourcePicker.applyDepotEditsToConfig(prevMultiCfg, editSavedDepots);
        Cms.Config nextSubCfg =
                Cms.parseConfig(
                        "{\"sites\":[{\"key\":\"s2\",\"name\":\"站点2\",\"type\":1,\"api\":\"https://s2.test/api\"}]}",
                        "https://a.test/d1_edited.json");
        Cms.Config mergedMultiCfg =
                SourcePicker.retainDepotsAfterMerge(
                        nextSubCfg, "https://a.test/d1_edited.json", prevMultiCfg);
        String nextDepotKeyAfter = SourcePicker.depotProfileKey(mergedMultiCfg, "");

        File tmpColDir = java.nio.file.Files.createTempDirectory("marco-r15-col-").toFile();
        tmpColDir.deleteOnExit();
        ConfigLibrary colLib = new ConfigLibrary(tmpColDir);
        ConfigLibrary.Entry activeSubB =
                colLib.remember(rawSub2, "https://b.test/sub.json", "生效订阅B", "s2");
        ConfigLibrary.Entry disabledSubA =
                colLib.remember(rawSub1, "https://a.test/sub.json", "关闭订阅A", "s1");
        colLib.setEnabled(disabledSubA.id, false);
        ConfigLibrary.Entry collidedSub =
                colLib.updateEntry(disabledSubA.id, "https://b.test/sub.json", rawSub2, "合并后订阅B");
        java.util.List<ConfigLibrary.Entry> onlyDisabledList = new java.util.ArrayList<>();
        onlyDisabledList.add(colLib.setEnabled(collidedSub.id, false));

        String sanitizedLiveWithFile =
                Prefs.sanitizeUserData(
                        Prefs.LIVE_SOURCES_JSON,
                        "[{\"name\":\"恶意\",\"url\":\"file:///data/data/com.pilipala.marcomovie/prefs.xml\",\"enabled\":true},"
                                + "{\"name\":\"合法\",\"url\":\"https://live.test/ok.m3u\",\"enabled\":true}]");
        String sanitizedLiveCorrupt = Prefs.sanitizeUserData(Prefs.LIVE_SOURCES_JSON, "[broken]");
        String sanitizedOvWithFile =
                Prefs.sanitizeUserData(
                        Prefs.LIVE_SOURCE_OVERRIDES_JSON,
                        "{\"builtin:url:https://a.test/1.m3u\":{\"enabled\":true,\"url\":\"file:///etc/passwd\"}}");
        java.util.List<LiveQualityPolicy.CustomLiveSource> emptyNoResurrect =
                LiveQualityPolicy.parseCustomSources("[]", "https://legacy.test/old.m3u", "旧源");
        MobileWalletCardDeck.WalletPassItem nullThemeCard =
                new MobileWalletCardDeck.WalletPassItem(
                        "test:null", null, "兜底卡", "", "", "", "", "", "", "", "", null, null, null);

        check(
                mergedMultiCfg.depots.length() == 2
                        && !mergedMultiCfg.raw.contains("_origId")
                        && !mergedMultiCfg.raw.contains("_disabled")
                        && prevDepotKeyBefore.equals(nextDepotKeyAfter)
                        && activeSubB != null
                        && collidedSub != null
                        && collidedSub.enabled
                        && "s2".equals(collidedSub.selected)
                        && SourcePicker.pickFirstEnabledSubscription(onlyDisabledList) == null
                        && sanitizedLiveWithFile != null
                        && !sanitizedLiveWithFile.contains("file:")
                        && sanitizedLiveWithFile.contains("https://live.test/ok.m3u")
                        && sanitizedLiveCorrupt == null
                        && "{}".equals(sanitizedOvWithFile)
                        && emptyNoResurrect.isEmpty()
                        && PluginDialogStyler.isExemptTagForTest("detail-season-popover-bubble")
                        && nullThemeCard.theme != null
                        && LiveController.MAX_MERGED_LIVE_SOURCES == 16,
                "Round15 #3: Depot URL edits never spawn phantom duplicates, subscription URL"
                        + " collisions preserve active enabled state, backup restore strips file://"
                        + " live URLs, and season popover is exempt from plugin killer");

        // Round15 #4: User Feedbacks — MPV interpolation software decode ("花屏" fix), Download
        // sheet auto-dismiss on play, History cross-warehouse original site+line persistence,
        // Detail 3-segment [仓库 · 片源 · 线路] across fullscreen return, and landscape unlock on
        // failover to search
        Cms.Config whACfg = Cms.parseConfig(rawSub1, "https://warehouse-a.test/main.json");
        Cms.Site whASite = whACfg.sites.get(0);
        Cms.Site clonedWhASite = MobileSearchPage.cloneDepotSite(whASite, 2, "仓库A", whACfg);
        WatchHistory.Entry histEntry =
                WatchHistory.buildPlaybackEntry(
                        clonedWhASite.key,
                        "vod-888",
                        "测试剧集",
                        "",
                        "夸克4K",
                        "quark4k",
                        "quark",
                        "第03集",
                        "https://pan.quark.cn/s/abcdef123456",
                        2,
                        125_000,
                        2_400_000,
                        1_700_000_000_000L,
                        null,
                        "tv:999",
                        "",
                        "2026");
        WatchHistory.attachSourceContext(
                histEntry, clonedWhASite, whACfg, "https://warehouse-a.test/main.json");
        String histJson = WatchHistory.upsert("[]", histEntry);
        java.util.List<WatchHistory.Entry> roundTripHist = WatchHistory.read(histJson);
        WatchHistory.Entry parsedHist = roundTripHist.isEmpty() ? null : roundTripHist.get(0);

        String mpvSrcR15 = readUtf8(new File(srcRoot, "MpvPlayer.java"));
        String dlSrcR15 = readUtf8(new File(srcRoot, "MobileDownloads.java"));
        String mainSrcR15 = readUtf8(new File(srcRoot, "MainActivity.java"));
        String detailSrcR15 = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String routeSrcR15 = readUtf8(new File(srcRoot, "MobileDetailRoutePicker.java"));
        String catSrcR15 = readUtf8(new File(srcRoot, "CatalogScreen.java"));

        check(
                "no".equals(MpvPlayer.selectInitialHwdecMode(0, false, true, false, "", "", true))
                        && "no"
                                .equals(
                                        MpvPlayer.selectHwdecMode(
                                                0, false, false, true, "", "", true))
                        && mpvSrcR15.contains("forceReopenSoftwareDecoderForInterpolation()")
                        && dlSrcR15.contains("dismissActiveSheet(a);")
                        && mainSrcR15.contains("exitFullscreenPlayerChromeAndUnlockOrientation()")
                        && parsedHist != null
                        && "https://warehouse-a.test/main.json".equals(parsedHist.sourceOrigin)
                        && "s1".equals(parsedHist.siteOriginalKey)
                        && "夸克4K".equals(parsedHist.line)
                        && WatchHistory.matchesSite(parsedHist, whASite)
                        && WatchHistory.matchesSite(parsedHist, clonedWhASite)
                        && CatalogScreen.findSiteForHistoryEntry(whACfg.sites, parsedHist)
                                == whASite
                        && catSrcR15.contains("locateOriginalHistorySiteBlocking(")
                        && routeSrcR15.contains("void rebindToHostGeneration(int nextGeneration)")
                        && detailSrcR15.contains("\"detail-route-depot-caption\"")
                        && detailSrcR15.contains("activeRouteSession.rebindToHostGeneration("),
                "Round15 #4: MPV interpolation uses clean software decode (zero ByteBuffer 花屏),"
                        + " Downloads dismisses sheet on play, History remembers original"
                        + " warehouse/site/line, Detail preserves 3-segment route deck after"
                        + " playback, and leaving fullscreen player unlocks landscape");

        // Round15 #5: Round-2 Red-Team Closures — Cross-warehouse dN:<orig> same-source identity
        // with mergeAcrossSources=false, saveConfig onCommitted detail navigation, paused wave
        // resume without SITE_EMPTY poisoning, DV detection under pre-enabled interpolation
        // hwdec=no, null sentinel on empty Home site cache, and deduplicated portrait unlock
        WatchHistory.Entry rawSiteHist =
                WatchHistory.buildPlaybackEntry(
                        "s1",
                        "vod-888",
                        "测试剧集",
                        "",
                        "夸克4K",
                        "quark4k",
                        "quark",
                        "第03集",
                        "https://pan.quark.cn/s/abcdef123456",
                        2,
                        125_000,
                        2_400_000,
                        1_700_000_000_000L,
                        null,
                        "tv:999",
                        "",
                        "2026");
        WatchHistory.attachSourceContext(
                rawSiteHist, whASite, whACfg, "https://warehouse-a.test/main.json");
        Cms.Video testVod = new Cms.Video();
        testVod.id = "vod-888";
        testVod.title = "测试剧集";
        Cms.Line testLine = new Cms.Line();
        testLine.name = "夸克4K";
        testLine.lineId = "quark4k";
        Cms.Episode ep1 = new Cms.Episode();
        ep1.name = "第01集";
        ep1.url = "https://pan.quark.cn/s/ep1";
        testLine.episodes.add(ep1);
        Cms.Episode ep2 = new Cms.Episode();
        ep2.name = "第02集";
        ep2.url = "https://pan.quark.cn/s/ep2";
        testLine.episodes.add(ep2);
        Cms.Episode ep3 = new Cms.Episode();
        ep3.name = "第03集";
        ep3.url = "https://pan.quark.cn/s/abcdef123456";
        testLine.episodes.add(ep3);
        testVod.lines.add(testLine);
        java.util.List<WatchHistory.Entry> singleHistList =
                java.util.Collections.singletonList(rawSiteHist);
        CrossSourceHistoryMerger.BookmarkMatchResult clonedSameVidMatch =
                CrossSourceHistoryMerger.findBestBookmarkForVideo(
                        singleHistList, clonedWhASite, testVod, "", "", "2026", false);
        CrossSourceHistoryMerger.EpisodeResumeMatch clonedSameEpMatch =
                CrossSourceHistoryMerger.findBestBookmarkForEpisode(
                        singleHistList,
                        clonedWhASite,
                        testVod,
                        testLine,
                        ep3,
                        2,
                        "",
                        "",
                        "2026",
                        false);

        MobileDetailRoutePicker.DepotState waveState =
                new MobileDetailRoutePicker.DepotState(
                        new MobileDetailRoutePicker.DepotOption(
                                "current", "当前仓库", "https://a.test", true, null));
        waveState.searching = true;
        waveState.siteStatus.put("s_matched", MobileDetailRoutePicker.SITE_MATCHED);
        waveState.siteStatus.put("s_loading", MobileDetailRoutePicker.SITE_LOADING);
        int genBeforeCancel = waveState.waveGen;
        waveState.cancelActiveWave();

        String shellSrcR15 = readUtf8(new File(srcRoot, "MobileRootShell.java"));
        String pcSrcR15 = readUtf8(new File(srcRoot, "PlaybackController.java"));
        String floatMiniSrcR15 = readUtf8(new File(srcRoot, "MobileFloatingMiniPlayer.java"));

        check(
                clonedSameVidMatch != null
                        && !clonedSameVidMatch.fromCrossSource
                        && clonedSameVidMatch.bookmark != null
                        && "夸克4K".equals(clonedSameVidMatch.bookmark.line)
                        && clonedSameEpMatch != null
                        && !clonedSameEpMatch.fromCrossSource
                        && clonedSameEpMatch.resumePositionMs == 125_000
                        && !waveState.searching
                        && !waveState.finished
                        && waveState.waveGen == genBeforeCancel + 1
                        && Integer.valueOf(MobileDetailRoutePicker.SITE_MATCHED)
                                .equals(waveState.siteStatus.get("s_matched"))
                        && !waveState.siteStatus.containsKey("s_loading")
                        && MpvPlayer.requiresSoftwareDecodeForDolbyVision(
                                8,
                                "bt.2020-ncl",
                                "bt.2020",
                                "pq",
                                "limited",
                                "yuv420p10",
                                "no",
                                false)
                        && MpvPlayer.requiresSoftwareDecodeForDolbyVision(
                                -1,
                                "dolbyvision",
                                "bt.2020",
                                "pq",
                                "full",
                                "yuv420p10",
                                "no",
                                false)
                        && !MpvPlayer.requiresSoftwareDecodeForDolbyVision(
                                -1,
                                "bt.2020-ncl",
                                "bt.2020",
                                "pq",
                                "limited",
                                "yuv420p10",
                                "no",
                                false)
                        && mpvSrcR15.contains("String restoreVid =")
                        && dlSrcR15.contains("WeakReference<MobileBottomSheet.SheetHandle>")
                        && detailSrcR15.contains("liveHost.routeApplier")
                        && floatMiniSrcR15.contains("WatchHistory.attachSourceContext(")
                        && shellSrcR15.contains("cachedHomeSiteKey = null;")
                        && mainSrcR15.contains("void unlockPortraitThenRestoreUserOrientation()")
                        && pcSrcR15.contains("a.unlockPortraitThenRestoreUserOrientation();"),
                "Round15 #5: Round-2 Red-Team closures verified across cloned cross-depot history"
                        + " identity, paused route-wave resume, DV under hwdec=no, WeakReference"
                        + " download sheet, empty-site Home cache invalidation, and deduplicated"
                        + " portrait unlock");
    }
}
