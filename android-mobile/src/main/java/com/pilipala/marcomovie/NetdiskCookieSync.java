package com.pilipala.marcomovie;

import android.content.Context;
import android.content.SharedPreferences;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Unified 11-drive netdisk credential vault and cross-subscription / multi-depot ({@code 多仓})
 * synchronizer for Android Mobile.
 *
 * <p>Preserves {@link NetdiskStore} as the authoritative encrypted store for the 4 core personal
 * drives ({@code quark}, {@code uc}, {@code baidu}, {@code ali}) while vaulting the 7 extended
 * drives ({@code 115}, {@code pikpak}, {@code thunder}, {@code 189}, {@code 139}, {@code 123},
 * {@code bili}) in app-private {@link #VAULT_PREF_NAME}. One-click sync fans out credentials
 * across:
 *
 * <ul>
 *   <li>All spider runtime directories ({@code TV/}, {@code catpaw/}, {@code catpaw/<hash>/state/},
 *       {@code tv_config/}, {@code tvfan/}, {@code fatcat/})
 *   <li>Active subscription ({@code MainActivity.config})
 *   <li>All saved subscriptions in {@link ConfigLibrary}
 *   <li>All cached and fetched multi-depot ({@code _marco_depots}) child repositories, including
 *       QuickJS ({@code js-source-*}) and WebView JS fallback ({@code wvjs-source-*}) per-site
 *       stores and {@code catpaw://<hash>} state files.
 * </ul>
 */
final class NetdiskCookieSync {
    static final String VAULT_PREF_NAME = "marco_netdisk_vault";
    static final String SCOPED_ACCOUNT_PATH = "/file/account/";
    private static final String WEX_PREFS = "NewWexFnw_preferences";
    private static final String KEY_CRED_PREFIX = "cred_";
    private static final String KEY_TS_PREFIX = "ts_";

    static final String[] SUPPORTED_DRIVES = {
        "quark", "uc", "ali", "baidu", "115", "guangya", "pikpak", "thunder", "189", "139", "123",
        "bili"
    };

    static final String[] EXTENDED_DRIVES = {
        "115", "guangya", "pikpak", "thunder", "189", "139", "123", "bili"
    };

    private static final String[] UNIFIED_JSON_NAMES = {
        "tokenm.json",
        "pan_config.json",
        "wexfnwconfig.json",
        "config_center.json",
        "cloud-drive.json",
        "cloud_drive.json",
        "token.json",
        "cookie.json",
        "cookies.json",
        "drive.json",
        "wex.json",
        "wex_config.json",
        "local_config.json"
    };

    private static final String[] PG_CACHE_FILES = {
        ".quark_user.pg",
        ".uc_user.pg",
        ".baidu_user.pg",
        ".115.pg",
        ".ali.pg",
        ".yd_user.pg",
        ".ty_user.pg",
        ".xunlei_user.pg",
        ".pikpak.pg"
    };

    private static final int MAX_UNCACHED_DEPOTS = 30;
    private static final int DEPOT_FETCH_POOL_SIZE = 4;
    private static final long DEPOT_FETCH_TIMEOUT_SECONDS = 8L;

    private static final Object SYNC_LOCK = new Object();
    // Tokens are issued only by an explicit sync and grant access to one app-private file.
    private static final Map<String, String> fileGrants = new LinkedHashMap<>();

    interface SyncCallback {
        void onComplete(FullSyncReport report);
    }

    static final class FullSyncReport {
        final int driveCount;
        final int subscriptionCount;
        final int depotCount;
        final int siteCount;
        final int filesWritten;
        final int evictedEngines;
        final boolean vaultUpdated;

        FullSyncReport(
                int driveCount,
                int subscriptionCount,
                int depotCount,
                int siteCount,
                int filesWritten,
                int evictedEngines,
                boolean vaultUpdated) {
            this.driveCount = driveCount;
            this.subscriptionCount = subscriptionCount;
            this.depotCount = depotCount;
            this.siteCount = siteCount;
            this.filesWritten = filesWritten;
            this.evictedEngines = evictedEngines;
            this.vaultUpdated = vaultUpdated;
        }
    }

    private NetdiskCookieSync() {}

    // Earlier releases mirrored a single ambiguous account into both providers.
    private static String vaultKey(String key) {
        return "pikpak".equals(key) ? "cred_pikpak_independent" : KEY_CRED_PREFIX + key;
    }

    static void discardAmbiguousAccounts(Map<String, String> found, String oldDigest) {
        String pikpak = found.get("pikpak"), guangya = found.get("guangya");
        boolean duplicate = pikpak != null && pikpak.equals(guangya);
        if (duplicate || (pikpak != null && sha256(pikpak).equals(oldDigest)))
            found.remove("pikpak");
        if (duplicate || (guangya != null && sha256(guangya).equals(oldDigest)))
            found.remove("guangya");
    }

    private static String legacyDriveDigest(SharedPreferences vault) {
        String oldKey = KEY_CRED_PREFIX + "pikpak";
        String digestKey = "legacy_pikpak_guangya_digest";
        String old = vault.getString(oldKey, "");
        if (old.isEmpty()) return vault.getString(digestKey, "");
        String digest = sha256(old);
        vault.edit().remove(oldKey).putString(digestKey, digest).apply();
        return digest;
    }

    static String readPluginAccount(Context ctx, String drive) {
        Context app = ctx.getApplicationContext();
        synchronized (SYNC_LOCK) {
            Map<String, String> accounts =
                    harvestDirectorySet(buildHarvestDirs(app), listSpiderPrefXmlFiles(app));
            discardAmbiguousAccounts(
                    accounts,
                    legacyDriveDigest(
                            app.getSharedPreferences(VAULT_PREF_NAME, Context.MODE_PRIVATE)));
            String value = accounts.get(drive);
            return value != null && isValidCredentialForDrive(drive, value) ? value : "";
        }
    }

    static String displayNameForDrive(String driveKey) {
        if (driveKey == null) return "";
        String k = driveKey.trim().toLowerCase(Locale.ROOT);
        switch (k) {
            case "quark":
                return "夸克网盘";
            case "uc":
                return "UC 网盘";
            case "uc_tv":
                return "UC TV 多端加速";
            case "baidu":
                return "百度网盘";
            case "ali":
                return "阿里云盘";
            case "115":
                return "115 网盘";
            case "pikpak":
                return "PikPak";
            case "guangya":
                return "光鸭盘";
            case "thunder":
                return "迅雷云盘";
            case "189":
                return "天翼云盘";
            case "139":
                return "移动云盘";
            case "123":
                return "123 云盘";
            case "bili":
                return "哔哩哔哩";
            default:
                return driveKey;
        }
    }

    static String credentialFieldHintForDrive(String driveKey) {
        if ("ali".equalsIgnoreCase(driveKey)) {
            return "阿里云盘 Refresh Token（通常为 32 位以上字母数字）";
        }
        if ("123".equalsIgnoreCase(driveKey) || "189".equalsIgnoreCase(driveKey)) {
            return "输入该网盘 Cookie、Token 或 JSON 授权配置";
        }
        return "粘贴该网盘完整 Cookie 或授权 Token";
    }

    static boolean isCoreDrive(String driveKey) {
        return !NetdiskStore.normalizeDriveKey(driveKey).isEmpty();
    }

    static boolean isValidCredentialForDrive(String driveKey, String raw) {
        if (raw == null) return false;
        String s = raw.trim();
        if (s.length() < 8) return false;
        String lower = s.toLowerCase(Locale.ROOT);
        if ("null".equals(lower)
                || "undefined".equals(lower)
                || "{}".equals(s)
                || "[]".equals(s)
                || "none".equals(lower)
                || "<none>".equals(lower)) {
            return false;
        }
        if (lower.startsWith("http://") || lower.startsWith("https://")) {
            return false;
        }
        if (lower.contains("<html")
                || lower.contains("<!doctype")
                || lower.contains("404 not found")
                || lower.contains("502 bad gateway")
                || lower.contains("nginx/")
                || lower.startsWith("basic <html")) {
            return false;
        }
        if (s.startsWith("./") || s.startsWith("/")) {
            return false;
        }
        if (s.contains("未登录") || s.contains("未绑定") || s.contains("请扫码")) {
            return false;
        }
        String core = NetdiskStore.normalizeDriveKey(driveKey);
        if (!core.isEmpty()) {
            return NetdiskStore.isCredentialUsable(core, s);
        }
        if (NetdiskStore.DRIVE_UC_TV.equalsIgnoreCase(driveKey)) {
            return NetdiskStore.parseUcTvCredential(s, "") != null;
        }
        return s.length() >= 10;
    }

    static String normalizeCredentialValue(String driveKey, String raw) {
        if (raw == null) return "";
        String s = raw.trim();
        if ("ali".equalsIgnoreCase(driveKey)) {
            if (s.startsWith("{") && s.endsWith("}")) {
                try {
                    JSONObject obj = new JSONObject(s);
                    for (String k :
                            new String[] {
                                "refresh_token", "ali_token", "aliToken", "token", "refreshToken"
                            }) {
                        String inner = obj.optString(k, "").trim();
                        if (isValidCredentialForDrive("ali", inner)) {
                            return NetdiskStore.extractAliRefreshToken(inner);
                        }
                    }
                } catch (Throwable ignored) {
                }
            }
            String token = NetdiskStore.extractAliRefreshToken(s);
            return isValidCredentialForDrive("ali", token) ? token : "";
        }
        return isValidCredentialForDrive(driveKey, s) ? s : "";
    }

    private static String toExternalCredential(String driveKey, String raw) {
        if (raw == null) return "";
        String trimmed = raw.trim();
        if ("ali".equalsIgnoreCase(driveKey)) {
            return NetdiskStore.extractAliRefreshToken(trimmed);
        }
        return trimmed;
    }

    static boolean hasExtendedVaultCredential(Context ctx, String driveKey) {
        if (ctx == null || driveKey == null || driveKey.trim().isEmpty()) return false;
        String dk = driveKey.trim().toLowerCase(Locale.ROOT);
        if (isCoreDrive(dk)) {
            return !NetdiskStore.getCredential(ctx.getApplicationContext(), dk).isEmpty();
        }
        try {
            SharedPreferences sp =
                    ctx.getApplicationContext()
                            .getSharedPreferences(VAULT_PREF_NAME, Context.MODE_PRIVATE);
            String val = sp.getString(vaultKey(dk), "");
            return isValidCredentialForDrive(dk, val);
        } catch (Throwable ignored) {
            return false;
        }
    }

    static String getDriveCredential(Context ctx, String driveKey) {
        if (ctx == null || driveKey == null || driveKey.trim().isEmpty()) return "";
        Context app = ctx.getApplicationContext();
        String dk = driveKey.trim().toLowerCase(Locale.ROOT);
        if (isCoreDrive(dk)) {
            String coreVal = NetdiskStore.getCredential(app, dk);
            return toExternalCredential(dk, coreVal);
        }
        try {
            SharedPreferences sp = app.getSharedPreferences(VAULT_PREF_NAME, Context.MODE_PRIVATE);
            String val = sp.getString(vaultKey(dk), "");
            return isValidCredentialForDrive(dk, val) ? val.trim() : "";
        } catch (Throwable ignored) {
            return "";
        }
    }

    static Map<String, String> readUnifiedVaultMap(Context ctx) {
        Map<String, String> out = new LinkedHashMap<>();
        if (ctx == null) return out;
        Context app = ctx.getApplicationContext();
        NetdiskStore.KeyValueStore store = NetdiskStore.storeFor(app);
        SharedPreferences vaultSp = app.getSharedPreferences(VAULT_PREF_NAME, Context.MODE_PRIVATE);
        for (String drive : SUPPORTED_DRIVES) {
            if (isCoreDrive(drive)) {
                String cred = NetdiskStore.getCredential(store, drive);
                String ext = toExternalCredential(drive, cred);
                if (isValidCredentialForDrive(drive, ext)) {
                    out.put(drive, ext);
                }
            } else {
                String val = vaultSp.getString(vaultKey(drive), "");
                if (isValidCredentialForDrive(drive, val)) {
                    out.put(drive, val.trim());
                }
            }
        }
        return out;
    }

    static int countConfiguredDrives(Context ctx) {
        return readUnifiedVaultMap(ctx).size();
    }

    static boolean saveDirectExtendedCredential(MainActivity a, String driveKey, String rawCred) {
        return saveDirectExtendedCredential(a, driveKey, rawCred, null);
    }

    static boolean saveDirectExtendedCredential(
            MainActivity a, String driveKey, String rawCred, SyncCallback callback) {
        if (a == null || driveKey == null || driveKey.trim().isEmpty()) return false;
        String dk = driveKey.trim().toLowerCase(Locale.ROOT);
        String val = normalizeCredentialValue(dk, rawCred);
        if (val.isEmpty() || !isValidCredentialForDrive(dk, val)) return false;
        Context app = a.getApplicationContext();
        if (isCoreDrive(dk)) {
            NetdiskStore.setCredential(app, dk, val, "");
        } else {
            NetdiskStore.clearExplicitlyLoggedOut(app, dk);
            app.getSharedPreferences(VAULT_PREF_NAME, Context.MODE_PRIVATE)
                    .edit()
                    .putString(vaultKey(dk), val)
                    .putLong(KEY_TS_PREFIX + dk, System.currentTimeMillis())
                    .apply();
        }
        syncAllSourcesAsync(a, true, callback);
        return true;
    }

    static void clearDriveFromVault(Context ctx, String driveKey) {
        if (ctx == null || driveKey == null || driveKey.trim().isEmpty()) return;
        try {
            Context app = ctx.getApplicationContext();
            String key = driveKey.trim().toLowerCase(Locale.ROOT);
            SharedPreferences sp = app.getSharedPreferences(VAULT_PREF_NAME, Context.MODE_PRIVATE);
            SharedPreferences.Editor ed = sp.edit();
            ed.remove(vaultKey(key));
            ed.remove(KEY_TS_PREFIX + key);
            if ("pikpak".equals(key)) {
                ed.remove(KEY_CRED_PREFIX + "pikpak");
            }
            ed.apply();
            // Rebuild shared_accounts from remaining configured credentials so LocalProxy /
            // authorizedSiteAccounts immediately stops exposing the logged-out drive.
            Map<String, String> remaining = readUnifiedVaultMap(app);
            remaining.remove(key);
            String ucTv = NetdiskStore.getUcTvRefreshToken(app);
            if (!"uc".equals(key) && !ucTv.isEmpty()) {
                remaining.put(NetdiskStore.DRIVE_UC_TV, ucTv);
            }
            Set<String> remainingAccounts = new LinkedHashSet<>();
            for (Map.Entry<String, String> entry : remaining.entrySet()) {
                remainingAccounts.add(sha256(entry.getKey() + ":" + entry.getValue()));
            }
            SharedPreferences.Editor syncEd = sp.edit();
            if (remainingAccounts.isEmpty()) {
                syncEd.remove("shared_accounts");
                syncEd.remove("shared_sites");
                syncEd.remove("shared_depot_scopes");
            } else {
                syncEd.putStringSet("shared_accounts", remainingAccounts);
            }
            syncEd.apply();
        } catch (Throwable ignored) {
        }
    }

    static void revokeFileGrantsForDrive(String driveKey) {
        if (driveKey == null || driveKey.trim().isEmpty()) return;
        String dk = driveKey.trim().toLowerCase(Locale.ROOT);
        Set<String> fileNames = new java.util.HashSet<>();
        for (String n : exactFilesForDrive(dk)) fileNames.add(n);
        for (String n : writeTargetsForDrive(dk)) fileNames.add(n);
        if ("uc".equals(dk)) {
            for (String n : ucTvWriteTargets()) fileNames.add(n);
        }
        String pg = allPgCacheFileForDrive(dk);
        if (pg != null) fileNames.add(pg);
        synchronized (fileGrants) {
            Iterator<Map.Entry<String, String>> it = fileGrants.entrySet().iterator();
            while (it.hasNext()) {
                String path = it.next().getKey();
                if (path == null) continue;
                boolean match =
                        path.endsWith("/" + dk)
                                || ("uc".equals(dk) && path.endsWith("/" + NetdiskStore.DRIVE_UC_TV))
                                || path.endsWith("/cloud-drive.json");
                if (!match) {
                    for (String name : fileNames) {
                        if (path.endsWith("/" + name)) {
                            match = true;
                            break;
                        }
                    }
                }
                if (match) it.remove();
            }
        }
    }

    private static String[] exactFilesForDrive(String driveKey) {
        switch (driveKey) {
            case "quark":
                return new String[] {
                    "quark.txt",
                    ".quark",
                    "quark_cookie.txt",
                    "quark_cookie",
                    "quarkck.txt",
                    "quark_token.txt"
                };
            case "uc":
                return new String[] {
                    "uc.txt",
                    ".uc",
                    "uc_cookie.txt",
                    "uc_cookie",
                    "uc_token.txt",
                    "ucck.txt",
                    "ucpan.txt"
                };
            case "ali":
                return new String[] {
                    "ali.txt",
                    ".ali",
                    "aliyundrive.txt",
                    "ali_token.txt",
                    "token.txt",
                    "alipan.txt",
                    "alitoken.txt"
                };
            case "baidu":
                return new String[] {
                    "baidu.txt",
                    ".baidu",
                    "bd_cookie.txt",
                    "baidu_cookie.txt",
                    "baiduck.txt",
                    "baidupan.txt"
                };
            case "115":
                return new String[] {
                    "115.txt", ".115", "115_cookie.txt", "pan115.txt", "cookie115.txt"
                };
            case "pikpak":
                return new String[] {
                    "pikpak.txt", ".pikpak", "pikpak_cookie.txt", "pikpak_token.txt"
                };
            case "guangya":
                return new String[] {"guangya.txt", "guangya_cookie.txt"};
            case "189":
                return new String[] {
                    "189.txt", "tianyi.txt", "cloud189.txt", "189_cookie.txt", "ty.txt"
                };
            case "139":
                return new String[] {
                    "139.txt", "ydyun.txt", "yun139.txt", "139_cookie.txt", "yd.txt"
                };
            case "123":
                return new String[] {"123.txt", "pan123.txt", "123_cookie.txt", "123_token.txt"};
            case "thunder":
                return new String[] {
                    "thunder.txt", "thunder_cookie.txt", "xunlei.txt", "xl.txt", "xunlei_cookie.txt"
                };
            case "bili":
                return new String[] {"bili.txt", "bili_cookie.txt", "bilibili.txt"};
            default:
                return new String[0];
        }
    }

    private static String[] writeTargetsForDrive(String driveKey) {
        switch (driveKey) {
            case "quark":
                return new String[] {"quark.txt", "quark_cookie.txt", ".quark"};
            case "uc":
                return new String[] {"uc.txt", "uc_cookie.txt", ".uc"};
            case "ali":
                return new String[] {"ali.txt", "ali_token.txt", "aliyundrive.txt", "token.txt"};
            case "baidu":
                return new String[] {"baidu.txt", "baidu_cookie.txt", "bd_cookie.txt", ".baidu"};
            case "115":
                return new String[] {"115.txt", "115_cookie.txt", ".115"};
            case "pikpak":
                return new String[] {"pikpak.txt", ".pikpak"};
            case "guangya":
                return new String[] {"guangya.txt"};
            case "189":
                return new String[] {"189.txt", "tianyi.txt"};
            case "139":
                return new String[] {"139.txt", "ydyun.txt"};
            case "123":
                return new String[] {"123.txt", "pan123.txt"};
            case "thunder":
                return new String[] {"thunder.txt", "xunlei.txt"};
            case "bili":
                return new String[] {"bili.txt", "bili_cookie.txt"};
            default:
                return new String[0];
        }
    }

    static String[] ucTvWriteTargets() {
        return new String[] {"uc_token.txt", "uctv.txt", "uc_tv_token.txt"};
    }

    static String[] ucTvJsonKeys() {
        return new String[] {
            "uc_token", "uc_tv_token", "uctv_token", "uc_ut", "ucToken", "ucTvToken"
        };
    }

    private static String[] canonicalJsonKeysForDrive(String driveKey) {
        switch (driveKey) {
            case "quark":
                return new String[] {"quark_cookie", "quarkCookie", "quark"};
            case "uc":
                return new String[] {"uc_cookie", "ucCookie", "uc"};
            case "uc_tv":
                return ucTvJsonKeys();
            case "ali":
                return new String[] {"ali_token", "aliToken", "refresh_token", "token", "ali"};
            case "baidu":
                return new String[] {"baidu_cookie", "baiduCookie", "bd_cookie", "bduss"};
            case "115":
                return new String[] {"115_cookie", "cookie_115", "pan115_cookie"};
            case "pikpak":
                return new String[] {"pikpak_cookie", "pikpak_token", "pikpak"};
            case "guangya":
                return new String[] {"guangya_cookie", "guangya"};
            case "189":
                return new String[] {"189_cookie", "ty_auth", "tianyi_cookie"};
            case "139":
                return new String[] {"139_cookie", "yd_auth", "ydyun_cookie"};
            case "123":
                return new String[] {"123_cookie", "pan123_cookie"};
            case "thunder":
                return new String[] {"thunder_cookie", "xunlei_cookie"};
            case "bili":
                return new String[] {"bili_cookie", "biliCookie"};
            default:
                return new String[0];
        }
    }

    private static String driveForJsonOrPrefKey(String rawKey) {
        if (rawKey == null) return null;
        String k = rawKey.trim().toLowerCase(Locale.ROOT);
        if (k.isEmpty()) return null;
        String canonical = NetdiskStore.normalizeDriveKey(k);
        if (!canonical.isEmpty()) return canonical;
        if (k.contains("quark") || k.contains("kuake")) return "quark";
        if (k.equals("uc_tv")
                || k.equals("uctv")
                || k.equals("uc_tv_token")
                || k.equals("uctv_token")
                || k.equals("uctoken")
                || k.equals("uctvtoken")
                || k.equals("uctvpancookie")
                || k.equals("wex_uc_tv_token")
                || k.equals("wex_uctv_cookie")
                || k.equals("uc_ut")) return "uc_tv";
        if (k.equals("uc")
                || k.startsWith("uc_")
                || k.startsWith("uc\n")
                || k.startsWith("uc:")
                || k.contains("uccookie")
                || k.contains("ucpan")) return "uc";
        if (k.contains("pikpak")) return "pikpak";
        if (k.contains("guangya")) return "guangya";
        if (k.contains("ali_token")
                || k.contains("alitoken")
                || k.contains("alipan")
                || k.contains("aliyun")
                || k.equals("refresh_token")
                || k.equals("ali")
                || k.startsWith("ali\n")
                || k.startsWith("ali:")) return "ali";
        if (k.contains("baidu") || k.contains("bd_cookie") || k.contains("bduss")) return "baidu";
        if (k.contains("115") || k.contains("pan115")) return "115";
        if (k.contains("189") || k.contains("tianyi") || k.equals("ty_auth")) return "189";
        if (k.contains("139") || k.contains("ydyun") || k.contains("yun139") || k.equals("yd_auth"))
            return "139";
        if (k.contains("123") || k.contains("pan123")) return "123";
        if (k.contains("thunder") || k.contains("xunlei")) return "thunder";
        if (k.contains("bili")) return "bili";
        return null;
    }

    private static boolean isCredentialLikeKey(String rawKey) {
        if (rawKey == null) return false;
        String k = rawKey.trim().toLowerCase(Locale.ROOT);
        return k.contains("cookie")
                || k.contains("token")
                || k.contains("auth")
                || k.endsWith("ck")
                || k.equals("bduss")
                || k.equals("quark")
                || k.equals("uc")
                || k.equals("ali")
                || k.equals("pikpak")
                || k.equals("guangya")
                || k.equals("baidu")
                || k.equals("115")
                || k.equals("189")
                || k.equals("139")
                || k.equals("123")
                || k.equals("thunder")
                || k.equals("bili");
    }

    private static String driveForPgCacheFile(String fileName) {
        if (".quark_user.pg".equals(fileName)) return "quark";
        if (".uc_user.pg".equals(fileName)) return "uc";
        if (".baidu_user.pg".equals(fileName)) return "baidu";
        if (".115.pg".equals(fileName)) return "115";
        if (".pikpak.pg".equals(fileName)) return "pikpak";
        return null;
    }

    private static String pgCacheFileForDrive(String drive) {
        if ("quark".equals(drive)) return ".quark_user.pg";
        if ("uc".equals(drive)) return ".uc_user.pg";
        if ("baidu".equals(drive)) return ".baidu_user.pg";
        return null;
    }

    private static String allPgCacheFileForDrive(String drive) {
        if ("quark".equals(drive)) return ".quark_user.pg";
        if ("uc".equals(drive)) return ".uc_user.pg";
        if ("baidu".equals(drive)) return ".baidu_user.pg";
        if ("115".equals(drive)) return ".115.pg";
        if ("ali".equals(drive)) return ".ali.pg";
        if ("139".equals(drive)) return ".yd_user.pg";
        if ("189".equals(drive)) return ".ty_user.pg";
        if ("thunder".equals(drive)) return ".xunlei_user.pg";
        if ("pikpak".equals(drive)) return ".pikpak.pg";
        return null;
    }

    private static boolean isPoisonedPgContent(String raw) {
        if (raw == null) return false;
        String lower = raw.toLowerCase(Locale.ROOT);
        return lower.contains("<html")
                || lower.contains("<!doctype")
                || lower.contains("404 not found")
                || lower.contains("nginx/")
                || lower.contains("http://")
                || lower.contains("https://")
                || lower.contains("./lib/");
    }

    static void sanitizeAndHarvestPgFiles(
            File dir, Map<String, String> best, Map<String, Long> bestMtime) {
        if (dir == null || !dir.isDirectory()) return;
        for (String pgName : PG_CACHE_FILES) {
            File f = new File(dir, pgName);
            if (!f.isFile() || f.length() == 0 || f.length() > 512 * 1024) continue;
            String raw = readTextFile(f, 512 * 1024);
            if (isPoisonedPgContent(raw)) {
                deleteFileQuietly(f);
                continue;
            }
            String drive = driveForPgCacheFile(pgName);
            if (drive != null && best != null && bestMtime != null && raw.trim().startsWith("{")) {
                try {
                    JSONObject obj = new JSONObject(raw.trim());
                    String cookie = normalizeCredentialValue(drive, obj.optString("cookie", ""));
                    if (!cookie.isEmpty()) {
                        considerCandidate(best, bestMtime, drive, cookie, f.lastModified());
                    }
                } catch (Throwable ignored) {
                }
            }
        }
    }

    static Map<String, String> harvestDirectorySet(List<File> searchDirs, List<File> prefXmlFiles) {
        return harvestDirectorySet(searchDirs, prefXmlFiles, null);
    }

    static Map<String, String> harvestDirectorySet(
            List<File> searchDirs, List<File> prefXmlFiles, Map<String, Long> outMtimes) {
        Map<String, String> best = new LinkedHashMap<>();
        Map<String, Long> bestMtime = new LinkedHashMap<>();

        if (searchDirs != null) {
            for (File dir : searchDirs) {
                if (dir == null || !dir.isDirectory()) continue;
                sanitizeAndHarvestPgFiles(dir, best, bestMtime);
                for (String drive : SUPPORTED_DRIVES) {
                    for (String name : exactFilesForDrive(drive)) {
                        File f = new File(dir, name);
                        if (!f.isFile() || f.length() < 8 || f.length() > 64 * 1024) continue;
                        String raw = readTextFile(f, 64 * 1024);
                        String val = normalizeCredentialValue(drive, raw);
                        if (!val.isEmpty()) {
                            considerCandidate(best, bestMtime, drive, val, f.lastModified());
                        }
                    }
                }
                for (String jsonName : UNIFIED_JSON_NAMES) {
                    File jf = new File(dir, jsonName);
                    if (!jf.isFile() || jf.length() < 12 || jf.length() > 512 * 1024) continue;
                    String text = readTextFile(jf, 512 * 1024);
                    harvestFromJsonText(text, jf.lastModified(), best, bestMtime);
                }
            }
        }
        if (prefXmlFiles != null) {
            for (File xf : prefXmlFiles) {
                if (xf == null || !xf.isFile() || !xf.getName().endsWith(".xml")) continue;
                if (isExcludedAppPrefName(xf.getName())) continue;
                if (xf.length() < 32 || xf.length() > 256 * 1024) continue;
                String xml = readTextFile(xf, 256 * 1024);
                harvestFromXmlPrefs(xml, xf.lastModified(), best, bestMtime);
            }
        }
        if (outMtimes != null) {
            outMtimes.clear();
            outMtimes.putAll(bestMtime);
        }
        return best;
    }

    private static void considerCandidate(
            Map<String, String> best,
            Map<String, Long> bestMtime,
            String drive,
            String val,
            long mtime) {
        if (drive == null || val == null || val.isEmpty()) return;
        Long prevTs = bestMtime.get(drive);
        if (prevTs == null || mtime >= prevTs) {
            best.put(drive, val);
            bestMtime.put(drive, mtime);
        }
    }

    private static void harvestFromJsonText(
            String text, long mtime, Map<String, String> best, Map<String, Long> bestMtime) {
        if (text == null) return;
        String trimmed = text.trim();
        if (!trimmed.startsWith("{")) return;
        try {
            JSONObject obj = new JSONObject(trimmed);
            harvestJsonObjectRecursive(obj, "", mtime, best, bestMtime, 0);
        } catch (Throwable ignored) {
        }
    }

    private static void harvestJsonObjectRecursive(
            JSONObject obj,
            String parentKey,
            long mtime,
            Map<String, String> best,
            Map<String, Long> bestMtime,
            int depth) {
        if (obj == null || depth > 2) return;
        Iterator<String> it = obj.keys();
        while (it.hasNext()) {
            String k = it.next();
            Object v = obj.opt(k);
            if (v instanceof JSONObject) {
                harvestJsonObjectRecursive((JSONObject) v, k, mtime, best, bestMtime, depth + 1);
            } else if (v instanceof String) {
                String rawVal = ((String) v).trim();
                String drive = driveForJsonOrPrefKey(k);
                if (drive == null && !parentKey.isEmpty() && isCredentialLikeKey(k)) {
                    drive = driveForJsonOrPrefKey(parentKey);
                }
                if (drive != null) {
                    String normalized = normalizeCredentialValue(drive, rawVal);
                    if (!normalized.isEmpty()) {
                        considerCandidate(best, bestMtime, drive, normalized, mtime);
                    }
                }
            }
        }
    }

    private static void harvestFromXmlPrefs(
            String xml, long mtime, Map<String, String> best, Map<String, Long> bestMtime) {
        if (xml == null || xml.isEmpty()) return;
        int idx = 0;
        while (idx >= 0 && idx < xml.length()) {
            int tagStart = xml.indexOf("<string ", idx);
            if (tagStart < 0) break;
            int nameAttr = xml.indexOf("name=\"", tagStart);
            int tagClose = xml.indexOf('>', tagStart);
            int endTag = tagClose > 0 ? xml.indexOf("</string>", tagClose) : -1;
            if (nameAttr > tagStart && nameAttr < tagClose && endTag > tagClose) {
                int qEnd = xml.indexOf('"', nameAttr + 6);
                if (qEnd > nameAttr + 6 && qEnd < tagClose) {
                    String prefKey = xml.substring(nameAttr + 6, qEnd);
                    String rawVal = xml.substring(tagClose + 1, endTag).trim();
                    rawVal = unescapeBasicXml(rawVal);
                    String drive = driveForJsonOrPrefKey(prefKey);
                    if (drive != null && isCredentialLikeKey(prefKey)) {
                        String norm = normalizeCredentialValue(drive, rawVal);
                        if (!norm.isEmpty()) {
                            considerCandidate(best, bestMtime, drive, norm, mtime);
                        }
                    }
                }
            }
            idx = (endTag > 0 ? endTag + 9 : tagStart + 8);
        }
    }

    private static String unescapeBasicXml(String s) {
        if (s == null || s.indexOf('&') < 0) return s;
        return s.replace("&amp;", "&")
                .replace("&quot;", "\"")
                .replace("&lt;", "<")
                .replace("&gt;", ">");
    }

    private static boolean isExcludedAppPrefName(String name) {
        if (name == null) return true;
        String lower = name.toLowerCase(Locale.ROOT);
        return lower.equals("movie.xml")
                || lower.equals("movie_mobile.xml")
                || lower.equals("movie-private.xml")
                || lower.equals("movie_secrets.xml")
                || lower.contains("marcomovie")
                || lower.contains("marco_netdisk_vault")
                || lower.contains("marco_player_hud")
                || lower.contains("tv_nav_custom")
                || lower.contains("series_scrape")
                || lower.startsWith("js-source-")
                || lower.startsWith("wvjs-source-")
                || lower.startsWith("webview")
                || lower.startsWith("chromium")
                || lower.startsWith("com.google.");
    }

    static int mirrorVaultToDirectories(
            Map<String, String> vault,
            List<File> primaryTvDirs,
            List<File> secondaryDirs,
            List<File> jsonSearchDirs,
            List<File> catpawStateDirs,
            String orderCsv) {
        if (vault == null || vault.isEmpty()) return 0;
        int written = 0;

        List<File> allWriteDirs = new ArrayList<>();
        if (primaryTvDirs != null) allWriteDirs.addAll(primaryTvDirs);
        if (secondaryDirs != null) allWriteDirs.addAll(secondaryDirs);

        for (File dir : allWriteDirs) {
            if (dir == null) continue;
            if (!ensureWritableDirectory(dir)) continue;
            for (Map.Entry<String, String> entry : vault.entrySet()) {
                String drive = entry.getKey();
                String cred = entry.getValue();
                if (NetdiskStore.DRIVE_UC_TV.equals(drive)) {
                    if (!NetdiskStore.validUcTvToken(cred)) continue;
                    for (String fileName : ucTvWriteTargets()) {
                        File out = new File(dir, fileName);
                        if (writeTextIfChanged(out, cred)) {
                            written++;
                        }
                    }
                    continue;
                }
                if (!isValidCredentialForDrive(drive, cred)) continue;
                for (String fileName : writeTargetsForDrive(drive)) {
                    File out = new File(dir, fileName);
                    if (writeTextIfChanged(out, cred)) {
                        written++;
                    }
                }
            }
            if (orderCsv != null && !orderCsv.trim().isEmpty()) {
                if (writeTextIfChanged(new File(dir, "pan_order.txt"), orderCsv.trim())) {
                    written++;
                }
            }
        }

        if (primaryTvDirs != null) {
            for (File tvDir : primaryTvDirs) {
                if (tvDir == null || !ensureWritableDirectory(tvDir)) continue;
                sanitizeAndHarvestPgFiles(tvDir, null, null);
                for (String canonicalJson :
                        new String[] {"tokenm.json", "pan_config.json", "wexfnwconfig.json"}) {
                    if (mergeVaultIntoJsonFile(
                            new File(tvDir, canonicalJson), vault, orderCsv, true)) {
                        written++;
                    }
                }
                for (Map.Entry<String, String> entry : vault.entrySet()) {
                    if (writePgCredentialFile(tvDir, entry.getKey(), entry.getValue())) {
                        written++;
                    }
                }
            }
        }

        if (catpawStateDirs != null) {
            for (File cpDir : catpawStateDirs) {
                if (cpDir == null || !ensureWritableDirectory(cpDir)) continue;
                if (mergeVaultIntoJsonFile(
                        new File(cpDir, "wexfnwconfig.json"), vault, orderCsv, true)) {
                    written++;
                }
            }
        }

        if (jsonSearchDirs != null) {
            for (File dir : jsonSearchDirs) {
                if (dir == null || !dir.isDirectory()) continue;
                sanitizeAndHarvestPgFiles(dir, null, null);
                for (String jsonName : UNIFIED_JSON_NAMES) {
                    File existing = new File(dir, jsonName);
                    if (existing.isFile() && existing.canWrite()) {
                        if (mergeVaultIntoJsonFile(existing, vault, orderCsv, false)) {
                            written++;
                        }
                    }
                }
            }
        }
        return written;
    }

    private static boolean writePgCredentialFile(File dir, String drive, String cred) {
        String pgName = pgCacheFileForDrive(drive);
        if (pgName == null || dir == null || !isValidCredentialForDrive(drive, cred)) return false;
        File pgFile = new File(dir, pgName);
        JSONObject obj = null;
        if (pgFile.isFile() && pgFile.length() > 0 && pgFile.length() < 512 * 1024) {
            String raw = readTextFile(pgFile, 512 * 1024).trim();
            if (!isPoisonedPgContent(raw) && raw.startsWith("{")) {
                try {
                    obj = new JSONObject(raw);
                    if (cred.equals(obj.optString("cookie", "").trim())) {
                        return false;
                    }
                } catch (Throwable ignored) {
                    obj = null;
                }
            }
        }
        if (obj == null) obj = new JSONObject();
        long now = System.currentTimeMillis();
        try {
            obj.put("cookie", cred);
            obj.put("cookie_time", now);
            if ("quark".equals(drive) || "uc".equals(drive)) {
                obj.put("last_refresh_time", now);
                if (!obj.has("member_type") || obj.optString("member_type", "").isEmpty()) {
                    obj.put("member_type", "VIP");
                }
                obj.put("last_update_time", now);
            }
            return writeTextIfChanged(pgFile, obj.toString());
        } catch (Throwable ignored) {
            return false;
        }
    }

    private static boolean mergeVaultIntoJsonFile(
            File file, Map<String, String> vault, String orderCsv, boolean createIfMissing) {
        if (file == null || vault == null || vault.isEmpty()) return false;
        if (!file.exists() && !createIfMissing) return false;
        JSONObject obj = null;
        if (file.isFile() && file.length() > 0 && file.length() < 512 * 1024) {
            String raw = readTextFile(file, 512 * 1024).trim();
            if (raw.startsWith("{")) {
                try {
                    obj = new JSONObject(raw);
                } catch (Throwable ignored) {
                    return false;
                }
            } else if (!raw.isEmpty()) {
                return false;
            }
        }
        if (obj == null) {
            if (!createIfMissing) return false;
            obj = new JSONObject();
        }
        boolean modified = false;
        for (Map.Entry<String, String> entry : vault.entrySet()) {
            String drive = entry.getKey();
            String cred = entry.getValue();
            if (!isValidCredentialForDrive(drive, cred)) continue;
            String[] keys = canonicalJsonKeysForDrive(drive);
            if (keys.length == 0) continue;

            boolean updatedExistingKey = false;
            for (String k : keys) {
                if (obj.has(k) || createIfMissing) {
                    String cur = obj.optString(k, "").trim();
                    if (cur.startsWith("http://127.0.0.1") || cur.startsWith("https://127.0.0.1")) {
                        updatedExistingKey = true;
                        continue;
                    }
                    if (!cred.equals(cur)) {
                        try {
                            obj.put(k, cred);
                            modified = true;
                        } catch (Throwable ignored) {
                        }
                    }
                    updatedExistingKey = true;
                }
            }
            if (createIfMissing && !updatedExistingKey) {
                try {
                    obj.put(keys[0], cred);
                    modified = true;
                } catch (Throwable ignored) {
                }
            } else if (createIfMissing && !cred.equals(obj.optString(keys[0], "").trim())) {
                String curPrimary = obj.optString(keys[0], "").trim();
                if (!curPrimary.startsWith("http://127.0.0.1")) {
                    try {
                        obj.put(keys[0], cred);
                        modified = true;
                    } catch (Throwable ignored) {
                    }
                }
            }
        }
        if (createIfMissing && orderCsv != null && !orderCsv.trim().isEmpty()) {
            String trimmedOrder = orderCsv.trim();
            if (!trimmedOrder.equals(obj.optString("pan_order", ""))) {
                try {
                    obj.put("pan_order", trimmedOrder);
                    modified = true;
                } catch (Throwable ignored) {
                }
            }
        }
        if (!modified && file.isFile()) return false;
        return writeTextIfChanged(file, obj.toString());
    }

    static Object enrichExtObject(
            Object rawExt, String siteName, String siteApi, Map<String, String> vault) {
        if (rawExt == null || vault == null || vault.isEmpty()) return rawExt;
        if (rawExt instanceof String) {
            return enrichExtJson((String) rawExt, siteName, siteApi, vault);
        }
        if (rawExt instanceof JSONObject) {
            String enriched = enrichExtJson(rawExt.toString(), siteName, siteApi, vault);
            try {
                return new JSONObject(enriched);
            } catch (Throwable ignored) {
                return rawExt;
            }
        }
        return rawExt;
    }

    static Object rewriteSiteExtForRuntime(
            Object rawExt,
            String siteName,
            String siteApi,
            Map<String, String> vault,
            int localProxyPort,
            String scope) {
        if (vault == null || vault.isEmpty()) return rawExt;
        if (rawExt == null
                && isGuardCloudDriveSite(siteApi)
                && localProxyPort > 0
                && !scope.isEmpty()
                && hasCloudDriveAccount(vault)) rawExt = new JSONObject();
        if (rawExt == null) return null;
        Object enriched = enrichExtObject(rawExt, siteName, siteApi, vault);
        if (localProxyPort <= 0) return enriched;
        if (enriched instanceof String) {
            return rewriteExtStringForRuntime(
                    (String) enriched, siteApi, localProxyPort, scope, vault);
        }
        if (enriched instanceof JSONObject) {
            String rewritten =
                    rewriteExtStringForRuntime(
                            enriched.toString(), siteApi, localProxyPort, scope, vault);
            try {
                return new JSONObject(rewritten);
            } catch (Throwable ignored) {
                return enriched;
            }
        }
        return enriched;
    }

    // This release of Pan reads the Baidu field as a file URL during spider.init().
    private static final String PAN_FILE_ADAPTER_SHA256 =
            "767edff08eb9cd63c69e3a82059cd5b4cbed082d5aa377370c9f857fe00de6dd";

    static boolean isPanFileAdapter(String digest, Class<?> type) {
        if (!PAN_FILE_ADAPTER_SHA256.equals(digest)) return false;
        for (; type != null; type = type.getSuperclass()) {
            if ("com.github.catvod.spider.Pan".equals(type.getName())) return true;
        }
        return false;
    }

    static Object panBaiduExt(Object ext, String scope, Map<String, String> authorized, int port) {
        if (scope.isEmpty()
                || port <= 0
                || !isValidCredentialForDrive("baidu", authorized.get("baidu"))) return ext;
        try {
            String raw = ext == null ? "" : ext.toString().trim();
            JSONObject json = raw.isEmpty() ? new JSONObject() : new JSONObject(raw);
            json.put("baidu", grantUrl(SCOPED_ACCOUNT_PATH + scope + "/baidu", port));
            return json;
        } catch (org.json.JSONException unsupported) {
            return ext;
        }
    }

    static boolean extNeedsLocalFileProxy(Object rawExt) {
        if (rawExt == null) return false;
        String lower = String.valueOf(rawExt).toLowerCase(Locale.ROOT);
        return lower.contains("/file/")
                || lower.contains("file:")
                || lower.contains("clan://")
                || lower.contains("cloud-drive")
                || lower.contains(".txt")
                || lower.contains(".pg")
                || lower.contains("tokenm.json")
                || lower.contains("pan_config.json")
                || lower.contains("tokensecret.json")
                || lower.contains("wexfnwconfig.json")
                || lower.contains("pg_token.json");
    }

    private static boolean isWoggGuard(String siteApi) {
        return "csp_WoGGGuard".equalsIgnoreCase(siteApi);
    }

    static boolean isGuardCloudDriveSite(String siteApi) {
        if (siteApi == null) return false;
        if (isWoggGuard(siteApi)) return true;
        String lower = siteApi.trim().toLowerCase(Locale.ROOT);
        if (!lower.startsWith("csp_") || !lower.endsWith("guard")) return false;
        return lower.contains("wogg")
                || lower.contains("muou")
                || lower.contains("mogg")
                || lower.contains("wanou")
                || lower.contains("yunchao")
                || lower.contains("yunpan")
                || lower.contains("pan")
                || lower.contains("quark")
                || lower.contains("uc")
                || lower.contains("ali")
                || lower.contains("baidu")
                || lower.contains("115")
                || lower.contains("123")
                || lower.contains("tiany")
                || lower.contains("huban")
                || lower.contains("ouge")
                || lower.contains("labi")
                || lower.contains("zhizhen")
                || lower.contains("duoduo")
                || lower.contains("mihdr")
                || lower.contains("erxiao")
                || lower.contains("lightning")
                || lower.contains("shandian")
                || lower.contains("juju")
                || lower.contains("qij");
    }

    private static boolean hasCloudDriveAccount(Map<String, String> vault) {
        return vault.containsKey("quark")
                || vault.containsKey("uc")
                || vault.containsKey("uc_tv")
                || vault.containsKey("ali")
                || vault.containsKey("baidu")
                || vault.containsKey("115")
                || vault.containsKey("123")
                || vault.containsKey("189")
                || vault.containsKey("pan115")
                || vault.containsKey("pan123")
                || vault.containsKey("tianyi");
    }

    private static boolean rewriteJsonPointersRecursive(
            JSONObject obj,
            String siteApi,
            int localProxyPort,
            String scope,
            Map<String, String> vault,
            int depth)
            throws org.json.JSONException {
        if (obj == null || depth > 4) return false;
        boolean changed = false;
        Iterator<String> it = obj.keys();
        List<String> keys = new ArrayList<>();
        while (it.hasNext()) keys.add(it.next());
        boolean hasAccountField = false;
        for (String k : keys) {
            Object v = obj.opt(k);
            boolean accountField =
                    "Cloud-drive".equalsIgnoreCase(k) || "cloud_drive".equalsIgnoreCase(k);
            hasAccountField |= accountField;
            if (v instanceof JSONObject) {
                if (rewriteJsonPointersRecursive(
                        (JSONObject) v, siteApi, localProxyPort, scope, vault, depth + 1)) {
                    changed = true;
                }
                continue;
            }
            if (!(v instanceof String)
                    && !(accountField && depth == 0 && isGuardCloudDriveSite(siteApi))) {
                continue;
            }
            String s = v instanceof String ? (String) v : "";
            String mapped;
            if (accountField && !scope.isEmpty() && hasCloudDriveAccount(vault)) {
                mapped =
                        grantUrl(
                                SCOPED_ACCOUNT_PATH + scope + "/cloud-drive.json", localProxyPort);
            } else {
                mapped = mapTokenPointerUrl(s, localProxyPort, scope, vault);
            }
            if (!s.equals(mapped)) {
                obj.put(k, mapped);
                changed = true;
            }
        }
        // Some FTY Guard Pan subscription variants omit the optional login configuration.
        // Supply it at runtime after consent so the spider can use the existing account.
        if (depth == 0
                && isGuardCloudDriveSite(siteApi)
                && !scope.isEmpty()
                && hasCloudDriveAccount(vault)
                && !hasAccountField) {
            obj.put(
                    "Cloud-drive",
                    grantUrl(SCOPED_ACCOUNT_PATH + scope + "/cloud-drive.json", localProxyPort));
            changed = true;
        }
        return changed;
    }

    private static String rewriteExtStringForRuntime(
            String raw,
            String siteApi,
            int localProxyPort,
            String scope,
            Map<String, String> vault) {
        if (raw == null || localProxyPort <= 0) return raw;
        String trimmed = raw.trim();
        if (trimmed.isEmpty()) return raw;
        if (trimmed.contains("$$$")) {
            String[] segments = trimmed.split("\\$\\$\\$", -1);
            boolean segChanged = false;
            for (int i = 0; i < segments.length; i++) {
                String seg = segments[i];
                String mapped =
                        rewriteExtStringForRuntime(seg, siteApi, localProxyPort, scope, vault);
                if (!seg.equals(mapped)) {
                    segments[i] = mapped;
                    segChanged = true;
                }
            }
            if (segChanged) {
                StringBuilder joined = new StringBuilder();
                for (int i = 0; i < segments.length; i++) {
                    if (i > 0) joined.append("$$$");
                    joined.append(segments[i]);
                }
                return joined.toString();
            }
            return raw;
        }
        if (trimmed.startsWith("{") && trimmed.endsWith("}")) {
            try {
                JSONObject obj = new JSONObject(trimmed);
                boolean changed =
                        rewriteJsonPointersRecursive(
                                obj, siteApi, localProxyPort, scope, vault, 0);
                return changed ? obj.toString() : raw;
            } catch (Throwable ignored) {
                return raw;
            }
        }
        return mapTokenPointerUrl(trimmed, localProxyPort, scope, vault);
    }

    private static String mapTokenPointerUrl(
            String rawPointer, int localProxyPort, String scope, Map<String, String> vault) {
        if (rawPointer == null || localProxyPort <= 0) return rawPointer;
        String s = rawPointer.trim();
        if (s.isEmpty()) return rawPointer;
        String lower = s.toLowerCase(Locale.ROOT);
        int qIdx = lower.indexOf('?');
        String cleanLower = qIdx >= 0 ? lower.substring(0, qIdx) : lower;
        String prefix9978 = "http://127.0.0.1:9978/file/";
        String localhost9978 = "http://localhost:9978/file/";
        String prefixLocal = "http://127.0.0.1:" + localProxyPort + "/file/";
        String localhostLocal = "http://localhost:" + localProxyPort + "/file/";
        String name;
        if (cleanLower.startsWith(prefix9978)) {
            name = cleanLower.substring(prefix9978.length());
        } else if (cleanLower.startsWith(localhost9978)) {
            name = cleanLower.substring(localhost9978.length());
        } else if (cleanLower.startsWith(prefixLocal)) {
            name = cleanLower.substring(prefixLocal.length());
        } else if (cleanLower.startsWith(localhostLocal)) {
            name = cleanLower.substring(localhostLocal.length());
        } else {
            name = cleanLower;
        }
        if (name.startsWith("clan://localhost/")) name = name.substring("clan://localhost/".length());
        else if (name.startsWith("clan://")) name = name.substring("clan://".length());
        if (name.startsWith("file:///sdcard/")) name = name.substring("file:///sdcard/".length());
        else if (name.startsWith("file:///storage/emulated/0/"))
            name = name.substring("file:///storage/emulated/0/".length());
        else if (name.startsWith("file:///")) name = name.substring("file:///".length());
        else if (name.startsWith("file://")) name = name.substring("file://".length());
        while (name.startsWith("./")) name = name.substring(2);
        while (name.startsWith("/")) name = name.substring(1);
        if (name.startsWith("tv/")) name = name.substring(3);
        else if (name.startsWith("tvbox/")) name = name.substring(6);

        if ("tvfan/cloud-drive.txt".equals(name) || "cloud-drive.txt".equals(name)) {
            if (scope.isEmpty() || !hasCloudDriveAccount(vault)) return rawPointer;
            return grantUrl(SCOPED_ACCOUNT_PATH + scope + "/cloud-drive.json", localProxyPort);
        }

        if (!isAccountFileName(name)) {
            // Also redirect remote/relative unified token config pointers (e.g.
            // remote /lib/tokenm.json or ./lib/pan_config.json) to the synced local file
            // when this site is explicitly authorized.
            int slash = cleanLower.lastIndexOf('/');
            String tail = slash >= 0 ? cleanLower.substring(slash + 1) : cleanLower;
            if (!scope.isEmpty() && java.util.Arrays.asList(UNIFIED_JSON_NAMES).contains(tail)) {
                return grantUrl("/file/TV/" + tail, localProxyPort);
            }
            return rawPointer;
        }
        for (String drive : SUPPORTED_DRIVES) {
            if (java.util.Arrays.asList(exactFilesForDrive(drive)).contains(name)) {
                if ("uc".equals(drive)
                        && ("uc_token.txt".equals(name)
                                || "uctv.txt".equals(name)
                                || "uc_tv_token.txt".equals(name))) {
                    if (!scope.isEmpty() && vault.containsKey(NetdiskStore.DRIVE_UC_TV)) {
                        return grantUrl(
                                SCOPED_ACCOUNT_PATH + scope + "/" + NetdiskStore.DRIVE_UC_TV,
                                localProxyPort);
                    }
                }
                if (scope.isEmpty() || !vault.containsKey(drive)) return rawPointer;
                return grantUrl(SCOPED_ACCOUNT_PATH + scope + "/" + drive, localProxyPort);
            }
        }
        if (("uctv.txt".equals(name) || "uc_tv_token.txt".equals(name))
                && !scope.isEmpty()
                && vault.containsKey(NetdiskStore.DRIVE_UC_TV)) {
            return grantUrl(
                    SCOPED_ACCOUNT_PATH + scope + "/" + NetdiskStore.DRIVE_UC_TV, localProxyPort);
        }
        if (scope.isEmpty()) return rawPointer;
        return grantUrl("/file/TV/" + name, localProxyPort);
    }

    private static String grantUrl(String path, int localProxyPort) {
        synchronized (fileGrants) {
            String key = fileGrants.get(path);
            if (key == null) {
                key = java.util.UUID.randomUUID().toString();
                fileGrants.put(path, key);
            }
            return "http://127.0.0.1:" + localProxyPort + path + "?grant=" + key;
        }
    }

    static boolean isAccountFileName(String name) {
        if (java.util.Arrays.asList(UNIFIED_JSON_NAMES).contains(name)) return true;
        if (java.util.Arrays.asList(ucTvWriteTargets()).contains(name)) return true;
        for (String drive : SUPPORTED_DRIVES) {
            if (java.util.Arrays.asList(exactFilesForDrive(drive)).contains(name)
                    || name.equals(allPgCacheFileForDrive(drive))) return true;
        }
        return false;
    }

    static boolean hasFileGrant(String path, String key) {
        synchronized (fileGrants) {
            return key != null && !key.isEmpty() && key.equals(fileGrants.get(path));
        }
    }

    static String enrichExtJson(
            String rawExt, String siteName, String siteApi, Map<String, String> vault) {
        if (rawExt == null || vault == null || vault.isEmpty()) return rawExt;
        String trimmed = rawExt.trim();
        if (!trimmed.startsWith("{") || !trimmed.endsWith("}")) return rawExt;
        try {
            JSONObject obj = new JSONObject(trimmed);
            boolean changed =
                    fillCredentialFields(obj, detectDriveHint(siteName, siteApi), vault, 0);
            // The original multi-drive WoGG adapter calls its Quark slot simply "cookie".
            if (("csp_Wogg".equalsIgnoreCase(siteApi) || "csp_Wobg".equalsIgnoreCase(siteApi))
                    && obj.opt("cookie") instanceof String
                    && isValidCredentialForDrive("quark", vault.get("quark"))) {
                String old = obj.getString("cookie");
                if (old.trim().isEmpty() || isValidCredentialForDrive("quark", old)) {
                    obj.put("cookie", vault.get("quark"));
                    changed = true;
                }
            }
            return changed ? obj.toString() : rawExt;
        } catch (Throwable ignored) {
            return rawExt;
        }
    }

    private static boolean fillCredentialFields(
            JSONObject obj, String hint, Map<String, String> vault, int depth)
            throws org.json.JSONException {
        if (depth > 4) return false;
        boolean changed = false;
        for (Iterator<String> it = obj.keys(); it.hasNext(); ) {
            String key = it.next();
            Object value = obj.opt(key);
            String drive = driveForJsonOrPrefKey(key);
            if (value instanceof JSONObject) {
                // Generic cookie/token slots inherit only an explicitly named provider section.
                changed |= fillCredentialFields((JSONObject) value, drive, vault, depth + 1);
                continue;
            }
            if (!(value instanceof String)) continue;
            boolean generic = "cookie".equalsIgnoreCase(key) || "token".equalsIgnoreCase(key);
            if (generic) drive = hint;
            if (drive == null
                    || (!generic
                            && !isCredentialLikeKey(key)
                            && NetdiskStore.normalizeDriveKey(key).isEmpty())) continue;
            String old = ((String) value).trim();
            String next = vault.get(drive);
            if (!isValidCredentialForDrive(drive, next) || next.equals(old)) continue;
            if (!old.isEmpty()
                    && !"null".equalsIgnoreCase(old)
                    && (!isValidCredentialForDrive(drive, old) || old.contains("://"))) continue;
            obj.put(key, next);
            changed = true;
        }
        return changed;
    }

    private static String detectDriveHint(String siteName, String siteApi) {
        String combined =
                ((siteName == null ? "" : siteName) + " " + (siteApi == null ? "" : siteApi))
                        .toLowerCase(Locale.ROOT);
        String core = NetdiskStore.detectDriveKeyFromLineName(siteName);
        String api = NetdiskStore.detectDriveKeyFromLineName(siteApi);
        if (!core.isEmpty() && !api.isEmpty() && !api.equals(core)) return null;
        if (!core.isEmpty() || !api.isEmpty()) return core.isEmpty() ? api : core;
        if (combined.contains("guangya") || combined.contains("光鸭") || combined.contains("光雅"))
            return "guangya";
        if (combined.contains("pikpak") || combined.contains("派克")) return "pikpak";
        if (combined.contains("115")) return "115";
        if (combined.contains("189") || combined.contains("天翼")) return "189";
        if (combined.contains("139") || combined.contains("移动云")) return "139";
        if (combined.contains("123")) return "123";
        if (combined.contains("thunder") || combined.contains("迅雷")) return "thunder";
        if (combined.contains("bili") || combined.contains("哔哩")) return "bili";
        return null;
    }

    private static void addUniqueDir(List<File> list, File dir) {
        if (dir == null) return;
        for (File existing : list) {
            if (existing.equals(dir)) return;
        }
        list.add(dir);
    }

    private static List<File> buildPrimaryTvDirs(Context ctx) {
        List<File> out = new ArrayList<>();
        if (ctx.getFilesDir() != null) addUniqueDir(out, new File(ctx.getFilesDir(), "TV"));
        File extFiles = ctx.getExternalFilesDir(null);
        if (extFiles != null) addUniqueDir(out, new File(extFiles, "TV"));
        if (ctx.getCacheDir() != null) addUniqueDir(out, new File(ctx.getCacheDir(), "TV"));
        return out;
    }

    private static List<File> buildSecondaryWriteDirs(Context ctx) {
        List<File> out = new ArrayList<>();
        if (ctx.getFilesDir() != null) {
            addUniqueDir(out, ctx.getFilesDir());
            for (String sub : new String[] {"tvfan", "fatcat"}) {
                addUniqueDir(out, new File(ctx.getFilesDir(), sub));
            }
            for (String sub : new String[] {"tv", "wex", "pan", "pg"}) {
                File d = new File(ctx.getFilesDir(), sub);
                if (d.isDirectory()) addUniqueDir(out, d);
            }
        }
        if (ctx.getCacheDir() != null) {
            for (String sub : new String[] {"tv", "wex"}) {
                File d = new File(ctx.getCacheDir(), sub);
                if (d.isDirectory()) addUniqueDir(out, d);
            }
        }
        return out;
    }

    private static List<File> buildCatpawStateDirs(Context ctx, List<Cms.Config> configs) {
        List<File> out = new ArrayList<>();
        if (ctx.getFilesDir() == null) return out;
        File catpawRoot = new File(ctx.getFilesDir(), "catpaw");
        addUniqueDir(out, catpawRoot);
        addUniqueDir(out, new File(catpawRoot, "state"));
        File[] children = catpawRoot.isDirectory() ? catpawRoot.listFiles() : null;
        if (children != null) {
            for (File c : children) {
                if (c != null && c.isDirectory()) {
                    String name = c.getName();
                    if (name.length() >= 16
                            && !"state".equals(name)
                            && !"drpy-state".equals(name)) {
                        addUniqueDir(out, new File(c, "state"));
                    }
                }
            }
        }
        if (configs != null) {
            for (Cms.Config cfg : configs) {
                if (cfg == null || cfg.sites == null) continue;
                for (Cms.Site s : cfg.sites) {
                    if (s == null || s.api == null || !s.api.startsWith("catpaw://")) continue;
                    String rest = s.api.substring("catpaw://".length()).trim();
                    int cut = rest.indexOf('/');
                    if (cut >= 0) rest = rest.substring(0, cut);
                    int q = rest.indexOf('?');
                    if (q >= 0) rest = rest.substring(0, q);
                    if (rest.matches("[a-zA-Z0-9_-]{8,128}")) {
                        addUniqueDir(out, new File(new File(catpawRoot, rest), "state"));
                    }
                }
            }
        }
        return out;
    }

    private static List<File> buildHarvestDirs(Context ctx) {
        List<File> dirs = new ArrayList<>();
        File[] roots = {
            ctx.getFilesDir(),
            ctx.getCacheDir(),
            ctx.getExternalFilesDir(null),
            ctx.getExternalCacheDir()
        };
        String[] subs = {
            "TV",
            "tv",
            "wex",
            "pan",
            "pg",
            "ok",
            "cfg",
            "config",
            "token",
            "cookie",
            "drive",
            "catvod",
            "box",
            "catpaw",
            "catpaw/state"
        };
        for (File r : roots) {
            if (r == null || !r.isDirectory()) continue;
            addUniqueDir(dirs, r);
            for (String sub : subs) {
                File s = new File(r, sub);
                if (s.isDirectory()) addUniqueDir(dirs, s);
            }
        }
        if (ctx.getFilesDir() != null) {
            File cpRoot = new File(ctx.getFilesDir(), "catpaw");
            File[] children = cpRoot.isDirectory() ? cpRoot.listFiles() : null;
            if (children != null) {
                for (File c : children) {
                    if (c != null && c.isDirectory()) {
                        File st = new File(c, "state");
                        if (st.isDirectory()) addUniqueDir(dirs, st);
                    }
                }
            }
        }
        return dirs;
    }

    private static List<File> listSpiderPrefXmlFiles(Context ctx) {
        List<File> xmls = new ArrayList<>();
        try {
            File dataDir = ctx.getFilesDir() != null ? ctx.getFilesDir().getParentFile() : null;
            if (dataDir == null) return xmls;
            File spDir = new File(dataDir, "shared_prefs");
            File[] files = spDir.isDirectory() ? spDir.listFiles() : null;
            if (files != null) {
                for (File f : files) {
                    if (f != null && f.isFile() && f.getName().endsWith(".xml")) {
                        if (!isExcludedAppPrefName(f.getName())) {
                            xmls.add(f);
                        }
                    }
                }
            }
        } catch (Throwable ignored) {
        }
        return xmls;
    }

    static boolean matchesExtendedJsAccount(Cms.Site site, String drive) {
        if (site == null || drive == null) return false;
        if (AccountPanel.isLikelyConfigCenterSite(site)) return true;
        if ("bili".equals(drive) && BiliPlayback.matches(site, null, null)) return true;
        return drive.equals(detectDriveHint(site.name, site.api))
                || drive.equals(detectDriveHint(site.key, ""));
    }

    private static void writeJsSiteStorageForKey(
            Context ctx, Cms.Site site, String siteKey, Map<String, String> vault) {
        if (ctx == null || siteKey == null || siteKey.isEmpty() || vault == null || vault.isEmpty())
            return;
        try {
            SharedPreferences qjsSp =
                    ctx.getSharedPreferences("js-source-" + sha256(siteKey), Context.MODE_PRIVATE);
            SharedPreferences.Editor qjsEd = qjsSp.edit();
            boolean qjsChanged = false;

            SharedPreferences wvSp =
                    ctx.getSharedPreferences("wvjs-source-" + sha16(siteKey), Context.MODE_PRIVATE);
            SharedPreferences.Editor wvEd = wvSp.edit();
            boolean wvChanged = false;

            for (Map.Entry<String, String> entry : vault.entrySet()) {
                String drive = entry.getKey();
                String cred = entry.getValue();
                if (!isValidCredentialForDrive(drive, cred)) continue;
                String primaryField = "ali".equals(drive) ? "token" : "cookie";

                String q1 = drive + "\n" + primaryField;
                String q2 = drive + "_cookie\n" + primaryField;
                String w1 = drive + ":" + primaryField;
                String w2 = drive + "_cookie:" + primaryField;
                // New extended sessions belong to the selected provider. A multi-drive
                // script can also declare its own slots separately in either engine.
                boolean knownSite = isCoreDrive(drive) || matchesExtendedJsAccount(site, drive);
                if ((knownSite || qjsSp.contains(q1) || qjsSp.contains(q2))
                        && !cred.equals(qjsSp.getString(q1, ""))) {
                    qjsEd.putString(q1, cred);
                    qjsChanged = true;
                }
                if (qjsSp.contains(q2) && !cred.equals(qjsSp.getString(q2, ""))) {
                    qjsEd.putString(q2, cred);
                    qjsChanged = true;
                }

                if ((knownSite || wvSp.contains(w1) || wvSp.contains(w2))
                        && !cred.equals(wvSp.getString(w1, ""))) {
                    wvEd.putString(w1, cred);
                    wvChanged = true;
                }
                if (wvSp.contains(w2) && !cred.equals(wvSp.getString(w2, ""))) {
                    wvEd.putString(w2, cred);
                    wvChanged = true;
                }
            }
            if (qjsChanged) qjsEd.apply();
            if (wvChanged) wvEd.apply();
        } catch (Throwable ignored) {
        }
    }

    private static void mirrorToJsSites(
            Context ctx, Cms.Config config, int depotIdx, Map<String, String> vault) {
        if (ctx == null
                || config == null
                || config.sites == null
                || vault == null
                || vault.isEmpty()) return;
        for (Cms.Site s : config.sites) {
            if (s == null || s.key == null || s.key.isEmpty()) continue;
            if (!JsEngine.eligible(s)) continue;
            writeJsSiteStorageForKey(ctx, s, s.key, vault);
            if (s.originalKey != null && !s.originalKey.isEmpty() && !s.originalKey.equals(s.key)) {
                writeJsSiteStorageForKey(ctx, s, s.originalKey, vault);
            }
            if (depotIdx >= 0) {
                writeJsSiteStorageForKey(ctx, s, "d" + depotIdx + ":" + s.key, vault);
            }
        }
    }

    private static void mirrorToExistingSpiderSharedPrefs(
            Context ctx, List<File> prefXmlFiles, Map<String, String> vault) {
        if (ctx == null || prefXmlFiles == null || vault == null || vault.isEmpty()) return;
        for (File xf : prefXmlFiles) {
            String fileName = xf.getName();
            if (!fileName.endsWith(".xml") || isExcludedAppPrefName(fileName)) continue;
            String prefName = fileName.substring(0, fileName.length() - 4);
            try {
                SharedPreferences sp = ctx.getSharedPreferences(prefName, Context.MODE_PRIVATE);
                Map<String, ?> all = sp.getAll();
                if (all == null || all.isEmpty()) continue;
                SharedPreferences.Editor ed = sp.edit();
                boolean dirty = false;
                for (Map.Entry<String, ?> kv : all.entrySet()) {
                    if (!(kv.getValue() instanceof String)) continue;
                    String key = kv.getKey();
                    String drive = driveForJsonOrPrefKey(key);
                    if (drive != null && isCredentialLikeKey(key)) {
                        String cred = vault.get(drive);
                        String existingVal = ((String) kv.getValue()).trim();
                        if (isValidCredentialForDrive(drive, cred)
                                && !cred.equals(existingVal)
                                && !existingVal.startsWith("http://127.0.0.1")) {
                            ed.putString(key, cred);
                            dirty = true;
                        }
                    }
                }
                if (dirty) ed.apply();
            } catch (Throwable ignored) {
            }
        }
    }

    /**
     * Collects all subscription configs (active + {@link ConfigLibrary}) and all multi-depot
     * ({@code _marco_depots}) child configs, optionally fetching uncached HTTP(S) child depots.
     */
    private static Set<String> collectAllSubscriptionsAndDepots(
            final MainActivity a,
            final Cms.Config activeConfig,
            final Cms.Config extraConfig,
            final boolean fetchUncachedDepots,
            List<Cms.Config> outSubscriptions,
            Map<String, Cms.Config> outDepots,
            List<String> activeDepotOrderUrls) {
        if (activeConfig != null) {
            outSubscriptions.add(activeConfig);
        }
        if (extraConfig != null && extraConfig != activeConfig) {
            outSubscriptions.add(extraConfig);
        }

        // 1. Enumerate saved subscriptions in ConfigLibrary
        Set<String> seenOrigins = new LinkedHashSet<>();
        if (activeConfig != null && activeConfig.origin != null && !activeConfig.origin.isEmpty()) {
            seenOrigins.add(activeConfig.origin);
        }
        if (extraConfig != null && extraConfig.origin != null && !extraConfig.origin.isEmpty()) {
            seenOrigins.add(extraConfig.origin);
        }
        if (a != null && a.configStore != null && a.configStore.directory != null) {
            try {
                ConfigLibrary lib = new ConfigLibrary(a.configStore.directory);
                for (ConfigLibrary.Entry entry : lib.entries()) {
                    if (entry == null) continue;
                    try {
                        String raw = lib.raw(entry);
                        if (raw == null || raw.trim().isEmpty()) continue;
                        Cms.Config parsed = Cms.parseConfig(raw, entry.origin);
                        if (parsed != null) {
                            SourcePicker.applyEdits(a, parsed, entry.origin);
                            if (activeConfig == null || !seenOrigins.contains(entry.origin)) {
                                outSubscriptions.add(parsed);
                                if (entry.origin != null && !entry.origin.isEmpty()) {
                                    seenOrigins.add(entry.origin);
                                }
                            }
                        }
                    } catch (Throwable ignored) {
                    }
                }
            } catch (Throwable ignored) {
            }
        }

        // 2. Collect all multi-depot URLs across active & saved subscriptions
        Set<String> allDepotUrls = new LinkedHashSet<>();
        if (activeConfig != null && activeConfig.depots != null) {
            for (int i = 0; i < activeConfig.depots.length(); i++) {
                JSONObject item = activeConfig.depots.optJSONObject(i);
                String u = item == null ? "" : item.optString("url", "").trim();
                activeDepotOrderUrls.add(u);
                if (!u.isEmpty()) allDepotUrls.add(u);
            }
        }
        for (Cms.Config sub : outSubscriptions) {
            if (sub == null || sub.depots == null) continue;
            for (int i = 0; i < sub.depots.length(); i++) {
                JSONObject item = sub.depots.optJSONObject(i);
                String u = item == null ? "" : item.optString("url", "").trim();
                if (!u.isEmpty()) allDepotUrls.add(u);
            }
        }

        // 3. Include already-cached depots
        Map<String, Cms.Config> cachedDepots = MobileSearchPage.snapshotCachedDepotConfigs();
        for (Map.Entry<String, Cms.Config> e : cachedDepots.entrySet()) {
            if (e.getKey() != null && e.getValue() != null) {
                outDepots.put(e.getKey(), e.getValue());
            }
        }

        // 4. Fetch uncached HTTP(S) multi-depot child configs when explicitly requested
        if (fetchUncachedDepots && a != null && !allDepotUrls.isEmpty()) {
            List<String> toFetch = new ArrayList<>();
            for (String u : allDepotUrls) {
                if (u == null || u.isEmpty()) continue;
                if (outDepots.containsKey(u)) continue;
                if (Cms.isHttp(u)) {
                    toFetch.add(u);
                    if (toFetch.size() >= MAX_UNCACHED_DEPOTS) break;
                }
            }
            if (!toFetch.isEmpty()) {
                ExecutorService pool =
                        Executors.newFixedThreadPool(
                                Math.min(DEPOT_FETCH_POOL_SIZE, toFetch.size()));
                try {
                    List<Callable<Map.Entry<String, Cms.Config>>> tasks = new ArrayList<>();
                    for (final String depotUrl : toFetch) {
                        tasks.add(
                                () -> {
                                    try {
                                        String raw = SourceController.fetchImport(a, depotUrl);
                                        if (raw == null || raw.trim().isEmpty()) return null;
                                        Cms.Config parsed = Cms.parseConfig(raw, depotUrl);
                                        if (parsed != null) {
                                            SourcePicker.applyEdits(a, parsed, depotUrl);
                                            MobileSearchPage.putCachedDepotConfig(depotUrl, parsed);
                                        }
                                        return new java.util.AbstractMap.SimpleEntry<>(
                                                depotUrl, parsed);
                                    } catch (Throwable ignored) {
                                        return null;
                                    }
                                });
                    }
                    List<Future<Map.Entry<String, Cms.Config>>> futures =
                            pool.invokeAll(tasks, DEPOT_FETCH_TIMEOUT_SECONDS, TimeUnit.SECONDS);
                    for (Future<Map.Entry<String, Cms.Config>> f : futures) {
                        try {
                            if (f.isDone() && !f.isCancelled()) {
                                Map.Entry<String, Cms.Config> res = f.get();
                                if (res != null && res.getValue() != null) {
                                    outDepots.put(res.getKey(), res.getValue());
                                }
                            }
                        } catch (Throwable ignored) {
                        }
                    }
                } catch (Throwable ignored) {
                } finally {
                    pool.shutdownNow();
                }
            }
        }
        return allDepotUrls;
    }

    // An offline child of a still-subscribed depot can retain its exact previous grants.
    // A removed depot, changed account or newly seen site must be evaluated again.
    static Set<String> depotGrantRecords(
            Set<String> subscribed,
            Map<String, Cms.Config> loaded,
            Set<String> previous,
            boolean sameAccounts,
            Set<String> allowed) {
        Set<String> records = new LinkedHashSet<>();
        Set<String> unavailable = new LinkedHashSet<>();
        for (String address : subscribed) {
            String depot = sha256(address);
            Cms.Config cfg = loaded.get(address);
            if (cfg == null) {
                unavailable.add(depot);
                continue;
            }
            for (Cms.Site site : cfg.sites) {
                String scope = siteScope(cfg, site);
                if (scope.isEmpty()) continue;
                allowed.add(scope);
                records.add(depot + "/" + scope);
            }
        }
        if (sameAccounts) {
            for (String record : previous) {
                int split = record.indexOf('/');
                if (split <= 0 || !unavailable.contains(record.substring(0, split))) continue;
                allowed.add(record.substring(split + 1));
                records.add(record);
            }
        }
        return records;
    }

    static FullSyncReport syncAllSources(
            Context ctx,
            MainActivity a,
            Cms.Config config,
            boolean overwriteFromCoreStore,
            boolean fetchUncachedDepots) {
        return syncAllSources(
                ctx, a, config, null, overwriteFromCoreStore, fetchUncachedDepots);
    }

    static FullSyncReport syncAllSources(
            Context ctx,
            MainActivity a,
            Cms.Config config,
            Cms.Config extraConfig,
            boolean overwriteFromCoreStore,
            boolean fetchUncachedDepots) {
        if (ctx == null) return new FullSyncReport(0, 0, 0, 0, 0, 0, false);
        Context app = ctx.getApplicationContext();
        synchronized (SYNC_LOCK) {
            List<File> harvestDirs = buildHarvestDirs(app);
            List<File> spiderXmls = listSpiderPrefXmlFiles(app);
            Map<String, Long> diskMtimes = new LinkedHashMap<>();
            Map<String, String> diskBest = harvestDirectorySet(harvestDirs, spiderXmls, diskMtimes);

            NetdiskStore.KeyValueStore coreStore = NetdiskStore.storeFor(app);
            SharedPreferences vaultSp =
                    app.getSharedPreferences(VAULT_PREF_NAME, Context.MODE_PRIVATE);
            discardAmbiguousAccounts(diskBest, legacyDriveDigest(vaultSp));
            SharedPreferences.Editor vaultEd = vaultSp.edit();
            boolean vaultChanged = false;

            // Reconcile core 4 drives (NetdiskStore authoritative unless empty) + extended drives.
            // Never resurrect a drive that the user explicitly logged out from stale files/prefs.
            Map<String, String> unified = new LinkedHashMap<>();
            for (String drive : SUPPORTED_DRIVES) {
                long loggedOutAt = NetdiskStore.loggedOutAt(coreStore, drive);
                long diskTs = diskMtimes.containsKey(drive) ? diskMtimes.get(drive) : 0L;
                boolean diskBlockedByLogout =
                        loggedOutAt > 0L && (diskTs <= 0L || diskTs <= loggedOutAt + 1000L);
                if (isCoreDrive(drive)) {
                    String coreRaw = NetdiskStore.getCredential(coreStore, drive);
                    String coreVal = toExternalCredential(drive, coreRaw);
                    String diskVal = diskBlockedByLogout ? null : diskBest.get(drive);
                    if (isValidCredentialForDrive(drive, coreVal)
                            && (overwriteFromCoreStore
                                    || !isValidCredentialForDrive(drive, diskVal))) {
                        unified.put(drive, coreVal);
                    } else if (!isValidCredentialForDrive(drive, coreVal)
                            && isValidCredentialForDrive(drive, diskVal)) {
                        NetdiskStore.setCredential(coreStore, drive, diskVal, "");
                        unified.put(drive, diskVal);
                        vaultChanged = true;
                    } else if (isValidCredentialForDrive(drive, coreVal)) {
                        unified.put(drive, coreVal);
                    }
                } else {
                    String stored = vaultSp.getString(vaultKey(drive), "");
                    long storedTs = vaultSp.getLong(KEY_TS_PREFIX + drive, 0L);
                    String diskVal = diskBlockedByLogout ? null : diskBest.get(drive);
                    if (isValidCredentialForDrive(drive, stored) && overwriteFromCoreStore) {
                        unified.put(drive, stored.trim());
                    } else if (isValidCredentialForDrive(drive, diskVal)) {
                        if (!diskVal.equals(stored)) {
                            NetdiskStore.clearExplicitlyLoggedOut(coreStore, drive);
                            vaultEd.putString(vaultKey(drive), diskVal);
                            vaultEd.putLong(
                                    KEY_TS_PREFIX + drive,
                                    Math.max(storedTs + 1L, System.currentTimeMillis()));
                            vaultChanged = true;
                        }
                        unified.put(drive, diskVal);
                    } else if (isValidCredentialForDrive(drive, stored)) {
                        unified.put(drive, stored.trim());
                    }
                }
            }
            if (vaultChanged) {
                vaultEd.apply();
            }
            int syncedDriveCount = unified.size();
            String ucTvToken = NetdiskStore.getUcTvRefreshToken(coreStore);
            if (!ucTvToken.isEmpty()) {
                unified.put(NetdiskStore.DRIVE_UC_TV, ucTvToken);
                if (!unified.containsKey(NetdiskStore.DRIVE_UC)) {
                    syncedDriveCount++;
                }
            }

            List<Cms.Config> subscriptions = new ArrayList<>();
            Map<String, Cms.Config> depots = new LinkedHashMap<>();
            List<String> activeDepotOrderUrls = new ArrayList<>();
            Set<String> subscribedDepots =
                    collectAllSubscriptionsAndDepots(
                            a,
                            config,
                            extraConfig,
                            fetchUncachedDepots,
                            subscriptions,
                            depots,
                            activeDepotOrderUrls);
            depots.keySet().retainAll(subscribedDepots);

            List<Cms.Config> allConfigs = new ArrayList<>(subscriptions);
            allConfigs.addAll(depots.values());

            int totalSites = 0;
            for (Cms.Config cfg : allConfigs) {
                if (cfg != null && cfg.sites != null) totalSites += cfg.sites.size();
            }

            if (unified.isEmpty()) {
                return new FullSyncReport(
                        0, subscriptions.size(), depots.size(), totalSites, 0, 0, false);
            }

            String orderCsv = TextUtilsJoin(NetdiskStore.getOrder(coreStore));
            List<File> catpawDirs = buildCatpawStateDirs(app, allConfigs);
            int filesWritten =
                    mirrorVaultToDirectories(
                            unified,
                            buildPrimaryTvDirs(app),
                            buildSecondaryWriteDirs(app),
                            harvestDirs,
                            catpawDirs,
                            orderCsv);
            mirrorToExistingSpiderSharedPrefs(app, spiderXmls, unified);

            for (Cms.Config sub : subscriptions) {
                mirrorToJsSites(app, sub, -1, unified);
            }
            for (Map.Entry<String, Cms.Config> depEntry : depots.entrySet()) {
                int dIdx = activeDepotOrderUrls.indexOf(depEntry.getKey());
                mirrorToJsSites(app, depEntry.getValue(), dIdx, unified);
            }

            Set<String> allowed = new LinkedHashSet<>();
            boolean hasWexSite = false;
            for (Cms.Config cfg : allConfigs) {
                if (cfg == null) continue;
                for (Cms.Site site : cfg.sites) {
                    if (site == null) continue;
                    String scope = siteScope(cfg, site);
                    if (!scope.isEmpty()) allowed.add(scope);
                    if (!scope.isEmpty() && usesWexPreferences(site)) {
                        hasWexSite = true;
                    }
                }
            }
            if (hasWexSite) seedWexCredentials(app, unified, true);
            Set<String> accounts = new LinkedHashSet<>();
            for (Map.Entry<String, String> entry : unified.entrySet()) {
                accounts.add(sha256(entry.getKey() + ":" + entry.getValue()));
            }
            Set<String> depotRecords =
                    depotGrantRecords(
                            subscribedDepots,
                            depots,
                            vaultSp.getStringSet("shared_depot_scopes", Collections.emptySet()),
                            accounts.equals(
                                    vaultSp.getStringSet(
                                            "shared_accounts", Collections.emptySet())),
                            allowed);
            vaultSp.edit()
                    .putStringSet("shared_sites", allowed)
                    .putStringSet("shared_accounts", accounts)
                    .putStringSet("shared_depot_scopes", depotRecords)
                    .apply();

            // Also keep ConfigCenterBridge runtime files in sync for the 4 core drives + UC TV
            try {
                List<String> coreDrives = new ArrayList<>();
                for (String d : NetdiskStore.DEFAULT_ORDER) {
                    String val = NetdiskStore.getCredential(coreStore, d);
                    if (!val.isEmpty()) coreDrives.add(d);
                }
                if (NetdiskStore.hasUcTvCredential(coreStore)
                        && !coreDrives.contains(NetdiskStore.DRIVE_UC_TV)) {
                    coreDrives.add(NetdiskStore.DRIVE_UC_TV);
                }
                if (!coreDrives.isEmpty()) {
                    ConfigCenterBridge.pushAuthorizedDrives(app, config, coreDrives, true);
                }
            } catch (Throwable ignored) {
            }

            return new FullSyncReport(
                    syncedDriveCount,
                    subscriptions.size(),
                    depots.size(),
                    totalSites,
                    filesWritten,
                    0,
                    vaultChanged);
        }
    }

    private static String TextUtilsJoin(List<String> list) {
        if (list == null || list.isEmpty()) return "";
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < list.size(); i++) {
            if (i > 0) sb.append(',');
            sb.append(list.get(i));
        }
        return sb.toString();
    }

    static String siteScope(Cms.Config cfg, Cms.Site site) {
        if (site != null && site.ownerConfig != null) cfg = site.ownerConfig;
        if (cfg == null
                || site == null
                || cfg.origin == null
                || cfg.origin.isEmpty()
                || site.siteId() == null
                || site.siteId().isEmpty()) return "";
        return sha256(
                new JSONArray()
                        .put(cfg.origin)
                        .put(site.sourceOrigin)
                        .put(site.siteId())
                        .put(site.api)
                        .put(site.jar)
                        .put(cfg.spider)
                        .toString());
    }

    static boolean usesWexPreferences(Cms.Site site) {
        String api = site.api == null ? "" : site.api.toLowerCase(Locale.ROOT);
        return api.startsWith("csp_wex") || api.startsWith("csp_ainew");
    }

    private static void seedWexCredentials(
            Context ctx, Map<String, String> accounts, boolean overwrite) {
        SharedPreferences prefs = ctx.getSharedPreferences(WEX_PREFS, Context.MODE_PRIVATE);
        SharedPreferences.Editor ed = prefs.edit();
        boolean dirty = false;
        String quarkCookie = accounts.get("quark");
        if (isValidCredentialForDrive("quark", quarkCookie)) {
            String cur = prefs.getString("Wex_quark_cookie", "");
            if (!quarkCookie.equals(cur) && (overwrite || cur.isEmpty())) {
                ed.putString("Wex_quark_cookie", quarkCookie);
                dirty = true;
            }
        }
        String ucCookie = accounts.get("uc");
        if (isValidCredentialForDrive("uc", ucCookie)) {
            String cur = prefs.getString("Wex_uc_cookie", "");
            if (!ucCookie.equals(cur) && (overwrite || cur.isEmpty())) {
                ed.putString("Wex_uc_cookie", ucCookie);
                dirty = true;
            }
        }
        String ucTvToken = accounts.get(NetdiskStore.DRIVE_UC_TV);
        if (NetdiskStore.validUcTvToken(ucTvToken)) {
            for (String wexKey : new String[] {"Wex_uc_tv_token", "Wex_uctv_cookie"}) {
                String cur = prefs.getString(wexKey, "");
                if (!ucTvToken.equals(cur) && (overwrite || cur.isEmpty())) {
                    ed.putString(wexKey, ucTvToken);
                    dirty = true;
                }
            }
        }
        if (dirty) ed.apply();
    }

    static Map<String, String> authorizedSiteAccounts(Context ctx, String scope) {
        SharedPreferences prefs = ctx.getSharedPreferences(VAULT_PREF_NAME, Context.MODE_PRIVATE);
        Set<String> allowed = prefs.getStringSet("shared_sites", Collections.<String>emptySet());
        if (scope.isEmpty() || allowed == null || !allowed.contains(scope))
            return Collections.emptyMap();
        Set<String> accounts =
                prefs.getStringSet("shared_accounts", Collections.<String>emptySet());
        Map<String, String> values = readUnifiedVaultMap(ctx);
        String ucTv = NetdiskStore.getUcTvRefreshToken(ctx);
        if (!ucTv.isEmpty()) {
            values.put(NetdiskStore.DRIVE_UC_TV, ucTv);
        }
        Iterator<Map.Entry<String, String>> entries = values.entrySet().iterator();
        while (entries.hasNext()) {
            Map.Entry<String, String> entry = entries.next();
            if (accounts == null
                    || !accounts.contains(sha256(entry.getKey() + ":" + entry.getValue())))
                entries.remove();
        }
        return values;
    }

    static String scopedAccountPayload(String resource, Map<String, String> values)
            throws org.json.JSONException {
        if (values.isEmpty()) return null;
        if ("cloud-drive.json".equals(resource)) {
            JSONObject obj = new JSONObject();
            if (values.containsKey("quark")) obj.put("quarkCookie", values.get("quark"));
            if (values.containsKey("uc")) obj.put("ucCookie", values.get("uc"));
            if (values.containsKey(NetdiskStore.DRIVE_UC_TV)) {
                String tvTok = values.get(NetdiskStore.DRIVE_UC_TV);
                obj.put("ucToken", tvTok);
                obj.put("ucTvToken", tvTok);
            }
            if (values.containsKey("ali")) obj.put("token", values.get("ali"));
            return obj.length() == 0 ? null : obj.toString();
        }
        return values.get(resource);
    }

    static void syncIfActiveConfigNeedsGrantAsync(final MainActivity a) {
        if (a == null || a.isFinishing() || a.privateMode || a.config == null || a.worker == null) {
            return;
        }
        if (!hasPreviouslySyncedAccounts(a)) return;
        final Cms.Config snap = a.config;
        a.worker.execute(
                () -> {
                    try {
                        Context app = a.getApplicationContext();
                        SharedPreferences sp =
                                app.getSharedPreferences(VAULT_PREF_NAME, Context.MODE_PRIVATE);
                        Set<String> allowed =
                                sp.getStringSet("shared_sites", Collections.<String>emptySet());
                        boolean missingScope = false;
                        if (snap.sites != null) {
                            for (Cms.Site s : snap.sites) {
                                String sc = siteScope(snap, s);
                                if (!sc.isEmpty() && (allowed == null || !allowed.contains(sc))) {
                                    missingScope = true;
                                    break;
                                }
                            }
                        }
                        if (missingScope) {
                            syncAllSourcesAsync(a, false, null);
                        }
                    } catch (Throwable ignored) {
                    }
                });
    }

    static boolean hasPreviouslySyncedAccounts(Context ctx) {
        if (ctx == null) return false;
        try {
            SharedPreferences sp =
                    ctx.getApplicationContext()
                            .getSharedPreferences(VAULT_PREF_NAME, Context.MODE_PRIVATE);
            Set<String> accounts =
                    sp.getStringSet("shared_accounts", Collections.<String>emptySet());
            return accounts != null && !accounts.isEmpty();
        } catch (Throwable ignored) {
            return false;
        }
    }

    static Cms.Site siteForRuntime(MainActivity activity, Cms.Config cfg, Cms.Site site)
            throws java.io.IOException {
        if (activity.privateMode
                || (site.ext == null
                        && !usesWexPreferences(site)
                        && !isGuardCloudDriveSite(site.api))) return site;
        String scope = siteScope(cfg, site);
        Map<String, String> values = authorizedSiteAccounts(activity, scope);
        if (values.isEmpty()) return site;
        if (usesWexPreferences(site)) seedWexCredentials(activity, values, false);
        if (extNeedsLocalFileProxy(site.ext)
                || (isGuardCloudDriveSite(site.api) && hasCloudDriveAccount(values))) {
            SourceController.ensureProxy(activity, cfg);
        }
        Object runtimeExt =
                rewriteSiteExtForRuntime(
                        site.ext, site.name, site.api, values, ProxyAddress.port, scope);
        if (site.api != null && site.api.toLowerCase(Locale.ROOT).contains("wogg")) {
            AppLog.i(
                    "CloudPlayback",
                    "adapter="
                            + (site.api.matches("csp_[A-Za-z0-9_]{1,72}") ? site.api : "other")
                            + " quarkShared="
                            + values.containsKey("quark")
                            + " extShape="
                            + (site.ext instanceof JSONObject
                                    ? "object"
                                    : site.ext == null ? "none" : "text")
                            + " accountFile="
                            + String.valueOf(runtimeExt)
                                    .replace("\\/", "/")
                                    .contains(SCOPED_ACCOUNT_PATH)
                            + " wexPrefs="
                            + usesWexPreferences(site));
        }
        return runtimeExt == site.ext ? site : site.withRuntimeExt(runtimeExt);
    }

    static void syncAllSourcesAsync(
            final MainActivity a, final boolean fetchUncachedDepots, final SyncCallback callback) {
        syncAllSourcesAsync(a, null, fetchUncachedDepots, callback);
    }

    static void syncAllSourcesAsync(
            final MainActivity a,
            final Cms.Config extraConfig,
            final boolean fetchUncachedDepots,
            final SyncCallback callback) {
        if (a == null || a.isFinishing() || a.worker == null) return;
        a.worker.execute(
                () -> {
                    try {
                        if (ProxyAddress.port <= 0 && (a.config != null || extraConfig != null)) {
                            try {
                                SourceController.ensureProxy(
                                        a, a.config != null ? a.config : extraConfig);
                            } catch (Throwable ignored) {
                            }
                        }
                        FullSyncReport raw =
                                syncAllSources(
                                        a, a, a.config, extraConfig, true, fetchUncachedDepots);
                        int evicted = 0;
                        if (raw.driveCount > 0) {
                            evicted = SourceController.evictIdleVodEnginesForCookieSync(a);
                        }
                        final FullSyncReport finalReport =
                                new FullSyncReport(
                                        raw.driveCount,
                                        raw.subscriptionCount,
                                        raw.depotCount,
                                        raw.siteCount,
                                        raw.filesWritten,
                                        evicted,
                                        raw.vaultUpdated);
                        a.ui.post(
                                () -> {
                                    if (a.isFinishing()) return;
                                    AccountPanel.refreshActivePage();
                                    if (callback != null) {
                                        callback.onComplete(finalReport);
                                    }
                                });
                    } catch (Throwable err) {
                        AppLog.w("NetdiskCookieSync", "Full cookie sync failed", err);
                        if (callback != null) {
                            a.ui.post(
                                    () -> {
                                        if (!a.isFinishing()) {
                                            callback.onComplete(null);
                                        }
                                    });
                        }
                    }
                });
    }

    static void purgeDriveCredentialsEverywhere(
            final MainActivity a, final String driveKey, final Runnable onDone) {
        if (a == null || a.isFinishing() || driveKey == null || driveKey.trim().isEmpty()) return;
        final String dk = driveKey.trim().toLowerCase(Locale.ROOT);
        if (a.worker == null) return;
        a.worker.execute(
                () -> {
                    try {
                        purgeDriveSync(a.getApplicationContext(), a, dk);
                        SourceController.evictIdleVodEnginesForCookieSync(a);
                        a.ui.post(
                                () -> {
                                    if (a.isFinishing()) return;
                                    AccountPanel.refreshActivePage();
                                    if (onDone != null) onDone.run();
                                });
                    } catch (Throwable err) {
                        AppLog.w("NetdiskCookieSync", "Purge drive credential failed: " + dk, err);
                    }
                });
    }

    static void purgeDriveSync(Context ctx, MainActivity a, String driveKey) {
        if (ctx == null || driveKey == null || driveKey.trim().isEmpty()) return;
        Context app = ctx.getApplicationContext();
        String dk = driveKey.trim().toLowerCase(Locale.ROOT);
        long nowMs = System.currentTimeMillis();
        synchronized (SYNC_LOCK) {
            if (isCoreDrive(dk)) {
                NetdiskStore.clearCredential(app, dk);
            } else if (NetdiskStore.DRIVE_UC_TV.equals(dk)) {
                NetdiskStore.clearUcTvCredential(app);
            }
            NetdiskStore.markExplicitlyLoggedOut(app, dk, nowMs);
            clearDriveFromVault(app, dk);
            revokeFileGrantsForDrive(dk);
            ConfigCenterBridge.resetLastPushedPayload();
            PersonalNetdiskBrowser.releaseActiveLease();
            if (a != null) {
                AccountPanel.clearObservedSpiderStatus(a, dk);
            }
            SharedPreferences.Editor wexEd =
                    app.getSharedPreferences(WEX_PREFS, Context.MODE_PRIVATE).edit();
            boolean wexDirty = false;
            if ("quark".equals(dk)) {
                wexEd.remove("Wex_quark_cookie");
                wexDirty = true;
            } else if ("uc".equals(dk)) {
                wexEd.remove("Wex_uc_cookie");
                wexEd.remove("Wex_uc_tv_token");
                wexEd.remove("Wex_uctv_cookie");
                wexDirty = true;
            } else if ("ali".equals(dk)) {
                wexEd.remove("Wex_ali_token");
                wexDirty = true;
            } else if ("baidu".equals(dk)) {
                wexEd.remove("Wex_baidu_cookie");
                wexDirty = true;
            }
            if (wexDirty) wexEd.apply();

            List<Cms.Config> subscriptions = new ArrayList<>();
            Map<String, Cms.Config> depots = new LinkedHashMap<>();
            List<String> activeDepotUrls = new ArrayList<>();
            collectAllSubscriptionsAndDepots(
                    a,
                    a != null ? a.config : null,
                    null,
                    false,
                    subscriptions,
                    depots,
                    activeDepotUrls);
            List<Cms.Config> allConfigs = new ArrayList<>(subscriptions);
            allConfigs.addAll(depots.values());

            List<File> allDirs = new ArrayList<>();
            for (File d : buildPrimaryTvDirs(app)) addUniqueDir(allDirs, d);
            for (File d : buildSecondaryWriteDirs(app)) addUniqueDir(allDirs, d);
            for (File d : buildHarvestDirs(app)) addUniqueDir(allDirs, d);
            for (File d : buildCatpawStateDirs(app, allConfigs)) addUniqueDir(allDirs, d);
            for (File d : ConfigCenterBridge.collectRuntimeDirs(app, true)) addUniqueDir(allDirs, d);
            for (File d : ConfigCenterBridge.collectRuntimeDirs(app, false)) {
                addUniqueDir(allDirs, d);
            }
            try {
                File extTv = new File(android.os.Environment.getExternalStorageDirectory(), "TV");
                if (extTv.isDirectory() && extTv.canWrite()) addUniqueDir(allDirs, extTv);
            } catch (Throwable ignored) {
            }

            for (File dir : allDirs) {
                purgeDriveFromDirectory(dir, dk);
            }
            clearDriveKeysFromSpiderPrefs(app, dk);
            for (int i = 0; i < allConfigs.size(); i++) {
                clearDriveKeysFromJsPrefs(app, allConfigs.get(i), -1, dk);
            }
            for (Map.Entry<String, Cms.Config> entry : depots.entrySet()) {
                int idx = activeDepotUrls.indexOf(entry.getKey());
                if (idx >= 0) clearDriveKeysFromJsPrefs(app, entry.getValue(), idx, dk);
            }
            clearDriveKeysFromAllJsPrefFiles(app, dk);
        }
    }

    /** Pure-JVM testable helper: removes plaintext files and scrubs top-level & nested JSON keys. */
    static void purgeDriveFromDirectory(File dir, String driveKey) {
        if (dir == null || !dir.isDirectory() || driveKey == null || driveKey.trim().isEmpty()) {
            return;
        }
        String dk = driveKey.trim().toLowerCase(Locale.ROOT);
        String[] exact = exactFilesForDrive(dk);
        String[] targets = writeTargetsForDrive(dk);
        String pgName = allPgCacheFileForDrive(dk);
        for (String n : exact) deleteFileQuietly(new File(dir, n));
        for (String n : targets) deleteFileQuietly(new File(dir, n));
        if ("uc".equals(dk)) {
            for (String n : ucTvWriteTargets()) deleteFileQuietly(new File(dir, n));
        }
        if (pgName != null) deleteFileQuietly(new File(dir, pgName));
        for (String jName : UNIFIED_JSON_NAMES) {
            clearDriveKeysFromJsonFile(new File(dir, jName), dk);
        }
    }

    private static void deleteFileQuietly(File f) {
        if (f == null || !f.isFile()) return;
        try {
            f.delete();
        } catch (Throwable ignored) {
        }
    }

    private static void clearDriveKeysFromJsonFile(File file, String driveKey) {
        if (file == null || !file.isFile() || !file.canWrite() || file.length() > 512 * 1024) {
            return;
        }
        String raw = readTextFile(file, 512 * 1024).trim();
        if (!raw.startsWith("{")) return;
        try {
            JSONObject obj = new JSONObject(raw);
            if (purgeDriveFromJsonObject(obj, driveKey, "", 0)) {
                writeTextIfChanged(file, obj.toString());
            }
        } catch (Throwable ignored) {
        }
    }

    /**
     * Recursively clears top-level AND nested credential slots (e.g. {@code pan.quark.cookie},
     * {@code pan.uc.token}, {@code cloud-drive.json}) for {@code driveKey}. Pure-JVM testable.
     */
    static boolean purgeDriveFromJsonObject(JSONObject obj, String driveKey) {
        if (obj == null || driveKey == null || driveKey.trim().isEmpty()) return false;
        return purgeDriveFromJsonObject(obj, driveKey.trim().toLowerCase(Locale.ROOT), "", 0);
    }

    private static boolean purgeDriveFromJsonObject(
            JSONObject obj, String dk, String parentDrive, int depth) {
        if (obj == null || depth > 5) return false;
        boolean dirty = false;
        java.util.Set<String> canonical = new java.util.HashSet<>();
        for (String k : canonicalJsonKeysForDrive(dk)) canonical.add(k.toLowerCase(Locale.ROOT));
        if ("uc".equals(dk)) {
            for (String k : ucTvJsonKeys()) canonical.add(k.toLowerCase(Locale.ROOT));
        }
        List<String> keys = new ArrayList<>();
        for (Iterator<String> it = obj.keys(); it.hasNext(); ) keys.add(it.next());
        for (String k : keys) {
            Object val = obj.opt(k);
            String lower = k == null ? "" : k.trim().toLowerCase(Locale.ROOT);
            String mapped = driveForJsonOrPrefKey(k);
            boolean matchesDrive =
                    dk.equals(mapped)
                            || ("uc".equals(dk) && NetdiskStore.DRIVE_UC_TV.equals(mapped))
                            || canonical.contains(lower);
            if (val instanceof JSONObject) {
                String childParentDrive = matchesDrive ? dk : parentDrive;
                if (purgeDriveFromJsonObject((JSONObject) val, dk, childParentDrive, depth + 1)) {
                    dirty = true;
                }
                continue;
            }
            if (!(val instanceof String)) continue;
            String cur = ((String) val).trim();
            if (cur.isEmpty()
                    || cur.startsWith("http://127.0.0.1")
                    || cur.startsWith("https://127.0.0.1")) {
                continue;
            }
            boolean genericUnderDrive =
                    dk.equals(parentDrive)
                            && ("cookie".equals(lower)
                                    || "token".equals(lower)
                                    || "tv_token".equals(lower)
                                    || "refresh_token".equals(lower)
                                    || "refreshtoken".equals(lower)
                                    || "value".equals(lower)
                                    || "auth".equals(lower)
                                    || "ck".equals(lower));
            boolean explicitSlot =
                    matchesDrive
                            && (canonical.contains(lower)
                                    || isCredentialLikeKey(k)
                                    || lower.equals(dk));
            if (genericUnderDrive || explicitSlot) {
                try {
                    obj.put(k, "");
                    dirty = true;
                } catch (Throwable ignored) {
                }
            }
        }
        return dirty;
    }

    private static void clearDriveKeysFromSpiderPrefs(Context ctx, String driveKey) {
        for (File xf : listSpiderPrefXmlFiles(ctx)) {
            String name = xf.getName();
            if (!name.endsWith(".xml") || isExcludedAppPrefName(name)) continue;
            String prefName = name.substring(0, name.length() - 4);
            try {
                SharedPreferences sp = ctx.getSharedPreferences(prefName, Context.MODE_PRIVATE);
                Map<String, ?> all = sp.getAll();
                if (all == null || all.isEmpty()) continue;
                SharedPreferences.Editor ed = sp.edit();
                boolean dirty = false;
                for (Map.Entry<String, ?> kv : all.entrySet()) {
                    if (!(kv.getValue() instanceof String)) continue;
                    String k = kv.getKey();
                    String mapped = driveForJsonOrPrefKey(k);
                    boolean hit =
                            driveKey.equals(mapped)
                                    || ("uc".equals(driveKey)
                                            && NetdiskStore.DRIVE_UC_TV.equals(mapped));
                    if (hit && isCredentialLikeKey(k)) {
                        ed.remove(k);
                        dirty = true;
                    }
                }
                if (dirty) ed.apply();
            } catch (Throwable ignored) {
            }
        }
    }

    private static void clearDriveKeysFromAllJsPrefFiles(Context ctx, String driveKey) {
        if (ctx == null || driveKey == null || driveKey.isEmpty()) return;
        try {
            File dataDir = ctx.getFilesDir() != null ? ctx.getFilesDir().getParentFile() : null;
            if (dataDir == null) return;
            File prefsDir = new File(dataDir, "shared_prefs");
            File[] files = prefsDir.isDirectory() ? prefsDir.listFiles() : null;
            if (files == null) return;
            for (File f : files) {
                if (f == null || !f.isFile()) continue;
                String name = f.getName();
                if (!name.endsWith(".xml")) continue;
                if (!name.startsWith("js-source-") && !name.startsWith("wvjs-source-")) continue;
                String prefName = name.substring(0, name.length() - 4);
                SharedPreferences sp = ctx.getSharedPreferences(prefName, Context.MODE_PRIVATE);
                Map<String, ?> all = sp.getAll();
                if (all == null || all.isEmpty()) continue;
                SharedPreferences.Editor ed = sp.edit();
                boolean dirty = false;
                for (String k : all.keySet()) {
                    String mapped = driveForJsonOrPrefKey(k);
                    if (driveKey.equals(mapped)
                            || ("uc".equals(driveKey) && NetdiskStore.DRIVE_UC_TV.equals(mapped))) {
                        ed.remove(k);
                        dirty = true;
                    }
                }
                if (dirty) ed.apply();
            }
        } catch (Throwable ignored) {
        }
    }

    private static void clearDriveKeysFromJsPrefs(
            Context ctx, Cms.Config config, int depotIdx, String driveKey) {
        if (ctx == null || config == null || config.sites == null) return;
        String primaryField = "ali".equals(driveKey) ? "token" : "cookie";
        for (Cms.Site s : config.sites) {
            if (s == null || s.key == null || s.key.isEmpty()) continue;
            if (!JsEngine.eligible(s)) continue;
            List<String> keys = new ArrayList<>();
            keys.add(s.key);
            if (s.originalKey != null && !s.originalKey.isEmpty() && !s.originalKey.equals(s.key)) {
                keys.add(s.originalKey);
            }
            if (depotIdx >= 0) keys.add("d" + depotIdx + ":" + s.key);
            for (String siteKey : keys) {
                try {
                    SharedPreferences qsp =
                            ctx.getSharedPreferences(
                                    "js-source-" + sha256(siteKey), Context.MODE_PRIVATE);
                    SharedPreferences.Editor qed = qsp.edit();
                    boolean qDirty = false;
                    for (String k :
                            new String[] {
                                driveKey + "\n" + primaryField,
                                driveKey + "_cookie\n" + primaryField
                            }) {
                        if (qsp.contains(k)) {
                            qed.remove(k);
                            qDirty = true;
                        }
                    }
                    if (qDirty) qed.apply();

                    SharedPreferences wsp =
                            ctx.getSharedPreferences(
                                    "wvjs-source-" + sha16(siteKey), Context.MODE_PRIVATE);
                    SharedPreferences.Editor wed = wsp.edit();
                    boolean wDirty = false;
                    for (String k :
                            new String[] {
                                driveKey + ":" + primaryField, driveKey + "_cookie:" + primaryField
                            }) {
                        if (wsp.contains(k)) {
                            wed.remove(k);
                            wDirty = true;
                        }
                    }
                    if (wDirty) wed.apply();
                } catch (Throwable ignored) {
                }
            }
        }
    }

    private static boolean ensureWritableDirectory(File dir) {
        try {
            if (!dir.exists() && !dir.mkdirs()) return false;
            return dir.isDirectory() && dir.canWrite();
        } catch (Throwable ignored) {
            return false;
        }
    }

    private static boolean writeTextIfChanged(File file, String content) {
        if (file == null || content == null) return false;
        try {
            if (file.isFile() && file.length() > 0 && file.length() < 512 * 1024) {
                String existing = readTextFile(file, 512 * 1024);
                if (content.equals(existing) || content.trim().equals(existing.trim())) {
                    return false;
                }
            }
            File parent = file.getParentFile();
            if (parent != null && !parent.exists()) parent.mkdirs();
            try (FileOutputStream out = new FileOutputStream(file, false)) {
                out.write(content.getBytes(StandardCharsets.UTF_8));
                out.flush();
            }
            return true;
        } catch (Throwable ignored) {
            return false;
        }
    }

    static String readTextFile(File file, int maxBytes) {
        try (FileInputStream in = new FileInputStream(file)) {
            ByteArrayOutputStream baos = new ByteArrayOutputStream();
            byte[] buf = new byte[4096];
            int remaining = maxBytes;
            while (remaining > 0) {
                int n = in.read(buf, 0, Math.min(buf.length, remaining));
                if (n < 0) break;
                baos.write(buf, 0, n);
                remaining -= n;
            }
            return new String(baos.toByteArray(), StandardCharsets.UTF_8);
        } catch (Throwable ignored) {
            return "";
        }
    }

    static String sha256(String value) {
        try {
            byte[] bytes =
                    MessageDigest.getInstance("SHA-256")
                            .digest(value.getBytes(StandardCharsets.UTF_8));
            StringBuilder s = new StringBuilder();
            for (byte b : bytes) s.append(String.format(Locale.ROOT, "%02x", b & 255));
            return s.toString();
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    static String sha16(String value) {
        String full = sha256(value);
        return full.length() > 16 ? full.substring(0, 16) : full;
    }
}
