package com.pilipala.marcomovie;

import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Pure-JVM configuration, category matcher, in-memory cache, and mobile bottom-sheet UI for
 * customizing the Home Immersive Hero billboard recommendation source (default curated multi-chart
 * vs active Home site vs any pinned subscription site) and content categories (剧集 / 电影 / 动漫 / 综艺 or
 * an exact site category tab).
 */
final class MobileHeroRecommendConfig {
    static final String MODE_CURATED = "curated";
    static final String MODE_ACTIVE_SITE = "active";
    static final String MODE_CUSTOM_SITE = "site";

    static final String CAT_TV = "tv";
    static final String CAT_MOVIE = "movie";
    static final String CAT_ANIME = "anime";
    static final String CAT_VARIETY = "variety";

    static final List<String> ALL_CATEGORIES =
            Collections.unmodifiableList(Arrays.asList(CAT_TV, CAT_MOVIE, CAT_ANIME, CAT_VARIETY));

    private static final Map<String, List<Cms.Video>> SITE_HERO_CACHE =
            Collections.synchronizedMap(
                    new LinkedHashMap<String, List<Cms.Video>>(16, 0.75f, true) {
                        @Override
                        protected boolean removeEldestEntry(
                                Map.Entry<String, List<Cms.Video>> eldest) {
                            return size() > 16;
                        }
                    });

    private static final Map<String, List<Cms.Category>> SITE_CATEGORY_CACHE =
            Collections.synchronizedMap(
                    new LinkedHashMap<String, List<Cms.Category>>(16, 0.75f, true) {
                        @Override
                        protected boolean removeEldestEntry(
                                Map.Entry<String, List<Cms.Category>> eldest) {
                            return size() > 16;
                        }
                    });

    private MobileHeroRecommendConfig() {}

    static final class Config {
        final String mode;
        final String siteKey;
        final String siteName;
        final Set<String> categories;
        final String siteCategoryId;
        final String siteCategoryName;

        Config(
                String mode,
                String siteKey,
                String siteName,
                Set<String> categories,
                String siteCategoryId,
                String siteCategoryName) {
            if (MODE_ACTIVE_SITE.equals(mode)) {
                this.mode = MODE_ACTIVE_SITE;
            } else if (MODE_CUSTOM_SITE.equals(mode)) {
                this.mode = MODE_CUSTOM_SITE;
            } else {
                this.mode = MODE_CURATED;
            }
            this.siteKey = siteKey == null ? "" : siteKey.trim();
            this.siteName = siteName == null ? "" : siteName.trim();
            Set<String> cleanCats = new LinkedHashSet<>();
            if (categories != null) {
                for (String c : categories) {
                    if (ALL_CATEGORIES.contains(c)) {
                        cleanCats.add(c);
                    }
                }
            }
            if (cleanCats.isEmpty()) {
                cleanCats.addAll(ALL_CATEGORIES);
            }
            this.categories = Collections.unmodifiableSet(cleanCats);
            this.siteCategoryId = siteCategoryId == null ? "" : siteCategoryId.trim();
            this.siteCategoryName = siteCategoryName == null ? "" : siteCategoryName.trim();
        }

        boolean isAllCategories() {
            return categories.size() >= ALL_CATEGORIES.size();
        }

        boolean isDefaultCuratedAll() {
            return MODE_CURATED.equals(mode) && isAllCategories();
        }

        String signatureKey(String activeSiteKey) {
            String effSite =
                    MODE_ACTIVE_SITE.equals(mode)
                            ? (activeSiteKey == null ? "" : activeSiteKey)
                            : siteKey;
            return mode + "|" + effSite + "|" + siteCategoryId + "|" + categories;
        }
    }

    static Config defaultConfig() {
        return new Config(MODE_CURATED, "", "", ALL_CATEGORIESSet(), "", "");
    }

    private static Set<String> ALL_CATEGORIESSet() {
        return new LinkedHashSet<>(ALL_CATEGORIES);
    }

    static Config parse(String rawJson) {
        if (rawJson == null || rawJson.trim().isEmpty()) {
            return defaultConfig();
        }
        try {
            JSONObject obj = new JSONObject(rawJson.trim());
            String mode = obj.optString("mode", MODE_CURATED).trim();
            String siteKey = obj.optString("siteKey", "").trim();
            String siteName = obj.optString("siteName", "").trim();
            String siteCatId = obj.optString("siteCategoryId", "").trim();
            String siteCatName = obj.optString("siteCategoryName", "").trim();
            JSONArray arr = obj.optJSONArray("categories");
            Set<String> cats = new LinkedHashSet<>();
            if (arr != null) {
                for (int i = 0; i < arr.length(); i++) {
                    String c = arr.optString(i, "").trim().toLowerCase(Locale.ROOT);
                    if (ALL_CATEGORIES.contains(c)) {
                        cats.add(c);
                    }
                }
            }
            if (MODE_CUSTOM_SITE.equals(mode) && siteKey.isEmpty() && siteName.isEmpty()) {
                mode = MODE_CURATED;
            }
            return new Config(mode, siteKey, siteName, cats, siteCatId, siteCatName);
        } catch (Exception ignored) {
            return defaultConfig();
        }
    }

