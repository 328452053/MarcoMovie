#!/usr/bin/env python3
"""Permanent behavioral regression for Android TV Emby multi-version (resolution / HDR / codec /
audio / container / STRM) selection, series grouping, in-player switcher helpers, legacy 'Emby'
WatchHistory resume compatibility, and real local-HTTP EmbyEngine E2E.
"""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
from urllib.parse import parse_qs, urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parent))
from android_compile_support import SUFFIX, compile_real_android_sources, resolve_jdk_bin

ROOT = Path(__file__).resolve().parents[2]


def make_video_stream(
    width,
    height,
    codec,
    video_range="",
    range_type="",
    dv_profile=-1,
    compat_id=-1,
    bit_depth=8,
    fps=24.0,
):
    st = {
        "Type": "Video",
        "Width": width,
        "Height": height,
        "Codec": codec,
        "BitDepth": bit_depth,
        "RealFrameRate": fps,
    }
    if video_range:
        st["VideoRange"] = video_range
    if range_type:
        st["VideoRangeType"] = range_type
    if dv_profile >= 0:
        st["DvProfile"] = dv_profile
    if compat_id >= 0:
        st["DvBlSignalCompatibilityId"] = compat_id
    return st


def make_audio_stream(codec, profile="", channels=2, is_default=True, title=""):
    st = {
        "Type": "Audio",
        "Codec": codec,
        "Channels": channels,
        "IsDefault": is_default,
    }
    if profile:
        st["Profile"] = profile
    if title:
        st["Title"] = title
    return st


def ms_4k_dovi_hdr10(ms_id, ep_label):
    return {
        "Id": ms_id,
        "Name": f"Series.{ep_label}.2160p.DV.HDR10.HEVC.mkv",
        "Container": "mkv",
        "Bitrate": 24_000_000,
        "Size": 6_400_000_000,
        "MediaStreams": [
            make_video_stream(3840, 2160, "hevc", "HDR", "DOVIWithHDR10", 8, 1, 10, 23.976),
            make_audio_stream("eac3", "Dolby Digital Plus + Dolby Atmos", 6, True, "Eng"),
        ],
    }


def ms_1080_sdr(ms_id, ep_label, explicit_sdr=True):
    return {
        "Id": ms_id,
        "Name": f"Series.{ep_label}.1080p.H264.mp4",
        "Container": "mp4",
        "Bitrate": 6_000_000,
        "Size": 1_800_000_000,
        "MediaStreams": [
            make_video_stream(
                1920,
                1080,
                "h264",
                "SDR" if explicit_sdr else "",
                "SDR" if explicit_sdr else "",
                -1,
                -1,
                8,
                24.0,
            ),
            make_audio_stream("aac", "LC", 2, True, "Chi"),
        ],
    }


def ms_720_ts(ms_id, ep_label):
    return {
        "Id": ms_id,
        "Name": f"Series.{ep_label}.720p.H264.ts",
        "Container": "mpegts",
        "Bitrate": 2_500_000,
        "Size": 750_000_000,
        "MediaStreams": [
            make_video_stream(1280, 720, "h264", "SDR", "SDR", -1, -1, 8, 25.0),
            make_audio_stream("aac", "LC", 2, True, "Chi"),
        ],
    }


