package com.pilipala.marcomovie;

import android.content.Context;

import com.pilipala.emby.EmbyAccounts;
import com.pilipala.emby.EmbyLibrary;

import org.json.JSONArray;
import org.json.JSONObject;

import java.net.URI;
import java.net.URLEncoder;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.Callable;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Descriptive media for one source episode. Never starts a playback session. */
final class TvEpisodeMetadata {
    final String title, overview, stillUrl, clipUrl;
    final List<String> frameUrls;
    final int frameIntervalMs;
    private static final TvEpisodeMetadata EMPTY =
            new TvEpisodeMetadata("", "", "", "", Collections.<String>emptyList(), 0);
    private static final Pattern SPECIAL_ID =
            Pattern.compile(
                    "(?i)(?<![a-z0-9])S0+E0*([1-9][0-9]{0,3})(?![0-9a-z]|[-~至]\\s*(?:E)?[0-9])");
    private static final Pattern EPISODE_MARKER =
            Pattern.compile(
                    "(?i)(?:S[0-9]+E[0-9]+|(?:^|[^a-z0-9])EP?\\s*0*[1-9][0-9]*|第\\s*[一二两三四五六七八九十百零〇0-9]+\\s*[集话話]|^\\s*0*[1-9][0-9]{0,2}\\s*$)");
    private static final Pattern COMBINED =
            Pattern.compile("(?i)(?:E|第)\\s*[0-9]+\\s*(?:[-~～至/、+]\\s*(?:E|第)?|E)\\s*[0-9]+");
    private static final Pattern EMBY_ITEM = Pattern.compile("/Videos/([A-Za-z0-9_-]+)/stream$");
    private static final Pattern YEAR = Pattern.compile("(?:19|20)[0-9]{2}");
    private static final Map<String, Timed> CACHE =
            Collections.synchronizedMap(
                    new LinkedHashMap<String, Timed>(48, 0.75f, true) {
                        @Override
                        protected boolean removeEldestEntry(Map.Entry<String, Timed> eldest) {
                            return size() > 48;
                        }
                    });
    private static final SingleFlight<JSONObject> REQUESTS = new SingleFlight<>();

    private static final class Timed {
        final JSONObject value;
        final long expires;

        Timed(JSONObject value, long lifetime) {
            this.value = value;
            expires = (System.nanoTime() / 1_000_000L) + lifetime;
        }
    }

    private TvEpisodeMetadata(
            String title,
            String overview,
            String stillUrl,
            String clipUrl,
            List<String> frames,
            int intervalMs) {
        this.title = title;
        this.overview = overview;
        this.stillUrl = stillUrl;
        this.clipUrl = clipUrl;
        frameUrls = Collections.unmodifiableList(frames);
        frameIntervalMs = intervalMs;
    }

    private static String text(JSONObject item, String field) {
        if (item == null || !(item.opt(field) instanceof String)) return "";
        String value = item.optString(field).trim();
        return "null".equalsIgnoreCase(value) ? "" : value;
    }

    private static String url(String raw) {
        if (raw == null || raw.isEmpty()) return "";
        try {
            URI uri = URI.create(raw);
            if (uri.getHost() != null
                    && uri.getUserInfo() == null
                    && ("https".equalsIgnoreCase(uri.getScheme())
                            || "http".equalsIgnoreCase(uri.getScheme()))) return raw;
        } catch (IllegalArgumentException ignored) {
        }
        return "";
    }

    private static String synopsis(String raw) {
        String cleaned =
                raw.replaceAll("<[^>]{1,512}>", " ")
                        .replace("&nbsp;", " ")
                        .replace("&amp;", "&")
                        .replaceAll("\\s+", " ")
                        .trim();
        return cleaned.length() > 1600 ? cleaned.substring(0, 1600) : cleaned;
    }

    static TvEpisodeMetadata fromSource(Cms.Episode ep) {
        if (ep == null || ep.details == null) return EMPTY;
        JSONObject obj = ep.details;
        String still = url(text(obj, "still_url"));
        if (still.isEmpty()) still = url(text(obj, "thumb"));
        List<String> frames = new ArrayList<>();
        JSONArray sequence = obj.optJSONArray("preview_frames");
        if (sequence != null) {
            for (int i = 0; i < Math.min(12, sequence.length()); i++) {
                String next = url(sequence.optString(i, ""));
                if (next.isEmpty()) {
                    frames.clear();
                    break;
                }
                frames.add(next);
            }
            if (still.isEmpty() && !frames.isEmpty()) still = frames.get(0);
            if (frames.size() < 2) frames.clear();
        }
        // A source occasionally repeats its main-stream URL in the preview slot.
        String clip = url(text(obj, "preview_clip_url"));
        if (clip.equals(ep.url)) clip = "";
        return new TvEpisodeMetadata(
                text(obj, "title"),
                synopsis(text(obj, "overview")),
                still,
                clip,
                frames,
                obj.optInt("frame_interval_ms", 0));
    }

