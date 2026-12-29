package com.pilipala.marcomovie;

import android.animation.ValueAnimator;
import android.graphics.Outline;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

/** The player owns the space above this overlay. The poster beneath it stays stationary. */
final class InlineDetailSheet extends ViewGroup {
    static final long ENTRANCE_MORPH_DURATION_MS = 560L;
    private static final int OPEN = 0, HALF = 1, DOCK = 2;
    private final MainActivity activity;
    private final TextView title;
    private final FrameLayout titleHeader;
    private final MobileArtisticTitleView artisticTitle;
    private final LinearLayout panel;
    private final FrameLayout companionHeaderHost;
    private final FrameLayout grip;
    final ScrollView contentScroll;
    private final int touchSlop;
    private final int[] stops = new int[3];
    private int stop = OPEN;
    private float top;
    private int dockInset, dockBottom, dockClearance;
    private int postureBottomInsetPx = -1;
    private float entranceOriginYPx = Float.NaN;
    private boolean entering,
            animateNextEnter,
            enterAnimActive,
            dragging,
            fromGrip,
            tracking,
            horizontal;
    private float downX, downY, lastY;
    private ValueAnimator animation;
    private VelocityTracker velocity;

    InlineDetailSheet(MainActivity a, TextView posterTitle) {
        super(a);
        activity = a;
        title = posterTitle;
        touchSlop = ViewConfiguration.get(a).getScaledTouchSlop();
        setTag("detail-inline-overlay");
        MobileTheme.Palette colors = MobileTheme.of(a);

        panel = a.vertical();
        panel.setTag("detail-inline-panel");
        panel.setBackgroundColor(0xFF0E1118);
        panel.setOutlineProvider(
                new ViewOutlineProvider() {
                    @Override
                    public void getOutline(View v, Outline outline) {
                        int bottom =
                                Math.min(v.getHeight(), getHeight() - Math.round(top) - dockBottom);
                        outline.setRoundRect(
                                dockInset,
                                0,
                                v.getWidth() - dockInset,
                                Math.max(1, bottom),
                                a.dp(0));
                    }
                });
        panel.setClipToOutline(true);
        addView(panel);

        // Pull-down collapse is intentionally disabled: lower companion deck stays permanently
        // pinned directly beneath the inline mini-player for rock-solid scrolling & zero accidental
        // tucking. Keep hidden grip view only for structural compatibility.
        grip = new FrameLayout(a);
        grip.setFocusable(false);
        grip.setTag("detail-inline-grip");
        grip.setVisibility(View.GONE);
        panel.addView(grip, new LinearLayout.LayoutParams(-1, 0));

        companionHeaderHost = new FrameLayout(a);
        companionHeaderHost.setTag("detail-inline-companion-host");
        panel.addView(companionHeaderHost, new LinearLayout.LayoutParams(-1, -2));

        contentScroll = new ScrollView(a);
        contentScroll.setFillViewport(true);
        contentScroll.setVerticalScrollBarEnabled(false);
        try {
            contentScroll.setClipChildren(false);
            contentScroll.setClipToPadding(false);
        } catch (LinkageError ignored) {
        }
        panel.addView(contentScroll, new LinearLayout.LayoutParams(-1, 0, 1f));

        // Compact header kept hidden in seamless HarmonyOS Companion Mode (title lives in
        // companionHeaderHost)
        titleHeader = new FrameLayout(a);
        titleHeader.setTag("detail-inline-title-header");
        titleHeader.setVisibility(View.GONE);
        artisticTitle = new MobileArtisticTitleView(a);
        artisticTitle.setTag("detail-inline-artistic-title");
        artisticTitle.setVisibility(View.GONE);
        titleHeader.addView(artisticTitle, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));

