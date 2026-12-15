package com.pilipala.marcomovie;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.text.InputType;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.View;
import android.widget.EditText;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.util.Locale;

/**
 * Multi-platform detail rating badges (豆瓣 / TMDB / MDBList / 烂番茄) with custom vector mini-icon
 * emblems, per-source user toggles in {@link Prefs#MOBILE_FILE}, inline API configuration guidance,
 * and a rich multi-platform rating breakdown sheet.
 */
final class MobileRatingBadges {
    static final int KIND_DOUBAN = 1;
    static final int KIND_TMDB = 2;
    static final int KIND_MDBLIST = 3;
    static final int KIND_RT_FRESH = 4;
    static final int KIND_RT_ROTTEN = 5;

    static final class State {
        double doubanScore;
        double tmdbScore;
        int mdblistScore;
        int rtPercent;
        int rtAudience;
        int metacritic;
        double imdbScore;
        double traktScore;
        TmdbService.EnrichedMeta tmdbMeta;
        boolean doubanSettled;
        boolean tmdbSettled;
        boolean mdblistSettled;

        void resetForVideo() {
            doubanScore = 0.0;
            tmdbScore = 0.0;
            mdblistScore = 0;
            rtPercent = -1;
            rtAudience = 0;
            metacritic = 0;
            imdbScore = 0.0;
            traktScore = 0.0;
            tmdbMeta = null;
            doubanSettled = false;
            tmdbSettled = false;
            mdblistSettled = false;
        }

        double effectiveDouban(Cms.Video v) {
            if (doubanScore >= 2.0 && doubanScore <= 9.9) return doubanScore;
            ImmersivePoster.Ratings local = ImmersivePoster.extractImmediateRatings(v);
            return (local.douban >= 2.0 && local.douban <= 9.9) ? local.douban : 0.0;
        }

        int effectiveRtPercent(Cms.Video v) {
            if (rtPercent >= 1 && rtPercent <= 100) return rtPercent;
            ImmersivePoster.Ratings local = ImmersivePoster.extractImmediateRatings(v);
            return (local.rtPercent >= 1 && local.rtPercent <= 100) ? local.rtPercent : -1;
        }
    }

    private MobileRatingBadges() {}

    static boolean isDoubanEnabled(MainActivity a) {
        return a == null || a.mobilePrefs().getBoolean(Prefs.DETAIL_RATING_DOUBAN, true);
    }

    static boolean isTmdbEnabled(MainActivity a) {
        return a == null || a.mobilePrefs().getBoolean(Prefs.DETAIL_RATING_TMDB, true);
    }

    static boolean isMdblistEnabled(MainActivity a) {
        return a == null || a.mobilePrefs().getBoolean(Prefs.DETAIL_RATING_MDBLIST, true);
    }

    static boolean isRtEnabled(MainActivity a) {
        return a == null || a.mobilePrefs().getBoolean(Prefs.DETAIL_RATING_RT, true);
    }

    static int enabledCount(MainActivity a) {
        int c = 0;
        if (isDoubanEnabled(a)) c++;
        if (isTmdbEnabled(a)) c++;
        if (isMdblistEnabled(a)) c++;
        if (isRtEnabled(a)) c++;
        return c;
    }

    static String settingsSummary(MainActivity a) {
        int n = enabledCount(a);
        if (n == 0) return "已全部隐藏";
        if (n == 4) return "已开启 4 项";
        StringBuilder sb = new StringBuilder();
        if (isDoubanEnabled(a)) sb.append("豆瓣");
        if (isTmdbEnabled(a)) {
            if (sb.length() > 0) sb.append(" · ");
            sb.append("TMDB");
        }
        if (isMdblistEnabled(a)) {
            if (sb.length() > 0) sb.append(" · ");
            sb.append("MDBList");
        }
        if (isRtEnabled(a)) {
            if (sb.length() > 0) sb.append(" · ");
            sb.append("烂番茄");
        }
        return sb.toString();
    }

    static boolean hasTmdbKey(MainActivity a) {
        return a != null
                && !a.secretsPrefs().getString(Prefs.SECRET_TMDB_API_KEY, "").trim().isEmpty();
    }

    static boolean isTmdbConfigured(MainActivity a) {
        return a != null
                && a.mobilePrefs().getBoolean(Prefs.TMDB_ENABLED, true)
                && hasTmdbKey(a);
    }

    static String formatDoubanScore(double score) {
        return (score >= 2.0 && score <= 9.9) ? String.format(Locale.US, "豆瓣 %.1f", score) : "";
    }

    static String formatTmdbScore(double score) {
        return (score > 0.0 && score <= 10.0) ? String.format(Locale.US, "TMDB %.1f", score) : "";
    }

    static String formatMdblistScore(int score) {
        return (score >= 1 && score <= 100) ? ("MDBList " + score) : "";
    }

    static String formatRtScore(int pct) {
        return (pct >= 1 && pct <= 100) ? ("烂番茄 " + pct + "%") : "";
    }

