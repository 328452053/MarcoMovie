// Copyright (C) 2026 Pilipala
// SPDX-License-Identifier: GPL-3.0-only
package com.pilipala.marcomovie;

import java.io.Closeable;
import java.io.InputStream;
import java.io.IOException;
import java.net.HttpURLConnection;
import java.net.URI;
import java.net.URL;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Small, bounded random-access reader for public, seekable progressive media. */
final class TvPreviewRangeFile implements Closeable {
    private static final int DEFAULT_BLOCK = 96 * 1024;
    private static final int PLAYBACK_BLOCK = 256 * 1024;
    private static final Pattern RANGE =
            Pattern.compile("bytes (\\d+)-(\\d+)/(\\d+)", Pattern.CASE_INSENSITIVE);
    private URL url;
    private final Map<String, String> playbackHeaders;
    private final Budget budget;
    private final Pages pages;
    private byte[] bytes = new byte[0];
    private long first, length = -1;
    private String validator;
    private int requests;
    private final long deadline;

    /** Keep the MP4 header and six recent aligned blocks. Accessed only on the frame worker. */
    static final class Pages {
        final String address;
        String validator;
        long length = -1;
        byte[] first;
        final LinkedHashMap<Long, byte[]> recent = new LinkedHashMap<>(8, .75f, true);

        Pages(String address) {
            this.address = address;
        }

        byte[] get(long at) {
            return at == 0 ? first : recent.get(at);
        }

        void put(long at, byte[] bytes, int blockSize) {
            if (at == 0) first = bytes;
            else if (blockSize > 0 && at % blockSize == 0) {
                recent.put(at, bytes);
                if (recent.size() > 6) recent.remove(recent.keySet().iterator().next());
            }
        }
    }

    static final class Budget {
        private static final java.util.concurrent.Executor DISCONNECT =
                java.util.concurrent.Executors.newSingleThreadExecutor(
                        task -> {
                            Thread thread = new Thread(task, "tv-preview-disconnect");
                            thread.setDaemon(true);
                            return thread;
                        });
        final String userAgent;
        final boolean seekHls;
        final boolean playbackMode;
        final boolean followRedirects;
        final int blockSize;
        final int maxRequests;
        final int timeoutMs;
        final long deadlineMs;
        final Map<String, String> playbackHeaders;
        private volatile int available = 4 * 1024 * 1024;
        private volatile boolean cancelled;
        private HttpURLConnection current;
        Pages sharedPages;

        Budget() {
            this(null);
        }

        Budget(String userAgent) {
            this(userAgent, false);
        }

        Budget(String userAgent, boolean seekHls) {
            this(
                    userAgent,
                    seekHls,
                    false,
                    false,
                    4 * 1024 * 1024,
                    DEFAULT_BLOCK,
                    12,
                    1500,
                    3000L,
                    java.util.Collections.emptyMap(),
                    null);
        }

        private Budget(
                String userAgent,
                boolean seekHls,
                boolean playbackMode,
                boolean followRedirects,
                int budgetBytes,
                int blockSize,
                int maxRequests,
                int timeoutMs,
                long deadlineMs,
                Map<String, String> playbackHeaders,
                Pages sharedPages) {
            this.userAgent = userAgent;
            this.seekHls = seekHls;
            this.playbackMode = playbackMode;
            this.followRedirects = followRedirects;
            this.available = budgetBytes;
            this.blockSize = blockSize;
            this.maxRequests = maxRequests;
            this.timeoutMs = timeoutMs;
            this.deadlineMs = deadlineMs;
            this.playbackHeaders =
                    playbackHeaders == null ? java.util.Collections.emptyMap() : playbackHeaders;
            this.sharedPages = sharedPages;
        }

        static Budget forPlayback(
                String userAgent,
                boolean seekHls,
                Map<String, String> headers,
                Pages reusedPages) {
            return new Budget(
                    userAgent,
                    seekHls,
                    true,
                    true,
                    10 * 1024 * 1024,
                    PLAYBACK_BLOCK,
                    24,
                    3000,
                    5500L,
                    headers,
                    reusedPages);
        }

        boolean active() {
            return !cancelled && available > 0;
        }

        boolean cancelled() {
            return cancelled;
        }

        synchronized void attach(HttpURLConnection connection) throws IOException {
            if (cancelled) throw new IOException("Preview cancelled");
            current = connection;
        }

        synchronized void detach(HttpURLConnection connection) {
            if (current == connection) current = null;
        }

        synchronized void cancel() {
            cancelled = true;
            HttpURLConnection pending = current;
            current = null;
            if (pending != null) DISCONNECT.execute(pending::disconnect);
        }

        void charge(int bytes) throws IOException {
            if (cancelled || bytes > available) throw new IOException("Preview budget exhausted");
            available -= bytes;
        }
    }

