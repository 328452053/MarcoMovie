package com.pilipala.marcomovie;

import android.Manifest;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;

/** Read-only fallback for TV firmware without a document picker. */
final class LocalConfigBrowser {
    static final int REQUEST_READ = 1452;

    static void open(MainActivity a) {
        if (Build.VERSION.SDK_INT < 30 && a.checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE)
                != PackageManager.PERMISSION_GRANTED) {
            a.requestPermissions(new String[] { Manifest.permission.READ_EXTERNAL_STORAGE }, REQUEST_READ);
            return;
        }
        List<File> roots = new ArrayList<>();
        List<String> labels = new ArrayList<>();
        File downloads = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
        roots.add(downloads);
        labels.add("下载目录");
        roots.add(Environment.getExternalStorageDirectory());
        labels.add("内部存储");
        File[] dirs = a.getExternalFilesDirs(null);
        if (dirs != null) for (File dir : dirs) {
            if (dir == null) continue;
            String full = dir.getAbsolutePath();
            int cut = full.indexOf("/Android/data/");
            if (cut <= 0) continue;
            File volume = new File(full.substring(0, cut));
            if (!roots.contains(volume)) {
                roots.add(volume);
                labels.add("外部存储 · " + volume.getName());
            }
        }
        new AppDialog.Builder(a).setTitle("选择配置文件的位置").setItems(labels.toArray(new String[0]),
                (d, which) -> folder(a, roots.get(which), roots.get(which))).setNegativeButton("手机扫码", (d,w) -> a.importDialog()).show();
    }

    static boolean supported(String name) {
        String s = name.toLowerCase(Locale.ROOT);
        return s.endsWith(".json") || s.endsWith(".txt") || s.endsWith(".zip")
                || s.endsWith(".m3u") || s.endsWith(".m3u8")
                || s.endsWith(".py") || s.endsWith(".js") || s.endsWith(".mjs");
    }

    private static void folder(MainActivity a, File root, File current) {
        int generation = a.generation;
        a.worker.execute(() -> {
            List<File> entries = new ArrayList<>();
            try {
                File[] list = current.listFiles();
                String prefix = root.getCanonicalPath() + File.separator;
                if (list != null) for (File f : list) {
                    if (!f.isHidden() && (f.isDirectory() || (f.isFile() && supported(f.getName())))
                            && f.getCanonicalPath().startsWith(prefix)) entries.add(f);
                }
                Collections.sort(entries, (x,y) -> x.isDirectory() == y.isDirectory()
                        ? x.getName().compareToIgnoreCase(y.getName()) : x.isDirectory() ? -1 : 1);
            } catch (IOException | SecurityException unavailable) {
                entries.clear();
            }
            a.ui.post(() -> {
                if (a.isFinishing() || generation != a.generation) return;
                page(a, root, current, entries, 0);
            });
        });
    }

    private static void page(MainActivity a, File root, File current, List<File> entries, int start) {
        int end = Math.min(start + 32, entries.size());
        List<String> labels = new ArrayList<>();
        labels.add(current.equals(root) ? "返回存储位置" : "上一级目录");
        for (int i = start; i < end; i++) {
            File f = entries.get(i);
            labels.add(f.getName() + (f.isDirectory() ? "/" : ""));
        }
        int prev = start > 0 ? labels.size() : -1;
        if (prev >= 0) labels.add("上一页");
        int next = end < entries.size() ? labels.size() : -1;
        if (next >= 0) labels.add("下一页");
        String title = entries.isEmpty() ? "此目录没有可读取的配置文件" : current.getName();
        new AppDialog.Builder(a).setTitle(title).setItems(labels.toArray(new String[0]), (d,w) -> {
            if (w == 0) {
                if (current.equals(root)) open(a);
                else folder(a, root, current.getParentFile());
            } else if (w == prev) page(a, root, current, entries, start - 32);
            else if (w == next) page(a, root, current, entries, end);
            else {
                File selected = entries.get(start + w - 1);
                if (selected.isDirectory()) folder(a, root, selected);
                else SourceController.importLocalUri(a, Uri.fromFile(selected), false);
            }
        }).setNegativeButton("手机扫码", (d,w) -> a.importDialog()).show();
    }

    private LocalConfigBrowser() {}
}