    static String serialize(Config cfg) {
        if (cfg == null || cfg.isDefaultCuratedAll()) {
            return "";
        }
        try {
            JSONObject obj = new JSONObject();
            obj.put("mode", cfg.mode);
            if (!cfg.siteKey.isEmpty()) obj.put("siteKey", cfg.siteKey);
            if (!cfg.siteName.isEmpty()) obj.put("siteName", cfg.siteName);
            if (!cfg.siteCategoryId.isEmpty()) obj.put("siteCategoryId", cfg.siteCategoryId);
            if (!cfg.siteCategoryName.isEmpty()) obj.put("siteCategoryName", cfg.siteCategoryName);
            JSONArray arr = new JSONArray();
            for (String c : cfg.categories) {
                arr.put(c);
            }
            obj.put("categories", arr);
            return obj.toString();
        } catch (Exception ignored) {
            return "";
        }
    }

    static Config load(MainActivity a) {
        if (a == null) return defaultConfig();
        return parse(a.mobilePrefs().getString(Prefs.MOBILE_HERO_RECOMMEND_JSON, ""));
    }

    static void save(MainActivity a, Config cfg) {
        if (a == null) return;
        a.mobilePrefs().edit().putString(Prefs.MOBILE_HERO_RECOMMEND_JSON, serialize(cfg)).apply();
        SITE_HERO_CACHE.clear();
        MobileHomeSections.bumpRevision();
    }

    static void clearCache() {
        SITE_HERO_CACHE.clear();
        SITE_CATEGORY_CACHE.clear();
    }

    static String categoryLabel(String cat) {
        if (CAT_TV.equals(cat)) return "剧集";
        if (CAT_MOVIE.equals(cat)) return "电影";
        if (CAT_ANIME.equals(cat)) return "动漫";
        if (CAT_VARIETY.equals(cat)) return "综艺";
        return "全部";
    }

    static String formatCategoriesShort(Set<String> cats) {
        if (cats == null || cats.isEmpty() || cats.size() >= ALL_CATEGORIES.size()) {
            return "全部类别";
        }
        StringBuilder sb = new StringBuilder();
        for (String c : ALL_CATEGORIES) {
            if (!cats.contains(c)) continue;
            if (sb.length() > 0) sb.append('/');
            sb.append(categoryLabel(c));
        }
        return sb.length() == 0 ? "全部类别" : sb.toString();
    }

    static String formatSummary(MainActivity a) {
        Config cfg = load(a);
        return formatSummary(cfg, a != null ? a.config : null);
    }

    static String formatSummary(Config cfg, Cms.Config cmsConfig) {
        if (cfg == null || cfg.isDefaultCuratedAll()) {
            return "默认精选 · 全部类别";
        }
        String srcPart;
        if (MODE_CURATED.equals(cfg.mode)) {
            srcPart = "默认精选";
        } else if (MODE_ACTIVE_SITE.equals(cfg.mode)) {
            srcPart = "跟随当前站点";
        } else {
            Cms.Site resolved = resolveCustomSite(cfg, cmsConfig, null);
            String name =
                    resolved != null && resolved.name != null && !resolved.name.trim().isEmpty()
                            ? resolved.name.trim()
                            : (!cfg.siteName.isEmpty() ? cfg.siteName : "指定站点");
            if (name.length() > 8) name = name.substring(0, 8) + "…";
            srcPart = name;
        }
        String catPart =
                (!MODE_CURATED.equals(cfg.mode)
                                && !cfg.siteCategoryId.isEmpty()
                                && !cfg.siteCategoryName.isEmpty())
                        ? cfg.siteCategoryName
                        : formatCategoriesShort(cfg.categories);
        return srcPart + " · " + catPart;
    }

    /**
     * Resolves a usable VOD {@link Cms.Site} for {@link #MODE_CUSTOM_SITE} or {@link
     * #MODE_ACTIVE_SITE}. Excludes search-only / config-center sites that cannot supply browseable
     * poster recommendations. Returns {@code null} when curated mode is active or the target site
     * is unavailable (allowing seamless fallback to curated recommendations).
     */
    static Cms.Site resolveEffectiveSite(
            Config cfg, Cms.Config cmsConfig, Cms.Site activeHomeSite, MainActivity a) {
        if (cfg == null || MODE_CURATED.equals(cfg.mode)) {
            return null;
        }
        if (MODE_ACTIVE_SITE.equals(cfg.mode)) {
            return isEligibleHeroSite(activeHomeSite, a) ? activeHomeSite : null;
        }
        Cms.Site target = resolveCustomSite(cfg, cmsConfig, a);
        return isEligibleHeroSite(target, a) ? target : null;
    }

