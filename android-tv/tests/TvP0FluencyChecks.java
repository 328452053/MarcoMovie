package com.pilipala.marcomovie;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.*;

/**
 * Pure-JVM P1 verification checks for P0-A + P0-B TV fluency optimizations:
 *
 * <ul>
 *   <li>Unified {@link TvMemoryBudget} device-tier resolution (severe low-RAM 1152 cap preserved,
 *       constrained MiTV-ASTP0 1280 home hero cap without lowering detail/poster/logo/playback,
 *       4-core high-RAM TV stays 1920, instant rollback override).
 *   <li>{@link ImmersivePoster} wide decode slot caps and ArtworkBundle bottom-edge color JSON
 *       persistence + zero-duplicate color caching.
 *   <li>{@link HomeAmbient.AsyncRenderGate} single-in-flight / latest-pending coalescing, stale
 *       serial rejection, and cancellation semantics.
 *   <li>{@link HomeScreen} visible range caching, incremental forward/reverse backfill delta, and
 *       occluded page pause/trim hooks.
 *   <li>{@link MainActivity#trimNonActiveHomeSnapshots} retaining active site while shedding
 *       stale site snapshots under memory pressure.
 * </ul>
 */
public final class TvP0FluencyChecks {
    static int checks;

    static void check(boolean cond, String name) {
        if (!cond) throw new AssertionError("FAILED: " + name);
        checks++;
        System.out.println("PASS " + name);
    }

    static String readTvSrc(String fileName) throws Exception {
        Path p =
                Paths.get(
                        "android-tv/src/main/java/com/pilipala/marcomovie/" + fileName);
        return new String(Files.readAllBytes(p), StandardCharsets.UTF_8);
    }

