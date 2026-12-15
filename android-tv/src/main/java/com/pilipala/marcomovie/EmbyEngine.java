package com.pilipala.marcomovie;

import android.content.Context;

import com.pilipala.emby.*;

import org.json.*;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URI;
import java.net.URL;
import java.net.URLDecoder;
import java.util.Locale;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Pattern;

final class EmbyEngine implements SourceEngine {
    private static final int DV_PROBE_CACHE_MAX = 256;
    private static final Pattern DV_P5_TEXT_PATTERN =
            Pattern.compile(
                    "(?:dvhe|dvh1)\\.0?5\\b|\\bprofile\\s*5\\b|\\bdv\\s*p5\\b",
                    Pattern.CASE_INSENSITIVE);
    private static final ConcurrentHashMap<String, Boolean> DV_P5_CACHE = new ConcurrentHashMap<>();

    private final Context appContext;
    private final String siteApi;
    private final EmbyLibrary library;

    EmbyEngine(MainActivity activity, Cms.Site site) throws Exception {
        this.appContext = activity.getApplicationContext();
        this.siteApi = site != null && site.api != null ? site.api : "";
        library = EmbyAccounts.open(activity, site.api);
    }

    static void connect(MainActivity a) {
        EmbyAccounts.connect(
                a,
                site ->
                        SourceController.mergeOrSaveConfig(
                                a,
                                Cms.parseConfig(
                                        new JSONObject()
                                                .put("sites", new JSONArray().put(site))
                                                .toString(),
                                        ""),
                                "",
                                true));
    }

    public String home() throws Exception {
        return library.home().toString();
    }

    public String homeVideos() throws Exception {
        return library.list("", "", 1).toString();
    }

    public String category(String id, int page) throws Exception {
        return library.list(id, "", page).toString();
    }

    public String search(String term, int page) throws Exception {
        return library.list("", term, page).toString();
    }

    public String detail(String id) throws Exception {
        return library.detail(id).toString();
    }

    /**
     * Parses {@code [itemId, mediaSourceId]} from an Emby {@code /Videos/{itemId}/stream?...}
     * episode URL, or returns {@code null} when {@code rawUrl} is not an Emby video stream URL.
     */
    static String[] extractEmbyItemAndSourceId(String rawUrl) {
        if (rawUrl == null || rawUrl.trim().isEmpty()) return null;
        try {
            URI uri = new URI(rawUrl.trim());
            String path = uri.getPath();
            if (path == null) return null;
            int idx = path.indexOf("/Videos/");
            if (idx < 0) return null;
            String rest = path.substring(idx + "/Videos/".length());
            int slash = rest.indexOf('/');
            if (slash < 1) return null;
            String itemId = rest.substring(0, slash).trim();
            if (!itemId.matches("[a-zA-Z0-9_-]+")) return null;
            String sourceId = itemId;
            String query = uri.getRawQuery();
            if (query != null && !query.isEmpty()) {
                for (String pair : query.split("&")) {
                    int eq = pair.indexOf('=');
                    if (eq <= 0) continue;
                    String k = URLDecoder.decode(pair.substring(0, eq), "UTF-8");
                    if ("MediaSourceId".equalsIgnoreCase(k)) {
                        String v = URLDecoder.decode(pair.substring(eq + 1), "UTF-8").trim();
                        if (!v.isEmpty()) sourceId = v;
                        break;
                    }
                }
            }
            return new String[] {itemId, sourceId};
        } catch (Throwable ignored) {
            return null;
        }
    }

