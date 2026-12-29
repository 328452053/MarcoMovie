package com.pilipala.marcomovie;

import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Dedicated regression suite verifying all 5 Android Mobile UX & architecture redesign items:
 *
 * <ol>
 *   <li>Favorites collectible postcard styling with 8-bit anti-aliased DST_IN silhouette masking
 *       (zero clipPath jaggedness) and dual morphology (grid + stacked postcard deck).
 *   <li>iOS-aligned Wallet Card Deck finish (pre-cached editorial poster art + sleek brand cards
 *       without EMV chip / bevel clutter), zero touch-down jitter, Material 3 Expressive + WWDC
 *       Fluid Interfaces spring physics, and compact iOS bottom capsule sizing.
 *   <li>Visual modular Settings reorganization with miniature theme/dock/density graphics, 16:9
 *       interactive gesture diagram, live subtitle/danmaku stage, Bento grids, and concise copy.
 *   <li>HarmonyOS/iOS-aligned Dynamic Pill long-press curved arc fan showcase &amp; slide-up quick
 *       switch with rotated bounding-box hit-testing across portrait/foldable/landscape viewports.
 *   <li>HarmonyOS-aligned Detail page &amp; Portrait Mini-Player overhaul: 9-stop seamless
 *       dissolve, borderless synopsis + circular cast avatars, multi-style episode matrix
 *       (still/compact/list), Spatial Glass miniStageHud transport orbs, and Editorial
 *       miniCompanionPanel 4-slot bar.
 * </ol>
 */
