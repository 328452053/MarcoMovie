package com.pilipala.marcomovie;

import androidx.media3.common.C;
import androidx.media3.common.Format;
import androidx.media3.common.util.Util;
import androidx.media3.exoplayer.DefaultLoadControl;
import androidx.media3.exoplayer.trackselection.ExoTrackSelection;
import androidx.media3.exoplayer.upstream.DefaultAllocator;

/** Allows a larger, still heap-bounded read-ahead for demanding progressive movies. */
final class TvExoLoadControl extends DefaultLoadControl {
    private static final int MIB = 1024 * 1024;
    private final int baseBytes;
    private final int memoryClassMb;
    private final boolean lowRam;
    volatile boolean progressiveVod;
    private boolean demandingVideo;
    private int selectedBytes;

    TvExoLoadControl(MoviePlayer.LoadControlProfile profile, int memoryClassMb, boolean lowRam) {
        super(
                new DefaultAllocator(true, C.DEFAULT_BUFFER_SEGMENT_SIZE),
                profile.minBufferMs,
                profile.maxBufferMs,
                profile.startBufferMs,
                profile.rebufferMs,
                C.LENGTH_UNSET,
                profile.prioritizeTimeOverSize,
                0,
                false);
        this.baseBytes = profile.targetBufferBytes;
        this.memoryClassMb = memoryClassMb;
        this.lowRam = lowRam;
    }

    @Override
    protected int calculateTargetBufferBytes(ExoTrackSelection[] selections) {
        demandingVideo = false;
        if (progressiveVod) {
            for (ExoTrackSelection selection : selections) {
                if (selection == null || selection.getTrackGroup().type != C.TRACK_TYPE_VIDEO)
                    continue;
                Format video = selection.getSelectedFormat();
                demandingVideo = isDemandingVideo(video.width, video.height, video.bitrate);
                if (demandingVideo) break;
            }
        }
        Runtime heap = Runtime.getRuntime();
        long used = heap.totalMemory() - heap.freeMemory();
        long headroom = Math.min(heap.maxMemory(), (long) memoryClassMb * MIB) - used;
        selectedBytes = targetBytes(baseBytes, demandingVideo, memoryClassMb, lowRam, headroom);
        return selectedBytes;
    }

    static boolean isDemandingVideo(int width, int height, int bitrate) {
        return width >= 3840 || height >= 2160 || bitrate >= 32_000_000;
    }

    static int targetBytes(int base, boolean demanding, int heapMb, boolean lowRam, long headroom) {
        if (!demanding || lowRam || heapMb <= 128) return base;
        long budget = Math.min(96L, heapMb / 4) * MIB;
        return (int) Math.max(base, Math.min(budget, headroom / 3));
    }

    @Override
    public boolean shouldStartPlayback(Parameters p) {
        if (!super.shouldStartPlayback(p)) return false;
        if (!progressiveVod || !demandingVideo || p.playbackSpeed > 1f) return true;
        long playoutUs =
                Util.getPlayoutDurationForMediaDuration(p.bufferedDurationUs, p.playbackSpeed);
        return hasMovieReserve(
                p.rebuffering, playoutUs, getAllocator().getTotalBytesAllocated(), selectedBytes);
    }

    static boolean hasMovieReserve(boolean rebuffering, long playoutUs, int allocated, int target) {
        // LoadControl may already have stopped fetching at its byte limit on small heaps.
        return playoutUs >= (rebuffering ? 5_000_000L : 2_000_000L)
                || (target > 0 && allocated >= target);
    }
}