    /**
     * Returns whether an Emby/Jellyfin {@code MediaStreams} entry describes a Dolby Vision Profile
     * 5 (IPT-PQ-C2, no HDR10/HLG/SDR compatible base layer) video stream.
     */
    static boolean isEmbyVideoStreamDolbyVisionProfile5(JSONObject stream) {
        if (stream == null) return false;
        String type = stream.optString("Type", "").trim();
        if (!type.isEmpty() && !"Video".equalsIgnoreCase(type)) return false;

        int dvProfile = stream.optInt("DvProfile", -1);
        if (dvProfile < 0) dvProfile = stream.optInt("DolbyVisionProfile", -1);
        if (dvProfile < 0) dvProfile = stream.optInt("VideoDoViProfile", -1);
        if (dvProfile == 5) return true;
        if (dvProfile > 0) return false;

        String extSub =
                stream.optString("ExtendedVideoSubType", "").trim().toUpperCase(Locale.ROOT);
        if (!extSub.isEmpty()) {
            if (extSub.contains("DOVIPROFILE5")
                    || extSub.contains("PROFILE5")
                    || "DOVI5".equals(extSub)) {
                return true;
            }
            if (extSub.contains("DOVIPROFILE7")
                    || extSub.contains("DOVIPROFILE8")
                    || extSub.contains("DOVIPROFILE4")
                    || extSub.contains("HDR10")
                    || extSub.contains("HLG")
                    || extSub.contains("SDR")) {
                return false;
            }
        }

        int compatId = stream.optInt("DvBlSignalCompatibilityId", -1);
        if (compatId == 1 || compatId == 2 || compatId == 4) {
            // Explicit HDR10 / SDR / HLG base-layer compatibility (Profile 8.1/8.2/8.4).
            return false;
        }

        String rangeType = stream.optString("VideoRangeType", "").trim().toUpperCase(Locale.ROOT);
        if (!rangeType.isEmpty()) {
            if ("DOVI".equals(rangeType)
                    || "DOLBYVISION".equals(rangeType)
                    || "DV".equals(rangeType)) {
                return true;
            }
            if (rangeType.contains("HDR10")
                    || rangeType.contains("HLG")
                    || rangeType.contains("SDR")
                    || rangeType.contains("WITH")) {
                return false;
            }
        }

        StringBuilder meta = new StringBuilder();
        for (String key :
                new String[] {
                    "VideoDoViTitle",
                    "DisplayTitle",
                    "Title",
                    "CodecTag",
                    "Profile",
                    "ExtendedVideoType",
                    "ExtendedVideoSubTypeDescription"
                }) {
            String val = stream.optString(key, "").trim();
            if (!val.isEmpty()) meta.append(' ').append(val);
        }
        String joined = meta.toString();
        String joinedLower = joined.toLowerCase(Locale.ROOT);
        if (DV_P5_TEXT_PATTERN.matcher(joined).find()) {
            return true;
        }
        if (joinedLower.contains("hdr10")
                || joinedLower.contains("hlg")
                || joinedLower.contains("profile 8")
                || joinedLower.contains("profile 7")
                || joinedLower.contains("profile 4")) {
            return false;
        }

        String codec = stream.optString("Codec", "").trim().toLowerCase(Locale.ROOT);
        String range = stream.optString("VideoRange", "").trim().toUpperCase(Locale.ROOT);
        String codecTag = stream.optString("CodecTag", "").trim().toLowerCase(Locale.ROOT);
        String colorTransfer =
                stream.optString("ColorTransfer", "").trim().toLowerCase(Locale.ROOT);
        String colorSpace = stream.optString("ColorSpace", "").trim().toLowerCase(Locale.ROOT);
        boolean mentionsDolbyVision =
                "DOVI".equals(range)
                        || "DOLBYVISION".equals(range)
                        || "DOLBY VISION".equals(range)
                        || joinedLower.contains("dolby vision");
        boolean hasHdrBaseVui =
                colorTransfer.contains("smpte2084")
                        || colorTransfer.contains("arib-std-b67")
                        || colorTransfer.contains("hlg")
                        || colorSpace.contains("bt2020");
        boolean hevcOrDvCodec =
                codec.isEmpty()
                        || "hevc".equals(codec)
                        || "h265".equals(codec)
                        || codecTag.startsWith("dvhe")
                        || codecTag.startsWith("dvh1");
        // Emby 4.x emits VideoRange="DolbyVision" with empty CodecTag/ColorSpace/ColorTransfer
        // for IPT-PQ-C2 Profile 5 HEVC tracks (no HDR10/BT.2020 VUI).
        return mentionsDolbyVision && !hasHdrBaseVui && hevcOrDvCodec;
    }

