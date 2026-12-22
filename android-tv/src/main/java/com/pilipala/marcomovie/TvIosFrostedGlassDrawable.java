// Copyright (C) 2026 Pilipala
// SPDX-License-Identifier: GPL-3.0-only
package com.pilipala.marcomovie;

import android.graphics.Bitmap;
import android.graphics.BitmapShader;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ColorFilter;
import android.graphics.LinearGradient;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.drawable.Drawable;
import android.os.SystemClock;
import android.view.View;
import java.lang.ref.WeakReference;

/**
 * Authentic Apple iOS / tvOS Frosted Glass ({@code UIBlurEffectStyleSystemThickMaterialDark})
 * surface drawable for Android TV modals, drawers, sheets, bubbles, and plugin dialogs across API
 * 23–35+.
 *
 * <p>Combines:
 *
 * <ol>
 *   <li>Cached 1/10x downsampled {@code a.root} backdrop capture + 3-pass separable sliding-window
 *       box blur (~75px effective Gaussian radius) + iOS vibrancy color saturation boost (1.46x),
 *       mapped accurately to the popup's live window coordinates.
 *   <li>Apple dark-mode frosted acrylic charcoal diffusion coat ({@code #282A32 -> #1F2128}),
 *       eliminating the see-through dark-blue window glass look.
 *   <li>Subtle 64x64 tiled micro-frost matte grain texture + soft top inner luminance sheen + crisp
 *       1px specular inner hairline border.
 * </ol>
 */
final class TvIosFrostedGlassDrawable extends Drawable {
    private static final int MAX_CAPTURE_DIM = 192;
    private static final int BLUR_RADIUS = 8;
    private static final long SNAPSHOT_TTL_MS = 420L;

    private static boolean capturingBackdrop;
    private static WeakReference<View> cachedRootRef;
    private static Bitmap cachedBlurredBitmap;
    private static int cachedRootW;
    private static int cachedRootH;
    private static int cachedGeneration = -1;
    private static long cachedAtUptimeMs;
    private static int[] scratchBufA;
    private static int[] scratchBufB;

    private static BitmapShader frostGrainShader;

    private final WeakReference<MainActivity> hostRef;
    private final float cornerRadiusPx;
    private final int tier;

    private final Paint blurPaint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
    private final Paint coatPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint grainPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint sheenPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint rimPaint = new Paint(Paint.ANTI_ALIAS_FLAG);

    private final RectF drawRect = new RectF();
    private final RectF rimRect = new RectF();
    private final Matrix shaderMatrix = new Matrix();
    private final int[] viewLoc = new int[2];
    private final int[] rootLoc = new int[2];

    private Bitmap boundShaderSource;
    private BitmapShader backdropShader;
    private float lastGradTop = Float.NaN;
    private float lastGradBottom = Float.NaN;
    private boolean lastOverVideo;
    private boolean locationRetryPosted;
    private int alpha = 255;

    TvIosFrostedGlassDrawable(MainActivity host, float cornerRadiusPx, int tier) {
        this.hostRef = host != null ? new WeakReference<>(host) : null;
        this.cornerRadiusPx = Math.max(0f, cornerRadiusPx);
        this.tier = tier;
        rimPaint.setStyle(Paint.Style.STROKE);
        grainPaint.setStyle(Paint.Style.FILL);
        coatPaint.setStyle(Paint.Style.FILL);
        sheenPaint.setStyle(Paint.Style.FILL);
    }

    static boolean isCapturingBackdrop() {
        return capturingBackdrop;
    }

    static void invalidateSnapshot() {
        cachedAtUptimeMs = 0L;
    }

