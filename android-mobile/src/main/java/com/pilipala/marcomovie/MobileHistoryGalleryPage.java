package com.pilipala.marcomovie;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Outline;
import android.graphics.Paint;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffXfermode;
import android.graphics.RadialGradient;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.ScaleGestureDetector;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import java.util.ArrayList;
import java.util.List;

/**
 * Secondary Page: <b>历史与收藏</b> ({@code MobileHistoryGalleryPage}).
 *
 * <ul>
 *   <li><b>Top Segmented Tab Switcher</b>: Switch cleanly between <b>历史</b> and <b>收藏</b> using
 *       the exact same unified layout on both tabs.
 *   <li><b>Top 3D CoverFlow Gallery</b>: Virtualized 5-slot 120Hz {@link CoverFlowGalleryView}
 *       loading HD posters via {@link ImageLoader#loadHeroHdPoster}, with inward 3D perspective
 *       tilt, depth dimming, live vertical mirror reflection, poster-extracted radial ambient glow,
 *       centered readout, primary CTA, and capsule page dots.
 *   <li><b>Unified Bottom Library ({@code 全部历史记录} / {@code 全部收藏})</b>: Icon-only 4-mode
 *       layout selector ({@code 逐行} / {@code 详列} / {@code 海报墙} / {@code 卡片堆叠}).
 *   <li><b>Interactive Pinchable &amp; Liftable Card Stack</b>: Two-finger pinch adjusts vertical
 *       card spacing in real time and persists to {@link Prefs#FAVORITES_STACK_SPREAD_PERMILLE};
 *       tapping any card smoothly lifts it into a full detail overlay displaying the postcard or
 *       drama card, region/year, cast, {@code 立即品鉴}, and {@code 取消收藏}, with 1:1 swipe-down
 *       spring return back into the stack.
 * </ul>
 */
final class MobileHistoryGalleryPage {
    static final String TAG_PAGE_ROOT = "mobile-history-favorites-page";
    static final String TAG_COVERFLOW_GALLERY = "history-coverflow-gallery";
    static final String TAG_TOP_SWITCHER = "history-favorites-top-switcher";
    static final String TAG_CLEAR_ALL_BTN = "history-gallery-clear-all-btn";
    static final String TAG_LIFTED_OVERLAY = "stack-lifted-card-overlay";
    static final int TAB_HISTORY = 0;
    static final int TAB_FAVORITES = 1;
    static final int DEFAULT_STACK_SPREAD_PERMILLE = 460;

    private MobileHistoryGalleryPage() {}

    /** Pure-JVM clamp for persisted stack card spacing permille {@code [0, 1000]}. */
    static int clampStackSpreadPermille(int raw) {
        return Math.max(0, Math.min(1000, raw));
    }

    /** Pure-JVM vertical step between stacked cards driven by pinch-adjusted permille. */
    static float computeStackStepPx(int spreadPermille, int cardHeightPx, float density) {
        float frac = clampStackSpreadPermille(spreadPermille) / 1000f;
        float minStep = Math.max(46f * density, cardHeightPx * 0.24f);
        float maxStep = Math.max(128f * density, cardHeightPx * 0.78f);
        return minStep + (maxStep - minStep) * frac;
    }

    /**
     * Pure-JVM responsive column count for the unified poster wall in History &amp; Favorites
     * across narrow folded cover screens, wide cover screens, unfolded foldables, and tablets.
     */
    static int resolveGalleryPosterWallColumns(float effectiveWidthDp) {
        if (effectiveWidthDp >= 1120f) return 7;
        if (effectiveWidthDp >= 860f) return 6;
        if (effectiveWidthDp >= 600f) return 5;
        if (effectiveWidthDp >= 420f) return 4;
        return 3;
    }

    /**
     * Pure-JVM 3D CoverFlow pose calculator for a card at {@code delta = cardIndex - fractionalPage}.
     *
     * @return {@code [translationXPx, translationYPx, scale, rotationYDeg, dimAlpha, reflectionAlpha, zPriority]}
     */
    static float[] computeCoverFlowCardPose(float delta, int cardWidthPx, float dpUnit) {
        return computeCoverFlowCardPose(delta, cardWidthPx, dpUnit, false);
    }

    static float[] computeCoverFlowCardPose(
            float delta, int cardWidthPx, float dpUnit, boolean wideStage) {
        float d = Float.isFinite(delta) ? delta : 0f;
        float absD = Math.abs(d);
        float sideStep = cardWidthPx * (wideStage ? 0.72f : 0.63f);
        float compress = 1f - (wideStage ? 0.08f : 0.12f) * Math.min(1f, absD);
        float tx = d * sideStep * compress;
        float ty = Math.min(2.0f, absD) * (7.0f * dpUnit);
        float scale =
                Math.max(
                        wideStage ? 0.68f : 0.72f,
                        1.0f
                                - (wideStage ? 0.155f : 0.185f) * Math.min(1f, absD)
                                - 0.065f * Math.max(0f, absD - 1f));
        float rotY = Math.max(-19f, Math.min(19f, -d * (wideStage ? 11.5f : 13.5f)));
        float dimAlpha = Math.min(0.58f, absD * (wideStage ? 0.28f : 0.38f));
        float reflAlpha = Math.max(0f, 1f - absD * (wideStage ? 0.72f : 0.88f));
        float zOrder = (4.0f - Math.min(4.0f, absD)) * (10f * dpUnit);
        return new float[] {tx, ty, scale, rotY, dimAlpha, reflAlpha, zOrder};
    }

    /** Pure-JVM target index solver on horizontal CoverFlow swipe release. */
    static int resolveCoverFlowReleaseIndex(
            float currentFractionalPage, float velocityXPxPerSec, int itemCount) {
        if (itemCount <= 1) return 0;
        float projected = currentFractionalPage - (velocityXPxPerSec / 2400f);
        int target;
        if (Math.abs(velocityXPxPerSec) >= 420f) {
            int base = Math.round(currentFractionalPage);
            int step =
                    Math.max(
                            1,
                            Math.min(
                                    3,
                                    Math.round(Math.abs(velocityXPxPerSec) / 2200f)));
            target = velocityXPxPerSec < 0f ? (base + step) : (base - step);
        } else {
            target = Math.round(projected);
        }
        return Math.max(0, Math.min(itemCount - 1, target));
    }

    /** Pure-JVM progress &amp; remaining-minutes summary formatter (e.g. {@code 80% · 还剩 4 分钟}). */
    static String formatProgressAndRemaining(long positionMs, long durationMs, boolean completed) {
        if (completed) {
            return "100%  ·  已看完";
        }
        if (durationMs <= 0L) {
            if (positionMs > 0L) {
                return "已看 "
                        + PlaybackController.formatTime(
                                (int) Math.min(Integer.MAX_VALUE, positionMs));
            }
            return "刚刚开始";
        }
        int pct = MobileLibraryPage.computeProgressPercent(positionMs, durationMs);
        long remainMs = Math.max(0L, durationMs - Math.max(0L, positionMs));
        int remainMin = Math.max(1, Math.round(remainMs / 60_000f));
        return pct + "%  ·  还剩 " + remainMin + " 分钟";
    }

    /** Unified gallery &amp; list item wrapping either a watch-history entry or a favorite entry. */
    private static final class GalleryItem {
        final boolean isFavorite;
        final WatchHistory.Entry history;
        final Favorites.Entry favorite;
        final String key;
        final String site;
        final String id;
        final String title;
        final String poster;
        final String year;

        GalleryItem(WatchHistory.Entry h) {
            this.isFavorite = false;
            this.history = h;
            this.favorite = null;
            this.site = h.site == null ? "" : h.site;
            this.id = h.id == null ? "" : h.id;
            this.title = resolveTitle(h);
            this.poster = h.poster == null ? "" : h.poster.trim();
            this.year = h.mediaYear == null ? "" : h.mediaYear.trim();
            this.key = "h|" + this.site + "|" + this.id + "|" + this.title;
        }

        GalleryItem(Favorites.Entry f) {
            this.isFavorite = true;
            this.history = null;
            this.favorite = f;
            this.site = f.site == null ? "" : f.site;
            this.id = f.id == null ? "" : f.id;
            this.title =
                    (f.title == null || f.title.trim().isEmpty()) ? "未命名影片" : f.title.trim();
            this.poster = f.poster == null ? "" : f.poster.trim();
            this.year = "";
            this.key = "f|" + this.site + "|" + this.id + "|" + this.title;
        }

        Cms.Video toVideoForPoster() {
            Cms.Video v = new Cms.Video();
            v.id = id;
            v.title = title;
            v.poster = poster;
            v.year = year;
            return v;
        }
    }

    static void open(final MainActivity a, final boolean scrollToFavorites) {
        if (a == null || a.isFinishing()) return;
        MainActivity.Screen screen =
                new MainActivity.Screen(() -> renderScreen(a, scrollToFavorites));
        a.open(screen, true);
    }

    static void renderScreen(final MainActivity a, final boolean openFavoritesTab) {
        if (a == null || a.isFinishing()) return;
        a.applyMobileSystemBars(false, true);

        final FrameLayout root = new FrameLayout(a);
        root.setTag(TAG_PAGE_ROOT);
        root.setBackgroundColor(0xFF0A0B0F);

        final ScrollView sv = new ScrollView(a);
        sv.setVerticalScrollBarEnabled(false);
        sv.setClipToPadding(false);
        sv.setFillViewport(true);

        final FrameLayout scrollStage = new FrameLayout(a);
        final GalleryAmbientView ambientView = new GalleryAmbientView(a);
        scrollStage.addView(ambientView, new FrameLayout.LayoutParams(-1, a.dp(760), Gravity.TOP));

        final LinearLayout contentCol = a.vertical();
        int topSafe = Math.max(a.dp(14), a.statusBarHeight());
        int botSafe = Math.max(a.dp(20), a.navigationBarHeight());

        contentCol.setPadding(0, topSafe + a.dp(8), 0, botSafe + a.dp(36));
        scrollStage.addView(contentCol, new FrameLayout.LayoutParams(-1, -2));
        sv.addView(scrollStage, new ScrollView.LayoutParams(-1, -2));
        root.addView(sv, new FrameLayout.LayoutParams(-1, -1));

        // Dedicated overlay layer for tap-to-lift card detail modal
        final FrameLayout liftedOverlayHost = new FrameLayout(a);
        liftedOverlayHost.setVisibility(View.GONE);
        root.addView(liftedOverlayHost, new FrameLayout.LayoutParams(-1, -1));

        final int[] activeTab = {openFavoritesTab ? TAB_FAVORITES : TAB_HISTORY};
        final int[] focusedHistoryIdx = {0};
        final int[] focusedFavIdx = {0};
        final int[] lastBuiltWinW = {0};

        final Runnable[] rebuildBodyRef = {null};
        rebuildBodyRef[0] =
                () -> {
                    if (a.isFinishing()) return;
                    final int liveWinW =
                            root.getWidth() > 0 ? root.getWidth() : Math.max(1, a.windowWidth());
                    lastBuiltWinW[0] = liveWinW;
                    final float density =
                            Math.max(1f, a.getResources().getDisplayMetrics().density);
                    final float winWDp = liveWinW / density;
                    final int baseSidePad =
                            a.dp(winWDp >= 840f ? 28 : (winWDp >= 600f ? 24 : (winWDp >= 430f ? 18 : 16)));
                    final int maxContentW =
                            winWDp >= 1200f
                                    ? a.dp(1320)
                                    : (winWDp >= 960f
                                            ? a.dp(1160)
                                            : (winWDp >= 600f ? a.dp(880) : liveWinW));
                    final int horizPad =
                            Math.max(baseSidePad, (liveWinW - maxContentW) / 2 + baseSidePad);
                    final int effectiveW = Math.max(a.dp(240), liveWinW - horizPad * 2);
                    contentCol.setPadding(
                            0,
                            Math.max(a.dp(14), a.statusBarHeight()) + a.dp(8),
                            0,
                            Math.max(a.dp(20), a.navigationBarHeight()) + a.dp(36));

                    final int savedScroll = sv.getScrollY();
                    contentCol.removeAllViews();

                    final boolean mergeAcross = CrossSourceHistoryMerger.isEnabled(a);
                    final List<WatchHistory.Entry> allHistory =
                            a.collapsedWatchHistory(mergeAcross);
                    final List<WatchHistory.Entry> rawHistory = a.watchHistory();
                    final List<Cms.Site> availSites = a.config != null ? a.config.sites : null;
                    final List<Favorites.Entry> allFavs =
                            Favorites.read(a.prefs.getString(Prefs.FAVORITES, "[]"));

                    final List<WatchHistory.Entry> history = new ArrayList<>();
                    for (WatchHistory.Entry e : allHistory) {
                        if (e != null) history.add(e);
                    }
                    final List<Favorites.Entry> favs = new ArrayList<>();
                    for (Favorites.Entry f : allFavs) {
                        if (f != null) favs.add(f);
                    }

                    final boolean isFavTab = activeTab[0] == TAB_FAVORITES;
                    final int activeTotalCount = isFavTab ? favs.size() : history.size();

                    // 1. Symmetric Top Navigation Header: [←]   [ 历史 | 收藏 ] (exact center)   [🗑]
                    FrameLayout topNav = new FrameLayout(a);
                    topNav.setPadding(horizPad, a.dp(2), horizPad, a.dp(10));

                    FrameLayout backBtn = buildDarkGlassCircleBtn(a, MobileIcons.IC_BACK, "返回");
                    backBtn.setTag("history-gallery-back");
                    backBtn.setOnClickListener(v -> a.onBackPressed());
                    topNav.addView(
                            backBtn,
                            new FrameLayout.LayoutParams(
                                    a.dp(40), a.dp(40), Gravity.START | Gravity.CENTER_VERTICAL));

                    // Geometrically Centered Segmented Switcher: [ 历史 | 收藏 ]
                    LinearLayout topSeg = a.row();
                    topSeg.setTag(TAG_TOP_SWITCHER);
                    topSeg.setGravity(Gravity.CENTER_VERTICAL);
                    topSeg.setPadding(a.dp(3), a.dp(3), a.dp(3), a.dp(3));
                    GradientDrawable segBg = a.bg(0x5A1C202B, 999);
                    segBg.setStroke(MobileTheme.hairlinePx(a), 0x30FFFFFF);
                    topSeg.setBackground(segBg);

                    TextView histTabBtn =
                            buildTopTabPill(
                                    a,
                                    "历史",
                                    !isFavTab,
                                    "tab-history",
                                    () -> {
                                        if (activeTab[0] == TAB_HISTORY) return;
                                        activeTab[0] = TAB_HISTORY;
                                        sv.scrollTo(0, 0);
                                        rebuildBodyRef[0].run();
                                    });
                    TextView favTabBtn =
                            buildTopTabPill(
                                    a,
                                    "收藏",
                                    isFavTab,
                                    "tab-favorites",
                                    () -> {
                                        if (activeTab[0] == TAB_FAVORITES) return;
                                        activeTab[0] = TAB_FAVORITES;
                                        sv.scrollTo(0, 0);
                                        rebuildBodyRef[0].run();
                                    });
                    topSeg.addView(histTabBtn, new LinearLayout.LayoutParams(-2, a.dp(32)));
                    topSeg.addView(favTabBtn, new LinearLayout.LayoutParams(-2, a.dp(32)));
                    topNav.addView(topSeg, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));

                    // Top-Right Delete / Clear-All Icon with Secondary Confirmation Modal
                    FrameLayout clearAllBtn =
                            buildDarkGlassCircleBtn(
                                    a,
                                    MobileIcons.IC_TRASH,
                                    isFavTab ? "清空全部收藏" : "清空全部观看历史");
                    clearAllBtn.setTag(TAG_CLEAR_ALL_BTN);
                    clearAllBtn.setAlpha(activeTotalCount > 0 ? 1.0f : 0.42f);
                    clearAllBtn.setOnClickListener(
                            v -> {
                                if (activeTotalCount <= 0) {
                                    a.toast(isFavTab ? "暂无可清空的收藏" : "暂无可清空的观看历史");
                                    return;
                                }
                                if (isFavTab) {
                                    MobileBottomSheet.showConfirm(
                                            a,
                                            "清空全部收藏？",
                                            "此操作将移除全部 "
                                                    + favs.size()
                                                    + " 部收藏作品（不影响观看历史），清空后无法恢复。",
                                            "全部清空",
                                            true,
                                            () -> {
                                                focusedFavIdx[0] = 0;
                                                CloudSyncDialog.clearFavoritesWithTombstone(
                                                        a,
                                                        () -> {
                                                            a.toast("已清空全部收藏");
                                                            rebuildBodyRef[0].run();
                                                        });
                                            });
                                } else {
                                    MobileBottomSheet.showConfirm(
                                            a,
                                            "清空全部观看历史？",
                                            "此操作将移除全部 "
                                                    + history.size()
                                                    + " 条观看进度记录（不影响收藏作品），清空后无法恢复。",
                                            "全部清空",
                                            true,
                                            () -> {
                                                focusedHistoryIdx[0] = 0;
                                                CloudSyncDialog.clearHistoryWithTombstone(
                                                        a,
                                                        () -> {
                                                            a.toast("已清空全部观看历史");
                                                            rebuildBodyRef[0].run();
                                                        });
                                            });
                                }
                            });
                    topNav.addView(
                            clearAllBtn,
                            new FrameLayout.LayoutParams(
                                    a.dp(40), a.dp(40), Gravity.END | Gravity.CENTER_VERTICAL));
                    contentCol.addView(topNav, new LinearLayout.LayoutParams(-1, -2));

                    // Build unified item list for active tab
                    List<GalleryItem> activeItems = new ArrayList<>();
                    if (isFavTab) {
                        for (Favorites.Entry f : favs) activeItems.add(new GalleryItem(f));
                    } else {
                        for (WatchHistory.Entry h : history) activeItems.add(new GalleryItem(h));
                    }

                    // 2. Top Section: Identical 3D CoverFlow Gallery for BOTH 历史 & 收藏
                    renderUnifiedGallerySection(
                            a,
                            contentCol,
                            ambientView,
                            activeItems,
                            isFavTab,
                            rawHistory,
                            availSites,
                            isFavTab ? focusedFavIdx : focusedHistoryIdx,
                            horizPad,
                            effectiveW,
                            rebuildBodyRef[0]);

                    a.gap(contentCol, 24);

                    // 3. Bottom Section: Identical 4-Style Multi-Layout ("全部历史记录" / "全部收藏")
                    LinearLayout bottomHost = a.vertical();
                    bottomHost.setTag("history-favorites-bottom-section");
                    bottomHost.setPadding(horizPad, 0, horizPad, 0);
                    renderUnifiedCollectionSection(
                            a,
                            bottomHost,
                            liftedOverlayHost,
                            activeItems,
                            isFavTab,
                            rawHistory,
                            availSites,
                            false,
                            effectiveW,
                            rebuildBodyRef[0]);
                    contentCol.addView(bottomHost, new LinearLayout.LayoutParams(-1, -2));

                    if (savedScroll > 0) {
                        sv.post(() -> sv.scrollTo(0, savedScroll));
                    }
                };