    static boolean isMediaSourceDolbyVisionProfile5(JSONObject source) {
        if (source == null) return false;
        JSONArray streams = source.optJSONArray("MediaStreams");
        if (streams == null) return false;
        for (int i = 0; i < streams.length(); i++) {
            JSONObject stream = streams.optJSONObject(i);
            if (isEmbyVideoStreamDolbyVisionProfile5(stream)) return true;
        }
        return false;
    }

    private boolean probeDolbyVisionProfile5(String episodeUrl) {
        if (appContext == null || siteApi.isEmpty()) return false;
        String[] parsed = extractEmbyItemAndSourceId(episodeUrl);
        if (parsed == null) return false;
        String itemId = parsed[0];
        String wantedSourceId = parsed[1];
        String cacheKey = siteApi + "|" + itemId + "|" + wantedSourceId;
        Boolean cached = DV_P5_CACHE.get(cacheKey);
        if (cached != null) return cached.booleanValue();

        boolean isDv5 = false;
        boolean probeCompleted = false;
        for (int attempt = 0; attempt < 2 && !probeCompleted; attempt++) {
            HttpURLConnection conn = null;
            try {
                String rawSession =
                        appContext.getSharedPreferences("emby.accounts", 0).getString(siteApi, "");
                if (rawSession == null || rawSession.trim().isEmpty()) return false;
                JSONObject sess = new JSONObject(rawSession);
                String rawBase = sess.optString("base", "").trim().replaceAll("/+$", "");
                boolean bareRoot = sess.optBoolean("bareRoot", false);
                String base =
                        (!bareRoot && !rawBase.toLowerCase(Locale.US).endsWith("/emby"))
                                ? (rawBase + "/emby")
                                : rawBase;
                String user = sess.optString("user", "").trim();
                String token = sess.optString("token", "").trim();
                String device = sess.optString("device", "marco-tv").trim();
                if (base.isEmpty() || user.isEmpty() || token.isEmpty()) return false;

                String probeUrl =
                        base + "/Users/" + user + "/Items/" + itemId + "?Fields=MediaSources";
                String authHeader =
                        "MediaBrowser Client=\"Marco Movie\", Device=\"Android\", DeviceId=\""
                                + device
                                + "\", Version=\"1.0.0\", Token=\""
                                + token
                                + "\"";
                conn = (HttpURLConnection) new URL(probeUrl).openConnection();
                conn.setInstanceFollowRedirects(false);
                conn.setConnectTimeout(6000);
                conn.setReadTimeout(10000);
                conn.setRequestProperty("Authorization", authHeader);
                conn.setRequestProperty("X-Emby-Authorization", authHeader);
                conn.setRequestProperty("X-Emby-Token", token);
                conn.setRequestProperty("Accept", "application/json");
                int code = conn.getResponseCode();
                if (code >= 200 && code < 300) {
                    ByteArrayOutputStream out = new ByteArrayOutputStream();
                    byte[] buf = new byte[4096];
                    try (InputStream in = conn.getInputStream()) {
                        int n;
                        while ((n = in.read(buf)) != -1 && out.size() < 512 * 1024) {
                            out.write(buf, 0, n);
                        }
                    }
                    JSONObject item = new JSONObject(out.toString("UTF-8"));
                    JSONArray sources = item.optJSONArray("MediaSources");
                    JSONObject matched = null;
                    if (sources != null) {
                        for (int i = 0; i < sources.length(); i++) {
                            JSONObject cand = sources.optJSONObject(i);
                            if (cand != null && wantedSourceId.equals(cand.optString("Id"))) {
                                matched = cand;
                                break;
                            }
                        }
                        if (matched == null && sources.length() > 0) {
                            matched = sources.optJSONObject(0);
                        }
                    }
                    isDv5 = isMediaSourceDolbyVisionProfile5(matched);
                    probeCompleted = true;
                    if (matched != null) {
                        JSONArray streams = matched.optJSONArray("MediaStreams");
                        if (streams != null) {
                            for (int i = 0; i < streams.length(); i++) {
                                JSONObject st = streams.optJSONObject(i);
                                if (st != null && "Video".equalsIgnoreCase(st.optString("Type"))) {
                                    AppLog.i(
                                            "EmbyEngine",
                                            "videoProbe item="
                                                    + itemId
                                                    + " codec="
                                                    + st.optString("Codec")
                                                    + " tag="
                                                    + st.optString("CodecTag")
                                                    + " range="
                                                    + st.optString("VideoRange")
                                                    + " rangeType="
                                                    + st.optString("VideoRangeType")
                                                    + " ext="
                                                    + st.optString("ExtendedVideoType")
                                                    + "/"
                                                    + st.optString("ExtendedVideoSubType")
                                                    + " dvProf="
                                                    + st.optInt(
                                                            "DvProfile",
                                                            st.optInt("DolbyVisionProfile", -1))
                                                    + " color="
                                                    + st.optString("ColorSpace")
                                                    + "/"
                                                    + st.optString("ColorTransfer")
                                                    + " dv5="
                                                    + isDv5);
                                    break;
                                }
                            }
                        }
                    }
                } else {
                    probeCompleted = true;
                }
            } catch (Throwable err) {
                if (attempt == 1) {
                    AppLog.w("EmbyEngine", "videoProbe skipped: " + err.getClass().getSimpleName());
                    return false;
                }
            } finally {
                if (conn != null) conn.disconnect();
            }
        }
        if (!probeCompleted) return false;
        if (DV_P5_CACHE.size() >= DV_PROBE_CACHE_MAX) {
            DV_P5_CACHE.clear();
        }
        DV_P5_CACHE.put(cacheKey, Boolean.valueOf(isDv5));
        return isDv5;
    }

