package com.pilipala.marcomovie;

import android.os.SystemClock;

/** One watchdog per player build. Generation checks make callbacks from the old player inert. */
final class TvLiveWatchdog {
    private static final long BUFFER_LIMIT_MS = 12_000L;
    private final MainActivity a;
    private final int ticket;
    private final long playbackId;
    private final Cms.Site site;
    private final Cms.Video video;
    private final Cms.Episode episode;
    private final Runnable startupTimeout = () -> fail("直播线路起播超时");
    private final Runnable bufferTimeout = this::bufferExpired;
    private boolean buffering;
    private boolean finished;

    TvLiveWatchdog(MainActivity a, int ticket, long playbackId, Cms.Site site,
            Cms.Video video, Cms.Episode episode) {
        this.a = a;
        this.ticket = ticket;
        this.playbackId = playbackId;
        this.site = site;
        this.video = video;
        this.episode = episode;
    }

    void start() {
        long elapsed = Math.max(0L, SystemClock.elapsedRealtime()
                - episode.media.optLong("_liveResolveStarted", SystemClock.elapsedRealtime()));
        episode.media.remove("_liveResolveStarted");
        a.ui.postDelayed(startupTimeout, Math.max(0, LiveQualityPolicy.liveStartupTimeout(episode.media) - elapsed));
    }

    void ready() {
        a.ui.removeCallbacks(startupTimeout);
    }

    void buffering(boolean active) {
        if (buffering == active || !isCurrent()) return;
        buffering = active;
        a.ui.removeCallbacks(bufferTimeout);
        if (active) a.ui.postDelayed(bufferTimeout, BUFFER_LIMIT_MS);
    }

    void stop() {
        finished = true;
        a.ui.removeCallbacks(startupTimeout);
        a.ui.removeCallbacks(bufferTimeout);
    }

    void fail(String reason) {
        if (!isCurrent()) return;
        stop();
        if (!PlaybackController.tryAdvanceQualityOrLiveStream(a, ticket, site, video, episode)) {
            PlaybackController.showLivePlaybackFailure(a, reason);
        }
    }

    boolean isCurrent() {
        return !finished && ticket == a.generation && playbackId == a.playbackSessionId
                && a.current != null && a.current.player && !a.isFinishing() && !a.isDestroyed();
    }

    private void bufferExpired() {
        if (!isCurrent() || !buffering) return;
        if (episode.media.optBoolean("_liveReconnected")) {
            fail("重连后仍无法播放");
            return;
        }
        try {
            episode.media.put("_liveReconnected", true);
        } catch (org.json.JSONException malformed) {
            fail("直播线路无响应");
            return;
        }
        stop();
        if (a.liveOsd != null) {
            a.liveOsd.status("线路无响应，正在重连…");
            a.liveOsd.starting(a.liveSession.index);
        }
        PlaybackController.reconnectTvLiveLine(a, site, video, episode);
    }
}
