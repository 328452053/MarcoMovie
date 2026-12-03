// Copyright (C) 2026 Pilipala
// SPDX-License-Identifier: GPL-3.0-only
package com.pilipala.marcomovie;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.BitmapFactory;
import android.graphics.BitmapRegionDecoder;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.media.MediaDataSource;
import android.media.MediaMetadataRetriever;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.LruCache;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.io.IOException;
import java.net.URL;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** One playback session. Only this passive overlay and its worker read preview frames. */
final class TvSeekFramePreview {
    private static final ExecutorService WORKER =
            Executors.newSingleThreadExecutor(
                    r -> {
                        Thread t = new Thread(r, "tv-preview-frame");
                        t.setDaemon(true);
                        return t;
                    });
    private final Context app;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final FrameLayout layer;
    private final TvSeekPreviewAnchor anchor;
    private final String address;
    private final boolean network;
    private final TvSeekStoryboard storyboard;
    private final int width, height;
    private final LruCache<Integer, Bitmap> cache = new LruCache<>(12);
    private final Runnable dispatch = this::startLatest;
    private final android.util.SparseBooleanArray missing = new android.util.SparseBooleanArray();
    private LinearLayout panel;
    private ImageView image;
    private TextView caption;
    private boolean closed, busy;
    private int wanted = -1, shown = -1, lastReady = -1, target, duration;
    private long nextRead, retryAfter, readMs;
    private SeekGesture remoteGesture;
    private volatile int gesture;
    private TvPreviewRangeFile.Budget budget;

    static TvSeekFramePreview create(
            MainActivity host, Cms.Site site, Cms.Episode episode, TvSeekPreviewAnchor anchor) {
        if (host == null
                || host.playbackLayer == null
                || host.switchingPrivacy
                || !host.isTvDevice()
                || episode == null
                || episode.media == null
                || site == null
                || "live".equals(site.key)
                || episode.media.optBoolean("live")
                || episode.media.has("drm")
                || !episode.media.optString("drmLicenseUrl").isEmpty()
                || !episode.media.optString("drmScheme").isEmpty()) return null;
        String address = episode.url;
        if (address == null || address.isEmpty()) return null;
        Uri uri = Uri.parse(address);
        boolean local =
                "file".equalsIgnoreCase(uri.getScheme())
                        || "content".equalsIgnoreCase(uri.getScheme())
                        || (uri.getScheme() == null && address.startsWith("/"));
        if (host.privateMode && !local) return null;
        String vtt = "";
        org.json.JSONArray qualities = episode.media.optJSONArray("qualities");
        if (qualities == null || qualities.length() <= 1) {
            vtt = episode.media.optString("previewVtt", "");
            if (vtt.isEmpty() && episode.media.optJSONObject("media") != null)
                vtt = episode.media.optJSONObject("media").optString("previewVtt", "");
        } else {
            org.json.JSONObject q = qualities.optJSONObject(episode.media.optInt("_qualityIdx", 0));
            if (q != null && address.equals(q.optString("url")))
                vtt = q.optString("previewVtt", "");
        }
        if (vtt.isEmpty()
                && episode.details != null
                && address.equals(episode.details.optString("url", ""))) {
            vtt = episode.details.optString("previewVtt", "");
        }
        Cms.Episode selected = host.activeEpisode;
        if (vtt.isEmpty()
                && selected != null
                && address.equals(selected.url)
                && selected.details != null) {
            vtt = selected.details.optString("previewVtt", "");
        }
        TvSeekStoryboard track = TvSeekStoryboard.from(address, vtt);
        if (!local && track == null) {
            Map<String, String> headers = Cms.inheritedHeaders(site.api, address, site.headers);
            Cms.mergeHeaders(headers, episode.headers);
            if (!TvPreviewRangeFile.isPublicFile(address, headers)) return null;
        }
        return new TvSeekFramePreview(host, address, !local, track, anchor);
    }

    private TvSeekFramePreview(
            MainActivity host,
            String address,
            boolean network,
            TvSeekStoryboard track,
            TvSeekPreviewAnchor anchor) {
        this.app = host.getApplicationContext();
        this.layer = host.playbackLayer;
        this.anchor = anchor;
        this.address = address;
        this.network = network;
        this.storyboard = track;
        readMs = network ? 400 : 100;
        width = PlayerChrome.vp(host, 192);
        height = PlayerChrome.vp(host, 108);
    }

    void request(int positionMs, int durationMs) {
        remoteGesture = null;
        update(positionMs, durationMs);
    }

    void requestRemote(SeekGesture remote) {
        remoteGesture = remote;
        update(remote.target, remote.duration);
    }

    private int keyAt(int time) {
        if (storyboard != null) return storyboard.ready() ? storyboard.find(time) : time;
        int bucketMs = network ? 5000 : 2000;
        return (time / bucketMs) * bucketMs;
    }

    private int sampleTime(int key) {
        return storyboard == null ? key : storyboard.cue(key).start;
    }

    private boolean near(int key, long now) {
        return key >= 0 && remoteGesture != null && remoteGesture.nearFrame(sampleTime(key), now);
    }