    private JSONObject resolveForcedTranscode(String episodeUrl) throws Exception {
        if (appContext == null || siteApi.isEmpty()) return null;
        String[] parsed = extractEmbyItemAndSourceId(episodeUrl);
        if (parsed == null) return null;
        String itemId = parsed[0];
        String wantedSourceId = parsed[1];
        String rawSession =
                appContext.getSharedPreferences("emby.accounts", 0).getString(siteApi, "");
        if (rawSession == null || rawSession.trim().isEmpty()) return null;
        JSONObject sess = new JSONObject(rawSession);
        String rawBase = sess.optString("base", "").trim().replaceAll("/+$", "");
        boolean bareRoot = sess.optBoolean("bareRoot", false);
        String base =
                (!bareRoot && !rawBase.toLowerCase(Locale.US).endsWith("/emby"))
                        ? (rawBase + "/emby")
                        : rawBase;
        String user = sess.optString("user", "").trim();
        String token = sess.optString("token", "").trim();
        String device = sess.optString("device", "marco-tv").trim();
        if (base.isEmpty() || user.isEmpty() || token.isEmpty()) return null;

        JSONObject profile =
                new JSONObject()
                        .put("Name", "Marco Movie TV SDR")
                        .put("MaxStreamingBitrate", 40000000)
                        .put("DirectPlayProfiles", new JSONArray())
                        .put(
                                "TranscodingProfiles",
                                new JSONArray()
                                        .put(
                                                new JSONObject()
                                                        .put("Type", "Video")
                                                        .put("Container", "ts")
                                                        .put("Protocol", "hls")
                                                        .put("VideoCodec", "h264")
                                                        .put("AudioCodec", "aac")
                                                        .put("Context", "Streaming")
                                                        .put("MaxAudioChannels", "2")
                                                        .put("MinSegments", 1)));
        JSONObject body =
                new JSONObject()
                        .put("UserId", user)
                        .put("IsPlayback", true)
                        .put("AutoOpenLiveStream", false)
                        .put("EnableDirectPlay", false)
                        .put("EnableDirectStream", false)
                        .put("EnableTranscoding", true)
                        .put("AllowVideoStreamCopy", false)
                        .put("MaxStreamingBitrate", 40000000)
                        .put("DeviceProfile", profile);
        if (!wantedSourceId.equals(itemId)) body.put("MediaSourceId", wantedSourceId);

        String endpoint = base + "/Items/" + itemId + "/PlaybackInfo";
        String authHeader =
                "MediaBrowser Client=\"Marco Movie\", Device=\"Android\", DeviceId=\""
                        + device
                        + "\", Version=\"1.0.0\", Token=\""
                        + token
                        + "\"";
        HttpURLConnection conn = (HttpURLConnection) new URL(endpoint).openConnection();
        try {
            conn.setInstanceFollowRedirects(false);
            conn.setConnectTimeout(6000);
            conn.setReadTimeout(10000);
            conn.setRequestMethod("POST");
            conn.setRequestProperty("Authorization", authHeader);
            conn.setRequestProperty("X-Emby-Authorization", authHeader);
            conn.setRequestProperty("X-Emby-Token", token);
            conn.setRequestProperty("Accept", "application/json");
            conn.setRequestProperty("Content-Type", "application/json; charset=utf-8");
            conn.setDoOutput(true);
            try (java.io.OutputStream os = conn.getOutputStream()) {
                os.write(body.toString().getBytes("UTF-8"));
            }
            int code = conn.getResponseCode();
            if (code < 200 || code >= 300) {
                AppLog.i("EmbyEngine", "dv5 forced-transcode http=" + code);
                return null;
            }
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[4096];
            try (InputStream in = conn.getInputStream()) {
                int n;
                while ((n = in.read(buf)) != -1 && out.size() < 1024 * 1024) {
                    out.write(buf, 0, n);
                }
            }
            JSONObject info = new JSONObject(out.toString("UTF-8"));
            JSONArray sources = info.optJSONArray("MediaSources");
            JSONObject source = null;
            if (sources != null) {
                for (int i = 0; i < sources.length(); i++) {
                    JSONObject cand = sources.optJSONObject(i);
                    if (cand != null && wantedSourceId.equals(cand.optString("Id"))) {
                        source = cand;
                        break;
                    }
                }
                if (source == null && sources.length() > 0) source = sources.optJSONObject(0);
            }
            if (source == null) return null;
            boolean supportsTranscode = source.optBoolean("SupportsTranscoding", false);
            String transRel = source.optString("TranscodingUrl", "").trim();
            String playSessionId = info.optString("PlaySessionId", "").trim();
            String sourceId = source.optString("Id", wantedSourceId).trim();
            AppLog.i(
                    "EmbyEngine",
                    "dv5 forced-transcode supportsTranscode="
                            + supportsTranscode
                            + " hasUrl="
                            + !transRel.isEmpty());
            if (!supportsTranscode || transRel.isEmpty() || playSessionId.isEmpty()) {
                return null;
            }
            URI server = new URI(base);
            URI target = new URL(new URL(base + "/"), transRel).toURI().normalize();
            String prefix = server.getPath() + "/Videos/";
            if (!server.getScheme().equalsIgnoreCase(target.getScheme())
                    || !server.getAuthority().equalsIgnoreCase(target.getAuthority())
                    || target.getUserInfo() != null
                    || !target.getPath().startsWith(prefix)) {
                return null;
            }
            java.util.Map<String, String> params = new java.util.LinkedHashMap<>();
            String rawQuery = target.getRawQuery();
            if (rawQuery != null && !rawQuery.isEmpty()) {
                for (String entry : rawQuery.split("&")) {
                    String[] pair = entry.split("=", 2);
                    String k = URLDecoder.decode(pair[0], "UTF-8");
                    if (k.equalsIgnoreCase("api_key") || k.equalsIgnoreCase("x-emby-token")) {
                        continue;
                    }
                    params.put(k, pair.length == 2 ? URLDecoder.decode(pair[1], "UTF-8") : "");
                }
            }
            params.put("MediaSourceId", sourceId);
            params.put("PlaySessionId", playSessionId);
            params.put("DeviceId", device);
            StringBuilder qs = new StringBuilder();
            for (java.util.Map.Entry<String, String> e : params.entrySet()) {
                if (qs.length() > 0) qs.append('&');
                qs.append(java.net.URLEncoder.encode(e.getKey(), "UTF-8"))
                        .append('=')
                        .append(java.net.URLEncoder.encode(e.getValue(), "UTF-8"));
            }
            String cleanBase =
                    new URI(target.getScheme(), target.getAuthority(), target.getPath(), null, null)
                            .toString();
            String finalUrl = cleanBase + "?" + qs;
            JSONObject metadata =
                    new JSONObject()
                            .put("ItemId", itemId)
                            .put("MediaSourceId", sourceId)
                            .put("PlaySessionId", playSessionId)
                            .put("PlayMethod", "Transcode")
                            .put("CanSeek", true);
            return new JSONObject()
                    .put("parse", 0)
                    .put("url", finalUrl)
                    .put("header", new JSONObject().put("X-Emby-Token", token))
                    .put("embySession", metadata);
        } finally {
            conn.disconnect();
        }
    }

