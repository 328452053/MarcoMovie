package com.pilipala.marcomovie;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.Arrays;
import java.util.Collections;

/** Offline checks go through the same CMS parser and metadata bindings as the TV detail page. */
public final class TvEpisodeMetadataChecks {
    private static void expect(boolean condition, String reason) {
        if (!condition) throw new AssertionError(reason);
    }

    private static Cms.Video parse(JSONObject video) throws Exception {
        return Cms.listing(new JSONObject().put("list", new JSONArray().put(video)).toString())
                .videos
                .get(0);
    }

    private static JSONObject row(String label, String url) throws Exception {
        return new JSONObject().put("name", label).put("url", url);
    }

    private static JSONObject lane(JSONArray items) throws Exception {
        return new JSONObject().put("from", "TV").put("urls", items);
    }

    private static int[] numbers(String name) {
        Cms.Episode ep = new Cms.Episode();
        ep.name = name;
        ep.url = "https://media.test/v.mp4";
        TvSeriesScraper.ScrapedEpisode scraped =
                TvSeriesScraper.scrapeLine("作品", "TV", Collections.singletonList(ep), null)
                        .atSourceIndex(0);
        return TvEpisodeMetadata.episodeNumbers(ep, scraped);
    }

    private static void sourcePolicyTests() throws Exception {
        parsedSiteAccess();
        Cms.Site site = new Cms.Site();
        site.key = "fixture";
        site.api = "https://media.test/api";
        Cms.Episode ep = new Cms.Episode();
        ep.url = "https://media.test/show.mp4";
        String clip = "https://media.test/scene.mp4";
        ep.details = new JSONObject().put("url",ep.url).put("preview_clip_url",clip)
                .put("previewVtt","/thumbs.vtt");
        TvEpisodeStillFrame.Source found = TvEpisodeStillFrame.sourceFor(site, ep, clip, false);
        expect(found.track != null && found.track.index.getPath().equals("/thumbs.vtt")
                && found.fallback.address.equals(ep.url) && found.fallback.fallback.address.equals(clip),
                "declared same-origin images, then the episode itself, then its distinct declared clip");
        ep.details.put("previewVtt","https://foreign.test/track.vtt");
        expect(TvEpisodeStillFrame.sourceFor(site, ep, clip, false).address.equals(ep.url),
                "an unrelated image track cannot replace an episode frame");
        ep.url = "https://media.test/show.m3u8";
        expect(TvEpisodeStillFrame.sourceFor(site, ep, clip, false).address.equals(clip)
                && TvEpisodeStillFrame.sourceFor(site, ep, "https://media.test/other.mp4", false)==null,
                "only the declared short source can supply a frame for unsupported progressive media");
        ep.url = "https://media.test/show.mp4";
        ep.details = new JSONObject();
        expect(TvEpisodeStillFrame.sourceFor(site, ep, "", true)==null,
                "private playback never opens remote media for a card");
        ep.headers.put("Cookie","test");
        expect(TvEpisodeStillFrame.sourceFor(site, ep, "", false)==null,"authenticated episodes remain untouched");
        ep.headers.clear();
        site.headers.put("Referer","https://media.test/");
        expect(TvEpisodeStillFrame.sourceFor(site, ep, "", false)==null,"custom source headers are not replayed");
        site.headers.clear();
        site.requiresParser = true;
        expect(TvEpisodeStillFrame.sourceFor(site, ep, "", false)==null,"a card never invokes a player resolver");
        site.requiresParser = false;
        for (JSONObject flag : java.util.Arrays.asList(new JSONObject().put("drm","widevine"),
                new JSONObject().put("media",new JSONObject().put("drmLicenseUrl","license")),
                new JSONObject().put("live",true),new JSONObject().put("header",new JSONObject().put("Cookie","test")))) {
            ep.details = flag;
            expect(TvEpisodeStillFrame.sourceFor(site, ep, "", false)==null,"protected, live and header-bound rows are excluded");
        }
        ep.details = new JSONObject();
        for (String unsupported : Arrays.asList("https://media.test/v.mp4?token=test","https://media.test/v.m3u8",
                "https://media.test/proxy/v.mp4","content://cloud.provider/video/1")) {
            ep.url = unsupported;
            expect(TvEpisodeStillFrame.sourceFor(site, ep, "", false)==null,"no implicit fetch for "+unsupported);
        }
        ep.url = "/sdcard/Movies/Film.mkv";
        expect(TvEpisodeStillFrame.sourceFor(site, ep, "", true).local,"existing regular local video is eligible");
        cancelledStoryboardRead(site);
    }

