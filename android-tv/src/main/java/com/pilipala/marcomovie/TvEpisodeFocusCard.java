package com.pilipala.marcomovie;

import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.TextureView;
import android.view.View;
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

import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.Future;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;

/**
 * One silent, bounded preview for the selected episode. Never resolves or seeks the feature player.
 */
final class TvEpisodeFocusCard extends LinearLayout {
    private static final int FOCUS_DELAY_MS = 600;
    private static final int CLIP_LIMIT_MS = 5500;
    private static final int LOAD_TIMEOUT_MS = 9500;
    private static final ThreadPoolExecutor LOOKUPS =
            new ThreadPoolExecutor(
                    1,
                    1,
                    25,
                    TimeUnit.SECONDS,
                    new ArrayBlockingQueue<>(1),
                    r -> {
                        Thread thread = new Thread(r, "tv-episode-metadata");
                        thread.setDaemon(true);
                        return thread;
                    },
                    new ThreadPoolExecutor.DiscardOldestPolicy());

    static {
        LOOKUPS.allowCoreThreadTimeOut(true);
    }

    private final MainActivity host;
    private final Handler clock = new Handler(Looper.getMainLooper());
    private final FrameLayout media;
    private final ImageView art;
    private final TextView placeholder, state, title, summary;
    private final Object stillOwner = new Object(), frameOwner = new Object();
    private Future<?> lookup;
    private Cms.Site site;
    private Cms.Video video;
    private Cms.Episode episode;
    private TvSeriesScraper.ScrapedEpisode scraped;
    private String label = "", stillUrl = "";
    private TvEpisodeMetadata info;
    private View focusedButton;
    private int epoch, ticket, frameRun;
    private Bitmap still;
    private TextureView surface;
    private ExoPlayer clip;
    private boolean moving;

    TvEpisodeFocusCard(MainActivity host, Cms.Site site, Cms.Video video) {
        this(host, site, video, false);
    }

    TvEpisodeFocusCard(MainActivity host, Cms.Site site, Cms.Video video, boolean sidebar) {
        super(host);
        this.host = host;
        this.site = site;
        this.video = video;
        setTag("detail-episode-preview");
        setOrientation(sidebar ? VERTICAL : HORIZONTAL);
        setGravity(Gravity.CENTER_VERTICAL);
        setFocusable(false);
        setDescendantFocusability(FOCUS_BLOCK_DESCENDANTS);
        int inset = host.dp(sidebar ? 9 : 7);
        setPadding(inset, inset, inset, inset);
        GradientDrawable panel =
                new GradientDrawable(
                        GradientDrawable.Orientation.TL_BR, new int[] {0xf024303d, 0xf0131924});
        panel.setCornerRadius(host.dp(13));
        panel.setStroke(Math.max(1, host.dp(1)), 0x456c8194);
        setBackground(panel);

        media = new FrameLayout(host);
        media.setBackgroundColor(0xff101822);
        int pictureH = host.dp(sidebar ? 95 : (host.windowHeight() < host.dp(440) ? 61 : 89));
        addView(media, new LayoutParams(sidebar ? -1 : pictureH * 16 / 9, pictureH));
        art = new ImageView(host);
        art.setTag("episode-preview-art");
        art.setScaleType(ImageView.ScaleType.FIT_CENTER);
        media.addView(art, new FrameLayout.LayoutParams(-1, -1));
        placeholder = host.text("暂无本集画面", 11f, 0xff9eafc1);
        placeholder.setGravity(Gravity.CENTER);
        media.addView(placeholder, new FrameLayout.LayoutParams(-1, -1));

        LinearLayout text = host.vertical();
        text.setGravity(Gravity.CENTER_VERTICAL);
        if (sidebar) text.setPadding(0, host.dp(7), 0, 0);
        else text.setPadding(host.dp(12), 0, host.dp(5), 0);
        addView(text, sidebar ? new LayoutParams(-1, -2) : new LayoutParams(0, -2, 1f));
        state = host.text("选集预览", 11f, 0xffa6c8df);
        state.setTag("episode-preview-state");
        text.addView(state);
        title = host.text("", 16, Color.WHITE);
        title.setTag("episode-preview-title");
        title.setTypeface(null, Typeface.BOLD);
        title.setMaxLines(sidebar ? 2 : 1);
        title.setEllipsize(TextUtils.TruncateAt.END);
        text.addView(title);
        summary = host.text("", 13, 0xffc9d2dd);
        summary.setTag("episode-preview-summary");
        summary.setMaxLines(sidebar ? 3 : 2);
        summary.setEllipsize(TextUtils.TruncateAt.END);
        text.addView(summary);
        clear();
    }

