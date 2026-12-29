package com.pilipala.marcomovie;

import android.content.Context;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import java.util.concurrent.CopyOnWriteArrayList;

/**
 * Lightweight, lifecycle-safe Gravity / Tilt Spatial Depth Parallax hub for Android Mobile.
 *
 * <p>Powers two synchronized depth layers:
 * <ul>
 *   <li>Foreground Artistic Titles ({@link MobileArtisticTitleView}): gentle positive gravitational
 *       sway &amp; subtle 3D perspective tilt as the device tilts.
 *   <li>Background Immersive Hero Posters ({@link MobileImmersiveBackdropView} and Detail
 *       {@code PortraitBackdropView}): opposite-direction overscanned depth shift creating an
 *       authentic Apple TV+ / iOS Lock Screen spatial depth illusion.
 * </ul>
 *
 * <p>Automatically calibrates around the user's natural holding posture (upright or lying down),
 * runs zero sensor sampling when no views are attached/visible, and respects Reduced Motion.
 */
final class MobileGravityParallax {
    interface Listener {
        void onGravityTilt(float normX, float normY);
    }

    private static final float TILT_RANGE_MS2 = 3.6f;
    private static final float SMOOTH_ALPHA = 0.11f;
    private static final float DRIFT_RECENTER_ALPHA = 0.0035f;
    private static final float DEADBAND = 0.004f;

    private static final CopyOnWriteArrayList<Listener> LISTENERS = new CopyOnWriteArrayList<>();
    private static SensorManager sensorManager;
    private static Sensor activeSensor;
    private static boolean usingAccelerometerFallback;
    private static boolean registered;

    private static boolean baselineReady;
    private static float baseGx;
    private static float baseGy;
    private static float isoGx;
    private static float isoGy;
    private static float smoothNx;
    private static float smoothNy;
    private static float lastDispatchedNx;
    private static float lastDispatchedNy;

    private static final SensorEventListener SENSOR_LISTENER =
            new SensorEventListener() {
                @Override
                public void onSensorChanged(SensorEvent event) {
                    if (event == null || event.values == null || event.values.length < 2) return;
                    if (LISTENERS.isEmpty()) return;

                    float rawGx = event.values[0];
                    float rawGy = event.values[1];
                    if (usingAccelerometerFallback) {
                        if (!baselineReady) {
                            isoGx = rawGx;
                            isoGy = rawGy;
                        } else {
                            isoGx = isoGx * 0.80f + rawGx * 0.20f;
                            isoGy = isoGy * 0.80f + rawGy * 0.20f;
                        }
                        rawGx = isoGx;
                        rawGy = isoGy;
                    }

                    if (!baselineReady) {
                        baseGx = rawGx;
                        baseGy = rawGy;
                        baselineReady = true;
                        return;
                    }

                    // Ultra-gentle drift recentering so holding angle changes smoothly stay
                    // centered
                    baseGx += (rawGx - baseGx) * DRIFT_RECENTER_ALPHA;
                    baseGy += (rawGy - baseGy) * DRIFT_RECENTER_ALPHA;

                    // Tilt right -> rawGx negative -> positive nx (sway right)
                    float targetNx = clampUnit(-(rawGx - baseGx) / TILT_RANGE_MS2);
                    float targetNy = clampUnit((rawGy - baseGy) / TILT_RANGE_MS2);

                    smoothNx = smoothStepToward(smoothNx, targetNx, SMOOTH_ALPHA, 0f);
                    smoothNy = smoothStepToward(smoothNy, targetNy, SMOOTH_ALPHA, 0f);

                    if (Math.abs(smoothNx - lastDispatchedNx) < DEADBAND
                            && Math.abs(smoothNy - lastDispatchedNy) < DEADBAND) {
                        return;
                    }
                    lastDispatchedNx = smoothNx;
                    lastDispatchedNy = smoothNy;
                    for (Listener l : LISTENERS) {
                        try {
                            l.onGravityTilt(smoothNx, smoothNy);
                        } catch (Throwable ignored) {
                        }
                    }
                }

                @Override
                public void onAccuracyChanged(Sensor sensor, int accuracy) {}
            };

    private MobileGravityParallax() {}

    static float clampUnit(float v) {
        if (Float.isNaN(v) || Float.isInfinite(v)) return 0f;
        return Math.max(-1f, Math.min(1f, v));
    }

    static float smoothStepToward(float current, float target, float alpha, float deadband) {
        float clampedTarget = clampUnit(target);
        float next = current + (clampedTarget - current) * Math.max(0.01f, Math.min(1f, alpha));
        if (deadband > 0f && Math.abs(next - current) < deadband) {
            return current;
        }
        return clampUnit(next);
    }

    /**
     * Pure-JVM depth-layer shift helper: foreground uses positive {@code maxShift} and background
     * uses negative {@code maxShift} so tilting creates crisp opposite-plane 3D spatial depth.
     */
    static void computeParallaxShift(
            float normX, float normY, float maxShiftX, float maxShiftY, float[] outXY) {
        if (outXY == null || outXY.length < 2) return;
        outXY[0] = clampUnit(normX) * maxShiftX;
        outXY[1] = clampUnit(normY) * maxShiftY;
    }

    static synchronized void register(Context ctx, Listener listener) {
        if (ctx == null || listener == null) return;
        if (!LISTENERS.contains(listener)) {
            LISTENERS.add(listener);
        }
        if (registered) {
            listener.onGravityTilt(lastDispatchedNx, lastDispatchedNy);
            return;
        }
        try {
            Context app = ctx.getApplicationContext();
            if (app == null) app = ctx;
            SensorManager sm = (SensorManager) app.getSystemService(Context.SENSOR_SERVICE);
            if (sm == null) return;
            Sensor s = sm.getDefaultSensor(Sensor.TYPE_GRAVITY);
            boolean accelFallback = false;
            if (s == null) {
                s = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);
                accelFallback = true;
            }
            if (s == null) return;
            sensorManager = sm;
            activeSensor = s;
            usingAccelerometerFallback = accelFallback;
            baselineReady = false;
            smoothNx = 0f;
            smoothNy = 0f;
            lastDispatchedNx = 0f;
            lastDispatchedNy = 0f;
            registered = sm.registerListener(SENSOR_LISTENER, s, SensorManager.SENSOR_DELAY_GAME);
        } catch (Throwable ignored) {
            registered = false;
        }
    }

    static synchronized void unregister(Listener listener) {
        if (listener == null) return;
        LISTENERS.remove(listener);
        if (LISTENERS.isEmpty() && registered && sensorManager != null) {
            try {
                sensorManager.unregisterListener(SENSOR_LISTENER);
            } catch (Throwable ignored) {
            }
            registered = false;
            baselineReady = false;
            smoothNx = 0f;
            smoothNy = 0f;
            lastDispatchedNx = 0f;
            lastDispatchedNy = 0f;
        }
    }
}
