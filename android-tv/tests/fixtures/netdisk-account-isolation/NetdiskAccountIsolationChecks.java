package com.pilipala.marcomovie;

import android.content.DialogInterface;
import android.content.SharedPreferences;

import java.lang.reflect.Method;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.attribute.FileTime;
import java.security.MessageDigest;
import java.util.Locale;

public final class NetdiskAccountIsolationChecks {
    private static final String DRIVE = "quark";
    private static final String STORAGE_KEY = DRIVE + "\ncookie";

    private static void require(boolean ok, String message) {
        if (!ok) throw new AssertionError(message);
    }

    private static Cms.Site site(String id, String pointer) {
        Cms.Site s = new Cms.Site();
        s.key = id;
        s.name = id;
        s.api = "file:///" + id + ".js";
        s.ext = pointer;
        return s;
    }

    private static SharedPreferences storage(MainActivity a, Cms.Site site) throws Exception {
        StringBuilder hash = new StringBuilder();
        byte[] bytes =
                MessageDigest.getInstance("SHA-256")
                        .digest(site.key.getBytes(StandardCharsets.UTF_8));
        for (byte b : bytes) hash.append(String.format(Locale.ROOT, "%02x", b & 255));
        return a.getSharedPreferences("js-source-" + hash, 0);
    }

    public static void main(String[] args) throws Exception {
        MainActivity a = new MainActivity();
        String accountA = "__puus=" + "isolated-fixture-A";
        String accountB = "__puus=" + "isolated-fixture-B";
        Cms.Site one = site("subscription-a", "https://fixture-a.invalid/tokenm.json");
        Cms.Site two = site("subscription-b", "https://fixture-b.invalid/tokenm.json");
        a.config.sites.add(one);
        a.config.sites.add(two);
        SharedPreferences prefsA = storage(a, one);
        SharedPreferences prefsB = storage(a, two);
        prefsA.edit().putString(STORAGE_KEY, accountA).apply();
        prefsB.edit().putString(STORAGE_KEY, accountB).apply();
        Path diskA =
                Files.createDirectories(a.getFilesDir().toPath().resolve("TV"))
                        .resolve("quark.txt");
        Files.write(diskA, accountA.getBytes(StandardCharsets.UTF_8));

        if (args.length > 0 && "original".equals(args[0])) {
            Method sync =
                    NetdiskCookieSync.class.getDeclaredMethod(
                            "syncAllSources", android.content.Context.class, Cms.Config.class);
            sync.setAccessible(true);
            sync.invoke(null, a, a.config);
            require(
                    accountA.equals(prefsB.getString(STORAGE_KEY, "")),
                    "original routine did not reproduce the distinct-login overwrite");
            System.out.println("REPRODUCED: original automatic writer replaces source B's login");
            return;
        }

        Files.write(diskA, accountB.getBytes(StandardCharsets.UTF_8));
        Files.setLastModifiedTime(diskA, FileTime.fromMillis(1000));

        // Reflection also lets the same fixture compile against the tagged pre-fix class.
        Method confirm =
                NetdiskCookieSync.class.getDeclaredMethod(
                        "confirmSyncAllSources", MainActivity.class);
        String originalPointer = (String) two.ext;
        require(
                NetdiskCookieSync.saveDirectDriveCredential(a, DRIVE, accountA),
                "save manual login");
        confirm.invoke(null, a);
        require(AppDialog.defaultFocus == DialogInterface.BUTTON_NEGATIVE, "cancel is default");
        require(AppDialog.negative == null, "cancel performs no action");
        require(accountA.equals(prefsA.getString(STORAGE_KEY, "")), "source A retains A");
        require(
                accountB.equals(prefsB.getString(STORAGE_KEY, "")),
                "source B retains B before consent");
        require(originalPointer.equals(two.ext), "source B credential pointer stays unchanged");
        require(
                accountB.equals(new String(Files.readAllBytes(diskA), StandardCharsets.UTF_8)),
                "source credential file stays unchanged before consent");

        Cms.Config savedConfig = a.config;
        a.config = new Cms.Config();
        AppDialog.positive.onClick(null, -1);
        a.config = savedConfig;
        require(
                accountB.equals(prefsB.getString(STORAGE_KEY, "")),
                "stale confirmation cannot share");

        confirm.invoke(null, a);
        AppDialog.positive.onClick(null, -1);
        require(accountA.equals(prefsA.getString(STORAGE_KEY, "")), "source A stays A");
        require(
                accountA.equals(prefsB.getString(STORAGE_KEY, "")),
                "explicit confirmation shares A");
        System.out.println("PASS: two source accounts are separate until confirmed sharing");
    }
}
