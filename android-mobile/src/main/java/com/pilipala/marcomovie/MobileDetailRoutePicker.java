package com.pilipala.marcomovie;

import android.app.Dialog;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.GradientDrawable;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.concurrent.CopyOnWriteArrayList;
import org.json.JSONObject;

/**
 * In-place Ceramic cascading route switcher popover (子仓 → 片源 → 线路) and live multi-source
 * streaming session for {@link MobileDetailScreen}, modeled after iOS {@code
 * CinemaCascadingRouteSheetController} + {@code streamPlayableDetailAcrossSites}.
 *
 * <p>Key guarantees:
 * <ul>
 *   <li>Opening any work (including curated home posters) streams searches concurrently across ALL
 *       searchable subscription sources (including non-{@code changeable} sites and &gt;16 sources),
 *       immediately displaying the first fetched playable source while continuing to discover
 *       alternative sources in the background.
 *   <li>Tapping route/source switch on the detail page opens a Ceramic floating popover bubble
 *       instead of jumping away to the Search page.
 *   <li>Selecting a sub-depot (子仓) or a source (片源) without choosing a specific route (线路)
 *       defaults to pulling matching resources across ALL routes within that sub-depot or source.
 * </ul>
 */
final class MobileDetailRoutePicker {
    static final int MODE_DEPOT_ALL_ROUTES = 1;
    static final int MODE_SOURCE_ALL_ROUTES = 2;
    static final int MODE_SPECIFIC_LINE = 3;

    static final int SITE_IDLE = 0;
    static final int SITE_LOADING = 1;
    static final int SITE_MATCHED = 2;
    static final int SITE_EMPTY = 3;

    private static final String CURRENT_DEPOT_ID = "__current__";
    private static final long PER_PROBE_TIMEOUT_MS = 6000L;
    private static final long DEPOT_STREAM_TIMEOUT_MS = 28_000L;

    interface SourceApplier {
        void apply(Cms.Site site, Cms.Video video, int preferredLineIndex, boolean userInitiated);
    }

    interface StatusObserver {
        void onRouteSessionChanged(DetailRouteSession session);

        void onCuratedStreamExhausted(DetailRouteSession session);
    }

    interface LineManageHandler {
        void onManageLine(Cms.Site site, Cms.Video video, Cms.Line line);
    }

    static final class DepotOption {
        final String id;
        final String name;
        final String url;
        final boolean isCurrent;
        final ConfigLibrary.Entry libraryEntry;

        DepotOption(
                String id,
                String name,
                String url,
                boolean isCurrent,
                ConfigLibrary.Entry libraryEntry) {
            this.id = id == null ? "" : id;
            this.name = (name == null || name.trim().isEmpty()) ? "当前仓库" : name.trim();
            this.url = url == null ? "" : url.trim();
            this.isCurrent = isCurrent;
            this.libraryEntry = libraryEntry;
        }
    }

    static final class DepotState {
        final DepotOption option;
        final List<Cms.Site> searchableSites = new ArrayList<>();
        final List<CuratedSourceRace.Match> matchedSources = new ArrayList<>();
        final Map<String, Integer> siteStatus = new java.util.concurrent.ConcurrentHashMap<>();
        volatile boolean configLoaded;
        volatile boolean configLoading;
        volatile boolean searching;
        volatile boolean finished;
        volatile int completedCount;
        volatile int totalCount;
        volatile CuratedSourceRace.StreamHandle activeHandle;
        volatile Runnable activeRaceCleanup;

        DepotState(DepotOption option) {
            this.option = option;
        }

        synchronized CuratedSourceRace.Match findMatchBySiteKey(String siteKey) {
            if (siteKey == null || siteKey.isEmpty()) return null;
            for (CuratedSourceRace.Match m : matchedSources) {
                if (m != null && m.site != null && siteKey.equals(m.site.key)) return m;
            }
            return null;
        }

        synchronized int matchedSourceCount() {
            return matchedSources.size();
        }

        synchronized int searchableSiteCount() {
            return searchableSites.size();
        }

        synchronized List<CuratedSourceRace.Match> snapshotMatchedSources() {
            return new ArrayList<>(matchedSources);
        }

        synchronized int totalMatchedLineCount() {
            int count = 0;
            for (CuratedSourceRace.Match m : matchedSources) {
                if (m != null && m.video != null && m.video.lines != null) {
                    count += m.video.lines.size();
                }
            }
            return count;
        }

        synchronized void cancelActiveWave() {
            CuratedSourceRace.StreamHandle h = activeHandle;
            activeHandle = null;
            Runnable cleanup = activeRaceCleanup;
            activeRaceCleanup = null;
            if (h != null) {
                h.cancel();
            }
            if (cleanup != null) {
                cleanup.run();
            }
        }
    }

    private MobileDetailRoutePicker() {}

    // =========================================================================
    // Pure-JVM Cascading Policy, Candidate Collection & Title Scoring Helpers
    // =========================================================================

    /**
     * Resolves the cascading selection mode:
     * <ul>
     *   <li>{@link #MODE_SPECIFIC_LINE}: user picked an explicit line index (&gt;= 0).
     *   <li>{@link #MODE_SOURCE_ALL_ROUTES}: user picked a specific source without a specific line
     *       -&gt; default pull ALL routes of that source.
     *   <li>{@link #MODE_DEPOT_ALL_ROUTES}: user picked a sub-depot without picking a specific
     *       source or line -&gt; default pull matching resources across ALL routes in that depot.
     * </ul>
     */
    static int resolveSelectionMode(
            String selectedDepotId, String selectedSiteKey, int selectedLineIndex) {
        if (selectedLineIndex >= 0
                && selectedSiteKey != null
                && !selectedSiteKey.trim().isEmpty()) {
            return MODE_SPECIFIC_LINE;
        }
        if (selectedSiteKey != null && !selectedSiteKey.trim().isEmpty()) {
            return MODE_SOURCE_ALL_ROUTES;
        }
        return MODE_DEPOT_ALL_ROUTES;
    }

    /**
     * Pure-JVM searchable candidate collector that fixes curated detail misses: NEVER drops
     * non-{@code changeable} searchable sites when {@code changeable} sites exist and NEVER caps
     * candidates at 16, while prioritizing preferred -&gt; warm -&gt; changeable/fast -&gt;
     * remaining searchable sites.
     */
    static List<Cms.Site> collectSearchableCandidates(
            List<Cms.Site> allSites,
            String prefSiteKey,
            Set<String> warmKeys,
            String excludeSiteKey) {
        if (allSites == null || allSites.isEmpty()) return Collections.emptyList();
        List<Cms.Site> primary = new ArrayList<>();
        List<Cms.Site> secondary = new ArrayList<>();
        Set<String> seenKeys = new LinkedHashSet<>();
        for (Cms.Site cand : allSites) {
            if (cand == null
                    || !cand.searchable
                    || MobileCuratedDiscovery.isCuratedSite(cand)
                    || MobileSearchPage.isNonMediaUtilitySite(cand)
                    || (excludeSiteKey != null && excludeSiteKey.equals(cand.key))) {
                continue;
            }
            String k = cand.key == null ? "" : cand.key;
            if (!k.isEmpty() && !seenKeys.add(k)) continue;
            if (cand.changeable) {
                primary.add(cand);
            } else {
                secondary.add(cand);
            }
        }
        Set<String> safeWarm = warmKeys == null ? Collections.<String>emptySet() : warmKeys;
        List<Cms.Site> orderedPrimary =
                MobileSearchPage.orderSitesForFastSearch(primary, prefSiteKey, safeWarm, true);
        if (orderedPrimary.isEmpty() && !primary.isEmpty()) {
            orderedPrimary =
                    MobileSearchPage.orderSitesForFastSearch(primary, prefSiteKey, safeWarm, false);
        }
        List<Cms.Site> orderedSecondary =
                MobileSearchPage.orderSitesForFastSearch(secondary, prefSiteKey, safeWarm, true);
        if (orderedSecondary.isEmpty() && !secondary.isEmpty()) {
            orderedSecondary =
                    MobileSearchPage.orderSitesForFastSearch(
                            secondary, prefSiteKey, safeWarm, false);
        }
        List<Cms.Site> combined = new ArrayList<>(orderedPrimary.size() + orderedSecondary.size());
        combined.addAll(CuratedSourceRace.prioritizeHealthy(orderedPrimary));
        combined.addAll(CuratedSourceRace.prioritizeHealthy(orderedSecondary));
        return combined;
    }

