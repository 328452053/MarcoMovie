package com.pilipala.marcomovie;

import android.content.res.ColorStateList;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.SystemClock;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;
import java.util.Collections;
import java.util.List;

/** Persistent, non-focusable information layers for TV live playback. */
final class TvLiveOsd extends FrameLayout {
    private static final long BANNER_TIMEOUT_MS = 4000L;
    private static final long STATUS_TIMEOUT_MS = 3000L;

    private final MainActivity a;
    private final LiveSession session;
    private final FrameLayout banner;
    private final TextView number;
    private final TextView name;
    private final TextView spec;
    private final TextView source;
    private final TextView monogram;
    private final ImageView logo;
    private final TextView programme;
    private final LinearLayout timeline;
    private final TextView programmeTime;
    private final TvLiveProgressView progress;
    private final TextView upcoming;
    private final TextView shortcuts;
    private final TextView state;
    private final View stateDot;
    private final TextView line;
    private final ProgressBar connectingIndicator;
    private final TvLiveNumberInput numberInput;
    private final TextView statusChip;
    private final Runnable hideBanner = this::hideBannerIfReady;
    private final Runnable hideStatus;
    private ChannelVm shown;
    private LiveCatalog.Channel diypRequestedChannel;
    private String shownLogo;
    private int logoGeneration;
    private boolean previewing;
    private boolean awaitingAttach;
    private long previewBack = -1;
    private boolean bufferNotice;
    private boolean connecting;
    private final TvLiveInputPolicy.Buffering buffering = new TvLiveInputPolicy.Buffering();
    private boolean errored;
    private boolean infoArmed;
    private LinearLayout terminalCard;