    private static void parsedSiteAccess() throws Exception {
        String host = "http://127.0.0.1:18767";
        JSONObject config =
                new JSONObject()
                        .put(
                                "sites",
                                new JSONArray()
                                        .put(
                                                new JSONObject()
                                                        .put("key", "fixture")
                                                        .put("name", "观测站")
                                                        .put("type", 4)
                                                        .put("api", host + "/api")));
        Cms.Site site = Cms.parseConfig(config.toString(), host + "/config.json").sites.get(0);
        expect(
                site.headers.size() == 1 && Cms.USER_AGENT.equals(site.headers.get("User-Agent")),
                "normal configuration parsing supplies the application User-Agent");
        JSONObject ua = new JSONObject().put("user-agent", Cms.USER_AGENT);
        JSONArray episodes =
                new JSONArray()
                        .put(row("第1集", host + "/ridge.mp4").put("headers", ua))
                        .put(
                                row("第2集", host + "/ridge.m3u8")
                                        .put("previewVtt", "ridge.vtt")
                                        .put(
                                                "media",
                                                new JSONObject().put("header", ua.toString())));
        Cms.Line line =
                parse(
                                new JSONObject()
                                        .put("vod_id", "real-config")
                                        .put("vod_name", "观测手记")
                                        .put("vod_play_list", new JSONArray().put(lane(episodes))))
                        .lines
                        .get(0);
        Cms.Episode mp4 = line.episodes.get(0), hls = line.episodes.get(1);
        mp4.headers.put("USER-AGENT", Cms.USER_AGENT);
        TvEpisodeStillFrame.Source file = TvEpisodeStillFrame.sourceFor(site, mp4, "", false);
        TvEpisodeStillFrame.Source track = TvEpisodeStillFrame.sourceFor(site, hls, "", false);
        expect(
                file != null && file.address.equals(host + "/ridge.mp4") && file.track == null,
                "public progressive episode survives the parsed site and episode default headers");
        expect(
                track != null
                        && track.track != null
                        && track.track.index.toString().equals(host + "/ridge.vtt"),
                "public VTT survives a serialized default UA inside structured episode media");
        site.headers.put("User-Agent", "custom-profile");
        expect(
                TvEpisodeStillFrame.sourceFor(site, mp4, "", false) == null,
                "custom site agent remains excluded");
        site.headers.put("User-Agent", Cms.USER_AGENT);
        mp4.headers.put("USER-AGENT", "custom-device");
        expect(
                TvEpisodeStillFrame.sourceFor(site, mp4, "", false) == null,
                "custom episode agent remains excluded");
        hls.details
                .getJSONObject("media")
                .put(
                        "header",
                        new JSONObject()
                                .put("user-agent", Cms.USER_AGENT)
                                .put("Authorization", "test")
                                .toString());
        expect(
                TvEpisodeStillFrame.sourceFor(site, hls, "", false) == null,
                "default agent never masks nested authentication");
        hls.details.getJSONObject("media").put("header", "{bad");
        expect(
                TvEpisodeStillFrame.sourceFor(site, hls, "", false) == null,
                "malformed header data stays excluded");
    }