    /**
     * Pure-JVM classifier identifying cloud-drive / pan-aggregator spiders whose {@code
     * detailContent} fetches Quark/UC/Baidu/Ali share links (and frequently emits unsolicited
     * third-party Toast/Dialog prompts when no drive cookie is configured).
     */
    static boolean isLikelyNetdiskSource(Cms.Site s) {
        if (s == null) return false;
        if (s.isNetdiskSite()) return true;
        String api = s.api == null ? "" : s.api.toLowerCase(java.util.Locale.ROOT);
        String name = s.name == null ? "" : s.name.toLowerCase(java.util.Locale.ROOT);
        if (NetdiskCookieSync.isGuardCloudDriveSite(s.api)) return true;
        if (name.contains("秒播") || name.contains("直连") || name.contains("采集")) {
            return false;
        }
        String merged =
                api
                        + " "
                        + name
                        + " "
                        + (s.key == null ? "" : s.key.toLowerCase(java.util.Locale.ROOT));
        return merged.contains("wogg")
                || merged.contains("玩偶")
                || merged.contains("mogg")
                || merged.contains("muou")
                || merged.contains("木偶")
                || merged.contains("labi")
                || merged.contains("蜡笔")
                || merged.contains("duoduo")
                || merged.contains("多多")
                || merged.contains("zhizhen")
                || merged.contains("至臻")
                || merged.contains("mihdr")
                || merged.contains("小米")
                || merged.contains("erxiao")
                || merged.contains("二小")
                || merged.contains("ouge")
                || merged.contains("讴歌")
                || merged.contains("欧歌")
                || merged.contains("huban")
                || merged.contains("虎斑")
                || merged.contains("leijing")
                || merged.contains("雷鲸")
                || merged.contains("haijing")
                || merged.contains("海鲸")
                || merged.contains("panta")
                || merged.contains("pansou")
                || merged.contains("pansearch")
                || merged.contains("盘搜")
                || merged.contains("搜盘")
                || merged.contains("quark")
                || merged.contains("夸克")
                || merged.contains("夸父")
                || merged.contains("yunpan")
                || merged.contains("网盘")
                || merged.contains("云盘");
    }

    static boolean isLinePlayableWithoutUnconfiguredNetdisk(
            MainActivity a, Cms.Site site, Cms.Line line) {
        if (line == null || line.episodes == null || line.episodes.isEmpty()) return false;
        if (NetdiskStore.hasExplicitDirectMediaUrl(line)) return true;
        String drive = NetdiskStore.detectLineDriveKey(line);
        if (drive.isEmpty() && line.episodes.get(0) != null) {
            drive = NetdiskStore.detectDriveKeyFromEpisodeUrl(line.episodes.get(0).url);
        }
        if (drive.isEmpty() && NetdiskStore.isExtendedNetdiskLine(line)) {
            drive = NetdiskStore.detectExtendedLineDriveKey(line);
        }
        if (drive.isEmpty() && site != null && site.isNetdiskSite()) {
            drive = NetdiskStore.detectDriveKeyFromLineName(site.name);
        }
        if (drive.isEmpty() && !NetdiskStore.isExtendedNetdiskLine(line)) {
            return true;
        }
        return !drive.isEmpty() && isDriveReadySafe(a, drive);
    }

    static boolean isPlayableWithoutUnconfiguredNetdisk(
            MainActivity a, Cms.Site site, Cms.Video video) {
        if (video == null || video.lines == null || video.lines.isEmpty()) return false;
        for (Cms.Line line : video.lines) {
            if (isLinePlayableWithoutUnconfiguredNetdisk(a, site, line)) {
                return true;
            }
        }
        return false;
    }

    static Cms.Video filterPlayableLinesView(MainActivity a, Cms.Site site, Cms.Video video) {
        if (video == null) return null;
        Cms.Video filtered = new Cms.Video();
        filtered.id = video.id;
        filtered.title = video.title;
        filtered.poster = video.poster;
        filtered.remarks = video.remarks;
        filtered.year = video.year;
        filtered.area = video.area;
        filtered.genre = video.genre;
        filtered.actor = video.actor;
        filtered.director = video.director;
        filtered.description = video.description;
        filtered.tag = video.tag;
        filtered.action = video.action;
        filtered.doubanScore = video.doubanScore;
        filtered.doubanId = video.doubanId;
        if (video.lines != null) {
            for (Cms.Line line : video.lines) {
                if (isLinePlayableWithoutUnconfiguredNetdisk(a, site, line)) {
                    filtered.lines.add(line);
                }
            }
        }
        return filtered;
    }

    static boolean isDriveReadySafe(MainActivity a, String drive) {
        if (a == null || drive == null || drive.isEmpty()) return false;
        try {
            return AccountPanel.isDriveLoggedIn(a, drive);
        } catch (Throwable ignored) {
            return NetdiskStore.isLoggedIn(a, drive);
        }
    }

    private static final String[] REAL_CLOUD_DRIVE_KEYS = {
        "quark", "uc", "baidu", "ali", "115", "189", "139", "123", "thunder", "pikpak", "guangya"
    };

    private static boolean hasAnyConfiguredNetdiskSafe(MainActivity a) {
        if (a == null) return false;
        try {
            if (NetdiskStore.loggedInCount(a) > 0 || NetdiskStore.hasUcTvCredential(a)) {
                return true;
            }
            for (String dk : REAL_CLOUD_DRIVE_KEYS) {
                if (AccountPanel.isDriveLoggedIn(a, dk)) {
                    return true;
                }
            }
            return false;
        } catch (Throwable ignored) {
            return false;
        }
    }

    /**
     * Pure-JVM detail title matcher (0..100) combining {@link MobileCuratedDiscovery#titleMatchScore},
     * {@link SearchVariants#canonicalSearchKey}, and {@link MobileSearchPage#hasAnyKeywordOverlap}
     * so valid subscription hits (Roman/Arabic sequels, year suffixes, punctuation differences)
     * match reliably while short-drama / comic spin-offs are suppressed unless explicitly requested.
     */
    static int computeDetailMatchScore(String targetTitle, Cms.Video candidate, String siteName) {
        if (targetTitle == null || candidate == null || candidate.title == null) return 0;
        String t = targetTitle.trim();
        String c = candidate.title.trim();
        if (t.isEmpty() || c.isEmpty()) return 0;
        if (!SearchVariants.wantsComicOrShortDrama(t)
                && SearchVariants.isComicOrShortDrama(
                        candidate, siteName == null ? "" : siteName)) {
            return 0;
        }
        int best = MobileCuratedDiscovery.titleMatchScore(t, c);
        String tk = SearchVariants.canonicalSearchKey(t);
        String ck = SearchVariants.canonicalSearchKey(c);
        if (!tk.isEmpty() && !ck.isEmpty()) {
            if (tk.equals(ck)) {
                best = Math.max(best, 100);
            } else if (ck.startsWith(tk) || tk.startsWith(ck)) {
                best = Math.max(best, 84);
            } else if (ck.contains(tk) || tk.contains(ck)) {
                best = Math.max(best, 72);
            }
        }
        if (best < 60 && MobileSearchPage.hasAnyKeywordOverlap(c, t)) {
            // Require substantial overlap for short titles so unrelated noise doesn't sneak in
            int overlap = computeCharOverlap(tk, ck);
            int minLen = Math.min(tk.length(), ck.length());
            if (minLen >= 2 && overlap * 100 >= minLen * 70) {
                best = Math.max(best, 64);
            }
        }
        return best;
    }

    private static int computeCharOverlap(String a, String b) {
        if (a == null || b == null || a.isEmpty() || b.isEmpty()) return 0;
        int matched = 0;
        for (int i = 0; i < a.length(); i++) {
            char ch = a.charAt(i);
            if (b.indexOf(ch) >= 0) matched++;
        }
        return matched;
    }

    static void sortDiscoveredMatches(
            List<CuratedSourceRace.Match> list, final String activeSiteKey) {
        if (list == null || list.size() <= 1) return;
        Collections.sort(
                list,
                new Comparator<CuratedSourceRace.Match>() {
                    @Override
                    public int compare(CuratedSourceRace.Match a, CuratedSourceRace.Match b) {
                        boolean aAct =
                                activeSiteKey != null
                                        && !activeSiteKey.isEmpty()
                                        && a.site != null
                                        && activeSiteKey.equals(a.site.key);
                        boolean bAct =
                                activeSiteKey != null
                                        && !activeSiteKey.isEmpty()
                                        && b.site != null
                                        && activeSiteKey.equals(b.site.key);
                        if (aAct != bAct) return aAct ? -1 : 1;
                        int sc = Integer.compare(b.score, a.score);
                        if (sc != 0) return sc;
                        int la =
                                a.video != null && a.video.lines != null ? a.video.lines.size() : 0;
                        int lb =
                                b.video != null && b.video.lines != null ? b.video.lines.size() : 0;
                        return Integer.compare(lb, la);
                    }
                });
    }

    // =========================================================================
    // Live Multi-Source Streaming Session for Detail Screen
    // =========================================================================

    static final class DetailRouteSession {
        final MainActivity a;
        final int ticket;
        final TvSearchContext context;
        final Cms.Video targetVideo;
        final List<String> queries;
        final SourceApplier applier;
        final StatusObserver observer;
        final List<DepotOption> depots = new ArrayList<>();
        final Map<String, DepotState> states = new LinkedHashMap<>();
        final CopyOnWriteArrayList<Runnable> uiListeners = new CopyOnWriteArrayList<>();

        private volatile boolean cancelled;
        private volatile boolean hasPresentedPlayable;
        private volatile boolean autoCascadeAttempted;
        private volatile String activeDepotId = CURRENT_DEPOT_ID;