    private void update(int positionMs, int durationMs) {
        if (closed || durationMs <= 0) return;
        duration = durationMs;
        target = Math.max(0, Math.min(positionMs, durationMs - 1));
        wanted = keyAt(target);
        if (budget == null) budget = new TvPreviewRangeFile.Budget();
        if (wanted < 0) {
            hide();
            return;
        }
        Bitmap hit = cache.get(wanted);
        if (hit != null) {
            show(wanted, hit);
            if (remoteGesture == null || !remoteGesture.accelerated(SystemClock.uptimeMillis()))
                return;
        } else {
            long now = SystemClock.uptimeMillis();
            int closest = near(shown, now) ? shown : -1;
            if (near(lastReady, now)
                    && (closest < 0
                            || Math.abs((long) sampleTime(lastReady) - target)
                                    < Math.abs((long) sampleTime(closest) - target)))
                closest = lastReady;
            Bitmap nearby = closest < 0 ? null : cache.get(closest);
            if (nearby != null) show(closest, nearby);
            else if (shown >= 0) hide();
        }
        if (!busy && !missing.get(wanted) && SystemClock.uptimeMillis() >= retryAfter) {
            // Keep a single pending dispatch. Repeated key pulses replace the target, never queue
            // work.
            ui.removeCallbacks(dispatch);
            long time = SystemClock.uptimeMillis();
            if (nextRead == 0) nextRead = time + (network ? 175 : 32);
            ui.postAtTime(dispatch, Math.max(time, nextRead));
        }
    }

    private void startLatest() {
        if (closed
                || busy
                || wanted < 0
                || budget == null
                || !budget.active()
                || SystemClock.uptimeMillis() < retryAfter) return;
        final int token = gesture;
        long now = SystemClock.uptimeMillis();
        int requested =
                remoteGesture == null ? target : remoteGesture.frameReadPosition(now, readMs);
        int predicted = keyAt(Math.min(requested, duration - 1));
        final int key = predicted < 0 ? wanted : predicted;
        if (cache.get(key) != null || missing.get(key)) return;
        final TvPreviewRangeFile.Budget currentBudget = budget;
        busy = true;
        if (storyboard != null && !storyboard.ready()) {
            WORKER.execute(
                    () -> {
                        List<TvSeekStoryboard.Cue> parsed = null;
                        try {
                            if (token == gesture) parsed = storyboard.load(currentBudget);
                        } catch (Exception ignored) {
                        }
                        final List<TvSeekStoryboard.Cue> cues = parsed;
                        ui.post(
                                () -> {
                                    busy = false;
                                    if (closed || wanted < 0) return;
                                    if (token == gesture) {
                                        if (cues == null) {
                                            retryAfter = SystemClock.uptimeMillis() + 15000;
                                            return;
                                        }
                                        storyboard.install(cues);
                                        wanted = -1;
                                    }
                                    update(target, duration);
                                });
                    });
            return;
        }
        final long started = now;
        nextRead = now + (network && storyboard == null ? 650 : 130);
        WORKER.execute(
                () -> {
                    Bitmap frame = null;
                    if (token == gesture) frame = extract(key, currentBudget);
                    final Bitmap result = frame;
                    ui.post(
                            () -> {
                                busy = false;
                                if (!closed && token == gesture) {
                                    if (result != null) {
                                        cache.put(key, result);
                                        lastReady = key;
                                        readMs =
                                                Math.min(
                                                        1500L,
                                                        SystemClock.uptimeMillis() - started);
                                    } else if (network) {
                                        // One failure must not trigger a request storm on a server
                                        // without Range.
                                        retryAfter = SystemClock.uptimeMillis() + 15000;
                                    } else {
                                        missing.put(key, true);
                                    }
                                }
                                if (!closed && wanted >= 0) update(target, duration);
                            });
                });
    }