    private static BitmapShader obtainFrostGrainShader() {
        if (frostGrainShader != null) return frostGrainShader;
        final int size = 64;
        int[] pixels = new int[size * size];
        int seed = 0x6D2B79F5;
        for (int i = 0; i < pixels.length; i++) {
            seed ^= (seed << 13);
            seed ^= (seed >>> 17);
            seed ^= (seed << 5);
            int v = (seed & 0xFF);
            boolean light = (v & 1) == 0;
            int grainAlpha = 4 + ((v >>> 1) % 8); // ultra-fine 1.5%..4.5% matte grain
            int gray = light ? 255 : 0;
            pixels[i] = (grainAlpha << 24) | (gray << 16) | (gray << 8) | gray;
        }
        Bitmap grainBmp = Bitmap.createBitmap(pixels, size, size, Bitmap.Config.ARGB_8888);
        frostGrainShader =
                new BitmapShader(grainBmp, Shader.TileMode.REPEAT, Shader.TileMode.REPEAT);
        return frostGrainShader;
    }

    private static Bitmap obtainBlurredRootSnapshot(MainActivity a) {
        if (capturingBackdrop || a == null || a.root == null) return null;
        View root = a.root;
        int rw = root.getWidth();
        int rh = root.getHeight();
        if (rw <= 16 || rh <= 16) return null;

        long now = SystemClock.uptimeMillis();
        View prevRoot = cachedRootRef != null ? cachedRootRef.get() : null;
        if (cachedBlurredBitmap != null
                && !cachedBlurredBitmap.isRecycled()
                && prevRoot == root
                && cachedRootW == rw
                && cachedRootH == rh
                && cachedGeneration == a.generation
                && (now - cachedAtUptimeMs) <= SNAPSHOT_TTL_MS) {
            return cachedBlurredBitmap;
        }

        float scale = Math.min(1f, (float) MAX_CAPTURE_DIM / (float) Math.max(rw, rh));
        int sw = Math.max(16, Math.round(rw * scale));
        int sh = Math.max(16, Math.round(rh * scale));
        int count = sw * sh;

        Bitmap bmp = cachedBlurredBitmap;
        if (bmp == null || bmp.isRecycled() || bmp.getWidth() != sw || bmp.getHeight() != sh) {
            try {
                bmp = Bitmap.createBitmap(sw, sh, Bitmap.Config.ARGB_8888);
            } catch (OutOfMemoryError oom) {
                return null;
            }
        }

        capturingBackdrop = true;
        try {
            Canvas offscreen = new Canvas(bmp);
            offscreen.drawColor(0xff14161c);
            offscreen.scale((float) sw / (float) rw, (float) sh / (float) rh);
            root.draw(offscreen);
        } catch (Throwable t) {
            return null;
        } finally {
            capturingBackdrop = false;
        }

        if (scratchBufA == null || scratchBufA.length < count) {
            scratchBufA = new int[count];
            scratchBufB = new int[count];
        }
        int[] bufA = scratchBufA;
        int[] bufB = scratchBufB;
        bmp.getPixels(bufA, 0, sw, 0, 0, sw, sh);

        // 3-pass separable sliding-window box blur -> converges tightly to true Gaussian blur
        int radius = Math.min(BLUR_RADIUS, Math.max(1, Math.min(sw, sh) / 4));
        for (int pass = 0; pass < 3; pass++) {
            boxBlurHorizontal(bufA, bufB, sw, sh, radius);
            boxBlurVertical(bufB, bufA, sw, sh, radius);
        }

        // Apply Apple iOS Dark Material Vibrancy (1.46x saturation bloom + highlight compression)
        for (int i = 0; i < count; i++) {
            int c = bufA[i];
            int r = (c >>> 16) & 0xFF;
            int g = (c >>> 8) & 0xFF;
            int b = c & 0xFF;
            float lum = 0.2126f * r + 0.7152f * g + 0.0722f * b;
            float sat = 1.46f;
            float nr = lum + (r - lum) * sat;
            float ng = lum + (g - lum) * sat;
            float nb = lum + (b - lum) * sat;
            // Softly compress harsh white peaks so modal foreground text always keeps crisp contrast
            nr = Math.min(220f, Math.max(0f, nr * 0.86f + 10f));
            ng = Math.min(220f, Math.max(0f, ng * 0.86f + 10f));
            nb = Math.min(226f, Math.max(0f, nb * 0.86f + 12f));
            bufA[i] =
                    0xFF000000
                            | ((Math.round(nr) & 0xFF) << 16)
                            | ((Math.round(ng) & 0xFF) << 8)
                            | (Math.round(nb) & 0xFF);
        }

        bmp.setPixels(bufA, 0, sw, 0, 0, sw, sh);
        cachedRootRef = new WeakReference<>(root);
        cachedBlurredBitmap = bmp;
        cachedRootW = rw;
        cachedRootH = rh;
        cachedGeneration = a.generation;
        cachedAtUptimeMs = now;
        return bmp;
    }