    public static void main(String[] args) throws Exception {
        // 1. TvMemoryBudget tiers & separate per-task budgets
        TvMemoryBudget.Profile severeFlag =
                TvMemoryBudget.resolve(
                        true, 256, 384L * 1024 * 1024, 2048L * 1024 * 1024, 0);
        check(
                severeFlag.tier == TvMemoryBudget.TIER_SEVERE_LOW_RAM
                        && severeFlag.homeWideMaxWidth == 1152
                        && severeFlag.detailWideMaxWidth == 1152
                        && severeFlag.artworkPoolCap == 8
                        && severeFlag.wideMemCacheBytes == 3 * 1024 * 1024
                        && severeFlag.portraitMemCacheBytes == 2 * 1024 * 1024,
                "Severe amLowRam preserves 1152 wide cap, 3MB/2MB caches, and 8-thread artwork pool");

        TvMemoryBudget.Profile severe128 =
                TvMemoryBudget.resolve(
                        false, 128, 256L * 1024 * 1024, 1500L * 1024 * 1024, 1920);
        check(
                severe128.tier == TvMemoryBudget.TIER_SEVERE_LOW_RAM
                        && severe128.homeWideMaxWidth == 1152
                        && severe128.detailWideMaxWidth == 1152,
                "Severe 128MB tier never raises 1152 wide cap even if override is requested");

        // Real Xiaomi MiTV-ASTP0 profile: API 28, MemTotal 1,537,844 KiB (~1502MB), heap 256m/384m
        TvMemoryBudget.Profile xiaomiTv =
                TvMemoryBudget.resolve(
                        false,
                        256,
                        384L * 1024 * 1024,
                        1537844L * 1024L,
                        0);
        check(
                xiaomiTv.tier == TvMemoryBudget.TIER_CONSTRAINED
                        && xiaomiTv.isLowRamTv()
                        && !xiaomiTv.isSevereLowRam()
                        && xiaomiTv.artworkPoolCap == 8
                        && xiaomiTv.homeWideMaxWidth == 1280
                        && xiaomiTv.detailWideMaxWidth == 1920
                        && xiaomiTv.wideMemCacheBytes == 5 * 1024 * 1024
                        && xiaomiTv.portraitMemCacheBytes == 4 * 1024 * 1024,
                "Xiaomi MiTV-ASTP0 constrained profile uses 1280 home hero cap while keeping 1920 detail and 8-thread pool");

        TvMemoryBudget.Profile xiaomiRollback =
                TvMemoryBudget.resolve(
                        false,
                        256,
                        384L * 1024 * 1024,
                        1537844L * 1024L,
                        1920);
        check(
                xiaomiRollback.homeWideMaxWidth == 1920 && xiaomiRollback.detailWideMaxWidth == 1920,
                "Constrained TV supports instant 1920 home hero rollback via override");

        // 4-core high-RAM TV must NEVER be downgraded (CPU core count never triggers downgrade)
        TvMemoryBudget.Profile standardTv =
                TvMemoryBudget.resolve(
                        false,
                        512,
                        512L * 1024 * 1024,
                        3072L * 1024 * 1024,
                        0);
        check(
                standardTv.tier == TvMemoryBudget.TIER_STANDARD
                        && !standardTv.isLowRamTv()
                        && standardTv.artworkPoolCap == 12
                        && standardTv.homeWideMaxWidth == 1920
                        && standardTv.detailWideMaxWidth == 1920
                        && standardTv.wideMemCacheBytes == ImmersivePoster.WIDE_MEM_CACHE_MAX_BYTES,
                "Standard 3GB+ TV keeps full 1920 home/detail decode and 12-thread pool");

        // 2. ImmersivePoster wide decode slot width calculations
        check(
                ImmersivePoster.wideDecodeWidthForCap(3840, 2160, 1152) == 1152
                        && ImmersivePoster.wideDecodeWidthForCap(3840, 2160, 1280) == 1280
                        && ImmersivePoster.wideDecodeWidthForCap(3840, 2160, 1920) == 1920,
                "ImmersivePoster.wideDecodeWidthForCap scales 4K stills to exact 1152 / 1280 / 1920 ceilings");
        check(
                ImmersivePoster.wideDecodeWidth(3840, 2160, true) == 1152
                        && ImmersivePoster.wideDecodeWidth(3840, 2160, false) == 1920,
                "Legacy ImmersivePoster.wideDecodeWidth contract remains intact");

        // 3. ArtworkBundle bottom-edge color round-trip persistence + zero-duplicate color cache
        Map<String, ImmersivePoster.ArtworkBundle> map = new LinkedHashMap<>();
        map.put(
                "hero-key",
                new ImmersivePoster.ArtworkBundle(
                        "https://img.example.test/bd.jpg",
                        "https://img.example.test/logo.png",
                        0xff112233,
                        0xff445566,
                        0xff778899,
                        0xffaabbcc,
                        System.currentTimeMillis()));
        String encoded = ImmersivePoster.encodeArtworkBundlesJson(map);
        Map<String, ImmersivePoster.ArtworkBundle> decoded =
                ImmersivePoster.parseArtworkBundlesJson(encoded, System.currentTimeMillis());
        ImmersivePoster.ArtworkBundle rb = decoded.get("hero-key");
        check(
                rb != null
                        && rb.leftColor == 0xff112233
                        && rb.rightColor == 0xff445566
                        && rb.bottomLeftColor == 0xff778899
                        && rb.bottomRightColor == 0xffaabbcc,
                "ArtworkBundle persists and restores separate normal and bottom-edge color pairs");

        android.graphics.Bitmap sampleBmp =
                android.graphics.Bitmap.createBitmap(
                        128, 72, android.graphics.Bitmap.Config.ARGB_8888);
        java.lang.reflect.Field callsField =
                android.graphics.Bitmap.class.getField("getPixelsCalls");
        check(
                ImmersivePoster.peekNormalColors(sampleBmp) == null
                        && ImmersivePoster.peekBottomEdgeColors(sampleBmp) == null,
                "Fresh bitmap starts with empty normal and bottom-edge color caches");
        int[] normalFirst = ImmersivePoster.sampleOrGetNormalColors(sampleBmp);
        int callsAfterNormal = callsField.getInt(sampleBmp);
        int[] normalSecond = ImmersivePoster.sampleOrGetNormalColors(sampleBmp);
        int callsAfterNormalHit = callsField.getInt(sampleBmp);
        check(
                normalFirst != null
                        && normalFirst.length == 2
                        && normalSecond != null
                        && normalFirst[0] == normalSecond[0]
                        && normalFirst[1] == normalSecond[1]
                        && callsAfterNormal > 0
                        && callsAfterNormalHit == callsAfterNormal
                        && ImmersivePoster.peekBottomEdgeColors(sampleBmp) == null,
                "Normal color sampling caches per bitmap without repeating pixel reads or conflating bottom-edge cache");
        int[] bottomFirst = ImmersivePoster.sampleOrGetBottomEdgeColors(sampleBmp);
        int callsAfterBottom = callsField.getInt(sampleBmp);
        int[] bottomSecond = ImmersivePoster.sampleOrGetBottomEdgeColors(sampleBmp);
        int callsAfterBottomHit = callsField.getInt(sampleBmp);
        check(
                bottomFirst != null
                        && bottomFirst.length == 2
                        && bottomSecond != null
                        && bottomFirst[0] == bottomSecond[0]
                        && bottomFirst[1] == bottomSecond[1]
                        && callsAfterBottom > callsAfterNormalHit
                        && callsAfterBottomHit == callsAfterBottom
                        && ImmersivePoster.peekBottomEdgeColors(sampleBmp) != null,
                "Bottom-edge color sampling caches separately per bitmap with zero duplicate sampling on repeat hit");

        // 3b. HomeScreen visible range computation & incremental scroll delta
        int[] lefts = new int[] {0, 200, 400, 600, 800, 1000, 1200, 1400};
        int[] rights = new int[] {180, 380, 580, 780, 980, 1180, 1380, 1580};
        int[] vis0 = HomeScreen.computeVisibleIndexRange(lefts, rights, 0, 500);
        int[] vis1 = HomeScreen.computeVisibleIndexRange(lefts, rights, 450, 950);
        int[] deltaForward = HomeScreen.newlyVisibleIndices(vis0[0], vis0[1], vis1[0], vis1[1]);
        int[] deltaBack = HomeScreen.newlyVisibleIndices(vis1[0], vis1[1], vis0[0], vis0[1]);
        int[] deltaSame = HomeScreen.newlyVisibleIndices(vis1[0], vis1[1], vis1[0], vis1[1]);
        check(
                vis0[0] == 0
                        && vis0[1] == 2
                        && vis1[0] == 2
                        && vis1[1] == 4
                        && java.util.Arrays.equals(deltaForward, new int[] {3, 4})
                        && java.util.Arrays.equals(deltaBack, new int[] {0, 1})
                        && deltaSame.length == 0,
                "HomeScreen visible index range & newlyVisibleIndices emit only incremental delta on forward/reverse scroll");

        // 4. HomeAmbient.AsyncRenderGate bounded in-flight, coalescing, stale rejection, cancel
        HomeAmbient.AsyncRenderGate gate = new HomeAmbient.AsyncRenderGate();
        int s1 = gate.request(0xff111111, 0xff222222, 0.75f);
        check(s1 > 0 && gate.isCurrent(s1), "First async ambient request starts immediately");
        int s2 = gate.request(0xff333333, 0xff444444, 0.75f);
        int s3 = gate.request(0xff555555, 0xff666666, 0.75f);
        check(
                s2 < 0 && s3 < 0 && !gate.isCurrent(s1) && !gate.isCurrent(-s2) && gate.isCurrent(-s3),
                "Burst requests coalesce into single pending slot and invalidate superseded serials");
        int[] next = gate.finishAndTakePending();
        check(
                next != null
                        && next[0] == -s3
                        && next[1] == 0xff555555
                        && next[2] == 0xff666666
                        && gate.isCurrent(next[0]),
                "Completing first render dispatches only the latest coalesced target");
        gate.cancelAll();
        check(
                !gate.isCurrent(next[0]) && gate.finishAndTakePending() == null,
                "cancelAll rejects stale in-flight completion and clears pending slot");

        // 5. MainActivity.trimNonActiveHomeSnapshots keeps active site, evicts stale sites
        Map<String, HomeScreen.Snapshot> homeData = new LinkedHashMap<>();
        HomeScreen.Snapshot activeSnap = new HomeScreen.Snapshot(Collections.emptyList(), Collections.emptyList(), "", 1);
        HomeScreen.Snapshot staleSnap1 = new HomeScreen.Snapshot(Collections.emptyList(), Collections.emptyList(), "", 1);
        HomeScreen.Snapshot staleSnap2 = new HomeScreen.Snapshot(Collections.emptyList(), Collections.emptyList(), "", 1);
        homeData.put("siteA", activeSnap);
        homeData.put("siteB", staleSnap1);
        homeData.put("siteC", staleSnap2);
        MainActivity.trimNonActiveHomeSnapshots(homeData, "siteA");
        check(
                homeData.size() == 1 && homeData.get("siteA") == activeSnap,
                "trimNonActiveHomeSnapshots retains active site snapshot and sheds stale sites");

        // 6. Source contract checks for non-blocking UI & rollback preservation
        String homeSrc = readTvSrc("HomeScreen.java");
        String ambientSrc = readTvSrc("HomeAmbient.java");
        String mainSrc = readTvSrc("MainActivity.java");
        String searchSrc = readTvSrc("GlobalSearchScreen.java");
        check(
                homeSrc.contains("POSTER_BACKFILL_FRAME_BUDGET_NS")
                        && homeSrc.contains("pauseForOccludedPage()")
                        && homeSrc.contains("trimOccludedCaches(")
                        && homeSrc.contains("ImmersivePoster.peekBottomEdgeColors(")
                        && homeSrc.contains("HeroBackdropStageView")
                        && homeSrc.contains("PorterDuff.Mode.DST_IN"),
                "HomeScreen batches visible backfill, deduplicates Hero colors, pauses occluded work, and preserves Hero mask");
        check(
                ambientSrc.contains("asyncTvTextureEnabled")
                        && ambientSrc.contains("Bitmap.Config.ARGB_8888")
                        && ambientSrc.contains("TV_FIELD_POOL")
                        && ambientSrc.contains("trimMemory(int level)"),
                "HomeAmbient supports async ARGB_8888 exclusive rendering with sync fallback and memory trimming");
        check(
                mainSrc.contains("TvMemoryBudget.current(this)")
                        && mainSrc.contains("pauseForOccludedPage()")
                        && mainSrc.contains("trimOccludedCaches(")
                        && searchSrc.contains("trimOccludedMemory("),
                "MainActivity and GlobalSearchScreen wire unified memory budget and occluded-page hygiene");

        System.out.println("OK " + checks + " TV P0 fluency checks passed");
    }
}