    static Cms.Site resolveCustomSite(Config cfg, Cms.Config cmsConfig, MainActivity a) {
        if (cfg == null || cmsConfig == null || cmsConfig.sites == null) return null;
        if (!cfg.siteKey.isEmpty()) {
            for (Cms.Site s : cmsConfig.sites) {
                if (s != null && cfg.siteKey.equals(s.key) && isEligibleHeroSite(s, a)) {
                    return s;
                }
            }
        }
        if (!cfg.siteName.isEmpty()) {
            for (Cms.Site s : cmsConfig.sites) {
                if (s != null
                        && s.name != null
                        && cfg.siteName.equalsIgnoreCase(s.name.trim())
                        && isEligibleHeroSite(s, a)) {
                    return s;
                }
            }
        }
        return null;
    }

    static boolean isEligibleHeroSite(Cms.Site s, MainActivity a) {
        if (s == null || s.key == null || s.key.trim().isEmpty()) return false;
        if (MobileCuratedDiscovery.isCuratedSite(s)) return false;
        if (SourceController.isDedicatedConfigSite(s)) return false;
        if (a != null && !a.available(s)) return false;
        return true;
    }

    static List<Cms.Site> listEligibleSites(MainActivity a) {
        if (a == null || a.config == null || a.config.sites == null) {
            return Collections.emptyList();
        }
        List<Cms.Site> out = new ArrayList<>();
        for (Cms.Site s : a.config.sites) {
            if (isEligibleHeroSite(s, a)) {
                out.add(s);
            }
        }
        return out;
    }

    /** Classifies a CMS site category tab name into one of {@code tv / movie / anime / variety}. */
    static String classifyCmsCategoryName(String rawName) {
        if (rawName == null) return "";
        String n = rawName.trim().toLowerCase(Locale.ROOT);
        if (n.isEmpty()) return "";
        if (n.contains("解说") || n.contains("预告") || n.contains("资讯") || n.contains("体育")) {
            return "";
        }
        if (n.contains("动漫")
                || n.contains("番剧")
                || n.contains("动画")
                || n.contains("国漫")
                || n.contains("日漫")
                || n.contains("二次元")) {
            return CAT_ANIME;
        }
        if (n.contains("综艺") || n.contains("真人秀") || n.contains("晚会") || n.contains("脱口秀")) {
            return CAT_VARIETY;
        }
        if (n.contains("剧")
                || n.contains("连续")
                || n.contains("国产")
                || n.contains("陆剧")
                || n.contains("美剧")
                || n.contains("韩剧")
                || n.contains("港剧")
                || n.contains("日剧")
                || n.contains("泰剧")
                || n.contains("台剧")
                || n.contains("英剧")
                || n.contains("欧美")
                || n.contains("海外")
                || n.contains("series")
                || n.contains("drama")) {
            return CAT_TV;
        }
        if (n.contains("影")
                || n.contains("片")
                || n.contains("院线")
                || n.contains("蓝光")
                || n.contains("4k")
                || n.contains("杜比")
                || n.contains("movie")
                || n.contains("film")) {
            return CAT_MOVIE;
        }
        return "";
    }

    /**
     * Picks the matching {@link Cms.Category} tabs from a CMS site for the user's configured
     * category filter. If an explicit {@code siteCategoryId} is present on the site, selects it
     * directly; otherwise selects the best matching tab per requested generic category.
     */
    static List<Cms.Category> matchSiteCategories(List<Cms.Category> siteCats, Config cfg) {
        if (siteCats == null || siteCats.isEmpty() || cfg == null) {
            return Collections.emptyList();
        }
        if (!cfg.siteCategoryId.isEmpty()) {
            for (Cms.Category c : siteCats) {
                if (c != null && cfg.siteCategoryId.equals(c.id)) {
                    return Collections.singletonList(c);
                }
            }
        }
        if (cfg.isAllCategories()) {
            return Collections.emptyList();
        }
        List<Cms.Category> matched = new ArrayList<>();
        Set<String> coveredKinds = new LinkedHashSet<>();
        // First pass: prefer top-level canonical names ("电视剧/连续剧/剧集", "电影", "动漫", "综艺")
        for (String wantKind : ALL_CATEGORIES) {
            if (!cfg.categories.contains(wantKind)) continue;
            for (Cms.Category c : siteCats) {
                if (c == null || c.id == null || c.id.isEmpty()) continue;
                if (isCanonicalCategoryTitle(c.name, wantKind)) {
                    matched.add(c);
                    coveredKinds.add(wantKind);
                    break;
                }
            }
        }
        // Second pass: broader sub-genre match for any uncovered requested kind
        for (String wantKind : ALL_CATEGORIES) {
            if (!cfg.categories.contains(wantKind) || coveredKinds.contains(wantKind)) continue;
            for (Cms.Category c : siteCats) {
                if (c == null || c.id == null || c.id.isEmpty() || matched.contains(c)) continue;
                if (wantKind.equals(classifyCmsCategoryName(c.name))) {
                    matched.add(c);
                    coveredKinds.add(wantKind);
                    break;
                }
            }
        }
        return matched;
    }