    private static void boxBlurHorizontal(int[] src, int[] dst, int w, int h, int radius) {
        int div = radius * 2 + 1;
        for (int y = 0; y < h; y++) {
            int rowOffset = y * w;
            int sumR = 0, sumG = 0, sumB = 0;
            for (int i = -radius; i <= radius; i++) {
                int c = src[rowOffset + Math.max(0, Math.min(w - 1, i))];
                sumR += (c >>> 16) & 0xFF;
                sumG += (c >>> 8) & 0xFF;
                sumB += c & 0xFF;
            }
            for (int x = 0; x < w; x++) {
                dst[rowOffset + x] =
                        0xFF000000
                                | ((sumR / div) << 16)
                                | ((sumG / div) << 8)
                                | (sumB / div);
                int outIdx = Math.max(0, x - radius);
                int inIdx = Math.min(w - 1, x + radius + 1);
                int cOut = src[rowOffset + outIdx];
                int cIn = src[rowOffset + inIdx];
                sumR += ((cIn >>> 16) & 0xFF) - ((cOut >>> 16) & 0xFF);
                sumG += ((cIn >>> 8) & 0xFF) - ((cOut >>> 8) & 0xFF);
                sumB += (cIn & 0xFF) - (cOut & 0xFF);
            }
        }
    }

    private static void boxBlurVertical(int[] src, int[] dst, int w, int h, int radius) {
        int div = radius * 2 + 1;
        for (int x = 0; x < w; x++) {
            int sumR = 0, sumG = 0, sumB = 0;
            for (int i = -radius; i <= radius; i++) {
                int c = src[Math.max(0, Math.min(h - 1, i)) * w + x];
                sumR += (c >>> 16) & 0xFF;
                sumG += (c >>> 8) & 0xFF;
                sumB += c & 0xFF;
            }
            for (int y = 0; y < h; y++) {
                dst[y * w + x] =
                        0xFF000000
                                | ((sumR / div) << 16)
                                | ((sumG / div) << 8)
                                | (sumB / div);
                int outIdx = Math.max(0, y - radius);
                int inIdx = Math.min(h - 1, y + radius + 1);
                int cOut = src[outIdx * w + x];
                int cIn = src[inIdx * w + x];
                sumR += ((cIn >>> 16) & 0xFF) - ((cOut >>> 16) & 0xFF);
                sumG += ((cIn >>> 8) & 0xFF) - ((cOut >>> 8) & 0xFF);
                sumB += (cIn & 0xFF) - (cOut & 0xFF);
            }
        }
    }

    private View resolveHostView() {
        Callback cb = getCallback();
        int guard = 0;
        while (cb != null && !(cb instanceof View) && guard++ < 6) {
            if (cb instanceof Drawable) {
                cb = ((Drawable) cb).getCallback();
            } else {
                break;
            }
        }
        return (cb instanceof View) ? (View) cb : null;
    }

    private static boolean isDescendantOf(View view, View root) {
        if (view == null || root == null) return false;
        if (view == root) return true;
        android.view.ViewParent parent = view.getParent();
        int guard = 0;
        while (parent != null && guard++ < 48) {
            if (parent == root) return true;
            parent = parent.getParent();
        }
        return false;
    }

