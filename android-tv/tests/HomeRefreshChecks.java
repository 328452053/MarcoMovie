package com.pilipala.marcomovie;

import java.util.*;

/** Actual snapshot comparator; this does not drive Android rendering or focus. */
public final class HomeRefreshChecks {
    static int checks;

    static void check(boolean value, String name) {
        if (!value) throw new AssertionError(name);
        checks++;
        System.out.println("PASS " + name);
    }

    static HomeScreen.Snapshot sample() throws Exception {
        String raw =
                "{\"list\":[{\"vod_id\":\"a\",\"vod_name\":\"first\"},"
                        + "{\"vod_id\":\"b\",\"vod_name\":\"second\",\"vod_pic\":\"https://fixture.test/b.png\","
                        + "\"vod_play_from\":\"line\",\"vod_play_url\":\"ep$https://fixture.test/b.mp4\"}],"
                        + "\"class\":[{\"type_id\":\"cat\",\"type_name\":\"category\"}]}";
        return new HomeScreen.Snapshot(Cms.listing(raw).videos, Cms.categories(raw), "", 1);
    }

    interface Change {
        void apply(HomeScreen.Snapshot s) throws Exception;
    }

    static void changed(String name, Change mutate) throws Exception {
        HomeScreen.Snapshot a = sample(), b = sample();
        mutate.apply(b);
        check(!HomeScreen.sameSnapshotContent(a, b), name);
    }