    TvLiveOsd(MainActivity a, LiveSession session) {
        super(a);
        this.a = a;
        this.session = session;
        setTag("live-osd");
        setClipChildren(false);
        setFocusable(false);

        banner = new FrameLayout(a);
        banner.setTag("live-banner");
        addView(banner, new FrameLayout.LayoutParams(-1, -1));
        int inset = a.dp(TvLiveStyle.PAGE_X);
        int safe = a.dp(TvLiveStyle.PAGE_TOP);
        boolean opaque = TvLiveStyle.reducedTransparency(a);

        // Keep the centre of the video clear; respect reduced transparency at both edges.
        LinearLayout top = a.row();
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.setPadding(inset, safe, inset, opaque ? a.dp(12) : a.dp(56));
        if (opaque) top.setBackgroundColor(TvLiveStyle.PANEL_OPAQUE);
        else
            top.setBackground(
                    new GradientDrawable(
                            GradientDrawable.Orientation.TOP_BOTTOM,
                            new int[] {0xbc0b0d11, 0x720b0d11, 0x000b0d11}));
        banner.addView(top, new FrameLayout.LayoutParams(-1, -2, Gravity.TOP));
        stateDot = new View(a);
        LinearLayout.LayoutParams dot = new LinearLayout.LayoutParams(a.dp(8), a.dp(8));
        dot.rightMargin = a.dp(8);
        top.addView(stateDot, dot);
        state = label(TvLiveStyle.T_BODY, TvLiveStyle.TEXT);
        state.setTag("live-banner-state");
        state.setTypeface(null, Typeface.BOLD);
        top.addView(state, new LinearLayout.LayoutParams(-2, -2));
        source = label(TvLiveStyle.T_SUB, TvLiveStyle.TEXT);
        LinearLayout.LayoutParams groupParams = new LinearLayout.LayoutParams(0, -2, 1f);
        groupParams.setMargins(a.dp(16), 0, a.dp(16), 0);
        top.addView(source, groupParams);
        shortcuts = label(TvLiveStyle.T_SUB, TvLiveStyle.TEXT);
        shortcuts.setTag("live-banner-shortcuts");
        shortcuts.setMaxWidth(a.windowWidth() / 3);
        LinearLayout.LayoutParams keys = new LinearLayout.LayoutParams(-2, -2);
        keys.rightMargin = a.dp(16);
        top.addView(shortcuts, keys);
        TextView clock = TvPageSurface.clock(a);
        clock.setTextColor(TvLiveStyle.TEXT);
        clock.setTextSize(TvLiveStyle.T_H2);
        clock.setTypeface(Typeface.MONOSPACE);
        TvLiveStyle.videoShadow(a, clock);
        top.addView(clock);
        LinearLayout contents = a.vertical();
        contents.setTag("live-banner-programme-card");
        contents.setFocusable(false);
        contents.setPadding(a.dp(16), a.dp(12), a.dp(16), a.dp(12));
        GradientDrawable surface =
                TvLiveStyle.rounded(a, opaque ? TvLiveStyle.PANEL_OPAQUE : 0xf0171a20, 20);
        surface.setStroke(Math.max(1, a.dp(1)), TvLiveStyle.PANEL_HAIRLINE);
        contents.setBackground(surface);
        int cardInset = TvLiveHudPolicy.programmeCardInset(a.windowWidth(), inset);
        int cardWidth = TvLiveHudPolicy.programmeCardWidth(a.windowWidth(), cardInset, a.dp(416));
        FrameLayout.LayoutParams cardParams =
                new FrameLayout.LayoutParams(cardWidth, -2, Gravity.BOTTOM | Gravity.LEFT);
        cardParams.leftMargin = cardInset;
        cardParams.bottomMargin = safe;
        banner.addView(contents, cardParams);
        LinearLayout identity = a.row();
        identity.setGravity(Gravity.CENTER_VERTICAL);
        contents.addView(identity, new LinearLayout.LayoutParams(-1, -2));
        FrameLayout logoBox = new FrameLayout(a);
        logoBox.setBackground(TvLiveStyle.rounded(a, TvLiveStyle.ROW_SELECTED, 10));
        logoBox.setClipToOutline(true);
        monogram = label(TvLiveStyle.T_SUB, TvLiveStyle.TEXT);
        monogram.setGravity(Gravity.CENTER);
        monogram.setTypeface(null, Typeface.BOLD);
        monogram.setBackground(TvLiveStyle.badge(a, TvLiveStyle.RAIL));
        logoBox.addView(monogram, new FrameLayout.LayoutParams(-1, -1));
        logo = new ImageView(a);
        logo.setScaleType(ImageView.ScaleType.FIT_CENTER);
        logo.setPadding(a.dp(3), a.dp(2), a.dp(3), a.dp(2));
        logo.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        logoBox.addView(logo, new FrameLayout.LayoutParams(-1, -1));
        identity.addView(logoBox, new LinearLayout.LayoutParams(a.dp(44), a.dp(32)));
        number = label(TvLiveStyle.T_BODY, TvLiveStyle.TEXT);
        number.setTag("live-banner-number");
        number.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
        LinearLayout.LayoutParams numberParams = new LinearLayout.LayoutParams(-2, -2);
        numberParams.leftMargin = a.dp(12);
        identity.addView(number, numberParams);
        name = label(19f, TvLiveStyle.TEXT);
        name.setTag("live-banner-name");
        name.setTypeface(null, Typeface.BOLD);
        LinearLayout.LayoutParams nameParams = new LinearLayout.LayoutParams(0, -2, 1f);
        nameParams.setMargins(a.dp(12), 0, a.dp(12), 0);
        identity.addView(name, nameParams);
        LinearLayout route = a.vertical();
        route.setGravity(Gravity.END);
        identity.addView(route, new LinearLayout.LayoutParams(-2, -2));
        line = label(TvLiveStyle.T_SUB, TvLiveStyle.TEXT);
        line.setTag("live-banner-line");
        line.setMaxWidth(a.dp(96));
        line.setGravity(Gravity.END);
        route.addView(line);
        connectingIndicator = new ProgressBar(a, null, android.R.attr.progressBarStyleHorizontal);
        connectingIndicator.setIndeterminate(true);
        connectingIndicator.setIndeterminateTintList(
                ColorStateList.valueOf(TvLiveStyle.PROGRESS_FILL));
        route.addView(connectingIndicator, new LinearLayout.LayoutParams(a.dp(72), a.dp(2)));

        spec = label(TvLiveStyle.T_CAP, TvLiveStyle.CATCHUP);
        spec.setTag("live-banner-spec");
        spec.setTypeface(null, Typeface.BOLD);
        spec.setVisibility(GONE);
        contents.addView(spec, below(4));

        programme = label(TvLiveStyle.T_BODY, TvLiveStyle.TEXT);
        programme.setTypeface(null, Typeface.BOLD);
        programme.setTag("live-banner-programme");
        contents.addView(programme, below(8));
        timeline = a.row();
        timeline.setTag("live-programme-time");
        timeline.setGravity(Gravity.CENTER_VERTICAL);
        programmeTime = label(TvLiveStyle.T_SUB, TvLiveStyle.MUTED);
        programmeTime.setTypeface(Typeface.MONOSPACE);
        timeline.addView(programmeTime, new LinearLayout.LayoutParams(0, -2, 1f));
        progress = new TvLiveProgressView(a);
        LinearLayout.LayoutParams track =
                new LinearLayout.LayoutParams(Math.min(a.dp(88), cardWidth / 4), a.dp(2));
        track.leftMargin = a.dp(12);
        timeline.addView(progress, track);
        contents.addView(timeline, below(3));
        upcoming = label(TvLiveStyle.T_SUB, TvLiveStyle.MUTED);
        upcoming.setTag("live-banner-upcoming");
        contents.addView(upcoming, below(4));
        banner.setVisibility(GONE);

        numberInput =
                new TvLiveNumberInput(
                        a,
                        (owner, index) -> {
                            if (TvLiveInputPolicy.acceptsNumber(
                                    owner == a.liveSession,
                                    LiveController.isTvLivePlayback(a),
                                    a.playbackControls != null && a.playbackControls.dialogOpen,
                                    TvLiveChannelDrawer.isShowing())) {
                                LiveController.cancelLiveStep(a);
                                if (index != owner.index)
                                    LiveController.tuneLive(a, index, LiveController.AUTO_QUALITY);
                                else showBanner(index, !a.prepared);
                            }
                        });
        addView(numberInput, numberInput.overlayParams());
        statusChip = label(TvLiveStyle.T_BODY, TvLiveStyle.TEXT);
        hideStatus = () -> fadeOut(statusChip);
        statusChip.setTag("live-status-chip");
        statusChip.setPadding(a.dp(16), a.dp(8), a.dp(16), a.dp(8));
        statusChip.setBackground(TvLiveStyle.panel(a, TvLiveStyle.ROW_RADIUS));
        FrameLayout.LayoutParams statusParams =
                new FrameLayout.LayoutParams(-2, -2, Gravity.TOP | Gravity.LEFT);
        statusParams.setMargins(inset, a.dp(80), inset, 0);
        addView(statusChip, statusParams);
        statusChip.setVisibility(GONE);
    }