        DetailRouteSession(
                MainActivity a,
                int ticket,
                Cms.Video targetVideo,
                SourceApplier applier,
                StatusObserver observer) {
            this.a = a;
            this.ticket = ticket;
            this.context = new TvSearchContext(a.config, a.privateMode, a.engineEpoch);
            this.targetVideo = targetVideo;
            this.queries = CuratedSourceRace.buildExpandedQueries(targetVideo.title);
            this.applier = applier;
            this.observer = observer;
            buildDepotList();
        }

        private void buildDepotList() {
            String curOrigin =
                    (a.config != null
                                    && a.config.origin != null
                                    && !a.config.origin.trim().isEmpty())
                            ? a.config.origin.trim()
                            : (a.configOrigin == null ? "" : a.configOrigin.trim());
            String currentName = "当前仓库";
            Set<String> seenUrls = new LinkedHashSet<>();
            if (!curOrigin.isEmpty()) seenUrls.add(curOrigin);

            List<DepotOption> extraDepots = new ArrayList<>();
            if (a.config != null && a.config.depots != null) {
                for (int i = 0; i < a.config.depots.length(); i++) {
                    JSONObject dep = a.config.depots.optJSONObject(i);
                    if (dep == null) continue;
                    String u = dep.optString("url", "").trim();
                    String n = dep.optString("name", "").trim();
                    if (n.isEmpty()) n = "子仓 " + (i + 1);
                    if (!u.isEmpty() && u.equals(curOrigin)) {
                        currentName = n;
                    } else if (!u.isEmpty() && seenUrls.add(u)) {
                        extraDepots.add(new DepotOption("depot:" + i + ":" + u, n, u, false, null));
                    }
                }
            }

            DepotOption curOpt =
                    new DepotOption(CURRENT_DEPOT_ID, currentName, curOrigin, true, null);
            depots.add(curOpt);
            DepotState curState = new DepotState(curOpt);
            curState.configLoaded = true;
            curState.searchableSites.addAll(
                    collectAvailableCandidatesFromConfig(a, a.config, null));
            states.put(curOpt.id, curState);

            for (DepotOption opt : extraDepots) {
                depots.add(opt);
                states.put(opt.id, new DepotState(opt));
            }

            // Also expose other saved subscriptions (when not in private mode) as selectable
            // sub-depots
            if (!a.privateMode && a.configStore != null) {
                try {
                    ConfigLibrary lib = new ConfigLibrary(a.configStore.directory);
                    List<ConfigLibrary.Entry> entries = lib.entries();
                    for (ConfigLibrary.Entry e : entries) {
                        if (e == null) continue;
                        String o = e.origin == null ? "" : e.origin.trim();
                        if (!o.isEmpty() && !seenUrls.add(o)) continue;
                        if (o.isEmpty() && a.config != null && a.config.raw != null) {
                            try {
                                if (e.digest.equals(ConfigLibrary.hash(a.config.raw))) continue;
                            } catch (Exception ignored) {
                            }
                        }
                        String label =
                                (e.name == null || e.name.trim().isEmpty())
                                        ? "已保存订阅"
                                        : e.name.trim();
                        DepotOption libOpt = new DepotOption("lib:" + e.id, label, o, false, e);
                        depots.add(libOpt);
                        states.put(libOpt.id, new DepotState(libOpt));
                    }
                } catch (Exception ignored) {
                }
            }
        }

        boolean isAlive() {
            return !cancelled
                    && !a.isTerminating()
                    && ticket == a.generation
                    && context.matches(a.config, a.privateMode, a.engineEpoch);
        }

        String activeDepotId() {
            return activeDepotId;
        }

        DepotState stateFor(String depotId) {
            DepotState st = states.get(depotId);
            return st != null ? st : states.get(CURRENT_DEPOT_ID);
        }

        int totalMatchedSourcesAllDepots() {
            int n = 0;
            for (DepotState st : states.values()) {
                n += st.matchedSourceCount();
            }
            return n;
        }

        boolean isAnySearching() {
            for (DepotState st : states.values()) {
                if (st.searching || st.configLoading) return true;
            }
            return false;
        }

        void markPresentedPlayable() {
            hasPresentedPlayable = true;
        }

        void seedCurrentSource(Cms.Site site, Cms.Video video) {
            if (site == null
                    || video == null
                    || MobileCuratedDiscovery.isCuratedSite(site)
                    || !MobileDetailScreen.hasPlayableLines(video)) {
                return;
            }
            hasPresentedPlayable = true;
            DepotState cur = stateFor(CURRENT_DEPOT_ID);
            if (cur == null) return;
            recordMatch(cur, new CuratedSourceRace.Match(site, video, 100), site.key);
            notifyUi();
        }

        private void recordMatch(
                DepotState state, CuratedSourceRace.Match match, String activeSiteKey) {
            if (state == null || match == null || match.site == null || match.video == null) return;
            synchronized (state) {
                String k = match.site.key == null ? "" : match.site.key;
                boolean replaced = false;
                for (int i = 0; i < state.matchedSources.size(); i++) {
                    CuratedSourceRace.Match ex = state.matchedSources.get(i);
                    if (ex != null && ex.site != null && k.equals(ex.site.key)) {
                        if (match.score >= ex.score) {
                            state.matchedSources.set(i, match);
                        }
                        replaced = true;
                        break;
                    }
                }
                if (!replaced) {
                    state.matchedSources.add(match);
                }
                state.siteStatus.put(k, SITE_MATCHED);
                sortDiscoveredMatches(state.matchedSources, activeSiteKey);
            }
        }

        void hydrateCachedOnly(final String depotId) {
            if (!isAlive()) return;
            final DepotState st = stateFor(depotId);
            if (st == null) return;
            List<CuratedSourceRace.Match> cachedMatches =
                    CuratedSourceRace.getAllCached(
                            context.engineEpoch, st.option.id, targetVideo.title);
            if (cachedMatches.isEmpty()) return;
            boolean added = false;
            for (CuratedSourceRace.Match cm : cachedMatches) {
                if (cm == null
                        || cm.site == null
                        || cm.video == null
                        || !MobileDetailScreen.hasPlayableLines(cm.video)
                        || (st.option.isCurrent && !a.available(cm.site))) {
                    continue;
                }
                recordMatch(st, cm, null);
                added = true;
            }
            if (added) {
                notifyUi();
            }
        }

        void startStreamingDepot(
                final String depotId,
                final boolean autoApplyFirst,
                final boolean cascadeIfEmpty,
                final String excludeSiteKey) {
            startStreamingDepot(depotId, autoApplyFirst, false, cascadeIfEmpty, excludeSiteKey);
        }

        void startStreamingDepot(
                final String depotId,
                final boolean autoApplyFirst,
                final boolean forceReplaceExisting,
                final boolean cascadeIfEmpty,
                final String excludeSiteKey) {
            if (!isAlive()) return;
            final DepotState st = stateFor(depotId);
            if (st == null) return;
            activeDepotId = st.option.id;

            // Hydrate multi-match cache immediately for 0ms visual feedback
            List<CuratedSourceRace.Match> cachedMatches =
                    CuratedSourceRace.getAllCached(
                            context.engineEpoch, st.option.id, targetVideo.title);
            if (!cachedMatches.isEmpty()) {
                for (CuratedSourceRace.Match cm : cachedMatches) {
                    if (cm == null
                            || cm.site == null
                            || cm.video == null
                            || !MobileDetailScreen.hasPlayableLines(cm.video)
                            || (excludeSiteKey != null && excludeSiteKey.equals(cm.site.key))) {
                        continue;
                    }
                    if (st.option.isCurrent && !a.available(cm.site)) continue;
                    recordMatch(st, cm, null);
                }
                List<CuratedSourceRace.Match> cachedSnap = st.snapshotMatchedSources();
                if (autoApplyFirst && !cachedSnap.isEmpty()) {
                    CuratedSourceRace.Match chosen = null;
                    for (CuratedSourceRace.Match candMatch : cachedSnap) {
                        if (candMatch != null
                                && isPlayableWithoutUnconfiguredNetdisk(
                                        a, candMatch.site, candMatch.video)) {
                            chosen = candMatch;
                            break;
                        }
                    }
                    if (chosen == null) chosen = cachedSnap.get(0);
                    final CuratedSourceRace.Match first = chosen;
                    hasPresentedPlayable = true;
                    a.ui.post(
                            () -> {
                                if (!isAlive()) return;
                                applier.apply(first.site, first.video, -1, false);
                                notifyUi();
                            });
                }
            }

            if (st.searching || st.configLoading) {
                notifyUi();
                return;
            }

            if (!st.configLoaded) {
                if (a.isTerminating() || a.worker.isShutdown()) {
                    return;
                }
                st.configLoading = true;
                notifyUi();
                a.worker.execute(
                        () -> {
                            List<Cms.Site> loadedSites = Collections.emptyList();
                            try {
                                Cms.Config depotCfg = loadDepotOptionConfigSync(a, st.option);
                                if (depotCfg != null) {
                                    int dIdx = Math.max(0, depots.indexOf(st.option));
                                    List<Cms.Site> cloned = new ArrayList<>();
                                    for (Cms.Site raw : depotCfg.sites) {
                                        if (raw == null
                                                || !raw.searchable
                                                || !SourceController.available(a, depotCfg, raw)) {
                                            continue;
                                        }
                                        Cms.Site cs =
                                                MobileSearchPage.cloneDepotSite(
                                                        raw, dIdx, st.option.name, depotCfg);
                                        if (SourceController.available(a, a.config, cs)) {
                                            cloned.add(cs);
                                        }
                                    }
                                    loadedSites =
                                            collectSearchableCandidates(
                                                    cloned,
                                                    "",
                                                    Collections.<String>emptySet(),
                                                    excludeSiteKey);
                                }
                            } catch (Exception ignored) {
                            }
                            synchronized (st) {
                                st.searchableSites.clear();
                                st.searchableSites.addAll(loadedSites);
                                st.configLoaded = true;
                                st.configLoading = false;
                            }
                            a.ui.post(
                                    () -> {
                                        if (!isAlive()) return;
                                        launchDepotStreamOnLoadedSites(
                                                st,
                                                autoApplyFirst,
                                                forceReplaceExisting,
                                                cascadeIfEmpty,
                                                excludeSiteKey);
                                    });
                        });
                return;
            }

            launchDepotStreamOnLoadedSites(
                    st, autoApplyFirst, forceReplaceExisting, cascadeIfEmpty, excludeSiteKey);
        }