MOVIE_MULTI_ITEM = {
    "Id": "mov_multi",
    "Name": "Multi Movie",
    "Type": "Movie",
    "ProductionYear": 2025,
    "Overview": "Three distinct Emby MediaSources.",
    "CommunityRating": 8.6,
    "ImageTags": {"Primary": "tag-multi"},
    "MediaSources": [
        {
            "Id": "ms_dv5",
            "Name": "Multi.Movie.2160p.DV.P5.HEVC.mkv",
            "Container": "mkv",
            "Bitrate": 25_000_000,
            "Size": 18_000_000_000,
            "MediaStreams": [
                make_video_stream(3840, 2160, "hevc", "DolbyVision", "DOVI", 5, -1, 10, 24.0),
                make_audio_stream("eac3", "Dolby Digital Plus + Dolby Atmos", 6, True, "Eng"),
            ],
        },
        {
            "Id": "ms_remux",
            "Name": "Multi.Movie.2160p.REMUX.DV.HDR10.TrueHD.mkv",
            "Container": "mkv",
            "Bitrate": 68_000_000,
            "Size": 52_000_000_000,
            "MediaStreams": [
                make_video_stream(3840, 2160, "hevc", "HDR", "DOVIWithHDR10", 8, 1, 10, 24.0),
                make_audio_stream("truehd", "Dolby TrueHD", 8, True, "Eng"),
            ],
        },
        {
            "Id": "ms_1080",
            "Name": "Multi.Movie.1080p.SDR.H264.mp4",
            "Container": "mp4",
            "Bitrate": 8_000_000,
            "Size": 4_200_000_000,
            "MediaStreams": [
                make_video_stream(1920, 1080, "h264", "SDR", "SDR", -1, -1, 8, 24.0),
                make_audio_stream("aac", "LC", 2, True, "Eng"),
            ],
        },
    ],
}

SERIES_EPISODES = [
    {
        "Id": "ep1",
        "Name": "第一集",
        "ParentIndexNumber": 1,
        "IndexNumber": 1,
        "MediaSources": [
            ms_4k_dovi_hdr10("ms_e1_4k", "S01E01"),
            ms_1080_sdr("ms_e1_1080", "S01E01", explicit_sdr=True),
        ],
    },
    {
        # Reversed order + omitted VideoRange on 1080P to test alignment & SDR unification
        "Id": "ep2",
        "Name": "第二集",
        "ParentIndexNumber": 1,
        "IndexNumber": 2,
        "MediaSources": [
            ms_1080_sdr("ms_e2_1080", "S01E02", explicit_sdr=False),
            ms_4k_dovi_hdr10("ms_e2_4k", "S01E02"),
        ],
    },
    {
        # Partial episode: ONLY 1080P exists
        "Id": "ep3",
        "Name": "第三集",
        "ParentIndexNumber": 1,
        "IndexNumber": 3,
        "MediaSources": [
            ms_1080_sdr("ms_e3_1080", "S01E03", explicit_sdr=True),
        ],
    },
    {
        # Extra 720P TS variant on ep4
        "Id": "ep4",
        "Name": "第四集",
        "ParentIndexNumber": 1,
        "IndexNumber": 4,
        "MediaSources": [
            ms_4k_dovi_hdr10("ms_e4_4k", "S01E04"),
            ms_1080_sdr("ms_e4_1080", "S01E04", explicit_sdr=True),
            ms_720_ts("ms_e4_720", "S01E04"),
        ],
    },
]

EP_BY_ID = {ep["Id"]: ep for ep in SERIES_EPISODES}


