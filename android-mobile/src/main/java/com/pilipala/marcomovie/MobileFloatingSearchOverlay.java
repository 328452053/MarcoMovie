package com.pilipala.marcomovie;

import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.graphics.Outline;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;
import android.view.ViewTreeObserver;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Floating Quick-Search Bar & Discovery Overlay for Android Mobile / Tablet:
 *
 * <ul>
 *   <li>Presents a compact Liquid-Glass floating search card over the active tab (auto-tracking
 *       soft-keyboard height) when the user taps the Search button.
 *   <li>Surfaces concise <b>近期热门</b> (recent hot search recommendations) and <b>搜索记录</b>
 *       (recent search history) chips, plus live initials/title suggestions while typing.
 *   <li>When a search begins (submitting a query, tapping any hot/history/suggestion chip, or
 *       pulling upward on the grab handle), smoothly morphs and extends upward into the full
 *       {@link MobileSearchPage} using a zero-bounce critically damped spring.
 * </ul>
 */
final class MobileFloatingSearchOverlay {
    static final String TAG_OVERLAY_ROOT = "mobile-floating-search-overlay";
    static final String TAG_FLOATING_CARD = "mobile-floating-search-card";
    static final String TAG_FLOATING_INPUT = "mobile-floating-search-input";

    private static final int MAX_HOT_ITEMS = 6;
    private static final int MAX_HISTORY_ITEMS = 6;
    private static final int MAX_LIVE_SUGGEST_ITEMS = 5;

    private static final MotionTokens.SpringPreset SPRING_EXPAND_FULL =
            new MotionTokens.SpringPreset(0.32f, 0.96f, 1.0f, 385.5f, 37.7f, 19.63f);
    private static final MotionTokens.SpringPreset SPRING_CARD_ENTER =
            new MotionTokens.SpringPreset(0.28f, 0.92f, 1.0f, 503.5f, 41.3f, 22.44f);

    private static OverlaySession activeSession;

    private MobileFloatingSearchOverlay() {}

    static boolean isShowing(MobileRootShell shell) {
        return activeSession != null
                && shell != null
                && activeSession.shell == shell
                && UiCompat.isAttached(activeSession.overlayRoot)
                && !activeSession.closing;
    }

    static boolean dismissIfShowing(MobileRootShell shell, boolean animate) {
        if (activeSession != null && (shell == null || activeSession.shell == shell)) {
            activeSession.dismiss(animate);
            return true;
        }
        return false;
    }

    /**
     * Pure-JVM collector building a deduplicated list of up to {@code limit} hot search
     * recommendations from {@link HotTitleCatalog}, {@link MobileCuratedDiscovery}, and {@link
     * PanSearchSupport#defaultSearchSuggestions()}. Returns empty list in {@code privateMode}.
     */
    static List<String> collectHotRecommendations(boolean privateMode, int limit) {
        if (privateMode || limit <= 0) return Collections.emptyList();
        int cap = Math.min(12, Math.max(1, limit));
        Set<String> dedup = new LinkedHashSet<>();

        List<String> hotCached = HotTitleCatalog.cachedTitles();
        if (hotCached != null) {
            for (String t : hotCached) {
                addCleanCandidate(dedup, t, cap);
                if (dedup.size() >= cap) break;
            }
        }
        if (dedup.size() < cap) {
            List<Cms.Video> heroItems = MobileCuratedDiscovery.buildMultiCategoryHeroItems();
            if (heroItems != null) {
                for (Cms.Video v : heroItems) {
                    if (v != null) addCleanCandidate(dedup, v.title, cap);
                    if (dedup.size() >= cap) break;
                }
            }
        }
        if (dedup.size() < cap) {
            List<Cms.Video> rankedItems = MobileCuratedDiscovery.buildDynamicRankedItems();
            if (rankedItems != null) {
                for (Cms.Video v : rankedItems) {
                    if (v != null) addCleanCandidate(dedup, v.title, cap);
                    if (dedup.size() >= cap) break;
                }
            }
        }
        if (dedup.size() < cap) {
            for (String fallback : PanSearchSupport.defaultSearchSuggestions()) {
                addCleanCandidate(dedup, fallback, cap);
                if (dedup.size() >= cap) break;
            }
        }
        return new ArrayList<>(dedup);
    }

    private static void addCleanCandidate(Set<String> set, String raw, int cap) {
        if (set.size() >= cap || raw == null) return;
        String clean = raw.trim().replaceAll("\\s+", " ");
        if (clean.length() >= 2 && clean.length() <= 24) {
            set.add(clean);
        }
    }

    /** Pure-JVM upward drag decision for promoting the floating bar into the full search page. */
    static boolean shouldExpandOnVerticalRelease(
            float dragDyPx, float velocityYPxPerSec, int expandThresholdPx) {
        if (!Float.isFinite(dragDyPx) || dragDyPx >= 0f) return false;
        int thresh = Math.max(24, expandThresholdPx);
        if (-dragDyPx >= thresh) return true;
        return Float.isFinite(velocityYPxPerSec) && velocityYPxPerSec <= -560f && -dragDyPx >= 16f;
    }

    /** Pure-JVM downward drag decision for dismissing the floating search bar. */
    static boolean shouldDismissOnVerticalRelease(
            float dragDyPx, float velocityYPxPerSec, int dismissThresholdPx) {
        if (!Float.isFinite(dragDyPx) || dragDyPx <= 0f) return false;
        int thresh = Math.max(24, dismissThresholdPx);
        if (dragDyPx >= thresh) return true;
        return Float.isFinite(velocityYPxPerSec) && velocityYPxPerSec >= 620f && dragDyPx >= 16f;
    }

    static void show(final MobileRootShell shell) {
        if (shell == null
                || shell.a == null
                || shell.a.isFinishing()
                || shell.shellRoot == null
                || !UiCompat.isAttached(shell.shellRoot)) {
            return;
        }
        if (isShowing(shell)) {
            activeSession.focusInput();
            return;
        }
        dismissIfShowing(null, false);
        OverlaySession session = new OverlaySession(shell);
        activeSession = session;
        session.mountAndAnimateIn();
    }