        private void launchDepotStreamOnLoadedSites(
                final DepotState st,
                final boolean autoApplyFirst,
                final boolean forceReplaceExisting,
                final boolean cascadeIfEmpty,
                final String excludeSiteKey) {
            launchDepotStreamWave(
                    st, autoApplyFirst, forceReplaceExisting, cascadeIfEmpty, excludeSiteKey, false);
        }

        private void launchDepotStreamWave(
                final DepotState st,
                final boolean autoApplyFirst,
                final boolean forceReplaceExisting,
                final boolean cascadeIfEmpty,
                final String excludeSiteKey,
                final boolean includeDeferredNetdiskSites) {
            if (!isAlive()) return;
            final boolean quarkReady = isDriveReadySafe(a, NetdiskStore.DRIVE_QUARK);
            final boolean anyNetdiskReady = quarkReady || hasAnyConfiguredNetdiskSafe(a);
            List<Cms.Site> directSites = new ArrayList<>();
            List<Cms.Site> netdiskSites = new ArrayList<>();
            synchronized (st) {
                for (Cms.Site s : st.searchableSites) {
                    if (s == null || (excludeSiteKey != null && excludeSiteKey.equals(s.key))) {
                        continue;
                    }
                    if (st.findMatchBySiteKey(s.key) != null) continue;
                    Integer curStatus = st.siteStatus.get(s.key);
                    if (curStatus != null && curStatus == SITE_EMPTY) continue;
                    if (!quarkReady && isLikelyNetdiskSource(s)) {
                        netdiskSites.add(s);
                    } else {
                        directSites.add(s);
                    }
                }
            }

            final List<Cms.Site> toProbe = new ArrayList<>();
            final boolean deferNetdiskFallbackWave;
            if (includeDeferredNetdiskSites) {
                toProbe.addAll(netdiskSites);
                deferNetdiskFallbackWave = false;
            } else if (!autoApplyFirst && !anyNetdiskReady) {
                // Route popover list discovery when user has configured zero netdisks: probe
                // direct VOD sites automatically; leave netdisk spiders clickable on demand so
                // background detailContent never spams third-party cookie prompts.
                toProbe.addAll(directSites);
                deferNetdiskFallbackWave = false;
            } else if (autoApplyFirst && !quarkReady && !directSites.isEmpty() && !netdiskSites.isEmpty()) {
                // Curated card resolution without Quark configured: race direct VOD sources first;
                // only fall back to netdisk sources if direct sources yield 0 matches.
                toProbe.addAll(directSites);
                deferNetdiskFallbackWave = true;
            } else {
                toProbe.addAll(directSites);
                toProbe.addAll(netdiskSites);
                deferNetdiskFallbackWave = false;
            }

            synchronized (st) {
                for (Cms.Site s : toProbe) {
                    st.siteStatus.put(s.key, SITE_LOADING);
                }
            }
            if (toProbe.isEmpty()) {
                st.searching = false;
                st.finished = true;
                notifyUi();
                maybeCascadeNextDepot(st, autoApplyFirst, cascadeIfEmpty, excludeSiteKey);
                return;
            }

            st.searching = true;
            st.finished = false;
            st.completedCount = 0;
            st.totalCount = toProbe.size();
            notifyUi();

            final boolean[] appliedFromThisStream = {false};
            final CuratedSourceRace.Match[] deferredUnconfiguredMatch = {null};
            final long[] lastProgressUiPostAtMs = {0L};
            st.cancelActiveWave();
            if (!isAlive()
                    || a.raceCoord.isShutdown()
                    || a.details.isShutdown()) {
                st.searching = false;
                return;
            }
            final java.util.concurrent.atomic.AtomicBoolean raceEnded =
                    new java.util.concurrent.atomic.AtomicBoolean(false);
            final Runnable endRaceOnce =
                    () -> {
                        if (raceEnded.compareAndSet(false, true)) {
                            a.endBackgroundRace();
                        }
                    };
            a.beginBackgroundRace();
            synchronized (st) {
                st.activeRaceCleanup = endRaceOnce;
            }
            final CuratedSourceRace.StreamHandle launchedHandle;
            try {
                launchedHandle =
                        CuratedSourceRace.streamFind(
                                toProbe,
                                a.raceCoord,
                                a.details,
                                cand ->
                                        MobileDetailScreen.probeSiteForDetail(
                                                a, context, cand, queries, targetVideo),
                                PER_PROBE_TIMEOUT_MS,
                                DEPOT_STREAM_TIMEOUT_MS,
                                new CuratedSourceRace.StreamListener() {
                                    @Override
                                    public void onMatch(
                                            CuratedSourceRace.Match match, boolean isFirst) {
                                        if (!isAlive()) return;
                                        recordMatch(st, match, null);
                                        CuratedSourceRace.putMultiCached(
                                                context.engineEpoch,
                                                st.option.id,
                                                targetVideo.title,
                                                match);
                                        boolean readyDirectOrAuth =
                                                isPlayableWithoutUnconfiguredNetdisk(
                                                        a, match.site, match.video);
                                        if (st.option.isCurrent && (isFirst || readyDirectOrAuth)) {
                                            if (readyDirectOrAuth
                                                    || CuratedSourceRace.getCached(
                                                                    context.engineEpoch,
                                                                    targetVideo.title,
                                                                    a.config)
                                                            == null) {
                                                CuratedSourceRace.putCached(
                                                        context.engineEpoch,
                                                        targetVideo.title,
                                                        match);
                                            }
                                        }
                                        boolean eligibleToApply =
                                                autoApplyFirst
                                                        && !appliedFromThisStream[0]
                                                        && (!hasPresentedPlayable
                                                                || forceReplaceExisting);
                                        if (eligibleToApply && !readyDirectOrAuth) {
                                            if (deferredUnconfiguredMatch[0] == null) {
                                                deferredUnconfiguredMatch[0] = match;
                                            }
                                            eligibleToApply = false;
                                        }
                                        if (eligibleToApply) {
                                            appliedFromThisStream[0] = true;
                                            hasPresentedPlayable = true;
                                        }
                                        final boolean doApply = eligibleToApply;
                                        a.ui.post(
                                                () -> {
                                                    if (!isAlive()) return;
                                                    if (doApply) {
                                                        applier.apply(
                                                                match.site, match.video, -1, false);
                                                    }
                                                    notifyUi();
                                                });
                                    }

                                    @Override
                                    public void onProgress(
                                            int completed, int total, int matchedCount) {
                                        st.completedCount = completed;
                                        st.totalCount = total;
                                        long now = android.os.SystemClock.uptimeMillis();
                                        if (completed < total
                                                && now - lastProgressUiPostAtMs[0] < 180L) {
                                            return;
                                        }
                                        lastProgressUiPostAtMs[0] = now;
                                        a.ui.post(
                                                () -> {
                                                    if (isAlive()) notifyUi();
                                                });
                                    }

                                    @Override
                                    public void onComplete(
                                            List<CuratedSourceRace.Match> allMatches) {
                                        endRaceOnce.run();
                                        synchronized (st) {
                                            if (st.activeRaceCleanup == endRaceOnce) {
                                                st.activeRaceCleanup = null;
                                            }
                                            for (Cms.Site s : toProbe) {
                                                if (s != null
                                                        && st.findMatchBySiteKey(s.key) == null) {
                                                    st.siteStatus.put(s.key, SITE_EMPTY);
                                                }
                                            }
                                        }
                                        if (deferNetdiskFallbackWave
                                                && !appliedFromThisStream[0]
                                                && !hasPresentedPlayable
                                                && st.matchedSourceCount() == 0) {
                                            a.ui.post(
                                                    () -> {
                                                        if (!isAlive()) return;
                                                        launchDepotStreamWave(
                                                                st,
                                                                autoApplyFirst,
                                                                forceReplaceExisting,
                                                                cascadeIfEmpty,
                                                                excludeSiteKey,
                                                                true);
                                                    });
                                            return;
                                        }
                                        synchronized (st) {
                                            st.searching = false;
                                            st.finished = true;
                                            st.completedCount = st.totalCount;
                                        }
                                        final CuratedSourceRace.Match fallbackMatch =
                                                (autoApplyFirst
                                                                && !appliedFromThisStream[0]
                                                                && (!hasPresentedPlayable
                                                                        || forceReplaceExisting))
                                                        ? deferredUnconfiguredMatch[0]
                                                        : null;
                                        if (fallbackMatch != null) {
                                            appliedFromThisStream[0] = true;
                                            hasPresentedPlayable = true;
                                        }
                                        a.ui.post(
                                                () -> {
                                                    if (!isAlive()) return;
                                                    if (fallbackMatch != null) {
                                                        applier.apply(
                                                                fallbackMatch.site,
                                                                fallbackMatch.video,
                                                                -1,
                                                                false);
                                                    }
                                                    notifyUi();
                                                    maybeCascadeNextDepot(
                                                            st,
                                                            autoApplyFirst,
                                                            cascadeIfEmpty,
                                                            excludeSiteKey);
                                                });
                                    }
                                });
            } catch (Throwable t) {
                endRaceOnce.run();
                synchronized (st) {
                    if (st.activeRaceCleanup == endRaceOnce) {
                        st.activeRaceCleanup = null;
                    }
                    st.searching = false;
                }
                if (t instanceof RuntimeException) throw (RuntimeException) t;
                return;
            }
            synchronized (st) {
                if (cancelled) {
                    launchedHandle.cancel();
                    endRaceOnce.run();
                    if (st.activeRaceCleanup == endRaceOnce) {
                        st.activeRaceCleanup = null;
                    }
                } else {
                    st.activeHandle = launchedHandle;
                }
            }
        }

