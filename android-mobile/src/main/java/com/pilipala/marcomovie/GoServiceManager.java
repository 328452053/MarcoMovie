package com.pilipala.marcomovie;

import android.content.Context;
import android.content.SharedPreferences;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.lang.reflect.Field;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Enumeration;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;

/**
 * Lightweight managed host module for third-party Spider Go helper daemons ({@code GoProxy}, {@code
 * mediaProxy}, {@code req-proxy}, PG/Wex local Go services).
 *
 * <p>Instead of bundling a rigid 20 MB Go binary into the APK, this module:
 *
 * <ul>
 *   <li>detects &amp; pins JARs that run local Go services so {@link CspEngine} never evicts their
 *       {@code DexClassLoader} across site switches or cookie syncs;
 *   <li>mirrors plugin-downloaded Go ELF executables from {@code cacheDir} into persistent {@code
 *       filesDir/csp-go} and restores them before plugin init so OS temp-cache sweeps never force
 *       slow re-downloads;
 *   <li>suppresses repetitive {@code "正在加载GO服务"} Toast spam while preserving genuine error prompts;
 *   <li>lets users inspect, silence, stop, disable, or clean all Go child processes &amp; binaries
 *       from {@link MobileModuleManagerSheet}.
 * </ul>
 */
public final class GoServiceManager {
    private static final String PERSISTENT_DIR_NAME = "csp-go";
    private static final String MIRROR_CACHE_SUBDIR = "cache-mirror";
    private static final long MIN_ELF_BINARY_BYTES = 1024L;
    private static final long MAX_MIRROR_BINARY_BYTES = 64L * 1024L * 1024L;
    private static volatile long lastAllowedGoFailureToastMs;

    private GoServiceManager() {}

    static final class Status {
        final int binaryCount;
        final long totalBytes;
        final int activeProcessCount;

        Status(int binaryCount, long totalBytes, int activeProcessCount) {
            this.binaryCount = Math.max(0, binaryCount);
            this.totalBytes = Math.max(0L, totalBytes);
            this.activeProcessCount = Math.max(0, activeProcessCount);
        }
    }

    public static boolean isEnabled(Context ctx) {
        SharedPreferences sp = mobilePrefs(ctx);
        return sp == null || sp.getBoolean(Prefs.GO_SERVICE_ENABLED, true);
    }

    public static boolean isSilentToastEnabled(Context ctx) {
        SharedPreferences sp = mobilePrefs(ctx);
        return sp == null || sp.getBoolean(Prefs.GO_SERVICE_SILENT_TOAST, true);
    }

    private static SharedPreferences mobilePrefs(Context ctx) {
        Context target = ctx != null ? ctx : CspEngine.lastKnownContext();
        if (target == null) return null;
        try {
            return target.getSharedPreferences(Prefs.MOBILE_FILE, Context.MODE_PRIVATE);
        } catch (Throwable ignored) {
            return null;
        }
    }

    static boolean isGoServiceSite(Cms.Site site) {
        if (site == null) return false;
        String api = site.api == null ? "" : site.api.trim().toLowerCase(Locale.ROOT);
        String key = site.key == null ? "" : site.key.trim().toLowerCase(Locale.ROOT);
        String name = site.name == null ? "" : site.name.trim().toLowerCase(Locale.ROOT);
        if (api.equals("csp_goproxy")
                || api.equals("csp_goserver")
                || api.contains("goproxy")
                || api.contains("go_proxy")
                || key.equals("goproxy")
                || key.contains("go_proxy")) {
            return true;
        }
        if (name.contains("go服务")
                || name.contains("go 服务")
                || name.contains("goproxy")
                || name.contains("go代理")) {
            return true;
        }
        if (site.ext instanceof String) {
            String ext = ((String) site.ext).trim().toLowerCase(Locale.ROOT);
            if (ext.contains("goproxy") || ext.contains("go_proxy")) {
                return true;
            }
        }
        return false;
    }

    static int countGoServiceSites(Cms.Config cfg) {
        if (cfg == null || cfg.sites == null || cfg.sites.isEmpty()) return 0;
        int count = 0;
        for (Cms.Site s : cfg.sites) {
            if (isGoServiceSite(s)) count++;
        }
        return count;
    }