    private LinearLayout.LayoutParams below(int gapDp) {
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(-1, -2);
        params.topMargin = a.dp(gapDp);
        return params;
    }

    private TextView label(float size, int color) {
        return label(size, color, "");
    }

    private TextView label(float size, int color, String text) {
        TextView view = a.text(text, size, color);
        view.setSingleLine(true);
        view.setEllipsize(TextUtils.TruncateAt.END);
        TvLiveStyle.videoShadow(a, view);
        return view;
    }

    boolean owns(LiveSession owner) {
        return session == owner;
    }

    void attach(FrameLayout root) {
        if (getParent() == root) return;
        if (getParent() instanceof ViewGroup) ((ViewGroup) getParent()).removeView(this);
        root.addView(this, new FrameLayout.LayoutParams(-1, -1));
    }

    void onPlayerAttached(int index) {
        if (index < 0 || index >= session.channels.size()) return;
        if (shown == null || shown.channel != session.channels.get(index)) {
            starting(index);
        } else if (connecting) {
            bindLogo();
            updateLine();
        }
        awaitingAttach = false;
    }

    void guideUpdated() {
        if (shown == null || !bannerVisible()) return;
        shown =
                ChannelVm.of(
                        shown.channel,
                        "",
                        shown.number,
                        Collections.emptySet(),
                        session.epgGuide,
                        System.currentTimeMillis());
        bindProgramme();
    }

