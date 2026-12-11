package com.pilipala.marcomovie;

import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import java.util.Set;

public final class ChannelVmChecks {
    public static void main(String[] args) {
        LiveCatalog.Channel first = channel("新闻台", "news", 3);
        LiveCatalog.Channel second = channel("新闻台", "news-hd", 1);
        first.logo = " http://127.0.0.1/logo.png ";
        first.options.put("catchup", "default");
        second.options.put("epg-next", "天气");

        long base = 1_800_000_000_000L;
        LiveEpgService.Guide guide = new LiveEpgService.Guide();
        guide.addProgram("news", new LiveEpgService.Program("新闻联播", "", base, base + 4000));
        guide.addProgram("news", new LiveEpgService.Program("节目一", "", base + 4000, base + 6000));
        guide.addProgram("news", new LiveEpgService.Program("节目二", "", base + 6000, base + 8000));
        guide.addProgram("news", new LiveEpgService.Program("节目三", "", base + 8000, base + 10000));
        guide.addProgram("news", new LiveEpgService.Program("节目四", "", base + 10000, base + 12000));

        Set<String> favorites = Collections.singleton(LiveSession.channelFavoriteKey(first));
        List<ChannelVm> rows = ChannelVm.build(
                Arrays.asList(first, second), Arrays.asList(second, first), favorites, guide, base + 1000);
        ChannelVm row = rows.get(0);
        check(rows.size() == 2 && row.channel == first, "snapshot preserves the group's display order and identity");
        check(row.number == 2 && row.numberLabel.equals("002") && rows.get(1).number == 1,
                "row numbers follow playback order rather than the display group");
        check(!row.channelOrderKey.equals(rows.get(1).channelOrderKey),
                "same-name channels retain disambiguated order keys");
        check(row.name.equals("新闻台") && row.logo.equals("http://127.0.0.1/logo.png"),
                "channel name and normalized logo are copied into the snapshot");
        check(row.favorite && row.catchup && row.lineCount == 3 && row.lineTag.equals("3 线"),
                "the row builds favorite, catchup and multi-line labels");
        check(rows.get(1).lineTag.isEmpty() && !rows.get(1).catchup,
                "a single-line channel with no catchup suppresses both tags");
        check(row.nowTitle.equals("新闻联播") && !row.nowRange.isEmpty() && row.rowProgram.contains(row.nowRange),
                "the current XMLTV programme supplies title and range");
        check(row.hasProgress && row.progress == 250 && row.upcoming.size() == 3
                        && row.upcoming.get(2).startsWith("节目三"),
                "progress uses a 1000-point scale and upcoming entries are capped at three");
        ChannelVm inline = ChannelVm.of(second, "other", 0, Collections.emptySet(), null, base);
        check(!inline.hasProgress && inline.numberLabel.isEmpty() && !inline.favorite
                        && inline.rowProgram.equals("即将 天气") && inline.upcoming.get(0).equals("天气"),
                "an unnumbered channel falls back to inline upcoming metadata without fake progress");
        second.options.put("epg", " 当前节目 ");
        ChannelVm inlineNow = ChannelVm.of(second, "other", 1050, Collections.emptySet(), null, base);
        check(inlineNow.rowProgram.equals("当前节目") && inlineNow.numberLabel.equals("1050"),
                "inline current metadata takes precedence and four-digit numbers are kept");
        ChannelVm future = ChannelVm.of(first, "news", 12, favorites, guide, base - 1);
        check(future.numberLabel.equals("012") && future.rowProgram.startsWith("即将 ") && !future.hasProgress,
                "future XMLTV programmes retain the upcoming prefix");
        check(ChannelVm.computeProgress(base, base + 100, base - 1) == 0
                        && ChannelVm.computeProgress(base, base + 100, base + 100) == 1000
                        && ChannelVm.computeProgress(base, base + 100, base + 500) == 1000
                        && ChannelVm.computeProgress(base, base, base + 100) == 0,
                "progress clamps both ends and handles invalid durations");
        System.out.println("PASS 12 ChannelVm snapshot checks");
    }

    private static LiveCatalog.Channel channel(String name, String id, int lines) {
        LiveCatalog.Channel channel = new LiveCatalog.Channel();
        channel.name = name;
        channel.id = id;
        for (int i = 0; i < lines; i++) channel.streams.add(new LiveCatalog.Stream());
        return channel;
    }

    private static void check(boolean ok, String message) {
        if (!ok) throw new AssertionError(message);
    }
}
