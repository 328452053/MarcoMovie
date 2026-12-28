package com.pilipala.marcomovie;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapShader;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;
import android.view.ViewTreeObserver;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import java.lang.ref.WeakReference;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.WeakHashMap;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Full-screen iOS-Parity Actor Profile Screen ({@code 演员个人详情页}):
 *
 * <ul>
 *   <li>Full-bleed HD Hero Portrait Showcase with seamless {@code #0A0C10} bottom dissolve, tinted
 *       profession pill, large bold Actor Name + Chinese-order Pinyin / alias subtitle, and
 *       non-repeating {@code 换张形象照} frosted capsule.
 *   <li>Structured {@code 个人资料} rounded dark card: icon metadata rows ({@code 身份 / 出生 / 出生地 / 毕业院校}),
 *       2-column metric pills ({@code 身高 / 体重 / 三围 / 血型 / 星座 / MBTI}), and 4-line collapsible
 *       biography ({@code 展开全部简介}).
 *   <li>{@code 个人作品 N} + 3-way frosted segmented sort ({@code 时间 | 热度 | 评分}) + responsive 3-column
 *       2:3 poster grid with top-right year pill, bottom-left {@code ★} rating pill, and pure-Chinese
 *       {@code 电影 · 饰 xxx} / {@code 剧集 · 饰 xxx} subtitles.
 *   <li>Scroll-revealed top-right frosted {@code [ (avatar) 演员名 ]} capsule matching iOS.
 * </ul>
 */
final class MobileActorProfileScreen {
    static final String TAG_SCREEN_ROOT = "mobile-actor-profile-screen";
    static final String TAG_SHUFFLE_HERO_BTN = "actor-profile-shuffle-hero";
    static final String TAG_FLOATING_ACTOR_BADGE = "actor-profile-floating-badge";

    private static final int CANVAS_BG = 0xFF0A0C10;
    private static final int CARD_BG = 0xFF13161F;
    static final long AVATAR_EXPAND_DURATION_MS = 380L;
    static final long AVATAR_COLLAPSE_DURATION_MS = 230L;

    private static final WeakHashMap<MainActivity, ActiveOverlay> ACTIVE_OVERLAYS =
            new WeakHashMap<>();
    private static final AtomicInteger OVERLAY_SEQ = new AtomicInteger(0);

    private static final class ActiveOverlay {
        final int token;
        final ViewGroup host;
        final FrameLayout overlayRoot;
        final WeakReference<View> originViewRef;
        final Runnable dismissAnimated;
        ValueAnimator runningAnimator;
        boolean dismissing;

        ActiveOverlay(
                int token,
                ViewGroup host,
                FrameLayout overlayRoot,
                View originView,
                Runnable dismissAnimated) {
            this.token = token;
            this.host = host;
            this.overlayRoot = overlayRoot;
            this.originViewRef = originView == null ? null : new WeakReference<>(originView);
            this.dismissAnimated = dismissAnimated;
        }

        void restoreOriginVisibility() {
            View origin = originViewRef == null ? null : originViewRef.get();
            if (origin != null) {
                origin.setVisibility(View.VISIBLE);
            }
        }

        void detachImmediate() {
            dismissing = true;
            if (runningAnimator != null) {
                try {
                    runningAnimator.cancel();
                } catch (Throwable ignored) {
                }
                runningAnimator = null;
            }
            overlayRoot.animate().cancel();
            restoreOriginVisibility();
            if (overlayRoot.getParent() instanceof ViewGroup) {
                ((ViewGroup) overlayRoot.getParent()).removeView(overlayRoot);
            }
        }
    }

    /** Screen-space anchor captured from the tapped actor avatar nameplate for spatial expansion. */
    static final class AvatarOrigin {
        final Rect boundsInWindow;
        final Bitmap previewBitmap;
        final float cornerRadiusPx;
        final WeakReference<View> originViewRef;

        AvatarOrigin(Rect boundsInWindow, Bitmap previewBitmap, float cornerRadiusPx) {
            this(boundsInWindow, previewBitmap, cornerRadiusPx, null);
        }

        AvatarOrigin(
                Rect boundsInWindow, Bitmap previewBitmap, float cornerRadiusPx, View originView) {
            this.boundsInWindow = boundsInWindow == null ? null : new Rect(boundsInWindow);
            this.previewBitmap = previewBitmap;
            this.cornerRadiusPx = Math.max(0f, cornerRadiusPx);
            this.originViewRef = originView == null ? null : new WeakReference<>(originView);
        }

        View resolveOriginView() {
            return originViewRef == null ? null : originViewRef.get();
        }

        Rect resolveLiveBoundsInWindow() {
            View v = resolveOriginView();
            if (v != null && UiCompat.isAttached(v) && v.getWidth() > 0 && v.getHeight() > 0) {
                int[] loc = new int[2];
                v.getLocationInWindow(loc);
                return new Rect(loc[0], loc[1], loc[0] + v.getWidth(), loc[1] + v.getHeight());
            }
            return boundsInWindow == null ? null : new Rect(boundsInWindow);
        }
    }

    /**
     * Hardware-accelerated zero-relayout morph card that smoothly expands/collapses a stadium
     * portrait avatar directly into the full-bleed Hero Portrait using aspect-preserving {@code
     * CENTER_CROP} shader mapping — zero stretching, zero white flash, 120fps fluid.
     */
    private static final class MorphPortraitOverlayView extends View {
        private final Paint bmpPaint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        private final Paint fallbackPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint rimPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint scrimPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint monoPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Matrix shaderMatrix = new Matrix();
        private final RectF drawRect = new RectF();
        private final float rimStrokePx;
        private Bitmap bitmap;
        private BitmapShader bitmapShader;
        private String monogram = "";
        private float cornerRadiusPx;
        private float rimAlpha = 1f;
        private float bottomScrimAlpha = 0f;

        MorphPortraitOverlayView(Context context, float rimStrokePx) {
            super(context);
            this.rimStrokePx = Math.max(1f, rimStrokePx);
            rimPaint.setStyle(Paint.Style.STROKE);
            rimPaint.setStrokeWidth(this.rimStrokePx);
            monoPaint.setColor(0x55FFFFFF);
            monoPaint.setTextAlign(Paint.Align.CENTER);
            monoPaint.setTypeface(Typeface.DEFAULT_BOLD);
        }

        void bindSnapshot(Bitmap bmp, String initChar) {
            this.monogram = initChar == null ? "" : initChar;
            if (bmp != null && !bmp.isRecycled()) {
                this.bitmap = bmp;
                this.bitmapShader =
                        new BitmapShader(bmp, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP);
                bmpPaint.setShader(this.bitmapShader);
            } else {
                this.bitmap = null;
                this.bitmapShader = null;
                bmpPaint.setShader(null);
            }
        }

        void updateFrame(
                float left,
                float top,
                float right,
                float bottom,
                float cornerRadiusPx,
                float rimAlpha,
                float bottomScrimAlpha) {
            drawRect.set(left, top, right, bottom);
            this.cornerRadiusPx = Math.max(0f, cornerRadiusPx);
            this.rimAlpha = Math.max(0f, Math.min(1f, rimAlpha));
            this.bottomScrimAlpha = Math.max(0f, Math.min(1f, bottomScrimAlpha));
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float w = drawRect.width();
            float h = drawRect.height();
            if (w <= 0.5f || h <= 0.5f) return;
            float r = Math.min(cornerRadiusPx, Math.min(w, h) * 0.5f);

            if (bitmap != null && !bitmap.isRecycled() && bitmapShader != null) {
                float bw = Math.max(1f, bitmap.getWidth());
                float bh = Math.max(1f, bitmap.getHeight());
                float scale = Math.max(w / bw, h / bh);
                float dx = drawRect.left + (w - bw * scale) * 0.5f;
                float dy = drawRect.top + (h - bh * scale) * 0.5f;
                shaderMatrix.reset();
                shaderMatrix.setScale(scale, scale);
                shaderMatrix.postTranslate(dx, dy);
                bitmapShader.setLocalMatrix(shaderMatrix);
                canvas.drawRoundRect(drawRect, r, r, bmpPaint);
            } else {
                fallbackPaint.setShader(
                        new LinearGradient(
                                drawRect.left,
                                drawRect.top,
                                drawRect.right,
                                drawRect.bottom,
                                0xFF23335C,
                                0xFF0C101E,
                                Shader.TileMode.CLAMP));
                canvas.drawRoundRect(drawRect, r, r, fallbackPaint);
                if (!monogram.isEmpty()) {
                    monoPaint.setTextSize(Math.min(w, h) * 0.36f);
                    Paint.FontMetrics fm = monoPaint.getFontMetrics();
                    float cy = drawRect.centerY() - (fm.ascent + fm.descent) * 0.5f;
                    canvas.drawText(monogram, drawRect.centerX(), cy, monoPaint);
                }
            }

            if (bottomScrimAlpha > 0.01f) {
                float scrimTop = drawRect.bottom - h * 0.56f;
                int a1 = Math.round(0x73 * bottomScrimAlpha);
                int a2 = Math.round(0xEB * bottomScrimAlpha);
                int a3 = Math.round(0xFF * bottomScrimAlpha);
                scrimPaint.setShader(
                        new LinearGradient(
                                drawRect.left,
                                scrimTop,
                                drawRect.left,
                                drawRect.bottom,
                                new int[] {
                                    0x000A0C10,
                                    (a1 << 24) | 0x0A0C10,
                                    (a2 << 24) | 0x0A0C10,
                                    (a3 << 24) | 0x0A0C10
                                },
                                null,
                                Shader.TileMode.CLAMP));
                canvas.drawRoundRect(drawRect, r, r, scrimPaint);
            }

            if (rimAlpha > 0.02f) {
                rimPaint.setColor((Math.round(0x88 * rimAlpha) << 24) | 0xFFFFFF);
                float half = rimStrokePx * 0.5f;
                canvas.drawRoundRect(
                        drawRect.left + half,
                        drawRect.top + half,
                        drawRect.right - half,
                        drawRect.bottom - half,
                        r,
                        r,
                        rimPaint);
            }
        }
    }

    private MobileActorProfileScreen() {}

    static boolean isOpen(MainActivity a) {
        return a != null && ACTIVE_OVERLAYS.containsKey(a);
    }

    static boolean handleBackPressed(MainActivity a) {
        if (a == null) return false;
        ActiveOverlay active = ACTIVE_OVERLAYS.get(a);
        if (active == null) return false;
        if (!active.dismissing && active.dismissAnimated != null) {
            active.dismissAnimated.run();
        }
        return true;
    }

    static void dismissImmediately(MainActivity a) {
        if (a == null) return;
        ActiveOverlay active = ACTIVE_OVERLAYS.remove(a);
        if (active != null) {
            active.detachImmediate();
        }
    }

    static void open(
            final MainActivity a,
            final MobileCastAvatarService.CastMember seedMember,
            final Cms.Site originSite,
            final Cms.Video originVideo) {
        open(a, seedMember, originSite, originVideo, null);
    }

    /**
     * Mounts the Actor Profile directly as a live full-screen overlay on top of the active
     * {@link MobileDetailScreen} inside {@code android.R.id.content}, preserving 100% of Detail
     * state, scroll position, and loaded routes with zero white flash and instant zero-reload Back.
     */
    static void open(
            final MainActivity a,
            final MobileCastAvatarService.CastMember seedMember,
            final Cms.Site originSite,
            final Cms.Video originVideo,
            final AvatarOrigin avatarOrigin) {
        if (a == null || a.isFinishing() || seedMember == null || seedMember.name.isEmpty()) return;
        dismissImmediately(a);
        renderOverlay(a, seedMember, originSite, originVideo, avatarOrigin);
    }

    private static void renderOverlay(
            final MainActivity a,
            final MobileCastAvatarService.CastMember seedMember,
            final Cms.Site originSite,
            final Cms.Video originVideo,
            final AvatarOrigin avatarOrigin) {
        if (a == null || a.isFinishing()) return;
        final ViewGroup host =
                a.findViewById(android.R.id.content) instanceof ViewGroup
                        ? (ViewGroup) a.findViewById(android.R.id.content)
                        : a.root;
        if (host == null) return;

        a.applyMobileSystemBars(false, true);

        final int overlayToken = OVERLAY_SEQ.incrementAndGet();
        final FrameLayout root = new FrameLayout(a);
        root.setTag(TAG_SCREEN_ROOT);
        root.setClickable(true);
        root.setFocusable(true);
        final ColorDrawable rootCanvasDrawable = new ColorDrawable(CANVAS_BG);
        root.setBackground(rootCanvasDrawable);
        if (Build.VERSION.SDK_INT >= 21) {
            UiCompat.setElevation(root, a.dp(32f));
        }

        final int winW = Math.max(a.dp(320), host.getWidth() > 0 ? host.getWidth() : a.windowWidth());
        final int winH = Math.max(a.dp(480), host.getHeight() > 0 ? host.getHeight() : a.windowHeight());
        final int horizPad = winW >= a.dp(840) ? a.dp(32) : (winW >= a.dp(600) ? a.dp(24) : a.dp(16));
        final int heroH = computeHeroHeightPx(a, winW, winH);
        final int statusTop = a.statusBarHeight();
        final int navBot = a.navigationBarHeight();

        final ScrollView sv = new ScrollView(a);
        sv.setVerticalScrollBarEnabled(false);
        sv.setClipToPadding(false);
        sv.setFillViewport(true);

        final LinearLayout pageCol = a.vertical();
        pageCol.setPadding(0, 0, 0, navBot + a.dp(36));
        sv.addView(pageCol, new ScrollView.LayoutParams(-1, -2));
        root.addView(sv, new FrameLayout.LayoutParams(-1, -1));

        // =====================================================================
        // 1. Upper Full-Bleed HD Hero Portrait Showcase
        // =====================================================================
        final FrameLayout heroBox = new FrameLayout(a);
        heroBox.setBackgroundColor(0xFF101420);
        heroBox.setClipChildren(true);

        GradientDrawable monoBg =
                new GradientDrawable(
                        GradientDrawable.Orientation.TL_BR,
                        new int[] {0xFF23335C, 0xFF0C101E});
        View monoLayer = new View(a);
        monoLayer.setBackground(monoBg);
        heroBox.addView(monoLayer, new FrameLayout.LayoutParams(-1, -1));

        final String initChar = seedMember.name.substring(0, 1).toUpperCase(Locale.ROOT);
        final TextView monoLabel = a.text(initChar, 72f, 0x36FFFFFF);
        monoLabel.setTypeface(null, Typeface.BOLD);
        monoLabel.setGravity(Gravity.CENTER);
        FrameLayout.LayoutParams mlLp = new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER);
        mlLp.bottomMargin = a.dp(18);
        heroBox.addView(monoLabel, mlLp);

        final ImageView heroImg = new ImageView(a);
        heroImg.setScaleType(ImageView.ScaleType.CENTER_CROP);
        if (avatarOrigin != null
                && avatarOrigin.previewBitmap != null
                && !avatarOrigin.previewBitmap.isRecycled()) {
            heroImg.setImageBitmap(avatarOrigin.previewBitmap);
            monoLabel.setVisibility(View.GONE);
        }
        heroBox.addView(heroImg, new FrameLayout.LayoutParams(-1, -1));

        // Top status-bar readability scrim
        View topScrim = new View(a);
        topScrim.setBackground(
                new GradientDrawable(
                        GradientDrawable.Orientation.TOP_BOTTOM,
                        new int[] {0x80000000, 0x24000000, 0x00000000}));
        heroBox.addView(topScrim, new FrameLayout.LayoutParams(-1, statusTop + a.dp(76), Gravity.TOP));

        // Seamless bottom dissolve into CANVAS_BG (#0A0C10)
        View botScrim = new View(a);
        botScrim.setBackground(
                new GradientDrawable(
                        GradientDrawable.Orientation.TOP_BOTTOM,
                        new int[] {0x000A0C10, 0x730A0C10, 0xEB0A0C10, CANVAS_BG}));
        heroBox.addView(
                botScrim,
                new FrameLayout.LayoutParams(-1, Math.round(heroH * 0.56f), Gravity.BOTTOM));

        // Hero bottom metadata overlay: left (profession pill + name + subtitle), right (换张形象照)
        LinearLayout heroBottomRow = a.row();
        heroBottomRow.setGravity(Gravity.BOTTOM);
        heroBottomRow.setPadding(horizPad + a.dp(2), 0, horizPad + a.dp(2), a.dp(16));

        LinearLayout heroTitleCol = a.vertical();
        final TextView roleBadgeTv =
                a.text(
                        seedMember.role.contains("导演") ? "导演" : "演员",
                        11.5f,
                        0xFFB8DBFF);
        roleBadgeTv.setTypeface(null, Typeface.BOLD);
        roleBadgeTv.setPadding(a.dp(9), a.dp(3), a.dp(9), a.dp(3));
        GradientDrawable rbBg = a.bg(0x572970E0, 8);
        rbBg.setStroke(1, 0x388AB8FF);
        roleBadgeTv.setBackground(rbBg);
        heroTitleCol.addView(roleBadgeTv, new LinearLayout.LayoutParams(-2, -2));

        a.gap(heroTitleCol, 7);
        final TextView actorNameTv = a.text(seedMember.name, 30f, Color.WHITE);
        actorNameTv.setTypeface(null, Typeface.BOLD);
        actorNameTv.setMaxLines(2);
        actorNameTv.setEllipsize(TextUtils.TruncateAt.END);
        actorNameTv.setShadowLayer(a.dp(6f), 0f, a.dp(2f), 0xA6000000);
        heroTitleCol.addView(actorNameTv, new LinearLayout.LayoutParams(-1, -2));

        String initialSub =
                MobileCastAvatarService.chineseNameToStandardPinyin(seedMember.name, "");
        final TextView subtitleTv =
                a.text(
                        initialSub.isEmpty() ? "正在同步演职员档案…" : initialSub,
                        13.5f,
                        0xC7FFFFFF);
        subtitleTv.setSingleLine(true);
        subtitleTv.setEllipsize(TextUtils.TruncateAt.END);
        subtitleTv.setPadding(0, a.dp(3), 0, 0);
        heroTitleCol.addView(subtitleTv, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout.LayoutParams htcLp = new LinearLayout.LayoutParams(0, -2, 1f);
        htcLp.rightMargin = a.dp(12);
        heroBottomRow.addView(heroTitleCol, htcLp);

        final LinearLayout shuffleBtn = a.row();
        shuffleBtn.setTag(TAG_SHUFFLE_HERO_BTN);
        shuffleBtn.setGravity(Gravity.CENTER_VERTICAL);
        shuffleBtn.setPadding(a.dp(11), a.dp(6.5f), a.dp(12), a.dp(6.5f));
        GradientDrawable shBg = a.bg(0x29FFFFFF, 999);
        shBg.setStroke(MobileTheme.hairlinePx(a), 0x3DFFFFFF);
        shuffleBtn.setBackground(shBg);
        MobileIcons.IconView shIc =
                MobileIcons.create(a, MobileIcons.IC_REFRESH, 12.5f, Color.WHITE);
        LinearLayout.LayoutParams siLp = new LinearLayout.LayoutParams(a.dp(12.5f), a.dp(12.5f));
        siLp.rightMargin = a.dp(5);
        shuffleBtn.addView(shIc, siLp);
        TextView shTv = a.text("换张形象照", 11.5f, Color.WHITE);
        shTv.setTypeface(null, Typeface.BOLD);
        shuffleBtn.addView(shTv);
        shuffleBtn.setVisibility(View.GONE);
        MobileMotion.bindPress(shuffleBtn, 0.96f);
        heroBottomRow.addView(shuffleBtn, new LinearLayout.LayoutParams(-2, -2));

        heroBox.addView(
                heroBottomRow, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));
        pageCol.addView(heroBox, new LinearLayout.LayoutParams(-1, heroH));

        // =====================================================================
        // 2. Middle "个人资料" Card + Lower "个人作品" Section Host
        // =====================================================================
        final LinearLayout bioCardWrap = a.vertical();
        bioCardWrap.setPadding(horizPad, a.dp(10), horizPad, 0);
        pageCol.addView(bioCardWrap, new LinearLayout.LayoutParams(-1, -2));

        final LinearLayout worksSectionWrap = a.vertical();
        worksSectionWrap.setPadding(horizPad, a.dp(20), horizPad, 0);
        pageCol.addView(worksSectionWrap, new LinearLayout.LayoutParams(-1, -2));

        // Dedicated GPU morph portrait card layer (shown only during expand/collapse transitions)
        final MorphPortraitOverlayView morphView =
                new MorphPortraitOverlayView(a, Math.max(1.5f, a.dp(1.5f)));
        morphView.setVisibility(View.GONE);
        root.addView(morphView, new FrameLayout.LayoutParams(-1, -1));

        // =====================================================================
        // 3. Floating Top Controls: Left Back `<` + Scroll-Revealed Right Avatar Pill
        // =====================================================================
        final FrameLayout topOverlayBar = new FrameLayout(a);
        topOverlayBar.setPadding(horizPad, statusTop + a.dp(8), horizPad, a.dp(8));

        FrameLayout backBtn = new FrameLayout(a);
        backBtn.setTag("actor-profile-back-btn");
        backBtn.setContentDescription("返回");
        GradientDrawable bkBg = new GradientDrawable();
        bkBg.setShape(GradientDrawable.OVAL);
        bkBg.setColor(0x61000000);
        bkBg.setStroke(MobileTheme.hairlinePx(a), 0x38FFFFFF);
        backBtn.setBackground(bkBg);
        MobileIcons.IconView bkIc =
                MobileIcons.create(a, MobileIcons.IC_BACK, 18f, Color.WHITE);
        backBtn.addView(bkIc, new FrameLayout.LayoutParams(a.dp(18), a.dp(18), Gravity.CENTER));
        MobileMotion.bindPress(backBtn, 0.92f);

        final ActiveOverlay[] overlayRef = {null};
        final Runnable dismissOverlayAnimated =
                () -> {
                    ActiveOverlay ov = overlayRef[0];
                    if (ov == null || ov.dismissing) return;
                    ov.dismissing = true;
                    if (ov.runningAnimator != null) {
                        try {
                            ov.runningAnimator.cancel();
                        } catch (Throwable ignored) {
                        }
                        ov.runningAnimator = null;
                    }
                    Runnable finishCleanup =
                            () -> {
                                if (ACTIVE_OVERLAYS.get(a) == ov) {
                                    ACTIVE_OVERLAYS.remove(a);
                                }
                                ov.restoreOriginVisibility();
                                if (root.getParent() instanceof ViewGroup) {
                                    ((ViewGroup) root.getParent()).removeView(root);
                                }
                            };
                    Rect liveOriginRect =
                            avatarOrigin == null ? null : avatarOrigin.resolveLiveBoundsInWindow();
                    if (liveOriginRect != null
                            && !liveOriginRect.isEmpty()
                            && !MobileMotion.isReduced(a)
                            && sv.getScrollY() <= a.dp(80)
                            && heroBox.getWidth() > 0
                            && heroBox.getHeight() > 0) {
                        Bitmap currentHeroBmp = extractBitmapFromView(heroImg);
                        if (currentHeroBmp == null && avatarOrigin != null) {
                            currentHeroBmp = avatarOrigin.previewBitmap;
                        }
                        morphView.bindSnapshot(currentHeroBmp, initChar);
                        ov.runningAnimator =
                                animateCollapseToAvatar(
                                        a,
                                        root,
                                        morphView,
                                        rootCanvasDrawable,
                                        heroBox,
                                        heroBottomRow,
                                        botScrim,
                                        topOverlayBar,
                                        bioCardWrap,
                                        worksSectionWrap,
                                        liveOriginRect,
                                        finishCleanup);
                    } else if (!MobileMotion.isReduced(a)) {
                        root.animate()
                                .alpha(0f)
                                .translationY(a.dp(36f))
                                .setDuration(200L)
                                .setInterpolator(MotionTokens.createAccelerateInterpolator())
                                .withEndAction(finishCleanup)
                                .start();
                    } else {
                        finishCleanup.run();
                    }
                };
        backBtn.setOnClickListener(v -> dismissOverlayAnimated.run());
        topOverlayBar.addView(
                backBtn,
                new FrameLayout.LayoutParams(a.dp(38), a.dp(38), Gravity.LEFT | Gravity.CENTER_VERTICAL));

        final LinearLayout floatingActorPill = a.row();
        floatingActorPill.setTag(TAG_FLOATING_ACTOR_BADGE);
        floatingActorPill.setGravity(Gravity.CENTER_VERTICAL);
        floatingActorPill.setPadding(a.dp(4), a.dp(4), a.dp(12), a.dp(4));
        GradientDrawable fpBg = a.bg(0xCC1C202B, 999);
        fpBg.setStroke(MobileTheme.hairlinePx(a), 0x36FFFFFF);
        floatingActorPill.setBackground(fpBg);
        floatingActorPill.setAlpha(0f);
        floatingActorPill.setVisibility(View.INVISIBLE);

        FrameLayout miniAvatarBox = new FrameLayout(a);
        GradientDrawable maBg = new GradientDrawable();
        maBg.setShape(GradientDrawable.OVAL);
        maBg.setColor(0xFF28385E);
        maBg.setStroke(1, 0x45FFFFFF);
        miniAvatarBox.setBackground(maBg);
        if (Build.VERSION.SDK_INT >= 21) {
            miniAvatarBox.setOutlineProvider(ViewOutlineProvider.BACKGROUND);
            UiCompat.setClipToOutline(miniAvatarBox, true);
        }
        TextView miniMono = a.text(initChar, 12f, Color.WHITE);
        miniMono.setTypeface(null, Typeface.BOLD);
        miniAvatarBox.addView(miniMono, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));

        final ImageView floatingAvatarImg = new ImageView(a);
        floatingAvatarImg.setScaleType(ImageView.ScaleType.CENTER_CROP);
        if (avatarOrigin != null
                && avatarOrigin.previewBitmap != null
                && !avatarOrigin.previewBitmap.isRecycled()) {
            floatingAvatarImg.setImageBitmap(avatarOrigin.previewBitmap);
        }
        miniAvatarBox.addView(floatingAvatarImg, new FrameLayout.LayoutParams(-1, -1));
        LinearLayout.LayoutParams maLp = new LinearLayout.LayoutParams(a.dp(28), a.dp(28));
        maLp.rightMargin = a.dp(8);
        floatingActorPill.addView(miniAvatarBox, maLp);

        TextView floatingNameTv = a.text(seedMember.name, 13.5f, Color.WHITE);
        floatingNameTv.setTypeface(null, Typeface.BOLD);
        floatingNameTv.setSingleLine(true);
        floatingNameTv.setEllipsize(TextUtils.TruncateAt.END);
        floatingNameTv.setMaxWidth(a.dp(156));
        floatingActorPill.addView(floatingNameTv);

        topOverlayBar.addView(
                floatingActorPill,
                new FrameLayout.LayoutParams(-2, a.dp(36), Gravity.RIGHT | Gravity.CENTER_VERTICAL));
        root.addView(topOverlayBar, new FrameLayout.LayoutParams(-1, -2, Gravity.TOP));

        // Scroll-driven reveal of top-right `[ (avatar) 演员名 ]` capsule once Hero title scrolls up
        final int revealStartY = Math.max(a.dp(140), heroH - a.dp(116));
        final float revealSpanPx = Math.max(1f, a.dp(64f));
        final Runnable syncScrollBadge =
                () -> {
                    int sy = sv.getScrollY();
                    float prog = Math.max(0f, Math.min(1f, (sy - revealStartY) / revealSpanPx));
                    floatingActorPill.setAlpha(prog);
                    floatingActorPill.setTranslationY(
                            MobileMotion.isReduced(a) ? 0f : (1f - prog) * a.dp(6f));
                    floatingActorPill.setVisibility(prog > 0.01f ? View.VISIBLE : View.INVISIBLE);
                };
        if (Build.VERSION.SDK_INT >= 23) {
            sv.setOnScrollChangeListener((v, sx, sy, osx, osy) -> syncScrollBadge.run());
        } else {
            sv.getViewTreeObserver().addOnScrollChangedListener(syncScrollBadge::run);
        }

        // =====================================================================
        // 4. State Binding & Live Data Hydration
        // =====================================================================
        final int[] activeSort = {MobileCastAvatarService.SORT_HOT};
        final boolean[] bioExpanded = {false};
        final MobileCastAvatarService.ActorProfileDetail[] currentDetail = {
            buildSeedProfile(seedMember, originVideo)
        };
        final boolean[] isLoading = {!a.privateMode};

        final Runnable loadNextHeroPhoto =
                () -> {
                    List<MobileCastAvatarService.ActorHeroPhoto> photos =
                            currentDetail[0].heroPhotos;
                    shuffleBtn.setVisibility(
                            (!a.privateMode && photos.size() > 1) ? View.VISIBLE : View.GONE);
                    if (a.privateMode || photos.isEmpty()) return;
                    double aspect = (double) winW / Math.max(1, heroH);
                    MobileCastAvatarService.ActorHeroPhoto picked =
                            MobileCastAvatarService.selectNextHeroPhoto(
                                    seedMember.name, photos, aspect);
                    if (picked == null || picked.url.isEmpty()) return;
                    MobileCastAvatarService.loadPortraitBitmap(
                            a,
                            picked.url,
                            heroImg,
                            Math.min(1440, winW),
                            Math.min(1800, heroH),
                            true,
                            bmp -> monoLabel.setVisibility(View.GONE));
                };

        shuffleBtn.setOnClickListener(
                v -> {
                    v.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP);
                    loadNextHeroPhoto.run();
                });

        final Runnable[] renderSectionsRef = {null};
        renderSectionsRef[0] =
                () -> {
                    MobileCastAvatarService.ActorProfileDetail d = currentDetail[0];
                    String prof = d.profession.isEmpty() ? "演员" : d.profession.split(" / ")[0];
                    roleBadgeTv.setText(prof);
                    if (!d.foreignSubtitle.isEmpty()) {
                        subtitleTv.setText(d.foreignSubtitle);
                    } else if (!d.birthplace.isEmpty()) {
                        subtitleTv.setText(d.birthplace);
                    } else {
                        subtitleTv.setText(isLoading[0] ? "正在同步高清资料与作品库…" : "演职员档案");
                    }

                    renderBioCard(
                            a,
                            bioCardWrap,
                            d,
                            isLoading[0],
                            bioExpanded,
                            renderSectionsRef[0]);
                    renderWorksSection(
                            a,
                            worksSectionWrap,
                            d,
                            isLoading[0],
                            activeSort,
                            winW - horizPad * 2,
                            originSite,
                            originVideo,
                            renderSectionsRef[0]);
                };

        if (!a.privateMode && !currentDetail[0].avatarUrl.isEmpty()) {
            MobileCastAvatarService.loadPortraitBitmap(
                    a, currentDetail[0].avatarUrl, floatingAvatarImg, a.dp(64), a.dp(64), true, null);
        }
        loadNextHeroPhoto.run();
        renderSectionsRef[0].run();

        final View originView = avatarOrigin == null ? null : avatarOrigin.resolveOriginView();
        final ActiveOverlay overlay =
                new ActiveOverlay(overlayToken, host, root, originView, dismissOverlayAnimated);
        overlayRef[0] = overlay;
        ACTIVE_OVERLAYS.put(a, overlay);

        host.addView(
                root,
                new ViewGroup.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        if (!MobileMotion.isReduced(a)) {
            Rect startBounds =
                    avatarOrigin == null ? null : avatarOrigin.resolveLiveBoundsInWindow();
            if (startBounds != null && !startBounds.isEmpty()) {
                morphView.bindSnapshot(avatarOrigin.previewBitmap, initChar);
                animateExpandFromAvatar(
                        a,
                        overlay,
                        root,
                        morphView,
                        rootCanvasDrawable,
                        heroBox,
                        heroBottomRow,
                        botScrim,
                        topOverlayBar,
                        bioCardWrap,
                        worksSectionWrap,
                        startBounds,
                        originView);
            } else {
                root.setAlpha(0f);
                root.animate()
                        .alpha(1f)
                        .setDuration(220L)
                        .setInterpolator(MotionTokens.createDecelerateInterpolator())
                        .start();
            }
        }

        if (!a.privateMode) {
            final boolean[] hdHeroLoaded = {false};
            MobileCastAvatarService.fetchActorProfileProgressiveAsync(
                    a,
                    seedMember,
                    (resolved, isFinal) -> {
                        if (a.isFinishing()
                                || overlay.dismissing
                                || ACTIVE_OVERLAYS.get(a) != overlay
                                || !UiCompat.isAttached(root)) {
                            return;
                        }
                        if (isFinal
                                || !resolved.works.isEmpty()
                                || !resolved.biography.isEmpty()) {
                            isLoading[0] = false;
                        }
                        currentDetail[0] =
                                ensureOriginWorkIncluded(resolved, seedMember, originVideo);
                        if (!currentDetail[0].avatarUrl.isEmpty()
                                && floatingAvatarImg.getDrawable() == null) {
                            MobileCastAvatarService.loadPortraitBitmap(
                                    a,
                                    currentDetail[0].avatarUrl,
                                    floatingAvatarImg,
                                    a.dp(64),
                                    a.dp(64),
                                    true,
                                    null);
                        }
                        if (!hdHeroLoaded[0] && !currentDetail[0].heroPhotos.isEmpty()) {
                            hdHeroLoaded[0] = true;
                            loadNextHeroPhoto.run();
                        } else {
                            shuffleBtn.setVisibility(
                                    currentDetail[0].heroPhotos.size() > 1
                                            ? View.VISIBLE
                                            : View.GONE);
                        }
                        renderSectionsRef[0].run();
                    });
        }
    }

    private static Bitmap extractBitmapFromView(ImageView img) {
        if (img == null) return null;
        if (img.getDrawable() instanceof BitmapDrawable) {
            Bitmap b = ((BitmapDrawable) img.getDrawable()).getBitmap();
            if (b != null && !b.isRecycled()) return b;
        }
        return null;
    }

    /**
     * Intuitive zero-white-flash spatial expansion: lifts a crisp rounded stadium portrait directly
     * off the live Detail page beneath, expands smoothly with aspect-preserving {@code CENTER_CROP}
     * into the full-bleed Hero Portrait, while dimming the untouched Detail page into cinema dark.
     */
    private static void animateExpandFromAvatar(
            final MainActivity a,
            final ActiveOverlay overlay,
            final FrameLayout root,
            final MorphPortraitOverlayView morphView,
            final ColorDrawable rootCanvasDrawable,
            final FrameLayout heroBox,
            final View heroBottomRow,
            final View botScrim,
            final View topOverlayBar,
            final View bioCardWrap,
            final View worksSectionWrap,
            final Rect startBoundsInWindow,
            final View originView) {
        rootCanvasDrawable.setAlpha(0);
        heroBox.setVisibility(View.INVISIBLE);
        heroBottomRow.setAlpha(0f);
        botScrim.setAlpha(0f);
        topOverlayBar.setAlpha(0f);
        bioCardWrap.setAlpha(0f);
        worksSectionWrap.setAlpha(0f);

        final ViewTreeObserver vto = root.getViewTreeObserver();
        vto.addOnPreDrawListener(
                new ViewTreeObserver.OnPreDrawListener() {
                    @Override
                    public boolean onPreDraw() {
                        ViewTreeObserver cur = root.getViewTreeObserver();
                        if (cur.isAlive()) cur.removeOnPreDrawListener(this);
                        if (!UiCompat.isAttached(heroBox) || overlay.dismissing) return true;

                        int[] rootLoc = new int[2];
                        int[] heroLoc = new int[2];
                        root.getLocationInWindow(rootLoc);
                        heroBox.getLocationInWindow(heroLoc);

                        final float startL = startBoundsInWindow.left - rootLoc[0];
                        final float startT = startBoundsInWindow.top - rootLoc[1];
                        final float startR = startBoundsInWindow.right - rootLoc[0];
                        final float startB = startBoundsInWindow.bottom - rootLoc[1];
                        final float startCorner =
                                Math.min(startR - startL, startB - startT) * 0.5f;

                        final float endL = heroLoc[0] - rootLoc[0];
                        final float endT = heroLoc[1] - rootLoc[1];
                        final float endR = endL + Math.max(1f, heroBox.getWidth());
                        final float endB = endT + Math.max(1f, heroBox.getHeight());
                        final float liftPx = a.dp(34f);

                        if (originView != null) {
                            originView.setVisibility(View.INVISIBLE);
                        }
                        morphView.setVisibility(View.VISIBLE);
                        morphView.updateFrame(
                                startL, startT, startR, startB, startCorner, 1f, 0f);
                        bioCardWrap.setTranslationY(liftPx);
                        worksSectionWrap.setTranslationY(liftPx * 1.25f);

                        UiCompat.postOnAnimation(
                                root,
                                () -> {
                                    if (!UiCompat.isAttached(root) || overlay.dismissing) return;
                                    ValueAnimator va = ValueAnimator.ofFloat(0f, 1f);
                                    va.setDuration(AVATAR_EXPAND_DURATION_MS);
                                    va.setInterpolator(
                                            Build.VERSION.SDK_INT >= 21
                                                    ? new android.view.animation.PathInterpolator(
                                                            0.22f, 1.0f, 0.36f, 1.0f)
                                                    : MotionTokens.createStandardInterpolator());
                                    va.addUpdateListener(
                                            anim -> {
                                                float t = (Float) anim.getAnimatedValue();
                                                float inv = 1f - t;
                                                float l = startL + (endL - startL) * t;
                                                float top = startT + (endT - startT) * t;
                                                float r = startR + (endR - startR) * t;
                                                float b = startB + (endB - startB) * t;
                                                float radius = startCorner * inv * inv;
                                                float rimA = Math.max(0f, 1f - t * 2.2f);
                                                float scrimA =
                                                        Math.max(0f, Math.min(1f, (t - 0.30f) / 0.70f));
                                                morphView.updateFrame(
                                                        l, top, r, b, radius, rimA, scrimA);

                                                float bgT = Math.min(1f, t / 0.60f);
                                                rootCanvasDrawable.setAlpha(Math.round(bgT * 255f));
                                                float overlayT =
                                                        Math.max(0f, Math.min(1f, (t - 0.34f) / 0.66f));
                                                topOverlayBar.setAlpha(overlayT);
                                                float bodyT =
                                                        Math.max(0f, Math.min(1f, (t - 0.24f) / 0.76f));
                                                float bodyEase = 1f - (1f - bodyT) * (1f - bodyT);
                                                bioCardWrap.setAlpha(bodyEase);
                                                bioCardWrap.setTranslationY(liftPx * (1f - bodyEase));
                                                worksSectionWrap.setAlpha(bodyEase);
                                                worksSectionWrap.setTranslationY(
                                                        liftPx * 1.25f * (1f - bodyEase));
                                            });
                                    va.addListener(
                                            new android.animation.AnimatorListenerAdapter() {
                                                @Override
                                                public void onAnimationEnd(
                                                        android.animation.Animator animation) {
                                                    if (overlay.runningAnimator == va) {
                                                        overlay.runningAnimator = null;
                                                    }
                                                    if (overlay.dismissing) return;
                                                    rootCanvasDrawable.setAlpha(255);
                                                    heroBox.setVisibility(View.VISIBLE);
                                                    heroBottomRow.setAlpha(1f);
                                                    botScrim.setAlpha(1f);
                                                    topOverlayBar.setAlpha(1f);
                                                    bioCardWrap.setAlpha(1f);
                                                    bioCardWrap.setTranslationY(0f);
                                                    worksSectionWrap.setAlpha(1f);
                                                    worksSectionWrap.setTranslationY(0f);
                                                    morphView.setVisibility(View.GONE);
                                                }
                                            });
                                    overlay.runningAnimator = va;
                                    va.start();
                                });
                        return true;
                    }
                });
    }

    private static ValueAnimator animateCollapseToAvatar(
            final MainActivity a,
            final FrameLayout root,
            final MorphPortraitOverlayView morphView,
            final ColorDrawable rootCanvasDrawable,
            final FrameLayout heroBox,
            final View heroBottomRow,
            final View botScrim,
            final View topOverlayBar,
            final View bioCardWrap,
            final View worksSectionWrap,
            final Rect targetBoundsInWindow,
            final Runnable onDone) {
        int[] rootLoc = new int[2];
        int[] heroLoc = new int[2];
        root.getLocationInWindow(rootLoc);
        heroBox.getLocationInWindow(heroLoc);

        final float startL = heroLoc[0] - rootLoc[0];
        final float startT = heroLoc[1] - rootLoc[1];
        final float startR = startL + Math.max(1f, heroBox.getWidth());
        final float startB = startT + Math.max(1f, heroBox.getHeight());

        final float endL = targetBoundsInWindow.left - rootLoc[0];
        final float endT = targetBoundsInWindow.top - rootLoc[1];
        final float endR = targetBoundsInWindow.right - rootLoc[0];
        final float endB = targetBoundsInWindow.bottom - rootLoc[1];
        final float endCorner = Math.min(endR - endL, endB - endT) * 0.5f;

        heroBox.setVisibility(View.INVISIBLE);
        morphView.setVisibility(View.VISIBLE);
        morphView.updateFrame(startL, startT, startR, startB, 0f, 0f, 1f);

        ValueAnimator va = ValueAnimator.ofFloat(0f, 1f);
        va.setDuration(AVATAR_COLLAPSE_DURATION_MS);
        va.setInterpolator(
                Build.VERSION.SDK_INT >= 21
                        ? new android.view.animation.PathInterpolator(0.22f, 1.0f, 0.36f, 1.0f)
                        : MotionTokens.createAccelerateInterpolator());
        va.addUpdateListener(
                anim -> {
                    float t = (Float) anim.getAnimatedValue();
                    float inv = 1f - t;
                    float l = startL + (endL - startL) * t;
                    float top = startT + (endT - startT) * t;
                    float r = startR + (endR - startR) * t;
                    float b = startB + (endB - startB) * t;
                    float radius = endCorner * t;
                    float rimA = Math.max(0f, Math.min(1f, (t - 0.45f) / 0.55f));
                    float scrimA = Math.max(0f, 1f - t * 2.2f);
                    morphView.updateFrame(l, top, r, b, radius, rimA, scrimA);

                    rootCanvasDrawable.setAlpha(Math.round(inv * 255f));
                    float fade = Math.max(0f, 1f - t * 2.4f);
                    heroBottomRow.setAlpha(fade);
                    botScrim.setAlpha(fade);
                    topOverlayBar.setAlpha(fade);
                    bioCardWrap.setAlpha(fade);
                    worksSectionWrap.setAlpha(fade);
                });
        va.addListener(
                new android.animation.AnimatorListenerAdapter() {
                    @Override
                    public void onAnimationEnd(android.animation.Animator animation) {
                        morphView.setVisibility(View.GONE);
                        if (onDone != null) onDone.run();
                    }
                });
        va.start();
        return va;
    }

    private static int computeHeroHeightPx(MainActivity a, int winW, int winH) {
        if (winW > winH && winH < a.dp(500)) {
            return Math.min(Math.max(Math.round(winH * 0.66f), a.dp(220)), a.dp(300));
        }
        if (winW >= a.dp(640)) {
            return winW >= winH
                    ? Math.min(Math.max(Math.round(winW * 0.44f), a.dp(340)), a.dp(470))
                    : Math.min(Math.max(Math.round(winW * 0.60f), a.dp(390)), a.dp(520));
        }
        return Math.min(Math.max(Math.round(winW * 1.12f), a.dp(370)), Math.round(winH * 0.56f));
    }

    private static void renderBioCard(
            final MainActivity a,
            final LinearLayout host,
            final MobileCastAvatarService.ActorProfileDetail d,
            final boolean isLoading,
            final boolean[] bioExpanded,
            final Runnable rerender) {
        host.removeAllViews();
        LinearLayout card = a.vertical();
        card.setPadding(a.dp(16), a.dp(15), a.dp(16), a.dp(15));
        GradientDrawable bg = a.bg(CARD_BG, 18);
        bg.setStroke(MobileTheme.hairlinePx(a), 0x1FFFFFFF);
        card.setBackground(bg);

        TextView titleTv = a.text("个人资料", 16f, Color.WHITE);
        titleTv.setTypeface(null, Typeface.BOLD);
        card.addView(titleTv);
        a.gap(card, 11);

        // 1. Structured full-width rows: 身份 / 出生 / 出生地 / 毕业院校
        List<int[]> rowIcons = new ArrayList<>(4);
        List<String[]> rowPairs = new ArrayList<>(4);
        if (!d.profession.isEmpty()) {
            rowIcons.add(new int[] {MobileIcons.IC_LIBRARY});
            rowPairs.add(new String[] {"身份", d.profession});
        }
        if (!d.birthday.isEmpty()) {
            rowIcons.add(new int[] {MobileIcons.IC_HISTORY});
            rowPairs.add(new String[] {"出生", d.birthday});
        }
        if (!d.birthplace.isEmpty()) {
            rowIcons.add(new int[] {MobileIcons.IC_DISCOVER});
            rowPairs.add(new String[] {"出生地", d.birthplace});
        }
        if (!d.almaMater.isEmpty()) {
            rowIcons.add(new int[] {MobileIcons.IC_STAR});
            rowPairs.add(new String[] {"毕业院校", d.almaMater});
        }

        for (int i = 0; i < rowPairs.size(); i++) {
            LinearLayout row = a.row();
            row.setGravity(Gravity.TOP);
            if (i > 0) {
                LinearLayout.LayoutParams rlp = new LinearLayout.LayoutParams(-1, -2);
                rlp.topMargin = a.dp(6.5f);
                row.setLayoutParams(rlp);
            }
            MobileIcons.IconView ic =
                    MobileIcons.create(a, rowIcons.get(i)[0], 13.5f, 0xFF4D9BFF);
            LinearLayout.LayoutParams ilp = new LinearLayout.LayoutParams(a.dp(15), a.dp(18));
            ilp.rightMargin = a.dp(8);
            row.addView(ic, ilp);

            TextView kTv = a.text(rowPairs.get(i)[0] + "：", 12.8f, 0x99CBD5E1);
            kTv.setTypeface(null, Typeface.BOLD);
            row.addView(kTv);

            TextView vTv = a.text(rowPairs.get(i)[1], 12.8f, 0xFFF1F5F9);
            vTv.setMaxLines(2);
            vTv.setEllipsize(TextUtils.TruncateAt.END);
            row.addView(vTv, new LinearLayout.LayoutParams(0, -2, 1f));
            card.addView(row);
        }

        // 2. 2-Column Metric Pills Grid: 身高 / 体重 / 三围 / 血型 / 星座 / MBTI
        List<String[]> metrics = new ArrayList<>(6);
        List<Integer> metricIcons = new ArrayList<>(6);
        if (!d.height.isEmpty()) {
            metrics.add(new String[] {"身高", d.height});
            metricIcons.add(MobileIcons.IC_SLIDERS);
        }
        if (!d.weight.isEmpty()) {
            metrics.add(new String[] {"体重", d.weight});
            metricIcons.add(MobileIcons.IC_SPARKLE);
        }
        if (!d.measurements.isEmpty()) {
            metrics.add(new String[] {"三围", d.measurements});
            metricIcons.add(MobileIcons.IC_LIBRARY);
        }
        if (!d.bloodType.isEmpty()) {
            metrics.add(new String[] {"血型", d.bloodType});
            metricIcons.add(MobileIcons.IC_HEART_FILLED);
        }
        if (!d.constellation.isEmpty()) {
            metrics.add(new String[] {"星座", d.constellation});
            metricIcons.add(MobileIcons.IC_SPARKLE);
        }
        if (!d.mbti.isEmpty()) {
            metrics.add(new String[] {"MBTI", d.mbti});
            metricIcons.add(MobileIcons.IC_STAR);
        }

        if (!metrics.isEmpty()) {
            a.gap(card, 10);
            for (int i = 0; i < metrics.size(); i += 2) {
                LinearLayout pRow = a.row();
                LinearLayout leftPill =
                        buildMetricPill(a, metricIcons.get(i), metrics.get(i)[0], metrics.get(i)[1]);
                LinearLayout.LayoutParams lLp = new LinearLayout.LayoutParams(0, a.dp(32), 1f);
                lLp.rightMargin = a.dp(8);
                pRow.addView(leftPill, lLp);

                if (i + 1 < metrics.size()) {
                    LinearLayout rightPill =
                            buildMetricPill(
                                    a,
                                    metricIcons.get(i + 1),
                                    metrics.get(i + 1)[0],
                                    metrics.get(i + 1)[1]);
                    pRow.addView(rightPill, new LinearLayout.LayoutParams(0, a.dp(32), 1f));
                } else {
                    pRow.addView(new View(a), new LinearLayout.LayoutParams(0, a.dp(32), 1f));
                }
                LinearLayout.LayoutParams prLp = new LinearLayout.LayoutParams(-1, -2);
                if (i > 0) prLp.topMargin = a.dp(6);
                card.addView(pRow, prLp);
            }
        }

        // 3. Biography paragraph + 4-line collapsible toggle
        a.gap(card, 11);
        String bioText =
                !d.biography.isEmpty()
                        ? d.biography
                        : (isLoading
                                ? "正在检索演员个人简介与代表作品…"
                                : "暂无更多文字简介，可在下方按时间、热度或评分浏览参演作品。");
        TextView bioTv = a.text(bioText, 13.5f, 0xC2E2E8F0);
        bioTv.setLineSpacing(a.dp(4f), 1.04f);
        boolean canExpand = !d.biography.isEmpty() && d.biography.length() > 86;
        if (canExpand && !bioExpanded[0]) {
            bioTv.setMaxLines(4);
            bioTv.setEllipsize(TextUtils.TruncateAt.END);
        }
        card.addView(bioTv, new LinearLayout.LayoutParams(-1, -2));

        if (canExpand) {
            a.gap(card, 8);
            LinearLayout expRow = a.row();
            expRow.setGravity(Gravity.CENTER_VERTICAL);
            TextView expTv =
                    a.text(
                            bioExpanded[0] ? "收起简介" : "展开全部简介",
                            12.5f,
                            0xFF4D9BFF);
            expTv.setTypeface(null, Typeface.BOLD);
            expRow.addView(expTv);

            MobileIcons.IconView chev =
                    MobileIcons.create(
                            a, MobileIcons.IC_CHEVRON_DOWN, 12f, 0xFF4D9BFF);
            chev.setRotation(bioExpanded[0] ? 180f : 0f);
            LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(a.dp(12), a.dp(12));
            clp.leftMargin = a.dp(4);
            expRow.addView(chev, clp);

            MobileMotion.bindPress(expRow, 0.96f);
            expRow.setOnClickListener(
                    v -> {
                        bioExpanded[0] = !bioExpanded[0];
                        rerender.run();
                    });
            card.addView(expRow, new LinearLayout.LayoutParams(-2, -2));
        }

        host.addView(card, new LinearLayout.LayoutParams(-1, -2));
    }

    private static LinearLayout buildMetricPill(
            MainActivity a, int iconId, String label, String value) {
        LinearLayout pill = a.row();
        pill.setGravity(Gravity.CENTER_VERTICAL);
        pill.setPadding(a.dp(10), 0, a.dp(10), 0);
        GradientDrawable bg = a.bg(0x0EFFFFFF, 9);
        bg.setStroke(1, 0x1AFFFFFF);
        pill.setBackground(bg);

        MobileIcons.IconView ic = MobileIcons.create(a, iconId, 12f, 0xFF4D9BFF);
        LinearLayout.LayoutParams ilp = new LinearLayout.LayoutParams(a.dp(13), a.dp(13));
        ilp.rightMargin = a.dp(6);
        pill.addView(ic, ilp);

        TextView kTv = a.text(label, 11.5f, 0x8CE2E8F0);
        kTv.setTypeface(null, Typeface.BOLD);
        LinearLayout.LayoutParams klp = new LinearLayout.LayoutParams(-2, -2);
        klp.rightMargin = a.dp(6);
        pill.addView(kTv, klp);

        TextView vTv = a.text(value, 12f, Color.WHITE);
        vTv.setTypeface(null, Typeface.BOLD);
        vTv.setSingleLine(true);
        vTv.setEllipsize(TextUtils.TruncateAt.END);
        pill.addView(vTv, new LinearLayout.LayoutParams(0, -2, 1f));
        return pill;
    }

    private static void renderWorksSection(
            final MainActivity a,
            final LinearLayout host,
            final MobileCastAvatarService.ActorProfileDetail d,
            final boolean isLoading,
            final int[] activeSort,
            final int contentW,
            final Cms.Site originSite,
            final Cms.Video originVideo,
            final Runnable rerender) {
        host.removeAllViews();

        // Header: 个人作品 N + Segmented [ 时间 | 热度 | 评分 ]
        LinearLayout header = a.row();
        header.setGravity(Gravity.CENTER_VERTICAL);
        header.setPadding(0, 0, 0, a.dp(14));

        TextView wTitle = a.text("个人作品", 18.5f, Color.WHITE);
        wTitle.setTypeface(null, Typeface.BOLD);
        header.addView(wTitle);

        TextView countTv =
                a.text(
                        d.works.isEmpty() ? "" : ("  " + d.works.size()),
                        13f,
                        0x8CE2E8F0);
        countTv.setTypeface(null, Typeface.BOLD);
        header.addView(countTv, new LinearLayout.LayoutParams(0, -2, 1f));

        LinearLayout sortBar = a.row();
        sortBar.setTag("actor-works-sort-bar");
        sortBar.setGravity(Gravity.CENTER_VERTICAL);
        sortBar.setPadding(a.dp(3), a.dp(3), a.dp(3), a.dp(3));
        GradientDrawable sbBg = a.bg(0xFF171A23, 999);
        sbBg.setStroke(1, 0x22FFFFFF);
        sortBar.setBackground(sbBg);

        String[] sortLabels = {"时间", "热度", "评分"};
        int[] sortModes = {
            MobileCastAvatarService.SORT_TIME,
            MobileCastAvatarService.SORT_HOT,
            MobileCastAvatarService.SORT_RATING
        };
        for (int i = 0; i < sortLabels.length; i++) {
            final int mode = sortModes[i];
            boolean sel = (activeSort[0] == mode);
            TextView chip = a.text(sortLabels[i], 12f, sel ? Color.WHITE : 0x99CBD5E1);
            chip.setTypeface(null, sel ? Typeface.BOLD : Typeface.NORMAL);
            chip.setPadding(a.dp(12), a.dp(5), a.dp(12), a.dp(5));
            if (sel) {
                GradientDrawable cBg = a.bg(0xFF2D3344, 999);
                cBg.setStroke(1, 0x2EFFFFFF);
                chip.setBackground(cBg);
            }
            MobileMotion.bindPress(chip, 0.95f);
            chip.setOnClickListener(
                    v -> {
                        if (activeSort[0] == mode) return;
                        v.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP);
                        activeSort[0] = mode;
                        rerender.run();
                    });
            sortBar.addView(chip, new LinearLayout.LayoutParams(-2, -2));
        }
        header.addView(sortBar, new LinearLayout.LayoutParams(-2, -2));
        host.addView(header, new LinearLayout.LayoutParams(-1, -2));

        List<MobileCastAvatarService.ActorWorkItem> sorted =
                MobileCastAvatarService.sortWorks(d.works, activeSort[0]);
        if (sorted.isEmpty()) {
            LinearLayout emptyCard = a.vertical();
            emptyCard.setGravity(Gravity.CENTER);
            emptyCard.setPadding(a.dp(18), a.dp(28), a.dp(18), a.dp(28));
            GradientDrawable eBg = a.bg(CARD_BG, 16);
            eBg.setStroke(MobileTheme.hairlinePx(a), 0x1FFFFFFF);
            emptyCard.setBackground(eBg);
            TextView msg =
                    a.text(
                            isLoading
                                    ? "正在同步参演电影与剧集作品海报墙…"
                                    : (a.privateMode
                                            ? "隐私空间下已停用外部作品库联网检索"
                                            : "暂未检索到公开作品记录"),
                            13f,
                            0x99CBD5E1);
            msg.setGravity(Gravity.CENTER);
            emptyCard.addView(msg);
            host.addView(emptyCard, new LinearLayout.LayoutParams(-1, -2));
            return;
        }

        int cols = contentW >= a.dp(820) ? 5 : (contentW >= a.dp(560) ? 4 : 3);
        int gapPx = contentW >= a.dp(560) ? a.dp(14) : a.dp(10);
        int cellW = Math.max(a.dp(86), (contentW - gapPx * (cols - 1)) / cols);
        int posterH = Math.round(cellW * 1.48f);

        for (int i = 0; i < sorted.size(); i += cols) {
            LinearLayout row = a.row();
            for (int c = 0; c < cols; c++) {
                int idx = i + c;
                LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, -2, 1f);
                if (c > 0) lp.leftMargin = gapPx;
                if (idx < sorted.size()) {
                    final MobileCastAvatarService.ActorWorkItem work = sorted.get(idx);
                    row.addView(
                            buildWorkPosterCard(a, work, posterH, originSite, originVideo),
                            lp);
                } else {
                    row.addView(new View(a), lp);
                }
            }
            LinearLayout.LayoutParams rLp = new LinearLayout.LayoutParams(-1, -2);
            rLp.bottomMargin = a.dp(16);
            host.addView(row, rLp);
        }
    }

    private static View buildWorkPosterCard(
            final MainActivity a,
            final MobileCastAvatarService.ActorWorkItem work,
            final int posterH,
            final Cms.Site originSite,
            final Cms.Video originVideo) {
        LinearLayout col = a.vertical();

        final FrameLayout posterBox = new FrameLayout(a);
        posterBox.setBackground(a.bg(0xFF171B26, 12));
        if (Build.VERSION.SDK_INT >= 21) {
            posterBox.setOutlineProvider(ViewOutlineProvider.BACKGROUND);
            UiCompat.setClipToOutline(posterBox, true);
        }

        // Fallback title monogram when poster hasn't hydrated yet
        TextView phTv =
                a.text(
                        work.title.isEmpty() ? "" : work.title.substring(0, 1),
                        24f,
                        0x33FFFFFF);
        phTv.setTypeface(null, Typeface.BOLD);
        posterBox.addView(phTv, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));

        ImageView posterImg = new ImageView(a);
        posterImg.setScaleType(ImageView.ScaleType.CENTER_CROP);
        posterBox.addView(posterImg, new FrameLayout.LayoutParams(-1, -1));

        Cms.Video workVideo = toTargetVideo(work, originVideo);
        if (!work.posterUrl.isEmpty()) {
            a.poster(work.posterUrl, posterImg);
        } else if (!a.privateMode) {
            ImageLoader.posterWithTitleFallback(a, workVideo, posterImg, true, a.dp(220), posterH);
        }

        // Top-right Year badge ("2024") matching Image 3
        if (!work.year.isEmpty()) {
            TextView yrBadge = a.text(work.year, 10.8f, Color.WHITE);
            yrBadge.setTypeface(null, Typeface.BOLD);
            yrBadge.setPadding(a.dp(7), a.dp(2.5f), a.dp(7), a.dp(2.5f));
            GradientDrawable yrBg = a.bg(0xBA0E1118, 999);
            yrBg.setStroke(1, 0x24FFFFFF);
            yrBadge.setBackground(yrBg);
            FrameLayout.LayoutParams yLp =
                    new FrameLayout.LayoutParams(-2, -2, Gravity.TOP | Gravity.RIGHT);
            yLp.setMargins(0, a.dp(6), a.dp(6), 0);
            posterBox.addView(yrBadge, yLp);
        }

        // Bottom-left Star Rating badge ("★ 8.9") matching Image 3
        if (work.rating > 0.05) {
            LinearLayout ratePill = a.row();
            ratePill.setGravity(Gravity.CENTER_VERTICAL);
            ratePill.setPadding(a.dp(6.5f), a.dp(2.5f), a.dp(7.5f), a.dp(2.5f));
            GradientDrawable rtBg = a.bg(0xC40D1017, 999);
            rtBg.setStroke(1, 0x24FFFFFF);
            ratePill.setBackground(rtBg);

            MobileIcons.IconView starIc =
                    MobileIcons.create(a, MobileIcons.IC_STAR, 10.5f, 0xFFFBBF24);
            starIc.setFilled(true);
            LinearLayout.LayoutParams slp = new LinearLayout.LayoutParams(a.dp(10.5f), a.dp(10.5f));
            slp.rightMargin = a.dp(3);
            ratePill.addView(starIc, slp);

            TextView rtTv =
                    a.text(
                            String.format(Locale.US, "%.1f", work.rating),
                            10.8f,
                            Color.WHITE);
            rtTv.setTypeface(null, Typeface.BOLD);
            ratePill.addView(rtTv);

            FrameLayout.LayoutParams rLp =
                    new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM | Gravity.LEFT);
            rLp.setMargins(a.dp(6), 0, 0, a.dp(6));
            posterBox.addView(ratePill, rLp);
        }

        // 1px 10% pure white crisp image outline (better-ui)
        View rim = new View(a);
        GradientDrawable rimBg = new GradientDrawable();
        rimBg.setColor(Color.TRANSPARENT);
        rimBg.setCornerRadius(a.dp(12f));
        rimBg.setStroke(1, 0x1AFFFFFF);
        rim.setBackground(rimBg);
        posterBox.addView(rim, new FrameLayout.LayoutParams(-1, -1));

        col.addView(posterBox, new LinearLayout.LayoutParams(-1, posterH));

        TextView titleTv = a.text(work.title, 13.2f, 0xFFF8FAFC);
        titleTv.setTypeface(null, Typeface.BOLD);
        titleTv.setSingleLine(true);
        titleTv.setEllipsize(TextUtils.TruncateAt.END);
        titleTv.setPadding(a.dp(1), a.dp(6), a.dp(1), 0);
        col.addView(titleTv);

        TextView roleTv = a.text(work.formattedSubtitle(), 11.2f, 0x8CE2E8F0);
        roleTv.setSingleLine(true);
        roleTv.setEllipsize(TextUtils.TruncateAt.END);
        roleTv.setPadding(a.dp(1), a.dp(2), a.dp(1), 0);
        col.addView(roleTv);

        MobileMotion.bindPress(col, 0.96f);
        col.setOnClickListener(
                v -> openActorWorkDetail(a, work, workVideo, originSite, originVideo, posterBox));
        return col;
    }

    private static Cms.Video toTargetVideo(
            MobileCastAvatarService.ActorWorkItem work, Cms.Video originVideo) {
        if (originVideo != null
                && originVideo.title != null
                && sameWorkTitle(originVideo.title, work.title)) {
            return originVideo;
        }
        Cms.Video v = new Cms.Video();
        v.id = work.id.isEmpty() ? ("actor-work:" + work.title) : work.id;
        v.title = work.title;
        v.poster = work.posterUrl;
        v.year = work.year;
        v.genre =
                work.category == MobileCastAvatarService.WORK_CAT_VARIETY
                        ? "综艺"
                        : (work.category == MobileCastAvatarService.WORK_CAT_SERIES ? "剧集" : "电影");
        if (work.rating > 0.05) {
            v.remarks = String.format(Locale.US, "豆瓣 %.1f", work.rating);
        }
        return v;
    }

    private static void openActorWorkDetail(
            MainActivity a,
            MobileCastAvatarService.ActorWorkItem work,
            Cms.Video targetVideo,
            Cms.Site originSite,
            Cms.Video originVideo,
            View sourcePosterView) {
        if (originSite != null
                && originVideo != null
                && originVideo.title != null
                && sameWorkTitle(originVideo.title, work.title)) {
            // The live origin Detail screen is already active underneath this overlay!
            if (handleBackPressed(a)) {
                return;
            }
            MobilePosterTransition.openDetailFromCard(
                    a, originSite, originVideo, sourcePosterView, 12f, false);
            return;
        }
        dismissImmediately(a);
        // Open directly into Detail using the zero-config Curated Sentinel, which automatically
        // queries the user's configured subscription sites and resolves playable routes & episodes!
        MobilePosterTransition.openDetailFromCard(
                a,
                MobileCuratedDiscovery.curatedSiteSentinel(),
                targetVideo,
                sourcePosterView,
                12f,
                false);
    }

    private static MobileCastAvatarService.ActorProfileDetail buildSeedProfile(
            MobileCastAvatarService.CastMember seed, Cms.Video originVideo) {
        List<MobileCastAvatarService.ActorHeroPhoto> seedPhotos = new ArrayList<>(1);
        String hd = MobileCastAvatarService.upgradeToHdPhotoUrl(seed.avatarUrl, true);
        if (!hd.isEmpty()) {
            seedPhotos.add(new MobileCastAvatarService.ActorHeroPhoto(hd, 720, 1020, "seed", 0.05));
        }
        List<MobileCastAvatarService.ActorWorkItem> seedWorks = new ArrayList<>(1);
        if (originVideo != null && originVideo.title != null && !originVideo.title.trim().isEmpty()) {
            seedWorks.add(workFromOriginVideo(seed, originVideo));
        }
        return new MobileCastAvatarService.ActorProfileDetail(
                seed.name,
                MobileCastAvatarService.chineseNameToStandardPinyin(seed.name, ""),
                seed.role.contains("导演") ? "导演" : "演员",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                MobileCastAvatarService.normalizePortraitUrl(seed.avatarUrl),
                seedPhotos,
                seedWorks);
    }

    private static MobileCastAvatarService.ActorProfileDetail ensureOriginWorkIncluded(
            MobileCastAvatarService.ActorProfileDetail d,
            MobileCastAvatarService.CastMember seed,
            Cms.Video originVideo) {
        if (originVideo == null
                || originVideo.title == null
                || originVideo.title.trim().isEmpty()) {
            return d;
        }
        for (MobileCastAvatarService.ActorWorkItem w : d.works) {
            if (sameWorkTitle(w.title, originVideo.title)) return d;
        }
        List<MobileCastAvatarService.ActorWorkItem> merged = new ArrayList<>(d.works.size() + 1);
        merged.addAll(d.works);
        merged.add(workFromOriginVideo(seed, originVideo));
        return new MobileCastAvatarService.ActorProfileDetail(
                d.actorName,
                d.foreignSubtitle,
                d.profession,
                d.birthday,
                d.birthplace,
                d.almaMater,
                d.height,
                d.weight,
                d.measurements,
                d.bloodType,
                d.constellation,
                d.mbti,
                d.biography,
                d.avatarUrl,
                d.heroPhotos,
                merged);
    }

    private static MobileCastAvatarService.ActorWorkItem workFromOriginVideo(
            MobileCastAvatarService.CastMember seed, Cms.Video v) {
        int cat =
                (v.lines != null && !v.lines.isEmpty() && v.lines.get(0).episodes.size() > 1)
                        ? MobileCastAvatarService.WORK_CAT_SERIES
                        : MobileCastAvatarService.WORK_CAT_MOVIE;
        return new MobileCastAvatarService.ActorWorkItem(
                v.id == null ? ("origin:" + v.title) : v.id,
                v.title.trim(),
                seed.role.isEmpty() ? "主演" : seed.role,
                v.poster == null ? "" : v.poster,
                v.year == null ? "" : v.year,
                v.year == null ? "" : v.year,
                50.0,
                0.0,
                cat);
    }

    private static boolean sameWorkTitle(String a, String b) {
        if (a == null || b == null) return false;
        String ca = SeasonParser.stripSeriesEditionSuffix(a).replaceAll("\\s+", "");
        String cb = SeasonParser.stripSeriesEditionSuffix(b).replaceAll("\\s+", "");
        return !ca.isEmpty() && ca.equalsIgnoreCase(cb);
    }
}