        private void maybeCascadeNextDepot(
                DepotState finishedState,
                boolean autoApplyFirst,
                boolean cascadeIfEmpty,
                String excludeSiteKey) {
            if (!cascadeIfEmpty || hasPresentedPlayable || !isAlive()) return;
            // If current depot yielded 0 matches, automatically cascade to other sub-depots!
            int tried = 0;
            for (DepotOption opt : depots) {
                if (opt.isCurrent) continue;
                DepotState nextSt = states.get(opt.id);
                if (nextSt == null || nextSt.finished || nextSt.searching || nextSt.configLoading) {
                    continue;
                }
                if (++tried <= 1) {
                    autoCascadeAttempted = true;
                    startStreamingDepot(opt.id, autoApplyFirst, true, excludeSiteKey);
                    return;
                }
            }
            if (!hasPresentedPlayable && observer != null) {
                observer.onCuratedStreamExhausted(this);
            }
        }

        /** Pulls matching detail & ALL routes of a single chosen source. */
        void probeSingleSourceAllRoutes(
                final String depotId, final Cms.Site site, final boolean autoApplyOnReady) {
            if (!isAlive() || site == null) return;
            final DepotState st = stateFor(depotId);
            if (st == null) return;
            CuratedSourceRace.Match existing = st.findMatchBySiteKey(site.key);
            if (existing != null) {
                if (autoApplyOnReady) {
                    hasPresentedPlayable = true;
                    applier.apply(existing.site, existing.video, -1, true);
                }
                notifyUi();
                return;
            }
            synchronized (st) {
                Integer curSt = st.siteStatus.get(site.key);
                if (curSt != null && curSt == SITE_LOADING && !autoApplyOnReady) {
                    return;
                }
                if (a.isTerminating() || a.details.isShutdown()) {
                    return;
                }
                st.siteStatus.put(site.key, SITE_LOADING);
            }
            notifyUi();
            a.details.execute(
                    () -> {
                        if (!isAlive()) return;
                        RequestScope scope = new RequestScope();
                        scope.configureSearchBudget(8000L);
                        CuratedSourceRace.Match hit = null;
                        a.beginBackgroundRace();
                        try {
                            hit =
                                    scope.call(
                                            () ->
                                                    MobileDetailScreen.probeSiteForDetail(
                                                            a,
                                                            context,
                                                            site,
                                                            queries,
                                                            targetVideo));
                        } catch (Exception ignored) {
                        } finally {
                            a.endBackgroundRace();
                        }
                        final CuratedSourceRace.Match finalHit = hit;
                        if (finalHit != null) {
                            recordMatch(st, finalHit, site.key);
                            CuratedSourceRace.putMultiCached(
                                    context.engineEpoch, st.option.id, targetVideo.title, finalHit);
                        } else {
                            synchronized (st) {
                                st.siteStatus.put(site.key, SITE_EMPTY);
                            }
                        }
                        a.ui.post(
                                () -> {
                                    if (!isAlive()) return;
                                    if (finalHit != null && autoApplyOnReady) {
                                        hasPresentedPlayable = true;
                                        applier.apply(finalHit.site, finalHit.video, -1, true);
                                    } else if (finalHit == null && autoApplyOnReady) {
                                        a.toast(
                                                "「"
                                                        + site.name
                                                        + "」暂未找到《"
                                                        + targetVideo.title
                                                        + "》的匹配线路");
                                    }
                                    notifyUi();
                                });
                    });
        }

        void notifyUi() {
            if (observer != null) {
                observer.onRouteSessionChanged(this);
            }
            for (Runnable r : uiListeners) {
                try {
                    r.run();
                } catch (Exception ignored) {
                }
            }
        }

        void cancelAll() {
            cancelled = true;
            for (DepotState st : states.values()) {
                st.cancelActiveWave();
            }
            uiListeners.clear();
        }
    }

    static List<Cms.Site> collectAvailableCandidatesFromConfig(
            MainActivity a, Cms.Config cfg, String excludeSiteKey) {
        if (a == null || cfg == null || cfg.sites == null) return Collections.emptyList();
        List<Cms.Site> avail = new ArrayList<>();
        Set<String> warmKeys = new LinkedHashSet<>();
        for (Cms.Site s : cfg.sites) {
            if (s == null
                    || !a.available(s)
                    || !s.searchable
                    || MobileCuratedDiscovery.isCuratedSite(s)
                    || MainActivity.QUARANTINED_FINISH_SITES.contains(s.key)
                    || (excludeSiteKey != null && excludeSiteKey.equals(s.key))) {
                continue;
            }
            if (SourceController.hasWarmEngine(a, s)) {
                warmKeys.add(s.key);
            }
            avail.add(s);
        }
        String prefKey = a.prefs != null ? a.prefs.getString(Prefs.SELECTED_SITE, "") : "";
        return collectSearchableCandidates(avail, prefKey, warmKeys, excludeSiteKey);
    }

    private static Cms.Config loadDepotOptionConfigSync(MainActivity a, DepotOption opt)
            throws Exception {
        if (a == null || opt == null) return null;
        if (opt.isCurrent) return a.config;
        if (opt.libraryEntry != null && a.configStore != null) {
            ConfigLibrary lib = new ConfigLibrary(a.configStore.directory);
            String raw = lib.raw(opt.libraryEntry);
            Cms.Config cfg = Cms.parseConfig(raw, opt.libraryEntry.origin);
            SourcePicker.applyEdits(a, cfg, opt.libraryEntry.origin);
            return cfg;
        }
        if (!opt.url.isEmpty()) {
            return MobileSearchPage.loadDepotConfigSync(a, opt.url);
        }
        return null;
    }

    // =========================================================================
    // Ceramic Cascading Popover / Bubble UI (子仓 → 片源 → 线路)
    // =========================================================================

