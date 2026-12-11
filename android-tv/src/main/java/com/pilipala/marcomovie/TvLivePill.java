package com.pilipala.marcomovie;

import android.text.TextUtils;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

final class TvLivePill extends LinearLayout {
    private final MainActivity a;
    final TextView label;
    final TvLiveGlyphs glyph;
    private int idle = TvLiveStyle.ROW_SELECTED;

    TvLivePill(MainActivity a, String text, TvLiveGlyphs.Icon icon, String tag, Runnable action) {
        super(a);
        this.a = a;
        setOrientation(HORIZONTAL);
        setGravity(Gravity.CENTER);
        setTag(tag);
        setId(View.generateViewId());
        setClickable(true);
        setFocusable(true);
        setFocusableInTouchMode(true);
        setDescendantFocusability(FOCUS_BLOCK_DESCENDANTS);
        setPadding(a.dp(7), 0, a.dp(7), 0);
        FocusMotion.prepare(a, this);
        if (icon == null) glyph = null;
        else {
            glyph = new TvLiveGlyphs(a, icon, TvLiveStyle.TEXT);
            addView(glyph, new LayoutParams(a.dp(16), a.dp(16)));
        }
        label = a.text(text, TvLiveStyle.T_CAP, TvLiveStyle.TEXT);
        label.setGravity(Gravity.CENTER);
        label.setSingleLine(true);
        label.setEllipsize(TextUtils.TruncateAt.END);
        LayoutParams lp = new LayoutParams(-2, -2);
        if (icon != null && !text.isEmpty()) lp.leftMargin = a.dp(4);
        addView(label, lp);
        if (text.isEmpty()) label.setVisibility(GONE);
        setOnClickListener(v -> action.run());
        setOnFocusChangeListener((view, focused) -> paintPill(focused));
        paintPill(false);
    }

    void setIdle(int color) {
        idle = color;
        paintPill(isFocused());
    }

    void setAvailable(boolean available) {
        setFocusable(available);
        setClickable(available);
        setAlpha(available ? 1f : .55f);
    }

    void setIcon(TvLiveGlyphs.Icon icon) {
        if (glyph != null) glyph.setIcon(icon);
    }

    private void paintPill(boolean focused) {
        TvLiveStyle.styleControl(a, this, focused, idle);
        int color = focused || idle == TvLiveStyle.FOCUS ? TvLiveStyle.FOCUS_TEXT : TvLiveStyle.TEXT;
        label.setTextColor(color);
        if (glyph != null) glyph.setTone(color);
    }
}