    private static boolean isCanonicalCategoryTitle(String name, String kind) {
        if (name == null) return false;
        String n = name.trim();
        if (CAT_TV.equals(kind)) {
            return n.equals("电视剧")
                    || n.equals("连续剧")
                    || n.equals("剧集")
                    || n.equals("热播剧")
                    || n.equals("国产剧");
        }
        if (CAT_MOVIE.equals(kind)) {
            return n.equals("电影") || n.equals("影片") || n.equals("院线电影");
        }
        if (CAT_ANIME.equals(kind)) {
            return n.equals("动漫") || n.equals("番剧") || n.equals("动画");
        }
        if (CAT_VARIETY.equals(kind)) {
            return n.equals("综艺") || n.equals("热门综艺");
        }
        return false;
    }

    static List<Cms.Video> filterPosterHeroCandidates(List<Cms.Video> videos, int maxItems) {
        int cap = Math.max(1, Math.min(10, maxItems));
        List<Cms.Video> out = new ArrayList<>(cap);
        if (videos == null) return out;
        Set<String> seen = new LinkedHashSet<>();
        for (Cms.Video v : videos) {
            if (v == null || v.title == null || v.title.trim().isEmpty()) continue;
            if (v.id != null && v.id.startsWith("netdisk_qr:")) continue;
            if (v.poster == null || v.poster.trim().isEmpty()) continue;
            String key = (v.id != null && !v.id.isEmpty()) ? v.id : v.title.trim();
            if (seen.add(key)) {
                out.add(v);
                if (out.size() >= cap) break;
            }
        }
        return out;
    }

    static List<Cms.Video> peekCachedSiteHero(Cms.Site site, Config cfg) {
        if (site == null || cfg == null) return Collections.emptyList();
        String cacheKey = site.key + "|" + cfg.siteCategoryId + "|" + cfg.categories;
        List<Cms.Video> hit = SITE_HERO_CACHE.get(cacheKey);
        if (hit != null && !hit.isEmpty()) {
            return new ArrayList<>(hit);
        }
        return Collections.emptyList();
    }

    interface SiteHeroCallback {
        void onReady(Cms.Site ownerSite, List<Cms.Video> items);
    }

    static void fetchSiteHeroAsync(
            final MainActivity a,
            final Cms.Site targetSite,
            final Config cfg,
            final int ticket,
            final SiteHeroCallback callback) {
        if (a == null || targetSite == null || cfg == null || callback == null) return;
        final String cacheKey = targetSite.key + "|" + cfg.siteCategoryId + "|" + cfg.categories;
        List<Cms.Video> cached = SITE_HERO_CACHE.get(cacheKey);
        if (cached != null && !cached.isEmpty()) {
            callback.onReady(targetSite, new ArrayList<>(cached));
            return;
        }
        // Fast path: if default/all categories requested and MainActivity already has warm homeData
        if (cfg.siteCategoryId.isEmpty() && cfg.isAllCategories()) {
            HomeScreen.Snapshot warm = a.homeData.get(targetSite.key);
            if (warm != null && warm.videos != null && !warm.videos.isEmpty()) {
                if (warm.categories != null && !warm.categories.isEmpty()) {
                    SITE_CATEGORY_CACHE.put(targetSite.key, new ArrayList<>(warm.categories));
                }
                List<Cms.Video> lead = filterPosterHeroCandidates(warm.videos, 8);
                if (!lead.isEmpty()) {
                    SITE_HERO_CACHE.put(cacheKey, lead);
                    callback.onReady(targetSite, new ArrayList<>(lead));
                    return;
                }
            }
        }
        a.worker.execute(
                () -> {
                    try {
                        SourceEngine eng = a.engine(targetSite);
                        HomeScreen.Snapshot warm = a.homeData.get(targetSite.key);
                        List<Cms.Category> siteCats =
                                (warm != null
                                                && warm.categories != null
                                                && !warm.categories.isEmpty())
                                        ? new ArrayList<>(warm.categories)
                                        : SITE_CATEGORY_CACHE.get(targetSite.key);
                        String homeRaw = null;
                        if (siteCats == null || siteCats.isEmpty()) {
                            homeRaw = eng.home();
                            siteCats = Cms.categories(homeRaw);
                            if (siteCats != null && !siteCats.isEmpty()) {
                                SITE_CATEGORY_CACHE.put(targetSite.key, new ArrayList<>(siteCats));
                            }
                        }
                        List<Cms.Category> matchedCats = matchSiteCategories(siteCats, cfg);
                        List<Cms.Video> candidates;
                        if (!matchedCats.isEmpty()) {
                            List<List<Cms.Video>> pools = new ArrayList<>(matchedCats.size());
                            int limitCats = Math.min(3, matchedCats.size());
                            for (int i = 0; i < limitCats; i++) {
                                Cms.Category mc = matchedCats.get(i);
                                try {
                                    Cms.Listing l =
                                            Cms.listing(
                                                    eng.category(
                                                            mc.id,
                                                            1,
                                                            Collections
                                                                    .<String, String>emptyMap()));
                                    if (l != null && !l.videos.isEmpty()) {
                                        pools.add(filterPosterHeroCandidates(l.videos, 8));
                                    }
                                } catch (Exception ignored) {
                                }
                            }
                            candidates = interleavePools(pools, 8);
                        } else {
                            if (warm != null && warm.videos != null && !warm.videos.isEmpty()) {
                                candidates = filterPosterHeroCandidates(warm.videos, 8);
                            } else {
                                if (homeRaw == null) homeRaw = eng.home();
                                Cms.Listing homeListing = Cms.listing(homeRaw);
                                List<Cms.Video> vids = homeListing.videos;
                                if ((vids == null || vids.isEmpty())
                                        && siteCats != null
                                        && !siteCats.isEmpty()) {
                                    vids =
                                            Cms.listing(
                                                            eng.category(
                                                                    siteCats.get(0).id,
                                                                    1,
                                                                    Collections
                                                                            .<String, String>
                                                                                    emptyMap()))
                                                    .videos;
                                }
                                candidates = filterPosterHeroCandidates(vids, 8);
                            }
                        }
                        final List<Cms.Video> finalItems =
                                candidates == null
                                        ? Collections.<Cms.Video>emptyList()
                                        : candidates;
                        if (!finalItems.isEmpty()) {
                            SITE_HERO_CACHE.put(cacheKey, finalItems);
                        }
                        a.ui.post(
                                () -> {
                                    if (a.isFinishing() || ticket != a.generation) return;
                                    callback.onReady(targetSite, new ArrayList<>(finalItems));
                                });
                    } catch (Exception ignored) {
                        a.ui.post(
                                () -> {
                                    if (a.isFinishing() || ticket != a.generation) return;
                                    callback.onReady(
                                            targetSite, Collections.<Cms.Video>emptyList());
                                });
                    }
                });
    }