    void setSource(Cms.Site nextSite, Cms.Video nextVideo) {
        if (site == nextSite && video == nextVideo) return;
        clear();
        site = nextSite;
        video = nextVideo;
    }

    void showDefault(Cms.Episode next, TvSeriesScraper.ScrapedEpisode nextScraped, String number) {
        select(null, next, nextScraped, number);
    }

    Cms.Episode focusedEpisode() {
        return focusedButton != null && focusedButton.hasFocus() ? episode : null;
    }

    void focus(
            View button,
            Cms.Episode next,
            TvSeriesScraper.ScrapedEpisode nextScraped,
            String number) {
        select(button, next, nextScraped, number);
    }

    private void select(
            View button,
            Cms.Episode next,
            TvSeriesScraper.ScrapedEpisode nextScraped,
            String number) {
        if (next == null) {
            clear();
            return;
        }
        if (episode == next && focusedButton == button && info != null && ticket == host.generation)
            return;
        cancel();
        episode = next;
        scraped = nextScraped;
        label = number == null || number.trim().isEmpty() ? next.name : number.trim();
        focusedButton = button;
        info = TvEpisodeMetadata.fromSource(next);
        ticket = host.generation;
        still = null;
        stillUrl = "";
        presentText();
        showStill();
        if (isAttachedToWindow()) enqueue();
    }

    private void enqueue() {
        final int id = epoch;
        clock.postDelayed(
                () -> {
                    if (!current(id) || !hasWindowFocus()) return;
                    bindStill(id);
                    final Cms.Site selectedSite = site;
                    final Cms.Video selectedVideo = video;
                    final Cms.Episode selectedEpisode = episode;
                    final TvSeriesScraper.ScrapedEpisode selectedScraped = scraped;
                    final boolean wantsLookup = info.overview.isEmpty() || info.stillUrl.isEmpty();
                    final boolean canPlay = mayAnimate(id);
                    final boolean hasFrames =
                            frameCount(info.frameUrls.size(), info.frameIntervalMs) > 0;
                    final String local =
                            canPlay && host.player == null && info.clipUrl.isEmpty() && !hasFrames
                                    ? TvLocalEpisodeSample.candidate(episode.url)
                                    : "";
                    if (!local.isEmpty() || wantsLookup) {
                        lookup =
                                LOOKUPS.submit(
                                        () -> {
                                            if (!local.isEmpty()) {
                                                long[] window =
                                                        TvLocalEpisodeSample.inspect(host, local);
                                                if (window != null)
                                                    clock.post(
                                                            () -> {
                                                                if (mayAnimate(id)
                                                                        && host.player == null)
                                                                    startClip(
                                                                            id, local, window[0],
                                                                            window[1], true);
                                                            });
                                            }
                                            if (!wantsLookup
                                                    || Thread.currentThread().isInterrupted())
                                                return;
                                            TvEpisodeMetadata resolved =
                                                    TvEpisodeMetadata.resolve(
                                                            host,
                                                            selectedSite,
                                                            selectedVideo,
                                                            selectedEpisode,
                                                            selectedScraped);
                                            clock.post(
                                                    () -> {
                                                        if (!current(id)) return;
                                                        info = resolved;
                                                        presentText();
                                                        bindStill(id);
                                                    });
                                        });
                    }
                    if (!canPlay) return;
                    if (!info.clipUrl.isEmpty() && host.player == null)
                        startClip(id, info.clipUrl, 0L, CLIP_LIMIT_MS, false);
                    else if (hasFrames) startFrames(id);
                },
                FOCUS_DELAY_MS);
    }