    private static final class OverlaySession {
        final MobileRootShell shell;
        final MainActivity a;
        final MobileTheme.Palette p;
        final FrameLayout overlayRoot;
        final View scrimView;
        final FrameLayout floatingCard;
        final LinearLayout cardContent;
        final LinearLayout searchBarRow;
        final EditText input;
        final LinearLayout suggestWrap;
        final HorizontalScrollView suggestScroll;
        final LinearLayout suggestRow;
        final LinearLayout discoverySectionsWrap;
        final LinearLayout hotSection;
        final LinearLayout historySection;
        final TextView modeTogglePill;

        final int cardMaxWidthPx;
        final int sideMarginPx;
        final float baseCornerRadiusPx;
        float currentCornerRadiusPx;

        int searchMode;
        boolean closing = false;
        boolean morphingToFull = false;
        private int lastBottomOffsetPx = -1;
        private ViewTreeObserver.OnGlobalLayoutListener imeLayoutListener;
        private MotionLoop.Step activeSpringStep;
        private final AtomicInteger liveSugSeq = new AtomicInteger(0);
        private Future<?> liveSugFuture;
        private boolean suppressWatcher = false;

        OverlaySession(final MobileRootShell shell) {
            this.shell = shell;
            this.a = shell.a;
            this.p = MobileTheme.of(a);
            this.searchMode =
                    (a.config == null || a.config.sites == null || a.config.sites.isEmpty())
                                    && !a.privateMode
                                    && PanSearchHub.totalConfiguredCount(a) > 0
                            ? PanSearchHub.MODE_PAN_SEARCH
                            : PanSearchHub.getSearchMode(a);
            this.sideMarginPx = a.dp(14);
            this.cardMaxWidthPx = a.dp(540);
            this.baseCornerRadiusPx = a.dp(26f);
            this.currentCornerRadiusPx = this.baseCornerRadiusPx;

            overlayRoot =
                    new FrameLayout(a) {
                        @Override
                        protected void onDetachedFromWindow() {
                            detachImeListener();
                            cancelSpringStep();
                            cancelLiveSuggest();
                            if (activeSession == OverlaySession.this) {
                                activeSession = null;
                            }
                            super.onDetachedFromWindow();
                        }
                    };
            overlayRoot.setTag(TAG_OVERLAY_ROOT);
            overlayRoot.setClickable(true);
            overlayRoot.setFocusable(false);
            UiCompat.setElevation(overlayRoot, a.dp(46f));

            scrimView = new View(a);
            scrimView.setBackgroundColor(p.isDark ? 0x8204060B : 0x520B0F19);
            scrimView.setAlpha(0f);
            scrimView.setOnClickListener(
                    v -> {
                        if (!morphingToFull) dismiss(true);
                    });
            overlayRoot.addView(scrimView, new FrameLayout.LayoutParams(-1, -1));

            floatingCard = new FrameLayout(a);
            floatingCard.setTag(TAG_FLOATING_CARD);
            floatingCard.setClickable(true);
            applyCardSurface(baseCornerRadiusPx);
            if (Build.VERSION.SDK_INT >= 21) {
                floatingCard.setOutlineProvider(
                        new ViewOutlineProvider() {
                            @Override
                            public void getOutline(View view, Outline outline) {
                                if (view.getWidth() > 0 && view.getHeight() > 0) {
                                    outline.setRoundRect(
                                            0,
                                            0,
                                            view.getWidth(),
                                            view.getHeight(),
                                            Math.max(0f, currentCornerRadiusPx));
                                }
                            }
                        });
                UiCompat.setClipToOutline(floatingCard, true);
            }
            UiCompat.setElevation(floatingCard, a.dp(18f));

            cardContent = a.vertical();
            cardContent.setPadding(a.dp(16), a.dp(10), a.dp(16), a.dp(16));

            // 1. Top Grab Handle + Mode Pill + Full-Page Expand Pill
            LinearLayout headerBar = a.row();
            headerBar.setGravity(Gravity.CENTER_VERTICAL);
            headerBar.setPadding(0, 0, 0, a.dp(10));

            modeTogglePill = a.text("", 11.5f, p.accent);
            modeTogglePill.setTag("floating-search-mode-pill");
            modeTogglePill.setTypeface(null, Typeface.BOLD);
            modeTogglePill.setSingleLine(true);
            modeTogglePill.setPadding(a.dp(10), a.dp(4.5f), a.dp(10), a.dp(4.5f));
            modeTogglePill.setBackground(
                    a.bg(MobileTheme.withAlpha(p.accent, p.isDark ? 0x28 : 0x16), 999));
            MobileMotion.bindPress(modeTogglePill, 0.94f);
            modeTogglePill.setOnClickListener(
                    v -> {
                        searchMode =
                                searchMode == PanSearchHub.MODE_PAN_SEARCH
                                        ? PanSearchHub.MODE_SUBSCRIPTION
                                        : PanSearchHub.MODE_PAN_SEARCH;
                        PanSearchHub.setSearchMode(a, searchMode);
                        syncModeUI();
                    });
            headerBar.addView(modeTogglePill, new LinearLayout.LayoutParams(-2, -2));

            LinearLayout grabCenter = a.vertical();
            grabCenter.setGravity(Gravity.CENTER_HORIZONTAL);
            View grabber = new View(a);
            grabber.setBackground(a.bg(p.handleColor, 999));
            grabCenter.addView(grabber, new LinearLayout.LayoutParams(a.dp(38), a.dp(4.5f)));
            TextView grabHint = a.text("上滑展开完整搜索", 10.5f, p.textTertiary);
            grabHint.setSingleLine(true);
            grabHint.setPadding(0, a.dp(3), 0, 0);
            grabCenter.addView(grabHint, new LinearLayout.LayoutParams(-2, -2));
            headerBar.addView(grabCenter, new LinearLayout.LayoutParams(0, -2, 1f));

            LinearLayout expandBtn = a.row();
            expandBtn.setTag("floating-search-expand-btn");
            expandBtn.setGravity(Gravity.CENTER_VERTICAL);
            expandBtn.setPadding(a.dp(10), a.dp(4.5f), a.dp(10), a.dp(4.5f));
            expandBtn.setBackground(MobileTheme.pillBg(a, false, 999));
            TextView expTv = a.text("完整页", 11.5f, p.textSecondary);
            expTv.setTypeface(null, Typeface.BOLD);
            expTv.setSingleLine(true);
            expandBtn.addView(expTv);
            MobileMotion.bindPress(expandBtn, 0.94f);
            input = new EditText(a);
            expandBtn.setOnClickListener(
                    v -> {
                        String cur =
                                this.input.getText() == null
                                        ? ""
                                        : this.input.getText().toString().trim();
                        expandUpwardToFullSearch(cur, !cur.isEmpty());
                    });
            headerBar.addView(expandBtn, new LinearLayout.LayoutParams(-2, -2));
            cardContent.addView(headerBar, new LinearLayout.LayoutParams(-1, -2));

            // 2. Floating Search Input Capsule Row
            searchBarRow = a.row();
            searchBarRow.setGravity(Gravity.CENTER_VERTICAL);

            LinearLayout inputBox = a.row();
            inputBox.setGravity(Gravity.CENTER_VERTICAL);
            inputBox.setMinimumHeight(a.dp(46));
            inputBox.setPadding(a.dp(12), 0, a.dp(6), 0);
            GradientDrawable inputBg = a.bg(p.isDark ? 0xFF212531 : 0xFFEFF2F8, 16);
            inputBg.setStroke(MobileTheme.hairlinePx(a), p.hairline);
            inputBox.setBackground(inputBg);

            MobileIcons.IconView searchIc =
                    MobileIcons.create(a, MobileIcons.IC_SEARCH, 16.5f, p.textTertiary);
            LinearLayout.LayoutParams sIcLp =
                    new LinearLayout.LayoutParams(a.dp(16.5f), a.dp(16.5f));
            sIcLp.rightMargin = a.dp(8);
            inputBox.addView(searchIc, sIcLp);

            input.setTag(TAG_FLOATING_INPUT);
            input.setSingleLine(true);
            input.setTextSize(14.5f);
            input.setTextColor(p.textPrimary);
            input.setHintTextColor(p.textTertiary);
            input.setBackground(null);
            input.setImeOptions(EditorInfo.IME_ACTION_SEARCH | EditorInfo.IME_FLAG_NO_EXTRACT_UI);
            input.setPadding(0, a.dp(10), 0, a.dp(10));
            inputBox.addView(input, new LinearLayout.LayoutParams(0, -2, 1f));

            final FrameLayout pasteOrClearBtn = new FrameLayout(a);
            final MobileIcons.IconView actionIc =
                    MobileIcons.create(a, MobileIcons.IC_CLIPBOARD, 15.5f, p.textSecondary);
            pasteOrClearBtn.addView(
                    actionIc,
                    new FrameLayout.LayoutParams(a.dp(15.5f), a.dp(15.5f), Gravity.CENTER));
            MobileMotion.bindPress(pasteOrClearBtn, 0.90f);
            inputBox.addView(pasteOrClearBtn, new LinearLayout.LayoutParams(a.dp(36), a.dp(36)));

            searchBarRow.addView(inputBox, new LinearLayout.LayoutParams(0, -2, 1f));

            TextView submitBtn = a.text("搜索", 14f, p.accentOnFill);
            submitBtn.setTag("floating-search-submit-btn");
            submitBtn.setTypeface(null, Typeface.BOLD);
            submitBtn.setGravity(Gravity.CENTER);
            submitBtn.setSingleLine(true);
            submitBtn.setPadding(a.dp(16), 0, a.dp(16), 0);
            submitBtn.setBackground(MobileTheme.accentPillBg(a, 15));
            MobileMotion.bindPress(submitBtn, 0.94f);
            submitBtn.setOnClickListener(v -> triggerSubmitFromInput());
            LinearLayout.LayoutParams subLp = new LinearLayout.LayoutParams(-2, a.dp(46));
            subLp.leftMargin = a.dp(8);
            searchBarRow.addView(submitBtn, subLp);

            cardContent.addView(searchBarRow, new LinearLayout.LayoutParams(-1, -2));

            // 3. Live Typing Suggestions Strip (shown concisely while typing initials / keywords)
            suggestWrap = a.vertical();
            suggestWrap.setVisibility(View.GONE);
            suggestWrap.setPadding(0, a.dp(10), 0, 0);
            suggestScroll = new HorizontalScrollView(a);
            suggestScroll.setHorizontalScrollBarEnabled(false);
            suggestScroll.setClipToPadding(false);
            suggestRow = a.row();
            suggestRow.setGravity(Gravity.CENTER_VERTICAL);
            suggestScroll.addView(suggestRow);
            suggestWrap.addView(suggestScroll, new LinearLayout.LayoutParams(-1, -2));
            cardContent.addView(suggestWrap, new LinearLayout.LayoutParams(-1, -2));

            // 4. Discovery Sections: 近期热门 + 搜索记录 (each showing up to 6 concise chips)
            discoverySectionsWrap = a.vertical();
            hotSection = a.vertical();
            historySection = a.vertical();
            discoverySectionsWrap.addView(hotSection, new LinearLayout.LayoutParams(-1, -2));
            discoverySectionsWrap.addView(historySection, new LinearLayout.LayoutParams(-1, -2));
            cardContent.addView(discoverySectionsWrap, new LinearLayout.LayoutParams(-1, -2));

            floatingCard.addView(cardContent, new FrameLayout.LayoutParams(-1, -2));
            bindVerticalDragGesture(headerBar);
            bindVerticalDragGesture(floatingCard);

            pasteOrClearBtn.setOnClickListener(
                    v -> {
                        String cur = input.getText() == null ? "" : input.getText().toString();
                        if (!cur.isEmpty()) {
                            suppressWatcher = true;
                            try {
                                input.setText("");
                            } finally {
                                suppressWatcher = false;
                            }
                            actionIc.setIcon(MobileIcons.IC_CLIPBOARD);
                            suggestWrap.setVisibility(View.GONE);
                            return;
                        }
                        ClipboardManager cm =
                                (ClipboardManager) a.getSystemService(Context.CLIPBOARD_SERVICE);
                        if (cm != null && cm.hasPrimaryClip()) {
                            ClipData clip = cm.getPrimaryClip();
                            if (clip != null
                                    && clip.getItemCount() > 0
                                    && clip.getItemAt(0).getText() != null) {
                                String txt = clip.getItemAt(0).getText().toString().trim();
                                if (!txt.isEmpty()) {
                                    expandUpwardToFullSearch(txt, true);
                                    return;
                                }
                            }
                        }
                        MobileMotion.shakeInvalid(pasteOrClearBtn);
                        a.toast("剪贴板为空");
                    });

            input.setOnEditorActionListener(
                    (v, actionId, event) -> {
                        if (actionId == EditorInfo.IME_ACTION_SEARCH
                                || actionId == EditorInfo.IME_ACTION_DONE
                                || (event != null
                                        && event.getKeyCode() == KeyEvent.KEYCODE_ENTER
                                        && event.getAction() == KeyEvent.ACTION_DOWN)) {
                            triggerSubmitFromInput();
                            return true;
                        }
                        return false;
                    });

            input.addTextChangedListener(
                    new TextWatcher() {
                        @Override
                        public void beforeTextChanged(
                                CharSequence s, int start, int count, int after) {}

                        @Override
                        public void onTextChanged(
                                CharSequence s, int start, int before, int count) {}

                        @Override
                        public void afterTextChanged(Editable s) {
                            String raw = s == null ? "" : s.toString();
                            actionIc.setIcon(
                                    raw.isEmpty()
                                            ? MobileIcons.IC_CLIPBOARD
                                            : MobileIcons.IC_CLOSE);
                            if (suppressWatcher || morphingToFull || closing) return;
                            updateLiveTypingSuggestions(raw);
                        }
                    });

            syncModeUI();
            renderHotRecommendations();
            renderRecentHistory();

            if (!a.privateMode) {
                MobileCuratedDiscovery.hydrateFromDiskIfNeeded(a);
                HotTitleCatalog.ensureLoadedAsync(
                        a,
                        () -> {
                            if (!closing && !morphingToFull && UiCompat.isAttached(overlayRoot)) {
                                renderHotRecommendations();
                            }
                        });
            }
        }