    void dispose() {
        clearNumber();
        a.ui.removeCallbacks(hideBanner);
        a.ui.removeCallbacks(hideStatus);
        banner.animate().cancel();
        statusChip.animate().cancel();
        ImageLoader.unbindBitmapTarget(a, logo);
        if (getParent() instanceof ViewGroup) ((ViewGroup) getParent()).removeView(this);
    }

    boolean handleNumber(KeyEvent event) {
        return numberInput.handle(session, event);
    }

    void clearNumber() {
        numberInput.clear();
    }

    boolean bannerVisible() {
        return banner.getVisibility() == VISIBLE;
    }

    boolean hidesBannerOnBack() {
        return TvLiveInputPolicy.hidesBannerOnBack(bannerVisible(), connecting, buffering.active());
    }

    boolean openInfo() {
        boolean open = infoArmed && bannerVisible();
        infoArmed = !open;
        return open;
    }

    void dismissBanner() {
        infoArmed = false;
        a.ui.removeCallbacks(hideBanner);
        fadeOut(banner);
    }

    void preview(int index) {
        if (index < 0 || index >= session.channels.size()) return;
        clearBufferNotice();
        previewing = true;
        showBanner(index, connecting);
    }

    void cancelPreview() {
        if (!previewing) return;
        previewing = false;
        if (bannerVisible()) showBanner(session.index, connecting);
    }

    boolean handlePreviewBack(KeyEvent event) {
        if (event.getAction() == KeyEvent.ACTION_DOWN && previewing) {
            previewBack = event.getDownTime();
            LiveController.cancelLiveStep(a);
        }
        if (previewBack != event.getDownTime()) return false;
        if (event.getAction() == KeyEvent.ACTION_UP) previewBack = -1;
        return true;
    }

    void starting(int index) {
        // Web/Emby resolution can leave the previous decoder alive until playerPage.
        // Its callbacks still own their ticket but cannot announce the new channel.
        awaitingAttach = true;
        previewing = false;
        clearTerminal();
        clearBufferNotice();
        buffering.reset();
        errored = false;
        infoArmed = false;
        if (connecting
                && bannerVisible()
                && shown != null
                && index >= 0
                && index < session.channels.size()
                && shown.channel == session.channels.get(index)) {
            bindLogo();
            updateLine();
        } else {
            showBanner(index, true);
        }
    }