    private Bitmap extract(int position, TvPreviewRangeFile.Budget currentBudget) {
        if (storyboard != null) return decodeCue(storyboard.cue(position), currentBudget);
        MediaMetadataRetriever retriever = null;
        MediaDataSource remote = null;
        try {
            retriever = new MediaMetadataRetriever();
            if (network) {
                TvPreviewRangeFile file = new TvPreviewRangeFile(new URL(address), currentBudget);
                remote =
                        new MediaDataSource() {
                            @Override
                            public synchronized int readAt(long p, byte[] b, int off, int n)
                                    throws IOException {
                                return file.read(p, b, off, n);
                            }

                            @Override
                            public synchronized long getSize() throws IOException {
                                return file.size();
                            }

                            @Override
                            public synchronized void close() {
                                file.close();
                            }
                        };
                retriever.setDataSource(remote);
            } else {
                Uri uri = Uri.parse(address);
                if (uri.getScheme() == null) retriever.setDataSource(address);
                else if ("file".equalsIgnoreCase(uri.getScheme()))
                    retriever.setDataSource(uri.getPath());
                else retriever.setDataSource(app, uri);
            }
            long micros = position * 1000L;
            if (Build.VERSION.SDK_INT >= 27) {
                return retriever.getScaledFrameAtTime(
                        micros, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, 256, 144);
            }
            int w =
                    Integer.parseInt(
                            retriever.extractMetadata(
                                    MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH));
            int h =
                    Integer.parseInt(
                            retriever.extractMetadata(
                                    MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT));
            if (w <= 0 || h <= 0 || (long) w * h > 1920L * 1080) return null;
            Bitmap full =
                    retriever.getFrameAtTime(micros, MediaMetadataRetriever.OPTION_CLOSEST_SYNC);
            if (full == null) return null;
            float scale = Math.min(1f, Math.min(256f / full.getWidth(), 144f / full.getHeight()));
            Bitmap small =
                    Bitmap.createScaledBitmap(
                            full,
                            Math.max(1, Math.round(full.getWidth() * scale)),
                            Math.max(1, Math.round(full.getHeight() * scale)),
                            true);
            if (small != full) full.recycle();
            return small;
        } catch (Exception | OutOfMemoryError unreadable) {
            return null;
        } finally {
            try {
                if (retriever != null) retriever.release();
            } catch (Exception ignored) {
            }
            if (remote != null)
                try {
                    remote.close();
                } catch (IOException ignored) {
                }
        }
    }

    private Bitmap decodeCue(TvSeekStoryboard.Cue cue, TvPreviewRangeFile.Budget currentBudget) {
        BitmapRegionDecoder decoder = null;
        try {
            byte[] bytes = storyboard.sheet(cue, currentBudget);
            BitmapFactory.Options bounds = new BitmapFactory.Options();
            bounds.inJustDecodeBounds = true;
            BitmapFactory.decodeByteArray(bytes, 0, bytes.length, bounds);
            int w = bounds.outWidth, h = bounds.outHeight;
            if (w <= 0 || h <= 0 || w > 8192 || h > 8192 || (long) w * h > 8_388_608L) return null;
            int right = cue.w == 0 ? w : cue.x + cue.w;
            int bottom = cue.h == 0 ? h : cue.y + cue.h;
            if (right > w || bottom > h) return null;
            Rect crop = new Rect(cue.x, cue.y, right, bottom);
            BitmapFactory.Options sample = new BitmapFactory.Options();
            sample.inSampleSize = 1;
            while (crop.width() / sample.inSampleSize > 512
                    || crop.height() / sample.inSampleSize > 288) {
                sample.inSampleSize *= 2;
            }
            decoder = BitmapRegionDecoder.newInstance(bytes, 0, bytes.length, false);
            return decoder == null ? null : decoder.decodeRegion(crop, sample);
        } catch (Exception | OutOfMemoryError unavailable) {
            return null;
        } finally {
            if (decoder != null) decoder.recycle();
        }
    }

    private void show(int key, Bitmap frame) {
        if (panel == null) {
            Context context = layer.getContext();
            panel = new LinearLayout(context);
            panel.setTag("tv-seek-frame-preview");
            panel.setOrientation(LinearLayout.VERTICAL);
            panel.setGravity(Gravity.CENTER_HORIZONTAL);
            panel.setImportantForAccessibility(
                    View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
            GradientDrawable background = new GradientDrawable();
            background.setColor(0xEE12151C);
            background.setCornerRadius(Math.max(4, width / 20));
            panel.setBackground(background);
            panel.setClipToOutline(true);
            image = new ImageView(context);
            image.setScaleType(ImageView.ScaleType.FIT_CENTER);
            image.setBackgroundColor(Color.BLACK);
            panel.addView(image, new LinearLayout.LayoutParams(-1, height));
            caption = new TextView(context);
            caption.setGravity(Gravity.CENTER);
            caption.setTextColor(Color.WHITE);
            caption.setTextSize(13);
            caption.setTypeface(Typeface.MONOSPACE);
            caption.setSingleLine();
            panel.addView(caption, new LinearLayout.LayoutParams(-1, -2));
            FrameLayout.LayoutParams lp =
                    new FrameLayout.LayoutParams(width, -2, Gravity.TOP | Gravity.LEFT);
            panel.setVisibility(View.INVISIBLE);
            layer.addView(panel, lp);
        }
        if (shown != key) {
            image.setImageBitmap(frame);
            caption.setText(
                    (storyboard == null ? "约 " : "")
                            + PlaybackController.formatTime(sampleTime(key)));
        }
        shown = key;
        anchor.showPicture(panel);
    }

    private void hide() {
        anchor.clearPicture();
        if (panel != null) {
            panel.setVisibility(View.GONE);
            image.setImageDrawable(null);
        }
        shown = -1;
    }

    void cancel() {
        gesture++;
        ui.removeCallbacks(dispatch);
        if (budget != null) budget.cancel();
        budget = null;
        wanted = -1;
        lastReady = -1;
        remoteGesture = null;
        nextRead = 0;
        hide();
    }

    void close() {
        if (closed) return;
        closed = true;
        cancel();
        if (panel != null) layer.removeView(panel);
        cache.evictAll();
    }
}