    static boolean isGoBinaryFileName(String name) {
        if (name == null) return false;
        String lower = name.trim().toLowerCase(Locale.ROOT);
        if (lower.isEmpty()
                || lower.endsWith(".jar")
                || lower.endsWith(".dex")
                || lower.endsWith(".json")
                || lower.endsWith(".txt")
                || lower.endsWith(".xml")
                || lower.endsWith(".db")
                || lower.endsWith(".db-journal")
                || lower.endsWith(".db-wal")
                || lower.endsWith(".db-shm")
                || lower.endsWith(".js")
                || lower.endsWith(".cjs")
                || lower.endsWith(".py")
                || lower.endsWith(".log")
                || lower.endsWith(".png")
                || lower.endsWith(".jpg")
                || lower.endsWith(".webp")) {
            return false;
        }
        return lower.equals("go")
                || lower.equals("goproxy")
                || lower.equals("go_proxy")
                || lower.equals("go-proxy")
                || lower.equals("goserver")
                || lower.equals("go_server")
                || lower.equals("libgo.so")
                || lower.startsWith("goproxy")
                || lower.startsWith("go_proxy")
                || lower.startsWith("go-proxy")
                || lower.startsWith("goserver")
                || lower.startsWith("libgoproxy")
                || lower.startsWith("libgo_")
                || lower.startsWith("mediaproxy")
                || lower.startsWith("media_proxy")
                || lower.startsWith("req-proxy")
                || lower.startsWith("req_proxy")
                || lower.startsWith("server-android");
    }

    static boolean isLikelyElfExecutable(File f) {
        if (f == null || !f.isFile() || f.length() < MIN_ELF_BINARY_BYTES) return false;
        byte[] magic = new byte[4];
        try (InputStream in = new FileInputStream(f)) {
            if (in.read(magic) != 4) return false;
        } catch (IOException e) {
            return false;
        }
        return (magic[0] & 0xFF) == 0x7F && magic[1] == 'E' && magic[2] == 'L' && magic[3] == 'F';
    }

    static boolean hasGoDaemonIndicatorsInArchive(File artifact) {
        if (artifact == null || !artifact.isFile()) return false;
        try (ZipFile zip = new ZipFile(artifact)) {
            Enumeration<? extends ZipEntry> entries = zip.entries();
            while (entries.hasMoreElements()) {
                ZipEntry entry = entries.nextElement();
                if (entry.isDirectory()) continue;
                String entryPath = entry.getName().replace('\\', '/');
                int slash = entryPath.lastIndexOf('/');
                String base = slash >= 0 ? entryPath.substring(slash + 1) : entryPath;
                if (isGoBinaryFileName(base)) {
                    return true;
                }
                String lowerPath = entryPath.toLowerCase(Locale.ROOT);
                if ((lowerPath.startsWith("assets/") || lowerPath.startsWith("res/raw/"))
                        && (lowerPath.contains("goproxy")
                                || lowerPath.contains("go_proxy")
                                || lowerPath.contains("mediaproxy")
                                || lowerPath.contains("req-proxy"))) {
                    return true;
                }
            }
        } catch (Throwable ignored) {
        }
        return false;
    }

    static boolean isGoServiceLoadingToastText(CharSequence raw) {
        if (raw == null) return false;
        String s = raw.toString().trim();
        if (s.isEmpty()) return false;
        String lower = s.toLowerCase(Locale.ROOT);
        boolean mentionsGo =
                lower.contains("go服务")
                        || lower.contains("go 服务")
                        || lower.contains("goproxy")
                        || lower.contains("go proxy")
                        || lower.contains("go_proxy")
                        || lower.contains("go代理")
                        || lower.contains("go进程")
                        || lower.contains("go内核")
                        || lower.contains("go组件")
                        || lower.contains("mediaproxy");
        if (!mentionsGo) return false;
        boolean isFailure =
                lower.contains("失败")
                        || lower.contains("错误")
                        || lower.contains("异常")
                        || lower.contains("崩溃")
                        || lower.contains("不支持")
                        || lower.contains("error")
                        || lower.contains("fail");
        return !isFailure;
    }

