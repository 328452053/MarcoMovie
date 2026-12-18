package com.pilipala.marcomovie;

import android.content.Context;
import android.content.SharedPreferences;
import android.media.AudioAttributes;
import android.media.AudioManager;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.Surface;
import androidx.media3.common.C;
import dev.jdtech.mpv.MPVLib;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Optional native libmpv playback engine for high-bitrate 4K/HDR, libplacebo tone-mapping,
 * libass styled subtitles, and Anime4K GLSL super-resolution shaders.
 */
public final class MpvPlayer extends MoviePlayer {
    static final String ANIME4K_ASSET = "shaders/Anime4K_Upscale_CNN_x2_S.glsl";
    static final String DOVI_P5_SHADER_ASSET = "shaders/DolbyVision_P5_IPT.glsl";
    private static final String DOVI_P5_SHADER_CACHE_NAME = "DolbyVision_P5_IPT_v2.glsl";

    private static volatile Boolean available;
    private static MpvPlayer activeInstance;

    public static boolean isAvailable() {
        Boolean cached = available;
        if (cached != null) return cached;
        synchronized (MpvPlayer.class) {
            if (available == null) {
                try {
                    Class.forName("dev.jdtech.mpv.MPVLib");
                    available = Boolean.TRUE;
                } catch (Throwable error) {
                    available = Boolean.FALSE;
                }
            }
            return available;
        }
    }

    static Set<String> loadUnsafeCodecs(String csv) {
        Set<String> out = new LinkedHashSet<>();
        if (csv == null || csv.trim().isEmpty()) return out;
        for (String part : csv.split(",")) {
            String clean = part.trim().toLowerCase(Locale.ROOT);
            if (!clean.isEmpty()) out.add(clean);
        }
        return out;
    }

    static String addUnsafeCodec(String csv, String codec) {
        Set<String> set = loadUnsafeCodecs(csv);
        if (codec != null && !codec.trim().isEmpty()) {
            set.add(codec.trim().toLowerCase(Locale.ROOT));
        }
        StringBuilder sb = new StringBuilder();
        for (String item : set) {
            if (sb.length() > 0) sb.append(',');
            sb.append(item);
        }
        return sb.toString();
    }

    static String resolveHdrComputePeak(boolean is64Bit) {
        return "no";
    }

    /**
     * Shipped Android {@code libmpv.so} uses {@code gpu-context=android} + {@code opengl-es=yes}
     * without {@code EGL_EXT_gl_colorspace_bt2020_pq}, so the EGL swapchain is always SDR sRGB.
     */
    static boolean supportsAndroidEglHdrPassthrough() {
        return false;
    }

    static boolean isLocalMediaUri(Uri mediaUri) {
        return isLocalMediaUri(mediaUri == null ? "" : mediaUri.toString());
    }

    static boolean isLocalMediaUri(String rawUrl) {
        if (rawUrl == null || rawUrl.trim().isEmpty()) return false;
        String s = rawUrl.trim();
        if (s.startsWith("/")) return true;
        String lower = s.toLowerCase(Locale.ROOT);
        return lower.startsWith("file://") || lower.startsWith("content://");
    }

    /**
     * Unwraps percent-encoded {@code file://} URIs (e.g. downloaded Chinese filenames and offline
     * {@code .hls/master.m3u8} bundles) into raw decoded filesystem paths before passing them to
     * {@code libmpv loadfile}. FFmpeg's {@code hls}/{@code file} protocol does not percent-decode
     * {@code file://} paths when resolving relative playlists/segments, whereas decoded absolute
     * paths work reliably across both {@code stream_file} and {@code libavformat/hls.c}.
     */
    static String resolveMpvLoadTarget(Uri mediaUri) {
        if (mediaUri == null) return "";
        if ("file".equalsIgnoreCase(mediaUri.getScheme())) {
            String path = mediaUri.getPath();
            if (path != null && !path.isEmpty()) {
                return path;
            }
        }
        return resolveMpvLoadTarget(mediaUri.toString());
    }

    static String resolveMpvLoadTarget(String rawUrl) {
        if (rawUrl == null || rawUrl.trim().isEmpty()) return "";
        String s = rawUrl.trim();
        if (!s.regionMatches(true, 0, "file:", 0, 5)) {
            return s;
        }
        String rest = s.regionMatches(true, 0, "file://", 0, 7) ? s.substring(7) : s.substring(5);
        int q = rest.indexOf('?');
        if (q >= 0) rest = rest.substring(0, q);
        int hash = rest.indexOf('#');
        if (hash >= 0) rest = rest.substring(0, hash);
        if (rest.startsWith("localhost/")) {
            rest = rest.substring("localhost".length());
        }
        String decoded = decodePercentPathUtf8(rest);
        if (!decoded.startsWith("/") && !decoded.isEmpty()) {
            decoded = "/" + decoded;
        }
        return decoded.isEmpty() ? s : decoded;
    }

    private static String decodePercentPathUtf8(String input) {
        if (input == null || input.indexOf('%') < 0) return input == null ? "" : input;
        java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream(input.length());
        for (int i = 0; i < input.length(); i++) {
            char c = input.charAt(i);
            if (c == '%' && i + 2 < input.length()) {
                int hi = Character.digit(input.charAt(i + 1), 16);
                int lo = Character.digit(input.charAt(i + 2), 16);
                if (hi >= 0 && lo >= 0) {
                    out.write((hi << 4) | lo);
                    i += 2;
                    continue;
                }
            }
            byte[] utf8 = String.valueOf(c).getBytes(java.nio.charset.StandardCharsets.UTF_8);
            out.write(utf8, 0, utf8.length);
        }
        return new String(out.toByteArray(), java.nio.charset.StandardCharsets.UTF_8);
    }

    /**
     * Local cached files keep libmpv's async demuxer thread enabled ({@code cache=yes}) with a
     * compact bounded buffer so Android FUSE storage reads &amp; HLS segment switches never block
     * presentation, while disabling {@code cache-pause} so local playback never falsely stalls.
     */
    static boolean shouldDisableMpvCachePause(String rawUrl) {
        return isLocalMediaUri(rawUrl);
    }

    static int resolveLocalDemuxerBufferBytes(boolean is64Bit) {
        return is64Bit ? 64 * 1024 * 1024 : 8 * 1024 * 1024;
    }

    static int resolveLocalDemuxerBackBytes(boolean is64Bit) {
        return is64Bit ? 24 * 1024 * 1024 : 2 * 1024 * 1024;
    }

    static int resolveLocalDemuxerReadaheadSecs(boolean is64Bit) {
        return is64Bit ? 20 : 8;
    }

    static String resolveLavfDemuxerOptions(Uri mediaUri) {
        return resolveLavfDemuxerOptions(mediaUri == null ? "" : mediaUri.toString());
    }

    static String resolveLavfDemuxerOptions(String rawUrl) {
        if (rawUrl == null || rawUrl.trim().isEmpty()) return "";
        String clean = rawUrl.trim();
        int q = clean.indexOf('?');
        if (q >= 0) clean = clean.substring(0, q);
        int hash = clean.indexOf('#');
        if (hash >= 0) clean = clean.substring(0, hash);
        String lower = clean.toLowerCase(Locale.ROOT);
        if (lower.endsWith(".iso")) {
            // Defense-in-depth for raw .iso fallback (when BlurayIsoProxy cannot mount a
            // UDF/ISO9660
            // volume): prevent FFmpeg's mpegts demuxer from seeking to EOF and entering an infinite
            // max-resync backtrack loop over non-TS trailing metadata on cloud/local proxies.
            return "skip_estimate_duration_from_pts=1";
        }
        if (isLocalMediaUri(rawUrl)
                && (lower.endsWith(".m3u8")
                        || lower.endsWith(".m3u")
                        || lower.endsWith(".ts")
                        || lower.endsWith(".m2ts"))) {
            // Preserve valid DTS for H.264/HEVC B-frame reordering while regenerating missing PES
            // PTS across concatenated HLS/TS segment boundaries and discarding corrupt TS packets.
            return "fflags=+genpts+discardcorrupt";
        }
        return "";
    }

    static String resolveTargetColorspaceHint(boolean eglHdrPassthrough) {
        return eglHdrPassthrough ? "yes" : "no";
    }

    static String resolveAndroidHwdecMode(
            int decoderMode,
            boolean anime4k,
            boolean hdrToneMapping,
            boolean eglHdrPassthrough,
            String unsafeCsv,
            String knownCodec) {
        return selectHwdecMode(
                decoderMode, anime4k, hdrToneMapping, eglHdrPassthrough, unsafeCsv, knownCodec);
    }

    static boolean isDolbyVisionColorMatrix(String colormatrix) {
        if (colormatrix == null || colormatrix.trim().isEmpty()) return false;
        String cm = colormatrix.trim().toLowerCase(Locale.ROOT);
        return cm.contains("dolbyvision") || cm.contains("dovi");
    }

    static boolean isMediaCodecHwdec(String hwdec) {
        if (hwdec == null || hwdec.trim().isEmpty()) return false;
        return hwdec.trim().toLowerCase(Locale.ROOT).startsWith("mediacodec");
    }

    private static final java.util.regex.Pattern HDR_PREFLIGHT_TOKEN =
            java.util.regex.Pattern.compile(
                    "(?i)(?:^|[^a-z0-9])(?:(?:4k|2160p|1080p)?hdr(?:10\\+|10plus|10p|10)?|hlg|smpte2084|st2084|bt\\.?2020|10bit|10-bit|dovi|dvhe|dvh1|dv|dolby[\\s._-]*vision)(?:$|[^a-z0-9])|真彩|臻彩视听|杜比视界");

    /**
     * Pure-JVM preflight hint predicting whether a stream is likely HDR10/HLG/Dolby Vision (or a
     * Bilibili VOD source, which routinely delivers 4K HDR10 PQ streams without container-level DV
     * markers) so MPV starts directly on {@code hwdec=mediacodec-copy} + {@code vo=gpu-next} from
     * frame 0 instead of landing on opaque zero-copy {@code hwdec=mediacodec} ({@code
     * GL_TEXTURE_EXTERNAL_OES}), where Android GPU drivers double-map PQ/BT.2020 textures into
     * crushed dark output. Plain SDR, 4KSDR, Dolby Atmos SDR, and Live TV sources return {@code
     * false} and remain on zero-copy {@code mediacodec} + {@code vo=gpu}.
     */
    static boolean isLikelyHdrPreflight(
            String uriText,
            String episodeName,
            String lineName,
            String siteKey,
            String videoTitle) {
        String uri = uriText == null ? "" : uriText.trim();
        String uriLower = uri.toLowerCase(Locale.ROOT);
        boolean isLiveSite =
                siteKey != null && "live".equalsIgnoreCase(siteKey.trim().split("\\s+", 2)[0]);
        if (uriLower.contains("bilivideo.com")
                || uriLower.contains("bilivideo.cn")
                || uriLower.contains("hdslb.com")
                || uriLower.contains("biliapi.net")
                || (!isLiveSite && uriLower.contains("do=bili"))) {
            return true;
        }
        if (!isLiveSite && (BiliPlayback.label(siteKey) || BiliPlayback.label(lineName))) {
            return true;
        }
        // Strip query/fragment from URI before token matching so query flags like ?hdr=0 never
        // false-trigger HDR preflight.
        String uriPath = uri;
        int q = uriPath.indexOf('?');
        if (q >= 0) uriPath = uriPath.substring(0, q);
        int hash = uriPath.indexOf('#');
        if (hash >= 0) uriPath = uriPath.substring(0, hash);
        String[] fields = new String[] {uriPath, episodeName, lineName, videoTitle};
        for (String f : fields) {
            if (f == null || f.trim().isEmpty()) continue;
            if (HDR_PREFLIGHT_TOKEN.matcher(f).find()) {
                return true;
            }
        }
        return false;
    }

    private static final class PendingSeek {
        final double targetSec;
        final long issuedAtMs;

        PendingSeek(double targetSec, long issuedAtMs) {
            this.targetSec = targetSec;
            this.issuedAtMs = issuedAtMs;
        }
    }

    static boolean isFreshPendingSeek(
            double pendingSeekTargetSec, long pendingSeekIssuedAtMs, long nowElapsedMs) {
        return pendingSeekTargetSec >= 0.0
                && pendingSeekIssuedAtMs > 0L
                && nowElapsedMs >= pendingSeekIssuedAtMs
                && (nowElapsedMs - pendingSeekIssuedAtMs) <= 5000L;
    }

    static double resolveResyncTargetSec(
            double currentPositionSec,
            double pendingSeekTargetSec,
            long pendingSeekIssuedAtMs,
            long nowElapsedMs) {
        if (isFreshPendingSeek(pendingSeekTargetSec, pendingSeekIssuedAtMs, nowElapsedMs)) {
            return pendingSeekTargetSec;
        }
        return Math.max(0.0, currentPositionSec);
    }

    static boolean shouldPromoteHdrHardwarePipeline(
            boolean hdrToneMapping,
            boolean isHdrVideo,
            boolean voFallbackForcedToGpu,
            String configuredHwdec,
            String configuredVo) {
        if (!hdrToneMapping || !isHdrVideo) return false;
        boolean needsHwdec =
                !"no".equalsIgnoreCase(configuredHwdec)
                        && !"mediacodec-copy".equalsIgnoreCase(configuredHwdec);
        boolean needsVo = !voFallbackForcedToGpu && !"gpu-next".equalsIgnoreCase(configuredVo);
        return needsHwdec || needsVo;
    }

    static boolean isHdrTransferGamma(String videoGamma) {
        if (videoGamma == null || videoGamma.trim().isEmpty()) return false;
        String g = videoGamma.trim().toLowerCase(Locale.ROOT);
        return g.contains("pq")
                || g.contains("smpte2084")
                || g.contains("st2084")
                || g.contains("hlg")
                || g.contains("arib-std-b67");
    }

    /**
     * Android FFmpeg {@code hevc_mediacodec} ({@code mediacodec} / {@code mediacodec-copy})
     * truncates 10-bit HEVC to 8-bit {@code nv12} and strips Dolby Vision RPU side-data and
     * {@code colormatrix=dolbyvision}, turning Profile 5 IPT-PQ-C2 frames purple/blue/green under
     * {@code libplacebo}. Switching to software HEVC decode ({@code hwdec=no}) preserves 10-bit
     * {@code yuv420p10}, {@code dolbyvision/bt.2020/pq}, and per-frame DOVI RPUs so {@code
     * vo=gpu-next} reshapes and tone-maps colors accurately.
     */
    static boolean requiresSoftwareDecodeForDolbyVision(
            int dolbyVisionProfile,
            String videoColorMatrix,
            String videoPrimaries,
            String videoGamma,
            String videoColorLevels,
            String pixelFormat,
            String hwdecCurrent,
            boolean forcedDoviSw) {
        if (forcedDoviSw) return true;
        if (dolbyVisionProfile == 5) return true;
        boolean usingMediaCodec = isMediaCodecHwdec(hwdecCurrent);
        if (dolbyVisionProfile > 0 && usingMediaCodec) return true;
        if (isDolbyVisionColorMatrix(videoColorMatrix) && usingMediaCodec) return true;
        if (usingMediaCodec) {
            String prim =
                    videoPrimaries == null ? "" : videoPrimaries.trim().toLowerCase(Locale.ROOT);
            String cm =
                    videoColorMatrix == null
                            ? ""
                            : videoColorMatrix.trim().toLowerCase(Locale.ROOT);
            String pix = pixelFormat == null ? "" : pixelFormat.trim().toLowerCase(Locale.ROOT);
            String levels =
                    videoColorLevels == null
                            ? ""
                            : videoColorLevels.trim().toLowerCase(Locale.ROOT);
            String gamma = videoGamma == null ? "" : videoGamma.trim();
            boolean bt2020 = prim.contains("bt.2020") || cm.contains("bt.2020");
            // Live-verified Android hevc_mediacodec DV5 corruption signature when container omits
            // dvcC: 8-bit nv12 (mediacodec-copy) or opaque mediacodec + bt.2020 + non-empty
            // fallback bt.1886/srgb gamma + full range. Keep "full".equals(levels) strict so
            // limited-range 4K Wide-Gamut SDR ("臻彩 4KSDR", bt.2020 + bt.1886 + limited) stays on
            // hardware MediaCodec decode.
            if ((pix.equals("nv12") || pix.equals("mediacodec"))
                    && bt2020
                    && "full".equals(levels)
                    && !gamma.isEmpty()
                    && !isHdrTransferGamma(gamma)) {
                return true;
            }
        }
        return false;
    }

    /**
     * Pure-JVM policy deciding whether the bundled Dolby Vision Profile 5 {@code IPT-PQ-C2 ->
     * BT.2390} GPU fallback shader should be armed on {@code vo=gpu-next}.
     *
     * <p>Armed strictly for Profile 5 ({@code dolbyVisionProfile == 5}) while software HEVC decode
     * ({@code hwdec=no}) is active on {@code vo=gpu-next}. Inside the shader itself, a
     * GPU-synchronous {@code linearize(vec4(1.0)).r > 2.0} guard passes PQ frames with parsed RPU
     * through untouched while instantaneously converting missing-RPU BT.1886 frames on frame 0
     * across startup resume, every seek, and B-frame reordering without any Java-to-VO race or
     * mid-stream shader reloading. Never activates for Profile 7/8/HDR10/HLG/SDR streams.
     */
    static boolean shouldEnableDolbyVisionP5FallbackShader(
            int dolbyVisionProfile,
            String videoColorMatrix,
            String hwdecActive,
            String configuredVo) {
        if (dolbyVisionProfile != 5) return false;
        if (isMediaCodecHwdec(hwdecActive)) return false;
        return "gpu-next".equalsIgnoreCase(configuredVo == null ? "" : configuredVo.trim());
    }

    static String buildGlslShaderList(String doviP5ShaderPath, String anime4kShaderPath) {
        String dovi = doviP5ShaderPath == null ? "" : doviP5ShaderPath.trim();
        String anime = anime4kShaderPath == null ? "" : anime4kShaderPath.trim();
        if (dovi.isEmpty()) return anime;
        if (anime.isEmpty()) return dovi;
        return dovi + File.pathSeparator + anime;
    }

    static String selectHwdecMode(
            int decoderMode,
            boolean anime4k,
            boolean hdrToneMapping,
            boolean displaySupportsHdr,
            String unsafeCsv,
            String knownCodec) {
        if (decoderMode == 2) return "no";
        if (anime4k) return "mediacodec-copy";
        if (hdrToneMapping && !displaySupportsHdr) return "mediacodec-copy";
        Set<String> unsafeSet = loadUnsafeCodecs(unsafeCsv);
        if (knownCodec != null && !knownCodec.trim().isEmpty()) {
            if (unsafeSet.contains(knownCodec.trim().toLowerCase(Locale.ROOT))) {
                return "mediacodec-copy";
            }
        } else if (!unsafeSet.isEmpty()) {
            return "mediacodec-copy";
        }
        return "mediacodec,mediacodec-copy";
    }