        private void applyCardSurface(float radiusPx) {
            currentCornerRadiusPx = Math.max(0f, radiusPx);
            GradientDrawable bg = new GradientDrawable();
            bg.setColor(p.isDark ? 0xF5151822 : 0xFAFFFFFF);
            bg.setCornerRadius(currentCornerRadiusPx);
            bg.setStroke(MobileTheme.hairlinePx(a), p.isDark ? 0x2EFFFFFF : 0x180F172A);
            floatingCard.setBackground(bg);
            if (Build.VERSION.SDK_INT >= 21) {
                floatingCard.invalidateOutline();
            }
        }

        private void syncModeUI() {
            boolean pan = (searchMode == PanSearchHub.MODE_PAN_SEARCH);
            modeTogglePill.setText(pan ? "盘搜 ▾" : "订阅源 ▾");
            input.setHint(pan ? "搜索网盘分享资源…" : "搜索片名、首字母或演员…");
        }

        private void renderHotRecommendations() {
            hotSection.removeAllViews();
            List<String> hot = collectHotRecommendations(a.privateMode, MAX_HOT_ITEMS);
            if (hot.isEmpty()) {
                hotSection.setVisibility(View.GONE);
                return;
            }
            hotSection.setVisibility(View.VISIBLE);
            hotSection.setPadding(0, a.dp(12), 0, 0);

            LinearLayout titleRow = a.row();
            titleRow.setGravity(Gravity.CENTER_VERTICAL);
            MobileIcons.IconView spIc =
                    MobileIcons.create(a, MobileIcons.IC_SPARKLE, 12.5f, p.warning);
            spIc.setFilled(true);
            LinearLayout.LayoutParams icLp =
                    new LinearLayout.LayoutParams(a.dp(12.5f), a.dp(12.5f));
            icLp.rightMargin = a.dp(5);
            titleRow.addView(spIc, icLp);

            TextView headerTv = a.text("近期热门", 12f, p.textSecondary);
            headerTv.setTypeface(null, Typeface.BOLD);
            titleRow.addView(headerTv);
            hotSection.addView(titleRow, new LinearLayout.LayoutParams(-1, -2));

            // 2-row x 3-col compact balanced grid of hot titles
            int cols = 3;
            int gap = a.dp(7);
            for (int r = 0; r < hot.size(); r += cols) {
                LinearLayout row = a.row();
                LinearLayout.LayoutParams rLp = new LinearLayout.LayoutParams(-1, -2);
                rLp.topMargin = a.dp(7);
                for (int c = 0; c < cols; c++) {
                    int idx = r + c;
                    LinearLayout.LayoutParams cLp = new LinearLayout.LayoutParams(0, -2, 1f);
                    if (c + 1 < cols) cLp.rightMargin = gap;
                    if (idx < hot.size()) {
                        final String kw = hot.get(idx);
                        LinearLayout chip = a.row();
                        chip.setTag("floating-hot-chip:" + kw);
                        chip.setGravity(Gravity.CENTER_VERTICAL);
                        chip.setPadding(a.dp(9), a.dp(7.5f), a.dp(9), a.dp(7.5f));
                        chip.setBackground(MobileTheme.subtleBg(a, 11));

                        int rank = idx + 1;
                        TextView rankTv =
                                a.text(
                                        String.valueOf(rank),
                                        11f,
                                        rank <= 3
                                                ? (p.isDark ? 0xFFFBBF24 : 0xFFD97706)
                                                : p.textTertiary);
                        rankTv.setTypeface(null, Typeface.BOLD);
                        LinearLayout.LayoutParams rkLp = new LinearLayout.LayoutParams(-2, -2);
                        rkLp.rightMargin = a.dp(5);
                        chip.addView(rankTv, rkLp);

                        TextView tv = a.text(kw, 12.2f, p.textPrimary);
                        tv.setSingleLine(true);
                        tv.setEllipsize(TextUtils.TruncateAt.END);
                        chip.addView(tv, new LinearLayout.LayoutParams(0, -2, 1f));

                        MobileMotion.bindPress(chip, 0.95f);
                        chip.setOnClickListener(v -> expandUpwardToFullSearch(kw, true));
                        row.addView(chip, cLp);
                    } else {
                        row.addView(new View(a), cLp);
                    }
                }
                hotSection.addView(row, rLp);
            }
        }

