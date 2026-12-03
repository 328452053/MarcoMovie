package com.pilipala.marcomovie;

import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.TextureView;
import android.view.View;
import android.view.ViewTreeObserver;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.media3.common.C;
import androidx.media3.common.MediaItem;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.common.VideoSize;
import androidx.media3.exoplayer.DefaultLoadControl;
import androidx.media3.exoplayer.ExoPlayer;

import java.lang.ref.WeakReference;
import java.util.LinkedHashSet;
import java.util.WeakHashMap;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.Future;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;

/** One real episode per focusable tile, with still imagery independent of focus. */
final class TvEpisodeFocusCard extends LinearLayout {
    static final float SUMMARY_SP = 12.5f;
    private static final int FOCUS_DELAY_MS = 600;
    private static final int CLIP_LIMIT_MS = 5500;
    private static final int LOAD_TIMEOUT_MS = 9500;
    private static final ThreadPoolExecutor LOOKUPS = pool("tv-episode-metadata", 2, 12);
    private static final ThreadPoolExecutor SAMPLES = pool("tv-episode-sample", 1, 1);
    private static WeakReference<TvEpisodeFocusCard> motionOwner = new WeakReference<>(null);
    private static final WeakHashMap<View, Viewport> VIEWPORTS = new WeakHashMap<>();

    private static ThreadPoolExecutor pool(String name, int workers, int pending) {
        ThreadPoolExecutor pool =
                new ThreadPoolExecutor(
                        workers,
                        workers,
                        25,
                        TimeUnit.SECONDS,
                        new ArrayBlockingQueue<>(pending),
                        r -> {
                            Thread t = new Thread(r, name);
                            t.setDaemon(true);
                            return t;
                        },
                        new ThreadPoolExecutor.AbortPolicy());
        pool.allowCoreThreadTimeOut(true);
        return pool;
    }

    /**
     * A single viewport observer per window. Only the settled, visible tiles start image/metadata
     * work.
     */
    private static final class Viewport
            implements ViewTreeObserver.OnScrollChangedListener,
                    ViewTreeObserver.OnGlobalLayoutListener,
                    Runnable {
        final View root;
        final LinkedHashSet<TvEpisodeFocusCard> cards = new LinkedHashSet<>();
        boolean scheduled;

        Viewport(View root) {
            this.root = root;
            root.getViewTreeObserver().addOnScrollChangedListener(this);
            root.getViewTreeObserver().addOnGlobalLayoutListener(this);
        }

        void schedule() {
            // Coalesce frequent scroll and layout callbacks. Plain rendering never queues network
            // work.
            if (!scheduled) {
                scheduled = true;
                root.postDelayed(this, 110);
            }
        }

        @Override
        public void onGlobalLayout() {
            schedule();
        }

        @Override
        public void onScrollChanged() {
            schedule();
        }

        @Override
        public void run() {
            scheduled = false;
            for (TvEpisodeFocusCard card : cards) card.updateVisibility();
        }

        void remove(TvEpisodeFocusCard card) {
            cards.remove(card);
            if (!cards.isEmpty()) return;
            root.removeCallbacks(this);
            ViewTreeObserver observer = root.getViewTreeObserver();
            if (observer.isAlive()) {
                observer.removeOnScrollChangedListener(this);
                observer.removeOnGlobalLayoutListener(this);
            }
            VIEWPORTS.remove(root);
        }
    }

    private final MainActivity host;
    private final Handler clock = new Handler(Looper.getMainLooper());
    private final FrameLayout media;
    private final ImageView art;
    private final TextView placeholder, state, number, status, title, summary;
    private final Object stillOwner = new Object(), frameOwner = new Object();
    private final Rect visibleBounds = new Rect();
    private final Runnable retryLookup = this::startLookup;
    private final Cms.Site site;
    private final Cms.Video video;
    private Future<?> lookup, sampleTask;
    private Viewport viewport;
    private Cms.Episode episode;
    private TvSeriesScraper.ScrapedEpisode scraped;
    private String label = "", statusLabel = "", stillUrl = "";
    private TvEpisodeMetadata info;
    private int epoch, motionEpoch, ticket, frameRun;
    private Bitmap still;
    private TextureView surface;
    private ExoPlayer clip;
    private boolean moving, visibleTile, lookedUp, motionArmed, suppressMotionUntilRefocus;