    /**
     * Selects the initial MPV hardware-decode mode before stream color metadata arrives.
     *
     * <p>Plain SDR streams (including offline cached MP4/TS/HLS videos) start on zero-copy {@code
     * mediacodec,mediacodec-copy}, avoiding the heavy per-frame GPU-&gt;CPU-&gt;GLES readback copy
     * overhead and MediaCodec buffer exhaustion crashes of {@code mediacodec-copy}. Anime4K,
     * preflight HDR/Dolby Vision, blacklisted codecs, or runtime-detected HDR streams still promote
     * to {@code mediacodec-copy} (or {@code no} for Dolby Vision RPU reshaping).
     */
    static String selectInitialHwdecMode(
            int decoderMode,
            boolean anime4k,
            boolean hdrToneMapping,
            boolean forceHdrOrDovi,
            String unsafeCsv,
            String knownCodec) {
        if (decoderMode == 2) return "no";
        if (anime4k) return "mediacodec-copy";
        if (hdrToneMapping && forceHdrOrDovi) return "mediacodec-copy";
        Set<String> unsafeSet = loadUnsafeCodecs(unsafeCsv);
        if (knownCodec != null && !knownCodec.trim().isEmpty()) {
            if (unsafeSet.contains(knownCodec.trim().toLowerCase(Locale.ROOT))) {
                return "mediacodec-copy";
            }
        } else if (!unsafeSet.isEmpty()) {
            return "mediacodec-copy";
        }
        return "mediacodec,mediacodec-copy";
    }

    static String resolveRetryHwdecAfterFreeze(String baseHwdec, boolean freezeRetry) {
        return resolveRetryHwdecAfterFreeze(baseHwdec, freezeRetry, null);
    }

    static String resolveRetryHwdecAfterFreeze(
            String baseHwdec, boolean freezeRetry, String failedHwdec) {
        if (!freezeRetry) return baseHwdec == null ? "mediacodec,mediacodec-copy" : baseHwdec;
        String source =
                (failedHwdec != null && !failedHwdec.trim().isEmpty()) ? failedHwdec : baseHwdec;
        if (source == null || source.trim().isEmpty()) return "mediacodec-copy";
        String lower = source.trim().toLowerCase(Locale.ROOT);
        if ("no".equals(lower)) return "no";
        if (lower.startsWith("mediacodec,") || "mediacodec".equals(lower)) {
            return "mediacodec-copy";
        }
        return "no";
    }

    static String selectVo(boolean hdrToneMapping, boolean anime4k) {
        return (hdrToneMapping || anime4k) ? "gpu-next" : "gpu";
    }

    /**
     * Selects the initial MPV video output backend before stream color metadata arrives.
     *
     * <p>Plain SDR streams start on {@code vo=gpu}, avoiding Android OpenGL ES {@code libplacebo}
     * ({@code vo=gpu-next}) presentation-queue stalls during long cached playback on {@code
     * TextureView}. {@code vo=gpu-next} is still enabled up front for Anime4K or preflight-detected
     * HDR/Dolby Vision, and dynamically promoted in {@link #evaluateDolbyVisionDecodePipeline()} as
     * soon as real HDR/DV metadata is observed.
     */
    static String selectInitialVo(boolean hdrToneMapping, boolean anime4k, boolean forceHdrOrDovi) {
        if (anime4k) return "gpu-next";
        if (hdrToneMapping && forceHdrOrDovi) return "gpu-next";
        return "gpu";
    }

    private static volatile Boolean cachedMaliGlesLibraryPresent;

    private static boolean hasSystemMaliGlesDriver() {
        Boolean cached = cachedMaliGlesLibraryPresent;
        if (cached != null) return cached;
        boolean present = false;
        try {
            present =
                    new File("/vendor/lib64/egl/libGLES_mali.so").exists()
                            || new File("/vendor/lib/egl/libGLES_mali.so").exists()
                            || new File("/system/vendor/lib64/egl/libGLES_mali.so").exists();
        } catch (Throwable ignored) {
        }
        cachedMaliGlesLibraryPresent = present;
        return present;
    }

    /**
     * Guards against deterministic {@code SIGSEGV} null-pointer dereferences inside ARM Mali /
     * Immortalis OpenGL ES drivers ({@code libGLES_mali.so glGetQueryObjectuiv+128 <- libmpv.so
     * pl_dispatch_finish}) on Android 16+ (API 36+) when {@code vo=gpu-next} ({@code libplacebo})
     * polls {@code GL_EXT_disjoint_timer_query} on every render pass. Keeping {@code vo=gpu} avoids
     * {@code pl_dispatch_finish} timer queries while retaining hardware decode and HDR tone mapping.
     */
    static boolean isUnsafeGpuNextMaliPlatform(
            int sdkInt,
            String hardware,
            String board,
            String socModel,
            boolean maliGlesLibraryPresent) {
        if (sdkInt < 36) return false;
        if (maliGlesLibraryPresent) return true;
        String merged =
                ((hardware == null ? "" : hardware)
                                + " "
                                + (board == null ? "" : board)
                                + " "
                                + (socModel == null ? "" : socModel))
                        .toLowerCase(Locale.ROOT)
                        .trim();
        if (merged.isEmpty()) return false;
        if (merged.contains("mali")
                || merged.contains("immortalis")
                || merged.contains("o1_asic")
                || merged.contains("xring")) {
            return true;
        }
        return merged.matches(
                ".*\\b(?:o1|mt69\\d\\d|mt68\\d\\d|mt67\\d\\d|mt81\\d\\d|mt87\\d\\d"
                        + "|exynos[a-z0-9_]*|s5e[a-z0-9_]*|zuma[a-z0-9_]*|gs101|gs201"
                        + "|tensor[a-z0-9_]*|kirin[a-z0-9_]*)\\b.*");
    }

    private static boolean isCurrentDeviceUnsafeGpuNextMali() {
        String soc = android.os.Build.VERSION.SDK_INT >= 31 ? android.os.Build.SOC_MODEL : "";
        return isUnsafeGpuNextMaliPlatform(
                android.os.Build.VERSION.SDK_INT,
                android.os.Build.HARDWARE,
                android.os.Build.BOARD,
                soc,
                hasSystemMaliGlesDriver());
    }

    static String selectSafeInitialVo(
            boolean hdrToneMapping,
            boolean anime4k,
            boolean forceHdrOrDovi,
            boolean unsafeGpuNextMali) {
        if (unsafeGpuNextMali) return "gpu";
        return selectInitialVo(hdrToneMapping, anime4k, forceHdrOrDovi);
    }

    /**
     * Pure-JVM state machine detecting "audio advancing while video frame presentation is frozen"
     * stalls in libmpv (e.g., Android EGL/TextureView presentation queue deadlock after ~20 min).
     */
    static final class VideoFreezeWatchdog {
        static final int ACTION_NONE = 0;
        static final int ACTION_FALLBACK_VO_GPU = 1;
        static final int ACTION_RECYCLE_VO = 2;
        static final int ACTION_ESCALATE_ERROR = 3;

        private static final double MIN_AUDIO_ADVANCE_SEC = 0.25;
        private static final double MAX_NORMAL_STEP_SEC = 10.0;
        private static final long STALL_TRIGGER_MS = 5_000L;
        private static final long RECOVERY_COOLDOWN_MS = 6_000L;
        private static final long DELAYED_RUNAWAY_DELTA = 30L;
        private static final long DELAYED_ONLY_RUNAWAY_DELTA = 60L;
        private static final long STEP_DROP_TRIGGER_DELTA = 15L;

        private double lastTimePosSec = -1.0;
        private long lastPresentedFrames = -1L;
        private long lastTotalDrops = -1L;
        private long stallStartMs = -1L;
        private long stallStartDelayedFrames = -1L;
        private long stallStartPresentedFrames = -1L;
        private long stallStartDrops = -1L;
        private long lastRecoveryMs = -1L;
        private int recoveryAttempts = 0;

        void reset() {
            lastTimePosSec = -1.0;
            lastPresentedFrames = -1L;
            lastTotalDrops = -1L;
            stallStartMs = -1L;
            stallStartDelayedFrames = -1L;
            stallStartPresentedFrames = -1L;
            stallStartDrops = -1L;
            lastRecoveryMs = -1L;
            recoveryAttempts = 0;
        }

        void resetStallWindow() {
            lastTimePosSec = -1.0;
            lastPresentedFrames = -1L;
            lastTotalDrops = -1L;
            stallStartMs = -1L;
            stallStartDelayedFrames = -1L;
            stallStartPresentedFrames = -1L;
            stallStartDrops = -1L;
        }

        int evaluate(
                long nowMs,
                boolean playing,
                boolean surfaceAttached,
                boolean eofReached,
                double timePosSec,
                double estimatedVfFps,
                boolean estimatedVfFpsKnown,
                long voDelayedFrames,
                boolean usingGpuNext,
                boolean forceSoftwareDovi) {
            return evaluate(
                    nowMs,
                    playing,
                    surfaceAttached,
                    eofReached,
                    timePosSec,
                    estimatedVfFps,
                    estimatedVfFpsKnown,
                    voDelayedFrames,
                    usingGpuNext,
                    forceSoftwareDovi,
                    false,
                    0L,
                    0L,
                    false,
                    true);
        }

        /**
         * Extended freeze detector combining real {@code TextureView.onSurfaceTextureUpdated} frame
         * presentation counts, {@code frame-drop-count + decoder-frame-drop-count}, {@code
         * vo-delayed-frame-count}, and {@code estimated-vf-fps}. Catches real Android {@code
         * AMediaCodec} / EGL video freezes during prolonged cached or online playback even when
         * libmpv's {@code estimated-vf-fps} remains frozen at a stale non-zero value (e.g. 24fps)
         * and {@code vo-delayed-frame-count} stays flat while audio keeps advancing.
         */
        int evaluate(
                long nowMs,
                boolean playing,
                boolean surfaceAttached,
                boolean eofReached,
                double timePosSec,
                double estimatedVfFps,
                boolean estimatedVfFpsKnown,
                long voDelayedFrames,
                boolean usingGpuNext,
                boolean forceSoftwareDovi,
                boolean surfaceFrameTrackingActive,
                long presentedFrames,
                long totalFrameDrops,
                boolean pausedForCache,
                boolean hasVideoTrack) {
            if (!playing
                    || !surfaceAttached
                    || eofReached
                    || pausedForCache
                    || !hasVideoTrack
                    || timePosSec < 0.0) {
                resetStallWindow();
                return ACTION_NONE;
            }
            long safePresented = Math.max(0L, presentedFrames);
            long safeDrops = Math.max(0L, totalFrameDrops);
            if (lastRecoveryMs >= 0L && (nowMs - lastRecoveryMs) < RECOVERY_COOLDOWN_MS) {
                lastTimePosSec = timePosSec;
                lastPresentedFrames = safePresented;
                lastTotalDrops = safeDrops;
                stallStartMs = -1L;
                stallStartDelayedFrames = -1L;
                stallStartPresentedFrames = -1L;
                stallStartDrops = -1L;
                return ACTION_NONE;
            }
            if (lastTimePosSec < 0.0) {
                lastTimePosSec = timePosSec;
                lastPresentedFrames = safePresented;
                lastTotalDrops = safeDrops;
                return ACTION_NONE;
            }
            double deltaPos = timePosSec - lastTimePosSec;
            lastTimePosSec = timePosSec;
            long presentedStepDelta =
                    surfaceFrameTrackingActive && lastPresentedFrames >= 0L
                            ? Math.max(0L, safePresented - lastPresentedFrames)
                            : -1L;
            long dropsStepDelta =
                    lastTotalDrops >= 0L ? Math.max(0L, safeDrops - lastTotalDrops) : 0L;
            lastPresentedFrames = safePresented;
            lastTotalDrops = safeDrops;
            if (deltaPos < MIN_AUDIO_ADVANCE_SEC || deltaPos > MAX_NORMAL_STEP_SEC) {
                // Buffering/paused or user seeked: not an audio-advancing video freeze.
                stallStartMs = -1L;
                stallStartDelayedFrames = -1L;
                stallStartPresentedFrames = -1L;
                stallStartDrops = -1L;
                return ACTION_NONE;
            }
            boolean fpsStalled = estimatedVfFpsKnown && estimatedVfFps < 0.5;
            boolean surfaceStalled = surfaceFrameTrackingActive && presentedStepDelta == 0L;
            boolean dropsSpiking = dropsStepDelta >= STEP_DROP_TRIGGER_DELTA;
            long safeDelayed = Math.max(0L, voDelayedFrames);
            if (stallStartMs < 0L) {
                if (fpsStalled || surfaceStalled || safeDelayed > 0L || dropsSpiking) {
                    stallStartMs = nowMs;
                    stallStartDelayedFrames = safeDelayed;
                    stallStartPresentedFrames = safePresented;
                    stallStartDrops = safeDrops;
                }
                return ACTION_NONE;
            }
            long delayedDelta = Math.max(0L, safeDelayed - stallStartDelayedFrames);
            long dropsDelta = Math.max(0L, safeDrops - stallStartDrops);
            long presentedWindowDelta =
                    surfaceFrameTrackingActive
                            ? Math.max(0L, safePresented - stallStartPresentedFrames)
                            : -1L;
            boolean videoHealthy;
            if (surfaceFrameTrackingActive) {
                // When real TextureView surface frames are advancing, framedrop=vo (e.g. 60fps
                // playing smoothly at 30fps on 4K/SW DV5/Anime4K) is NOT a frozen video frame.
                videoHealthy = presentedStepDelta > 0L && !fpsStalled;
            } else {
                videoHealthy =
                        (estimatedVfFpsKnown
                                        && estimatedVfFps >= 1.0
                                        && delayedDelta < DELAYED_RUNAWAY_DELTA
                                        && dropsDelta < DELAYED_ONLY_RUNAWAY_DELTA)
                                || (!estimatedVfFpsKnown
                                        && delayedDelta == 0L
                                        && dropsDelta < DELAYED_ONLY_RUNAWAY_DELTA);
            }
            if (videoHealthy) {
                stallStartMs = -1L;
                stallStartDelayedFrames = -1L;
                stallStartPresentedFrames = -1L;
                stallStartDrops = -1L;
                return ACTION_NONE;
            }
            boolean surfaceFrozen = surfaceFrameTrackingActive && presentedWindowDelta == 0L;
            boolean confirmedFreeze =
                    (nowMs - stallStartMs) >= STALL_TRIGGER_MS
                            && (surfaceFrameTrackingActive
                                    ? (fpsStalled || surfaceFrozen)
                                    : (fpsStalled
                                            || delayedDelta >= DELAYED_ONLY_RUNAWAY_DELTA
                                            || dropsDelta >= DELAYED_ONLY_RUNAWAY_DELTA));
            if (!confirmedFreeze) {
                return ACTION_NONE;
            }
            stallStartMs = -1L;
            stallStartDelayedFrames = -1L;
            stallStartPresentedFrames = -1L;
            stallStartDrops = -1L;
            lastRecoveryMs = nowMs;
            if (recoveryAttempts == 0) {
                recoveryAttempts = 1;
                if (usingGpuNext && !forceSoftwareDovi) {
                    return ACTION_FALLBACK_VO_GPU;
                }
                return ACTION_RECYCLE_VO;
            }
            recoveryAttempts++;
            return ACTION_ESCALATE_ERROR;
        }
    }

    static String resolveLavcDecodeThreads(boolean is64Bit) {
        // Bound FFmpeg frame-threading decode pools instead of "0" (auto-detect), which spawns
        // 9-16 concurrent 4K 10-bit frame buffers inside libavcodec.so on 8-core flagship SoCs
        // (e.g. Snapdragon 8 Elite) and drives total process RSS past 1.3 GB.
        return is64Bit ? "6" : "4";
    }

    static int mpvBufferBytes(long maxHeapBytes, boolean is64Bit) {
        int base = safeBufferBytes(maxHeapBytes);
        if (is64Bit) {
            int cap64 = maxHeapBytes <= 256L * 1024L * 1024L ? 48 * 1024 * 1024 : 64 * 1024 * 1024;
            return Math.min(base, cap64);
        }
        int cap = maxHeapBytes <= 256L * 1024L * 1024L ? 32 * 1024 * 1024 : 48 * 1024 * 1024;
        return Math.min(base, cap);
    }

    /**
     * Trims native libmpv demuxer buffers under Android memory pressure ({@code onTrimMemory} /
     * {@code onLowMemory}) to keep total process RSS bounded on high-bitrate 4K streams.
     */
    static void trimMemory(int level) {
        if (level < 10) return;
        final MpvPlayer inst = activeInstance;
        if (inst == null || inst.released || !inst.initialized) return;
        final int trimFwd = level >= 15 ? 8 * 1024 * 1024 : 12 * 1024 * 1024;
        final int trimBack = 4 * 1024 * 1024;
        inst.main.post(
                () -> {
                    if (inst.released || !inst.initialized || activeInstance != inst) return;
                    try {
                        MPVLib.setPropertyString("demuxer-max-bytes", String.valueOf(trimFwd));
                        MPVLib.setPropertyString("demuxer-max-back-bytes", String.valueOf(trimBack));
                    } catch (Throwable ignored) {
                    }
                });
    }

    private static boolean is64BitProcess() {
        try {
            if (android.os.Build.VERSION.SDK_INT >= 23) {
                return android.os.Process.is64Bit();
            }
        } catch (Throwable ignored) {
        }
        String arch = System.getProperty("os.arch", "");
        return arch != null && arch.contains("64");
    }

    static boolean isHdrGammaOrCodec(String videoGamma, String videoCodec) {
        return isHdrGammaOrCodec(videoGamma, videoCodec, "");
    }

    static boolean isHdrGammaOrCodec(
            String videoGamma, String videoCodec, String videoColorMatrix) {
        if (isDolbyVisionColorMatrix(videoColorMatrix)) {
            return true;
        }
        String g = videoGamma == null ? "" : videoGamma.trim().toLowerCase(Locale.ROOT);
        if (g.contains("pq")
                || g.contains("smpte2084")
                || g.contains("st2084")
                || g.contains("hlg")
                || g.contains("arib-std-b67")) {
            return true;
        }
        String vc = videoCodec == null ? "" : videoCodec.trim().toLowerCase(Locale.ROOT);
        return vc.contains("dolby")
                || vc.contains("dovi")
                || vc.contains("dvhe")
                || vc.contains("dvh1");
    }

    static String normalizeVideoMime(String videoCodec) {
        return normalizeVideoMime(videoCodec, "");
    }

    static String normalizeVideoMime(String videoCodec, String videoColorMatrix) {
        if (isDolbyVisionColorMatrix(videoColorMatrix)) {
            return "video/dolby-vision";
        }
        if (videoCodec == null || videoCodec.trim().isEmpty()) return "";
        String c = videoCodec.trim().toLowerCase(Locale.ROOT);
        if (c.contains("dolby") || c.contains("dovi") || c.contains("dvhe") || c.contains("dvh1")) {
            return "video/dolby-vision";
        }
        if (c.contains("hevc") || c.contains("h.265") || c.contains("h265")) return "video/hevc";
        if (c.contains("h.264") || c.contains("h264") || c.contains("avc")) return "video/avc";
        if (c.contains("av1") || c.contains("av01")) return "video/av01";
        if (c.contains("vp9")) return "video/x-vnd.on2.vp9";
        if (c.contains("mpeg4") || c.contains("mp4v")) return "video/mp4v-es";
        return "";
    }

    static List<String> buildMediaBadges(
            int width,
            int height,
            String videoCodec,
            String audioCodec,
            String videoGamma,
            String hwdecCurrent,
            boolean anime4kActive) {
        return buildMediaBadges(
                width, height, videoCodec, audioCodec, videoGamma, "", hwdecCurrent, anime4kActive);
    }

