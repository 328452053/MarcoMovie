package com.tencent.smtt.sdk;

/** Top-level X5 TBS listener stub so third-party JAR spiders (e.g. Init$1) resolve cleanly. */
public interface TbsListener {
    void onDownloadFinish(int i);

    void onInstallFinish(int i);

    void onDownloadProgress(int i);
}