    /**
     * Renders the enabled rating badges (scores or API configuration guides) into {@code host}.
     */
    static void renderDetailBar(
            final MainActivity a,
            final LinearLayout host,
            final Cms.Video video,
            final State state,
            final Runnable onOpenTmdbApi,
            final Runnable onOpenMdblistApi,
            final Runnable onSettingsChanged) {
        if (a == null || host == null) return;
        host.removeAllViews();
        final State st = state != null ? state : new State();
        final MobileTheme.Palette p = MobileTheme.of(a);
        final String displayTitle =
                video != null && video.title != null ? video.title.trim() : "影片评分";

        final Runnable openBreakdown =
                () ->
                        showRatingBreakdownSheet(
                                a,
                                displayTitle,
                                video,
                                st,
                                onOpenTmdbApi,
                                onOpenMdblistApi,
                                onSettingsChanged);

        // 1. 豆瓣评分 (Keyless)
        if (isDoubanEnabled(a)) {
            double db = st.effectiveDouban(video);
            if (db >= 2.0 && db <= 9.9) {
                View badge =
                        createBadgePill(
                                a,
                                p,
                                KIND_DOUBAN,
                                formatDoubanScore(db),
                                false,
                                openBreakdown);
                badge.setTag("detail-douban-rating");
                addBadgeWithGap(a, host, badge);
            }
        }

        // 2. TMDB 评分 (Requires TMDB API Key, or backfilled via MDBList API)
        if (isTmdbEnabled(a)) {
            if (st.tmdbScore > 0.0 && st.tmdbScore <= 10.0) {
                View badge =
                        createBadgePill(
                                a,
                                p,
                                KIND_TMDB,
                                formatTmdbScore(st.tmdbScore),
                                false,
                                openBreakdown);
                badge.setTag("detail-tmdb-rating");
                addBadgeWithGap(a, host, badge);
            } else if (!isTmdbConfigured(a) && !TrackingRatingService.hasMdblistKey(a)) {
                View guide =
                        createBadgePill(
                                a,
                                p,
                                KIND_TMDB,
                                "TMDB · 配置API",
                                true,
                                () -> {
                                    if (onOpenTmdbApi != null) onOpenTmdbApi.run();
                                });
                guide.setTag("detail-tmdb-config-guide");
                addBadgeWithGap(a, host, guide);
            }
        }

        // 3. MDBList 评分 (Requires free MDBList API Key)
        if (isMdblistEnabled(a)) {
            if (st.mdblistScore >= 1 && st.mdblistScore <= 100) {
                View badge =
                        createBadgePill(
                                a,
                                p,
                                KIND_MDBLIST,
                                formatMdblistScore(st.mdblistScore),
                                false,
                                openBreakdown);
                badge.setTag("detail-mdblist-rating");
                addBadgeWithGap(a, host, badge);
            } else if (!TrackingRatingService.hasMdblistKey(a)) {
                View guide =
                        createBadgePill(
                                a,
                                p,
                                KIND_MDBLIST,
                                "MDBList · 配置API",
                                true,
                                () -> {
                                    if (onOpenMdblistApi != null) onOpenMdblistApi.run();
                                });
                guide.setTag("detail-mdblist-config-guide");
                addBadgeWithGap(a, host, guide);
            }
        }

        // 4. 烂番茄指数 (Keyless best-effort + official boost via MDBList API)
        if (isRtEnabled(a)) {
            int rt = st.effectiveRtPercent(video);
            if (rt >= 1 && rt <= 100) {
                int rtKind = rt >= 60 ? KIND_RT_FRESH : KIND_RT_ROTTEN;
                View badge =
                        createBadgePill(
                                a, p, rtKind, formatRtScore(rt), false, openBreakdown);
                badge.setTag("detail-rt-rating");
                addBadgeWithGap(a, host, badge);
            } else if (!TrackingRatingService.hasMdblistKey(a)) {
                View guide =
                        createBadgePill(
                                a,
                                p,
                                KIND_RT_FRESH,
                                "烂番茄 · 配置API",
                                true,
                                () -> {
                                    if (onOpenMdblistApi != null) onOpenMdblistApi.run();
                                });
                guide.setTag("detail-rt-config-guide");
                addBadgeWithGap(a, host, guide);
            }
        }
    }