    static List<String> buildMediaBadges(
            int width,
            int height,
            String videoCodec,
            String audioCodec,
            String videoGamma,
            String videoColorMatrix,
            String hwdecCurrent,
            boolean anime4kActive) {
        List<String> out = new ArrayList<>(4);
        int longEdge = Math.max(width, height);
        String tier =
                longEdge >= 3800
                        ? "4K"
                        : longEdge >= 2500
                                ? "2K"
                                : longEdge >= 1900
                                        ? "1080P"
                                        : longEdge >= 1200
                                                ? "720P"
                                                : (width > 0 && height > 0 ? height + "P" : "");
        if (!tier.isEmpty()) out.add(tier);

        String vc = videoCodec == null ? "" : videoCodec.trim().toLowerCase(Locale.ROOT);
        String g = videoGamma == null ? "" : videoGamma.trim().toLowerCase(Locale.ROOT);
        if (isDolbyVisionColorMatrix(videoColorMatrix)
                || vc.contains("dolby")
                || vc.contains("dovi")
                || vc.contains("dvhe")
                || vc.contains("dvh1")) {
            out.add("DOLBY VISION");
        } else if (g.contains("hlg") || g.contains("arib-std-b67")) {
            out.add("HLG HDR");
        } else if (g.contains("pq") || g.contains("smpte2084") || g.contains("st2084")) {
            out.add("HDR10");
        } else if (vc.contains("hevc") || vc.contains("h.265") || vc.contains("h265")) {
            out.add("HEVC");
        } else if (vc.contains("h.264") || vc.contains("h264") || vc.contains("avc")) {
            out.add("H.264");
        } else if (vc.contains("av1") || vc.contains("av01")) {
            out.add("AV1");
        } else if (vc.contains("vp9")) {
            out.add("VP9");
        } else if (vc.contains("mpeg4") || vc.contains("mp4v")) {
            out.add("MPEG4");
        }

        String ac = audioCodec == null ? "" : audioCodec.trim().toLowerCase(Locale.ROOT);
        if (ac.contains("eac3") || ac.contains("ec-3")) out.add("DD+");
        else if (ac.contains("ac3") || ac.contains("ac-3")) out.add("DOLBY AUDIO");
        else if (ac.contains("truehd")) out.add("TRUEHD");
        else if (ac.contains("dts-hd") || ac.contains("dtshd")) out.add("DTS-HD");
        else if (ac.contains("dts")) out.add("DTS");
        else if (ac.contains("flac")) out.add("FLAC");
        else if (ac.contains("opus")) out.add("OPUS");
        else if (ac.contains("aac") || ac.contains("mp4a")) out.add("AAC");
        else if (ac.contains("mp3")) out.add("MP3");

        String hw = hwdecCurrent == null ? "" : hwdecCurrent.trim().toLowerCase(Locale.ROOT);
        if (anime4kActive) {
            out.add("MPV Anime4K");
        } else if ("no".equals(hw)) {
            out.add("MPV 软解");
        } else {
            out.add("MPV 播放");
        }
        return out;
    }

    private final Context context;
    private final SharedPreferences prefs;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final MpvOutputRefresh outputRefresh =
            new MpvOutputRefresh(main::post, this::refreshOutput);
    // DV5 can require a shader before the first frame. Never wait for a layout/size callback.
    private final MpvOutputRefresh colorRefresh =
            new MpvOutputRefresh(main::postAtFrontOfQueue, this::evaluateDolbyVisionDecodePipeline);
    private int deliveredWidth, deliveredHeight;
    private volatile long displayDrops = -1, decoderDrops = -1;
    private volatile long voDelayedFrames = 0;
    private volatile double estimatedVfFps = -1.0;
    private volatile boolean estimatedVfFpsKnown;
    private boolean voFallbackForcedToGpu;
    private volatile boolean surfaceVisible = true;
    private final VideoFreezeWatchdog freezeWatchdog = new VideoFreezeWatchdog();
    private final Runnable freezeWatchdogTick =
            new Runnable() {
                @Override
                public void run() {
                    if (released || !initialized || !prepared || paused) return;
                    boolean keepRunning = evaluateVideoFreezeWatchdog();
                    if (keepRunning && !released && initialized && prepared && !paused) {
                        main.postDelayed(this, 2000L);
                    }
                }
            };
    private final AudioManager audio;
    private boolean nativeCreated;
    private boolean initialized;
    private boolean surfaceAttached;
    private boolean nativeSurfaceGlobalRefHeld;
    private Surface attachedSurface;
    private int lastSurfaceWidth;
    private int lastSurfaceHeight;
    private long surfaceReattachWindowUntilMs;
    private int aspectMode = VideoAspectPolicy.MODE_FIT;
    private boolean focusHeld;
    private boolean repeatOne;
    private boolean wantPlay;
    private float speed = 1.0f;
    private String configuredVo = "gpu";
    private String configuredHwdec = "mediacodec,mediacodec-copy";
    private boolean anime4kActive;
    private boolean hdrToneMappingActive;
    private String anime4kShaderPath = "";
    private String doviP5ShaderPath = "";
    private String appliedGlslShaders = "";
    private volatile boolean doviP5ShaderActive;
    private volatile boolean prepared;
    private volatile boolean released;
    private volatile boolean paused = true;
    private volatile boolean pausedForCache;
    private volatile boolean eofReached;
    private final java.util.concurrent.atomic.AtomicLong surfaceFrameCount =
            new java.util.concurrent.atomic.AtomicLong();
    private volatile int width;
    private volatile int height;
    private volatile double positionSec;
    private volatile int cacheEndMs;
    private volatile double durationSec;
    private final java.util.concurrent.atomic.AtomicReference<PendingSeek> pendingSeek =
            new java.util.concurrent.atomic.AtomicReference<>();
    private volatile String videoCodec = "";
    private volatile String audioCodec = "";
    private volatile String fileFormat = "";
    private volatile String videoGamma = "";
    private volatile String videoColorMatrix = "";
    private volatile String videoPrimaries = "";
    private volatile String videoColorLevels = "";
    private volatile String videoPixelFormat = "";
    private volatile int dolbyVisionProfile = -1;
    private volatile String hwdecCurrent = "";
    private boolean doviSwSwitched;
    private boolean brightToneMappingApplied;
    private boolean sdrTrackCheckedOnLoad;
    private boolean loadfileDispatched;
    private boolean pendingDoviKeyframeResync;
    private boolean autoSwitchedToSdrSibling;
    private volatile String lastError = "";
    private volatile long prepareStarted;
    private volatile long firstFrameMs = -1;
    private Uri mediaUri;
    private Map<String, String> headers = Collections.emptyMap();
    private JSONObject options = new JSONObject();
    private OnPreparedListener preparedListener;
    private OnCompletionListener completionListener;
    private OnVideoSizeChangedListener sizeListener;
    private OnErrorListener errorListener;
    private OnHdrChangedListener hdrChangedListener;
    private OnTextTracksChangedListener textTracksChangedListener;
    private OnAudioTracksChangedListener audioTracksChangedListener;
    private SubtitleListener subtitleListener;

    private final AudioManager.OnAudioFocusChangeListener focusChange =
            change -> {
                if (released || !initialized) return;
                if (change == AudioManager.AUDIOFOCUS_LOSS
                        || change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) {
                    pause();
                } else if (change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK) {
                    onMain(
                            () -> {
                                if (!released && initialized) MPVLib.setPropertyInt("volume", 25);
                                return null;
                            });
                } else if (change == AudioManager.AUDIOFOCUS_GAIN) {
                    onMain(
                            () -> {
                                if (!released && initialized) MPVLib.setPropertyInt("volume", 100);
                                return null;
                            });
                }
            };

    private final MPVLib.EventObserver observer =
            new MPVLib.EventObserver() {
                @Override
                public void eventProperty(String property) {
                    try {
                        if (released) return;
                        if ("demuxer-cache-time".equals(property)) {
                            cacheEndMs = 0;
                        } else if ("hwdec-current".equals(property)) {
                            hwdecCurrent = "";
                            colorRefresh.request();
                        } else if ("current-tracks/video/dolby-vision-profile".equals(property)) {
                            boolean wasHdr = isHdrVideo();
                            dolbyVisionProfile = -1;
                            colorRefresh.request();
                            boolean nowHdr = isHdrVideo();
                            if (nowHdr != wasHdr) {
                                notifyHdrChanged(nowHdr);
                            }
                        }
                    } catch (Throwable ignored) {
                        // Never allow Java exceptions to unwind into libplayer.so event_thread
                        // JNI, which lacks ExceptionCheck() and triggers ART SIGABRT.
                    }
                }

                @Override
                public void eventProperty(String property, long value) {
                    try {
                        if (released) return;
                        if ("dwidth".equals(property)) {
                            width = (int) Math.max(0L, value);
                            outputRefresh.request();
                        } else if ("dheight".equals(property)) {
                            height = (int) Math.max(0L, value);
                            outputRefresh.request();
                        } else if ("frame-drop-count".equals(property)) {
                            displayDrops = value;
                        } else if ("decoder-frame-drop-count".equals(property)) {
                            decoderDrops = value;
                        } else if ("vo-delayed-frame-count".equals(property)) {
                            voDelayedFrames = Math.max(0L, value);
                        } else if ("current-tracks/video/dolby-vision-profile".equals(property)) {
                            int nextProfile = (int) value;
                            boolean wasHdr = isHdrVideo();
                            dolbyVisionProfile = nextProfile;
                            colorRefresh.request();
                            boolean nowHdr = isHdrVideo();
                            if (nowHdr != wasHdr) {
                                notifyHdrChanged(nowHdr);
                            }
                        }
                    } catch (Throwable ignored) {
                    }
                }

                @Override
                public void eventProperty(String property, double value) {
                    try {
                        if (released) return;
                        if ("time-pos".equals(property) && value >= 0) {
                            positionSec = value;
                            PendingSeek ps = pendingSeek.get();
                            if (ps != null) {
                                long ageMs = SystemClock.elapsedRealtime() - ps.issuedAtMs;
                                if (Math.abs(value - ps.targetSec) <= 2.0 || ageMs > 5000L) {
                                    pendingSeek.compareAndSet(ps, null);
                                }
                            }
                        } else if ("estimated-vf-fps".equals(property) && !Double.isNaN(value)) {
                            estimatedVfFps = Math.max(0.0, value);
                            estimatedVfFpsKnown = true;
                        } else if ("demuxer-cache-time".equals(property)) {
                            cacheEndMs = HudBuffer.cacheEnd(value);
                        } else if ("duration".equals(property) && value > 0) {
                            durationSec = value;
                        }
                    } catch (Throwable ignored) {
                    }
                }

                @Override
                public void eventProperty(String property, boolean value) {
                    try {
                        if (released) return;
                        if ("pause".equals(property)) {
                            paused = value;
                            final boolean isPaused = value;
                            main.post(
                                    () -> {
                                        if (released) return;
                                        if (isPaused) {
                                            main.removeCallbacks(freezeWatchdogTick);
                                            freezeWatchdog.resetStallWindow();
                                        } else if (prepared) {
                                            scheduleFreezeWatchdog();
                                        }
                                    });
                        } else if ("eof-reached".equals(property)) {
                            eofReached = value;
                        } else if ("paused-for-cache".equals(property)) {
                            pausedForCache = value;
                            notifyBufferingChanged(value);
                        }
                    } catch (Throwable ignored) {
                    }
                }

                @Override
                public void eventProperty(String property, String value) {
                    try {
                        if (released) return;
                        String text = value == null ? "" : value;
                        if ("video-codec".equals(property)) {
                            videoCodec = text;
                        } else if ("audio-codec-name".equals(property)) {
                            audioCodec = text;
                        } else if ("file-format".equals(property)) {
                            fileFormat = text;
                        } else if ("video-params/gamma".equals(property)) {
                            boolean wasHdr = isHdrVideo();
                            videoGamma = text;
                            outputRefresh.request();
                            if (isHdrTransferGamma(text)) {
                                colorRefresh.request();
                            }
                            boolean nowHdr = isHdrVideo();
                            if (nowHdr != wasHdr) {
                                notifyHdrChanged(nowHdr);
                            }
                        } else if ("video-params/colormatrix".equals(property)) {
                            boolean wasHdr = isHdrVideo();
                            videoColorMatrix = text;
                            colorRefresh.request();
                            boolean nowHdr = isHdrVideo();
                            if (nowHdr != wasHdr) {
                                notifyHdrChanged(nowHdr);
                            }
                        } else if ("video-params/primaries".equals(property)) {
                            videoPrimaries = text;
                            outputRefresh.request();
                        } else if ("video-params/colorlevels".equals(property)) {
                            videoColorLevels = text;
                            outputRefresh.request();
                        } else if ("video-params/pixelformat".equals(property)) {
                            videoPixelFormat = text;
                            outputRefresh.request();
                        } else if ("hwdec-current".equals(property)) {
                            hwdecCurrent = text;
                            colorRefresh.request();
                        } else if ("sub-text".equals(property)) {
                            final SubtitleListener listener = subtitleListener;
                            if (listener != null) {
                                main.post(
                                        () -> {
                                            if (!released) listener.text(text);
                                        });
                            }
                        }
                    } catch (Throwable ignored) {
                    }
                }

                @Override
                public void event(int eventId) {
                    try {
                        if (released) return;
                        if (eventId == MPVLib.MPV_EVENT_FILE_LOADED) {
                            main.post(MpvPlayer.this::handleFileLoaded);
                        } else if (eventId == MPVLib.MPV_EVENT_VIDEO_RECONFIG) {
                            outputRefresh.request();
                        } else if (eventId == MPVLib.MPV_EVENT_END_FILE) {
                            main.post(MpvPlayer.this::handleEndFile);
                        }
                    } catch (Throwable ignored) {
                    }
                }
            };

    public MpvPlayer(Context host) {
        super(host, false);
        this.context = host.getApplicationContext();
        this.prefs = this.context.getSharedPreferences(Prefs.FILE, 0);
        this.audio = (AudioManager) this.context.getSystemService(Context.AUDIO_SERVICE);
        if (!isAvailable()) {
            throw new IllegalStateException("libmpv native library unavailable");
        }
        onMain(
                () -> {
                    if (activeInstance != null && activeInstance != MpvPlayer.this) {
                        activeInstance.releaseInternal();
                    }
                    activeInstance = MpvPlayer.this;
                    initNativeMpv();
                    return null;
                });
    }

    private int remoteBufferSeconds = 30;
    private int remoteMaxBufferBytes = 64 * 1024 * 1024;
    private int remoteBackBufferBytes = 16 * 1024 * 1024;

    private void initNativeMpv() {
        int decoderMode = prefs.getInt(Prefs.DECODER_MODE, 0);
        anime4kActive = prefs.getBoolean(Prefs.ANIME4K_ENABLED, false);
        hdrToneMappingActive = prefs.getBoolean(Prefs.HDR_TONE_MAPPING, true);
        boolean eglHdrPassthrough = supportsAndroidEglHdrPassthrough();
        boolean is64Bit = is64BitProcess();
        String unsafeCsv = prefs.getString(Prefs.MPV_UNSAFE_DIRECT_CODECS, "");
        voFallbackForcedToGpu = isCurrentDeviceUnsafeGpuNextMali();
        configuredVo =
                selectSafeInitialVo(
                        hdrToneMappingActive, anime4kActive, false, voFallbackForcedToGpu);
        if (voFallbackForcedToGpu) {
            AppLog.i(
                    "MpvPlayer",
                    "Mali/Android 16+ GLES driver guard active; forcing vo=gpu to prevent"
                            + " libGLES_mali glGetQueryObjectuiv SIGSEGV");
        }
        configuredHwdec =
                selectInitialHwdecMode(
                        decoderMode, anime4kActive, hdrToneMappingActive, false, unsafeCsv, "");
        int bufferSeconds = Math.max(15, Math.min(60, prefs.getInt(Prefs.BUFFER_SECONDS, 30)));
        int maxBytes = mpvBufferBytes(Runtime.getRuntime().maxMemory(), is64Bit);
        int backBytes = Math.min(16 * 1024 * 1024, maxBytes / 4);
        remoteBufferSeconds = bufferSeconds;
        remoteMaxBufferBytes = maxBytes;
        remoteBackBufferBytes = backBytes;
        File shader = anime4kActive ? extractAnime4kShader(context) : null;
        anime4kShaderPath = shader != null && shader.isFile() ? shader.getAbsolutePath() : "";
        File doviShader = extractDolbyVisionP5Shader(context);
        doviP5ShaderPath =
                doviShader != null && doviShader.isFile() ? doviShader.getAbsolutePath() : "";
        appliedGlslShaders = "";
        doviP5ShaderActive = false;

        MPVLib.create(context);
        nativeCreated = true;
        try {
            // Start with vo=null until an Android Surface is attached; enabling gpu/gpu-next with
            // wid=0 before attachSurface() can trigger EGL/libplacebo aborts on Mali/Adreno
            // drivers.
            MPVLib.setOptionString("vo", "null");
            MPVLib.setOptionString("gpu-context", "android");
            MPVLib.setOptionString("opengl-es", "yes");
            MPVLib.setOptionString("ao", "audiotrack,opensles");
            MPVLib.setOptionString("hwdec", configuredHwdec);
            MPVLib.setOptionString("hwdec-codecs", "all");
            MPVLib.setOptionString("vd-lavc-threads", resolveLavcDecodeThreads(is64Bit));
            MPVLib.setOptionString("cache", "yes");
            MPVLib.setOptionString("cache-pause", "yes");
            MPVLib.setOptionString("cache-pause-wait", "1");
            MPVLib.setOptionString("demuxer-max-bytes", String.valueOf(maxBytes));
            MPVLib.setOptionString("demuxer-max-back-bytes", String.valueOf(backBytes));
            MPVLib.setOptionString("demuxer-readahead-secs", String.valueOf(bufferSeconds));
            MPVLib.setOptionString("network-timeout", "20");
            MPVLib.setOptionString("hls-bitrate", "max");
            MPVLib.setOptionString("deinterlace", "auto");
            MPVLib.setOptionString("framedrop", "vo");
            MPVLib.setOptionString("hr-seek", "no");
            MPVLib.setOptionString("hr-seek-framedrop", "yes");
            MPVLib.setOptionString("sub-auto", "no");
            MPVLib.setOptionString("sub-ass", "yes");
            MPVLib.setOptionString("sub-ass-override", "scale");
            MPVLib.setOptionString("sub-codepage", "utf8:gb18030");
            MPVLib.setOptionString("embeddedfonts", "yes");
            MPVLib.setOptionString("sub-font-size", "44");
            File mpvFontCfgDir = prepareMpvFontConfigDir(context);
            if (mpvFontCfgDir != null) {
                // libmpv defaults config=no, causing mp_init_paths() to wipe config-dir to "" so
                // subfont.ttf is never loaded. Enable config=yes (with load-scripts=no) BEFORE
                // config-dir so libass binds config-dir/subfont.ttf and sub-fonts-dir reliably.
                MPVLib.setOptionString("config", "yes");
                MPVLib.setOptionString("load-scripts", "no");
                MPVLib.setOptionString("config-dir", mpvFontCfgDir.getAbsolutePath());
                File mpvFontsSubDir = new File(mpvFontCfgDir, "fonts");
                if (mpvFontsSubDir.isDirectory()) {
                    MPVLib.setOptionString("sub-fonts-dir", mpvFontsSubDir.getAbsolutePath());
                }
                String subFont = lastPreparedSubFontFamily;
                if (subFont != null && !subFont.isEmpty()) {
                    MPVLib.setOptionString("sub-font", subFont);
                }
            }
            MPVLib.setOptionString("keep-open", "no");
            MPVLib.setOptionString("idle", "yes");
            MPVLib.setOptionString("ytdl", "no");
            MPVLib.setOptionString("force-window", "no");
            MPVLib.setOptionString("save-position-on-quit", "no");
            MPVLib.setOptionString("volume-max", "200");
            MPVLib.setOptionString("pause", "yes");
            aspectMode = VideoAspectPolicy.clampMode(prefs.getInt(Prefs.ASPECT, 0));
            VideoAspectPolicy.MpvProps initAspect = VideoAspectPolicy.mpvPropsForMode(aspectMode);
            MPVLib.setOptionString("keepaspect", initAspect.keepAspect);
            MPVLib.setOptionString("video-aspect-override", initAspect.videoAspectOverride);
            MPVLib.setOptionString("panscan", String.valueOf(initAspect.panscan));
            // Android gpu-context=android + opengl-es=yes renders into an sRGB EGL swapchain
            // (no EGL_EXT_gl_colorspace_bt2020_pq). Always disable target-colorspace-hint and
            // GLES compute-shader peak detection so libplacebo executes accurate Dolby Vision RPU
            // reshaping and HDR->SDR tone-mapping instead of outputting raw unmapped PQ/BT.2020.
            MPVLib.setOptionString(
                    "target-colorspace-hint", resolveTargetColorspaceHint(eglHdrPassthrough));
            MPVLib.setOptionString("hdr-compute-peak", resolveHdrComputePeak(is64Bit));
            if (hdrToneMappingActive) {
                MPVLib.setOptionString("target-prim", "bt.709");
                MPVLib.setOptionString("target-trc", "srgb");
                MPVLib.setOptionString("target-peak", "203");
                MPVLib.setOptionString("tone-mapping", "bt.2390");
                MPVLib.setOptionString("gamut-mapping-mode", "perceptual");
            }
            brightToneMappingApplied = hdrToneMappingActive;
            if (anime4kActive && !anime4kShaderPath.isEmpty()) {
                MPVLib.setOptionString("glsl-shaders", anime4kShaderPath);
                appliedGlslShaders = anime4kShaderPath;
                MPVLib.setOptionString("scale", "bilinear");
                MPVLib.setOptionString("cscale", "bilinear");
                MPVLib.setOptionString("dscale", "mitchell");
            }
            MPVLib.init();
            initialized = true;
            MPVLib.addObserver(observer);
            MPVLib.observeProperty("time-pos", MPVLib.MPV_FORMAT_DOUBLE);
            MPVLib.observeProperty("demuxer-cache-time", MPVLib.MPV_FORMAT_DOUBLE);
            MPVLib.observeProperty("duration", MPVLib.MPV_FORMAT_DOUBLE);
            MPVLib.observeProperty("pause", MPVLib.MPV_FORMAT_FLAG);
            MPVLib.observeProperty("paused-for-cache", MPVLib.MPV_FORMAT_FLAG);
            MPVLib.observeProperty("eof-reached", MPVLib.MPV_FORMAT_FLAG);
            MPVLib.observeProperty("frame-drop-count", MPVLib.MPV_FORMAT_INT64);
            MPVLib.observeProperty("decoder-frame-drop-count", MPVLib.MPV_FORMAT_INT64);
            MPVLib.observeProperty("vo-delayed-frame-count", MPVLib.MPV_FORMAT_INT64);
            MPVLib.observeProperty("estimated-vf-fps", MPVLib.MPV_FORMAT_DOUBLE);
            MPVLib.observeProperty("dwidth", MPVLib.MPV_FORMAT_INT64);
            MPVLib.observeProperty("dheight", MPVLib.MPV_FORMAT_INT64);
            MPVLib.observeProperty("video-codec", MPVLib.MPV_FORMAT_STRING);
            MPVLib.observeProperty("audio-codec-name", MPVLib.MPV_FORMAT_STRING);
            MPVLib.observeProperty("file-format", MPVLib.MPV_FORMAT_STRING);
            MPVLib.observeProperty("video-params/gamma", MPVLib.MPV_FORMAT_STRING);
            MPVLib.observeProperty("video-params/colormatrix", MPVLib.MPV_FORMAT_STRING);
            MPVLib.observeProperty("video-params/primaries", MPVLib.MPV_FORMAT_STRING);
            MPVLib.observeProperty("video-params/colorlevels", MPVLib.MPV_FORMAT_STRING);
            MPVLib.observeProperty("video-params/pixelformat", MPVLib.MPV_FORMAT_STRING);
            MPVLib.observeProperty(
                    "current-tracks/video/dolby-vision-profile", MPVLib.MPV_FORMAT_INT64);
            MPVLib.observeProperty("hwdec-current", MPVLib.MPV_FORMAT_STRING);
            // Do NOT observe "sub-text" as MPV_FORMAT_STRING: libmpv renders subtitles natively
            // on GPU, and prebuilt libplayer.so passes MPV_FORMAT_STRING property changes straight
            // to JNI NewStringUTF() without Modified-UTF-8 validation or ExceptionCheck(), so any
            // malformed UTF-8 or non-BMP subtitle cue can trigger an immediate ART SIGABRT.
        } catch (Throwable error) {
            releaseInternal();
            if (error instanceof RuntimeException) throw (RuntimeException) error;
            throw new IllegalStateException("MPV initialization failed", error);
        }
    }