    static boolean isGoServiceFailureToastText(CharSequence raw) {
        if (raw == null) return false;
        String lower = raw.toString().trim().toLowerCase(Locale.ROOT);
        if (lower.isEmpty()) return false;
        boolean mentionsGo =
                lower.contains("go服务")
                        || lower.contains("go 服务")
                        || lower.contains("goproxy")
                        || lower.contains("go proxy")
                        || lower.contains("go代理");
        return mentionsGo
                && (lower.contains("失败")
                        || lower.contains("错误")
                        || lower.contains("异常")
                        || lower.contains("error")
                        || lower.contains("fail"));
    }

    public static boolean shouldSuppressPluginToast(Context ctx, CharSequence text) {
        if (text == null) return false;
        if (!isEnabled(ctx)) {
            String lower = text.toString().toLowerCase(Locale.ROOT);
            if (lower.contains("go服务")
                    || lower.contains("go 服务")
                    || lower.contains("goproxy")
                    || lower.contains("go代理")) {
                return true;
            }
        }
        if (!isSilentToastEnabled(ctx)) return false;
        if (isGoServiceLoadingToastText(text)) {
            return true;
        }
        if (isGoServiceFailureToastText(text)) {
            long now = System.currentTimeMillis();
            if (now - lastAllowedGoFailureToastMs < 30_000L) {
                return true;
            }
            lastAllowedGoFailureToastMs = now;
        }
        return false;
    }

    static CharSequence extractToastTextFromServiceArgs(Object[] args) {
        if (args == null || args.length == 0) return null;
        for (Object arg : args) {
            if (arg instanceof CharSequence) {
                // Skip package name argument (typically index 0 like "com.pilipala.marcomovie")
                String s = arg.toString();
                if (!"com.pilipala.marcomovie".equals(s) && !s.isEmpty()) {
                    return (CharSequence) arg;
                }
            }
        }
        for (Object arg : args) {
            if (arg == null
                    || arg instanceof String
                    || arg instanceof Number
                    || arg instanceof Boolean) {
                continue;
            }
            Class<?> cls = arg.getClass();
            String cn = cls.getName();
            if (!cn.contains("Toast")) continue;
            for (Field f : cls.getDeclaredFields()) {
                try {
                    f.setAccessible(true);
                    Object v = f.get(arg);
                    if (v instanceof CharSequence) {
                        String s = v.toString();
                        if (!s.isEmpty() && !"com.pilipala.marcomovie".equals(s)) {
                            return (CharSequence) v;
                        }
                    }
                } catch (Throwable ignored) {
                }
            }
        }
        return null;
    }

    static File persistentMirrorDir(File filesDir) {
        return filesDir == null
                ? null
                : new File(new File(filesDir, PERSISTENT_DIR_NAME), MIRROR_CACHE_SUBDIR);
    }

    /**
     * Mirrors any Go ELF executable dropped by a plugin into {@code cacheDir} over to persistent
     * {@code filesDir/csp-go/cache-mirror} so OS low-storage cache sweeps never force a 20 MB
     * re-download on next launch.
     */
    static int mirrorPluginCacheGoBinaries(Context ctx) {
        if (ctx == null) return 0;
        return mirrorPluginCacheGoBinaries(ctx.getCacheDir(), ctx.getFilesDir());
    }

    static int mirrorPluginCacheGoBinaries(File cacheDir, File filesDir) {
        if (cacheDir == null || filesDir == null || !cacheDir.isDirectory()) return 0;
        File mirrorRoot = persistentMirrorDir(filesDir);
        if (mirrorRoot == null) return 0;
        List<File> candidates = new ArrayList<>();
        collectGoBinariesInTree(cacheDir, cacheDir, 0, candidates, true);
        int mirrored = 0;
        for (File src : candidates) {
            String rel = relativePath(cacheDir, src);
            if (rel == null || rel.isEmpty() || rel.contains("..")) continue;
            if (src.length() > MAX_MIRROR_BINARY_BYTES) continue;
            src.setReadable(true, true);
            src.setExecutable(true, true);
            File dst = new File(mirrorRoot, rel);
            if (dst.isFile() && dst.length() == src.length()) {
                continue;
            }
            try {
                copyAtomic(src, dst);
                dst.setReadable(true, true);
                dst.setExecutable(true, true);
                mirrored++;
            } catch (IOException ignored) {
            }
        }
        return mirrored;
    }