    private static void cancelledStoryboardRead(Cms.Site site) throws Exception {
        com.sun.net.httpserver.HttpServer server =
                com.sun.net.httpserver.HttpServer.create(
                        new java.net.InetSocketAddress("127.0.0.1", 0), 0);
        java.util.concurrent.CountDownLatch opened = new java.util.concurrent.CountDownLatch(1);
        java.util.concurrent.CountDownLatch release = new java.util.concurrent.CountDownLatch(1);
        java.util.concurrent.atomic.AtomicInteger hits =
                new java.util.concurrent.atomic.AtomicInteger();
        java.util.concurrent.atomic.AtomicReference<String> sentAgent =
                new java.util.concurrent.atomic.AtomicReference<>();
        server.createContext(
                "/bytes.mp4",
                exchange -> {
                    try {
                        if (!Cms.USER_AGENT.equals(
                                exchange.getRequestHeaders().getFirst("User-Agent"))) {
                            exchange.sendResponseHeaders(403, -1);
                            return;
                        }
                        exchange.getResponseHeaders().set("Content-Range", "bytes 0-0/1");
                        exchange.sendResponseHeaders(206, 1);
                        exchange.getResponseBody().write(1);
                    } finally {
                        exchange.close();
                    }
                });
        server.createContext(
                "/thumbs.vtt",
                exchange -> {
                    sentAgent.set(exchange.getRequestHeaders().getFirst("User-Agent"));
                    hits.incrementAndGet();
                    opened.countDown();
                    try {
                        release.await(4, java.util.concurrent.TimeUnit.SECONDS);
                    } catch (InterruptedException e) {
                        Thread.currentThread().interrupt();
                    } finally {
                        exchange.close();
                    }
                });
        server.start();
        java.util.concurrent.ExecutorService caller =
                java.util.concurrent.Executors.newSingleThreadExecutor();
        try {
            try (TvPreviewRangeFile file =
                    new TvPreviewRangeFile(
                            new java.net.URL(
                                    "http://127.0.0.1:"
                                            + server.getAddress().getPort()
                                            + "/bytes.mp4"),
                            new TvPreviewRangeFile.Budget(Cms.USER_AGENT))) {
                expect(
                        file.size() == 1,
                        "the bounded direct-file request sends the application User-Agent");
            }
            Cms.Episode ep = new Cms.Episode();
            ep.url = "http://127.0.0.1:" + server.getAddress().getPort() + "/series.m3u8";
            ep.details = new JSONObject().put("previewVtt", "thumbs.vtt");
            TvEpisodeStillFrame.Source source = TvEpisodeStillFrame.sourceFor(site, ep, "", false);
            TvEpisodeStillFrame active = new TvEpisodeStillFrame(null, source);
            java.util.concurrent.Future<android.graphics.Bitmap> result =
                    caller.submit(active::read);
            expect(
                    opened.await(3, java.util.concurrent.TimeUnit.SECONDS),
                    "background VTT access started");
            expect(
                    Cms.USER_AGENT.equals(sentAgent.get()),
                    "the public VTT request sends the application User-Agent");
            long now = System.nanoTime();
            expect(
                    new TvEpisodeStillFrame(null, source).read() == null
                            && System.nanoTime() - now < 1_000_000_000L
                            && hits.get() == 1,
                    "a busy decoder cannot queue other cards or open a second remote reader");
            active.cancel();
            expect(
                    result.get(1, java.util.concurrent.TimeUnit.SECONDS) == null,
                    "cancellation promptly frees the card worker");
        } finally {
            release.countDown();
            server.stop(0);
            caller.shutdownNow();
        }
    }