    private static final String[] ANDROID_CJK_FONT_CANDIDATES = {
        "/system/fonts/NotoSansCJK-Regular.ttc",
        "/product/fonts/NotoSansCJK-Regular.ttc",
        "/system/fonts/NotoSerifCJK-Regular.ttc",
        "/system/fonts/NotoSansSC-Regular.otf",
        "/system/fonts/NotoSansHans-Regular.otf",
        "/system/fonts/DroidSansFallbackFull.ttf",
        "/system/fonts/DroidSansFallback.ttf",
        "/system/fonts/MiSansVF.ttf",
        "/system/fonts/MiSans-Regular.ttf",
        "/system/fonts/MiLanProVF.ttf",
        "/product/fonts/MiSansVF.ttf",
        "/product/fonts/MiSans-Regular.ttf",
        "/system/fonts/HarmonyOS_Sans_SC_Regular.ttf",
        "/system/fonts/HarmonyOS_Sans_SC.ttf",
        "/system/fonts/HwChinese-Regular.ttf",
        "/system/fonts/HonorsansCN-Regular.ttf",
        "/system/fonts/HonorSansCN-VF.ttf",
        "/product/fonts/HarmonyOS_Sans_SC_Regular.ttf",
        "/product/fonts/HonorSansCN-VF.ttf",
        "/system/fonts/OPPOSans-Regular.ttf",
        "/system/fonts/OPPOSans-Medium.ttf",
        "/system/fonts/OplusSans3-Regular.ttf",
        "/system/fonts/OnePlusSans3-Regular.ttf",
        "/product/fonts/OplusSans3-Regular.ttf",
        "/product/fonts/OPPOSans-Regular.ttf",
        "/system/fonts/vivoSansSCVF.ttf",
        "/system/fonts/VivoFont.ttf",
        "/product/fonts/vivoSansSCVF.ttf",
        "/system/fonts/SamsungOneChinese-Regular.ttf",
        "/system/fonts/SEC-CJK-Regular.ttc",
        "/system/fonts/FlymeSans-Regular.ttf"
    };

    private static final String[] ANDROID_FONT_SEARCH_DIRS = {
        "/system/fonts", "/product/fonts", "/system_ext/fonts"
    };

    private static volatile String lastPreparedSubFontFamily = "sans-serif";

    private static final long MIN_CJK_FONT_SCAN_BYTES = 1024L * 1024L;
    private static final java.util.regex.Pattern CJK_LOCALE_TOKEN_PATTERN =
            java.util.regex.Pattern.compile("(^|[-_.])(sc|cn|tc|hk|tw)(vf)?([-_.]|$)");

    static boolean isLikelyCjkFontFileName(String fileName) {
        if (fileName == null) return false;
        String lower = fileName.trim().toLowerCase(Locale.ROOT);
        if (!(lower.endsWith(".ttc") || lower.endsWith(".ttf") || lower.endsWith(".otf"))) {
            return false;
        }
        if (lower.contains("emoji")
                || lower.contains("symbol")
                || lower.contains("math")
                || lower.contains("braille")
                || lower.contains("clock")
                || lower.contains("number")
                || lower.contains("mono")
                || lower.contains("roboto")
                || lower.contains("carrois")
                || lower.contains("gothicsc")
                || lower.contains("smallcaps")
                || lower.equals("droidsans.ttf")
                || lower.equals("droidsans-bold.ttf")
                || lower.contains("droidserif")
                || lower.contains("color")) {
            return false;
        }
        return lower.contains("cjk")
                || lower.contains("hans")
                || lower.contains("hant")
                || lower.contains("chinese")
                || lower.contains("notosanssc")
                || lower.contains("notoserifsc")
                || lower.contains("misans")
                || lower.contains("milan")
                || lower.contains("harmonyos")
                || lower.contains("hwchinese")
                || lower.contains("honorsans")
                || lower.contains("opposans")
                || lower.contains("oplussans")
                || lower.contains("oneplussans")
                || lower.contains("vivosans")
                || lower.contains("vivofont")
                || lower.contains("flymesans")
                || lower.contains("sourcehan")
                || lower.contains("pingfang")
                || lower.contains("heiti")
                || lower.contains("songti")
                || lower.contains("fallback")
                || CJK_LOCALE_TOKEN_PATTERN.matcher(lower).find();
    }

    /**
     * Pure-JVM CJK font resolver checking pinned Android/OEM paths first, then dynamically scanning
     * {@code /system/fonts}, {@code /product/fonts}, and {@code /system_ext/fonts} without ever
     * falling back to Latin-only {@code Roboto-Regular.ttf} or Latin Small Caps fonts like {@code
     * CarroisGothicSC-Regular.ttf}.
     */
    static File findBestSystemCjkFont(File[] searchDirs, String[] explicitCandidates) {
        if (explicitCandidates != null) {
            for (String path : explicitCandidates) {
                if (path == null || path.isEmpty()) continue;
                File candidate = new File(path);
                if (candidate.isFile() && candidate.canRead() && candidate.length() > 0L) {
                    return candidate;
                }
            }
        }
        if (searchDirs == null) return null;
        File best = null;
        int bestScore = Integer.MIN_VALUE;
        for (File dir : searchDirs) {
            if (dir == null || !dir.isDirectory()) continue;
            File[] files = dir.listFiles();
            if (files == null) continue;
            for (File f : files) {
                if (f == null
                        || !f.isFile()
                        || !f.canRead()
                        || f.length() < MIN_CJK_FONT_SCAN_BYTES) {
                    continue;
                }
                String name = f.getName();
                if (!isLikelyCjkFontFileName(name)) continue;
                String lower = name.toLowerCase(Locale.ROOT);
                int score = 0;
                if (lower.contains("notosanscjk") || lower.contains("notosanssc")) score += 60;
                else if (lower.contains("cjk") || lower.contains("hans") || lower.contains("chinese"))
                    score += 45;
                else if (lower.contains("harmonyos")
                        || lower.contains("misans")
                        || lower.contains("honorsans")
                        || lower.contains("opposans")
                        || lower.contains("oplussans")
                        || lower.contains("vivosans")) score += 40;
                else if (lower.contains("fallback")) score += 25;
                if (lower.contains("regular") || lower.contains("vf")) score += 20;
                if (lower.contains("bold") || lower.contains("thin") || lower.contains("light"))
                    score -= 10;
                if (lower.contains("serif")) score -= 8;
                if (f.length() >= 1024L * 1024L) score += 15;
                if (score > bestScore
                        || (score == bestScore
                                && best != null
                                && f.length() > best.length())) {
                    best = f;
                    bestScore = score;
                }
            }
        }
        if (best != null) {
            return best;
        }
        // Final fallback: on custom OEM ROMs whose Chinese system font uses an unfamiliar name,
        // pick the largest non-emoji/non-Roboto font >= 3 MB (Latin-only fonts are < 1 MB).
        File largestCjkCandidate = null;
        for (File dir : searchDirs) {
            if (dir == null || !dir.isDirectory()) continue;
            File[] files = dir.listFiles();
            if (files == null) continue;
            for (File f : files) {
                if (f == null || !f.isFile() || !f.canRead() || f.length() < 3L * 1024L * 1024L) {
                    continue;
                }
                String lower = f.getName().toLowerCase(Locale.ROOT);
                if (!(lower.endsWith(".ttc") || lower.endsWith(".ttf") || lower.endsWith(".otf"))) {
                    continue;
                }
                if (lower.contains("emoji")
                        || lower.contains("color")
                        || lower.contains("symbol")
                        || lower.contains("roboto")) {
                    continue;
                }
                if (largestCjkCandidate == null || f.length() > largestCjkCandidate.length()) {
                    largestCjkCandidate = f;
                }
            }
        }
        return largestCjkCandidate;
    }

    static String resolveSubFontFamily(File fontFile) {
        if (fontFile == null) return "sans-serif";
        String lower = fontFile.getName().toLowerCase(Locale.ROOT);
        if (lower.contains("notosanscjk") || lower.contains("notosanshans")) {
            return "Noto Sans CJK SC";
        }
        if (lower.contains("notoserifcjk")) return "Noto Serif CJK SC";
        if (lower.contains("notosanssc")) return "Noto Sans SC";
        if (lower.contains("misans")) return "MiSans";
        if (lower.contains("milan")) return "MiLanPro";
        if (lower.contains("harmonyos")) return "HarmonyOS Sans SC";
        if (lower.contains("honorsans")) return "Honor Sans CN";
        if (lower.contains("opposans")) return "OPPOSans";
        if (lower.contains("oplussans")) return "OplusSans 3.0";
        if (lower.contains("oneplussans")) return "OnePlus Sans 3.0";
        if (lower.contains("vivosans") || lower.contains("vivofont")) return "vivo Sans";
        if (lower.contains("droidsansfallback")) return "Droid Sans Fallback";
        return "sans-serif";
    }

    /**
     * Prepares a lightweight {@code config-dir} + {@code sub-fonts-dir} backed by symlinks to the
     * device's CJK system font so {@code libmpv}/{@code libass} (compiled without fontconfig on
     * Android) always has full Chinese/Latin glyph coverage for external SRT/ASS/VTT subtitles
     * without copying 30+ MB font files or scanning all of {@code /system/fonts}.
     */
    private static File prepareMpvFontConfigDir(Context context) {
        if (context == null) return null;
        try {
            File cfgDir = new File(context.getCacheDir(), "mpv_font_cfg");
            File fontsDir = new File(cfgDir, "fonts");
            if (!fontsDir.isDirectory() && !fontsDir.mkdirs() && !fontsDir.isDirectory()) {
                return null;
            }
            File[] searchDirs = new File[ANDROID_FONT_SEARCH_DIRS.length];
            for (int i = 0; i < ANDROID_FONT_SEARCH_DIRS.length; i++) {
                searchDirs[i] = new File(ANDROID_FONT_SEARCH_DIRS[i]);
            }
            File cjkFont = findBestSystemCjkFont(searchDirs, ANDROID_CJK_FONT_CANDIDATES);
            if (cjkFont == null) return null;
            lastPreparedSubFontFamily = resolveSubFontFamily(cjkFont);
            // Prune stale font links left behind by older app versions or ROM updates.
            File[] existingFontLinks = fontsDir.listFiles();
            if (existingFontLinks != null) {
                for (File oldLink : existingFontLinks) {
                    if (oldLink != null && !cjkFont.getName().equals(oldLink.getName())) {
                        oldLink.delete();
                    }
                }
            }
            boolean subfontLinked = ensureSymlink(cjkFont, new File(cfgDir, "subfont.ttf"));
            boolean fontDirLinked = ensureSymlink(cjkFont, new File(fontsDir, cjkFont.getName()));
            return (subfontLinked || fontDirLinked) ? cfgDir : null;
        } catch (Throwable ignored) {
            return null;
        }
    }

    private static boolean ensureSymlink(File target, File link) {
        if (target == null || link == null) return false;
        try {
            String targetPath = target.getAbsolutePath();
            String linkPath = link.getAbsolutePath();
            try {
                if (targetPath.equals(android.system.Os.readlink(linkPath)) && link.isFile()) {
                    return true;
                }
            } catch (Throwable ignored) {
            }
            // Unconditionally unlink before creating symlink so dangling symlinks (for which
            // File.exists() returns false on POSIX) never trigger permanent EEXIST failures.
            // noinspection ResultOfMethodCallIgnored
            link.delete();
            android.system.Os.symlink(targetPath, linkPath);
            return true;
        } catch (Throwable ignored) {
            return false;
        }
    }

    private static File extractAnime4kShader(Context context) {
        return extractShaderAsset(context, ANIME4K_ASSET, "Anime4K_Upscale_CNN_x2_S.glsl", 1024L);
    }

    private static File extractDolbyVisionP5Shader(Context context) {
        return extractShaderAsset(context, DOVI_P5_SHADER_ASSET, DOVI_P5_SHADER_CACHE_NAME, 256L);
    }