    static List<Cms.Video> interleavePools(List<List<Cms.Video>> pools, int maxItems) {
        int cap = Math.max(1, Math.min(10, maxItems));
        List<Cms.Video> out = new ArrayList<>(cap);
        if (pools == null || pools.isEmpty()) return out;
        Set<String> seen = new LinkedHashSet<>();
        int maxLen = 0;
        for (List<Cms.Video> p : pools) {
            if (p != null && p.size() > maxLen) maxLen = p.size();
        }
        for (int r = 0; r < maxLen && out.size() < cap; r++) {
            for (List<Cms.Video> p : pools) {
                if (out.size() >= cap) break;
                if (p == null || r >= p.size()) continue;
                Cms.Video v = p.get(r);
                if (v == null || v.title == null || v.title.trim().isEmpty()) continue;
                String key = (v.id != null && !v.id.isEmpty()) ? v.id : v.title.trim();
                if (seen.add(key)) {
                    out.add(v);
                }
            }
        }
        return out;
    }

    /** Interactive Mobile Bottom Sheet configuring Hero recommendation source and categories. */
    static void showConfigSheet(
            final MainActivity a, final MobileRootShell shell, final Runnable onChanged) {
        if (a == null || a.isFinishing()) return;
        final MobileTheme.Palette p = MobileTheme.of(a);
        Config init = load(a);

        final String[] mode = {init.mode};
        final String[] siteKey = {init.siteKey};
        final String[] siteName = {init.siteName};
        final Set<String> chosenCats = new LinkedHashSet<>(init.categories);
        final String[] siteCatId = {init.siteCategoryId};
        final String[] siteCatName = {init.siteCategoryName};
        final List<Cms.Site> eligibleSites = listEligibleSites(a);
        final List<Cms.Category> loadedSiteCats = new ArrayList<>();
        final String[] loadedCatsForSiteKey = {""};
        final boolean[] loadingSiteCats = {false};

        final LinearLayout root = a.vertical();
        root.setPadding(a.dp(2), a.dp(4), a.dp(2), a.dp(8));

        final Runnable[] rebuild = new Runnable[1];
        final Runnable commitAndNotify =
                () -> {
                    Config next =
                            new Config(
                                    mode[0],
                                    siteKey[0],
                                    siteName[0],
                                    chosenCats,
                                    MODE_CURATED.equals(mode[0]) ? "" : siteCatId[0],
                                    MODE_CURATED.equals(mode[0]) ? "" : siteCatName[0]);
                    save(a, next);
                    if (onChanged != null) onChanged.run();
                };

        final Runnable triggerLoadSiteCategories =
                () -> {
                    Cms.Site target = null;
                    if (MODE_CUSTOM_SITE.equals(mode[0])) {
                        for (Cms.Site s : eligibleSites) {
                            if (s.key.equals(siteKey[0])) {
                                target = s;
                                break;
                            }
                        }
                    } else if (MODE_ACTIVE_SITE.equals(mode[0]) && shell != null) {
                        if (isEligibleHeroSite(shell.activeSite, a)) {
                            target = shell.activeSite;
                        }
                    }
                    if (target == null) {
                        loadedSiteCats.clear();
                        loadedCatsForSiteKey[0] = "";
                        loadingSiteCats[0] = false;
                        return;
                    }
                    if (target.key.equals(loadedCatsForSiteKey[0]) && !loadedSiteCats.isEmpty()) {
                        return;
                    }
                    HomeScreen.Snapshot warm = a.homeData.get(target.key);
                    List<Cms.Category> cached =
                            (warm != null && warm.categories != null && !warm.categories.isEmpty())
                                    ? warm.categories
                                    : SITE_CATEGORY_CACHE.get(target.key);
                    if (cached != null && !cached.isEmpty()) {
                        loadedSiteCats.clear();
                        loadedSiteCats.addAll(cached);
                        loadedCatsForSiteKey[0] = target.key;
                        loadingSiteCats[0] = false;
                        return;
                    }
                    final Cms.Site fetchSite = target;
                    loadedCatsForSiteKey[0] = fetchSite.key;
                    loadedSiteCats.clear();
                    loadingSiteCats[0] = true;
                    a.worker.execute(
                            () -> {
                                List<Cms.Category> fetched = Collections.emptyList();
                                try {
                                    String raw = a.engine(fetchSite).home();
                                    fetched = Cms.categories(raw);
                                    if (fetched != null && !fetched.isEmpty()) {
                                        SITE_CATEGORY_CACHE.put(
                                                fetchSite.key, new ArrayList<>(fetched));
                                    }
                                } catch (Exception ignored) {
                                }
                                final List<Cms.Category> res =
                                        fetched == null
                                                ? Collections.<Cms.Category>emptyList()
                                                : fetched;
                                a.ui.post(
                                        () -> {
                                            if (a.isFinishing()
                                                    || !fetchSite.key.equals(
                                                            loadedCatsForSiteKey[0])) {
                                                return;
                                            }
                                            loadingSiteCats[0] = false;
                                            loadedSiteCats.clear();
                                            loadedSiteCats.addAll(res);
                                            if (rebuild[0] != null) rebuild[0].run();
                                        });
                            });
                };

        rebuild[0] =
                () -> {
                    root.removeAllViews();

                    TextView srcHdr = a.text("推荐来源", 12.5f, p.textSecondary);
                    srcHdr.setTypeface(null, Typeface.BOLD);
                    root.addView(srcHdr);
                    a.gap(root, 8);

                    String[] modeIds = {MODE_CURATED, MODE_ACTIVE_SITE, MODE_CUSTOM_SITE};
                    String[] modeTitles = {"默认精选推荐", "跟随当前站点", "指定片源站点"};
                    String[] modeDescs = {
                        "综合热门高分影视榜单（与当前片源解耦，保持默认推荐）",
                        "随首页当前选中的点播站点自动同步大海报内容",
                        eligibleSites.isEmpty() ? "请先导入订阅片源后再指定具体站点" : "固定使用你指定的某个站点作为首页大海报来源"
                    };
                    for (int i = 0; i < modeIds.length; i++) {
                        final String mid = modeIds[i];
                        boolean sel = mid.equals(mode[0]);
                        LinearLayout card = a.vertical();
                        card.setPadding(a.dp(13), a.dp(11), a.dp(13), a.dp(11));
                        GradientDrawable bg = new GradientDrawable();
                        bg.setCornerRadius(a.dp(13));
                        bg.setColor(
                                sel
                                        ? MobileTheme.withAlpha(p.accent, p.isDark ? 0x24 : 0x14)
                                        : p.bgSubtle);
                        bg.setStroke(
                                Math.max(1, a.dp(sel ? 1.4f : 0.7f)), sel ? p.accent : p.hairline);
                        card.setBackground(bg);

                        LinearLayout top = a.row();
                        top.setGravity(Gravity.CENTER_VERTICAL);
                        TextView t = a.text(modeTitles[i], 14f, sel ? p.accent : p.textPrimary);
                        t.setTypeface(null, Typeface.BOLD);
                        top.addView(t, new LinearLayout.LayoutParams(0, -2, 1f));
                        if (sel) {
                            top.addView(
                                    MobileIcons.create(a, MobileIcons.IC_CHECK, 15f, p.accent),
                                    new LinearLayout.LayoutParams(a.dp(15), a.dp(15)));
                        }
                        card.addView(top, new LinearLayout.LayoutParams(-1, -2));

                        TextView d = a.text(modeDescs[i], 11.8f, p.textSecondary);
                        d.setPadding(0, a.dp(3), 0, 0);
                        card.addView(d, new LinearLayout.LayoutParams(-1, -2));

                        if (MODE_CUSTOM_SITE.equals(mid) && sel && !eligibleSites.isEmpty()) {
                            a.gap(card, 8);
                            LinearLayout siteBar = a.row();
                            siteBar.setGravity(Gravity.CENTER_VERTICAL);
                            siteBar.setPadding(a.dp(11), a.dp(8), a.dp(11), a.dp(8));
                            siteBar.setBackground(MobileTheme.cardBg(a, 10));
                            String curLabel = !siteName[0].isEmpty() ? siteName[0] : "点击选择站点";
                            TextView sLbl = a.text("已选站点：" + curLabel, 12.5f, p.textPrimary);
                            sLbl.setTypeface(null, Typeface.BOLD);
                            sLbl.setSingleLine(true);
                            sLbl.setEllipsize(TextUtils.TruncateAt.END);
                            siteBar.addView(sLbl, new LinearLayout.LayoutParams(0, -2, 1f));
                            TextView pickBtn = a.text("切换站点 ▸", 12f, p.accent);
                            pickBtn.setTypeface(null, Typeface.BOLD);
                            siteBar.addView(pickBtn);
                            MobileMotion.bindPress(siteBar, 0.96f);
                            siteBar.setOnClickListener(
                                    v ->
                                            showSitePickerDialog(
                                                    a,
                                                    eligibleSites,
                                                    siteKey[0],
                                                    picked -> {
                                                        siteKey[0] = picked.key;
                                                        siteName[0] = picked.name;
                                                        siteCatId[0] = "";
                                                        siteCatName[0] = "";
                                                        triggerLoadSiteCategories.run();
                                                        commitAndNotify.run();
                                                        rebuild[0].run();
                                                    }));
                            card.addView(siteBar, new LinearLayout.LayoutParams(-1, -2));
                        }

                        MobileMotion.bindPress(card, 0.97f);
                        card.setOnClickListener(
                                v -> {
                                    if (MODE_CUSTOM_SITE.equals(mid)) {
                                        if (eligibleSites.isEmpty()) {
                                            a.toast("尚未导入可用点播片源");
                                            return;
                                        }
                                        if (siteKey[0].isEmpty()) {
                                            Cms.Site def =
                                                    (shell != null
                                                                    && isEligibleHeroSite(
                                                                            shell.activeSite, a))
                                                            ? shell.activeSite
                                                            : eligibleSites.get(0);
                                            siteKey[0] = def.key;
                                            siteName[0] = def.name;
                                        }
                                    }
                                    if (!mid.equals(mode[0])) {
                                        mode[0] = mid;
                                        siteCatId[0] = "";
                                        siteCatName[0] = "";
                                        triggerLoadSiteCategories.run();
                                        commitAndNotify.run();
                                        rebuild[0].run();
                                    } else if (MODE_CUSTOM_SITE.equals(mid)
                                            && !eligibleSites.isEmpty()) {
                                        showSitePickerDialog(
                                                a,
                                                eligibleSites,
                                                siteKey[0],
                                                picked -> {
                                                    siteKey[0] = picked.key;
                                                    siteName[0] = picked.name;
                                                    siteCatId[0] = "";
                                                    siteCatName[0] = "";
                                                    triggerLoadSiteCategories.run();
                                                    commitAndNotify.run();
                                                    rebuild[0].run();
                                                });
                                    }
                                });
                        LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(-1, -2);
                        clp.bottomMargin = a.dp(8);
                        root.addView(card, clp);
                    }

                    a.gap(root, 6);
                    TextView catHdr = a.text("推荐剧集类别（可多选）", 12.5f, p.textSecondary);
                    catHdr.setTypeface(null, Typeface.BOLD);
                    root.addView(catHdr);
                    a.gap(root, 8);

                    boolean allSelected =
                            siteCatId[0].isEmpty() && chosenCats.size() >= ALL_CATEGORIES.size();
                    LinearLayout pillRow1 = a.row();
                    pillRow1.addView(
                            buildCategoryPill(
                                    a,
                                    p,
                                    "全部类别",
                                    allSelected,
                                    () -> {
                                        siteCatId[0] = "";
                                        siteCatName[0] = "";
                                        chosenCats.clear();
                                        chosenCats.addAll(ALL_CATEGORIES);
                                        commitAndNotify.run();
                                        rebuild[0].run();
                                    }),
                            pillLp(a, true));
                    String[] row1Kinds = {CAT_TV, CAT_MOVIE};
                    for (int i = 0; i < row1Kinds.length; i++) {
                        final String k = row1Kinds[i];
                        boolean kOn =
                                siteCatId[0].isEmpty() && !allSelected && chosenCats.contains(k);
                        pillRow1.addView(
                                buildCategoryPill(
                                        a,
                                        p,
                                        categoryLabel(k),
                                        kOn,
                                        () -> {
                                            siteCatId[0] = "";
                                            siteCatName[0] = "";
                                            toggleGenericCategory(chosenCats, k);
                                            commitAndNotify.run();
                                            rebuild[0].run();
                                        }),
                                pillLp(a, i == 0));
                    }
                    root.addView(pillRow1, new LinearLayout.LayoutParams(-1, -2));
                    a.gap(root, 8);

                    LinearLayout pillRow2 = a.row();
                    String[] row2Kinds = {CAT_ANIME, CAT_VARIETY};
                    for (int i = 0; i < row2Kinds.length; i++) {
                        final String k = row2Kinds[i];
                        boolean kOn =
                                siteCatId[0].isEmpty() && !allSelected && chosenCats.contains(k);
                        pillRow2.addView(
                                buildCategoryPill(
                                        a,
                                        p,
                                        categoryLabel(k),
                                        kOn,
                                        () -> {
                                            siteCatId[0] = "";
                                            siteCatName[0] = "";
                                            toggleGenericCategory(chosenCats, k);
                                            commitAndNotify.run();
                                            rebuild[0].run();
                                        }),
                                pillLp(a, true));
                    }
                    pillRow2.addView(new View(a), new LinearLayout.LayoutParams(0, 1, 1f));
                    root.addView(pillRow2, new LinearLayout.LayoutParams(-1, -2));

                    if (!MODE_CURATED.equals(mode[0])) {
                        a.gap(root, 12);
                        TextView siteCatHdr = a.text("站点专属分类直选（可选）", 12f, p.textSecondary);
                        siteCatHdr.setTypeface(null, Typeface.BOLD);
                        root.addView(siteCatHdr);
                        a.gap(root, 6);
                        if (loadingSiteCats[0]) {
                            TextView loadingTv = a.text("正在读取站点分类…", 12f, p.textTertiary);
                            root.addView(loadingTv);
                        } else if (loadedSiteCats.isEmpty()) {
                            TextView emptyTv =
                                    a.text("该站点使用首页默认推荐列表，已按上方所选类别智能匹配。", 12f, p.textTertiary);
                            root.addView(emptyTv);
                        } else {
                            LinearLayout row = null;
                            int cols = 3;
                            int limit = Math.min(15, loadedSiteCats.size());
                            for (int i = 0; i < limit; i++) {
                                final Cms.Category sc = loadedSiteCats.get(i);
                                if (sc == null || sc.id == null || sc.name == null) continue;
                                if (row == null || (i % cols) == 0) {
                                    row = a.row();
                                    LinearLayout.LayoutParams rlp =
                                            new LinearLayout.LayoutParams(-1, -2);
                                    rlp.bottomMargin = a.dp(6);
                                    root.addView(row, rlp);
                                }
                                final boolean exactSel = sc.id.equals(siteCatId[0]);
                                row.addView(
                                        buildCategoryPill(
                                                a,
                                                p,
                                                sc.name.trim(),
                                                exactSel,
                                                () -> {
                                                    if (exactSel) {
                                                        siteCatId[0] = "";
                                                        siteCatName[0] = "";
                                                    } else {
                                                        siteCatId[0] = sc.id;
                                                        siteCatName[0] = sc.name.trim();
                                                    }
                                                    commitAndNotify.run();
                                                    rebuild[0].run();
                                                }),
                                        pillLp(a, (i % cols) + 1 < cols));
                            }
                            if (row != null && (limit % cols) != 0) {
                                for (int pad = limit % cols; pad < cols; pad++) {
                                    row.addView(new View(a), pillLp(a, pad + 1 < cols));
                                }
                            }
                        }
                    }
                };

        triggerLoadSiteCategories.run();
        rebuild[0].run();
        MobileBottomSheet.show(a, "首页大海报推荐设置", "可保持默认精选推荐，或指定任意站点与推荐剧集类别", null, null, root, true);
    }