    public static void main(String[] args) throws Exception {
        Cms.Config sources =
                Cms.parseConfig(
                        "{\"sites\":[{\"key\":\"plugin\",\"name\":\"Source\",\"type\":3,\"api\":\"csp_Fixture\"},"
                                + "{\"key\":\"cms\",\"name\":\"HTTP\",\"type\":1,\"api\":\"https://fixture.test/api\"}]}",
                        "");
        Cms.Site plugin = sources.sites.get(0), http = sources.sites.get(1);
        check(
                HomeScreen.deferPluginLibrary(true, false, plugin),
                "Passive public home never initializes the native source");
        check(
                !HomeScreen.deferPluginLibrary(true, true, plugin),
                "Picking the source explicitly opens the library");
        check(
                !HomeScreen.deferPluginLibrary(false, false, plugin),
                "Dedicated private library keeps its existing route");
        check(
                !HomeScreen.deferPluginLibrary(true, false, http),
                "Built-in CMS still loads on entry");
        check(
                HomeScreen.canRestoreDeferredLibrary(true, sources, "plugin", "plugin"),
                "Interrupted native source can reopen safely and keep its selection");
        check(
                !HomeScreen.canRestoreDeferredLibrary(true, sources, "plugin", "other"),
                "Unrelated boot failures keep ordinary recovery");
        check(
                !HomeScreen.canRestoreDeferredLibrary(false, sources, "plugin", "plugin"),
                "Recovery only preserves sources with passive home protection");
        check(
                !HomeScreen.canRestoreDeferredLibrary(true, sources, "cms", "cms"),
                "Eager HTTP source retains ordinary recovery");
        check(HomeScreen.deferStartupMovieShelf(true, true, 610, 540, null),
                "Cold hero can draw before building the movie shelf below the first row");
        check(!HomeScreen.deferStartupMovieShelf(false, true, 610, 540, null)
                        && !HomeScreen.deferStartupMovieShelf(true, true, 610, 800, null)
                        && !HomeScreen.deferStartupMovieShelf(true, false, 610, 540, null)
                        && !HomeScreen.deferStartupMovieShelf(true, true, 610, 540, "home-curated-movie:4"),
                "Warm, visible and restored-focus shelves retain their immediate navigation");
        java.util.concurrent.ThreadPoolExecutor artworkPool = new java.util.concurrent.ThreadPoolExecutor(
                10, 10, 1L, java.util.concurrent.TimeUnit.SECONDS, new java.util.concurrent.LinkedBlockingQueue<Runnable>());
        try {
            MainActivity.resizeStartupArtworkPool(artworkPool, 12);
            check(artworkPool.getCorePoolSize() == 12 && artworkPool.getMaximumPoolSize() == 12,
                    "Regular TV can raise the startup artwork pool before initializing its disk indexes");
            MainActivity.resizeStartupArtworkPool(artworkPool, 8);
            check(artworkPool.getCorePoolSize() == 8 && artworkPool.getMaximumPoolSize() == 8,
                    "Low-memory TV can lower the pool while preserving valid executor limits");
        } finally {
            artworkPool.shutdownNow();
        }
        HomeScreen.Snapshot cache = sample();
        check(
                HomeScreen.needsLibraryRefresh(cache, true),
                "Missing filter schema on cached library offers refresh");
        cache.filterSchema = "{\"filters\":{}}";
        check(
                !HomeScreen.needsLibraryRefresh(cache, true),
                "Complete fresh cache requires no action");
        cache.time -= 1800001;
        HomeScreen.State restored = new HomeScreen.State("plugin");
        cache.recommendationsPending = true;
        check(
                !HomeScreen.canRenderCachedCategory(restored, cache),
                "Returning during an unfinished recommendations fetch waits for confirmation");
        cache.recommendationsPending = false;
        check(
                HomeScreen.canRenderCachedCategory(restored, cache),
                "A complete recommendation list redraws offline");
        restored.category = "drama";
        check(
                !HomeScreen.canRenderCachedCategory(restored, cache),
                "An unfinished category cannot restart the plugin on return");
        restored.categoryCache.put("drama", new Cms.Listing());
        check(
                HomeScreen.canRenderCachedCategory(restored, cache),
                "A finished category redraws offline");
        check(HomeScreen.needsLibraryRefresh(cache, true), "Expired cache can refresh on request");
        for (float density : new float[] {1f, 1.5f, 2f, 3f}) {
            int minimum = Math.round(4 * density);
            for (int dp : new int[] {122, 156, 178, 228, 270}) {
                int art = Math.round(dp * density);
                int inset = TvV17PosterCard.focusInsetPx(art, minimum);
                double growth = art * (TvV17PosterCard.FOCUS_SCALE - 1d) * 0.5d;
                check(
                        inset >= minimum && inset - growth >= 1d,
                        "Focused and pressed artwork fits its own layer at " + art + "px");
            }
        }
        check(
                HomeScreen.sameSnapshotContent(sample(), sample()),
                "identical fresh response retains the tree");
        changed("same first id and count, later id replaced", s -> s.videos.get(1).id = "c");
        changed("same ids, title updated", s -> s.videos.get(1).title = "updated");
        changed("poster updated", s -> s.videos.get(1).poster = "https://fixture.test/new.png");
        changed("remote action updated", s -> s.videos.get(1).action = "folder");
        changed("filter value updated", s -> s.videos.get(1).year = "2026");
        changed("detail description updated", s -> s.videos.get(1).description = "new description");
        changed("rating updated", s -> s.videos.get(1).doubanScore = "9.1");
        changed("category name updated", s -> s.categories.get(0).name = "renamed");
        changed("filter schema updated", s -> s.filterSchema = "{\"filters\":{}}");
        changed(
                "episode URL updated",
                s ->
                        s.videos.get(1).lines.get(0).episodes.get(0).url =
                                "https://fixture.test/new.mp4");
        changed(
                "episode header updated",
                s ->
                        s.videos
                                .get(1)
                                .lines
                                .get(0)
                                .episodes
                                .get(0)
                                .headers
                                .put("Referer", "https://fixture.test"));
        changed(
                "episode media updated",
                s -> s.videos.get(1).lines.get(0).episodes.get(0).media.put("parse", 1));
        changed("video order updated", s -> Collections.reverse(s.videos));
        HomeScreen.Snapshot a = sample();
        check(
                !HomeScreen.sameSnapshotContent(
                        a, new HomeScreen.Snapshot(a.videos, a.categories, "", 2)),
                "page count updated");
        check(
                !HomeScreen.sameSnapshotContent(
                        a, new HomeScreen.Snapshot(a.videos, a.categories, "cat", 1)),
                "fallback category updated");
        System.out.println(
                "OK " + checks + " actual snapshot comparison checks; no native UI claim");
    }
}