    private static File extractShaderAsset(
            Context context, String assetPath, String cacheFileName, long minBytes) {
        File dir = new File(context.getCacheDir(), "shaders");
        if (!dir.exists() && !dir.mkdirs()) return null;
        File out = new File(dir, cacheFileName);
        if (out.isFile() && out.length() >= minBytes) return out;
        try (InputStream in = context.getAssets().open(assetPath);
                FileOutputStream fos = new FileOutputStream(out)) {
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) >= 0) {
                if (n > 0) fos.write(buf, 0, n);
            }
            return out;
        } catch (Exception error) {
            AppLog.w("MpvPlayer", "failed to extract shader asset " + assetPath, error);
            return null;
        }
    }

    private void refreshOutput() {
        if (released || !initialized || !prepared) return;
        // These fields are filled by observeProperty. Synchronous JNI reads during reconfig
        // can wait on the decoder/render thread and stall gestures and animation.
        evaluateDolbyVisionDecodePipeline();
        int w = width, h = height;
        if (sizeListener == null
                || w <= 0
                || h <= 0
                || (w == deliveredWidth && h == deliveredHeight)) return;
        deliveredWidth = w;
        deliveredHeight = h;
        sizeListener.onVideoSizeChanged(this, w, h);
    }

    private void handleFileLoaded() {
        if (released || !initialized) return;
        prepared = true;
        if (prepareStarted > 0 && firstFrameMs < 0) {
            firstFrameMs = SystemClock.elapsedRealtime() - prepareStarted;
        }
        boolean switchedSdr = false;
        if (!sdrTrackCheckedOnLoad) {
            sdrTrackCheckedOnLoad = true;
            switchedSdr = maybePreferSdrSiblingVideoTrackOnLoad();
        }
        refreshOutput();
        if (pendingDoviKeyframeResync) {
            pendingDoviKeyframeResync = false;
            if (!switchedSdr) {
                try {
                    MPVLib.command(new String[] {"seek", "0", "absolute+keyframes"});
                } catch (Throwable ignored) {
                }
            }
        }
        try {
            if (lastSurfaceWidth > 0 && lastSurfaceHeight > 0) {
                MPVLib.setPropertyString(
                        "android-surface-size", lastSurfaceWidth + "x" + lastSurfaceHeight);
            }
            applyMpvAspectLocked(aspectMode);
            if (Math.abs(speed - 1.0f) > 0.01f) {
                MPVLib.setPropertyDouble("speed", (double) speed);
            }
            MPVLib.setPropertyString("loop-file", repeatOne ? "inf" : "no");
            JSONObject extra = options.optJSONObject("extra");
            String extraAudio = extra == null ? "" : extra.optString("audio");
            if (Cms.isHttp(extraAudio)) {
                MPVLib.command(new String[] {"audio-add", extraAudio, "select"});
            }
            JSONArray subtitles = options.optJSONArray("subtitles");
            if (subtitles != null) {
                int preferredSubIdx = -1;
                int firstValidSubIdx = -1;
                for (int i = 0; i < subtitles.length(); i++) {
                    JSONObject sub = subtitles.optJSONObject(i);
                    if (sub == null || sub.optString("url", "").trim().isEmpty()) continue;
                    if (firstValidSubIdx < 0) firstValidSubIdx = i;
                    String sid = sub.optString("id", "").trim();
                    if (sid.startsWith("marco_ext_sub_") || sid.startsWith("marco_ai_sub_")) {
                        preferredSubIdx = i;
                    }
                }
                if (preferredSubIdx < 0) preferredSubIdx = firstValidSubIdx;
                for (int i = 0; i < subtitles.length(); i++) {
                    JSONObject sub = subtitles.optJSONObject(i);
                    if (sub == null) continue;
                    String subUrl = sub.optString("url", "").trim();
                    if (!subUrl.isEmpty()) {
                        try {
                            String mpvSubTarget = resolveMpvLoadTarget(subUrl);
                            String flag = i == preferredSubIdx ? "select" : "auto";
                            String subName = sub.optString("name", "").trim();
                            if (subName.isEmpty()) {
                                MPVLib.command(new String[] {"sub-add", mpvSubTarget, flag});
                            } else {
                                MPVLib.command(
                                        new String[] {"sub-add", mpvSubTarget, flag, subName});
                            }
                        } catch (Throwable subErr) {
                            AppLog.w("MpvPlayer", "sub-add failed for " + subUrl, subErr);
                        }
                    }
                }
            }
            if (wantPlay) {
                MPVLib.setPropertyBoolean("pause", Boolean.FALSE);
                scheduleFreezeWatchdog();
            }
        } catch (Exception error) {
            AppLog.w("MpvPlayer", "post-load setup failed", error);
        }
        if (preparedListener != null) {
            preparedListener.onPrepared(MpvPlayer.this);
        }
        if (audioTracksChangedListener != null) {
            audioTracksChangedListener.onAudioTracksChanged();
        }
        if (textTracksChangedListener != null) {
            textTracksChangedListener.onTextTracksChanged();
        }
    }

    private void handleEndFile() {
        if (released) return;
        loadfileDispatched = false;
        pausedForCache = false;
        notifyBufferingChanged(false);
        pendingDoviKeyframeResync = false;
        pendingSeek.set(null);
        autoSwitchedToSdrSibling = false;
        main.removeCallbacks(freezeWatchdogTick);
        freezeWatchdog.resetStallWindow();
        if (prepared) {
            if (eofReached) {
                if (completionListener != null) {
                    completionListener.onCompletion(MpvPlayer.this);
                }
            } else if (errorListener != null) {
                lastError = "MPV_STREAM_INTERRUPTED";
                errorListener.onError(MpvPlayer.this, -1, 0);
            }
            return;
        }
        if ("mediacodec".equalsIgnoreCase(hwdecCurrent) && !videoCodec.isEmpty()) {
            String updated =
                    addUnsafeCodec(prefs.getString(Prefs.MPV_UNSAFE_DIRECT_CODECS, ""), videoCodec);
            prefs.edit().putString(Prefs.MPV_UNSAFE_DIRECT_CODECS, updated).apply();
        }
        lastError = "MPV_LOAD_FAILED";
        if (errorListener != null) {
            errorListener.onError(MpvPlayer.this, -1, 0);
        }
    }

    @Override
    public void setAudioAttributes(AudioAttributes attributes) {
        // Audio routing and focus are handled through AudioManager in start()/release().
    }

    @Override
    public void bindSubtitles(final SubtitleOverlayView view, final SubtitleListener textCallback) {
        // libmpv renders styled ASS/SRT/PGS subtitles natively on its GPU output.
        if (view != null) {
            view.setLiveOverrideText(null);
            view.setCues(Collections.emptyList());
        }
        setSubtitleListener(textCallback);
    }

    @Override
    public void setDataSource(Context unused, Uri uri, Map<String, String> requestHeaders) {
        onMain(
                () -> {
                    checkState();
                    mediaUri = uri;
                    headers = Collections.unmodifiableMap(new LinkedHashMap<>(requestHeaders));
                    return null;
                });
    }

    private boolean hasValidAttachedSurface() {
        return surfaceAttached && attachedSurface != null && attachedSurface.isValid();
    }

    /**
     * Safely switches or recycles libmpv's Android EGL video output by disconnecting the old VO
     * and detaching the {@code ANativeWindow} before re-attaching, preventing {@code
     * native_window_api_connect (-22 EINVAL)} / {@code EGL_BAD_SURFACE} native aborts on
     * Mali/Adreno drivers.
     */
    private boolean rebindAttachedSurfaceVo(String targetVo, int w, int h) {
        if (released || !initialized || !hasValidAttachedSurface()) {
            return false;
        }
        Surface targetSurface = attachedSurface;
        try {
            MPVLib.setPropertyString("vo", "null");
            MPVLib.detachSurface();
            surfaceAttached = false;
            nativeSurfaceGlobalRefHeld = false;
            if (released || !initialized || targetSurface == null || !targetSurface.isValid()) {
                attachedSurface = null;
                return false;
            }
            MPVLib.attachSurface(targetSurface);
            nativeSurfaceGlobalRefHeld = true;
            attachedSurface = targetSurface;
            surfaceAttached = true;
            if (w > 0 && h > 0) {
                MPVLib.setPropertyString("android-surface-size", w + "x" + h);
            }
            MPVLib.setPropertyString("vo", targetVo);
            applyMpvAspectLocked(aspectMode);
            return true;
        } catch (Throwable error) {
            AppLog.w("MpvPlayer", "rebindAttachedSurfaceVo failed vo=" + targetVo, error);
            return false;
        }
    }

    @Override
    public void setSurface(Surface surface) {
        onMain(
                () -> {
                    if (released || !initialized) return null;
                    if (surface != null && surface.isValid()) {
                        if (surfaceAttached && attachedSurface == surface) {
                            return null;
                        }
                        surfaceFrameCount.set(0L);
                        freezeWatchdog.resetStallWindow();
                        if (surfaceAttached || nativeSurfaceGlobalRefHeld) {
                            try {
                                MPVLib.setPropertyString("vo", "null");
                            } catch (Throwable ignored) {
                            }
                            try {
                                MPVLib.detachSurface();
                            } catch (Throwable ignored) {
                            }
                            surfaceAttached = false;
                            nativeSurfaceGlobalRefHeld = false;
                            attachedSurface = null;
                        }
                        if (!surface.isValid()) return null;
                        try {
                            MPVLib.attachSurface(surface);
                            nativeSurfaceGlobalRefHeld = true;
                            attachedSurface = surface;
                            surfaceAttached = true;
                            if (lastSurfaceWidth > 0 && lastSurfaceHeight > 0) {
                                MPVLib.setPropertyString(
                                        "android-surface-size",
                                        lastSurfaceWidth + "x" + lastSurfaceHeight);
                            }
                            if (surface.isValid()) {
                                MPVLib.setPropertyString("vo", configuredVo);
                            }
                        } catch (Throwable error) {
                            AppLog.w("MpvPlayer", "setSurface attach failed", error);
                            if (nativeSurfaceGlobalRefHeld) {
                                try {
                                    MPVLib.setPropertyString("vo", "null");
                                } catch (Throwable ignored) {
                                }
                                try {
                                    MPVLib.detachSurface();
                                } catch (Throwable ignored) {
                                }
                                nativeSurfaceGlobalRefHeld = false;
                            }
                            surfaceAttached = false;
                            attachedSurface = null;
                        }
                    } else if (surfaceAttached || nativeSurfaceGlobalRefHeld) {
                        freezeWatchdog.resetStallWindow();
                        try {
                            MPVLib.setPropertyString("vo", "null");
                        } catch (Throwable ignored) {
                        }
                        try {
                            MPVLib.detachSurface();
                        } catch (Throwable ignored) {
                        }
                        surfaceAttached = false;
                        nativeSurfaceGlobalRefHeld = false;
                        attachedSurface = null;
                    }
                    return null;
                });
    }

    void armSurfaceReattachOnResize() {
        onMain(
                () -> {
                    surfaceReattachWindowUntilMs = android.os.SystemClock.uptimeMillis() + 2500L;
                    return null;
                });
    }

    @Override
    public void setSurfaceSize(int width, int height) {
        if (width <= 0 || height <= 0) return;
        onMain(
                () -> {
                    int prevW = lastSurfaceWidth;
                    int prevH = lastSurfaceHeight;
                    boolean same = prevW == width && prevH == height;
                    boolean inReattachWindow =
                            surfaceReattachWindowUntilMs > 0L
                                    && android.os.SystemClock.uptimeMillis()
                                            <= surfaceReattachWindowUntilMs;
                    if (same && !inReattachWindow) {
                        return null;
                    }
                    lastSurfaceWidth = width;
                    lastSurfaceHeight = height;
                    if (!released && initialized) {
                        if (inReattachWindow && hasValidAttachedSurface()) {
                            // Consume the handoff reattach token once so ordinary rotation /
                            // resize events never tear down EGL/MediaCodec mid-playback.
                            surfaceReattachWindowUntilMs = 0L;
                            rebindAttachedSurfaceVo(configuredVo, width, height);
                        } else {
                            try {
                                MPVLib.setPropertyString(
                                        "android-surface-size", width + "x" + height);
                                applyMpvAspectLocked(aspectMode);
                            } catch (Throwable ignored) {
                            }
                        }
                    }
                    return null;
                });
    }

    @Override
    public void setAspectMode(int mode) {
        final int clamped = VideoAspectPolicy.clampMode(mode);
        onMain(
                () -> {
                    aspectMode = clamped;
                    applyMpvAspectLocked(clamped);
                    return null;
                });
    }

    private void applyMpvAspectLocked(int mode) {
        if (released || !initialized) return;
        try {
            VideoAspectPolicy.MpvProps props = VideoAspectPolicy.mpvPropsForMode(mode);
            MPVLib.setPropertyString("keepaspect", props.keepAspect);
            MPVLib.setPropertyString("video-aspect-override", props.videoAspectOverride);
            MPVLib.setPropertyDouble("panscan", props.panscan);
        } catch (Throwable error) {
            AppLog.w("MpvPlayer", "applyMpvAspectLocked failed mode=" + mode, error);
        }
    }

    @Override
    public void setOnPreparedListener(OnPreparedListener listener) {
        onMain(
                () -> {
                    preparedListener = listener;
                    return null;
                });
    }

    @Override
    public void setOnCompletionListener(OnCompletionListener listener) {
        onMain(
                () -> {
                    completionListener = listener;
                    return null;
                });
    }

    @Override
    public void setOnVideoSizeChangedListener(OnVideoSizeChangedListener listener) {
        onMain(
                () -> {
                    deliveredWidth = deliveredHeight = 0;
                    sizeListener = listener;
                    if (listener != null && prepared) outputRefresh.request();
                    return null;
                });
    }

    @Override
    public void setOnErrorListener(OnErrorListener listener) {
        onMain(
                () -> {
                    errorListener = listener;
                    return null;
                });
    }

    @Override
    public void setOnHdrChangedListener(OnHdrChangedListener listener) {
        onMain(
                () -> {
                    hdrChangedListener = listener;
                    if (listener != null && isHdrVideo()) {
                        listener.onHdrChanged(true);
                    }
                    return null;
                });
    }

    @Override
    public void setOnTextTracksChangedListener(OnTextTracksChangedListener listener) {
        onMain(
                () -> {
                    textTracksChangedListener = listener;
                    return null;
                });
    }

    @Override
    public void setOnAudioTracksChangedListener(OnAudioTracksChangedListener listener) {
        onMain(
                () -> {
                    audioTracksChangedListener = listener;
                    return null;
                });
    }

    private void notifyHdrChanged(boolean hdrFlag) {
        final OnHdrChangedListener listener = hdrChangedListener;
        if (listener != null) {
            main.post(
                    () -> {
                        if (!released && listener == hdrChangedListener && hdrFlag == isHdrVideo())
                            listener.onHdrChanged(hdrFlag);
                    });
        }
    }

    private final Set<Integer> autoSkippedHdrTrackIds = new LinkedHashSet<>();

    private static final java.util.regex.Pattern RFC6381_CICP_HDR_CODEC =
            java.util.regex.Pattern.compile(
                    "(?i).*(?:av01\\.[0-9a-z]+\\.[0-9a-z]+\\.10\\.[01]\\.[0-9]+\\.09\\.(?:16|18)\\.|vp09\\.02\\.[0-9]+\\.10\\.[0-9]+\\.09\\.(?:16|18)\\.).*");

    static boolean looksExplicitHdrTrackDescriptor(String title, String codec) {
        String merged =
                ((title == null ? "" : title) + " " + (codec == null ? "" : codec))
                        .toLowerCase(Locale.ROOT);
        if (merged.contains("dovi")
                || merged.contains("dolby")
                || merged.contains("杜比")
                || merged.contains("dvhe")
                || merged.contains("dvh1")
                || merged.contains("dav1.")
                || merged.contains("dva1.")
                || merged.contains("dvav.")
                || merged.contains("hdr")
                || merged.contains("真彩")
                || merged.contains("pq")
                || merged.contains("hlg")
                || merged.contains("bt2020")
                || merged.contains("hev1.2.")
                || merged.contains("hvc1.2.")
                || merged.contains("hev1.02.")
                || merged.contains("hvc1.02.")
                || merged.contains("hev1.5.")
                || merged.contains("hvc1.5.")
                || merged.contains("hev1.05.")
                || merged.contains("hvc1.05.")
                || merged.contains("hev1.8.")
                || merged.contains("hvc1.8.")
                || merged.contains("hev1.08.")
                || merged.contains("hvc1.08.")) {
            return true;
        }
        return RFC6381_CICP_HDR_CODEC.matcher(merged).matches();
    }

    static boolean isExplicitHdrTrackObject(JSONObject t) {
        if (t == null) return false;
        if (t.optInt("dolby-vision-profile", 0) > 0) return true;
        return looksExplicitHdrTrackDescriptor(
                t.optString("title", ""), t.optString("codec", ""));
    }

    static boolean isExplicitDolbyVisionTrackObject(JSONObject t) {
        if (t == null) return false;
        if (t.optInt("dolby-vision-profile", 0) > 0) return true;
        String merged =
                (t.optString("title", "") + " " + t.optString("codec", ""))
                        .toLowerCase(Locale.ROOT);
        return merged.contains("dovi")
                || merged.contains("dolby")
                || merged.contains("杜比")
                || merged.contains("dvhe")
                || merged.contains("dvh1")
                || merged.contains("dav1.")
                || merged.contains("dva1.")
                || merged.contains("dvav.")
                || merged.contains("hev1.5.")
                || merged.contains("hvc1.5.")
                || merged.contains("hev1.05.")
                || merged.contains("hvc1.05.")
                || merged.contains("hev1.8.")
                || merged.contains("hvc1.8.")
                || merged.contains("hev1.08.")
                || merged.contains("hvc1.08.");
    }

    static boolean is10BitCodecProfileTrack(JSONObject t) {
        if (t == null) return false;
        String profile = t.optString("codec-profile", "").trim().toLowerCase(Locale.ROOT);
        if (profile.isEmpty()) return false;
        String codec = t.optString("codec", "").trim().toLowerCase(Locale.ROOT);
        if (profile.contains("main 10")
                || profile.contains("high 10")
                || profile.contains("10-bit")
                || profile.contains("10bit")) {
            return true;
        }
        return "vp9".equals(codec) && (profile.equals("profile 2") || profile.equals("profile 3"));
    }

    static boolean isStillImageTrackCodec(String codec) {
        if (codec == null || codec.trim().isEmpty()) return false;
        String c = codec.trim().toLowerCase(Locale.ROOT);
        return c.equals("mjpeg")
                || c.equals("png")
                || c.equals("apng")
                || c.equals("webp")
                || c.equals("bmp")
                || c.equals("gif")
                || c.equals("tiff")
                || c.equals("jpeg")
                || c.equals("jpg")
                || c.equals("jpeg2000")
                || c.equals("jpegls");
    }

    static boolean isAdaptiveMultiTrackFormat(String observedFileFormat, String declaredMime, String uriText) {
        String ff = observedFileFormat == null ? "" : observedFileFormat.trim().toLowerCase(Locale.ROOT);
        if (ff.contains("dash") || ff.contains("hls")) return true;
        String mime = declaredMime == null ? "" : declaredMime.trim().toLowerCase(Locale.ROOT);
        if (mime.contains("dash") || mime.contains("mpegurl")) return true;
        if (!ff.isEmpty()) return false;
        String u = uriText == null ? "" : uriText.trim().toLowerCase(Locale.ROOT);
        int q = u.indexOf('?');
        String pathOnly = q >= 0 ? u.substring(0, q) : u;
        return pathOnly.endsWith(".mpd") || pathOnly.endsWith(".m3u8");
    }

    /**
     * On an 8-bit SDR Android {@code TextureView} ({@code outputsHdrSurface() == false}), when a
     * multi-Representation DASH manifest (such as Bilibili {@code fnval=4048} offering {@code
     * qn=126} DV / {@code qn=125} HDR alongside native {@code qn=120} 4K SDR / {@code qn=116}
     * 1080P60 SDR) auto-selects an HDR/BT.2020 video track, chooses the highest-quality non-HDR
     * sibling track (&gt;= 1080p when current track is &gt;= 1080p) so native studio-graded BT.709
     * SDR colors play directly without HDR-&gt;SDR compression loss. Returns {@code -1} when no
     * suitable SDR sibling exists (single-track files or HDR-only streams).
     */
    static int choosePreferredSdrVideoTrackId(
            List<JSONObject> videoTracks,
            boolean activeStreamIsHdrOrBt2020,
            Set<Integer> alreadySkippedIds) {
        if (videoTracks == null || videoTracks.size() < 2) return -1;
        int selectedId = -1;
        int selectedH = 0;
        boolean selectedMarkedHdr = false;
        boolean selected10BitProfile = false;
        for (JSONObject t : videoTracks) {
            if (t == null || !t.optBoolean("selected", false)) continue;
            selectedId = t.optInt("id", -1);
            selectedH = t.optInt("demux-h", 0);
            selectedMarkedHdr = isExplicitHdrTrackObject(t);
            selected10BitProfile = is10BitCodecProfileTrack(t);
            break;
        }
        if (selectedId <= 0) {
            return -1;
        }
        int minAcceptableHeight = selectedH >= 1080 ? 1080 : Math.max(0, selectedH);
        boolean hasAcceptable8BitSdrSibling = false;
        for (JSONObject t : videoTracks) {
            if (t == null) continue;
            int id = t.optInt("id", -1);
            if (id <= 0 || id == selectedId) continue;
            if (alreadySkippedIds != null && alreadySkippedIds.contains(id)) continue;
            if (t.optBoolean("image", false) || t.optBoolean("albumart", false)) continue;
            String candCodec = t.optString("codec", "");
            if (isStillImageTrackCodec(candCodec)) continue;
            if (isExplicitHdrTrackObject(t) || is10BitCodecProfileTrack(t)) continue;
            int h = Math.max(0, t.optInt("demux-h", 0));
            if (minAcceptableHeight > 0 && h > 0 && h < minAcceptableHeight) continue;
            hasAcceptable8BitSdrSibling = true;
            break;
        }
        if (!activeStreamIsHdrOrBt2020
                && !selectedMarkedHdr
                && !(selected10BitProfile && hasAcceptable8BitSdrSibling)) {
            return -1;
        }
        int bestId = -1;
        long bestScore = -1L;
        for (JSONObject t : videoTracks) {
            if (t == null) continue;
            int id = t.optInt("id", -1);
            if (id <= 0 || id == selectedId) continue;
            if (alreadySkippedIds != null && alreadySkippedIds.contains(id)) continue;
            if (t.optBoolean("image", false) || t.optBoolean("albumart", false)) continue;
            String candCodec = t.optString("codec", "");
            if (isStillImageTrackCodec(candCodec)) continue;
            if (isExplicitHdrTrackObject(t)) {
                continue;
            }
            if (hasAcceptable8BitSdrSibling && is10BitCodecProfileTrack(t)) {
                continue;
            }
            int w = Math.max(0, t.optInt("demux-w", 0));
            int h = Math.max(0, t.optInt("demux-h", 0));
            if (minAcceptableHeight > 0 && h > 0 && h < minAcceptableHeight) {
                continue;
            }
            int fps = Math.max(0, (int) Math.round(t.optDouble("demux-fps", 0.0)));
            int br = Math.max(0, t.optInt("demux-bitrate", t.optInt("hls-bitrate", 0)));
            long score =
                    ((long) h * 1_000_000_000L)
                            + ((long) w * 100_000L)
                            + (fps * 1_000L)
                            + (br / 1000);
            if (score > bestScore) {
                bestScore = score;
                bestId = id;
            }
        }
        return bestId;
    }

    private boolean isWideGamutBt2020() {
        String prim = videoPrimaries == null ? "" : videoPrimaries.trim().toLowerCase(Locale.ROOT);
        String cm =
                videoColorMatrix == null ? "" : videoColorMatrix.trim().toLowerCase(Locale.ROOT);
        return prim.contains("bt.2020") || cm.contains("bt.2020");
    }

    private void applyBrightSdrToneMappingProperties() {
        if (brightToneMappingApplied) return;
        brightToneMappingApplied = true;
        try {
            MPVLib.setPropertyString("target-colorspace-hint", "no");
            MPVLib.setPropertyString("hdr-compute-peak", "no");
            MPVLib.setPropertyString("target-prim", "bt.709");
            MPVLib.setPropertyString("target-trc", "srgb");
            MPVLib.setPropertyString("target-peak", "203");
            MPVLib.setPropertyString("tone-mapping", "bt.2390");
            MPVLib.setPropertyString("gamut-mapping-mode", "perceptual");
        } catch (Throwable ignored) {
        }
    }

    private boolean isAdaptiveMultiTrackManifest() {
        String declaredMime = options != null ? MediaOptions.mime(options) : "";
        String uriStr = mediaUri != null ? mediaUri.toString() : "";
        return isAdaptiveMultiTrackFormat(fileFormat, declaredMime, uriStr);
    }

    /**
     * Evaluates adaptive DASH/HLS multi-track manifests ONCE at {@code MPV_EVENT_FILE_LOADED}
     * (while paused at {@code t = 0} on normal {@code main.post}, never inside {@code
     * VIDEO_RECONFIG} / {@code postAtFrontOfQueue}) to switch from an auto-selected HDR/DV track to
     * a native &gt;=1080p SDR sibling track and flush cleanly to the {@code t = 0} IDR keyframe.
     */
    static boolean shouldForceDoviSoftware(JSONObject mediaOptions, boolean sdrSiblingSelected) {
        return !sdrSiblingSelected
                && mediaOptions != null
                && mediaOptions.optBoolean(PlaybackController.MEDIA_KEY_FORCE_MPV_SOFTWARE_DOVI);
    }

    private boolean isEffectiveForcedDoviSw() {
        return shouldForceDoviSoftware(options, autoSwitchedToSdrSibling);
    }

    private void resetToneMappingPropertiesIfDisabled() {
        if (hdrToneMappingActive || !brightToneMappingApplied) return;
        brightToneMappingApplied = false;
        try {
            MPVLib.setPropertyString("target-prim", "auto");
            MPVLib.setPropertyString("target-trc", "auto");
            MPVLib.setPropertyString("target-peak", "auto");
            MPVLib.setPropertyString("tone-mapping", "auto");
            MPVLib.setPropertyString("gamut-mapping-mode", "auto");
        } catch (Throwable ignored) {
        }
    }

    private void restoreDefaultPipelineAfterDoviExit() {
        if (isEffectiveForcedDoviSw()) return;
        resetToneMappingPropertiesIfDisabled();
        if (!doviSwSwitched
                && !"no".equalsIgnoreCase(configuredHwdec)
                && !"mediacodec-copy".equalsIgnoreCase(configuredHwdec)
                && !"gpu-next".equalsIgnoreCase(configuredVo)) {
            return;
        }
        doviSwSwitched = false;
        int decoderMode = prefs.getInt(Prefs.DECODER_MODE, 0);
        String unsafeCsv = prefs.getString(Prefs.MPV_UNSAFE_DIRECT_CODECS, "");
        String sdrHwdec =
                selectInitialHwdecMode(
                        decoderMode,
                        anime4kActive,
                        hdrToneMappingActive,
                        false,
                        unsafeCsv,
                        "");
        if (!sdrHwdec.equalsIgnoreCase(configuredHwdec)) {
            configuredHwdec = sdrHwdec;
            MPVLib.setPropertyString("hwdec", configuredHwdec);
        }
        String sdrVo =
                voFallbackForcedToGpu
                        ? "gpu"
                        : selectInitialVo(hdrToneMappingActive, anime4kActive, false);
        if (!sdrVo.equalsIgnoreCase(configuredVo)) {
            configuredVo = sdrVo;
            if (hasValidAttachedSurface()) {
                rebindAttachedSurfaceVo(configuredVo, lastSurfaceWidth, lastSurfaceHeight);
            }
        }
        syncDolbyVisionFallbackShader();
    }

    private boolean maybePreferSdrSiblingVideoTrackOnLoad() {
        if (released
                || !initialized
                || manualVideoTrackIndex >= 0
                || outputsHdrSurface()
                || !isAdaptiveMultiTrackManifest()) {
            return false;
        }
        List<JSONObject> vTracks = mpvTracks(C.TRACK_TYPE_VIDEO);
        if (vTracks.size() < 2) return false;
        int currentId = -1;
        for (JSONObject t : vTracks) {
            if (t != null && t.optBoolean("selected", false)) {
                currentId = t.optInt("id", -1);
                break;
            }
        }
        boolean activeHdrOrWide = isHdrVideo() || isWideGamutBt2020();
        int preferredSdrId =
                choosePreferredSdrVideoTrackId(
                        vTracks, activeHdrOrWide, autoSkippedHdrTrackIds);
        if (preferredSdrId <= 0 || preferredSdrId == currentId) {
            return false;
        }
        if (currentId > 0) {
            autoSkippedHdrTrackIds.add(currentId);
        }
        try {
            boolean wasHdr = isHdrVideo();
            autoSwitchedToSdrSibling = true;
            pendingDoviKeyframeResync = false;
            videoGamma = "";
            videoPrimaries = "";
            videoColorMatrix = "";
            videoColorLevels = "";
            videoPixelFormat = "";
            dolbyVisionProfile = -1;
            restoreDefaultPipelineAfterDoviExit();
            MPVLib.setPropertyInt("vid", preferredSdrId);
            MPVLib.command(new String[] {"seek", "0", "absolute+keyframes"});
            if (wasHdr) {
                notifyHdrChanged(false);
            }
            AppLog.i(
                    "MpvPlayer",
                    "Adaptive manifest on SDR surface: switched from HDR/BT.2020 vid="
                            + currentId
                            + " to native SDR sibling vid="
                            + preferredSdrId);
            return true;
        } catch (Throwable ignored) {
            return false;
        }
    }

    private void evaluateDolbyVisionDecodePipeline() {
        if (released || !initialized) return;
        // Strictly inspect cached observeProperty volatile fields ONLY — never issue synchronous
        // MPVLib.getProperty* / mpvTracks() JNI reads here (prevents main <-> mpv_core deadlock
        // during VIDEO_RECONFIG and avoids starving UI touch events on postAtFrontOfQueue).
        if (!prepared
                && !sdrTrackCheckedOnLoad
                && !outputsHdrSurface()
                && isAdaptiveMultiTrackManifest()) {
            // Defer DV software/gpu-next promotion on adaptive DASH/HLS manifests until
            // handleFileLoaded() runs maybePreferSdrSiblingVideoTrackOnLoad(), avoiding a
            // gpu -> gpu-next -> gpu bounce or locking a switched 4K SDR sibling onto hwdec=no.
            return;
        }
        boolean forcedDoviSw = isEffectiveForcedDoviSw();
        String activeHw =
                (hwdecCurrent != null && !hwdecCurrent.isEmpty()) ? hwdecCurrent : configuredHwdec;
        if (requiresSoftwareDecodeForDolbyVision(
                dolbyVisionProfile,
                videoColorMatrix,
                videoPrimaries,
                videoGamma,
                videoColorLevels,
                videoPixelFormat,
                activeHw,
                forcedDoviSw)) {
            ensureDolbyVisionPipeline();
        } else if (hdrToneMappingActive && isHdrVideo()) {
            applyBrightSdrToneMappingProperties();
            boolean needHwdecCopy =
                    !"no".equalsIgnoreCase(configuredHwdec)
                            && !"mediacodec-copy".equalsIgnoreCase(configuredHwdec);
            boolean needGpuNext =
                    !voFallbackForcedToGpu && !"gpu-next".equalsIgnoreCase(configuredVo);
            if (needHwdecCopy || needGpuNext) {
                // Always promote HDR10/HLG streams off opaque zero-copy hwdec=mediacodec onto
                // hwdec=mediacodec-copy (+ vo=gpu-next where safe) so mpv performs single-pass
                // BT.2390 tone-mapping on raw YUV planes instead of letting Adreno/Mali
                // samplerExternalOES double-map PQ/BT.2020 textures into crushed dark output.
                boolean mayBeOpaqueMediaCodec =
                        "mediacodec".equalsIgnoreCase(hwdecCurrent)
                                || (hwdecCurrent.isEmpty() && (prepared || loadfileDispatched));
                boolean hwdecChanged = false;
                if (needHwdecCopy) {
                    configuredHwdec = "mediacodec-copy";
                    hwdecChanged = true;
                    try {
                        MPVLib.setPropertyString("hwdec", "mediacodec-copy");
                    } catch (Throwable ignored) {
                    }
                }
                if (needGpuNext) {
                    configuredVo = "gpu-next";
                    if (hasValidAttachedSurface()) {
                        rebindAttachedSurfaceVo("gpu-next", lastSurfaceWidth, lastSurfaceHeight);
                    }
                }
                if (hwdecChanged && mayBeOpaqueMediaCodec) {
                    if (prepared) {
                        pendingDoviKeyframeResync = false;
                        PendingSeek ps = pendingSeek.get();
                        long nowMs = SystemClock.elapsedRealtime();
                        double pTarget = ps != null ? ps.targetSec : -1.0;
                        long pIssued = ps != null ? ps.issuedAtMs : 0L;
                        boolean usePending = isFreshPendingSeek(pTarget, pIssued, nowMs);
                        double resyncSec =
                                resolveResyncTargetSec(positionSec, pTarget, pIssued, nowMs);
                        String seekMode = usePending ? "absolute" : "absolute+keyframes";
                        try {
                            MPVLib.command(
                                    new String[] {
                                        "seek",
                                        String.format(Locale.ROOT, "%.3f", resyncSec),
                                        seekMode
                                    });
                        } catch (Throwable ignored) {
                        }
                    } else if (loadfileDispatched) {
                        pendingDoviKeyframeResync = true;
                    }
                }
            }
        }
        syncDolbyVisionFallbackShader();
    }

    private void scheduleFreezeWatchdog() {
        main.removeCallbacks(freezeWatchdogTick);
        if (!released && initialized && prepared && !paused) {
            main.postDelayed(freezeWatchdogTick, 2000L);
        }
    }

    @Override
    public boolean isBuffering() {
        return pausedForCache;
    }

    String currentHwdecForFreezeRetry() {
        if (hwdecCurrent != null && !hwdecCurrent.trim().isEmpty()) {
            return hwdecCurrent.trim();
        }
        return configuredHwdec != null ? configuredHwdec : "mediacodec,mediacodec-copy";
    }

    @Override
    public void onSurfaceFramePresented() {
        surfaceFrameCount.incrementAndGet();
    }

    @Override
    public void onSurfaceVisibilityChanged(boolean visible) {
        surfaceVisible = visible;
        if (Looper.myLooper() == Looper.getMainLooper()) {
            freezeWatchdog.resetStallWindow();
        } else {
            main.post(freezeWatchdog::resetStallWindow);
        }
    }

    private void resyncVideoPipelineAfterVoRecovery() {
        if (released || !initialized || !prepared || positionSec < 0.0) return;
        if (durationSec <= 0.0 || (options != null && options.optBoolean("live", false))) return;
        try {
            MPVLib.command(
                    new String[] {
                        "seek",
                        String.format(Locale.ROOT, "%.3f", Math.max(0.0, positionSec)),
                        "absolute+keyframes"
                    });
        } catch (Throwable ignored) {
        }
    }

    private boolean evaluateVideoFreezeWatchdog() {
        if (released || !initialized || !prepared) return false;
        boolean forcedDoviSw =
                isEffectiveForcedDoviSw() || doviSwSwitched || dolbyVisionProfile > 0;
        long presented = surfaceFrameCount.get();
        long totalDrops = Math.max(0L, displayDrops) + Math.max(0L, decoderDrops);
        boolean hasVideoTrack = width > 0 && height > 0 && !isStillImageTrackCodec(videoCodec);
        int action =
                freezeWatchdog.evaluate(
                        SystemClock.elapsedRealtime(),
                        !paused,
                        hasValidAttachedSurface() && surfaceVisible,
                        eofReached,
                        positionSec,
                        estimatedVfFps,
                        estimatedVfFpsKnown,
                        voDelayedFrames,
                        "gpu-next".equalsIgnoreCase(configuredVo),
                        forcedDoviSw,
                        presented > 0L,
                        presented,
                        totalDrops,
                        pausedForCache,
                        hasVideoTrack);
        if (action == VideoFreezeWatchdog.ACTION_NONE) return true;
        if ("mediacodec".equalsIgnoreCase(hwdecCurrent)) {
            // A stalled opaque zero-copy MediaCodec pipeline can block inside native_window /
            // dequeueOutputBuffer if vo=null is called synchronously on the UI thread. Blacklist
            // the codec for future sessions (so subsequent plays start on mediacodec-copy) and
            // escalate immediately without blocking the Main Looper.
            if (!videoCodec.isEmpty()) {
                String updated =
                        addUnsafeCodec(
                                prefs.getString(Prefs.MPV_UNSAFE_DIRECT_CODECS, ""), videoCodec);
                prefs.edit().putString(Prefs.MPV_UNSAFE_DIRECT_CODECS, updated).apply();
            }
            AppLog.w(
                    "MpvPlayer",
                    "Detected opaque mediacodec freeze (codec="
                            + videoCodec
                            + ", fps="
                            + estimatedVfFps
                            + ", frames="
                            + presented
                            + ", drops="
                            + totalDrops
                            + "); blacklisting direct hwdec and escalating without UI block");
            main.removeCallbacks(freezeWatchdogTick);
            lastError = "MPV_VIDEO_FREEZE_DETECTED";
            if (errorListener != null) {
                errorListener.onError(MpvPlayer.this, -2, 0);
            }
            return false;
        }
        if (action == VideoFreezeWatchdog.ACTION_FALLBACK_VO_GPU) {
            AppLog.w(
                    "MpvPlayer",
                    "Detected video freeze on vo=gpu-next (fps="
                            + estimatedVfFps
                            + ", delayed="
                            + voDelayedFrames
                            + ", frames="
                            + presented
                            + ", drops="
                            + totalDrops
                            + "); falling back to vo=gpu + keyframe resync");
            voFallbackForcedToGpu = true;
            configuredVo = "gpu";
            if (rebindAttachedSurfaceVo("gpu", lastSurfaceWidth, lastSurfaceHeight)) {
                resyncVideoPipelineAfterVoRecovery();
            }
            return true;
        }
        if (action == VideoFreezeWatchdog.ACTION_RECYCLE_VO) {
            AppLog.w(
                    "MpvPlayer",
                    "Detected video freeze on vo="
                            + configuredVo
                            + " (fps="
                            + estimatedVfFps
                            + ", delayed="
                            + voDelayedFrames
                            + ", frames="
                            + presented
                            + ", drops="
                            + totalDrops
                            + "); recycling video output + keyframe resync");
            if (rebindAttachedSurfaceVo(configuredVo, lastSurfaceWidth, lastSurfaceHeight)) {
                resyncVideoPipelineAfterVoRecovery();
            }
            return true;
        }
        if (action == VideoFreezeWatchdog.ACTION_ESCALATE_ERROR) {
            AppLog.w(
                    "MpvPlayer",
                    "MPV video remained frozen after VO recovery; escalating for engine fallback");
            main.removeCallbacks(freezeWatchdogTick);
            lastError = "MPV_VIDEO_FREEZE_DETECTED";
            if (errorListener != null) {
                errorListener.onError(MpvPlayer.this, -2, 0);
            }
            return false;
        }
        return true;
    }

    private void syncDolbyVisionFallbackShader() {
        if (released || !initialized) return;
        String activeHw =
                (hwdecCurrent != null && !hwdecCurrent.isEmpty()) ? hwdecCurrent : configuredHwdec;
        boolean wantDoviShader =
                !doviP5ShaderPath.isEmpty()
                        && shouldEnableDolbyVisionP5FallbackShader(
                                dolbyVisionProfile, videoColorMatrix, activeHw, configuredVo);
        String desired =
                buildGlslShaderList(
                        wantDoviShader ? doviP5ShaderPath : "",
                        anime4kActive ? anime4kShaderPath : "");
        if (desired.equals(appliedGlslShaders) && wantDoviShader == doviP5ShaderActive) {
            return;
        }
        try {
            MPVLib.setPropertyString("glsl-shaders", desired);
            appliedGlslShaders = desired;
            if (wantDoviShader != doviP5ShaderActive) {
                doviP5ShaderActive = wantDoviShader;
                AppLog.i(
                        "MpvPlayer",
                        wantDoviShader
                                ? "DV5 IPT-PQ-C2 GPU fallback shader engaged (profile=5, cm="
                                        + videoColorMatrix
                                        + ", hwdec="
                                        + activeHw
                                        + ")"
                                : "DV5 IPT-PQ-C2 GPU fallback shader disengaged (profile="
                                        + dolbyVisionProfile
                                        + ", cm="
                                        + videoColorMatrix
                                        + ")");
            }
        } catch (Throwable error) {
            AppLog.w("MpvPlayer", "failed to update glsl-shaders for DV5 fallback", error);
        }
    }

    private void ensureDolbyVisionPipeline() {
        if (released || !initialized) return;
        try {
            boolean wasMediaCodecActive = isMediaCodecHwdec(hwdecCurrent);
            boolean switchedNow = false;
            if (!doviSwSwitched || !"no".equalsIgnoreCase(configuredHwdec)) {
                doviSwSwitched = true;
                switchedNow = true;
                configuredHwdec = "no";
                MPVLib.setPropertyString("hwdec", "no");
                applyBrightSdrToneMappingProperties();
                AppLog.i(
                        "MpvPlayer",
                        "Dolby Vision detected (profile="
                                + dolbyVisionProfile
                                + ", cm="
                                + videoColorMatrix
                                + ", prim="
                                + videoPrimaries
                                + ", levels="
                                + videoColorLevels
                                + "); using hwdec=no + vo=gpu-next for libplacebo RPU reshaping");
            }
            if (!"gpu-next".equalsIgnoreCase(configuredVo) && !voFallbackForcedToGpu) {
                configuredVo = "gpu-next";
                if (hasValidAttachedSurface()) {
                    rebindAttachedSurfaceVo("gpu-next", lastSurfaceWidth, lastSurfaceHeight);
                }
            }
            // If we switched away from MediaCodec mid-stream, flush to the nearest IDR keyframe so
            // software HEVC never starts mid-GOP on a Y=128 gray P-frame. When loadfile is still
            // in flight (!prepared), defer the seek to handleFileLoaded() so pre-prepared track
            // setup is never interrupted while still guaranteeing a t=0 IDR flush once loaded.
            if (switchedNow) {
                if (prepared) {
                    pendingDoviKeyframeResync = false;
                    PendingSeek ps = pendingSeek.get();
                    long nowMs = SystemClock.elapsedRealtime();
                    double pTarget = ps != null ? ps.targetSec : -1.0;
                    long pIssued = ps != null ? ps.issuedAtMs : 0L;
                    boolean usePending = isFreshPendingSeek(pTarget, pIssued, nowMs);
                    double resyncSec =
                            resolveResyncTargetSec(positionSec, pTarget, pIssued, nowMs);
                    String seekMode = usePending ? "absolute" : "absolute+keyframes";
                    MPVLib.command(
                            new String[] {
                                "seek", String.format(Locale.ROOT, "%.3f", resyncSec), seekMode
                            });
                } else if (loadfileDispatched) {
                    pendingDoviKeyframeResync = true;
                }
            }
        } catch (Throwable ignored) {
        }
    }

    @Override
    public boolean isHdrVideo() {
        return !released
                && (dolbyVisionProfile > 0
                        || isHdrGammaOrCodec(videoGamma, videoCodec, videoColorMatrix));
    }

    @Override
    public boolean outputsHdrSurface() {
        return supportsAndroidEglHdrPassthrough();
    }

    @Override
    public String activeVideoMimeType() {
        if (released) return "";
        if (dolbyVisionProfile > 0) return "video/dolby-vision";
        return normalizeVideoMime(videoCodec, videoColorMatrix);
    }

    @Override
    public void setSubtitleListener(SubtitleListener listener) {
        onMain(
                () -> {
                    subtitleListener = listener;
                    return null;
                });
    }

    @Override
    public void setCuesListener(CueListener listener) {}

    @Override
    public void setOptions(JSONObject metadata) {
        onMain(
                () -> {
                    checkState();
                    options = new JSONObject(metadata.toString());
                    autoSwitchedToSdrSibling = false;
                    JSONObject drm = options.optJSONObject("drm");
                    String scheme =
                            drm == null
                                    ? options.optString("drmScheme")
                                    : drm.optString("scheme", drm.optString("type"));
                    if (!scheme.isEmpty()) {
                        throw new IllegalArgumentException("此 DRM 来源请使用 Media3 播放器");
                    }
                    boolean deferAdaptiveSdr =
                            !outputsHdrSurface() && isAdaptiveMultiTrackManifest();
                    if (!deferAdaptiveSdr && isEffectiveForcedDoviSw()) {
                        ensureDolbyVisionPipeline();
                    }
                    return null;
                });
    }

    @Override
    public void prepareAsync() {
        onMain(
                () -> {
                    checkState();
                    if (mediaUri == null) throw new IllegalStateException("No media item");
                    prepared = false;
                    pausedForCache = false;
                    notifyBufferingChanged(false);
                    surfaceFrameCount.set(0L);
                    eofReached = false;
                    activeAppAiTrackSid = -1;
                    activeAppAiTrackUri = "";
                    cacheEndMs = 0;
                    positionSec = 0;
                    durationSec = 0;
                    firstFrameMs = -1;
                    displayDrops = decoderDrops = -1;
                    voDelayedFrames = 0;
                    estimatedVfFps = -1.0;
                    estimatedVfFpsKnown = false;
                    voFallbackForcedToGpu = isCurrentDeviceUnsafeGpuNextMali();
                    freezeWatchdog.reset();
                    main.removeCallbacks(freezeWatchdogTick);
                    deliveredWidth = deliveredHeight = 0;
                    videoCodec = "";
                    audioCodec = "";
                    fileFormat = "";
                    hwdecCurrent = "";
                    videoGamma = "";
                    dolbyVisionProfile = -1;
                    videoColorMatrix = "";
                    videoPrimaries = "";
                    videoColorLevels = "";
                    videoPixelFormat = "";
                    doviSwSwitched = false;
                    resetToneMappingPropertiesIfDisabled();
                    sdrTrackCheckedOnLoad = false;
                    loadfileDispatched = false;
                    pendingDoviKeyframeResync = false;
                    pendingSeek.set(null);
                    autoSwitchedToSdrSibling = false;
                    doviP5ShaderActive = false;
                    autoSkippedHdrTrackIds.clear();
                    manualVideoTrackIndex = -1;
                    boolean adaptiveSdrCandidate =
                            !outputsHdrSurface() && isAdaptiveMultiTrackManifest();
                    boolean forceDovi = !adaptiveSdrCandidate && isEffectiveForcedDoviSw();
                    String siteHint =
                            options != null
                                    ? (options.optString("_siteKey", "")
                                            + " "
                                            + options.optString("_siteName", "")
                                            + " "
                                            + options.optString("_siteApi", ""))
                                    : "";
                    String lineHint =
                            options != null
                                    ? (options.optString("_lineName", "")
                                            + " "
                                            + options.optString("_lineRawName", ""))
                                    : "";
                    boolean preflightHdr =
                            !adaptiveSdrCandidate
                                    && hdrToneMappingActive
                                    && isLikelyHdrPreflight(
                                            mediaUri.toString(),
                                            options != null
                                                    ? options.optString("_episodeName", "")
                                                    : "",
                                            lineHint,
                                            siteHint,
                                            options != null
                                                    ? options.optString("_videoTitle", "")
                                                    : "");
                    boolean forceHdrOrDovi = forceDovi || preflightHdr;
                    int decoderMode = prefs.getInt(Prefs.DECODER_MODE, 0);
                    String unsafeCsv = prefs.getString(Prefs.MPV_UNSAFE_DIRECT_CODECS, "");
                    boolean freezeRetry =
                            options != null
                                    && options.optBoolean(
                                            PlaybackController.MEDIA_KEY_MPV_FREEZE_RETRY);
                    String freezeFromHwdec =
                            options != null
                                    ? options.optString(
                                            PlaybackController.MEDIA_KEY_MPV_FREEZE_FROM_HWDEC, "")
                                    : "";
                    String desiredInitialHwdec =
                            resolveRetryHwdecAfterFreeze(
                                    selectInitialHwdecMode(
                                            decoderMode,
                                            anime4kActive,
                                            hdrToneMappingActive,
                                            forceHdrOrDovi,
                                            unsafeCsv,
                                            ""),
                                    freezeRetry,
                                    freezeFromHwdec);
                    if (freezeRetry) {
                        voFallbackForcedToGpu = true;
                    }
                    if (!desiredInitialHwdec.equalsIgnoreCase(configuredHwdec)) {
                        configuredHwdec = desiredInitialHwdec;
                        try {
                            MPVLib.setPropertyString("hwdec", configuredHwdec);
                        } catch (Throwable ignored) {
                        }
                    }
                    String desiredInitialVo =
                            selectSafeInitialVo(
                                    hdrToneMappingActive,
                                    anime4kActive,
                                    forceHdrOrDovi,
                                    voFallbackForcedToGpu);
                    if (!desiredInitialVo.equalsIgnoreCase(configuredVo)) {
                        configuredVo = desiredInitialVo;
                        if (hasValidAttachedSurface()) {
                            rebindAttachedSurfaceVo(
                                    configuredVo, lastSurfaceWidth, lastSurfaceHeight);
                        }
                    }
                    String baselineShaders =
                            buildGlslShaderList("", anime4kActive ? anime4kShaderPath : "");
                    if (!baselineShaders.equals(appliedGlslShaders)) {
                        MPVLib.setPropertyString("glsl-shaders", baselineShaders);
                        appliedGlslShaders = baselineShaders;
                    }
                    prepareStarted = SystemClock.elapsedRealtime();
                    if (forceDovi) {
                        ensureDolbyVisionPipeline();
                    }

                    String userAgent = defaultUserAgent(context);
                    String referer = "";
                    MPVLib.setPropertyString("http-header-fields", "");
                    Map<String, String> effectiveHeaders =
                            ProxyAddress.sanitizeLoopbackHeaders(mediaUri.getHost(), headers);
                    for (Map.Entry<String, String> entry : effectiveHeaders.entrySet()) {
                        String key = entry.getKey();
                        String value = entry.getValue();
                        if (key == null || value == null || value.isEmpty()) continue;
                        if (key.equalsIgnoreCase("User-Agent")) {
                            userAgent = value;
                        } else if (key.equalsIgnoreCase("Referer")) {
                            referer = value;
                        } else if (!key.equalsIgnoreCase("Host")) {
                            MPVLib.command(
                                    new String[] {
                                        "change-list",
                                        "http-header-fields",
                                        "append",
                                        key + ": " + value
                                    });
                        }
                    }
                    MPVLib.setPropertyString("user-agent", userAgent);
                    MPVLib.setPropertyString("referrer", referer);
                    boolean isLocal = shouldDisableMpvCachePause(mediaUri.toString());
                    boolean is64Bit = is64BitProcess();
                    try {
                        // Keep async demuxer thread active (cache=yes) for both local and remote
                        // media so Android FUSE I/O never stalls playback, while turning off
                        // cache-pause and using compact bounded buffers for local cached files.
                        MPVLib.setPropertyString("cache", "yes");
                        MPVLib.setPropertyString("cache-pause", isLocal ? "no" : "yes");
                        MPVLib.setPropertyString(
                                "demuxer-max-bytes",
                                String.valueOf(
                                        isLocal
                                                ? resolveLocalDemuxerBufferBytes(is64Bit)
                                                : remoteMaxBufferBytes));
                        MPVLib.setPropertyString(
                                "demuxer-max-back-bytes",
                                String.valueOf(
                                        isLocal
                                                ? resolveLocalDemuxerBackBytes(is64Bit)
                                                : remoteBackBufferBytes));
                        MPVLib.setPropertyString(
                                "demuxer-readahead-secs",
                                String.valueOf(
                                        isLocal
                                                ? resolveLocalDemuxerReadaheadSecs(is64Bit)
                                                : remoteBufferSeconds));
                    } catch (Throwable ignored) {
                    }
                    String loadTarget = resolveMpvLoadTarget(mediaUri);
                    MPVLib.setPropertyString("demuxer-lavf-o", resolveLavfDemuxerOptions(mediaUri));
                    MPVLib.setPropertyBoolean("pause", Boolean.TRUE);
                    loadfileDispatched = true;
                    MPVLib.command(new String[] {"loadfile", loadTarget, "replace"});
                    return null;
                });
    }

    @Override
    public void start() {
        onMain(
                () -> {
                    checkState();
                    wantPlay = true;
                    if (audio != null && !focusHeld) {
                        focusHeld =
                                audio.requestAudioFocus(
                                                focusChange,
                                                AudioManager.STREAM_MUSIC,
                                                AudioManager.AUDIOFOCUS_GAIN)
                                        == AudioManager.AUDIOFOCUS_REQUEST_GRANTED;
                    }
                    MPVLib.setPropertyBoolean("pause", Boolean.FALSE);
                    paused = false;
                    if (prepared) {
                        scheduleFreezeWatchdog();
                    }
                    return null;
                });
    }

    @Override
    public void pause() {
        onMain(
                () -> {
                    wantPlay = false;
                    main.removeCallbacks(freezeWatchdogTick);
                    freezeWatchdog.resetStallWindow();
                    if (!released && initialized) {
                        MPVLib.setPropertyBoolean("pause", Boolean.TRUE);
                        paused = true;
                    }
                    return null;
                });
    }

    @Override
    public void seekTo(int ms) {
        onMain(
                () -> {
                    cacheEndMs = 0;
                    freezeWatchdog.resetStallWindow();
                    checkState();
                    double seconds = Math.max(0, ms) / 1000.0;
                    pendingSeek.set(new PendingSeek(seconds, SystemClock.elapsedRealtime()));
                    MPVLib.command(
                            new String[] {
                                "seek", String.format(Locale.ROOT, "%.3f", seconds), "absolute"
                            });
                    // Do NOT optimistically overwrite positionSec before libmpv confirms time-pos,
                    // so failed or stalled seeks never leak an unreached target into WatchHistory.
                    return null;
                });
    }

    @Override
    public void seekToFast(int ms) {
        onMain(
                () -> {
                    cacheEndMs = 0;
                    freezeWatchdog.resetStallWindow();
                    checkState();
                    double seconds = Math.max(0, ms) / 1000.0;
                    pendingSeek.set(new PendingSeek(seconds, SystemClock.elapsedRealtime()));
                    MPVLib.command(
                            new String[] {
                                "seek",
                                String.format(Locale.ROOT, "%.3f", seconds),
                                "absolute+keyframes"
                            });
                    return null;
                });
    }

    @Override
    public boolean isPlaying() {
        return !released && prepared && !paused;
    }

    @Override
    public int getBufferedPosition() {
        return released || !prepared ? 0 : cacheEndMs;
    }

    @Override
    public int getCurrentPosition() {
        return released
                ? 0
                : (int) Math.min(Integer.MAX_VALUE, Math.max(0L, Math.round(positionSec * 1000.0)));
    }

    @Override
    public int getDuration() {
        return released
                ? 0
                : (int) Math.min(Integer.MAX_VALUE, Math.max(0L, Math.round(durationSec * 1000.0)));
    }

    @Override
    public int getVideoWidth() {
        return released ? 0 : width;
    }

    @Override
    public int getVideoHeight() {
        return released ? 0 : height;
    }

    @Override
    public int getAudioSessionId() {
        return 0;
    }

    public void applyLoudnessBoost(int boostDb) {
        onMain(
                () -> {
                    if (!released && initialized) {
                        int clamped = Math.max(0, Math.min(15, boostDb));
                        MPVLib.setPropertyInt("volume", Math.min(200, 100 + clamped * 6));
                    }
                    return null;
                });
    }

    @Override
    public long getFirstFrameMs() {
        return firstFrameMs > 0 ? firstFrameMs : -1L;
    }

    @Override
    public String getLastError() {
        return lastError;
    }

    @Override
    public String getFailureMessage(int code) {
        return "MPV 引擎未能播放当前流。可切换 Media3 或刷新线路重试。";
    }

    @Override
    public String videoResolution() {
        if (released || width <= 0 || height <= 0) return "分辨率未知";
        int longEdge = Math.max(width, height);
        String tier =
                longEdge >= 3800
                        ? "4K "
                        : longEdge >= 2500
                                ? "2K "
                                : longEdge >= 1900 ? "1080P " : longEdge >= 1200 ? "720P " : "";
        StringBuilder sb = new StringBuilder();
        sb.append(tier).append(width).append(" × ").append(height);
        if (!videoCodec.isEmpty()) sb.append(" · ").append(videoCodec.toUpperCase(Locale.ROOT));
        if (!audioCodec.isEmpty()) sb.append(" · ").append(audioCodec.toUpperCase(Locale.ROOT));
        sb.append(" · MPV");
        if (anime4kActive) sb.append(" Anime4K");
        return sb.toString();
    }

    @Override
    public String activeEngineShortLabel() {
        return "MPV";
    }

    @Override
    public List<String> mediaBadges() {
        if (released) return Collections.emptyList();
        String effectiveColorMatrix = dolbyVisionProfile > 0 ? "dolbyvision" : videoColorMatrix;
        return buildMediaBadges(
                width,
                height,
                videoCodec,
                audioCodec,
                videoGamma,
                effectiveColorMatrix,
                hwdecCurrent,
                anime4kActive);
    }

    @Override
    public JSONObject decoderDiagnostics() {
        JSONObject info = new JSONObject();
        try {
            info.put("engine", "mpv");
            info.put("vo", configuredVo);
            info.put("hwdec", hwdecCurrent.isEmpty() ? configuredHwdec : hwdecCurrent);
            info.put("video_decoder", hwdecCurrent.isEmpty() ? configuredHwdec : hwdecCurrent);
            info.put("audio_decoder", audioCodec);
            info.put("video_mime", videoCodec);
            info.put("video_colormatrix", videoColorMatrix);
            info.put("color_space", videoPrimaries);
            info.put("color_transfer", videoGamma);
            info.put("color_range", videoColorLevels);
            if (displayDrops >= 0) info.put("vo_dropped_frames", displayDrops);
            if (decoderDrops >= 0) info.put("decoder_dropped_frames", decoderDrops);
            info.put("dolby_vision_profile", dolbyVisionProfile);
            info.put("dovi_p5_fallback_shader", doviP5ShaderActive);
            info.put(
                    "target_colorspace_hint",
                    resolveTargetColorspaceHint(supportsAndroidEglHdrPassthrough()));
            info.put("audio_mime", audioCodec);
            info.put("width", width);
            info.put("height", height);
            info.put("anime4k", anime4kActive);
            info.put("hdr_tone_mapping", hdrToneMappingActive);
            info.put("first_frame_ms", firstFrameMs);
        } catch (Exception ignored) {
        }
        return info;
    }

    @Override
    public String playbackInfo() {
        StringBuilder sb = new StringBuilder("MPV (");
        sb.append(configuredVo).append(")\n视频：");
        sb.append(videoCodec.isEmpty() ? "尚未识别" : videoCodec)
                .append(" · ")
                .append(hwdecCurrent.isEmpty() ? configuredHwdec : hwdecCurrent)
                .append("\n音频：")
                .append(audioCodec.isEmpty() ? "尚未识别" : audioCodec)
                .append("\n")
                .append(width)
                .append(" × ")
                .append(height);
        if (hdrToneMappingActive) sb.append("\nHDR 映射：libplacebo BT.2390 色调映射");
        if (anime4kActive) sb.append("\n超分滤镜：Anime4K CNN x2");
        if (!lastError.isEmpty()) sb.append("\n").append(lastError);
        return sb.toString();
    }

    private volatile int activeAppAiTrackSid = -1;
    private volatile String activeAppAiTrackUri = "";

    static boolean isAppGeneratedAiMpvTrack(JSONObject track, int activeAiSid, String activeAiUri) {
        if (track == null || !track.optBoolean("external", false)) return false;
        int id = track.optInt("id", -1);
        if (activeAiSid > 0 && id == activeAiSid) return true;
        String extFile = track.optString("external-filename", "").trim();
        return activeAiUri != null && !activeAiUri.isEmpty() && activeAiUri.equals(extFile);
    }

    @Override
    public boolean isAppGeneratedAiSubtitleTrack(int trackIndex) {
        if (trackIndex < 0) return false;
        final int sid = activeAppAiTrackSid;
        final String uriStr = activeAppAiTrackUri;
        if (sid <= 0 && (uriStr == null || uriStr.isEmpty())) return false;
        return onMain(
                () -> {
                    List<JSONObject> tracks = mpvTracks(C.TRACK_TYPE_TEXT);
                    if (trackIndex >= tracks.size()) return false;
                    return isAppGeneratedAiMpvTrack(tracks.get(trackIndex), sid, uriStr);
                });
    }

    /**
     * Pure-JVM deduplication planner for libmpv external subtitle upsert: emits {@code sub-remove}
     * ONLY for prior external matching/app-AI tracks (never removing embedded source tracks that
     * merely carry an "AI " title prefix) followed by a single {@code sub-add ... select} command
     * so progressive updates and cache hits never duplicate subtitle tracks or trigger reload.
     */
    static List<String[]> planExternalSubtitleUpsertCommands(
            List<JSONObject> existingSubTracks, String targetUri, String trackName) {
        return planExternalSubtitleUpsertCommands(
                existingSubTracks,
                targetUri,
                trackName,
                -1,
                "",
                AiSubtitleTranslator.AI_TRACK_NAME.equals(
                        trackName == null ? "" : trackName.trim()));
    }

    static List<String[]> planExternalSubtitleUpsertCommands(
            List<JSONObject> existingSubTracks,
            String targetUri,
            String trackName,
            int priorAiSid,
            String priorAiUri,
            boolean appGeneratedAi) {
        List<String[]> cmds = new ArrayList<>();
        if (targetUri == null || targetUri.trim().isEmpty()) return cmds;
        String safeUri = targetUri.trim();
        String safeName =
                trackName == null || trackName.trim().isEmpty() ? "外挂字幕" : trackName.trim();
        if (existingSubTracks != null) {
            for (JSONObject t : existingSubTracks) {
                if (t == null) continue;
                int id = t.optInt("id", -1);
                if (id <= 0) continue;
                boolean external = t.optBoolean("external", false);
                if (!external) continue;
                String extFile = t.optString("external-filename", "").trim();
                boolean sameFile =
                        !extFile.isEmpty()
                                && (extFile.equals(safeUri)
                                        || sameSubtitleTargetPath(extFile, safeUri));
                // Strictly replace ONLY the exact same file URI OR a track confirmed to be our
                // prior app-generated AI track (by recorded SID/URI). Never remove same-named
                // source external tracks or user-imported tracks.
                boolean priorAppAi =
                        appGeneratedAi && isAppGeneratedAiMpvTrack(t, priorAiSid, priorAiUri);
                if (sameFile || priorAppAi) {
                    cmds.add(new String[] {"sub-remove", Integer.toString(id)});
                }
            }
        }
        cmds.add(new String[] {"sub-add", safeUri, "select", safeName});
        return cmds;
    }

    @Override
    public void addExternalSubtitle(Uri subtitle, String name, String mime) {
        upsertExternalSubtitle(subtitle, name, mime, true, null);
    }

    @Override
    public boolean upsertAiGeneratedSubtitle(
            Uri subtitle, String name, String mime, boolean reloadMediaSource, Runnable onMounted) {
        return upsertExternalSubtitleInternal(subtitle, name, mime, onMounted, true);
    }

    @Override
    public boolean upsertExternalSubtitle(
            Uri subtitle, String name, String mime, boolean reloadMediaSource, Runnable onMounted) {
        AiSubtitleTranslator.cancelActiveTranslation();
        return upsertExternalSubtitleInternal(subtitle, name, mime, onMounted, false);
    }

    private static boolean sameSubtitleTargetPath(String a, String b) {
        if (a == null || b == null) return false;
        String ca = resolveMpvLoadTarget(a).trim();
        String cb = resolveMpvLoadTarget(b).trim();
        if (ca.isEmpty() || cb.isEmpty()) return false;
        if (ca.equals(cb)) return true;
        if (ca.startsWith("/") && cb.startsWith("/")) {
            try {
                return new File(ca).getCanonicalPath().equals(new File(cb).getCanonicalPath());
            } catch (Throwable ignored) {
            }
        }
        return false;
    }

    private boolean upsertExternalSubtitleInternal(
            Uri subtitle, String name, String mime, Runnable onMounted, boolean appGeneratedAi) {
        return onMain(
                () -> {
                    checkState();
                    if (subtitle == null) return false;
                    String rawUriStr = subtitle.toString();
                    String mpvTarget = resolveMpvLoadTarget(rawUriStr);
                    List<String[]> cmds =
                            planExternalSubtitleUpsertCommands(
                                    mpvTracks(C.TRACK_TYPE_TEXT),
                                    mpvTarget,
                                    name,
                                    activeAppAiTrackSid,
                                    activeAppAiTrackUri,
                                    appGeneratedAi);
                    for (String[] cmd : cmds) {
                        MPVLib.command(cmd);
                    }
                    try {
                        MPVLib.setPropertyString("sub-visibility", "yes");
                    } catch (Throwable ignored) {
                    }
                    List<JSONObject> after = mpvTracks(C.TRACK_TYPE_TEXT);
                    int matchedSid = -1;
                    boolean matchedSelected = false;
                    for (int i = after.size() - 1; i >= 0; i--) {
                        JSONObject t = after.get(i);
                        if (t == null || !t.optBoolean("external", false)) continue;
                        String ext = t.optString("external-filename", "").trim();
                        if (sameSubtitleTargetPath(ext, mpvTarget)
                                || sameSubtitleTargetPath(ext, rawUriStr)) {
                            matchedSid = t.optInt("id", -1);
                            matchedSelected = t.optBoolean("selected", false);
                            break;
                        }
                    }
                    if (matchedSid <= 0) {
                        if (!appGeneratedAi) {
                            throw new IllegalStateException(
                                    "MPV 未能加载该字幕文件，请检查字幕格式或切换 Media3 播放器。");
                        }
                        return false;
                    }
                    if (!matchedSelected) {
                        try {
                            MPVLib.setPropertyInt("sid", matchedSid);
                        } catch (Throwable ignored) {
                        }
                    }
                    if (appGeneratedAi) {
                        activeAppAiTrackUri = mpvTarget;
                        activeAppAiTrackSid = matchedSid;
                    }
                    try {
                        String trackId =
                                (appGeneratedAi ? "marco_ai_sub_" : "marco_ext_sub_") + matchedSid;
                        MoviePlayer.upsertSubtitleTrackJson(
                                options,
                                rawUriStr,
                                name == null || name.trim().isEmpty() ? "外挂字幕" : name.trim(),
                                mime == null ? "" : mime,
                                trackId);
                    } catch (Throwable ignored) {
                    }
                    if (textTracksChangedListener != null) {
                        textTracksChangedListener.onTextTracksChanged();
                    }
                    if (onMounted != null) onMounted.run();
                    return true;
                });
    }

    @Override
    public void setSpeed(float value) {
        onMain(
                () -> {
                    checkState();
                    speed = Math.max(0.25f, Math.min(4.0f, value));
                    MPVLib.setPropertyDouble("speed", (double) speed);
                    return null;
                });
    }

    @Override
    public float getSpeed() {
        return speed;
    }

    @Override
    public void setRepeatOne(boolean repeat) {
        onMain(
                () -> {
                    checkState();
                    repeatOne = repeat;
                    MPVLib.setPropertyString("loop-file", repeat ? "inf" : "no");
                    return null;
                });
    }

    private String mpvTrackType(int type) {
        if (type == C.TRACK_TYPE_VIDEO) return "video";
        if (type == C.TRACK_TYPE_AUDIO) return "audio";
        if (type == C.TRACK_TYPE_TEXT) return "sub";
        return "";
    }

    private List<JSONObject> mpvTracks(int type) {
        List<JSONObject> out = new ArrayList<>();
        String target = mpvTrackType(type);
        if (target.isEmpty() || released || !initialized) return out;
        Integer count = MPVLib.getPropertyInt("track-list/count");
        if (count == null) return out;
        for (int n = 0; n < count; n++) {
            String path = "track-list/" + n + "/";
            if (!target.equals(MPVLib.getPropertyString(path + "type"))) continue;
            if (type == C.TRACK_TYPE_VIDEO
                    && Boolean.TRUE.equals(MPVLib.getPropertyBoolean(path + "albumart"))) continue;
            Integer id = MPVLib.getPropertyInt(path + "id");
            if (id == null) continue;
            JSONObject item = new JSONObject();
            try {
                item.put("id", id);
                item.put("type", target);
                for (String key :
                        new String[] {
                            "title", "codec", "codec-profile", "lang", "external-filename"
                        }) item.put(key, MPVLib.getPropertyString(path + key));
                for (String key : new String[] {"selected", "external", "image", "albumart"})
                    item.put(key, MPVLib.getPropertyBoolean(path + key));
                for (String key :
                        new String[] {
                            "demux-w",
                            "demux-h",
                            "demux-bitrate",
                            "hls-bitrate",
                            "demux-channel-count",
                            "dolby-vision-profile"
                        }) item.put(key, MPVLib.getPropertyInt(path + key));
                item.put("demux-fps", MPVLib.getPropertyDouble(path + "demux-fps"));
                out.add(item);
            } catch (org.json.JSONException ignored) {
            }
        }
        return out;
    }

    @Override
    public List<VideoTrackOption> listVideoTracks() {
        return onMain(
                () -> {
                    List<VideoTrackOption> out = new ArrayList<>();
                    List<JSONObject> tracks = mpvTracks(C.TRACK_TYPE_VIDEO);
                    for (int i = 0; i < tracks.size(); i++) {
                        JSONObject t = tracks.get(i);
                        int w = t.optInt("demux-w", 0);
                        int h = t.optInt("demux-h", 0);
                        int bitrate = t.optInt("demux-bitrate", t.optInt("hls-bitrate", 0));
                        float fps = (float) t.optDouble("demux-fps", 0.0);
                        String codec = t.optString("codec", "").trim().toUpperCase(Locale.ROOT);
                        boolean selected = t.optBoolean("selected", false);
                        String title = t.optString("title", "").trim();
                        out.add(
                                new VideoTrackOption(
                                        i, w, h, bitrate, fps, codec, false, selected, title));
                    }
                    return out;
                });
    }

    private volatile int manualVideoTrackIndex = -1;

    @Override
    public int selectedVideoTrackIndex() {
        List<VideoTrackOption> tracks = listVideoTracks();
        for (int i = 0; i < tracks.size(); i++) {
            if (tracks.get(i).selected) return tracks.get(i).index;
        }
        return -1;
    }

    @Override
    public boolean isAutoVideoTrackPolicy() {
        return manualVideoTrackIndex < 0;
    }

    @Override
    public int manualVideoTrackIndex() {
        return manualVideoTrackIndex;
    }

    @Override
    public String activeDecodedResolution() {
        return !released && width > 0 && height > 0 ? (width + "×" + height) : "";
    }

    @Override
    public List<String> trackLabels(int type) {
        if (type == C.TRACK_TYPE_VIDEO) {
            List<VideoTrackOption> tracks = listVideoTracks();
            List<String> labels = new ArrayList<>(tracks.size());
            for (int i = 0; i < tracks.size(); i++) {
                VideoTrackOption opt = tracks.get(i);
                labels.add((opt.selected ? "✓ " : "") + opt.formatLabel());
            }
            return labels;
        }
        return onMain(
                () -> {
                    List<String> labels = new ArrayList<>();
                    List<JSONObject> tracks = mpvTracks(type);
                    for (int i = 0; i < tracks.size(); i++) {
                        JSONObject t = tracks.get(i);
                        boolean selected = t.optBoolean("selected", false);
                        String title = t.optString("title", "").trim();
                        String lang = t.optString("lang", "").trim();
                        String codec = t.optString("codec", "").trim();
                        String label =
                                !title.isEmpty()
                                        ? title
                                        : (!lang.isEmpty() ? lang : "轨道 " + (i + 1));
                        int ch = t.optInt("demux-channel-count", 0);
                        if (ch > 0) label += " · " + ch + " 声道";
                        if (!codec.isEmpty()) label += " · " + codec.toUpperCase(Locale.ROOT);
                        labels.add((selected ? "✓ " : "") + label);
                    }
                    return labels;
                });
    }

    @Override
    public void selectTrack(int type, int index) {
        onMain(
                () -> {
                    checkState();
                    String prop =
                            type == C.TRACK_TYPE_VIDEO
                                    ? "vid"
                                    : type == C.TRACK_TYPE_AUDIO
                                            ? "aid"
                                            : type == C.TRACK_TYPE_TEXT ? "sid" : "";
                    if (prop.isEmpty()) return null;
                    if (index == -2) {
                        if (type == C.TRACK_TYPE_VIDEO) {
                            manualVideoTrackIndex = -1;
                            autoSwitchedToSdrSibling = false;
                        }
                        MPVLib.setPropertyString(prop, "no");
                    } else if (index < 0) {
                        if (type == C.TRACK_TYPE_VIDEO) {
                            manualVideoTrackIndex = -1;
                            autoSwitchedToSdrSibling = false;
                        }
                        MPVLib.setPropertyString(prop, "auto");
                        if (type == C.TRACK_TYPE_VIDEO) {
                            colorRefresh.request();
                        }
                    } else {
                        List<JSONObject> tracks = mpvTracks(type);
                        if (index < tracks.size()) {
                            JSONObject chosen = tracks.get(index);
                            int id = chosen.optInt("id", index + 1);
                            if (type == C.TRACK_TYPE_VIDEO) {
                                manualVideoTrackIndex = index;
                                boolean chosenIsHdr =
                                        isExplicitHdrTrackObject(chosen)
                                                || is10BitCodecProfileTrack(chosen);
                                boolean chosenExplicitDovi =
                                        isExplicitDolbyVisionTrackObject(chosen);
                                boolean anyOtherExplicitDovi = false;
                                if (!chosenExplicitDovi && tracks.size() >= 2) {
                                    for (int ti = 0; ti < tracks.size(); ti++) {
                                        if (ti != index
                                                && isExplicitDolbyVisionTrackObject(
                                                        tracks.get(ti))) {
                                            anyOtherExplicitDovi = true;
                                            break;
                                        }
                                    }
                                }
                                boolean nonDoviSibling =
                                        tracks.size() >= 2
                                                && (!chosenIsHdr
                                                        || (!chosenExplicitDovi
                                                                && anyOtherExplicitDovi));
                                boolean wasHdr = isHdrVideo();
                                autoSwitchedToSdrSibling = nonDoviSibling;
                                pendingDoviKeyframeResync = false;
                                videoGamma = "";
                                videoPrimaries = "";
                                videoColorMatrix = "";
                                videoColorLevels = "";
                                videoPixelFormat = "";
                                dolbyVisionProfile = -1;
                                if (chosenExplicitDovi
                                        || (!nonDoviSibling && isEffectiveForcedDoviSw())) {
                                    doviSwSwitched = true;
                                    configuredHwdec = "no";
                                    MPVLib.setPropertyString("hwdec", "no");
                                    applyBrightSdrToneMappingProperties();
                                    if (!"gpu-next".equalsIgnoreCase(configuredVo)
                                            && !voFallbackForcedToGpu) {
                                        configuredVo = "gpu-next";
                                        if (hasValidAttachedSurface()) {
                                            rebindAttachedSurfaceVo(
                                                    "gpu-next",
                                                    lastSurfaceWidth,
                                                    lastSurfaceHeight);
                                        }
                                    }
                                    syncDolbyVisionFallbackShader();
                                } else if (chosenIsHdr && hdrToneMappingActive) {
                                    doviSwSwitched = false;
                                    int decoderMode = prefs.getInt(Prefs.DECODER_MODE, 0);
                                    String hdrHwdec = decoderMode == 2 ? "no" : "mediacodec-copy";
                                    if (!hdrHwdec.equalsIgnoreCase(configuredHwdec)) {
                                        configuredHwdec = hdrHwdec;
                                        MPVLib.setPropertyString("hwdec", configuredHwdec);
                                    }
                                    applyBrightSdrToneMappingProperties();
                                    if (!"gpu-next".equalsIgnoreCase(configuredVo)
                                            && !voFallbackForcedToGpu) {
                                        configuredVo = "gpu-next";
                                        if (hasValidAttachedSurface()) {
                                            rebindAttachedSurfaceVo(
                                                    "gpu-next",
                                                    lastSurfaceWidth,
                                                    lastSurfaceHeight);
                                        }
                                    }
                                    syncDolbyVisionFallbackShader();
                                } else if (nonDoviSibling) {
                                    restoreDefaultPipelineAfterDoviExit();
                                }
                                MPVLib.setPropertyInt(prop, id);
                                if (wasHdr && !chosenIsHdr) {
                                    notifyHdrChanged(false);
                                }
                                colorRefresh.request();
                            } else {
                                if (type == C.TRACK_TYPE_TEXT) {
                                    try {
                                        MPVLib.setPropertyString("sub-visibility", "yes");
                                    } catch (Throwable ignored) {
                                    }
                                }
                                MPVLib.setPropertyInt(prop, id);
                            }
                        }
                    }
                    return null;
                });
    }

    @Override
    public void release() {
        onMain(
                () -> {
                    releaseInternal();
                    return null;
                });
    }

    private void releaseInternal() {
        if (released) return;
        released = true;
        prepared = false;
        main.removeCallbacks(freezeWatchdogTick);
        if (audio != null && focusHeld) {
            audio.abandonAudioFocus(focusChange);
            focusHeld = false;
        }
        boolean shouldDestroyNative = false;
        if (initialized) {
            initialized = false;
            shouldDestroyNative = true;
            try { MPVLib.removeObserver(observer); } catch (Throwable ignored) {}
            try { MPVLib.setPropertyBoolean("pause", Boolean.TRUE); } catch (Throwable ignored) {}
            if (surfaceAttached || nativeSurfaceGlobalRefHeld) {
                surfaceAttached = false;
                nativeSurfaceGlobalRefHeld = false;
                attachedSurface = null;
                try { MPVLib.setPropertyString("vo", "null"); } catch (Throwable ignored) {}
                try { MPVLib.detachSurface(); } catch (Throwable ignored) {}
            }
            try { MPVLib.command(new String[] {"stop"}); } catch (Throwable ignored) {}
        }
        loadfileDispatched = pendingDoviKeyframeResync = autoSwitchedToSdrSibling = false;
        pendingSeek.set(null);
        // Only invoke MPVLib.destroy() if MPVLib.init() actually started the native event thread;
        // calling destroy() before init() passes an uninitialized pthread_t to pthread_join() in
        // libplayer.so, which aborts the process with SIGABRT (signal 6) on Bionic.
        if (nativeCreated) {
            nativeCreated = false;
            if (shouldDestroyNative) {
                try {
                    MPVLib.destroy();
                } catch (Throwable ignored) {
                }
            } else {
                // Native g_mpv remains allocated because MPVLib.init() failed before thread start;
                // disable MPV for the remainder of this process so a subsequent MPVLib.create()
                // cannot abort with die("mpv is already initialized").
                available = Boolean.FALSE;
            }
        }
        if (activeInstance == this) {
            activeInstance = null;
        }
    }

    private void checkState() {
        if (released || !initialized) throw new IllegalStateException("MPV player released");
    }

    private <T> T onMain(Callable<T> work) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            try {
                return work.call();
            } catch (RuntimeException e) {
                throw e;
            } catch (Exception e) {
                throw new IllegalStateException(e);
            }
        }
        FutureTask<T> task = new FutureTask<>(work);
        if (!main.post(task)) throw new IllegalStateException("Main looper unavailable");
        try {
            return task.get(15, TimeUnit.SECONDS);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException("MPV call interrupted", e);
        } catch (ExecutionException e) {
            Throwable cause = e.getCause();
            if (cause instanceof RuntimeException) throw (RuntimeException) cause;
            throw new IllegalStateException(cause);
        } catch (java.util.concurrent.TimeoutException e) {
            task.cancel(false);
            throw new IllegalStateException("MPV UI thread timed out", e);
        }
    }
}