    TvPreviewRangeFile(URL url, Budget budget) {
        this(url, budget, java.util.Collections.emptyMap());
    }

    TvPreviewRangeFile(URL url, Budget budget, Map<String, String> playbackHeaders) {
        this.playbackHeaders = playbackHeaders;
        this.url = url;
        this.budget = budget;
        this.deadline = System.nanoTime() + budget.deadlineMs * 1_000_000L;
        String address = url.toExternalForm();
        Pages shared = budget.sharedPages;
        pages = shared != null && address.equals(shared.address) ? shared : new Pages(address);
        length = pages.length;
        validator = pages.validator;
    }

    static boolean isPublicFile(String address, Map<String, String> headers) {
        if (address == null) return false;
        if (headers != null)
            for (String name : headers.keySet()) {
                if (!"User-Agent".equalsIgnoreCase(name) && !"Accept".equalsIgnoreCase(name))
                    return false;
            }
        try {
            URI uri = URI.create(address);
            String path = uri.getPath().toLowerCase(Locale.ROOT);
            return ("http".equalsIgnoreCase(uri.getScheme())
                            || "https".equalsIgnoreCase(uri.getScheme()))
                    && uri.getHost() != null
                    && uri.getUserInfo() == null
                    && uri.getRawQuery() == null
                    && uri.getRawFragment() == null
                    && (path.endsWith(".mp4") || path.endsWith(".m4v"))
                    && !path.contains("/proxy/")
                    && !path.contains("/stream/");
        } catch (RuntimeException e) {
            return false;
        }
    }

    // Called only for the URL selected by an active, unprotected playback session.
    static boolean isPlaybackFile(String address) {
        try {
            URI uri = URI.create(address);
            String path = uri.getPath().toLowerCase(Locale.ROOT);
            return ("http".equalsIgnoreCase(uri.getScheme())
                            || "https".equalsIgnoreCase(uri.getScheme()))
                    && uri.getHost() != null
                    && uri.getUserInfo() == null
                    && uri.getRawFragment() == null
                    && (path.endsWith(".mp4") || path.endsWith(".m4v") || path.endsWith(".mkv"));
        } catch (RuntimeException invalid) {
            return false;
        }
    }

    /**
     * Broader eligibility for an active VOD playback URL (including Emby /Videos/.../stream,
     * netdisk direct download links, AList, and local proxy streams without a literal .mp4 suffix).
     */
    static boolean isPlaybackMedia(String address, String declaredMime) {
        if (isPlaybackFile(address)) return true;
        if (address == null || address.isEmpty()) return false;
        try {
            URI uri = URI.create(address);
            String scheme = uri.getScheme();
            if (!("http".equalsIgnoreCase(scheme) || "https".equalsIgnoreCase(scheme))
                    || uri.getHost() == null
                    || uri.getUserInfo() != null) {
                return false;
            }
            String path = uri.getPath() == null ? "" : uri.getPath().toLowerCase(Locale.ROOT);
            if (path.endsWith(".m3u8") || path.endsWith(".mpd") || path.endsWith(".ism")) {
                return false;
            }
            String mime = declaredMime == null ? "" : declaredMime.toLowerCase(Locale.ROOT);
            if (mime.contains("mpegurl") || mime.contains("dash+xml")) return false;
            if (path.endsWith(".mov")
                    || path.endsWith(".webm")
                    || path.endsWith(".ts")
                    || path.endsWith(".flv")
                    || path.endsWith(".avi")) {
                return true;
            }
            if (mime.startsWith("video/")
                    || "application/octet-stream".equals(mime)
                    || path.contains("/stream")
                    || path.contains("/proxy")
                    || path.contains("/download")
                    || path.contains("/file/")
                    || path.contains("/videos/")) {
                return true;
            }
            // Active VOD URLs from cloud drives/CDNs often omit file extensions on the path.
            return true;
        } catch (RuntimeException invalid) {
            return false;
        }
    }

    long size() throws IOException {
        if (budget.cancelled) throw new IOException("Cancelled");
        if (length < 0) fetch(0);
        return length;
    }

    int read(long position, byte[] dest, int offset, int count) throws IOException {
        if (position < 0 || offset < 0 || count < 0 || count > dest.length - offset)
            throw new IOException("Bad range");
        if (budget.cancelled) throw new IOException("Cancelled");
        if (count == 0) return 0;
        if (length >= 0 && position >= length) return -1;
        if (position < first || position - first >= bytes.length) {
            int blockSize = budget.blockSize;
            long base = position - position % blockSize;
            byte[] page = pages.get(base);
            if (page != null && position - base < page.length) {
                first = base;
                bytes = page;
            } else {
                fetch(page == null ? base : position);
                if (position >= length) return -1;
                // Some servers honor Range with fewer bytes than requested.
                if (position - first >= bytes.length) fetch(position);
            }
        }
        int start = (int) (position - first);
        int n = Math.min(count, bytes.length - start);
        System.arraycopy(bytes, start, dest, offset, n);
        return n;
    }