    public String player(String flag, String id) throws Exception {
        boolean lacksNativeDv5 =
                appContext != null
                        && !DecoderRenderersFactory.hasNativeDolbyVisionProfile5Decoder(appContext);
        if (lacksNativeDv5 && probeDolbyVisionProfile5(id)) {
            try {
                JSONObject forced = resolveForcedTranscode(id);
                if (forced != null) {
                    forced.put("_dvProfile5Detected", true);
                    forced.put("_embyTranscodeFallback", true);
                    forced.put("_mpvFallback", true);
                    return forced.toString();
                }
            } catch (Throwable err) {
                AppLog.w("EmbyEngine", "dv5 forced transcode failed", err);
            }
            try {
                JSONObject legacy = library.resolve(id, true);
                JSONObject session = legacy.optJSONObject("embySession");
                String method = session != null ? session.optString("PlayMethod", "") : "";
                AppLog.i("EmbyEngine", "dv5 pre-route legacy PlayMethod=" + method);
                if ("Transcode".equalsIgnoreCase(method)) {
                    legacy.put("_dvProfile5Detected", true);
                    legacy.put("_embyTranscodeFallback", true);
                    legacy.put("_mpvFallback", true);
                    return legacy.toString();
                }
            } catch (Throwable err) {
                AppLog.w("EmbyEngine", "dv5 legacy transcode unavailable", err);
            }
            JSONObject direct = library.resolve(id, false);
            direct.put("_dvProfile5Detected", true);
            direct.put("_embyTranscodeUnavailable", true);
            direct.put("_dvGlToneMap", true);
            return direct.toString();
        }
        return library.resolve(id, false).toString();
    }

    String playerLegacy(String id) throws Exception {
        try {
            JSONObject forced = resolveForcedTranscode(id);
            if (forced != null) return forced.toString();
        } catch (Throwable err) {
            AppLog.w("EmbyEngine", "playerLegacy forced transcode failed", err);
        }
        return library.resolve(id, true).toString();
    }

    public boolean requiresExternalRuntime() {
        return false;
    }
}
