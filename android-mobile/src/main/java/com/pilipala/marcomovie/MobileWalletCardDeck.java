package com.pilipala.marcomovie;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Outline;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.SystemClock;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.ScaleGestureDetector;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Standalone Full-Screen Interactive 3D Spring Wallet Hub ({@code 源与资源卡包}) aligned 1:1 with
 * HarmonyOS {@code SourceWallet.ets} + {@code Servers.ets} + {@code WalletPassCard3D.ets} and iOS
 * Wallet / Resource Center:
 *
 * <ul>
 *   <li><b>Dedicated Single Entry</b>: Accessed via a dedicated sculpted gateway entry ({@link
 *       #buildSettingsHubEntryCard}) rather than cluttering Settings pages inline, opening a
 *       full-screen Apple-Wallet-style 3D Card-Pack stage ({@link #show}).
 *   <li><b>All Resources as Physical 3D Pass Cards</b>: Displays every configured subscription,
 *       multi-depot &amp; individual source ({@code 订阅源}), live IPTV source ({@code 直播源}), all 11
 *       Cloud Drives ({@code 网盘}), and personal media libraries + all 6 NAS/Server protocols
 *       ({@code 资源库}: Emby / Jellyfin / Plex / WebDAV / SMB / AList) as aspect-locked {@code
 *       352:200} anodized 3D pass cards.
 *   <li><b>Two-Finger Pinch-to-Adjust Spacing</b>: Continuous {@code spread ∈ [0.0, 1.0]} driven by
 *       two-finger pinch gestures ({@link ScaleGestureDetector} + focal-point scroll anchoring),
 *       persisted in {@link Prefs#WALLET_SPREAD_PERMILLE} with a live floating {@code 紧凑 / 层叠 / 舒展
 *       · XX%} HUD pill.
 *   <li><b>120fps Interactive Spring Physics</b>: Under-damped {@link ElasticSpring} driving
 *       scroll-velocity &amp; overscroll rubber-band accordion stretch, pocket-fan entrance
 *       cascade, sliding Liquid-Glass tab selection lens, and in-place 3D Hero Card lift flight
 *       with interactive pull-down z-ordered pocket-tuck dismissal.
 * </ul>
 */
final class MobileWalletCardDeck {
    static final int TAB_SUBSCRIPTIONS = 0;
    static final int TAB_LIVE = 1;
    static final int TAB_NETDISK = 2;
    static final int TAB_MEDIA_LIBRARY = 3;
    static final int TAB_COUNT = 4;

    static final int SPREAD_COMPACT = 0;
    static final int SPREAD_LAYERED = 1;
    static final int SPREAD_EXPANDED = 2;

    static final String STATUS_GOLD = "gold";
    static final String STATUS_GREEN = "green";
    static final String STATUS_NEUTRAL = "neutral";

    static final int CARD_FINISH_POSTER = 0;
    static final int CARD_FINISH_BRAND = 1;

    private static final int MAX_ART_CACHE_SIZE = 96;
    private static final LinkedHashMap<String, Bitmap> WALLET_ART_CACHE =
            new LinkedHashMap<String, Bitmap>(MAX_ART_CACHE_SIZE + 4, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(Map.Entry<String, Bitmap> eldest) {
                    return size() > MAX_ART_CACHE_SIZE;
                }
            };

    private static final String[] WALLET_TAB_NAMES = {"订阅源", "直播源", "网盘", "资源库"};
    private static volatile int activeWalletTab = TAB_SUBSCRIPTIONS;
    private static WalletHubController activeOverlayController;
    private static WalletHubController activeStandaloneController;

    private MobileWalletCardDeck() {}

    // =========================================================================
    // 1. Pure-JVM Wallet Card Art Spec, Palettes, Pinch & Elastic Spring Math
    // =========================================================================

    static final class WalletCardArtSpec {
        final int paletteId;
        final int motifKind; // 0..11 distinct procedural geometric 3D motifs
        final int bgStart;
        final int bgMid;
        final int bgEnd;
        final int ink;
        final int subInk;
        final int accentA;
        final int accentB;
        final int chipTint;
        final boolean lightInk;
        final String serialCode;
        final String monogram;

        WalletCardArtSpec(
                int paletteId,
                int motifKind,
                int bgStart,
                int bgMid,
                int bgEnd,
                int ink,
                int subInk,
                int accentA,
                int accentB,
                int chipTint,
                boolean lightInk,
                String serialCode,
                String monogram) {
            this.paletteId = paletteId;
            this.motifKind = ((motifKind % 12) + 12) % 12;
            this.bgStart = bgStart;
            this.bgMid = bgMid;
            this.bgEnd = bgEnd;
            this.ink = ink;
            this.subInk = subInk;
            this.accentA = accentA;
            this.accentB = accentB;
            this.chipTint = chipTint;
            this.lightInk = lightInk;
            this.serialCode = serialCode == null ? "PASS · 0001" : serialCode;
            this.monogram = (monogram == null || monogram.isEmpty()) ? "MM" : monogram;
        }
    }

    private static final class PalettePreset {
        final int bgStart;
        final int bgMid;
        final int bgEnd;
        final int ink;
        final int subInk;
        final int accentA;
        final int accentB;
        final int chipTint;
        final boolean lightInk;

        PalettePreset(
                int bgStart,
                int bgMid,
                int bgEnd,
                int ink,
                int subInk,
                int accentA,
                int accentB,
                int chipTint,
                boolean lightInk) {
            this.bgStart = bgStart;
            this.bgMid = bgMid;
            this.bgEnd = bgEnd;
            this.ink = ink;
            this.subInk = subInk;
            this.accentA = accentA;
            this.accentB = accentB;
            this.chipTint = chipTint;
            this.lightInk = lightInk;
        }
    }

    // 16 Anodized Metallic & Jewel 3-Stop Palettes for Subscriptions, Sites & Live Sources
    static final PalettePreset[] SUBSCRIPTION_PALETTES = {
        new PalettePreset(
                0xFFFF6438,
                0xFFE03E14,
                0xFF8A1C05,
                0xFFFFF8F5,
                0xECFFE4DC,
                0xFFFFD2B8,
                0xFFFF9F7A,
                0xFFFDE68A,
                true),
        new PalettePreset(
                0xFF3344E8,
                0xFF1F299C,
                0xFF0F1458,
                0xFFF8FAFC,
                0xFFDCE7FF,
                0xFF38BDF8,
                0xFFA5B4FC,
                0xFFBAE6FD,
                true),
        new PalettePreset(
                0xFF0C7A58,
                0xFF06523B,
                0xFF032B1E,
                0xFFECFDF5,
                0xFFD1FAE5,
                0xFF34D399,
                0xFFFCD34D,
                0xFFFDE68A,
                true),
        new PalettePreset(
                0xFF2A282D,
                0xFF18171C,
                0xFF0B0A0E,
                0xFFFAF7F2,
                0xFFD6D3D1,
                0xFFFACC15,
                0xFFD97706,
                0xFFFDE047,
                true),
        new PalettePreset(
                0xFF9B1248,
                0xFF680A30,
                0xFF380418,
                0xFFFFF1F2,
                0xFFFFE4E6,
                0xFFFB7185,
                0xFFFBBF24,
                0xFFFECDD3,
                true),
        new PalettePreset(
                0xFFFCFDFE,
                0xFFE6ECF5,
                0xFFCBD5E1,
                0xFF0F172A,
                0xFF475569,
                0xFF2563EB,
                0xFF0EA5E9,
                0xFF93C5FD,
                false),
        new PalettePreset(
                0xFF7C3AED,
                0xFF531CA8,
                0xFF2C0C61,
                0xFFFAF5FF,
                0xFFE9D5FF,
                0xFFC084FC,
                0xFF38BDF8,
                0xFFE9D5FF,
                true),
        new PalettePreset(
                0xFF0D9488,
                0xFF0A6168,
                0xFF07323B,
                0xFFF0FDFA,
                0xFFCCFBF1,
                0xFF2DD4BF,
                0xFF38BDF8,
                0xFF99F6E4,
                true),
        new PalettePreset(
                0xFFFFF6ED,
                0xFFF7DEC8,
                0xFFE6BFA0,
                0xFF27130C,
                0xFF5C3424,
                0xFFD946EF,
                0xFFEA580C,
                0xFFFDBA74,
                false),
        new PalettePreset(
                0xFF312E81,
                0xFF1E1B4B,
                0xFF0F0D29,
                0xFFEEF2FF,
                0xFFC7D2FE,
                0xFF818CF8,
                0xFFF472B6,
                0xFFC7D2FE,
                true),
        new PalettePreset(
                0xFFF59E0B,
                0xFFC25E09,
                0xFF78350F,
                0xFFFFFBEB,
                0xFFFEF3C7,
                0xFFFDE047,
                0xFFFFF7ED,
                0xFFFEF08A,
                true),
        new PalettePreset(
                0xFF3B475C,
                0xFF222B3A,
                0xFF111622,
                0xFFF8FAFC,
                0xFFCBD5E1,
                0xFF60A5FA,
                0xFF34D399,
                0xFFBFDBFE,
                true),
        new PalettePreset(
                0xFFF43F5E,
                0xFFBE185D,
                0xFF701A75,
                0xFFFFF1F2,
                0xFFFCE7F3,
                0xFFFDBA74,
                0xFFF9A8D4,
                0xFFFBCFE8,
                true),
        new PalettePreset(
                0xFFF2FDF7,
                0xFFD3F4E2,
                0xFFA7E3C3,
                0xFF063724,
                0xFF165B40,
                0xFF059669,
                0xFF0284C7,
                0xFF6EE7B7,
                false),
        new PalettePreset(
                0xFF0284C7,
                0xFF075985,
                0xFF082F49,
                0xFFF0F9FF,
                0xFFBAE6FD,
                0xFF7DD3FC,
                0xFF34D399,
                0xFFBAE6FD,
                true),
        new PalettePreset(
                0xFF573B2E,
                0xFF38241B,
                0xFF1E120D,
                0xFFFAF5F0,
                0xFFE7D5C7,
                0xFFF59E0B,
                0xFFFB923C,
                0xFFFCD34D,
                true)
    };

    static final class DeckThemeSeed {
        final String key;
        final String url;
        final String name;
        final boolean live;
        final boolean catpaw;

        DeckThemeSeed(String key, String url, String name, boolean live, boolean catpaw) {
            this.key = key == null ? "" : key;
            this.url = url == null ? "" : url;
            this.name = name == null ? "" : name;
            this.live = live;
            this.catpaw = catpaw;
        }
    }

    static final class Stack3DPose {
        final float tiltXDeg;
        final float scaleX;
        final float shadowRadiusDp;
        final float shadowOffsetYDp;

        Stack3DPose(float tiltXDeg, float scaleX, float shadowRadiusDp, float shadowOffsetYDp) {
            this.tiltXDeg = tiltXDeg;
            this.scaleX = scaleX;
            this.shadowRadiusDp = shadowRadiusDp;
            this.shadowOffsetYDp = shadowOffsetYDp;
        }
    }

    /**
     * Pure-JVM velocity-preserving 2nd-order harmonic oscillator (supports both subtle tactile
     * under-damped bounce and smooth critically-damped glides with unconditionally stable
     * sub-stepping).
     */
    static final class ElasticSpring {
        float value;
        float velocity;
        float target;
        private final float stiffness;
        private final float damping;
        private final float tolerance;

        ElasticSpring(float initial, float stiffness, float damping, float tolerance) {
            this.value = initial;
            this.target = initial;
            this.stiffness = Math.max(10f, stiffness);
            this.damping = Math.max(1f, damping);
            this.tolerance = Math.max(1e-4f, tolerance);
        }

        /**
         * Creates a Material 3 Expressive spatial/effects spring parameterized by stiffness {@code
         * k} and damping ratio {@code zeta} ({@code c = 2 * zeta * sqrt(k)}).
         */
        static ElasticSpring materialSpatial(
                float initial, float stiffness, float dampingRatio, float tolerance) {
            float safeK = Math.max(20f, stiffness);
            float safeZeta = Math.max(0.45f, Math.min(1.4f, dampingRatio));
            float damping = (float) (2.0 * safeZeta * Math.sqrt(safeK));
            return new ElasticSpring(initial, safeK, damping, tolerance);
        }

        void target(float next) {
            if (Float.isFinite(next)) {
                this.target = next;
            }
        }

        void setVelocity(float nextVelocity) {
            if (Float.isFinite(nextVelocity)) {
                this.velocity = nextVelocity;
            }
        }

        void snap(float next) {
            if (Float.isFinite(next)) {
                this.value = next;
                this.target = next;
            }
            this.velocity = 0f;
        }

        boolean step(float dtSeconds) {
            if (!Float.isFinite(dtSeconds) || dtSeconds <= 0f) {
                return isMoving();
            }
            float rem = Math.min(0.064f, dtSeconds);
            while (rem > 0f) {
                float h = Math.min(0.008f, rem);
                float disp = value - target;
                float acc = -stiffness * disp - damping * velocity;
                velocity += acc * h;
                value += velocity * h;
                rem -= h;
            }
            if (!isMoving()) {
                snap(target);
                return false;
            }
            return true;
        }

        boolean isMoving() {
            return Math.abs(value - target) > tolerance || Math.abs(velocity) > tolerance * 8f;
        }
    }

    /**
     * Pure-JVM card finish classifier matching iOS {@code WalletCardFinish}: editorial studio print
     * posters for subscriptions &amp; live sources, sleek brand cards for Netdisk &amp; Media
     * Libraries.
     */
    static int resolveCardFinishMode(WalletCardArtSpec theme) {
        if (theme == null) return CARD_FINISH_POSTER;
        return theme.paletteId >= 100 ? CARD_FINISH_BRAND : CARD_FINISH_POSTER;
    }

    /**
     * Pure-JVM smooth exponential velocity-to-accordion-stretch filter (WWDC Fluid Interfaces + iOS
     * {@code MarcoPhysicalDeckPhysics}) eliminating choppy stop-start scroll jitter.
     */
    static float computeScrollVelocityStretchPx(
            float currentStretchPx,
            float scrollVelocityPxPerSec,
            float maxStretchPx,
            float dtSeconds) {
        if (!Float.isFinite(currentStretchPx)) currentStretchPx = 0f;
        if (!Float.isFinite(scrollVelocityPxPerSec)) scrollVelocityPxPerSec = 0f;
        float cap = Math.max(1f, Float.isFinite(maxStretchPx) ? maxStretchPx : 12f);
        float dt =
                Math.max(0.001f, Math.min(0.064f, Float.isFinite(dtSeconds) ? dtSeconds : 0.016f));
        float norm = scrollVelocityPxPerSec / 2600f;
        float compressed = (float) Math.tanh(norm) * cap;
        float rate = Math.abs(compressed) > Math.abs(currentStretchPx) ? 14f : 9f;
        float blend = 1f - (float) Math.exp(-dt * rate);
        float next = currentStretchPx + (compressed - currentStretchPx) * blend;
        return Math.max(-cap, Math.min(cap, next));
    }

    /** Pure-JVM header typography scale matching iOS {@code MarcoWalletCardView.fitHeader}. */
    static float computeExposedHeaderScale(float exposedRatio) {
        float r = Float.isFinite(exposedRatio) ? Math.max(0.22f, Math.min(1f, exposedRatio)) : 1f;
        return 0.86f + 0.14f * Math.min(1f, Math.max(0f, (r - 0.24f) / 0.44f));
    }

    /** Pure-JVM compact iOS-proportioned bottom tab bar sizing tokens. */
    static int resolveCompactBottomBarHeightDp() {
        return 44;
    }

    static int resolveCompactBottomBarWidthDp(int windowWidthDp) {
        return Math.min(286, Math.max(240, windowWidthDp - 48));
    }

    /** Pure-JVM unsigned 32-bit FNV-1a hash matching {@code WalletCardTheme.ts}. */
    static long fnvHash32(String input) {
        String s = input == null ? "" : input;
        int h = (int) 2166136261L;
        for (int i = 0; i < s.length(); i++) {
            h ^= s.charAt(i);
            h *= 16777619;
        }
        return h & 0xFFFFFFFFL;
    }

    private static String hexSerial(long hash, String prefix) {
        int code = (int) (hash & 0xFFFFL);
        return prefix + " · " + String.format(Locale.US, "%04X", code);
    }

    private static final Pattern LATIN_TOKEN = Pattern.compile("[A-Za-z0-9]{2,4}");

    static String deriveCardMonogram(String name, boolean liveMode, boolean hasCatpaw) {
        String n = name == null ? "" : name.trim();
        if (liveMode) {
            String low = n.toLowerCase(Locale.ROOT);
            if (low.contains("iptv")) return "IPTV";
            if (low.contains("m3u")) return "M3U";
            String clean = n.replaceAll("[^\\u4e00-\\u9fa5A-Za-z0-9]", "");
            if (clean.isEmpty()) return "LIVE";
            return clean.substring(0, Math.min(2, clean.length())).toUpperCase(Locale.ROOT);
        }
        if (hasCatpaw) return "CAT";
        String clean = n.replaceAll("[^\\u4e00-\\u9fa5A-Za-z0-9]", "");
        if (!clean.isEmpty() && clean.charAt(0) >= '\u4e00' && clean.charAt(0) <= '\u9fa5') {
            return clean.substring(0, Math.min(2, clean.length()));
        }
        Matcher m = LATIN_TOKEN.matcher(n);
        if (m.find()) {
            String tok = m.group(0).toUpperCase(Locale.ROOT);
            return tok.substring(0, Math.min(3, tok.length()));
        }
        if (!clean.isEmpty()) {
            return clean.substring(0, Math.min(2, clean.length())).toUpperCase(Locale.ROOT);
        }
        return "VOD";
    }

    static String railInitial(String label) {
        if (label == null) return "·";
        String clean = label.replaceAll("^[^\\u4e00-\\u9fa5A-Za-z0-9]+", "").trim();
        if (clean.isEmpty()) return "·";
        if (clean.startsWith("115")) return "1";
        if (clean.startsWith("123")) return "2";
        return clean.substring(0, 1).toUpperCase(Locale.ROOT);
    }

    /**
     * Deterministically assigns a unique {@code (palette, motif)} pair to every card in a deck so
     * newly imported subscriptions, sites, or live sources never duplicate neighboring pass cards.
     */
    static Map<String, WalletCardArtSpec> assignDeckCardThemes(List<DeckThemeSeed> seeds) {
        Map<String, WalletCardArtSpec> out = new LinkedHashMap<>();
        if (seeds == null || seeds.isEmpty()) return out;
        Set<String> usedPairs = new HashSet<>();
        Set<Integer> usedPalettes = new HashSet<>();
        Set<Integer> usedMotifs = new HashSet<>();
        int palCount = SUBSCRIPTION_PALETTES.length;

        for (int i = 0; i < seeds.size(); i++) {
            DeckThemeSeed item = seeds.get(i);
            if (item == null) continue;
            String sig =
                    item.key + "|" + item.url + "|" + item.name + "|" + (item.live ? "L" : "V");
            long h = fnvHash32(sig);
            int pIdx = (int) (h % palCount);
            int mIdx = (int) (((h >>> 5) + i * 5L) % 12L);

            for (int step = 0; step < palCount; step++) {
                int candP = (pIdx + step * 3) % palCount;
                if (!usedPalettes.contains(candP) || usedPalettes.size() >= palCount) {
                    pIdx = candP;
                    break;
                }
            }
            for (int step = 0; step < 24; step++) {
                int candM = (mIdx + step * 5) % 12;
                String pairKey = pIdx + ":" + candM;
                boolean motifFresh = !usedMotifs.contains(candM) || usedMotifs.size() >= 12;
                if (motifFresh && !usedPairs.contains(pairKey)) {
                    mIdx = candM;
                    break;
                }
            }
            if (usedPairs.contains(pIdx + ":" + mIdx) && usedPairs.size() < palCount * 12) {
                outer:
                for (int sp = 0; sp < palCount; sp++) {
                    int cp = (pIdx + sp) % palCount;
                    for (int sm = 0; sm < 12; sm++) {
                        int cm = (mIdx + sm) % 12;
                        if (!usedPairs.contains(cp + ":" + cm)) {
                            pIdx = cp;
                            mIdx = cm;
                            break outer;
                        }
                    }
                }
            }

            usedPalettes.add(pIdx);
            usedMotifs.add(mIdx);
            usedPairs.add(pIdx + ":" + mIdx);

            PalettePreset pal = SUBSCRIPTION_PALETTES[pIdx];
            out.put(
                    item.key,
                    new WalletCardArtSpec(
                            pIdx,
                            mIdx,
                            pal.bgStart,
                            pal.bgMid,
                            pal.bgEnd,
                            pal.ink,
                            pal.subInk,
                            pal.accentA,
                            pal.accentB,
                            pal.chipTint,
                            pal.lightInk,
                            hexSerial(h, item.live ? "LIVE" : "PASS"),
                            deriveCardMonogram(item.name, item.live, item.catpaw)));
        }
        return out;
    }

    /** 11 Unique Bespoke 3D Netdisk Pass Card Designs (each with its own motif 0..11). */
    static WalletCardArtSpec netdiskCardTheme(String driveId) {
        String id = driveId == null ? "" : driveId.trim().toLowerCase(Locale.ROOT);
        switch (id) {
            case "quark":
                return new WalletCardArtSpec(
                        101,
                        1,
                        0xFF5CA0FF,
                        0xFF2563EB,
                        0xFF13328F,
                        0xFFFFFFFF,
                        0xFFE0ECFF,
                        0xFFBAE6FD,
                        0xFF93C5FD,
                        0xFFFDE68A,
                        true,
                        "CLOUD · QUARK",
                        "Q");
            case "uc":
                return new WalletCardArtSpec(
                        102,
                        9,
                        0xFFFFB03A,
                        0xFFF97316,
                        0xFF9A3412,
                        0xFFFFFFFF,
                        0xFFFFEDD5,
                        0xFFFDE047,
                        0xFFFED7AA,
                        0xFFFEF08A,
                        true,
                        "CLOUD · UCDRIVE",
                        "UC");
            case "ali":
                return new WalletCardArtSpec(
                        103,
                        6,
                        0xFFFF7EB6,
                        0xFFE11D48,
                        0xFF831843,
                        0xFFFFFFFF,
                        0xFFFCE7F3,
                        0xFFFBCFE8,
                        0xFFFDBA74,
                        0xFFFDE68A,
                        true,
                        "CLOUD · ALIPAN",
                        "ALI");
            case "baidu":
                return new WalletCardArtSpec(
                        104,
                        8,
                        0xFFFF6B6B,
                        0xFFDC2626,
                        0xFF7F1D1D,
                        0xFFFFFFFF,
                        0xFFFEE2E2,
                        0xFFFECACA,
                        0xFFFCD34D,
                        0xFFFDE68A,
                        true,
                        "CLOUD · BAIDU",
                        "DU");
            case "115":
                return new WalletCardArtSpec(
                        105,
                        3,
                        0xFF2DD4BF,
                        0xFF0D9488,
                        0xFF114240,
                        0xFFFFFFFF,
                        0xFFCCFBF1,
                        0xFF99F6E4,
                        0xFFFDE047,
                        0xFFFDE68A,
                        true,
                        "VIP · 115PAN",
                        "115");
            case "thunder":
            case "xunlei":
                return new WalletCardArtSpec(
                        106,
                        7,
                        0xFF38BDF8,
                        0xFF0284C7,
                        0xFF0C3B66,
                        0xFFFFFFFF,
                        0xFFE0F2FE,
                        0xFF7DD3FC,
                        0xFFBAE6FD,
                        0xFFFDE68A,
                        true,
                        "CLOUD · XUNLEI",
                        "XL");
            case "guangya":
                return new WalletCardArtSpec(
                        107,
                        2,
                        0xFFFACC15,
                        0xFFEA580C,
                        0xFF7C2D12,
                        0xFFFFFFFF,
                        0xFFFEF3C7,
                        0xFFFEF08A,
                        0xFFFDBA74,
                        0xFFFFFBEB,
                        true,
                        "CLOUD · GUANGYA",
                        "GY");
            case "189":
            case "tianyi":
                return new WalletCardArtSpec(
                        108,
                        4,
                        0xFF60A5FA,
                        0xFF1D4ED8,
                        0xFF172554,
                        0xFFFFFFFF,
                        0xFFDBEAFE,
                        0xFF93C5FD,
                        0xFFC7D2FE,
                        0xFFFDE68A,
                        true,
                        "TELECOM · 189",
                        "189");
            case "139":
            case "yidong":
                return new WalletCardArtSpec(
                        109,
                        5,
                        0xFF34D399,
                        0xFF0284C7,
                        0xFF0F345E,
                        0xFFFFFFFF,
                        0xFFD1FAE5,
                        0xFF6EE7B7,
                        0xFF7DD3FC,
                        0xFFFDE68A,
                        true,
                        "MOBILE · 139",
                        "139");
            case "123":
            case "pan123":
                return new WalletCardArtSpec(
                        110,
                        11,
                        0xFF818CF8,
                        0xFF4338CA,
                        0xFF1E1B4B,
                        0xFFFFFFFF,
                        0xFFE0E7FF,
                        0xFFC7D2FE,
                        0xFF38BDF8,
                        0xFFFDE68A,
                        true,
                        "DIRECT · 123PAN",
                        "123");
            case "pikpak":
                return new WalletCardArtSpec(
                        111,
                        0,
                        0xFFA855F7,
                        0xFF4F46E5,
                        0xFF1E1B4B,
                        0xFFFFFFFF,
                        0xFFF3E8FF,
                        0xFFD8B4FE,
                        0xFF60A5FA,
                        0xFFFDE68A,
                        true,
                        "MAGNET · PIKPAK",
                        "PP");
            default:
                return new WalletCardArtSpec(
                        112,
                        10,
                        0xFF34D399,
                        0xFF059669,
                        0xFF063E2E,
                        0xFFFFFFFF,
                        0xFFD1FAE5,
                        0xFFA7F3D0,
                        0xFFFCD34D,
                        0xFFFDE68A,
                        true,
                        "HOME · MEDIA",
                        "NAS");
        }
    }

    /** 6 Unique Bespoke 3D Media Library Protocol Pass Card Designs. */
    static WalletCardArtSpec mediaServerCardTheme(String kind) {
        String k = kind == null ? "" : kind.trim();
        if ("Emby".equalsIgnoreCase(k)) {
            return new WalletCardArtSpec(
                    201,
                    0,
                    0xFF10B981,
                    0xFF047857,
                    0xFF043929,
                    0xFFFFFFFF,
                    0xFFD1FAE5,
                    0xFF6EE7B7,
                    0xFFFCD34D,
                    0xFFFDE68A,
                    true,
                    "CINEMA · EMBY",
                    "EMBY");
        }
        if ("Jellyfin".equalsIgnoreCase(k)) {
            return new WalletCardArtSpec(
                    202,
                    11,
                    0xFF9333EA,
                    0xFF5B21B6,
                    0xFF2B0957,
                    0xFFFFFFFF,
                    0xFFF3E8FF,
                    0xFFD8B4FE,
                    0xFF38BDF8,
                    0xFFFDE68A,
                    true,
                    "OPEN · JELLYFIN",
                    "JF");
        }
        if ("Plex".equalsIgnoreCase(k)) {
            return new WalletCardArtSpec(
                    203,
                    7,
                    0xFFF59E0B,
                    0xFFB45309,
                    0xFF4A1D05,
                    0xFFFFFFFF,
                    0xFFFEF3C7,
                    0xFFFDE047,
                    0xFFFDBA74,
                    0xFFFFFBEB,
                    true,
                    "STREAM · PLEX",
                    "PLEX");
        }
        if ("WebDAV".equalsIgnoreCase(k)) {
            return new WalletCardArtSpec(
                    204,
                    5,
                    0xFF3B82F6,
                    0xFF1D4ED8,
                    0xFF112259,
                    0xFFFFFFFF,
                    0xFFDBEAFE,
                    0xFF93C5FD,
                    0xFF67E8F9,
                    0xFFFDE68A,
                    true,
                    "MOUNT · WEBDAV",
                    "DAV");
        }
        if ("SMB".equalsIgnoreCase(k)) {
            return new WalletCardArtSpec(
                    205,
                    10,
                    0xFF06B6D4,
                    0xFF0E7490,
                    0xFF0A3647,
                    0xFFFFFFFF,
                    0xFFCFFAFE,
                    0xFF67E8F9,
                    0xFFA7F3D0,
                    0xFFFDE68A,
                    true,
                    "NAS · SMB 2/3",
                    "SMB");
        }
        return new WalletCardArtSpec(
                206,
                4,
                0xFF6366F1,
                0xFF4338CA,
                0xFF1E1B4B,
                0xFFFFFFFF,
                0xFFE0E7FF,
                0xFFA5B4FC,
                0xFFF472B6,
                0xFFFDE68A,
                true,
                "HUB · ALIST",
                "AL");
    }

    static final class PopupPanelMetrics {
        final int panelW;
        final int panelPadH;
        final int scrollSideInset;
        final int contentW;

        PopupPanelMetrics(int panelW, int panelPadH, int scrollSideInset, int contentW) {
            this.panelW = panelW;
            this.panelPadH = panelPadH;
            this.scrollSideInset = scrollSideInset;
            this.contentW = contentW;
        }
    }

    /**
     * Pure-JVM horizontal layout math for lifted Wallet card popups. Guarantees the scroll viewport
     * is never narrower than the action-tile row or body card (which previously clipped the left
     * and right edges of buttons when {@code stageW - 12dp - 24dp < cardW}) while keeping a small
     * side inset inside the ScrollView so rounded borders never touch the clip rect.
     */
    static PopupPanelMetrics computePopupPanelMetrics(
            int stageW, int cardW, int maxPadH, int minOuterMarginTotal, int desiredScrollInset) {
        int safeCardW = Math.max(1, cardW);
        int safeMaxPad = Math.max(0, maxPadH);
        int safeOuter = Math.max(0, minOuterMarginTotal);
        int safeStageW = stageW > 0 ? stageW : (safeCardW + safeMaxPad * 2 + safeOuter);
        int maxPanelW = Math.max(1, safeStageW - Math.min(safeOuter, safeStageW / 4));
        int panelW = Math.min(maxPanelW, safeCardW + safeMaxPad * 2);
        int totalSidePad =
                panelW >= safeCardW
                        ? Math.min(safeMaxPad, (panelW - safeCardW) / 2)
                        : Math.min(safeMaxPad, Math.max(0, panelW / 24));
        int scrollInset = Math.min(Math.max(0, desiredScrollInset), Math.max(0, totalSidePad / 2));
        int panelPadH = Math.max(0, totalSidePad - scrollInset);
        int contentW = Math.max(1, Math.min(safeCardW, panelW - (panelPadH + scrollInset) * 2));
        return new PopupPanelMetrics(panelW, panelPadH, scrollInset, contentW);
    }

    static Stack3DPose computeWalletStack3DPose(
            int stackPos, int totalCount, float spread, boolean heroMode) {
        if (heroMode || totalCount <= 1) {
            return new Stack3DPose(0f, 1.0f, 16f, 8f);
        }
        float safeSpread = clampContinuousSpread(spread);
        int depthFromFront = Math.max(0, totalCount - 1 - stackPos);
        float compactFactor = Math.max(0f, 1.0f - safeSpread * 0.65f);
        float tiltX =
                depthFromFront == 0
                        ? 0f
                        : -Math.min(7.5f, (2.6f + depthFromFront * 0.75f) * compactFactor);
        float scaleX = 1.0f - Math.min(0.052f, depthFromFront * 0.0085f * compactFactor);
        float shadowR = depthFromFront == 0 ? 15f : 10f;
        float shadowY = depthFromFront == 0 ? 7f : 4f;
        return new Stack3DPose(tiltX, scaleX, shadowR, shadowY);
    }

    static float clampContinuousSpread(float spread) {
        if (!Float.isFinite(spread)) return 0.36f;
        return Math.max(0f, Math.min(1f, spread));
    }

    /** Pure-JVM two-finger pinch scale-to-spread transfer matching {@code SourceWallet.ets}. */
    static float computePinchSpread(float startSpread, float scaleFactor) {
        float safeStart = clampContinuousSpread(startSpread);
        if (!Float.isFinite(scaleFactor) || scaleFactor <= 0f) return safeStart;
        return clampContinuousSpread(safeStart + (scaleFactor - 1.0f) * 0.85f);
    }

    /** Pure-JVM card vertical pitch (px) from continuous {@code spread ∈ [0, 1]}. */
    static int computeWalletPitchPx(int minPitchPx, int maxPitchPx, float spread) {
        int lo = Math.max(1, minPitchPx);
        int hi = Math.max(lo, maxPitchPx);
        return Math.round(lo + (hi - lo) * clampContinuousSpread(spread));
    }

    /** Pure-JVM card slot Y coordinate incorporating scroll-velocity elastic accordion stretch. */
    static float computeCardSlotY(
            int stackPos, int currentPitchPx, float scrollStretchPx, float fanEntranceProgress) {
        if (stackPos <= 0) return 0f;
        float safeStretch = Float.isFinite(scrollStretchPx) ? scrollStretchPx : 0f;
        float safeFan =
                Float.isFinite(fanEntranceProgress)
                        ? Math.max(0.15f, Math.min(1.15f, fanEntranceProgress))
                        : 1f;
        float raw = (stackPos * currentPitchPx + stackPos * safeStretch * 0.45f) * safeFan;
        return Math.max(0f, raw);
    }

    /**
     * Pure-JVM focal-bounded card slot Y coordinate (matching iOS {@code
     * MarcoPhysicalDeckPhysics}): caps accordion stretch relative to {@code focalIndex} within a
     * 6-card window so deep stacks (25–50 cards) never accumulate hundreds of pixels of runaway
     * offset or rebound at fling end.
     */
    static float computeFocalCardSlotY(
            int stackPos,
            int totalCount,
            float focalIndex,
            int currentPitchPx,
            float scrollStretchPx,
            float fanEntranceProgress) {
        if (stackPos <= 0) return 0f;
        float safeStretch = Float.isFinite(scrollStretchPx) ? scrollStretchPx : 0f;
        float safeFan =
                Float.isFinite(fanEntranceProgress)
                        ? Math.max(0.15f, Math.min(1.15f, fanEntranceProgress))
                        : 1f;
        float safeFocal = Float.isFinite(focalIndex) ? Math.max(0f, focalIndex) : 0f;
        float stretchTerm;
        if (safeStretch >= 0f) {
            float rel = Math.min(6f, Math.max(0f, stackPos - safeFocal));
            stretchTerm = rel * safeStretch * 0.42f;
        } else {
            int tailBase = Math.max(0, totalCount - 1);
            float distFromBottom = Math.min(6f, Math.max(0f, tailBase - stackPos));
            float compressFactor = Math.max(0f, 6f - distFromBottom);
            stretchTerm = compressFactor * safeStretch * 0.36f;
        }
        float raw = (stackPos * currentPitchPx + stretchTerm) * safeFan;
        return Math.max(0f, raw);
    }

    static boolean isActiveOrConnectedPass(WalletPassItem item) {
        return item != null
                && (STATUS_GOLD.equals(item.statusKind) || STATUS_GREEN.equals(item.statusKind))
                && !"empty-sub".equals(item.id)
                && !"live:empty".equals(item.id);
    }

    static float computeDeckCardSlotY(
            int stackPos,
            int totalCount,
            boolean pinFirstCardOnTopLayer,
            float focalIndex,
            int currentPitchPx,
            int maxPitchPx,
            float scrollStretchPx,
            float fanEntranceProgress) {
        if (stackPos <= 0) return 0f;
        float base =
                computeFocalCardSlotY(
                        stackPos,
                        totalCount,
                        focalIndex,
                        currentPitchPx,
                        scrollStretchPx,
                        fanEntranceProgress);
        if (!pinFirstCardOnTopLayer || totalCount <= 1) {
            return base;
        }
        float safeFan =
                Float.isFinite(fanEntranceProgress)
                        ? Math.max(0.15f, Math.min(1.15f, fanEntranceProgress))
                        : 1f;
        int leadExtra = Math.max(0, maxPitchPx - currentPitchPx);
        return base + leadExtra * safeFan;
    }

    static String continuousSpreadLabel(float spread) {
        float s = clampContinuousSpread(spread);
        if (s < 0.20f) return "紧凑";
        if (s > 0.78f) return "舒展";
        return "层叠";
    }

    static float nextCycledSpread(float spread) {
        float s = clampContinuousSpread(spread);
        if (s < 0.20f) return 0.36f;
        if (s < 0.78f) return 1.0f;
        return 0.0f;
    }

    static int spreadToModeBucket(float spread) {
        float s = clampContinuousSpread(spread);
        if (s < 0.20f) return SPREAD_COMPACT;
        if (s > 0.78f) return SPREAD_EXPANDED;
        return SPREAD_LAYERED;
    }

    static int clampSpreadMode(int mode) {
        if (mode < SPREAD_COMPACT || mode > SPREAD_EXPANDED) return SPREAD_LAYERED;
        return mode;
    }

    static float spreadValueForMode(int mode) {
        switch (clampSpreadMode(mode)) {
            case SPREAD_COMPACT:
                return 0.0f;
            case SPREAD_EXPANDED:
                return 1.0f;
            case SPREAD_LAYERED:
            default:
                return 0.36f;
        }
    }

    static String spreadModeLabel(int mode) {
        switch (clampSpreadMode(mode)) {
            case SPREAD_COMPACT:
                return "紧凑";
            case SPREAD_EXPANDED:
                return "舒展";
            case SPREAD_LAYERED:
            default:
                return "层叠";
        }
    }

    private static float readPersistedSpread(MainActivity a) {
        if (a == null) return 0.36f;
        try {
            int permille = a.mobilePrefs().getInt(Prefs.WALLET_SPREAD_PERMILLE, -1);
            if (permille >= 0 && permille <= 1000) {
                return permille / 1000f;
            }
            int legacyMode =
                    clampSpreadMode(
                            a.mobilePrefs().getInt(Prefs.WALLET_SPREAD_MODE, SPREAD_LAYERED));
            return spreadValueForMode(legacyMode);
        } catch (Throwable ignored) {
            return 0.36f;
        }
    }

    private static void persistContinuousSpread(MainActivity a, float spread) {
        if (a == null) return;
        float clamped = clampContinuousSpread(spread);
        int permille = Math.max(0, Math.min(1000, Math.round(clamped * 1000f)));
        int bucket = spreadToModeBucket(clamped);
        try {
            a.mobilePrefs()
                    .edit()
                    .putInt(Prefs.WALLET_SPREAD_PERMILLE, permille)
                    .putInt(Prefs.WALLET_SPREAD_MODE, bucket)
                    .apply();
        } catch (Throwable ignored) {
        }
    }

    // =========================================================================
    // 2. Dedicated Single-Entry Settings Gateway Card (源与资源卡包)
    // =========================================================================

    /** Miniature 3-card anodized metallic Wallet Pass stack emblem drawn via pure GPU Canvas. */
    private static final class WalletStackEmblemView extends View {
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint rim = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF box = new RectF();
        private final RectF card = new RectF();

        WalletStackEmblemView(Context ctx) {
            super(ctx);
            rim.setStyle(Paint.Style.STROKE);
            rim.setStrokeWidth(Math.max(1f, ctx.getResources().getDisplayMetrics().density * 0.8f));
            rim.setColor(0x66FFFFFF);
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float w = getWidth();
            float h = getHeight();
            if (w <= 0 || h <= 0) return;
            float r = Math.min(w, h) * 0.28f;
            box.set(0, 0, w, h);
            p.setShader(
                    new LinearGradient(0, 0, w, h, 0xFF1E293B, 0xFF0F172A, Shader.TileMode.CLAMP));
            canvas.drawRoundRect(box, r, r, p);
            p.setShader(null);

            int[] cols = {0xFF10B981, 0xFFF59E0B, 0xFF3B82F6};
            float cw = w * 0.68f;
            float ch = h * 0.40f;
            float cr = ch * 0.28f;
            for (int i = 0; i < 3; i++) {
                canvas.save();
                float left = (w - cw) * 0.5f + (i - 1) * (w * 0.025f);
                float top = h * 0.17f + i * (h * 0.15f);
                canvas.rotate((i - 1) * 3.5f, w * 0.5f, top + ch * 0.5f);
                card.set(left, top, left + cw, top + ch);
                p.setColor(cols[i]);
                canvas.drawRoundRect(card, cr, cr, p);
                canvas.drawRoundRect(card, cr, cr, rim);
                canvas.restore();
            }
        }
    }

    /**
     * Builds the clean single-entry gateway card placed in Settings Root ({@code 源与资源卡包}) that
     * opens the standalone full-screen interactive 3D Spring Wallet Hub on tap.
     */
    static String formatSettingsHubBadge(MainActivity a, Runnable onAsyncChanged) {
        if (a == null) return "0 站";
        int siteCount = (a.config != null && a.config.sites != null) ? a.config.sites.size() : 0;
        int driveCount = AccountPanel.loggedDriveCountFast(a, onAsyncChanged);
        StringBuilder badgeSb = new StringBuilder();
        badgeSb.append(siteCount).append(" 站");
        if (driveCount > 0) {
            badgeSb.append(" · ").append(driveCount).append(" 盘");
        } else {
            int serverCount =
                    MobileEmbyAccounts.listSaved(a).size()
                            + AlistAccounts.list(a).size()
                            + (!a.prefs.getString(Prefs.WEBDAV_URL, "").trim().isEmpty() ? 1 : 0);
            if (serverCount > 0) {
                badgeSb.append(" · ").append(serverCount).append(" 库");
            }
        }
        return badgeSb.toString();
    }

    static View buildSettingsHubEntryCard(
            final MobileRootShell shell, final Runnable onStateMutated) {
        final MainActivity a = shell.a;
        final MobileTheme.Palette p = MobileTheme.of(a);

        LinearLayout card = a.row();
        card.setTag("settings-wallet-hub-entry");
        card.setGravity(Gravity.CENTER_VERTICAL);
        card.setPadding(a.dp(15), a.dp(14), a.dp(14), a.dp(14));
        card.setBackground(MobileTheme.groupedCardBg(a, 20f));

        WalletStackEmblemView emblem = new WalletStackEmblemView(a);
        LinearLayout.LayoutParams emLp = new LinearLayout.LayoutParams(a.dp(44), a.dp(44));
        emLp.rightMargin = a.dp(13);
        card.addView(emblem, emLp);

        LinearLayout textCol = a.vertical();
        TextView titleTv = a.text("源与资源卡包", 16.5f, p.textPrimary);
        titleTv.setTypeface(null, Typeface.BOLD);
        titleTv.setSingleLine(true);
        textCol.addView(titleTv);

        TextView subTv = a.text("订阅源 · 直播源 · 11 家网盘 · 个人资源库", 12f, p.textSecondary);
        subTv.setSingleLine(true);
        subTv.setEllipsize(TextUtils.TruncateAt.END);
        subTv.setPadding(0, a.dp(2.5f), 0, 0);
        textCol.addView(subTv);
        card.addView(textCol, new LinearLayout.LayoutParams(0, -2, 1f));

        final TextView badgeTv = a.text("", 11.5f, p.accent);
        badgeTv.setTag("settings-wallet-hub-badge");
        badgeTv.setText(
                formatSettingsHubBadge(
                        a,
                        () -> {
                            if (UiCompat.isAttached(badgeTv)) {
                                badgeTv.setText(formatSettingsHubBadge(a, null));
                            }
                        }));
        badgeTv.setTypeface(null, Typeface.BOLD);
        badgeTv.setSingleLine(true);
        badgeTv.setPadding(a.dp(9), a.dp(4.5f), a.dp(9), a.dp(4.5f));
        badgeTv.setBackground(MobileTheme.ohosDetailChipBg(a, true, 999f));
        LinearLayout.LayoutParams bgLp = new LinearLayout.LayoutParams(-2, -2);
        bgLp.leftMargin = a.dp(8);
        bgLp.rightMargin = a.dp(6);
        card.addView(badgeTv, bgLp);

        MobileIcons.IconView chev =
                MobileIcons.create(a, MobileIcons.IC_CHEVRON_RIGHT, 15f, p.textTertiary);
        card.addView(chev, new LinearLayout.LayoutParams(a.dp(15), a.dp(15)));

        MobileMotion.bindTactilePress(card, 0.96f);
        card.setOnClickListener(
                v -> {
                    tickHaptic(v);
                    show(a, TAB_SUBSCRIPTIONS, onStateMutated);
                });
        return card;
    }

    // =========================================================================
    // 3. Standalone Full-Screen Entry & Hardware Back-Press Lifecycle
    // =========================================================================

    static void show(MainActivity a, int initialTab) {
        show(a, initialTab, null);
    }

    static void show(final MainActivity a, int initialTab, final Runnable onStateMutated) {
        if (a == null || a.isFinishing()) return;
        final int safeTab =
                initialTab >= 0 && initialTab < TAB_COUNT ? initialTab : activeWalletTab;
        activeWalletTab = safeTab;

        // Fast-path: mount zero-teardown full-screen stage directly above MobileRootShell
        if (a.mobileShell != null
                && a.current != null
                && a.current.home
                && a.root == a.mobileShell.shellRoot
                && a.mobileShell.shellRoot != null) {
            if (activeOverlayController != null && activeOverlayController.isAttached()) {
                activeOverlayController.switchSection(safeTab, true);
                return;
            }
            WalletHubController ctrl =
                    new WalletHubController(a, a.mobileShell, safeTab, true, onStateMutated);
            activeOverlayController = ctrl;
            ctrl.mountIntoOverlay(a.mobileShell.shellRoot);
            return;
        }

        // Standalone MainActivity.Screen fallback when opened from Detail or AccountPanel
        MainActivity.Screen page =
                new MainActivity.Screen(
                        () -> {
                            a.applyMobileSystemBars(false);
                            WalletHubController ctrl =
                                    new WalletHubController(
                                            a, a.mobileShell, safeTab, false, onStateMutated);
                            activeStandaloneController = ctrl;
                            a.root = ctrl.stageRoot;
                            a.setContentView(ctrl.stageRoot);
                        });
        page.focus = "mobile-wallet-page";
        a.open(page, true);
    }

    static boolean handleBackPressed(MobileRootShell shell) {
        if (activeOverlayController != null && activeOverlayController.isAttached()) {
            return activeOverlayController.onBackPressed();
        }
        return false;
    }

    static boolean isOverlayActive() {
        return activeOverlayController != null && activeOverlayController.isAttached();
    }

    static void remountOverlayForShellRebuild(MainActivity a) {
        if (a == null
                || a.isFinishing()
                || a.mobileShell == null
                || a.mobileShell.shellRoot == null
                || activeOverlayController == null) {
            return;
        }
        int savedSection = activeOverlayController.section;
        Runnable savedCallback = activeOverlayController.onExternalMutated;
        activeOverlayController.stopPhysicsLoop();
        activeOverlayController = null;
        WalletHubController rebuilt =
                new WalletHubController(a, a.mobileShell, savedSection, true, savedCallback);
        activeOverlayController = rebuilt;
        a.mobileShell.shellRoot.addView(rebuilt.stageRoot, new FrameLayout.LayoutParams(-1, -1));
        UiCompat.setElevation(rebuilt.stageRoot, a.dp(40f));
    }

    static boolean handleStandaloneBackPressed() {
        if (activeStandaloneController != null && activeStandaloneController.isAttached()) {
            if (activeStandaloneController.hasOpenPopup()) {
                activeStandaloneController.closeLiftedCardPopup(null);
                return true;
            }
        }
        return false;
    }

    // =========================================================================
    // 4. Wallet Pass Card Model, Custom Detail Builder & 3D Pass Renderer
    // =========================================================================

    interface LiftedBodyBuilder {
        void populate(LinearLayout container, Runnable dismissAndRunHelper, Runnable refreshDeck);
    }

    static final class QuickTileSpec {
        final int iconId;
        final String label;
        final int tintColor;
        final boolean disabled;
        final boolean keepPopupOpen;
        final Runnable onTap;

        QuickTileSpec(
                int iconId,
                String label,
                int tintColor,
                boolean disabled,
                boolean keepPopupOpen,
                Runnable onTap) {
            this.iconId = iconId;
            this.label = label;
            this.tintColor = tintColor;
            this.disabled = disabled;
            this.keepPopupOpen = keepPopupOpen;
            this.onTap = onTap;
        }
    }

    static final class WalletPassItem {
        final String id;
        final WalletCardArtSpec theme;
        final String title;
        final String subtitle;
        final String statusText;
        final String statusKind;
        final String primaryTag;
        final String secondaryTag;
        final String noteText;
        final String emblemText;
        final String actionHint;
        final Runnable directTapOverride;
        final List<QuickTileSpec> quickTiles;
        final LiftedBodyBuilder bodyBuilder;

        WalletPassItem(
                String id,
                WalletCardArtSpec theme,
                String title,
                String subtitle,
                String statusText,
                String statusKind,
                String primaryTag,
                String secondaryTag,
                String noteText,
                String emblemText,
                String actionHint,
                Runnable directTapOverride,
                List<QuickTileSpec> quickTiles,
                LiftedBodyBuilder bodyBuilder) {
            this.id = id == null ? "" : id;
            this.theme = theme != null ? theme : defaultFallbackArtSpec(title);
            this.title = title == null ? "" : title;
            this.subtitle = subtitle == null ? "" : subtitle;
            this.statusText = statusText == null ? "" : statusText;
            this.statusKind = statusKind == null ? STATUS_NEUTRAL : statusKind;
            this.primaryTag = primaryTag == null ? "" : primaryTag;
            this.secondaryTag = secondaryTag == null ? "" : secondaryTag;
            this.noteText = noteText == null ? "" : noteText;
            this.emblemText = emblemText == null ? "" : emblemText;
            this.actionHint = actionHint == null ? "详情 ↗" : actionHint;
            this.directTapOverride = directTapOverride;
            this.quickTiles =
                    quickTiles == null ? Collections.<QuickTileSpec>emptyList() : quickTiles;
            this.bodyBuilder = bodyBuilder;
        }

        static WalletCardArtSpec defaultFallbackArtSpec(String label) {
            PalettePreset p0 = SUBSCRIPTION_PALETTES[0];
            String clean = label == null ? "" : label.trim();
            String mono =
                    clean.isEmpty()
                            ? "MM"
                            : clean.substring(0, Math.min(2, clean.length()))
                                    .toUpperCase(Locale.ROOT);
            return new WalletCardArtSpec(
                    0,
                    0,
                    p0.bgStart,
                    p0.bgMid,
                    p0.bgEnd,
                    p0.ink,
                    p0.subInk,
                    p0.accentA,
                    p0.accentB,
                    p0.chipTint,
                    p0.lightInk,
                    "PASS · 0001",
                    mono);
        }
    }

    /**
     * iOS-aligned physical Wallet Pass Card View ({@code MarcoWalletCardStackView} finish):
     *
     * <ul>
     *   <li><b>Editorial Poster Cards</b> (Subscriptions &amp; Live): crisp pre-rendered studio
     *       risograph/print geometric artwork cached into a bounded Bitmap LRU so 120fps scrolling
     *       issues a single textured draw with zero per-frame Canvas path work.
     *   <li><b>Sleek Brand Cards</b> (Netdisk &amp; Media Libraries): clean brand gradient, subtle
     *       giant watermark glyph, raised glossy squircle emblem stamp, and gentle broad
     *       top-to-bottom lighting gradient — completely removing fake EMV chips, serial noise, and
     *       harsh bevel bars.
     * </ul>
     */
    static final class WalletPassCardView extends FrameLayout {
        private final MainActivity a;
        final WalletPassItem item;
        private float exposedRatio;
        private final boolean heroMode;
        private final float radiusPx;
        private final int finishMode;

        private final Paint bitmapPaint =
                new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        private final Paint sheenPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint borderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint emblemFillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint emblemStrokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint emblemTextPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF cardRect = new RectF();
        private final RectF insetRect = new RectF();
        private final RectF emblemRect = new RectF();
        private Bitmap cachedSurfaceBmp;
        private float cachedEmblemBaselineOffset = 0f;

        private TextView titleView;
        private TextView subtitleView;
        private View footerBlock;
        float baseSlotY = 0f;
        float baseTiltXDeg = 0f;
        float baseScaleX = 1f;
        float pressOffset = 0f;
        boolean cameraConfigured = false;
        float lastAppliedTransY = Float.NaN;
        float lastAppliedRotX = Float.NaN;
        float lastAppliedScaleX = Float.NaN;
        float lastAppliedScaleY = Float.NaN;
        float lastAppliedElevPx = Float.NaN;
        private float lastTitleScale = Float.NaN;
        private float lastSubAlpha = Float.NaN;
        private float lastFootAlpha = Float.NaN;

        WalletPassCardView(
                MainActivity activity,
                WalletPassItem item,
                float exposedRatio,
                boolean heroMode,
                float radiusDp) {
            super(activity);
            this.a = activity;
            this.item = item;
            this.exposedRatio = Math.max(0.22f, Math.min(1.0f, exposedRatio));
            this.heroMode = heroMode;
            this.radiusPx = activity.dp(radiusDp);
            this.finishMode = resolveCardFinishMode(item.theme);
            setWillNotDraw(false);
            setClipChildren(true);
            setClipToPadding(true);

            if (Build.VERSION.SDK_INT >= 21) {
                setOutlineProvider(
                        new ViewOutlineProvider() {
                            @Override
                            public void getOutline(View view, Outline outline) {
                                if (view.getWidth() > 0 && view.getHeight() > 0) {
                                    outline.setRoundRect(
                                            0, 0, view.getWidth(), view.getHeight(), radiusPx);
                                }
                            }
                        });
                UiCompat.setClipToOutline(this, true);
            }

            borderPaint.setStyle(Paint.Style.STROKE);
            borderPaint.setStrokeWidth(
                    STATUS_GOLD.equals(item.statusKind) ? a.dp(1.35f) : Math.max(1f, a.dp(0.85f)));
            borderPaint.setColor(
                    STATUS_GOLD.equals(item.statusKind)
                            ? 0xE0FACC15
                            : (item.theme.lightInk ? 0x36FFFFFF : 0x1E0F172A));

            emblemStrokePaint.setStyle(Paint.Style.STROKE);
            emblemStrokePaint.setStrokeWidth(Math.max(1f, a.dp(0.85f)));
            emblemStrokePaint.setColor(item.theme.lightInk ? 0x62FFFFFF : 0x260F172A);
            emblemTextPaint.setTypeface(Typeface.create("sans-serif-black", Typeface.BOLD));
            emblemTextPaint.setColor(item.theme.ink);
            emblemTextPaint.setTextAlign(Paint.Align.CENTER);

            buildForegroundContent();
        }

        void setExposedRatio(float nextRatio) {
            if (heroMode) {
                this.exposedRatio = 1.0f;
                return;
            }
            float clamped = Math.max(0.22f, Math.min(1.0f, nextRatio));
            if (Math.abs(this.exposedRatio - clamped) < 0.008f) return;
            this.exposedRatio = clamped;
            syncExposureVisibility();
            if (finishMode == CARD_FINISH_BRAND && !item.emblemText.isEmpty()) {
                invalidate();
            }
        }

        float getExposedRatio() {
            return exposedRatio;
        }

        private void syncExposureVisibility() {
            if (titleView != null) {
                float sc = heroMode ? 1f : computeExposedHeaderScale(exposedRatio);
                if (Float.isNaN(lastTitleScale) || Math.abs(lastTitleScale - sc) > 0.004f) {
                    lastTitleScale = sc;
                    titleView.setPivotX(0f);
                    titleView.setPivotY(titleView.getHeight() * 0.5f);
                    titleView.setScaleX(sc);
                    titleView.setScaleY(sc);
                }
            }
            if (subtitleView != null) {
                float subAlpha =
                        heroMode
                                ? 0.92f
                                : Math.min(0.92f, Math.max(0f, (exposedRatio - 0.34f) / 0.24f));
                if (Float.isNaN(lastSubAlpha) || Math.abs(lastSubAlpha - subAlpha) > 0.006f) {
                    lastSubAlpha = subAlpha;
                    subtitleView.setAlpha(subAlpha);
                }
            }
            if (footerBlock != null) {
                float footAlpha =
                        heroMode ? 1f : Math.min(1f, Math.max(0f, (exposedRatio - 0.54f) / 0.26f));
                if (Float.isNaN(lastFootAlpha) || Math.abs(lastFootAlpha - footAlpha) > 0.006f) {
                    lastFootAlpha = footAlpha;
                    footerBlock.setAlpha(footAlpha);
                }
            }
        }

        private void buildForegroundContent() {
            LinearLayout root = a.vertical();
            root.setPadding(a.dp(18), a.dp(15), a.dp(16), a.dp(14));

            LinearLayout topRow = a.row();
            topRow.setGravity(Gravity.TOP);

            LinearLayout titleCol = a.vertical();
            titleView = a.text(item.title, 17.5f, item.theme.ink);
            titleView.setTypeface(null, Typeface.BOLD);
            titleView.setSingleLine(true);
            titleView.setEllipsize(TextUtils.TruncateAt.END);
            if (Build.VERSION.SDK_INT >= 21) {
                titleView.setLetterSpacing(-0.015f);
            }
            titleCol.addView(titleView, new LinearLayout.LayoutParams(-1, -2));

            if (!item.subtitle.isEmpty()) {
                subtitleView = a.text(item.subtitle, 11.4f, item.theme.subInk);
                subtitleView.setSingleLine(true);
                subtitleView.setEllipsize(TextUtils.TruncateAt.END);
                subtitleView.setPadding(0, a.dp(3f), 0, 0);
                titleCol.addView(subtitleView, new LinearLayout.LayoutParams(-1, -2));
            }
            LinearLayout.LayoutParams tcLp = new LinearLayout.LayoutParams(0, -2, 1f);
            tcLp.rightMargin = heroMode ? a.dp(42) : a.dp(10);
            topRow.addView(titleCol, tcLp);

            if (!item.statusText.isEmpty() && !heroMode) {
                topRow.addView(buildStatusPill(), new LinearLayout.LayoutParams(-2, -2));
            }
            root.addView(topRow, new LinearLayout.LayoutParams(-1, -2));

            View flexSpacer = new View(a);
            root.addView(flexSpacer, new LinearLayout.LayoutParams(-1, 0, 1f));

            LinearLayout footCol = a.vertical();
            if (heroMode && !item.statusText.isEmpty()) {
                LinearLayout heroStatusRow = a.row();
                heroStatusRow.setGravity(Gravity.CENTER_VERTICAL);
                heroStatusRow.addView(buildStatusPill(), new LinearLayout.LayoutParams(-2, -2));
                LinearLayout.LayoutParams hsLp = new LinearLayout.LayoutParams(-1, -2);
                hsLp.bottomMargin = a.dp(7);
                footCol.addView(heroStatusRow, hsLp);
            }
            if (!item.noteText.isEmpty() && heroMode) {
                TextView noteTv = a.text(item.noteText, 11.2f, item.theme.subInk);
                noteTv.setSingleLine(true);
                noteTv.setEllipsize(TextUtils.TruncateAt.END);
                LinearLayout.LayoutParams nlp = new LinearLayout.LayoutParams(-1, -2);
                nlp.bottomMargin = a.dp(6);
                footCol.addView(noteTv, nlp);
            }
            LinearLayout tagRow = a.row();
            tagRow.setGravity(Gravity.CENTER_VERTICAL);
            if (!item.primaryTag.isEmpty()) {
                tagRow.addView(buildCardMicroTag(item.primaryTag, true));
            }
            if (!item.secondaryTag.isEmpty()) {
                TextView secTag = buildCardMicroTag(item.secondaryTag, false);
                LinearLayout.LayoutParams slp = new LinearLayout.LayoutParams(-2, -2);
                if (!item.primaryTag.isEmpty()) slp.leftMargin = a.dp(6);
                tagRow.addView(secTag, slp);
            }
            View tagSpacer = new View(a);
            tagRow.addView(tagSpacer, new LinearLayout.LayoutParams(0, 1, 1f));
            if (!heroMode && !item.actionHint.isEmpty()) {
                TextView actTv = a.text("↗", 13.5f, MobileTheme.withAlpha(item.theme.ink, 0xCC));
                actTv.setTypeface(null, Typeface.BOLD);
                actTv.setSingleLine(true);
                tagRow.addView(actTv, new LinearLayout.LayoutParams(-2, -2));
            }
            footCol.addView(tagRow, new LinearLayout.LayoutParams(-1, -2));
            root.addView(footCol, new LinearLayout.LayoutParams(-1, -2));
            this.footerBlock = footCol;

            addView(root, new FrameLayout.LayoutParams(-1, -1));
            syncExposureVisibility();
        }

        private View buildStatusPill() {
            LinearLayout pill = a.row();
            pill.setGravity(Gravity.CENTER_VERTICAL);
            pill.setPadding(a.dp(8.5f), a.dp(3.5f), a.dp(8.5f), a.dp(3.5f));
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(a.dp(999f));
            if (STATUS_GOLD.equals(item.statusKind)) {
                bg.setColor(0xD80D1018);
                bg.setStroke(Math.max(1, a.dp(0.8f)), 0xB8FACC15);
                MobileIcons.IconView star =
                        MobileIcons.create(a, MobileIcons.IC_STAR, 10f, 0xFFFDE047);
                star.setFilled(true);
                LinearLayout.LayoutParams slp = new LinearLayout.LayoutParams(a.dp(10), a.dp(10));
                slp.rightMargin = a.dp(3.5f);
                pill.addView(star, slp);
                TextView tv = a.text(item.statusText, 10.6f, 0xFFFEF08A);
                tv.setTypeface(null, Typeface.BOLD);
                tv.setSingleLine(true);
                pill.addView(tv);
            } else if (STATUS_GREEN.equals(item.statusKind)) {
                bg.setColor(0xC2064E3B);
                bg.setStroke(Math.max(1, a.dp(0.75f)), 0x806EE7B7);
                View dot = new View(a);
                GradientDrawable dotBg = new GradientDrawable();
                dotBg.setShape(GradientDrawable.OVAL);
                dotBg.setColor(0xFF4ADE80);
                dot.setBackground(dotBg);
                LinearLayout.LayoutParams dlp =
                        new LinearLayout.LayoutParams(a.dp(5.5f), a.dp(5.5f));
                dlp.rightMargin = a.dp(4.5f);
                pill.addView(dot, dlp);
                TextView tv = a.text(item.statusText, 10.6f, 0xFFECFDF5);
                tv.setTypeface(null, Typeface.BOLD);
                tv.setSingleLine(true);
                pill.addView(tv);
            } else {
                bg.setColor(item.theme.lightInk ? 0x2A000000 : 0x140F172A);
                bg.setStroke(
                        Math.max(1, a.dp(0.65f)), item.theme.lightInk ? 0x36FFFFFF : 0x1E0F172A);
                TextView tv = a.text(item.statusText, 10.4f, item.theme.ink);
                tv.setTypeface(null, Typeface.BOLD);
                tv.setSingleLine(true);
                pill.addView(tv);
            }
            pill.setBackground(bg);
            return pill;
        }

        private TextView buildCardMicroTag(String text, boolean primary) {
            TextView tv = a.text(text, 10f, item.theme.ink);
            tv.setTypeface(null, primary ? Typeface.BOLD : Typeface.NORMAL);
            tv.setSingleLine(true);
            tv.setPadding(a.dp(8), a.dp(3), a.dp(8), a.dp(3));
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(a.dp(999f));
            if (primary) {
                bg.setColor(item.theme.lightInk ? 0x26000000 : 0x120F172A);
                bg.setStroke(
                        Math.max(1, a.dp(0.6f)), item.theme.lightInk ? 0x33FFFFFF : 0x1A0F172A);
            } else {
                bg.setColor(item.theme.lightInk ? 0x1FFFFFFF : 0x0E0F172A);
            }
            tv.setBackground(bg);
            return tv;
        }

        private Bitmap obtainCachedSurfaceBitmap(int w, int h) {
            String key =
                    finishMode
                            + ":"
                            + item.theme.paletteId
                            + ":"
                            + item.theme.motifKind
                            + ":"
                            + item.theme.monogram
                            + ":"
                            + w
                            + "x"
                            + h;
            Bitmap cached = WALLET_ART_CACHE.get(key);
            if (cached != null && !cached.isRecycled()) {
                return cached;
            }
            int bw = Math.max(1, Math.min(w, 720));
            int bh = Math.max(1, Math.round(bw * (h / (float) Math.max(1, w))));
            Bitmap bmp = Bitmap.createBitmap(bw, bh, Bitmap.Config.ARGB_8888);
            Canvas c = new Canvas(bmp);
            float sx = bw / (float) Math.max(1, w);
            float sy = bh / (float) Math.max(1, h);
            c.scale(sx, sy);
            renderSurfaceArtwork(c, w, h);
            WALLET_ART_CACHE.put(key, bmp);
            return bmp;
        }

        private void renderSurfaceArtwork(Canvas c, float w, float h) {
            Paint pArt = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.DITHER_FLAG);
            // Smooth iOS base gradient
            pArt.setShader(
                    new LinearGradient(
                            0f,
                            0f,
                            w * 0.92f,
                            h,
                            finishMode == CARD_FINISH_POSTER
                                    ? new int[] {item.theme.bgStart, item.theme.bgMid}
                                    : new int[] {
                                        item.theme.bgStart, item.theme.bgMid, item.theme.bgEnd
                                    },
                            finishMode == CARD_FINISH_POSTER
                                    ? new float[] {0f, 1f}
                                    : new float[] {0f, 0.55f, 1f},
                            Shader.TileMode.CLAMP));
            c.drawRect(0f, 0f, w, h, pArt);
            pArt.setShader(null);

            if (finishMode == CARD_FINISH_POSTER) {
                drawEditorialStudioPattern(c, w, h);
            } else {
                // Sleek Brand Card: quiet giant bottom-right glyph watermark (iOS 0.115 alpha)
                Paint wm = new Paint(Paint.ANTI_ALIAS_FLAG);
                wm.setTypeface(Typeface.create("sans-serif-black", Typeface.BOLD));
                wm.setColor(
                        MobileTheme.withAlpha(item.theme.ink, item.theme.lightInk ? 0x1D : 0x14));
                String mono = item.theme.monogram;
                wm.setTextSize(h * (mono.length() >= 3 ? 0.44f : 0.54f));
                float monoX = w * (mono.length() >= 3 ? 0.52f : 0.62f);
                c.drawText(mono, monoX, h * 0.90f, wm);

                // Subtle soft radial halo behind the brand stamp
                pArt.setColor(MobileTheme.withAlpha(item.theme.accentA, 0x26));
                c.drawCircle(w * 0.84f, h * 0.56f, h * 0.42f, pArt);
            }
        }

        /**
         * 11 iOS-inspired Editorial Print / Risograph Studio Patterns (matching {@code
         * MarcoWalletPosterPattern}: bold graphic Swiss geometry, clean negative space, zero cheap
         * credit-card clutter).
         */
        private void drawEditorialStudioPattern(Canvas canvas, float w, float h) {
            Paint mp = new Paint(Paint.ANTI_ALIAS_FLAG);
            RectF tr = new RectF();
            int pattern = Math.floorMod(item.theme.motifKind, 11);
            int accA = item.theme.accentA;
            int accB = item.theme.accentB;
            int inkSoft = MobileTheme.withAlpha(item.theme.ink, item.theme.lightInk ? 0x20 : 0x16);

            switch (pattern) {
                case 0: // Editorial Giant Monogram
                    mp.setTypeface(Typeface.create("sans-serif-black", Typeface.BOLD));
                    mp.setColor(inkSoft);
                    mp.setTextSize(h * 0.72f);
                    canvas.drawText(item.theme.monogram, w * 0.54f, h * 0.92f, mp);
                    mp.setColor(MobileTheme.withAlpha(accA, 0x44));
                    canvas.drawCircle(w * 0.88f, h * 0.24f, h * 0.14f, mp);
                    break;
                case 1: // Diagonal Studio Ribbon
                    canvas.save();
                    canvas.rotate(-24f, w * 0.72f, h * 0.55f);
                    mp.setColor(MobileTheme.withAlpha(accA, 0x42));
                    tr.set(w * 0.28f, h * 0.36f, w * 1.15f, h * 0.64f);
                    canvas.drawRoundRect(tr, a.dp(16f), a.dp(16f), mp);
                    mp.setColor(MobileTheme.withAlpha(accB, 0x36));
                    tr.set(w * 0.36f, h * 0.70f, w * 1.18f, h * 0.86f);
                    canvas.drawRoundRect(tr, a.dp(12f), a.dp(12f), mp);
                    canvas.restore();
                    break;
                case 2: // Studio Concentric Circles
                    mp.setColor(MobileTheme.withAlpha(accA, 0x3E));
                    canvas.drawCircle(w * 0.82f, h * 0.68f, h * 0.54f, mp);
                    mp.setColor(MobileTheme.withAlpha(accB, 0x38));
                    canvas.drawCircle(w * 0.66f, h * 0.82f, h * 0.34f, mp);
                    mp.setColor(inkSoft);
                    canvas.drawCircle(w * 0.84f, h * 0.66f, h * 0.18f, mp);
                    break;
                case 3: // Swiss Minimal Grid
                    mp.setStyle(Paint.Style.STROKE);
                    mp.setStrokeWidth(a.dp(1.2f));
                    mp.setColor(inkSoft);
                    for (int i = 1; i <= 4; i++) {
                        float gx = w * (0.48f + i * 0.12f);
                        canvas.drawLine(gx, 0f, gx, h, mp);
                    }
                    for (int j = 1; j <= 3; j++) {
                        float gy = h * (j * 0.28f);
                        canvas.drawLine(w * 0.48f, gy, w, gy, mp);
                    }
                    mp.setStyle(Paint.Style.FILL);
                    mp.setColor(MobileTheme.withAlpha(accA, 0x4C));
                    canvas.drawCircle(w * 0.72f, h * 0.56f, h * 0.22f, mp);
                    break;
                case 4: // Planetary Orbit
                    mp.setStyle(Paint.Style.STROKE);
                    mp.setStrokeWidth(a.dp(1.6f));
                    mp.setColor(MobileTheme.withAlpha(accA, 0x56));
                    canvas.drawCircle(w * 0.78f, h * 0.66f, h * 0.52f, mp);
                    mp.setColor(MobileTheme.withAlpha(accB, 0x4A));
                    canvas.drawCircle(w * 0.78f, h * 0.66f, h * 0.34f, mp);
                    mp.setStyle(Paint.Style.FILL);
                    mp.setColor(MobileTheme.withAlpha(item.theme.chipTint, 0xD0));
                    canvas.drawCircle(w * 0.59f, h * 0.46f, a.dp(7f), mp);
                    break;
                case 5: // Silk Waves
                    mp.setStyle(Paint.Style.STROKE);
                    mp.setStrokeWidth(a.dp(9f));
                    mp.setStrokeCap(Paint.Cap.ROUND);
                    for (int k = 0; k < 3; k++) {
                        Path wp = new Path();
                        float baseY = h * (0.44f + k * 0.20f);
                        wp.moveTo(w * 0.36f, baseY + a.dp(10f));
                        wp.cubicTo(
                                w * 0.54f,
                                baseY - a.dp(18f),
                                w * 0.76f,
                                baseY + a.dp(20f),
                                w * 1.04f,
                                baseY - a.dp(8f));
                        mp.setColor(MobileTheme.withAlpha(k % 2 == 0 ? accA : accB, 0x38 - k * 8));
                        canvas.drawPath(wp, mp);
                    }
                    break;
                case 6: // Soft Studio Arches
                    mp.setColor(MobileTheme.withAlpha(accA, 0x3C));
                    tr.set(w * 0.54f, h * 0.34f, w * 0.84f, h * 1.15f);
                    canvas.drawRoundRect(tr, w * 0.15f, w * 0.15f, mp);
                    mp.setColor(MobileTheme.withAlpha(accB, 0x36));
                    tr.set(w * 0.74f, h * 0.48f, w * 1.04f, h * 1.15f);
                    canvas.drawRoundRect(tr, w * 0.15f, w * 0.15f, mp);
                    break;
                case 7: // Organic Pebbles
                    mp.setColor(MobileTheme.withAlpha(accA, 0x3C));
                    canvas.save();
                    canvas.rotate(-14f, w * 0.74f, h * 0.62f);
                    tr.set(w * 0.52f, h * 0.36f, w * 0.96f, h * 0.88f);
                    canvas.drawOval(tr, mp);
                    canvas.restore();
                    mp.setColor(MobileTheme.withAlpha(accB, 0x42));
                    canvas.drawCircle(w * 0.84f, h * 0.42f, h * 0.16f, mp);
                    break;
                case 8: // Bauhaus Burst
                    mp.setColor(MobileTheme.withAlpha(accA, 0x36));
                    float cx = w * 0.82f;
                    float cy = h * 0.66f;
                    for (int ray = 0; ray < 6; ray++) {
                        canvas.save();
                        canvas.rotate(ray * 30f, cx, cy);
                        tr.set(cx - h * 0.52f, cy - a.dp(6f), cx + h * 0.52f, cy + a.dp(6f));
                        canvas.drawRoundRect(tr, a.dp(6f), a.dp(6f), mp);
                        canvas.restore();
                    }
                    break;
                case 9: // Paper Folds
                    Path fold1 = new Path();
                    fold1.moveTo(w * 0.52f, h);
                    fold1.lineTo(w * 0.78f, h * 0.22f);
                    fold1.lineTo(w, h);
                    fold1.close();
                    mp.setColor(MobileTheme.withAlpha(accA, 0x38));
                    canvas.drawPath(fold1, mp);
                    Path fold2 = new Path();
                    fold2.moveTo(w * 0.68f, h);
                    fold2.lineTo(w * 0.94f, h * 0.36f);
                    fold2.lineTo(w * 1.1f, h);
                    fold2.close();
                    mp.setColor(MobileTheme.withAlpha(accB, 0x3E));
                    canvas.drawPath(fold2, mp);
                    break;
                case 10: // Layered Studio Squares
                default:
                    float sq1 = h * 0.32f;
                    canvas.save();
                    canvas.rotate(14f, w * 0.68f, h * 0.62f);
                    mp.setColor(MobileTheme.withAlpha(accA, 0x40));
                    tr.set(w * 0.68f - sq1, h * 0.62f - sq1, w * 0.68f + sq1, h * 0.62f + sq1);
                    canvas.drawRoundRect(tr, a.dp(20f), a.dp(20f), mp);
                    canvas.restore();
                    float sq2 = h * 0.26f;
                    canvas.save();
                    canvas.rotate(-10f, w * 0.82f, h * 0.68f);
                    mp.setColor(MobileTheme.withAlpha(accB, 0x44));
                    tr.set(w * 0.82f - sq2, h * 0.68f - sq2, w * 0.82f + sq2, h * 0.68f + sq2);
                    canvas.drawRoundRect(tr, a.dp(18f), a.dp(18f), mp);
                    canvas.restore();
                    break;
            }
        }

        @Override
        protected void onSizeChanged(int w, int h, int oldw, int oldh) {
            super.onSizeChanged(w, h, oldw, oldh);
            if (w <= 0 || h <= 0) return;
            cardRect.set(0f, 0f, w, h);
            float half = borderPaint.getStrokeWidth() * 0.5f;
            insetRect.set(half, half, w - half, h - half);
            cachedSurfaceBmp = obtainCachedSurfaceBitmap(w, h);

            // Broad gentle iOS top-to-bottom lighting gradient (zero harsh bevel bars)
            sheenPaint.setShader(
                    new LinearGradient(
                            0f,
                            0f,
                            0f,
                            h,
                            new int[] {
                                item.theme.lightInk ? 0x24FFFFFF : 0x44FFFFFF,
                                0x06FFFFFF,
                                0x00000000,
                                0x1A000000
                            },
                            new float[] {0f, 0.28f, 0.65f, 1f},
                            Shader.TileMode.CLAMP));

            float embSize = a.dp(44f);
            emblemRect.set(
                    w - a.dp(60f), h - a.dp(82f), w - a.dp(60f) + embSize, h - a.dp(82f) + embSize);
            emblemFillPaint.setShader(
                    new LinearGradient(
                            emblemRect.left,
                            emblemRect.top,
                            emblemRect.right,
                            emblemRect.bottom,
                            item.theme.lightInk
                                    ? new int[] {0x44FFFFFF, 0x16FFFFFF}
                                    : new int[] {0xD4FFFFFF, 0x7AFFFFFF},
                            null,
                            Shader.TileMode.CLAMP));
            emblemTextPaint.setTextSize(a.dp(item.emblemText.length() > 2 ? 12f : 14.5f));
            Paint.FontMetrics fm = emblemTextPaint.getFontMetrics();
            cachedEmblemBaselineOffset = -(fm.ascent + fm.descent) * 0.5f;
        }

        @Override
        protected void onDraw(Canvas canvas) {
            if (cardRect.isEmpty()) return;

            if (cachedSurfaceBmp != null && !cachedSurfaceBmp.isRecycled()) {
                canvas.drawBitmap(cachedSurfaceBmp, null, cardRect, bitmapPaint);
            }
            canvas.drawRoundRect(cardRect, radiusPx, radiusPx, sheenPaint);

            // Raised glossy squircle brand stamp ONLY on Netdisk & Media Library Brand cards
            if (finishMode == CARD_FINISH_BRAND
                    && !item.emblemText.isEmpty()
                    && (heroMode || exposedRatio >= 0.52f)) {
                float eFrac =
                        heroMode ? 1f : Math.min(1f, Math.max(0f, (exposedRatio - 0.50f) / 0.26f));
                emblemFillPaint.setAlpha(Math.round(255 * eFrac));
                emblemStrokePaint.setAlpha(Math.round(145 * eFrac));
                emblemTextPaint.setAlpha(Math.round(245 * eFrac));
                float er = a.dp(13.5f);
                canvas.drawRoundRect(emblemRect, er, er, emblemFillPaint);
                canvas.drawRoundRect(emblemRect, er, er, emblemStrokePaint);
                float baseline = emblemRect.centerY() + cachedEmblemBaselineOffset;
                canvas.drawText(item.emblemText, emblemRect.centerX(), baseline, emblemTextPaint);
            }

            canvas.drawRoundRect(insetRect, radiusPx, radiusPx, borderPaint);
        }
    }

    // =========================================================================
    // 5. Full-Screen Interactive 3D Spring & Pinch Wallet Hub Controller
    // =========================================================================

    private static final class WalletHubController {
        private final MainActivity a;
        private final MobileRootShell shell;
        private final boolean overlayMode;
        private final Runnable onExternalMutated;
        private final MobileTheme.Palette p;

        final FrameLayout stageRoot;
        private final WalletDeckScrollView deckScroll;
        private final HorizontalScrollView groupChipScroll;
        private final LinearLayout groupChipRow;
        private final FrameLayout deckStackFrame;
        private final TextView headerTitleTv;
        private final TextView headerSubTv;
        private final FrameLayout headerSpreadPill;
        private final MobileIcons.IconView headerSpreadIcon;
        private final LinearLayout headerRightDynamic;
        private LinearLayout hudPill;
        private final TextView hudModeTv;
        private final TextView hudPctTv;
        private final LinearLayout scrubRail;
        private final FrameLayout bottomPillBar;
        private final View slidingLensView;
        private final MobileIcons.IconView[] bottomTabIcons = new MobileIcons.IconView[TAB_COUNT];
        private final FrameLayout popupStage;
        private boolean deckHardwareLayersActive = false;
        private int activePopupPanelW = 0;

        private final int cardW;
        private final int cardH;
        private final float cardRadiusDp;
        private final int minPitchPx;
        private final int maxPitchPx;
        private final int topSafePx;
        private final int botSafePx;
        private final int pillBarWidthPx;
        private final float pillSegmentWidthPx;

        private int section;
        private String activeSourceFilter = "__ALL__";
        private final List<ConfigLibrary.Entry> asyncSubEntries = new ArrayList<>();
        private boolean subsLoaded = false;
        private final List<WalletPassCardView> mountedCards = new ArrayList<>();
        private final List<WalletPassItem> mountedItems = new ArrayList<>();

        // 120fps Interactive Springs (Spread + Scroll Accordion Stretch + Fan Cascade + Pill Lens)
        private final ElasticSpring spreadSpring;
        private final ElasticSpring stretchSpring;
        private final ElasticSpring fanSpring;
        private final ElasticSpring lensSpring;
        private MotionLoop.Step physicsStep;
        private boolean pillDragging = false;
        private int pillHoverIdx = 0;
        private float pillDownX = 0f;
        private int lastPinchBucket = -1;
        private int lastScrubRailIdx = -1;
        private final Runnable hideHudRunnable;
        private float scrollVelocityPxPerSec = 0f;
        private long lastScrollSampleMs = 0L;
        private int renderedEngineEpoch = -1;
        private int renderedLoggedInDrives = -1;
        private int lastAppliedContainerHeight = -1;

        // Lifted Hero Card In-Place Flight & Pocket-Tuck Return State (1:1 SourceWallet.ets)
        private WalletPassCardView liftedDeckCardView;
        private int liftedStackPos = -1;
        private float liftedOriginY = 0f;
        private float liftedStartExposure = 1f;
        private float dragOffsetY = 0f;
        private boolean popupOpen = false;
        private boolean popupClosing = false;
        private View popupBackdropView;
        private LinearLayout popupDetailPanel;
        private FrameLayout popupFlyingHeroWrap;
        private WalletPassCardView popupFlyingHeroCard;
        private final ElasticSpring popupFlightSpring =
                ElasticSpring.materialSpatial(0f, 340f, 0.86f, 0.0012f);
        private final ElasticSpring pocketReturnSpring =
                ElasticSpring.materialSpatial(0f, 360f, 0.88f, 0.0012f);
        private float returningStartOffsetY = 0f;
        private float returningStartScale = 1f;
        private Runnable pendingAfterClose;
        private boolean closingOverlay = false;

        WalletHubController(
                final MainActivity activity,
                final MobileRootShell rootShell,
                int initialSection,
                boolean isOverlayMode,
                Runnable onMutated) {
            this.a = activity;
            this.shell = rootShell;
            this.overlayMode = isOverlayMode;
            this.onExternalMutated = onMutated;
            this.p = MobileTheme.of(activity);
            this.section = initialSection;
            this.pillHoverIdx = initialSection;

            int winW =
                    (rootShell != null && rootShell.getContentStageWidthPx() > 0)
                            ? rootShell.getContentStageWidthPx()
                            : Math.max(a.dp(320), a.windowWidth());
            this.cardW = Math.min(a.dp(432), Math.max(a.dp(288), winW - a.dp(32)));
            this.cardH = Math.max(a.dp(170), Math.round(cardW / 1.76f));
            this.cardRadiusDp =
                    Math.max(22f, Math.min(29f, (cardW / Math.max(1f, a.dp(1f))) * 0.082f));
            this.minPitchPx = a.dp(54f);
            this.maxPitchPx = cardH + a.dp(14f);
            this.topSafePx = Math.max(a.dp(14), a.statusBarHeight());
            this.botSafePx = Math.max(a.dp(8), a.navigationBarHeight());
            float winWDp = winW / Math.max(1f, a.getResources().getDisplayMetrics().density);
            this.pillBarWidthPx = a.dp(resolveCompactBottomBarWidthDp(Math.round(winWDp)));
            this.pillSegmentWidthPx = (pillBarWidthPx - a.dp(7)) / (float) TAB_COUNT;

            float initialSpread = readPersistedSpread(a);
            this.lastPinchBucket = spreadToModeBucket(initialSpread);
            // Material 3 Expressive & WWDC Fluid Interfaces spring calibration:
            // Critically damped stretchSpring (zeta = 1.0, tight 0.004px tolerance) guarantees
            // zero terminal snap and zero backward rubber rebound at the end of a fling.
            this.spreadSpring = ElasticSpring.materialSpatial(initialSpread, 320f, 0.88f, 0.0012f);
            this.stretchSpring = ElasticSpring.materialSpatial(0f, 300f, 1.0f, 0.004f);
            this.fanSpring = ElasticSpring.materialSpatial(1f, 260f, 0.88f, 0.0018f);
            this.lensSpring =
                    ElasticSpring.materialSpatial(
                            initialSection * pillSegmentWidthPx, 420f, 0.86f, 0.20f);

            this.hideHudRunnable =
                    () -> {
                        if (hudPill != null) {
                            hudPill.animate().alpha(0f).setDuration(180L).start();
                        }
                    };

            final int canvasColor = p.isDark ? 0xFF0A0C12 : 0xFFF2F4F9;
            stageRoot =
                    new FrameLayout(a) {
                        @Override
                        public void onWindowFocusChanged(boolean hasWindowFocus) {
                            super.onWindowFocusChanged(hasWindowFocus);
                            if (hasWindowFocus && !popupOpen && !closingOverlay) {
                                int curEpoch = a.engineEpoch;
                                int curDrives = NetdiskStore.loggedInCount(a);
                                if (curEpoch != renderedEngineEpoch
                                        || curDrives != renderedLoggedInDrives) {
                                    rebuildDeck(false);
                                }
                            }
                        }

                        @Override
                        protected void onDetachedFromWindow() {
                            super.onDetachedFromWindow();
                            stopPhysicsLoop();
                            a.ui.removeCallbacks(hideHudRunnable);
                            if (activeOverlayController == WalletHubController.this) {
                                activeOverlayController = null;
                            }
                            if (activeStandaloneController == WalletHubController.this) {
                                activeStandaloneController = null;
                            }
                        }
                    };
            stageRoot.setTag("mobile-standalone-wallet-hub");
            stageRoot.setBackgroundColor(canvasColor);
            stageRoot.setClickable(true);
            stageRoot.setClipChildren(false);
            stageRoot.setClipToPadding(false);

            // ==================== Layer 1: Full-Bleed Pinch & Spring Card Deck Scroll
            // ====================
            deckScroll = new WalletDeckScrollView(a);
            deckScroll.setVerticalScrollBarEnabled(false);
            deckScroll.setClipToPadding(false);
            deckScroll.setFillViewport(true);

            LinearLayout scrollCol = a.vertical();
            scrollCol.setGravity(Gravity.CENTER_HORIZONTAL);
            scrollCol.setClipChildren(false);
            scrollCol.setClipToPadding(false);
            scrollCol.setPadding(0, topSafePx + a.dp(66), 0, botSafePx + a.dp(84));

            groupChipScroll = new HorizontalScrollView(a);
            groupChipScroll.setHorizontalScrollBarEnabled(false);
            groupChipScroll.setClipToPadding(false);
            groupChipRow = a.row();
            groupChipRow.setGravity(Gravity.CENTER_VERTICAL);
            groupChipScroll.addView(groupChipRow);
            LinearLayout.LayoutParams gcsLp = new LinearLayout.LayoutParams(cardW, -2);
            gcsLp.bottomMargin = a.dp(14);
            scrollCol.addView(groupChipScroll, gcsLp);

            deckStackFrame = new FrameLayout(a);
            deckStackFrame.setTag("wallet-3d-stack-frame");
            deckStackFrame.setClipChildren(false);
            deckStackFrame.setClipToPadding(false);
            scrollCol.addView(
                    deckStackFrame, new LinearLayout.LayoutParams(cardW, cardH + a.dp(16)));

            deckScroll.addView(scrollCol, new ScrollView.LayoutParams(-1, -2));
            stageRoot.addView(deckScroll, new FrameLayout.LayoutParams(-1, -1));

            // ==================== Layer 2: Soft Top Mist + Floating Translucent Header
            // ====================
            LinearLayout topHeaderWrap = a.vertical();
            topHeaderWrap.setPadding(a.dp(16), topSafePx + a.dp(8), a.dp(16), a.dp(18));
            topHeaderWrap.setBackground(
                    new GradientDrawable(
                            GradientDrawable.Orientation.TOP_BOTTOM,
                            p.isDark
                                    ? new int[] {0xF50A0C12, 0xCC0A0C12, 0x000A0C12}
                                    : new int[] {0xF8F2F4F9, 0xD2F2F4F9, 0x00F2F4F9}));

            LinearLayout hdrRow = a.row();
            hdrRow.setGravity(Gravity.CENTER_VERTICAL);

            FrameLayout backBtn = new FrameLayout(a);
            backBtn.setTag("wallet-hub-back");
            backBtn.setContentDescription("返回");
            backBtn.setBackground(buildGlassCircleDrawable(p.isDark, a.dp(17f)));
            UiCompat.setElevation(backBtn, a.dp(2f));
            MobileIcons.IconView backIc =
                    MobileIcons.create(a, MobileIcons.IC_BACK, 16.5f, p.textPrimary);
            backIc.setStrokeWidthUnits(2.1f);
            backBtn.addView(
                    backIc, new FrameLayout.LayoutParams(a.dp(16.5f), a.dp(16.5f), Gravity.CENTER));
            MobileMotion.bindTactilePress(backBtn, 0.94f);
            backBtn.setOnClickListener(
                    v -> {
                        tickHaptic(v);
                        closeWalletHub();
                    });
            LinearLayout.LayoutParams bkLp = new LinearLayout.LayoutParams(a.dp(34), a.dp(34));
            bkLp.rightMargin = a.dp(10);
            hdrRow.addView(backBtn, bkLp);

            LinearLayout titleCol = a.vertical();
            headerTitleTv = a.text(WALLET_TAB_NAMES[section], 22f, p.textPrimary);
            headerTitleTv.setTypeface(null, Typeface.BOLD);
            headerTitleTv.setSingleLine(true);
            titleCol.addView(headerTitleTv);

            // Keep subtitle detached/hidden for clean gallery header (bold title only)
            headerSubTv = a.text("", 11f, p.textSecondary);
            headerSubTv.setTag("wallet-pack-subtitle");
            headerSubTv.setVisibility(View.GONE);
            hdrRow.addView(titleCol, new LinearLayout.LayoutParams(0, -2, 1f));

            // Right spacing toggle: clean vector icon button (zero overflowing text)
            headerSpreadPill = new FrameLayout(a);
            headerSpreadPill.setTag("wallet-spread-toggle");
            headerSpreadPill.setBackground(buildGlassCircleDrawable(p.isDark, a.dp(17f)));
            headerSpreadIcon =
                    MobileIcons.create(a, MobileIcons.IC_LAYOUT_CARDS, 15.5f, p.textPrimary);
            headerSpreadIcon.setStrokeWidthUnits(2.0f);
            headerSpreadPill.addView(
                    headerSpreadIcon,
                    new FrameLayout.LayoutParams(a.dp(15.5f), a.dp(15.5f), Gravity.CENTER));
            MobileMotion.bindTactilePress(headerSpreadPill, 0.94f);
            headerSpreadPill.setOnClickListener(
                    v -> {
                        tickHaptic(v);
                        cycleSpreadWithSpring();
                    });
            LinearLayout.LayoutParams spLp = new LinearLayout.LayoutParams(a.dp(34), a.dp(34));
            spLp.leftMargin = a.dp(6);
            spLp.rightMargin = a.dp(6);
            hdrRow.addView(headerSpreadPill, spLp);

            headerRightDynamic = a.row();
            headerRightDynamic.setGravity(Gravity.CENTER_VERTICAL);
            hdrRow.addView(headerRightDynamic, new LinearLayout.LayoutParams(-2, -2));

            topHeaderWrap.addView(hdrRow, new LinearLayout.LayoutParams(-1, -2));
            stageRoot.addView(topHeaderWrap, new FrameLayout.LayoutParams(-1, -2, Gravity.TOP));

            // ==================== Layer 3: Floating Pinch Spread HUD Pill ====================
            hudPill = a.row();
            hudPill.setTag("wallet-pinch-hud");
            hudPill.setGravity(Gravity.CENTER_VERTICAL);
            hudPill.setPadding(a.dp(14), a.dp(7), a.dp(14), a.dp(7));
            GradientDrawable hudBg = new GradientDrawable();
            hudBg.setColor(0xE0111520);
            hudBg.setCornerRadius(a.dp(999f));
            hudBg.setStroke(Math.max(1, a.dp(0.8f)), 0x42FFFFFF);
            hudPill.setBackground(hudBg);
            UiCompat.setElevation(hudPill, a.dp(8f));
            hudModeTv = a.text("层叠", 12.5f, Color.WHITE);
            hudModeTv.setTypeface(null, Typeface.BOLD);
            hudPill.addView(hudModeTv);
            hudPctTv = a.text("36%", 12f, 0xFFCBD5E1);
            LinearLayout.LayoutParams hpLp = new LinearLayout.LayoutParams(-2, -2);
            hpLp.leftMargin = a.dp(6);
            hudPill.addView(hudPctTv, hpLp);
            hudPill.setAlpha(0f);
            hudPill.setClickable(false);
            FrameLayout.LayoutParams hudFlp =
                    new FrameLayout.LayoutParams(-2, -2, Gravity.TOP | Gravity.CENTER_HORIZONTAL);
            hudFlp.topMargin = topSafePx + a.dp(62);
            stageRoot.addView(hudPill, hudFlp);

            // ==================== Layer 4: Right-Edge Quick-Scrub Index Rail ====================
            scrubRail = a.vertical();
            scrubRail.setTag("wallet-scrub-rail");
            scrubRail.setGravity(Gravity.CENTER_HORIZONTAL);
            scrubRail.setPadding(a.dp(1.5f), a.dp(5), a.dp(1.5f), a.dp(5));
            scrubRail.setAlpha(0.36f);
            GradientDrawable railBg = new GradientDrawable();
            railBg.setColor(p.isDark ? 0x66181C28 : 0x80FFFFFF);
            railBg.setCornerRadius(a.dp(9f));
            railBg.setStroke(MobileTheme.hairlinePx(a), p.isDark ? 0x22FFFFFF : 0x140F172A);
            scrubRail.setBackground(railBg);
            scrubRail.setOnTouchListener(
                    (v, ev) -> {
                        int count = scrubRail.getChildCount();
                        if (count <= 0) return false;
                        int act = ev.getActionMasked();
                        if (act == MotionEvent.ACTION_DOWN || act == MotionEvent.ACTION_MOVE) {
                            scrubRail.animate().cancel();
                            scrubRail.setAlpha(1f);
                            if (v.getParent() != null) {
                                v.getParent().requestDisallowInterceptTouchEvent(true);
                            }
                            float frac =
                                    Math.max(
                                            0f,
                                            Math.min(
                                                    0.999f,
                                                    ev.getY() / Math.max(1f, v.getHeight())));
                            int idx = Math.min(count - 1, Math.max(0, (int) (frac * count)));
                            Object mappedObj = scrubRail.getChildAt(idx).getTag();
                            int cardPos = mappedObj instanceof Integer ? (Integer) mappedObj : idx;
                            if (cardPos != lastScrubRailIdx) {
                                lastScrubRailIdx = cardPos;
                                tickHaptic(v);
                                int pitch =
                                        computeWalletPitchPx(
                                                minPitchPx, maxPitchPx, spreadSpring.value);
                                boolean pinTop =
                                        mountedItems.size() > 1
                                                && isActiveOrConnectedPass(mountedItems.get(0));
                                int leadExtra =
                                        (pinTop && cardPos > 0)
                                                ? Math.max(0, maxPitchPx - pitch)
                                                : 0;
                                deckScroll.smoothScrollTo(
                                        0, Math.max(0, cardPos * pitch + leadExtra - a.dp(14)));
                            }
                            return true;
                        }
                        if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                            lastScrubRailIdx = -1;
                            scrubRail.animate().alpha(0.36f).setDuration(260L).start();
                            return true;
                        }
                        return false;
                    });
            FrameLayout.LayoutParams railLp =
                    new FrameLayout.LayoutParams(-2, -2, Gravity.END | Gravity.CENTER_VERTICAL);
            railLp.rightMargin = a.dp(2);
            stageRoot.addView(scrubRail, railLp);

            // ==================== Layer 5: Compact iOS-Proportioned Floating Tab Capsule
            // ====================
            View bottomMist = new View(a);
            bottomMist.setClickable(false);
            bottomMist.setBackground(
                    new GradientDrawable(
                            GradientDrawable.Orientation.BOTTOM_TOP,
                            p.isDark
                                    ? new int[] {0xEA0A0C12, 0x990A0C12, 0x000A0C12}
                                    : new int[] {0xF2F2F4F9, 0xA8F2F4F9, 0x00F2F4F9}));
            stageRoot.addView(
                    bottomMist,
                    new FrameLayout.LayoutParams(-1, botSafePx + a.dp(70), Gravity.BOTTOM));

            int barHeightPx = a.dp(resolveCompactBottomBarHeightDp());
            int barPadPx = a.dp(3.5f);
            int lensHeightPx = barHeightPx - barPadPx * 2;

            bottomPillBar = new FrameLayout(a);
            bottomPillBar.setTag("wallet-tab-bar");
            bottomPillBar.setPadding(barPadPx, barPadPx, barPadPx, barPadPx);
            GradientDrawable pillBg = new GradientDrawable();
            pillBg.setColor(p.isDark ? 0xEB141925 : 0xF0FFFFFF);
            pillBg.setCornerRadius(barHeightPx * 0.5f);
            pillBg.setStroke(Math.max(1, a.dp(0.75f)), p.isDark ? 0x33FFFFFF : 0x1E0F172A);
            bottomPillBar.setBackground(pillBg);
            UiCompat.setElevation(bottomPillBar, a.dp(9f));

            slidingLensView = new View(a);
            styleSlidingLens(false);
            bottomPillBar.addView(
                    slidingLensView,
                    new FrameLayout.LayoutParams(
                            Math.round(pillSegmentWidthPx),
                            lensHeightPx,
                            Gravity.START | Gravity.CENTER_VERTICAL));
            slidingLensView.setTranslationX(lensSpring.value);

            LinearLayout segLabelsRow = a.row();
            segLabelsRow.setGravity(Gravity.CENTER_VERTICAL);
            // Keep tab icons strictly ABOVE slidingLensView in HWUI Z-order so the lens NEVER
            // occludes icons!
            UiCompat.setElevation(segLabelsRow, a.dp(3f));
            if (Build.VERSION.SDK_INT >= 21) {
                segLabelsRow.setTranslationZ(a.dp(3f));
            }
            int[] tabIconIds = {
                MobileIcons.IC_SWITCH_SOURCE,
                MobileIcons.IC_LIVE,
                MobileIcons.IC_NETDISK,
                MobileIcons.IC_FOLDER
            };
            for (int i = 0; i < TAB_COUNT; i++) {
                FrameLayout tabSlot = new FrameLayout(a);
                tabSlot.setTag("wallet-tab:" + i);
                tabSlot.setContentDescription(WALLET_TAB_NAMES[i]);
                MobileIcons.IconView ic =
                        MobileIcons.create(a, tabIconIds[i], 19f, p.textSecondary);
                ic.setStrokeWidthUnits(2.0f);
                tabSlot.addView(
                        ic, new FrameLayout.LayoutParams(a.dp(19f), a.dp(19f), Gravity.CENTER));
                bottomTabIcons[i] = ic;
                segLabelsRow.addView(tabSlot, new LinearLayout.LayoutParams(0, lensHeightPx, 1f));
            }
            bottomPillBar.addView(segLabelsRow, new FrameLayout.LayoutParams(-1, lensHeightPx));
            syncBottomPillTextColors();
            bindBottomPillTouch();

            FrameLayout.LayoutParams bpLp =
                    new FrameLayout.LayoutParams(
                            pillBarWidthPx,
                            barHeightPx,
                            Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
            bpLp.bottomMargin = botSafePx + a.dp(10);
            stageRoot.addView(bottomPillBar, bpLp);

            // ==================== Layer 6: Lifted In-Place Hero Card & Concentric Detail Popup
            // ====================
            popupStage = new FrameLayout(a);
            popupStage.setTag("wallet-lifted-popup-stage");
            popupStage.setVisibility(View.GONE);
            popupStage.setClipChildren(false);
            popupStage.setClipToPadding(false);
            stageRoot.addView(popupStage, new FrameLayout.LayoutParams(-1, -1));

            syncSpreadPillText(spreadSpring.value);
            loadSavedSubscriptionsAsync();
            rebuildHeaderActions();
            rebuildDeck(true);
        }

        boolean isAttached() {
            return UiCompat.isAttached(stageRoot);
        }

        boolean hasOpenPopup() {
            return popupOpen && !popupClosing;
        }

        boolean onBackPressed() {
            if (popupOpen) {
                if (!popupClosing) {
                    closeLiftedCardPopup(null);
                }
                return true;
            }
            if (overlayMode) {
                closeWalletHub();
                return true;
            }
            return false;
        }

        void mountIntoOverlay(FrameLayout shellRoot) {
            shellRoot.addView(stageRoot, new FrameLayout.LayoutParams(-1, -1));
            UiCompat.setElevation(stageRoot, a.dp(40f));
            if (!MobileMotion.isReduced(a)) {
                stageRoot.setAlpha(0f);
                stageRoot.setTranslationY(a.dp(24f));
                stageRoot
                        .animate()
                        .alpha(1f)
                        .translationY(0f)
                        .setDuration(260L)
                        .setInterpolator(MotionTokens.createDecelerateInterpolator())
                        .start();
            }
        }

        private void closeWalletHub() {
            if (popupOpen && !popupClosing) {
                closeLiftedCardPopup(this::performActualHubExit);
                return;
            }
            performActualHubExit();
        }

        private void performActualHubExit() {
            if (closingOverlay) return;
            if (!overlayMode) {
                a.onBackPressed();
                return;
            }
            closingOverlay = true;
            stopPhysicsLoop();
            if (MobileMotion.isReduced(a) || stageRoot.getParent() == null) {
                detachOverlayNow();
                return;
            }
            stageRoot
                    .animate()
                    .alpha(0f)
                    .translationY(a.dp(22f))
                    .setDuration(190L)
                    .setInterpolator(MotionTokens.createDecelerateInterpolator())
                    .withEndAction(this::detachOverlayNow)
                    .start();
        }

        private void detachOverlayNow() {
            if (stageRoot.getParent() instanceof ViewGroup) {
                ((ViewGroup) stageRoot.getParent()).removeView(stageRoot);
            }
            if (activeOverlayController == this) {
                activeOverlayController = null;
            }
            if (shell != null) {
                shell.refreshDynamicPill(false);
            }
            if (onExternalMutated != null) {
                onExternalMutated.run();
            }
        }

        private GradientDrawable buildGlassCircleDrawable(boolean dark, float radiusPx) {
            GradientDrawable gd = new GradientDrawable();
            gd.setColor(dark ? 0xD2181C28 : 0xE6FFFFFF);
            gd.setCornerRadius(radiusPx);
            gd.setStroke(Math.max(1, a.dp(0.75f)), dark ? 0x38FFFFFF : 0x1E0F172A);
            return gd;
        }

        private GradientDrawable buildGlassCapsuleDrawable(boolean dark) {
            GradientDrawable gd = new GradientDrawable();
            gd.setColor(dark ? 0xCC1A1F2E : 0xE6FFFFFF);
            gd.setCornerRadius(a.dp(999f));
            gd.setStroke(Math.max(1, a.dp(0.75f)), dark ? 0x36FFFFFF : 0x1C0F172A);
            return gd;
        }

        private void styleSlidingLens(boolean dragging) {
            GradientDrawable gd = new GradientDrawable();
            gd.setColor(
                    dragging
                            ? (p.isDark ? 0xF533415C : 0xFFEFF4FC)
                            : (p.isDark ? 0xF0283349 : 0xFFF1F5F9));
            gd.setCornerRadius(a.dp(18.5f));
            gd.setStroke(
                    Math.max(1, a.dp(dragging ? 1.0f : 0.7f)),
                    dragging
                            ? (p.isDark ? 0x9993C5FD : 0x662563EB)
                            : (p.isDark ? 0x45FFFFFF : 0x1F0F172A));
            slidingLensView.setBackground(gd);
            // Zero elevation on lens so it strictly renders behind segLabelsRow!
            UiCompat.setElevation(slidingLensView, 0f);
            if (Build.VERSION.SDK_INT >= 21) {
                slidingLensView.setTranslationZ(0f);
            }
        }

        private void syncBottomPillTextColors() {
            int highlight = pillDragging ? pillHoverIdx : section;
            int activeColor = p.isDark ? 0xFFFFFFFF : p.accent;
            int idleColor = p.isDark ? 0xFF94A3B8 : 0xFF64748B;
            for (int i = 0; i < TAB_COUNT; i++) {
                boolean sel = (i == highlight);
                MobileIcons.IconView ic = bottomTabIcons[i];
                if (ic == null) continue;
                ic.setTint(sel ? activeColor : idleColor);
                ic.setStrokeWidthUnits(sel ? 2.25f : 1.9f);
                float sc = sel ? 1.08f : 1.0f;
                ic.setScaleX(sc);
                ic.setScaleY(sc);
            }
        }

        private void bindBottomPillTouch() {
            bottomPillBar.setOnTouchListener(
                    (v, ev) -> {
                        float innerW = pillBarWidthPx - a.dp(8);
                        float localX = Math.max(0f, Math.min(innerW, ev.getX() - a.dp(4)));
                        int targetIdx =
                                Math.min(
                                        TAB_COUNT - 1,
                                        Math.max(
                                                0,
                                                (int) (localX / Math.max(1f, pillSegmentWidthPx))));
                        int act = ev.getActionMasked();
                        if (act == MotionEvent.ACTION_DOWN) {
                            pillDownX = localX;
                            pillHoverIdx = targetIdx;
                            syncBottomPillTextColors();
                            return true;
                        }
                        if (act == MotionEvent.ACTION_MOVE) {
                            if (!pillDragging && Math.abs(localX - pillDownX) > a.dp(5)) {
                                pillDragging = true;
                                styleSlidingLens(true);
                                slidingLensView.setScaleX(1.05f);
                                slidingLensView.setScaleY(1.06f);
                                if (v.getParent() != null) {
                                    v.getParent().requestDisallowInterceptTouchEvent(true);
                                }
                            }
                            if (pillDragging) {
                                float maxLensX = Math.max(0f, innerW - pillSegmentWidthPx);
                                float liveX =
                                        Math.max(
                                                0f,
                                                Math.min(
                                                        maxLensX,
                                                        localX - pillSegmentWidthPx * 0.5f));
                                lensSpring.snap(liveX);
                                slidingLensView.setTranslationX(liveX);
                                if (targetIdx != pillHoverIdx) {
                                    pillHoverIdx = targetIdx;
                                    tickHaptic(v);
                                    switchSection(targetIdx, false);
                                }
                            }
                            return true;
                        }
                        if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                            boolean wasDragging = pillDragging;
                            pillDragging = false;
                            styleSlidingLens(false);
                            slidingLensView.setScaleX(1f);
                            slidingLensView.setScaleY(1f);
                            if (!wasDragging && targetIdx != section) {
                                tickHaptic(v);
                            }
                            switchSection(targetIdx, true);
                            return true;
                        }
                        return false;
                    });
        }

        void switchSection(int nextIdx, boolean snapLensToSlot) {
            int clamped = Math.max(0, Math.min(TAB_COUNT - 1, nextIdx));
            pillHoverIdx = clamped;
            boolean changed = (section != clamped);
            section = clamped;
            activeWalletTab = clamped;
            if (snapLensToSlot) {
                float targetX = clamped * pillSegmentWidthPx;
                if (MobileMotion.isReduced(a)) {
                    lensSpring.snap(targetX);
                    slidingLensView.setTranslationX(targetX);
                } else {
                    lensSpring.target(targetX);
                    ensurePhysicsLoop();
                }
            }
            syncBottomPillTextColors();
            if (changed) {
                if (popupOpen) {
                    forceResetPopupImmediate();
                }
                activeSourceFilter = "__ALL__";
                stretchSpring.snap(0f);
                headerTitleTv.setText(WALLET_TAB_NAMES[section]);
                rebuildHeaderActions();
                deckScroll.scrollTo(0, 0);
                rebuildDeck(true);
            }
        }

        private void rebuildHeaderActions() {
            headerRightDynamic.removeAllViews();
            if (section == TAB_NETDISK) {
                FrameLayout searchCircle = new FrameLayout(a);
                searchCircle.setTag("wallet-netdisk-search");
                searchCircle.setContentDescription("聚合盘搜");
                searchCircle.setBackground(buildGlassCircleDrawable(p.isDark, a.dp(17f)));
                MobileIcons.IconView sIc =
                        MobileIcons.create(a, MobileIcons.IC_SEARCH, 15.5f, p.textPrimary);
                sIc.setStrokeWidthUnits(2.0f);
                searchCircle.addView(
                        sIc,
                        new FrameLayout.LayoutParams(a.dp(15.5f), a.dp(15.5f), Gravity.CENTER));
                MobileMotion.bindTactilePress(searchCircle, 0.94f);
                searchCircle.setOnClickListener(
                        v -> {
                            tickHaptic(v);
                            closeWalletHub();
                            MobileRootShell.openSearch(a, "");
                        });
                LinearLayout.LayoutParams scLp = new LinearLayout.LayoutParams(a.dp(34), a.dp(34));
                scLp.rightMargin = a.dp(6);
                headerRightDynamic.addView(searchCircle, scLp);
            }
            FrameLayout addCircle = new FrameLayout(a);
            addCircle.setTag("wallet-quick-add");
            addCircle.setContentDescription(section == TAB_NETDISK ? "一键同步网盘凭据" : "添加卡片");
            GradientDrawable ab = new GradientDrawable();
            ab.setColor(p.accent);
            ab.setCornerRadius(a.dp(17f));
            addCircle.setBackground(ab);
            UiCompat.setElevation(addCircle, a.dp(3f));
            MobileIcons.IconView pIc =
                    MobileIcons.create(
                            a,
                            section == TAB_NETDISK ? MobileIcons.IC_REFRESH : MobileIcons.IC_PLUS,
                            16f,
                            p.accentOnFill);
            pIc.setStrokeWidthUnits(2.2f);
            addCircle.addView(
                    pIc, new FrameLayout.LayoutParams(a.dp(16), a.dp(16), Gravity.CENTER));
            MobileMotion.bindTactilePress(addCircle, 0.94f);
            addCircle.setOnClickListener(
                    v -> {
                        tickHaptic(v);
                        if (section == TAB_SUBSCRIPTIONS) {
                            UiWidgets.showMobileImportDialog(a);
                        } else if (section == TAB_LIVE) {
                            SourceController.showLiveImportDialog(a);
                        } else if (section == TAB_NETDISK) {
                            syncAllNetdiskCookies(a, () -> rebuildDeck(false));
                        } else {
                            showAddMediaLibrarySheet(a, () -> rebuildDeck(false));
                        }
                    });
            headerRightDynamic.addView(
                    addCircle, new LinearLayout.LayoutParams(a.dp(34), a.dp(34)));
        }

        private void syncSpreadPillText(float spreadVal) {
            int pct = Math.round(clampContinuousSpread(spreadVal) * 100f);
            String mode = continuousSpreadLabel(spreadVal);
            int bucket = spreadToModeBucket(spreadVal);
            if (headerSpreadIcon != null) {
                int iconId =
                        bucket == SPREAD_COMPACT
                                ? MobileIcons.IC_FOLDER
                                : (bucket == SPREAD_EXPANDED
                                        ? MobileIcons.IC_LAYOUT_LIST
                                        : MobileIcons.IC_LAYOUT_CARDS);
                headerSpreadIcon.setIcon(iconId);
            }
            if (headerSpreadPill != null) {
                headerSpreadPill.setContentDescription("卡片排列：" + mode + " (" + pct + "%)");
            }
            if (hudModeTv != null) hudModeTv.setText(mode);
            if (hudPctTv != null) hudPctTv.setText(pct + "%");
        }

        private void flashSpreadHud(float spreadVal) {
            syncSpreadPillText(spreadVal);
            a.ui.removeCallbacks(hideHudRunnable);
            hudPill.animate().cancel();
            hudPill.setAlpha(1f);
            a.ui.postDelayed(hideHudRunnable, 850L);
        }

        private void cycleSpreadWithSpring() {
            float next = nextCycledSpread(spreadSpring.target);
            persistContinuousSpread(a, next);
            flashSpreadHud(next);
            if (MobileMotion.isReduced(a)) {
                spreadSpring.snap(next);
                applyLiveDeckTransforms(true);
            } else {
                spreadSpring.target(next);
                ensurePhysicsLoop();
            }
        }

        private void setActiveDeckHardwareLayers(boolean enabled) {
            if (deckHardwareLayersActive == enabled) return;
            deckHardwareLayersActive = enabled;
            int layer = enabled ? View.LAYER_TYPE_HARDWARE : View.LAYER_TYPE_NONE;
            for (int i = 0; i < mountedCards.size(); i++) {
                WalletPassCardView cv = mountedCards.get(i);
                if (cv == null) continue;
                if (enabled && cv.getVisibility() != View.VISIBLE) continue;
                if (cv.getLayerType() != layer) {
                    cv.setLayerType(layer, null);
                }
            }
        }

        private void ensurePhysicsLoop() {
            if (physicsStep != null) return;
            setActiveDeckHardwareLayers(true);
            physicsStep =
                    dt -> {
                        if (!UiCompat.isAttached(stageRoot)) {
                            setActiveDeckHardwareLayers(false);
                            physicsStep = null;
                            return false;
                        }
                        if (!deckScroll.isPullingOverscroll()) {
                            if (deckScroll.isFingerDragging()
                                    && Math.abs(scrollVelocityPxPerSec) > 1f) {
                                long sinceScroll = SystemClock.uptimeMillis() - lastScrollSampleMs;
                                if (sinceScroll > 36L) {
                                    scrollVelocityPxPerSec *= (float) Math.exp(-dt * 20f);
                                    if (Math.abs(scrollVelocityPxPerSec) < 10f) {
                                        scrollVelocityPxPerSec = 0f;
                                    }
                                }
                                float smoothed =
                                        computeScrollVelocityStretchPx(
                                                Math.max(0f, stretchSpring.target),
                                                Math.abs(scrollVelocityPxPerSec),
                                                a.dp(7.5f),
                                                dt);
                                stretchSpring.target(smoothed);
                            } else {
                                scrollVelocityPxPerSec = 0f;
                                if (Math.abs(stretchSpring.target) > 0.002f) {
                                    stretchSpring.target(0f);
                                }
                            }
                        }

                        boolean mSpread = spreadSpring.step(dt);
                        boolean mStretch = stretchSpring.step(dt);
                        boolean mFan = fanSpring.step(dt);
                        boolean mLens = lensSpring.step(dt);
                        boolean mPopup = popupOpen && !popupClosing && popupFlightSpring.step(dt);
                        boolean mReturn = popupClosing && pocketReturnSpring.step(dt);

                        if (mSpread) {
                            syncSpreadPillText(spreadSpring.value);
                        }
                        if (mLens) {
                            slidingLensView.setTranslationX(lensSpring.value);
                        }
                        if (mReturn && !mSpread && !mStretch && !mFan) {
                            // O(1) fast path during pocket-return: update ONLY the returning card!
                            applySingleReturningCardTransform();
                        } else if (mSpread || mStretch || mFan || mReturn) {
                            // Never force requestLayout() per frame during smooth spring motion;
                            // update container height only on threshold or settle.
                            applyLiveDeckTransforms(false);
                        }
                        if (mPopup) {
                            applyLivePopupTransforms();
                        }
                        if (popupClosing && !mReturn) {
                            finishPocketReturnCleanup();
                        }

                        boolean keepAlive =
                                spreadSpring.isMoving()
                                        || stretchSpring.isMoving()
                                        || (deckScroll.isFingerDragging()
                                                && Math.abs(scrollVelocityPxPerSec) > 1f)
                                        || fanSpring.isMoving()
                                        || lensSpring.isMoving()
                                        || (popupOpen
                                                && !popupClosing
                                                && popupFlightSpring.isMoving())
                                        || (popupClosing && pocketReturnSpring.isMoving());
                        if (!keepAlive) {
                            boolean needHeightSync =
                                    Math.abs(
                                                    lastAppliedContainerHeight
                                                            - (cardH
                                                                    + Math.max(
                                                                                    0,
                                                                                    mountedCards
                                                                                                    .size()
                                                                                            - 1)
                                                                            * computeWalletPitchPx(
                                                                                    minPitchPx,
                                                                                    maxPitchPx,
                                                                                    clampContinuousSpread(
                                                                                            spreadSpring
                                                                                                    .value))
                                                                    + a.dp(24)))
                                            >= a.dp(4);
                            applyLiveDeckTransforms(needHeightSync);
                            if (popupOpen && !popupClosing) {
                                applyLivePopupTransforms();
                                if (popupFlyingHeroWrap != null) {
                                    popupFlyingHeroWrap.setLayerType(View.LAYER_TYPE_NONE, null);
                                }
                                if (popupDetailPanel != null) {
                                    popupDetailPanel.setLayerType(View.LAYER_TYPE_NONE, null);
                                }
                            }
                            setActiveDeckHardwareLayers(false);
                            physicsStep = null;
                        }
                        return keepAlive;
                    };
            MotionLoop.add(physicsStep);
        }

        private void stopPhysicsLoop() {
            if (physicsStep != null) {
                MotionLoop.remove(physicsStep);
                physicsStep = null;
            }
            setActiveDeckHardwareLayers(false);
        }

        private void applySingleReturningCardTransform() {
            WalletPassCardView cv = liftedDeckCardView;
            if (cv == null) return;
            float retT = pocketReturnSpring.value;
            float targetTy = cv.baseSlotY + returningStartOffsetY * retT;
            float liveSc = 1f + (returningStartScale - 1f) * retT;
            float targetSx = cv.baseScaleX + (liveSc - cv.baseScaleX) * retT;
            float targetSy = 1f + (liveSc - 1f) * retT;
            cv.lastAppliedTransY = targetTy;
            cv.setTranslationY(targetTy);
            cv.lastAppliedScaleX = targetSx;
            cv.setScaleX(targetSx);
            cv.lastAppliedScaleY = targetSy;
            cv.setScaleY(targetSy);
        }

        private void applyLiveDeckTransforms(boolean updateContainerHeight) {
            int n = mountedCards.size();
            if (n == 0) return;
            float sp = clampContinuousSpread(spreadSpring.value);
            int pitchPx = computeWalletPitchPx(minPitchPx, maxPitchPx, sp);
            float ratio = Math.min(1.0f, (float) pitchPx / Math.max(1, cardH));
            float stretchPx = stretchSpring.value;
            float fanProg = fanSpring.value;
            float density = a.getResources().getDisplayMetrics().density;

            int scrollY = deckScroll != null ? deckScroll.getScrollY() : 0;
            int scrollH =
                    (deckScroll != null && deckScroll.getHeight() > 0)
                            ? deckScroll.getHeight()
                            : a.windowHeight();
            int deckTop =
                    (deckStackFrame != null && deckStackFrame.getTop() > 0)
                            ? deckStackFrame.getTop()
                            : (topSafePx + a.dp(66));
            float localScrollTop = Math.max(0f, scrollY - deckTop);
            float focalIndex = pitchPx > 0 ? (localScrollTop / (float) pitchPx) : 0f;
            float cullBuffer = cardH + a.dp(96);
            float visMinY = (scrollY - deckTop) - cullBuffer;
            float visMaxY = (scrollY - deckTop) + scrollH + cullBuffer;
            float compactFactor = Math.max(0f, 1.0f - sp);
            boolean pinFirstOnTopLayer =
                    n > 1
                            && !mountedItems.isEmpty()
                            && isActiveOrConnectedPass(mountedItems.get(0));

            for (int pos = 0; pos < n; pos++) {
                WalletPassCardView cv = mountedCards.get(pos);
                boolean isTopPinnedHero = pinFirstOnTopLayer && (pos == 0);
                boolean isFullExposed = isTopPinnedHero || (pos == n - 1);
                boolean isLifted = (cv == liftedDeckCardView);

                // Inline zero-allocation stack pose math (zero GC pressure at 120Hz!)
                int depthFromFront = isTopPinnedHero ? 0 : Math.max(0, (n - 1) - pos);
                float depthClamped = Math.min(6f, depthFromFront);
                float poseScaleX =
                        isTopPinnedHero
                                ? 1.0f
                                : Math.max(
                                        0.955f,
                                        1.0f - depthClamped * (0.0045f + 0.003f * compactFactor));
                float poseShadowY = isTopPinnedHero ? 10f : Math.max(4f, 8f - depthClamped * 0.55f);

                float slotY =
                        computeDeckCardSlotY(
                                pos,
                                n,
                                pinFirstOnTopLayer,
                                focalIndex,
                                pitchPx,
                                maxPitchPx,
                                stretchPx,
                                fanProg);
                cv.baseSlotY = slotY;
                cv.baseTiltXDeg = 0f;
                cv.baseScaleX = poseScaleX;

                float targetTy;
                float targetSx;
                float targetSy;
                if (popupClosing && isLifted) {
                    float retT = pocketReturnSpring.value;
                    targetTy = slotY + returningStartOffsetY * retT;
                    float liveSc = 1f + (returningStartScale - 1f) * retT;
                    targetSx = poseScaleX + (liveSc - poseScaleX) * retT;
                    targetSy = 1f + (liveSc - 1f) * retT;
                } else {
                    float pressSc = 1f - 0.010f * cv.pressOffset;
                    targetTy = slotY;
                    targetSx = poseScaleX * pressSc;
                    targetSy = pressSc;
                }

                // Always keep translationY & elevation synchronized BEFORE viewport culling so an
                // off-screen card un-hidden during steady scrolling NEVER pops up at a stale Y!
                if (Float.isNaN(cv.lastAppliedTransY)
                        || Math.abs(cv.lastAppliedTransY - targetTy) > 0.05f) {
                    cv.lastAppliedTransY = targetTy;
                    cv.setTranslationY(targetTy);
                }
                float targetElev =
                        isTopPinnedHero ? a.dp(15f) : a.dp(4f + Math.min(9.5f, pos * 0.18f));
                if (Float.isNaN(cv.lastAppliedElevPx)
                        || Math.abs(cv.lastAppliedElevPx - targetElev) > 0.25f) {
                    cv.lastAppliedElevPx = targetElev;
                    UiCompat.setElevation(cv, targetElev);
                }

                boolean inViewport = isLifted || ((slotY + cardH) >= visMinY && slotY <= visMaxY);
                if (!inViewport) {
                    if (cv.getVisibility() == View.VISIBLE) {
                        cv.setVisibility(View.INVISIBLE);
                    }
                    continue;
                }
                if (!popupOpen || !isLifted) {
                    if (cv.getVisibility() != View.VISIBLE) {
                        cv.setVisibility(View.VISIBLE);
                    }
                }
                if (deckHardwareLayersActive && cv.getLayerType() != View.LAYER_TYPE_HARDWARE) {
                    cv.setLayerType(View.LAYER_TYPE_HARDWARE, null);
                }

                cv.setExposedRatio(isFullExposed ? 1.0f : ratio);

                if (!cv.cameraConfigured) {
                    cv.cameraConfigured = true;
                    cv.setCameraDistance(1150f * density * density);
                    cv.setPivotX(cardW * 0.5f);
                    cv.setPivotY(0f);
                }

                if (Float.isNaN(cv.lastAppliedScaleX)
                        || Math.abs(cv.lastAppliedScaleX - targetSx) > 0.0008f) {
                    cv.lastAppliedScaleX = targetSx;
                    cv.setScaleX(targetSx);
                }
                if (Float.isNaN(cv.lastAppliedScaleY)
                        || Math.abs(cv.lastAppliedScaleY - targetSy) > 0.0008f) {
                    cv.lastAppliedScaleY = targetSy;
                    cv.setScaleY(targetSy);
                }
            }

            if (updateContainerHeight) {
                int pinnedExtraH = pinFirstOnTopLayer ? Math.max(0, maxPitchPx - pitchPx) : 0;
                int desiredH = cardH + Math.max(0, n - 1) * pitchPx + pinnedExtraH + a.dp(24);
                if (desiredH != lastAppliedContainerHeight) {
                    ViewGroup.LayoutParams lp = deckStackFrame.getLayoutParams();
                    if (lp != null && Math.abs(lp.height - desiredH) >= 2) {
                        lastAppliedContainerHeight = desiredH;
                        lp.height = desiredH;
                        deckStackFrame.setLayoutParams(lp);
                    }
                }
            }
        }

        private void syncDeckViewportCullingOnly() {
            int n = mountedCards.size();
            if (n == 0 || deckScroll == null) return;
            int scrollY = deckScroll.getScrollY();
            int scrollH = deckScroll.getHeight() > 0 ? deckScroll.getHeight() : a.windowHeight();
            int deckTop =
                    (deckStackFrame != null && deckStackFrame.getTop() > 0)
                            ? deckStackFrame.getTop()
                            : (topSafePx + a.dp(66));
            float cullBuffer = cardH + a.dp(96);
            float visMinY = (scrollY - deckTop) - cullBuffer;
            float visMaxY = (scrollY - deckTop) + scrollH + cullBuffer;
            float sp = clampContinuousSpread(spreadSpring.value);
            int pitchPx = computeWalletPitchPx(minPitchPx, maxPitchPx, sp);
            float ratio = Math.min(1.0f, (float) pitchPx / Math.max(1, cardH));
            boolean pinFirstOnTopLayer =
                    n > 1
                            && !mountedItems.isEmpty()
                            && isActiveOrConnectedPass(mountedItems.get(0));
            for (int pos = 0; pos < n; pos++) {
                WalletPassCardView cv = mountedCards.get(pos);
                if (cv == liftedDeckCardView) continue;
                boolean vis = (cv.baseSlotY + cardH) >= visMinY && cv.baseSlotY <= visMaxY;
                int want = vis ? View.VISIBLE : View.INVISIBLE;
                if (vis) {
                    boolean isFullExposed = (pinFirstOnTopLayer && pos == 0) || (pos == n - 1);
                    cv.setExposedRatio(isFullExposed ? 1.0f : ratio);
                    if (Math.abs(cv.getTranslationY() - cv.baseSlotY) > 0.05f) {
                        cv.lastAppliedTransY = cv.baseSlotY;
                        cv.setTranslationY(cv.baseSlotY);
                    }
                    if (Math.abs(cv.getScaleX() - cv.baseScaleX) > 0.0008f) {
                        cv.lastAppliedScaleX = cv.baseScaleX;
                        cv.setScaleX(cv.baseScaleX);
                    }
                }
                if (cv.getVisibility() != want) {
                    cv.setVisibility(want);
                }
            }
        }

        private void onFingerDragVelocity(float vyPxPerSec) {
            if (MobileMotion.isReduced(a)) return;
            long nowMs = SystemClock.uptimeMillis();
            long dtMs =
                    lastScrollSampleMs > 0L
                            ? Math.max(4L, Math.min(40L, nowMs - lastScrollSampleMs))
                            : 8L;
            lastScrollSampleMs = nowMs;
            float absVy = Math.min(6500f, Math.abs(vyPxPerSec));
            scrollVelocityPxPerSec = scrollVelocityPxPerSec * 0.52f + absVy * 0.48f;
            float targetStretch =
                    computeScrollVelocityStretchPx(
                            Math.max(0f, stretchSpring.target),
                            scrollVelocityPxPerSec,
                            a.dp(7.5f),
                            dtMs / 1000f);
            stretchSpring.target(targetStretch);
            ensurePhysicsLoop();
        }

        private void reloadSavedSubscriptionsAndRebuild() {
            if (a.configStore == null) {
                rebuildDeck(false);
                if (onExternalMutated != null) onExternalMutated.run();
                return;
            }
            final ConfigLibrary lib = new ConfigLibrary(a.configStore.directory);
            a.worker.execute(
                    () -> {
                        try {
                            final List<ConfigLibrary.Entry> disk = lib.entries();
                            a.ui.post(
                                    () -> {
                                        if (a.isFinishing() || !UiCompat.isAttached(stageRoot)) {
                                            return;
                                        }
                                        asyncSubEntries.clear();
                                        asyncSubEntries.addAll(disk);
                                        subsLoaded = true;
                                        if (popupOpen && !popupClosing) {
                                            closeLiftedCardPopup(
                                                    () -> {
                                                        rebuildDeck(false);
                                                        if (onExternalMutated != null)
                                                            onExternalMutated.run();
                                                    });
                                        } else {
                                            rebuildDeck(false);
                                            if (onExternalMutated != null) onExternalMutated.run();
                                        }
                                    });
                        } catch (Exception ignored) {
                        }
                    });
        }

        private void loadSavedSubscriptionsAsync() {
            if (a.configStore == null) {
                subsLoaded = true;
                return;
            }
            final ConfigLibrary lib = new ConfigLibrary(a.configStore.directory);
            List<ConfigLibrary.Entry> warm = lib.peekCachedEntries();
            if (warm != null) {
                asyncSubEntries.clear();
                asyncSubEntries.addAll(warm);
                subsLoaded = true;
                return;
            }
            a.worker.execute(
                    () -> {
                        try {
                            final List<ConfigLibrary.Entry> disk = lib.entries();
                            a.ui.post(
                                    () -> {
                                        if (a.isFinishing() || !UiCompat.isAttached(stageRoot)) {
                                            return;
                                        }
                                        asyncSubEntries.clear();
                                        asyncSubEntries.addAll(disk);
                                        subsLoaded = true;
                                        if (section == TAB_SUBSCRIPTIONS && !popupOpen) {
                                            rebuildDeck(false);
                                        }
                                    });
                        } catch (Exception ignored) {
                        }
                    });
        }

        void rebuildDeck(boolean animateFanEntrance) {
            if (a.isFinishing()) return;
            final Runnable refreshCallback =
                    () -> {
                        rebuildDeck(false);
                        if (onExternalMutated != null) onExternalMutated.run();
                    };

            List<WalletPassItem> items;
            rebuildFilterChipsRow();
            switch (section) {
                case TAB_LIVE:
                    items = buildLiveDeckItems(refreshCallback);
                    break;
                case TAB_NETDISK:
                    items = buildNetdiskDeckItems(refreshCallback);
                    break;
                case TAB_MEDIA_LIBRARY:
                    items = buildMediaLibraryDeckItems(refreshCallback);
                    break;
                case TAB_SUBSCRIPTIONS:
                default:
                    items = buildSubscriptionAndSourcesDeckItems(refreshCallback);
                    break;
            }

            deckStackFrame.removeAllViews();
            mountedCards.clear();
            mountedItems.clear();
            mountedItems.addAll(items);
            renderedEngineEpoch = a.engineEpoch;
            renderedLoggedInDrives = NetdiskStore.loggedInCount(a);
            lastAppliedContainerHeight = -1;

            int n = items.size();
            float sp = clampContinuousSpread(spreadSpring.value);
            int pitchPx = computeWalletPitchPx(minPitchPx, maxPitchPx, sp);
            float ratio = Math.min(1.0f, (float) pitchPx / Math.max(1, cardH));
            boolean pinFirstOnTopLayer = n > 1 && isActiveOrConnectedPass(items.get(0));

            for (int pos = 0; pos < n; pos++) {
                final int cardIdx = pos;
                final WalletPassItem pass = items.get(pos);
                boolean isFullExposed = (pinFirstOnTopLayer && pos == 0) || (pos == n - 1);
                final WalletPassCardView cv =
                        new WalletPassCardView(
                                a, pass, isFullExposed ? 1.0f : ratio, false, cardRadiusDp);
                cv.setTag("wallet-pass:" + pass.id);
                bindCardSpringTouch(cv, cardIdx, pass);
                FrameLayout.LayoutParams lp =
                        new FrameLayout.LayoutParams(
                                cardW, cardH, Gravity.TOP | Gravity.CENTER_HORIZONTAL);
                deckStackFrame.addView(cv, lp);
                mountedCards.add(cv);
            }
            if (pinFirstOnTopLayer && !mountedCards.isEmpty()) {
                mountedCards.get(0).bringToFront();
            }

            rebuildScrubRail(items);

            if (animateFanEntrance && n > 1 && !MobileMotion.isReduced(a)) {
                fanSpring.snap(0.26f);
                fanSpring.target(1.0f);
                applyLiveDeckTransforms(true);
                ensurePhysicsLoop();
            } else {
                fanSpring.snap(1.0f);
                applyLiveDeckTransforms(true);
            }
        }

        private void rebuildFilterChipsRow() {
            groupChipRow.removeAllViews();
            if (section != TAB_SUBSCRIPTIONS || a.config == null || a.config.sites == null) {
                groupChipScroll.setVisibility(View.GONE);
                return;
            }
            List<Cms.Site> availSites = collectAvailableVodSites();
            int subAndDepotCount =
                    asyncSubEntries.size()
                            + ((a.config.depots != null && a.config.depots.length() > 1)
                                    ? a.config.depots.length()
                                    : 0);
            if (availSites.size() <= 1 && subAndDepotCount <= 1) {
                groupChipScroll.setVisibility(View.GONE);
                return;
            }
            groupChipScroll.setVisibility(View.VISIBLE);
            Set<String> groups = new LinkedHashSet<>();
            for (Cms.Site s : availSites) {
                String g = SourcePicker.siteGroup(s);
                if (g != null && !g.trim().isEmpty()) {
                    groups.add(g.trim());
                }
            }
            addFilterChip("__ALL__", "全部源卡");
            if (subAndDepotCount >= 1 && availSites.size() > 1) {
                addFilterChip("__DEPOTS__", "仅订阅仓");
                addFilterChip("__SITES__", "各个站点 (" + availSites.size() + ")");
            }
            for (String g : groups) {
                addFilterChip("grp:" + g, g);
            }
        }

        private void addFilterChip(final String filterKey, String label) {
            boolean sel = filterKey.equals(activeSourceFilter);
            TextView chip = a.text(label, 12.2f, sel ? Color.WHITE : p.textPrimary);
            chip.setTypeface(null, sel ? Typeface.BOLD : Typeface.NORMAL);
            chip.setSingleLine(true);
            chip.setPadding(a.dp(13), a.dp(6.5f), a.dp(13), a.dp(6.5f));
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(a.dp(999f));
            if (sel) {
                bg.setColor(0xFF2563EB);
            } else {
                bg.setColor(p.isDark ? 0xFF1A1F2D : 0xFFFFFFFF);
                bg.setStroke(MobileTheme.hairlinePx(a), p.isDark ? 0x28FFFFFF : 0x160F172A);
            }
            chip.setBackground(bg);
            MobileMotion.bindTactilePress(chip, 0.96f);
            chip.setOnClickListener(
                    v -> {
                        if (filterKey.equals(activeSourceFilter)) return;
                        activeSourceFilter = filterKey;
                        tickHaptic(v);
                        deckScroll.scrollTo(0, 0);
                        rebuildDeck(true);
                    });
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
            lp.rightMargin = a.dp(7);
            groupChipRow.addView(chip, lp);
        }

        private void rebuildScrubRail(List<WalletPassItem> items) {
            scrubRail.removeAllViews();
            int n = items.size();
            if (n < 10) {
                scrubRail.setVisibility(View.GONE);
                return;
            }
            scrubRail.setVisibility(View.VISIBLE);
            int maxDots = Math.min(14, n);
            for (int i = 0; i < maxDots; i++) {
                int cardPos = (maxDots == n) ? i : Math.round(i * (n - 1f) / (maxDots - 1f));
                WalletPassItem item = items.get(cardPos);
                String lbl = railInitial(!item.emblemText.isEmpty() ? item.emblemText : item.title);
                TextView dot = a.text(lbl, 8.8f, p.textSecondary);
                dot.setTypeface(null, Typeface.BOLD);
                dot.setGravity(Gravity.CENTER);
                dot.setSingleLine(true);
                dot.setTag(Integer.valueOf(cardPos));
                scrubRail.addView(dot, new LinearLayout.LayoutParams(a.dp(14), a.dp(13.5f)));
            }
        }

        private void bindCardSpringTouch(
                final WalletPassCardView cv, final int stackPos, final WalletPassItem pass) {
            final int slop = ViewConfiguration.get(a).getScaledTouchSlop();
            final float[] downXY = new float[2];
            final boolean[] cancelled = {false};
            final boolean[] highlighted = {false};
            final Runnable armSubtleHighlight =
                    () -> {
                        if (cancelled[0] || deckScroll.isPinching() || popupOpen) return;
                        highlighted[0] = true;
                        cv.animate().cancel();
                        cv.animate()
                                .scaleX(cv.baseScaleX * 0.99f)
                                .scaleY(0.99f)
                                .setDuration(95L)
                                .setInterpolator(MotionTokens.createDecelerateInterpolator())
                                .start();
                    };
            cv.setClickable(true);
            cv.setOnTouchListener(
                    (v, ev) -> {
                        if (deckScroll.isPinching() || popupOpen) {
                            a.ui.removeCallbacks(armSubtleHighlight);
                            if (highlighted[0]) {
                                highlighted[0] = false;
                                cv.animate().cancel();
                                cv.setScaleX(cv.baseScaleX);
                                cv.setScaleY(1f);
                            }
                            return false;
                        }
                        int act = ev.getActionMasked();
                        if (act == MotionEvent.ACTION_DOWN) {
                            downXY[0] = ev.getRawX();
                            downXY[1] = ev.getRawY();
                            cancelled[0] = false;
                            highlighted[0] = false;
                            // Zero immediate transform jump on touch-down (matches iOS Wallet):
                            // wait 65ms before subtle 0.99 inner highlight so scrolling never
                            // jitters.
                            a.ui.removeCallbacks(armSubtleHighlight);
                            if (!MobileMotion.isReduced(a)) {
                                a.ui.postDelayed(armSubtleHighlight, 65L);
                            }
                            return true;
                        }
                        if (act == MotionEvent.ACTION_MOVE) {
                            if (!cancelled[0]
                                    && Math.hypot(
                                                    ev.getRawX() - downXY[0],
                                                    ev.getRawY() - downXY[1])
                                            > slop) {
                                cancelled[0] = true;
                                a.ui.removeCallbacks(armSubtleHighlight);
                                if (highlighted[0]) {
                                    highlighted[0] = false;
                                    cv.animate().cancel();
                                    cv.animate()
                                            .scaleX(cv.baseScaleX)
                                            .scaleY(1f)
                                            .setDuration(110L)
                                            .start();
                                }
                            }
                            return true;
                        }
                        if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                            a.ui.removeCallbacks(armSubtleHighlight);
                            boolean fireTap =
                                    act == MotionEvent.ACTION_UP
                                            && !cancelled[0]
                                            && !deckScroll.isPinching();
                            if (highlighted[0]) {
                                highlighted[0] = false;
                                cv.animate().cancel();
                                cv.animate()
                                        .scaleX(cv.baseScaleX)
                                        .scaleY(1f)
                                        .setDuration(120L)
                                        .start();
                            }
                            if (fireTap) {
                                tickHaptic(cv);
                                if (pass.directTapOverride != null) {
                                    pass.directTapOverride.run();
                                } else {
                                    openLiftedCardPopup(cv, stackPos);
                                }
                            }
                            return true;
                        }
                        return false;
                    });
        }

        // ==================== In-Place 3D Hero Card Lift & Pocket-Tuck Popup ====================

        private int popupTopYPx() {
            int sh = stageRoot.getHeight() > a.dp(200) ? stageRoot.getHeight() : a.windowHeight();
            return Math.max(topSafePx + a.dp(14), Math.round(sh * 0.075f));
        }

        private int heroTargetYPx() {
            return popupTopYPx() + a.dp(12);
        }

        private void openLiftedCardPopup(final WalletPassCardView inDeckCard, int stackPos) {
            if (popupOpen || inDeckCard == null) return;
            int[] stageLoc = new int[2];
            int[] cardLoc = new int[2];
            stageRoot.getLocationOnScreen(stageLoc);
            inDeckCard.getLocationOnScreen(cardLoc);
            float measuredOriginY = cardLoc[1] - stageLoc[1];
            int sh = stageRoot.getHeight() > a.dp(200) ? stageRoot.getHeight() : a.windowHeight();
            if (measuredOriginY < -cardH || measuredOriginY > sh) {
                measuredOriginY =
                        topSafePx + a.dp(74) + inDeckCard.baseSlotY - deckScroll.getScrollY();
            }

            this.liftedDeckCardView = inDeckCard;
            this.liftedStackPos = stackPos;
            this.liftedOriginY = measuredOriginY;
            this.liftedStartExposure = inDeckCard.getExposedRatio();
            this.dragOffsetY = 0f;
            this.popupOpen = true;
            this.popupClosing = false;

            inDeckCard.setAlpha(0f);
            inDeckCard.setVisibility(View.INVISIBLE);

            popupStage.removeAllViews();
            popupStage.setVisibility(View.VISIBLE);

            // Layer A: Full-screen frosted/dimmed backdrop
            popupBackdropView = new View(a);
            popupBackdropView.setBackgroundColor(p.isDark ? 0xCC050811 : 0xC4E4EAF4);
            popupBackdropView.setAlpha(0f);
            popupBackdropView.setOnClickListener(v -> closeLiftedCardPopup(null));
            popupStage.addView(popupBackdropView, new FrameLayout.LayoutParams(-1, -1));

            // Layer B: Concentric 34dp Rounded Detail Panel blooming behind the Flying Hero Card
            int stageW =
                    stageRoot.getWidth() > 0
                            ? stageRoot.getWidth()
                            : Math.max(a.dp(320), a.windowWidth());
            PopupPanelMetrics panelMetrics =
                    computePopupPanelMetrics(stageW, cardW, a.dp(12), a.dp(12), a.dp(2));
            int panelW = panelMetrics.panelW;
            int panelPadH = panelMetrics.panelPadH;
            int scrollSideInset = panelMetrics.scrollSideInset;
            int detailContentW = panelMetrics.contentW;
            this.activePopupPanelW = panelW;
            popupDetailPanel = a.vertical();
            popupDetailPanel.setGravity(Gravity.CENTER_HORIZONTAL);
            popupDetailPanel.setPadding(panelPadH, a.dp(8), panelPadH, a.dp(14));
            GradientDrawable panelBg = new GradientDrawable();
            panelBg.setColor(p.isDark ? 0xF5131722 : 0xFAF6F8FC);
            panelBg.setCornerRadius(a.dp(34f));
            panelBg.setStroke(Math.max(1, a.dp(0.9f)), p.isDark ? 0x36FFFFFF : 0x220F172A);
            popupDetailPanel.setBackground(panelBg);
            UiCompat.setElevation(popupDetailPanel, a.dp(22f));

            View grabber = new View(a);
            GradientDrawable gBg = new GradientDrawable();
            gBg.setColor(p.isDark ? 0x42FFFFFF : 0x280F172A);
            gBg.setCornerRadius(a.dp(2f));
            grabber.setBackground(gBg);
            LinearLayout.LayoutParams gLp = new LinearLayout.LayoutParams(a.dp(36), a.dp(4));
            gLp.bottomMargin = a.dp(4);
            popupDetailPanel.addView(grabber, gLp);

            // Reserved card slot directly behind the flying Hero Card
            View heroSlotSpacer = new View(a);
            popupDetailPanel.addView(
                    heroSlotSpacer, new LinearLayout.LayoutParams(detailContentW, cardH));

            int maxDetailH = Math.max(a.dp(190), Math.round(sh * 0.85f - cardH - a.dp(44)));
            final PopupDetailScrollView detailScroll = new PopupDetailScrollView(a, maxDetailH);
            detailScroll.setVerticalScrollBarEnabled(false);

            LinearLayout detailInnerCol = a.vertical();
            detailInnerCol.setGravity(Gravity.CENTER_HORIZONTAL);
            detailInnerCol.setPadding(scrollSideInset, a.dp(12), scrollSideInset, a.dp(10));

            // 4 Quick-Action Tiles Row (1:1 SourceWallet.ets actionTile)
            final WalletPassItem pass = inDeckCard.item;
            if (!pass.quickTiles.isEmpty()) {
                LinearLayout tilesRow = a.row();
                tilesRow.setGravity(Gravity.CENTER_VERTICAL);
                for (int ti = 0; ti < pass.quickTiles.size(); ti++) {
                    final QuickTileSpec qt = pass.quickTiles.get(ti);
                    View tile = buildQuickActionTile(qt);
                    LinearLayout.LayoutParams tLp = new LinearLayout.LayoutParams(0, -2, 1f);
                    if (ti + 1 < pass.quickTiles.size()) tLp.rightMargin = a.dp(8);
                    tilesRow.addView(tile, tLp);
                }
                LinearLayout.LayoutParams trLp = new LinearLayout.LayoutParams(-1, -2);
                trLp.bottomMargin = a.dp(12);
                detailInnerCol.addView(tilesRow, trLp);
            }

            // Grouped Card Body populated by domain-specific builder
            if (pass.bodyBuilder != null) {
                LinearLayout bodyCard = a.vertical();
                bodyCard.setPadding(a.dp(16), a.dp(15), a.dp(16), a.dp(15));
                GradientDrawable bcBg = new GradientDrawable();
                bcBg.setColor(p.isDark ? 0xFF1D2231 : 0xFFFFFFFF);
                bcBg.setCornerRadius(a.dp(24f));
                bcBg.setStroke(MobileTheme.hairlinePx(a), p.isDark ? 0x28FFFFFF : 0x140F172A);
                bodyCard.setBackground(bcBg);
                pass.bodyBuilder.populate(
                        bodyCard,
                        () -> closeLiftedCardPopup(null),
                        () -> {
                            rebuildDeck(false);
                            if (onExternalMutated != null) onExternalMutated.run();
                        });
                detailInnerCol.addView(bodyCard, new LinearLayout.LayoutParams(-1, -2));
            }

            detailScroll.addView(detailInnerCol, new ScrollView.LayoutParams(-1, -2));
            popupDetailPanel.addView(detailScroll, new LinearLayout.LayoutParams(-1, -2));

            FrameLayout.LayoutParams pdpLp =
                    new FrameLayout.LayoutParams(
                            panelW, -2, Gravity.TOP | Gravity.CENTER_HORIZONTAL);
            pdpLp.topMargin = popupTopYPx();
            popupStage.addView(popupDetailPanel, pdpLp);

            // Layer C: Independent Physical Flying 3D Hero Card + Top-Right Concentric "✕" Pill
            popupFlyingHeroWrap = new FrameLayout(a);
            popupFlyingHeroWrap.setClipChildren(false);
            popupFlyingHeroWrap.setClipToPadding(false);
            UiCompat.setElevation(popupFlyingHeroWrap, a.dp(28f));

            popupFlyingHeroCard =
                    new WalletPassCardView(a, pass, liftedStartExposure, true, cardRadiusDp);
            popupFlyingHeroWrap.addView(
                    popupFlyingHeroCard, new FrameLayout.LayoutParams(cardW, cardH));

            FrameLayout closeHit = new FrameLayout(a);
            closeHit.setTag("wallet-popup-close");
            closeHit.setContentDescription("收回卡片");
            FrameLayout closeCircle = new FrameLayout(a);
            GradientDrawable ccBg = new GradientDrawable();
            ccBg.setColor(0x8810141E);
            ccBg.setCornerRadius(a.dp(15f));
            ccBg.setStroke(Math.max(1, a.dp(0.8f)), 0x55FFFFFF);
            closeCircle.setBackground(ccBg);
            MobileIcons.IconView xIc =
                    MobileIcons.create(a, MobileIcons.IC_CLOSE, 13.5f, 0xFFF8FAFC);
            xIc.setStrokeWidthUnits(2.2f);
            closeCircle.addView(
                    xIc, new FrameLayout.LayoutParams(a.dp(13.5f), a.dp(13.5f), Gravity.CENTER));
            closeHit.addView(
                    closeCircle, new FrameLayout.LayoutParams(a.dp(30), a.dp(30), Gravity.CENTER));
            MobileMotion.bindTactilePress(closeHit, 0.92f);
            closeHit.setOnClickListener(
                    v -> {
                        tickHaptic(v);
                        closeLiftedCardPopup(null);
                    });
            FrameLayout.LayoutParams chLp =
                    new FrameLayout.LayoutParams(a.dp(44), a.dp(44), Gravity.TOP | Gravity.END);
            chLp.topMargin = a.dp(4);
            chLp.rightMargin = a.dp(4);
            popupFlyingHeroWrap.addView(closeHit, chLp);

            bindPopupPullDownGesture(popupFlyingHeroCard, detailScroll);

            FrameLayout.LayoutParams fhwLp =
                    new FrameLayout.LayoutParams(
                            cardW, cardH, Gravity.TOP | Gravity.CENTER_HORIZONTAL);
            fhwLp.topMargin = heroTargetYPx();
            popupStage.addView(popupFlyingHeroWrap, fhwLp);

            if (MobileMotion.isReduced(a)) {
                popupFlightSpring.snap(1f);
                applyLivePopupTransforms();
            } else {
                popupFlyingHeroWrap.setLayerType(View.LAYER_TYPE_HARDWARE, null);
                popupDetailPanel.setLayerType(View.LAYER_TYPE_HARDWARE, null);
                popupFlightSpring.snap(0f);
                applyLivePopupTransforms();
                popupFlightSpring.target(1f);
                ensurePhysicsLoop();
            }
        }

        private View buildQuickActionTile(final QuickTileSpec qt) {
            LinearLayout tile = a.vertical();
            tile.setGravity(Gravity.CENTER);
            tile.setPadding(a.dp(4), a.dp(9), a.dp(4), a.dp(9));
            tile.setMinimumHeight(a.dp(62));
            GradientDrawable bg = new GradientDrawable();
            bg.setColor(p.isDark ? 0xFF1D2231 : 0xFFFFFFFF);
            bg.setCornerRadius(a.dp(16f));
            bg.setStroke(MobileTheme.hairlinePx(a), p.isDark ? 0x24FFFFFF : 0x120F172A);
            tile.setBackground(bg);

            MobileIcons.IconView ic = MobileIcons.create(a, qt.iconId, 18.5f, qt.tintColor);
            ic.setStrokeWidthUnits(2.0f);
            LinearLayout.LayoutParams icLp =
                    new LinearLayout.LayoutParams(a.dp(18.5f), a.dp(18.5f));
            icLp.bottomMargin = a.dp(5);
            tile.addView(ic, icLp);

            int lblColor = qt.tintColor == 0xFFE11D48 ? 0xFFE11D48 : p.textPrimary;
            TextView lbl = a.text(qt.label, 11f, lblColor);
            lbl.setTypeface(null, Typeface.BOLD);
            lbl.setSingleLine(true);
            lbl.setEllipsize(TextUtils.TruncateAt.END);
            lbl.setGravity(Gravity.CENTER);
            tile.addView(lbl, new LinearLayout.LayoutParams(-1, -2));

            if (qt.disabled) {
                tile.setAlpha(0.42f);
                tile.setEnabled(false);
            } else {
                MobileMotion.bindTactilePress(tile, 0.95f);
                tile.setOnClickListener(
                        v -> {
                            tickHaptic(v);
                            if (qt.keepPopupOpen) {
                                if (qt.onTap != null) qt.onTap.run();
                            } else {
                                closeLiftedCardPopup(qt.onTap);
                            }
                        });
            }
            return tile;
        }

        private void bindPopupPullDownGesture(
                final View heroCardSurface, final PopupDetailScrollView detailScroll) {
            final int slop = ViewConfiguration.get(a).getScaledTouchSlop();
            final float[] downY = {0f};
            final boolean[] dragging = {false};
            final VelocityTracker[] vt = {null};

            View.OnTouchListener heroDragListener =
                    (v, ev) -> {
                        if (popupClosing) return true;
                        int act = ev.getActionMasked();
                        if (act == MotionEvent.ACTION_DOWN) {
                            downY[0] = ev.getRawY();
                            dragging[0] = false;
                            if (vt[0] != null) vt[0].recycle();
                            vt[0] = VelocityTracker.obtain();
                            vt[0].addMovement(ev);
                            return true;
                        }
                        if (vt[0] != null) vt[0].addMovement(ev);
                        if (act == MotionEvent.ACTION_MOVE) {
                            float dy = ev.getRawY() - downY[0];
                            if (!dragging[0] && dy > slop) {
                                dragging[0] = true;
                            }
                            if (dragging[0]) {
                                dragOffsetY = Math.max(0f, dy);
                                applyLivePopupTransforms();
                            }
                            return true;
                        }
                        if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                            float vy = 0f;
                            if (vt[0] != null) {
                                vt[0].computeCurrentVelocity(1000, 6000f);
                                vy = vt[0].getYVelocity();
                                vt[0].recycle();
                                vt[0] = null;
                            }
                            if (dragging[0]) {
                                finishInteractivePopupDrag(vy);
                            } else if (act == MotionEvent.ACTION_UP
                                    && Math.abs(ev.getRawY() - downY[0]) <= slop) {
                                tickHaptic(v);
                                closeLiftedCardPopup(null);
                            }
                            dragging[0] = false;
                            return true;
                        }
                        return false;
                    };
            heroCardSurface.setOnTouchListener(heroDragListener);
            detailScroll.pullDownCallback =
                    new PopupDetailScrollView.PullDownCallback() {
                        @Override
                        public void onPull(float offsetPx) {
                            if (!popupClosing) {
                                dragOffsetY = Math.max(0f, offsetPx);
                                applyLivePopupTransforms();
                            }
                        }

                        @Override
                        public void onRelease(float velocityYPx) {
                            if (!popupClosing) {
                                finishInteractivePopupDrag(velocityYPx);
                            }
                        }
                    };
        }

        private void finishInteractivePopupDrag(float velocityYPx) {
            if (dragOffsetY > a.dp(60) || velocityYPx > a.dp(420)) {
                closeLiftedCardPopup(null, velocityYPx);
            } else if (dragOffsetY > 0f) {
                android.animation.ValueAnimator snapBack =
                        android.animation.ValueAnimator.ofFloat(dragOffsetY, 0f);
                snapBack.setDuration(190L);
                snapBack.setInterpolator(MotionTokens.createDecelerateInterpolator());
                snapBack.addUpdateListener(
                        va -> {
                            dragOffsetY = (Float) va.getAnimatedValue();
                            applyLivePopupTransforms();
                        });
                snapBack.start();
            }
        }

        private void applyLivePopupTransforms() {
            if (!popupOpen || popupFlyingHeroWrap == null || popupDetailPanel == null) return;
            float prog = popupFlightSpring.value;
            float clampedProg = Math.max(0f, Math.min(1f, prog));
            float startOffsetY = liftedOriginY - heroTargetYPx();
            float dampedDrag =
                    dragOffsetY <= 0f
                            ? 0f
                            : MobileMotion.rubberBand(dragOffsetY * 0.72f, a.dp(150f));
            float dragScale =
                    1f - Math.min(0.08f, Math.max(0f, dragOffsetY) / Math.max(1f, a.dp(900f)));

            float heroTransY = (1f - prog) * startOffsetY + dampedDrag;
            popupFlyingHeroWrap.setTranslationY(heroTransY);
            popupFlyingHeroWrap.setScaleX(dragScale);
            popupFlyingHeroWrap.setScaleY(dragScale);

            float dragFadeBackdrop =
                    1f - Math.min(0.32f, Math.max(0f, dragOffsetY) / Math.max(1f, a.dp(340f)));
            float dragFadePanel =
                    1f - Math.min(0.42f, Math.max(0f, dragOffsetY) / Math.max(1f, a.dp(270f)));
            popupBackdropView.setAlpha(Math.max(0f, Math.min(1f, clampedProg * dragFadeBackdrop)));

            float panelTransY = (1f - prog) * (startOffsetY * 0.78f) + dampedDrag;
            float panelScale = (0.94f + 0.06f * clampedProg) * dragScale;
            float panelPivotX =
                    popupDetailPanel.getWidth() > 0
                            ? popupDetailPanel.getWidth() * 0.5f
                            : (activePopupPanelW > 0 ? activePopupPanelW * 0.5f : cardW * 0.5f);
            popupDetailPanel.setPivotX(panelPivotX);
            popupDetailPanel.setPivotY(cardH * 0.5f);
            popupDetailPanel.setTranslationY(panelTransY);
            popupDetailPanel.setScaleX(panelScale);
            popupDetailPanel.setScaleY(panelScale);
            popupDetailPanel.setAlpha(Math.max(0f, Math.min(1f, clampedProg * dragFadePanel)));
        }

        void closeLiftedCardPopup(Runnable after) {
            closeLiftedCardPopup(after, 0f);
        }

        void closeLiftedCardPopup(Runnable after, float releaseVelocityYPx) {
            if (!popupOpen || popupClosing) return;
            popupClosing = true;
            pendingAfterClose = after;

            if (MobileMotion.isReduced(a) || liftedDeckCardView == null) {
                finishPocketReturnCleanup();
                return;
            }

            // Measure exact live screen Y of BOTH the flying hero card AND deckStackFrame so the
            // Z-ordered pocket handoff has ZERO 8dp jump!
            int[] stageLoc = new int[2];
            int[] deckLoc = new int[2];
            stageRoot.getLocationOnScreen(stageLoc);
            deckStackFrame.getLocationOnScreen(deckLoc);
            float liveHeroScreenY = heroTargetYPx() + popupFlyingHeroWrap.getTranslationY();
            float currentDeckCardScreenY =
                    (deckLoc[1] - stageLoc[1]) + liftedDeckCardView.baseSlotY;
            this.returningStartOffsetY = liveHeroScreenY - currentDeckCardScreenY;
            this.returningStartScale = popupFlyingHeroWrap.getScaleX();

            liftedDeckCardView.setVisibility(View.VISIBLE);
            liftedDeckCardView.setAlpha(1f);
            liftedDeckCardView.setLayerType(View.LAYER_TYPE_HARDWARE, null);
            popupFlyingHeroWrap.setVisibility(View.INVISIBLE);

            popupBackdropView.animate().alpha(0f).setDuration(150L).start();
            popupDetailPanel.setLayerType(View.LAYER_TYPE_HARDWARE, null);
            popupDetailPanel
                    .animate()
                    .alpha(0f)
                    .scaleY(0.76f)
                    .translationY(
                            popupDetailPanel.getTranslationY() + returningStartOffsetY * 0.42f)
                    .setDuration(165L)
                    .start();

            pocketReturnSpring.snap(1f);
            if (Math.abs(returningStartOffsetY) > a.dp(12) && releaseVelocityYPx > 0f) {
                // Hand off finger swipe-down velocity into pocket spring for uninterrupted flicks
                float normalizedVel =
                        Math.max(
                                -8.5f,
                                Math.min(
                                        0f, -releaseVelocityYPx / Math.abs(returningStartOffsetY)));
                pocketReturnSpring.setVelocity(normalizedVel);
            }
            applySingleReturningCardTransform();
            pocketReturnSpring.target(0f);
            ensurePhysicsLoop();
        }

        private void finishPocketReturnCleanup() {
            if (liftedDeckCardView != null) {
                liftedDeckCardView.setVisibility(View.VISIBLE);
                liftedDeckCardView.setAlpha(1f);
            }
            popupStage.removeAllViews();
            popupStage.setVisibility(View.GONE);
            liftedDeckCardView = null;
            liftedStackPos = -1;
            dragOffsetY = 0f;
            returningStartOffsetY = 0f;
            returningStartScale = 1f;
            popupOpen = false;
            popupClosing = false;
            applyLiveDeckTransforms(false);
            Runnable cb = pendingAfterClose;
            pendingAfterClose = null;
            if (cb != null) {
                a.ui.post(cb);
            }
        }

        private void forceResetPopupImmediate() {
            pendingAfterClose = null;
            finishPocketReturnCleanup();
        }

        // ==================== Custom Two-Finger Pinch & Overscroll Deck ScrollView
        // ====================

        private final class WalletDeckScrollView extends ScrollView {
            private final ScaleGestureDetector scaleDetector;
            private boolean pinching = false;
            private boolean suppressScrollUntilAllUp = false;
            private float pinchStartSpread = 0.36f;
            private float pinchAnchorDeckRatio = 0f;
            private float touchDownRawY = 0f;
            private float lastRawY = 0f;
            private boolean touchBaselineReady = false;
            private boolean pullingOverscroll = false;
            private boolean fingerDragging = false;
            private int overscrollSide = 0; // +1 top pull-down, -1 bottom pull-up
            private float overscrollPullPx = 0f;
            private VelocityTracker overscrollVt;

            boolean isPullingOverscroll() {
                return pullingOverscroll;
            }

            boolean isFingerDragging() {
                return fingerDragging && !pinching && !suppressScrollUntilAllUp;
            }

            WalletDeckScrollView(Context ctx) {
                super(ctx);
                setOverScrollMode(OVER_SCROLL_NEVER);
                this.scaleDetector =
                        new ScaleGestureDetector(
                                ctx,
                                new ScaleGestureDetector.SimpleOnScaleGestureListener() {
                                    @Override
                                    public boolean onScaleBegin(ScaleGestureDetector detector) {
                                        beginPinchGesture(detector.getFocusY());
                                        return true;
                                    }

                                    @Override
                                    public boolean onScale(ScaleGestureDetector detector) {
                                        if (!pinching) {
                                            beginPinchGesture(detector.getFocusY());
                                        }
                                        float factor = detector.getScaleFactor();
                                        float next =
                                                clampContinuousSpread(
                                                        spreadSpring.value
                                                                + (factor - 1.0f) * 0.92f);
                                        applyPinchSpreadFrame(next, detector.getFocusY());
                                        return true;
                                    }

                                    @Override
                                    public void onScaleEnd(ScaleGestureDetector detector) {
                                        finishPinchGesture();
                                    }
                                });
            }

            boolean isPinching() {
                return pinching || suppressScrollUntilAllUp;
            }

            private void beginPinchGesture(float focusY) {
                pinching = true;
                suppressScrollUntilAllUp = true;
                pullingOverscroll = false;
                overscrollPullPx = 0f;
                pinchStartSpread = clampContinuousSpread(spreadSpring.value);
                int oldDeckH = Math.max(1, deckStackFrame.getHeight());
                float deckOffsetTop = deckStackFrame.getTop();
                pinchAnchorDeckRatio =
                        Math.max(
                                0f,
                                Math.min(1f, (getScrollY() + focusY - deckOffsetTop) / oldDeckH));
                stretchSpring.snap(0f);
                flashSpreadHud(pinchStartSpread);
            }

            private void applyPinchSpreadFrame(float nextSpread, float focusY) {
                spreadSpring.snap(nextSpread);
                int bucket = spreadToModeBucket(nextSpread);
                if (bucket != lastPinchBucket) {
                    lastPinchBucket = bucket;
                    tickHaptic(this);
                }
                int n = mountedCards.size();
                int pitch = computeWalletPitchPx(minPitchPx, maxPitchPx, nextSpread);
                boolean pinTop =
                        n > 1
                                && !mountedItems.isEmpty()
                                && isActiveOrConnectedPass(mountedItems.get(0));
                int pinnedExtraH = pinTop ? Math.max(0, maxPitchPx - pitch) : 0;
                int desiredH = cardH + Math.max(0, n - 1) * pitch + pinnedExtraH + a.dp(24);
                boolean largeHeightDelta =
                        Math.abs(desiredH - lastAppliedContainerHeight) >= a.dp(48);
                applyLiveDeckTransforms(largeHeightDelta);
                if (n > 1) {
                    int newDeckH = cardH + (n - 1) * pitch + pinnedExtraH + a.dp(18);
                    float deckTop = deckStackFrame.getTop();
                    int targetScroll =
                            Math.max(
                                    0,
                                    Math.round(deckTop + pinchAnchorDeckRatio * newDeckH - focusY));
                    scrollTo(0, targetScroll);
                }
                flashSpreadHud(nextSpread);
            }

            private void finishPinchGesture() {
                if (!pinching) return;
                pinching = false;
                applyLiveDeckTransforms(true);
                persistContinuousSpread(a, spreadSpring.value);
                flashSpreadHud(spreadSpring.value);
            }

            @Override
            public boolean onInterceptTouchEvent(MotionEvent ev) {
                int act = ev.getActionMasked();
                if (act == MotionEvent.ACTION_DOWN) {
                    touchDownRawY = ev.getRawY();
                    lastRawY = ev.getRawY();
                    touchBaselineReady = true;
                    pullingOverscroll = false;
                    overscrollSide = 0;
                    overscrollPullPx = 0f;
                    suppressScrollUntilAllUp = false;
                }
                if (ev.getPointerCount() >= 2) {
                    return true;
                }
                if (suppressScrollUntilAllUp) {
                    if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                        suppressScrollUntilAllUp = false;
                    }
                    return true;
                }
                return super.onInterceptTouchEvent(ev);
            }

            @Override
            public boolean onTouchEvent(MotionEvent ev) {
                int act = ev.getActionMasked();

                if (ev.getPointerCount() >= 2 || pinching) {
                    fingerDragging = false;
                    scaleDetector.onTouchEvent(ev);
                    if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                        finishPinchGesture();
                        suppressScrollUntilAllUp = false;
                        touchBaselineReady = false;
                    }
                    return true;
                }

                if (suppressScrollUntilAllUp) {
                    fingerDragging = false;
                    if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                        suppressScrollUntilAllUp = false;
                        touchBaselineReady = false;
                    }
                    return true;
                }

                if (act == MotionEvent.ACTION_DOWN) {
                    touchDownRawY = ev.getRawY();
                    lastRawY = ev.getRawY();
                    touchBaselineReady = true;
                    fingerDragging = true;
                    pullingOverscroll = false;
                    overscrollSide = 0;
                    overscrollPullPx = 0f;
                    if (overscrollVt != null) overscrollVt.recycle();
                    overscrollVt = VelocityTracker.obtain();
                    overscrollVt.addMovement(ev);
                } else if (act == MotionEvent.ACTION_MOVE && mountedCards.size() > 1) {
                    fingerDragging = true;
                    // Lazily create VelocityTracker on first intercepted ACTION_MOVE (since child
                    // cards claim ACTION_DOWN!) so finger-drag stretch feels 1:1 silky and alive.
                    if (overscrollVt == null) {
                        overscrollVt = VelocityTracker.obtain();
                    }
                    overscrollVt.addMovement(ev);
                    if (!touchBaselineReady) {
                        touchDownRawY = ev.getRawY();
                        lastRawY = ev.getRawY();
                        touchBaselineReady = true;
                    }
                    float stepDy = ev.getRawY() - lastRawY;
                    lastRawY = ev.getRawY();
                    int maxScroll =
                            getChildCount() > 0
                                    ? Math.max(0, getChildAt(0).getHeight() - getHeight())
                                    : 0;

                    if (pullingOverscroll) {
                        overscrollPullPx += stepDy;
                        if ((overscrollSide > 0 && overscrollPullPx <= 0f)
                                || (overscrollSide < 0 && overscrollPullPx >= 0f)) {
                            pullingOverscroll = false;
                            overscrollSide = 0;
                            overscrollPullPx = 0f;
                            stretchSpring.target(0f);
                            ensurePhysicsLoop();
                        } else {
                            float cap = a.dp(overscrollSide > 0 ? 18f : 15f);
                            stretchSpring.snap(MobileMotion.rubberBand(overscrollPullPx, cap));
                            applyLiveDeckTransforms(false);
                            return true;
                        }
                    } else if (getScrollY() <= 0
                            && stepDy > 0.5f
                            && (ev.getRawY() - touchDownRawY) > a.dp(10)) {
                        pullingOverscroll = true;
                        overscrollSide = 1;
                        overscrollPullPx = stepDy;
                        stretchSpring.snap(MobileMotion.rubberBand(overscrollPullPx, a.dp(18f)));
                        applyLiveDeckTransforms(false);
                        return true;
                    } else if (maxScroll > 0
                            && getScrollY() >= maxScroll
                            && stepDy < -0.5f
                            && (ev.getRawY() - touchDownRawY) < -a.dp(10)) {
                        pullingOverscroll = true;
                        overscrollSide = -1;
                        overscrollPullPx = stepDy;
                        stretchSpring.snap(MobileMotion.rubberBand(overscrollPullPx, a.dp(15f)));
                        applyLiveDeckTransforms(false);
                        return true;
                    } else if (overscrollVt != null) {
                        overscrollVt.computeCurrentVelocity(1000, 6500f);
                        onFingerDragVelocity(overscrollVt.getYVelocity());
                    }
                } else if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                    fingerDragging = false;
                    float releaseVy = 0f;
                    if (overscrollVt != null) {
                        overscrollVt.computeCurrentVelocity(1000, 4000f);
                        releaseVy = overscrollVt.getYVelocity();
                        overscrollVt.recycle();
                        overscrollVt = null;
                    }
                    touchBaselineReady = false;
                    scrollVelocityPxPerSec = 0f;
                    if (pullingOverscroll) {
                        pullingOverscroll = false;
                        overscrollSide = 0;
                        overscrollPullPx = 0f;
                        stretchSpring.setVelocity(releaseVy * 0.12f);
                        stretchSpring.target(0f);
                        ensurePhysicsLoop();
                    } else if (Math.abs(stretchSpring.value) > 0.004f
                            || Math.abs(stretchSpring.target) > 0.004f) {
                        stretchSpring.target(0f);
                        ensurePhysicsLoop();
                    }
                }

                return super.onTouchEvent(ev);
            }

            @Override
            protected void onScrollChanged(int l, int t, int oldl, int oldt) {
                super.onScrollChanged(l, t, oldl, oldt);
                // Let MotionLoop be the single transform writer while physicsStep is running to
                // prevent double O(N) transform passes per frame!
                if (physicsStep == null && (stretchSpring.isMoving() || spreadSpring.isMoving())) {
                    applyLiveDeckTransforms(false);
                } else {
                    syncDeckViewportCullingOnly();
                }
            }
        }

        private static final class PopupDetailScrollView extends ScrollView {
            interface PullDownCallback {
                void onPull(float offsetPx);

                void onRelease(float velocityYPx);
            }

            private final int maxHeightPx;
            private final int slopPx;
            PullDownCallback pullDownCallback;
            private float startRawY = 0f;
            private boolean pullingSheet = false;
            private VelocityTracker tracker;

            PopupDetailScrollView(Context ctx, int maxHeightPx) {
                super(ctx);
                this.maxHeightPx = maxHeightPx;
                this.slopPx = ViewConfiguration.get(ctx).getScaledTouchSlop();
            }

            @Override
            protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
                int cappedH = MeasureSpec.makeMeasureSpec(maxHeightPx, MeasureSpec.AT_MOST);
                super.onMeasure(widthMeasureSpec, cappedH);
            }

            @Override
            public boolean onInterceptTouchEvent(MotionEvent ev) {
                int act = ev.getActionMasked();
                if (act == MotionEvent.ACTION_DOWN) {
                    startRawY = ev.getRawY();
                    pullingSheet = false;
                    if (tracker != null) tracker.recycle();
                    tracker = VelocityTracker.obtain();
                    tracker.addMovement(ev);
                } else if (act == MotionEvent.ACTION_MOVE) {
                    if (tracker != null) tracker.addMovement(ev);
                    float dy = ev.getRawY() - startRawY;
                    if (getScrollY() <= 1 && dy > slopPx) {
                        pullingSheet = true;
                        return true;
                    }
                } else if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                    if (!pullingSheet && tracker != null) {
                        tracker.recycle();
                        tracker = null;
                    }
                }
                return super.onInterceptTouchEvent(ev);
            }

            @Override
            public boolean onTouchEvent(MotionEvent ev) {
                int act = ev.getActionMasked();
                if (act == MotionEvent.ACTION_DOWN) {
                    startRawY = ev.getRawY();
                    pullingSheet = false;
                    if (tracker != null) tracker.recycle();
                    tracker = VelocityTracker.obtain();
                    tracker.addMovement(ev);
                } else if (act == MotionEvent.ACTION_MOVE) {
                    if (tracker == null) tracker = VelocityTracker.obtain();
                    tracker.addMovement(ev);
                    float dy = ev.getRawY() - startRawY;
                    if ((getScrollY() <= 1 && dy > slopPx) || pullingSheet) {
                        pullingSheet = true;
                        if (pullDownCallback != null) {
                            pullDownCallback.onPull(Math.max(0f, dy));
                        }
                        return true;
                    }
                } else if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
                    float vy = 0f;
                    if (tracker != null) {
                        tracker.computeCurrentVelocity(1000, 6000f);
                        vy = tracker.getYVelocity();
                        tracker.recycle();
                        tracker = null;
                    }
                    if (pullingSheet) {
                        pullingSheet = false;
                        if (pullDownCallback != null) {
                            pullDownCallback.onRelease(vy);
                        }
                        return true;
                    }
                }
                return super.onTouchEvent(ev);
            }
        }

        // ==================== 6. Domain Builders for All 4 Card-Pack Tabs ====================

        private List<Cms.Site> collectAvailableVodSites() {
            if (a.config == null || a.config.sites == null) {
                return Collections.emptyList();
            }
            List<Cms.Site> out = new ArrayList<>();
            for (Cms.Site s : a.config.sites) {
                if (s != null && a.available(s)) {
                    out.add(s);
                }
            }
            return out;
        }

        private List<WalletPassItem> buildSubscriptionAndSourcesDeckItems(
                final Runnable onRefresh) {
            final List<Cms.Site> availSites = collectAvailableVodSites();
            int siteCount = availSites.size();
            int depotCount =
                    (a.config != null && a.config.depots != null) ? a.config.depots.length() : 0;

            String activeSubId = "";
            if (a.config != null) {
                try {
                    activeSubId = ConfigLibrary.identity(a.configOrigin, a.config.raw);
                } catch (Exception ignored) {
                }
            }

            List<ConfigLibrary.Entry> nonActiveSaved = new ArrayList<>();
            ConfigLibrary.Entry activeSavedEntry = null;
            for (ConfigLibrary.Entry en : asyncSubEntries) {
                if (en == null) continue;
                if (a.config != null && en.enabled && en.id.equals(activeSubId)) {
                    activeSavedEntry = en;
                } else {
                    nonActiveSaved.add(en);
                }
            }

            List<JSONObject> extraDepots = new ArrayList<>();
            String curOriginNorm = a.configOrigin == null ? "" : a.configOrigin.trim();
            if (a.config != null) {
                List<JSONObject> manageableDepots = SourcePicker.listManageableDepots(a, a.config);
                if (manageableDepots.size() > 1) {
                    for (int i = 0; i < Math.min(40, manageableDepots.size()); i++) {
                        JSONObject dep = manageableDepots.get(i);
                        if (dep == null) continue;
                        String dUrl = dep.optString("url", "").trim();
                        boolean dDis = dep.optBoolean("_disabled", false);
                        if (dUrl.isEmpty() || (!dDis && dUrl.equals(curOriginNorm))) continue;
                        extraDepots.add(dep);
                    }
                }
            }

            boolean hasActiveConfig =
                    a.config != null && (siteCount > 0 || !a.config.sites.isEmpty());
            if (!hasActiveConfig && asyncSubEntries.isEmpty() && extraDepots.isEmpty()) {
                headerSubTv.setText("支持 TVBox 单仓 / 多仓 / CatPaw / Python 脚本源");
                WalletCardArtSpec emptyTheme =
                        assignDeckCardThemes(
                                        Collections.singletonList(
                                                new DeckThemeSeed(
                                                        "empty", "", "添加订阅源卡片", false, false)))
                                .get("empty");
                return Collections.singletonList(
                        new WalletPassItem(
                                "empty-sub",
                                emptyTheme,
                                "添加订阅源卡片",
                                "支持 TVBox 单仓 / 多仓、图片隐写源与 CatPaw 脚本",
                                "点击导入",
                                STATUS_GOLD,
                                "VOD · SOURCE PASS",
                                "多仓自动识别",
                                "导入后所有订阅源与站点均以独立 3D 金属卡面展示",
                                "＋",
                                "立即导入地址 ↗",
                                () -> UiWidgets.showMobileImportDialog(a),
                                null,
                                null));
            }

            boolean showSitesCards =
                    "__SITES__".equals(activeSourceFilter)
                            || activeSourceFilter.startsWith("grp:")
                            || ("__ALL__".equals(activeSourceFilter)
                                    && nonActiveSaved.isEmpty()
                                    && extraDepots.isEmpty()
                                    && siteCount > 1);
            boolean showDepotCards =
                    !"__SITES__".equals(activeSourceFilter)
                            && !activeSourceFilter.startsWith("grp:");

            String groupFilter =
                    activeSourceFilter.startsWith("grp:")
                            ? activeSourceFilter.substring("grp:".length())
                            : "";
            List<Cms.Site> sitesToRender = new ArrayList<>();
            if (showSitesCards) {
                String activeKey =
                        (shell != null && shell.activeSite != null)
                                ? shell.activeSite.key
                                : a.prefs.getString(Prefs.SELECTED_SITE, "");
                String prefIdent = a.prefs.getString(Prefs.PREFERRED_SITE, "");
                List<Cms.Site> backSites = new ArrayList<>();
                List<Cms.Site> pinnedSites = new ArrayList<>();
                Cms.Site currentActiveSite = null;
                for (Cms.Site st : availSites) {
                    if (!groupFilter.isEmpty()) {
                        String sg = SourcePicker.siteGroup(st);
                        if (sg == null || !groupFilter.equals(sg.trim())) continue;
                    }
                    if (st.key != null && st.key.equals(activeKey)) {
                        currentActiveSite = st;
                    } else if (!prefIdent.isEmpty()
                            && prefIdent.equals(SourcePreferences.identity(st))) {
                        pinnedSites.add(st);
                    } else {
                        backSites.add(st);
                    }
                }
                int cap =
                        Math.max(0, 26 - pinnedSites.size() - (currentActiveSite != null ? 1 : 0));
                // Active selected site ALWAYS pinned to top #1, followed by favorite sites, then
                // remaining sites.
                if (currentActiveSite != null) {
                    sitesToRender.add(currentActiveSite);
                }
                sitesToRender.addAll(pinnedSites);
                for (int i = 0; i < Math.min(cap, backSites.size()); i++) {
                    sitesToRender.add(backSites.get(i));
                }
            }

            List<DeckThemeSeed> seeds = new ArrayList<>();
            if (showDepotCards) {
                for (int dIdx = 0; dIdx < extraDepots.size(); dIdx++) {
                    JSONObject dep = extraDepots.get(dIdx);
                    String dUrl = dep.optString("url", "").trim();
                    String dName = dep.optString("name", "子仓").trim();
                    seeds.add(
                            new DeckThemeSeed(
                                    "depot:" + dIdx + ":" + dUrl, dUrl, dName, false, false));
                }
                for (ConfigLibrary.Entry en : nonActiveSaved) {
                    seeds.add(new DeckThemeSeed("sub:" + en.id, en.origin, en.name, false, false));
                }
                if (activeSavedEntry != null) {
                    seeds.add(
                            new DeckThemeSeed(
                                    "sub:" + activeSavedEntry.id,
                                    activeSavedEntry.origin,
                                    activeSavedEntry.name,
                                    false,
                                    false));
                } else if (hasActiveConfig) {
                    seeds.add(
                            new DeckThemeSeed(
                                    "sub:__active__", curOriginNorm, "当前总订阅仓", false, false));
                }
            }
            for (Cms.Site st : sitesToRender) {
                boolean isCat =
                        st.api != null && st.api.toLowerCase(Locale.ROOT).contains("catpaw");
                seeds.add(new DeckThemeSeed("site:" + st.key, st.api, st.name, false, isCat));
            }

            Map<String, WalletCardArtSpec> themeMap = assignDeckCardThemes(seeds);
            List<WalletPassItem> stack = new ArrayList<>();

            // When showing depot/subscription cards alongside sites (e.g. single-depot __ALL__),
            // place the active site card FIRST (#1) if sites are rendered, otherwise place the
            // active subscription/warehouse card FIRST (#1), so the user's active choice is always
            // pinned to the very top front slot!
            WalletPassItem activeDepotPass = null;
            if (showDepotCards) {
                if (activeSavedEntry != null) {
                    WalletCardArtSpec spec = themeMap.get("sub:" + activeSavedEntry.id);
                    boolean isLocal = ConfigLibrary.isLocalFileOrigin(activeSavedEntry.origin);
                    String stamp = SourceController.formatShortTimestamp(activeSavedEntry.updated);
                    activeDepotPass =
                            buildSavedSubscriptionPass(
                                    activeSavedEntry, spec, true, isLocal, stamp, onRefresh);
                } else if (hasActiveConfig) {
                    WalletCardArtSpec spec = themeMap.get("sub:__active__");
                    activeDepotPass =
                            buildActiveFallbackSubscriptionPass(spec, siteCount, depotCount);
                }
            }
            if (activeDepotPass != null && !showSitesCards) {
                stack.add(activeDepotPass);
                activeDepotPass = null;
            }

            // Individual Site Pass Cards (active site is already index 0 of sitesToRender!)
            String activeSiteKey =
                    (shell != null && shell.activeSite != null)
                            ? shell.activeSite.key
                            : a.prefs.getString(Prefs.SELECTED_SITE, "");
            String prefIdent = a.prefs.getString(Prefs.PREFERRED_SITE, "");
            boolean insertedDepotAfterActiveSite = false;
            for (final Cms.Site st : sitesToRender) {
                WalletCardArtSpec spec = themeMap.get("site:" + st.key);
                final boolean isCur = st.key != null && st.key.equals(activeSiteKey);
                final boolean isPref =
                        !prefIdent.isEmpty() && prefIdent.equals(SourcePreferences.identity(st));
                final boolean isCfgCenter = SourceController.isConfigOrNetdiskSite(st);
                String grp = SourcePicker.siteGroup(st);
                String engineBadge = resolveSiteEngineLabel(st);

                List<QuickTileSpec> tiles = new ArrayList<>(4);
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_PLAY,
                                isCur ? "进入首页" : "切换此源",
                                0xFF16A34A,
                                false,
                                false,
                                () -> {
                                    SourcePicker.commitSelectedSiteForCrashGuard(a, st.key);
                                    if (shell != null) {
                                        closeWalletHub();
                                        shell.switchActiveVodSiteInPlace(st);
                                    }
                                }));
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_STAR,
                                isPref ? "取消常用" : "设为常用",
                                0xFFD97706,
                                false,
                                true,
                                () -> {
                                    a.prefs
                                            .edit()
                                            .putString(
                                                    Prefs.PREFERRED_SITE,
                                                    isPref ? "" : SourcePreferences.identity(st))
                                            .apply();
                                    a.toast(isPref ? "已取消常用片源" : "已设为常用片源");
                                    closeLiftedCardPopup(
                                            () -> {
                                                deckScroll.scrollTo(0, 0);
                                                rebuildDeck(false);
                                            });
                                }));
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_SEARCH,
                                "全站搜索",
                                0xFF0284C7,
                                !st.searchable,
                                false,
                                () -> {
                                    closeWalletHub();
                                    MobileRootShell.openSearch(a, "");
                                }));
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_SLIDERS,
                                isCfgCenter ? "配置中心" : "线路管理",
                                0xFF7C3AED,
                                false,
                                false,
                                () -> {
                                    if (isCfgCenter) {
                                        closeWalletHub();
                                        MobileRootShell.openSubscriptionConfigCenterSite(
                                                a, a.mobileShell, st);
                                    } else {
                                        SourcePicker.showMobileFullSourceSheet(a, "全部");
                                    }
                                }));

                stack.add(
                        new WalletPassItem(
                                "site:" + st.key,
                                spec,
                                st.name,
                                (!grp.isEmpty() ? (grp + " · ") : "") + engineBadge,
                                isCur ? "当前" : (isPref ? "常用" : ""),
                                isCur ? STATUS_GOLD : (isPref ? STATUS_GREEN : STATUS_NEUTRAL),
                                "VOD · " + engineBadge,
                                st.searchable ? "支持聚合搜索" : "仅独立浏览",
                                st.api == null ? "" : compactUrlHost(st.api),
                                spec.monogram,
                                "切换 / 详情 ↗",
                                null,
                                tiles,
                                (box, closePopup, ref) -> {
                                    TextView desc =
                                            a.text(
                                                    "站点引擎："
                                                            + engineBadge
                                                            + (st.searchable
                                                                    ? " · 已加入跨源并发检索池"
                                                                    : " · 独立分类片库站点"),
                                                    13.2f,
                                                    p.textPrimary);
                                    desc.setTypeface(null, Typeface.BOLD);
                                    box.addView(desc);
                                    if (st.api != null && !st.api.isEmpty()) {
                                        TextView apiTv = a.text(st.api, 11.5f, p.textSecondary);
                                        apiTv.setSingleLine(true);
                                        apiTv.setEllipsize(TextUtils.TruncateAt.MIDDLE);
                                        apiTv.setPadding(0, a.dp(6), 0, 0);
                                        box.addView(apiTv);
                                    }
                                    if (a.config != null) {
                                        LinearLayout actRow = a.row();
                                        actRow.setPadding(0, a.dp(10), 0, 0);
                                        TextView editPill = a.text("编辑线路 / 启停管理", 12f, p.accent);
                                        editPill.setTypeface(null, Typeface.BOLD);
                                        editPill.setGravity(Gravity.CENTER);
                                        editPill.setPadding(a.dp(12), a.dp(7), a.dp(12), a.dp(7));
                                        editPill.setBackground(MobileTheme.pillBg(a, true, 999));
                                        MobileMotion.bindPress(editPill, 0.95f);
                                        editPill.setOnClickListener(
                                                v ->
                                                        SourcePicker.showMobileFullSourceSheet(
                                                                a, "全部"));
                                        actRow.addView(
                                                editPill, new LinearLayout.LayoutParams(0, -2, 1f));

                                        TextView disablePill = a.text("关闭此片源", 12f, p.warning);
                                        disablePill.setTypeface(null, Typeface.BOLD);
                                        disablePill.setGravity(Gravity.CENTER);
                                        disablePill.setPadding(
                                                a.dp(12), a.dp(7), a.dp(12), a.dp(7));
                                        disablePill.setBackground(MobileTheme.subtleBg(a, 999));
                                        MobileMotion.bindPress(disablePill, 0.95f);
                                        disablePill.setOnClickListener(
                                                v ->
                                                        SourcePicker.setSiteEnabledInPlace(
                                                                a,
                                                                a.config,
                                                                st,
                                                                false,
                                                                () ->
                                                                        closeLiftedCardPopup(
                                                                                onRefresh)));
                                        LinearLayout.LayoutParams dlp =
                                                new LinearLayout.LayoutParams(0, -2, 1f);
                                        dlp.leftMargin = a.dp(8);
                                        actRow.addView(disablePill, dlp);
                                        box.addView(actRow, new LinearLayout.LayoutParams(-1, -2));
                                    }
                                }));
                if (isCur && activeDepotPass != null && !insertedDepotAfterActiveSite) {
                    stack.add(activeDepotPass);
                    activeDepotPass = null;
                    insertedDepotAfterActiveSite = true;
                }
            }
            if (activeDepotPass != null) {
                stack.add(0, activeDepotPass);
            }

            if (showDepotCards) {
                for (final ConfigLibrary.Entry en : nonActiveSaved) {
                    WalletCardArtSpec spec = themeMap.get("sub:" + en.id);
                    boolean isLocal = ConfigLibrary.isLocalFileOrigin(en.origin);
                    String stamp = SourceController.formatShortTimestamp(en.updated);
                    stack.add(
                            buildSavedSubscriptionPass(en, spec, false, isLocal, stamp, onRefresh));
                }

                for (int i = 0; i < extraDepots.size(); i++) {
                    final JSONObject dep = extraDepots.get(i);
                    final String dUrl = dep.optString("url", "").trim();
                    final String dName = dep.optString("name", "多仓子源").trim();
                    final boolean dEnabled = !dep.optBoolean("_disabled", false);
                    final Cms.Config snapCfg = a.config;
                    WalletCardArtSpec spec = themeMap.get("depot:" + i + ":" + dUrl);
                    if (spec == null) spec = WalletPassItem.defaultFallbackArtSpec(dName);
                    List<QuickTileSpec> tiles = new ArrayList<>(4);
                    tiles.add(
                            new QuickTileSpec(
                                    MobileIcons.IC_SWITCH_SOURCE,
                                    dEnabled ? "载入子仓" : "启用载入",
                                    0xFF2563EB,
                                    false,
                                    false,
                                    () -> {
                                        if (!dEnabled && snapCfg != null) {
                                            SourcePicker.toggleDepotEnabled(
                                                    a, snapCfg, dep, true, null);
                                        }
                                        SourcePicker.switchMobileWarehouse(a, snapCfg, dUrl);
                                        closeWalletHub();
                                    }));
                    tiles.add(
                            new QuickTileSpec(
                                    MobileIcons.IC_EDIT,
                                    "编辑子仓",
                                    0xFF7C3AED,
                                    false,
                                    false,
                                    () -> {
                                        if (snapCfg != null) {
                                            SourcePicker.showEditDepotSheet(
                                                    a,
                                                    snapCfg,
                                                    dep,
                                                    () -> closeLiftedCardPopup(onRefresh));
                                        }
                                    }));
                    tiles.add(
                            new QuickTileSpec(
                                    dEnabled ? MobileIcons.IC_CLOSE : MobileIcons.IC_CHECK,
                                    dEnabled ? "关闭子仓" : "启用子仓",
                                    dEnabled ? 0xFFD97706 : 0xFF16A34A,
                                    false,
                                    false,
                                    () -> {
                                        if (snapCfg != null) {
                                            SourcePicker.toggleDepotEnabled(
                                                    a,
                                                    snapCfg,
                                                    dep,
                                                    !dEnabled,
                                                    () -> closeLiftedCardPopup(onRefresh));
                                        }
                                    }));
                    tiles.add(
                            new QuickTileSpec(
                                    MobileIcons.IC_FOLDER,
                                    "多仓总览",
                                    0xFF0284C7,
                                    false,
                                    false,
                                    () -> SourcePicker.showMobileDepotCardsSheet(a, 0)));
                    stack.add(
                            new WalletPassItem(
                                    "depot:" + i,
                                    spec,
                                    dName,
                                    (dEnabled ? "已启用 · " : "已关闭 · ") + compactUrlHost(dUrl),
                                    dEnabled ? "多仓子源" : "已关闭",
                                    dEnabled ? STATUS_GREEN : STATUS_NEUTRAL,
                                    "WAREHOUSE · 多仓",
                                    dEnabled ? "点按管理 / 切换" : "已停用 · 点按启用",
                                    dUrl,
                                    spec.monogram,
                                    "编辑 / 启停 ↗",
                                    null,
                                    tiles,
                                    (box, closePopup, ref) -> {
                                        TextView tip =
                                                a.text(
                                                        dEnabled
                                                                ? "所属多仓库内置子订阅，支持单独编辑名称/地址或一键关闭。"
                                                                : "该多仓子源当前已关闭，不会出现在换源列表；可随时点击上方「启用子仓」恢复。",
                                                        13f,
                                                        p.textSecondary);
                                        box.addView(tip);
                                    }));
                }
            }

            headerSubTv.setText(
                    stack.size()
                            + " 张源卡 · 共 "
                            + siteCount
                            + " 个可用站点"
                            + (!subsLoaded ? "（同步中…）" : " · 双指捏合调距"));
            return stack;
        }

        private WalletPassItem buildSavedSubscriptionPass(
                final ConfigLibrary.Entry entry,
                WalletCardArtSpec spec,
                final boolean isCurrent,
                boolean isLocal,
                String stamp,
                final Runnable onRefresh) {
            final List<Cms.Site> availSites = collectAvailableVodSites();
            int siteCount = availSites.size();
            int depotCount =
                    (a.config != null && a.config.depots != null) ? a.config.depots.length() : 0;
            final ConfigLibrary library =
                    a.configStore != null ? new ConfigLibrary(a.configStore.directory) : null;
            final Cms.Config snapPrev = a.config;

            List<QuickTileSpec> tiles = new ArrayList<>(4);
            if (!isCurrent && library != null) {
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_PLAY,
                                entry.enabled ? "切换此源" : "启用并载入",
                                0xFF16A34A,
                                false,
                                false,
                                () ->
                                        a.worker.execute(
                                                () -> {
                                                    try {
                                                        if (!entry.enabled) {
                                                            library.setEnabled(entry.id, true);
                                                        }
                                                        final Cms.Config saved =
                                                                Cms.parseConfig(
                                                                        library.raw(entry),
                                                                        entry.origin);
                                                        a.ui.post(
                                                                () -> {
                                                                    if (a.isFinishing()
                                                                            || a.config != snapPrev)
                                                                        return;
                                                                    try {
                                                                        SourceController.saveConfig(
                                                                                a,
                                                                                saved,
                                                                                entry.origin,
                                                                                null,
                                                                                entry.name,
                                                                                () ->
                                                                                        reloadSavedSubscriptionsAndRebuild());
                                                                        a.toast(
                                                                                "已切换至订阅："
                                                                                        + entry.name);
                                                                        deckScroll.scrollTo(0, 0);
                                                                    } catch (Exception e) {
                                                                        a.notice("订阅切换失败");
                                                                    }
                                                                });
                                                    } catch (Exception e) {
                                                        a.ui.post(() -> a.notice("读取保存的订阅失败"));
                                                    }
                                                })));
            } else {
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_REFRESH,
                                "更新订阅",
                                0xFF2563EB,
                                isLocal,
                                false,
                                () -> {
                                    a.toast("正在后台刷新订阅源…");
                                    SourceController.runDailyAutoUpdateIfNeeded(a, true);
                                }));
            }
            if (library != null) {
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_EDIT,
                                "编辑订阅",
                                0xFF7C3AED,
                                false,
                                false,
                                () ->
                                        SourcePicker.showRenameSubscriptionSheet(
                                                a,
                                                library,
                                                entry,
                                                this::reloadSavedSubscriptionsAndRebuild)));
                tiles.add(
                        new QuickTileSpec(
                                entry.enabled ? MobileIcons.IC_CLOSE : MobileIcons.IC_CHECK,
                                entry.enabled ? "关闭此源" : "启用此源",
                                entry.enabled ? 0xFFD97706 : 0xFF16A34A,
                                false,
                                false,
                                () ->
                                        SourcePicker.toggleSavedSubscriptionEnabled(
                                                a,
                                                library,
                                                entry,
                                                !entry.enabled,
                                                this::reloadSavedSubscriptionsAndRebuild)));
            }
            if (isCurrent) {
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_SLIDERS,
                                "线路管理",
                                0xFF0284C7,
                                false,
                                false,
                                () -> SourcePicker.showMobileFullSourceSheet(a, "全部")));
            } else if (library != null) {
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_TRASH,
                                "删除订阅",
                                0xFFE11D48,
                                false,
                                false,
                                () ->
                                        MobileBottomSheet.showConfirm(
                                                a,
                                                "移除订阅「" + entry.name + "」？",
                                                "如果只是暂时停用，可点击「关闭此源」保留配置链接而无需删除。",
                                                "确认移除",
                                                true,
                                                () ->
                                                        a.worker.execute(
                                                                () -> {
                                                                    try {
                                                                        library.remove(entry.id);
                                                                        if (!ConfigLibrary
                                                                                .isLocalFileOrigin(
                                                                                        entry.origin)) {
                                                                            CloudSyncDialog
                                                                                    .onSubscriptionDeleted(
                                                                                            a,
                                                                                            entry.id);
                                                                        }
                                                                        a.ui.post(
                                                                                () -> {
                                                                                    a.toast(
                                                                                            "已移除订阅："
                                                                                                    + entry.name);
                                                                                    reloadSavedSubscriptionsAndRebuild();
                                                                                });
                                                                    } catch (Exception err) {
                                                                        a.ui.post(
                                                                                () ->
                                                                                        a.notice(
                                                                                                "删除失败"));
                                                                    }
                                                                }))));
            }

            String subInfo =
                    isCurrent
                            ? (siteCount
                                    + " 个站点"
                                    + (depotCount > 1 ? (" · " + depotCount + " 个多仓子源") : ""))
                            : ((entry.enabled ? "已启用 · " : "已关闭 · ")
                                    + (isLocal ? "本地离线配置包" : compactUrlHost(entry.origin)));
            return new WalletPassItem(
                    "sub:" + entry.id,
                    spec,
                    entry.name,
                    subInfo,
                    isCurrent ? "当前总仓" : (entry.enabled ? "已启用" : "已关闭"),
                    isCurrent ? STATUS_GOLD : (entry.enabled ? STATUS_GREEN : STATUS_NEUTRAL),
                    depotCount > 1 && isCurrent ? "WAREHOUSE · 多仓" : "VOD · SOURCE PASS",
                    stamp.isEmpty() ? "独立沙箱" : ("更新于 " + stamp),
                    entry.origin,
                    spec.monogram,
                    isCurrent ? "选站 / 编辑 / 启停 ↗" : "启用 / 编辑 ↗",
                    null,
                    tiles,
                    (box, closePopup, ref) ->
                            populateSubscriptionSitesInlineBody(box, entry.origin, isCurrent));
        }

        private WalletPassItem buildActiveFallbackSubscriptionPass(
                WalletCardArtSpec spec, int siteCount, int depotCount) {
            final String curOrigin = a.configOrigin == null ? "" : a.configOrigin.trim();
            final String title = !curOrigin.isEmpty() ? compactUrlHost(curOrigin) : "当前生效订阅仓";
            final Cms.Config snapCfg = a.config;
            List<QuickTileSpec> tiles = new ArrayList<>(4);
            tiles.add(
                    new QuickTileSpec(
                            MobileIcons.IC_REFRESH,
                            "更新订阅",
                            0xFF2563EB,
                            curOrigin.isEmpty(),
                            false,
                            () -> {
                                a.toast("正在后台刷新订阅源…");
                                SourceController.runDailyAutoUpdateIfNeeded(a, true);
                            }));
            tiles.add(
                    new QuickTileSpec(
                            MobileIcons.IC_EDIT,
                            "编辑订阅",
                            0xFF7C3AED,
                            a.configStore == null || snapCfg == null,
                            false,
                            () -> {
                                if (a.configStore == null || snapCfg == null) return;
                                final ConfigLibrary lib =
                                        new ConfigLibrary(a.configStore.directory);
                                final String sel = a.prefs.getString(Prefs.SELECTED_SITE, "");
                                a.worker.execute(
                                        () -> {
                                            try {
                                                ConfigLibrary.Entry saved =
                                                        lib.remember(
                                                                snapCfg.raw,
                                                                curOrigin,
                                                                SourceController.configName(
                                                                        snapCfg),
                                                                sel);
                                                a.ui.post(
                                                        () ->
                                                                SourcePicker
                                                                        .showRenameSubscriptionSheet(
                                                                                a,
                                                                                lib,
                                                                                saved,
                                                                                this
                                                                                        ::reloadSavedSubscriptionsAndRebuild));
                                            } catch (Exception ignored) {
                                            }
                                        });
                            }));
            tiles.add(
                    new QuickTileSpec(
                            MobileIcons.IC_CLOSE,
                            "关闭此源",
                            0xFFD97706,
                            a.configStore == null || snapCfg == null,
                            false,
                            () -> {
                                if (a.configStore == null || snapCfg == null) return;
                                final ConfigLibrary lib =
                                        new ConfigLibrary(a.configStore.directory);
                                final String sel = a.prefs.getString(Prefs.SELECTED_SITE, "");
                                a.worker.execute(
                                        () -> {
                                            try {
                                                ConfigLibrary.Entry saved =
                                                        lib.remember(
                                                                snapCfg.raw,
                                                                curOrigin,
                                                                SourceController.configName(
                                                                        snapCfg),
                                                                sel);
                                                a.ui.post(
                                                        () ->
                                                                SourcePicker
                                                                        .toggleSavedSubscriptionEnabled(
                                                                                a,
                                                                                lib,
                                                                                saved,
                                                                                false,
                                                                                this
                                                                                        ::reloadSavedSubscriptionsAndRebuild));
                                            } catch (Exception ignored) {
                                            }
                                        });
                            }));
            tiles.add(
                    new QuickTileSpec(
                            MobileIcons.IC_SLIDERS,
                            "线路管理",
                            0xFF0284C7,
                            false,
                            false,
                            () -> SourcePicker.showMobileFullSourceSheet(a, "全部")));

            return new WalletPassItem(
                    "sub:__active__",
                    spec,
                    title,
                    siteCount + " 个可用站点" + (depotCount > 1 ? (" · " + depotCount + " 个多仓") : ""),
                    "当前总仓",
                    STATUS_GOLD,
                    "VOD · SOURCE PASS",
                    depotCount > 1 ? (depotCount + " 个子仓") : "在线订阅",
                    curOrigin.isEmpty() ? "本机已生效片源配置" : curOrigin,
                    spec.monogram,
                    "选站 / 管理 ↗",
                    null,
                    tiles,
                    (box, closePopup, ref) ->
                            populateSubscriptionSitesInlineBody(box, curOrigin, true));
        }

        /**
         * Populates HarmonyOS-identical inline site capsule grid & multi-depot pills inside lifted
         * card!
         */
        private void populateSubscriptionSitesInlineBody(
                LinearLayout box, String originUrl, boolean isCurrent) {
            if (originUrl != null && !originUrl.isEmpty()) {
                TextView urlTv = a.text(originUrl, 11.5f, p.textSecondary);
                urlTv.setSingleLine(true);
                urlTv.setEllipsize(TextUtils.TruncateAt.MIDDLE);
                LinearLayout.LayoutParams uLp = new LinearLayout.LayoutParams(-1, -2);
                uLp.bottomMargin = a.dp(10);
                box.addView(urlTv, uLp);
            }
            if (!isCurrent) {
                TextView tip = a.text("点击上方「启用此订阅」即可无缝切换至该订阅源包内全部站点与直播频道。", 12.8f, p.textSecondary);
                box.addView(tip);
                return;
            }

            final List<Cms.Site> rawSites = collectAvailableVodSites();
            final String activeKey =
                    (shell != null && shell.activeSite != null)
                            ? shell.activeSite.key
                            : a.prefs.getString(Prefs.SELECTED_SITE, "");
            final String prefSiteIdent = a.prefs.getString(Prefs.PREFERRED_SITE, "");
            final List<Cms.Site> sites = new ArrayList<>(rawSites.size());
            for (Cms.Site st : rawSites) {
                if (st.key != null && st.key.equals(activeKey)) sites.add(st);
            }
            for (Cms.Site st : rawSites) {
                if (st.key != null && st.key.equals(activeKey)) continue;
                if (!prefSiteIdent.isEmpty()
                        && prefSiteIdent.equals(SourcePreferences.identity(st))) {
                    sites.add(st);
                }
            }
            for (Cms.Site st : rawSites) {
                if (st.key != null && st.key.equals(activeKey)) continue;
                if (!prefSiteIdent.isEmpty()
                        && prefSiteIdent.equals(SourcePreferences.identity(st))) {
                    continue;
                }
                sites.add(st);
            }
            if (!sites.isEmpty()) {
                LinearLayout hdr = a.row();
                hdr.setGravity(Gravity.CENTER_VERTICAL);
                TextView hTitle = a.text("切换仓内站点 (" + sites.size() + ")", 13.8f, p.textPrimary);
                hTitle.setTypeface(null, Typeface.BOLD);
                hdr.addView(hTitle, new LinearLayout.LayoutParams(0, -2, 1f));
                TextView hHint = a.text("点选即切源", 11.2f, p.textSecondary);
                hdr.addView(hHint);
                LinearLayout.LayoutParams hLp = new LinearLayout.LayoutParams(-1, -2);
                hLp.bottomMargin = a.dp(8);
                box.addView(hdr, hLp);

                final LinearLayout chipsHost = a.vertical();

                final Runnable[] renderSiteCapsules = new Runnable[1];
                final EditText filterInput = sites.size() >= 8 ? new EditText(a) : null;
                if (filterInput != null) {
                    filterInput.setHint("筛选站点名称…");
                    filterInput.setSingleLine(true);
                    filterInput.setTextSize(12.5f);
                    filterInput.setTextColor(p.textPrimary);
                    filterInput.setHintTextColor(p.textTertiary);
                    filterInput.setPadding(a.dp(12), a.dp(7), a.dp(12), a.dp(7));
                    filterInput.setBackground(MobileTheme.subtleBg(a, 12));
                    LinearLayout.LayoutParams fiLp = new LinearLayout.LayoutParams(-1, -2);
                    fiLp.bottomMargin = a.dp(9);
                    box.addView(filterInput, fiLp);
                    filterInput.addTextChangedListener(
                            new TextWatcher() {
                                @Override
                                public void beforeTextChanged(
                                        CharSequence s, int st, int c, int af) {}

                                @Override
                                public void onTextChanged(CharSequence s, int st, int b, int c) {}

                                @Override
                                public void afterTextChanged(Editable s) {
                                    if (renderSiteCapsules[0] != null) {
                                        renderSiteCapsules[0].run();
                                    }
                                }
                            });
                }

                renderSiteCapsules[0] =
                        () -> {
                            chipsHost.removeAllViews();
                            String q =
                                    filterInput != null && filterInput.getText() != null
                                            ? filterInput
                                                    .getText()
                                                    .toString()
                                                    .trim()
                                                    .toLowerCase(Locale.ROOT)
                                            : "";
                            LinearLayout curRow = null;
                            int colCount = 0;
                            int rendered = 0;
                            for (final Cms.Site st : sites) {
                                if (!q.isEmpty()
                                        && (st.name == null
                                                || !st.name.toLowerCase(Locale.ROOT).contains(q))) {
                                    continue;
                                }
                                if (rendered >= 36) break;
                                if (curRow == null || colCount >= 2) {
                                    curRow = a.row();
                                    LinearLayout.LayoutParams rLp =
                                            new LinearLayout.LayoutParams(-1, -2);
                                    rLp.bottomMargin = a.dp(7);
                                    chipsHost.addView(curRow, rLp);
                                    colCount = 0;
                                }
                                boolean sel = st.key != null && st.key.equals(activeKey);
                                TextView pill =
                                        a.text(
                                                (sel ? "✓ " : "") + st.name,
                                                12.2f,
                                                sel ? Color.WHITE : p.textPrimary);
                                pill.setTypeface(null, sel ? Typeface.BOLD : Typeface.NORMAL);
                                pill.setSingleLine(true);
                                pill.setEllipsize(TextUtils.TruncateAt.END);
                                pill.setGravity(Gravity.CENTER);
                                pill.setPadding(a.dp(10), a.dp(7.5f), a.dp(10), a.dp(7.5f));
                                GradientDrawable pBg = new GradientDrawable();
                                pBg.setCornerRadius(a.dp(999f));
                                pBg.setColor(
                                        sel ? 0xFF2563EB : (p.isDark ? 0xFF272D3F : 0xFFEEF2F8));
                                pill.setBackground(pBg);
                                MobileMotion.bindTactilePress(pill, 0.96f);
                                pill.setOnClickListener(
                                        v -> {
                                            tickHaptic(v);
                                            SourcePicker.commitSelectedSiteForCrashGuard(a, st.key);
                                            closeLiftedCardPopup(
                                                    () -> {
                                                        if (shell != null) {
                                                            closeWalletHub();
                                                            shell.switchActiveVodSiteInPlace(st);
                                                        }
                                                    });
                                        });
                                LinearLayout.LayoutParams cLp =
                                        new LinearLayout.LayoutParams(0, -2, 1f);
                                if (colCount == 0) cLp.rightMargin = a.dp(7);
                                curRow.addView(pill, cLp);
                                colCount++;
                                rendered++;
                            }
                            if (curRow != null && colCount == 1) {
                                curRow.addView(
                                        new View(a), new LinearLayout.LayoutParams(0, 1, 1f));
                            }
                        };
                renderSiteCapsules[0].run();
                box.addView(chipsHost, new LinearLayout.LayoutParams(-1, -2));
            }
        }

        private List<WalletPassItem> buildLiveDeckItems(final Runnable onRefresh) {
            List<LiveCatalog.Source> rawSources = LiveController.allSourcesFor(a);
            boolean mergeOn = a.prefs != null && a.prefs.getBoolean(Prefs.LIVE_MERGE_SOURCES, true);
            boolean hqOn = a.prefs != null && a.prefs.getBoolean(Prefs.LIVE_HIGH_QUALITY, true);

            if (rawSources == null || rawSources.isEmpty()) {
                headerSubTv.setText("支持 M3U / TXT 直播源与综合订阅内置直播");
                WalletCardArtSpec emptyTheme =
                        assignDeckCardThemes(
                                        Collections.singletonList(
                                                new DeckThemeSeed(
                                                        "live-empty", "", "添加直播源卡片", true, false)))
                                .get("live-empty");
                return Collections.singletonList(
                        new WalletPassItem(
                                "live:empty",
                                emptyTheme,
                                "添加直播源卡片",
                                "支持 M3U / TXT 频道列表，或导入含直播频道的 TVBox 综合源",
                                "点击添加",
                                STATUS_GOLD,
                                "IPTV · LIVE PASS",
                                "EPG 节目单",
                                "导入后自动支持同名频道多线合并与卡顿自动换线",
                                "IPTV",
                                "立即导入地址 ↗",
                                () -> SourceController.showLiveImportDialog(a, onRefresh),
                                null,
                                null));
            }

            List<DeckThemeSeed> seeds = new ArrayList<>(rawSources.size());
            int enabledCount = 0;
            int firstEnabledIdx = -1;
            for (int i = 0; i < rawSources.size(); i++) {
                LiveCatalog.Source s = rawSources.get(i);
                if (s != null && s.enabled) {
                    enabledCount++;
                    if (firstEnabledIdx < 0) firstEnabledIdx = i;
                }
                seeds.add(
                        new DeckThemeSeed(
                                "live:" + i + ":" + (s.url == null ? "" : s.url),
                                s.url,
                                s.name,
                                true,
                                false));
            }
            Map<String, WalletCardArtSpec> themes = assignDeckCardThemes(seeds);
            String lastUrl =
                    a.prefs != null ? a.prefs.getString(Prefs.LIVE_LAST_SOURCE_URL, "") : "";

            List<WalletPassItem> backCards = new ArrayList<>();
            List<WalletPassItem> disabledCards = new ArrayList<>();
            WalletPassItem frontActive = null;

            for (int i = 0; i < rawSources.size(); i++) {
                final LiveCatalog.Source src = rawSources.get(i);
                String key = "live:" + i + ":" + (src.url == null ? "" : src.url);
                WalletCardArtSpec spec = themes.get(key);
                final String sName =
                        (src.name == null || src.name.trim().isEmpty())
                                ? ("直播源 " + (i + 1))
                                : src.name.trim();
                boolean isPrimary =
                        src.enabled
                                && ((!lastUrl.isEmpty() && lastUrl.equals(src.url))
                                        || (lastUrl.isEmpty() && i == firstEnabledIdx));

                List<QuickTileSpec> tiles = new ArrayList<>(4);
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_PLAY,
                                src.enabled ? "观看此源" : "启用观看",
                                0xFF16A34A,
                                false,
                                false,
                                () -> {
                                    if (!src.enabled) {
                                        SourceController.setLiveSourceEnabled(a, src, true);
                                    }
                                    if (src.url != null && !src.url.isEmpty()) {
                                        a.prefs
                                                .edit()
                                                .putString(Prefs.LIVE_LAST_SOURCE_URL, src.url)
                                                .apply();
                                    }
                                    closeWalletHub();
                                    if (shell != null) {
                                        shell.switchTab(MobileRootShell.TAB_LIVE, true);
                                    }
                                }));
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_EDIT,
                                "编辑直播源",
                                0xFF7C3AED,
                                false,
                                false,
                                () ->
                                        SourceController.showEditLiveSourceSheet(
                                                a, src, () -> closeLiftedCardPopup(onRefresh))));
                tiles.add(
                        new QuickTileSpec(
                                src.enabled ? MobileIcons.IC_CLOSE : MobileIcons.IC_CHECK,
                                src.enabled ? "关闭此源" : "启用此源",
                                src.enabled ? 0xFFD97706 : 0xFF16A34A,
                                false,
                                false,
                                () -> {
                                    boolean next = !src.enabled;
                                    SourceController.setLiveSourceEnabled(a, src, next);
                                    a.toast((next ? "已启用直播源：" : "已关闭直播源：") + sName);
                                    closeLiftedCardPopup(onRefresh);
                                }));
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_SLIDERS,
                                "管理全部",
                                0xFF0284C7,
                                false,
                                false,
                                () -> SourceController.showLiveImportDialog(a, onRefresh)));

                String kindTag =
                        src.custom
                                ? "自定义"
                                : (LiveQualityPolicy.isEmbyLiveUrl(src.url) ? "Emby" : "订阅内置");
                WalletPassItem item =
                        new WalletPassItem(
                                "live:" + i,
                                spec,
                                sName,
                                (src.enabled ? "" : "已关闭 · ")
                                        + kindTag
                                        + " · "
                                        + compactUrlHost(src.url),
                                !src.enabled
                                        ? "已关闭"
                                        : (isPrimary
                                                ? (mergeOn && enabledCount > 1 ? "聚合主源" : "当前启用")
                                                : "已启用"),
                                !src.enabled
                                        ? STATUS_NEUTRAL
                                        : (isPrimary ? STATUS_GOLD : STATUS_GREEN),
                                "IPTV · LIVE PASS",
                                hqOn ? "高清 / IPv6 优选" : "标准画质",
                                src.url,
                                spec.monogram,
                                "观看 / 编辑 / 启停 ↗",
                                null,
                                tiles,
                                (box, closePopup, ref) -> {
                                    TextView info =
                                            a.text(
                                                    (src.enabled
                                                                    ? (mergeOn
                                                                            ? "当前已启用并参与同名频道智能合并；"
                                                                            : "当前已启用（单源独立频道模式）；")
                                                                    : "当前已关闭，不会出现在直播频道列表或聚合池；")
                                                            + "支持单独编辑名称、地址与一键启停。",
                                                    12.8f,
                                                    p.textSecondary);
                                    box.addView(info);
                                    if (src.url != null && !src.url.isEmpty()) {
                                        TextView uTv = a.text(src.url, 11.5f, p.textTertiary);
                                        uTv.setSingleLine(true);
                                        uTv.setEllipsize(TextUtils.TruncateAt.MIDDLE);
                                        uTv.setPadding(0, a.dp(6), 0, 0);
                                        box.addView(uTv);
                                    }
                                });
                if (!src.enabled) {
                    disabledCards.add(item);
                } else if (isPrimary && frontActive == null) {
                    frontActive = item;
                } else {
                    backCards.add(item);
                }
            }
            if (frontActive != null) backCards.add(0, frontActive);
            backCards.addAll(disabledCards);
            headerSubTv.setText(
                    "已启用 "
                            + enabledCount
                            + " / "
                            + rawSources.size()
                            + " 张直播卡 · "
                            + (mergeOn ? "同名合并已开启" : "单源过滤"));
            return backCards;
        }

        private List<WalletPassItem> buildNetdiskDeckItems(final Runnable onRefresh) {
            List<WalletPassItem> unlogged = new ArrayList<>();
            List<WalletPassItem> logged = new ArrayList<>();
            int loggedCount = 0;

            for (final NetdiskPassMeta meta : ALL_11_DRIVES) {
                final boolean isLogged = AccountPanel.isDriveLoggedIn(a, meta.key);
                final boolean ucTvReady =
                        "uc".equals(meta.key) && NetdiskStore.hasUcTvCredential(a);
                if (isLogged) loggedCount++;

                WalletCardArtSpec theme = netdiskCardTheme(meta.key);
                String statusText = ucTvReady ? "双端加速" : (isLogged ? "已连接" : "未授权");
                String statusKind = isLogged ? STATUS_GREEN : STATUS_NEUTRAL;
                boolean supportsNativeQr = meta.coreDrive || ExtendedQrLogin.supports(meta.key);

                List<QuickTileSpec> tiles = new ArrayList<>(4);
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_SPARKLE,
                                supportsNativeQr ? "扫码授权" : "账号授权",
                                0xFF2563EB,
                                false,
                                false,
                                () -> {
                                    if (supportsNativeQr) {
                                        PersonalNetdiskBrowser.showQrLoginSheet(
                                                a, meta.key, true, onRefresh);
                                    } else {
                                        AccountPanel.openExtendedDriveFromWallet(
                                                a, meta.key, onRefresh);
                                    }
                                }));
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_FOLDER,
                                "浏览云盘",
                                0xFF059669,
                                !(meta.coreDrive && isLogged),
                                false,
                                () -> {
                                    closeWalletHub();
                                    PersonalNetdiskBrowser.openDriveFiles(a, meta.key);
                                }));
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_LINK,
                                "粘贴凭据",
                                0xFF0284C7,
                                false,
                                false,
                                () -> {
                                    if (meta.coreDrive) {
                                        PersonalNetdiskBrowser.showManualCredentialSheet(
                                                a, meta.key, onRefresh);
                                    } else {
                                        AccountPanel.openExtendedDriveFromWallet(
                                                a, meta.key, onRefresh);
                                    }
                                }));
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_REFRESH,
                                "一键同步",
                                0xFF7C3AED,
                                !isLogged,
                                false,
                                () -> syncAllNetdiskCookies(a, onRefresh)));

                WalletPassItem item =
                        new WalletPassItem(
                                "drive:" + meta.key,
                                theme,
                                meta.title,
                                meta.subtitle,
                                statusText,
                                statusKind,
                                supportsNativeQr ? "原生扫码" : "多仓会话",
                                isLogged ? "本机加密存储" : "轻点授权",
                                isLogged ? "已加密保存凭据 · 可直接原画起播并同步全站" : "授权后自动分发至全部网盘片源",
                                meta.emblem,
                                "授权 / 浏览 ↗",
                                null,
                                tiles,
                                (box, closePopup, ref) -> {
                                    TextView st =
                                            a.text(
                                                    isLogged
                                                            ? "● 已加密保存凭据 · 可直接浏览云盘与 4K 原画播放"
                                                            : "○ 尚未保存授权 · 支持扫码登录或手动粘贴 Cookie /"
                                                                    + " Token",
                                                    13.2f,
                                                    isLogged ? 0xFF10B981 : p.textPrimary);
                                    st.setTypeface(null, Typeface.BOLD);
                                    box.addView(st);

                                    if ("uc".equals(meta.key)) {
                                        TextView ucBtn =
                                                a.text(
                                                        ucTvReady
                                                                ? "✓ UC TV 多端加速码②已就绪（点击更新）"
                                                                : "＋ 扫 UC TV 多端加速码②（解锁高码率直链）",
                                                        12.8f,
                                                        Color.WHITE);
                                        ucBtn.setTypeface(null, Typeface.BOLD);
                                        ucBtn.setGravity(Gravity.CENTER);
                                        ucBtn.setPadding(a.dp(14), a.dp(10), a.dp(14), a.dp(10));
                                        GradientDrawable uBg = new GradientDrawable();
                                        uBg.setColor(0xFFF97316);
                                        uBg.setCornerRadius(a.dp(14f));
                                        ucBtn.setBackground(uBg);
                                        MobileMotion.bindTactilePress(ucBtn, 0.96f);
                                        ucBtn.setOnClickListener(
                                                v ->
                                                        closeLiftedCardPopup(
                                                                () ->
                                                                        PersonalNetdiskBrowser
                                                                                .showQrLoginSheet(
                                                                                        a,
                                                                                        NetdiskStore
                                                                                                .DRIVE_UC_TV,
                                                                                        true,
                                                                                        onRefresh)));
                                        LinearLayout.LayoutParams uLp =
                                                new LinearLayout.LayoutParams(-1, -2);
                                        uLp.topMargin = a.dp(11);
                                        box.addView(ucBtn, uLp);
                                    }

                                    if (isLogged) {
                                        TextView outBtn = a.text("移除此网盘授权", 12.8f, 0xFFE11D48);
                                        outBtn.setTypeface(null, Typeface.BOLD);
                                        outBtn.setGravity(Gravity.CENTER);
                                        outBtn.setPadding(a.dp(14), a.dp(10), a.dp(14), a.dp(10));
                                        GradientDrawable oBg = new GradientDrawable();
                                        oBg.setColor(p.isDark ? 0x24E11D48 : 0x14E11D48);
                                        oBg.setCornerRadius(a.dp(14f));
                                        outBtn.setBackground(oBg);
                                        MobileMotion.bindTactilePress(outBtn, 0.96f);
                                        outBtn.setOnClickListener(
                                                v ->
                                                        closeLiftedCardPopup(
                                                                () ->
                                                                        MobileBottomSheet
                                                                                .showConfirm(
                                                                                        a,
                                                                                        "退出「"
                                                                                                + meta.title
                                                                                                + "」？",
                                                                                        "将清除本机保险箱及插件目录中的该网盘凭据。",
                                                                                        "退出账号",
                                                                                        true,
                                                                                        () ->
                                                                                                NetdiskCookieSync
                                                                                                        .purgeDriveCredentialsEverywhere(
                                                                                                                a,
                                                                                                                meta.key,
                                                                                                                () -> {
                                                                                                                    a
                                                                                                                            .toast(
                                                                                                                                    "已移除授权");
                                                                                                                    onRefresh
                                                                                                                            .run();
                                                                                                                }))));
                                        LinearLayout.LayoutParams oLp =
                                                new LinearLayout.LayoutParams(-1, -2);
                                        oLp.topMargin = a.dp(10);
                                        box.addView(outBtn, oLp);
                                    }
                                });
                if (isLogged) logged.add(item);
                else unlogged.add(item);
            }

            // Connected emerald passes pinned to top #1, unlogged drives stacked below!
            List<WalletPassItem> ordered = new ArrayList<>(ALL_11_DRIVES.length);
            ordered.addAll(logged);
            ordered.addAll(unlogged);
            headerSubTv.setText("已授权 " + loggedCount + " / 11 家云盘 · 双指捏合调整间距");
            return ordered;
        }

        private List<WalletPassItem> buildMediaLibraryDeckItems(final Runnable onRefresh) {
            List<JSONObject> embyList = MobileEmbyAccounts.listSaved(a);
            List<AlistEngine.MountConfig> alistMounts = AlistAccounts.list(a);
            String webdavUrl =
                    a.prefs != null ? a.prefs.getString(Prefs.WEBDAV_URL, "").trim() : "";
            boolean hasWebdav = !webdavUrl.isEmpty();

            List<WalletPassItem> idleProtocols = new ArrayList<>();
            List<WalletPassItem> activeCards = new ArrayList<>();

            // 1. Connected Emby / Jellyfin / Plex server cards
            boolean hasEmby = false;
            boolean hasJellyfin = false;
            for (int i = 0; i < embyList.size(); i++) {
                final JSONObject em = embyList.get(i);
                String rawName = em.optString("name", "Emby 媒体库");
                String base = em.optString("base", "");
                boolean isJf =
                        rawName.toLowerCase(Locale.ROOT).contains("jellyfin")
                                || base.toLowerCase(Locale.ROOT).contains("jellyfin");
                if (isJf) hasJellyfin = true;
                else hasEmby = true;
                WalletCardArtSpec spec = mediaServerCardTheme(isJf ? "Jellyfin" : "Emby");
                List<QuickTileSpec> tiles = new ArrayList<>(2);
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_PLAY,
                                "进入媒体库",
                                0xFF10B981,
                                false,
                                false,
                                () -> {
                                    closeWalletHub();
                                    EmbyEngine.openManager(a);
                                }));
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_PLUS,
                                "新增服务器",
                                0xFF2563EB,
                                false,
                                false,
                                () -> MobileEmbyAccounts.connect(a, s -> onRefresh.run())));
                activeCards.add(
                        new WalletPassItem(
                                "emby:" + i,
                                spec,
                                rawName,
                                base.isEmpty() ? "家庭私有影音服务器" : compactUrlHost(base),
                                "已连接",
                                STATUS_GREEN,
                                isJf ? "OPEN · JELLYFIN" : "MEDIA · EMBY",
                                "原画硬件直连",
                                base,
                                isJf ? "JF" : "EMBY",
                                "浏览 / 管理 ↗",
                                null,
                                tiles,
                                (box, closePopup, ref) -> {
                                    box.addView(
                                            a.text(
                                                    "已连接私有媒体库：" + (base.isEmpty() ? rawName : base),
                                                    13f,
                                                    p.textPrimary));
                                }));
            }

            // 2. Connected AList v3 mounts
            for (int i = 0; i < alistMounts.size(); i++) {
                final AlistEngine.MountConfig m = alistMounts.get(i);
                WalletCardArtSpec spec = mediaServerCardTheme("AList");
                List<QuickTileSpec> tiles = new ArrayList<>(2);
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_FOLDER,
                                "管理挂载",
                                0xFF4F46E5,
                                false,
                                false,
                                () -> AlistAccounts.openManager(a, onRefresh)));
                tiles.add(
                        new QuickTileSpec(
                                MobileIcons.IC_SWITCH_SOURCE,
                                "切换浏览",
                                0xFF0284C7,
                                false,
                                false,
                                () -> {
                                    closeWalletHub();
                                    if (shell != null) shell.showQuickSourceAndModeSheet();
                                }));
                activeCards.add(
                        new WalletPassItem(
                                "alist:" + m.id,
                                spec,
                                "AList · " + m.name,
                                compactUrlHost(m.baseUrl) + m.rootPath,
                                "已挂载",
                                STATUS_GREEN,
                                "MOUNT · ALIST",
                                "全目录直链起播",
                                m.baseUrl + m.rootPath,
                                "AL",
                                "管理挂载 ↗",
                                null,
                                tiles,
                                (box, closePopup, ref) ->
                                        box.addView(
                                                a.text(
                                                        "挂载路径：" + m.baseUrl + m.rootPath,
                                                        13f,
                                                        p.textPrimary))));
            }

            // 3. Connected WebDAV
            if (hasWebdav) {
                WalletCardArtSpec spec = mediaServerCardTheme("WebDAV");
                List<QuickTileSpec> tiles =
                        Collections.singletonList(
                                new QuickTileSpec(
                                        MobileIcons.IC_CLOUD_SYNC,
                                        "配置 WebDAV",
                                        0xFF2563EB,
                                        false,
                                        false,
                                        () -> CloudSyncDialog.show(a, onRefresh)));
                activeCards.add(
                        new WalletPassItem(
                                "webdav:active",
                                spec,
                                "WebDAV 云端库",
                                compactUrlHost(webdavUrl),
                                "已连接",
                                STATUS_GREEN,
                                "DAV · WEBDAV",
                                CloudSyncDialog.compactSettingsBadge(a),
                                webdavUrl,
                                "DAV",
                                "配置 / 同步 ↗",
                                null,
                                tiles,
                                (box, closePopup, ref) ->
                                        box.addView(
                                                a.text(
                                                        "已绑定 WebDAV 地址：" + webdavUrl,
                                                        13f,
                                                        p.textPrimary))));
            }

            // 4. All 6 Canonical Media Library Protocol Cards (1:1 HarmonyOS Servers.ets
            // MEDIA_BRANDS!)
            if (!hasEmby) {
                idleProtocols.add(
                        buildProtocolTemplatePass(
                                "Emby",
                                "Emby",
                                "私有影院服务器 · 原画串流与观影记录",
                                "MEDIA · EMBY",
                                "EMBY",
                                () -> EmbyEngine.openManager(a)));
            }
            if (!hasJellyfin) {
                idleProtocols.add(
                        buildProtocolTemplatePass(
                                "Jellyfin",
                                "Jellyfin",
                                "开源媒体中心 · 零订阅高码率直连",
                                "OPEN · JELLYFIN",
                                "JF",
                                () -> EmbyEngine.openManager(a)));
            }
            idleProtocols.add(
                    buildProtocolTemplatePass(
                            "Plex",
                            "Plex",
                            "家庭媒体中心 · 支持 DLNA / WebDAV / AList 桥接与直连",
                            "CINEMA · PLEX",
                            "PLEX",
                            () -> EmbyEngine.openManager(a)));
            if (!hasWebdav) {
                idleProtocols.add(
                        buildProtocolTemplatePass(
                                "WebDAV",
                                "WebDAV",
                                "远程目录 · 坚果云 / 群晖 / 飞牛挂载与云同步",
                                "DAV · WEBDAV",
                                "DAV",
                                () -> CloudSyncDialog.show(a, onRefresh)));
            }
            idleProtocols.add(
                    buildProtocolTemplatePass(
                            "SMB",
                            "SMB / NAS",
                            "局域网共享 · 群晖 / 威联通 / 飞牛 / 极空间 (支持 WebDAV/AList 网关)",
                            "LAN · SMB2/3",
                            "SMB",
                            () -> AlistAccounts.openManager(a, onRefresh)));
            if (alistMounts.isEmpty()) {
                idleProtocols.add(
                        buildProtocolTemplatePass(
                                "AList",
                                "AList / OpenList",
                                "多云盘统一挂载 · 全目录直链高速播放",
                                "MOUNT · ALIST",
                                "AL",
                                () -> AlistAccounts.openManager(a, onRefresh)));
            }

            List<WalletPassItem> all = new ArrayList<>(idleProtocols.size() + activeCards.size());
            all.addAll(activeCards);
            all.addAll(idleProtocols);
            int connectedTotal = embyList.size() + alistMounts.size() + (hasWebdav ? 1 : 0);
            headerSubTv.setText(
                    (connectedTotal > 0 ? ("已连接 " + connectedTotal + " 台 · ") : "")
                            + "6 大协议卡包 · 双指捏合调距");
            return all;
        }

        private WalletPassItem buildProtocolTemplatePass(
                String kind,
                String title,
                String subtitle,
                String tag,
                String emblem,
                final Runnable onConnect) {
            WalletCardArtSpec spec = mediaServerCardTheme(kind);
            List<QuickTileSpec> tiles =
                    Collections.singletonList(
                            new QuickTileSpec(
                                    MobileIcons.IC_PLUS,
                                    "连接 " + title,
                                    0xFF2563EB,
                                    false,
                                    false,
                                    onConnect));
            return new WalletPassItem(
                    "tpl:" + kind.toLowerCase(Locale.ROOT),
                    spec,
                    title,
                    subtitle,
                    "去连接",
                    STATUS_NEUTRAL,
                    tag,
                    "4K 原盘直通",
                    subtitle,
                    emblem,
                    "连接 ↗",
                    null,
                    tiles,
                    (box, closePopup, ref) -> {
                        TextView desc =
                                a.text(
                                        subtitle + "\n点击上方「连接 " + title + "」即可配置服务器地址与凭据。",
                                        13f,
                                        p.textSecondary);
                        box.addView(desc);
                    });
        }
    }

    private static final class NetdiskPassMeta {
        final String key;
        final String title;
        final String subtitle;
        final String emblem;
        final boolean coreDrive;

        NetdiskPassMeta(
                String key, String title, String subtitle, String emblem, boolean coreDrive) {
            this.key = key;
            this.title = title;
            this.subtitle = subtitle;
            this.emblem = emblem;
            this.coreDrive = coreDrive;
        }
    }

    private static final NetdiskPassMeta[] ALL_11_DRIVES = {
        new NetdiskPassMeta("quark", "夸父 4K · 夸克网盘", "臻彩视界 · 扫码秒播与云盘直连", "夸克", true),
        new NetdiskPassMeta("uc", "优汐 4K · UC 网盘", "极速原画 · Web + TV 双码多端加速", "UC", true),
        new NetdiskPassMeta("ali", "阿狸 4K · 阿里云盘", "原盘直连 · Open Token 秒速起播", "阿狸", true),
        new NetdiskPassMeta("baidu", "嘟嘟 4K · 百度网盘", "海量片源 · 原画直链与云端追剧", "百度", true),
        new NetdiskPassMeta("115", "115 原画网盘", "蓝光原盘 · ISO / BDMV 极速直链", "115", false),
        new NetdiskPassMeta("thunder", "迅雷 4K 云盘", "云播直连 · 磁链秒存边下边播", "迅雷", false),
        new NetdiskPassMeta("guangya", "光鸭 4K 云盘", "高清直连 · 轻量云端秒播", "光鸭", false),
        new NetdiskPassMeta("189", "天翼 189 云盘", "家庭云端 · 电信宽带高速直连", "189", false),
        new NetdiskPassMeta("139", "移动 139 云盘", "臻享云盘 · 稳定不限速直链", "139", false),
        new NetdiskPassMeta("123", "123 云盘直链", "4K 原盘 · 高速免限流直连", "123", false),
        new NetdiskPassMeta("pikpak", "PikPak 云播", "海外高速云播 · 磁链秒取直连", "Pik", false)
    };

    private static String resolveSiteEngineLabel(Cms.Site st) {
        if (st == null) return "原生";
        String api = st.api == null ? "" : st.api.toLowerCase(Locale.ROOT);
        if (api.contains("catpaw")) return "CatPaw";
        if (api.endsWith(".py") || api.contains("py_")) return "Python";
        if (api.endsWith(".js") || api.contains("drpy")) return "QuickJS";
        if (api.startsWith("csp_")) return "JAR / CSP";
        if (SourceController.isConfigOrNetdiskSite(st)) return "网盘 / 配置";
        return "CMS 直连";
    }

    private static void showAddMediaLibrarySheet(final MainActivity a, final Runnable onRefresh) {
        String[] opts = {
            "Emby / Jellyfin 私有影音服务器", "AList / OpenList 网盘挂载 (v3)", "WebDAV 云端存储与多端同步"
        };
        MobileBottomSheet.showPicker(
                a,
                "添加个人资源库卡片",
                "连接家庭 NAS、私有影院服务器或自建网盘挂载",
                opts,
                -1,
                idx -> {
                    if (idx == 0) {
                        EmbyEngine.openManager(a);
                    } else if (idx == 1) {
                        AlistAccounts.openManager(a, onRefresh);
                    } else if (idx == 2) {
                        CloudSyncDialog.show(a, onRefresh);
                    }
                });
    }

    private static void syncAllNetdiskCookies(final MainActivity a, final Runnable onRefresh) {
        a.toast("正在同步网盘 Cookie 到所有订阅源…");
        NetdiskCookieSync.syncAllSourcesAsync(
                a,
                true,
                report -> {
                    if (report == null) {
                        a.toast("同步失败，请稍后重试");
                    } else if (report.driveCount <= 0) {
                        a.toast("尚未配置可同步的网盘凭据，请先点击网盘卡扫码登录");
                    } else {
                        a.toast(
                                "已同步 "
                                        + report.driveCount
                                        + " 个网盘至 "
                                        + Math.max(1, report.subscriptionCount)
                                        + " 个订阅 / "
                                        + report.siteCount
                                        + " 个站点");
                    }
                    if (onRefresh != null) onRefresh.run();
                });
    }

    private static String compactUrlHost(String rawUrl) {
        if (rawUrl == null || rawUrl.trim().isEmpty()) return "本机配置";
        String u = rawUrl.trim();
        if (u.startsWith("file:")) return "本地文件配置";
        try {
            java.net.URI uri = java.net.URI.create(u);
            String host = uri.getHost();
            if (host != null && !host.isEmpty()) {
                String path = uri.getPath();
                if (path != null && path.length() > 1) {
                    int slash = path.lastIndexOf('/');
                    String tail = slash >= 0 ? path.substring(slash + 1) : path;
                    if (!tail.isEmpty() && tail.length() <= 20) {
                        return host + " / " + tail;
                    }
                }
                return host;
            }
        } catch (Exception ignored) {
        }
        return u.length() > 34 ? (u.substring(0, 32) + "…") : u;
    }

    private static void tickHaptic(View v) {
        if (v == null) return;
        try {
            int code = Build.VERSION.SDK_INT >= 34 ? 26 : HapticFeedbackConstants.CLOCK_TICK;
            v.performHapticFeedback(code);
        } catch (Throwable ignored) {
        }
    }
}