        private void renderRecentHistory() {
            historySection.removeAllViews();
            List<String> fullHist = MobileSearchPage.readSearchHistory(a.prefs, a.privateMode);
            if (fullHist == null || fullHist.isEmpty()) {
                historySection.setVisibility(View.GONE);
                return;
            }
            List<String> hist =
                    fullHist.size() > MAX_HISTORY_ITEMS
                            ? fullHist.subList(0, MAX_HISTORY_ITEMS)
                            : fullHist;
            historySection.setVisibility(View.VISIBLE);
            historySection.setPadding(0, a.dp(12), 0, 0);

            LinearLayout headRow = a.row();
            headRow.setGravity(Gravity.CENTER_VERTICAL);
            MobileIcons.IconView histIc =
                    MobileIcons.create(a, MobileIcons.IC_HISTORY, 12.5f, p.textTertiary);
            LinearLayout.LayoutParams hiLp =
                    new LinearLayout.LayoutParams(a.dp(12.5f), a.dp(12.5f));
            hiLp.rightMargin = a.dp(5);
            headRow.addView(histIc, hiLp);

            TextView headTv = a.text("搜索记录", 12f, p.textSecondary);
            headTv.setTypeface(null, Typeface.BOLD);
            headRow.addView(headTv, new LinearLayout.LayoutParams(0, -2, 1f));

            FrameLayout clearBtn = new FrameLayout(a);
            clearBtn.setContentDescription("清空搜索记录");
            MobileIcons.IconView trIc =
                    MobileIcons.create(a, MobileIcons.IC_TRASH, 12.5f, p.textTertiary);
            clearBtn.addView(
                    trIc, new FrameLayout.LayoutParams(a.dp(12.5f), a.dp(12.5f), Gravity.CENTER));
            MobileMotion.bindPress(clearBtn, 0.90f);
            clearBtn.setOnClickListener(
                    v ->
                            MobileBottomSheet.showConfirm(
                                    a,
                                    "清空搜索历史？",
                                    "将移除全部最近搜索记录。",
                                    "清空",
                                    true,
                                    () -> {
                                        if (!a.privateMode && a.prefs != null) {
                                            a.prefs
                                                    .edit()
                                                    .remove(Prefs.GLOBAL_SEARCH_HISTORY)
                                                    .apply();
                                        }
                                        renderRecentHistory();
                                    }));
            headRow.addView(clearBtn, new LinearLayout.LayoutParams(a.dp(26), a.dp(24)));
            historySection.addView(headRow, new LinearLayout.LayoutParams(-1, -2));

            HorizontalScrollView hsv = new HorizontalScrollView(a);
            hsv.setHorizontalScrollBarEnabled(false);
            hsv.setClipToPadding(false);
            hsv.setPadding(0, a.dp(7), 0, 0);
            LinearLayout pillRow = a.row();
            pillRow.setGravity(Gravity.CENTER_VERTICAL);
            for (int i = 0; i < hist.size(); i++) {
                final String kw = hist.get(i);
                TextView pill = a.text(kw, 12.2f, p.textPrimary);
                pill.setTag("floating-history-chip:" + kw);
                pill.setSingleLine(true);
                pill.setMaxWidth(a.dp(156));
                pill.setEllipsize(TextUtils.TruncateAt.END);
                pill.setPadding(a.dp(12), a.dp(6.5f), a.dp(12), a.dp(6.5f));
                pill.setBackground(MobileTheme.pillBg(a, false, 999));
                MobileMotion.bindPress(pill, 0.94f);
                pill.setOnClickListener(v -> expandUpwardToFullSearch(kw, true));
                LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
                if (i + 1 < hist.size()) lp.rightMargin = a.dp(7);
                pillRow.addView(pill, lp);
            }
            hsv.addView(pillRow);
            historySection.addView(hsv, new LinearLayout.LayoutParams(-1, -2));
        }