        rebuildBodyRef[0].run();
        root.addOnLayoutChangeListener(
                (v, l, t, r, b, ol, ot, or, ob) -> {
                    int nextW = r - l;
                    if (nextW > 0 && Math.abs(nextW - lastBuiltWinW[0]) >= a.dp(24)) {
                        lastBuiltWinW[0] = nextW;
                        v.post(
                                () -> {
                                    if (!a.isFinishing() && a.root == root) {
                                        rebuildBodyRef[0].run();
                                    }
                                });
                    }
                });
        a.watchRootLayout(root);
        a.setContentView(root);
        a.root = root;
        if (!MobileMotion.isReduced(a)) {
            MobileMotion.animatePageSwap(contentCol, 1, 16f);
        }
    }

    private static TextView buildTopTabPill(
            MainActivity a, String label, boolean selected, String tag, Runnable onClick) {
        TextView tv = a.text(label, 13.5f, selected ? 0xFF0A0B0F : 0xCCF1F5F9);
        tv.setTag(tag);
        tv.setTypeface(null, selected ? Typeface.BOLD : Typeface.NORMAL);
        tv.setGravity(Gravity.CENTER);
        tv.setPadding(a.dp(18), 0, a.dp(18), 0);
        if (selected) {
            tv.setBackground(a.bg(0xFFF8FAFC, 999));
        }
        MobileMotion.bindPress(tv, 0.94f);
        tv.setOnClickListener(v -> onClick.run());
        return tv;
    }

    private static FrameLayout buildDarkGlassCircleBtn(MainActivity a, int iconId, String desc) {
        FrameLayout btn = new FrameLayout(a);
        btn.setContentDescription(desc);
        GradientDrawable bg = new GradientDrawable();
        bg.setShape(GradientDrawable.OVAL);
        bg.setColor(0x521C202B);
        bg.setStroke(MobileTheme.hairlinePx(a), 0x30FFFFFF);
        btn.setBackground(bg);
        MobileIcons.IconView ic = MobileIcons.create(a, iconId, 17.5f, 0xFFF8FAFC);
        ic.setStrokeWidthUnits(2.0f);
        btn.addView(ic, new FrameLayout.LayoutParams(a.dp(17.5f), a.dp(17.5f), Gravity.CENTER));
        MobileMotion.bindPress(btn, 0.92f);
        return btn;
    }

    // =========================================================================
    // Section 1: Unified 3D CoverFlow Gallery (History & Favorites Identical!)
    // =========================================================================

    private static void renderUnifiedGallerySection(
            final MainActivity a,
            final LinearLayout parent,
            final GalleryAmbientView ambientView,
            final List<GalleryItem> items,
            final boolean isFavTab,
            final List<WatchHistory.Entry> rawHistory,
            final List<Cms.Site> availSites,
            final int[] focusedIdxRef,
            final int horizPad,
            final int effectiveW,
            final Runnable reloadAll) {
        if (items.isEmpty()) {
            ambientView.setColors(0xFF1A2234, 0xFF1A2234, 0f);
            LinearLayout emptyBox = a.vertical();
            emptyBox.setGravity(Gravity.CENTER_HORIZONTAL);
            emptyBox.setPadding(horizPad + a.dp(16), a.dp(40), horizPad + a.dp(16), a.dp(24));
            FrameLayout badge =
                    MobileIcons.badge(
                            a,
                            isFavTab ? MobileIcons.IC_HEART : MobileIcons.IC_HISTORY,
                            isFavTab ? 0xFFFF4D6D : 0xFF60A5FA,
                            48,
                            22);
            emptyBox.addView(badge, new LinearLayout.LayoutParams(a.dp(48), a.dp(48)));
            a.gap(emptyBox, 12);
            TextView head = a.text(isFavTab ? "暂无收藏作品" : "暂无播放历史", 16f, 0xFFF1F5F9);
            head.setTypeface(null, Typeface.BOLD);
            emptyBox.addView(head);
            a.gap(emptyBox, 5);
            TextView sub =
                    a.text(
                            isFavTab
                                    ? "遇到喜欢的作品点亮爱心，将以 3D 倒影画廊与专属明信片呈现"
                                    : "观看过的影片将以 3D 倒影画廊呈现在此，随时一键续播",
                            12.5f,
                            0x99CBD5E1);
            sub.setGravity(Gravity.CENTER);
            emptyBox.addView(sub);
            parent.addView(emptyBox, new LinearLayout.LayoutParams(-1, -2));
            return;
        }

        final int count = items.size();
        int initFocus = Math.max(0, Math.min(count - 1, focusedIdxRef[0]));
        focusedIdxRef[0] = initFocus;

        final int storedCleanMode = a.mobilePrefs().getInt(Prefs.EPISODE_CLEAN_MODE, 1);
        final int cleanMode =
                MobileDetailScreen.effectiveEpisodeCleanMode(
                        storedCleanMode, AiBetaGate.isUnlocked(a));
        final long nowMs = System.currentTimeMillis();

        final View statusDot = new View(a);
        final TextView statusTextTv = a.text("", 12.5f, 0xFF6EE778);
        final TextView timeAgoTv = a.text("", 12.5f, 0x99CBD5E1);
        final TextView focusTitleTv = a.text("", 22f, 0xFFF8FAFC);
        focusTitleTv.setTypeface(null, Typeface.BOLD);
        focusTitleTv.setGravity(Gravity.CENTER);
        focusTitleTv.setSingleLine(true);
        focusTitleTv.setEllipsize(TextUtils.TruncateAt.END);

        final TextView focusEpTv = a.text("", 14f, 0xFFD8E0EC);
        focusEpTv.setGravity(Gravity.CENTER);
        focusEpTv.setSingleLine(true);
        focusEpTv.setEllipsize(TextUtils.TruncateAt.END);

        final TextView focusMetaTv = a.text("", 12.2f, 0x99CBD5E1);
        focusMetaTv.setGravity(Gravity.CENTER);
        focusMetaTv.setSingleLine(true);
        focusMetaTv.setEllipsize(TextUtils.TruncateAt.END);

        final LinearLayout progRow = a.row();
        final GalleryProgressBarView progressTrackView = new GalleryProgressBarView(a);
        final TextView progressLabelTv = a.text("", 12f, 0xFFE2E8F0);
        progressLabelTv.setSingleLine(true);

        final LinearLayout playCtaBtn = a.row();
        final TextView playCtaLabel = a.text(isFavTab ? "立即品鉴" : "继续播放", 15f, 0xFF0A0C10);
        final FrameLayout deleteCircleBtn = new FrameLayout(a);
        final MobileIcons.IconView deleteCircleIcon =
                MobileIcons.create(
                        a,
                        isFavTab ? MobileIcons.IC_HEART_FILLED : MobileIcons.IC_TRASH,
                        17f,
                        isFavTab ? 0xFFFF4D6D : 0xFFF1F5F9);
        final LinearLayout dotsRow = a.row();

        final CoverFlowGalleryView[] galleryRef = {null};
        final Runnable updateFocusedReadout =
                () -> {
                    int idx = Math.max(0, Math.min(count - 1, focusedIdxRef[0]));
                    final GalleryItem item = items.get(idx);
                    GradientDrawable dotBg = new GradientDrawable();
                    dotBg.setShape(GradientDrawable.OVAL);
                    if (!item.isFavorite && item.history != null) {
                        final WatchHistory.Entry cur = item.history;
                        boolean done = cur.complete();
                        dotBg.setColor(done ? 0xFF60A5FA : 0xFF5CC960);
                        statusDot.setBackground(dotBg);
                        statusTextTv.setText(done ? "已看完" : "继续观看");
                        statusTextTv.setTextColor(done ? 0xFF93C5FD : 0xFF6EE778);
                        String rel = MobileLibraryPage.formatRelativeWatchTime(cur.updated, nowMs);
                        timeAgoTv.setText(rel.isEmpty() ? "" : ("  ·  " + rel));

                        focusTitleTv.setText(item.title);
                        focusEpTv.setText(cleanEpisodeDisplay(cur, item.title, cleanMode));
                        focusEpTv.setVisibility(View.VISIBLE);

                        String siteName = resolveSiteName(availSites, cur.site);
                        StringBuilder metaSb = new StringBuilder();
                        if (!siteName.isEmpty()) metaSb.append(siteName);
                        if (!item.year.isEmpty()) {
                            if (metaSb.length() > 0) metaSb.append("  ·  ");
                            metaSb.append(item.year);
                        }
                        focusMetaTv.setText(metaSb.toString());
                        focusMetaTv.setVisibility(metaSb.length() > 0 ? View.VISIBLE : View.GONE);

                        progRow.setVisibility(View.VISIBLE);
                        int pct =
                                done
                                        ? 100
                                        : MobileLibraryPage.computeProgressPercent(
                                                cur.position, cur.duration);
                        progressTrackView.setProgress(
                                pct / 100f, done ? 0xFF60A5FA : 0xFF7CD474);
                        progressLabelTv.setText(
                                formatProgressAndRemaining(cur.position, cur.duration, done));

                        playCtaLabel.setText(done ? "重新播放" : "继续播放");
                        playCtaBtn.setOnClickListener(v -> a.resumeHistory(cur));
                        deleteCircleBtn.setContentDescription("删除此条观看记录");
                        deleteCircleBtn.setOnClickListener(
                                v -> confirmRemoveHistory(a, rawHistory, availSites, cur, reloadAll));
                    } else if (item.favorite != null) {
                        final Favorites.Entry fav = item.favorite;
                        int style =
                                MobileFavoritePostcard.styleForFavoriteKey(
                                        fav.site, fav.id, fav.title);
                        dotBg.setColor(0xFFFF4D6D);
                        statusDot.setBackground(dotBg);
                        statusTextTv.setText("珍藏明信片");
                        statusTextTv.setTextColor(0xFFFF8FA3);
                        timeAgoTv.setText("  ·  " + MobileFavoritePostcard.styleName(style));

                        focusTitleTv.setText(item.title);
                        String siteName = MobileLibraryPage.resolveFavoriteSiteName(a, fav.site);
                        focusEpTv.setText(siteName);
                        focusEpTv.setVisibility(View.VISIBLE);
                        focusMetaTv.setVisibility(View.GONE);
                        progRow.setVisibility(View.GONE);

                        playCtaLabel.setText("立即品鉴");
                        playCtaBtn.setOnClickListener(
                                v -> MobileLibraryPage.openFavoriteDetail(a, fav, playCtaBtn));
                        deleteCircleBtn.setContentDescription("取消收藏");
                        deleteCircleBtn.setOnClickListener(
                                v -> confirmRemoveFavorite(a, fav, reloadAll));
                    }

                    dotsRow.removeAllViews();
                    if (count > 1) {
                        int winSize = Math.min(7, count);
                        int start = Math.max(0, Math.min(count - winSize, idx - winSize / 2));
                        for (int i = 0; i < winSize; i++) {
                            final int targetIdx = start + i;
                            boolean active = (targetIdx == idx);
                            View dot = new View(a);
                            dot.setBackground(a.bg(active ? 0xFFF8FAFC : 0x42FFFFFF, 999));
                            LinearLayout.LayoutParams dlp =
                                    new LinearLayout.LayoutParams(
                                            a.dp(active ? 22f : 5.5f), a.dp(5.5f));
                            dlp.leftMargin = a.dp(3.5f);
                            dlp.rightMargin = a.dp(3.5f);
                            dot.setOnClickListener(
                                    v -> {
                                        if (galleryRef[0] != null) {
                                            galleryRef[0].animateToIndex(targetIdx);
                                        }
                                    });
                            dotsRow.addView(dot, dlp);
                        }
                    }
                };

        float density = Math.max(1f, a.getResources().getDisplayMetrics().density);
        float effWDp = effectiveW / density;
        boolean wideStage = effWDp >= 720f;
        int cardW =
                a.dp(
                        effWDp >= 920f
                                ? 224
                                : (effWDp >= 560f
                                        ? 206
                                        : (effWDp >= 410f ? 186 : (effWDp < 330f ? 156 : 176))));
        int cardH = Math.round(cardW * 1.42f);
        int reflH = a.dp(wideStage ? 48 : 44);

        CoverFlowGalleryView gallery =
                new CoverFlowGalleryView(
                        a,
                        items,
                        cardW,
                        cardH,
                        reflH,
                        wideStage,
                        initFocus,
                        new CoverFlowGalleryView.GalleryListener() {
                            @Override
                            public void onFractionalScroll(
                                    int leftColor, int rightColor, float frac) {
                                ambientView.setColors(leftColor, rightColor, frac);
                            }

                            @Override
                            public void onFocusedIndexChanged(int index) {
                                focusedIdxRef[0] = index;
                                updateFocusedReadout.run();
                            }

                            @Override
                            public void onCenterCardTapped(GalleryItem tapped, View sourceView) {
                                if (!tapped.isFavorite && tapped.history != null) {
                                    a.resumeHistory(tapped.history);
                                } else if (tapped.favorite != null) {
                                    MobileLibraryPage.openFavoriteDetail(
                                            a, tapped.favorite, sourceView);
                                }
                            }
                        });
        gallery.setTag(TAG_COVERFLOW_GALLERY);
        galleryRef[0] = gallery;
        LinearLayout.LayoutParams galLp =
                new LinearLayout.LayoutParams(-1, cardH + reflH + a.dp(14));
        galLp.topMargin = a.dp(6);
        parent.addView(gallery, galLp);

        // Centered Focused Metadata & Controls Block
        LinearLayout infoCol = a.vertical();
        infoCol.setGravity(Gravity.CENTER_HORIZONTAL);
        infoCol.setPadding(horizPad + a.dp(10), a.dp(2), horizPad + a.dp(10), 0);

        LinearLayout statusRow = a.row();
        statusRow.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams dotLp = new LinearLayout.LayoutParams(a.dp(7.5f), a.dp(7.5f));
        dotLp.rightMargin = a.dp(6);
        statusRow.addView(statusDot, dotLp);
        statusTextTv.setTypeface(null, Typeface.BOLD);
        statusRow.addView(statusTextTv);
        statusRow.addView(timeAgoTv);
        infoCol.addView(statusRow, new LinearLayout.LayoutParams(-2, -2));

        a.gap(infoCol, 7);
        infoCol.addView(focusTitleTv, new LinearLayout.LayoutParams(-1, -2));
        a.gap(infoCol, 4);
        infoCol.addView(focusEpTv, new LinearLayout.LayoutParams(-1, -2));
        a.gap(infoCol, 5);
        infoCol.addView(focusMetaTv, new LinearLayout.LayoutParams(-1, -2));
        a.gap(infoCol, 12);

        int maxCtlW =
                Math.min(
                        effectiveW,
                        a.dp(effWDp >= 920f ? 420 : (effWDp >= 560f ? 376 : 336)));
        progRow.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout.LayoutParams trLp = new LinearLayout.LayoutParams(0, a.dp(5.5f), 1f);
        trLp.rightMargin = a.dp(10);
        progRow.addView(progressTrackView, trLp);
        progressLabelTv.setTypeface(null, Typeface.BOLD);
        progRow.addView(progressLabelTv, new LinearLayout.LayoutParams(-2, -2));
        infoCol.addView(progRow, new LinearLayout.LayoutParams(maxCtlW, -2));

        a.gap(infoCol, 14);

        LinearLayout ctaRow = a.row();
        ctaRow.setGravity(Gravity.CENTER_VERTICAL);

        playCtaBtn.setTag("history-gallery-play-cta");
        playCtaBtn.setGravity(Gravity.CENTER);
        GradientDrawable playBg = new GradientDrawable();
        playBg.setCornerRadius(a.dp(999f));
        playBg.setColor(0xFFF8FAFC);
        playCtaBtn.setBackground(playBg);
        MobileIcons.IconView playIc =
                MobileIcons.create(a, MobileIcons.IC_PLAY, 15f, 0xFF0A0C10);
        playIc.setFilled(true);
        LinearLayout.LayoutParams piLp = new LinearLayout.LayoutParams(a.dp(15), a.dp(15));
        piLp.rightMargin = a.dp(7);
        playCtaBtn.addView(playIc, piLp);
        playCtaLabel.setTypeface(null, Typeface.BOLD);
        playCtaBtn.addView(playCtaLabel);
        MobileMotion.bindTactilePress(playCtaBtn, 0.96f);
        LinearLayout.LayoutParams pBtnLp = new LinearLayout.LayoutParams(0, a.dp(48), 1f);
        pBtnLp.rightMargin = a.dp(10);
        ctaRow.addView(playCtaBtn, pBtnLp);

        deleteCircleBtn.setTag("history-gallery-delete-btn");
        GradientDrawable delBg = new GradientDrawable();
        delBg.setShape(GradientDrawable.OVAL);
        delBg.setColor(0x22FFFFFF);
        delBg.setStroke(MobileTheme.hairlinePx(a), 0x33FFFFFF);
        deleteCircleBtn.setBackground(delBg);
        deleteCircleBtn.addView(
                deleteCircleIcon,
                new FrameLayout.LayoutParams(a.dp(17), a.dp(17), Gravity.CENTER));
        MobileMotion.bindPress(deleteCircleBtn, 0.90f);
        ctaRow.addView(deleteCircleBtn, new LinearLayout.LayoutParams(a.dp(48), a.dp(48)));
        infoCol.addView(ctaRow, new LinearLayout.LayoutParams(maxCtlW, -2));

        if (count > 1) {
            a.gap(infoCol, 14);
            dotsRow.setGravity(Gravity.CENTER);
            infoCol.addView(dotsRow, new LinearLayout.LayoutParams(-2, -2));
        }
        parent.addView(infoCol, new LinearLayout.LayoutParams(-1, -2));

        updateFocusedReadout.run();
    }

    // =========================================================================
    // Section 2: Unified Bottom Collection ("全部历史记录" / "全部收藏")
    //            4 Icon-Only Styles: 逐行 / 详列 / 海报墙 / 卡片堆叠
    // =========================================================================

    private static void renderUnifiedCollectionSection(
            final MainActivity a,
            final LinearLayout parent,
            final FrameLayout liftedOverlayHost,
            final List<GalleryItem> items,
            final boolean isFavTab,
            final List<WatchHistory.Entry> rawHistory,
            final List<Cms.Site> availSites,
            final boolean manageMode,
            final int effectiveW,
            final Runnable reloadAll) {
        final String prefKey =
                isFavTab ? Prefs.LIBRARY_FAVORITES_LAYOUT : Prefs.LIBRARY_HISTORY_LAYOUT;
        final int activeMode =
                MobileLibraryPage.clampFavoritesLayout(
                        a.mobilePrefs().getInt(prefKey, MobileLibraryPage.FAVORITES_LAYOUT_LIST));

        LinearLayout header = a.row();
        header.setGravity(Gravity.CENTER_VERTICAL);
        header.setPadding(0, 0, 0, a.dp(12));

        LinearLayout titleCol = a.vertical();
        TextView secTitle = a.text(isFavTab ? "全部收藏" : "全部历史记录", 18.5f, 0xFFF8FAFC);
        secTitle.setTag(isFavTab ? "all-favorites-heading" : "all-history-heading");
        secTitle.setTypeface(null, Typeface.BOLD);
        titleCol.addView(secTitle);
        TextView secSub =
                a.text(
                        items.isEmpty()
                                ? (isFavTab ? "点亮影片详情页爱心即可收集" : "开始观影后将在此展示全部记录")
                                : ("共 " + items.size() + " 部"),
                        11.8f,
                        0x99CBD5E1);
        secSub.setPadding(0, a.dp(2), 0, 0);
        titleCol.addView(secSub);
        header.addView(titleCol, new LinearLayout.LayoutParams(0, -2, 1f));

        // Icon-Only 4-Mode Switcher (ZERO text labels!)
        LinearLayout switcher = a.row();
        switcher.setTag("favorites-multi-style-switcher");
        switcher.setGravity(Gravity.CENTER_VERTICAL);
        switcher.setPadding(a.dp(3), a.dp(3), a.dp(3), a.dp(3));
        GradientDrawable swBg = a.bg(0xFF181B24, 999);
        swBg.setStroke(MobileTheme.hairlinePx(a), 0x24FFFFFF);
        switcher.setBackground(swBg);

        int[] modeValues = {
            MobileLibraryPage.FAVORITES_LAYOUT_LIST,
            MobileLibraryPage.FAVORITES_LAYOUT_ROWS,
            MobileLibraryPage.FAVORITES_LAYOUT_GRID,
            MobileLibraryPage.FAVORITES_LAYOUT_STACK
        };
        int[] modeIcons = {
            MobileIcons.IC_LAYOUT_CARDS,
            MobileIcons.IC_LAYOUT_LIST,
            MobileIcons.IC_LAYOUT_GRID,
            MobileIcons.IC_FOLDER
        };
        String[] modeDescs = {"逐行卡片", "详列清单", "海报墙", "卡片堆叠"};
        for (int i = 0; i < modeValues.length; i++) {
            final int mVal = modeValues[i];
            boolean sel = (mVal == activeMode);
            FrameLayout iconPill = new FrameLayout(a);
            iconPill.setTag("favorites-layout-mode-" + mVal);
            iconPill.setContentDescription(modeDescs[i]);
            if (sel) {
                iconPill.setBackground(a.bg(0xFFF8FAFC, 999));
            }
            MobileIcons.IconView ic =
                    MobileIcons.create(
                            a, modeIcons[i], 14.5f, sel ? 0xFF0A0B0F : 0xCCDFE6F2);
            iconPill.addView(
                    ic, new FrameLayout.LayoutParams(a.dp(14.5f), a.dp(14.5f), Gravity.CENTER));
            MobileMotion.bindPress(iconPill, 0.92f);
            iconPill.setOnClickListener(
                    v -> {
                        if (mVal == activeMode) return;
                        a.mobilePrefs()
                                .edit()
                                .putInt(Prefs.LIBRARY_FAVORITES_LAYOUT, mVal)
                                .putInt(Prefs.LIBRARY_HISTORY_LAYOUT, mVal)
                                .apply();
                        reloadAll.run();
                    });
            LinearLayout.LayoutParams ipLp = new LinearLayout.LayoutParams(a.dp(34), a.dp(28));
            if (i + 1 < modeValues.length) ipLp.rightMargin = a.dp(2);
            switcher.addView(iconPill, ipLp);
        }
        header.addView(switcher, new LinearLayout.LayoutParams(-2, -2));
        parent.addView(header, new LinearLayout.LayoutParams(-1, -2));

        if (items.isEmpty()) return;

        switch (activeMode) {
            case MobileLibraryPage.FAVORITES_LAYOUT_STACK:
                renderInteractivePinchableStack(
                        a,
                        parent,
                        liftedOverlayHost,
                        items,
                        isFavTab,
                        rawHistory,
                        availSites,
                        effectiveW,
                        reloadAll);
                break;
            case MobileLibraryPage.FAVORITES_LAYOUT_GRID:
                renderUnifiedPosterWall(
                        a, parent, items, rawHistory, availSites, effectiveW, reloadAll);
                break;
            case MobileLibraryPage.FAVORITES_LAYOUT_ROWS:
                renderUnifiedDetailRows(
                        a, parent, items, rawHistory, availSites, reloadAll);
                break;
            case MobileLibraryPage.FAVORITES_LAYOUT_LIST:
            default:
                renderUnifiedRowCards(
                        a, parent, items, rawHistory, availSites, effectiveW, reloadAll);
                break;
        }
    }

    /** Mode 0: 逐行 — Postcards (Favorites) or Rich Cinema Cards (History). */
    private static void renderUnifiedRowCards(
            final MainActivity a,
            final LinearLayout parent,
            final List<GalleryItem> items,
            final List<WatchHistory.Entry> rawHistory,
            final List<Cms.Site> availSites,
            int effectiveW,
            final Runnable reloadAll) {
        if (items.get(0).isFavorite) {
            List<Favorites.Entry> favs = new ArrayList<>(items.size());
            for (GalleryItem gi : items) if (gi.favorite != null) favs.add(gi.favorite);
            MobileLibraryPage.renderFavoritesByMode(
                    a,
                    favs,
                    MobileLibraryPage.FAVORITES_LAYOUT_LIST,
                    effectiveW,
                    true,
                    parent,
                    reloadAll);
            return;
        }
        final int cleanMode =
                MobileDetailScreen.effectiveEpisodeCleanMode(
                        a.mobilePrefs().getInt(Prefs.EPISODE_CLEAN_MODE, 1),
                        AiBetaGate.isUnlocked(a));
        final long nowMs = System.currentTimeMillis();
        final boolean twoColCinema = effectiveW >= a.dp(620);
        if (twoColCinema) {
            int gapPx = a.dp(12);
            int cellW = Math.max(a.dp(240), (effectiveW - gapPx) / 2);
            for (int i = 0; i < items.size(); i += 2) {
                LinearLayout row = a.row();
                for (int c = 0; c < 2; c++) {
                    int idx = i + c;
                    LinearLayout.LayoutParams cellLp = new LinearLayout.LayoutParams(0, -2, 1f);
                    if (c > 0) cellLp.leftMargin = gapPx;
                    if (idx < items.size()) {
                        final GalleryItem item = items.get(idx);
                        final WatchHistory.Entry h = item.history;
                        if (h != null) {
                            row.addView(
                                    buildHistoryCinemaCard(
                                            a,
                                            item,
                                            availSites,
                                            cleanMode,
                                            nowMs,
                                            cellW,
                                            () -> a.resumeHistory(h),
                                            () ->
                                                    confirmRemoveHistory(
                                                            a,
                                                            rawHistory,
                                                            availSites,
                                                            h,
                                                            reloadAll)),
                                    cellLp);
                        } else {
                            row.addView(new View(a), cellLp);
                        }
                    } else {
                        row.addView(new View(a), cellLp);
                    }
                }
                LinearLayout.LayoutParams rLp = new LinearLayout.LayoutParams(-1, -2);
                if (i + 2 < items.size()) rLp.bottomMargin = gapPx;
                parent.addView(row, rLp);
            }
            return;
        }
        for (int i = 0; i < items.size(); i++) {
            final GalleryItem item = items.get(i);
            final WatchHistory.Entry h = item.history;
            if (h == null) continue;
            View card =
                    buildHistoryCinemaCard(
                            a,
                            item,
                            availSites,
                            cleanMode,
                            nowMs,
                            effectiveW,
                            () -> a.resumeHistory(h),
                            () -> confirmRemoveHistory(a, rawHistory, availSites, h, reloadAll));
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
            if (i + 1 < items.size()) lp.bottomMargin = a.dp(12);
            parent.addView(card, lp);
        }
    }

    /** Mode 3: 详列 — Compact grouped dark detail rows. */
    private static void renderUnifiedDetailRows(
            final MainActivity a,
            final LinearLayout parent,
            final List<GalleryItem> items,
            final List<WatchHistory.Entry> rawHistory,
            final List<Cms.Site> availSites,
            final Runnable reloadAll) {
        LinearLayout listCard = a.vertical();
        listCard.setTag("unified-detail-rows");
        GradientDrawable cBg = a.bg(0xFF141720, 18);
        cBg.setStroke(MobileTheme.hairlinePx(a), 0x22FFFFFF);
        listCard.setBackground(cBg);
        final int cleanMode =
                MobileDetailScreen.effectiveEpisodeCleanMode(
                        a.mobilePrefs().getInt(Prefs.EPISODE_CLEAN_MODE, 1),
                        AiBetaGate.isUnlocked(a));

        for (int i = 0; i < items.size(); i++) {
            if (i > 0) {
                View div = new View(a);
                div.setBackgroundColor(0x1EFFFFFF);
                LinearLayout.LayoutParams dlp =
                        new LinearLayout.LayoutParams(-1, MobileTheme.hairlinePx(a));
                dlp.leftMargin = a.dp(78);
                listCard.addView(div, dlp);
            }
            final GalleryItem item = items.get(i);
            LinearLayout row = a.row();
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(a.dp(12), a.dp(10), a.dp(12), a.dp(10));

            final FrameLayout picBox = new FrameLayout(a);
            picBox.setBackground(a.bg(0xFF202432, 10));
            if (Build.VERSION.SDK_INT >= 21) {
                picBox.setOutlineProvider(ViewOutlineProvider.BACKGROUND);
                UiCompat.setClipToOutline(picBox, true);
            }
            ImageView pic = new ImageView(a);
            pic.setScaleType(ImageView.ScaleType.CENTER_CROP);
            bindHdGalleryPoster(a, item, pic, i < 6, true, null);
            picBox.addView(pic, new FrameLayout.LayoutParams(-1, -1));
            LinearLayout.LayoutParams pLp = new LinearLayout.LayoutParams(a.dp(54), a.dp(74));
            pLp.rightMargin = a.dp(12);
            row.addView(picBox, pLp);

            LinearLayout info = a.vertical();
            TextView tTv = a.text(item.title, 14.8f, 0xFFF8FAFC);
            tTv.setTypeface(null, Typeface.BOLD);
            tTv.setSingleLine(true);
            tTv.setEllipsize(TextUtils.TruncateAt.END);
            info.addView(tTv);

            String subText;
            if (!item.isFavorite && item.history != null) {
                WatchHistory.Entry h = item.history;
                int pct =
                        h.complete()
                                ? 100
                                : MobileLibraryPage.computeProgressPercent(h.position, h.duration);
                subText =
                        cleanEpisodeDisplay(h, item.title, cleanMode)
                                + "  ·  "
                                + (pct > 0 ? (pct + "%") : "刚刚开始");
            } else {
                int st =
                        MobileFavoritePostcard.styleForFavoriteKey(item.site, item.id, item.title);
                subText =
                        MobileLibraryPage.resolveFavoriteSiteName(a, item.site)
                                + " · "
                                + MobileFavoritePostcard.styleName(st);
            }
            TextView sTv = a.text(subText, 12f, 0x99CBD5E1);
            sTv.setSingleLine(true);
            sTv.setEllipsize(TextUtils.TruncateAt.END);
            sTv.setPadding(0, a.dp(4), 0, 0);
            info.addView(sTv);
            row.addView(info, new LinearLayout.LayoutParams(0, -2, 1f));

            FrameLayout actionBtn = new FrameLayout(a);
            actionBtn.setBackground(a.bg(0x1FFFFFFF, 999));
            MobileIcons.IconView actIc =
                    MobileIcons.create(
                            a,
                            item.isFavorite ? MobileIcons.IC_HEART_FILLED : MobileIcons.IC_TRASH,
                            13.5f,
                            item.isFavorite ? 0xFFFF4D6D : 0xCCDFE6F2);
            actionBtn.addView(
                    actIc, new FrameLayout.LayoutParams(a.dp(13.5f), a.dp(13.5f), Gravity.CENTER));
            MobileMotion.bindPress(actionBtn, 0.90f);
            Runnable removeRun =
                    () -> {
                        if (item.isFavorite && item.favorite != null) {
                            confirmRemoveFavorite(a, item.favorite, reloadAll);
                        } else if (item.history != null) {
                            confirmRemoveHistory(a, rawHistory, availSites, item.history, reloadAll);
                        }
                    };
            actionBtn.setOnClickListener(v -> removeRun.run());
            LinearLayout.LayoutParams abLp = new LinearLayout.LayoutParams(a.dp(32), a.dp(32));
            abLp.leftMargin = a.dp(8);
            row.addView(actionBtn, abLp);

            MobileMotion.bindPress(row, 0.98f);
            row.setOnClickListener(
                    v -> {
                        if (item.isFavorite && item.favorite != null) {
                            MobileLibraryPage.openFavoriteDetail(a, item.favorite, picBox);
                        } else if (item.history != null) {
                            a.resumeHistory(item.history);
                        }
                    });
            row.setOnLongClickListener(
                    v -> {
                        removeRun.run();
                        return true;
                    });
            listCard.addView(row, new LinearLayout.LayoutParams(-1, -2));
        }
        parent.addView(listCard, new LinearLayout.LayoutParams(-1, -2));
    }

    /** Mode 2: 海报墙 — 3-column (4 on tablet) HD poster grid. */
    private static void renderUnifiedPosterWall(
            final MainActivity a,
            final LinearLayout parent,
            final List<GalleryItem> items,
            final List<WatchHistory.Entry> rawHistory,
            final List<Cms.Site> availSites,
            int effectiveW,
            final Runnable reloadAll) {
        float effWDp =
                effectiveW / Math.max(1f, a.getResources().getDisplayMetrics().density);
        int cols = resolveGalleryPosterWallColumns(effWDp);
        int gapPx = a.dp(cols >= 6 ? 12 : 10);
        int cellW = Math.max(a.dp(88), (effectiveW - gapPx * (cols - 1)) / cols);
        int posterH = Math.round(cellW * 1.44f);
        final int cleanMode =
                MobileDetailScreen.effectiveEpisodeCleanMode(
                        a.mobilePrefs().getInt(Prefs.EPISODE_CLEAN_MODE, 1),
                        AiBetaGate.isUnlocked(a));

        LinearLayout wall = a.vertical();
        wall.setTag("unified-poster-wall");
        for (int i = 0; i < items.size(); i += cols) {
            LinearLayout row = a.row();
            for (int c = 0; c < cols; c++) {
                int idx = i + c;
                LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, -2, 1f);
                if (c > 0) lp.leftMargin = gapPx;
                if (idx < items.size()) {
                    final GalleryItem item = items.get(idx);
                    LinearLayout itemCol = a.vertical();
                    final FrameLayout posterBox = new FrameLayout(a);
                    posterBox.setBackground(a.bg(0xFF171A24, 14));
                    if (Build.VERSION.SDK_INT >= 21) {
                        posterBox.setOutlineProvider(ViewOutlineProvider.BACKGROUND);
                        UiCompat.setClipToOutline(posterBox, true);
                    }
                    ImageView iv = new ImageView(a);
                    iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
                    bindHdGalleryPoster(a, item, iv, idx < 9, true, null);
                    posterBox.addView(iv, new FrameLayout.LayoutParams(-1, -1));

                    View rim = new View(a);
                    GradientDrawable rimBg = new GradientDrawable();
                    rimBg.setColor(Color.TRANSPARENT);
                    rimBg.setCornerRadius(a.dp(14f));
                    rimBg.setStroke(1, 0x1FFFFFFF);
                    rim.setBackground(rimBg);
                    posterBox.addView(rim, new FrameLayout.LayoutParams(-1, -1));

                    itemCol.addView(posterBox, new LinearLayout.LayoutParams(-1, posterH));

                    TextView tTv = a.text(item.title, 13f, 0xFFF8FAFC);
                    tTv.setTypeface(null, Typeface.BOLD);
                    tTv.setSingleLine(true);
                    tTv.setEllipsize(TextUtils.TruncateAt.END);
                    tTv.setPadding(a.dp(1), a.dp(6), a.dp(1), 0);
                    itemCol.addView(tTv);

                    String sub =
                            (!item.isFavorite && item.history != null)
                                    ? cleanEpisodeDisplay(item.history, item.title, cleanMode)
                                    : MobileLibraryPage.resolveFavoriteSiteName(a, item.site);
                    TextView sTv = a.text(sub, 11f, 0x99CBD5E1);
                    sTv.setSingleLine(true);
                    sTv.setEllipsize(TextUtils.TruncateAt.END);
                    sTv.setPadding(a.dp(1), a.dp(2), a.dp(1), 0);
                    itemCol.addView(sTv);

                    MobileMotion.bindPress(itemCol, 0.96f);
                    itemCol.setOnClickListener(
                            v -> {
                                if (item.isFavorite && item.favorite != null) {
                                    MobileLibraryPage.openFavoriteDetail(
                                            a, item.favorite, posterBox);
                                } else if (item.history != null) {
                                    a.resumeHistory(item.history);
                                }
                            });
                    itemCol.setOnLongClickListener(
                            v -> {
                                if (item.isFavorite && item.favorite != null) {
                                    confirmRemoveFavorite(a, item.favorite, reloadAll);
                                } else if (item.history != null) {
                                    confirmRemoveHistory(
                                            a, rawHistory, availSites, item.history, reloadAll);
                                }
                                return true;
                            });
                    row.addView(itemCol, lp);
                } else {
                    row.addView(new View(a), lp);
                }
            }
            LinearLayout.LayoutParams rLp = new LinearLayout.LayoutParams(-1, -2);
            rLp.bottomMargin = a.dp(14);
            wall.addView(row, rLp);
        }
        parent.addView(wall, new LinearLayout.LayoutParams(-1, -2));
    }

    /**
     * Mode 1: 卡片堆叠 — Apple Wallet-grade interactive pinchable &amp; liftable card stack.
     * Supports two-finger pinch-to-zoom card spacing (persisted to {@link
     * Prefs#FAVORITES_STACK_SPREAD_PERMILLE}), tap-to-lift detail overlay (showing postcard /
     * drama card, region/year, cast, {@code 立即品鉴} &amp; {@code 取消收藏}), and smooth swipe-down
     * spring return back into the card's exact slot!
     */
    private static void renderInteractivePinchableStack(
            final MainActivity a,
            final LinearLayout parent,
            final FrameLayout liftedOverlayHost,
            final List<GalleryItem> items,
            final boolean isFavTab,
            final List<WatchHistory.Entry> rawHistory,
            final List<Cms.Site> availSites,
            int effectiveW,
            final Runnable reloadAll) {
        final int count = items.size();
        final float density = Math.max(1f, a.getResources().getDisplayMetrics().density);
        final int shadowPadPx = a.dp(10);
        final int cardW = Math.max(a.dp(220), Math.min(effectiveW - shadowPadPx * 2, a.dp(370)));
        final int cardH = Math.round(cardW / 1.56f);

        final int[] spreadPermille = {
            clampStackSpreadPermille(
                    a.mobilePrefs()
                            .getInt(
                                    Prefs.FAVORITES_STACK_SPREAD_PERMILLE,
                                    DEFAULT_STACK_SPREAD_PERMILLE))
        };

        // Subtle pinch hint pill
        final TextView pinchHintTv =
                a.text("点击卡片拉起品鉴  ·  双指捏合可调间距（已记忆）", 11.5f, 0x8CE2E8F0);
        pinchHintTv.setGravity(Gravity.CENTER);
        pinchHintTv.setPadding(0, 0, 0, a.dp(10));
        parent.addView(pinchHintTv, new LinearLayout.LayoutParams(-1, -2));

        final List<View> cardViews = new ArrayList<>(count);
        final FrameLayout[] stackHostRef = {null};
        final Runnable[] applySpacingRef = {null};

        final ScaleGestureDetector scaleDetector =
                new ScaleGestureDetector(
                        a,
                        new ScaleGestureDetector.SimpleOnScaleGestureListener() {
                            @Override
                            public boolean onScaleBegin(ScaleGestureDetector detector) {
                                if (stackHostRef[0] != null && stackHostRef[0].getParent() != null) {
                                    stackHostRef[0].getParent().requestDisallowInterceptTouchEvent(
                                            true);
                                }
                                return true;
                            }

                            @Override
                            public boolean onScale(ScaleGestureDetector detector) {
                                float sf = detector.getScaleFactor();
                                if (!Float.isFinite(sf) || sf <= 0f) return false;
                                int delta = Math.round((sf - 1f) * 720f);
                                if (delta != 0) {
                                    int next = clampStackSpreadPermille(spreadPermille[0] + delta);
                                    if (next != spreadPermille[0]) {
                                        spreadPermille[0] = next;
                                        pinchHintTv.setText(
                                                "卡片间距 " + Math.round(next / 10f) + "%  ·  松手自动记忆");
                                        if (applySpacingRef[0] != null) applySpacingRef[0].run();
                                    }
                                }
                                return true;
                            }

                            @Override
                            public void onScaleEnd(ScaleGestureDetector detector) {
                                if (stackHostRef[0] != null && stackHostRef[0].getParent() != null) {
                                    stackHostRef[0].getParent().requestDisallowInterceptTouchEvent(
                                            false);
                                }
                                a.mobilePrefs()
                                        .edit()
                                        .putInt(
                                                Prefs.FAVORITES_STACK_SPREAD_PERMILLE,
                                                spreadPermille[0])
                                        .apply();
                                pinchHintTv.setText("点击卡片拉起品鉴  ·  双指捏合可调间距（已记忆）");
                            }
                        });

        final FrameLayout stackHost =
                new FrameLayout(a) {
                    @Override
                    public boolean onInterceptTouchEvent(MotionEvent ev) {
                        scaleDetector.onTouchEvent(ev);
                        if (ev.getPointerCount() >= 2 || scaleDetector.isInProgress()) {
                            if (getParent() != null) {
                                getParent().requestDisallowInterceptTouchEvent(true);
                            }
                            return true;
                        }
                        return super.onInterceptTouchEvent(ev);
                    }

                    @Override
                    public boolean onTouchEvent(MotionEvent ev) {
                        scaleDetector.onTouchEvent(ev);
                        if (ev.getActionMasked() == MotionEvent.ACTION_UP
                                || ev.getActionMasked() == MotionEvent.ACTION_CANCEL) {
                            if (getParent() != null) {
                                getParent().requestDisallowInterceptTouchEvent(false);
                            }
                        }
                        return true;
                    }
                };
        stackHostRef[0] = stackHost;
        stackHost.setTag("favorites-postcard-stack");
        stackHost.setClipChildren(false);
        stackHost.setClipToPadding(false);

        final int cleanMode =
                MobileDetailScreen.effectiveEpisodeCleanMode(
                        a.mobilePrefs().getInt(Prefs.EPISODE_CLEAN_MODE, 1),
                        AiBetaGate.isUnlocked(a));
        final long nowMs = System.currentTimeMillis();

        for (int i = 0; i < count; i++) {
            final int idx = i;
            final GalleryItem item = items.get(i);
            final View card;
            if (item.isFavorite && item.favorite != null) {
                int style =
                        MobileFavoritePostcard.styleForFavoriteKey(
                                item.site, item.id, item.title);
                String siteDisplay = MobileLibraryPage.resolveFavoriteSiteName(a, item.site);
                card =
                        MobileFavoritePostcard.createCollectibleCard(
                                a,
                                style,
                                item.title,
                                siteDisplay,
                                item.poster,
                                cardW,
                                cardH,
                                shadowPadPx,
                                null,
                                null,
                                null);
            } else {
                card =
                        buildStackHistoryCard(
                                a, item, availSites, cleanMode, nowMs, cardW, cardH, shadowPadPx);
            }
            if (Build.VERSION.SDK_INT >= 21) {
                card.setTranslationZ(a.dp(2f + idx * 0.45f));
            }
            MobileMotion.bindTactilePress(card, 0.975f);
            card.setOnClickListener(
                    v -> {
                        if (scaleDetector.isInProgress()) return;
                        openLiftedCardDetailOverlay(
                                a,
                                liftedOverlayHost,
                                v,
                                item,
                                rawHistory,
                                availSites,
                                cleanMode,
                                nowMs,
                                reloadAll);
                    });
            cardViews.add(card);
            stackHost.addView(
                    card,
                    new FrameLayout.LayoutParams(
                            cardW + shadowPadPx * 2,
                            cardH + shadowPadPx * 2,
                            Gravity.TOP | Gravity.CENTER_HORIZONTAL));
        }

        applySpacingRef[0] =
                () -> {
                    float step = computeStackStepPx(spreadPermille[0], cardH, density);
                    for (int i = 0; i < count; i++) {
                        View cv = cardViews.get(i);
                        cv.setTranslationY(i * step);
                        float depthScale = Math.max(0.94f, 1f - Math.min(4, count - 1 - i) * 0.008f);
                        cv.setScaleX(depthScale);
                        cv.setScaleY(depthScale);
                    }
                    int totalH =
                            Math.round((count - 1) * step) + cardH + shadowPadPx * 2 + a.dp(16);
                    ViewGroup.LayoutParams lp = stackHost.getLayoutParams();
                    if (lp != null && Math.abs(lp.height - totalH) >= a.dp(4)) {
                        lp.height = totalH;
                        stackHost.setLayoutParams(lp);
                    }
                };

        int initH =
                Math.round((count - 1) * computeStackStepPx(spreadPermille[0], cardH, density))
                        + cardH
                        + shadowPadPx * 2
                        + a.dp(16);
        parent.addView(stackHost, new LinearLayout.LayoutParams(-1, initH));
        applySpacingRef[0].run();
    }

    /**
     * Full-screen 120Hz GPU-accelerated Lifted Card Detail Overlay:
     * lifts smoothly from the tapped stack card's exact window Y, shows the full postcard/drama
     * card + async-hydrated region/year &amp; cast + {@code 立即品鉴} &amp; {@code 取消收藏}, and
     * tracks downward swipe 1:1 to spring smoothly right back into its stack slot!
     */
    private static void openLiftedCardDetailOverlay(
            final MainActivity a,
            final FrameLayout overlayHost,
            final View sourceCard,
            final GalleryItem item,
            final List<WatchHistory.Entry> rawHistory,
            final List<Cms.Site> availSites,
            final int cleanMode,
            final long nowMs,
            final Runnable reloadAll) {
        if (a == null || overlayHost == null || a.isFinishing()) return;
        overlayHost.removeAllViews();
        overlayHost.setVisibility(View.VISIBLE);

        final int[] srcLoc = new int[2];
        if (sourceCard != null) sourceCard.getLocationInWindow(srcLoc);
        final int[] hostLoc = new int[2];
        overlayHost.getLocationInWindow(hostLoc);
        final float originTopY = srcLoc[1] - hostLoc[1];

        final View dimScrim = new View(a);
        dimScrim.setBackgroundColor(0xE007090E);
        dimScrim.setAlpha(0f);
        overlayHost.addView(dimScrim, new FrameLayout.LayoutParams(-1, -1));

        final LinearLayout sheet = a.vertical();
        sheet.setTag(TAG_LIFTED_OVERLAY);
        sheet.setGravity(Gravity.CENTER_HORIZONTAL);
        int topSafe = Math.max(a.dp(24), a.statusBarHeight() + a.dp(16));
        int botSafe = Math.max(a.dp(24), a.navigationBarHeight() + a.dp(18));
        int hPad = a.dp(20);
        sheet.setPadding(hPad, topSafe, hPad, botSafe);
        sheet.setClipChildren(false);
        sheet.setClipToPadding(false);

        // Top swipe-down indicator pill
        View grabBar = new View(a);
        grabBar.setBackground(a.bg(0x55FFFFFF, 999));
        LinearLayout.LayoutParams gbLp = new LinearLayout.LayoutParams(a.dp(40), a.dp(4));
        gbLp.bottomMargin = a.dp(14);
        sheet.addView(grabBar, gbLp);

        int heroW = Math.min(a.windowWidth() - hPad * 2, a.dp(348));
        int heroH = Math.round(heroW / 1.56f);
        int padPx = a.dp(8);
        final View heroCard;
        if (item.isFavorite && item.favorite != null) {
            int style =
                    MobileFavoritePostcard.styleForFavoriteKey(item.site, item.id, item.title);
            String siteDisplay = MobileLibraryPage.resolveFavoriteSiteName(a, item.site);
            heroCard =
                    MobileFavoritePostcard.createCollectibleCard(
                            a,
                            style,
                            item.title,
                            siteDisplay,
                            item.poster,
                            heroW - padPx * 2,
                            heroH,
                            padPx,
                            null,
                            null,
                            null);
        } else {
            heroCard =
                    buildStackHistoryCard(
                            a,
                            item,
                            availSites,
                            cleanMode,
                            nowMs,
                            heroW - padPx * 2,
                            heroH,
                            padPx);
        }
        sheet.addView(heroCard, new LinearLayout.LayoutParams(heroW, heroH + padPx * 2));

        a.gap(sheet, 14);

        // Metadata Card: Title + 国家/地区/年代 + 主演 + 简介/片源
        LinearLayout metaCard = a.vertical();
        metaCard.setPadding(a.dp(16), a.dp(14), a.dp(16), a.dp(14));
        GradientDrawable mcBg = a.bg(0xFF151822, 20);
        mcBg.setStroke(MobileTheme.hairlinePx(a), 0x26FFFFFF);
        metaCard.setBackground(mcBg);

        TextView mTitle = a.text(item.title, 19f, 0xFFF8FAFC);
        mTitle.setTypeface(null, Typeface.BOLD);
        mTitle.setMaxLines(2);
        mTitle.setEllipsize(TextUtils.TruncateAt.END);
        metaCard.addView(mTitle);

        String initSite =
                item.isFavorite
                        ? MobileLibraryPage.resolveFavoriteSiteName(a, item.site)
                        : resolveSiteName(availSites, item.site);
        String initRegionYear =
                !item.year.isEmpty() ? (item.year + "  ·  " + initSite) : initSite;
        final TextView regionYearTv =
                a.text(
                        "地区年代：" + (initRegionYear.isEmpty() ? "正在获取…" : initRegionYear),
                        12.5f,
                        0xCCDFE6F2);
        regionYearTv.setTag("lifted-card-region-year");
        regionYearTv.setPadding(0, a.dp(8), 0, 0);
        metaCard.addView(regionYearTv);

        final TextView castTv = a.text("主演：正在加载演职员信息…", 12.5f, 0xA8CBD5E1);
        castTv.setTag("lifted-card-cast");
        castTv.setMaxLines(2);
        castTv.setEllipsize(TextUtils.TruncateAt.END);
        castTv.setPadding(0, a.dp(6), 0, 0);
        metaCard.addView(castTv);

        if (!item.isFavorite && item.history != null) {
            WatchHistory.Entry h = item.history;
            String epLine =
                    cleanEpisodeDisplay(h, item.title, cleanMode)
                            + "  ·  "
                            + formatProgressAndRemaining(h.position, h.duration, h.complete());
            TextView histStatusTv = a.text("观看进度：" + epLine, 12f, 0xFF7CD474);
            histStatusTv.setPadding(0, a.dp(6), 0, 0);
            metaCard.addView(histStatusTv);
        }

        sheet.addView(metaCard, new LinearLayout.LayoutParams(heroW, -2));

        // Async hydrate region/country/year & cast via TMDB when not in private mode
        if (!a.privateMode && TmdbService.isConfigured(a)) {
            TmdbService.enrichDetailAsync(
                    a,
                    item.title,
                    1,
                    meta -> {
                        if (a.isFinishing() || overlayHost.getVisibility() != View.VISIBLE) return;
                        if (meta == null) {
                            castTv.setText("主演：暂无演职员信息");
                            return;
                        }
                        StringBuilder ry = new StringBuilder();
                        String countries =
                                TmdbService.localizeOriginCountries(meta.originCountries, 2);
                        if (!countries.isEmpty()) ry.append(countries);
                        if (meta.releaseYear != null && !meta.releaseYear.trim().isEmpty()) {
                            if (ry.length() > 0) ry.append("  ·  ");
                            ry.append(meta.releaseYear.trim());
                        }
                        if (meta.genres != null && !meta.genres.trim().isEmpty()) {
                            if (ry.length() > 0) ry.append("  ·  ");
                            ry.append(meta.genres.trim());
                        }
                        if (ry.length() > 0) {
                            regionYearTv.setText("地区年代：" + ry);
                        }
                        if (meta.castLine != null && !meta.castLine.trim().isEmpty()) {
                            castTv.setText("主演：" + meta.castLine.trim());
                        } else {
                            castTv.setText("主演：暂无演职员信息");
                        }
                    });
        } else {
            castTv.setText(
                    a.privateMode
                            ? "主演：隐私模式已保护"
                            : "主演：在设置中配置 TMDB 密钥可补全演职员");
        }

        a.gap(sheet, 18);

        // Two Action Buttons: [立即品鉴] + [取消收藏]
        LinearLayout btnRow = a.row();
        btnRow.setGravity(Gravity.CENTER_VERTICAL);

        final Runnable[] dismissRef = {null};

        LinearLayout watchBtn = a.row();
        watchBtn.setTag("lifted-card-watch-btn");
        watchBtn.setGravity(Gravity.CENTER);
        watchBtn.setBackground(a.bg(0xFFF8FAFC, 999));
        MobileIcons.IconView pIc = MobileIcons.create(a, MobileIcons.IC_PLAY, 15f, 0xFF0A0C10);
        pIc.setFilled(true);
        LinearLayout.LayoutParams piLp = new LinearLayout.LayoutParams(a.dp(15), a.dp(15));
        piLp.rightMargin = a.dp(6);
        watchBtn.addView(pIc, piLp);
        TextView wLbl = a.text("立即品鉴", 14.5f, 0xFF0A0C10);
        wLbl.setTypeface(null, Typeface.BOLD);
        watchBtn.addView(wLbl);
        MobileMotion.bindTactilePress(watchBtn, 0.96f);
        watchBtn.setOnClickListener(
                v -> {
                    overlayHost.setVisibility(View.GONE);
                    overlayHost.removeAllViews();
                    if (sourceCard != null) sourceCard.setAlpha(1f);
                    if (item.isFavorite && item.favorite != null) {
                        MobileLibraryPage.openFavoriteDetail(a, item.favorite, heroCard);
                    } else if (item.history != null) {
                        a.resumeHistory(item.history);
                    }
                });
        LinearLayout.LayoutParams wLp = new LinearLayout.LayoutParams(0, a.dp(48), 1f);
        wLp.rightMargin = a.dp(10);
        btnRow.addView(watchBtn, wLp);

        final boolean currentlyFaved =
                Favorites.contains(a.prefs.getString(Prefs.FAVORITES, "[]"), item.site, item.id);
        LinearLayout unfavBtn = a.row();
        unfavBtn.setTag("lifted-card-unfav-btn");
        unfavBtn.setGravity(Gravity.CENTER);
        GradientDrawable ufBg = a.bg(0x2EFF4D6D, 999);
        ufBg.setStroke(MobileTheme.hairlinePx(a), 0x66FF4D6D);
        unfavBtn.setBackground(ufBg);
        MobileIcons.IconView hIc =
                MobileIcons.create(
                        a,
                        currentlyFaved ? MobileIcons.IC_HEART_FILLED : MobileIcons.IC_TRASH,
                        14.5f,
                        0xFFFF6B81);
        LinearLayout.LayoutParams hiLp = new LinearLayout.LayoutParams(a.dp(14.5f), a.dp(14.5f));
        hiLp.rightMargin = a.dp(6);
        unfavBtn.addView(hIc, hiLp);
        TextView ufLbl = a.text(currentlyFaved || item.isFavorite ? "取消收藏" : "移除记录", 14f, 0xFFFF8FA3);
        ufLbl.setTypeface(null, Typeface.BOLD);
        unfavBtn.addView(ufLbl);
        MobileMotion.bindTactilePress(unfavBtn, 0.96f);
        unfavBtn.setOnClickListener(
                v -> {
                    if (currentlyFaved || item.isFavorite) {
                        CloudSyncDialog.removeFavoriteWithTombstone(
                                a,
                                item.site,
                                item.id,
                                () -> {
                                    if (dismissRef[0] != null) dismissRef[0].run();
                                    a.toast("已取消收藏");
                                    if (reloadAll != null) reloadAll.run();
                                });
                    } else if (item.history != null) {
                        confirmRemoveHistory(
                                a,
                                rawHistory,
                                availSites,
                                item.history,
                                () -> {
                                    if (dismissRef[0] != null) dismissRef[0].run();
                                    if (reloadAll != null) reloadAll.run();
                                });
                    }
                });
        btnRow.addView(unfavBtn, new LinearLayout.LayoutParams(0, a.dp(48), 1f));
        sheet.addView(btnRow, new LinearLayout.LayoutParams(heroW, -2));

        TextView swipeTip = a.text("向下滑动放回卡堆", 11.5f, 0x73E2E8F0);
        swipeTip.setPadding(0, a.dp(16), 0, 0);
        sheet.addView(swipeTip);

        // Swipe-down 1:1 spring return container
        final int touchSlop = ViewConfiguration.get(a).getScaledTouchSlop();
        final boolean[] dismissing = {false};

        dismissRef[0] =
                () -> {
                    if (dismissing[0]) return;
                    dismissing[0] = true;
                    float targetTy = Math.max(a.dp(220), originTopY - topSafe);
                    sheet.setLayerType(View.LAYER_TYPE_HARDWARE, null);
                    sheet.animate().cancel();
                    dimScrim.animate().cancel();
                    dimScrim.animate().alpha(0f).setDuration(240L).start();
                    sheet.animate()
                            .translationY(targetTy)
                            .scaleX(0.92f)
                            .scaleY(0.92f)
                            .alpha(0f)
                            .setDuration(260L)
                            .setInterpolator(MotionTokens.createDecelerateInterpolator())
                            .withEndAction(
                                    () -> {
                                        sheet.setLayerType(View.LAYER_TYPE_NONE, null);
                                        if (sourceCard != null) sourceCard.setAlpha(1f);
                                        overlayHost.setVisibility(View.GONE);
                                        overlayHost.removeAllViews();
                                    })
                            .start();
                };

        FrameLayout dragWrapper =
                new FrameLayout(a) {
                    private float downY;
                    private boolean draggingDown;
                    private VelocityTracker vt;

                    @Override
                    public boolean onInterceptTouchEvent(MotionEvent ev) {
                        if (dismissing[0]) return true;
                        int act = ev.getActionMasked();
                        if (act == MotionEvent.ACTION_DOWN) {
                            downY = ev.getRawY();
                            draggingDown = false;
                            if (vt != null) vt.recycle();
                            vt = VelocityTracker.obtain();
                            vt.addMovement(ev);
                            return false;
                        } else if (act == MotionEvent.ACTION_MOVE) {
                            if (vt != null) vt.addMovement(ev);
                            float dy = ev.getRawY() - downY;
                            if (dy > touchSlop) {
                                draggingDown = true;
                                return true;
                            }
                        }
                        return false;
                    }

                    @Override
                    public boolean onTouchEvent(MotionEvent ev) {
                        if (dismissing[0]) return true;
                        if (vt == null) vt = VelocityTracker.obtain();
                        vt.addMovement(ev);
                        int act = ev.getActionMasked();
                        if (act == MotionEvent.ACTION_MOVE) {
                            float dy = ev.getRawY() - downY;
                            float appliedY =
                                    dy >= 0f ? dy : MobileMotion.rubberBand(dy, a.dp(48));
                            sheet.setTranslationY(appliedY);
                            float prog = Math.max(0f, Math.min(1f, appliedY / a.dp(280)));
                            float sc = 1f - prog * 0.08f;
                            sheet.setScaleX(sc);
                            sheet.setScaleY(sc);
                            dimScrim.setAlpha(Math.max(0f, 1f - prog * 0.85f));
                            return true;
                        } else if (act == MotionEvent.ACTION_UP
                                || act == MotionEvent.ACTION_CANCEL) {
                            vt.computeCurrentVelocity(1000, 6000f);
                            float vy = vt.getYVelocity();
                            vt.recycle();
                            vt = null;
                            float dy = sheet.getTranslationY();
                            if (dy > a.dp(88) || vy > 720f) {
                                dismissRef[0].run();
                            } else {
                                sheet.animate()
                                        .translationY(0f)
                                        .scaleX(1f)
                                        .scaleY(1f)
                                        .setDuration(240L)
                                        .setInterpolator(
                                                MotionTokens.createDecelerateInterpolator())
                                        .start();
                                dimScrim.animate().alpha(1f).setDuration(200L).start();
                            }
                            draggingDown = false;
                            return true;
                        }
                        return true;
                    }
                };
        dragWrapper.addView(sheet, new FrameLayout.LayoutParams(-1, -1));
        dimScrim.setOnClickListener(v -> dismissRef[0].run());
        overlayHost.addView(dragWrapper, new FrameLayout.LayoutParams(-1, -1));

        // 120Hz GPU Lift-In Animation from tapped card's exact window Y
        if (sourceCard != null) sourceCard.setAlpha(0.15f);
        if (!MobileMotion.isReduced(a)) {
            float startTy = Math.max(a.dp(40), Math.min(a.windowHeight() * 0.65f, originTopY - topSafe));
            sheet.setTranslationY(startTy);
            sheet.setScaleX(0.92f);
            sheet.setScaleY(0.92f);
            sheet.setAlpha(0.45f);
            sheet.setLayerType(View.LAYER_TYPE_HARDWARE, null);
            dimScrim.animate().alpha(1f).setDuration(240L).start();
            sheet.animate()
                    .translationY(0f)
                    .scaleX(1f)
                    .scaleY(1f)
                    .alpha(1f)
                    .setDuration(300L)
                    .setInterpolator(MotionTokens.createDecelerateInterpolator())
                    .withEndAction(() -> sheet.setLayerType(View.LAYER_TYPE_NONE, null))
                    .start();
        } else {
            dimScrim.setAlpha(1f);
            sheet.setAlpha(1f);
        }
    }

    private static View buildStackHistoryCard(
            MainActivity a,
            GalleryItem item,
            List<Cms.Site> availSites,
            int cleanMode,
            long nowMs,
            int cardW,
            int cardH,
            int shadowPadPx) {
        FrameLayout outer = new FrameLayout(a);
        outer.setPadding(shadowPadPx, shadowPadPx, shadowPadPx, shadowPadPx);
        FrameLayout card = new FrameLayout(a);
        GradientDrawable bg = a.bg(0xFF171B26, 20);
        bg.setStroke(MobileTheme.hairlinePx(a), 0x2EFFFFFF);
        card.setBackground(bg);
        if (Build.VERSION.SDK_INT >= 21) {
            card.setOutlineProvider(ViewOutlineProvider.BACKGROUND);
            UiCompat.setClipToOutline(card, true);
            UiCompat.setElevation(card, a.dp(8f));
        }

        // Blurred/dimmed HD poster full bleed background (hydrated from thumbIv's single load)
        final ImageView bgIv = new ImageView(a);
        bgIv.setScaleType(ImageView.ScaleType.CENTER_CROP);
        bgIv.setAlpha(0.42f);
        card.addView(bgIv, new FrameLayout.LayoutParams(-1, -1));

        View grad = new View(a);
        grad.setBackground(
                new GradientDrawable(
                        GradientDrawable.Orientation.LEFT_RIGHT,
                        new int[] {0xE610131C, 0xB810131C, 0x5510131C}));
        card.addView(grad, new FrameLayout.LayoutParams(-1, -1));

        LinearLayout innerRow = a.row();
        innerRow.setGravity(Gravity.CENTER_VERTICAL);
        innerRow.setPadding(a.dp(14), a.dp(14), a.dp(14), a.dp(14));

        FrameLayout thumbBox = new FrameLayout(a);
        thumbBox.setBackground(a.bg(0xFF232836, 12));
        if (Build.VERSION.SDK_INT >= 21) {
            thumbBox.setOutlineProvider(ViewOutlineProvider.BACKGROUND);
            UiCompat.setClipToOutline(thumbBox, true);
        }
        ImageView thumbIv = new ImageView(a);
        thumbIv.setScaleType(ImageView.ScaleType.CENTER_CROP);
        bindHdGalleryPoster(
                a,
                item,
                thumbIv,
                false,
                true,
                bmp -> {
                    if (bmp != null && !bmp.isRecycled()) {
                        bgIv.setImageBitmap(bmp);
                    }
                });
        thumbBox.addView(thumbIv, new FrameLayout.LayoutParams(-1, -1));
        int thumbH = Math.max(a.dp(92), cardH - a.dp(28));
        int thumbW = Math.round(thumbH * 0.68f);
        LinearLayout.LayoutParams thLp = new LinearLayout.LayoutParams(thumbW, thumbH);
        thLp.rightMargin = a.dp(14);
        innerRow.addView(thumbBox, thLp);

        LinearLayout textCol = a.vertical();
        TextView titleTv = a.text(item.title, 16.5f, 0xFFF8FAFC);
        titleTv.setTypeface(null, Typeface.BOLD);
        titleTv.setMaxLines(2);
        titleTv.setEllipsize(TextUtils.TruncateAt.END);
        textCol.addView(titleTv);

        WatchHistory.Entry h = item.history;
        if (h != null) {
            String epLabel = cleanEpisodeDisplay(h, item.title, cleanMode);
            String siteName = resolveSiteName(availSites, h.site);
            TextView epTv =
                    a.text(
                            siteName.isEmpty() ? epLabel : (epLabel + " · " + siteName),
                            12f,
                            0xCCDFE6F2);
            epTv.setSingleLine(true);
            epTv.setEllipsize(TextUtils.TruncateAt.END);
            epTv.setPadding(0, a.dp(6), 0, a.dp(10));
            textCol.addView(epTv);

            int pct =
                    h.complete()
                            ? 100
                            : MobileLibraryPage.computeProgressPercent(h.position, h.duration);
            GalleryProgressBarView bar = new GalleryProgressBarView(a);
            bar.setProgress(pct / 100f, h.complete() ? 0xFF60A5FA : 0xFF7CD474);
            textCol.addView(bar, new LinearLayout.LayoutParams(-1, a.dp(4.5f)));

            String rel = MobileLibraryPage.formatRelativeWatchTime(h.updated, nowMs);
            TextView metaTv =
                    a.text(
                            formatProgressAndRemaining(h.position, h.duration, h.complete())
                                    + (rel.isEmpty() ? "" : (" · " + rel)),
                            11f,
                            0x99CBD5E1);
            metaTv.setSingleLine(true);
            metaTv.setEllipsize(TextUtils.TruncateAt.END);
            metaTv.setPadding(0, a.dp(6), 0, 0);
            textCol.addView(metaTv);
        }
        innerRow.addView(textCol, new LinearLayout.LayoutParams(0, -2, 1f));
        card.addView(innerRow, new FrameLayout.LayoutParams(-1, -1));
        outer.addView(card, new FrameLayout.LayoutParams(cardW, cardH));
        return outer;
    }

    private static View buildHistoryCinemaCard(
            MainActivity a,
            GalleryItem item,
            List<Cms.Site> availSites,
            int cleanMode,
            long nowMs,
            int effectiveW,
            Runnable onClick,
            Runnable onRemove) {
        LinearLayout card = a.row();
        card.setGravity(Gravity.CENTER_VERTICAL);
        card.setPadding(a.dp(12), a.dp(12), a.dp(14), a.dp(12));
        GradientDrawable cBg = a.bg(0xFF151822, 18);
        cBg.setStroke(MobileTheme.hairlinePx(a), 0x24FFFFFF);
        card.setBackground(cBg);

        FrameLayout picBox = new FrameLayout(a);
        picBox.setBackground(a.bg(0xFF232734, 12));
        if (Build.VERSION.SDK_INT >= 21) {
            picBox.setOutlineProvider(ViewOutlineProvider.BACKGROUND);
            UiCompat.setClipToOutline(picBox, true);
        }
        ImageView pic = new ImageView(a);
        pic.setScaleType(ImageView.ScaleType.CENTER_CROP);
        bindHdGalleryPoster(a, item, pic, false, true, null);
        picBox.addView(pic, new FrameLayout.LayoutParams(-1, -1));
        LinearLayout.LayoutParams pLp = new LinearLayout.LayoutParams(a.dp(64), a.dp(88));
        pLp.rightMargin = a.dp(13);
        card.addView(picBox, pLp);

        LinearLayout col = a.vertical();
        TextView tv = a.text(item.title, 15.5f, 0xFFF8FAFC);
        tv.setTypeface(null, Typeface.BOLD);
        tv.setSingleLine(true);
        tv.setEllipsize(TextUtils.TruncateAt.END);
        col.addView(tv);

        WatchHistory.Entry h = item.history;
        if (h != null) {
            String siteName = resolveSiteName(availSites, h.site);
            String epLabel = cleanEpisodeDisplay(h, item.title, cleanMode);
            TextView epTv =
                    a.text(
                            siteName.isEmpty() ? epLabel : (epLabel + "  ·  " + siteName),
                            12f,
                            0xA8CBD5E1);
            epTv.setSingleLine(true);
            epTv.setEllipsize(TextUtils.TruncateAt.END);
            epTv.setPadding(0, a.dp(4), 0, a.dp(9));
            col.addView(epTv);

            int pct =
                    h.complete()
                            ? 100
                            : MobileLibraryPage.computeProgressPercent(h.position, h.duration);
            GalleryProgressBarView miniBar = new GalleryProgressBarView(a);
            miniBar.setProgress(pct / 100f, h.complete() ? 0xFF60A5FA : 0xFF7CD474);
            col.addView(miniBar, new LinearLayout.LayoutParams(-1, a.dp(4.5f)));

            String rel = MobileLibraryPage.formatRelativeWatchTime(h.updated, nowMs);
            TextView remTv =
                    a.text(
                            formatProgressAndRemaining(h.position, h.duration, h.complete())
                                    + (rel.isEmpty() ? "" : ("  ·  " + rel)),
                            11.2f,
                            0x8CE2E8F0);
            remTv.setSingleLine(true);
            remTv.setEllipsize(TextUtils.TruncateAt.END);
            remTv.setPadding(0, a.dp(5), 0, 0);
            col.addView(remTv);
        }
        card.addView(col, new LinearLayout.LayoutParams(0, -2, 1f));

        FrameLayout delBtn = new FrameLayout(a);
        delBtn.setBackground(a.bg(0x1EFFFFFF, 999));
        MobileIcons.IconView tIc = MobileIcons.create(a, MobileIcons.IC_TRASH, 14f, 0xCCDFE6F2);
        delBtn.addView(tIc, new FrameLayout.LayoutParams(a.dp(14), a.dp(14), Gravity.CENTER));
        MobileMotion.bindPress(delBtn, 0.90f);
        delBtn.setOnClickListener(v -> onRemove.run());
        LinearLayout.LayoutParams dLp = new LinearLayout.LayoutParams(a.dp(34), a.dp(34));
        dLp.leftMargin = a.dp(10);
        card.addView(delBtn, dLp);

        MobileMotion.bindTactilePress(card, 0.97f);
        card.setOnClickListener(v -> onClick.run());
        card.setOnLongClickListener(
                v -> {
                    onRemove.run();
                    return true;
                });
        return card;
    }

    /** Loads HD poster for every gallery/list item via {@link ImageLoader#loadHeroHdPoster}. */
    private static void bindHdGalleryPoster(
            MainActivity a,
            GalleryItem item,
            ImageView iv,
            boolean syncDiskHit,
            ImageLoader.BitmapCallback onBitmapReady) {
        bindHdGalleryPoster(a, item, iv, syncDiskHit, false, onBitmapReady);
    }

    private static void bindHdGalleryPoster(
            MainActivity a,
            GalleryItem item,
            ImageView iv,
            boolean syncDiskHit,
            boolean compactCard,
            ImageLoader.BitmapCallback onBitmapReady) {
        if (a == null || item == null || iv == null) return;
        ImageLoader.loadHeroHdPoster(
                a,
                item.toVideoForPoster(),
                iv,
                a.privateMode,
                syncDiskHit,
                compactCard,
                onBitmapReady);
    }

    private static void confirmRemoveHistory(
            MainActivity a,
            List<WatchHistory.Entry> rawHistory,
            List<Cms.Site> availSites,
            WatchHistory.Entry cur,
            Runnable reloadAll) {
        String title = resolveTitle(cur);
        MobileBottomSheet.showConfirm(
                a,
                "移除观看记录？",
                "将从播放历史中移除《" + title + "》的观看进度。",
                "确认移除",
                true,
                () ->
                        CloudSyncDialog.removeHistoriesWithTombstone(
                                a,
                                CrossSourceHistoryMerger.matchingKeysForRemoval(
                                        rawHistory,
                                        cur,
                                        availSites,
                                        CrossSourceHistoryMerger.isEnabled(a)),
                                reloadAll));
    }

    private static void confirmRemoveFavorite(
            MainActivity a, Favorites.Entry fav, Runnable reloadAll) {
        MobileBottomSheet.showConfirm(
                a,
                "取消收藏影片？",
                "将把《" + fav.title + "》移出收藏列表。",
                "取消收藏",
                true,
                () ->
                        CloudSyncDialog.removeFavoriteWithTombstone(
                                a, fav.site, fav.id, reloadAll));
    }

    private static String resolveTitle(WatchHistory.Entry e) {
        if (e == null) return "未命名影片";
        if (e.title != null && !e.title.trim().isEmpty()) return e.title.trim();
        if (e.episode != null && !e.episode.trim().isEmpty()) return e.episode.trim();
        if (e.id != null && !e.id.trim().isEmpty()) return e.id.trim();
        return "未命名影片";
    }

    private static String cleanEpisodeDisplay(
            WatchHistory.Entry e, String workTitle, int cleanMode) {
        if (e == null) return "继续观看";
        String ep = e.episode == null ? "" : e.episode.trim();
        if (ep.isEmpty()) {
            return e.index > 0 ? ("第" + (e.index + 1) + "集") : "正片";
        }
        if (cleanMode > 0) {
            EpisodeNameCleaner.CleanedEpisode cl =
                    EpisodeNameCleaner.clean(ep, workTitle, e.index + 1);
            if (cl != null && cl.shortLabel != null && !cl.shortLabel.trim().isEmpty()) {
                return cl.shortLabel.trim();
            }
        }
        return ep;
    }

    private static String resolveSiteName(List<Cms.Site> sites, String siteKey) {
        if (siteKey == null || siteKey.trim().isEmpty()) return "";
        if (sites != null) {
            for (Cms.Site s : sites) {
                if (s != null
                        && siteKey.equals(s.key)
                        && s.name != null
                        && !s.name.trim().isEmpty()) {
                    return s.name.trim();
                }
            }
        }
        return siteKey.trim();
    }

    // =========================================================================
    // Custom Views: Ambient Glow, Slim Rounded Progress, & 120Hz 3D CoverFlow
    // =========================================================================

    private static final class GalleryAmbientView extends View {
        private final Paint radialPaint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.DITHER_FLAG);
        private final Paint bottomFadePaint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.DITHER_FLAG);
        private int activeColor = 0xFF432818;
        private int shaderW = -1;
        private int shaderH = -1;
        private int shaderColor = 0;

        GalleryAmbientView(MainActivity a) {
            super(a);
            setClickable(false);
            setFocusable(false);
        }

        void setColors(int leftColor, int rightColor, float frac) {
            int blended =
                    MobileTheme.blend(leftColor, rightColor, Math.max(0f, Math.min(1f, frac)));
            if (blended != activeColor) {
                activeColor = blended;
                shaderColor = 0;
                invalidate();
            }
        }

        @Override
        protected void onDraw(Canvas canvas) {
            int w = getWidth();
            int h = getHeight();
            if (w <= 0 || h <= 0) return;
            if (w != shaderW || h != shaderH || activeColor != shaderColor) {
                shaderW = w;
                shaderH = h;
                shaderColor = activeColor;
                int base = activeColor | 0xFF000000;
                radialPaint.setShader(
                        new RadialGradient(
                                w * 0.5f,
                                h * 0.30f,
                                Math.max(w * 0.68f, h * 0.68f),
                                new int[] {
                                    MobileTheme.withAlpha(base, 0x92),
                                    MobileTheme.withAlpha(base, 0x4A),
                                    MobileTheme.withAlpha(base, 0x16),
                                    0x000A0B0F
                                },
                                new float[] {0f, 0.44f, 0.76f, 1f},
                                Shader.TileMode.CLAMP));
                bottomFadePaint.setShader(
                        new LinearGradient(
                                0f,
                                h * 0.48f,
                                0f,
                                h,
                                new int[] {0x000A0B0F, 0x5E0A0B0F, 0xC80A0B0F, 0xFF0A0B0F},
                                new float[] {0f, 0.38f, 0.72f, 1f},
                                Shader.TileMode.CLAMP));
            }
            canvas.drawRect(0f, 0f, w, h, radialPaint);
            canvas.drawRect(0f, h * 0.48f, w, h, bottomFadePaint);
        }
    }

    private static final class GalleryProgressBarView extends View {
        private final Paint trackPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint fillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rect = new RectF();
        private float progress = 0f;

        GalleryProgressBarView(MainActivity a) {
            super(a);
            trackPaint.setColor(0x2BFFFFFF);
            fillPaint.setColor(0xFF7CD474);
        }

        void setProgress(float frac, int color) {
            this.progress = Math.max(0f, Math.min(1f, frac));
            this.fillPaint.setColor(color);
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            int w = getWidth();
            int h = getHeight();
            if (w <= 0 || h <= 0) return;
            float r = h * 0.5f;
            rect.set(0f, 0f, w, h);
            canvas.drawRoundRect(rect, r, r, trackPaint);
            if (progress > 0.005f) {
                float fw = Math.max(h, w * progress);
                rect.set(0f, 0f, Math.min(w, fw), h);
                canvas.drawRoundRect(rect, r, r, fillPaint);
            }
        }
    }

    private static final class MirrorReflectionView extends View {
        private final Paint bmpPaint =
                new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        private final Paint maskPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Rect srcRect = new Rect();
        private final RectF dstRect = new RectF();
        private Bitmap bitmap;
        private int cachedH = -1;

        MirrorReflectionView(MainActivity a) {
            super(a);
            maskPaint.setXfermode(new PorterDuffXfermode(PorterDuff.Mode.DST_IN));
            if (Build.VERSION.SDK_INT >= 16) {
                setLayerType(LAYER_TYPE_HARDWARE, null);
            }
        }

        void setBitmap(Bitmap next) {
            if (this.bitmap != next) {
                this.bitmap = next;
                invalidate();
            }
        }

        @Override
        protected void onDraw(Canvas canvas) {
            if (bitmap == null || bitmap.isRecycled()) return;
            int w = getWidth();
            int h = getHeight();
            if (w <= 0 || h <= 0) return;
            if (cachedH != h) {
                cachedH = h;
                maskPaint.setShader(
                        new LinearGradient(
                                0f,
                                0f,
                                0f,
                                h,
                                new int[] {0x40FFFFFF, 0x16FFFFFF, 0x00FFFFFF},
                                new float[] {0f, 0.52f, 1f},
                                Shader.TileMode.CLAMP));
            }
            int bw = bitmap.getWidth();
            int bh = bitmap.getHeight();
            if (bw <= 0 || bh <= 0) return;
            int sliceH = Math.max(1, Math.min(bh, Math.round(bh * 0.24f)));
            srcRect.set(0, bh - sliceH, bw, bh);
            dstRect.set(0f, 0f, w, h);

            canvas.save();
            canvas.translate(0f, h);
            canvas.scale(1f, -1f);
            canvas.drawBitmap(bitmap, srcRect, dstRect, bmpPaint);
            canvas.restore();

            canvas.drawRect(0f, 0f, w, h, maskPaint);
        }
    }

    /**
     * 120Hz Virtualized 5-Slot 3D CoverFlow Carousel with HD poster loading ({@link
     * ImageLoader#loadHeroHdPoster}), real perspective tilt, floor mirror reflection, tactile
     * center-crossing haptics, and critically damped {@link MotionSpring} settle.
     */
    static final class CoverFlowGalleryView extends FrameLayout {
        interface GalleryListener {
            void onFractionalScroll(int leftColor, int rightColor, float frac);

            void onFocusedIndexChanged(int index);

            void onCenterCardTapped(GalleryItem entry, View sourceView);
        }

        private static final int POOL_SIZE = 7;

        private final MainActivity a;
        private final List<GalleryItem> items;
        private final int[] itemColors;
        private final int cardW;
        private final int cardH;
        private final int reflH;
        private final boolean wideStage;
        private final float dpUnit;
        private final int touchSlop;
        private final GalleryListener listener;
        private final CardSlot[] slots = new CardSlot[POOL_SIZE];

        private float scrollPage;
        private int focusedIndex;
        private float downRawX;
        private float downRawY;
        private float dragStartPage;
        private boolean dragging;
        private VelocityTracker vt;
        private MotionSpring snapSpring;
        private MotionLoop.Step snapStep;

        private final class CardSlot {
            final LinearLayout container;
            final FrameLayout posterCard;
            final ImageView posterImg;
            final View dimVeil;
            final MirrorReflectionView reflection;
            int boundIndex = -1;
            String boundKey = null;

            CardSlot() {
                container = a.vertical();
                container.setGravity(Gravity.CENTER_HORIZONTAL);
                container.setClipChildren(false);
                container.setClipToPadding(false);

                posterCard = new FrameLayout(a);
                final float radPx = a.dp(18f);
                GradientDrawable baseBg = new GradientDrawable();
                baseBg.setColor(0xFF1A1E29);
                baseBg.setCornerRadius(radPx);
                posterCard.setBackground(baseBg);
                if (Build.VERSION.SDK_INT >= 21) {
                    posterCard.setOutlineProvider(
                            new ViewOutlineProvider() {
                                @Override
                                public void getOutline(View view, Outline outline) {
                                    if (view.getWidth() > 0 && view.getHeight() > 0) {
                                        outline.setRoundRect(
                                                0, 0, view.getWidth(), view.getHeight(), radPx);
                                    }
                                }
                            });
                    UiCompat.setClipToOutline(posterCard, true);
                }
                UiCompat.setElevation(posterCard, a.dp(14f));

                posterImg =
                        new ImageView(a) {
                            @Override
                            public void setImageBitmap(Bitmap bm) {
                                super.setImageBitmap(bm);
                                onBitmapReady(bm);
                            }

                            @Override
                            public void setImageDrawable(Drawable d) {
                                super.setImageDrawable(d);
                                if (d instanceof BitmapDrawable) {
                                    onBitmapReady(((BitmapDrawable) d).getBitmap());
                                }
                            }

                            private void onBitmapReady(Bitmap bm) {
                                reflection.setBitmap(bm);
                                if (bm != null
                                        && !bm.isRecycled()
                                        && boundIndex >= 0
                                        && boundIndex < itemColors.length) {
                                    int extracted =
                                            MobileHomePage.extractHeroLowerBandColor(
                                                    bm, itemColors[boundIndex]);
                                    itemColors[boundIndex] = extracted;
                                    notifyAmbient();
                                }
                            }
                        };
                posterImg.setScaleType(ImageView.ScaleType.CENTER_CROP);
                posterCard.addView(posterImg, new FrameLayout.LayoutParams(-1, -1));

                View rimOverlay = new View(a);
                GradientDrawable rimDrawable = new GradientDrawable();
                rimDrawable.setColor(Color.TRANSPARENT);
                rimDrawable.setCornerRadius(radPx);
                rimDrawable.setStroke(Math.max(1, a.dp(0.9f)), 0x36FFFFFF);
                rimOverlay.setBackground(rimDrawable);
                posterCard.addView(rimOverlay, new FrameLayout.LayoutParams(-1, -1));

                dimVeil = new View(a);
                dimVeil.setBackgroundColor(0xFF06080D);
                dimVeil.setAlpha(0f);
                posterCard.addView(dimVeil, new FrameLayout.LayoutParams(-1, -1));

                container.addView(posterCard, new LinearLayout.LayoutParams(cardW, cardH));

                reflection = new MirrorReflectionView(a);
                LinearLayout.LayoutParams rfLp = new LinearLayout.LayoutParams(cardW, reflH);
                rfLp.topMargin = a.dp(5);
                container.addView(reflection, rfLp);

                float density = a.getResources().getDisplayMetrics().density;
                container.setCameraDistance(1450f * density * density);
                container.setPivotX(cardW * 0.5f);
                container.setPivotY(cardH * 0.5f);

                posterCard.setOnClickListener(
                        v -> {
                            if (boundIndex < 0 || boundIndex >= items.size()) return;
                            if (boundIndex == focusedIndex
                                    && Math.abs(scrollPage - boundIndex) < 0.15f) {
                                if (listener != null) {
                                    listener.onCenterCardTapped(
                                            items.get(boundIndex), posterCard);
                                }
                            } else {
                                animateToIndex(boundIndex);
                            }
                        });
            }

            void bindItem(int idx) {
                if (boundIndex == idx) return;
                boundIndex = idx;
                if (idx < 0 || idx >= items.size()) {
                    container.setVisibility(View.INVISIBLE);
                    reflection.setBitmap(null);
                    boundKey = null;
                    return;
                }
                final GalleryItem entry = items.get(idx);
                if (!entry.key.equals(boundKey)) {
                    boundKey = entry.key;
                    final String expectedKey = entry.key;
                    posterImg.setImageDrawable(null);
                    reflection.setBitmap(null);
                    bindHdGalleryPoster(
                            a,
                            entry,
                            posterImg,
                            idx == focusedIndex,
                            bmp -> {
                                if (!expectedKey.equals(boundKey)
                                        || bmp == null
                                        || bmp.isRecycled()) return;
                                reflection.setBitmap(bmp);
                            });
                }
            }
        }

        CoverFlowGalleryView(
                MainActivity a,
                List<GalleryItem> items,
                int cardW,
                int cardH,
                int reflH,
                int initialFocus,
                GalleryListener listener) {
            this(a, items, cardW, cardH, reflH, false, initialFocus, listener);
        }

        CoverFlowGalleryView(
                MainActivity a,
                List<GalleryItem> items,
                int cardW,
                int cardH,
                int reflH,
                boolean wideStage,
                int initialFocus,
                GalleryListener listener) {
            super(a);
            this.a = a;
            this.items = items;
            this.cardW = cardW;
            this.cardH = cardH;
            this.reflH = reflH;
            this.wideStage = wideStage;
            this.dpUnit = Math.max(1f, a.getResources().getDisplayMetrics().density);
            this.touchSlop = ViewConfiguration.get(a).getScaledTouchSlop();
            this.listener = listener;
            this.itemColors = new int[items.size()];
            for (int i = 0; i < items.size(); i++) {
                this.itemColors[i] = SeasonParser.defaultAmbientForTitle(items.get(i).title);
            }
            this.focusedIndex = Math.max(0, Math.min(items.size() - 1, initialFocus));
            this.scrollPage = this.focusedIndex;

            setClipChildren(false);
            setClipToPadding(false);

            for (int s = 0; s < POOL_SIZE; s++) {
                slots[s] = new CardSlot();
                addView(
                        slots[s].container,
                        new LayoutParams(
                                cardW,
                                cardH + reflH + a.dp(6),
                                Gravity.TOP | Gravity.CENTER_HORIZONTAL));
            }
            applyCoverFlowPoses();
            notifyAmbient();
        }

        void animateToIndex(int targetIndex) {
            if (items.isEmpty()) return;
            int clamped = Math.max(0, Math.min(items.size() - 1, targetIndex));
            launchSnapSpring(clamped, 0f);
        }

        private void notifyAmbient() {
            if (listener == null || itemColors.length == 0) return;
            float clamped = Math.max(0f, Math.min(itemColors.length - 1, scrollPage));
            int left = (int) Math.floor(clamped);
            int right = Math.min(itemColors.length - 1, (int) Math.ceil(clamped));
            listener.onFractionalScroll(itemColors[left], itemColors[right], clamped - left);
        }

        private void applyCoverFlowPoses() {
            if (items.isEmpty()) return;
            int n = items.size();
            int centerIdx = Math.max(0, Math.min(n - 1, Math.round(scrollPage)));
            if (centerIdx != focusedIndex) {
                focusedIndex = centerIdx;
                try {
                    performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP);
                } catch (Throwable ignored) {
                }
                if (listener != null) {
                    listener.onFocusedIndexChanged(focusedIndex);
                }
            }

            boolean reduced = MobileMotion.isReduced(a);
            int radius = wideStage ? 3 : 2;
            int minVis = centerIdx - radius;
            int maxVis = centerIdx + radius;
            float fadeStart = wideStage ? 2.15f : 1.35f;

            boolean[] usedSlot = new boolean[POOL_SIZE];
            for (int idx = minVis; idx <= maxVis; idx++) {
                if (idx < 0 || idx >= n) continue;
                int slotIdx = Math.floorMod(idx, POOL_SIZE);
                usedSlot[slotIdx] = true;
                CardSlot slot = slots[slotIdx];
                slot.bindItem(idx);

                float delta = idx - scrollPage;
                float[] pose = computeCoverFlowCardPose(delta, cardW, dpUnit, wideStage);
                float absD = Math.abs(delta);
                float cardAlpha =
                        Math.max(0f, Math.min(1f, 1f - Math.max(0f, absD - fadeStart) * 0.95f));
                if (cardAlpha <= 0.02f) {
                    slot.container.setVisibility(View.INVISIBLE);
                    continue;
                }
                if (slot.container.getVisibility() != View.VISIBLE) {
                    slot.container.setVisibility(View.VISIBLE);
                }
                slot.container.setTranslationX(pose[0]);
                slot.container.setTranslationY(reduced ? 0f : pose[1]);
                slot.container.setScaleX(pose[2]);
                slot.container.setScaleY(pose[2]);
                slot.container.setRotationY(reduced ? 0f : pose[3]);
                slot.container.setAlpha(cardAlpha);
                slot.dimVeil.setAlpha(pose[4]);
                slot.reflection.setAlpha(pose[5]);
                if (Build.VERSION.SDK_INT >= 21) {
                    slot.container.setTranslationZ(pose[6]);
                }
            }
            for (int s = 0; s < POOL_SIZE; s++) {
                if (!usedSlot[s]) {
                    slots[s].bindItem(-1);
                    slots[s].container.setVisibility(View.INVISIBLE);
                }
            }
            notifyAmbient();
        }

        private void stopSnapSpring() {
            if (snapStep != null) {
                MotionLoop.remove(snapStep);
                snapStep = null;
            }
        }

        private void launchSnapSpring(float targetPage, float initialPageVelPerSec) {
            stopSnapSpring();
            if (MobileMotion.isReduced(a) || !UiCompat.isAttached(this)) {
                scrollPage = targetPage;
                applyCoverFlowPoses();
                return;
            }
            snapSpring =
                    new MotionSpring(
                            scrollPage,
                            MotionTokens.SPRING_HUD_POPUP.motionSpringFrequency,
                            0.002f);
            snapSpring.velocity = Math.max(-18f, Math.min(18f, initialPageVelPerSec));
            snapSpring.target(targetPage);
            snapStep =
                    dt -> {
                        if (!UiCompat.isAttached(this)) {
                            snapStep = null;
                            return false;
                        }
                        boolean moving = snapSpring.step(dt);
                        scrollPage = snapSpring.value;
                        applyCoverFlowPoses();
                        if (!moving) {
                            scrollPage = targetPage;
                            applyCoverFlowPoses();
                            snapStep = null;
                        }
                        return moving;
                    };
            MotionLoop.add(snapStep);
        }

        private void recycleVt() {
            if (vt != null) {
                vt.recycle();
                vt = null;
            }
        }

        @Override
        public boolean onInterceptTouchEvent(MotionEvent ev) {
            if (items.size() <= 1) return false;
            int act = ev.getActionMasked();
            if (act == MotionEvent.ACTION_DOWN) {
                stopSnapSpring();
                downRawX = ev.getRawX();
                downRawY = ev.getRawY();
                dragStartPage = scrollPage;
                dragging = false;
                recycleVt();
                vt = VelocityTracker.obtain();
                vt.addMovement(ev);
                return false;
            } else if (act == MotionEvent.ACTION_MOVE) {
                if (vt != null) vt.addMovement(ev);
                float dx = ev.getRawX() - downRawX;
                float dy = ev.getRawY() - downRawY;
                if (Math.abs(dx) > touchSlop && Math.abs(dx) > Math.abs(dy) * 1.05f) {
                    dragging = true;
                    downRawX = ev.getRawX();
                    dragStartPage = scrollPage;
                    if (getParent() != null) {
                        getParent().requestDisallowInterceptTouchEvent(true);
                    }
                    return true;
                }
            } else if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                dragging = false;
                recycleVt();
            }
            return false;
        }

        @Override
        public boolean onTouchEvent(MotionEvent ev) {
            if (items.size() <= 1) return super.onTouchEvent(ev);
            int act = ev.getActionMasked();
            if (vt == null) vt = VelocityTracker.obtain();
            vt.addMovement(ev);

            float dragUnitPx = Math.max(a.dp(96), cardW * 0.72f);
            if (act == MotionEvent.ACTION_DOWN) {
                stopSnapSpring();
                downRawX = ev.getRawX();
                downRawY = ev.getRawY();
                dragStartPage = scrollPage;
                return true;
            } else if (act == MotionEvent.ACTION_MOVE) {
                float dx = ev.getRawX() - downRawX;
                if (!dragging && Math.abs(dx) > touchSlop) {
                    dragging = true;
                    if (getParent() != null) {
                        getParent().requestDisallowInterceptTouchEvent(true);
                    }
                }
                float rawPage = dragStartPage - (dx / dragUnitPx);
                float maxPage = items.size() - 1;
                if (rawPage < 0f) {
                    scrollPage = MobileMotion.rubberBand(rawPage, 0.42f);
                } else if (rawPage > maxPage) {
                    scrollPage = maxPage + MobileMotion.rubberBand(rawPage - maxPage, 0.42f);
                } else {
                    scrollPage = rawPage;
                }
                applyCoverFlowPoses();
                return true;
            } else if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                if (getParent() != null) {
                    getParent().requestDisallowInterceptTouchEvent(false);
                }
                vt.computeCurrentVelocity(1000, 7500f);
                float vx = vt.getXVelocity();
                recycleVt();
                dragging = false;
                int target = resolveCoverFlowReleaseIndex(scrollPage, vx, items.size());
                launchSnapSpring(target, -vx / dragUnitPx);
                return true;
            }
            return true;
        }

        @Override
        protected void onDetachedFromWindow() {
            stopSnapSpring();
            recycleVt();
            super.onDetachedFromWindow();
        }
    }
}