    private TvEpisodeMetadata fill(String extraTitle, String extraOverview, String extraStill) {
        return new TvEpisodeMetadata(
                title.isEmpty() ? extraTitle : title,
                overview.isEmpty() ? synopsis(extraOverview) : overview,
                stillUrl.isEmpty() ? url(extraStill) : stillUrl,
                clipUrl,
                frameUrls,
                frameIntervalMs);
    }

    /** Season -1 is unresolved. It can only be inferred from a confirmed single-season work. */
    static int[] episodeNumbers(Cms.Episode ep, TvSeriesScraper.ScrapedEpisode scraped) {
        if (ep == null) return null;
        JSONObject obj = ep.details;
        int season = obj == null ? -1 : obj.optInt("season_number", -1);
        int number = obj == null ? -1 : obj.optInt("episode_number", -1);
        if (season < -1 || season > 999 || number > 9999 || number == 0) return null;
        String name = ep.name == null ? "" : ep.name.trim();
        if (COMBINED.matcher(name).find()) return null;
        if (scraped != null
                && (scraped.endEpisodeNumber > scraped.episodeNumber
                        || scraped.isVarietyPeriod
                        || !scraped.variantTag.isEmpty()
                        || !scraped.partTag.isEmpty())) return null;
        if (number > 0 && season >= 0) return new int[] {season, number};
        Matcher special = SPECIAL_ID.matcher(name);
        if (special.find()) return new int[] {0, Integer.parseInt(special.group(1))};
        if (scraped == null || scraped.isSpecial || TvSeriesScraper.isSpecialEpisode(name))
            return null;
        if (number < 1) {
            if (scraped.episodeNumber <= 0
                    || (!scraped.manualOverride && !EPISODE_MARKER.matcher(name).find()))
                return null;
            number = scraped.episodeNumber;
        }
        return new int[] {season >= 0 ? season : scraped.season, number};
    }

    /** Call on a bounded worker for a visible episode. */
    static TvEpisodeMetadata resolve(
            Context ctx,
            Cms.Site site,
            Cms.Video video,
            Cms.Episode ep,
            TvSeriesScraper.ScrapedEpisode scraped) {
        TvEpisodeMetadata source = fromSource(ep);
        if (ctx == null
                || site == null
                || video == null
                || ep == null
                || (!source.stillUrl.isEmpty() && !source.overview.isEmpty())
                || Thread.currentThread().isInterrupted()) return source;
        try {
            if (site.api != null && site.api.startsWith(EmbyLibrary.PREFIX)) {
                return emby(ctx, site, ep, source);
            }
            if (!(ctx instanceof MainActivity)
                    || ((MainActivity) ctx).privateMode
                    || ((MainActivity) ctx).switchingPrivacy
                    || site.api == null
                    || site.api.startsWith("alist:")
                    || site.api.startsWith("file:")
                    || site.api.startsWith("local:")
                    || "mydrive".equals(site.key)
                    || !TvTmdbArtworkClient.hasValidApiKey(ctx)) return source;
            int[] identity = episodeNumbers(ep, scraped);
            if (identity == null) return source;
            String artworkId = video.tmdbSeriesId == null ? "" : video.tmdbSeriesId;
            if (artworkId.isEmpty()) {
                String title = video.title == null ? "" : video.title.trim();
                if (TvSeriesScraper.extractSeasonNumber(title) > 0)
                    title = TvTmdbArtworkClient.stripSeasonQualifier(title);
                if (title.isEmpty()) return source;
                String search = "/search/tv?query=" + URLEncoder.encode(title, "UTF-8");
                Matcher year = YEAR.matcher(video.year == null ? "" : video.year);
                if (year.find()) search += "&first_air_date_year=" + year.group();
                JSONObject result = tmdb(ctx, search);
                artworkId = exactSeries(result, title, video.year);
            }
            if (!artworkId.matches("[1-9][0-9]{0,9}")) return source;
            if (identity[0] < 0) {
                JSONObject series = tmdb(ctx, "/tv/" + artworkId);
                if (series == null || series.optInt("number_of_seasons", -1) != 1) return source;
                identity[0] = 1;
            }
            JSONObject season = tmdb(ctx, "/tv/" + artworkId + "/season/" + identity[0]);
            return fromSeason(
                    source,
                    season,
                    artworkId,
                    identity[0],
                    identity[1],
                    TvTmdbArtworkClient.getImageBaseUrl(ctx));
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
        } catch (Exception ignored) {
            // A missing or temporarily unreachable metadata provider cannot block selection.
        }
        return source;
    }

    private static TvEpisodeMetadata emby(
            Context ctx, Cms.Site site, Cms.Episode ep, TvEpisodeMetadata source) throws Exception {
        String playback = ep.url == null ? "" : ep.url;
        Matcher item = EMBY_ITEM.matcher(URI.create(playback).getPath());
        if (!item.find()) return source;
        EmbyLibrary library = EmbyAccounts.open(ctx, site.api);
        if (library.headersFor(playback).isEmpty()) return source;
        String id = item.group(1);
        JSONObject detail =
                cached("emby/" + library.accountId() + "/" + id, () -> library.detail(id));
        return fromEmbyDetail(source, id, detail);
    }