        private void updateLiveTypingSuggestions(String raw) {
            final String clean = MobileSearchPage.sanitizeSuggestInput(raw);
            cancelLiveSuggest();
            if (clean.isEmpty() || clean.length() > 30) {
                suggestWrap.setVisibility(View.GONE);
                return;
            }
            final int seq = liveSugSeq.incrementAndGet();
            final boolean isPriv = a.privateMode;
            final boolean pinyin = MobileOnlineSuggest.isPinyinLikeQuery(clean);
            final List<String> recent = MobileSearchPage.readSearchHistory(a.prefs, isPriv);
            try {
                liveSugFuture =
                        a.phoneticWork.submit(
                                () -> {
                                    PhoneticSearchIndex idx = a.phonetic;
                                    List<String> local =
                                            idx == null
                                                    ? Collections.<String>emptyList()
                                                    : idx.suggestTitles(clean, 6, pinyin, recent);
                                    MobileOnlineSuggest.Result cached =
                                            isPriv
                                                    ? MobileOnlineSuggest.Result.EMPTY
                                                    : MobileOnlineSuggest.peekCachedDetailed(
                                                            clean, false);
                                    final List<String> merged =
                                            cached.isEmpty()
                                                    ? local
                                                    : MobileOnlineSuggest.mergeDetailedSuggestions(
                                                            cached, local, clean, idx, 6);
                                    a.ui.post(
                                            () -> {
                                                if (closing
                                                        || morphingToFull
                                                        || seq != liveSugSeq.get()
                                                        || !UiCompat.isAttached(overlayRoot)) {
                                                    return;
                                                }
                                                renderLiveSuggestChips(merged);
                                            });
                                });
            } catch (Exception ignored) {
            }
        }

