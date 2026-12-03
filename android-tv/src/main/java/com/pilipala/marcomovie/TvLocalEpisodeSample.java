package com.pilipala.marcomovie;

import android.content.Context;
import android.content.res.AssetFileDescriptor;
import android.media.MediaMetadataRetriever;
import android.net.Uri;
import android.system.Os;
import android.system.OsConstants;

import java.io.File;
import java.io.FileInputStream;
import java.net.URI;
import java.util.Locale;

/**
 * Read-only, local-file-only early scene. The implicit fallback must never resolve a network URL.
 */
final class TvLocalEpisodeSample {
    private TvLocalEpisodeSample() {}

    static String candidate(String value) {
        if (value == null) return "";
        String raw = value.trim();
        try {
            URI uri =
                    raw.startsWith("/") && !raw.startsWith("//")
                            ? new URI("file", null, raw, null)
                            : new URI(raw);
            String path = uri.getPath();
            if (path == null || !path.startsWith("/") || path.startsWith("//")) return "";
            if ("file".equalsIgnoreCase(uri.getScheme())) {
                if (uri.getAuthority() != null
                        || uri.getQuery() != null
                        || uri.getFragment() != null) return "";
                String ext = path.substring(path.lastIndexOf('.') + 1).toLowerCase(Locale.US);
                switch (ext) {
                    case "mp4":
                    case "m4v":
                    case "mkv":
                    case "webm":
                    case "mov":
                    case "avi":
                    case "ts":
                    case "m2ts":
                    case "mts":
                    case "mpeg":
                    case "mpg":
                    case "3gp":
                        return uri.toASCIIString();
                    default:
                        return "";
                }
            }
            if ("content".equalsIgnoreCase(uri.getScheme()) && uri.getAuthority() != null) {
                // An arbitrary document provider can fetch cloud media as soon as it is opened.
                switch (uri.getAuthority()) {
                    case "media":
                    case "com.android.externalstorage.documents":
                    case "com.android.providers.media.documents":
                    case "com.android.providers.downloads.documents":
                        return uri.toASCIIString();
                    default:
                        return "";
                }
            }
        } catch (Exception ignored) {
        }
        return "";
    }

    static long[] earlyWindow(long durationMs) {
        if (durationMs < 750) return null;
        long start = Math.min(45000, durationMs / 12);
        return new long[] {start, Math.min(durationMs, start + 3500)};
    }

    /**
     * Runs on a background thread after a stable focus; rejects pipes, denied grants and non-video
     * files.
     */
    static long[] inspect(Context context, String address) {
        if (Thread.currentThread().isInterrupted() || address.isEmpty()) return null;
        MediaMetadataRetriever probe = new MediaMetadataRetriever();
        try {
            Uri uri = Uri.parse(address);
            if ("file".equalsIgnoreCase(uri.getScheme())) {
                File file = new File(uri.getPath());
                if (!file.isFile() || !file.canRead()) return null;
                try (FileInputStream input = new FileInputStream(file)) {
                    if (!OsConstants.S_ISREG(Os.fstat(input.getFD()).st_mode)) return null;
                    probe.setDataSource(input.getFD());
                    return window(probe);
                }
            }
            try (AssetFileDescriptor afd =
                    context.getContentResolver().openAssetFileDescriptor(uri, "r")) {
                if (afd == null || !OsConstants.S_ISREG(Os.fstat(afd.getFileDescriptor()).st_mode))
                    return null;
                if (afd.getDeclaredLength() >= 0) {
                    probe.setDataSource(
                            afd.getFileDescriptor(), afd.getStartOffset(), afd.getDeclaredLength());
                } else if (afd.getStartOffset() == 0) {
                    probe.setDataSource(afd.getFileDescriptor());
                } else return null;
                return window(probe);
            }
        } catch (Exception | LinkageError ignored) {
            return null;
        } finally {
            try {
                probe.release();
            } catch (Exception ignored) {
            }
        }
    }

    private static long[] window(MediaMetadataRetriever probe) {
        String video = probe.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO);
        if (!"yes".equalsIgnoreCase(video)) return null;
        return earlyWindow(
                Long.parseLong(
                        probe.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)));
    }
}
