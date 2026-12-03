package com.pilipala.marcomovie;

import android.view.View;
import android.view.ViewGroup;
import android.widget.LinearLayout;
import android.widget.ScrollView;

/** Scrollable per-episode card grid with a bounded height in the TV selection dialog. */
final class TvEpisodePickerView extends LinearLayout {
    static final class Grid extends LinearLayout {
        Grid(MainActivity host) {
            super(host);
            setOrientation(VERTICAL);
        }
    }
    final Grid grid;
    private final MainActivity host;

    TvEpisodePickerView(MainActivity host) {
        super(host);
        this.host = host;
        setOrientation(VERTICAL);
        TvScrollView scroller = new TvScrollView(host);
        scroller.setVerticalScrollBarEnabled(false);
        grid = new Grid(host);
        scroller.addView(grid, new ScrollView.LayoutParams(-1, -2));
        addView(scroller, new LayoutParams(-1, 0, 1f));
    }

    @Override
    protected void onMeasure(int widthSpec, int heightSpec) {
        int wanted = Math.max(host.dp(140), host.windowHeight() - host.dp(180));
        int height = resolveSize(wanted, heightSpec);
        super.onMeasure(widthSpec, MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY));
    }

    View firstEpisodeButton(ViewGroup parent) {
        for (int i = 0; i < parent.getChildCount(); i++) {
            View item = parent.getChildAt(i);
            Object tag = item.getTag();
            if (item instanceof TvEpisodeFocusCard
                    && tag instanceof String
                    && ((String) tag).startsWith("episode:")) {
                return item;
            }
            if (item instanceof ViewGroup) {
                View found = firstEpisodeButton((ViewGroup) item);
                if (found != null) return found;
            }
        }
        return null;
    }
}