    TvEpisodeFocusCard(MainActivity host, Cms.Site site, Cms.Video video) {
        super(host);
        this.host = host;
        this.site = site;
        this.video = video;
        setOrientation(VERTICAL);
        setFocusable(true);
        setFocusableInTouchMode(host.isTvDevice());
        UiCompat.setDefaultFocusHighlightEnabled(this, false);
        setClickable(true);
        setDescendantFocusability(FOCUS_BLOCK_DESCENDANTS);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_YES);
        setAccessibilityDelegate(
                new View.AccessibilityDelegate() {
                    @Override
                    public void onInitializeAccessibilityNodeInfo(
                            View source, android.view.accessibility.AccessibilityNodeInfo node) {
                        super.onInitializeAccessibilityNodeInfo(source, node);
                        node.setClassName(android.widget.Button.class.getName());
                    }
                });
        int pad = host.dp(4);
        setPadding(pad, pad, pad, host.dp(6));

        media =
                new FrameLayout(host) {
                    @Override
                    protected void onMeasure(int widthSpec, int heightSpec) {
                        int width = MeasureSpec.getSize(widthSpec);
                        super.onMeasure(
                                widthSpec,
                                MeasureSpec.makeMeasureSpec(
                                        Math.max(1, Math.round(width * 9f / 16f)),
                                        MeasureSpec.EXACTLY));
                    }
                };
        GradientDrawable matte = new GradientDrawable();
        matte.setColor(0xff111a23);
        matte.setCornerRadius(host.dp(5));
        media.setBackground(matte);
        media.setClipToOutline(true);
        addView(media, new LayoutParams(-1, -2));
        art = new ImageView(host);
        art.setTag("episode-preview-art");
        art.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        art.setScaleType(ImageView.ScaleType.FIT_CENTER);
        media.addView(art, new FrameLayout.LayoutParams(-1, -1));
        placeholder = host.text("暂无本集画面", 12, 0xffaab4c1);
        placeholder.setGravity(Gravity.CENTER);
        media.addView(placeholder, new FrameLayout.LayoutParams(-1, -1));