    public static void main(String[] args) throws Exception {
        JSONObject ep3 =
                row("S01E03", "https://media.test/third.mp4")
                        .put("title", "第三夜")
                        .put("overview", "<p>第三集的小结</p>")
                        .put("still_url", "https://img.test/3.jpg")
                        .put("preview_clip_url", "https://media.test/clip3.mp4")
                        .put(
                                "preview_frames",
                                new JSONArray()
                                        .put("https://img.test/3a.jpg")
                                        .put("https://img.test/3b.jpg"))
                        .put("frame_interval_ms", 450)
                        .put("season_number", 1)
                        .put("episode_number", 3);
        JSONObject ep1 = row("S01E01", "https://media.test/first.mp4?x=1#cut");
        Cms.Episode named = new Cms.Episode();
        named.name = "末班渡船";
        named.details = new JSONObject().put("season_number", 2).put("episode_number", 3);
        expect("第2季 · 第3集".equals(TvEpisodeFocusCard.numberLabel(named.name, named, null)),
                "keep declared episode number alongside a title-only source label");
        named.details.put("season_number", 0);
        expect("特别篇 3".equals(TvEpisodeFocusCard.numberLabel(named.name, named, null)),
                "numbered specials retain their own identity");
        JSONObject doc =
                new JSONObject()
                        .put("vod_id", "demo")
                        .put("vod_name", "作品")
                        .put("tmdb_series_id", 1234)
                        .put(
                                "vod_play_list",
                                new JSONArray().put(lane(new JSONArray().put(ep3).put(ep1))));
        Cms.Video parsed = parse(doc);
        expect("1234".equals(parsed.tmdbSeriesId), "declared TV series id");
        Cms.Line line = parsed.lines.get(0);
        expect(
                line.episodes.size() == 2 && ep1.getString("url").equals(line.episodes.get(1).url),
                "preserve input order and # in structured URL");
        TvEpisodeMetadata third = TvEpisodeMetadata.fromSource(line.episodes.get(0));
        expect(
                third.title.equals("第三夜")
                        && third.overview.equals("第三集的小结")
                        && third.stillUrl.endsWith("/3.jpg"),
                "real title, plot, still");
        expect(
                third.frameUrls.size() == 2
                        && third.clipUrl.endsWith("/clip3.mp4"),
                "bounded, local episode media");
        Cms.Episode sparse = new Cms.Episode();
        sparse.details = new JSONObject().put("preview_frames",
                new JSONArray().put("https://img.test/1.jpg").put("https://img.test/2.jpg"));
        expect(TvEpisodeMetadata.fromSource(sparse).stillUrl.isEmpty()
                && TvEpisodeMetadata.fromSource(sparse).frameUrls.get(0).endsWith("/1.jpg"),
                "a frame remains a fallback rather than replacing the official episode still");
        sparse.url = "https://media.test/feature.mp4";
        sparse.details.put("preview_clip_url", sparse.url);
        expect(TvEpisodeMetadata.fromSource(sparse).clipUrl.isEmpty(),
                "a repeated feature URL is not a supplied short clip");
        sparse.details.put("frame_interval_ms", 20000);
        expect(TvEpisodeMetadata.fromSource(sparse).frameUrls.size() == 2,
                "legacy timing does not change the still-image choices");
        sparse.details.put("still_url", "https://img.test/primary.jpg")
                .put("preview_frames", new JSONArray().put("https://img.test/one-fallback.jpg"));
        TvEpisodeMetadata single = TvEpisodeMetadata.fromSource(sparse);
        expect(single.stillUrl.endsWith("/primary.jpg") && single.frameUrls.size() == 1
                && single.frameUrls.get(0).endsWith("/one-fallback.jpg"),
                "a single per-episode frame survives alongside the primary still");
        sourcePolicyTests();
        expect(
                TvEpisodeMetadata.fromSource(line.episodes.get(1)).overview.isEmpty(),
                "don't borrow the preceding plot");
        expect(
                Arrays.equals(
                        new int[] {1, 3},
                        TvEpisodeMetadata.episodeNumbers(line.episodes.get(0), null)),
                "explicit source identity");
        doc.put("vod_play_from", "TV")
                .put("vod_play_url", "先$https://media.test/one.mp4#后$https://media.test/third.mp4");
        parsed = parse(doc);
        expect(
                parsed.lines.size() == 1 && parsed.lines.get(0).episodes.size() == 2,
                "legacy dual protocol unchanged");
        expect(
                TvEpisodeMetadata.fromSource(parsed.lines.get(0).episodes.get(0)).overview.isEmpty()
                        && TvEpisodeMetadata.fromSource(parsed.lines.get(0).episodes.get(1))
                                .overview
                                .equals(third.overview),
                "bind dual protocol by URL, not index or display label");
        doc.put("vod_play_from", "Other");
        expect(
                TvEpisodeMetadata.fromSource(parse(doc).lines.get(0).episodes.get(1))
                        .overview
                        .isEmpty(),
                "do not attach across lines");
        doc.put("vod_play_from", "TV")
                .put(
                        "vod_play_url",
                        "上$https://media.test/third.mp4#下$https://media.test/third.mp4");
        expect(
                TvEpisodeMetadata.fromSource(parse(doc).lines.get(0).episodes.get(1))
                        .overview
                        .isEmpty(),
                "duplicate playback ID is ambiguous");
        expect(Arrays.equals(new int[] {2, 3}, numbers("S02E03")), "season and episode from file");
        expect(Arrays.equals(new int[] {0, 3}, numbers("S00E03")), "numbered special");
        expect(
                numbers("先导片") == null
                        && numbers("S01E01-E02") == null
                        && numbers("S01E01E02") == null
                        && numbers("1080p 中文字幕") == null,
                "no fabricated slot for extra, range or release label");
        TvEpisodeMetadata empty = TvEpisodeMetadata.fromSource(null);
        JSONObject tmEpisode =
                new JSONObject()
                        .put("season_number", 2)
                        .put("episode_number", 3)
                        .put("show_id", 1234)
                        .put("name", "第三集")
                        .put("overview", "本集概要")
                        .put("still_path", "/ep3.jpg");
        JSONObject season =
                new JSONObject()
                        .put("season_number", 2)
                        .put("episodes", new JSONArray().put(tmEpisode));
        expect(
                TvEpisodeMetadata.fromSeason(empty, season, "1234", 2, 3, "https://image.test")
                        .stillUrl
                        .equals("https://image.test/t/p/w300/ep3.jpg"),
                "TMDB URLs and exact identities");
        expect(
                TvEpisodeMetadata.fromSeason(third, season, "1234", 2, 3, "https://image.test")
                        .overview
                        .equals(third.overview),
                "source fields win");
        expect(
                TvEpisodeMetadata.fromSeason(empty, season, "9876", 2, 3, "https://image.test")
                                == empty
                        && TvEpisodeMetadata.fromSeason(
                                        empty, season, "1234", 1, 3, "https://image.test")
                                == empty
                        && TvEpisodeMetadata.fromSeason(
                                        empty, season, "1234", 2, 1, "https://image.test")
                                == empty,
                "never use wrong series, season or episode");
        JSONObject one =
                new JSONObject()
                        .put("id", 10)
                        .put("name", "作品")
                        .put("first_air_date", "2011-01-11");
        JSONObject two =
                new JSONObject()
                        .put("id", 20)
                        .put("name", "作品")
                        .put("first_air_date", "2020-01-11");
        JSONObject search = new JSONObject().put("results", new JSONArray().put(one).put(two));
        expect(
                TvEpisodeMetadata.exactSeries(search, "作品", "").isEmpty()
                        && TvEpisodeMetadata.exactSeries(search, "作品", "2020").equals("20"),
                "reject ambiguous remakes");
        JSONObject emby =
                new JSONObject()
                        .put(
                                "list",
                                new JSONArray()
                                        .put(
                                                new JSONObject()
                                                        .put("vod_id", "e99")
                                                        .put("vod_name", "第一夜")
                                                        .put("vod_content", "本集简介")
                                                        .put(
                                                                "vod_pic",
                                                                "https://server.test/Items/e99/Images/Primary?maxWidth=500&tag=abc#mm-emby=k")));
        expect(
                TvEpisodeMetadata.fromEmbyDetail(empty, "e99", emby).stillUrl.endsWith("#mm-emby=k")
                        && TvEpisodeMetadata.fromEmbyDetail(empty, "other-item", emby) == empty,
                "Emby keeps account-bound artwork on its own item");
        System.out.println("TV episode metadata checks passed");
    }
}