    /**
     * Restores mirrored Go ELF binaries back into {@code cacheDir} if the OS swept {@code cacheDir}
     * while preserving executable permissions.
     */
    static int restoreMirroredCacheBinaries(Context ctx) {
        if (ctx == null) return 0;
        return restoreMirroredCacheBinaries(ctx.getCacheDir(), ctx.getFilesDir());
    }

    static int restoreMirroredCacheBinaries(File cacheDir, File filesDir) {
        File mirrorRoot = persistentMirrorDir(filesDir);
        if (cacheDir == null || mirrorRoot == null || !mirrorRoot.isDirectory()) return 0;
        List<File> mirroredFiles = new ArrayList<>();
        collectGoBinariesInTree(mirrorRoot, mirrorRoot, 0, mirroredFiles, false);
        int restored = 0;
        for (File src : mirroredFiles) {
            String rel = relativePath(mirrorRoot, src);
            if (rel == null || rel.isEmpty() || rel.contains("..")) continue;
            File dst = new File(cacheDir, rel);
            if (dst.isFile() && dst.length() == src.length()) {
                dst.setReadable(true, true);
                dst.setExecutable(true, true);
                continue;
            }
            try {
                copyAtomic(src, dst);
                dst.setReadable(true, true);
                dst.setExecutable(true, true);
                restored++;
            } catch (IOException ignored) {
            }
        }
        return restored;
    }

    static Map<String, File> collectAllStagedGoBinaries(File cacheDir, File filesDir) {
        Map<String, File> byCanonical = new LinkedHashMap<>();
        List<File> found = new ArrayList<>();
        if (filesDir != null && filesDir.isDirectory()) {
            collectGoBinariesInTree(filesDir, filesDir, 0, found, true);
        }
        if (cacheDir != null && cacheDir.isDirectory()) {
            collectGoBinariesInTree(cacheDir, cacheDir, 0, found, true);
        }
        for (File f : found) {
            try {
                byCanonical.put(f.getCanonicalPath(), f);
            } catch (IOException e) {
                byCanonical.put(f.getAbsolutePath(), f);
            }
        }
        return byCanonical;
    }

    private static boolean isExcludedHostDirName(String dirName) {
        return "media-cache".equals(dirName)
                || "image-cache".equals(dirName)
                || "csp-opt".equals(dirName)
                || "catpaw".equals(dirName)
                || "python-runtime".equals(dirName)
                || "python".equals(dirName)
                || "mpv".equals(dirName)
                || "fonts".equals(dirName)
                || "shaders".equals(dirName);
    }

    private static void collectGoBinariesInTree(
            File root, File dir, int depth, List<File> out, boolean applyExclusions) {
        if (dir == null || !dir.isDirectory() || depth > 4) return;
        File[] children = dir.listFiles();
        if (children == null) return;
        for (File child : children) {
            if (child == null) continue;
            String name = child.getName();
            if (child.isDirectory()) {
                if (applyExclusions && isExcludedHostDirName(name)) continue;
                // Under csp-lib/<sha>/<abi>/, only match explicit Go .so names (never touch non-Go
                // JNI libs)
                collectGoBinariesInTree(root, child, depth + 1, out, applyExclusions);
            } else if (child.isFile()) {
                boolean insideCspGo = isUnderDirNamed(root, child, PERSISTENT_DIR_NAME);
                boolean insideCspLib = isUnderDirNamed(root, child, "csp-lib");
                if (insideCspLib) {
                    if (isGoBinaryFileName(name) && isLikelyElfExecutable(child)) {
                        out.add(child);
                    }
                } else if (insideCspGo) {
                    if (isLikelyElfExecutable(child) || isGoBinaryFileName(name)) {
                        out.add(child);
                    }
                } else if (isGoBinaryFileName(name)
                        || (isInsidePluginSubdir(root, child) && isLikelyElfExecutable(child))) {
                    if (isLikelyElfExecutable(child)) {
                        out.add(child);
                    }
                }
            }
        }
    }

    private static boolean isUnderDirNamed(File root, File file, String targetDirName) {
        for (File p = file.getParentFile(); p != null && !p.equals(root); p = p.getParentFile()) {
            if (targetDirName.equals(p.getName())) return true;
        }
        return false;
    }

