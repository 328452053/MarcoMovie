// Copyright (C) 2026 Pilipala
// SPDX-License-Identifier: GPL-3.0-only
package com.github.catvod;

import android.app.Activity;
import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.widget.Toast;
import com.pilipala.marcomovie.CspEngine;
import com.pilipala.marcomovie.GoServiceManager;
import java.lang.ref.WeakReference;

/**
 * Android API 23+ compatible CatVod Runtime host bridge for modern CatVod / Wex / GoProxy spiders
 * (avoids Java 8 {@code java.util.function.*} interfaces absent on Android 6.0).
 */
public final class Runtime {
    private static volatile WeakReference<Context> contextRef;

    private Runtime() {}

    public static void set(Context context) {
        contextRef = context == null ? null : new WeakReference<>(context);
    }

    public static Context context() {
        WeakReference<Context> ref = contextRef;
        Context ctx = ref != null ? ref.get() : null;
        if (ctx != null) return ctx;
        Context fallback = CspEngine.lastKnownContext();
        if (fallback != null) return fallback;
        Activity act = activity();
        return act != null ? act.getApplicationContext() : null;
    }

    public static Activity activity() {
        return CspEngine.activeForegroundActivity();
    }

    public static void toast(final String text) {
        if (text == null || text.trim().isEmpty()) return;
        final Context ctx = context();
        if (GoServiceManager.shouldSuppressPluginToast(ctx, text)) {
            return;
        }
        if (ctx == null) return;
        new Handler(Looper.getMainLooper())
                .post(
                        new Runnable() {
                            @Override
                            public void run() {
                                try {
                                    Toast.makeText(ctx, text, Toast.LENGTH_SHORT).show();
                                } catch (Throwable ignored) {
                                }
                            }
                        });
    }
}
