package com.pilipala.marcomovie;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.List;

/**
 * Round 16 behavioral regression checks targeting Codex device-37a4f903 findings:
 * 1. Continuous wide horizontal scroll (post-Run-1) & end-of-crossfade 3-frame 60fps burst caused
 *    by cubic-decelerate hitting val>=0.999f 2-3 VSYNCs early + non-idempotent setProgress().
 * 2. Early non-VSYNC recordSubmission allowing HomeAmbient to fire 16.7ms after Hero upload, and
 *    odd-frame (Frame 27 = 450ms) HomeAmbient terminal draw.
 * 3. Short horizontal scroll P99 slow frames: UI-thread eMMC stat() in TvClearLogoResolver,
 *    offscreen Hero text-block DisplayList/ShadowLayer work while scrolled to shelves, Hero+Logo
 *    and Hero+Backfill same-frame upload collisions, and CalligraphyTitleView layout/shader cache.
 */
public final class TvRound16Checks {
    private static int passed = 0;

    private static void check(boolean cond, String label) {
        if (!cond) {
            throw new AssertionError("FAIL: " + label);
        }
        passed++;
        System.out.println("PASS: " + label);
    }

    public static void main(String[] args) throws Exception {
        testCrossfadeAndAmbientEndToEndZero16msInterleaving();
        testDecelerateEarlyTerminalGuard();
        testOffscreenHeroTextBlockPolicy();
        testHeroUploadStaggeringAndLogoDiskStatGuard();
        testProductionSourceWiring();
        System.out.println("ALL ROUND 16 CHECKS PASSED (" + passed + " checks)");
    }

    private static void testCrossfadeAndAmbientEndToEndZero16msInterleaving() {
        HomeAmbient.TvBackdropFramePacer pacer = new HomeAmbient.TvBackdropFramePacer();
        List<Long> gpuSubmitFrames = new ArrayList<>();

        // Simulate B-row-2 f047: Hero UI callback runs 11ms before VSYNC 0 (t=-11ms),
        // then HeroCrossfadeDrawable.draw() runs at VSYNC 0 (t=0ms) and records true VSYNC draw!
        pacer.recordSubmission(-11L);
        pacer.recordSubmission(0L);
        gpuSubmitFrames.add(0L);

        // Simulate HomeAmbient async bitmap arriving at t=17ms (VSYNC 1, 28ms after post, 17ms after draw)
        check(
                !pacer.tryAcquire(17L, false),
                "True-VSYNC draw timestamp blocks HomeAmbient from firing 16.7ms after Hero upload");

        boolean heroFinished = false;
        boolean ambientDone = false;
        int ambientWaitTicks = 0;
        int heroDraws = 1; // frame 0
        int ambientDraws = 0;

        for (int frame = 1; frame <= 30; frame++) {
            long vsyncMs = Math.round(frame * (1000.0 / 60.0));
            float heroFrac = Math.min(1f, vsyncMs / (float) HomeScreen.HERO_CROSSFADE_DURATION_MS);
            float inv = 1f - heroFrac;
            float heroVal = 1f - inv * inv * inv; // cubic decelerate

            boolean heroDrew = false;
            boolean ambientDrew = false;

            if (vsyncMs <= 380L
                    && HomeScreen.shouldAdvanceHeroCrossfadeFrame(
                            pacer, vsyncMs, heroVal, heroFrac, heroFinished)) {
                heroDrew = true;
                heroDraws++;
                float applied = heroFrac >= 0.999f ? 1f : heroVal;
                if (applied >= 0.999f) {
                    heroFinished = true;
                }
            }

            long ambientTickMs = vsyncMs + 1L;
            if (!ambientDone && vsyncMs >= 17L) {
                float morphProgress = Math.min(1f, (vsyncMs - 17L) / (HomeAmbient.MORPH_SECONDS * 1000f));
                if (morphProgress < 1f) {
                    ambientWaitTicks = 0;
                    if ((pacer.canCoalesce(ambientTickMs) || (frame % 2 == 0))
                            && pacer.tryAcquire(ambientTickMs, false)) {
                        ambientDrew = true;
                        ambientDraws++;
                    }
                } else {
                    if (HomeAmbient.shouldDeferTerminalAmbientDraw(
                            pacer, ambientTickMs, ambientWaitTicks)) {
                        ambientWaitTicks++;
                    } else {
                        ambientWaitTicks = 0;
                        pacer.recordSubmission(ambientTickMs);
                        ambientDrew = true;
                        ambientDraws++;
                        ambientDone = true;
                    }
                }
            }

            if (heroDrew || ambientDrew) {
                long prevMs = gpuSubmitFrames.get(gpuSubmitFrames.size() - 1);
                check(
                        vsyncMs - prevMs >= 30L,
                        "Zero <30ms GPU submit interleaving at frame "
                                + frame
                                + " (t="
                                + vsyncMs
                                + "ms, dt="
                                + (vsyncMs - prevMs)
                                + "ms)");
                gpuSubmitFrames.add(vsyncMs);
            }
        }

        check(
                heroFinished && ambientDone && heroDraws >= 10 && ambientDraws >= 12,
                "Full Hero ("
                        + heroDraws
                        + " draws) + HomeAmbient ("
                        + ambientDraws
                        + " draws) complete cleanly with zero <30ms bursts");
    }