public final class MobileFiveUxOverhaulChecks {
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
        test1_FavoritesPostcardAntiAliasingAndMorphology(srcRoot);
        test2_WalletIosFinishFluidPhysicsAndCompactBar(srcRoot);
        test3_SettingsVisualDashboardModules(srcRoot);
        test4_DynamicPillCurvedArcFanShowcase(srcRoot);
        test5_HarmonyDetailAndMiniPlayerRefactor(srcRoot);
        test6_InterpolationFixesAndCircuitBreaker(srcRoot);
        test7_WebLiveInlineHandoffAndCurtain(srcRoot);
        System.out.println(
                "MobileFiveUxOverhaulChecks summary: passed=" + passed + " failed=" + failed);
        if (failed > 0) System.exit(1);
    }

    private static void test1_FavoritesPostcardAntiAliasingAndMorphology(File srcRoot)
            throws Exception {
        // Deterministic collectible style distribution across favorite items
        int s1 = MobileFavoritePostcard.styleForFavoriteKey("siteA", "101", "沙丘2");
        int s1Repeat = MobileFavoritePostcard.styleForFavoriteKey("siteA", "101", "沙丘2");
        Set<Integer> seenStyles = new HashSet<>();
        for (int i = 0; i < 40; i++) {
            seenStyles.add(
                    MobileFavoritePostcard.styleForFavoriteKey(
                            "site" + (i % 5), "id_" + i, "电影" + i));
        }
        check(
                s1 == s1Repeat
                        && s1 >= 0
                        && s1 < MobileFavoritePostcard.STYLE_COUNT
                        && seenStyles.size() == MobileFavoritePostcard.STYLE_COUNT,
                "F1-01: styleForFavoriteKey is deterministic and spans all 4 designer postcard"
                        + " styles");

        // Favorites layout clamping & stacked postcard geometry
        check(
                MobileLibraryPage.clampFavoritesLayout(MobileLibraryPage.FAVORITES_LAYOUT_LIST)
                                == MobileLibraryPage.FAVORITES_LAYOUT_LIST
                        && MobileLibraryPage.clampFavoritesLayout(
                                        MobileLibraryPage.FAVORITES_LAYOUT_STACK)
                                == MobileLibraryPage.FAVORITES_LAYOUT_STACK
                        && MobileLibraryPage.clampFavoritesLayout(99)
                                == MobileLibraryPage.FAVORITES_LAYOUT_LIST
                        && Prefs.KEYS.length == 46
                        && Arrays.asList(Prefs.MOBILE_KEYS).contains(Prefs.LIBRARY_FAVORITES_LAYOUT)
                        && Integer.valueOf(1)
                                .equals(
                                        Prefs.sanitizeMobileSetting(
                                                Prefs.LIBRARY_FAVORITES_LAYOUT, 1))
                        && Integer.valueOf(3)
                                .equals(
                                        Prefs.sanitizeMobileSetting(
                                                Prefs.LIBRARY_FAVORITES_LAYOUT, 3))
                        && Prefs.sanitizeMobileSetting(Prefs.LIBRARY_FAVORITES_LAYOUT, 4) == null,
                "F1-02: Favorites layout preference lives in MOBILE_KEYS with strict range [0..3]");

        float[] above = MobileLibraryPage.computeStackedPostcardPose(0, 5, 2, 220f);
        float[] active = MobileLibraryPage.computeStackedPostcardPose(2, 5, 2, 220f);
        float[] below = MobileLibraryPage.computeStackedPostcardPose(3, 5, 2, 220f);
        check(
                above[0] < active[0]
                        && below[0] > active[0] + 100f
                        && active[1] == 1.0f
                        && active[2] == 0f
                        && active[3] == 1.0f
                        && above[1] < 1.0f
                        && below[1] < 1.0f,
                "F1-03: computeStackedPostcardPose elevates focused postcard and parts cards below"
                        + " cleanly");

        // Anti-aliasing wiring: ZERO canvas.clipPath jaggedness in PostcardCanvasView &
        // IslandPillView
        String postcardSrc = readUtf8(new File(srcRoot, "MobileFavoritePostcard.java"));
        String librarySrc = readUtf8(new File(srcRoot, "MobileLibraryPage.java"));
        check(
                !postcardSrc.contains("canvas.clipPath(")
                        && postcardSrc.contains("PorterDuff.Mode.DST_IN")
                        && postcardSrc.contains("BitmapShader")
                        && postcardSrc.contains("createCollectibleCard(")
                        && librarySrc.contains("MobileFavoritePostcard.createCollectibleCard(")
                        && librarySrc.contains("favorites-postcard-grid")
                        && librarySrc.contains("favorites-postcard-stack"),
                "F1-04: Postcard rendering uses anti-aliased DST_IN masking + BitmapShader (zero"
                        + " clipPath burrs) across list & stack modes");
    }

    private static void test2_WalletIosFinishFluidPhysicsAndCompactBar(File srcRoot)
            throws Exception {
        // Material 3 Expressive spatial spring factory & velocity handoff
        MobileWalletCardDeck.ElasticSpring m3Fast =
                MobileWalletCardDeck.ElasticSpring.materialSpatial(0f, 520f, 0.88f, 0.001f);
        m3Fast.setVelocity(12f);
        m3Fast.target(1.0f);
        int steps = 0;
        while (m3Fast.step(1f / 120f) && steps < 400) {
            steps++;
        }
        check(
                steps > 0
                        && steps < 200
                        && Math.abs(m3Fast.value - 1.0f) < 1e-3f
                        && !m3Fast.isMoving(),
                "F2-01: Material 3 Expressive spatial spring converges smoothly with velocity"
                        + " handoff");

        // Smooth exponential scroll velocity stretch (zero jitter, strictly bounded, NaN-safe)
        float st0 = MobileWalletCardDeck.computeScrollVelocityStretchPx(0f, 1800f, 24f, 1f / 120f);
        float stFast =
                MobileWalletCardDeck.computeScrollVelocityStretchPx(st0, 12000f, 24f, 1f / 60f);
        float stDecel = MobileWalletCardDeck.computeScrollVelocityStretchPx(stFast, 0f, 24f, 0.1f);
        float stNaN =
                MobileWalletCardDeck.computeScrollVelocityStretchPx(
                        Float.NaN, Float.POSITIVE_INFINITY, 24f, Float.NaN);
        check(
                st0 > 0f
                        && stFast > st0
                        && stFast <= 24f
                        && stDecel < stFast
                        && Float.isFinite(stNaN),
                "F2-02: computeScrollVelocityStretchPx filters velocity smoothly without spikes or"
                        + " NaN");

        // Card finish classifier, exposed header scale, and compact bottom bar tokens
        MobileWalletCardDeck.WalletCardArtSpec netdisk =
                MobileWalletCardDeck.netdiskCardTheme("quark");
        MobileWalletCardDeck.WalletCardArtSpec sub =
                MobileWalletCardDeck.assignDeckCardThemes(
                                java.util.Collections.singletonList(
                                        new MobileWalletCardDeck.DeckThemeSeed(
                                                "s1", "https://a.test", "主仓", false, false)))
                        .get("s1");
        float scTight = MobileWalletCardDeck.computeExposedHeaderScale(0.24f);
        float scOpen = MobileWalletCardDeck.computeExposedHeaderScale(1.0f);
        check(
                MobileWalletCardDeck.resolveCardFinishMode(sub)
                                == MobileWalletCardDeck.CARD_FINISH_POSTER
                        && MobileWalletCardDeck.resolveCardFinishMode(netdisk)
                                == MobileWalletCardDeck.CARD_FINISH_BRAND
                        && scTight < scOpen
                        && Math.abs(scOpen - 1.0f) < 1e-4f
                        && MobileWalletCardDeck.resolveCompactBottomBarHeightDp() <= 46
                        && MobileWalletCardDeck.resolveCompactBottomBarWidthDp(390) <= 290,
                "F2-03: Wallet card finish classification, exposed header scale, and compact iOS"
                        + " bottom bar dimensions verified");

        // Static hygiene: zero fake EMV chip, zero topBevelPaint/botBevelPaint bars, zero
        // ACTION_DOWN pressOffset snap
        String walletSrc = readUtf8(new File(srcRoot, "MobileWalletCardDeck.java"));
        check(
                !walletSrc.contains("chipFillPaint")
                        && !walletSrc.contains("topBevelPaint")
                        && !walletSrc.contains("botBevelPaint")
                        && !walletSrc.contains("cv.pressOffset = 1f")
                        && walletSrc.contains("WALLET_ART_CACHE")
                        && walletSrc.contains("drawEditorialStudioPattern(")
                        && walletSrc.contains("armSubtleHighlight"),
                "F2-04: Wallet cards remove EMV bank chip & bevel bars, pre-cache iOS poster"
                        + " artwork, and eliminate touch-down jitter");
    }

    private static void test3_SettingsVisualDashboardModules(File srcRoot) throws Exception {
        String settingsSrc = readUtf8(new File(srcRoot, "MobileSettingsScreen.java"));
        check(
                settingsSrc.contains("ThemePreviewThumbView")
                        && settingsSrc.contains("DockStyleThumbView")
                        && settingsSrc.contains("PosterDensityThumbView")
                        && settingsSrc.contains("GestureZoneDiagramView")
                        && settingsSrc.contains("SubtitleDanmakuPreviewView")
                        && !settingsSrc.contains("settings-visual-bento")
                        && !settingsSrc.contains("\"ms-url-import\"")
                        && !settingsSrc.contains("\"ms-switch-site\"")
                        && !settingsSrc.contains("\"ms-sub-refresh-now\"")
                        && settingsSrc.contains("settings-subtitle-live-stage")
                        && settingsSrc.contains("settings-rating-preview")
                        && settingsSrc.contains("addVisualTileGrid("),
                "F3-01: Settings screen integrates visual theme/dock/density previews, 16:9 gesture"
                        + " diagram, live subtitle/danmaku stage, and removes redundant root bento &"
                        + " duplicate source entries");
        check(
                MobileSettingsScreen.rootOverviewClusters().size() == 4
                        && settingsSrc.contains("int[] engineIds = {0, 1, 2, 3};"),
                "F3-02: Settings preserves intuitive 4-cluster root architecture and exact"
                        + " PLAYER_ENGINE {0,1,2,3} mapping");
    }

    private static void test4_DynamicPillCurvedArcFanShowcase(File srcRoot) throws Exception {
        // Portrait phone arc fan geometry: all 4 non-front cards within viewport bounds & rising
        // upward
        MobileDynamicPill.ArcFanSlot[] phoneSlots =
                MobileDynamicPill.computeArcFanSlots(
                        MobileDynamicPill.SLOT_BRAND,
                        MobileDynamicPill.WIDGET_COUNT,
                        1080f,
                        2400f,
                        540f,
                        2160f,
                        720f,
                        156f,
                        120f,
                        36f);
        boolean phoneValid = phoneSlots.length == MobileDynamicPill.WIDGET_COUNT - 1;
        for (int i = 0; i < phoneSlots.length; i++) {
            MobileDynamicPill.ArcFanSlot s = phoneSlots[i];
            if (s.slotIndex == MobileDynamicPill.SLOT_BRAND) phoneValid = false;
            if (s.centerY < 120f || s.centerY > 2160f) phoneValid = false;
            if (s.centerX - s.cardWidth * 0.45f < 0f || s.centerX + s.cardWidth * 0.45f > 1080f) {
                phoneValid = false;
            }
            if (i > 0 && s.centerY >= phoneSlots[i - 1].centerY) phoneValid = false;
        }
        check(
                phoneValid,
                "F4-01: Portrait phone curved arc fan places all 4 cards rising monotonically"
                        + " inside viewport bounds");

        // Short landscape window falls back cleanly to compact 2-column curved fan without clipping
        // top
        MobileDynamicPill.ArcFanSlot[] landSlots =
                MobileDynamicPill.computeArcFanSlots(
                        MobileDynamicPill.SLOT_RESUME,
                        MobileDynamicPill.WIDGET_COUNT,
                        2200f,
                        920f,
                        1100f,
                        780f,
                        680f,
                        140f,
                        60f,
                        28f);
        boolean landInBounds = landSlots.length == 4;
        for (MobileDynamicPill.ArcFanSlot s : landSlots) {
            if (s.centerY < 60f || s.centerY > 780f) landInBounds = false;
        }
        check(
                landInBounds,
                "F4-02: Short landscape viewport switches cleanly to bounded compact curved fan");

        // Rotated bounding-box hit-testing accurately resolves each fanned slot & rejects outside
        boolean hitOk = true;
        for (int i = 0; i < phoneSlots.length; i++) {
            int hit =
                    MobileDynamicPill.hitTestArcFan(
                            phoneSlots, phoneSlots[i].centerX, phoneSlots[i].centerY, 24f);
            if (hit != i) hitOk = false;
        }
        int missTop = MobileDynamicPill.hitTestArcFan(phoneSlots, 540f, 10f, 24f);
        int missNaN = MobileDynamicPill.hitTestArcFan(phoneSlots, Float.NaN, 1000f, 24f);
        check(
                hitOk && missTop == -1 && missNaN == -1,
                "F4-03: hitTestArcFan accurately identifies each rotated arc slot and rejects"
                        + " out-of-bounds/NaN");

        String pillSrc = readUtf8(new File(srcRoot, "MobileDynamicPill.java"));
        String shellSrc = readUtf8(new File(srcRoot, "MobileRootShell.java"));
        check(
                pillSrc.contains("class ArcFanOverlay")
                        && pillSrc.contains("ARC_FAN_LONG_PRESS_MS")
                        && pillSrc.contains("updateScrubRaw(")
                        && pillSrc.contains("onLongPressReleased(")
                        && shellSrc.contains("dynamicPill.dismissArcFan(true)"),
                "F4-04: Dynamic Pill wires long-press curved arc fan, continuous slide-up"
                        + " scrubbing, and Back dismissal");
    }

    private static void test5_HarmonyDetailAndMiniPlayerRefactor(File srcRoot) throws Exception {
        // Pure-JVM HarmonyOS episode style / column / flow / scroll-veil / cast parsing checks
        check(
                Prefs.KEYS.length == 46
                        && Arrays.asList(Prefs.MOBILE_KEYS).contains(Prefs.DETAIL_EPISODE_STYLE)
                        && Arrays.asList(Prefs.MOBILE_KEYS).contains(Prefs.DETAIL_EPISODE_COLUMNS)
                        && Arrays.asList(Prefs.MOBILE_KEYS).contains(Prefs.DETAIL_EPISODE_FLOW)
                        && Arrays.asList(Prefs.MOBILE_KEYS).contains(Prefs.DETAIL_EPISODE_ROWS)
                        && MobileDetailScreen.resolveEpisodeColumns(
                                        0, MobileDetailScreen.EP_STYLE_COMPACT, 390f)
                                == 4
                        && MobileDetailScreen.resolveEpisodeColumns(
                                        0, MobileDetailScreen.EP_STYLE_COMPACT, 760f)
                                == 6
                        && MobileDetailScreen.resolveEpisodeColumns(
                                        0, MobileDetailScreen.EP_STYLE_LIST, 390f)
                                == 1
                        && MobileDetailScreen.resolveEpisodeColumns(
                                        3, MobileDetailScreen.EP_STYLE_STILL, 390f)
                                == 3
                        && Math.abs(MobileDetailScreen.computeBackdropScrollVeil(0, 270)) < 1e-4f
                        && Math.abs(MobileDetailScreen.computeBackdropScrollVeil(135, 270) - 0.5f)
                                < 1e-4f
                        && Math.abs(MobileDetailScreen.computeBackdropScrollVeil(540, 270) - 1.0f)
                                < 1e-4f,
                "F5-01: HarmonyOS episode style/columns/flow prefs and scroll-veil math verified");

        List<String> actors = MobileDetailScreen.parseCastNames("主演：范伟, 秦昊 / 陈明昊、未知, 范伟, 李庚希");
        check(
                actors.size() == 4
                        && "范伟".equals(actors.get(0))
                        && "秦昊".equals(actors.get(1))
                        && "陈明昊".equals(actors.get(2))
                        && "李庚希".equals(actors.get(3)),
                "F5-02: parseCastNames deduplicates actors, strips labels, and suppresses"
                        + " placeholders");

        String detailSrc = readUtf8(new File(srcRoot, "MobileDetailScreen.java"));
        String inlineSrc = readUtf8(new File(srcRoot, "MobileInlinePlayer.java"));
        String sheetSrc = readUtf8(new File(srcRoot, "InlineDetailSheet.java"));
        check(
                detailSrc.contains("ohos-borderless-synopsis")
                        && detailSrc.contains("detail-cast-avatars-row")
                        && detailSrc.contains("detail-episodes-heading")
                        && detailSrc.contains("episodes-layout-toggle")
                        && detailSrc.contains("detail-episode-layout-panel")
                        && detailSrc.contains("detail-episodes-compact-grid")
                        && detailSrc.contains("detail-episodes-detail-list")
                        && detailSrc.contains("buildHarmonyMiniCompanionHeader(")
                        && detailSrc.contains("detail-mini-control-bar")
                        && sheetSrc.contains("setCompanionHeader(")
                        && inlineSrc.contains("inline-center-orbs")
                        && inlineSrc.contains("inline-seek-back-10")
                        && inlineSrc.contains("inline-seek-fwd-10")
                        && inlineSrc.contains("inline-spec-pill")
                        && inlineSrc.contains("showSpeedQuickPicker("),
                "F5-03: HarmonyOS Detail seamless dissolve, circular cast avatars, 3-style episode"
                        + " matrix, Spatial Glass miniStageHud orbs, and miniCompanionPanel wired");
    }

    private static void test6_InterpolationFixesAndCircuitBreaker(File srcRoot) throws Exception {
        // F6-01: Interpolation forces clean FFmpeg software decode hwdec=no (avoiding both
        // zero-copy mediacodec OES and Android AMediaCodec ByteBuffer stride/P010 corruption)
        check(
                "no".equals(MpvPlayer.selectInitialHwdecMode(0, false, true, false, "", "", true))
                        && "no"
                                .equals(
                                        MpvPlayer.selectHwdecMode(
                                                0, false, false, true, "", "", true))
                        && "no"
                                .equals(
                                        MpvPlayer.selectInitialHwdecMode(
                                                2, false, true, false, "", "", true))
                        && "mediacodec,mediacodec-copy"
                                .equals(
                                        MpvPlayer.selectInitialHwdecMode(
                                                0, false, true, false, "", "", false))
                        && MpvPlayer.isZeroCopyMediaCodecHwdec("mediacodec")
                        && MpvPlayer.isZeroCopyMediaCodecHwdec("mediacodec,mediacodec-copy")
                        && !MpvPlayer.isZeroCopyMediaCodecHwdec("mediacodec-copy")
                        && !MpvPlayer.isZeroCopyMediaCodecHwdec("no"),
                "F6-01: Interpolation enforces hwdec=no (rejects zero-copy mediacodec OES & buggy"
                        + " ByteBuffer mediacodec-copy) and preserves SW/non-interp defaults");

        // F6-02: PlaybackController.isMpvPlannedForVideoOutput accounts for motionInterpolationMode
        JSONObject cleanMedia = new JSONObject();
        JSONObject drmMedia = new JSONObject();
        drmMedia.put("drmScheme", "widevine");
        JSONObject dashMedia = new JSONObject();
        dashMedia.put(PlaybackController.MEDIA_KEY_MPV_INCOMPATIBLE_DASH, true);
        JSONObject mpvFallbackMedia = new JSONObject();
        mpvFallbackMedia.put("_mpvFallback", true);
        check(
                PlaybackController.isMpvPlannedForVideoOutput(
                                PlaybackController.ENGINE_MEDIA3,
                                cleanMedia,
                                "https://cdn.example/ep1.m3u8",
                                true,
                                false,
                                false,
                                1)
                        && PlaybackController.isMpvPlannedForVideoOutput(
                                PlaybackController.ENGINE_MEDIA3,
                                cleanMedia,
                                "https://cdn.example/ep1.m3u8",
                                true,
                                false,
                                false,
                                2)
                        && !PlaybackController.isMpvPlannedForVideoOutput(
                                PlaybackController.ENGINE_MEDIA3,
                                cleanMedia,
                                "https://cdn.example/ep1.m3u8",
                                true,
                                false,
                                false,
                                0)
                        && !PlaybackController.isMpvPlannedForVideoOutput(
                                PlaybackController.ENGINE_MEDIA3,
                                drmMedia,
                                "https://cdn.example/ep1.m3u8",
                                true,
                                false,
                                false,
                                1)
                        && !PlaybackController.isMpvPlannedForVideoOutput(
                                PlaybackController.ENGINE_MEDIA3,
                                dashMedia,
                                "https://cdn.example/ep1.mpd",
                                true,
                                false,
                                false,
                                2)
                        && !PlaybackController.isMpvPlannedForVideoOutput(
                                PlaybackController.ENGINE_MEDIA3,
                                mpvFallbackMedia,
                                "https://cdn.example/ep1.m3u8",
                                true,
                                false,
                                false,
                                1),
                "F6-02: PlaybackController.isMpvPlannedForVideoOutput includes"
                        + " motionInterpolationMode > 0 while honoring hard disqualifiers");

        // F6-03: Dynamic real display refresh Hz (never hardcoded 60Hz on 90/120Hz) + first-frame
        // gate
        check(
                Math.abs(MpvPlayer.resolveTargetDisplayRefreshHz(120f) - 120.0) < 0.01
                        && Math.abs(MpvPlayer.resolveTargetDisplayRefreshHz(90f) - 90.0) < 0.01
                        && Math.abs(MpvPlayer.resolveTargetDisplayRefreshHz(144f) - 144.0) < 0.01
                        && Math.abs(MpvPlayer.resolveTargetDisplayRefreshHz(59.94f) - 59.94) < 0.02
                        && Math.abs(MpvPlayer.resolveTargetDisplayRefreshHz(Float.NaN) - 60.0)
                                < 0.01
                        && Math.abs(MpvPlayer.resolveTargetDisplayRefreshHz(0f) - 60.0) < 0.01
                        && !MpvPlayer.shouldActivateTemporalInterpolation(
                                1, 1.0f, 24.0, false, false, false)
                        && !MpvPlayer.shouldActivateTemporalInterpolation(
                                1, 1.0f, 24.0, true, true, false)
                        && !MpvPlayer.shouldActivateTemporalInterpolation(
                                1, 1.0f, 24.0, true, false, true)
                        && MpvPlayer.shouldActivateTemporalInterpolation(
                                1, 1.0f, 24.0, true, false, false),
                "F6-03: Dynamic refresh rate resolver preserves 90/120/144Hz and runtime activation"
                        + " gates on first rendered frame, copy hwdec, and circuit breaker");

        // F6-04: InterpolationHealthGuard detects runaway fast-forward & intercepts spurious EOF
        MpvPlayer.InterpolationHealthGuard gRunaway = new MpvPlayer.InterpolationHealthGuard();
        gRunaway.resetForNewLoad(1000L, 10.0);
        gRunaway.markInterpolationState(true, 1000L, 10.0);
        boolean normalTick1 =
                gRunaway.evaluateTick(2000L, true, true, false, 11.0, 2400.0, 1.0f, 0.01);
        boolean normalTick2 =
                gRunaway.evaluateTick(3000L, true, true, false, 12.0, 2400.0, 1.0f, 0.01);
        boolean spikeTrip =
                gRunaway.evaluateTick(4000L, true, true, false, 16.5, 2400.0, 1.0f, 0.02);
        double safePos = gRunaway.getSafeFallbackPositionSec(16.5, 2400.0);

        // Sustained 120Hz->60Hz 1.8x fast-forward drift trips after 2 consecutive strikes
        MpvPlayer.InterpolationHealthGuard gDrift = new MpvPlayer.InterpolationHealthGuard();
        gDrift.resetForNewLoad(1000L, 0.0);
        gDrift.markInterpolationState(true, 1000L, 0.0);
        boolean driftS1 = gDrift.evaluateTick(2000L, true, true, false, 1.9, 2400.0, 1.0f, 0.0);
        boolean driftS2 = gDrift.evaluateTick(3000L, true, true, false, 3.8, 2400.0, 1.0f, 0.0);

        // Spurious premature EOF at 45s of 2400s episode must be intercepted (never auto-next)
        MpvPlayer.InterpolationHealthGuard gPrematureEof = new MpvPlayer.InterpolationHealthGuard();
        gPrematureEof.resetForNewLoad(1000L, 0.0);
        gPrematureEof.markInterpolationState(true, 1500L, 45.0);
        boolean blockedPremature =
                gPrematureEof.shouldInterceptSpuriousEof(5000L, true, 45.0, 2400.0, 1.0f);

        // Runaway rapid EOF reaching 2400s in 4 seconds wall clock must also be intercepted
        MpvPlayer.InterpolationHealthGuard gRapidEof = new MpvPlayer.InterpolationHealthGuard();
        gRapidEof.resetForNewLoad(1000L, 0.0);
        gRapidEof.markInterpolationState(true, 1200L, 0.0);
        boolean blockedRapid =
                gRapidEof.shouldInterceptSpuriousEof(5000L, true, 2400.0, 2400.0, 1.0f);

        // Legitimate EOF near the real end of a 60s episode after 58s elapsed MUST pass through
        MpvPlayer.InterpolationHealthGuard gLegitEof = new MpvPlayer.InterpolationHealthGuard();
        gLegitEof.resetForNewLoad(1000L, 0.0);
        gLegitEof.markInterpolationState(true, 2000L, 1.0);
        boolean allowedLegit =
                !gLegitEof.shouldInterceptSpuriousEof(61_000L, true, 59.5, 60.0, 1.0f);

        check(
                !normalTick1
                        && !normalTick2
                        && spikeTrip
                        && gRunaway.isCircuitBroken()
                        && "RUNAWAY_FAST_FORWARD".equals(gRunaway.getTripReason())
                        && safePos >= 11.5
                        && safePos <= 12.5
                        && !driftS1
                        && driftS2
                        && "SUSTAINED_FAST_FORWARD".equals(gDrift.getTripReason())
                        && blockedPremature
                        && "PREMATURE_EOF".equals(gPrematureEof.getTripReason())
                        && blockedRapid
                        && "RAPID_RUNAWAY_EOF".equals(gRapidEof.getTripReason())
                        && allowedLegit,
                "F6-04: InterpolationHealthGuard trips on runaway fast-forward / sustained drift"
                        + " and blocks spurious premature or rapid EOF without blocking real"
                        + " completion");

        // F6-05: Source wiring confirms no hardcoded 60Hz override and first-frame deferred sync
        String mpvSrc = readUtf8(new File(srcRoot, "MpvPlayer.java"));
        String ctrlSrc = readUtf8(new File(srcRoot, "PlaybackController.java"));
        String inlineSrc = readUtf8(new File(srcRoot, "MobileInlinePlayer.java"));
        check(
                !mpvSrc.contains("MPVLib.setOptionString(\"override-display-fps\", \"60\")")
                        && !mpvSrc.contains(
                                "MPVLib.setPropertyDouble(\"override-display-fps\", 60.0)")
                        && mpvSrc.contains("MPVLib.setOptionString(\"video-sync\", \"audio\")")
                        && mpvSrc.contains("resolveTargetDisplayRefreshHz(")
                        && mpvSrc.contains("surfaceFirstFrameReady = true;")
                        && mpvSrc.contains("tripInterpolationCircuitBreaker(")
                        && ctrlSrc.contains("initialMotionInterp")
                        && ctrlSrc.contains("swapMotionInterp")
                        && inlineSrc.contains("initialInterpNeedsMpv"),
                "F6-05: MpvPlayer, PlaybackController, and MobileInlinePlayer remove hardcoded 60Hz"
                        + " startup sync and wire dynamic refresh + first-frame gate + circuit"
                        + " breaker");
    }

    private static void test7_WebLiveInlineHandoffAndCurtain(File srcRoot) throws Exception {
        // F7-01: Sub-resource blocker strips images/fonts/trackers while preserving video & scripts
        List<String> noAds = Collections.emptyList();
        String pageUrl = "https://tv.official.example/live/cctv1.html";
        check(
                MobileWebLivePlayer.shouldBlockNonEssentialSubResource(
                                "https://static.example/fonts/pingfang.woff2",
                                pageUrl,
                                false,
                                noAds)
                        && MobileWebLivePlayer.shouldBlockNonEssentialSubResource(
                                "https://img.example/banner/hero.jpg?w=1200", pageUrl, false, noAds)
                        && MobileWebLivePlayer.shouldBlockNonEssentialSubResource(
                                "https://beacon.tracker.example/stat.js?abc", pageUrl, false, noAds)
                        && MobileWebLivePlayer.shouldBlockNonEssentialSubResource(
                                "https://sensorsdata.example/g/collect?v=2", pageUrl, false, noAds)
                        && !MobileWebLivePlayer.shouldBlockNonEssentialSubResource(
                                pageUrl, pageUrl, true, noAds)
                        && !MobileWebLivePlayer.shouldBlockNonEssentialSubResource(
                                "https://cdn.example/player/hls.min.js", pageUrl, false, noAds)
                        && !MobileWebLivePlayer.shouldBlockNonEssentialSubResource(
                                "https://live-cdn.example/stream/index.m3u8?token=1",
                                pageUrl,
                                false,
                                noAds)
                        && !MobileWebLivePlayer.shouldBlockNonEssentialSubResource(
                                "https://live-cdn.example/hls/segment_0042.png",
                                pageUrl,
                                false,
                                noAds)
                        && !MobileWebLivePlayer.shouldBlockNonEssentialSubResource(
                                "https://auth.example/api/captcha.png", pageUrl, false, noAds)
                        && !MobileWebLivePlayer.shouldBlockNonEssentialSubResource(
                                "blob:https://tv.official.example/1234", pageUrl, false, noAds),
                "F7-01: shouldBlockNonEssentialSubResource blocks fonts, non-media images, and"
                        + " trackers while preserving main frame, JS, HLS/MSE, disguised segments, and"
                        + " captcha");

        // F7-02: Early DOM hide script & upgraded Cinema Video Isolation JS
        String earlyHideJs = MobileWebLivePlayer.buildEarlyHideNonVideoDomJs();
        String isoJs = MobileWebLivePlayer.buildCinemaVideoIsolationJs(true, false);
        check(
                earlyHideJs.contains("__mm_weblive_early_hide")
                        && earlyHideJs.contains("opacity:0!important")
                        && earlyHideJs.contains("background:#000!important")
                        && isoJs.contains("__mm_primary_live")
                        && isoJs.contains("object-fit:contain!important")
                        && isoJs.contains("MutationObserver")
                        && isoJs.contains("requestVideoFrameCallback"),
                "F7-02: Early hide CSS and MutationObserver/requestVideoFrameCallback cinema"
                        + " isolation scripts verified");

        // F7-03: Inline WebView preview + same-WebView handoff + opaque black curtain wiring
        String webLiveSrc = readUtf8(new File(srcRoot, "MobileWebLivePlayer.java"));
        String livePageSrc = readUtf8(new File(srcRoot, "MobileLivePage.java"));
        check(
                webLiveSrc.contains("web-live-black-curtain")
                        && webLiveSrc.contains("fadeOutBlackCurtain(blackCurtain)")
                        && webLiveSrc.contains("ws.setBlockNetworkImage(true);")
                        && webLiveSrc.contains("public void onPageStarted(")
                        && webLiveSrc.contains("injectEarlyHideJs();")
                        && webLiveSrc.contains("static final class InlinePreview")
                        && webLiveSrc.contains("detachForFullscreenHandoff()")
                        && webLiveSrc.contains("consumePendingFullscreenHandoff(pageUrl)")
                        && webLiveSrc.contains("consumePendingReturnHandoff(pageUrl)")
                        && livePageSrc.contains("inlineWebPreview[0] = preview;")
                        && livePageSrc.contains("activeWeb.detachForFullscreenHandoff()")
                        && livePageSrc.contains(
                                "MobileWebLivePlayer.setPendingFullscreenHandoff(handoff)"),
                "F7-03: MobileLivePage plays web live sources inline via InlinePreview, hands off"
                        + " the same WebView to fullscreen with zero reload, and hides loading behind"
                        + " opaque black curtain until first video frame");
    }
}