    void showBanner(int index, boolean pending) {
        if (index < 0 || index >= session.channels.size()) return;
        LiveCatalog.Channel channel = session.channels.get(index);
        boolean updateContent = shown == null || shown.channel != channel;
        if ((pending || previewing) && updateContent) infoArmed = false;
        shown =
                ChannelVm.of(
                        channel,
                        "",
                        index + 1,
                        Collections.emptySet(),
                        session.epgGuide,
                        System.currentTimeMillis());
        connecting = pending || awaitingAttach;
        number.setText(shown.numberLabel);
        name.setText(TvLiveHudPolicy.display(shown.name, "频道 " + shown.numberLabel));
        spec.setText(shown.specBadge);
        spec.setVisibility(shown.specBadge.isEmpty() ? GONE : VISIBLE);
        String sourceName = session.source == null ? "" : session.source.name;
        if (session.source != null
                && LiveQualityPolicy.MERGED_SOURCE_URL.equals(session.source.url)) {
            sourceName = "智能聚合";
        }
        String groupName = "";
        if (!previewing) {
            for (LiveCatalog.Group group : session.groups) {
                if (!LiveSession.FAVORITES_GROUP_NAME.equals(group.name)
                        && group.channels.contains(channel)) {
                    groupName = group.name;
                    break;
                }
            }
        }
        sourceName = TvLiveHudPolicy.display(sourceName, "");
        groupName = TvLiveHudPolicy.display(groupName, "");
        source.setText(
                groupName.isEmpty()
                        ? sourceName
                        : sourceName.isEmpty() ? groupName : groupName + " · " + sourceName);
        bindLogo();
        bindProgramme();
        updateLine();
        if (!previewing && shown.nowTitle.isEmpty() && diypRequestedChannel != channel) {
            diypRequestedChannel = channel;
            LiveController.ensureChannelEpgAsync(a, session, channel, 0L, this::guideUpdated);
        }
        boolean entering = !bannerVisible();
        banner.animate().cancel();
        banner.setVisibility(VISIBLE);
        if (FocusMotion.isReducedMotion(a) || !entering && (!updateContent || previewing)) {
            banner.setAlpha(1f);
            banner.setTranslationY(0f);
        } else {
            banner.setAlpha(entering ? 0f : .96f);
            banner.setTranslationY(0f);
            banner.animate()
                    .alpha(1f)
                    .translationY(0f)
                    .setDuration(
                            entering
                                    ? TvLiveStyle.BANNER_ENTER_MS
                                    : TvLiveStyle.BANNER_CROSSFADE_MS)
                    .setInterpolator(MotionTokens.createStandardInterpolator())
                    .start();
        }
        scheduleBannerHide();
    }

    private void bindProgramme() {
        // This is wall-clock EPG progress only. It is not a seek bar or a buffer estimate.
        String current = TvLiveHudPolicy.display(shown.nowTitle, "");
        programme.setText(
                current.isEmpty()
                        ? session.epgLoading ? "正在获取节目单…" : "暂无节目单"
                        : "正在播出  ·  " + current);
        programme.setTextColor(current.isEmpty() ? TvLiveStyle.MUTED : TvLiveStyle.TEXT);
        int split = shown.nowRange.indexOf('-');
        boolean timed =
                !current.isEmpty()
                        && shown.hasProgress
                        && split > 0
                        && split < shown.nowRange.length() - 1;
        timeline.setVisibility(timed ? VISIBLE : GONE);
        if (timed) {
            programmeTime.setText(shown.nowRange);
            progress.bind(shown.progress, true);
        }
        String next =
                shown.upcoming.isEmpty() ? "" : TvLiveHudPolicy.display(shown.upcoming.get(0), "");
        upcoming.setText(next.isEmpty() ? "" : "接下来  ·  " + next);
        upcoming.setVisibility(next.isEmpty() ? GONE : VISIBLE);
    }

    private void bindLogo() {
        if (shown == null) return;
        TvLiveStyle.bindMonogram(monogram, TvLiveHudPolicy.display(shown.name, "台"));
        // A held arrow browses the schedule, not a succession of network requests.
        String target = previewing ? "" : shown.logo;
        if (target.equals(shownLogo) && logoGeneration == a.generation) return;
        shownLogo = target;
        logoGeneration = a.generation;
        TvLiveChannelDrawer.bindChannelLogo(a, logo, monogram, target);
    }

    void prepared(List<String> badges, int width, int height) {
        if (awaitingAttach
                || terminalShowing()
                || shown == null
                || session.index < 0
                || session.index >= session.channels.size()
                || (!previewing && shown.channel != session.channels.get(session.index))) return;
        boolean wasWaiting = connecting || errored;
        connecting = false;
        errored = false;
        updateLine();
        if (wasWaiting) scheduleBannerHide();
    }