    private static boolean isInsidePluginSubdir(File root, File file) {
        for (File p = file.getParentFile(); p != null && !p.equals(root); p = p.getParentFile()) {
            String n = p.getName().toLowerCase(Locale.ROOT);
            if ("tv".equals(n)
                    || "tvbox".equals(n)
                    || "go".equals(n)
                    || "goproxy".equals(n)
                    || "proxy".equals(n)) {
                return true;
            }
        }
        return false;
    }

    private static String relativePath(File base, File child) {
        try {
            String b = base.getCanonicalPath();
            String c = child.getCanonicalPath();
            if (!b.endsWith(File.separator)) b = b + File.separator;
            if (!c.startsWith(b)) return null;
            return c.substring(b.length()).replace('\\', '/');
        } catch (IOException e) {
            return null;
        }
    }

    private static void copyAtomic(File src, File dst) throws IOException {
        File parent = dst.getParentFile();
        if (parent != null && !parent.isDirectory() && !parent.mkdirs()) {
            throw new IOException("无法创建 Go 服务持久化目录");
        }
        File tmp = File.createTempFile("go-bin-", ".tmp", parent);
        byte[] buf = new byte[16384];
        try {
            try (InputStream in = new FileInputStream(src);
                    FileOutputStream out = new FileOutputStream(tmp)) {
                int n;
                while ((n = in.read(buf)) != -1) {
                    out.write(buf, 0, n);
                }
                out.getFD().sync();
            }
            if (dst.exists()) {
                dst.setWritable(true, true);
                dst.delete();
            }
            if (!tmp.renameTo(dst)) {
                throw new IOException("无法持久化 Go 服务组件: " + dst.getName());
            }
        } finally {
            if (tmp.exists()) tmp.delete();
        }
    }

    static Status inspectStatus(Context ctx) {
        if (ctx == null) return new Status(0, 0L, 0);
        Map<String, File> all = collectAllStagedGoBinaries(ctx.getCacheDir(), ctx.getFilesDir());
        // Deduplicate mirrored identical filenames when counting logical binaries, while summing
        // actual disk bytes
        Set<String> logicalNames = new LinkedHashSet<>();
        long bytes = 0L;
        for (File f : all.values()) {
            bytes += Math.max(0L, f.length());
            logicalNames.add(f.getName() + ":" + f.length());
        }
        int pids = findOwnedGoProcessPids(ctx).size();
        return new Status(logicalNames.size(), bytes, pids);
    }

    static boolean hasAnyStagedOrRunningGo(Context ctx) {
        Status st = inspectStatus(ctx);
        return st.binaryCount > 0 || st.activeProcessCount > 0;
    }

    /**
     * Finds child process PIDs running under our own app UID whose command line executes a Go
     * helper binary inside our private app sandbox. Never touches other UIDs or built-in runtimes.
     */
    static List<Integer> findOwnedGoProcessPids(Context ctx) {
        if (ctx == null) return Collections.emptyList();
        File procRoot = new File("/proc");
        if (!procRoot.isDirectory()) return Collections.emptyList();
        int myPid;
        int myUid;
        try {
            myPid = android.os.Process.myPid();
            myUid = android.os.Process.myUid();
        } catch (Throwable t) {
            return Collections.emptyList();
        }
        String pkg =
                ctx.getPackageName() == null ? "com.pilipala.marcomovie" : ctx.getPackageName();
        File filesDir = ctx.getFilesDir();
        File cacheDir = ctx.getCacheDir();
        String filesPrefix = filesDir != null ? filesDir.getAbsolutePath() : "";
        String cachePrefix = cacheDir != null ? cacheDir.getAbsolutePath() : "";

        File[] entries = procRoot.listFiles();
        if (entries == null) return Collections.emptyList();
        List<Integer> matched = new ArrayList<>();
        for (File entry : entries) {
            String name = entry.getName();
            if (!isDigitsOnly(name)) continue;
            int pid;
            try {
                pid = Integer.parseInt(name);
            } catch (NumberFormatException e) {
                continue;
            }
            if (pid <= 1 || pid == myPid) continue;
            int uid = readProcUid(new File(entry, "status"));
            if (uid != myUid) continue;
            String cmd0 = readProcArg0(new File(entry, "cmdline"));
            if (cmd0 == null || cmd0.isEmpty()) continue;
            if (cmd0.equals(pkg) || cmd0.startsWith(pkg + ":")) continue;
            String base = cmd0.substring(cmd0.lastIndexOf('/') + 1);
            String lowerBase = base.toLowerCase(Locale.ROOT);
            if (lowerBase.contains("python")
                    || lowerBase.contains("node")
                    || lowerBase.contains("catpaw")
                    || lowerBase.contains("webview")
                    || lowerBase.startsWith("libmarco")) {
                continue;
            }
            boolean inOurSandbox =
                    (!filesPrefix.isEmpty() && cmd0.startsWith(filesPrefix))
                            || (!cachePrefix.isEmpty() && cmd0.startsWith(cachePrefix))
                            || cmd0.contains("/" + pkg + "/");
            if (inOurSandbox || isGoBinaryFileName(base)) {
                matched.add(pid);
            }
        }
        return matched;
    }