    private void fetch(long at) throws IOException {
        if (System.nanoTime() > deadline || !budget.active() || ++requests > budget.maxRequests)
            throw new IOException("Preview budget exhausted");
        int limit = Math.min(budget.blockSize, budget.available);
        long end = at + limit - 1;
        if (length >= 0) end = Math.min(end, length - 1);
        URL targetUrl = url;
        int hops = 0;
        while (true) {
            HttpURLConnection con = (HttpURLConnection) targetUrl.openConnection();
            try {
                budget.attach(con);
                con.setConnectTimeout(budget.timeoutMs);
                con.setReadTimeout(budget.timeoutMs);
                con.setInstanceFollowRedirects(false);
                con.setUseCaches(false);
                for (Map.Entry<String, String> entry : playbackHeaders.entrySet()) {
                    String name = entry.getKey();
                    if ("User-Agent".equalsIgnoreCase(name)
                            || "Referer".equalsIgnoreCase(name)
                            || "Origin".equalsIgnoreCase(name)
                            || "Authorization".equalsIgnoreCase(name)
                            || "Cookie".equalsIgnoreCase(name)
                            || "Accept".equalsIgnoreCase(name)
                            || (budget.playbackMode
                                    && ("X-Emby-Token".equalsIgnoreCase(name)
                                            || "X-MediaBrowser-Token".equalsIgnoreCase(name)))) {
                        con.setRequestProperty(name, entry.getValue());
                    }
                }
                con.setRequestProperty("Range", "bytes=" + at + "-" + end);
                con.setRequestProperty("Accept-Encoding", "identity");
                if (budget.userAgent != null) con.setRequestProperty("User-Agent", budget.userAgent);
                if (validator != null && !budget.playbackMode)
                    con.setRequestProperty("If-Range", validator);
                int status = con.getResponseCode();
                if (budget.followRedirects
                        && hops < 4
                        && (status == 301
                                || status == 302
                                || status == 303
                                || status == 307
                                || status == 308)) {
                    String loc = con.getHeaderField("Location");
                    if (loc == null || loc.trim().isEmpty())
                        throw new IOException("Range unavailable");
                    URL nextUrl = new URL(targetUrl, loc.trim());
                    String proto = nextUrl.getProtocol();
                    if (!("http".equalsIgnoreCase(proto) || "https".equalsIgnoreCase(proto))
                            || nextUrl.getUserInfo() != null) {
                        throw new IOException("Unsafe redirect");
                    }
                    targetUrl = nextUrl;
                    url = nextUrl;
                    hops++;
                    continue;
                }
                if (status != 206) throw new IOException("Range unavailable");
                String range = con.getHeaderField("Content-Range");
                String coding = con.getHeaderField("Content-Encoding");
                Matcher m = RANGE.matcher(range != null ? range : "");
                if (!m.matches() || (coding != null && !"identity".equalsIgnoreCase(coding)))
                    throw new IOException("Invalid range");
                long start = Long.parseLong(m.group(1)),
                        last = Long.parseLong(m.group(2)),
                        total = Long.parseLong(m.group(3));
                if (start != at
                        || last < at
                        || last > end
                        || total <= last
                        || (length >= 0 && length != total))
                    throw new IOException("Inconsistent range");
                String etag = con.getHeaderField("ETag");
                String version =
                        etag != null && !etag.startsWith("W/")
                                ? etag
                                : con.getHeaderField("Last-Modified");
                if (!budget.playbackMode
                        && length >= 0
                        && (validator == null ? version != null : !validator.equals(version)))
                    throw new IOException("Media changed");
                if (validator == null) validator = version;
                byte[] part = new byte[(int) (last - start + 1)];
                budget.available -= part.length;
                try (InputStream input = con.getInputStream()) {
                    int received = 0;
                    while (received < part.length) {
                        if (budget.cancelled || System.nanoTime() > deadline)
                            throw new IOException("Preview expired");
                        int n = input.read(part, received, part.length - received);
                        if (n <= 0) throw new IOException("Truncated preview range");
                        received += n;
                    }
                }
                length = total;
                first = at;
                bytes = part;
                pages.put(at, part, budget.blockSize);
                // Without an entity validator only reuse pages inside this retriever unless in
                // active playback mode for the same session.
                if (validator != null || budget.playbackMode) {
                    pages.validator = validator;
                    pages.length = total;
                    budget.sharedPages = pages;
                }
                return;
            } catch (NumberFormatException malformed) {
                throw new IOException("Invalid range", malformed);
            } finally {
                budget.detach(con);
                con.disconnect();
            }
        }
    }

    @Override
    public void close() {
        bytes = new byte[0];
    }
}
