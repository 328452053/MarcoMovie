package com.pilipala.marcomovie;

import android.animation.ValueAnimator;
import android.app.Dialog;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.text.Editable;
import android.text.InputType;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;
import android.view.ViewParent;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.TextView;
import java.io.File;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Pure Android Mobile & Tablet Settings Center ({@code MobileSettingsScreen}):
 *
 * <ul>
 *   <li>Clean iOS / BieCuiLe Inset Grouped Section architecture via {@link MobileSectionGroup}
 *       with full Day/Night {@link MobileTheme} tokens and pure {@link MobileIcons} vectors.
 *   <li>Non-disruptive live theme/accent switching preserving exact scroll position via {@link
 *       MainActivity#pendingSettingsScrollY}.
 *   <li>Progressive disclosure folding advanced/debug options into collapsible {@code 高级与调试选项}
 *       groups (auto-expanded when non-default or targeted via {@link MobileSettingsIndex} search).
 *   <li>Destructive action safety via {@link MobileBottomSheet#showConfirm} and fluid push/pop
 *       sub-page motion via {@link MobileMotion} &amp; {@link MotionTokens}.
 * </ul>
 */
final class MobileSettingsScreen {
    private static final int TINT_BLUE = 0xFF007AFF;
    private static final int TINT_GREEN = 0xFF10B981;
    private static final int TINT_VIOLET = 0xFF8B5CF6;
    private static final int TINT_AMBER = 0xFFF59E0B;
    private static final int TINT_ROSE = 0xFFFF2D55;
    private static final int TINT_TEAL = 0xFF14B8A6;
    private static final int TINT_SLATE = 0xFF64748B;
    private static final int TINT_CORAL = 0xFFF97316;

    private static int lastRenderedSubPage = 0;
    private static final Set<Integer> EXPANDED_ADVANCED = new HashSet<>();
    private static Runnable activeSubSheetRefresher;

    private MobileSettingsScreen() {}

    /** Pure-JVM descriptor of the deduplicated 3-cluster / 7-entry root overview layout. */
    static final class RootClusterSpec {
        final String title;
        final int[] subPages;
        final boolean rightColumnOnWide;

        RootClusterSpec(String title, int[] subPages, boolean rightColumnOnWide) {
            this.title = title;
            this.subPages = subPages;
            this.rightColumnOnWide = rightColumnOnWide;
        }
    }

    private static final List<RootClusterSpec> ROOT_CLUSTERS =
            java.util.Collections.unmodifiableList(
                    Arrays.asList(
                            new RootClusterSpec(
                                    "片源与直播",
                                    new int[] {
                                        MobileSettingsIndex.SUB_SOURCES,
                                        MobileSettingsIndex.SUB_LIVE
                                    },
                                    false),
                            new RootClusterSpec(
                                    "播放与界面",
                                    new int[] {
                                        MobileSettingsIndex.SUB_PLAYBACK,
                                        MobileSettingsIndex.SUB_SUBTITLE,
                                        MobileSettingsIndex.SUB_APPEARANCE
                                    },
                                    false),
                            new RootClusterSpec(
                                    "媒体库、同步与 AI",
                                    new int[] {
                                        MobileSettingsIndex.SUB_SERVICES,
                                        MobileSettingsIndex.SUB_SYNC,
                                        MobileSettingsIndex.SUB_AI_LAB
                                    },
                                    true),
                            new RootClusterSpec(
                                    "数据、诊断与关于",
                                    new int[] {
                                        MobileSettingsIndex.SUB_STORAGE,
                                        MobileSettingsIndex.SUB_ABOUT
                                    },
                                    true)));

    static List<RootClusterSpec> rootOverviewClusters() {
        return ROOT_CLUSTERS;
    }

    /** Pure-JVM directional push/pop resolver for settings root <-> sub-page navigation. */
    static int computeTransitionDirection(int prevSubPage, int nextSubPage) {
        if (prevSubPage == nextSubPage) return 0;
        if (prevSubPage == 0) return 2;
        if (nextSubPage == 0) return -2;
        return nextSubPage > prevSubPage ? 2 : -2;
    }

    /** Pure-JVM progressive-disclosure helper for collapsible advanced/debug groups. */
    static boolean shouldAutoExpandAdvanced(
            boolean userExpanded, boolean hasNonDefault, String highlightKey, String... keys) {
        if (userExpanded || hasNonDefault) return true;
        if (highlightKey != null && !highlightKey.isEmpty() && keys != null) {
            for (String k : keys) {
                if (highlightKey.equals(k)) return true;
            }
        }
        return false;
    }

    static void render(final MobileRootShell shell, final FrameLayout container) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final ScrollView sv = new ScrollView(a);
        sv.setVerticalScrollBarEnabled(false);
        sv.setFillViewport(true);
        sv.setBackgroundColor(p.bgCanvas);
        shell.bindScrollBehavior(sv);

        final LinearLayout body = a.vertical();
        final MobilePostureLayout.AdaptiveShellSpec adaptive = shell.currentAdaptiveSpec();
        int stageW = shell.getContentStageWidthPx();
        int padH = a.dp(adaptive.horizontalPaddingDp);
        if (adaptive.contentMaxWidthDp > 0) {
            int maxW = a.dp(adaptive.contentMaxWidthDp);
            int extraSide = Math.max(0, (stageW - maxW) / 2);
            padH = Math.max(padH, extraSide);
        }
        int topPad =
                shell.isClassicChromeStyle()
                        ? (shell.getTopDockClearancePx() + a.dp(12))
                        : (a.statusBarHeight() + a.dp(12));
        int bottomPad =
                shell.isClassicChromeStyle()
                        ? (shell.getBottomDockClearancePx() + a.dp(24))
                        : (a.navigationBarHeight() + a.dp(116));
        body.setPadding(padH, topPad, padH, bottomPad);
        sv.addView(body, new ScrollView.LayoutParams(-1, -2));
        container.addView(sv, new FrameLayout.LayoutParams(-1, -1));

        int curSub = MobileRootShell.settingsSubPage;
        lastRenderedSubPage = curSub;

        populate(shell, body, sv);
    }

    /**
     * Lightweight O(1) in-place badge refresh for a cached warm Settings Root container so global
     * tab switches ({@code 首页 / 直播 / 我的 <-> 设置}) take 0ms without re-inflating views or waking IME.
     */
    static void refreshRootBadgesInPlace(final MobileRootShell shell, final View root) {
        if (shell == null || shell.a == null || root == null) return;
        final MainActivity a = shell.a;
        View walletBadge = root.findViewWithTag("settings-wallet-hub-badge");
        if (walletBadge instanceof TextView) {
            final TextView wb = (TextView) walletBadge;
            String next =
                    MobileWalletCardDeck.formatSettingsHubBadge(
                            a,
                            () -> {
                                if (UiCompat.isAttached(wb)) {
                                    wb.setText(
                                            MobileWalletCardDeck.formatSettingsHubBadge(a, null));
                                }
                            });
            if (!next.contentEquals(wb.getText())) {
                wb.setText(next);
            }
        }
        setNavRowBadgeValue(
                root, "ms-grp-1", a.config == null ? "未导入" : (a.config.sites.size() + " 个片源"));
        setNavRowBadgeValue(
                root,
                "ms-grp-2",
                MobileTheme.themeModeLabel(MobileTheme.themeMode(a))
                        + " · "
                        + MobileRootShell.shellChromeStyleLabel(
                                MobileRootShell.resolveShellChromeStyle(a)));
        setNavRowBadgeValue(
                root, "ms-grp-3", shortEngineName(a.prefs.getInt(Prefs.PLAYER_ENGINE, 0)));
        setNavRowBadgeValue(
                root,
                "ms-grp-4",
                buildSubtitleDanmuSummary(
                        AiBetaGate.isUnlocked(a),
                        a.mobilePrefs().getBoolean(Prefs.SUBTITLE_BILINGUAL, true),
                        a.prefs.getBoolean(Prefs.DANMAKU_DEFAULT, true)));
        setNavRowBadgeValue(
                root,
                "ms-grp-5",
                buildServiceSummary(
                        a,
                        () -> {
                            if (UiCompat.isAttached(root)) {
                                setNavRowBadgeValue(root, "ms-grp-5", buildServiceSummary(a, null));
                            }
                        }));
        setNavRowBadgeValue(root, "ms-grp-6", CloudSyncDialog.compactSettingsBadge(a));
        int curDiskMb = a.prefs.getInt(Prefs.MEDIA_CACHE_MB, 256);
        setNavRowBadgeValue(
                root, "ms-grp-7", curDiskMb == 0 ? "缓存已关" : ("缓存 " + curDiskMb + "MB"));
        int liveStallSec =
                LiveQualityPolicy.normalizeStallSwitchSeconds(
                        a.mobilePrefs()
                                .getInt(
                                        Prefs.LIVE_STALL_SWITCH_SECONDS,
                                        LiveQualityPolicy.DEFAULT_STALL_SWITCH_SECONDS));
        setNavRowBadgeValue(
                root,
                "ms-grp-8",
                "卡顿切源 " + LiveQualityPolicy.formatStallSwitchLabel(liveStallSec));
        setNavRowBadgeValue(
                root,
                "ms-grp-9",
                AiBetaGate.isUnlocked(a) ? "已解锁" : "实验功能");
        setNavRowBadgeValue(root, "ms-grp-10", formatUpdateBadge(a));
    }

    private static void setNavRowBadgeValue(View root, String rowTag, String value) {
        if (root == null || rowTag == null || value == null) return;
        View row = root.findViewWithTag(rowTag);
        if (row == null) return;
        View valView = row.findViewWithTag("nav-row-value");
        if (valView instanceof TextView) {
            TextView tv = (TextView) valView;
            if (!value.contentEquals(tv.getText())) {
                tv.setText(value);
            }
        }
    }

    private static void reloadPreservingScroll(MobileRootShell shell, ScrollView sv) {
        if (shell == null
                || shell.a == null
                || shell.a.isFinishing()
                || (android.os.Build.VERSION.SDK_INT >= 17 && shell.a.isDestroyed())
                || shell.a.mobileShell != shell
                || shell.a.root != shell.shellRoot
                || MobileRootShell.activeTab != MobileRootShell.TAB_SETTINGS) {
            return;
        }
        if (sv != null) {
            if (!UiCompat.isAttached(sv)) {
                return;
            }
            if (sv.getChildCount() > 0 && sv.getChildAt(0) instanceof LinearLayout) {
                // Repopulate the existing settings ScrollView in-place instead of tearing down and
                // rebuilding the whole tab container, eliminating the 1-frame scrollY=0 flash and
                // page-swap twitch when dismissing settings bottom sheets.
                final int savedY = Math.max(0, sv.getScrollY());
                final LinearLayout body = (LinearLayout) sv.getChildAt(0);
                shell.a.pendingSettingsScrollY = savedY;
                populate(shell, body, sv);
                return;
            }
            shell.a.pendingSettingsScrollY = sv.getScrollY();
        }
        shell.switchTab(MobileRootShell.TAB_SETTINGS);
    }

    private static void applyThemePreservingScroll(MainActivity a, ScrollView sv) {
        if (sv != null) {
            a.pendingSettingsScrollY = sv.getScrollY();
        }
        a.applyMobileThemeNow();
    }

    private static void openSubPage(MobileRootShell shell, int subPage, String highlightKey) {
        if ("ms-wallet-hub".equals(highlightKey)) {
            MobileWalletCardDeck.show(shell.a, MobileWalletCardDeck.TAB_SUBSCRIPTIONS);
            return;
        }
        shell.a.pendingSettingsScrollY = -1;
        MobileRootShell.settingsSubPage = subPage;
        MobileRootShell.settingsHighlightKey = highlightKey == null ? "" : highlightKey;
        shell.switchTab(MobileRootShell.TAB_SETTINGS);
    }

    private static void populate(
            final MobileRootShell shell, final LinearLayout body, final ScrollView sv) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);
        body.removeAllViews();
        int sub = MobileRootShell.settingsSubPage;

        if (sub == 0) {
            renderRootOverview(shell, body, sv);
            restorePendingScrollIfNeeded(a, body, sv);
            return;
        }

        final String activeHighlightKey =
                MobileRootShell.settingsHighlightKey == null
                        ? ""
                        : MobileRootShell.settingsHighlightKey;

        // Sub-page top bar with vector back button & spring press feedback
        String[] subTitles = {
            "",
            "点播片源与搜索",
            "外观与界面导航",
            "播放与触控手势",
            "字幕与弹幕",
            "刮削、评分与追剧",
            "云同步与隐私互联",
            "存储、备份与诊断",
            "电视直播",
            "AI 观影实验室",
            "关于与版本更新"
        };
        LinearLayout navRow = a.row();
        navRow.setGravity(Gravity.CENTER_VERTICAL);
        navRow.setPadding(0, 0, 0, a.dp(16));

        FrameLayout backBtn = new FrameLayout(a);
        backBtn.setBackground(MobileTheme.pillBg(a, false, 999));
        MobileIcons.IconView backIcon =
                MobileIcons.create(a, MobileIcons.IC_BACK, 18f, p.textPrimary);
        backIcon.setStrokeWidthUnits(2.2f);
        backBtn.addView(backIcon, new FrameLayout.LayoutParams(a.dp(18), a.dp(18), Gravity.CENTER));
        MobileMotion.bindPress(backBtn, 0.90f);
        backBtn.setOnClickListener(v -> openSubPage(shell, 0, ""));
        LinearLayout.LayoutParams bLp = new LinearLayout.LayoutParams(a.dp(36), a.dp(36));
        bLp.rightMargin = a.dp(12);
        navRow.addView(backBtn, bLp);

        String subTitle =
                sub >= 0 && sub < subTitles.length
                        ? subTitles[sub]
                        : subTitles[subTitles.length - 1];
        TextView title = a.text(subTitle, 22f, p.textPrimary);
        title.setTypeface(null, Typeface.BOLD);
        title.setSingleLine(true);
        title.setEllipsize(TextUtils.TruncateAt.END);
        navRow.addView(title, new LinearLayout.LayoutParams(0, -2, 1f));
        body.addView(navRow, new LinearLayout.LayoutParams(-1, -2));

        switch (sub) {
            case MobileSettingsIndex.SUB_SOURCES:
                renderSubSourcesAndLive(shell, body, sv, activeHighlightKey);
                break;
            case MobileSettingsIndex.SUB_LIVE:
                renderSubLiveTv(shell, body, sv);
                break;
            case MobileSettingsIndex.SUB_APPEARANCE:
                renderSubAppearanceAndNav(shell, body, sv, activeHighlightKey);
                break;
            case MobileSettingsIndex.SUB_PLAYBACK:
                renderSubPlaybackAndGesture(shell, body, sv, activeHighlightKey);
                break;
            case MobileSettingsIndex.SUB_SUBTITLE:
                renderSubSubtitleAndDanmaku(shell, body, sv, activeHighlightKey);
                break;
            case MobileSettingsIndex.SUB_SERVICES:
                renderSubScrapingAccountsAndAi(shell, body, sv);
                break;
            case MobileSettingsIndex.SUB_AI_LAB:
                renderSubAiLab(shell, body, sv);
                break;
            case MobileSettingsIndex.SUB_SYNC:
                renderSubSyncAndTvConnect(shell, body, sv, activeHighlightKey);
                break;
            case MobileSettingsIndex.SUB_STORAGE:
                renderSubStorageAndDiagnostics(shell, body, sv);
                break;
            case MobileSettingsIndex.SUB_ABOUT:
            default:
                renderSubAboutAndUpdates(shell, body, sv);
                break;
        }

        // Scroll to & flash target setting row when navigated from Instant Settings Search
        if (!activeHighlightKey.isEmpty()) {
            MobileRootShell.settingsHighlightKey = "";
            a.pendingSettingsScrollY = -1;
            body.post(
                    () -> {
                        View target = body.findViewWithTag(activeHighlightKey);
                        if (target != null) {
                            int y = computeOffsetInAncestor(target, body);
                            sv.smoothScrollTo(0, Math.max(0, y - a.dp(72)));
                            flashSettingRow(a, target);
                        }
                    });
        } else {
            restorePendingScrollIfNeeded(a, body, sv);
        }
    }

    private static void restorePendingScrollIfNeeded(
            MainActivity a, LinearLayout body, final ScrollView sv) {
        if (a.pendingSettingsScrollY < 0 || sv == null) return;
        final int targetY = Math.max(0, a.pendingSettingsScrollY);
        a.pendingSettingsScrollY = -1;
        final android.view.ViewTreeObserver vto = sv.getViewTreeObserver();
        if (vto != null && vto.isAlive()) {
            vto.addOnPreDrawListener(
                    new android.view.ViewTreeObserver.OnPreDrawListener() {
                        @Override
                        public boolean onPreDraw() {
                            if (vto.isAlive()) {
                                vto.removeOnPreDrawListener(this);
                            }
                            android.view.ViewTreeObserver cur = sv.getViewTreeObserver();
                            if (cur != null && cur != vto && cur.isAlive()) {
                                cur.removeOnPreDrawListener(this);
                            }
                            if (!UiCompat.isAttached(sv)) {
                                return true;
                            }
                            int maxScroll =
                                    sv.getChildCount() > 0
                                            ? Math.max(
                                                    0,
                                                    sv.getChildAt(0).getHeight() - sv.getHeight())
                                            : targetY;
                            int clamped = Math.min(targetY, maxScroll);
                            if (sv.getScrollY() != clamped) {
                                sv.scrollTo(0, clamped);
                            }
                            return true;
                        }
                    });
        } else {
            body.post(
                    () -> {
                        if (UiCompat.isAttached(sv)) sv.scrollTo(0, targetY);
                    });
        }
    }

    // =========================================================================
    // ROOT OVERVIEW: 3 CLUSTERS · 7 ENTRIES + INSTANT GROUPED SEARCH
    // =========================================================================
    private static void renderRootOverview(
            final MobileRootShell shell, final LinearLayout body, final ScrollView sv) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final MobilePostureLayout.AdaptiveShellSpec adaptive = shell.currentAdaptiveSpec();

        LinearLayout headerRow = a.row();
        headerRow.setGravity(Gravity.CENTER_VERTICAL);
        if (!shell.isClassicChromeStyle()) {
            FrameLayout backBtn = new FrameLayout(a);
            backBtn.setTag("settings-back-btn");
            backBtn.setContentDescription("返回");
            backBtn.setBackground(MobileTheme.unifiedChromeBg(a, false, 999f));
            MobileIcons.IconView backIc =
                    MobileIcons.create(a, MobileIcons.IC_BACK, 17f, p.textPrimary);
            backIc.setStrokeWidthUnits(2.1f);
            backBtn.addView(
                    backIc, new FrameLayout.LayoutParams(a.dp(17), a.dp(17), Gravity.CENTER));
            MobileMotion.bindPress(backBtn, 0.90f);
            backBtn.setOnClickListener(v -> shell.returnFromOverlayTab());
            LinearLayout.LayoutParams bkLp = new LinearLayout.LayoutParams(a.dp(36), a.dp(36));
            bkLp.rightMargin = a.dp(12);
            headerRow.addView(backBtn, bkLp);
        }

        TextView heading = a.text("设置", 24f, p.textPrimary);
        heading.setTypeface(null, Typeface.BOLD);
        headerRow.addView(heading, new LinearLayout.LayoutParams(0, -2, 1f));
        body.addView(headerRow, new LinearLayout.LayoutParams(-1, -2));
        a.gap(body, 12);

        final EditText searchInput = new EditText(a);
        final LinearLayout searchHitsBox = a.vertical();
        searchHitsBox.setVisibility(View.GONE);
        final LinearLayout groupsBox = a.vertical();
        final boolean[] inSearchMode = {false};

        LinearLayout searchBar =
                MobileSectionGroup.searchBar(
                        a,
                        searchInput,
                        "搜索设置项",
                        () -> {
                            inSearchMode[0] = false;
                            MobileMotion.crossfadeVisibility(searchHitsBox, false, -4f, 1f);
                            MobileMotion.crossfadeVisibility(groupsBox, true, 0f, 1f);
                        });
        body.addView(searchBar, new LinearLayout.LayoutParams(-1, -2));
        a.gap(body, 18);

        body.addView(searchHitsBox, new LinearLayout.LayoutParams(-1, -2));
        body.addView(groupsBox, new LinearLayout.LayoutParams(-1, -2));

        searchInput.addTextChangedListener(
                new TextWatcher() {
                    @Override
                    public void beforeTextChanged(
                            CharSequence s, int start, int count, int after) {}

                    @Override
                    public void onTextChanged(CharSequence s, int start, int before, int count) {}

                    @Override
                    public void afterTextChanged(Editable s) {
                        String q = s == null ? "" : s.toString().trim();
                        if (q.isEmpty()) {
                            if (inSearchMode[0]) {
                                inSearchMode[0] = false;
                                MobileMotion.crossfadeVisibility(searchHitsBox, false, -4f, 1f);
                                MobileMotion.crossfadeVisibility(groupsBox, true, 0f, 1f);
                            } else {
                                searchHitsBox.setVisibility(View.GONE);
                                groupsBox.setVisibility(View.VISIBLE);
                            }
                            return;
                        }
                        List<MobileSettingsIndex.Entry> hits =
                                MobileSettingsIndex.search(
                                        q,
                                        AiBetaGate.isUnlocked(a),
                                        MobileRootShell.isTabletOrFoldable(a));
                        if (!inSearchMode[0]) {
                            inSearchMode[0] = true;
                            groupsBox.setVisibility(View.GONE);
                            MobileMotion.crossfadeVisibility(searchHitsBox, true, 4f, 1f);
                        } else {
                            groupsBox.setVisibility(View.GONE);
                            searchHitsBox.setVisibility(View.VISIBLE);
                        }
                        searchHitsBox.removeAllViews();
                        if (hits.isEmpty()) {
                            LinearLayout emptyCard = a.vertical();
                            emptyCard.setGravity(Gravity.CENTER);
                            emptyCard.setPadding(a.dp(16), a.dp(28), a.dp(16), a.dp(28));
                            emptyCard.setBackground(MobileTheme.cardBg(a, 16));
                            TextView emptyTv = a.text("未找到包含“" + q + "”的设置项", 14f, p.textSecondary);
                            emptyTv.setGravity(Gravity.CENTER);
                            emptyCard.addView(emptyTv);
                            searchHitsBox.addView(emptyCard, new LinearLayout.LayoutParams(-1, -2));
                            return;
                        }
                        Map<String, List<MobileSettingsIndex.Entry>> grouped =
                                new LinkedHashMap<>();
                        for (MobileSettingsIndex.Entry hit : hits) {
                            List<MobileSettingsIndex.Entry> bucket = grouped.get(hit.groupName);
                            if (bucket == null) {
                                bucket = new ArrayList<>();
                                grouped.put(hit.groupName, bucket);
                            }
                            bucket.add(hit);
                        }
                        for (Map.Entry<String, List<MobileSettingsIndex.Entry>> entry :
                                grouped.entrySet()) {
                            List<View> rows = new ArrayList<>();
                            for (final MobileSettingsIndex.Entry hit : entry.getValue()) {
                                rows.add(
                                        MobileSectionGroup.navRow(
                                                a,
                                                iconForSubPage(hit.subPage),
                                                tintForSubPage(hit.subPage, p),
                                                hit.title,
                                                null,
                                                () -> openSubPage(shell, hit.subPage, hit.key)));
                            }
                            addSection(a, searchHitsBox, entry.getKey(), null, rows);
                        }
                    }
                });

        // Dedicated Single-Entry 3D Wallet Hub Gateway Card (源与资源卡包) — single canonical entry!
        View walletEntryCard =
                MobileWalletCardDeck.buildSettingsHubEntryCard(
                        shell, () -> reloadPreservingScroll(shell, sv));
        walletEntryCard.setTag("ms-wallet-hub");
        LinearLayout.LayoutParams wsLp = new LinearLayout.LayoutParams(-1, -2);
        wsLp.bottomMargin = a.dp(12);
        groupsBox.addView(walletEntryCard, wsLp);

        // Quick Inline Action Bento (1-tap direct theme cycle & 1-tap engine picker, never duplicating
        // the sub-page navigation rows below!)
        LinearLayout quickBento = a.row();
        quickBento.setTag("settings-visual-bento");
        final int curThemeMode = MobileTheme.themeMode(a);
        View themeBento =
                buildVisualTileCard(
                        a,
                        p,
                        "settings-bento-theme",
                        curThemeMode == MobileTheme.MODE_LIGHT
                                ? MobileIcons.IC_SUN
                                : (curThemeMode == MobileTheme.MODE_DARK
                                        ? MobileIcons.IC_MOON
                                        : MobileIcons.IC_THEME_AUTO),
                        p.accent,
                        "快速切换日夜",
                        MobileTheme.themeModeLabel(curThemeMode) + " · 点按切换",
                        curThemeMode != MobileTheme.MODE_SYSTEM,
                        () -> {
                            int nextMode =
                                    curThemeMode == MobileTheme.MODE_SYSTEM
                                            ? MobileTheme.MODE_DARK
                                            : (curThemeMode == MobileTheme.MODE_DARK
                                                    ? MobileTheme.MODE_LIGHT
                                                    : MobileTheme.MODE_SYSTEM);
                            a.mobilePrefs().edit().putInt(Prefs.THEME_MODE, nextMode).apply();
                            applyThemePreservingScroll(a, sv);
                        });
        final int curRootEngine = a.prefs.getInt(Prefs.PLAYER_ENGINE, 0);
        View engineBento =
                buildVisualTileCard(
                        a,
                        p,
                        "settings-bento-engine",
                        MobileIcons.IC_ENGINE,
                        TINT_BLUE,
                        "快速切换内核",
                        shortEngineName(curRootEngine) + " · 点按选核",
                        false,
                        () -> {
                            String[] engLabels = {
                                "Media3（智能推荐）",
                                "系统原生（轻量省电）",
                                "IJK（高兼容）",
                                "MPV（影院高画质）"
                            };
                            int[] engVals = {0, 1, 2, 3};
                            int selIdx = 0;
                            for (int i = 0; i < engVals.length; i++) {
                                if (engVals[i] == curRootEngine) selIdx = i;
                            }
                            MobileBottomSheet.showPicker(
                                    a,
                                    "默认播放内核",
                                    null,
                                    engLabels,
                                    selIdx,
                                    idx -> {
                                        a.prefs
                                                .edit()
                                                .putInt(Prefs.PLAYER_ENGINE, engVals[idx])
                                                .apply();
                                        reloadPreservingScroll(shell, sv);
                                    });
                        });
        LinearLayout.LayoutParams qb1 = new LinearLayout.LayoutParams(0, -2, 1f);
        qb1.rightMargin = a.dp(10);
        quickBento.addView(themeBento, qb1);
        quickBento.addView(engineBento, new LinearLayout.LayoutParams(0, -2, 1f));
        LinearLayout.LayoutParams qbWrapLp = new LinearLayout.LayoutParams(-1, -2);
        qbWrapLp.bottomMargin = a.dp(16);
        groupsBox.addView(quickBento, qbWrapLp);

        // Adaptive 1-column (phone) vs 2-column (unfolded foldable / landscape tablet) overview
        LinearLayout leftCol = groupsBox;
        LinearLayout rightCol = groupsBox;
        if (adaptive.settingsColumns >= 2) {
            LinearLayout splitRow = a.row();
            splitRow.setBaselineAligned(false);
            leftCol = a.vertical();
            rightCol = a.vertical();
            LinearLayout.LayoutParams lLp = new LinearLayout.LayoutParams(0, -2, 1f);
            lLp.rightMargin = a.dp(14);
            splitRow.addView(leftCol, lLp);
            splitRow.addView(rightCol, new LinearLayout.LayoutParams(0, -2, 1f));
            groupsBox.addView(splitRow, new LinearLayout.LayoutParams(-1, -2));
        }

        // Single-entry 3-cluster / 7-sub-page root overview (zero duplicated leaf shortcuts).
        for (RootClusterSpec cluster : ROOT_CLUSTERS) {
            List<View> clusterRows = new ArrayList<>(cluster.subPages.length);
            for (int subId : cluster.subPages) {
                clusterRows.add(buildRootSubPageEntryRow(shell, p, subId));
            }
            addSection(
                    a,
                    cluster.rightColumnOnWide ? rightCol : leftCol,
                    cluster.title,
                    null,
                    clusterRows);
        }
    }

    private static View buildRootSubPageEntryRow(
            final MobileRootShell shell, MobileTheme.Palette p, final int subPage) {
        final MainActivity a = shell.a;
        switch (subPage) {
            case MobileSettingsIndex.SUB_SOURCES:
                {
                    String siteVal = a.config == null ? "未导入" : (a.config.sites.size() + " 个片源");
                    return tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_SWITCH_SOURCE,
                                    TINT_GREEN,
                                    "点播片源与搜索",
                                    siteVal,
                                    () -> openSubPage(shell, MobileSettingsIndex.SUB_SOURCES, "")),
                            "ms-grp-1");
                }
            case MobileSettingsIndex.SUB_LIVE:
                {
                    int liveStallSec =
                            LiveQualityPolicy.normalizeStallSwitchSeconds(
                                    a.mobilePrefs()
                                            .getInt(
                                                    Prefs.LIVE_STALL_SWITCH_SECONDS,
                                                    LiveQualityPolicy.DEFAULT_STALL_SWITCH_SECONDS));
                    return tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_LIVE,
                                    TINT_CORAL,
                                    "电视直播",
                                    "卡顿切源 " + LiveQualityPolicy.formatStallSwitchLabel(liveStallSec),
                                    () -> openSubPage(shell, MobileSettingsIndex.SUB_LIVE, "")),
                            "ms-grp-8");
                }
            case MobileSettingsIndex.SUB_APPEARANCE:
                {
                    String themeLabel = MobileTheme.themeModeLabel(MobileTheme.themeMode(a));
                    String styleLabel =
                            MobileRootShell.shellChromeStyleLabel(
                                    MobileRootShell.resolveShellChromeStyle(a));
                    return tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_PALETTE,
                                    p.accent,
                                    "外观与界面导航",
                                    themeLabel + " · " + styleLabel,
                                    () ->
                                            openSubPage(
                                                    shell, MobileSettingsIndex.SUB_APPEARANCE, "")),
                            "ms-grp-2");
                }
            case MobileSettingsIndex.SUB_PLAYBACK:
                {
                    String engineVal = shortEngineName(a.prefs.getInt(Prefs.PLAYER_ENGINE, 0));
                    return tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_PLAY,
                                    TINT_BLUE,
                                    "播放与触控手势",
                                    engineVal,
                                    () -> openSubPage(shell, MobileSettingsIndex.SUB_PLAYBACK, "")),
                            "ms-grp-3");
                }
            case MobileSettingsIndex.SUB_SUBTITLE:
                {
                    boolean aiUnlocked = AiBetaGate.isUnlocked(a);
                    boolean bilingualOn =
                            a.mobilePrefs().getBoolean(Prefs.SUBTITLE_BILINGUAL, true);
                    boolean danmuOn = a.prefs.getBoolean(Prefs.DANMAKU_DEFAULT, true);
                    String subDanmuVal =
                            buildSubtitleDanmuSummary(aiUnlocked, bilingualOn, danmuOn);
                    return tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_SUBTITLE,
                                    TINT_VIOLET,
                                    "字幕与弹幕",
                                    subDanmuVal,
                                    () -> openSubPage(shell, MobileSettingsIndex.SUB_SUBTITLE, "")),
                            "ms-grp-4");
                }
            case MobileSettingsIndex.SUB_SERVICES:
                {
                    final View[] rowRef = new View[1];
                    String serviceVal =
                            buildServiceSummary(
                                    a,
                                    () -> {
                                        if (rowRef[0] != null && UiCompat.isAttached(rowRef[0])) {
                                            View valView =
                                                    rowRef[0].findViewWithTag("nav-row-value");
                                            if (valView instanceof TextView) {
                                                ((TextView) valView)
                                                        .setText(buildServiceSummary(a, null));
                                            }
                                        }
                                    });
                    View built =
                            tagged(
                                    MobileSectionGroup.navRow(
                                            a,
                                            MobileIcons.IC_STAR,
                                            TINT_AMBER,
                                            "刮削、评分与追剧",
                                            serviceVal,
                                            () ->
                                                    openSubPage(
                                                            shell,
                                                            MobileSettingsIndex.SUB_SERVICES,
                                                            "")),
                                    "ms-grp-5");
                    rowRef[0] = built;
                    return built;
                }
            case MobileSettingsIndex.SUB_AI_LAB:
                {
                    String aiVal = AiBetaGate.isUnlocked(a) ? "已解锁" : "实验功能";
                    return tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_SPARKLE,
                                    TINT_VIOLET,
                                    "AI 观影实验室",
                                    aiVal,
                                    () -> openSubPage(shell, MobileSettingsIndex.SUB_AI_LAB, "")),
                            "ms-grp-9");
                }
            case MobileSettingsIndex.SUB_SYNC:
                {
                    String syncVal = CloudSyncDialog.compactSettingsBadge(a);
                    return tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_CLOUD_SYNC,
                                    TINT_TEAL,
                                    "云同步与隐私互联",
                                    syncVal,
                                    () -> openSubPage(shell, MobileSettingsIndex.SUB_SYNC, "")),
                            "ms-grp-6");
                }
            case MobileSettingsIndex.SUB_STORAGE:
                {
                    int curDiskMb = a.prefs.getInt(Prefs.MEDIA_CACHE_MB, 256);
                    String cacheVal = curDiskMb == 0 ? "缓存已关" : ("缓存 " + curDiskMb + "MB");
                    return tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_STORAGE,
                                    TINT_SLATE,
                                    "存储、备份与诊断",
                                    cacheVal,
                                    () -> openSubPage(shell, MobileSettingsIndex.SUB_STORAGE, "")),
                            "ms-grp-7");
                }
            case MobileSettingsIndex.SUB_ABOUT:
            default:
                {
                    String verVal = formatUpdateBadge(a);
                    return tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_INFO,
                                    TINT_BLUE,
                                    "关于与版本更新",
                                    verVal,
                                    () -> openSubPage(shell, MobileSettingsIndex.SUB_ABOUT, "")),
                            "ms-grp-10");
                }
        }
    }

    static String formatUpdateBadge(MainActivity a) {
        UpdateManager.Release pendingUpdate = UpdateManager.get(a).available;
        return pendingUpdate != null
                ? ("新版 v" + pendingUpdate.version)
                : ("v" + UpdateManager.installedVersion(a));
    }

    static void refreshUpdateBadges(MainActivity a) {
        if (a == null
                || a.isTvDevice()
                || a.updateScreen != null
                || MobileRootShell.activeTab != MobileRootShell.TAB_SETTINGS) {
            return;
        }
        String badge = formatUpdateBadge(a);
        refreshUpdateBadgesInRoot(a.root, badge);
        if (a.mobileShell != null
                && a.mobileShell.shellRoot != null
                && a.mobileShell.shellRoot != a.root) {
            refreshUpdateBadgesInRoot(a.mobileShell.shellRoot, badge);
        }
        if (MobileRootShell.settingsSubPage == MobileSettingsIndex.SUB_ABOUT
                && activeSubSheetRefresher != null) {
            activeSubSheetRefresher.run();
        }
    }

    private static void refreshUpdateBadgesInRoot(View root, String badge) {
        if (root == null) return;
        for (String rowTag : new String[] {"ms-updates", "ms-grp-10", "ms-grp-7"}) {
            View row = root.findViewWithTag(rowTag);
            if (row != null) {
                View valView = row.findViewWithTag("nav-row-value");
                if (valView instanceof TextView) {
                    TextView tv = (TextView) valView;
                    if (!badge.equals(String.valueOf(tv.getText()))) {
                        tv.setText(badge);
                    }
                }
            }
        }
    }

    // =========================================================================
    // VISUAL DASHBOARD HELPERS (Miniature Graphics, Interactive Diagrams & Bento Tiles)
    // =========================================================================

    static final int VISUAL_BENTO_TILE_RADIUS_DP = 16;

    /** Clean modular Bento tile card with crisp vector badge, title & live value pill. */
    private static LinearLayout buildVisualTileCard(
            MainActivity a,
            MobileTheme.Palette p,
            String tag,
            int iconId,
            int tint,
            String title,
            String value,
            boolean active,
            Runnable onTap) {
        LinearLayout card = a.vertical();
        if (tag != null) card.setTag(tag);
        card.setPadding(a.dp(13), a.dp(12), a.dp(13), a.dp(12));
        GradientDrawable bg = new GradientDrawable();
        bg.setCornerRadius(a.dp(VISUAL_BENTO_TILE_RADIUS_DP));
        if (active) {
            bg.setColor(MobileTheme.withAlpha(p.accent, p.isDark ? 0x26 : 0x16));
            bg.setStroke(Math.max(1, a.dp(1.3f)), p.accent);
        } else {
            bg.setColor(p.bgCard);
            bg.setStroke(MobileTheme.hairlinePx(a), p.hairline);
        }
        card.setBackground(bg);

        LinearLayout top = a.row();
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.addView(
                MobileIcons.badge(a, iconId, active ? p.accent : tint, 28, 15),
                new LinearLayout.LayoutParams(a.dp(28), a.dp(28)));
        View sp = new View(a);
        top.addView(sp, new LinearLayout.LayoutParams(0, 1, 1f));
        if (active) {
            MobileIcons.IconView chk = MobileIcons.create(a, MobileIcons.IC_CHECK, 14f, p.accent);
            top.addView(chk, new LinearLayout.LayoutParams(a.dp(14), a.dp(14)));
        }
        card.addView(top, new LinearLayout.LayoutParams(-1, -2));

        TextView tvTitle = a.text(title, 13.5f, p.textPrimary);
        tvTitle.setTypeface(null, Typeface.BOLD);
        tvTitle.setSingleLine(true);
        tvTitle.setEllipsize(TextUtils.TruncateAt.END);
        tvTitle.setPadding(0, a.dp(9), 0, a.dp(2));
        card.addView(tvTitle, new LinearLayout.LayoutParams(-1, -2));

        TextView tvVal =
                a.text(value == null ? "" : value, 11.2f, active ? p.accent : p.textSecondary);
        tvVal.setSingleLine(true);
        tvVal.setEllipsize(TextUtils.TruncateAt.END);
        card.addView(tvVal, new LinearLayout.LayoutParams(-1, -2));

        MobileMotion.bindTactilePress(card, 0.96f);
        if (onTap != null) {
            card.setOnClickListener(v -> onTap.run());
        }
        return card;
    }

    /** 2-column Bento grid wrapper for modular visual tiles. */
    private static void addVisualTileGrid(
            MainActivity a, LinearLayout parent, String header, String footer, List<View> tiles) {
        MobileTheme.Palette p = MobileTheme.of(a);
        if (header != null && !header.isEmpty()) {
            TextView hdr = a.text(header, 12.5f, p.textSecondary);
            hdr.setTypeface(null, Typeface.BOLD);
            hdr.setLetterSpacing(0.03f);
            hdr.setPadding(a.dp(16), 0, a.dp(16), a.dp(9));
            parent.addView(hdr, new LinearLayout.LayoutParams(-1, -2));
        }
        LinearLayout grid = a.vertical();
        for (int i = 0; i < tiles.size(); i += 2) {
            LinearLayout row = a.row();
            row.setBaselineAligned(false);
            LinearLayout.LayoutParams l1 = new LinearLayout.LayoutParams(0, -2, 1f);
            l1.rightMargin = a.dp(10);
            row.addView(tiles.get(i), l1);
            if (i + 1 < tiles.size()) {
                row.addView(tiles.get(i + 1), new LinearLayout.LayoutParams(0, -2, 1f));
            } else {
                row.addView(new View(a), new LinearLayout.LayoutParams(0, 1, 1f));
            }
            LinearLayout.LayoutParams rlp = new LinearLayout.LayoutParams(-1, -2);
            if (i + 2 < tiles.size()) rlp.bottomMargin = a.dp(10);
            grid.addView(row, rlp);
        }
        parent.addView(grid, new LinearLayout.LayoutParams(-1, -2));
        if (footer != null && !footer.isEmpty()) {
            TextView ft = a.text(footer, 11.5f, p.textTertiary);
            ft.setPadding(a.dp(14), a.dp(7), a.dp(14), 0);
            parent.addView(ft, new LinearLayout.LayoutParams(-1, -2));
        }
        a.gap(parent, 18);
    }

    /** Miniature Phone UI Theme Preview drawn purely in Canvas (Auto / Light / Dark). */
    private static final class ThemePreviewThumbView extends View {
        private final MainActivity a;
        private final int mode;
        private final int accent;
        private final Paint pt = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rf = new RectF();

        ThemePreviewThumbView(MainActivity a, int mode, int accent) {
            super(a);
            this.a = a;
            this.mode = mode;
            this.accent = accent;
        }

        @Override
        protected void onDraw(Canvas c) {
            float w = getWidth();
            float h = getHeight();
            if (w <= 0 || h <= 0) return;
            float r = a.dp(9f);
            rf.set(0, 0, w, h);
            if (mode == MobileTheme.MODE_SYSTEM) {
                pt.setColor(0xFFF3F5FA);
                c.drawRoundRect(rf, r, r, pt);
                int sv = c.save();
                c.clipRect(w * 0.5f, 0, w, h);
                pt.setColor(0xFF121622);
                c.drawRoundRect(rf, r, r, pt);
                c.restoreToCount(sv);
            } else {
                pt.setColor(mode == MobileTheme.MODE_DARK ? 0xFF121622 : 0xFFF3F5FA);
                c.drawRoundRect(rf, r, r, pt);
            }
            boolean darkRight = mode != MobileTheme.MODE_LIGHT;
            // Mini hero banner
            pt.setColor(MobileTheme.withAlpha(accent, darkRight ? 0x99 : 0xCC));
            c.drawRoundRect(a.dp(6), a.dp(7), w - a.dp(6), h * 0.44f, a.dp(4f), a.dp(4f), pt);
            // Mini poster cards row
            float cardY = h * 0.52f;
            float cardBot = h - a.dp(7);
            float cardW = (w - a.dp(18)) / 3f;
            for (int i = 0; i < 3; i++) {
                float lx = a.dp(6) + i * (cardW + a.dp(3));
                boolean isDarkCell =
                        mode == MobileTheme.MODE_DARK
                                || (mode == MobileTheme.MODE_SYSTEM && i >= 2);
                pt.setColor(isDarkCell ? 0xFF232A3B : 0xFFDDE3EE);
                c.drawRoundRect(lx, cardY, lx + cardW, cardBot, a.dp(3f), a.dp(3f), pt);
            }
            // Crisp hairline border
            pt.setStyle(Paint.Style.STROKE);
            pt.setStrokeWidth(Math.max(1f, a.dp(0.75f)));
            pt.setColor(mode == MobileTheme.MODE_DARK ? 0x26FFFFFF : 0x1A0F172A);
            c.drawRoundRect(rf, r, r, pt);
            pt.setStyle(Paint.Style.FILL);
        }
    }

    /** Miniature Wireframe graphic comparing Dynamic Pill vs Classic Dock navigation styles. */
    private static final class DockStyleThumbView extends View {
        private final MainActivity a;
        private final boolean classic;
        private final int accent;
        private final boolean dark;
        private final Paint pt = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rf = new RectF();

        DockStyleThumbView(MainActivity a, boolean classic, int accent, boolean dark) {
            super(a);
            this.a = a;
            this.classic = classic;
            this.accent = accent;
            this.dark = dark;
        }

        @Override
        protected void onDraw(Canvas c) {
            float w = getWidth();
            float h = getHeight();
            if (w <= 0 || h <= 0) return;
            float r = a.dp(9f);
            rf.set(0, 0, w, h);
            pt.setColor(dark ? 0xFF111521 : 0xFFF2F5FA);
            c.drawRoundRect(rf, r, r, pt);

            if (!classic) {
                // Editorial top tab bar + floating dynamic pill at bottom
                pt.setColor(dark ? 0xFF242B3D : 0xFFDCE3F0);
                c.drawRoundRect(a.dp(10), a.dp(8), w * 0.56f, a.dp(15), a.dp(3.5f), a.dp(3.5f), pt);
                pt.setColor(MobileTheme.withAlpha(accent, 0xCC));
                c.drawRoundRect(
                        w - a.dp(24), a.dp(8), w - a.dp(10), a.dp(15), a.dp(3.5f), a.dp(3.5f), pt);
                // Bottom stacked dynamic pill
                pt.setColor(dark ? 0xFF283249 : 0xFFFFFFFF);
                c.drawRoundRect(
                        w * 0.16f, h - a.dp(20), w * 0.84f, h - a.dp(6), a.dp(7f), a.dp(7f), pt);
                pt.setColor(accent);
                c.drawRoundRect(
                        w * 0.22f, h - a.dp(17), w * 0.62f, h - a.dp(9), a.dp(4f), a.dp(4f), pt);
            } else {
                // Classic top 3 chips + bottom 5-tab bar
                for (int i = 0; i < 3; i++) {
                    float lx = a.dp(10) + i * a.dp(22);
                    pt.setColor(i == 0 ? accent : (dark ? 0xFF242B3D : 0xFFDCE3F0));
                    c.drawRoundRect(lx, a.dp(8), lx + a.dp(18), a.dp(14), a.dp(3f), a.dp(3f), pt);
                }
                pt.setColor(dark ? 0xFF22293A : 0xFFFFFFFF);
                c.drawRoundRect(
                        a.dp(10),
                        h - a.dp(19),
                        w - a.dp(10),
                        h - a.dp(6),
                        a.dp(6.5f),
                        a.dp(6.5f),
                        pt);
                float dotSpan = (w - a.dp(36)) / 4f;
                for (int i = 0; i < 5; i++) {
                    pt.setColor(i == 0 ? accent : (dark ? 0xFF566076 : 0xFF94A3B8));
                    c.drawCircle(a.dp(18) + i * dotSpan, h - a.dp(12.5f), a.dp(2.5f), pt);
                }
            }
            pt.setStyle(Paint.Style.STROKE);
            pt.setStrokeWidth(Math.max(1f, a.dp(0.75f)));
            pt.setColor(dark ? 0x26FFFFFF : 0x1A0F172A);
            c.drawRoundRect(rf, r, r, pt);
            pt.setStyle(Paint.Style.FILL);
        }
    }

    /** Graphic Poster Column Density Preview (4-col / 3-col / 2-col). */
    private static final class PosterDensityThumbView extends View {
        private final MainActivity a;
        private final int cols;
        private final int accent;
        private final boolean dark;
        private final Paint pt = new Paint(Paint.ANTI_ALIAS_FLAG);

        PosterDensityThumbView(MainActivity a, int cols, int accent, boolean dark) {
            super(a);
            this.a = a;
            this.cols = Math.max(2, Math.min(4, cols));
            this.accent = accent;
            this.dark = dark;
        }

        @Override
        protected void onDraw(Canvas c) {
            float w = getWidth();
            float h = getHeight();
            if (w <= 0 || h <= 0) return;
            float pad = a.dp(6);
            float gap = a.dp(3.5f);
            float cw = (w - pad * 2 - gap * (cols - 1)) / cols;
            float ch = h - pad * 2;
            for (int i = 0; i < cols; i++) {
                float lx = pad + i * (cw + gap);
                pt.setColor(
                        i == 0
                                ? MobileTheme.withAlpha(accent, dark ? 0x88 : 0xB8)
                                : (dark ? 0xFF262E42 : 0xFFD9E1EE));
                c.drawRoundRect(lx, pad, lx + cw, pad + ch, a.dp(3.5f), a.dp(3.5f), pt);
            }
        }
    }

    /** Interactive 16:9 3-Zone Touch Gesture Diagram for Playback Settings. */
    private static final class GestureZoneDiagramView extends View {
        private final MainActivity a;
        private final int accent;
        private final Paint pt = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint txt = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rf = new RectF();

        GestureZoneDiagramView(MainActivity a, int accent) {
            super(a);
            this.a = a;
            this.accent = accent;
            txt.setTextAlign(Paint.Align.CENTER);
        }

        @Override
        protected void onDraw(Canvas c) {
            float w = getWidth();
            float h = getHeight();
            if (w <= 0 || h <= 0) return;
            float r = a.dp(14f);
            rf.set(0, 0, w, h);
            pt.setShader(
                    new LinearGradient(0, 0, w, h, 0xFF121826, 0xFF0A0D16, Shader.TileMode.CLAMP));
            c.drawRoundRect(rf, r, r, pt);
            pt.setShader(null);

            float z1 = w * 0.30f;
            float z2 = w * 0.70f;
            // Subtle zone dividers
            pt.setColor(0x28FFFFFF);
            pt.setStrokeWidth(Math.max(1f, a.dp(0.9f)));
            c.drawLine(z1, a.dp(14), z1, h - a.dp(14), pt);
            c.drawLine(z2, a.dp(14), z2, h - a.dp(14), pt);

            // Center accent highlight capsule
            pt.setColor(MobileTheme.withAlpha(accent, 0x26));
            c.drawRoundRect(
                    z1 + a.dp(8), a.dp(14), z2 - a.dp(8), h - a.dp(14), a.dp(10f), a.dp(10f), pt);

            String[] tops = {"双击快退", "暂停 / 长按倍速", "双击快进"};
            String[] subs = {"左区 · 亮度", "中区 · 进度", "右区 · 音量"};
            float[] cxs = {z1 * 0.5f, (z1 + z2) * 0.5f, (z2 + w) * 0.5f};
            for (int i = 0; i < 3; i++) {
                txt.setTypeface(Typeface.DEFAULT_BOLD);
                txt.setTextSize(a.dp(11.5f));
                txt.setColor(i == 1 ? Color.WHITE : 0xFFE2E8F0);
                c.drawText(tops[i], cxs[i], h * 0.48f, txt);
                txt.setTypeface(Typeface.DEFAULT);
                txt.setTextSize(a.dp(9.8f));
                txt.setColor(i == 1 ? MobileTheme.withAlpha(accent, 0xFF) : 0xFF94A3B8);
                c.drawText(subs[i], cxs[i], h * 0.68f, txt);
            }
            pt.setStyle(Paint.Style.STROKE);
            pt.setColor(0x2AFFFFFF);
            c.drawRoundRect(rf, r, r, pt);
            pt.setStyle(Paint.Style.FILL);
        }
    }

    /** Live 16:9 Cinema Stage Preview for Subtitle Size/Position and Danmaku settings. */
    private static final class SubtitleDanmakuPreviewView extends View {
        private final MainActivity a;
        private final boolean danmakuOn;
        private final int subSize;
        private final int subBottomDp;
        private final boolean bilingual;
        private final int accent;
        private final Paint pt = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint txt = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rf = new RectF();

        SubtitleDanmakuPreviewView(
                MainActivity a,
                boolean danmakuOn,
                int subSize,
                int subBottomDp,
                boolean bilingual,
                int accent) {
            super(a);
            this.a = a;
            this.danmakuOn = danmakuOn;
            this.subSize = subSize;
            this.subBottomDp = subBottomDp;
            this.bilingual = bilingual;
            this.accent = accent;
        }

        @Override
        protected void onDraw(Canvas c) {
            float w = getWidth();
            float h = getHeight();
            if (w <= 0 || h <= 0) return;
            float r = a.dp(15f);
            rf.set(0, 0, w, h);
            pt.setShader(
                    new LinearGradient(0, 0, w, h, 0xFF141C2E, 0xFF0A0D16, Shader.TileMode.CLAMP));
            c.drawRoundRect(rf, r, r, pt);
            pt.setShader(null);

            // Subtle cinema ambient glow
            pt.setColor(MobileTheme.withAlpha(accent, 0x1E));
            c.drawCircle(w * 0.78f, h * 0.25f, h * 0.45f, pt);

            // Live danmaku lanes
            txt.setTextAlign(Paint.Align.LEFT);
            txt.setTypeface(Typeface.DEFAULT_BOLD);
            txt.setTextSize(a.dp(10.5f));
            if (danmakuOn) {
                txt.setColor(0xCCFFFFFF);
                c.drawText("前方高能 · 电影质感拉满！", a.dp(16), h * 0.22f, txt);
                txt.setColor(0x99FDE68A);
                c.drawText("这镜头调度绝了", w * 0.56f, h * 0.35f, txt);
            } else {
                txt.setColor(0x5594A3B8);
                c.drawText("弹幕默认已关闭", a.dp(16), h * 0.22f, txt);
            }

            // Live subtitle preview
            float scaleSp = Math.max(10.5f, Math.min(16.5f, 9f + (subSize - 25) * 0.17f));
            float liftPx = Math.min(h * 0.28f, a.dp(8f) + (subBottomDp / 180f) * a.dp(24f));
            float baseY = h - liftPx;
            txt.setTextAlign(Paint.Align.CENTER);
            txt.setTextSize(a.dp(scaleSp));
            txt.setColor(Color.WHITE);
            c.drawText("星海无垠，终会重逢。", w * 0.5f, bilingual ? baseY - a.dp(13) : baseY, txt);
            if (bilingual) {
                txt.setTypeface(Typeface.DEFAULT);
                txt.setTextSize(a.dp(Math.max(8.5f, scaleSp - 2.6f)));
                txt.setColor(0xCCCBD5E1);
                c.drawText("Across the sea of stars, we meet again.", w * 0.5f, baseY, txt);
            }

            pt.setStyle(Paint.Style.STROKE);
            pt.setStrokeWidth(Math.max(1f, a.dp(0.8f)));
            pt.setColor(0x28FFFFFF);
            c.drawRoundRect(rf, r, r, pt);
            pt.setStyle(Paint.Style.FILL);
        }
    }

    // =========================================================================
    // SUB 2: 外观与导航 (Visual Miniature Theme / Dock / Grid Cards)
    // =========================================================================
    private static void renderSubAppearanceAndNav(
            MobileRootShell shell,
            LinearLayout body,
            final ScrollView sv,
            String activeHighlightKey) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);

        // Section ①: 主题与色彩 (3 Miniature Phone Theme Cards + Accent Swatches)
        int curMode = MobileTheme.themeMode(a);
        LinearLayout themeRow = a.vertical();
        themeRow.setTag("ms-theme-mode");
        themeRow.setPadding(a.dp(14), a.dp(13), a.dp(14), a.dp(13));
        themeRow.addView(
                buildInlineControlHeader(
                        a,
                        p,
                        curMode == MobileTheme.MODE_LIGHT
                                ? MobileIcons.IC_SUN
                                : (curMode == MobileTheme.MODE_DARK
                                        ? MobileIcons.IC_MOON
                                        : MobileIcons.IC_THEME_AUTO),
                        p.accent,
                        "外观模式",
                        MobileTheme.themeModeLabel(curMode)),
                new LinearLayout.LayoutParams(-1, -2));
        a.gap(themeRow, 11);

        LinearLayout themeCardsRow = a.row();
        String[] modeLabels = {"跟随系统", "浅色日间", "深色夜间"};
        int[] modeValues = {MobileTheme.MODE_SYSTEM, MobileTheme.MODE_LIGHT, MobileTheme.MODE_DARK};
        for (int i = 0; i < 3; i++) {
            final int targetMode = modeValues[i];
            boolean sel = (curMode == targetMode);
            LinearLayout mCard = a.vertical();
            mCard.setGravity(Gravity.CENTER_HORIZONTAL);
            mCard.setPadding(a.dp(6), a.dp(6), a.dp(6), a.dp(8));
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(a.dp(13));
            bg.setColor(sel ? MobileTheme.withAlpha(p.accent, p.isDark ? 0x26 : 0x16) : p.bgSubtle);
            bg.setStroke(Math.max(1, a.dp(sel ? 1.5f : 0.7f)), sel ? p.accent : p.hairline);
            mCard.setBackground(bg);

            ThemePreviewThumbView thumb = new ThemePreviewThumbView(a, targetMode, p.accent);
            mCard.addView(thumb, new LinearLayout.LayoutParams(-1, a.dp(56)));
            TextView lbl = a.text(modeLabels[i], 11.8f, sel ? p.accent : p.textPrimary);
            lbl.setTypeface(null, sel ? Typeface.BOLD : Typeface.NORMAL);
            lbl.setPadding(0, a.dp(6), 0, 0);
            mCard.addView(lbl);
            MobileMotion.bindTactilePress(mCard, 0.95f);
            mCard.setOnClickListener(
                    v -> {
                        if (curMode == targetMode) return;
                        a.mobilePrefs().edit().putInt(Prefs.THEME_MODE, targetMode).apply();
                        applyThemePreservingScroll(a, sv);
                    });
            LinearLayout.LayoutParams mLp = new LinearLayout.LayoutParams(0, -2, 1f);
            if (i < 2) mLp.rightMargin = a.dp(8);
            themeCardsRow.addView(mCard, mLp);
        }
        themeRow.addView(themeCardsRow, new LinearLayout.LayoutParams(-1, -2));

        int curAccent = a.mobilePrefs().getInt(Prefs.ACCENT_PRESET, 0);
        LinearLayout accentRow = a.vertical();
        accentRow.setTag("ms-accent");
        accentRow.setPadding(a.dp(14), a.dp(12), a.dp(14), a.dp(4));
        accentRow.addView(
                buildInlineControlHeader(
                        a,
                        p,
                        MobileIcons.IC_PALETTE,
                        p.accent,
                        "主题强调色",
                        MobileTheme.accentName(curAccent)),
                new LinearLayout.LayoutParams(-1, -2));
        LinearLayout swatches =
                MobileSectionGroup.accentSwatchRow(
                        a,
                        curAccent,
                        idx -> {
                            a.mobilePrefs().edit().putInt(Prefs.ACCENT_PRESET, idx).apply();
                            applyThemePreservingScroll(a, sv);
                        });
        accentRow.addView(swatches, new LinearLayout.LayoutParams(-1, -2));

        int curScale =
                Prefs.clampMobileUiScale(
                        a.mobilePrefs().getInt(Prefs.MOBILE_UI_SCALE_PERCENT, 100));
        View scaleRow =
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_SLIDERS,
                                TINT_BLUE,
                                "界面整体缩放",
                                curScale + "%",
                                () -> {
                                    String[] labels = {
                                        "紧凑 · 90%", "标准 · 100%", "舒展 · 110%", "大字 · 120%"
                                    };
                                    int[] vals = {90, 100, 110, 120};
                                    int sel = 1;
                                    for (int i = 0; i < vals.length; i++) {
                                        if (vals[i] == curScale) sel = i;
                                    }
                                    MobileBottomSheet.showPicker(
                                            a,
                                            "界面整体缩放",
                                            null,
                                            labels,
                                            sel,
                                            idx -> {
                                                a.mobilePrefs()
                                                        .edit()
                                                        .putInt(
                                                                Prefs.MOBILE_UI_SCALE_PERCENT,
                                                                vals[idx])
                                                        .apply();
                                                a.recreate();
                                            });
                                }),
                        "ms-ui-scale");

        View reducedMotionRow =
                coreToggleRow(
                        a,
                        "ms-reduced-motion",
                        MobileIcons.IC_SPEED,
                        TINT_SLATE,
                        "减弱界面动态效果",
                        Prefs.REDUCED,
                        false,
                        () -> a.reduced = a.prefs.getBoolean(Prefs.REDUCED, false));

        addSection(
                a,
                body,
                "主题与色彩",
                null,
                Arrays.<View>asList(themeRow, accentRow, scaleRow, reducedMotionRow));

        // Section ②: 首页与导航 (Visual Dock Style + Graphic Poster Density Cards)
        List<View> homeNavRows = new ArrayList<>();
        int curChromeStyle = MobileRootShell.resolveShellChromeStyle(a);
        LinearLayout chromeStyleRow = a.vertical();
        chromeStyleRow.setTag("ms-shell-chrome-style");
        chromeStyleRow.setPadding(a.dp(14), a.dp(13), a.dp(14), a.dp(13));
        chromeStyleRow.addView(
                buildInlineControlHeader(
                        a,
                        p,
                        MobileIcons.IC_SLIDERS,
                        TINT_BLUE,
                        "导航栏风格",
                        MobileRootShell.shellChromeStyleLabel(curChromeStyle)),
                new LinearLayout.LayoutParams(-1, -2));
        a.gap(chromeStyleRow, 10);
        LinearLayout dockCardsRow = a.row();
        String[] dockNames = {"灵动胶囊", "经典悬浮"};
        for (int i = 0; i < 2; i++) {
            final int idx = i;
            boolean sel = (curChromeStyle == idx);
            LinearLayout dCard = a.vertical();
            dCard.setGravity(Gravity.CENTER_HORIZONTAL);
            dCard.setPadding(a.dp(8), a.dp(8), a.dp(8), a.dp(8));
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(a.dp(13));
            bg.setColor(sel ? MobileTheme.withAlpha(p.accent, p.isDark ? 0x26 : 0x16) : p.bgSubtle);
            bg.setStroke(Math.max(1, a.dp(sel ? 1.5f : 0.7f)), sel ? p.accent : p.hairline);
            dCard.setBackground(bg);

            DockStyleThumbView dv = new DockStyleThumbView(a, idx == 1, p.accent, p.isDark);
            dCard.addView(dv, new LinearLayout.LayoutParams(-1, a.dp(56)));
            TextView lbl = a.text(dockNames[i], 12.2f, sel ? p.accent : p.textPrimary);
            lbl.setTypeface(null, sel ? Typeface.BOLD : Typeface.NORMAL);
            lbl.setPadding(0, a.dp(6), 0, 0);
            dCard.addView(lbl);
            MobileMotion.bindTactilePress(dCard, 0.95f);
            dCard.setOnClickListener(v -> shell.applyShellChromeStyle(idx, sv));
            LinearLayout.LayoutParams dLp = new LinearLayout.LayoutParams(0, -2, 1f);
            if (i == 0) dLp.rightMargin = a.dp(10);
            dockCardsRow.addView(dCard, dLp);
        }
        chromeStyleRow.addView(dockCardsRow, new LinearLayout.LayoutParams(-1, -2));
        homeNavRows.add(chromeStyleRow);

        // 3-Column Visual Poster Density Selector
        int curDensity = a.prefs.getInt(Prefs.MOBILE_POSTER_DENSITY, 1);
        LinearLayout densityRow = a.vertical();
        densityRow.setTag("ms-poster-density");
        densityRow.setPadding(a.dp(14), a.dp(13), a.dp(14), a.dp(13));
        String[] denNames = {"紧凑", "标准", "宽敞"};
        int[] denCols = {4, 3, 2};
        densityRow.addView(
                buildInlineControlHeader(
                        a,
                        p,
                        MobileIcons.IC_LIBRARY,
                        TINT_GREEN,
                        "海报墙密度",
                        denNames[Math.max(0, Math.min(2, curDensity))]),
                new LinearLayout.LayoutParams(-1, -2));
        a.gap(densityRow, 10);
        LinearLayout denCardsRow = a.row();
        for (int i = 0; i < 3; i++) {
            final int denVal = i;
            boolean sel = (curDensity == denVal);
            LinearLayout card = a.vertical();
            card.setGravity(Gravity.CENTER_HORIZONTAL);
            card.setPadding(a.dp(6), a.dp(6), a.dp(6), a.dp(7));
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(a.dp(12));
            bg.setColor(sel ? MobileTheme.withAlpha(p.accent, p.isDark ? 0x26 : 0x16) : p.bgSubtle);
            bg.setStroke(Math.max(1, a.dp(sel ? 1.5f : 0.7f)), sel ? p.accent : p.hairline);
            card.setBackground(bg);

            PosterDensityThumbView pv =
                    new PosterDensityThumbView(a, denCols[i], p.accent, p.isDark);
            card.addView(pv, new LinearLayout.LayoutParams(-1, a.dp(44)));
            TextView lbl = a.text(denNames[i], 11.8f, sel ? p.accent : p.textPrimary);
            lbl.setTypeface(null, sel ? Typeface.BOLD : Typeface.NORMAL);
            lbl.setPadding(0, a.dp(5), 0, 0);
            card.addView(lbl);
            MobileMotion.bindTactilePress(card, 0.95f);
            card.setOnClickListener(
                    v -> {
                        if (curDensity == denVal) return;
                        a.prefs.edit().putInt(Prefs.MOBILE_POSTER_DENSITY, denVal).apply();
                        reloadPreservingScroll(shell, sv);
                    });
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, -2, 1f);
            if (i < 2) lp.rightMargin = a.dp(8);
            denCardsRow.addView(card, lp);
        }
        densityRow.addView(denCardsRow, new LinearLayout.LayoutParams(-1, -2));
        homeNavRows.add(densityRow);

        homeNavRows.add(
                mobileIntRow(
                        shell,
                        sv,
                        "ms-pill-swipe-mode",
                        MobileIcons.IC_GESTURE,
                        TINT_TEAL,
                        "灵动丸滑动切换",
                        Prefs.DYNAMIC_PILL_SWIPE_MODE,
                        new String[] {"一直顺向轮换", "上滑下一张 · 下滑上一张", "下滑下一张 · 上滑上一张"},
                        new String[] {"顺向轮换", "上滑下张", "下滑下张"},
                        new int[] {
                            MobileDynamicPill.SWIPE_MODE_LOOP_FORWARD,
                            MobileDynamicPill.SWIPE_MODE_UP_NEXT_DOWN_PREV,
                            MobileDynamicPill.SWIPE_MODE_DOWN_NEXT_UP_PREV
                        },
                        MobileDynamicPill.SWIPE_MODE_LOOP_FORWARD,
                        false));
        homeNavRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_LIBRARY,
                                TINT_VIOLET,
                                "首页栏目与排序",
                                MobileHomeSections.visibleCount(a)
                                        + " / "
                                        + MobileHomeSections.DEFAULT_ORDER.size(),
                                () ->
                                        MobileHomeSections.showSettingsSheet(
                                                a, () -> reloadPreservingScroll(shell, sv))),
                        "ms-home-sections"));
        homeNavRows.add(
                coreIntRow(
                        shell,
                        sv,
                        "ms-card-subtitle",
                        MobileIcons.IC_SUBTITLE,
                        TINT_SLATE,
                        "海报下方信息",
                        Prefs.MOBILE_CARD_SUBTITLE,
                        new String[] {"片名与角标", "仅更新角标", "仅片名"},
                        new String[] {"全部", "仅角标", "纯片名"},
                        new int[] {0, 1, 2},
                        0,
                        false));
        addSection(a, body, "首页与导航", "长按灵动丸可弧形展开快切卡片，长按底部设置也可随时切换风格。", homeNavRows);
    }

    // =========================================================================
    // SUB 1: 片源与直播 (Cluster 2 — 内容与观影)
    // =========================================================================
    private static void renderSubSourcesAndLive(
            MobileRootShell shell,
            LinearLayout body,
            final ScrollView sv,
            String activeHighlightKey) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);

        // Section ①: 订阅与默认片源 (with 1-tap gateway into standalone 3D Wallet Hub)
        int activeDepots =
                (a.config != null && a.config.depots != null) ? a.config.depots.length() : 0;
        int removedDepots = a.config != null ? SourcePicker.countRemovedDepots(a, a.config) : 0;
        boolean hasMultiDepots = activeDepots > 1 || (activeDepots > 0 && removedDepots > 0);
        int activeSites = (a.config != null && a.config.sites != null) ? a.config.sites.size() : 0;
        int removedSites = a.config != null ? SourcePicker.countRemovedSites(a, a.config) : 0;
        String routesSummary =
                a.config == null
                        ? "未导入"
                        : (removedSites > 0
                                ? (activeSites + " 条 · 已删 " + removedSites)
                                : (activeSites + " 条线路"));
        String depotsSummary =
                hasMultiDepots
                        ? (removedDepots > 0
                                ? (activeDepots + " 子仓 · 已删 " + removedDepots)
                                : (activeDepots + " 个子仓"))
                        : "历史订阅";
        String lastAuto = a.prefs.getString(Prefs.SUBSCRIPTION_LAST_AUTO_STATUS, "").trim();
        String epg = a.prefs.getString(Prefs.LIVE_EPG_URL, "").trim();

        // Section ①: 片源与订阅（单入口集中管理，不再重复设置首页的 3D 卡包卡片）
        List<View> cfgRows = new ArrayList<>();
        cfgRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_LINK,
                                TINT_TEAL,
                                "导入订阅或片源",
                                a.configOrigin.isEmpty() ? "网址 / 扫码 / 文件" : "已导入 · 更换",
                                () -> UiWidgets.showMobileImportDialog(a)),
                        "ms-url-import"));
        cfgRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_SWITCH_SOURCE,
                                TINT_GREEN,
                                "默认首页片源",
                                shell.activeSite == null ? "未选择" : shell.activeSite.name,
                                shell::showQuickSourceAndModeSheet),
                        "ms-switch-site"));
        cfgRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_SLIDERS,
                                TINT_VIOLET,
                                "片源与线路管理",
                                routesSummary,
                                () -> SourcePicker.showMobileFullSourceSheet(a, "全部")),
                        "ms-manage-sources"));
        cfgRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_FOLDER,
                                TINT_AMBER,
                                "订阅源与多仓管理",
                                depotsSummary,
                                () ->
                                        SourcePicker.showMobileDepotCardsSheet(
                                                a, hasMultiDepots ? 0 : 1)),
                        "ms-saved-configs"));
        cfgRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_ENGINE,
                                TINT_GREEN,
                                "模块管理",
                                MobileModuleManagerSheet.statusSummary(a),
                                () -> MobileModuleManagerSheet.show(a, a::refresh)),
                        "ms-module-manager"));
        cfgRows.add(
                coreToggleRow(
                        a,
                        "ms-sub-auto",
                        MobileIcons.IC_TIMER,
                        TINT_VIOLET,
                        "每日自动更新订阅",
                        Prefs.SUBSCRIPTION_AUTO_UPDATE,
                        true,
                        null));
        cfgRows.add(
                tagged(
                        MobileSectionGroup.actionRow(
                                a,
                                MobileIcons.IC_REFRESH,
                                TINT_BLUE,
                                "立即刷新订阅源",
                                lastAuto.isEmpty() ? "立即拉取" : trimCompact(lastAuto, 12),
                                p.accent,
                                () -> {
                                    a.toast("正在后台刷新订阅源…");
                                    SourceController.runDailyAutoUpdateIfNeeded(a, true);
                                }),
                        "ms-sub-refresh-now"));
        addSection(a, body, "片源与订阅", null, cfgRows);

        // Section ②: 聚合搜索与盘搜
        List<View> searchRows = new ArrayList<>();
        if (!a.privateMode) {
            int panConfiguredCount = PanSearchHub.totalConfiguredCount(a);
            searchRows.add(
                    tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_NETDISK,
                                    TINT_BLUE,
                                    "盘搜与 PanSou 接口配置",
                                    panConfiguredCount > 0
                                            ? ("自配 " + panConfiguredCount + " 个 + 订阅自动提取")
                                            : "自配 PanSou / 自定义接口 / 订阅提取",
                                    () ->
                                            PanSearchHub.showConfigDialog(
                                                    a, () -> reloadPreservingScroll(shell, sv))),
                            "ms-pan-search-hub"));
        }
        int searchGroupCount = MobileSearchPage.activeSearchGroupCount(a);
        searchRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_FOLDER,
                                TINT_AMBER,
                                "搜索片源分组",
                                searchGroupCount > 0 ? (searchGroupCount + " 个分组") : "自定义",
                                () ->
                                        MobileSearchPage.showSearchGroupManagerSheet(
                                                a, () -> reloadPreservingScroll(shell, sv))),
                        "ms-search-groups"));
        searchRows.add(
                mobileToggleRow(
                        a,
                        "ms-search-sidebar",
                        MobileIcons.IC_SEARCH,
                        TINT_TEAL,
                        "搜索页左侧片源筛选栏",
                        Prefs.SEARCH_PLATFORM_SIDEBAR,
                        true,
                        null));
        searchRows.add(
                coreIntRow(
                        shell,
                        sv,
                        "ms-search-threads",
                        MobileIcons.IC_SPEED,
                        TINT_CORAL,
                        "聚合搜索并发片源数",
                        Prefs.SEARCH_THREADS,
                        new String[] {"4 个片源 · 省电", "6 个片源 · 均衡", "10 个片源 · 极速（推荐）", "14 个片源 · 满速"},
                        new String[] {"4 个", "6 个", "10 个", "14 个"},
                        new int[] {4, 6, 10, 14},
                        10,
                        false));
        addSection(a, body, "聚合搜索与盘搜", null, searchRows);

        // Collapsible Section ③: 高级与扩展内核 (progressive disclosure)
        boolean cspOn = a.prefs.getBoolean(Prefs.EXPERIMENTAL_CSP, true);
        boolean jsOn = a.prefs.getBoolean(Prefs.WEBVIEW_JS_FALLBACK, true);
        boolean pyOn = a.prefs.getBoolean(Prefs.NATIVE_PYTHON_ENABLED, true);
        boolean httpsOnly = a.prefs.getBoolean(Prefs.ONLY_ALLOW_HTTPS_PLUGINS, false);
        boolean nonDefault = !cspOn || !jsOn || !pyOn || httpsOnly;
        boolean expandAdv =
                shouldAutoExpandAdvanced(
                        EXPANDED_ADVANCED.contains(MobileSettingsIndex.SUB_SOURCES),
                        nonDefault,
                        activeHighlightKey,
                        "ms-ext-csp",
                        "ms-ext-js",
                        "ms-ext-py",
                        "ms-https-only");

        List<View> advRows = new ArrayList<>();
        advRows.add(
                coreToggleRow(
                        a,
                        "ms-ext-csp",
                        MobileIcons.IC_ENGINE,
                        TINT_AMBER,
                        "第三方 JAR 扩展源",
                        Prefs.EXPERIMENTAL_CSP,
                        true,
                        a::closeEngines));
        advRows.add(
                coreToggleRow(
                        a,
                        "ms-ext-js",
                        MobileIcons.IC_LINK,
                        TINT_BLUE,
                        "WebView JS 兼容兜底",
                        Prefs.WEBVIEW_JS_FALLBACK,
                        true,
                        a::closeEngines));
        advRows.add(
                coreToggleRow(
                        a,
                        "ms-ext-py",
                        MobileIcons.IC_SLIDERS,
                        TINT_GREEN,
                        "内置 Python 运行引擎",
                        Prefs.NATIVE_PYTHON_ENABLED,
                        true,
                        a::closeEngines));
        advRows.add(
                coreToggleRow(
                        a,
                        "ms-https-only",
                        MobileIcons.IC_PRIVACY,
                        TINT_ROSE,
                        "仅允许 HTTPS 插件",
                        Prefs.ONLY_ALLOW_HTTPS_PLUGINS,
                        false,
                        a::closeEngines));
        addCollapsibleAdvancedSection(
                a, body, MobileSettingsIndex.SUB_SOURCES, expandAdv, nonDefault, null, advRows);
    }

    // =========================================================================
    // SUB 8: 电视直播 (Dedicated Single-Purpose Live TV Settings Page)
    // =========================================================================
    private static void renderSubLiveTv(
            final MobileRootShell shell, LinearLayout body, final ScrollView sv) {
        final MainActivity a = shell.a;
        String epg = a.prefs.getString(Prefs.LIVE_EPG_URL, "").trim();
        String udpxy = a.prefs.getString(Prefs.LIVE_UDPXY_URL, "").trim();
        int liveStallSec =
                LiveQualityPolicy.normalizeStallSwitchSeconds(
                        a.mobilePrefs()
                                .getInt(
                                        Prefs.LIVE_STALL_SWITCH_SECONDS,
                                        LiveQualityPolicy.DEFAULT_STALL_SWITCH_SECONDS));

        List<View> liveRows = new ArrayList<>();
        liveRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_LIVE,
                                TINT_CORAL,
                                "电视直播源管理",
                                "M3U / TXT / JSON",
                                () -> SourceController.showLiveImportDialog(a)),
                        "ms-live-import"));
        liveRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_BELL,
                                TINT_BLUE,
                                "直播节目单 (EPG)",
                                epg.isEmpty() ? "跟随列表" : "已配置",
                                () -> SourceController.showEpgDialog(a)),
                        "ms-live-epg"));
        liveRows.add(
                coreToggleRow(
                        a,
                        "ms-live-hq",
                        MobileIcons.IC_SPARKLE,
                        TINT_GREEN,
                        "直播优先高画质与 IPv6",
                        Prefs.LIVE_HIGH_QUALITY,
                        true,
                        LiveController::clearCatalogCache));
        liveRows.add(
                coreToggleRow(
                        a,
                        "ms-live-merge",
                        MobileIcons.IC_SWITCH_SOURCE,
                        TINT_VIOLET,
                        "同名频道多线路合并",
                        Prefs.LIVE_MERGE_SOURCES,
                        true,
                        LiveController::clearCatalogCache));
        liveRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_TIMER,
                                TINT_AMBER,
                                "卡顿自动换源超时",
                                LiveQualityPolicy.formatStallSwitchLabel(liveStallSec),
                                () ->
                                        showLiveStallTimeoutPicker(
                                                a, () -> reloadPreservingScroll(shell, sv))),
                        "ms-live-stall-timeout"));
        addSection(a, body, "频道源与播放策略", null, liveRows);

        List<View> netRows = new ArrayList<>();
        netRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_TV_LINK,
                                TINT_TEAL,
                                "组播转单播 (udpxy)",
                                udpxy.isEmpty() ? "未配置" : "已配置",
                                () -> SourceController.showUdpxyDialog(a)),
                        "ms-live-udpxy"));
        addSection(a, body, "组播与网络代理", null, netRows);
    }

    // =========================================================================
    // SUB 3: 播放与触控手势 (Visual Engine Cards + 3-Zone Gesture Diagram + Bento Tiles)
    // =========================================================================
    private static void renderSubPlaybackAndGesture(
            MobileRootShell shell,
            LinearLayout body,
            final ScrollView sv,
            String activeHighlightKey) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);

        // Section ①: 播放内核 (2x2 Visual Engine Cards preserving exact {0, 1, 2, 3} mapping)
        final int curEngine = a.prefs.getInt(Prefs.PLAYER_ENGINE, 0);
        int[] engineIds = {0, 1, 2, 3};
        String[] engineTitles = {"Media3", "系统原生", "IJK", "MPV"};
        String[] engineTags = {"智能推荐", "轻量省电", "高兼容", "影院高画质"};
        int[] engineTints = {TINT_BLUE, TINT_SLATE, TINT_GREEN, TINT_VIOLET};

        LinearLayout engineWrap = a.vertical();
        engineWrap.setTag("ms-player-engine");
        List<View> engineCards = new ArrayList<>(4);
        for (int i = 0; i < 4; i++) {
            final int eid = engineIds[i];
            boolean active = (curEngine == eid);
            engineCards.add(
                    buildVisualTileCard(
                            a,
                            p,
                            "ms-player-engine-" + eid,
                            MobileIcons.IC_ENGINE,
                            engineTints[i],
                            engineTitles[i],
                            engineTags[i],
                            active,
                            () -> {
                                if (curEngine == eid) return;
                                a.prefs.edit().putInt(Prefs.PLAYER_ENGINE, eid).apply();
                                reloadPreservingScroll(shell, sv);
                            }));
        }
        addVisualTileGrid(a, engineWrap, "默认播放引擎", null, engineCards);
        body.addView(engineWrap, new LinearLayout.LayoutParams(-1, -2));

        List<View> coreRows = new ArrayList<>();
        coreRows.add(
                mobileToggleRow(
                        a,
                        "ms-auto-switch-kernel",
                        MobileIcons.IC_REFRESH,
                        TINT_GREEN,
                        "起播失败自动切核",
                        Prefs.AUTO_SWITCH_KERNEL,
                        true,
                        null));
        coreRows.add(
                coreIntRow(
                        shell,
                        sv,
                        "ms-decoder-mode",
                        MobileIcons.IC_SLIDERS,
                        TINT_TEAL,
                        "视频解码方式",
                        Prefs.DECODER_MODE,
                        new String[] {"自动选择（推荐）", "硬件解码优先", "软件解码优先"},
                        new String[] {"自动", "硬解优先", "软解优先"},
                        new int[] {0, 1, 2},
                        0,
                        false));
        addSection(a, body, "解码策略", null, coreRows);

        // Section ②: 交互式全屏手势图解 + 状态栏抽屉
        LinearLayout gestureDiagramCard = a.vertical();
        gestureDiagramCard.setTag("ms-zone-gestures");
        gestureDiagramCard.setPadding(a.dp(12), a.dp(12), a.dp(12), a.dp(10));
        gestureDiagramCard.setBackground(MobileTheme.cardBg(a, 16));
        GestureZoneDiagramView diagram = new GestureZoneDiagramView(a, p.accent);
        gestureDiagramCard.addView(diagram, new LinearLayout.LayoutParams(-1, a.dp(102)));
        LinearLayout diagFoot = a.row();
        diagFoot.setGravity(Gravity.CENTER_VERTICAL);
        diagFoot.setPadding(a.dp(4), a.dp(9), a.dp(4), 0);
        TextView diagTitle = a.text("全屏分区双击与长按手势", 13.5f, p.textPrimary);
        diagTitle.setTypeface(null, Typeface.BOLD);
        diagFoot.addView(diagTitle, new LinearLayout.LayoutParams(0, -2, 1f));
        TextView diagAction = a.text("自定义 ▸", 12f, p.accent);
        diagAction.setTypeface(null, Typeface.BOLD);
        diagFoot.addView(diagAction);
        gestureDiagramCard.addView(diagFoot, new LinearLayout.LayoutParams(-1, -2));
        MobileMotion.bindTactilePress(gestureDiagramCard, 0.97f);
        gestureDiagramCard.setOnClickListener(v -> editFullscreenGestures(a));
        LinearLayout.LayoutParams gdLp = new LinearLayout.LayoutParams(-1, -2);
        gdLp.bottomMargin = a.dp(12);
        body.addView(gestureDiagramCard, gdLp);

        float curBoost =
                PlayerSpeedSliderMath.clampAndQuantize(
                        a.mobilePrefs()
                                .getFloat(
                                        Prefs.LONG_PRESS_SPEED,
                                        PlayerSpeedSliderMath.DEFAULT_LONG_PRESS_BOOST_SPEED));
        int hudMask = a.mobilePrefs().getInt(Prefs.PLAYER_CORNER_HUD, 7);
        int hudAnchor =
                MobilePlayerOverlay.clampAnchor(
                        a.mobilePrefs().getInt(Prefs.PLAYER_CORNER_HUD_ANCHOR, 0));
        int hudOffX =
                MobilePlayerOverlay.clampOffsetXDp(
                        a.mobilePrefs().getInt(Prefs.PLAYER_CORNER_HUD_OFFSET_X, 0));
        int hudOffY =
                MobilePlayerOverlay.clampOffsetYDp(
                        a.mobilePrefs().getInt(Prefs.PLAYER_CORNER_HUD_OFFSET_Y, 0));
        boolean hudFollowHide =
                a.mobilePrefs().getBoolean(Prefs.PLAYER_CORNER_HUD_FOLLOW_CONTROLS, false);
        String hudSummary = describeHudMaskCompact(hudMask);
        if ((hudMask & MobilePlayerOverlay.REAL_CORNER_HUD_MASK) != 0 && hudFollowHide) {
            hudSummary = hudSummary + " · 仅随HUD";
        }
        if (MobilePlayerOverlay.hasCustomCornerHudPosition(hudAnchor, hudOffX, hudOffY)) {
            hudSummary =
                    hudSummary
                            + " · "
                            + MobilePlayerOverlay.describeCornerPosition(
                                    hudAnchor, hudOffX, hudOffY);
        }
        String wmSummary =
                MobilePlayerOverlay.describeWatermarkSummary(
                        a.mobilePrefs()
                                .getInt(
                                        Prefs.PLAYER_ARTISTIC_WATERMARK_MODE,
                                        MobilePlayerOverlay.WATERMARK_MODE_ALWAYS),
                        a.mobilePrefs()
                                .getInt(
                                        Prefs.PLAYER_ARTISTIC_WATERMARK_POS,
                                        MobilePlayerOverlay.WATERMARK_POS_TOP_LEFT),
                        a.mobilePrefs()
                                .getInt(
                                        Prefs.PLAYER_ARTISTIC_WATERMARK_SCALE,
                                        MobilePlayerOverlay.WATERMARK_SCALE_DEFAULT));

        List<View> hudGestureRows = new ArrayList<>();
        hudGestureRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_SPEED,
                                TINT_BLUE,
                                "长按加速倍速",
                                PlayerSpeedSliderMath.formatSpeed(curBoost),
                                () ->
                                        showSpeedSliderSheet(
                                                a,
                                                "长按加速倍速",
                                                "全屏长按初始倍速（左右滑可 0.5×–5.0× 调速）",
                                                curBoost,
                                                PlayerSpeedSliderMath
                                                        .DEFAULT_LONG_PRESS_BOOST_SPEED,
                                                nextSpeed -> {
                                                    a.mobilePrefs()
                                                            .edit()
                                                            .putFloat(
                                                                    Prefs.LONG_PRESS_SPEED,
                                                                    nextSpeed)
                                                            .apply();
                                                    reloadPreservingScroll(shell, sv);
                                                })),
                        "ms-long-speed"));
        hudGestureRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_BATTERY,
                                TINT_GREEN,
                                "状态栏与角落位置",
                                hudSummary,
                                () -> showCornerHudConfigSheet(shell, sv)),
                        "ms-corner-hud"));
        hudGestureRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_SPARKLE,
                                TINT_VIOLET,
                                "透明艺术字水印",
                                wmSummary,
                                () -> showArtisticWatermarkConfigSheet(shell, sv)),
                        "ms-artistic-watermark"));
        int curMiniTitleScale =
                MobileDetailScreen.clampMiniTitleScale(
                        a.mobilePrefs()
                                .getInt(
                                        Prefs.MINI_PLAYER_ARTISTIC_TITLE_SCALE,
                                        MobileDetailScreen.MINI_TITLE_SCALE_DEFAULT));
        hudGestureRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_ASPECT,
                                TINT_TEAL,
                                "小窗播放页艺术字大小",
                                MobileDetailScreen.describeMiniTitleScale(curMiniTitleScale),
                                () ->
                                        MobileDetailScreen.showMiniTitleSizeSheet(
                                                a, () -> reloadPreservingScroll(shell, sv))),
                        "ms-mini-title-size"));
        hudGestureRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_SORT,
                                TINT_SLATE,
                                "自定义 HUD 按钮",
                                MobilePlayerHudButtons.summary(
                                        a.mobilePrefs().getString(Prefs.MOBILE_HUD_BUTTONS, ""),
                                        a.mobilePrefs()
                                                .getString(
                                                        Prefs.PLAYER_BUTTON_ORDER,
                                                        Prefs.DEFAULT_PLAYER_BUTTON_ORDER),
                                        a.mobilePrefs()
                                                .getInt(
                                                        Prefs.MOBILE_HUD_TOGGLES,
                                                        MobilePlayerHudButtons.TOGGLE_ALL)),
                                () -> showPlayerButtonOrderDialog(shell, sv)),
                        "ms-btn-order"));
        hudGestureRows.add(
                mobileToggleRow(
                        a,
                        "ms-pip-bg",
                        MobileIcons.IC_PIP,
                        TINT_GREEN,
                        "返回桌面自动画中画",
                        Prefs.AUTO_PIP,
                        true,
                        () -> a.syncAutoPip()));
        addSection(a, body, "手势与 HUD 面板", null, hudGestureRows);

        // Section ③: 起播与连播规则
        List<View> startRows = new ArrayList<>();
        startRows.add(
                mobileIntRow(
                        shell,
                        sv,
                        "ms-detail-tap",
                        MobileIcons.IC_PLAY,
                        TINT_BLUE,
                        "点选剧集起播方式",
                        Prefs.DETAIL_TAP_MODE,
                        new String[] {"顶部内嵌小窗（推荐）", "直接横屏全屏", "仅选中剧集"},
                        new String[] {"内嵌小窗", "直接全屏", "仅选中"},
                        new int[] {0, 1, 2},
                        0,
                        false));
        startRows.add(
                coreToggleRow(
                        a,
                        "ms-auto-next",
                        MobileIcons.IC_NEXT_EP,
                        TINT_GREEN,
                        "播完自动连播",
                        Prefs.AUTO_NEXT,
                        true,
                        () -> {
                            if (a.prefs.getBoolean(Prefs.AUTO_NEXT, true)
                                    && a.prefs.getInt(Prefs.REPEAT_MODE, 0) == 1) {
                                a.prefs.edit().putInt(Prefs.REPEAT_MODE, 0).apply();
                                if (a.player != null) {
                                    try {
                                        a.player.setRepeatOne(false);
                                    } catch (Throwable ignored) {
                                    }
                                }
                                a.toast("已开启自动连播，已自动关闭单集循环");
                            }
                        }));
        startRows.add(
                mobileToggleRow(
                        a,
                        "ms-skip-intro",
                        MobileIcons.IC_SKIP,
                        TINT_BLUE,
                        "自动跳过片头",
                        Prefs.THEINTRODB_AUTO_SKIP,
                        true,
                        null));
        startRows.add(
                mobileToggleRow(
                        a,
                        "ms-history-cross-source",
                        MobileIcons.IC_HISTORY,
                        TINT_TEAL,
                        "跨源进度自动合并",
                        Prefs.HISTORY_CROSS_SOURCE_MERGE,
                        true,
                        () -> WatchHistory.bumpRevision()));
        addSection(a, body, "起播与连播", "开启跨源合并后，同部影片在不同站点的进度会自动打通续播。", startRows);

        // Section ④: 进阶画质与调校抽屉 (Visual 2x2 Bento + Drawers)
        float curSpeed = a.prefs.getFloat(Prefs.PLAY_SPEED, 1.0f);
        boolean nonDefaultAv =
                Math.abs(curSpeed - 1.0f) >= 0.05f
                        || a.prefs.getInt(Prefs.ASPECT, 0) != 0
                        || !a.prefs.getBoolean(Prefs.HDR_TONE_MAPPING, true)
                        || a.prefs.getBoolean(Prefs.ANIME4K_ENABLED, false)
                        || a.mobilePrefs().getInt(Prefs.MOTION_INTERPOLATION_MODE, 0) != 0
                        || a.prefs.getBoolean(Prefs.LETTERBOX_BLUR, false)
                        || a.prefs.getInt(Prefs.LOUDNESS_BOOST, 0) != 0
                        || a.prefs.getInt(Prefs.PICTURE_EFFECT, 0) != 0
                        || a.prefs.getInt(Prefs.AUDIO_EFFECT, 0) != 0
                        || a.prefs.getInt(Prefs.BUFFER_SECONDS, 30) != 30;
        int sIntro = Prefs.clampSkipSeconds(a.prefs.getInt(Prefs.SKIP_INTRO, 0));
        int sOutro = Prefs.clampSkipSeconds(a.prefs.getInt(Prefs.SKIP_OUTRO, 0));
        boolean reconciledSlimOn =
                com.pilipala.marcomovie.hud.PlayerHudPrefs.isUnifiedSlimProgressEnabled(
                        a, a.mobilePrefs());
        boolean nonDefaultExtra =
                a.mobilePrefs().getInt(Prefs.EPISODE_CLEAN_MODE, 0) != 0
                        || a.prefs.getInt(Prefs.REPEAT_MODE, 0) != 0
                        || sIntro != 0
                        || sOutro != 0
                        || a.mobilePrefs().getBoolean(Prefs.BACKGROUND_PLAY, false)
                        || a.mobilePrefs().getBoolean(Prefs.SWIPE_SWAP_LR, false)
                        || a.mobilePrefs().getBoolean(Prefs.REMEMBER_SOURCE_BRIGHTNESS, false)
                        || a.mobilePrefs().getInt(Prefs.VERTICAL_SWIPE_EPISODE, 1) != 1
                        || !reconciledSlimOn
                        || !a.mobilePrefs().getBoolean(Prefs.FOLDABLE_TABLETOP_SPLIT_HUD, true);

        int interpMode =
                Prefs.clampMotionInterpolationMode(
                        a.mobilePrefs().getInt(Prefs.MOTION_INTERPOLATION_MODE, 0));
        boolean adStripOn = a.prefs.getBoolean(Prefs.HLS_AD_STRIP, false);
        List<View> tuneTiles = new ArrayList<>(4);
        tuneTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-motion-interp",
                        MobileIcons.IC_SPEED,
                        TINT_GREEN,
                        "60 帧视频插帧",
                        Prefs.motionInterpolationShortLabel(interpMode),
                        interpMode > 0,
                        () ->
                                MobileBottomSheet.showPicker(
                                        a,
                                        "视频插帧 (60帧流畅)",
                                        null,
                                        new String[] {"关闭（原生帧率）", "标准 60 帧（推荐）", "丝滑 60 帧"},
                                        interpMode,
                                        idx -> {
                                            a.mobilePrefs()
                                                    .edit()
                                                    .putInt(Prefs.MOTION_INTERPOLATION_MODE, idx)
                                                    .apply();
                                            reloadPreservingScroll(shell, sv);
                                        })));
        tuneTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-av-drawer",
                        MobileIcons.IC_SPARKLE,
                        TINT_AMBER,
                        "音画增强与缓冲",
                        nonDefaultAv ? "已自定义" : formatSpeed(curSpeed) + " · 默认",
                        nonDefaultAv,
                        () -> showPlaybackAvSheet(shell, sv, null)));
        tuneTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-extra-drawer",
                        MobileIcons.IC_GESTURE,
                        TINT_VIOLET,
                        "集名、后台与折叠屏",
                        nonDefaultExtra ? "已自定义" : "抽屉展开",
                        nonDefaultExtra,
                        () -> showPlaybackExtraSheet(shell, sv, null)));
        tuneTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-hls-ad",
                        MobileIcons.IC_FILTER,
                        TINT_CORAL,
                        "自动跳过贴片广告",
                        adStripOn ? "已开启" : "已关闭",
                        adStripOn,
                        () -> {
                            boolean next = !adStripOn;
                            a.prefs.edit().putBoolean(Prefs.HLS_AD_STRIP, next).apply();
                            MediaDiskCache.hlsAdStripEnabled = next;
                            reloadPreservingScroll(shell, sv);
                        }));
        addVisualTileGrid(a, body, "画质增强与调校抽屉", null, tuneTiles);

        // Collapsible Section ⑤: 高级内核调试 (progressive disclosure)
        boolean tunneled = a.prefs.getBoolean(Prefs.TUNNELED_PLAYBACK, false);
        boolean swAudio = a.prefs.getBoolean(Prefs.SOFTWARE_AUDIO, false);
        boolean preferAac = a.prefs.getBoolean(Prefs.PREFER_AAC, false);
        int videoOut = a.prefs.getInt(Prefs.VIDEO_OUTPUT, 0);
        boolean hlsProxy = a.prefs.getBoolean(Prefs.HLS_PROXY_ENABLED, true);
        boolean nonDefault = tunneled || swAudio || preferAac || videoOut != 0 || !hlsProxy;
        boolean expandAdv =
                shouldAutoExpandAdvanced(
                        EXPANDED_ADVANCED.contains(MobileSettingsIndex.SUB_PLAYBACK),
                        nonDefault,
                        activeHighlightKey,
                        "ms-tunneled",
                        "ms-sw-audio",
                        "ms-prefer-aac",
                        "ms-video-output",
                        "ms-hls-proxy");

        List<View> advRows = new ArrayList<>();
        advRows.add(
                coreToggleRow(
                        a,
                        "ms-tunneled",
                        MobileIcons.IC_LIVE,
                        TINT_VIOLET,
                        "4K HDR 硬件直通",
                        Prefs.TUNNELED_PLAYBACK,
                        false,
                        null));
        advRows.add(
                coreToggleRow(
                        a,
                        "ms-sw-audio",
                        MobileIcons.IC_AUDIO_TRACK,
                        TINT_SLATE,
                        "兼容音频软解码",
                        Prefs.SOFTWARE_AUDIO,
                        false,
                        null));
        advRows.add(
                coreToggleRow(
                        a,
                        "ms-prefer-aac",
                        MobileIcons.IC_VOLUME,
                        TINT_SLATE,
                        "优先选择 AAC 音轨",
                        Prefs.PREFER_AAC,
                        false,
                        null));
        advRows.add(
                coreIntRow(
                        shell,
                        sv,
                        "ms-video-output",
                        MobileIcons.IC_FULLSCREEN,
                        TINT_BLUE,
                        "画面渲染输出模式",
                        Prefs.VIDEO_OUTPUT,
                        new String[] {"画质保真优先", "兼容调色模式"},
                        new String[] {"画质保真", "兼容调色"},
                        new int[] {0, 1},
                        0,
                        false));
        advRows.add(
                coreToggleRow(
                        a,
                        "ms-hls-proxy",
                        MobileIcons.IC_LINK,
                        TINT_TEAL,
                        "防盗链视频流修复",
                        Prefs.HLS_PROXY_ENABLED,
                        true,
                        null));
        addCollapsibleAdvancedSection(
                a,
                body,
                MobileSettingsIndex.SUB_PLAYBACK,
                MobileIcons.IC_ENGINE,
                TINT_SLATE,
                "高级内核调试",
                expandAdv,
                nonDefault,
                null,
                advRows);

        if (activeHighlightKey != null && !activeHighlightKey.isEmpty()) {
            if ("ms-play-speed".equals(activeHighlightKey)
                    || "ms-aspect".equals(activeHighlightKey)
                    || "ms-hdr-tone".equals(activeHighlightKey)
                    || "ms-anime4k".equals(activeHighlightKey)
                    || "ms-letterbox".equals(activeHighlightKey)
                    || "ms-loudness".equals(activeHighlightKey)
                    || "ms-picture-effect".equals(activeHighlightKey)
                    || "ms-audio-effect".equals(activeHighlightKey)
                    || "ms-buffer-sec".equals(activeHighlightKey)) {
                final String targetKey = activeHighlightKey;
                body.post(() -> showPlaybackAvSheet(shell, sv, targetKey));
            } else if ("ms-ep-clean".equals(activeHighlightKey)
                    || "ms-repeat-mode".equals(activeHighlightKey)
                    || "ms-manual-skip".equals(activeHighlightKey)
                    || "ms-bg-audio".equals(activeHighlightKey)
                    || "ms-swipe-swap".equals(activeHighlightKey)
                    || "ms-src-bright".equals(activeHighlightKey)
                    || "ms-vert-ep".equals(activeHighlightKey)
                    || "ms-mini-bar".equals(activeHighlightKey)
                    || "ms-foldable-split".equals(activeHighlightKey)) {
                final String targetKey = activeHighlightKey;
                body.post(() -> showPlaybackExtraSheet(shell, sv, targetKey));
            }
        }
    }

    private static void showPlaybackAvSheet(
            final MobileRootShell shell, final ScrollView sv, final String highlightKey) {
        final MainActivity a = shell.a;
        final LinearLayout container = a.vertical();
        final Runnable[] rebuild = new Runnable[1];
        rebuild[0] =
                () -> {
                    container.removeAllViews();
                    float curSpeed =
                            PlayerSpeedSliderMath.clampAndQuantize(
                                    a.prefs.getFloat(
                                            Prefs.PLAY_SPEED, PlayerSpeedSliderMath.DEFAULT_SPEED));
                    List<View> avRows = new ArrayList<>();
                    avRows.add(
                            tagged(
                                    MobileSectionGroup.navRow(
                                            a,
                                            MobileIcons.IC_SPEED,
                                            TINT_TEAL,
                                            "默认播放倍速",
                                            formatSpeed(curSpeed),
                                            () ->
                                                    showSpeedSliderSheet(
                                                            a,
                                                            "默认播放倍速",
                                                            "滑动连续调节新起播影片默认倍速（0.5×–5.0×，步进 0.05×）",
                                                            curSpeed,
                                                            PlayerSpeedSliderMath.DEFAULT_SPEED,
                                                            nextSpeed -> {
                                                                a.prefs
                                                                        .edit()
                                                                        .putFloat(
                                                                                Prefs.PLAY_SPEED,
                                                                                nextSpeed)
                                                                        .apply();
                                                                if (rebuild[0] != null) {
                                                                    rebuild[0].run();
                                                                }
                                                                reloadPreservingScroll(shell, sv);
                                                            })),
                                    "ms-play-speed"));
                    avRows.add(
                            coreIntRow(
                                    shell,
                                    sv,
                                    "ms-aspect",
                                    MobileIcons.IC_ASPECT,
                                    TINT_BLUE,
                                    "默认画面比例",
                                    Prefs.ASPECT,
                                    new String[] {"自适应", "拉伸铺满", "16:9 宽屏", "4:3 经典", "裁切填充"},
                                    new String[] {"自适应", "铺满", "16:9", "4:3", "裁切"},
                                    new int[] {0, 1, 2, 3, 4},
                                    0,
                                    false));
                    avRows.add(
                            coreToggleRow(
                                    a,
                                    "ms-hdr-tone",
                                    MobileIcons.IC_SUN,
                                    TINT_AMBER,
                                    "HDR 亮暗自适应 (MPV)",
                                    Prefs.HDR_TONE_MAPPING,
                                    true,
                                    () -> reloadPreservingScroll(shell, sv)));
                    avRows.add(
                            coreToggleRow(
                                    a,
                                    "ms-anime4k",
                                    MobileIcons.IC_SPARKLE,
                                    TINT_VIOLET,
                                    "动漫超分增强 (Anime4K)",
                                    Prefs.ANIME4K_ENABLED,
                                    false,
                                    () -> reloadPreservingScroll(shell, sv)));
                    avRows.add(
                            mobileToggleRow(
                                    a,
                                    "ms-letterbox",
                                    MobileIcons.IC_PALETTE,
                                    TINT_CORAL,
                                    "上下黑边柔光填充",
                                    Prefs.LETTERBOX_BLUR,
                                    false,
                                    () -> reloadPreservingScroll(shell, sv)));
                    avRows.add(
                            coreIntRow(
                                    shell,
                                    sv,
                                    "ms-loudness",
                                    MobileIcons.IC_VOLUME,
                                    TINT_ROSE,
                                    "音量响度增益",
                                    Prefs.LOUDNESS_BOOST,
                                    new String[] {"关闭", "+3 dB", "+6 dB", "+10 dB", "+15 dB"},
                                    new String[] {"关闭", "+3 dB", "+6 dB", "+10 dB", "+15 dB"},
                                    new int[] {0, 3, 6, 10, 15},
                                    0,
                                    false));
                    avRows.add(
                            coreIntRow(
                                    shell,
                                    sv,
                                    "ms-picture-effect",
                                    MobileIcons.IC_BRIGHTNESS,
                                    TINT_AMBER,
                                    "画面色彩风格",
                                    Prefs.PICTURE_EFFECT,
                                    new String[] {"原始色彩", "明亮鲜活", "影院质感", "柔和护眼"},
                                    new String[] {"原始", "明亮", "影院", "柔和"},
                                    new int[] {0, 1, 2, 3},
                                    0,
                                    false));
                    avRows.add(
                            coreIntRow(
                                    shell,
                                    sv,
                                    "ms-audio-effect",
                                    MobileIcons.IC_AUDIO_TRACK,
                                    TINT_GREEN,
                                    "音频均衡音效",
                                    Prefs.AUDIO_EFFECT,
                                    new String[] {"原声输出", "影院环绕", "人声清晰", "柔和低音"},
                                    new String[] {"原声", "影院", "人声清晰", "柔和低音"},
                                    new int[] {0, 1, 2, 3},
                                    0,
                                    false));
                    avRows.add(
                            coreIntRow(
                                    shell,
                                    sv,
                                    "ms-buffer-sec",
                                    MobileIcons.IC_TIMER,
                                    TINT_SLATE,
                                    "网络预缓冲时长",
                                    Prefs.BUFFER_SECONDS,
                                    new String[] {"15 秒 · 省内存", "30 秒 · 推荐", "50 秒 · 防卡顿"},
                                    new String[] {"15 秒", "30 秒", "50 秒"},
                                    new int[] {15, 30, 50},
                                    30,
                                    false));
                    container.addView(
                            MobileSectionGroup.create(a, null, null, avRows),
                            new LinearLayout.LayoutParams(-1, -2));
                };
        rebuild[0].run();
        activeSubSheetRefresher = rebuild[0];
        MobileBottomSheet.SheetHandle handle =
                MobileBottomSheet.showHandle(
                        a, "音画增强与缓冲", "按需调校画面比例、HDR、音效与缓冲", null, null, container, true);
        handle.dialog.setOnDismissListener(
                d -> {
                    if (activeSubSheetRefresher == rebuild[0]) {
                        activeSubSheetRefresher = null;
                    }
                });
        if (highlightKey != null && !highlightKey.isEmpty()) {
            container.post(
                    () -> {
                        View target = container.findViewWithTag(highlightKey);
                        if (target != null) flashSettingRow(a, target);
                    });
        }
    }

    private static void showPlaybackExtraSheet(
            final MobileRootShell shell, final ScrollView sv, final String highlightKey) {
        final MainActivity a = shell.a;
        final LinearLayout container = a.vertical();
        final Runnable[] rebuild = new Runnable[1];
        rebuild[0] =
                () -> {
                    container.removeAllViews();
                    int sIntro = Prefs.clampSkipSeconds(a.prefs.getInt(Prefs.SKIP_INTRO, 0));
                    int sOutro = Prefs.clampSkipSeconds(a.prefs.getInt(Prefs.SKIP_OUTRO, 0));
                    String skipVal =
                            (sIntro == 0 && sOutro == 0) ? "未设置" : (sIntro + "s / " + sOutro + "s");
                    boolean reconciledSlimOn =
                            com.pilipala.marcomovie.hud.PlayerHudPrefs.isUnifiedSlimProgressEnabled(
                                    a, a.mobilePrefs());
                    List<View> extraRows = new ArrayList<>();
                    boolean aiUnlockedForEp = AiBetaGate.isUnlocked(a);
                    extraRows.add(
                            mobileIntRow(
                                    shell,
                                    sv,
                                    "ms-ep-clean",
                                    MobileIcons.IC_SPARKLE,
                                    TINT_VIOLET,
                                    "自动整理清晰集名",
                                    Prefs.EPISODE_CLEAN_MODE,
                                    aiUnlockedForEp
                                            ? new String[] {"本地智能净化（毫秒级）", "关闭（显示原名）", "AI 深度净化"}
                                            : new String[] {"本地智能净化（毫秒级）", "关闭（显示原名）"},
                                    aiUnlockedForEp
                                            ? new String[] {"本地净化", "关闭", "AI 净化"}
                                            : new String[] {"本地净化", "关闭"},
                                    aiUnlockedForEp ? new int[] {0, 1, 2} : new int[] {0, 1},
                                    0,
                                    false));
                    extraRows.add(
                            coreIntRow(
                                    shell,
                                    sv,
                                    "ms-repeat-mode",
                                    MobileIcons.IC_REPEAT,
                                    TINT_AMBER,
                                    "循环播放模式",
                                    Prefs.REPEAT_MODE,
                                    new String[] {"关闭循环", "单集循环", "列表循环"},
                                    new String[] {"关闭", "单集循环", "列表循环"},
                                    new int[] {0, 1, 2},
                                    0,
                                    false));
                    extraRows.add(
                            tagged(
                                    MobileSectionGroup.navRow(
                                            a,
                                            MobileIcons.IC_TIMER,
                                            TINT_AMBER,
                                            "跳过片头 / 片尾秒数",
                                            skipVal,
                                            () ->
                                                    MobileBottomSheet.showPicker(
                                                            a,
                                                            "片头 / 片尾跳过设置",
                                                            "当前全局片头 "
                                                                    + sIntro
                                                                    + " 秒 · 片尾 "
                                                                    + sOutro
                                                                    + " 秒",
                                                            new String[] {
                                                                "调节全局跳过片头秒数",
                                                                "调节全局跳过片尾秒数",
                                                                "单部影片独立记录 ("
                                                                        + PlaybackControls
                                                                                .countVideoSkipRecords(
                                                                                        a)
                                                                        + ")",
                                                                "清零全局片头片尾"
                                                            },
                                                            0,
                                                            idx -> {
                                                                if (idx == 0) {
                                                                    PlaybackControls
                                                                            .showSkipAdjuster(
                                                                                    a,
                                                                                    true,
                                                                                    0,
                                                                                    0,
                                                                                    () -> {
                                                                                        if (rebuild[
                                                                                                        0]
                                                                                                != null) {
                                                                                            rebuild[
                                                                                                    0]
                                                                                                    .run();
                                                                                        }
                                                                                        reloadPreservingScroll(
                                                                                                shell,
                                                                                                sv);
                                                                                    });
                                                                } else if (idx == 1) {
                                                                    PlaybackControls
                                                                            .showSkipAdjuster(
                                                                                    a,
                                                                                    false,
                                                                                    0,
                                                                                    0,
                                                                                    () -> {
                                                                                        if (rebuild[
                                                                                                        0]
                                                                                                != null) {
                                                                                            rebuild[
                                                                                                    0]
                                                                                                    .run();
                                                                                        }
                                                                                        reloadPreservingScroll(
                                                                                                shell,
                                                                                                sv);
                                                                                    });
                                                                } else if (idx == 2) {
                                                                    PlaybackControls
                                                                            .showVideoSkipRecordsDialog(
                                                                                    a,
                                                                                    () -> {
                                                                                        if (rebuild[
                                                                                                        0]
                                                                                                != null) {
                                                                                            rebuild[
                                                                                                    0]
                                                                                                    .run();
                                                                                        }
                                                                                        reloadPreservingScroll(
                                                                                                shell,
                                                                                                sv);
                                                                                    });
                                                                } else {
                                                                    a.prefs
                                                                            .edit()
                                                                            .putInt(
                                                                                    Prefs
                                                                                            .SKIP_INTRO,
                                                                                    0)
                                                                            .putInt(
                                                                                    Prefs
                                                                                            .SKIP_OUTRO,
                                                                                    0)
                                                                            .apply();
                                                                    if (rebuild[0] != null) {
                                                                        rebuild[0].run();
                                                                    }
                                                                    reloadPreservingScroll(
                                                                            shell, sv);
                                                                }
                                                            })),
                                    "ms-manual-skip"));
                    extraRows.add(
                            mobileToggleRow(
                                    a,
                                    "ms-bg-audio",
                                    MobileIcons.IC_AUDIO_TRACK,
                                    TINT_VIOLET,
                                    "后台与锁屏继续听剧",
                                    Prefs.BACKGROUND_PLAY,
                                    false,
                                    () -> reloadPreservingScroll(shell, sv)));
                    extraRows.add(
                            mobileToggleRow(
                                    a,
                                    "ms-swipe-swap",
                                    MobileIcons.IC_GESTURE,
                                    TINT_CORAL,
                                    "互换左右滑动手势",
                                    Prefs.SWIPE_SWAP_LR,
                                    false,
                                    () -> reloadPreservingScroll(shell, sv)));
                    extraRows.add(
                            mobileToggleRow(
                                    a,
                                    "ms-src-bright",
                                    MobileIcons.IC_BRIGHTNESS,
                                    TINT_AMBER,
                                    "按片源记忆亮度",
                                    Prefs.REMEMBER_SOURCE_BRIGHTNESS,
                                    false,
                                    () -> reloadPreservingScroll(shell, sv)));
                    extraRows.add(
                            mobileIntRow(
                                    shell,
                                    sv,
                                    "ms-vert-ep",
                                    MobileIcons.IC_GESTURE,
                                    TINT_VIOLET,
                                    "上下滑动切换上下集",
                                    Prefs.VERTICAL_SWIPE_EPISODE,
                                    new String[] {"关闭上下滑换集", "双指上下滑（防误触）", "中区单指上下滑"},
                                    new String[] {"关闭", "双指", "单指"},
                                    new int[] {0, 1, 2},
                                    1,
                                    false));
                    extraRows.add(
                            mobileToggleRow(
                                    a,
                                    "ms-mini-bar",
                                    MobileIcons.IC_SLIDERS,
                                    TINT_TEAL,
                                    "隐藏按钮时保留进度线",
                                    Prefs.MINI_PROGRESS_BAR,
                                    reconciledSlimOn,
                                    () -> {
                                        boolean on =
                                                a.mobilePrefs()
                                                        .getBoolean(Prefs.MINI_PROGRESS_BAR, true);
                                        com.pilipala.marcomovie.hud.PlayerHudPrefs
                                                .setUnifiedSlimProgressEnabled(
                                                        a, a.mobilePrefs(), on);
                                        if (a.mobilePlayerOverlay != null) {
                                            a.mobilePlayerOverlay.syncControlsVisibility();
                                        }
                                        if (a.playerChrome != null) {
                                            a.playerChrome.update();
                                        }
                                        reloadPreservingScroll(shell, sv);
                                    }));
                    extraRows.add(
                            mobileToggleRow(
                                    a,
                                    "ms-foldable-split",
                                    MobileIcons.IC_ASPECT,
                                    TINT_VIOLET,
                                    "折叠屏半折分屏",
                                    Prefs.FOLDABLE_TABLETOP_SPLIT_HUD,
                                    true,
                                    () -> {
                                        if (a.foldableTabletop != null) {
                                            a.foldableTabletop.onPreferenceChanged();
                                        }
                                        reloadPreservingScroll(shell, sv);
                                    }));
                    container.addView(
                            MobileSectionGroup.create(a, null, null, extraRows),
                            new LinearLayout.LayoutParams(-1, -2));
                };
        rebuild[0].run();
        activeSubSheetRefresher = rebuild[0];
        MobileBottomSheet.SheetHandle handle =
                MobileBottomSheet.showHandle(
                        a, "手势、集名整理与后台", "手势偏好、连播规则与折叠屏体验", null, null, container, true);
        handle.dialog.setOnDismissListener(
                d -> {
                    if (activeSubSheetRefresher == rebuild[0]) {
                        activeSubSheetRefresher = null;
                    }
                });
        if (highlightKey != null && !highlightKey.isEmpty()) {
            container.post(
                    () -> {
                        View target = container.findViewWithTag(highlightKey);
                        if (target != null) flashSettingRow(a, target);
                    });
        }
    }

    // =========================================================================
    // SUB 4: 字幕与弹幕 (16:9 Live Preview Stage + Modular 2x2 Visual Cards)
    // =========================================================================
    private static void renderSubSubtitleAndDanmaku(
            MobileRootShell shell,
            LinearLayout body,
            final ScrollView sv,
            String activeHighlightKey) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);

        int subSize = Prefs.clampSubtitleSize(a.prefs.getInt(Prefs.SUBTITLE_SIZE, 45));
        int subBot = Prefs.clampSubtitleBottom(a.prefs.getInt(Prefs.SUBTITLE_BOTTOM, 24));
        boolean danmakuOn = a.prefs.getBoolean(Prefs.DANMAKU_DEFAULT, true);
        boolean aiUnlocked = AiBetaGate.isUnlocked(a);
        boolean bilingualOn =
                aiUnlocked && a.mobilePrefs().getBoolean(Prefs.SUBTITLE_BILINGUAL, true);
        boolean hasSubKeys =
                !a.secretsPrefs().getString(Prefs.SECRET_ASSRT_TOKEN, "").trim().isEmpty()
                        || !a.secretsPrefs()
                                .getString(Prefs.SECRET_OPENSUBTITLES_KEY, "")
                                .trim()
                                .isEmpty();

        // Live 16:9 Cinema Stage Preview (tap to launch Subtitle Adjuster directly)
        SubtitleDanmakuPreviewView stagePreview =
                new SubtitleDanmakuPreviewView(
                        a, danmakuOn, subSize, subBot, bilingualOn, p.accent);
        stagePreview.setTag("settings-subtitle-live-stage");
        MobileMotion.bindTactilePress(stagePreview, 0.98f);
        stagePreview.setOnClickListener(
                v ->
                        PlaybackControls.showSubtitleAdjuster(
                                a, null, () -> reloadPreservingScroll(shell, sv)));
        LinearLayout.LayoutParams stLp = new LinearLayout.LayoutParams(-1, a.dp(136));
        stLp.bottomMargin = a.dp(14);
        body.addView(stagePreview, stLp);

        // 2x2 Visual Control Tiles
        List<OnlineSubtitleDanmakuService.DanmakuSource> dmList =
                OnlineSubtitleDanmakuService.loadDanmakuSources(a);
        List<View> tiles = new ArrayList<>(4);
        tiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-sub-adjust",
                        MobileIcons.IC_SUBTITLE,
                        TINT_VIOLET,
                        "字幕样式调校",
                        "字号 " + subSize + " · 距底 " + subBot + "dp",
                        false,
                        () ->
                                PlaybackControls.showSubtitleAdjuster(
                                        a, null, () -> reloadPreservingScroll(shell, sv))));
        tiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-danmu-panel",
                        MobileIcons.IC_SLIDERS,
                        TINT_BLUE,
                        "弹幕样式与屏蔽",
                        DanmuSettingsPanel.formatCompactStatus(
                                DanmuSettingsPanel.loadConfig(a, false)),
                        false,
                        () -> {
                            Dialog dlg = DanmuSettingsPanel.showDialog(a, false, null);
                            dlg.setOnDismissListener(
                                    d -> {
                                        if (!a.isFinishing()
                                                && (Build.VERSION.SDK_INT < 17
                                                        || !a.isDestroyed())) {
                                            reloadPreservingScroll(shell, sv);
                                        }
                                    });
                        }));
        tiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-danmaku-def",
                        MobileIcons.IC_DANMAKU,
                        TINT_GREEN,
                        "默认开启弹幕",
                        danmakuOn ? "开播自动加载" : "默认关闭",
                        danmakuOn,
                        () -> {
                            boolean next = !danmakuOn;
                            a.prefs.edit().putBoolean(Prefs.DANMAKU_DEFAULT, next).apply();
                            DanmuSettingsPanel.DanmuConfig cur =
                                    DanmuSettingsPanel.loadConfig(a, false);
                            DanmuSettingsPanel.DanmuConfig.Builder b = cur.toBuilder();
                            b.enabled = next;
                            DanmuSettingsPanel.saveConfig(a, b.build());
                            reloadPreservingScroll(shell, sv);
                        }));
        tiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-danmaku-src",
                        MobileIcons.IC_REFRESH,
                        TINT_CORAL,
                        "弹幕源与测速",
                        dmList.size() + " 个接口",
                        false,
                        () -> showDanmakuSourcesDialog(shell, sv)));
        addVisualTileGrid(a, body, "实时效果与模块", null, tiles);

        List<View> subExtraRows = new ArrayList<>();
        if (aiUnlocked) {
            subExtraRows.add(
                    mobileToggleRow(
                            a,
                            "ms-sub-bilingual",
                            MobileIcons.IC_SPARKLE,
                            TINT_BLUE,
                            "双语字幕上下对照排版",
                            Prefs.SUBTITLE_BILINGUAL,
                            true,
                            () -> reloadPreservingScroll(shell, sv)));
        }
        subExtraRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_LINK,
                                TINT_BLUE,
                                "在线字幕搜刮凭据",
                                hasSubKeys ? "已配置" : "未配置",
                                () -> showOnlineSubtitleCredentialDialog(shell, sv)),
                        "ms-online-sub"));
        addSection(a, body, "在线与扩展字幕", null, subExtraRows);
    }

    // =========================================================================
    // SUB 5: 刮削、网盘与 AI 助手 (Cluster 2 — 内容与观影)
    // =========================================================================
    private static void renderSubScrapingAccountsAndAi(
            MobileRootShell shell, LinearLayout body, final ScrollView sv) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);

        // Section ①: 配置中心与私有媒体库 (Subscription Config Center + AList + Emby)
        List<Cms.Site> subConfigSites = SourceController.findSubscriptionConfigSites(a);
        int alistCount = AlistAccounts.list(a).size();
        int embyCount = MobileEmbyAccounts.listSaved(a).size();
        List<View> cloudTiles = new ArrayList<>(3);
        cloudTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-source-config-center",
                        MobileIcons.IC_SLIDERS,
                        TINT_BLUE,
                        "订阅源配置中心",
                        !subConfigSites.isEmpty()
                                ? ("已识别 " + subConfigSites.size() + " 个配置站")
                                : "进入订阅内置配置",
                        !subConfigSites.isEmpty(),
                        () -> MobileRootShell.openSubscriptionConfigCenter(a, shell)));
        cloudTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-alist",
                        MobileIcons.IC_FOLDER,
                        TINT_GREEN,
                        "AList 挂载",
                        alistCount > 0 ? (alistCount + " 个服务") : "未挂载",
                        alistCount > 0,
                        () ->
                                AlistAccounts.openManager(
                                        a, () -> reloadPreservingScroll(shell, sv))));
        cloudTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-emby",
                        MobileIcons.IC_LIVE,
                        TINT_VIOLET,
                        "Emby 媒体库",
                        embyCount > 0 ? (embyCount + " 台服务器") : "未连接",
                        embyCount > 0,
                        () -> EmbyEngine.openManager(a)));
        addVisualTileGrid(a, body, "配置中心与私有媒体库", null, cloudTiles);

        List<View> cloudTransferRows = new ArrayList<>(2);
        cloudTransferRows.add(
                mobileToggleRow(
                        a,
                        "ms-cloud-transfer-auto",
                        MobileIcons.IC_NETDISK,
                        TINT_TEAL,
                        "网盘免弹窗自动转存",
                        Prefs.CLOUD_TRANSFER_AUTO,
                        true,
                        () ->
                                a.mobilePrefs()
                                        .edit()
                                        .putBoolean(Prefs.CLOUD_TRANSFER_PROMPTED, true)
                                        .apply()));
        cloudTransferRows.add(
                mobileToggleRow(
                        a,
                        "ms-cloud-transfer-cleanup",
                        MobileIcons.IC_TRASH,
                        TINT_CORAL,
                        "转存播完自动清理",
                        Prefs.CLOUD_TRANSFER_CLEANUP_DEFAULT,
                        true,
                        null));
        addSection(a, body, "网盘播放转存策略", null, cloudTransferRows);

        // Live Rating & Media Badge Preview Banner above metadata settings
        LinearLayout badgePreviewCard = a.row();
        badgePreviewCard.setTag("settings-rating-preview");
        badgePreviewCard.setGravity(Gravity.CENTER_VERTICAL);
        badgePreviewCard.setPadding(a.dp(14), a.dp(10), a.dp(14), a.dp(10));
        badgePreviewCard.setBackground(MobileTheme.cardBg(a, 14));
        if (a.mobilePrefs().getBoolean(Prefs.DETAIL_RATING_DOUBAN, true)) {
            badgePreviewCard.addView(
                    MobileRatingBadges.createBadgePill(
                            a, p, MobileRatingBadges.KIND_DOUBAN, "8.9", false, null));
        }
        if (a.mobilePrefs().getBoolean(Prefs.DETAIL_RATING_TMDB, true)) {
            LinearLayout b =
                    MobileRatingBadges.createBadgePill(
                            a, p, MobileRatingBadges.KIND_TMDB, "8.5", false, null);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
            lp.leftMargin = a.dp(12);
            badgePreviewCard.addView(b, lp);
        }
        if (a.mobilePrefs().getBoolean(Prefs.DETAIL_RATING_RT, true)) {
            LinearLayout b =
                    MobileRatingBadges.createBadgePill(
                            a, p, MobileRatingBadges.KIND_RT_FRESH, "92%", false, null);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
            lp.leftMargin = a.dp(12);
            badgePreviewCard.addView(b, lp);
        }
        if (badgePreviewCard.getChildCount() > 0) {
            LinearLayout.LayoutParams bpLp = new LinearLayout.LayoutParams(-1, -2);
            bpLp.bottomMargin = a.dp(10);
            body.addView(badgePreviewCard, bpLp);
        }

        // Section ②: 影片资料、评分与追剧 (single canonical home for metadata, ratings & badges)
        String bgmUser = a.secretsPrefs().getString(Prefs.SECRET_BANGUMI_USERNAME, "").trim();
        String traktClientSaved =
                TrackingRatingService.sanitizeTraktClientId(
                        a.secretsPrefs().getString(Prefs.SECRET_TRAKT_CLIENT_ID, ""));
        String traktTokenSaved =
                TrackingRatingService.sanitizeTraktToken(
                        a.secretsPrefs().getString(Prefs.SECRET_TRAKT_TOKEN, ""));
        String traktUserSaved =
                a.secretsPrefs().getString(Prefs.SECRET_TRAKT_USERNAME, "").trim();
        boolean traktBound = !traktClientSaved.isEmpty() && !traktTokenSaved.isEmpty();
        int boundTrackers =
                (bgmUser.isEmpty() ? 0 : 1) + (!traktClientSaved.isEmpty() ? 1 : 0);
        String trackerSummary =
                traktBound && !traktUserSaved.isEmpty()
                        ? ("Trakt @" + traktUserSaved + (bgmUser.isEmpty() ? "" : " · Bangumi"))
                        : (boundTrackers > 0 ? ("已绑定 " + boundTrackers + " 项") : "未绑定");

        List<View> trackerRows = new ArrayList<>();
        trackerRows.add(
                mobileToggleRow(
                        a,
                        "ms-tmdb-enabled",
                        MobileIcons.IC_STAR,
                        TINT_GREEN,
                        "使用 TMDB 影片资料",
                        Prefs.TMDB_ENABLED,
                        true,
                        null));
        trackerRows.add(tmdbPersonalApiRow(shell, sv));
        trackerRows.add(detailRatingsRow(shell, sv));
        trackerRows.add(mdblistApiRow(shell, sv));
        trackerRows.add(mediaBadgesRow(shell, sv));
        trackerRows.add(
                tagged(
                        MobileSectionGroup.navRow(
                                a,
                                MobileIcons.IC_REPEAT,
                                TINT_GREEN,
                                "Bangumi / Trakt 追剧",
                                trackerSummary,
                                () -> showTrackingAccountsDialog(shell, sv)),
                        "ms-bgm-trakt"));
        addSection(a, body, "影片资料、评分与追剧", null, trackerRows);
    }

    // =========================================================================
    // SUB 9: AI 观影实验室 (Dedicated Single-Purpose Experimental AI Sub-Page)
    // =========================================================================
    private static void renderSubAiLab(
            final MobileRootShell shell, LinearLayout body, final ScrollView sv) {
        final MainActivity a = shell.a;
        final AiBetaGate.VerifyResult aiBetaStatus = AiBetaGate.currentStatus(a);
        List<View> aiRows = new ArrayList<>();
        if (!aiBetaStatus.coreAiEnabled()) {
            aiRows.add(
                    tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_SPARKLE,
                                    TINT_VIOLET,
                                    "AI 观影实验室",
                                    "输入内测口令",
                                    () ->
                                            AiBetaGate.showUnlockSheet(
                                                    a, () -> reloadPreservingScroll(shell, sv))),
                            "ms-ai-lab-gate"));
            addSection(a, body, "AI 观影实验室", null, aiRows);
        } else {
            aiRows.add(
                    tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_SPARKLE,
                                    TINT_VIOLET,
                                    "内测通行状态",
                                    trimCompact(aiBetaStatus.summaryBadge(), 18),
                                    () -> showAiBetaStatusDialog(shell, sv, aiBetaStatus)),
                            "ms-ai-lab-gate"));
            aiRows.add(
                    mobileToggleRow(
                            a,
                            "ms-ai-enable",
                            MobileIcons.IC_SPARKLE,
                            TINT_VIOLET,
                            "启用 AI 观影助手",
                            Prefs.AI_ENABLED,
                            false,
                            null));
            aiRows.add(
                    tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_SLIDERS,
                                    TINT_BLUE,
                                    "AI 模型与认证中心",
                                    trimCompact(AiAuthManager.activeSummaryLabel(a), 14),
                                    () -> showAiConfigDialog(shell, sv)),
                            "ms-ai-cfg"));
            aiRows.add(
                    tagged(
                            MobileSectionGroup.navRow(
                                    a,
                                    MobileIcons.IC_SEARCH,
                                    TINT_CORAL,
                                    "今晚看什么 · AI 找片",
                                    "自然语言选片",
                                    () ->
                                            AiCinemaCopilot.showDiscoverySheet(
                                                    a,
                                                    title -> {
                                                        if (title != null
                                                                && !title.trim().isEmpty()) {
                                                            MobileRootShell.openSearch(
                                                                    a, title.trim());
                                                        }
                                                    })),
                            "ms-ai-discovery"));
            aiRows.add(
                    mobileToggleRow(
                            a,
                            "ms-ai-translate-sub",
                            MobileIcons.IC_SUBTITLE,
                            TINT_AMBER,
                            "单语字幕自动 AI 实时翻译",
                            Prefs.AI_TRANSLATE_SUB,
                            false,
                            null));
            aiRows.add(
                    mobileToggleRow(
                            a,
                            "ms-ai-clean-search",
                            MobileIcons.IC_SEARCH,
                            TINT_TEAL,
                            "AI 净化搜索片名",
                            Prefs.AI_CLEAN_SEARCH,
                            false,
                            null));
            aiRows.add(
                    mobileToggleRow(
                            a,
                            "ms-ai-py-audit",
                            MobileIcons.IC_PRIVACY,
                            TINT_ROSE,
                            "Python 脚本安全扫描",
                            Prefs.AI_PY_SECURITY_CHECK,
                            true,
                            null));
            addSection(a, body, "AI 观影实验室", null, aiRows);
        }
    }

    // =========================================================================
    // SUB 6: 云同步与隐私互联 (2x2 Visual Sync Grid + Privacy Banner)
    // =========================================================================
    private static void renderSubSyncAndTvConnect(
            MobileRootShell shell,
            LinearLayout body,
            final ScrollView sv,
            String activeHighlightKey) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);

        // Section ①: 2x2 Visual Sync & Transfer Cards
        String syncStatus = CloudSyncDialog.compactSettingsBadge(a);
        List<View> syncTiles = new ArrayList<>(4);
        syncTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-cloud-sync",
                        MobileIcons.IC_CLOUD_SYNC,
                        TINT_TEAL,
                        "WebDAV 云同步",
                        syncStatus,
                        !a.prefs.getString(Prefs.WEBDAV_URL, "").trim().isEmpty(),
                        () -> CloudSyncDialog.show(a, () -> reloadPreservingScroll(shell, sv))));
        syncTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-lan-sync",
                        MobileIcons.IC_SWITCH_SOURCE,
                        TINT_BLUE,
                        "局域网快传",
                        "免云盘直传",
                        false,
                        () ->
                                CloudSyncDialog.showLanConnectDialog(
                                        a, () -> reloadPreservingScroll(shell, sv))));
        syncTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-lan-scan-bind",
                        MobileIcons.IC_TV_LINK,
                        TINT_GREEN,
                        "扫码绑定同步",
                        "一扫互通",
                        false,
                        () ->
                                CloudSyncDialog.startScanToBindPeer(
                                        a, () -> reloadPreservingScroll(shell, sv))));
        syncTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-push-tv",
                        MobileIcons.IC_CAST,
                        TINT_VIOLET,
                        "扫码推源至电视",
                        "推源 / 同步码",
                        false,
                        () -> EditionImpl.showMobileLanTransferSheet(a)));
        addVisualTileGrid(a, body, "多端同步与互传", null, syncTiles);

        // Section ②: 投屏与隐私空间
        addSection(
                a,
                body,
                "投屏与隐私隔离",
                null,
                Arrays.<View>asList(
                        coreToggleRow(
                                a,
                                "ms-cast-enable",
                                MobileIcons.IC_CAST,
                                TINT_GREEN,
                                "DLNA 无线投屏",
                                Prefs.CAST_ENABLED,
                                true,
                                a::syncCastService),
                        tagged(
                                MobileSectionGroup.navRow(
                                        a,
                                        MobileIcons.IC_PRIVACY,
                                        TINT_ROSE,
                                        a.privateMode ? "退出隐私空间" : "隐私空间与口令",
                                        a.privateMode ? "已开启" : "未进入",
                                        () -> PrivacySpace.openOrExit(a)),
                                "ms-privacy")));

        // Collapsible Section ③: 高级调试 (progressive disclosure)
        boolean gwOn = a.prefs.getBoolean(Prefs.SPIDER_GATEWAY_ENABLED, false);
        boolean expandAdv =
                shouldAutoExpandAdvanced(
                        EXPANDED_ADVANCED.contains(MobileSettingsIndex.SUB_SYNC),
                        gwOn,
                        activeHighlightKey,
                        "ms-spider-gw");
        addCollapsibleAdvancedSection(
                a,
                body,
                MobileSettingsIndex.SUB_SYNC,
                MobileIcons.IC_LINK,
                TINT_VIOLET,
                "高级调试",
                expandAdv,
                gwOn,
                null,
                Arrays.<View>asList(
                        tagged(
                                MobileSectionGroup.navRow(
                                        a,
                                        MobileIcons.IC_LINK,
                                        TINT_VIOLET,
                                        "局域网爬虫网关 (Spider)",
                                        gwOn ? "运行中" : "已关闭",
                                        () ->
                                                SpiderGatewayDialog.show(
                                                        a,
                                                        () -> reloadPreservingScroll(shell, sv))),
                                "ms-spider-gw")));
    }

    // =========================================================================
    // SUB 7: 存储、备份与关于 (Cluster 3 — 互联与系统)
    // =========================================================================
    // SUB 7: 存储、备份与故障诊断 (Separated cleanly from About & Updates)
    // =========================================================================
    private static void renderSubStorageAndDiagnostics(
            MobileRootShell shell, LinearLayout body, final ScrollView sv) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);

        // 2x2 Visual Backup & Storage Bento Tiles
        long tmdbKb = TmdbService.cacheBytes(a) / 1024L;
        long aiKb = AiAssistantService.cacheBytes(a) / 1024L;
        long mediaBytes = estimateMediaCacheBytes(a);
        long mediaMb = mediaBytes / (1024L * 1024L);
        String cacheBadge =
                mediaMb > 0
                        ? (mediaMb + " MB")
                        : ((tmdbKb + aiKb) > 0 ? ((tmdbKb + aiKb) + " KB") : "轻盈");
        int curDiskMb = a.prefs.getInt(Prefs.MEDIA_CACHE_MB, 256);
        List<View> storageTiles = new ArrayList<>(4);
        storageTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-backup-export",
                        MobileIcons.IC_DOWNLOAD,
                        TINT_BLUE,
                        "导出配置备份",
                        "本地 / 网盘 / WebDAV",
                        false,
                        () -> BackupManager.showBackupDestinationSheet(a)));
        storageTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-backup-restore",
                        MobileIcons.IC_REFRESH,
                        TINT_GREEN,
                        "恢复配置备份",
                        "一键还原",
                        false,
                        () -> BackupManager.showRestoreSourceSheet(a)));
        storageTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-disk-cache",
                        MobileIcons.IC_STORAGE,
                        TINT_AMBER,
                        "视频缓存上限",
                        curDiskMb == 0 ? "已关闭" : (curDiskMb + " MB"),
                        curDiskMb > 0,
                        () -> {
                            int[] vals = {0, 128, 256, 512, 1024};
                            String[] lbls = {"关闭缓存", "128 MB", "256 MB · 推荐", "512 MB", "1024 MB"};
                            int sel = 2;
                            for (int i = 0; i < vals.length; i++) {
                                if (vals[i] == curDiskMb) sel = i;
                            }
                            MobileBottomSheet.showPicker(
                                    a,
                                    "视频缓存上限",
                                    null,
                                    lbls,
                                    sel,
                                    idx -> {
                                        a.prefs
                                                .edit()
                                                .putInt(Prefs.MEDIA_CACHE_MB, vals[idx])
                                                .apply();
                                        reloadPreservingScroll(shell, sv);
                                    });
                        }));
        storageTiles.add(
                buildVisualTileCard(
                        a,
                        p,
                        "ms-clear-caches",
                        MobileIcons.IC_TRASH,
                        TINT_ROSE,
                        "清理缓存空间",
                        cacheBadge,
                        false,
                        () -> showCacheCleanupSheet(shell, sv, tmdbKb, aiKb, mediaMb)));
        addVisualTileGrid(a, body, "备份与存储空间", null, storageTiles);

        int crashCount = CrashReportStore.loadReports(a.getFilesDir()).size();
        addSection(
                a,
                body,
                "故障诊断与日志",
                null,
                Arrays.<View>asList(
                        tagged(
                                MobileSectionGroup.navRow(
                                        a,
                                        MobileIcons.IC_INFO,
                                        TINT_CORAL,
                                        "历史异常退出报告",
                                        crashCount > 0 ? (crashCount + " 条") : "无异常",
                                        () -> CrashReportDialog.show(a, true)),
                                "ms-crash-reports"),
                        tagged(
                                MobileSectionGroup.navRow(
                                        a,
                                        MobileIcons.IC_SLIDERS,
                                        TINT_SLATE,
                                        "运行诊断日志",
                                        "诊断",
                                        () -> showDiagnosticLogsDialog(a)),
                                "ms-logs")));

        addSection(
                a,
                body,
                "重置",
                null,
                Arrays.<View>asList(
                        tagged(
                                MobileSectionGroup.actionRow(
                                        a,
                                        MobileIcons.IC_REPEAT,
                                        TINT_ROSE,
                                        "恢复默认设置",
                                        null,
                                        p.danger,
                                        () ->
                                                MobileBottomSheet.showConfirm(
                                                        a,
                                                        "恢复手机默认设置？",
                                                        "将恢复外观与播放偏好为默认，保留收藏、历史与片源。",
                                                        "恢复默认",
                                                        true,
                                                        () -> {
                                                            a.mobilePrefs().edit().clear().apply();
                                                            MobileSearchPage.resetScopeMemory();
                                                            a.recreate();
                                                        })),
                                "ms-reset-mobile")));
    }

    // =========================================================================
    // SUB 10: 关于与版本更新 (Version Update & Update Summary at the VERY TOP!)
    // =========================================================================
    private static void renderSubAboutAndUpdates(
            final MobileRootShell shell, LinearLayout body, final ScrollView sv) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final UpdateManager updates = UpdateManager.get(a);

        activeSubSheetRefresher =
                () -> {
                    if (!a.isFinishing()
                            && MobileRootShell.activeTab == MobileRootShell.TAB_SETTINGS
                            && MobileRootShell.settingsSubPage == MobileSettingsIndex.SUB_ABOUT) {
                        reloadPreservingScroll(shell, sv);
                    }
                };
        if (updates.shouldAutoCheckOnOpen()) {
            updates.checkOnScreenOpen();
        }

        // Section ① (VERY TOP): 版本更新与本版更新摘要
        body.addView(buildPrimaryUpdateSummaryHeroCard(shell, sv, updates), sectionLayoutParams(a));

        // Section ②: 品牌头图与官方渠道
        body.addView(buildAuroraBrandCard(a), sectionLayoutParams(a));

        TextView contactHeader = a.text("联系与官方渠道", 12.5f, p.textSecondary);
        contactHeader.setTypeface(null, Typeface.BOLD);
        contactHeader.setLetterSpacing(0.03f);
        contactHeader.setPadding(a.dp(16), 0, a.dp(16), a.dp(9));
        body.addView(contactHeader, new LinearLayout.LayoutParams(-1, -2));
        body.addView(buildCompactContactGridCard(a), sectionLayoutParams(a));

        // Section ③: 导览与开源许可
        addSection(
                a,
                body,
                "导览与开源信息",
                null,
                Arrays.<View>asList(
                        tagged(
                                MobileSectionGroup.navRow(
                                        a,
                                        MobileIcons.IC_SPARKLE,
                                        TINT_VIOLET,
                                        "重新查看新手引导",
                                        "交互导览",
                                        () -> {
                                            OnboardingScreen.resetForReplay(a);
                                            a.showOnboarding(true);
                                        }),
                                "ms-replay-onboarding"),
                        tagged(
                                MobileSectionGroup.navRow(
                                        a,
                                        MobileIcons.IC_INFO,
                                        TINT_TEAL,
                                        "开源许可与版本",
                                        "GPL-3.0",
                                        () -> showOpenSourceDialog(a)),
                                "ms-licenses")));
    }

    private static View buildPrimaryUpdateSummaryHeroCard(
            final MobileRootShell shell,
            final ScrollView sv,
            final UpdateManager updates) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final UpdateManager.Release pending = updates.available;
        final String installedVer = UpdateManager.installedVersion(a);
        final boolean hasNew = pending != null;
        final String channelLabel = "stable".equals(updates.channel()) ? "正式版通道" : "预览版通道";

        LinearLayout card = a.vertical();
        card.setTag("ms-updates");
        card.setPadding(a.dp(16), a.dp(16), a.dp(16), a.dp(16));
        GradientDrawable cardBg = new GradientDrawable();
        cardBg.setCornerRadius(a.dp(20f));
        cardBg.setColor(p.bgCard);
        cardBg.setStroke(
                MobileTheme.hairlinePx(a),
                hasNew ? MobileTheme.withAlpha(p.accent, 0x80) : p.hairline);
        card.setBackground(cardBg);

        // 1. Header Row: Icon Badge + Version Headline + Live Status Pill
        LinearLayout topRow = a.row();
        topRow.setGravity(Gravity.CENTER_VERTICAL);
        FrameLayout badgeIc =
                MobileIcons.badge(
                        a,
                        MobileIcons.IC_CLOUD_SYNC,
                        hasNew ? p.accent : TINT_GREEN,
                        38,
                        19);
        LinearLayout.LayoutParams biLp = new LinearLayout.LayoutParams(a.dp(38), a.dp(38));
        biLp.rightMargin = a.dp(12);
        topRow.addView(badgeIc, biLp);

        LinearLayout headCol = a.vertical();
        TextView headTitle =
                a.text(
                        hasNew ? ("发现新版本 v" + pending.version) : "版本更新",
                        16.5f,
                        p.textPrimary);
        headTitle.setTypeface(null, Typeface.BOLD);
        headCol.addView(headTitle);

        String subStatus =
                updates.checking
                        ? "正在连接更新源获取最新版本信息…"
                        : (hasNew
                                ? ("本机 v" + installedVer + " → v" + pending.version + " · " + channelLabel)
                                : ("当前版本 v" + installedVer + " · " + channelLabel));
        TextView subTv = a.text(subStatus, 12f, p.textSecondary);
        subTv.setPadding(0, a.dp(2), 0, 0);
        headCol.addView(subTv);
        topRow.addView(headCol, new LinearLayout.LayoutParams(0, -2, 1f));

        TextView badgePill =
                a.text(
                        formatUpdateBadge(a),
                        11.5f,
                        hasNew ? p.accent : p.success);
        badgePill.setTag("nav-row-value");
        badgePill.setTypeface(null, Typeface.BOLD);
        badgePill.setPadding(a.dp(10), a.dp(4.5f), a.dp(10), a.dp(4.5f));
        badgePill.setBackground(
                a.bg(
                        MobileTheme.withAlpha(
                                hasNew ? p.accent : p.success, p.isDark ? 0x26 : 0x16),
                        999));
        topRow.addView(badgePill, new LinearLayout.LayoutParams(-2, -2));
        card.addView(topRow, new LinearLayout.LayoutParams(-1, -2));

        // 2. Inline Update Summary Box ("更新摘要")
        a.gap(card, 13);
        LinearLayout summaryBox = a.vertical();
        summaryBox.setTag("settings-about-update-summary");
        summaryBox.setPadding(a.dp(13), a.dp(12), a.dp(13), a.dp(12));
        summaryBox.setBackground(MobileTheme.subtleBg(a, 14));

        String notesVer = updates.currentOrLatestNotesVersion(a);
        TextView sumHeader =
                a.text(
                        hasNew ? ("新版本 v" + pending.version + " 更新摘要") : ("更新摘要 · v" + notesVer),
                        12.5f,
                        p.accent);
        sumHeader.setTypeface(null, Typeface.BOLD);
        summaryBox.addView(sumHeader);
        a.gap(summaryBox, 6);

        CharSequence styledNotes =
                UpdateScreen.buildStyledNotes(updates.currentOrLatestNotesSummary(), false, p);
        TextView notesTv = new TextView(a);
        notesTv.setText(styledNotes);
        notesTv.setTextSize(12.5f);
        notesTv.setTextColor(p.textPrimary);
        notesTv.setLineSpacing(a.dp(3.5f), 1.04f);
        summaryBox.addView(notesTv, new LinearLayout.LayoutParams(-1, -2));
        card.addView(summaryBox, new LinearLayout.LayoutParams(-1, -2));

        // 3. Action Buttons Row: [检查更新 / 立即更新] + [更新中心与通道]
        a.gap(card, 13);
        LinearLayout btnRow = a.row();
        btnRow.setGravity(Gravity.CENTER_VERTICAL);

        String primaryLbl =
                updates.checking ? "检查中…" : (hasNew ? "立即下载更新" : "检查更新");
        View checkBtn =
                buildSheetActionPill(
                        a,
                        p,
                        primaryLbl,
                        true,
                        () -> {
                            if (hasNew) {
                                a.open(
                                        new MainActivity.Screen(
                                                () -> new UpdateScreen(a).show()),
                                        true);
                            } else if (!updates.checking) {
                                updates.check(true);
                                reloadPreservingScroll(shell, sv);
                            }
                        });
        LinearLayout.LayoutParams cLp = new LinearLayout.LayoutParams(0, a.dp(40), 1.15f);
        cLp.rightMargin = a.dp(8);
        btnRow.addView(checkBtn, cLp);

        View centerBtn =
                buildSheetActionPill(
                        a,
                        p,
                        "更新通道与完整日志",
                        false,
                        () ->
                                a.open(
                                        new MainActivity.Screen(
                                                () -> new UpdateScreen(a).show()),
                                        true));
        btnRow.addView(centerBtn, new LinearLayout.LayoutParams(0, a.dp(40), 1f));
        card.addView(btnRow, new LinearLayout.LayoutParams(-1, -2));
        return card;
    }

    private static View buildCompactContactGridCard(final MainActivity a) {
        MobileTheme.Palette p = MobileTheme.of(a);
        LinearLayout card = a.vertical();
        card.setBackground(MobileTheme.cardBg(a, 16));
        card.setPadding(a.dp(12), a.dp(12), a.dp(12), a.dp(12));

        LinearLayout r1 = a.row();
        r1.addView(
                makeContactGridPill(
                        a,
                        p,
                        "ms-author-social",
                        MobileIcons.IC_SPARKLE,
                        TINT_BLUE,
                        "联系作者",
                        MobileAuthorNotice.AUTHOR_SOCIAL_NAME,
                        () -> MobileAuthorNotice.showContactSheet(a)),
                new LinearLayout.LayoutParams(0, -2, 1f));
        View g1 = new View(a);
        r1.addView(g1, new LinearLayout.LayoutParams(a.dp(8), 1));
        r1.addView(
                makeContactGridPill(
                        a,
                        p,
                        "ms-official-channel",
                        MobileIcons.IC_LINK,
                        TINT_TEAL,
                        "交流频道",
                        MobileAuthorNotice.OFFICIAL_CHANNEL_NAME,
                        () ->
                                MobileAuthorNotice.openOfficialUrl(
                                        a, MobileAuthorNotice.OFFICIAL_CHANNEL_URL, "官网交流频道")),
                new LinearLayout.LayoutParams(0, -2, 1f));
        card.addView(r1, new LinearLayout.LayoutParams(-1, -2));

        a.gap(card, 8);
        LinearLayout r2 = a.row();
        r2.addView(
                makeContactGridPill(
                        a,
                        p,
                        "ms-official-site",
                        MobileIcons.IC_EXTERNAL,
                        TINT_GREEN,
                        "官方网站",
                        "防伪唯一官网",
                        () ->
                                MobileAuthorNotice.openOfficialUrl(
                                        a, MobileAuthorNotice.OFFICIAL_SITE_URL, "Marco 官网")),
                new LinearLayout.LayoutParams(0, -2, 1f));
        View g2 = new View(a);
        r2.addView(g2, new LinearLayout.LayoutParams(a.dp(8), 1));
        r2.addView(
                makeContactGridPill(
                        a,
                        p,
                        "ms-official-donate",
                        MobileIcons.IC_HEART_FILLED,
                        TINT_ROSE,
                        "捐赠支持",
                        "请作者喝咖啡",
                        () -> MobileAuthorNotice.showDonationSheet(a)),
                new LinearLayout.LayoutParams(0, -2, 1f));
        card.addView(r2, new LinearLayout.LayoutParams(-1, -2));
        return card;
    }

    private static View makeContactGridPill(
            MainActivity a,
            MobileTheme.Palette p,
            String tagKey,
            int icon,
            int tint,
            String title,
            String subtitle,
            Runnable onClick) {
        LinearLayout pill = a.row();
        pill.setTag(tagKey);
        pill.setGravity(Gravity.CENTER_VERTICAL);
        pill.setBackground(MobileTheme.pillBg(a, false, 999));
        pill.setPadding(a.dp(10), a.dp(10), a.dp(10), a.dp(10));
        pill.addView(
                MobileIcons.badge(a, icon, tint, 28, 15),
                new LinearLayout.LayoutParams(a.dp(28), a.dp(28)));

        LinearLayout textCol = a.vertical();
        LinearLayout.LayoutParams tlp = new LinearLayout.LayoutParams(0, -2, 1f);
        tlp.leftMargin = a.dp(8);
        TextView tvTitle = a.text(title, 13.5f, p.textPrimary);
        tvTitle.setTypeface(null, Typeface.BOLD);
        tvTitle.setSingleLine(true);
        tvTitle.setEllipsize(TextUtils.TruncateAt.END);
        textCol.addView(tvTitle, new LinearLayout.LayoutParams(-1, -2));

        TextView tvSub = a.text(subtitle, 11f, p.textTertiary);
        tvSub.setSingleLine(true);
        tvSub.setEllipsize(TextUtils.TruncateAt.END);
        textCol.addView(tvSub, new LinearLayout.LayoutParams(-1, -2));
        pill.addView(textCol, tlp);

        pill.setOnClickListener(v -> onClick.run());
        return pill;
    }

    private static FrameLayout buildAuroraBrandCard(MainActivity a) {
        FrameLayout card = new FrameLayout(a);
        card.setBackground(a.bg(0xFF0C101B, 18));
        card.setMinimumHeight(a.dp(88));
        if (Build.VERSION.SDK_INT >= 21) {
            card.setOutlineProvider(ViewOutlineProvider.BACKGROUND);
            UiCompat.setClipToOutline(card, true);
        }

        AuroraSurfaceView aurora = new AuroraSurfaceView(a);
        aurora.setReducedMotion(MobileMotion.isReduced(a));
        card.addView(aurora, new FrameLayout.LayoutParams(-1, -1));

        View scrim = new View(a);
        scrim.setBackgroundColor(0x42000000);
        card.addView(scrim, new FrameLayout.LayoutParams(-1, -1));

        LinearLayout content = a.vertical();
        content.setPadding(a.dp(18), a.dp(16), a.dp(18), a.dp(16));

        LinearLayout titleRow = a.row();
        titleRow.setGravity(Gravity.CENTER_VERTICAL);
        TextView name = a.text("Marco Movie", 19f, Color.WHITE);
        name.setTypeface(null, Typeface.BOLD);
        titleRow.addView(name, new LinearLayout.LayoutParams(-2, -2));

        TextView badge = a.text("MOBILE · v" + UpdateManager.installedVersion(a), 11f, Color.WHITE);
        badge.setTypeface(null, Typeface.BOLD);
        badge.setPadding(a.dp(9), a.dp(3), a.dp(9), a.dp(3));
        badge.setBackground(a.bg(0x30FFFFFF, 999));
        LinearLayout.LayoutParams badgeLp = new LinearLayout.LayoutParams(-2, -2);
        badgeLp.leftMargin = a.dp(10);
        titleRow.addView(badge, badgeLp);
        content.addView(titleRow, new LinearLayout.LayoutParams(-1, -2));

        a.gap(content, 6);
        TextView tagline = a.text("纯净原生移动端影音播放器 · GPL-3.0", 12.5f, 0xE2E8F0FF);
        content.addView(tagline, new LinearLayout.LayoutParams(-1, -2));

        card.addView(content, new FrameLayout.LayoutParams(-1, -2));
        return card;
    }

    /**
     * Public entry to launch the unified two-tier Cache &amp; Storage Cleanup sheet from anywhere
     * (including the icon-only Cache Manager button in {@link MobileLibraryPage}).
     */
    static void openCacheManagerSheet(final MainActivity a, final MobileRootShell shell) {
        if (a == null || a.isFinishing()) return;
        MobileRootShell effectiveShell = shell != null ? shell : a.mobileShell;
        if (effectiveShell == null) return;
        long tmdbKb = TmdbService.cacheBytes(a) / 1024L;
        long aiKb = AiAssistantService.cacheBytes(a) / 1024L;
        long mediaMb = estimateMediaCacheBytes(a) / (1024L * 1024L);
        showCacheCleanupSheet(effectiveShell, null, tmdbKb, aiKb, mediaMb);
    }

    /**
     * Two-tier cache & personal-data cleanup sheet: safe temporary caches execute cleanly in 1 tap,
     * while every destructive personal-data clear is visually separated in danger red and guarded
     * behind {@link MobileBottomSheet#showConfirm}.
     */
    private static void showCacheCleanupSheet(
            final MobileRootShell shell,
            final ScrollView sv,
            long tmdbKb,
            long aiKb,
            long mediaMb) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final MobileBottomSheet.SheetHandle[] handleRef = new MobileBottomSheet.SheetHandle[1];

        LinearLayout content = a.vertical();
        content.setPadding(0, a.dp(4), 0, a.dp(4));

        // Safe temporary caches (zero personal data impact)
        List<View> safeRows = new ArrayList<>();
        safeRows.add(
                MobileSectionGroup.actionRow(
                        a,
                        MobileIcons.IC_PALETTE,
                        TINT_BLUE,
                        "清理图片与首页快照缓存",
                        "安全",
                        p.textPrimary,
                        () -> {
                            a.images.evictAll();
                            a.homeData.clear();
                            if (handleRef[0] != null) handleRef[0].dismiss();
                            a.toast("已清理图片与首页快照缓存");
                            reloadPreservingScroll(shell, sv);
                        }));
        safeRows.add(
                MobileSectionGroup.actionRow(
                        a,
                        MobileIcons.IC_STORAGE,
                        TINT_AMBER,
                        "清理边播边存视频缓存",
                        mediaMb + " MB",
                        p.textPrimary,
                        () -> {
                            a.worker.execute(() -> clearMediaDiskCache(a));
                            if (handleRef[0] != null) handleRef[0].dismiss();
                            a.toast("已清理边播边存视频缓存");
                            reloadPreservingScroll(shell, sv);
                        }));
        safeRows.add(
                MobileSectionGroup.actionRow(
                        a,
                        MobileIcons.IC_SPARKLE,
                        TINT_VIOLET,
                        "清理推荐榜单与 AI 临时缓存",
                        (tmdbKb + aiKb) + " KB",
                        p.textPrimary,
                        () -> {
                            MobileCuratedDiscovery.clearCache();
                            TmdbService.clearCache(a);
                            TrackingRatingService.clearMdblistCache(a);
                            AiAssistantService.clearCache(a);
                            if (handleRef[0] != null) handleRef[0].dismiss();
                            a.toast("已清理推荐榜单与 AI 临时缓存");
                            reloadPreservingScroll(shell, sv);
                        }));
        safeRows.add(
                MobileSectionGroup.actionRow(
                        a,
                        MobileIcons.IC_REFRESH,
                        TINT_GREEN,
                        "一键清理全部临时缓存",
                        null,
                        p.accent,
                        () -> {
                            a.images.evictAll();
                            a.homeData.clear();
                            MobileCuratedDiscovery.clearCache();
                            a.worker.execute(() -> clearMediaDiskCache(a));
                            TmdbService.clearCache(a);
                            TrackingRatingService.clearMdblistCache(a);
                            AiAssistantService.clearCache(a);
                            if (handleRef[0] != null) handleRef[0].dismiss();
                            a.toast("已清理全部临时缓存");
                            reloadPreservingScroll(shell, sv);
                        }));
        addSection(a, content, "临时缓存（可安全清理）", "仅释放自动生成的图片与分块缓存，不会删除收藏夹、观看进度或离线下载影片。", safeRows);

        // Destructive personal data & diagnostics (spatially separated + guarded by showConfirm)
        List<View> dangerRows = new ArrayList<>();
        dangerRows.add(
                MobileSectionGroup.actionRow(
                        a,
                        MobileIcons.IC_SEARCH,
                        TINT_ROSE,
                        "清空搜索历史",
                        null,
                        p.danger,
                        () -> {
                            if (handleRef[0] != null) handleRef[0].dismiss();
                            MobileBottomSheet.showConfirm(
                                    a,
                                    "清空全部搜索历史？",
                                    "将永久清除本机保存的所有搜索关键词记录，此操作无法撤销。",
                                    "清空搜索历史",
                                    true,
                                    () -> {
                                        a.prefs.edit().remove(Prefs.GLOBAL_SEARCH_HISTORY).apply();
                                        a.toast("已清空搜索历史");
                                        reloadPreservingScroll(shell, sv);
                                    });
                        }));
        dangerRows.add(
                MobileSectionGroup.actionRow(
                        a,
                        MobileIcons.IC_HISTORY,
                        TINT_ROSE,
                        "清空观看历史",
                        null,
                        p.danger,
                        () -> {
                            if (handleRef[0] != null) handleRef[0].dismiss();
                            MobileBottomSheet.showConfirm(
                                    a,
                                    "清空全部观看历史？",
                                    "将清空全部观看进度并同步记录云端删除标记，不会影响你的收藏夹与片源。",
                                    "清空观看历史",
                                    true,
                                    () ->
                                            CloudSyncDialog.clearHistoryWithTombstone(
                                                    a,
                                                    () -> {
                                                        a.toast("已清空观看历史记录");
                                                        reloadPreservingScroll(shell, sv);
                                                    }));
                        }));
        dangerRows.add(
                MobileSectionGroup.actionRow(
                        a,
                        MobileIcons.IC_TRASH,
                        TINT_ROSE,
                        "清空诊断日志与崩溃报告",
                        null,
                        p.danger,
                        () -> {
                            if (handleRef[0] != null) handleRef[0].dismiss();
                            MobileBottomSheet.showConfirm(
                                    a,
                                    "清空诊断日志与崩溃报告？",
                                    "将删除所有已记录的运行日志与异常退出堆栈，此操作无法撤销。",
                                    "确认清空",
                                    true,
                                    () -> {
                                        AppLog.clear();
                                        CrashReportStore.clearAll(a.getFilesDir());
                                        a.toast("已清空诊断日志与崩溃报告");
                                        reloadPreservingScroll(shell, sv);
                                    });
                        }));
        addSection(a, content, "个人记录与诊断数据", "以下操作会清除历史或日志记录，点击后将再次确认，防止误碰丢失。", dangerRows);

        handleRef[0] =
                MobileBottomSheet.showHandle(
                        a, "清理缓存与记录", "临时缓存可放心一键清理，个人记录需二次确认", null, null, content, true);
    }

    private static void showDiagnosticLogsDialog(MainActivity a) {
        MobileTheme.Palette p = MobileTheme.of(a);
        String dump = AppLog.dump();
        LinearLayout content = a.vertical();
        content.setPadding(0, a.dp(4), 0, a.dp(4));

        TextView logBox = a.text(dump.isEmpty() ? "当前运行正常，暂无异常日志。" : dump, 12f, p.textSecondary);
        logBox.setTypeface(Typeface.MONOSPACE);
        logBox.setLineSpacing(a.dp(3), 1f);
        logBox.setTextIsSelectable(true);
        logBox.setPadding(a.dp(12), a.dp(12), a.dp(12), a.dp(12));
        logBox.setBackground(MobileTheme.subtleBg(a, 14));
        content.addView(logBox, new LinearLayout.LayoutParams(-1, -2));

        if (!dump.isEmpty()) {
            a.gap(content, 10);
            TextView copyBtn = a.text("复制全部诊断日志", 13.5f, p.accentOnFill);
            copyBtn.setTypeface(null, Typeface.BOLD);
            copyBtn.setGravity(Gravity.CENTER);
            copyBtn.setPadding(a.dp(14), a.dp(10), a.dp(14), a.dp(10));
            copyBtn.setBackground(MobileTheme.accentPillBg(a, 12));
            MobileMotion.bindPress(copyBtn, 0.95f);
            copyBtn.setOnClickListener(
                    v -> {
                        android.content.ClipboardManager cm =
                                (android.content.ClipboardManager)
                                        a.getSystemService(
                                                android.content.Context.CLIPBOARD_SERVICE);
                        if (cm != null) {
                            cm.setPrimaryClip(
                                    android.content.ClipData.newPlainText("MarcoMovie Logs", dump));
                            a.toast("已复制运行诊断日志");
                        }
                    });
            content.addView(copyBtn, new LinearLayout.LayoutParams(-1, -2));
        }

        final MobileBottomSheet.SheetHandle[] hRef = new MobileBottomSheet.SheetHandle[1];
        hRef[0] =
                MobileBottomSheet.showHandle(
                        a,
                        "运行诊断日志",
                        dump.isEmpty() ? "运行状态健康" : "长按文本可复制排查信息",
                        dump.isEmpty() ? null : "清空日志",
                        dump.isEmpty()
                                ? null
                                : () -> {
                                    if (hRef[0] != null) hRef[0].dismiss();
                                    MobileBottomSheet.showConfirm(
                                            a,
                                            "清空运行诊断日志？",
                                            "清空后将无法查看本次会话之前记录的诊断信息。",
                                            "清空日志",
                                            true,
                                            () -> {
                                                AppLog.clear();
                                                a.toast("已清空诊断日志");
                                            });
                                },
                        content,
                        true);
    }

    private static void showOpenSourceDialog(MainActivity a) {
        MobileTheme.Palette p = MobileTheme.of(a);
        LinearLayout content = a.vertical();
        content.setPadding(0, a.dp(4), 0, a.dp(4));

        LinearLayout infoCard = a.vertical();
        infoCard.setPadding(a.dp(14), a.dp(14), a.dp(14), a.dp(14));
        infoCard.setBackground(MobileTheme.subtleBg(a, 16));

        TextView ver =
                a.text(
                        "Marco Movie Mobile v" + UpdateManager.installedVersion(a),
                        15f,
                        p.textPrimary);
        ver.setTypeface(null, Typeface.BOLD);
        infoCard.addView(ver);
        a.gap(infoCard, 6);

        TextView meta =
                a.text(
                        "通道标识：android-mobile（与电视端独立演进）\n"
                                + "开源协议：GNU General Public License v3.0 (GPL-3.0)\n"
                                + "核心组件：AndroidX Media3、libmpv、QuickJS、CPython 3.11、ZXing",
                        12.5f,
                        p.textSecondary);
        meta.setLineSpacing(a.dp(3.5f), 1f);
        infoCard.addView(meta);
        content.addView(infoCard, new LinearLayout.LayoutParams(-1, -2));
        a.gap(content, 12);

        TextView decl = a.text(MainActivity.TOOL_DECLARATION, 12f, p.textSecondary);
        decl.setLineSpacing(a.dp(3f), 1f);
        decl.setPadding(a.dp(4), 0, a.dp(4), a.dp(4));
        content.addView(decl, new LinearLayout.LayoutParams(-1, -2));

        MobileBottomSheet.showHandle(a, "开源许可与版本信息", "纯净原生移动端影音播放器", null, null, content, true);
    }

    // =========================================================================
    // CONFIGURATION DIALOGS & SHEETS (FULL DAY / NIGHT MOBILETHEME)
    // =========================================================================
    private static void showAiBetaStatusDialog(
            final MobileRootShell shell, final ScrollView sv, AiBetaGate.VerifyResult status) {
        final MainActivity a = shell.a;
        String[] options = {"更换新内测口令", "退出 AI 观影实验室测试（重新锁定）"};
        MobileBottomSheet.showPicker(
                a,
                "AI 观影实验室通行证",
                status.summaryBadge(),
                options,
                -1,
                sel -> {
                    if (sel == 0) {
                        AiBetaGate.showUnlockSheet(a, () -> reloadPreservingScroll(shell, sv));
                    } else if (sel == 1) {
                        MobileBottomSheet.showConfirm(
                                a,
                                "退出 AI 观影实验室？",
                                "将清除当前内测口令并隐藏搜索页与播放页的 AI 测试入口（你已保存的 API Key 与账号配置可随时重新解锁后恢复）。",
                                "退出内测",
                                true,
                                () -> {
                                    AiBetaGate.deactivate(a);
                                    a.toast("已退出 AI 观影实验室测试");
                                    reloadPreservingScroll(shell, sv);
                                });
                    }
                });
    }

    private static void showAiConfigDialog(final MobileRootShell shell, final ScrollView sv) {
        final MainActivity a = shell.a;
        if (!AiBetaGate.isUnlocked(a)) {
            AiBetaGate.showUnlockSheet(a, () -> reloadPreservingScroll(shell, sv));
            return;
        }
        final MobileTheme.Palette p = MobileTheme.of(a);
        final SharedPreferences mp = a.mobilePrefs();

        LinearLayout form = a.vertical();
        form.setPadding(a.dp(2), a.dp(4), a.dp(2), a.dp(4));

        // Dual-mode segmented switch: API Key (BYOK) vs OpenRouter Official OAuth Sign-In
        final AiAuthManager.Store secStore = new AiAuthManager.SharedPrefsStore(a.secretsPrefs());
        final AiAuthManager.Store authStore = AiAuthManager.store(a);
        final String[] curMode = {AiAuthManager.authMode(a)};
        LinearLayout segRow = a.row();
        segRow.setPadding(a.dp(4), a.dp(4), a.dp(4), a.dp(4));
        segRow.setBackground(a.bg(p.bgSubtle, 14));
        final TextView apiTabBtn = a.text("API 密钥 (BYOK)", 13f, p.textPrimary);
        apiTabBtn.setTypeface(null, Typeface.BOLD);
        apiTabBtn.setGravity(Gravity.CENTER);
        apiTabBtn.setPadding(a.dp(8), a.dp(9), a.dp(8), a.dp(9));
        final TextView oauthTabBtn = a.text("账号登录 (OpenRouter)", 13f, p.textPrimary);
        oauthTabBtn.setTypeface(null, Typeface.BOLD);
        oauthTabBtn.setGravity(Gravity.CENTER);
        oauthTabBtn.setPadding(a.dp(8), a.dp(9), a.dp(8), a.dp(9));
        segRow.addView(apiTabBtn, new LinearLayout.LayoutParams(0, -2, 1f));
        segRow.addView(oauthTabBtn, new LinearLayout.LayoutParams(0, -2, 1f));
        form.addView(segRow, new LinearLayout.LayoutParams(-1, -2));
        a.gap(form, 12);

        // --- Pane A: API Key Mode (Origin-Bound Form State) ---
        final LinearLayout apiPane = a.vertical();
        final String initProv = mp.getString(Prefs.AI_PROVIDER, "deepseek");
        final String initCustomBase = mp.getString(Prefs.AI_BASE_URL, "").trim();
        final AiAuthManager.ByokFormState byokState =
                new AiAuthManager.ByokFormState(secStore, initProv, initCustomBase);
        final TextView[] provTextHolder = new TextView[1];
        final EditText[] keyHolder = new EditText[1];
        final EditText[] baseHolder = new EditText[1];
        final EditText[] modelHolder = new EditText[1];
        final TextView[] legacyNoticeHolder = new TextView[1];
        final boolean[] suppressInputSync = {false};

        final Runnable syncLegacyNotice =
                () -> {
                    if (legacyNoticeHolder[0] == null) return;
                    boolean showNotice = byokState.needsLegacyReentryNotice(secStore);
                    legacyNoticeHolder[0].setVisibility(showNotice ? View.VISIBLE : View.GONE);
                };

        LinearLayout provBtn =
                buildDropdownButton(
                        a,
                        "服务商：" + AiAssistantService.providerLabel(byokState.provider),
                        provTextHolder,
                        () -> {
                            int idx =
                                    Arrays.asList(AiAssistantService.PROVIDER_IDS)
                                            .indexOf(byokState.provider);
                            MobileBottomSheet.showPicker(
                                    a,
                                    "选择 AI 大模型服务商",
                                    "原生支持 OpenAI 兼容、Anthropic Claude 与 Google Gemini 协议；密钥按服务商与来源域严格隔离",
                                    AiAssistantService.PROVIDER_LABELS,
                                    Math.max(0, idx),
                                    sel -> {
                                        byokState.onProviderChanged(
                                                secStore, AiAssistantService.PROVIDER_IDS[sel]);
                                        provTextHolder[0].setText(
                                                "服务商："
                                                        + AiAssistantService.providerLabel(
                                                                byokState.provider));
                                        suppressInputSync[0] = true;
                                        try {
                                            if (baseHolder[0] != null) {
                                                baseHolder[0].setHint(
                                                        AiAssistantService.defaultBaseUrl(
                                                                byokState.provider));
                                                baseHolder[0].setText("");
                                            }
                                            if (modelHolder[0] != null) {
                                                modelHolder[0].setHint(
                                                        AiAssistantService.defaultModel(
                                                                byokState.provider));
                                                modelHolder[0].setText("");
                                            }
                                            if (keyHolder[0] != null) {
                                                keyHolder[0].setText(byokState.keyText);
                                            }
                                        } finally {
                                            suppressInputSync[0] = false;
                                        }
                                        syncLegacyNotice.run();
                                    });
                        });
        apiPane.addView(provBtn, new LinearLayout.LayoutParams(-1, -2));
        a.gap(apiPane, 10);

        final TextView legacyNoticeTv =
                a.text(AiAuthManager.legacyUnboundApiKeyNotice(), 12f, 0xFFF59E0B);
        legacyNoticeTv.setLineSpacing(a.dp(2f), 1f);
        legacyNoticeTv.setPadding(a.dp(10), a.dp(8), a.dp(10), a.dp(8));
        legacyNoticeTv.setBackground(
                a.bg(MobileTheme.withAlpha(0xFFF59E0B, p.isDark ? 0x24 : 0x18), 10));
        legacyNoticeHolder[0] = legacyNoticeTv;
        LinearLayout.LayoutParams lnLp = new LinearLayout.LayoutParams(-1, -2);
        lnLp.bottomMargin = a.dp(10);
        apiPane.addView(legacyNoticeTv, lnLp);

        final EditText keyInput =
                formField(
                        a,
                        apiPane,
                        "API Key（按当前服务商与接口域名独立绑定；更改网关地址将立即切换或清空对应 Key）",
                        "sk-…",
                        byokState.keyText,
                        true);
        final EditText baseInput =
                formField(
                        a,
                        apiPane,
                        "接口地址 Base URL（留空使用官方默认 HTTPS 端点；修改来源域后需确认或重填该域名 Key）",
                        AiAssistantService.defaultBaseUrl(byokState.provider),
                        byokState.customBaseUrl,
                        false);
        final EditText modelInput =
                formField(
                        a,
                        apiPane,
                        "模型名称 Model（留空使用推荐默认模型）",
                        AiAssistantService.defaultModel(byokState.provider),
                        mp.getString(Prefs.AI_MODEL, ""),
                        false);
        keyHolder[0] = keyInput;
        baseHolder[0] = baseInput;
        modelHolder[0] = modelInput;

        keyInput.addTextChangedListener(
                new TextWatcher() {
                    @Override
                    public void beforeTextChanged(
                            CharSequence s, int start, int count, int after) {}

                    @Override
                    public void onTextChanged(CharSequence s, int start, int before, int count) {}

                    @Override
                    public void afterTextChanged(Editable s) {
                        if (suppressInputSync[0]) return;
                        byokState.onKeyEdited(s == null ? "" : s.toString());
                        syncLegacyNotice.run();
                    }
                });
        baseInput.addTextChangedListener(
                new TextWatcher() {
                    @Override
                    public void beforeTextChanged(
                            CharSequence s, int start, int count, int after) {}

                    @Override
                    public void onTextChanged(CharSequence s, int start, int before, int count) {}

                    @Override
                    public void afterTextChanged(Editable s) {
                        if (suppressInputSync[0]) return;
                        boolean originChanged =
                                byokState.onBaseUrlChanged(secStore, s == null ? "" : s.toString());
                        if (originChanged && keyHolder[0] != null) {
                            suppressInputSync[0] = true;
                            try {
                                keyHolder[0].setText(byokState.keyText);
                                keyHolder[0].setSelection(byokState.keyText.length());
                            } finally {
                                suppressInputSync[0] = false;
                            }
                        }
                        syncLegacyNotice.run();
                    }
                });
        syncLegacyNotice.run();
        form.addView(apiPane, new LinearLayout.LayoutParams(-1, -2));

        // --- Pane B: Shipped 0.7.3 OAuth Mode (OpenRouter Official PKCE only) ---
        final LinearLayout oauthPane = a.vertical();
        final String[] curOAuthProv = {AiAuthManager.OAUTH_OPENROUTER};
        final EditText[] oauthModelHolder = new EditText[1];
        final MobileBottomSheet.SheetHandle[] hRef = new MobileBottomSheet.SheetHandle[1];

        final Runnable[] rebuildOAuthCards = new Runnable[1];
        final LinearLayout oauthCardsBox = a.vertical();
        oauthPane.addView(oauthCardsBox, new LinearLayout.LayoutParams(-1, -2));
        a.gap(oauthPane, 10);

        final EditText oauthModelInput =
                formField(
                        a,
                        oauthPane,
                        "OpenRouter 使用的模型名（留空使用推荐默认模型）",
                        AiAuthManager.defaultOAuthModel(AiAuthManager.OAUTH_OPENROUTER),
                        AiAuthManager.resolveOAuthModel(a, AiAuthManager.OAUTH_OPENROUTER),
                        false);
        oauthModelHolder[0] = oauthModelInput;

        TextView oauthScopeNote =
                a.text(
                        "当前版本仅开放已实证标准的 OpenRouter 官方 PKCE 登录（无需自备 Client ID）。如需使用 OpenAI / Claude / Gemini / DeepSeek / Moonshot Kimi，请切换上方「API 密钥 (BYOK)」标签接入。",
                        11.5f,
                        p.textSecondary);
        oauthScopeNote.setLineSpacing(a.dp(2f), 1f);
        oauthPane.addView(oauthScopeNote, new LinearLayout.LayoutParams(-1, -2));

        rebuildOAuthCards[0] =
                () -> {
                    oauthCardsBox.removeAllViews();
                    for (int i = 0; i < AiAuthManager.SHIPPED_OAUTH_PROVIDER_IDS.length; i++) {
                        final String provId = AiAuthManager.SHIPPED_OAUTH_PROVIDER_IDS[i];
                        final String label = AiAuthManager.SHIPPED_OAUTH_PROVIDER_LABELS[i];
                        final boolean selected = provId.equals(curOAuthProv[0]);
                        final AiAuthManager.OAuthBundle bundle =
                                AiAuthManager.loadBundle(a, provId);

                        LinearLayout card = a.vertical();
                        card.setPadding(a.dp(12), a.dp(10), a.dp(12), a.dp(10));
                        card.setBackground(
                                a.bg(
                                        selected
                                                ? MobileTheme.withAlpha(
                                                        p.accent, p.isDark ? 0x28 : 0x16)
                                                : p.bgSubtle,
                                        14));
                        LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(-1, -2);
                        if (i > 0) clp.topMargin = a.dp(8);

                        LinearLayout top = a.row();
                        top.setGravity(Gravity.CENTER_VERTICAL);
                        TextView titleTv = a.text(label, 13.5f, p.textPrimary);
                        titleTv.setTypeface(null, Typeface.BOLD);
                        top.addView(titleTv, new LinearLayout.LayoutParams(0, -2, 1f));
                        if (selected) {
                            TextView selTag = a.text("当前选用", 11f, p.accent);
                            selTag.setTypeface(null, Typeface.BOLD);
                            top.addView(selTag);
                        }
                        card.addView(top, new LinearLayout.LayoutParams(-1, -2));
                        a.gap(card, 4);

                        String subStr;
                        int subColor = p.textSecondary;
                        if (bundle != null && bundle.hasCredential()) {
                            subStr = bundle.statusSummary();
                            if (bundle.needsReauth) subColor = p.danger;
                        } else {
                            subStr = "未登录 · 官方 PKCE 浏览器一键授权，无需 Client ID，授权后直接获得个人密钥";
                        }
                        TextView stTv = a.text(subStr, 12f, subColor);
                        stTv.setLineSpacing(a.dp(2f), 1f);
                        card.addView(stTv);

                        a.gap(card, 8);
                        LinearLayout btnRow = a.row();
                        TextView loginBtn =
                                a.text(
                                        bundle != null && bundle.hasCredential()
                                                ? (bundle.needsReauth ? "重新登录" : "切换为当前")
                                                : "立即登录",
                                        12f,
                                        p.accentOnFill);
                        loginBtn.setTypeface(null, Typeface.BOLD);
                        loginBtn.setGravity(Gravity.CENTER);
                        loginBtn.setPadding(a.dp(12), a.dp(7), a.dp(12), a.dp(7));
                        loginBtn.setBackground(MobileTheme.accentPillBg(a, 10));
                        MobileMotion.bindPress(loginBtn, 0.94f);
                        loginBtn.setOnClickListener(
                                v -> {
                                    curOAuthProv[0] = provId;
                                    AiAuthManager.setActiveOAuthProvider(a, provId);
                                    if (oauthModelHolder[0] != null) {
                                        oauthModelHolder[0].setHint(
                                                AiAuthManager.defaultOAuthModel(provId));
                                        oauthModelHolder[0].setText(
                                                AiAuthManager.resolveOAuthModel(a, provId));
                                    }
                                    if (bundle != null
                                            && bundle.hasCredential()
                                            && !bundle.needsReauth) {
                                        AiAuthManager.setAuthMode(a, AiAuthManager.AUTH_MODE_OAUTH);
                                        rebuildOAuthCards[0].run();
                                        a.toast("已切换为：" + label);
                                        return;
                                    }
                                    AiAssistantService.ResultCallback<AiAuthManager.OAuthBundle>
                                            doneCb =
                                                    b -> {
                                                        curOAuthProv[0] = provId;
                                                        curMode[0] = AiAuthManager.AUTH_MODE_OAUTH;
                                                        rebuildOAuthCards[0].run();
                                                        reloadPreservingScroll(shell, sv);
                                                    };
                                    AiAuthManager.startOpenRouterSignIn(a, doneCb);
                                });
                        btnRow.addView(loginBtn, new LinearLayout.LayoutParams(-2, -2));

                        if (bundle != null && bundle.hasCredential()) {
                            TextView signOutBtn = a.text("退出登录", 12f, p.danger);
                            signOutBtn.setTypeface(null, Typeface.BOLD);
                            signOutBtn.setPadding(a.dp(12), a.dp(7), a.dp(12), a.dp(7));
                            MobileMotion.bindPress(signOutBtn, 0.94f);
                            signOutBtn.setOnClickListener(
                                    v -> {
                                        AiAuthManager.signOutOAuth(a, provId);
                                        a.toast("已退出 " + label);
                                        rebuildOAuthCards[0].run();
                                        reloadPreservingScroll(shell, sv);
                                    });
                            LinearLayout.LayoutParams soLp = new LinearLayout.LayoutParams(-2, -2);
                            soLp.leftMargin = a.dp(8);
                            btnRow.addView(signOutBtn, soLp);
                        }
                        card.addView(btnRow);
                        oauthCardsBox.addView(card, clp);
                    }
                };
        rebuildOAuthCards[0].run();
        form.addView(oauthPane, new LinearLayout.LayoutParams(-1, -2));

        final Runnable syncModeUi =
                () -> {
                    boolean isOAuth = AiAuthManager.AUTH_MODE_OAUTH.equals(curMode[0]);
                    apiTabBtn.setBackground(!isOAuth ? MobileTheme.accentPillBg(a, 10) : null);
                    apiTabBtn.setTextColor(!isOAuth ? p.accentOnFill : p.textSecondary);
                    oauthTabBtn.setBackground(isOAuth ? MobileTheme.accentPillBg(a, 10) : null);
                    oauthTabBtn.setTextColor(isOAuth ? p.accentOnFill : p.textSecondary);
                    apiPane.setVisibility(isOAuth ? View.GONE : View.VISIBLE);
                    oauthPane.setVisibility(isOAuth ? View.VISIBLE : View.GONE);
                };
        apiTabBtn.setOnClickListener(
                v -> {
                    curMode[0] = AiAuthManager.AUTH_MODE_API_KEY;
                    AiAuthManager.setAuthMode(a, AiAuthManager.AUTH_MODE_API_KEY);
                    syncModeUi.run();
                    syncLegacyNotice.run();
                });
        oauthTabBtn.setOnClickListener(
                v -> {
                    curMode[0] = AiAuthManager.AUTH_MODE_OAUTH;
                    rebuildOAuthCards[0].run();
                    syncModeUi.run();
                });
        syncModeUi.run();

        final java.util.concurrent.atomic.AtomicBoolean persistOk =
                new java.util.concurrent.atomic.AtomicBoolean(false);
        final Runnable persist =
                () -> {
                    persistOk.set(false);
                    if (AiAuthManager.AUTH_MODE_OAUTH.equals(curMode[0])) {
                        AiAuthManager.setAuthMode(a, AiAuthManager.AUTH_MODE_OAUTH);
                        AiAuthManager.setActiveOAuthProvider(a, curOAuthProv[0]);
                        AiAuthManager.saveOAuthModel(
                                a, curOAuthProv[0], oauthModelInput.getText().toString().trim());
                        AiAuthManager.OAuthBundle b = AiAuthManager.loadBundle(a, curOAuthProv[0]);
                        mp.edit()
                                .putBoolean(
                                        Prefs.AI_ENABLED,
                                        b != null && b.hasCredential() && !b.needsReauth)
                                .apply();
                        persistOk.set(true);
                    } else {
                        String rawBase = baseInput.getText().toString().trim();
                        if (byokState.onBaseUrlChanged(secStore, rawBase)) {
                            suppressInputSync[0] = true;
                            try {
                                keyInput.setText(byokState.keyText);
                            } finally {
                                suppressInputSync[0] = false;
                            }
                        } else {
                            byokState.onKeyEdited(keyInput.getText().toString().trim());
                        }
                        try {
                            String safeCustomBase = byokState.commitToStore(secStore, authStore);
                            String effBase = byokState.effectiveBaseUrl();
                            String keyVal =
                                    byokState.keyText == null ? "" : byokState.keyText.trim();
                            mp.edit()
                                    .putBoolean(
                                            Prefs.AI_ENABLED,
                                            !keyVal.isEmpty()
                                                    || ("ollama".equals(byokState.provider)
                                                            && !effBase.isEmpty()))
                                    .putString(Prefs.AI_PROVIDER, byokState.provider)
                                    .putString(Prefs.AI_BASE_URL, safeCustomBase)
                                    .putString(
                                            Prefs.AI_MODEL, modelInput.getText().toString().trim())
                                    .apply();
                            syncLegacyNotice.run();
                            persistOk.set(true);
                        } catch (Exception ex) {
                            a.toast(AiAuthManager.sanitizeLogBody(a.message(ex)));
                        }
                    }
                };

        LinearLayout footerRow = a.row();
        footerRow.setGravity(Gravity.CENTER_VERTICAL);
        TextView testBtn =
                buildSheetActionPill(
                        a,
                        p,
                        "测试连接",
                        false,
                        () -> {
                            persist.run();
                            if (!persistOk.get()) return;
                            a.toast("正在测试 AI 模型连通性…");
                            AiAssistantService.testConnectionAsync(a, a::toast);
                        });
        TextView saveBtn =
                buildSheetActionPill(
                        a,
                        p,
                        "保存启用",
                        true,
                        () -> {
                            persist.run();
                            if (!persistOk.get()) return;
                            if (hRef[0] != null) hRef[0].dismiss();
                            a.toast("AI 认证中心配置已保存");
                            reloadPreservingScroll(shell, sv);
                        });
        LinearLayout.LayoutParams tlp = new LinearLayout.LayoutParams(0, a.dp(44), 1f);
        tlp.rightMargin = a.dp(8);
        footerRow.addView(testBtn, tlp);
        footerRow.addView(saveBtn, new LinearLayout.LayoutParams(0, a.dp(44), 1.3f));
        a.gap(form, 12);
        form.addView(footerRow, new LinearLayout.LayoutParams(-1, -2));

        hRef[0] =
                MobileBottomSheet.showHandle(
                        a,
                        "AI 认证中心",
                        "支持 BYOK API Key 与 OpenRouter 官方账号登录 (PKCE)",
                        null,
                        null,
                        form,
                        true);
    }

    private static void editFullscreenGestures(MainActivity a) {
        String[] regions = {"左侧", "中央", "右侧"};
        String[] keys = {"left", "center", "right"};
        String[] actions = {
            "play_pause", "back_10s", "forward_10s", "controls", "fullscreen", "none", "speed"
        };
        String[] labels = {"播放 / 暂停", "后退 10 秒", "前进 10 秒", "显示 / 隐藏控制栏", "切换横竖屏", "关闭", "按住加速"};
        String[] options = new String[6];
        for (int i = 0; i < options.length; i++)
            options[i] = regions[i % 3] + (i < 3 ? "双击" : "长按");
        MobileBottomSheet.showPicker(
                a,
                "全屏分区手势",
                "选择要设置的区域",
                options,
                -1,
                i -> {
                    boolean hold = i >= 3;
                    String key = "gesture_" + (hold ? "hold_" : "tap_") + keys[i % 3];
                    String[] names = new String[(hold ? actions.length : actions.length - 1) + 1];
                    names[0] = "使用默认设置";
                    System.arraycopy(labels, 0, names, 1, names.length - 1);
                    String current = a.mobilePrefs().getString(key, "");
                    int selected = java.util.Arrays.asList(actions).indexOf(current) + 1;
                    MobileBottomSheet.showPicker(
                            a,
                            options[i],
                            "选择快捷操作",
                            names,
                            selected,
                            j -> {
                                SharedPreferences.Editor ed = a.mobilePrefs().edit();
                                if (j == 0) ed.remove(key);
                                else ed.putString(key, actions[j - 1]);
                                ed.apply();
                                a.toast(options[i] + " · " + names[j]);
                            });
                });
    }

    private static void showTrackingAccountsDialog(
            final MobileRootShell shell, final ScrollView sv) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final SharedPreferences sec = a.secretsPrefs();
        LinearLayout form = a.vertical();
        form.setPadding(a.dp(2), a.dp(4), a.dp(2), a.dp(4));

        // 1. Trakt OAuth 2.0 Device Code One-Click Binding Section
        LinearLayout traktBox = a.vertical();
        traktBox.setPadding(a.dp(13), a.dp(12), a.dp(13), a.dp(12));
        traktBox.setBackground(MobileTheme.subtleBg(a, 14));

        String savedTraktUser = sec.getString(Prefs.SECRET_TRAKT_USERNAME, "").trim();
        String savedTraktTok =
                TrackingRatingService.sanitizeTraktToken(
                        sec.getString(Prefs.SECRET_TRAKT_TOKEN, ""));
        boolean isTraktOauthBound = !savedTraktTok.isEmpty();

        LinearLayout traktHead = a.row();
        traktHead.setGravity(Gravity.CENTER_VERTICAL);
        TextView traktTitle = a.text("Trakt 追剧绑定", 14.5f, p.textPrimary);
        traktTitle.setTypeface(null, Typeface.BOLD);
        traktHead.addView(traktTitle, new LinearLayout.LayoutParams(0, -2, 1f));

        final TextView traktStatusTv =
                a.text(
                        isTraktOauthBound
                                ? (savedTraktUser.isEmpty()
                                        ? "已授权"
                                        : ("已绑定 @" + savedTraktUser))
                                : "未绑定",
                        11.8f,
                        isTraktOauthBound ? p.success : p.textSecondary);
        traktStatusTv.setTypeface(null, Typeface.BOLD);
        traktHead.addView(traktStatusTv);
        traktBox.addView(traktHead, new LinearLayout.LayoutParams(-1, -2));

        TextView traktGuide =
                a.text(
                        "在 trakt.tv/oauth/applications 创建应用（Redirect URI 填 urn:ietf:wg:oauth:2.0:oob），填入 Client ID 后点击下方「一键设备码授权绑定」即可在网页端输入 8 位授权码完成绑定。",
                        11.5f,
                        p.textSecondary);
        traktGuide.setLineSpacing(a.dp(2f), 1.02f);
        traktGuide.setPadding(0, a.dp(5), 0, a.dp(8));
        traktBox.addView(traktGuide);

        final EditText traktClient =
                formField(
                        a,
                        traktBox,
                        "Trakt Client ID",
                        "64 位十六进制 Client ID",
                        sec.getString(Prefs.SECRET_TRAKT_CLIENT_ID, ""),
                        false);
        final EditText traktSecret =
                formField(
                        a,
                        traktBox,
                        "Trakt Client Secret（推荐，用于自动兑换与续期 Token）",
                        "64 位十六进制 Client Secret",
                        sec.getString(Prefs.SECRET_TRAKT_CLIENT_SECRET, ""),
                        true);
        final EditText traktToken =
                formField(
                        a,
                        traktBox,
                        "Access Token（设备码绑定后自动填入，也可手动粘贴）",
                        "授权成功后自动写入",
                        savedTraktTok,
                        true);

        final MobileBottomSheet.SheetHandle[] hRef = new MobileBottomSheet.SheetHandle[1];
        LinearLayout traktBtnRow = a.row();
        traktBtnRow.setGravity(Gravity.CENTER_VERTICAL);

        View deviceAuthBtn =
                buildSheetActionPill(
                        a,
                        p,
                        "一键设备码授权绑定",
                        true,
                        () -> {
                            String cid =
                                    TrackingRatingService.sanitizeTraktClientId(
                                            traktClient.getText().toString());
                            String csec =
                                    TrackingRatingService.sanitizeTraktToken(
                                            traktSecret.getText().toString());
                            if (cid.length() < 16) {
                                a.toast("请先填写有效的 Trakt Client ID");
                                return;
                            }
                            sec.edit()
                                    .putString(Prefs.SECRET_TRAKT_CLIENT_ID, cid)
                                    .putString(Prefs.SECRET_TRAKT_CLIENT_SECRET, csec)
                                    .apply();
                            a.toast("正在向 Trakt 请求设备授权码…");
                            TrackingRatingService.requestTraktDeviceCodeAsync(
                                    a,
                                    cid,
                                    dc -> {
                                        if (!dc.ok) {
                                            a.toast(dc.errorMessage);
                                            return;
                                        }
                                        showTraktDeviceCodeActivationSheet(
                                                a,
                                                p,
                                                cid,
                                                csec,
                                                dc,
                                                pollRes -> {
                                                    String latestTok =
                                                            sec.getString(
                                                                    Prefs.SECRET_TRAKT_TOKEN, "");
                                                    traktToken.setText(latestTok);
                                                    traktStatusTv.setText(
                                                            pollRes.username.isEmpty()
                                                                    ? "已授权"
                                                                    : ("已绑定 @"
                                                                            + pollRes.username));
                                                    traktStatusTv.setTextColor(p.success);
                                                    reloadPreservingScroll(shell, sv);
                                                });
                                    });
                        });
        LinearLayout.LayoutParams daLp = new LinearLayout.LayoutParams(0, a.dp(40), 1.35f);
        daLp.rightMargin = a.dp(8);
        traktBtnRow.addView(deviceAuthBtn, daLp);

        View testTraktBtn =
                buildSheetActionPill(
                        a,
                        p,
                        "验证连接",
                        false,
                        () -> {
                            String cid = traktClient.getText().toString();
                            String csec = traktSecret.getText().toString();
                            String tok = traktToken.getText().toString();
                            a.toast("正在验证 Trakt 连接…");
                            TrackingRatingService.verifyTraktConnectionAsync(
                                    a,
                                    cid,
                                    csec,
                                    tok,
                                    vr -> {
                                        a.toast(vr.message);
                                        if (vr.ok && vr.oauthAuthorized) {
                                            traktStatusTv.setText(
                                                    vr.username.isEmpty()
                                                            ? "已授权"
                                                            : ("已绑定 @" + vr.username));
                                            traktStatusTv.setTextColor(p.success);
                                            reloadPreservingScroll(shell, sv);
                                        }
                                    });
                        });
        traktBtnRow.addView(testTraktBtn, new LinearLayout.LayoutParams(0, a.dp(40), 0.85f));
        traktBox.addView(traktBtnRow, new LinearLayout.LayoutParams(-1, -2));

        if (isTraktOauthBound) {
            a.gap(traktBox, 6);
            TextView unbindTv = a.text("解除当前 Trakt 授权", 11.8f, p.danger);
            unbindTv.setTypeface(null, Typeface.BOLD);
            unbindTv.setGravity(Gravity.CENTER);
            unbindTv.setPadding(0, a.dp(5), 0, a.dp(2));
            unbindTv.setOnClickListener(
                    v -> {
                        sec.edit()
                                .remove(Prefs.SECRET_TRAKT_TOKEN)
                                .remove(Prefs.SECRET_TRAKT_REFRESH_TOKEN)
                                .remove(Prefs.SECRET_TRAKT_USERNAME)
                                .remove(Prefs.SECRET_TRAKT_EXPIRES_AT)
                                .apply();
                        traktToken.setText("");
                        traktStatusTv.setText("未绑定");
                        traktStatusTv.setTextColor(p.textSecondary);
                        a.toast("已清除本机 Trakt 授权令牌");
                        reloadPreservingScroll(shell, sv);
                    });
            traktBox.addView(unbindTv, new LinearLayout.LayoutParams(-1, -2));
        }

        form.addView(traktBox, new LinearLayout.LayoutParams(-1, -2));
        a.gap(form, 12);

        // 2. Bangumi & Douban Optional Sync Fields
        final EditText bgmUser =
                formField(
                        a,
                        form,
                        "Bangumi 用户名 / UID（同步「在看」番剧列表）",
                        "例如：sai",
                        sec.getString(Prefs.SECRET_BANGUMI_USERNAME, ""),
                        false);
        final EditText bgmToken =
                formField(
                        a,
                        form,
                        "Bangumi Access Token（可选，读取私有收藏需要）",
                        "Bearer Token",
                        sec.getString(Prefs.SECRET_BANGUMI_TOKEN, ""),
                        true);
        final EditText doubanCookie =
                formField(
                        a,
                        form,
                        "豆瓣 Cookie（可选，用于同步豆瓣个人在看与想看）",
                        "dbcl2=…",
                        sec.getString(Prefs.SECRET_DOUBAN_COOKIE, ""),
                        true);

        Runnable onSave =
                () -> {
                    String cleanCid =
                            TrackingRatingService.sanitizeTraktClientId(
                                    traktClient.getText().toString());
                    String cleanSec =
                            TrackingRatingService.sanitizeTraktToken(
                                    traktSecret.getText().toString());
                    String cleanTok =
                            TrackingRatingService.sanitizeTraktToken(
                                    traktToken.getText().toString());
                    SharedPreferences.Editor ed =
                            sec.edit()
                                    .putString(Prefs.SECRET_TRAKT_CLIENT_ID, cleanCid)
                                    .putString(Prefs.SECRET_TRAKT_CLIENT_SECRET, cleanSec)
                                    .putString(Prefs.SECRET_TRAKT_TOKEN, cleanTok)
                                    .putString(
                                            Prefs.SECRET_BANGUMI_USERNAME,
                                            bgmUser.getText().toString().trim())
                                    .putString(
                                            Prefs.SECRET_BANGUMI_TOKEN,
                                            bgmToken.getText().toString().trim())
                                    .putString(
                                            Prefs.SECRET_DOUBAN_COOKIE,
                                            doubanCookie.getText().toString().trim());
                    if (cleanTok.isEmpty()) {
                        ed.remove(Prefs.SECRET_TRAKT_USERNAME);
                        ed.remove(Prefs.SECRET_TRAKT_REFRESH_TOKEN);
                        ed.remove(Prefs.SECRET_TRAKT_EXPIRES_AT);
                    }
                    ed.apply();
                    if (hRef[0] != null) hRef[0].dismiss();
                    a.toast("追剧账号配置已保存");
                    reloadPreservingScroll(shell, sv);
                };
        a.gap(form, 4);
        form.addView(
                buildSheetActionPill(a, p, "保存追剧账号配置", true, onSave),
                new LinearLayout.LayoutParams(-1, a.dp(44)));

        hRef[0] =
                MobileBottomSheet.showHandle(
                        a, "追剧账号配置", "支持 Trakt 设备码一键授权与 Bangumi 日历同步", "保存", onSave, form, true);
    }

    private static void showTraktDeviceCodeActivationSheet(
            final MainActivity a,
            final MobileTheme.Palette p,
            final String clientId,
            final String clientSecret,
            final TrackingRatingService.TraktDeviceCodeResult dc,
            final TrackingRatingService.Callback<TrackingRatingService.TraktPollResult> onAuthorized) {
        try {
            android.content.ClipboardManager cm =
                    (android.content.ClipboardManager)
                            a.getSystemService(android.content.Context.CLIPBOARD_SERVICE);
            if (cm != null) {
                cm.setPrimaryClip(
                        android.content.ClipData.newPlainText("Trakt Device Code", dc.userCode));
            }
        } catch (Throwable ignored) {
        }

        LinearLayout box = a.vertical();
        box.setGravity(Gravity.CENTER_HORIZONTAL);
        box.setPadding(a.dp(8), a.dp(8), a.dp(8), a.dp(8));

        TextView tip =
                a.text(
                        "授权码已自动复制！点击下方按钮打开浏览器登录 Trakt 并输入此 8 位设备码，授权完成后本窗口将自动完成绑定：",
                        12.5f,
                        p.textSecondary);
        tip.setLineSpacing(a.dp(2.5f), 1.02f);
        tip.setGravity(Gravity.CENTER);
        box.addView(tip, new LinearLayout.LayoutParams(-1, -2));
        a.gap(box, 14);

        TextView codeTv = a.text(dc.userCode, 28f, p.accent);
        codeTv.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
        codeTv.setGravity(Gravity.CENTER);
        codeTv.setPadding(a.dp(24), a.dp(14), a.dp(24), a.dp(14));
        codeTv.setBackground(MobileTheme.subtleBg(a, 16));
        if (Build.VERSION.SDK_INT >= 21) {
            codeTv.setLetterSpacing(0.14f);
        }
        box.addView(codeTv, new LinearLayout.LayoutParams(-2, -2));
        a.gap(box, 10);

        final TextView pollStateTv = a.text("正在等待网页端确认授权…", 12f, p.textSecondary);
        pollStateTv.setGravity(Gravity.CENTER);
        box.addView(pollStateTv, new LinearLayout.LayoutParams(-1, -2));
        a.gap(box, 14);

        final String verifyDisplay =
                dc.verificationUrl.isEmpty()
                        ? "Trakt 激活页"
                        : dc.verificationUrl.replace("https://", "");
        View openBrowserBtn =
                buildSheetActionPill(
                        a,
                        p,
                        "复制授权码" + (dc.verificationUrl.isEmpty() ? "" : "并打开 " + verifyDisplay),
                        true,
                        () -> {
                            try {
                                android.content.ClipboardManager cm =
                                        (android.content.ClipboardManager)
                                                a.getSystemService(
                                                        android.content.Context.CLIPBOARD_SERVICE);
                                if (cm != null) {
                                    cm.setPrimaryClip(
                                            android.content.ClipData.newPlainText(
                                                    "Trakt Device Code", dc.userCode));
                                }
                                if (!dc.verificationUrl.isEmpty()) {
                                    android.content.Intent intent =
                                            new android.content.Intent(
                                                    android.content.Intent.ACTION_VIEW,
                                                    android.net.Uri.parse(dc.verificationUrl));
                                    a.startActivity(intent);
                                } else {
                                    a.toast("已复制授权码 " + dc.userCode);
                                }
                            } catch (Throwable err) {
                                a.toast("已复制授权码，请手动在浏览器打开 " + verifyDisplay);
                            }
                        });
        box.addView(openBrowserBtn, new LinearLayout.LayoutParams(-1, a.dp(44)));

        final boolean[] active = {true};
        final MobileBottomSheet.SheetHandle handle =
                MobileBottomSheet.showHandle(
                        a, "Trakt 设备码授权", "无需手动抓包 Token · 网页确认即刻绑定", null, null, box, true);
        handle.dialog.setOnDismissListener(d -> active[0] = false);

        final long deadlineMs = System.currentTimeMillis() + dc.expiresInSec * 1000L;
        final int[] pollIntervalSec = {Math.max(4, dc.intervalSec)};
        final Runnable[] scheduleNext = {null};
        scheduleNext[0] =
                () -> {
                    if (!active[0] || a.isFinishing()) return;
                    if (System.currentTimeMillis() >= deadlineMs) {
                        active[0] = false;
                        pollStateTv.setText("授权码已过期，请关闭后重新获取");
                        pollStateTv.setTextColor(p.danger);
                        return;
                    }
                    a.ui.postDelayed(
                            () -> {
                                if (!active[0] || a.isFinishing()) return;
                                TrackingRatingService.pollTraktDeviceTokenStepAsync(
                                        a,
                                        clientId,
                                        clientSecret,
                                        dc.deviceCode,
                                        res -> {
                                            if (!active[0] || a.isFinishing()) return;
                                            if (res.status
                                                    == TrackingRatingService.TraktPollResult
                                                            .STATUS_AUTHORIZED) {
                                                active[0] = false;
                                                handle.dismiss();
                                                a.toast(res.message);
                                                if (onAuthorized != null) {
                                                    onAuthorized.onResult(res);
                                                }
                                            } else if (res.status
                                                    == TrackingRatingService.TraktPollResult
                                                            .STATUS_FAILED) {
                                                active[0] = false;
                                                pollStateTv.setText(res.message);
                                                pollStateTv.setTextColor(p.danger);
                                                a.toast(res.message);
                                            } else {
                                                if (res.status
                                                        == TrackingRatingService.TraktPollResult
                                                                .STATUS_SLOW_DOWN) {
                                                    pollIntervalSec[0] =
                                                            Math.min(15, pollIntervalSec[0] + 3);
                                                }
                                                scheduleNext[0].run();
                                            }
                                        });
                            },
                            pollIntervalSec[0] * 1000L);
                };
        scheduleNext[0].run();
    }

    private static void showOnlineSubtitleCredentialDialog(
            final MobileRootShell shell, final ScrollView sv) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final SharedPreferences sec = a.secretsPrefs();
        LinearLayout form = a.vertical();
        form.setPadding(a.dp(2), a.dp(4), a.dp(2), a.dp(4));

        TextView note =
                a.text(
                        "SubHD 免密钥可用；下方填写个人免费 Token 可启用射手网与 OpenSubtitles 在线检索。",
                        12f,
                        p.textSecondary);
        note.setLineSpacing(a.dp(2f), 1f);
        form.addView(note);
        a.gap(form, 10);

        final EditText assrt =
                formField(
                        a,
                        form,
                        "射手网(伪) Assrt API Token (assrt.net 个人中心获取)",
                        "32位 Token",
                        sec.getString(Prefs.SECRET_ASSRT_TOKEN, ""),
                        true);
        final EditText osKey =
                formField(
                        a,
                        form,
                        "OpenSubtitles REST v1 API Key (opensubtitles.com)",
                        "API Key",
                        sec.getString(Prefs.SECRET_OPENSUBTITLES_KEY, ""),
                        true);

        final MobileBottomSheet.SheetHandle[] hRef = new MobileBottomSheet.SheetHandle[1];
        Runnable onSave =
                () -> {
                    sec.edit()
                            .putString(Prefs.SECRET_ASSRT_TOKEN, assrt.getText().toString().trim())
                            .putString(
                                    Prefs.SECRET_OPENSUBTITLES_KEY,
                                    osKey.getText().toString().trim())
                            .apply();
                    if (hRef[0] != null) hRef[0].dismiss();
                    a.toast("在线字幕凭据已保存在本机");
                    reloadPreservingScroll(shell, sv);
                };
        a.gap(form, 4);
        form.addView(
                buildSheetActionPill(a, p, "保存凭据", true, onSave),
                new LinearLayout.LayoutParams(-1, a.dp(44)));

        hRef[0] =
                MobileBottomSheet.showHandle(
                        a, "在线字幕站凭据", "仅保存在本机，用于解锁射手网与 OpenSubtitles", "保存", onSave, form, true);
    }

    private static void showDanmakuSourcesDialog(final MobileRootShell shell, final ScrollView sv) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final List<OnlineSubtitleDanmakuService.DanmakuSource> list =
                OnlineSubtitleDanmakuService.loadDanmakuSources(a);
        final MobileBottomSheet.SheetHandle[] hRef = new MobileBottomSheet.SheetHandle[1];
        LinearLayout box = a.vertical();
        box.setPadding(a.dp(2), a.dp(4), a.dp(2), a.dp(4));

        if (list.isEmpty()) {
            box.addView(a.text("尚未添加自定义 LogVar 兼容弹幕源（默认使用弹弹Play 搜索接口）。", 12.5f, p.textSecondary));
        } else {
            for (int i = 0; i < list.size(); i++) {
                final int idx = i;
                final OnlineSubtitleDanmakuService.DanmakuSource s = list.get(i);
                LinearLayout r = a.row();
                r.setGravity(Gravity.CENTER_VERTICAL);
                r.setPadding(a.dp(12), a.dp(9), a.dp(10), a.dp(9));
                r.setBackground(MobileTheme.subtleBg(a, 12));
                String lat =
                        s.latencyMs > 0
                                ? (s.latencyMs >= 9999 ? "超时" : (s.latencyMs + "ms"))
                                : "未测速";
                LinearLayout col = a.vertical();
                TextView nameTv = a.text((i + 1) + ". " + s.name + " · " + lat, 13f, p.textPrimary);
                nameTv.setTypeface(null, Typeface.BOLD);
                col.addView(nameTv);
                TextView urlTv = a.text(s.baseUrl, 11.5f, p.textSecondary);
                urlTv.setSingleLine(true);
                urlTv.setEllipsize(TextUtils.TruncateAt.MIDDLE);
                col.addView(urlTv);
                r.addView(col, new LinearLayout.LayoutParams(0, -2, 1f));

                TextView del = a.text("删除", 12.5f, p.danger);
                del.setTypeface(null, Typeface.BOLD);
                del.setPadding(a.dp(10), a.dp(6), a.dp(6), a.dp(6));
                MobileMotion.bindPress(del, 0.92f);
                del.setOnClickListener(
                        v ->
                                MobileBottomSheet.showConfirm(
                                        a,
                                        "删除该弹幕源？",
                                        "将移除自定义弹幕源“" + s.name + "”，不影响内置弹弹Play 接口。",
                                        "删除弹幕源",
                                        true,
                                        () -> {
                                            if (idx >= 0 && idx < list.size()) {
                                                list.remove(idx);
                                                OnlineSubtitleDanmakuService.saveDanmakuSources(
                                                        a, list);
                                            }
                                            if (hRef[0] != null) {
                                                hRef[0].dismiss();
                                            }
                                            a.toast("已删除弹幕源");
                                            reloadPreservingScroll(shell, sv);
                                        }));
                r.addView(del);
                LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
                lp.bottomMargin = a.dp(6);
                box.addView(r, lp);
            }
        }
        a.gap(box, 10);
        final EditText nameIn = formField(a, box, "新增弹幕源名称", "例如：自建弹幕库", "", false);
        final EditText urlIn =
                formField(
                        a, box, "弹幕 API 根地址 (兼容 /api/v2/search/episodes)", "https://…", "", false);

        Runnable onBenchmark =
                () -> {
                    a.toast("正在并发测速全部弹幕源…");
                    OnlineSubtitleDanmakuService.benchmarkDanmakuSourcesAsync(
                            a,
                            sorted -> {
                                if (hRef[0] != null) hRef[0].dismiss();
                                a.toast("已按响应延迟从快到慢完成自动排序");
                                reloadPreservingScroll(shell, sv);
                            });
                };
        Runnable onAdd =
                () -> {
                    String u =
                            DanmuSourceManager.normalizeServiceOrigin(
                                    urlIn.getText().toString().trim());
                    if (u == null || u.isEmpty()) {
                        a.toast("请输入有效的 HTTP / HTTPS 弹幕源地址（保留端口与 /dm 等子路径）");
                        return;
                    }
                    String n = nameIn.getText().toString().trim();
                    DanmuSourceManager.addOrUpdateSource(
                            a, n.isEmpty() ? DanmuSourceManager.defaultSourceName(u) : n, u, -1L);
                    if (hRef[0] != null) hRef[0].dismiss();
                    a.toast("已添加弹幕源（设置与自动播放已同步）");
                    reloadPreservingScroll(shell, sv);
                };
        Runnable onDiscover =
                () -> {
                    if (hRef[0] != null) hRef[0].dismiss();
                    DanmuSourceManager.showDiscoverAndAddServiceSheet(
                            a, () -> reloadPreservingScroll(shell, sv));
                };

        box.addView(
                buildSheetActionPill(a, p, "搜索并添加新弹幕源（探测端口与子路径）", false, onDiscover),
                new LinearLayout.LayoutParams(-1, a.dp(42)));
        a.gap(box, 8);
        LinearLayout footerRow = a.row();
        footerRow.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout.LayoutParams blp = new LinearLayout.LayoutParams(0, a.dp(44), 1f);
        blp.rightMargin = a.dp(8);
        footerRow.addView(buildSheetActionPill(a, p, "一键测速排序", false, onBenchmark), blp);
        footerRow.addView(
                buildSheetActionPill(a, p, "添加弹幕源", true, onAdd),
                new LinearLayout.LayoutParams(0, a.dp(44), 1.2f));
        a.gap(box, 4);
        box.addView(footerRow, new LinearLayout.LayoutParams(-1, -2));

        hRef[0] =
                MobileBottomSheet.showHandle(
                        a, "弹幕源管理与测速", "支持自定义 LogVar 兼容弹幕源并自动择优排序", null, null, box, true);
    }

    private static void showArtisticWatermarkConfigSheet(
            final MobileRootShell shell, final ScrollView sv) {
        final MainActivity a = shell.a;
        LinearLayout content =
                PlaybackControls.buildArtisticWatermarkConfigContent(a, false, "MARCO 影院", null);
        MobileBottomSheet.SheetHandle handle =
                MobileBottomSheet.showHandle(
                        a, "播放页透明艺术字", "自定义常显 / 渐隐 / 不显、角落位置与线性大小", null, null, content, true);
        if (handle != null && handle.dialog != null) {
            handle.dialog.setOnDismissListener(d -> reloadPreservingScroll(shell, sv));
        }
    }

    private static void showCornerHudConfigSheet(final MobileRootShell shell, final ScrollView sv) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final int[] mask = {
            a.mobilePrefs().getInt(Prefs.PLAYER_CORNER_HUD, 7)
                    & MobilePlayerOverlay.REAL_CORNER_HUD_MASK
        };
        final int[] flags = {
            Prefs.HUD_CLOCK, Prefs.HUD_PROGRESS, Prefs.HUD_BATTERY, Prefs.HUD_NET_SPEED
        };
        final int[] icons = {
            MobileIcons.IC_TIMER, MobileIcons.IC_PLAY, MobileIcons.IC_BATTERY, MobileIcons.IC_SPEED
        };
        final int[] tints = {TINT_BLUE, TINT_VIOLET, TINT_GREEN, TINT_TEAL};
        final String[] names = {
            "电视同款时间 (HH:mm)", "播放时间进度 (00:00 / 00:00)", "实时电池电量 (%)", "实时网速 (KB/s · MB/s)"
        };

        final UiWidgets.IosSwitchView[] masterSwRef = new UiWidgets.IosSwitchView[1];
        final UiWidgets.IosSwitchView[] subSwRefs = new UiWidgets.IosSwitchView[flags.length];
        final View[] previewRowRef = new View[1];
        final TextView[] previewProgressRef = new TextView[1];
        final View[] previewSep0Ref = new View[1];
        final TextView[] previewSpeedRef = new TextView[1];
        final View[] previewSep1Ref = new View[1];
        final View[] previewBatSlotRef = new View[1];
        final MobileIcons.IconView[] previewBatIcRef = new MobileIcons.IconView[1];
        final TextView[] previewBatTvRef = new TextView[1];
        final View[] previewSep2Ref = new View[1];
        final TextView[] previewClockRef = new TextView[1];
        final TextView[] previewEmptyRef = new TextView[1];

        final Runnable updatePreviewPillText =
                () -> {
                    if (previewRowRef[0] == null) return;
                    boolean showProg = (mask[0] & Prefs.HUD_PROGRESS) != 0;
                    boolean showNet = (mask[0] & Prefs.HUD_NET_SPEED) != 0;
                    boolean showBat = (mask[0] & Prefs.HUD_BATTERY) != 0;
                    boolean showClk = (mask[0] & Prefs.HUD_CLOCK) != 0;
                    boolean any = showProg || showNet || showBat || showClk;
                    previewEmptyRef[0].setVisibility(any ? View.GONE : View.VISIBLE);
                    previewProgressRef[0].setVisibility(showProg ? View.VISIBLE : View.GONE);
                    previewSep0Ref[0].setVisibility(
                            showProg && (showNet || showBat || showClk) ? View.VISIBLE : View.GONE);
                    previewSpeedRef[0].setVisibility(showNet ? View.VISIBLE : View.GONE);
                    previewSep1Ref[0].setVisibility(
                            showNet && (showBat || showClk) ? View.VISIBLE : View.GONE);
                    if (previewBatSlotRef[0] != null) {
                        previewBatSlotRef[0].setVisibility(showBat ? View.VISIBLE : View.GONE);
                    }
                    previewBatIcRef[0].setVisibility(showBat ? View.VISIBLE : View.GONE);
                    previewBatTvRef[0].setVisibility(showBat ? View.VISIBLE : View.GONE);
                    previewSep2Ref[0].setVisibility(showBat && showClk ? View.VISIBLE : View.GONE);
                    previewClockRef[0].setVisibility(showClk ? View.VISIBLE : View.GONE);
                };

        final Runnable persistMaskAndSync =
                () -> {
                    int m = mask[0] & MobilePlayerOverlay.REAL_CORNER_HUD_MASK;
                    boolean followHide =
                            a.mobilePrefs()
                                    .getBoolean(Prefs.PLAYER_CORNER_HUD_FOLLOW_CONTROLS, false);
                    android.content.SharedPreferences.Editor ed =
                            a.mobilePrefs().edit().putInt(Prefs.PLAYER_CORNER_HUD, m);
                    if (m != 0) {
                        ed.putInt(Prefs.PLAYER_CORNER_HUD_SAVED_MASK, m);
                    }
                    ed.apply();
                    boolean clockOn = !followHide && (m & Prefs.HUD_CLOCK) != 0;
                    a.prefs.edit().putBoolean(Prefs.PLAYER_ALWAYS_SHOW_CLOCK, clockOn).apply();
                    boolean animate = !MobileMotion.isReduced(a);
                    if (masterSwRef[0] != null && masterSwRef[0].isChecked() != (m != 0)) {
                        masterSwRef[0].setChecked(m != 0, animate);
                    }
                    for (int idx = 0; idx < flags.length; idx++) {
                        boolean bitOn = (m & flags[idx]) != 0;
                        if (subSwRefs[idx] != null && subSwRefs[idx].isChecked() != bitOn) {
                            subSwRefs[idx].setChecked(bitOn, animate);
                        }
                    }
                    updatePreviewPillText.run();
                    if (a.mobilePlayerOverlay != null) {
                        a.mobilePlayerOverlay.syncControlsVisibility();
                    }
                    if (a.playerChrome != null) {
                        a.playerChrome.syncClockViews();
                    }
                };

        List<View> rows = new ArrayList<>();
        View masterRow =
                MobileSectionGroup.toggleRow(
                        a,
                        MobileIcons.IC_INFO,
                        TINT_AMBER,
                        "显示小悬浮窗状态信息（一键总开关）",
                        mask[0] != 0,
                        checked -> {
                            int prev = mask[0] & MobilePlayerOverlay.REAL_CORNER_HUD_MASK;
                            if (!checked && prev != 0) {
                                a.mobilePrefs()
                                        .edit()
                                        .putInt(Prefs.PLAYER_CORNER_HUD_SAVED_MASK, prev)
                                        .apply();
                            }
                            int saved =
                                    a.mobilePrefs().getInt(Prefs.PLAYER_CORNER_HUD_SAVED_MASK, 7);
                            mask[0] =
                                    MobilePlayerOverlay.toggleCornerHudMasterMask(
                                            prev, saved, checked);
                            persistMaskAndSync.run();
                        });
        masterSwRef[0] = MobileSectionGroup.findSwitch(masterRow);
        rows.add(masterRow);

        boolean keepAfterHudHide =
                MobilePlayerOverlay.isKeepVisibleAfterHudHide(
                        a.mobilePrefs().getBoolean(Prefs.PLAYER_CORNER_HUD_FOLLOW_CONTROLS, false));
        rows.add(
                MobileSectionGroup.toggleRow(
                        a,
                        MobileIcons.IC_SLIDERS,
                        TINT_BLUE,
                        "HUD 隐藏后保持显示",
                        keepAfterHudHide,
                        checked -> {
                            a.mobilePrefs()
                                    .edit()
                                    .putBoolean(Prefs.PLAYER_CORNER_HUD_FOLLOW_CONTROLS, !checked)
                                    .apply();
                            persistMaskAndSync.run();
                        }));

        for (int i = 0; i < flags.length; i++) {
            final int bit = flags[i];
            boolean on = (mask[0] & bit) != 0;
            View subRow =
                    MobileSectionGroup.toggleRow(
                            a,
                            icons[i],
                            tints[i],
                            names[i],
                            on,
                            checked -> {
                                if (checked) mask[0] |= bit;
                                else mask[0] &= ~bit;
                                persistMaskAndSync.run();
                            });
            subSwRefs[i] = MobileSectionGroup.findSwitch(subRow);
            rows.add(subRow);
        }

        final MobileBottomSheet.SheetHandle[] handleRef = new MobileBottomSheet.SheetHandle[1];
        LinearLayout content = a.vertical();
        TextView desc =
                a.text(
                        "悬浮信息随播放栏 (HUD) 一起显示，各项采用独立固定空间位置，网速或参数波动不影响其他项；关闭「HUD 隐藏后保持显示」即可随播放控件显示或隐藏。",
                        12.5f,
                        p.textSecondary);
        desc.setPadding(a.dp(4), 0, a.dp(4), a.dp(10));
        content.addView(desc);
        content.addView(MobileSectionGroup.create(a, null, null, rows));
        a.gap(content, 14);

        final int[] curAnchor = {
            MobilePlayerOverlay.clampAnchor(
                    a.mobilePrefs().getInt(Prefs.PLAYER_CORNER_HUD_ANCHOR, 0))
        };
        final int[] curX = {
            MobilePlayerOverlay.clampOffsetXDp(
                    a.mobilePrefs().getInt(Prefs.PLAYER_CORNER_HUD_OFFSET_X, 0))
        };
        final int[] curY = {
            MobilePlayerOverlay.clampOffsetYDp(
                    a.mobilePrefs().getInt(Prefs.PLAYER_CORNER_HUD_OFFSET_Y, 0))
        };

        TextView posHeader = a.text("显示位置与手动微调", 13f, p.textPrimary);
        posHeader.setTypeface(null, Typeface.BOLD);
        posHeader.setPadding(a.dp(4), 0, a.dp(4), a.dp(8));
        content.addView(posHeader);

        // Live scaled 16:9 mini preview stage with frameless TV-style typography (zero floating
        // box)
        final FrameLayout previewStage = new FrameLayout(a);
        previewStage.setBackground(a.bg(0xFF0C1018, 12));
        final LinearLayout previewPill = a.row();
        previewPill.setGravity(Gravity.CENTER_VERTICAL);
        previewPill.setBackground(null);
        previewPill.setPadding(0, 0, 0, 0);

        TextView pvProg = a.text("", 10.5f, MobilePlayerOverlay.HUD_PROGRESS_COLOR_IDLE);
        pvProg.setGravity(Gravity.END | Gravity.CENTER_VERTICAL);
        pvProg.setTypeface(Typeface.create(PlayerChrome.HUD_PROGRESS_FONT_FAMILY, Typeface.NORMAL));
        pvProg.setFontFeatureSettings("tnum");
        pvProg.setShadowLayer(a.dp(1.8f), 0, a.dp(0.8f), 0x92000000);
        pvProg.setText(PlayerChrome.formatMobileHudProgress("12:34", "45:00"));
        previewPill.addView(pvProg, new LinearLayout.LayoutParams(-2, -2));

        View pvSep0 = PlayerChrome.createHudHairlineDivider(a, 10f);
        previewPill.addView(pvSep0);

        TextView pvNet = a.text("12.4 MB/s", 10.5f, MobilePlayerOverlay.HUD_META_COLOR_IDLE);
        pvNet.setGravity(Gravity.END | Gravity.CENTER_VERTICAL);
        pvNet.setTypeface(Typeface.create(PlayerChrome.HUD_PROGRESS_FONT_FAMILY, Typeface.NORMAL));
        pvNet.setFontFeatureSettings("tnum");
        pvNet.setShadowLayer(a.dp(1.8f), 0, a.dp(0.8f), 0x92000000);
        previewPill.addView(pvNet, new LinearLayout.LayoutParams(-2, -2));

        View pvSep1 = PlayerChrome.createHudHairlineDivider(a, 10f);
        previewPill.addView(pvSep1);

        LinearLayout pvBatSlot = a.row();
        pvBatSlot.setGravity(Gravity.END | Gravity.CENTER_VERTICAL);
        MobileIcons.IconView pvBatIc =
                MobileIcons.create(
                        a, MobileIcons.IC_BATTERY, 13f, MobilePlayerOverlay.HUD_META_COLOR_IDLE);
        pvBatIc.setStrokeWidthUnits(1.5f);
        pvBatIc.setLevel(86, false);
        LinearLayout.LayoutParams pvBatLp = new LinearLayout.LayoutParams(a.dp(13f), a.dp(13f));
        pvBatLp.rightMargin = a.dp(3);
        pvBatSlot.addView(pvBatIc, pvBatLp);

        TextView pvBatTv = a.text("86%", 10.5f, MobilePlayerOverlay.HUD_META_COLOR_IDLE);
        pvBatTv.setGravity(Gravity.END | Gravity.CENTER_VERTICAL);
        pvBatTv.setTypeface(
                Typeface.create(PlayerChrome.HUD_PROGRESS_FONT_FAMILY, Typeface.NORMAL));
        pvBatTv.setFontFeatureSettings("tnum");
        pvBatTv.setShadowLayer(a.dp(1.8f), 0, a.dp(0.8f), 0x92000000);
        pvBatSlot.addView(pvBatTv, new LinearLayout.LayoutParams(-2, -2));
        previewPill.addView(pvBatSlot, new LinearLayout.LayoutParams(-2, -2));

        View pvSep2 = PlayerChrome.createHudHairlineDivider(a, 10f);
        previewPill.addView(pvSep2);

        TextView pvClock = a.text("", 15f, MobilePlayerOverlay.HUD_CLOCK_COLOR_IDLE);
        pvClock.setGravity(Gravity.END | Gravity.CENTER_VERTICAL);
        pvClock.setTypeface(Typeface.create(PlayerChrome.HUD_CLOCK_FONT_FAMILY, Typeface.BOLD));
        pvClock.setFontFeatureSettings("tnum");
        if (Build.VERSION.SDK_INT >= 21) pvClock.setLetterSpacing(0.04f);
        pvClock.setShadowLayer(a.dp(2.2f), 0, a.dp(0.9f), 0x9A000000);
        pvClock.setText(PlayerChrome.styledWallTime("20:30"));
        previewPill.addView(pvClock, new LinearLayout.LayoutParams(-2, -2));
        MobilePlayerOverlay.applyFixedTelemetrySlotWidths(
                a, pvProg, pvNet, null, pvBatSlot, pvBatIc, pvBatTv, pvClock, false);

        TextView pvEmpty = a.text("状态信息已关闭", 11f, 0x88FFFFFF);
        pvEmpty.setVisibility(View.GONE);
        previewPill.addView(pvEmpty);

        previewRowRef[0] = previewPill;
        previewProgressRef[0] = pvProg;
        previewSep0Ref[0] = pvSep0;
        previewSpeedRef[0] = pvNet;
        previewSep1Ref[0] = pvSep1;
        previewBatSlotRef[0] = pvBatSlot;
        previewBatIcRef[0] = pvBatIc;
        previewBatTvRef[0] = pvBatTv;
        previewSep2Ref[0] = pvSep2;
        previewClockRef[0] = pvClock;
        previewEmptyRef[0] = pvEmpty;
        updatePreviewPillText.run();
        FrameLayout.LayoutParams pvPillLp =
                new FrameLayout.LayoutParams(-2, -2, Gravity.TOP | Gravity.LEFT);
        previewStage.addView(previewPill, pvPillLp);
        LinearLayout.LayoutParams stageLp = new LinearLayout.LayoutParams(-1, a.dp(116));
        stageLp.bottomMargin = a.dp(10);
        content.addView(previewStage, stageLp);

        final TextView posSummary =
                a.text(
                        MobilePlayerOverlay.describeCornerPosition(curAnchor[0], curX[0], curY[0]),
                        12.5f,
                        p.textSecondary);
        posSummary.setPadding(a.dp(4), 0, a.dp(4), a.dp(8));
        content.addView(posSummary);

        final int[] anchors = {
            MobilePlayerOverlay.ANCHOR_TOP_RIGHT,
            MobilePlayerOverlay.ANCHOR_TOP_LEFT,
            MobilePlayerOverlay.ANCHOR_TOP_CENTER,
            MobilePlayerOverlay.ANCHOR_BOTTOM_RIGHT,
            MobilePlayerOverlay.ANCHOR_BOTTOM_LEFT
        };
        final TextView[] chipViews = new TextView[anchors.length];
        LinearLayout chipRow = a.row();
        chipRow.setGravity(Gravity.CENTER_VERTICAL);

        final Runnable updatePreviewAndChips =
                () -> {
                    posSummary.setText(
                            "当前："
                                    + MobilePlayerOverlay.describeCornerPosition(
                                            curAnchor[0], curX[0], curY[0]));
                    for (int i = 0; i < anchors.length; i++) {
                        boolean sel = anchors[i] == curAnchor[0];
                        chipViews[i].setTextColor(sel ? p.accentOnFill : p.textPrimary);
                        chipViews[i].setBackground(
                                sel
                                        ? MobileTheme.accentPillBg(a, 999)
                                        : MobileTheme.pillBg(a, false, 999));
                    }
                    previewStage.post(
                            () -> {
                                int sw = previewStage.getWidth();
                                int sh = previewStage.getHeight();
                                if (sw <= 0 || sh <= 0) return;
                                int pw = Math.max(a.dp(60), previewPill.getWidth());
                                int ph = Math.max(a.dp(18), previewPill.getHeight());
                                int sxPx = Math.round(a.dp(curX[0]) * 0.36f);
                                int syPx = Math.round(a.dp(curY[0]) * 0.36f);
                                MobilePlayerOverlay.CornerPlacement cp =
                                        MobilePlayerOverlay.computeCornerPlacement(
                                                sw,
                                                sh,
                                                pw,
                                                ph,
                                                0,
                                                0,
                                                0,
                                                0,
                                                curAnchor[0],
                                                sxPx,
                                                syPx,
                                                a.dp(8),
                                                a.dp(8));
                                FrameLayout.LayoutParams flp =
                                        (FrameLayout.LayoutParams) previewPill.getLayoutParams();
                                flp.gravity = Gravity.TOP | Gravity.LEFT;
                                flp.setMargins(cp.leftPx, cp.topPx, 0, 0);
                                previewPill.setLayoutParams(flp);
                            });
                };

        final Runnable savePos =
                () -> {
                    a.mobilePrefs()
                            .edit()
                            .putInt(Prefs.PLAYER_CORNER_HUD_ANCHOR, curAnchor[0])
                            .putInt(Prefs.PLAYER_CORNER_HUD_OFFSET_X, curX[0])
                            .putInt(Prefs.PLAYER_CORNER_HUD_OFFSET_Y, curY[0])
                            .apply();
                    updatePreviewAndChips.run();
                    if (a.mobilePlayerOverlay != null) {
                        a.mobilePlayerOverlay.applyPositionPrefsNow();
                    }
                };

        for (int i = 0; i < anchors.length; i++) {
            final int anchorVal = anchors[i];
            TextView chip =
                    a.text(MobilePlayerOverlay.anchorLabel(anchorVal), 11.5f, p.textPrimary);
            chip.setGravity(Gravity.CENTER);
            chip.setSingleLine(true);
            chip.setPadding(a.dp(4), a.dp(7), a.dp(4), a.dp(7));
            MobileMotion.bindPress(chip, 0.94f);
            chip.setOnClickListener(
                    v -> {
                        curAnchor[0] = anchorVal;
                        savePos.run();
                    });
            chipViews[i] = chip;
            LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(0, -2, 1f);
            if (i > 0) clp.leftMargin = a.dp(5);
            chipRow.addView(chip, clp);
        }
        LinearLayout.LayoutParams chipRowLp = new LinearLayout.LayoutParams(-1, -2);
        chipRowLp.bottomMargin = a.dp(10);
        content.addView(chipRow, chipRowLp);

        final TextView xLbl =
                a.text(
                        "左右偏移 (X)：" + (curX[0] >= 0 ? "+" : "") + curX[0] + " dp",
                        12f,
                        p.textSecondary);
        content.addView(xLbl);
        final SeekBar xBar = new SeekBar(a);
        xBar.setMax(MobilePlayerOverlay.MAX_OFFSET_X_DP - MobilePlayerOverlay.MIN_OFFSET_X_DP);
        xBar.setProgress(curX[0] - MobilePlayerOverlay.MIN_OFFSET_X_DP);
        UiCompat.tintSeekBar(xBar, p.accent, Color.WHITE);
        xBar.setOnSeekBarChangeListener(
                new SeekBar.OnSeekBarChangeListener() {
                    @Override
                    public void onProgressChanged(SeekBar sb, int prog, boolean fromUser) {
                        if (!fromUser) return;
                        curX[0] =
                                MobilePlayerOverlay.clampOffsetXDp(
                                        prog + MobilePlayerOverlay.MIN_OFFSET_X_DP);
                        xLbl.setText("左右偏移 (X)：" + (curX[0] >= 0 ? "+" : "") + curX[0] + " dp");
                        savePos.run();
                    }

                    @Override
                    public void onStartTrackingTouch(SeekBar sb) {}

                    @Override
                    public void onStopTrackingTouch(SeekBar sb) {}
                });
        content.addView(xBar, new LinearLayout.LayoutParams(-1, a.dp(30)));

        final TextView yLbl =
                a.text(
                        "上下偏移 (Y)：" + (curY[0] >= 0 ? "+" : "") + curY[0] + " dp",
                        12f,
                        p.textSecondary);
        content.addView(yLbl);
        final SeekBar yBar = new SeekBar(a);
        yBar.setMax(MobilePlayerOverlay.MAX_OFFSET_Y_DP - MobilePlayerOverlay.MIN_OFFSET_Y_DP);
        yBar.setProgress(curY[0] - MobilePlayerOverlay.MIN_OFFSET_Y_DP);
        UiCompat.tintSeekBar(yBar, p.accent, Color.WHITE);
        yBar.setOnSeekBarChangeListener(
                new SeekBar.OnSeekBarChangeListener() {
                    @Override
                    public void onProgressChanged(SeekBar sb, int prog, boolean fromUser) {
                        if (!fromUser) return;
                        curY[0] =
                                MobilePlayerOverlay.clampOffsetYDp(
                                        prog + MobilePlayerOverlay.MIN_OFFSET_Y_DP);
                        yLbl.setText("上下偏移 (Y)：" + (curY[0] >= 0 ? "+" : "") + curY[0] + " dp");
                        savePos.run();
                    }

                    @Override
                    public void onStartTrackingTouch(SeekBar sb) {}

                    @Override
                    public void onStopTrackingTouch(SeekBar sb) {}
                });
        content.addView(yBar, new LinearLayout.LayoutParams(-1, a.dp(30)));

        a.gap(content, 8);
        LinearLayout footer = a.row();
        TextView resetPosBtn =
                buildSheetActionPill(
                        a,
                        p,
                        "位置恢复默认",
                        false,
                        () -> {
                            curAnchor[0] = MobilePlayerOverlay.ANCHOR_TOP_RIGHT;
                            curX[0] = 0;
                            curY[0] = 0;
                            xBar.setProgress(-MobilePlayerOverlay.MIN_OFFSET_X_DP);
                            yBar.setProgress(-MobilePlayerOverlay.MIN_OFFSET_Y_DP);
                            xLbl.setText("左右偏移 (X)：+0 dp");
                            yLbl.setText("上下偏移 (Y)：+0 dp");
                            savePos.run();
                        });
        LinearLayout.LayoutParams rlp = new LinearLayout.LayoutParams(0, a.dp(42), 1f);
        rlp.rightMargin = a.dp(8);
        footer.addView(resetPosBtn, rlp);

        TextView doneBtn =
                buildSheetActionPill(
                        a,
                        p,
                        "完成",
                        true,
                        () -> {
                            if (handleRef[0] != null) handleRef[0].dismiss();
                        });
        footer.addView(doneBtn, new LinearLayout.LayoutParams(0, a.dp(42), 1.2f));
        content.addView(footer, new LinearLayout.LayoutParams(-1, -2));

        updatePreviewAndChips.run();
        handleRef[0] =
                MobileBottomSheet.showCustom(
                        a, "播放页状态信息与位置", content, () -> reloadPreservingScroll(shell, sv));
    }

    /**
     * Pure-JVM filter for player toolbar button-order tokens: hides {@code ai-sub} while AI Lab is
     * locked without mutating the underlying saved preference.
     */
    static List<String> visiblePlayerButtonOrderTokens(String savedOrder, boolean aiUnlocked) {
        String raw = Prefs.sanitizeButtonOrder(savedOrder);
        List<String> out = new ArrayList<>();
        for (String tk : raw.split(",")) {
            if (!aiUnlocked && "ai-sub".equals(tk)) continue;
            if (!tk.isEmpty()) out.add(tk);
        }
        return out;
    }

    /**
     * Pure-JVM merger preserving the user's hidden {@code ai-sub} relative slot when reordering
     * toolbar buttons in locked state so re-unlocking AI Lab restores their prior button order.
     */
    static String mergePlayerButtonOrderPreservingHidden(
            String previousSavedOrder, List<String> visibleReordered, boolean aiUnlocked) {
        List<String> merged = new ArrayList<>(visibleReordered);
        if (!aiUnlocked && !merged.contains("ai-sub")) {
            String prev = Prefs.sanitizeButtonOrder(previousSavedOrder);
            List<String> prevTokens = Arrays.asList(prev.split(","));
            int oldIdx = prevTokens.indexOf("ai-sub");
            if (oldIdx >= 0) {
                int insertAt = merged.size();
                for (int j = oldIdx + 1; j < prevTokens.size(); j++) {
                    int pos = merged.indexOf(prevTokens.get(j));
                    if (pos >= 0) {
                        insertAt = pos;
                        break;
                    }
                }
                merged.add(Math.max(0, Math.min(merged.size(), insertAt)), "ai-sub");
            }
        }
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < merged.size(); i++) {
            if (i > 0) sb.append(',');
            sb.append(merged.get(i));
        }
        return Prefs.sanitizeButtonOrder(sb.toString());
    }

    private static void showPlayerButtonOrderDialog(final MobileRootShell shell) {
        showPlayerButtonOrderDialog(shell, null);
    }

    private static void showPlayerButtonOrderDialog(
            final MobileRootShell shell, final ScrollView sv) {
        final MainActivity a = shell.a;
        final boolean aiUnlocked = AiBetaGate.isUnlocked(a);
        final String customCsv = a.mobilePrefs().getString(Prefs.MOBILE_HUD_BUTTONS, "");
        final String savedRaw =
                a.mobilePrefs()
                        .getString(Prefs.PLAYER_BUTTON_ORDER, Prefs.DEFAULT_PLAYER_BUTTON_ORDER);
        final List<String> visibleLegacy = visiblePlayerButtonOrderTokens(savedRaw, aiUnlocked);
        final String legacyCsv = TextUtils.join(",", visibleLegacy);
        final List<String> tokens =
                MobilePlayerHudButtons.resolveEditableButtons(customCsv, legacyCsv);
        final int[] toggleMask = {
            MobilePlayerHudButtons.clampToggles(
                    a.mobilePrefs()
                            .getInt(Prefs.MOBILE_HUD_TOGGLES, MobilePlayerHudButtons.TOGGLE_ALL))
        };
        final MobileBottomSheet.SheetHandle[] hRef = new MobileBottomSheet.SheetHandle[1];

        Runnable onSave =
                () -> {
                    a.mobilePrefs()
                            .edit()
                            .putString(
                                    Prefs.MOBILE_HUD_BUTTONS, MobilePlayerHudButtons.encode(tokens))
                            .putInt(
                                    Prefs.MOBILE_HUD_TOGGLES,
                                    MobilePlayerHudButtons.clampToggles(toggleMask[0]))
                            .apply();
                    if (hRef[0] != null) hRef[0].dismiss();
                    a.toast("已更新播放页 HUD 按钮配置");
                    if (sv != null) reloadPreservingScroll(shell, sv);
                };
        Runnable onReset =
                () -> {
                    a.mobilePrefs()
                            .edit()
                            .putString(Prefs.MOBILE_HUD_BUTTONS, "")
                            .putString(Prefs.PLAYER_BUTTON_ORDER, Prefs.DEFAULT_PLAYER_BUTTON_ORDER)
                            .putInt(Prefs.MOBILE_HUD_TOGGLES, MobilePlayerHudButtons.TOGGLE_ALL)
                            .apply();
                    if (hRef[0] != null) hRef[0].dismiss();
                    a.toast("已恢复默认播放页 HUD 按钮");
                    if (sv != null) reloadPreservingScroll(shell, sv);
                };

        LinearLayout rootBox =
                PlaybackControls.buildHudButtonsEditorContent(
                        a, false, tokens, toggleMask, onSave, onReset);

        hRef[0] =
                MobileBottomSheet.showHandle(
                        a, "播放页 HUD 按钮自定义", "添加、移除或调整播放器 HUD 按钮显示顺序", "保存", onSave, rootBox, true);
    }

    private static TextView buildSheetActionPill(
            MainActivity a,
            MobileTheme.Palette p,
            String label,
            boolean primary,
            Runnable onClick) {
        TextView btn = a.text(label, 14f, primary ? p.accentOnFill : p.textPrimary);
        btn.setTypeface(null, Typeface.BOLD);
        btn.setGravity(Gravity.CENTER);
        btn.setBackground(primary ? a.bg(p.accent, 14) : MobileTheme.subtleBg(a, 14));
        MobileMotion.bindPress(btn, 0.96f);
        btn.setOnClickListener(
                v -> {
                    if (onClick != null) onClick.run();
                });
        return btn;
    }

    private static View detailRatingsRow(MobileRootShell shell, ScrollView sv) {
        MainActivity a = shell.a;
        return tagged(
                MobileSectionGroup.navRow(
                        a,
                        MobileIcons.IC_STAR,
                        TINT_AMBER,
                        "详情页评分铭牌",
                        MobileRatingBadges.settingsSummary(a),
                        () ->
                                MobileRatingBadges.showRatingSettingsSheet(
                                        a, () -> reloadPreservingScroll(shell, sv), false)),
                "ms-detail-ratings");
    }

    private static View mdblistApiRow(MobileRootShell shell, ScrollView sv) {
        MainActivity a = shell.a;
        return tagged(
                MobileSectionGroup.navRow(
                        a,
                        MobileIcons.IC_SPARKLE,
                        TINT_VIOLET,
                        "MDBList 评分 API",
                        TrackingRatingService.mdblistStatusSummary(a),
                        () ->
                                MobileRatingBadges.showMdblistApiSheet(
                                        a, () -> reloadPreservingScroll(shell, sv))),
                "ms-mdblist-key");
    }

    private static View mediaBadgesRow(MobileRootShell shell, ScrollView sv) {
        MainActivity a = shell.a;
        return tagged(
                MobileSectionGroup.navRow(
                        a,
                        MobileIcons.IC_SPARKLE,
                        TINT_TEAL,
                        "媒体徽章",
                        MobileMediaBadgePacks.settingsSummary(a),
                        () ->
                                MobileMediaBadgePacks.showMediaBadgeSettingsSheet(
                                        a, () -> reloadPreservingScroll(shell, sv))),
                "ms-media-badges");
    }

    private static View tmdbPersonalApiRow(MobileRootShell shell, ScrollView sv) {
        MainActivity a = shell.a;
        boolean saved = !a.secretsPrefs().getString(Prefs.SECRET_TMDB_API_KEY, "").trim().isEmpty();
        return tagged(
                MobileSectionGroup.navRow(
                        a,
                        MobileIcons.IC_STAR,
                        TINT_BLUE,
                        "TMDB 个人 API 与反代",
                        TmdbService.statusSummary(a),
                        () -> showTmdbPersonalApi(shell, sv, saved)),
                "ms-tmdb-key");
    }

    static void openTmdbPersonalApiFromDetail(MainActivity a, Runnable onChanged) {
        if (a == null || a.isFinishing()) return;
        boolean saved = !a.secretsPrefs().getString(Prefs.SECRET_TMDB_API_KEY, "").trim().isEmpty();
        showTmdbPersonalApiSheet(a, saved, true, onChanged);
    }

    private static void showTmdbPersonalApi(MobileRootShell shell, ScrollView sv, boolean saved) {
        showTmdbPersonalApiSheet(shell.a, saved, false, () -> reloadPreservingScroll(shell, sv));
    }

    private static void showTmdbPersonalApiSheet(
            final MainActivity a,
            final boolean saved,
            final boolean showEnableToggle,
            final Runnable onChanged) {
        final MobileTheme.Palette p = MobileTheme.of(a);
        LinearLayout box = a.vertical();
        box.setPadding(a.dp(2), a.dp(4), a.dp(2), a.dp(4));
        if (showEnableToggle) {
            box.addView(
                    mobileToggleRow(
                            a,
                            "tmdb-api-use",
                            MobileIcons.IC_STAR,
                            TINT_GREEN,
                            "使用 TMDB 影片资料",
                            Prefs.TMDB_ENABLED,
                            true,
                            onChanged));
            a.gap(box, 10);
        }
        // Built-in default TMDB smart dual-stack channel banner
        LinearLayout builtInProxyCard = a.vertical();
        builtInProxyCard.setTag("tmdb-builtin-proxy-banner");
        builtInProxyCard.setPadding(a.dp(12), a.dp(10), a.dp(12), a.dp(10));
        GradientDrawable builtInBg =
                a.bg(MobileTheme.withAlpha(p.accent, p.isDark ? 0x22 : 0x12), 14);
        builtInBg.setStroke(
                MobileTheme.hairlinePx(a),
                MobileTheme.withAlpha(p.accent, p.isDark ? 0x48 : 0x30));
        builtInProxyCard.setBackground(builtInBg);
        TextView builtInTitle = a.text("智能双栈 TMDB 通道（自动兼容代理与直连）", 12.5f, p.accent);
        builtInTitle.setTypeface(null, Typeface.BOLD);
        builtInProxyCard.addView(builtInTitle);
        TextView builtInSub =
                a.text(
                        "默认图片镜像："
                                + TmdbService.BUILTIN_DEFAULT_IMAGE_PROXY
                                + " · 自动识别 VPN Fake-IP（不抢跑系统代理），直连自动切换防污染 Global DoH；国内无代理建议 1 分钟免费部署下方 Cloudflare Worker 自建专属反代（单域名同时反代 API 与图片，最稳定）。",
                        11.5f,
                        p.textSecondary);
        builtInSub.setPadding(0, a.dp(3), 0, 0);
        builtInSub.setLineSpacing(a.dp(2), 1f);
        builtInProxyCard.addView(builtInSub);
        LinearLayout.LayoutParams bpLp = new LinearLayout.LayoutParams(-1, -2);
        bpLp.bottomMargin = a.dp(12);
        box.addView(builtInProxyCard, bpLp);

        final EditText input =
                formField(
                        a,
                        box,
                        "API Key 或 API Read Access Token（选填，填写后支持演职员/分集刮削）",
                        saved ? "已保存（留空保留原密钥，输入新密钥替换）" : "留空也可使用内置免 Key 无字海报通道",
                        "",
                        true);
        input.setTag("tmdb-key-input");
        final EditText apiProxyInput =
                formField(
                        a,
                        box,
                        "自定义 TMDB API 反代域名（选填）",
                        "留空使用双栈智能通道；或填入自建 Worker 域名",
                        TmdbService.getApiProxy(a),
                        false);
        apiProxyInput.setTag("tmdb-api-proxy-input");
        final EditText imgProxyInput =
                formField(
                        a,
                        box,
                        "自定义 TMDB 图片反代域名（选填）",
                        "留空默认 " + TmdbService.BUILTIN_DEFAULT_IMAGE_PROXY + "；可与上方填同一 Worker 域名",
                        TmdbService.getImageProxy(a),
                        false);
        imgProxyInput.setTag("tmdb-image-proxy-input");

        // 1-tap copy personal Cloudflare Worker reverse-proxy script (single domain serves /3/* & /t/p/*)
        TextView copyWorkerBtn =
                buildSheetActionPill(
                        a,
                        p,
                        "复制 Cloudflare Worker 自建反代脚本（最稳推荐）",
                        false,
                        () -> {
                            try {
                                android.content.ClipboardManager cm =
                                        (android.content.ClipboardManager)
                                                a.getSystemService(
                                                        android.content.Context.CLIPBOARD_SERVICE);
                                if (cm != null) {
                                    cm.setPrimaryClip(
                                            android.content.ClipData.newPlainText(
                                                    "TMDB Cloudflare Worker",
                                                    TmdbService.BUILTIN_CLOUDFLARE_WORKER_SCRIPT));
                                    a.toast("已复制 Worker 反代脚本！部署并绑定自定义域名后填入上方两栏即可");
                                }
                            } catch (Throwable ignored) {
                            }
                        });
        copyWorkerBtn.setTag("tmdb-copy-worker-template");
        LinearLayout.LayoutParams cwLp = new LinearLayout.LayoutParams(-1, a.dp(40));
        cwLp.bottomMargin = a.dp(8);
        box.addView(copyWorkerBtn, cwLp);

        // Quick 1-tap reset back to built-in default mirror
        if (!TmdbService.getApiProxy(a).isEmpty() || !TmdbService.getImageProxy(a).isEmpty()) {
            TextView resetBuiltinBtn =
                    buildSheetActionPill(
                            a,
                            p,
                            "恢复内置默认通道",
                            false,
                            () -> {
                                apiProxyInput.setText("");
                                imgProxyInput.setText("");
                                a.toast("已切换为内置双栈默认通道，点击保存生效");
                            });
            resetBuiltinBtn.setTag("tmdb-reset-builtin-proxy");
            LinearLayout.LayoutParams rbLp = new LinearLayout.LayoutParams(-1, a.dp(38));
            rbLp.bottomMargin = a.dp(8);
            box.addView(resetBuiltinBtn, rbLp);
        }

        final TextView testStatus = a.text("", 12.5f, p.textSecondary);
        testStatus.setTag("tmdb-test-status");
        testStatus.setVisibility(View.GONE);
        testStatus.setPadding(a.dp(4), a.dp(2), a.dp(4), a.dp(6));
        box.addView(testStatus, new LinearLayout.LayoutParams(-1, -2));

        final TextView testBtn =
                buildSheetActionPill(
                        a,
                        p,
                        "测试连接",
                        false,
                        () -> {
                            String typedKey = input.getText().toString().trim();
                            final String effectiveKey =
                                    typedKey.isEmpty()
                                            ? a.secretsPrefs()
                                                    .getString(Prefs.SECRET_TMDB_API_KEY, "")
                                                    .trim()
                                            : typedKey;
                            final String rawProxy = apiProxyInput.getText().toString().trim();
                            final String rawImgProxy = imgProxyInput.getText().toString().trim();
                            String proxyErr = TmdbService.validateProxyInput(rawProxy);
                            if (proxyErr != null) {
                                apiProxyInput.setError(proxyErr);
                                return;
                            }
                            String imgProxyErr = TmdbService.validateProxyInput(rawImgProxy);
                            if (imgProxyErr != null) {
                                imgProxyInput.setError(imgProxyErr);
                                return;
                            }
                            testStatus.setVisibility(View.VISIBLE);
                            testStatus.setTextColor(p.textSecondary);
                            testStatus.setText(
                                    effectiveKey.isEmpty()
                                            ? "正在测试双栈默认通道连接…"
                                            : "正在测试连接…");
                            final int ticket = a.generation;
                            a.worker.execute(
                                    () -> {
                                        final String err =
                                                TmdbService.testConnectivity(
                                                        effectiveKey, rawProxy, rawImgProxy);
                                        final boolean usingProxy =
                                                !TmdbService.normalizeProxyBase(rawProxy).isEmpty();
                                        final boolean keyless = effectiveKey.isEmpty();
                                        a.ui.post(
                                                () -> {
                                                    if (a.isFinishing() || ticket != a.generation) {
                                                        return;
                                                    }
                                                    testStatus.setVisibility(View.VISIBLE);
                                                    if (err == null) {
                                                        testStatus.setTextColor(p.success);
                                                        testStatus.setText(
                                                                keyless
                                                                        ? "✓ 连接成功（双栈智能通道与图片镜像正常）"
                                                                        : (usingProxy
                                                                                ? "✓ 连接成功（已通过自定义反代连通 TMDB）"
                                                                                : "✓ 连接成功（已通过双栈智能通道连通 TMDB）"));
                                                    } else {
                                                        testStatus.setTextColor(p.danger);
                                                        testStatus.setText("✕ " + err);
                                                    }
                                                });
                                    });
                        });
        testBtn.setTag("tmdb-test-btn");
        box.addView(testBtn, new LinearLayout.LayoutParams(-1, a.dp(42)));
        a.gap(box, 10);

        final MobileBottomSheet.SheetHandle[] hRef = new MobileBottomSheet.SheetHandle[1];
        Runnable finish =
                () -> {
                    if (hRef[0] != null) hRef[0].dismiss();
                    if (onChanged != null) onChanged.run();
                };
        Runnable onSave =
                () -> {
                    String value = input.getText().toString().trim();
                    String rawApiProxy = apiProxyInput.getText().toString().trim();
                    String rawImgProxy = imgProxyInput.getText().toString().trim();
                    String apiProxyErr = TmdbService.validateProxyInput(rawApiProxy);
                    if (apiProxyErr != null) {
                        apiProxyInput.setError(apiProxyErr);
                        return;
                    }
                    String imgProxyErr = TmdbService.validateProxyInput(rawImgProxy);
                    if (imgProxyErr != null) {
                        imgProxyInput.setError(imgProxyErr);
                        return;
                    }
                    if (!value.isEmpty()) {
                        a.secretsPrefs().edit().putString(Prefs.SECRET_TMDB_API_KEY, value).apply();
                    }
                    a.mobilePrefs()
                            .edit()
                            .putString(
                                    Prefs.TMDB_API_PROXY,
                                    TmdbService.normalizeProxyBase(rawApiProxy))
                            .putString(
                                    Prefs.TMDB_IMAGE_PROXY,
                                    TmdbService.normalizeProxyBase(rawImgProxy))
                            .apply();
                    TmdbService.invalidateAllArtworkCaches(a);
                    a.toast("TMDB 配置已保存，返回首页即刻刷新高清无字海报与艺术字");
                    finish.run();
                };
        TextView hint =
                a.text(
                        "获取密钥：登录 TMDB 官网，打开「账户设置 → API」，复制 API Key 或 Read Access Token。若直连受阻，可填写个人自建的 API 与图片反代域名（与 TV 版规则一致，自动补全 /3 与 /t/p）。",
                        12.5f,
                        p.textSecondary);
        hint.setLineSpacing(a.dp(3), 1f);
        box.addView(hint, new LinearLayout.LayoutParams(-1, -2));
        if (saved) {
            a.gap(box, 10);
            box.addView(
                    buildSheetActionPill(
                            a,
                            p,
                            "移除已保存的密钥",
                            false,
                            () ->
                                    MobileBottomSheet.showConfirm(
                                            a,
                                            "移除 TMDB 个人密钥？",
                                            "之后可以重新填写。",
                                            "移除",
                                            true,
                                            () -> {
                                                a.secretsPrefs()
                                                        .edit()
                                                        .remove(Prefs.SECRET_TMDB_API_KEY)
                                                        .apply();
                                                TmdbService.invalidateAllArtworkCaches(a);
                                                finish.run();
                                            })),
                    new LinearLayout.LayoutParams(-1, a.dp(44)));
        }
        hRef[0] =
                MobileBottomSheet.showHandle(
                        a,
                        "TMDB 个人 API 与反代",
                        "密钥保存在本机应用私有偏好中，不加密，不随系统备份或云同步上传；反代留空将自动使用内置 DoH 直连。",
                        "保存",
                        onSave,
                        box,
                        true);
    }

    // =========================================================================
    // PROGRESSIVE DISCLOSURE COLLAPSIBLE GROUP & INSET GROUPED ROW BUILDERS
    // =========================================================================
    private static void addCollapsibleAdvancedSection(
            final MainActivity a,
            LinearLayout parent,
            final int subPageId,
            boolean initialExpanded,
            final boolean hasNonDefault,
            String footerText,
            List<View> rows) {
        addCollapsibleAdvancedSection(
                a,
                parent,
                subPageId,
                MobileIcons.IC_SLIDERS,
                TINT_SLATE,
                "高级与调试选项",
                initialExpanded,
                hasNonDefault,
                footerText,
                rows);
    }

    private static void addCollapsibleAdvancedSection(
            final MainActivity a,
            LinearLayout parent,
            final int expandKeyId,
            int headerIcon,
            int headerTint,
            String headerTitle,
            boolean initialExpanded,
            final boolean hasNonDefault,
            String footerText,
            List<View> rows) {
        if (rows == null || rows.isEmpty()) return;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final boolean[] expanded = {initialExpanded};
        if (initialExpanded) {
            EXPANDED_ADVANCED.add(expandKeyId);
        }

        LinearLayout outer = a.vertical();
        LinearLayout card = a.vertical();
        card.setBackground(MobileTheme.cardBg(a, 16));
        if (Build.VERSION.SDK_INT >= 21) {
            card.setOutlineProvider(ViewOutlineProvider.BACKGROUND);
            UiCompat.setClipToOutline(card, true);
        }

        // Collapsible header row with rotating chevron (0° <-> 180°)
        LinearLayout headerRow = a.row();
        headerRow.setGravity(Gravity.CENTER_VERTICAL);
        headerRow.setMinimumHeight(a.dp(50));
        headerRow.setPadding(a.dp(14), a.dp(10), a.dp(14), a.dp(10));

        FrameLayout badge = MobileIcons.badge(a, headerIcon, headerTint, 28, 16);
        LinearLayout.LayoutParams blp = new LinearLayout.LayoutParams(a.dp(28), a.dp(28));
        blp.rightMargin = a.dp(10);
        headerRow.addView(badge, blp);

        TextView titleView =
                a.text(headerTitle == null ? "高级与调试选项" : headerTitle, 15f, p.textPrimary);
        titleView.setSingleLine(true);
        titleView.setEllipsize(TextUtils.TruncateAt.END);
        headerRow.addView(titleView, new LinearLayout.LayoutParams(0, -2, 1f));

        final String collapsedStatus =
                hasNonDefault ? ("已自定义 · " + rows.size() + " 项") : (rows.size() + " 项");
        final TextView statusView =
                a.text(initialExpanded ? "收起" : collapsedStatus, 13f, p.textSecondary);
        statusView.setSingleLine(true);
        LinearLayout.LayoutParams slp = new LinearLayout.LayoutParams(-2, -2);
        slp.leftMargin = a.dp(8);
        slp.rightMargin = a.dp(6);
        headerRow.addView(statusView, slp);

        final MobileIcons.IconView chevron =
                MobileIcons.create(a, MobileIcons.IC_CHEVRON_DOWN, 14f, p.textTertiary);
        chevron.setRotation(initialExpanded ? 180f : 0f);
        headerRow.addView(chevron, new LinearLayout.LayoutParams(a.dp(14), a.dp(14)));

        MobileSectionGroup.bindPressHighlight(headerRow, p.bgPressed);
        card.addView(headerRow, new LinearLayout.LayoutParams(-1, -2));

        // Collapsible rows body
        final LinearLayout contentWrap = a.vertical();
        contentWrap.setVisibility(initialExpanded ? View.VISIBLE : View.GONE);
        int hairlinePx = MobileTheme.hairlinePx(a);
        int insetPx = a.dp(52);
        for (View row : rows) {
            if (row == null) continue;
            View divider = new View(a);
            divider.setBackgroundColor(p.hairline);
            LinearLayout.LayoutParams dlp = new LinearLayout.LayoutParams(-1, hairlinePx);
            dlp.leftMargin = insetPx;
            contentWrap.addView(divider, dlp);
            if (row.getParent() instanceof ViewGroup) {
                ((ViewGroup) row.getParent()).removeView(row);
            }
            contentWrap.addView(row, new LinearLayout.LayoutParams(-1, -2));
        }
        card.addView(contentWrap, new LinearLayout.LayoutParams(-1, -2));
        outer.addView(card, new LinearLayout.LayoutParams(-1, -2));

        final TextView footerView;
        if (footerText != null && !footerText.trim().isEmpty()) {
            footerView = a.text(footerText.trim(), 12f, p.textSecondary);
            footerView.setLineSpacing(a.dp(2.5f), 1f);
            footerView.setPadding(a.dp(16), a.dp(8), a.dp(16), 0);
            footerView.setVisibility(initialExpanded ? View.VISIBLE : View.GONE);
            outer.addView(footerView, new LinearLayout.LayoutParams(-1, -2));
        } else {
            footerView = null;
        }

        headerRow.setOnClickListener(
                v -> {
                    boolean next = !expanded[0];
                    expanded[0] = next;
                    if (next) EXPANDED_ADVANCED.add(expandKeyId);
                    else EXPANDED_ADVANCED.remove(expandKeyId);

                    chevron.animate().cancel();
                    if (MobileMotion.isReduced(a)) {
                        chevron.setRotation(next ? 180f : 0f);
                    } else {
                        chevron.animate()
                                .rotation(next ? 180f : 0f)
                                .setDuration(MotionTokens.DURATION_FAST_MS)
                                .setInterpolator(MotionTokens.createStandardInterpolator())
                                .start();
                    }
                    MobileMotion.crossfadeText(statusView, next ? "收起" : collapsedStatus);
                    MobileMotion.animateExpandCollapse(contentWrap, next);
                    if (footerView != null) {
                        MobileMotion.animateExpandCollapse(footerView, next);
                    }
                });

        parent.addView(outer, sectionLayoutParams(a));
    }

    private static void addSection(
            MainActivity a,
            LinearLayout parent,
            String headerTitle,
            String footerText,
            List<View> rows) {
        LinearLayout section = MobileSectionGroup.create(a, headerTitle, footerText, rows);
        parent.addView(section, sectionLayoutParams(a));
    }

    private static LinearLayout.LayoutParams sectionLayoutParams(MainActivity a) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.bottomMargin = a.dp(20);
        return lp;
    }

    private static View tagged(View v, String key) {
        if (v != null && key != null) {
            v.setTag(key);
        }
        return v;
    }

    private static View mobileToggleRow(
            MainActivity a,
            String tagKey,
            int icon,
            int tint,
            String title,
            String prefKey,
            boolean defVal,
            Runnable after) {
        return toggleRowInternal(
                a, a.mobilePrefs(), tagKey, icon, tint, title, prefKey, defVal, after);
    }

    private static View coreToggleRow(
            MainActivity a,
            String tagKey,
            int icon,
            int tint,
            String title,
            String prefKey,
            boolean defVal,
            Runnable after) {
        return toggleRowInternal(a, a.prefs, tagKey, icon, tint, title, prefKey, defVal, after);
    }

    private static View toggleRowInternal(
            MainActivity a,
            final SharedPreferences sp,
            String tagKey,
            int icon,
            int tint,
            String title,
            final String prefKey,
            boolean defVal,
            final Runnable after) {
        boolean init = sp.getBoolean(prefKey, defVal);
        View row =
                MobileSectionGroup.toggleRow(
                        a,
                        icon,
                        tint,
                        title,
                        init,
                        checked -> {
                            sp.edit().putBoolean(prefKey, checked).apply();
                            if (after != null) after.run();
                        });
        row.setTag(tagKey);
        return row;
    }

    private static View mobileIntRow(
            MobileRootShell shell,
            ScrollView sv,
            String tagKey,
            int icon,
            int tint,
            String title,
            String prefKey,
            String[] fullLabels,
            String[] shortLabels,
            int[] values,
            int fallback,
            boolean reRenderShell) {
        return intRowInternal(
                shell,
                sv,
                shell.a.mobilePrefs(),
                tagKey,
                icon,
                tint,
                title,
                prefKey,
                fullLabels,
                shortLabels,
                values,
                fallback,
                reRenderShell);
    }

    private static View coreIntRow(
            MobileRootShell shell,
            ScrollView sv,
            String tagKey,
            int icon,
            int tint,
            String title,
            String prefKey,
            String[] fullLabels,
            String[] shortLabels,
            int[] values,
            int fallback,
            boolean reRenderShell) {
        return intRowInternal(
                shell,
                sv,
                shell.a.prefs,
                tagKey,
                icon,
                tint,
                title,
                prefKey,
                fullLabels,
                shortLabels,
                values,
                fallback,
                reRenderShell);
    }

    private static View intRowInternal(
            final MobileRootShell shell,
            final ScrollView sv,
            final SharedPreferences sp,
            String tagKey,
            int icon,
            int tint,
            final String title,
            final String prefKey,
            final String[] fullLabels,
            final String[] shortLabels,
            final int[] values,
            int fallback,
            final boolean reRenderShell) {
        final MainActivity a = shell.a;
        int cur = sp.getInt(prefKey, fallback);
        int sel = 0;
        for (int i = 0; i < values.length; i++) {
            if (values[i] == cur) sel = i;
        }
        final int selectedIdx = sel;
        String displayVal =
                shortLabels != null && selectedIdx < shortLabels.length
                        ? shortLabels[selectedIdx]
                        : fullLabels[selectedIdx];
        View row =
                MobileSectionGroup.navRow(
                        a,
                        icon,
                        tint,
                        title,
                        displayVal,
                        () ->
                                MobileBottomSheet.showPicker(
                                        a,
                                        title,
                                        "选择后立即生效",
                                        fullLabels,
                                        selectedIdx,
                                        idx -> {
                                            int chosenVal = values[idx];
                                            sp.edit().putInt(prefKey, chosenVal).apply();
                                            if (a.prefs != null) {
                                                if (Prefs.DANMAKU_AREA.equals(prefKey)) {
                                                    float[] areas = {0.25f, 0.50f, 0.75f, 1.00f};
                                                    a.prefs
                                                            .edit()
                                                            .putFloat(
                                                                    DanmuSettingsPanel
                                                                            .KEY_DISPLAY_AREA,
                                                                    areas[
                                                                            Math.max(
                                                                                    0,
                                                                                    Math.min(
                                                                                            3,
                                                                                            chosenVal))])
                                                            .apply();
                                                } else if (Prefs.DANMAKU_OPACITY.equals(prefKey)) {
                                                    a.prefs
                                                            .edit()
                                                            .putFloat(
                                                                    DanmuSettingsPanel.KEY_OPACITY,
                                                                    Math.max(
                                                                                    0,
                                                                                    Math.min(
                                                                                            100,
                                                                                            chosenVal))
                                                                            / 100f)
                                                            .apply();
                                                } else if (Prefs.DANMAKU_SPEED.equals(prefKey)) {
                                                    float mult =
                                                            chosenVal == 0
                                                                    ? 0.75f
                                                                    : (chosenVal == 2
                                                                            ? 1.25f
                                                                            : 1.00f);
                                                    a.prefs
                                                            .edit()
                                                            .putFloat(
                                                                    DanmuSettingsPanel
                                                                            .KEY_SPEED_MULTIPLIER,
                                                                    mult)
                                                            .apply();
                                                }
                                            }
                                            if (reRenderShell) {
                                                applyThemePreservingScroll(a, sv);
                                            } else {
                                                if (activeSubSheetRefresher != null) {
                                                    activeSubSheetRefresher.run();
                                                }
                                                reloadPreservingScroll(shell, sv);
                                            }
                                        }));
        row.setTag(tagKey);
        return row;
    }

    private static LinearLayout buildInlineControlHeader(
            MainActivity a,
            MobileTheme.Palette p,
            int icon,
            int tint,
            String title,
            String valueText) {
        LinearLayout row = a.row();
        row.setGravity(Gravity.CENTER_VERTICAL);
        FrameLayout badge = MobileIcons.badge(a, icon, tint, 28, 16);
        LinearLayout.LayoutParams blp = new LinearLayout.LayoutParams(a.dp(28), a.dp(28));
        blp.rightMargin = a.dp(10);
        row.addView(badge, blp);

        TextView label = a.text(title, 15f, p.textPrimary);
        label.setSingleLine(true);
        label.setEllipsize(TextUtils.TruncateAt.END);
        row.addView(label, new LinearLayout.LayoutParams(0, -2, 1f));

        if (valueText != null && !valueText.isEmpty()) {
            TextView val = a.text(valueText, 13.5f, p.textSecondary);
            val.setSingleLine(true);
            row.addView(val, new LinearLayout.LayoutParams(-2, -2));
        }
        return row;
    }

    private static LinearLayout buildDropdownButton(
            MainActivity a, String labelText, TextView[] outLabel, Runnable onClick) {
        MobileTheme.Palette p = MobileTheme.of(a);
        LinearLayout btn = a.row();
        btn.setGravity(Gravity.CENTER_VERTICAL);
        btn.setPadding(a.dp(12), a.dp(10), a.dp(12), a.dp(10));
        btn.setBackground(MobileTheme.pillBg(a, false, 999));

        TextView tv = a.text(labelText, 13.5f, p.textPrimary);
        tv.setTypeface(null, Typeface.BOLD);
        tv.setSingleLine(true);
        tv.setEllipsize(TextUtils.TruncateAt.END);
        if (outLabel != null && outLabel.length > 0) {
            outLabel[0] = tv;
        }
        btn.addView(tv, new LinearLayout.LayoutParams(0, -2, 1f));

        MobileIcons.IconView down =
                MobileIcons.create(a, MobileIcons.IC_CHEVRON_DOWN, 14f, p.textSecondary);
        LinearLayout.LayoutParams dlp = new LinearLayout.LayoutParams(a.dp(14), a.dp(14));
        dlp.leftMargin = a.dp(8);
        btn.addView(down, dlp);

        MobileMotion.bindPress(btn, 0.97f);
        btn.setOnClickListener(
                v -> {
                    if (onClick != null) onClick.run();
                });
        return btn;
    }

    private static EditText formField(
            MainActivity a,
            LinearLayout parent,
            String label,
            String hint,
            String initial,
            boolean password) {
        MobileTheme.Palette p = MobileTheme.of(a);
        TextView lbl = a.text(label, 12f, p.textSecondary);
        lbl.setLineSpacing(a.dp(2f), 1f);
        parent.addView(lbl);
        a.gap(parent, 5);
        EditText et = new EditText(a);
        et.setHint(hint);
        et.setHintTextColor(p.textTertiary);
        et.setTextColor(p.textPrimary);
        et.setTextSize(13.5f);
        et.setSingleLine(true);
        if (password) {
            et.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        }
        et.setPadding(a.dp(12), a.dp(9), a.dp(12), a.dp(9));
        et.setBackground(MobileTheme.subtleBg(a, 12));
        if (initial != null && !initial.isEmpty()) {
            et.setText(initial);
            et.setSelection(initial.length());
        }
        parent.addView(et, new LinearLayout.LayoutParams(-1, -2));
        a.gap(parent, 10);
        return et;
    }

    private static int computeOffsetInAncestor(View target, View ancestor) {
        int y = 0;
        View cur = target;
        while (cur != null && cur != ancestor) {
            y += cur.getTop();
            ViewParent parent = cur.getParent();
            cur = parent instanceof View ? (View) parent : null;
        }
        return y;
    }

    /** Pulses a soft theme-aware accent tint on the target row when jumped from Settings Search. */
    private static void flashSettingRow(final MainActivity a, final View row) {
        final MobileTheme.Palette p = MobileTheme.of(a);
        if (MobileMotion.isReduced(a)) {
            row.setBackgroundColor(MobileTheme.withAlpha(p.accent, p.isDark ? 0x38 : 0x26));
            row.postDelayed(() -> row.setBackgroundColor(Color.TRANSPARENT), 900);
            return;
        }
        ValueAnimator anim = ValueAnimator.ofFloat(1f, 0.2f, 1f, 0f);
        anim.setDuration(1300);
        anim.setInterpolator(MotionTokens.createStandardInterpolator());
        anim.addUpdateListener(
                va -> {
                    float f = (Float) va.getAnimatedValue();
                    int maxAlpha = p.isDark ? 0x48 : 0x30;
                    int alpha = Math.round(maxAlpha * f);
                    row.setBackgroundColor(
                            alpha <= 0
                                    ? Color.TRANSPARENT
                                    : MobileTheme.withAlpha(p.accent, alpha));
                });
        anim.start();
    }

    private static int iconForSubPage(int subPage) {
        switch (subPage) {
            case MobileSettingsIndex.SUB_SOURCES:
                return MobileIcons.IC_SWITCH_SOURCE;
            case MobileSettingsIndex.SUB_LIVE:
                return MobileIcons.IC_LIVE;
            case MobileSettingsIndex.SUB_APPEARANCE:
                return MobileIcons.IC_PALETTE;
            case MobileSettingsIndex.SUB_PLAYBACK:
                return MobileIcons.IC_PLAY;
            case MobileSettingsIndex.SUB_SUBTITLE:
                return MobileIcons.IC_SUBTITLE;
            case MobileSettingsIndex.SUB_SERVICES:
                return MobileIcons.IC_STAR;
            case MobileSettingsIndex.SUB_AI_LAB:
                return MobileIcons.IC_SPARKLE;
            case MobileSettingsIndex.SUB_SYNC:
                return MobileIcons.IC_CLOUD_SYNC;
            case MobileSettingsIndex.SUB_STORAGE:
                return MobileIcons.IC_STORAGE;
            case MobileSettingsIndex.SUB_ABOUT:
            default:
                return MobileIcons.IC_INFO;
        }
    }

    private static int tintForSubPage(int subPage, MobileTheme.Palette p) {
        switch (subPage) {
            case MobileSettingsIndex.SUB_SOURCES:
                return TINT_GREEN;
            case MobileSettingsIndex.SUB_LIVE:
                return TINT_CORAL;
            case MobileSettingsIndex.SUB_APPEARANCE:
                return p.accent;
            case MobileSettingsIndex.SUB_PLAYBACK:
                return TINT_BLUE;
            case MobileSettingsIndex.SUB_SUBTITLE:
                return TINT_VIOLET;
            case MobileSettingsIndex.SUB_SERVICES:
                return TINT_AMBER;
            case MobileSettingsIndex.SUB_AI_LAB:
                return TINT_VIOLET;
            case MobileSettingsIndex.SUB_SYNC:
                return TINT_TEAL;
            case MobileSettingsIndex.SUB_STORAGE:
                return TINT_SLATE;
            case MobileSettingsIndex.SUB_ABOUT:
            default:
                return TINT_BLUE;
        }
    }

    private static String shortEngineName(int engine) {
        switch (engine) {
            case 1:
                return "系统原生";
            case 2:
                return "IJK";
            case 3:
                return "MPV";
            case 0:
            default:
                return "Media3";
        }
    }

    static String buildSubtitleDanmuSummary(
            boolean aiUnlocked, boolean bilingualOn, boolean danmuOn) {
        String subPart = aiUnlocked ? (bilingualOn ? "双语" : "单语") : "字幕";
        return subPart + " / " + (danmuOn ? "弹幕" : "关弹幕");
    }

    private static String buildServiceSummary(MainActivity a) {
        return buildServiceSummary(a, null);
    }

    private static String buildServiceSummary(MainActivity a, Runnable onAsyncChanged) {
        boolean unlocked = AiBetaGate.isUnlocked(a);
        boolean hasAi = AiAssistantService.isConfigured(a);
        int drives = AccountPanel.loggedDriveCountFast(a, onAsyncChanged);
        if (hasAi && drives > 0) return "AI / " + drives + " 网盘";
        if (hasAi) return "AI / 网盘";
        if (drives > 0) return "已登 " + drives + " 网盘";
        return unlocked ? "网盘 / AI" : "网盘 / 追剧";
    }

    private static String describeHudMaskCompact(int mask) {
        int visible =
                mask
                        & (Prefs.HUD_PROGRESS
                                | Prefs.HUD_CLOCK
                                | Prefs.HUD_BATTERY
                                | Prefs.HUD_NET_SPEED);
        if (visible <= 0) return "已关闭";
        List<String> on = new ArrayList<>();
        if ((visible & Prefs.HUD_PROGRESS) != 0) on.add("进度");
        if ((visible & Prefs.HUD_CLOCK) != 0) on.add("时间");
        if ((visible & Prefs.HUD_BATTERY) != 0) on.add("电量");
        if ((visible & Prefs.HUD_NET_SPEED) != 0) on.add("网速");
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < on.size(); i++) {
            if (i > 0) sb.append(" · ");
            sb.append(on.get(i));
        }
        return sb.toString();
    }

    private interface SpeedCommitCallback {
        void onSpeedCommitted(float quantizedSpeed);
    }

    /**
     * Reusable iOS-style continuous {@code 0.5x–5.0x} sliding speed sheet for Settings ({@code
     * 默认播放倍速} and {@code 长按加速倍速}).
     */
    private static void showSpeedSliderSheet(
            final MainActivity a,
            String title,
            String subtitle,
            float initialSpeed,
            final float defaultResetSpeed,
            final SpeedCommitCallback onCommit) {
        final MobileTheme.Palette p = MobileTheme.of(a);
        final float[] currentRef = {PlayerSpeedSliderMath.clampAndQuantize(initialSpeed)};
        final float[] lastNotchRef = {PlayerSpeedSliderMath.matchingNotch(currentRef[0])};

        LinearLayout content = a.vertical();
        content.setTag("settings-speed-slider-sheet");
        content.setPadding(a.dp(4), a.dp(2), a.dp(4), a.dp(6));

        if (subtitle != null && !subtitle.isEmpty()) {
            TextView subTv = a.text(subtitle, 12.5f, p.textSecondary);
            subTv.setLineSpacing(a.dp(2), 1f);
            content.addView(subTv, new LinearLayout.LayoutParams(-1, -2));
            a.gap(content, 12);
        }

        // Value readout + reset pill row
        LinearLayout readoutRow = a.row();
        readoutRow.setGravity(Gravity.CENTER_VERTICAL);

        final TextView valueTv =
                a.text(PlayerSpeedSliderMath.formatSpeed(currentRef[0]), 22f, p.accent);
        valueTv.setTag("settings-speed-value-label");
        valueTv.setTypeface(null, android.graphics.Typeface.BOLD);
        if (android.os.Build.VERSION.SDK_INT >= 21) {
            valueTv.setFontFeatureSettings("tnum");
        }
        readoutRow.addView(valueTv, new LinearLayout.LayoutParams(-2, -2));
        readoutRow.addView(new View(a), new LinearLayout.LayoutParams(0, 1, 1f));

        String resetText = PlayerSpeedSliderMath.formatSpeed(defaultResetSpeed) + " 重置";
        final TextView resetBtn = a.text(resetText, 12.5f, p.textPrimary);
        resetBtn.setTag("settings-speed-reset-btn");
        resetBtn.setTypeface(null, android.graphics.Typeface.BOLD);
        resetBtn.setGravity(Gravity.CENTER);
        resetBtn.setPadding(a.dp(12), a.dp(6), a.dp(12), a.dp(6));
        resetBtn.setBackground(MobileTheme.pillBg(a, false, 12));
        MobileMotion.bindPress(resetBtn, 0.94f);
        readoutRow.addView(resetBtn, new LinearLayout.LayoutParams(-2, -2));
        content.addView(readoutRow, new LinearLayout.LayoutParams(-1, -2));
        a.gap(content, 12);

        // Slider row: [ − ] [ SeekBar 0.5x..5.0x ] [ + ]
        LinearLayout sliderRow = a.row();
        sliderRow.setGravity(Gravity.CENTER_VERTICAL);

        final TextView minusBtn = a.text("−", 18f, p.textPrimary);
        minusBtn.setTag("settings-speed-minus-btn");
        minusBtn.setContentDescription("降低倍速");
        minusBtn.setTypeface(null, android.graphics.Typeface.BOLD);
        minusBtn.setGravity(Gravity.CENTER);
        minusBtn.setBackground(MobileTheme.pillBg(a, false, 999));
        MobileMotion.bindPress(minusBtn, 0.92f);
        sliderRow.addView(minusBtn, new LinearLayout.LayoutParams(a.dp(34), a.dp(34)));

        final SeekBar slider = new SeekBar(a);
        slider.setTag("settings-speed-slider");
        slider.setMax(PlayerSpeedSliderMath.SLIDER_MAX_PROGRESS);
        slider.setProgress(PlayerSpeedSliderMath.speedToProgress(currentRef[0]));
        UiCompat.tintSeekBar(slider, p.accent, p.isDark ? Color.WHITE : p.accent);
        slider.setOnTouchListener(
                (v, ev) -> {
                    int act = ev.getActionMasked();
                    if (act == android.view.MotionEvent.ACTION_DOWN
                            || act == android.view.MotionEvent.ACTION_MOVE) {
                        if (v.getParent() != null) {
                            v.getParent().requestDisallowInterceptTouchEvent(true);
                        }
                    }
                    return false;
                });
        LinearLayout.LayoutParams sbLp = new LinearLayout.LayoutParams(0, a.dp(34), 1f);
        sbLp.leftMargin = a.dp(8);
        sbLp.rightMargin = a.dp(8);
        sliderRow.addView(slider, sbLp);

        final TextView plusBtn = a.text("+", 18f, p.textPrimary);
        plusBtn.setTag("settings-speed-plus-btn");
        plusBtn.setContentDescription("提高倍速");
        plusBtn.setTypeface(null, android.graphics.Typeface.BOLD);
        plusBtn.setGravity(Gravity.CENTER);
        plusBtn.setBackground(MobileTheme.pillBg(a, false, 999));
        MobileMotion.bindPress(plusBtn, 0.92f);
        sliderRow.addView(plusBtn, new LinearLayout.LayoutParams(a.dp(34), a.dp(34)));

        content.addView(sliderRow, new LinearLayout.LayoutParams(-1, -2));

        // Ruler scale labels (0.5× – 5×)
        final TextView[] scaleViews = new TextView[PlayerSpeedSliderMath.RULER_SCALE_LABELS.length];
        LinearLayout scaleRow = a.row();
        scaleRow.setGravity(Gravity.CENTER_VERTICAL);
        scaleRow.setPadding(a.dp(32), a.dp(4), a.dp(32), a.dp(2));
        for (int i = 0; i < PlayerSpeedSliderMath.RULER_SCALE_LABELS.length; i++) {
            if (i > 0) {
                scaleRow.addView(new View(a), new LinearLayout.LayoutParams(0, 1, 1f));
            }
            TextView stv =
                    a.text(PlayerSpeedSliderMath.RULER_SCALE_LABELS[i], 11.5f, p.textSecondary);
            if (android.os.Build.VERSION.SDK_INT >= 21) {
                stv.setFontFeatureSettings("tnum");
            }
            stv.setGravity(Gravity.CENTER);
            stv.setPadding(a.dp(4), a.dp(4), a.dp(4), a.dp(4));
            scaleViews[i] = stv;
            scaleRow.addView(stv, new LinearLayout.LayoutParams(-2, -2));
        }
        content.addView(scaleRow, new LinearLayout.LayoutParams(-1, -2));

        final Runnable syncUi =
                () -> {
                    float q = currentRef[0];
                    valueTv.setText(PlayerSpeedSliderMath.formatSpeed(q));
                    boolean isDef = Math.abs(q - defaultResetSpeed) < 0.01f;
                    resetBtn.setAlpha(isDef ? 0.45f : 1.0f);
                    resetBtn.setEnabled(!isDef);
                    for (int i = 0; i < scaleViews.length; i++) {
                        boolean hit =
                                Math.abs(q - PlayerSpeedSliderMath.RULER_SCALE_VALUES[i]) < 0.015f;
                        scaleViews[i].setTextColor(hit ? p.accent : p.textSecondary);
                        scaleViews[i].setTypeface(
                                null,
                                hit
                                        ? android.graphics.Typeface.BOLD
                                        : android.graphics.Typeface.NORMAL);
                    }
                };
        syncUi.run();

        final SpeedCommitCallback applyAndPersist =
                next -> {
                    float q = PlayerSpeedSliderMath.clampAndQuantize(next);
                    currentRef[0] = q;
                    lastNotchRef[0] = PlayerSpeedSliderMath.matchingNotch(q);
                    int prog = PlayerSpeedSliderMath.speedToProgress(q);
                    if (slider.getProgress() != prog) {
                        slider.setProgress(prog);
                    }
                    syncUi.run();
                    if (onCommit != null) {
                        onCommit.onSpeedCommitted(q);
                    }
                };

        for (int i = 0; i < scaleViews.length; i++) {
            final float jump = PlayerSpeedSliderMath.RULER_SCALE_VALUES[i];
            scaleViews[i].setOnClickListener(
                    v -> {
                        try {
                            v.performHapticFeedback(
                                    android.view.HapticFeedbackConstants.CLOCK_TICK);
                        } catch (Throwable ignored) {
                        }
                        applyAndPersist.onSpeedCommitted(jump);
                    });
        }

        minusBtn.setOnClickListener(
                v -> {
                    try {
                        v.performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK);
                    } catch (Throwable ignored) {
                    }
                    applyAndPersist.onSpeedCommitted(
                            PlayerSpeedSliderMath.stepByDelta(
                                    currentRef[0], -PlayerSpeedSliderMath.BUTTON_STEP_SIZE));
                });

        plusBtn.setOnClickListener(
                v -> {
                    try {
                        v.performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK);
                    } catch (Throwable ignored) {
                    }
                    applyAndPersist.onSpeedCommitted(
                            PlayerSpeedSliderMath.stepByDelta(
                                    currentRef[0], PlayerSpeedSliderMath.BUTTON_STEP_SIZE));
                });

        resetBtn.setOnClickListener(
                v -> {
                    try {
                        v.performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK);
                    } catch (Throwable ignored) {
                    }
                    applyAndPersist.onSpeedCommitted(defaultResetSpeed);
                });

        slider.setOnSeekBarChangeListener(
                new SeekBar.OnSeekBarChangeListener() {
                    @Override
                    public void onProgressChanged(SeekBar sb, int progress, boolean fromUser) {
                        if (!fromUser) return;
                        float q = PlayerSpeedSliderMath.progressToSpeed(progress);
                        currentRef[0] = q;
                        syncUi.run();
                        float notch = PlayerSpeedSliderMath.matchingNotch(q);
                        if (notch > 0f && Math.abs(notch - lastNotchRef[0]) >= 0.01f) {
                            lastNotchRef[0] = notch;
                            try {
                                sb.performHapticFeedback(
                                        android.view.HapticFeedbackConstants.CLOCK_TICK);
                            } catch (Throwable ignored) {
                            }
                        } else if (notch < 0f) {
                            lastNotchRef[0] = -1f;
                        }
                    }

                    @Override
                    public void onStartTrackingTouch(SeekBar sb) {}

                    @Override
                    public void onStopTrackingTouch(SeekBar sb) {
                        applyAndPersist.onSpeedCommitted(
                                PlayerSpeedSliderMath.progressToSpeed(sb.getProgress()));
                    }
                });

        MobileBottomSheet.show(a, title, content);
    }

    private static String formatSpeed(float speed) {
        return PlayerSpeedSliderMath.formatSpeed(speed);
    }

    private static String trimCompact(String text, int maxLen) {
        if (text == null) return "";
        String s = text.trim();
        return s.length() <= maxLen ? s : (s.substring(0, maxLen) + "…");
    }

    private static long estimateMediaCacheBytes(MainActivity a) {
        MediaDiskCache cur = MediaDiskCache.currentInstance();
        if (cur != null) return cur.totalCachedBytes();
        return dirSizeBytes(new File(a.getCacheDir(), "media-cache"));
    }

    private static void clearMediaDiskCache(MainActivity a) {
        MediaDiskCache cur = MediaDiskCache.currentInstance();
        if (cur != null) {
            cur.clear();
            return;
        }
        deleteChildren(new File(a.getCacheDir(), "media-cache"));
    }

    private static long dirSizeBytes(File file) {
        if (file == null || !file.exists()) return 0L;
        if (file.isFile()) return file.length();
        long sum = 0L;
        File[] children = file.listFiles();
        if (children != null) {
            for (File child : children) {
                sum += dirSizeBytes(child);
            }
        }
        return sum;
    }

    private static void deleteChildren(File dir) {
        if (dir == null || !dir.isDirectory()) return;
        File[] children = dir.listFiles();
        if (children == null) return;
        for (File child : children) {
            if (child.isDirectory()) {
                deleteChildren(child);
            }
            child.delete();
        }
    }

    static void showLiveStallTimeoutPicker(final MainActivity a, final Runnable onSaved) {
        if (a == null || a.isFinishing()) return;
        final int currentSec =
                LiveQualityPolicy.normalizeStallSwitchSeconds(
                        a.mobilePrefs()
                                .getInt(
                                        Prefs.LIVE_STALL_SWITCH_SECONDS,
                                        LiveQualityPolicy.DEFAULT_STALL_SWITCH_SECONDS));
        final int[] presetVals = {0, 3, 5, 8, 10, 15, -1};
        String customItem =
                (currentSec > 0
                                && currentSec != 3
                                && currentSec != 5
                                && currentSec != 8
                                && currentSec != 10
                                && currentSec != 15)
                        ? ("自定义秒数（当前 " + currentSec + " 秒）…")
                        : "自定义秒数…";
        String[] labels = {
            "关闭（仅手动换线）", "3 秒 · 极速换源", "5 秒 · 推荐", "8 秒 · 均衡", "10 秒", "15 秒 · 弱网容错", customItem
        };
        int selected = presetVals.length - 1;
        for (int i = 0; i < presetVals.length - 1; i++) {
            if (presetVals[i] == currentSec) {
                selected = i;
                break;
            }
        }
        MobileBottomSheet.showPicker(
                a,
                "直播卡顿自动换源超时",
                "同一频道存在多条线路时，连接或缓冲卡住超过设定时间将自动切到下一条线路",
                labels,
                selected,
                idx -> {
                    if (idx < 0 || idx >= presetVals.length) return;
                    int chosen = presetVals[idx];
                    if (chosen < 0) {
                        showCustomLiveStallTimeoutSheet(a, currentSec, onSaved);
                        return;
                    }
                    a.mobilePrefs().edit().putInt(Prefs.LIVE_STALL_SWITCH_SECONDS, chosen).apply();
                    a.toast(chosen <= 0 ? "已关闭直播卡顿自动换源" : ("已设为卡顿 " + chosen + " 秒后自动换源"));
                    if (onSaved != null) onSaved.run();
                });
    }

    private static void showCustomLiveStallTimeoutSheet(
            final MainActivity a, final int currentSec, final Runnable onSaved) {
        if (a == null || a.isFinishing()) return;
        final MobileTheme.Palette p = MobileTheme.of(a);
        LinearLayout form = a.vertical();
        form.setPadding(0, a.dp(4), 0, a.dp(6));
        String initial =
                currentSec > 0
                        ? String.valueOf(currentSec)
                        : String.valueOf(LiveQualityPolicy.DEFAULT_STALL_SWITCH_SECONDS);
        final EditText input =
                formField(a, form, "超时秒数（2–60 秒，填 0 关闭自动换源）", "例如 4 或 6", initial, false);
        input.setInputType(InputType.TYPE_CLASS_NUMBER);
        input.setImeOptions(android.view.inputmethod.EditorInfo.IME_ACTION_DONE);

        final MobileBottomSheet.SheetHandle[] handleRef = {null};
        Runnable saveAction =
                () -> {
                    String raw = input.getText() == null ? "" : input.getText().toString().trim();
                    int parsed;
                    try {
                        parsed = Integer.parseInt(raw);
                    } catch (NumberFormatException ignored) {
                        MobileMotion.shakeInvalid(input);
                        a.toast("请输入 0 或 2–60 之间的整数秒数");
                        return;
                    }
                    if (parsed < 0
                            || (parsed > 0 && parsed < LiveQualityPolicy.MIN_STALL_SWITCH_SECONDS)
                            || parsed > LiveQualityPolicy.MAX_STALL_SWITCH_SECONDS) {
                        MobileMotion.shakeInvalid(input);
                        a.toast(
                                "请输入 0（关闭）或 "
                                        + LiveQualityPolicy.MIN_STALL_SWITCH_SECONDS
                                        + "–"
                                        + LiveQualityPolicy.MAX_STALL_SWITCH_SECONDS
                                        + " 秒");
                        return;
                    }
                    int normalized = LiveQualityPolicy.normalizeStallSwitchSeconds(parsed);
                    a.mobilePrefs()
                            .edit()
                            .putInt(Prefs.LIVE_STALL_SWITCH_SECONDS, normalized)
                            .apply();
                    if (handleRef[0] != null) handleRef[0].dismiss();
                    a.toast(normalized <= 0 ? "已关闭直播卡顿自动换源" : ("已设为卡顿 " + normalized + " 秒后自动换源"));
                    if (onSaved != null) onSaved.run();
                };
        input.setOnEditorActionListener(
                (tv, actionId, event) -> {
                    if (actionId == android.view.inputmethod.EditorInfo.IME_ACTION_DONE) {
                        saveAction.run();
                        return true;
                    }
                    return false;
                });

        TextView confirmBtn = a.text("保存设置", 14.5f, p.accentOnFill);
        confirmBtn.setTypeface(null, Typeface.BOLD);
        confirmBtn.setGravity(Gravity.CENTER);
        confirmBtn.setPadding(a.dp(18), a.dp(12), a.dp(18), a.dp(12));
        confirmBtn.setBackground(MobileTheme.accentPillBg(a, 999));
        MobileMotion.bindPress(confirmBtn, 0.96f);
        confirmBtn.setOnClickListener(v -> saveAction.run());
        LinearLayout.LayoutParams btnLp = new LinearLayout.LayoutParams(-1, -2);
        btnLp.topMargin = a.dp(6);
        form.addView(confirmBtn, btnLp);

        handleRef[0] =
                MobileBottomSheet.showHandle(
                        a, "自定义直播换源超时", "连接直播流或播放缓冲卡顿超过该时长后自动切到下一线路", null, null, form, true);
    }
}