    private boolean current(int id) {
        return id == epoch
                && episode != null
                && ticket == host.generation
                && isAttachedToWindow()
                && getWindowVisibility() == VISIBLE;
    }

    private boolean mayAnimate(int id) {
        return current(id)
                && hasWindowFocus()
                && focusedButton != null
                && focusedButton.hasFocus()
                && host.current != null
                && !host.current.player
                && !host.reduced;
    }

    private void presentText() {
        title.setText(episodeHeading(label, info.title));
        summary.setText(info.overview.isEmpty() ? "暂无本集小结" : info.overview);
    }

    static String episodeHeading(String label, String officialTitle) {
        String name = label == null ? "" : label.trim();
        String extra = officialTitle == null ? "" : officialTitle.trim();
        if (name.isEmpty()) return extra;
        return extra.isEmpty() || name.contains(extra) ? name : name + " · " + extra;
    }

    private void bindStill(int id) {
        String request =
                !info.stillUrl.isEmpty()
                        ? info.stillUrl
                        : info.frameUrls.isEmpty() ? "" : info.frameUrls.get(0);
        if (request.isEmpty() || request.equals(stillUrl)) return;
        stillUrl = request;
        ImageLoader.loadPosterBitmap(
                host,
                request,
                480,
                270,
                ticket,
                0,
                stillOwner,
                bitmap -> {
                    if (!current(id) || !request.equals(stillUrl) || bitmap == null) return;
                    still = bitmap;
                    if (!moving) showStill();
                });
    }

    private void showStill() {
        art.setVisibility(VISIBLE);
        art.setImageBitmap(still);
        placeholder.setVisibility(still == null ? VISIBLE : GONE);
        placeholder.setText(info != null && !info.clipUrl.isEmpty() ? "本集片段" : "暂无本集画面");
        state.setText(still == null ? "选集预览" : "本集剧照");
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
                            state.setText(sample ? "本集取样 · 静音" : "本集片段 · 静音");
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
                    if (current(id) && run == frameRun) finishMotion();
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
        if (id != epoch || run != frameRun) return;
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
                    state.setText("本集连续画面 · 静音");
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

    void blur(View button) {
        if (focusedButton != button) return;
        focusedButton = null;
        cancel();
    }

    private void cancel() {
        ++epoch;
        clock.removeCallbacksAndMessages(null);
        if (lookup != null) {
            lookup.cancel(true);
            if (lookup instanceof Runnable) LOOKUPS.remove((Runnable) lookup);
            lookup = null;
        }
        ImageLoader.unbindBitmapTarget(host, stillOwner);
        if (still == null) stillUrl = "";
        finishMotion();
    }

    void clear() {
        cancel();
        episode = null;
        focusedButton = null;
        info = null;
        still = null;
        stillUrl = "";
        showStill();
        title.setText("选集");
        summary.setText("移动到集数，查看本集画面与小结");
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        if (episode != null) enqueue();
    }

    @Override
    protected void onDetachedFromWindow() {
        cancel();
        super.onDetachedFromWindow();
    }

    @Override
    public void onWindowFocusChanged(boolean focus) {
        super.onWindowFocusChanged(focus);
        if (host == null || episode == null) return;
        cancel();
        if (focus) enqueue();
    }

    @Override
    protected void onWindowVisibilityChanged(int visibility) {
        super.onWindowVisibilityChanged(visibility);
        if (host == null || episode == null) return;
        if (visibility != VISIBLE) cancel();
    }
}