        private void renderLiveSuggestChips(List<String> items) {
            suggestRow.removeAllViews();
            if (items == null || items.isEmpty()) {
                suggestWrap.setVisibility(View.GONE);
                return;
            }
            int cap = Math.min(MAX_LIVE_SUGGEST_ITEMS, items.size());
            for (int i = 0; i < cap; i++) {
                final String cand = items.get(i);
                TextView chip = a.text(cand, 12.2f, p.accent);
                chip.setTypeface(null, Typeface.BOLD);
                chip.setSingleLine(true);
                chip.setPadding(a.dp(11), a.dp(5.5f), a.dp(11), a.dp(5.5f));
                chip.setBackground(
                        a.bg(MobileTheme.withAlpha(p.accent, p.isDark ? 0x26 : 0x14), 999));
                MobileMotion.bindPress(chip, 0.94f);
                chip.setOnClickListener(v -> expandUpwardToFullSearch(cand, true));
                LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
                if (i + 1 < cap) lp.rightMargin = a.dp(7);
                suggestRow.addView(chip, lp);
            }
            suggestWrap.setVisibility(View.VISIBLE);
        }

        private void triggerSubmitFromInput() {
            String raw = input.getText() == null ? "" : input.getText().toString().trim();
            if (raw.isEmpty()) {
                MobileMotion.shakeInvalid(searchBarRow);
                a.toast("请输入搜索关键词");
                return;
            }
            String syncResolved =
                    MobileSearchPage.resolveExplicitSubmitSync(
                            raw,
                            false,
                            a.privateMode,
                            a.phonetic,
                            MobileSearchPage.readSearchHistory(a.prefs, a.privateMode));
            String finalQuery = syncResolved.isEmpty() ? raw : syncResolved;
            expandUpwardToFullSearch(finalQuery, true);
        }

        private void bindVerticalDragGesture(View target) {
            final int slop = ViewConfiguration.get(a).getScaledTouchSlop();
            target.setOnTouchListener(
                    new View.OnTouchListener() {
                        private float downRawY;
                        private float downRawX;
                        private boolean dragging;
                        private VelocityTracker vt;

                        @Override
                        public boolean onTouch(View v, MotionEvent ev) {
                            if (morphingToFull || closing) return false;
                            int act = ev.getActionMasked();
                            if (act == MotionEvent.ACTION_DOWN) {
                                downRawX = ev.getRawX();
                                downRawY = ev.getRawY();
                                dragging = false;
                                if (vt != null) vt.recycle();
                                vt = VelocityTracker.obtain();
                                vt.addMovement(ev);
                                return v == floatingCard;
                            } else if (act == MotionEvent.ACTION_MOVE) {
                                if (vt != null) vt.addMovement(ev);
                                float dy = ev.getRawY() - downRawY;
                                float dx = ev.getRawX() - downRawX;
                                if (!dragging
                                        && Math.abs(dy) > slop
                                        && Math.abs(dy) > Math.abs(dx) * 1.15f) {
                                    dragging = true;
                                    if (v.getParent() != null) {
                                        v.getParent().requestDisallowInterceptTouchEvent(true);
                                    }
                                }
                                if (dragging) {
                                    if (dy < 0f) {
                                        float dampedUp = MobileMotion.rubberBand(dy, a.dp(150));
                                        floatingCard.setTranslationY(dampedUp);
                                        float frac =
                                                Math.min(1f, -dampedUp / Math.max(1f, a.dp(120)));
                                        float sc = 1f + 0.022f * frac;
                                        floatingCard.setScaleX(sc);
                                        floatingCard.setScaleY(sc);
                                    } else {
                                        float dampedDown = MobileMotion.rubberBand(dy, a.dp(180));
                                        floatingCard.setTranslationY(dampedDown);
                                        floatingCard.setScaleX(1f);
                                        floatingCard.setScaleY(1f);
                                    }
                                    return true;
                                }
                            } else if (act == MotionEvent.ACTION_UP
                                    || act == MotionEvent.ACTION_CANCEL) {
                                float vy = 0f;
                                if (vt != null) {
                                    vt.computeCurrentVelocity(1000, 6000f);
                                    vy = vt.getYVelocity();
                                    vt.recycle();
                                    vt = null;
                                }
                                if (dragging) {
                                    dragging = false;
                                    float dy = ev.getRawY() - downRawY;
                                    if (act != MotionEvent.ACTION_CANCEL
                                            && shouldExpandOnVerticalRelease(dy, vy, a.dp(68))) {
                                        String cur =
                                                input.getText() == null
                                                        ? ""
                                                        : input.getText().toString().trim();
                                        expandUpwardToFullSearch(cur, !cur.isEmpty());
                                    } else if (act != MotionEvent.ACTION_CANCEL
                                            && shouldDismissOnVerticalRelease(dy, vy, a.dp(68))) {
                                        dismiss(true);
                                    } else {
                                        floatingCard
                                                .animate()
                                                .translationY(0f)
                                                .scaleX(1f)
                                                .scaleY(1f)
                                                .setDuration(MotionTokens.DURATION_STANDARD_MS)
                                                .setInterpolator(
                                                        MotionTokens.createDecelerateInterpolator())
                                                .start();
                                    }
                                    return true;
                                }
                            }
                            return false;
                        }
                    });
        }