def main() -> None:
    errors = []
    item_get_counts = {}

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def reply(self, body, status=200):
            payload = json.dumps(body).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)

        def do_GET(self):
            if self.headers.get("X-Emby-Token") != "fixture-token":
                errors.append(f"missing token on GET {self.path}")
                self.reply({"error": "unauthorized"}, status=401)
                return
            parsed = urlsplit(self.path)
            path = parsed.path
            query = parse_qs(parsed.query)

            if path == "/media/emby/Users/u1/Items/bad_redirect":
                self.send_response(302)
                self.send_header("Location", "https://evil.example/emby/Users/u1/Items/mov_single")
                self.end_headers()
                return

            if path == "/media/emby/Users/u1/Items/mov_single":
                item_get_counts["mov_single"] = item_get_counts.get("mov_single", 0) + 1
                self.reply(
                    {
                        "Id": "mov_single",
                        "Name": "Single Movie",
                        "Type": "Movie",
                        "ProductionYear": 2024,
                        "Overview": "Single source",
                        "ImageTags": {"Primary": "tag-single"},
                        "MediaSources": [{"Id": "ms_single", "Container": "mp4"}],
                    }
                )
                return

            if path == "/media/emby/Users/u1/Items/mov_multi":
                item_get_counts["mov_multi"] = item_get_counts.get("mov_multi", 0) + 1
                self.reply(MOVIE_MULTI_ITEM)
                return

            if path == "/media/emby/Users/u1/Items/ser_multi":
                self.reply(
                    {
                        "Id": "ser_multi",
                        "Name": "Multi Series",
                        "Type": "Series",
                        "ProductionYear": 2025,
                        "Overview": "Heterogeneous multi-version series",
                        "ImageTags": {"Primary": "tag-series"},
                    }
                )
                return

            if path == "/media/emby/Shows/ser_multi/Episodes":
                start = int(query.get("StartIndex", ["0"])[0])
                # Force 2-page pagination (2 episodes per page, total 4)
                chunk = SERIES_EPISODES[start : start + 2]
                self.reply({"Items": chunk, "TotalRecordCount": len(SERIES_EPISODES)})
                return

            if path.startswith("/media/emby/Users/u1/Items/"):
                item_id = path.rsplit("/", 1)[-1]
                if item_id in EP_BY_ID:
                    item_get_counts[item_id] = item_get_counts.get(item_id, 0) + 1
                    self.reply(EP_BY_ID[item_id])
                    return

            errors.append(f"unexpected GET {self.path}")
            self.reply({}, status=404)

        def do_POST(self):
            if self.headers.get("X-Emby-Token") != "fixture-token":
                errors.append(f"missing token on POST {self.path}")
                self.reply({"error": "unauthorized"}, status=401)
                return
            length = int(self.headers.get("Content-Length", "0"))
            body = json.loads(self.rfile.read(length).decode("utf-8")) if length else {}
            parsed = urlsplit(self.path)
            if parsed.path.endswith("/PlaybackInfo"):
                ms_id = body.get("MediaSourceId", "")
                if not ms_id:
                    errors.append(f"missing MediaSourceId in PlaybackInfo {self.path}")
                    ms_id = "default"
                self.reply(
                    {
                        "PlaySessionId": f"sess-{ms_id}",
                        "MediaSources": [
                            {
                                "Id": ms_id,
                                "SupportsDirectStream": True,
                                "SupportsTranscoding": True,
                            }
                        ],
                    }
                )
                return
            errors.append(f"unexpected POST {self.path}")
            self.reply({}, status=404)

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        jdk_bin = resolve_jdk_bin()
        with tempfile.TemporaryDirectory(prefix="emby-multiver-") as tmp:
            work = Path(tmp)
            classes = work / "classes"
            cp = compile_real_android_sources(
                classes_dir=classes,
                work_dir=work,
                test_sources=[ROOT / "android-tv/tests/EmbyMultiVersionChecks.java"],
            )
            run_cp = os.pathsep.join(str(p) for p in cp)
            subprocess.run(
                [
                    str(jdk_bin / ("java" + SUFFIX)),
                    "-Dfile.encoding=UTF-8",
                    "-cp",
                    run_cp,
                    "com.pilipala.marcomovie.EmbyMultiVersionChecks",
                    f"http://127.0.0.1:{server.server_port}/media",
                ],
                cwd=str(ROOT),
                check=True,
            )
        if errors:
            raise AssertionError("Mock Emby server errors: " + str(errors))
        # Detail cached mov_multi variants once, coldEngine fetched once -> total 2 GETs (not 3!)
        if item_get_counts.get("mov_multi", 0) != 2:
            raise AssertionError(
                f"Expected exactly 2 GETs for mov_multi (1 detail + 1 cold start), got {item_get_counts}"
            )
        # ep4 variants were cached during series detail pagination -> 0 extra Item GETs on player()!
        if item_get_counts.get("ep4", 0) != 0:
            raise AssertionError(
                f"Expected 0 redundant Item GETs for cached ep4, got {item_get_counts}"
            )
    finally:
        server.shutdown()


if __name__ == "__main__":
    main()
