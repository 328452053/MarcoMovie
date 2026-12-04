package com.pilipala.marcomovie;

import android.view.Gravity;
import android.widget.FrameLayout;
import android.widget.ImageView;

/** The same mark as the system starting window, animated only while startup data is loading. */
final class StartupIntro extends FrameLayout {
    private final MainActivity host;
    final ImageView artwork;

    static void show(MainActivity host) {
        if (host.layoutReady || host.startupIntro != null) return;
        StartupIntro intro = new StartupIntro(host);
        host.startupIntro = intro;
        host.root.addView(intro, new FrameLayout.LayoutParams(-1, -1));
    }

    private StartupIntro(MainActivity host) {
        super(host);
        this.host = host;
        setTag("startup-intro");
        setBackgroundColor(getResources().getColor(R.color.window_background));
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
        setFocusable(false);
        setClickable(false);
        artwork = new ImageView(host);
        artwork.setScaleType(ImageView.ScaleType.FIT_CENTER);
        artwork.setImageResource(R.drawable.mm_tv_foreground);
        int size = getResources().getDimensionPixelSize(R.dimen.tv_start_mark_size);
        addView(artwork, new FrameLayout.LayoutParams(size, size, Gravity.CENTER));
    }

    @Override protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        if (host.layoutIntro && !host.reduced && host.prefs.getBoolean(Prefs.STARTUP_ANIMATION, true)) {
            // Artwork is opaque on the first frame. Only transform the small image layer.
            artwork.setScaleX(.96f);
            artwork.setScaleY(.96f);
            artwork.animate().scaleX(1f).scaleY(1f).setDuration(300).start();
        }
    }

    void stopMotion() {
        artwork.animate().cancel();
        artwork.setScaleX(1f);
        artwork.setScaleY(1f);
    }

    void cancel() {
        stopMotion();
        if (getParent() instanceof FrameLayout) ((FrameLayout) getParent()).removeView(this);
        if (host.startupIntro == this) host.startupIntro = null;
    }

    @Override protected void onDetachedFromWindow() {
        stopMotion();
        if (host.startupIntro == this) host.startupIntro = null;
        super.onDetachedFromWindow();
    }
}