    private void ensureShaders(
            MainActivity a, View hostView, RectF bounds, boolean overVideoPlayback) {
        boolean skipLiveRootSnapshot =
                overVideoPlayback || (a != null && isDescendantOf(hostView, a.root));
        float top = bounds.top;
        float bottom = bounds.bottom;
        if (top != lastGradTop || bottom != lastGradBottom || skipLiveRootSnapshot != lastOverVideo) {
            lastGradTop = top;
            lastGradBottom = bottom;
            lastOverVideo = skipLiveRootSnapshot;

            int[] coatColors;
            if (tier == TvGlassTier.TIER_MINIMAL) {
                coatColors = new int[] {0xF825272E, 0xFA1D1F25};
            } else if (skipLiveRootSnapshot) {
                // Hardware video SurfaceView sits in an overlay plane (or hostView is attached
                // directly inside a.root, where snapshotting a.root would capture its own child
                // foreground text); use higher-density iOS frosted charcoal acrylic + micro-frost
                // grain + top sheen + specular rim without software root capture.
                coatColors = new int[] {0xE62A2C34, 0xEE202229};
            } else {
                // True iOS UIBlurEffectStyleSystemThickMaterialDark frosted diffusion coat over
                // our 75px blurred + 1.46x vibrancy backdrop (used by floating Dialog windows).
                coatColors = new int[] {0xBC2A2D35, 0xC8202229};
            }
            coatPaint.setShader(
                    new LinearGradient(
                            0f,
                            top,
                            0f,
                            bottom,
                            coatColors,
                            null,
                            Shader.TileMode.CLAMP));

            sheenPaint.setShader(
                    new LinearGradient(
                            0f,
                            top,
                            0f,
                            bottom,
                            new int[] {0x1EFFFFFF, 0x07FFFFFF, 0x00FFFFFF, 0x06FFFFFF},
                            new float[] {0f, 0.28f, 0.72f, 1f},
                            Shader.TileMode.CLAMP));

            rimPaint.setShader(
                    new LinearGradient(
                            0f,
                            top,
                            0f,
                            bottom,
                            new int[] {0x4AFFFFFF, 0x22FFFFFF, 0x2CFFFFFF},
                            new float[] {0f, 0.5f, 1f},
                            Shader.TileMode.CLAMP));
        }

        if (tier == TvGlassTier.TIER_MINIMAL
                || skipLiveRootSnapshot
                || a == null
                || a.root == null) {
            backdropShader = null;
            return;
        }

        Bitmap blurred = obtainBlurredRootSnapshot(a);
        if (blurred == null || blurred.isRecycled()) {
            backdropShader = null;
            return;
        }
        if (boundShaderSource != blurred || backdropShader == null) {
            boundShaderSource = blurred;
            backdropShader =
                    new BitmapShader(blurred, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP);
        }

        int rw = Math.max(1, a.root.getWidth());
        int rh = Math.max(1, a.root.getHeight());
        float scaleX = (float) rw / (float) blurred.getWidth();
        float scaleY = (float) rh / (float) blurred.getHeight();

        float offsetX;
        float offsetY;
        if (hostView != null && hostView.isAttachedToWindow() && hostView.getWidth() > 0) {
            hostView.getLocationOnScreen(viewLoc);
            a.root.getLocationOnScreen(rootLoc);
            offsetX = viewLoc[0] - rootLoc[0];
            offsetY = viewLoc[1] - rootLoc[1];
            locationRetryPosted = false;
        } else {
            offsetX = (rw - bounds.width()) * 0.5f;
            offsetY = (rh - bounds.height()) * 0.5f;
            if (hostView != null && !locationRetryPosted) {
                locationRetryPosted = true;
                hostView.post(this::invalidateSelf);
            }
        }

        shaderMatrix.reset();
        shaderMatrix.postScale(scaleX, scaleY);
        shaderMatrix.postTranslate(bounds.left - offsetX, bounds.top - offsetY);
        backdropShader.setLocalMatrix(shaderMatrix);
        blurPaint.setShader(backdropShader);
    }

