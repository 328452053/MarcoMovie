#!/usr/bin/env python3
"""Permanent offline regression for Quark session pairing, ticket recovery, and logout safety."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_netdisk_account_isolation_checks as base


def main():
    stubs = dict(base.STUBS)
    deps_key = "com/pilipala/marcomovie/FixtureDependencies.java"
    stubs[deps_key] = stubs[deps_key].replace(
        "class AppLog {",
        "class AppLog { static void i(String tag, String text) {}",
    )
    stubs["dalvik/system/DexClassLoader.java"] = (
        "package dalvik.system; public class DexClassLoader extends ClassLoader {}"
    )
    stubs["com/github/catvod/crawler/Spider.java"] = (
        "package com.github.catvod.crawler; public class Spider {}"
    )
    stubs["com/github/catvod/spider/Cloud_quark.java"] = (
        "package com.github.catvod.spider; public class Cloud_quark {}"
    )
    stubs["com/github/catvod/spider/Pan.java"] = (
        "package com.github.catvod.spider; public class Pan { public Cloud_quark cloud; }"
    )
    stubs["com/pilipala/marcomovie/TvFtyCredentialHarvester.java"] = """package com.pilipala.marcomovie;

import android.content.Context;
import java.util.LinkedHashMap;
import java.util.Map;

class TvFtyCredentialHarvester {
    static String stubWeb = "";
    static String stubTicket = "";

    static class HarvestResult {
        final Map<String, String> credentials = new LinkedHashMap<>();
        String quarkMobileTicket = "";
    }

    static HarvestResult harvestDetailed(Context ctx, SourceEngine engine) {
        HarvestResult r = new HarvestResult();
        if (!stubWeb.isEmpty()) r.credentials.put("quark", stubWeb);
        r.quarkMobileTicket = stubTicket;
        return r;
    }

    static void persistHarvestedQuarkTicket(Context ctx, String web, String ticket) {
        TvFtyQuarkSession.saveQuarkServiceTicket(ctx, web, ticket);
    }
}
"""
    with tempfile.TemporaryDirectory(prefix="tv-quark-session-") as tmp:
        work = Path(tmp)
        stub_files = []
        for rel, body in stubs.items():
            p = work / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(body, encoding="utf-8")
            stub_files.append(str(p))

        jdk = base.resolve_jdk_bin()
        json_jar = base.ensure_json_jar()
        subprocess.run(
            [
                str(jdk / ("javac" + base.SUFFIX)),
                "-encoding",
                "UTF-8",
                "-source",
                "8",
                "-target",
                "8",
                "-Xlint:-options",
                "-cp",
                str(json_jar),
                "-d",
                str(work),
                str(base.SOURCES / "NetdiskCookieSync.java"),
                str(base.SOURCES / "TvFtyQuarkSession.java"),
                str(base.SOURCES / "PlaybackFailure.java"),
                str(Path(__file__).resolve().parent / "TvQuarkSessionChecks.java"),
                *stub_files,
            ],
            check=True,
        )
        subprocess.run(
            [
                str(jdk / ("java" + base.SUFFIX)),
                "-Dfile.encoding=UTF-8",
                "-Dfixture.root=" + str(work / "data"),
                "-cp",
                os.pathsep.join([str(work), str(json_jar)]),
                "com.pilipala.marcomovie.TvQuarkSessionChecks",
            ],
            check=True,
        )


if __name__ == "__main__":
    main()