        void mountAndAnimateIn() {
            int rootW = Math.max(a.dp(300), shell.shellRoot.getWidth());
            int cardW = Math.min(cardMaxWidthPx, Math.max(a.dp(260), rootW - sideMarginPx * 2));
            int bottomOffset = resolveFloatingBottomMarginPx();
            lastBottomOffsetPx = bottomOffset;

            FrameLayout.LayoutParams cardLp =
                    new FrameLayout.LayoutParams(
                            cardW, -2, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
            cardLp.bottomMargin = bottomOffset;
            overlayRoot.addView(floatingCard, cardLp);
            shell.shellRoot.addView(overlayRoot, new FrameLayout.LayoutParams(-1, -1));

            attachImeListener();

            if (MobileMotion.isReduced(a)) {
                scrimView.setAlpha(1f);
                floatingCard.setAlpha(0f);
                floatingCard
                        .animate()
                        .alpha(1f)
                        .setDuration(MotionTokens.REDUCE_MOTION_TRANSITION_DURATION_MS)
                        .setInterpolator(MotionTokens.createLinearInterpolator())
                        .start();
                focusInput();
                return;
            }

            final float startDy = a.dp(28f);
            floatingCard.setAlpha(0f);
            floatingCard.setScaleX(0.97f);
            floatingCard.setScaleY(0.97f);
            floatingCard.setTranslationY(startDy);

            scrimView
                    .animate()
                    .alpha(1f)
                    .setDuration(MotionTokens.DURATION_STANDARD_MS)
                    .setInterpolator(MotionTokens.createDecelerateInterpolator())
                    .start();
            floatingCard
                    .animate()
                    .alpha(1f)
                    .setDuration(MotionTokens.DURATION_FAST_MS)
                    .setInterpolator(MotionTokens.createDecelerateInterpolator())
                    .start();

            final MotionTokens.SpringState st = new MotionTokens.SpringState(0f, 0f);
            activeSpringStep =
                    dt -> {
                        if (!UiCompat.isAttached(floatingCard) || morphingToFull || closing) {
                            activeSpringStep = null;
                            return false;
                        }
                        boolean moving =
                                MotionTokens.stepUnderdampedSpring(
                                        st, 1f, SPRING_CARD_ENTER, dt, 0.002f);
                        float prog = st.value;
                        float sc = 0.97f + 0.03f * prog;
                        floatingCard.setScaleX(sc);
                        floatingCard.setScaleY(sc);
                        floatingCard.setTranslationY(startDy * (1f - prog));
                        if (!moving) {
                            floatingCard.setScaleX(1f);
                            floatingCard.setScaleY(1f);
                            floatingCard.setTranslationY(0f);
                            activeSpringStep = null;
                        }
                        return moving;
                    };
            MotionLoop.add(activeSpringStep);
            focusInput();
        }

        void focusInput() {
            input.post(
                    () -> {
                        if (closing || morphingToFull || !UiCompat.isAttached(input)) return;
                        input.requestFocus();
                        try {
                            InputMethodManager imm =
                                    (InputMethodManager)
                                            a.getSystemService(Context.INPUT_METHOD_SERVICE);
                            if (imm != null) {
                                imm.showSoftInput(input, InputMethodManager.SHOW_IMPLICIT);
                            }
                        } catch (Exception ignored) {
                        }
                    });
        }

        private void hideKeyboardQuietly() {
            suppressWatcher = true;
            try {
                input.clearComposingText();
                InputMethodManager imm =
                        (InputMethodManager) a.getSystemService(Context.INPUT_METHOD_SERVICE);
                if (imm != null && input.getWindowToken() != null) {
                    imm.hideSoftInputFromWindow(input.getWindowToken(), 0);
                }
                input.clearFocus();
            } catch (Exception ignored) {
            } finally {
                suppressWatcher = false;
            }
        }

        private int resolveFloatingBottomMarginPx() {
            int baseClearance = shell.getBottomDockClearancePx() + a.dp(8);
            try {
                Rect r = new Rect();
                shell.shellRoot.getWindowVisibleDisplayFrame(r);
                int rootH = shell.shellRoot.getHeight();
                if (rootH <= 0) rootH = a.windowHeight();
                int imeOverlap = Math.max(0, rootH - r.bottom);
                if (imeOverlap > a.dp(110)) {
                    return imeOverlap + a.dp(10);
                }
            } catch (Throwable ignored) {
            }
            return baseClearance;
        }

        private void attachImeListener() {
            if (imeLayoutListener != null || shell.shellRoot == null) return;
            imeLayoutListener =
                    () -> {
                        if (closing
                                || morphingToFull
                                || !UiCompat.isAttached(floatingCard)
                                || !(floatingCard.getLayoutParams()
                                        instanceof FrameLayout.LayoutParams)) {
                            return;
                        }
                        int nextBottom = resolveFloatingBottomMarginPx();
                        if (Math.abs(nextBottom - lastBottomOffsetPx) >= a.dp(4)) {
                            lastBottomOffsetPx = nextBottom;
                            FrameLayout.LayoutParams lp =
                                    (FrameLayout.LayoutParams) floatingCard.getLayoutParams();
                            lp.bottomMargin = nextBottom;
                            floatingCard.setLayoutParams(lp);
                        }
                    };
            shell.shellRoot.getViewTreeObserver().addOnGlobalLayoutListener(imeLayoutListener);
        }

        private void detachImeListener() {
            if (imeLayoutListener != null && shell.shellRoot != null) {
                try {
                    shell.shellRoot
                            .getViewTreeObserver()
                            .removeOnGlobalLayoutListener(imeLayoutListener);
                } catch (Throwable ignored) {
                }
            }
            imeLayoutListener = null;
        }

        private void cancelSpringStep() {
            if (activeSpringStep != null) {
                MotionLoop.remove(activeSpringStep);
                activeSpringStep = null;
            }
        }

        private void cancelLiveSuggest() {
            liveSugSeq.incrementAndGet();
            if (liveSugFuture != null) {
                liveSugFuture.cancel(true);
                liveSugFuture = null;
            }
        }

        /**
         * Smoothly morphs and extends the floating search card upward to fill the screen while
         * mounting and launching the real {@link MobileSearchPage} underneath.
         */
        void expandUpwardToFullSearch(final String query, final boolean executeImmediately) {
            if (morphingToFull || closing) return;
            morphingToFull = true;
            cancelSpringStep();
            cancelLiveSuggest();
            detachImeListener();

            try {
                floatingCard.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP);
            } catch (Throwable ignored) {
            }

            PanSearchHub.setSearchMode(a, searchMode);
            final String cleanQuery = query == null ? "" : query.trim();
            if (executeImmediately && !cleanQuery.isEmpty()) {
                suppressWatcher = true;
                try {
                    input.setText(cleanQuery);
                    input.setSelection(cleanQuery.length());
                } finally {
                    suppressWatcher = false;
                }
                MobileRootShell.pendingSearchKeyword = cleanQuery;
            } else {
                MobileRootShell.pendingSearchKeyword = "";
            }
            hideKeyboardQuietly();

            if (MobileMotion.isReduced(a)
                    || shell.shellRoot == null
                    || floatingCard.getWidth() <= 0
                    || floatingCard.getHeight() <= 0) {
                shell.promoteFromFloatingSearchToFullTab();
                removeSelfImmediate();
                return;
            }

            final int rootW = Math.max(1, shell.shellRoot.getWidth());
            final int rootH = Math.max(1, shell.shellRoot.getHeight());
            final int startLeft =
                    Math.round(floatingCard.getLeft() + floatingCard.getTranslationX());
            final int startTop = Math.round(floatingCard.getTop() + floatingCard.getTranslationY());
            final int startW = floatingCard.getWidth();
            final int startH = floatingCard.getHeight();
            final float startRadius = currentCornerRadiusPx;

            // Mount the real full MobileSearchPage underneath the morphing overlay immediately so
            // concurrent spider requests start at 0ms while the card extends upward!
            final View fullSearchHost = shell.mountFullSearchForFloatingMorph();
            if (fullSearchHost != null) {
                fullSearchHost.setAlpha(0f);
            }

            // Pin floatingCard to TOP|LEFT explicit coordinates for smooth frame interpolation
            floatingCard.animate().cancel();
            floatingCard.setTranslationX(0f);
            floatingCard.setTranslationY(0f);
            floatingCard.setScaleX(1f);
            floatingCard.setScaleY(1f);
            FrameLayout.LayoutParams morphLp =
                    new FrameLayout.LayoutParams(startW, startH, Gravity.TOP | Gravity.LEFT);
            morphLp.leftMargin = startLeft;
            morphLp.topMargin = startTop;
            floatingCard.setLayoutParams(morphLp);

            final int targetPadTop =
                    shell.isClassicChromeStyle()
                            ? (shell.getTopDockClearancePx() + a.dp(10))
                            : (a.statusBarHeight() + a.dp(10));
            final int startPadTop = cardContent.getPaddingTop();

            scrimView
                    .animate()
                    .alpha(0f)
                    .setDuration(MotionTokens.DURATION_STANDARD_MS)
                    .setInterpolator(MotionTokens.createDecelerateInterpolator())
                    .start();

            final MotionTokens.SpringState st = new MotionTokens.SpringState(0f, 0f);
            activeSpringStep =
                    dt -> {
                        if (!UiCompat.isAttached(overlayRoot)) {
                            activeSpringStep = null;
                            return false;
                        }
                        boolean moving =
                                MotionTokens.stepUnderdampedSpring(
                                        st, 1f, SPRING_EXPAND_FULL, dt, 0.0025f);
                        float t = Math.max(0f, Math.min(1f, st.value));

                        int curL = Math.round(startLeft + (0 - startLeft) * t);
                        int curT = Math.round(startTop + (0 - startTop) * t);
                        int curW = Math.round(startW + (rootW - startW) * t);
                        int curH = Math.round(startH + (rootH - startH) * t);
                        morphLp.leftMargin = curL;
                        morphLp.topMargin = curT;
                        morphLp.width = curW;
                        morphLp.height = curH;
                        floatingCard.setLayoutParams(morphLp);

                        int curPadTop = Math.round(startPadTop + (targetPadTop - startPadTop) * t);
                        cardContent.setPadding(
                                cardContent.getPaddingLeft(),
                                curPadTop,
                                cardContent.getPaddingRight(),
                                cardContent.getPaddingBottom());

                        applyCardSurface(startRadius * (1f - t));

                        float discAlpha = Math.max(0f, 1f - t / 0.42f);
                        discoverySectionsWrap.setAlpha(discAlpha);
                        suggestWrap.setAlpha(discAlpha);

                        if (fullSearchHost != null) {
                            float hostAlpha = t <= 0.36f ? 0f : Math.min(1f, (t - 0.36f) / 0.56f);
                            fullSearchHost.setAlpha(hostAlpha);
                        }
                        float cardFadeOut =
                                t <= 0.58f ? 1f : Math.max(0f, 1f - (t - 0.58f) / 0.42f);
                        floatingCard.setAlpha(cardFadeOut);

                        if (!moving) {
                            if (fullSearchHost != null) {
                                fullSearchHost.setAlpha(1f);
                            }
                            activeSpringStep = null;
                            removeSelfImmediate();
                        }
                        return moving;
                    };
            MotionLoop.add(activeSpringStep);
        }