        state = field("episode-preview-state", 11, Color.WHITE, 1);
        state.setGravity(Gravity.CENTER);
        state.setBackground(host.bg(0xdd111923, 4));
        state.setPadding(host.dp(5), host.dp(2), host.dp(5), host.dp(2));
        state.setVisibility(GONE);
        FrameLayout.LayoutParams badge =
                new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM | Gravity.END);
        badge.setMarginEnd(host.dp(5));
        badge.bottomMargin = host.dp(5);
        media.addView(state, badge);

        LinearLayout body = host.vertical();
        body.setPadding(host.dp(4), host.dp(3), host.dp(4), 0);
        addView(body, new LayoutParams(-1, -2));
        LinearLayout labels = new LinearLayout(host);
        labels.setGravity(Gravity.CENTER_VERTICAL);
        body.addView(labels, new LayoutParams(-1, -2));
        number = field("episode-card-number", 14, 0xfff4f7fb, 1);
        number.setTypeface(null, Typeface.BOLD);
        labels.addView(number, new LayoutParams(0, -2, 1f));
        status = field("episode-card-status", 11, 0xff93dbbd, 1);
        status.setTypeface(null, Typeface.BOLD);
        labels.addView(status);
        title = field("episode-preview-title", 15, Color.WHITE, 1);
        title.setTypeface(null, Typeface.BOLD);
        body.addView(title, new LayoutParams(-1, -2));
        summary = field("episode-preview-summary", SUMMARY_SP, 0xffcdd5df, 2);
        summary.setMinLines(2);
        body.addView(summary, new LayoutParams(-1, -2));
        applyStyle(false);
    }

    @Override
    protected void onSizeChanged(int width, int height, int oldWidth, int oldHeight) {
        super.onSizeChanged(width, height, oldWidth, oldHeight);
        if (status != null && width != oldWidth) status.setMaxWidth(width / 3);
    }

    private TextView field(String tag, float sp, int color, int lines) {
        TextView view = host.text("", sp, color);
        view.setTag(tag);
        view.setIncludeFontPadding(false);
        view.setMaxLines(lines);
        view.setEllipsize(TextUtils.TruncateAt.END);
        view.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        return view;
    }

    void bindEpisode(
            Cms.Episode next,
            TvSeriesScraper.ScrapedEpisode nextScraped,
            String numberLabel,
            String watchStatus) {
        dropResources();
        episode = next;
        scraped = nextScraped;
        label =
                numberLabel == null || numberLabel.trim().isEmpty()
                        ? next == null || next.name == null ? "" : next.name.trim()
                        : numberLabel.trim();
        statusLabel = watchStatus == null ? "" : watchStatus.trim();
        info = TvEpisodeMetadata.fromSource(next);
        ticket = host.generation;
        lookedUp = false;
        suppressMotionUntilRefocus = false;
        status.setText(statusLabel);
        status.setVisibility(statusLabel.isEmpty() ? GONE : VISIBLE);
        presentText();
        showStill();
        applyStyle(hasFocus());
        if (viewport != null) viewport.schedule();
    }

    Cms.Episode focusedEpisode() {
        return hasFocus() ? episode : null;
    }

    Cms.Episode boundEpisode() {
        return episode;
    }

    private void applyStyle(boolean focus) {
        GradientDrawable panel = new GradientDrawable();
        panel.setCornerRadius(host.dp(8));
        panel.setColor(focus ? 0xff263e4b : 0xff1c2732);
        panel.setStroke(
                Math.max(1, host.dp(focus ? 3 : 1)),
                focus ? 0xff8fe7cf : !statusLabel.isEmpty() ? 0xff668f81 : 0xff43505d);
        setBackground(panel);
    }

    private boolean onScreen() {
        return isAttachedToWindow()
                && getWindowVisibility() == VISIBLE
                && isShown()
                && getLocalVisibleRect(visibleBounds)
                && !visibleBounds.isEmpty();
    }

    private void updateVisibility() {
        boolean visible =
                episode != null && ticket == host.generation && hasWindowFocus() && onScreen();
        if (!visible) {
            if (visibleTile) dropResources();
            return;
        }
        if (!visibleTile) {
            visibleTile = true;
            bindStill(epoch);
            startLookup();
        }
        if (hasFocus()) armMotion();
    }

    private boolean current(int id) {
        return id == epoch
                && visibleTile
                && episode != null
                && ticket == host.generation
                && onScreen();
    }

    private void startLookup() {
        if (!current(epoch)
                || lookedUp
                || lookup != null
                || (!info.overview.isEmpty() && !info.stillUrl.isEmpty())) return;
        final int id = epoch;
        final Cms.Episode selected = episode;
        final TvSeriesScraper.ScrapedEpisode identity = scraped;
        try {
            lookup =
                    LOOKUPS.submit(
                            () -> {
                                TvEpisodeMetadata resolved =
                                        TvEpisodeMetadata.resolve(
                                                host, site, video, selected, identity);
                                clock.post(
                                        () -> {
                                            if (id != epoch) return;
                                            lookup = null;
                                            if (!current(id)) return;
                                            lookedUp = true;
                                            info = resolved;
                                            presentText();
                                            bindStill(id);
                                        });
                            });
        } catch (RejectedExecutionException full) {
            clock.removeCallbacks(retryLookup);
            clock.postDelayed(retryLookup, 350);
        }
    }

    private void armMotion() {
        if (suppressMotionUntilRefocus
                || motionArmed
                || !current(epoch)
                || !hasFocus()
                || !hasWindowFocus()
                || host.reduced) return;
        motionArmed = true;
        final int id = ++motionEpoch;
        clock.postDelayed(
                () -> {
                    if (!mayAnimate(id) || host.player != null) return;
                    TvEpisodeFocusCard previous = motionOwner.get();
                    if (previous != null && previous != this) previous.stopMotion();
                    motionOwner = new WeakReference<>(this);
                    if (!info.clipUrl.isEmpty()) {
                        startClip(id, info.clipUrl, 0, CLIP_LIMIT_MS, false);
                    } else if (frameCount(info.frameUrls.size(), info.frameIntervalMs) > 0) {
                        startFrames(id);
                    } else {
                        String local = TvLocalEpisodeSample.candidate(episode.url);
                        if (!local.isEmpty()) {
                            try {
                                sampleTask =
                                        SAMPLES.submit(
                                                () -> {
                                                    long[] window =
                                                            TvLocalEpisodeSample.inspect(
                                                                    host, local);
                                                    if (window != null)
                                                        clock.post(
                                                                () -> {
                                                                    if (mayAnimate(id)
                                                                            && host.player == null)
                                                                        startClip(
                                                                                id, local,
                                                                                window[0],
                                                                                window[1], true);
                                                                });
                                                });
                            } catch (RejectedExecutionException busy) {
                                /* retain the still */
                            }
                        }
                    }
                },
                FOCUS_DELAY_MS);
    }

    private boolean mayAnimate(int id) {
        return motionArmed
                && id == motionEpoch
                && current(epoch)
                && hasWindowFocus()
                && hasFocus()
                && host.current != null
                && !host.current.player
                && !host.reduced;
    }

    private void presentText() {
        String displayNumber = numberLabel(label, episode, scraped);
        String official = info.title;
        if (official.isEmpty() && scraped != null) official = scraped.episodeTitle;
        if (official.isEmpty() && !label.equals(displayNumber)) official = label;
        boolean distinct = !official.isEmpty() && !displayNumber.contains(official);
        number.setText(displayNumber);
        title.setText(distinct ? official : "");
        title.setVisibility(distinct ? VISIBLE : GONE);
        summary.setText(info.overview.isEmpty() ? "暂无本集小结" : info.overview);
        setContentDescription(
                episodeHeading(displayNumber, official)
                        + (statusLabel.isEmpty() ? "" : "，" + statusLabel)
                        + "，"
                        + summary.getText());
    }

    static String numberLabel(
            String label, Cms.Episode ep, TvSeriesScraper.ScrapedEpisode scraped) {
        if (scraped != null
                && !scraped.episodeTitle.isEmpty()
                && label.equals(scraped.cleanDisplayLabel + " · " + scraped.episodeTitle)) {
            return scraped.cleanDisplayLabel;
        }
        // Some structured sources put the episode title in the visible name and carry its number
        // separately.
        if (ep != null && ep.details != null && (scraped == null || scraped.episodeNumber <= 0)) {
            int episode = ep.details.optInt("episode_number", -1);
            int season = ep.details.optInt("season_number", -1);
            if (episode > 0 && episode <= 9999 && season >= -1 && season <= 999) {
                if (season == 0) return "特别篇 " + episode;
                return (season > 1 ? "第" + season + "季 · " : "") + "第" + episode + "集";
            }
        }
        return label;
    }

    static String episodeHeading(String label, String officialTitle) {
        String name = label == null ? "" : label.trim();
        String extra = officialTitle == null ? "" : officialTitle.trim();
        if (name.isEmpty()) return extra;
        return extra.isEmpty() || name.contains(extra) ? name : name + " · " + extra;
    }

    private void bindStill(int id) {
        String request = info.stillUrl;
        if (request.isEmpty() || request.equals(stillUrl)) return;
        stillUrl = request;
        ImageLoader.loadPosterBitmap(
                host,
                request,
                320,
                180,
                ticket,
                0,
                stillOwner,
                bitmap -> {
                    if (id != epoch || !request.equals(stillUrl)) return;
                    if (bitmap == null || !current(id)) {
                        stillUrl = "";
                        return;
                    }
                    still = bitmap;
                    if (!moving) showStill();
                });
    }

    private void showStill() {
        art.setVisibility(VISIBLE);
        art.setImageBitmap(still);
        placeholder.setVisibility(still == null ? VISIBLE : GONE);
        placeholder.setText(info != null && !info.clipUrl.isEmpty() ? "本集片段" : "暂无本集画面");
        state.setVisibility(GONE);
        state.setText("");
    }

    private void startClip(final int id, String uri, long startMs, long endMs, boolean sample) {
        try {
            DefaultLoadControl buffer =
                    new DefaultLoadControl.Builder()
                            .setBufferDurationsMs(450, 1500, 180, 350)
                            .setTargetBufferBytes(3 * 1024 * 1024)
                            .build();
            final ExoPlayer next = new ExoPlayer.Builder(host).setLoadControl(buffer).build();
            clip = next;
            next.setVolume(0f);
            next.setTrackSelectionParameters(
                    next.getTrackSelectionParameters()
                            .buildUpon()
                            .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true)
                            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                            .setMaxVideoSize(640, 360)
                            .setForceLowestBitrate(true)
                            .build());
            surface = new TextureView(host);
            media.addView(surface, 0, new FrameLayout.LayoutParams(-1, -1));
            next.setVideoTextureView(surface);
            next.addListener(
                    new Player.Listener() {
                        @Override
                        public void onRenderedFirstFrame() {
                            if (clip != next || !mayAnimate(id)) return;
                            moving = true;
                            art.setVisibility(INVISIBLE);
                            placeholder.setVisibility(GONE);
                            state.setText(sample ? "片段取样 · 静音" : "片段 · 静音");
                            state.setVisibility(VISIBLE);
                        }

                        @Override
                        public void onVideoSizeChanged(VideoSize size) {
                            if (clip != next
                                    || surface == null
                                    || size.width <= 0
                                    || size.height <= 0) return;
                            int w = media.getWidth(), h = media.getHeight();
                            if (w <= 0 || h <= 0) return;
                            float ratio =
                                    (size.width * size.pixelWidthHeightRatio / size.height)
                                            / ((float) w / h);
                            Matrix matrix = new Matrix();
                            matrix.setScale(
                                    Math.min(1f, ratio), Math.min(1f, 1f / ratio), w / 2f, h / 2f);
                            surface.setTransform(matrix);
                        }

                        @Override
                        public void onPlaybackStateChanged(int state) {
                            if (clip == next && state == Player.STATE_ENDED) finishMotion();
                        }

                        @Override
                        public void onPlayerError(PlaybackException error) {
                            if (clip != next) return;
                            finishMotion();
                            if (mayAnimate(id)) startFrames(id);
                        }
                    });
            MediaItem.Builder item =
                    new MediaItem.Builder()
                            .setUri(uri)
                            .setClippingConfiguration(
                                    new MediaItem.ClippingConfiguration.Builder()
                                            .setStartPositionMs(startMs)
                                            .setEndPositionMs(endMs)
                                            .build());
            // Local documents are always progressive byte streams; never follow a playlist as a
            // local sample.
            if (sample) item.setMimeType(androidx.media3.common.MimeTypes.VIDEO_MP4);
            next.setMediaItem(item.build());
            next.prepare();
            next.play();
            clock.postDelayed(
                    () -> {
                        if (clip != next) return;
                        finishMotion();
                        if (mayAnimate(id)) startFrames(id);
                    },
                    LOAD_TIMEOUT_MS);
        } catch (RuntimeException | LinkageError failure) {
            finishMotion();
            if (mayAnimate(id)) startFrames(id);
        }
    }

    private void startFrames(int id) {
        if (info.frameUrls.size() < 2) return;
        int delay = info.frameIntervalMs;
        int count = frameCount(info.frameUrls.size(), delay);
        if (count < 2) return;
        final int run = ++frameRun;
        // Unresponsive images or a stuck loader must not leave the UI in motion mode.
        clock.postDelayed(
                () -> {
                    if (mayAnimate(id) && run == frameRun) finishMotion();
                },
                LOAD_TIMEOUT_MS);
        nextFrame(id, run, 0, count, delay);
    }

    static int frameCount(int available, int delayMs) {
        if (available < 2 || delayMs < 100 || delayMs > 2000) return 0;
        int count = Math.min(available, Math.min(24, CLIP_LIMIT_MS / delayMs));
        return count < 2 ? 0 : count;
    }

    private void nextFrame(int id, int run, int index, int count, int delay) {
        if (id != motionEpoch || run != frameRun) return;
        if (!mayAnimate(id) || index >= count) {
            finishMotion();
            return;
        }
        ImageLoader.loadPosterBitmap(
                host,
                info.frameUrls.get(index),
                480,
                270,
                ticket,
                0,
                frameOwner,
                bitmap -> {
                    if (run != frameRun || !mayAnimate(id) || bitmap == null) return;
                    moving = true;
                    art.setVisibility(VISIBLE);
                    art.setImageBitmap(bitmap);
                    placeholder.setVisibility(GONE);
                    state.setText("连续画面 · 静音");
                    state.setVisibility(VISIBLE);
                    clock.postDelayed(() -> nextFrame(id, run, index + 1, count, delay), delay);
                });
    }

    private void finishMotion() {
        ++frameRun;
        ExoPlayer old = clip;
        clip = null;
        if (old != null) {
            old.clearVideoSurface();
            old.release();
        }
        if (surface != null) {
            media.removeView(surface);
            surface = null;
        }
        ImageLoader.unbindBitmapTarget(host, frameOwner);
        moving = false;
        showStill();
    }

    private void stopMotion() {
        ++motionEpoch;
        motionArmed = false;
        if (sampleTask != null) {
            sampleTask.cancel(true);
            if (sampleTask instanceof Runnable) SAMPLES.remove((Runnable) sampleTask);
            sampleTask = null;
        }
        if (motionOwner.get() == this) motionOwner.clear();
        finishMotion();
    }

    private void dropResources() {
        ++epoch;
        visibleTile = false;
        clock.removeCallbacksAndMessages(null);
        if (lookup != null) {
            lookup.cancel(true);
            if (lookup instanceof Runnable) LOOKUPS.remove((Runnable) lookup);
            lookup = null;
        }
        stopMotion();
        ImageLoader.unbindBitmapTarget(host, stillOwner);
        still = null;
        stillUrl = "";
        showStill();
    }

    @Override
    public boolean performClick() {
        suppressMotionUntilRefocus = true;
        stopMotion();
        return super.performClick();
    }

    @Override
    public boolean performLongClick() {
        suppressMotionUntilRefocus = true;
        stopMotion();
        return super.performLongClick();
    }

    @Override
    protected void onFocusChanged(boolean focus, int direction, Rect previous) {
        super.onFocusChanged(focus, direction, previous);
        if (host == null || art == null) return;
        applyStyle(focus);
        if (focus) {
            suppressMotionUntilRefocus = false;
            updateVisibility();
        } else stopMotion();
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        View root = getRootView();
        viewport = VIEWPORTS.get(root);
        if (viewport == null) {
            viewport = new Viewport(root);
            VIEWPORTS.put(root, viewport);
        }
        viewport.cards.add(this);
        viewport.schedule();
    }

    @Override
    protected void onDetachedFromWindow() {
        if (viewport != null) {
            viewport.remove(this);
            viewport = null;
        }
        dropResources();
        super.onDetachedFromWindow();
    }

    @Override
    public void onWindowFocusChanged(boolean focus) {
        super.onWindowFocusChanged(focus);
        if (viewport == null) return;
        if (focus) viewport.schedule();
        else if (visibleTile) dropResources();
    }

    @Override
    protected void onWindowVisibilityChanged(int visibility) {
        super.onWindowVisibilityChanged(visibility);
        if (viewport == null) return;
        if (visibility == VISIBLE) viewport.schedule();
        else if (visibleTile) dropResources();
    }
}