    void onBuffering(boolean active) {
        if (awaitingAttach || terminalShowing()) return;
        boolean recovered = buffering.active() && !active;
        TvLiveInputPolicy.Buffering.Notice notice =
                buffering.update(active, connecting, SystemClock.elapsedRealtime());
        if (notice != TvLiveInputPolicy.Buffering.Notice.NONE) {
            if (notice == TvLiveInputPolicy.Buffering.Notice.BANNER && !previewing) {
                showBanner(session.index, false);
            } else if (!previewing && !bannerVisible()) {
                status("正在缓冲…");
                bufferNotice = true;
            }
        }
        if (recovered) {
            clearBufferNotice();
            scheduleBannerHide();
        }
        if (bannerVisible()) updateLine();
    }

    private void clearBufferNotice() {
        if (!bufferNotice) return;
        bufferNotice = false;
        a.ui.removeCallbacks(hideStatus);
        fadeOut(statusChip);
    }

    void onError() {
        if (awaitingAttach || terminalShowing()) return;
        clearBufferNotice();
        buffering.reset();
        errored = true;
        connecting = false;
        if (!bannerVisible()) showBanner(session.index, false);
        updateLine();
        scheduleBannerHide();
    }

    boolean terminalShowing() {
        return terminalCard != null && terminalCard.getVisibility() == VISIBLE;
    }