    static void showPopover(
            final MainActivity a,
            final DetailRouteSession session,
            final Cms.Site activeSite,
            final Cms.Video activeVideo,
            final int activeLineIndex,
            final LineManageHandler onManageLine) {
        if (a == null || a.isFinishing() || session == null) return;
        final MobileTheme.Palette p = MobileTheme.of(a);
        final Dialog dialog = new Dialog(a, android.R.style.Theme_Translucent_NoTitleBar);
        dialog.requestWindowFeature(Window.FEATURE_NO_TITLE);
        dialog.setCanceledOnTouchOutside(true);

        // Backdrop scrim overlay — dismiss on tap outside the Ceramic bubble
        FrameLayout rootBackdrop = new FrameLayout(a);
        rootBackdrop.setTag(MobileBottomSheet.DRAWER_TAG);
        rootBackdrop.setBackgroundColor(p.isDark ? 0x80000000 : 0x5C0F172A);
        rootBackdrop.setOnClickListener(v -> dialog.dismiss());

        int screenW = Math.max(a.dp(320), a.windowWidth());
        int screenH = Math.max(a.dp(500), a.windowHeight());
        int cardW = Math.min(a.dp(460), screenW - a.dp(24));
        int maxCardH = Math.round(screenH * 0.78f);

        // Ceramic Floating Bubble Card
        final LinearLayout card = a.vertical();
        card.setTag("detail-route-popover");
        card.setBackground(MobileTheme.ceramicCardBg(a, 24f));
        UiCompat.setElevation(card, a.dp(p.isDark ? 12f : 10f));
        card.setPadding(a.dp(16), a.dp(14), a.dp(16), a.dp(14));
        card.setClickable(true);
        card.setOnClickListener(v -> {}); // consume taps inside bubble

        // Selected state inside popover
        final String[] selectedDepotId = {session.activeDepotId()};
        final String[] selectedSiteKey = {""};
        if (activeSite != null
                && !MobileCuratedDiscovery.isCuratedSite(activeSite)
                && session.stateFor(selectedDepotId[0]).findMatchBySiteKey(activeSite.key)
                        != null) {
            selectedSiteKey[0] = activeSite.key;
        }

        // --- Header Row ---
        LinearLayout header = a.row();
        header.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout titleCol = a.vertical();
        TextView titleTv = a.text("切换片源与线路", 16f, MobileTheme.ceramicControlInk(p));
        titleTv.setTypeface(null, Typeface.BOLD);
        titleCol.addView(titleTv);

        final TextView subtitleTv = a.text("", 11.5f, MobileTheme.ceramicControlSubInk(p));
        subtitleTv.setTag("detail-route-status");
        subtitleTv.setSingleLine(true);
        subtitleTv.setEllipsize(TextUtils.TruncateAt.END);
        subtitleTv.setPadding(0, a.dp(2), 0, 0);
        titleCol.addView(subtitleTv);
        header.addView(titleCol, new LinearLayout.LayoutParams(0, -2, 1f));

        // Compact secondary keyword-search shortcut (never auto-triggered!)
        TextView manualSearchBtn = a.text("搜关键词", 11.5f, MobileTheme.ceramicControlSubInk(p));
        manualSearchBtn.setTag("detail-route-manual-search");
        manualSearchBtn.setPadding(a.dp(10), a.dp(5), a.dp(10), a.dp(5));
        manualSearchBtn.setBackground(MobileTheme.ceramicChipBg(a, false, 999f));
        MobileMotion.bindPress(manualSearchBtn, 0.94f);
        manualSearchBtn.setOnClickListener(
                v -> {
                    dialog.dismiss();
                    a.crossSearch(Cms.searchTitle(session.targetVideo));
                });
        LinearLayout.LayoutParams msLp = new LinearLayout.LayoutParams(-2, -2);
        msLp.rightMargin = a.dp(8);
        header.addView(manualSearchBtn, msLp);

        FrameLayout closeBtn = new FrameLayout(a);
        closeBtn.setContentDescription("关闭");
        closeBtn.setBackground(MobileTheme.ceramicChipBg(a, false, 999f));
        MobileIcons.IconView closeIc =
                MobileIcons.create(a, MobileIcons.IC_CLOSE, 14f, MobileTheme.ceramicControlInk(p));
        closeBtn.addView(closeIc, new FrameLayout.LayoutParams(a.dp(14), a.dp(14), Gravity.CENTER));
        MobileMotion.bindPress(closeBtn, 0.90f);
        closeBtn.setOnClickListener(v -> dialog.dismiss());
        header.addView(closeBtn, new LinearLayout.LayoutParams(a.dp(32), a.dp(32)));
        card.addView(header, new LinearLayout.LayoutParams(-1, -2));
        a.gap(card, 12);

        // --- Tier 1: 子仓 (Sub-depot) ---
        TextView depotHdr = a.text("子仓", 12f, MobileTheme.ceramicControlSubInk(p));
        depotHdr.setTypeface(null, Typeface.BOLD);
        card.addView(depotHdr);
        a.gap(card, 6);

        HorizontalScrollView depotScroll = new HorizontalScrollView(a);
        depotScroll.setTag("detail-route-depots");
        depotScroll.setHorizontalScrollBarEnabled(false);
        final LinearLayout depotRow = a.row();
        depotRow.setGravity(Gravity.CENTER_VERTICAL);
        depotScroll.addView(depotRow);
        card.addView(depotScroll, new LinearLayout.LayoutParams(-1, -2));
        a.gap(card, 12);

        // --- Tier 2: 片源 (Source / Site) ---
        LinearLayout siteHdrRow = a.row();
        siteHdrRow.setGravity(Gravity.CENTER_VERTICAL);
        TextView siteHdr = a.text("片源", 12f, MobileTheme.ceramicControlSubInk(p));
        siteHdr.setTypeface(null, Typeface.BOLD);
        siteHdrRow.addView(siteHdr, new LinearLayout.LayoutParams(0, -2, 1f));
        final TextView siteHintTv = a.text("优先展示已拉取", 11f, MobileTheme.ceramicControlSubInk(p));
        siteHdrRow.addView(siteHintTv);
        card.addView(siteHdrRow, new LinearLayout.LayoutParams(-1, -2));
        a.gap(card, 6);

        HorizontalScrollView siteScroll = new HorizontalScrollView(a);
        siteScroll.setTag("detail-route-sites");
        siteScroll.setHorizontalScrollBarEnabled(false);
        final LinearLayout siteRow = a.row();
        siteRow.setGravity(Gravity.CENTER_VERTICAL);
        siteScroll.addView(siteRow);
        card.addView(siteScroll, new LinearLayout.LayoutParams(-1, -2));
        a.gap(card, 12);

        // --- Tier 3: 线路 (Lines / Routes) ---
        final TextView lineHdr = a.text("可用线路", 12f, MobileTheme.ceramicControlSubInk(p));
        lineHdr.setTypeface(null, Typeface.BOLD);
        card.addView(lineHdr);
        a.gap(card, 6);

        ScrollView lineScroll = new ScrollView(a);
        lineScroll.setTag("detail-route-lines");
        lineScroll.setVerticalScrollBarEnabled(false);
        final LinearLayout lineList = a.vertical();
        lineScroll.addView(lineList, new ScrollView.LayoutParams(-1, -2));
        LinearLayout.LayoutParams lsLp =
                new LinearLayout.LayoutParams(
                        -1, Math.min(a.dp(250), Math.round(maxCardH * 0.42f)));
        card.addView(lineScroll, lsLp);
        a.gap(card, 12);

        // --- Bottom Primary Action CTA (Default All-Routes Pull) ---
        final TextView primaryCta = a.text("拉取全部匹配线路", 13.5f, p.accentOnFill);
        primaryCta.setTag("detail-route-pull-all");
        primaryCta.setTypeface(null, Typeface.BOLD);
        primaryCta.setGravity(Gravity.CENTER);
        primaryCta.setSingleLine(true);
        primaryCta.setEllipsize(TextUtils.TruncateAt.END);
        primaryCta.setPadding(a.dp(16), a.dp(11), a.dp(16), a.dp(11));
        primaryCta.setBackground(MobileTheme.accentPillBg(a, 14f));
        MobileMotion.bindPress(primaryCta, 0.97f);
        card.addView(primaryCta, new LinearLayout.LayoutParams(-1, a.dp(44)));

        final Runnable[] renderRef = {null};
        renderRef[0] =
                () -> {
                    if (!dialog.isShowing() || a.isFinishing()) return;
                    final DepotState st = session.stateFor(selectedDepotId[0]);
                    if (st == null) return;

                    // 0. Subtitle live telemetry
                    int matchedSrc = st.matchedSourceCount();
                    int matchedLines = st.totalMatchedLineCount();
                    if (st.configLoading) {
                        subtitleTv.setText("正在加载「" + st.option.name + "」子仓配置…");
                    } else if (st.searching) {
                        subtitleTv.setText(
                                "检索中 "
                                        + st.completedCount
                                        + "/"
                                        + st.totalCount
                                        + " · 已拉取 "
                                        + matchedSrc
                                        + " 个源 / "
                                        + matchedLines
                                        + " 条线路");
                    } else if (matchedSrc > 0) {
                        subtitleTv.setText(
                                "已拉取 " + matchedSrc + " 个可用源 · 共 " + matchedLines + " 条线路");
                    } else {
                        subtitleTv.setText(
                                "「"
                                        + st.option.name
                                        + "」共 "
                                        + st.searchableSiteCount()
                                        + " 个可搜源");
                    }

                    // 1. Render Tier 1: Sub-depots
                    depotRow.removeAllViews();
                    for (int i = 0; i < session.depots.size(); i++) {
                        final DepotOption opt = session.depots.get(i);
                        final DepotState ds = session.stateFor(opt.id);
                        boolean sel = opt.id.equals(st.option.id);
                        int hitCnt = ds == null ? 0 : ds.matchedSourceCount();
                        String label = opt.name + (hitCnt > 0 ? (" · " + hitCnt) : "");
                        TextView pill =
                                a.text(
                                        label,
                                        12.5f,
                                        sel ? p.accent : MobileTheme.ceramicControlInk(p));
                        pill.setTypeface(null, sel ? Typeface.BOLD : Typeface.NORMAL);
                        pill.setSingleLine(true);
                        pill.setPadding(a.dp(12), a.dp(7), a.dp(12), a.dp(7));
                        pill.setBackground(MobileTheme.ceramicChipBg(a, sel, 999f));
                        MobileMotion.bindPress(pill, 0.94f);
                        pill.setOnClickListener(
                                v -> {
                                    selectedDepotId[0] = opt.id;
                                    selectedSiteKey[0] = ""; // reset to "全部源" -> pull all routes!
                                    session.startStreamingDepot(opt.id, false, false, null);
                                    renderRef[0].run();
                                });
                        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
                        if (i > 0) lp.leftMargin = a.dp(7);
                        depotRow.addView(pill, lp);
                    }

                    // 2. Render Tier 2: Sources (All + Matched First + Remaining Searchable)
                    siteRow.removeAllViews();
                    boolean allSitesSelected = selectedSiteKey[0].isEmpty();
                    TextView allChip =
                            a.text(
                                    matchedSrc > 0 ? ("全部源 (" + matchedSrc + ")") : "全部源",
                                    12f,
                                    allSitesSelected ? p.accent : MobileTheme.ceramicControlInk(p));
                    allChip.setTypeface(null, allSitesSelected ? Typeface.BOLD : Typeface.NORMAL);
                    allChip.setSingleLine(true);
                    allChip.setPadding(a.dp(11), a.dp(6), a.dp(11), a.dp(6));
                    allChip.setBackground(MobileTheme.ceramicChipBg(a, allSitesSelected, 999f));
                    MobileMotion.bindPress(allChip, 0.94f);
                    allChip.setOnClickListener(
                            v -> {
                                selectedSiteKey[0] = "";
                                if (!st.searching && !st.finished) {
                                    session.startStreamingDepot(st.option.id, false, false, null);
                                }
                                renderRef[0].run();
                            });
                    siteRow.addView(allChip, new LinearLayout.LayoutParams(-2, -2));

                    Set<String> renderedSiteKeys = new LinkedHashSet<>();
                    List<CuratedSourceRace.Match> snapMatches;
                    List<Cms.Site> snapSites;
                    synchronized (st) {
                        snapMatches = new ArrayList<>(st.matchedSources);
                        snapSites = new ArrayList<>(st.searchableSites);
                    }
                    // Matched sources first (with emerald dot + line count)
                    for (final CuratedSourceRace.Match m : snapMatches) {
                        if (m == null || m.site == null || m.video == null) continue;
                        renderedSiteKeys.add(m.site.key);
                        boolean sel = m.site.key.equals(selectedSiteKey[0]);
                        int lCnt = m.video.lines == null ? 0 : m.video.lines.size();
                        LinearLayout chip = a.row();
                        chip.setGravity(Gravity.CENTER_VERTICAL);
                        chip.setPadding(a.dp(10), a.dp(6), a.dp(11), a.dp(6));
                        chip.setBackground(MobileTheme.ceramicChipBg(a, sel, 999f));

                        View dot = new View(a);
                        GradientDrawable dotBg = new GradientDrawable();
                        dotBg.setShape(GradientDrawable.OVAL);
                        dotBg.setColor(sel ? p.accent : p.success);
                        dot.setBackground(dotBg);
                        LinearLayout.LayoutParams dlp =
                                new LinearLayout.LayoutParams(a.dp(6), a.dp(6));
                        dlp.rightMargin = a.dp(5);
                        chip.addView(dot, dlp);

                        TextView tv =
                                a.text(
                                        cleanSiteDisplayName(m.site.name) + " · " + lCnt,
                                        12f,
                                        sel ? p.accent : MobileTheme.ceramicControlInk(p));
                        tv.setTypeface(null, sel ? Typeface.BOLD : Typeface.NORMAL);
                        tv.setSingleLine(true);
                        chip.addView(tv);
                        MobileMotion.bindPress(chip, 0.94f);
                        chip.setOnClickListener(
                                v -> {
                                    selectedSiteKey[0] = m.site.key;
                                    renderRef[0].run();
                                });
                        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
                        lp.leftMargin = a.dp(7);
                        siteRow.addView(chip, lp);
                    }
                    // Remaining searchable sites in this depot (up to 36 chips for smooth scroll)
                    int extraAdded = 0;
                    for (final Cms.Site cand : snapSites) {
                        if (cand == null || renderedSiteKeys.contains(cand.key)) continue;
                        if (++extraAdded > 36) break;
                        boolean sel = cand.key.equals(selectedSiteKey[0]);
                        Integer stCode = st.siteStatus.get(cand.key);
                        boolean loading = stCode != null && stCode == SITE_LOADING;
                        boolean empty = stCode != null && stCode == SITE_EMPTY;
                        String lbl =
                                cleanSiteDisplayName(cand.name)
                                        + (loading ? "…" : (empty ? " (无)" : ""));
                        TextView tv =
                                a.text(
                                        lbl,
                                        12f,
                                        sel
                                                ? p.accent
                                                : (empty
                                                        ? p.textTertiary
                                                        : MobileTheme.ceramicControlSubInk(p)));
                        tv.setTypeface(null, sel ? Typeface.BOLD : Typeface.NORMAL);
                        tv.setSingleLine(true);
                        tv.setPadding(a.dp(11), a.dp(6), a.dp(11), a.dp(6));
                        tv.setBackground(MobileTheme.ceramicChipBg(a, sel, 999f));
                        MobileMotion.bindPress(tv, 0.94f);
                        tv.setOnClickListener(
                                v -> {
                                    selectedSiteKey[0] = cand.key;
                                    // Selecting a source without a line pulls ALL its routes
                                    // immediately
                                    session.probeSingleSourceAllRoutes(st.option.id, cand, false);
                                    renderRef[0].run();
                                });
                        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
                        lp.leftMargin = a.dp(7);
                        siteRow.addView(tv, lp);
                    }

                    // 3. Render Tier 3: Lines / Routes
                    lineList.removeAllViews();
                    if (allSitesSelected) {
                        lineHdr.setText(
                                matchedLines > 0
                                        ? ("已拉取匹配线路（" + matchedLines + " 条 · 点选直切）")
                                        : "可用线路");
                        if (snapMatches.isEmpty()) {
                            String msg =
                                    st.configLoading
                                            ? "正在加载子仓配置，随后自动拉取全部匹配线路…"
                                            : (st.searching
                                                    ? "正在并发拉取「"
                                                            + st.option.name
                                                            + "」各片源线路 ("
                                                            + st.completedCount
                                                            + "/"
                                                            + st.totalCount
                                                            + ")…"
                                                    : "当前子仓暂未匹配到《"
                                                            + session.targetVideo.title
                                                            + "》，可切换上方子仓或点击下方重新拉取");
                            TextView emptyTv =
                                    a.text(msg, 12.5f, MobileTheme.ceramicControlSubInk(p));
                            emptyTv.setGravity(Gravity.CENTER);
                            emptyTv.setPadding(a.dp(12), a.dp(24), a.dp(12), a.dp(24));
                            lineList.addView(emptyTv, new LinearLayout.LayoutParams(-1, -2));
                        } else {
                            for (final CuratedSourceRace.Match m : snapMatches) {
                                if (m == null
                                        || m.site == null
                                        || m.video == null
                                        || m.video.lines == null) continue;
                                String sLabel = cleanSiteDisplayName(m.site.name);
                                for (int li = 0; li < m.video.lines.size(); li++) {
                                    final int lineIdx = li;
                                    final Cms.Line ln = m.video.lines.get(li);
                                    boolean isCur =
                                            activeSite != null
                                                    && Objects.equals(activeSite.key, m.site.key)
                                                    && activeVideo != null
                                                    && li == activeLineIndex;
                                    addRouteOptionRow(
                                            a,
                                            p,
                                            lineList,
                                            sLabel + " · " + ln.name,
                                            ln.episodes.size() + " 集",
                                            isCur,
                                            () -> {
                                                dialog.dismiss();
                                                session.hasPresentedPlayable = true;
                                                session.applier.apply(
                                                        m.site, m.video, lineIdx, true);
                                            },
                                            onManageLine == null
                                                    ? null
                                                    : () -> {
                                                        dialog.dismiss();
                                                        onManageLine.onManageLine(
                                                                m.site, m.video, ln);
                                                    });
                                }
                            }
                        }
                    } else {
                        final CuratedSourceRace.Match chosenMatch =
                                st.findMatchBySiteKey(selectedSiteKey[0]);
                        Cms.Site chosenSite = chosenMatch != null ? chosenMatch.site : null;
                        if (chosenSite == null) {
                            for (Cms.Site c : snapSites) {
                                if (c != null && selectedSiteKey[0].equals(c.key)) {
                                    chosenSite = c;
                                    break;
                                }
                            }
                        }
                        final Cms.Site finalChosenSite = chosenSite;
                        String chosenName =
                                chosenSite != null ? cleanSiteDisplayName(chosenSite.name) : "已选源";
                        lineHdr.setText("「" + chosenName + "」的可用线路");

                        if (chosenMatch != null
                                && chosenMatch.video != null
                                && chosenMatch.video.lines != null
                                && !chosenMatch.video.lines.isEmpty()) {
                            for (int li = 0; li < chosenMatch.video.lines.size(); li++) {
                                final int lineIdx = li;
                                final Cms.Line ln = chosenMatch.video.lines.get(li);
                                boolean isCur =
                                        activeSite != null
                                                && Objects.equals(
                                                        activeSite.key, chosenMatch.site.key)
                                                && li == activeLineIndex;
                                addRouteOptionRow(
                                        a,
                                        p,
                                        lineList,
                                        ln.name,
                                        ln.episodes.size() + " 集",
                                        isCur,
                                        () -> {
                                            dialog.dismiss();
                                            session.hasPresentedPlayable = true;
                                            session.applier.apply(
                                                    chosenMatch.site,
                                                    chosenMatch.video,
                                                    lineIdx,
                                                    true);
                                        },
                                        onManageLine == null
                                                ? null
                                                : () -> {
                                                    dialog.dismiss();
                                                    onManageLine.onManageLine(
                                                            chosenMatch.site,
                                                            chosenMatch.video,
                                                            ln);
                                                });
                            }
                        } else {
                            Integer code = st.siteStatus.get(selectedSiteKey[0]);
                            boolean isLoading = code != null && code == SITE_LOADING;
                            String msg =
                                    isLoading
                                            ? "正在拉取「" + chosenName + "」的全部匹配线路…"
                                            : "「"
                                                    + chosenName
                                                    + "」暂未匹配到《"
                                                    + session.targetVideo.title
                                                    + "》的播放线路";
                            TextView statusRow =
                                    a.text(msg, 12.5f, MobileTheme.ceramicControlSubInk(p));
                            statusRow.setGravity(Gravity.CENTER);
                            statusRow.setPadding(a.dp(12), a.dp(24), a.dp(12), a.dp(24));
                            lineList.addView(statusRow, new LinearLayout.LayoutParams(-1, -2));
                        }

                        // Update bottom CTA for selected source (default pull ALL routes of this
                        // source)
                        primaryCta.setText(
                                chosenMatch != null
                                        ? ("使用「"
                                                + chosenName
                                                + "」全部 "
                                                + chosenMatch.video.lines.size()
                                                + " 条线路")
                                        : ("拉取「" + chosenName + "」全部线路"));
                        primaryCta.setOnClickListener(
                                v -> {
                                    dialog.dismiss();
                                    if (chosenMatch != null) {
                                        session.hasPresentedPlayable = true;
                                        session.applier.apply(
                                                chosenMatch.site, chosenMatch.video, -1, true);
                                    } else if (finalChosenSite != null) {
                                        a.toast("正在拉取「" + chosenName + "」全部线路…");
                                        session.probeSingleSourceAllRoutes(
                                                st.option.id, finalChosenSite, true);
                                    }
                                });
                        return;
                    }

                    // Bottom CTA when a sub-depot is selected without a specific source/line
                    if (!snapMatches.isEmpty()) {
                        CuratedSourceRace.Match preferred = null;
                        for (CuratedSourceRace.Match cand : snapMatches) {
                            if (cand != null
                                    && isPlayableWithoutUnconfiguredNetdisk(
                                            a, cand.site, cand.video)) {
                                preferred = cand;
                                break;
                            }
                        }
                        final CuratedSourceRace.Match best =
                                preferred != null ? preferred : snapMatches.get(0);
                        primaryCta.setText(
                                "应用「" + st.option.name + "」匹配线路（共 " + matchedLines + " 条）");
                        primaryCta.setOnClickListener(
                                v -> {
                                    dialog.dismiss();
                                    session.hasPresentedPlayable = true;
                                    session.applier.apply(best.site, best.video, -1, true);
                                    if (!st.finished && !st.searching) {
                                        session.startStreamingDepot(
                                                st.option.id, false, false, null);
                                    }
                                });
                    } else {
                        primaryCta.setText("拉取「" + st.option.name + "」全部匹配线路");
                        primaryCta.setOnClickListener(
                                v -> {
                                    dialog.dismiss();
                                    a.toast("正在拉取「" + st.option.name + "」全部匹配线路…");
                                    synchronized (st) {
                                        st.finished = false;
                                        st.siteStatus.clear();
                                    }
                                    session.startStreamingDepot(
                                            st.option.id, true, true, false, null);
                                });
                    }
                };

        final Runnable listener = () -> a.ui.post(renderRef[0]);
        session.uiListeners.add(listener);
        dialog.setOnDismissListener(d -> session.uiListeners.remove(listener));

        // Kick off streaming for the selected depot if it hasn't started yet
        DepotState initState = session.stateFor(selectedDepotId[0]);
        if (initState != null && !initState.searching && !initState.finished) {
            session.startStreamingDepot(initState.option.id, false, false, null);
        }

        FrameLayout.LayoutParams cardLp =
                new FrameLayout.LayoutParams(cardW, ViewGroup.LayoutParams.WRAP_CONTENT);
        cardLp.gravity = Gravity.CENTER_HORIZONTAL | Gravity.TOP;
        cardLp.topMargin = Math.max(a.dp(72), Math.round(screenH * 0.11f));
        rootBackdrop.addView(card, cardLp);

        dialog.setContentView(
                rootBackdrop,
                new ViewGroup.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        Window w = dialog.getWindow();
        if (w != null) {
            w.setBackgroundDrawable(new ColorDrawable(Color.TRANSPARENT));
            w.setLayout(
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.MATCH_PARENT);
            w.getDecorView().setTag(MobileBottomSheet.DRAWER_TAG);
            w.getDecorView().setPadding(0, 0, 0, 0);
        }

        dialog.show();
        renderRef[0].run();

        // Smooth Ceramic bubble pop-in motion (honors reduced motion)
        if (!MobileMotion.isReduced(a)) {
            rootBackdrop.setAlpha(0f);
            card.setAlpha(0f);
            card.setScaleX(0.94f);
            card.setScaleY(0.94f);
            card.setTranslationY(-a.dp(14));
            rootBackdrop
                    .animate()
                    .alpha(1f)
                    .setDuration(180L)
                    .setInterpolator(MotionTokens.createStandardInterpolator())
                    .start();
            card.animate()
                    .alpha(1f)
                    .scaleX(1f)
                    .scaleY(1f)
                    .translationY(0f)
                    .setDuration(240L)
                    .setInterpolator(MotionTokens.createDecelerateInterpolator())
                    .start();
        }
    }

    private static void addRouteOptionRow(
            MainActivity a,
            MobileTheme.Palette p,
            LinearLayout parent,
            String title,
            String epBadge,
            boolean active,
            Runnable onSelect,
            Runnable onManage) {
        LinearLayout row = a.row();
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(a.dp(12), a.dp(10), a.dp(10), a.dp(10));
        row.setBackground(MobileTheme.ceramicChipBg(a, active, 14f));
        MobileMotion.bindPress(row, 0.98f);

        View dot = new View(a);
        GradientDrawable dotBg = new GradientDrawable();
        dotBg.setShape(GradientDrawable.OVAL);
        dotBg.setColor(active ? p.accent : MobileTheme.withAlpha(p.textTertiary, 0x80));
        dot.setBackground(dotBg);
        LinearLayout.LayoutParams dlp = new LinearLayout.LayoutParams(a.dp(7), a.dp(7));
        dlp.rightMargin = a.dp(9);
        row.addView(dot, dlp);

        TextView nameTv = a.text(title, 13f, active ? p.accent : MobileTheme.ceramicControlInk(p));
        nameTv.setTypeface(null, active ? Typeface.BOLD : Typeface.NORMAL);
        nameTv.setSingleLine(true);
        nameTv.setEllipsize(TextUtils.TruncateAt.END);
        row.addView(nameTv, new LinearLayout.LayoutParams(0, -2, 1f));

        TextView epTv =
                a.text(epBadge, 11.5f, active ? p.accent : MobileTheme.ceramicControlSubInk(p));
        epTv.setPadding(a.dp(6), 0, a.dp(4), 0);
        row.addView(epTv);

        if (active) {
            TextView curTag = a.text("当前", 10.5f, p.accentOnFill);
            curTag.setTypeface(null, Typeface.BOLD);
            curTag.setPadding(a.dp(6), a.dp(2), a.dp(6), a.dp(2));
            curTag.setBackground(MobileTheme.accentPillBg(a, 999f));
            LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(-2, -2);
            clp.leftMargin = a.dp(4);
            row.addView(curTag, clp);
        }

        if (onManage != null) {
            TextView manageTv = a.text("管理", 11f, MobileTheme.ceramicControlSubInk(p));
            manageTv.setPadding(a.dp(8), a.dp(4), a.dp(8), a.dp(4));
            manageTv.setBackground(MobileTheme.subtleBg(a, 999f));
            manageTv.setOnClickListener(v -> onManage.run());
            LinearLayout.LayoutParams mlp = new LinearLayout.LayoutParams(-2, -2);
            mlp.leftMargin = a.dp(6);
            row.addView(manageTv, mlp);
        }

        row.setOnClickListener(v -> onSelect.run());
        if (onManage != null) {
            row.setOnLongClickListener(
                    v -> {
                        onManage.run();
                        return true;
                    });
        }
        LinearLayout.LayoutParams rlp = new LinearLayout.LayoutParams(-1, -2);
        rlp.bottomMargin = a.dp(7);
        parent.addView(row, rlp);
    }

    static String cleanSiteDisplayName(String raw) {
        if (raw == null) return "";
        String s = raw.trim();
        if (s.startsWith("[") && s.contains("] ")) {
            int idx = s.indexOf("] ");
            if (idx > 0 && idx + 2 < s.length()) {
                return s.substring(idx + 2).trim();
            }
        }
        return s;
    }
}