    private static boolean isDigitsOnly(String s) {
        if (s == null || s.isEmpty()) return false;
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (c < '0' || c > '9') return false;
        }
        return true;
    }

    private static int readProcUid(File statusFile) {
        byte[] buf = new byte[1024];
        int len = 0;
        try (InputStream in = new FileInputStream(statusFile)) {
            int n = in.read(buf);
            if (n <= 0) return -1;
            len = n;
        } catch (IOException e) {
            return -1;
        }
        String text = new String(buf, 0, len);
        for (String line : text.split("\n")) {
            if (line.startsWith("Uid:")) {
                String rest = line.substring(4).trim();
                int ws = 0;
                while (ws < rest.length() && !Character.isWhitespace(rest.charAt(ws))) ws++;
                try {
                    return Integer.parseInt(rest.substring(0, ws));
                } catch (NumberFormatException e) {
                    return -1;
                }
            }
        }
        return -1;
    }

    private static String readProcArg0(File cmdlineFile) {
        byte[] buf = new byte[512];
        int len;
        try (InputStream in = new FileInputStream(cmdlineFile)) {
            len = in.read(buf);
        } catch (IOException e) {
            return null;
        }
        if (len <= 0) return null;
        int end = 0;
        while (end < len && buf[end] != 0) end++;
        return new String(buf, 0, end).trim();
    }

    static int stopActiveGoProcesses(Context ctx) {
        List<Integer> pids = findOwnedGoProcessPids(ctx);
        int killed = 0;
        for (Integer pid : pids) {
            if (pid == null || pid <= 1) continue;
            try {
                android.os.Process.killProcess(pid);
                killed++;
            } catch (Throwable ignored) {
            }
        }
        return killed;
    }

    static long cleanAllGoArtifacts(Context ctx) {
        if (ctx == null) return 0L;
        stopActiveGoProcesses(ctx);
        CspEngine.clearGoPinnedLoaders();
        long freed = cleanStagedGoFiles(ctx.getCacheDir(), ctx.getFilesDir());
        File goPersistent =
                ctx.getFilesDir() != null ? new File(ctx.getFilesDir(), PERSISTENT_DIR_NAME) : null;
        freed += deleteTreeBytes(goPersistent);
        return freed;
    }

    static long cleanStagedGoFiles(File cacheDir, File filesDir) {
        Map<String, File> all = collectAllStagedGoBinaries(cacheDir, filesDir);
        long freed = 0L;
        for (File f : all.values()) {
            if (f != null && f.isFile()) {
                long len = Math.max(0L, f.length());
                f.setWritable(true, true);
                if (f.delete()) {
                    freed += len;
                }
            }
        }
        return freed;
    }

    private static long deleteTreeBytes(File dir) {
        if (dir == null || !dir.exists()) return 0L;
        long freed = 0L;
        if (dir.isDirectory()) {
            File[] children = dir.listFiles();
            if (children != null) {
                for (File c : children) freed += deleteTreeBytes(c);
            }
            dir.delete();
        } else {
            long len = Math.max(0L, dir.length());
            dir.setWritable(true, true);
            if (dir.delete()) freed += len;
        }
        return freed;
    }
}