    private static void testDecelerateEarlyTerminalGuard() {
        HomeAmbient.TvBackdropFramePacer pacer = new HomeAmbient.TvBackdropFramePacer();
        pacer.recordSubmission(333L);

        // Decelerate hits val=0.9998 at t=350ms (frac=0.972) only 17ms after t=333ms:
        // must NOT bypass 30ms pacer when crossfade is still unfinished!
        check(
                !HomeScreen.shouldAdvanceHeroCrossfadeFrame(pacer, 350L, 0.9998f, 0.972f, false),
                "Cubic decelerate val>=0.999f before linear fraction end does NOT force 16.7ms redraw");

        // Once crossfade already finished at Frame 20 (333ms), Frames 21 (350ms) & 22 (367ms) are no-ops
        check(
                !HomeScreen.shouldAdvanceHeroCrossfadeFrame(pacer, 350L, 0.9999f, 0.972f, true)
                        && !HomeScreen.shouldAdvanceHeroCrossfadeFrame(pacer, 367L, 1.0f, 1.0f, true),
                "Finished HeroCrossfadeDrawable suppresses trailing Frame 21/22 animator ticks completely");

        // True linear end (frac=1.0) when still unfinished always completes
        check(
                HomeScreen.shouldAdvanceHeroCrossfadeFrame(pacer, 350L, 1.0f, 1.0f, false),
                "Unfinished crossfade at linear frac=1.0 still completes cleanly");

        // HomeAmbient terminal draw wait & bounded safety cap
        HomeAmbient.TvBackdropFramePacer ambPacer = new HomeAmbient.TvBackdropFramePacer();
        ambPacer.recordSubmission(433L);
        check(
                HomeAmbient.shouldDeferTerminalAmbientDraw(ambPacer, 450L, 0),
                "Odd-frame HomeAmbient completion at +17ms defers one VSYNC to preserve 30fps cadence");
        check(
                !HomeAmbient.shouldDeferTerminalAmbientDraw(ambPacer, 467L, 1),
                "Deferred HomeAmbient completion proceeds cleanly at +34ms");
        check(
                !HomeAmbient.shouldDeferTerminalAmbientDraw(ambPacer, 450L, 2),
                "HomeAmbient terminal wait cap guarantees bounded completion");
    }