    void showTerminal(String reason) {
        awaitingAttach = false;
        clearTerminal();
        clearBufferNotice();
        dismissBanner();
        clearNumber();
        errored = true;
        connecting = false;
        buffering.reset();
        terminalCard = a.vertical();
        terminalCard.setTag("live-terminal-card");
        terminalCard.setPadding(a.dp(24), a.dp(24), a.dp(24), a.dp(24));
        terminalCard.setBackground(TvLiveStyle.panel(a, TvLiveStyle.BANNER_RADIUS));
        TextView title = label(TvLiveStyle.T_H1, TvLiveStyle.TEXT, "直播暂时无法播放");
        title.setTypeface(null, Typeface.BOLD);
        terminalCard.addView(title, new LinearLayout.LayoutParams(-1, a.dp(40)));
        TextView detail =
                label(
                        TvLiveStyle.T_BODY,
                        TvLiveStyle.MUTED,
                        TvLiveHudPolicy.display(reason, "当前线路连接失败，请重试或选择其他频道。"));
        detail.setSingleLine(false);
        detail.setMaxLines(2);
        terminalCard.addView(detail, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout buttons = a.row();
        TvLivePill retry =
                new TvLivePill(
                        a,
                        "重试",
                        TvLiveGlyphs.Icon.REFRESH,
                        "live-terminal-retry",
                        () -> LiveController.retryLiveChannel(a));
        TvLivePill next =
                new TvLivePill(
                        a,
                        "下一台",
                        TvLiveGlyphs.Icon.CHEVRON_RIGHT,
                        "live-terminal-next",
                        () ->
                                LiveController.tuneLive(
                                        a, session.step(1), LiveController.AUTO_QUALITY));
        TvLivePill drawer =
                new TvLivePill(
                        a,
                        "频道列表",
                        TvLiveGlyphs.Icon.MORE,
                        "live-terminal-drawer",
                        () -> LiveController.chooseLiveChannel(a));
        TvLivePill[] actions =
                session.channels.size() > 1
                        ? new TvLivePill[] {retry, next, drawer}
                        : new TvLivePill[] {retry, drawer};
        for (int i = 0; i < actions.length; i++) {
            TvLivePill button = actions[i];
            LinearLayout.LayoutParams params =
                    new LinearLayout.LayoutParams(0, a.dp(TvLiveStyle.PILL_HEIGHT), 1f);
            if (i > 0) params.leftMargin = a.dp(12);
            buttons.addView(button, params);
            button.setNextFocusUpId(button.getId());
            button.setNextFocusDownId(button.getId());
            button.setNextFocusLeftId(actions[Math.max(0, i - 1)].getId());
            button.setNextFocusRightId(actions[Math.min(actions.length - 1, i + 1)].getId());
        }
        LinearLayout.LayoutParams actionsParams = new LinearLayout.LayoutParams(-1, -2);
        actionsParams.topMargin = a.dp(20);
        terminalCard.addView(buttons, actionsParams);
        addView(
                terminalCard,
                new FrameLayout.LayoutParams(
                        Math.min(a.dp(464), a.windowWidth() - a.dp(TvLiveStyle.PAGE_X * 2)),
                        -2,
                        Gravity.CENTER));
        retry.requestFocus();
    }

    private void clearTerminal() {
        if (terminalCard == null) return;
        removeView(terminalCard);
        terminalCard = null;
    }

    void status(String message) {
        bufferNotice = false;
        statusChip.animate().cancel();
        statusChip.setAlpha(1f);
        statusChip.setText(message);
        statusChip.setVisibility(VISIBLE);
        a.ui.removeCallbacks(hideStatus);
        a.ui.postDelayed(hideStatus, STATUS_TIMEOUT_MS);
    }

    private void updateLine() {
        if (shown == null) return;
        Cms.Episode episode = a.playbackControls == null ? null : a.playbackControls.resolved;
        int selected = -1;
        int count = shown.lineCount;
        if (!connecting && episode != null && episode.media != null) {
            org.json.JSONArray choices = episode.media.optJSONArray("qualities");
            if (choices != null && choices.length() > 0) count = choices.length();
            selected = LiveQualityPolicy.checkedQualityIndex(episode.media, count);
        }
        TvLiveHudPolicy.State phase =
                TvLiveHudPolicy.state(previewing, errored, connecting, buffering.active());
        int tone =
                phase == TvLiveHudPolicy.State.LIVE
                        ? TvLiveStyle.LIVE
                        : phase == TvLiveHudPolicy.State.ERROR
                                ? TvLiveStyle.FAV
                                : TvLiveStyle.MUTED;
        state.setText(phase.label);
        state.setTextColor(TvLiveStyle.TEXT);
        shortcuts.setText(previewing ? "↑↓ 选台    返回 取消" : "↑↓ 换台    确定 频道    → 设置");
        shortcuts.setVisibility(a.windowWidth() >= a.dp(800) ? VISIBLE : GONE);
        stateDot.setBackground(TvLiveStyle.rounded(a, tone, 4));
        String label =
                previewing
                        ? "松开换台"
                        : connecting || errored || count <= 1
                                ? ""
                                : selected < 0
                                        ? count + " 条线路"
                                        : "线路 " + (selected + 1) + "/" + count;
        line.setText(label);
        line.setVisibility(label.isEmpty() ? GONE : VISIBLE);
        connectingIndicator.setVisibility(
                phase.waiting() && !FocusMotion.isReducedMotion(a) ? VISIBLE : GONE);
    }

    private void scheduleBannerHide() {
        a.ui.removeCallbacks(hideBanner);
        if (!previewing && !connecting && !buffering.active() && !errored)
            a.ui.postDelayed(hideBanner, BANNER_TIMEOUT_MS);
    }

    private void hideBannerIfReady() {
        if (!previewing && !connecting && !buffering.active() && !errored) dismissBanner();
    }

    private void fadeOut(View view) {
        if (view.getVisibility() != VISIBLE) return;
        view.animate().cancel();
        if (FocusMotion.isReducedMotion(a)) view.setVisibility(GONE);
        else
            view.animate()
                    .alpha(0f)
                    .setDuration(TvLiveStyle.BANNER_EXIT_MS)
                    .setInterpolator(MotionTokens.createAccelerateInterpolator())
                    .withEndAction(() -> view.setVisibility(GONE))
                    .start();
    }
}