    private static void toggleGenericCategory(Set<String> chosenCats, String target) {
        if (chosenCats.size() >= ALL_CATEGORIES.size()) {
            chosenCats.clear();
            chosenCats.add(target);
            return;
        }
        if (chosenCats.contains(target)) {
            if (chosenCats.size() > 1) {
                chosenCats.remove(target);
            } else {
                chosenCats.addAll(ALL_CATEGORIES);
            }
        } else {
            chosenCats.add(target);
        }
    }

    private static LinearLayout.LayoutParams pillLp(MainActivity a, boolean rightGap) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, a.dp(36), 1f);
        if (rightGap) lp.rightMargin = a.dp(8);
        return lp;
    }

    private static TextView buildCategoryPill(
            MainActivity a, MobileTheme.Palette p, String label, boolean selected, Runnable onTap) {
        TextView tv = a.text(label, 12.5f, selected ? p.accent : p.textPrimary);
        tv.setTypeface(null, selected ? Typeface.BOLD : Typeface.NORMAL);
        tv.setGravity(Gravity.CENTER);
        tv.setSingleLine(true);
        tv.setEllipsize(TextUtils.TruncateAt.END);
        tv.setPadding(a.dp(8), 0, a.dp(8), 0);
        tv.setBackground(MobileTheme.pillBg(a, selected, 999));
        MobileMotion.bindPress(tv, 0.95f);
        tv.setOnClickListener(v -> onTap.run());
        return tv;
    }

    private interface SitePickedCallback {
        void onPicked(Cms.Site site);
    }

    private static void showSitePickerDialog(
            MainActivity a,
            final List<Cms.Site> sites,
            String currentKey,
            final SitePickedCallback cb) {
        String[] labels = new String[sites.size()];
        int selIdx = 0;
        for (int i = 0; i < sites.size(); i++) {
            Cms.Site s = sites.get(i);
            labels[i] = s.name == null || s.name.trim().isEmpty() ? s.key : s.name.trim();
            if (s.key.equals(currentKey)) selIdx = i;
        }
        MobileBottomSheet.showPicker(
                a,
                "选择大海报推荐站点",
                "共 " + sites.size() + " 个可用点播站点",
                labels,
                selIdx,
                idx -> {
                    if (idx >= 0 && idx < sites.size()) {
                        cb.onPicked(sites.get(idx));
                    }
                });
    }
}