    @Override
    public void draw(Canvas canvas) {
        if (capturingBackdrop) return;
        Rect b = getBounds();
        if (b.width() <= 0 || b.height() <= 0) return;
        drawRect.set(b);
        MainActivity a = hostRef != null ? hostRef.get() : null;
        View hostView = resolveHostView();
        boolean overVideo =
                a != null
                        && ((a.current != null && (a.current.player || a.current.liveScreen))
                                || a.liveSession != null);

        ensureShaders(a, hostView, drawRect, overVideo);

        float r = Math.min(cornerRadiusPx, Math.min(drawRect.width(), drawRect.height()) * 0.5f);

        // 1. Blurred + Vibrancy-saturated screen backdrop
        if (backdropShader != null) {
            blurPaint.setAlpha(alpha);
            canvas.drawRoundRect(drawRect, r, r, blurPaint);
        }

        // 2. iOS Dark Frosted Acrylic diffusion coat
        coatPaint.setAlpha(alpha);
        canvas.drawRoundRect(drawRect, r, r, coatPaint);

        // 3. Tactile 64x64 micro-frost matte grain + soft top frosted sheen
        if (tier != TvGlassTier.TIER_MINIMAL) {
            BitmapShader grain = obtainFrostGrainShader();
            if (grain != null) {
                grainPaint.setShader(grain);
                grainPaint.setAlpha(alpha);
                canvas.drawRoundRect(drawRect, r, r, grainPaint);
            }
            sheenPaint.setAlpha(alpha);
            canvas.drawRoundRect(drawRect, r, r, sheenPaint);
        }

        // 4. Crisp 1px iOS inner specular hairline border
        if (r > 0.5f) {
            float strokeW =
                    a != null
                            ? Math.max(1f, a.getResources().getDisplayMetrics().density * 0.9f)
                            : 1.5f;
            rimPaint.setStrokeWidth(strokeW);
            rimPaint.setAlpha(alpha);
            float half = strokeW * 0.5f;
            rimRect.set(
                    drawRect.left + half,
                    drawRect.top + half,
                    drawRect.right - half,
                    drawRect.bottom - half);
            float rimR = Math.max(0f, r - half);
            canvas.drawRoundRect(rimRect, rimR, rimR, rimPaint);
        }
    }

    /** Shared Path helper so custom speech-bubble popups (like QR input bubbles) match 100%. */
    static void drawFrostedPath(
            Canvas canvas, View hostView, MainActivity a, Path path, RectF bounds, int tier) {
        if (capturingBackdrop || canvas == null || path == null || bounds == null) return;
        TvIosFrostedGlassDrawable helper = new TvIosFrostedGlassDrawable(a, 0f, tier);
        boolean overVideo =
                a != null
                        && ((a.current != null && (a.current.player || a.current.liveScreen))
                                || a.liveSession != null);
        helper.ensureShaders(a, hostView, bounds, overVideo);
        if (helper.backdropShader != null) {
            canvas.drawPath(path, helper.blurPaint);
        }
        canvas.drawPath(path, helper.coatPaint);
        if (tier != TvGlassTier.TIER_MINIMAL) {
            BitmapShader grain = obtainFrostGrainShader();
            if (grain != null) {
                helper.grainPaint.setShader(grain);
                canvas.drawPath(path, helper.grainPaint);
            }
            canvas.drawPath(path, helper.sheenPaint);
        }
        float strokeW =
                a != null
                        ? Math.max(1.2f, a.getResources().getDisplayMetrics().density * 1.0f)
                        : 1.5f;
        helper.rimPaint.setStrokeWidth(strokeW);
        canvas.drawPath(path, helper.rimPaint);
    }

    @Override
    public void setAlpha(int alpha) {
        this.alpha = Math.max(0, Math.min(255, alpha));
        invalidateSelf();
    }

    @Override
    public void setColorFilter(ColorFilter colorFilter) {
        blurPaint.setColorFilter(colorFilter);
        coatPaint.setColorFilter(colorFilter);
        invalidateSelf();
    }

    @Override
    @SuppressWarnings("deprecation")
    public int getOpacity() {
        return PixelFormat.TRANSLUCENT;
    }
}