        title.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
        title.setContentDescription(title.getText());
        title.setBackground(null);
        if (title.getParent() instanceof ViewGroup) {
            ((ViewGroup) title.getParent()).removeView(title);
        }
        titleHeader.addView(title, new FrameLayout.LayoutParams(-1, -2, Gravity.CENTER));
        addView(titleHeader);
    }

    /**
     * Configures the vertical emergence origin (in sheet-local coordinates, e.g. the Play button's
     * pre-transition top edge) so the lower companion panel blooms smoothly out of the Play button
     * on 120Hz GPU transforms.
     */
    void setEntranceOriginY(float originYPx) {
        this.entranceOriginYPx = originYPx;
    }

    /** Updates the companion panel surface color to match the active poster's extended floor tone. */
    void setSurfaceColor(int color) {
        if (panel != null) {
            panel.setBackgroundColor(color | 0xFF000000);
        }
    }

    /** Mounts the HarmonyOS Editorial Companion Header + 4-Slot Spatial Control Bar above the episode list. */
    void setCompanionHeader(View headerView) {
        companionHeaderHost.removeAllViews();
        if (headerView != null) {
            if (headerView.getParent() instanceof ViewGroup) {
                ((ViewGroup) headerView.getParent()).removeView(headerView);
            }
            companionHeaderHost.addView(headerView, new FrameLayout.LayoutParams(-1, -2));
        }
        requestLayout();
    }

    /**
     * Updates sheet safe insets, snap stops, and bounds cleanly on fold/rotation/split-screen
     * posture changes without detaching {@code lowerBody} or resetting {@code contentScroll} Y.
     */
    void applyPostureSpec(MobilePostureLayout.Spec spec) {
        if (spec != null) {
            postureBottomInsetPx =
                    Math.max(0, Math.max(spec.combinedSafeInsetsPx.bottom, spec.bottomDockPx));
            int hPad = Math.max(activity.dp(12), spec.horizontalMarginPx);
            titleHeader.setPadding(hPad, activity.dp(8), hPad, activity.dp(8));
            int maxW =
                    Math.min(
                            activity.dp(260),
                            Math.max(activity.dp(140), spec.windowWidthPx - hPad * 2));
            artisticTitle.configureLayout(
                    maxW,
                    activity.dp(42),
                    true,
                    true,
                    MobileTheme.of(activity).isDark,
                    spec.fontScale,
                    MobileMotion.isReduced(activity));
        } else {
            postureBottomInsetPx = -1;
        }
        requestLayout();
        if (panel != null && getWidth() > 0 && getHeight() > 0) {
            panel.invalidateOutline();
        }
    }

    void bindArtisticTitle(
            MainActivity a,
            MobileClearLogoResolver.LogoRequest req,
            String displayWork,
            String genreHint) {
        String clean = displayWork == null ? "" : displayWork.trim();
        syncTitleText(clean);
        if (clean.isEmpty()) {
            artisticTitle.setVisibility(View.GONE);
            title.setVisibility(View.VISIBLE);
            return;
        }
        title.setVisibility(View.GONE);
        artisticTitle.setVisibility(View.VISIBLE);
        artisticTitle.bindWork(a, req, clean, genreHint);
        requestLayout();
    }

    void syncTitleText(String workTitle) {
        String clean = workTitle == null ? "" : workTitle.trim();
        title.setText(clean);
        title.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
        title.setContentDescription(clean);
        titleHeader.setContentDescription(clean);
    }

    void open(View body) {
        open(body, false);
    }

    void open(View body, boolean animateEntrance) {
        cancelMotion();
        entering = true;
        animateNextEnter = animateEntrance;
        stop = OPEN;
        if (body.getParent() instanceof ViewGroup && body.getParent() != contentScroll) {
            ((ViewGroup) body.getParent()).removeView(body);
        }
        if (body.getParent() != contentScroll) {
            contentScroll.addView(body, new ScrollView.LayoutParams(-1, -2));
            contentScroll.scrollTo(0, 0);
        }
        setVisibility(VISIBLE);
        requestLayout();
    }

    void close(View body) {
        cancelMotion();
        releaseTouch();
        contentScroll.removeView(body);
        setVisibility(GONE);
    }

    @Override
    protected void onMeasure(int widthSpec, int heightSpec) {
        int w = Math.max(0, MeasureSpec.getSize(widthSpec));
        int h = Math.max(0, MeasureSpec.getSize(heightSpec));
        setMeasuredDimension(w, h);
        int width = MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY);
        int headerH =
                titleHeader.getVisibility() == View.VISIBLE ? Math.max(0, h - activity.dp(48)) : 0;
        titleHeader.measure(width, MeasureSpec.makeMeasureSpec(headerH, MeasureSpec.AT_MOST));
        int reserved =
                titleHeader.getVisibility() == View.VISIBLE ? titleHeader.getMeasuredHeight() : 0;
        panel.measure(
                width, MeasureSpec.makeMeasureSpec(Math.max(0, h - reserved), MeasureSpec.EXACTLY));
    }

    @Override
    protected void onLayout(boolean changed, int l, int t, int r, int b) {
        int w = getWidth();
        int h = getHeight();
        if (w <= 0 || h <= 0) {
            return;
        }
        int titleH =
                titleHeader.getVisibility() == View.VISIBLE
                        ? Math.max(0, Math.min(h, titleHeader.getMeasuredHeight()))
                        : 0;
        int panelH = Math.max(0, panel.getMeasuredHeight());
        panel.layout(0, 0, w, panelH);
        titleHeader.layout(0, 0, w, titleH);
        int bottomSafe =
                postureBottomInsetPx >= 0 ? postureBottomInsetPx : activity.navigationBarHeight();
        dockClearance = Math.max(0, bottomSafe) + activity.dp(8);
        int gripH = Math.max(activity.dp(36), grip.getHeight());
        int dock = Math.max(titleH, h - gripH - dockClearance);
        boolean resized = stops[OPEN] != titleH || stops[DOCK] != dock;
        stops[OPEN] = titleH;
        stops[DOCK] = dock;
        stops[HALF] = titleH + Math.round(Math.max(0, dock - titleH) * 0.48f);
        if (entering) {
            entering = false;
            boolean shouldAnimate = animateNextEnter && !MobileMotion.isReduced(activity);
            animateNextEnter = false;
            float requestedOriginY = entranceOriginYPx;
            entranceOriginYPx = Float.NaN;
            if (shouldAnimate) {
                cancelMotion();
                final float endY = stops[OPEN];
                final float startY =
                        !Float.isNaN(requestedOriginY)
                                ? Math.max(
                                        endY + activity.dp(72),
                                        Math.min(h * 0.68f, requestedOriginY))
                                : Math.min(stops[DOCK], endY + activity.dp(128));
                top = endY;
                dockInset = 0;
                dockBottom = 0;
                contentScroll.setAlpha(1f);
                panel.setPivotX(w * 0.5f);
                panel.setPivotY(0f);
                panel.setTranslationY(startY);
                panel.setScaleX(0.93f);
                panel.setScaleY(0.88f);
                panel.setAlpha(0.38f);
                panel.setLayerType(View.LAYER_TYPE_HARDWARE, null);
                titleHeader.setAlpha(1f);
                final ValueAnimator enterAnim = ValueAnimator.ofFloat(0f, 1f);
                enterAnim.setDuration(ENTRANCE_MORPH_DURATION_MS);
                enterAnim.setStartDelay(28L);
                enterAnim.setInterpolator(
                        new android.view.animation.PathInterpolator(0.20f, 1.0f, 0.32f, 1.0f));
                enterAnim.addUpdateListener(
                        v -> {
                            float frac = (Float) v.getAnimatedValue();
                            float curEndY = stops[OPEN];
                            panel.setTranslationY(startY + (curEndY - startY) * frac);
                            panel.setScaleX(0.93f + 0.07f * frac);
                            panel.setScaleY(0.88f + 0.12f * frac);
                            panel.setAlpha(0.38f + 0.62f * frac);
                        });
                enterAnim.addListener(
                        new android.animation.AnimatorListenerAdapter() {
                            @Override
                            public void onAnimationEnd(android.animation.Animator anim) {
                                enterAnimActive = false;
                                if (animation == anim) animation = null;
                                resetPanelTransform();
                                position(stops[OPEN]);
                            }

                            @Override
                            public void onAnimationCancel(android.animation.Animator anim) {
                                enterAnimActive = false;
                                if (animation == anim) animation = null;
                                resetPanelTransform();
                                position(stops[OPEN]);
                            }
                        });
                enterAnimActive = true;
                animation = enterAnim;
                // Anchor clock to the first committed UI frame so player surface init never eats
                // the opening half of the bloom choreography.
                UiCompat.postOnAnimation(
                        panel,
                        () -> {
                            if (animation != enterAnim) return;
                            if (UiCompat.isAttached(InlineDetailSheet.this)) {
                                enterAnim.start();
                            } else {
                                cancelMotion();
                            }
                        });
            } else {
                cancelMotion();
                resetPanelTransform();
                titleHeader.setAlpha(1f);
                position(stops[OPEN]);
            }
        } else if (!enterAnimActive) {
            cancelMotion();
            stop = OPEN;
            position(stops[OPEN]);
        }
    }

    private void resetPanelTransform() {
        panel.setScaleX(1f);
        panel.setScaleY(1f);
        panel.setAlpha(1f);
        if (panel.getLayerType() != View.LAYER_TYPE_NONE) {
            panel.setLayerType(View.LAYER_TYPE_NONE, null);
        }
    }

    private void position(float y) {
        top = stops[OPEN];
        if (!enterAnimActive) {
            resetPanelTransform();
        }
        panel.setTranslationY(top);
        titleHeader.setTranslationY(top - titleHeader.getMeasuredHeight());
        dockInset = 0;
        dockBottom = 0;
        panel.invalidateOutline();
        contentScroll.setAlpha(1f);
        contentScroll.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_AUTO);
    }

    private void settle(int target, boolean animate) {
        cancelMotion();
        stop = target;
        grip.setContentDescription(target == OPEN ? "收起详情" : "展开详情");
        int dest = stops[target];
        if (!animate || Math.abs(dest - top) < 1 || MobileMotion.isReduced(activity)) {
            position(dest);
            return;
        }
        animation = ValueAnimator.ofFloat(top, dest);
        animation.setDuration(280);
        animation.setInterpolator(new DecelerateInterpolator(1.6f));
        animation.addUpdateListener(v -> position((Float) v.getAnimatedValue()));
        animation.start();
    }

    private void cancelMotion() {
        boolean wasEnterActive = enterAnimActive;
        enterAnimActive = false;
        if (animation != null) {
            ValueAnimator anim = animation;
            animation = null;
            // ValueAnimator.cancel() does not fire onAnimationCancel() before start() runs.
            anim.cancel();
        }
        if (wasEnterActive) {
            resetPanelTransform();
            position(stops[OPEN]);
        }
    }

    private void releaseTouch() {
        tracking = false;
        dragging = false;
        if (velocity != null) {
            velocity.recycle();
            velocity = null;
        }
    }

    @Override
    protected void onDetachedFromWindow() {
        cancelMotion();
        releaseTouch();
        super.onDetachedFromWindow();
    }

    @Override
    public boolean dispatchTouchEvent(MotionEvent e) {
        // Lower deck stays permanently pinned below the inline mini-player; never intercept
        // vertical pulls to collapse or dock the sheet.
        return super.dispatchTouchEvent(e);
    }
}