    static TvEpisodeMetadata fromEmbyDetail(
            TvEpisodeMetadata source, String id, JSONObject detail) {
        JSONArray list = detail == null ? null : detail.optJSONArray("list");
        JSONObject row = list == null ? null : list.optJSONObject(0);
        if (row == null || !id.equals(row.optString("vod_id"))) return source;
        String still = text(row, "vod_pic");
        // The common Emby library also emits a URL for items without a Primary image.
        if (still.contains("tag=#") || still.endsWith("tag=")) still = "";
        return source.fill(text(row, "vod_name"), text(row, "vod_content"), still);
    }

    private static String norm(String title) {
        return title.toLowerCase(Locale.ROOT).replaceAll("[\\s·:：_-]+", "");
    }

    static String exactSeries(JSONObject json, String title, String year) {
        JSONArray rows = json == null ? null : json.optJSONArray("results");
        if (rows == null || json.optInt("total_pages", 1) > 1) return "";
        String query = norm(title), found = "";
        Matcher y = YEAR.matcher(year == null ? "" : year);
        String requiredYear = y.find() ? y.group() : "";
        for (int i = 0; i < rows.length(); i++) {
            JSONObject row = rows.optJSONObject(i);
            if (row == null
                    || (!query.equals(norm(text(row, "name")))
                            && !query.equals(norm(text(row, "original_name"))))) continue;
            if (!requiredYear.isEmpty()
                    && !text(row, "first_air_date").startsWith(requiredYear + "-")) continue;
            String id = row.optString("id");
            if (!id.matches("[1-9][0-9]{0,9}")) continue;
            if (!found.isEmpty() && !id.equals(found)) return "";
            found = id;
        }
        return found;
    }

    static TvEpisodeMetadata fromSeason(
            TvEpisodeMetadata source,
            JSONObject season,
            String seriesId,
            int seasonNumber,
            int episodeNumber,
            String imageBase) {
        if (season == null || season.optInt("season_number", -1) != seasonNumber) return source;
        JSONArray eps = season.optJSONArray("episodes");
        if (eps == null) return source;
        JSONObject match = null;
        for (int i = 0; i < eps.length(); i++) {
            JSONObject row = eps.optJSONObject(i);
            if (row == null
                    || row.optInt("episode_number", -1) != episodeNumber
                    || row.optInt("season_number", -1) != seasonNumber) continue;
            if (row.has("show_id") && !seriesId.equals(row.optString("show_id"))) continue;
            if (match != null) return source;
            match = row;
        }
        if (match == null) return source;
        String path = text(match, "still_path");
        String still =
                path.matches("/[A-Za-z0-9_-]+\\.(?i:jpe?g|png|webp)")
                        ? imageBase + "/t/p/w300" + path
                        : "";
        return source.fill(text(match, "name"), text(match, "overview"), still);
    }

    private static JSONObject tmdb(Context ctx, String path) throws Exception {
        return cached(
                "tmdb/" + TvTmdbArtworkClient.getApiBaseUrl(ctx) + path,
                () -> compact(TvTmdbArtworkClient.requestEpisodeMetadata(ctx, path)));
    }

    /**
     * Discard credits, translations and cast portraits before retaining a season in a 32-bit TV.
     */
    static JSONObject compact(JSONObject json) throws Exception {
        if (json == null) return null;
        String listName = json.has("episodes") ? "episodes" : "results";
        JSONArray rows = json.optJSONArray(listName);
        JSONObject compact =
                new JSONObject(
                        json, new String[] {"number_of_seasons", "season_number", "total_pages"});
        if (rows == null) return compact;
        JSONArray items = new JSONArray();
        for (int i = 0; i < rows.length(); i++) {
            JSONObject row = rows.optJSONObject(i);
            if (row == null) continue;
            JSONObject keep =
                    new JSONObject(
                            row,
                            new String[] {
                                "id",
                                "show_id",
                                "season_number",
                                "episode_number",
                                "name",
                                "original_name",
                                "first_air_date",
                                "still_path"
                            });
            String plot = text(row, "overview");
            if (!plot.isEmpty()) keep.put("overview", synopsis(plot));
            items.put(keep);
        }
        return compact.put(listName, items);
    }

    private static JSONObject cached(String key, Callable<JSONObject> fetch) throws Exception {
        Timed hit = CACHE.get(key);
        if (hit != null && hit.expires > (System.nanoTime() / 1_000_000L)) return hit.value;
        return REQUESTS.get(
                key,
                () -> {
                    Timed again = CACHE.get(key);
                    if (again != null && again.expires > (System.nanoTime() / 1_000_000L))
                        return again.value;
                    JSONObject value = fetch.call();
                    if (!Thread.currentThread().isInterrupted())
                        CACHE.put(key, new Timed(value, value == null ? 30_000L : 1_800_000L));
                    return value;
                });
    }
}