    private static void testOffscreenHeroTextBlockPolicy() {
        check(
                !HomeScreen.isHeroTextBlockOffscreen(0, 560, 12)
                        && !HomeScreen.isHeroTextBlockOffscreen(200, 0, 12)
                        && !HomeScreen.isHeroTextBlockOffscreen(400, 560, 12),
                "Visible or unlaid-out Hero text block updates immediately");
        check(
                HomeScreen.isHeroTextBlockOffscreen(548, 560, 12)
                        && HomeScreen.isHeroTextBlockOffscreen(560, 560, 12)
                        && HomeScreen.isHeroTextBlockOffscreen(1100, 560, 12),
                "Hero text block scrolled above viewport (shelf browsing) defers offscreen text/ShadowLayer redraws");
    }

    private static void testHeroUploadStaggeringAndLogoDiskStatGuard() {
        check(
                HomeScreen.settleBackfillDeferMs(28, true) == 180L
                        && HomeScreen.settleBackfillDeferMs(28, false) == 0L
                        && HomeScreen.settleBackfillDeferMs(29, true) == 0L,
                "API <= 28 staggers offscreen shelf backfill 180ms past Hero decode/upload");
        check(
                HomeScreen.heroLogoStaggerDelayMs(28) == 36L
                        && HomeScreen.heroLogoStaggerDelayMs(29) == 0L,
                "API <= 28 staggers ClearLogo bind 36ms past Hero 1280x720 upload");
        check(
                !TvClearLogoResolver.shouldAllowSyncLogoDiskStat(true)
                        && TvClearLogoResolver.shouldAllowSyncLogoDiskStat(false),
                "TvClearLogoResolver blocks synchronous eMMC stat() on main UI thread while allowing worker threads");
    }

    private static void testProductionSourceWiring() throws Exception {
        Path srcDir = Paths.get("android-tv/src/main/java/com/pilipala/marcomovie");
        String homeSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("HomeScreen.java")),
                        StandardCharsets.UTF_8);
        String ambientSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("HomeAmbient.java")),
                        StandardCharsets.UTF_8);
        String logoSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("TvClearLogoResolver.java")),
                        StandardCharsets.UTF_8);
        String titleSrc =
                new String(
                        Files.readAllBytes(srcDir.resolve("TvArtisticTitleView.java")),
                        StandardCharsets.UTF_8);

        check(
                homeSrc.contains("static boolean shouldAdvanceHeroCrossfadeFrame(")
                        && homeSrc.contains("crossfade.setDrawPacer(pacer);")
                        && homeSrc.contains("boolean isFinished()")
                        && homeSrc.contains("if (progress >= 0.999f && prevBmp == null) return;")
                        && homeSrc.contains("flushPendingOffscreenHeroTextIfVisible(scrollY);")
                        && homeSrc.contains("heroLogoStaggerDelayMs(")
                        && homeSrc.contains("BOTTOM_FEATHER_POSITIONS")
                        && homeSrc.contains("PorterDuff.Mode.DST_IN"),
                "HomeScreen wires idempotent HeroCrossfadeDrawable, true-VSYNC pacer stamp, offscreen text deferral, and preserves DST_IN mask");

        check(
                ambientSrc.contains("static boolean shouldDeferTerminalAmbientDraw(")
                        && ambientSrc.contains("backdropFramePacer.recordSubmission(android.os.SystemClock.uptimeMillis());")
                        && ambientSrc.contains("frameAccum >= 0.032f"),
                "HomeAmbient wires terminal VSYNC alignment and true-VSYNC draw stamping while keeping 30fps pacing");

        check(
                logoSrc.contains("LOGO_DISK_INDEX")
                        && logoSrc.contains("LOGO_DISK_MISS_CACHE")
                        && logoSrc.contains("prewarmLogoDiskIndexAsync(")
                        && logoSrc.contains("shouldAllowSyncLogoDiskStat("),
                "TvClearLogoResolver backs UI-thread logo lookup with async disk index and negative cache");

        check(
                titleSrc.contains("CachedCalligraphyLayout")
                        && titleSrc.contains("cachedOrnBarW"),
                "TvArtisticTitleView caches calligraphy text measurements and ornament gradient shader");
    }
}