        void dismiss(boolean animate) {
            if (closing || morphingToFull) return;
            closing = true;
            cancelSpringStep();
            cancelLiveSuggest();
            detachImeListener();
            hideKeyboardQuietly();

            if (!animate || MobileMotion.isReduced(a) || !UiCompat.isAttached(overlayRoot)) {
                if (MobileMotion.isReduced(a) && animate && UiCompat.isAttached(overlayRoot)) {
                    overlayRoot
                            .animate()
                            .alpha(0f)
                            .setDuration(MotionTokens.REDUCE_MOTION_TRANSITION_DURATION_MS)
                            .withEndAction(this::removeSelfImmediate)
                            .start();
                    return;
                }
                removeSelfImmediate();
                return;
            }
            scrimView
                    .animate()
                    .alpha(0f)
                    .setDuration(MotionTokens.DURATION_FAST_MS)
                    .setInterpolator(MotionTokens.createAccelerateInterpolator())
                    .start();
            floatingCard
                    .animate()
                    .alpha(0f)
                    .translationY(floatingCard.getTranslationY() + a.dp(24f))
                    .scaleX(0.97f)
                    .scaleY(0.97f)
                    .setDuration(MotionTokens.DURATION_FAST_MS)
                    .setInterpolator(MotionTokens.createAccelerateInterpolator())
                    .withEndAction(this::removeSelfImmediate)
                    .start();
        }

        private void removeSelfImmediate() {
            if (activeSession == this) {
                activeSession = null;
            }
            if (overlayRoot.getParent() instanceof ViewGroup) {
                ((ViewGroup) overlayRoot.getParent()).removeView(overlayRoot);
            }
        }
    }
}