    private static void addBadgeWithGap(MainActivity a, LinearLayout host, View badge) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
        lp.rightMargin = a.dp(7);
        host.addView(badge, lp);
    }

    /** Creates one custom-icon branded rating badge pill (Day/Night adaptive). */
    static LinearLayout createBadgePill(
            MainActivity a,
            MobileTheme.Palette p,
            int kind,
            String label,
            boolean isGuidePill,
            Runnable onClick) {
        int brandColor = brandTintForKind(kind);
        int textColor = textColorForKind(kind, p.isDark);
        int bgAlpha = isGuidePill ? (p.isDark ? 0x1A : 0x0F) : (p.isDark ? 0x2A : 0x16);
        int strokeAlpha = isGuidePill ? (p.isDark ? 0x55 : 0x42) : (p.isDark ? 0x52 : 0x38);

        LinearLayout pill = a.row();
        pill.setGravity(Gravity.CENTER_VERTICAL);
        pill.setPadding(a.dp(7), a.dp(4), a.dp(9), a.dp(4));
        pill.setBackground(
                MobileTheme.outlinedBg(
                        a,
                        MobileTheme.withAlpha(brandColor, bgAlpha),
                        MobileTheme.withAlpha(brandColor, strokeAlpha),
                        999));

        BadgeIconView icon = new BadgeIconView(a, kind);
        LinearLayout.LayoutParams icLp = new LinearLayout.LayoutParams(a.dp(15), a.dp(15));
        icLp.rightMargin = a.dp(5);
        pill.addView(icon, icLp);

        TextView tv = a.text(label, 11.5f, isGuidePill ? textColor : textColor);
        tv.setTypeface(null, Typeface.BOLD);
        tv.setSingleLine(true);
        pill.addView(tv);

        if (isGuidePill) {
            MobileIcons.IconView chevron =
                    MobileIcons.create(a, MobileIcons.IC_CHEVRON_RIGHT, 10.5f, textColor);
            chevron.setAlpha(0.75f);
            LinearLayout.LayoutParams chLp = new LinearLayout.LayoutParams(a.dp(10), a.dp(10));
            chLp.leftMargin = a.dp(2);
            pill.addView(chevron, chLp);
        }

        if (onClick != null) {
            MobileMotion.bindPress(pill, 0.94f);
            pill.setOnClickListener(v -> onClick.run());
        }
        return pill;
    }

    private static int brandTintForKind(int kind) {
        switch (kind) {
            case KIND_DOUBAN:
                return 0xFF00B51D;
            case KIND_TMDB:
                return 0xFF01B4E4;
            case KIND_MDBLIST:
                return 0xFF6366F1;
            case KIND_RT_ROTTEN:
                return 0xFF65A30D;
            case KIND_RT_FRESH:
            default:
                return 0xFFFA320A;
        }
    }

    private static int textColorForKind(int kind, boolean dark) {
        switch (kind) {
            case KIND_DOUBAN:
                return dark ? 0xFF34D399 : 0xFF047857;
            case KIND_TMDB:
                return dark ? 0xFF38BDF8 : 0xFF0369A1;
            case KIND_MDBLIST:
                return dark ? 0xFFA5B4FC : 0xFF4338CA;
            case KIND_RT_ROTTEN:
                return dark ? 0xFFBEF264 : 0xFF4D7C0F;
            case KIND_RT_FRESH:
            default:
                return dark ? 0xFFFCA5A5 : 0xFFDC2626;
        }
    }

    // =========================================================================
    // Multi-Platform Rating Breakdown Bottom Sheet (Tap any populated badge)
    // =========================================================================

    static void showRatingBreakdownSheet(
            final MainActivity a,
            final String title,
            final Cms.Video video,
            final State st,
            final Runnable onOpenTmdbApi,
            final Runnable onOpenMdblistApi,
            final Runnable onSettingsChanged) {
        if (a == null || a.isFinishing()) return;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final MobileBottomSheet.SheetHandle[] hRef = new MobileBottomSheet.SheetHandle[1];

        LinearLayout body = a.vertical();
        body.setPadding(a.dp(2), a.dp(4), a.dp(2), a.dp(8));

        double db = st.effectiveDouban(video);
        int rt = st.effectiveRtPercent(video);

        // 4 primary score cards
        addScoreDetailRow(
                a,
                p,
                body,
                KIND_DOUBAN,
                "豆瓣评分",
                db >= 2.0 ? String.format(Locale.US, "%.1f 分", db) : "暂未匹配",
                "免登录免配置 · 自动抓取豆瓣公开评分",
                null,
                null);
        addScoreDetailRow(
                a,
                p,
                body,
                KIND_TMDB,
                "TMDB 评分",
                st.tmdbScore > 0 ? String.format(Locale.US, "%.1f 分", st.tmdbScore) : "未获取",
                isTmdbConfigured(a)
                        ? (st.tmdbMeta != null && !st.tmdbMeta.genres.isEmpty()
                                ? st.tmdbMeta.genres
                                : "已通过 TMDB API 同步")
                        : "需配置免费 TMDB API Key（含海报/分集简介刮削）",
                isTmdbConfigured(a) ? null : "去配置",
                () -> {
                    if (hRef[0] != null) hRef[0].dismiss();
                    if (onOpenTmdbApi != null) onOpenTmdbApi.run();
                });
        addScoreDetailRow(
                a,
                p,
                body,
                KIND_MDBLIST,
                "MDBList 评分",
                st.mdblistScore > 0 ? (st.mdblistScore + " / 100") : "未获取",
                TrackingRatingService.hasMdblistKey(a)
                        ? "综合多平台加权指数（满分 100）"
                        : "需配置免费 MDBList API Key",
                TrackingRatingService.hasMdblistKey(a) ? null : "去配置",
                () -> {
                    if (hRef[0] != null) hRef[0].dismiss();
                    if (onOpenMdblistApi != null) onOpenMdblistApi.run();
                });
        addScoreDetailRow(
                a,
                p,
                body,
                rt > 0 && rt < 60 ? KIND_RT_ROTTEN : KIND_RT_FRESH,
                "烂番茄指数",
                rt > 0 ? (rt + "% " + (rt >= 60 ? "新鲜" : "烂")) : "未获取",
                TrackingRatingService.hasMdblistKey(a)
                        ? (st.rtAudience > 0
                                ? ("影评人新鲜度 · 观众爆米花 " + st.rtAudience + "%")
                                : "已通过 MDBList 官方接口获取")
                        : "支持免配抓取；配置免费 MDBList API 命中率大幅提升",
                TrackingRatingService.hasMdblistKey(a) ? null : "配API",
                () -> {
                    if (hRef[0] != null) hRef[0].dismiss();
                    if (onOpenMdblistApi != null) onOpenMdblistApi.run();
                });

        // Bonus extra ratings returned by MDBList (IMDb / Trakt / Metacritic)
        StringBuilder extras = new StringBuilder();
        if (st.imdbScore > 0) {
            extras.append(String.format(Locale.US, "IMDb %.1f", st.imdbScore));
        }
        if (st.traktScore > 0) {
            if (extras.length() > 0) extras.append("   ·   ");
            extras.append(String.format(Locale.US, "Trakt %.1f", st.traktScore));
        }
        if (st.metacritic > 0) {
            if (extras.length() > 0) extras.append("   ·   ");
            extras.append("Metacritic ").append(st.metacritic);
        }
        if (extras.length() > 0) {
            a.gap(body, 4);
            TextView extraTv = a.text("附加口碑：" + extras, 12f, p.textSecondary);
            extraTv.setPadding(a.dp(12), a.dp(8), a.dp(12), a.dp(8));
            extraTv.setBackground(MobileTheme.subtleBg(a, 12));
            body.addView(extraTv, new LinearLayout.LayoutParams(-1, -2));
        }

        a.gap(body, 10);
        TextView manageBtn = a.text("自定义详情页评分铭牌与 API", 13.5f, p.accent);
        manageBtn.setTypeface(null, Typeface.BOLD);
        manageBtn.setGravity(Gravity.CENTER);
        manageBtn.setPadding(a.dp(14), a.dp(11), a.dp(14), a.dp(11));
        manageBtn.setBackground(
                MobileTheme.outlinedBg(
                        a,
                        MobileTheme.withAlpha(p.accent, p.isDark ? 0x24 : 0x12),
                        MobileTheme.withAlpha(p.accent, p.isDark ? 0x55 : 0x3A),
                        14));
        MobileMotion.bindPress(manageBtn, 0.97f);
        manageBtn.setOnClickListener(
                v -> {
                    if (hRef[0] != null) hRef[0].dismiss();
                    showRatingSettingsSheet(a, onSettingsChanged);
                });
        body.addView(manageBtn, new LinearLayout.LayoutParams(-1, -2));

        hRef[0] =
                MobileBottomSheet.showHandle(
                        a,
                        title.isEmpty() ? "多平台评分" : title,
                        "多平台评分明细",
                        null,
                        null,
                        body,
                        true);
    }

    private static void addScoreDetailRow(
            MainActivity a,
            MobileTheme.Palette p,
            LinearLayout parent,
            int kind,
            String name,
            String scoreText,
            String subText,
            String actionText,
            Runnable onAction) {
        int brand = brandTintForKind(kind);
        LinearLayout row = a.row();
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(a.dp(12), a.dp(10), a.dp(12), a.dp(10));
        row.setBackground(MobileTheme.cardBg(a, 14));

        BadgeIconView icon = new BadgeIconView(a, kind);
        LinearLayout.LayoutParams icLp = new LinearLayout.LayoutParams(a.dp(26), a.dp(26));
        icLp.rightMargin = a.dp(11);
        row.addView(icon, icLp);

        LinearLayout info = a.vertical();
        LinearLayout top = a.row();
        top.setGravity(Gravity.CENTER_VERTICAL);
        TextView nameTv = a.text(name, 14f, p.textPrimary);
        nameTv.setTypeface(null, Typeface.BOLD);
        top.addView(nameTv);
        TextView scoreTv = a.text(scoreText, 13.5f, textColorForKind(kind, p.isDark));
        scoreTv.setTypeface(null, Typeface.BOLD);
        LinearLayout.LayoutParams scLp = new LinearLayout.LayoutParams(-2, -2);
        scLp.leftMargin = a.dp(8);
        top.addView(scoreTv, scLp);
        info.addView(top);

        TextView subTv = a.text(subText, 11.5f, p.textSecondary);
        subTv.setPadding(0, a.dp(2), 0, 0);
        subTv.setMaxLines(2);
        subTv.setEllipsize(TextUtils.TruncateAt.END);
        info.addView(subTv);
        row.addView(info, new LinearLayout.LayoutParams(0, -2, 1f));

        if (actionText != null && onAction != null) {
            TextView act = a.text(actionText, 12f, textColorForKind(kind, p.isDark));
            act.setTypeface(null, Typeface.BOLD);
            act.setPadding(a.dp(10), a.dp(5), a.dp(10), a.dp(5));
            act.setBackground(
                    MobileTheme.outlinedBg(
                            a,
                            MobileTheme.withAlpha(brand, p.isDark ? 0x26 : 0x16),
                            MobileTheme.withAlpha(brand, p.isDark ? 0x60 : 0x42),
                            999));
            MobileMotion.bindPress(act, 0.94f);
            act.setOnClickListener(v -> onAction.run());
            LinearLayout.LayoutParams aLp = new LinearLayout.LayoutParams(-2, -2);
            aLp.leftMargin = a.dp(8);
            row.addView(act, aLp);
        }

        LinearLayout.LayoutParams rLp = new LinearLayout.LayoutParams(-1, -2);
        rLp.bottomMargin = a.dp(8);
        parent.addView(row, rLp);
    }

    // =========================================================================
    // Settings Sheet: Custom Toggle of 4 Rating Badges + Quick API Guidance
    // =========================================================================

    static void showRatingSettingsSheet(final MainActivity a, final Runnable onChanged) {
        if (a == null || a.isFinishing()) return;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final MobileBottomSheet.SheetHandle[] hRef = new MobileBottomSheet.SheetHandle[1];

        LinearLayout box = a.vertical();
        box.setPadding(a.dp(2), a.dp(4), a.dp(2), a.dp(8));

        // Live preview strip showing the 4 custom vector icon badges
        LinearLayout previewCard = a.vertical();
        previewCard.setPadding(a.dp(12), a.dp(10), a.dp(12), a.dp(10));
        previewCard.setBackground(MobileTheme.subtleBg(a, 14));
        TextView prevLbl = a.text("详情页铭牌效果预览", 11.5f, p.textSecondary);
        prevLbl.setTypeface(null, Typeface.BOLD);
        previewCard.addView(prevLbl);
        a.gap(previewCard, 8);

        HorizontalScrollView prevScroll = new HorizontalScrollView(a);
        prevScroll.setHorizontalScrollBarEnabled(false);
        final LinearLayout prevRow = a.row();
        prevRow.setGravity(Gravity.CENTER_VERTICAL);
        prevScroll.addView(prevRow);
        previewCard.addView(prevScroll, new LinearLayout.LayoutParams(-1, -2));
        box.addView(previewCard, new LinearLayout.LayoutParams(-1, -2));
        a.gap(box, 12);

        final Runnable rebuildPreview =
                () -> {
                    prevRow.removeAllViews();
                    if (isDoubanEnabled(a)) {
                        addBadgeWithGap(
                                a, prevRow, createBadgePill(a, p, KIND_DOUBAN, "豆瓣 8.9", false, null));
                    }
                    if (isTmdbEnabled(a)) {
                        addBadgeWithGap(
                                a,
                                prevRow,
                                createBadgePill(
                                        a,
                                        p,
                                        KIND_TMDB,
                                        isTmdbConfigured(a) ? "TMDB 8.5" : "TMDB · 配置API",
                                        !isTmdbConfigured(a),
                                        null));
                    }
                    if (isMdblistEnabled(a)) {
                        boolean hasMdb = TrackingRatingService.hasMdblistKey(a);
                        addBadgeWithGap(
                                a,
                                prevRow,
                                createBadgePill(
                                        a,
                                        p,
                                        KIND_MDBLIST,
                                        hasMdb ? "MDBList 84" : "MDBList · 配置API",
                                        !hasMdb,
                                        null));
                    }
                    if (isRtEnabled(a)) {
                        addBadgeWithGap(
                                a,
                                prevRow,
                                createBadgePill(a, p, KIND_RT_FRESH, "烂番茄 93%", false, null));
                    }
                    if (prevRow.getChildCount() == 0) {
                        prevRow.addView(a.text("当前已隐藏全部评分铭牌", 12f, p.textTertiary));
                    }
                };
        rebuildPreview.run();

        Runnable notifyAll =
                () -> {
                    rebuildPreview.run();
                    if (onChanged != null) onChanged.run();
                };

        // 4 Toggle Rows
        box.addView(
                buildRatingToggleRow(
                        a,
                        p,
                        KIND_DOUBAN,
                        "rating-toggle-douban",
                        "豆瓣评分",
                        "免登录免配置 · 自动抓取豆瓣评分",
                        Prefs.DETAIL_RATING_DOUBAN,
                        notifyAll));
        a.gap(box, 8);
        box.addView(
                buildRatingToggleRow(
                        a,
                        p,
                        KIND_TMDB,
                        "rating-toggle-tmdb",
                        "TMDB 评分",
                        isTmdbConfigured(a)
                                ? "已配置 TMDB API · 自动获取 TMDB 评分与分集资料"
                                : "需配置免费 TMDB API Key（详情页也会引导配置）",
                        Prefs.DETAIL_RATING_TMDB,
                        notifyAll));
        a.gap(box, 8);
        box.addView(
                buildRatingToggleRow(
                        a,
                        p,
                        KIND_MDBLIST,
                        "rating-toggle-mdblist",
                        "MDBList 评分",
                        TrackingRatingService.hasMdblistKey(a)
                                ? "已配置 MDBList API · 展示综合评分与 IMDb/Trakt"
                                : "需配置免费 MDBList API Key（mdblist.com 获取）",
                        Prefs.DETAIL_RATING_MDBLIST,
                        notifyAll));
        a.gap(box, 8);
        box.addView(
                buildRatingToggleRow(
                        a,
                        p,
                        KIND_RT_FRESH,
                        "rating-toggle-rt",
                        "烂番茄指数",
                        TrackingRatingService.hasMdblistKey(a)
                                ? "已通过 MDBList API 增强官方影评新鲜度"
                                : "支持免配抓取热门片 · 配 MDBList API 覆盖率更高",
                        Prefs.DETAIL_RATING_RT,
                        notifyAll));

        a.gap(box, 14);
        TextView apiHdr = a.text("API 密钥快速配置", 12.5f, p.textSecondary);
        apiHdr.setTypeface(null, Typeface.BOLD);
        box.addView(apiHdr);
        a.gap(box, 8);

        box.addView(
                buildApiShortcutRow(
                        a,
                        p,
                        KIND_TMDB,
                        "TMDB 个人 API 与反代",
                        TmdbService.statusSummary(a),
                        () -> {
                            if (hRef[0] != null) hRef[0].dismiss();
                            MobileSettingsScreen.openTmdbPersonalApiFromDetail(
                                    a,
                                    () -> {
                                        if (onChanged != null) onChanged.run();
                                    });
                        }));
        a.gap(box, 8);
        box.addView(
                buildApiShortcutRow(
                        a,
                        p,
                        KIND_MDBLIST,
                        "MDBList 评分 API",
                        TrackingRatingService.mdblistStatusSummary(a),
                        () -> {
                            if (hRef[0] != null) hRef[0].dismiss();
                            showMdblistApiSheet(
                                    a,
                                    () -> {
                                        if (onChanged != null) onChanged.run();
                                    });
                        }));

        hRef[0] =
                MobileBottomSheet.showHandle(
                        a,
                        "详情页评分铭牌",
                        "自定义展示哪些平台的评分图标铭牌",
                        "完成",
                        () -> {
                            if (hRef[0] != null) hRef[0].dismiss();
                        },
                        box,
                        true);
    }

    private static View buildRatingToggleRow(
            final MainActivity a,
            final MobileTheme.Palette p,
            int kind,
            String tag,
            String title,
            String subtitle,
            final String prefKey,
            final Runnable onToggle) {
        final boolean[] checked = {a.mobilePrefs().getBoolean(prefKey, true)};
        LinearLayout row = a.row();
        row.setTag(tag);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(a.dp(12), a.dp(10), a.dp(12), a.dp(10));
        row.setBackground(MobileTheme.cardBg(a, 14));

        BadgeIconView icon = new BadgeIconView(a, kind);
        LinearLayout.LayoutParams icLp = new LinearLayout.LayoutParams(a.dp(24), a.dp(24));
        icLp.rightMargin = a.dp(11);
        row.addView(icon, icLp);

        LinearLayout info = a.vertical();
        TextView tTv = a.text(title, 14.5f, p.textPrimary);
        tTv.setTypeface(null, Typeface.BOLD);
        info.addView(tTv);
        TextView sTv = a.text(subtitle, 11.5f, p.textSecondary);
        sTv.setPadding(0, a.dp(2), 0, 0);
        sTv.setMaxLines(2);
        sTv.setEllipsize(TextUtils.TruncateAt.END);
        info.addView(sTv);
        row.addView(info, new LinearLayout.LayoutParams(0, -2, 1f));

        final TextView switchPill = a.text(checked[0] ? "已开启" : "已关闭", 11.5f, Color.WHITE);
        switchPill.setTypeface(null, Typeface.BOLD);
        switchPill.setGravity(Gravity.CENTER);
        switchPill.setPadding(a.dp(11), a.dp(5), a.dp(11), a.dp(5));
        Runnable styleSwitch =
                () -> {
                    switchPill.setText(checked[0] ? "已开启" : "已关闭");
                    switchPill.setTextColor(checked[0] ? p.accentOnFill : p.textSecondary);
                    switchPill.setBackground(
                            checked[0] ? a.bg(p.accent, 999) : MobileTheme.subtleBg(a, 999));
                };
        styleSwitch.run();
        LinearLayout.LayoutParams swLp = new LinearLayout.LayoutParams(-2, -2);
        swLp.leftMargin = a.dp(8);
        row.addView(switchPill, swLp);

        MobileMotion.bindPress(row, 0.985f);
        row.setOnClickListener(
                v -> {
                    checked[0] = !checked[0];
                    a.mobilePrefs().edit().putBoolean(prefKey, checked[0]).apply();
                    styleSwitch.run();
                    if (onToggle != null) onToggle.run();
                });
        return row;
    }

    private static View buildApiShortcutRow(
            MainActivity a,
            MobileTheme.Palette p,
            int kind,
            String title,
            String statusText,
            Runnable onClick) {
        LinearLayout row = a.row();
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(a.dp(12), a.dp(11), a.dp(12), a.dp(11));
        row.setBackground(MobileTheme.cardBg(a, 14));

        BadgeIconView icon = new BadgeIconView(a, kind);
        LinearLayout.LayoutParams icLp = new LinearLayout.LayoutParams(a.dp(22), a.dp(22));
        icLp.rightMargin = a.dp(10);
        row.addView(icon, icLp);

        TextView tTv = a.text(title, 13.5f, p.textPrimary);
        tTv.setTypeface(null, Typeface.BOLD);
        tTv.setSingleLine(true);
        tTv.setEllipsize(TextUtils.TruncateAt.END);
        row.addView(tTv, new LinearLayout.LayoutParams(0, -2, 1f));

        TextView stTv = a.text(statusText, 12f, p.textSecondary);
        stTv.setPadding(a.dp(6), 0, a.dp(4), 0);
        row.addView(stTv);

        MobileIcons.IconView chev =
                MobileIcons.create(a, MobileIcons.IC_CHEVRON_RIGHT, 14f, p.textTertiary);
        row.addView(chev, new LinearLayout.LayoutParams(a.dp(14), a.dp(14)));

        MobileMotion.bindPress(row, 0.98f);
        row.setOnClickListener(v -> onClick.run());
        return row;
    }

    // =========================================================================
    // MDBList API Key Setup + Live Connectivity Test Sheet
    // =========================================================================

    static void showMdblistApiSheet(final MainActivity a, final Runnable onSaved) {
        if (a == null || a.isFinishing()) return;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final SharedPreferences sec = a.secretsPrefs();
        final boolean saved = !sec.getString(Prefs.SECRET_MDBLIST_API_KEY, "").trim().isEmpty();

        LinearLayout box = a.vertical();
        box.setPadding(a.dp(2), a.dp(4), a.dp(2), a.dp(6));

        // Branded info header card
        LinearLayout introCard = a.row();
        introCard.setGravity(Gravity.CENTER_VERTICAL);
        introCard.setPadding(a.dp(12), a.dp(10), a.dp(12), a.dp(10));
        introCard.setBackground(
                MobileTheme.outlinedBg(
                        a,
                        MobileTheme.withAlpha(0xFF6366F1, p.isDark ? 0x22 : 0x12),
                        MobileTheme.withAlpha(0xFF6366F1, p.isDark ? 0x55 : 0x38),
                        14));
        BadgeIconView mdbIcon = new BadgeIconView(a, KIND_MDBLIST);
        LinearLayout.LayoutParams miLp = new LinearLayout.LayoutParams(a.dp(28), a.dp(28));
        miLp.rightMargin = a.dp(10);
        introCard.addView(mdbIcon, miLp);
        TextView introTv =
                a.text(
                        "一个免费 MDBList API Key 即可同时解锁 MDBList 综合评分、官方烂番茄指数以及 IMDb / Trakt 评分明细（每日 1000 次免费查询，本地 24h 缓存）。",
                        12f,
                        p.textPrimary);
        introTv.setLineSpacing(a.dp(2.5f), 1f);
        introCard.addView(introTv, new LinearLayout.LayoutParams(0, -2, 1f));
        box.addView(introCard, new LinearLayout.LayoutParams(-1, -2));
        a.gap(box, 12);

        TextView lbl = a.text("MDBList API Key", 12.5f, p.textPrimary);
        lbl.setTypeface(null, Typeface.BOLD);
        box.addView(lbl);
        a.gap(box, 6);

        final EditText input = new EditText(a);
        input.setTag("mdblist-key-input");
        input.setHint(saved ? "已保存（留空保留原密钥，输入新密钥替换）" : "粘贴你的 MDBList API Key");
        input.setHintTextColor(p.textTertiary);
        input.setTextColor(p.textPrimary);
        input.setTextSize(14f);
        input.setSingleLine(true);
        input.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        input.setPadding(a.dp(12), a.dp(11), a.dp(12), a.dp(11));
        input.setBackground(MobileTheme.subtleBg(a, 12));
        box.addView(input, new LinearLayout.LayoutParams(-1, -2));
        a.gap(box, 8);

        final TextView testStatus = a.text("", 12.5f, p.textSecondary);
        testStatus.setTag("mdblist-test-status");
        testStatus.setVisibility(View.GONE);
        testStatus.setPadding(a.dp(4), a.dp(2), a.dp(4), a.dp(4));
        box.addView(testStatus, new LinearLayout.LayoutParams(-1, -2));

        TextView testBtn = a.text("测试连接", 13.5f, p.textPrimary);
        testBtn.setTag("mdblist-test-btn");
        testBtn.setTypeface(null, Typeface.BOLD);
        testBtn.setGravity(Gravity.CENTER);
        testBtn.setPadding(a.dp(14), a.dp(11), a.dp(14), a.dp(11));
        testBtn.setBackground(MobileTheme.subtleBg(a, 14));
        MobileMotion.bindPress(testBtn, 0.97f);
        testBtn.setOnClickListener(
                v -> {
                    String typed = input.getText().toString().trim();
                    final String effectiveKey =
                            typed.isEmpty()
                                    ? sec.getString(Prefs.SECRET_MDBLIST_API_KEY, "").trim()
                                    : typed;
                    if (effectiveKey.isEmpty()) {
                        input.setError("请先粘贴 MDBList API Key");
                        return;
                    }
                    testStatus.setVisibility(View.VISIBLE);
                    testStatus.setTextColor(p.textSecondary);
                    testStatus.setText("正在测试连接 MDBList…");
                    final int ticket = a.generation;
                    a.worker.execute(
                            () -> {
                                final String err =
                                        TrackingRatingService.testMdblistConnectivity(effectiveKey);
                                a.ui.post(
                                        () -> {
                                            if (a.isFinishing() || ticket != a.generation) return;
                                            testStatus.setVisibility(View.VISIBLE);
                                            if (err == null) {
                                                testStatus.setTextColor(p.success);
                                                testStatus.setText("✓ 连接成功（已连通 MDBList 与烂番茄评分服务）");
                                            } else {
                                                testStatus.setTextColor(p.danger);
                                                testStatus.setText("✕ " + err);
                                            }
                                        });
                            });
                });
        box.addView(testBtn, new LinearLayout.LayoutParams(-1, a.dp(42)));
        a.gap(box, 10);

        TextView guideTv =
                a.text(
                        "获取步骤：\n1. 浏览器访问 mdblist.com 并免费登录（支持 Trakt 账号登录）\n2. 打开右上角「Preferences（偏好设置）」\n3. 向下滚动找到「API Key」，点击生成并复制到上方",
                        12f,
                        p.textSecondary);
        guideTv.setLineSpacing(a.dp(3), 1f);
        guideTv.setPadding(a.dp(12), a.dp(10), a.dp(12), a.dp(10));
        guideTv.setBackground(MobileTheme.subtleBg(a, 12));
        box.addView(guideTv, new LinearLayout.LayoutParams(-1, -2));
        a.gap(box, 8);

        TextView privacyTv =
                a.text(
                        "安全说明：MDBList API Key 保存在本机应用私有偏好中，不加密，不随系统备份或云同步上传。",
                        11.5f,
                        p.textTertiary);
        privacyTv.setLineSpacing(a.dp(2), 1f);
        box.addView(privacyTv, new LinearLayout.LayoutParams(-1, -2));

        final MobileBottomSheet.SheetHandle[] hRef = new MobileBottomSheet.SheetHandle[1];
        Runnable onSave =
                () -> {
                    String value = input.getText().toString().trim();
                    if (value.isEmpty() && !saved) {
                        input.setError("请先填写 MDBList API Key");
                        return;
                    }
                    if (!value.isEmpty()) {
                        sec.edit().putString(Prefs.SECRET_MDBLIST_API_KEY, value).apply();
                    }
                    TrackingRatingService.clearMdblistCache(a);
                    if (hRef[0] != null) hRef[0].dismiss();
                    a.toast("MDBList API 已保存");
                    if (onSaved != null) onSaved.run();
                };

        if (saved) {
            a.gap(box, 10);
            TextView removeBtn = a.text("移除已保存的密钥", 13.5f, p.danger);
            removeBtn.setTypeface(null, Typeface.BOLD);
            removeBtn.setGravity(Gravity.CENTER);
            removeBtn.setPadding(a.dp(14), a.dp(11), a.dp(14), a.dp(11));
            removeBtn.setBackground(
                    MobileTheme.outlinedBg(
                            a,
                            MobileTheme.withAlpha(p.danger, p.isDark ? 0x22 : 0x12),
                            MobileTheme.withAlpha(p.danger, 0x55),
                            14));
            MobileMotion.bindPress(removeBtn, 0.97f);
            removeBtn.setOnClickListener(
                    v ->
                            MobileBottomSheet.showConfirm(
                                    a,
                                    "移除 MDBList API Key？",
                                    "之后可随时重新填写。",
                                    "移除",
                                    true,
                                    () -> {
                                        sec.edit().remove(Prefs.SECRET_MDBLIST_API_KEY).apply();
                                        TrackingRatingService.clearMdblistCache(a);
                                        if (hRef[0] != null) hRef[0].dismiss();
                                        a.toast("已移除 MDBList API Key");
                                        if (onSaved != null) onSaved.run();
                                    }));
            box.addView(removeBtn, new LinearLayout.LayoutParams(-1, a.dp(42)));
        }

        hRef[0] =
                MobileBottomSheet.showHandle(
                        a,
                        "MDBList 评分 API",
                        "解锁 MDBList 综合评分与官方烂番茄指数",
                        "保存",
                        onSave,
                        box,
                        true);
    }

    // =========================================================================
    // Custom Vector Mini-Icon View (24x24 virtual canvas, anti-aliased)
    // =========================================================================

    static final class BadgeIconView extends View {
        private final int kind;
        private final Paint fillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rect = new RectF();
        private final Path path = new Path();

        BadgeIconView(Context context, int kind) {
            super(context);
            this.kind = kind;
            fillPaint.setStyle(Paint.Style.FILL);
            strokePaint.setStyle(Paint.Style.STROKE);
            strokePaint.setStrokeCap(Paint.Cap.ROUND);
            strokePaint.setStrokeJoin(Paint.Join.ROUND);
        }

        @Override
        protected void onDraw(Canvas c) {
            super.onDraw(c);
            float w = getWidth();
            float h = getHeight();
            if (w <= 0f || h <= 0f) return;
            float s = Math.min(w, h) / 24f;
            float ox = (w - 24f * s) * 0.5f;
            float oy = (h - 24f * s) * 0.5f;
            c.save();
            c.translate(ox, oy);
            c.scale(s, s);
            switch (kind) {
                case KIND_DOUBAN:
                    drawDoubanIcon(c);
                    break;
                case KIND_TMDB:
                    drawTmdbIcon(c);
                    break;
                case KIND_MDBLIST:
                    drawMdblistIcon(c);
                    break;
                case KIND_RT_ROTTEN:
                    drawRottenSplatIcon(c);
                    break;
                case KIND_RT_FRESH:
                default:
                    drawFreshTomatoIcon(c);
                    break;
            }
            c.restore();
        }

        /** Rounded Douban emerald emblem with crisp minimalist geometric "豆" strokes. */
        private void drawDoubanIcon(Canvas c) {
            fillPaint.setColor(0xFF00B51D);
            rect.set(1.5f, 1.5f, 22.5f, 22.5f);
            c.drawRoundRect(rect, 5.5f, 5.5f, fillPaint);

            strokePaint.setColor(Color.WHITE);
            strokePaint.setStrokeWidth(1.9f);
            // Top bar of "豆"
            c.drawLine(6.2f, 6.4f, 17.8f, 6.4f, strokePaint);
            // Middle inner box
            rect.set(7.2f, 9.4f, 16.8f, 14.0f);
            c.drawRoundRect(rect, 1.3f, 1.3f, strokePaint);
            // Two lower legs
            c.drawLine(9.5f, 14.4f, 8.8f, 17.0f, strokePaint);
            c.drawLine(14.5f, 14.4f, 15.2f, 17.0f, strokePaint);
            // Bottom base line
            c.drawLine(5.8f, 18.0f, 18.2f, 18.0f, strokePaint);
        }

        /** TMDB ocean-navy pill with signature cyan-mint dual-capsule & lens circle mark. */
        private void drawTmdbIcon(Canvas c) {
            fillPaint.setColor(0xFF0D253F);
            rect.set(1.5f, 1.5f, 22.5f, 22.5f);
            c.drawRoundRect(rect, 5.5f, 5.5f, fillPaint);

            // Top signature TMDB mint-aqua capsule bar
            fillPaint.setColor(0xFF90CEA1);
            rect.set(4.5f, 6.2f, 15.5f, 10.6f);
            c.drawRoundRect(rect, 2.2f, 2.2f, fillPaint);

            // Top-right cyan lens dot
            fillPaint.setColor(0xFF01B4E4);
            c.drawCircle(18.1f, 8.4f, 2.2f, fillPaint);

            // Bottom-left cyan dot
            c.drawCircle(6.7f, 15.6f, 2.2f, fillPaint);

            // Bottom-right cyan-blue capsule bar
            fillPaint.setColor(0xFF01B4E4);
            rect.set(10.2f, 13.4f, 19.5f, 17.8f);
            c.drawRoundRect(rect, 2.2f, 2.2f, fillPaint);
        }

        /** MDBList indigo prism with 3-bar rating list and gold star sparkle. */
        private void drawMdblistIcon(Canvas c) {
            fillPaint.setColor(0xFF5B5CE6);
            rect.set(1.5f, 1.5f, 22.5f, 22.5f);
            c.drawRoundRect(rect, 5.5f, 5.5f, fillPaint);

            // 3 crisp rating list bars
            fillPaint.setColor(Color.WHITE);
            rect.set(5.2f, 6.8f, 13.2f, 9.2f);
            c.drawRoundRect(rect, 1.2f, 1.2f, fillPaint);
            rect.set(5.2f, 11.2f, 16.5f, 13.6f);
            c.drawRoundRect(rect, 1.2f, 1.2f, fillPaint);
            rect.set(5.2f, 15.6f, 14.0f, 18.0f);
            c.drawRoundRect(rect, 1.2f, 1.2f, fillPaint);

            // Top-right 4-point rating star in warm amber-gold
            fillPaint.setColor(0xFFFBBF24);
            path.reset();
            path.moveTo(17.6f, 4.4f);
            path.lineTo(18.5f, 7.1f);
            path.lineTo(21.1f, 8.0f);
            path.lineTo(18.5f, 8.9f);
            path.lineTo(17.6f, 11.6f);
            path.lineTo(16.7f, 8.9f);
            path.lineTo(14.1f, 8.0f);
            path.lineTo(16.7f, 7.1f);
            path.close();
            c.drawPath(path, fillPaint);
        }

        /** Fresh Rotten Tomatoes emblem: vivid crimson tomato with glossy arc and green calyx. */
        private void drawFreshTomatoIcon(Canvas c) {
            // Plump tomato body
            fillPaint.setColor(0xFFFA320A);
            rect.set(2.4f, 6.0f, 21.6f, 22.2f);
            c.drawOval(rect, fillPaint);

            // Soft upper specular highlight
            fillPaint.setColor(0x55FFFFFF);
            rect.set(5.6f, 8.6f, 10.6f, 12.0f);
            c.drawOval(rect, fillPaint);

            // Crisp green leafy calyx crown + stem
            fillPaint.setColor(0xFF22C55E);
            path.reset();
            path.moveTo(12.0f, 6.4f);
            path.lineTo(8.2f, 4.6f);
            path.lineTo(9.8f, 7.8f);
            path.lineTo(6.2f, 8.8f);
            path.lineTo(10.8f, 9.4f);
            path.lineTo(12.0f, 11.2f);
            path.lineTo(13.2f, 9.4f);
            path.lineTo(17.8f, 8.8f);
            path.lineTo(14.2f, 7.8f);
            path.lineTo(15.8f, 4.6f);
            path.close();
            c.drawPath(path, fillPaint);

            strokePaint.setColor(0xFF16A34A);
            strokePaint.setStrokeWidth(1.8f);
            c.drawLine(12.0f, 6.4f, 12.7f, 2.8f, strokePaint);
        }

        /** Rotten (<60%) green splat emblem. */
        private void drawRottenSplatIcon(Canvas c) {
            fillPaint.setColor(0xFF65A30D);
            path.reset();
            path.moveTo(12.0f, 2.6f);
            path.lineTo(14.6f, 6.8f);
            path.lineTo(19.6f, 5.2f);
            path.lineTo(17.8f, 10.4f);
            path.lineTo(22.0f, 13.6f);
            path.lineTo(16.8f, 15.2f);
            path.lineTo(18.0f, 20.6f);
            path.lineTo(12.8f, 17.8f);
            path.lineTo(9.2f, 21.8f);
            path.lineTo(8.6f, 16.4f);
            path.lineTo(3.0f, 16.0f);
            path.lineTo(6.8f, 11.8f);
            path.lineTo(3.6f, 6.8f);
            path.lineTo(9.4f, 7.6f);
            path.close();
            c.drawPath(path, fillPaint);

            // Inner lighter splat core
            fillPaint.setColor(0xFFA3E635);
            c.drawCircle(12.0f, 12.2f, 3.6f, fillPaint);
        }
    }
}
