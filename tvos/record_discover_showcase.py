#!/usr/bin/env python3
# Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
"""Record live Siri Remote interaction on a fresh Apple TV simulator."""
import argparse
import hashlib
from functools import partial
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import secrets
import shutil
import signal
import subprocess
import tempfile
import threading
import time
from urllib.parse import urlsplit, urlunsplit
from urllib.request import urlopen
import xml.etree.ElementTree as ET

import run_tvos_simulator_verify as sim

SCREENSHOTS = ("film-a", "film-b", "first-row", "detail")


def prepare_film_sample(work):
    catalog = sim.TVOS_DIR / "Tests" / "DiscoverShowcaseAssets" / "catalog.json"
    film = next(f for f in json.loads(catalog.read_text()) if f["id"] == "film-b")
    sample = film["sample"]
    if urlsplit(sample["url"]).scheme != "https":
        raise ValueError("Expected a licensed HTTPS film sample")
    with urlopen(sample["url"], timeout=40) as result:
        source = result.read(32 * 1024 * 1024)
    if hashlib.sha256(source).hexdigest() != sample["sha256"]:
        raise ValueError("Downloaded sample does not match its catalog SHA-256")
    original = work / "licensed-source"
    original.write_bytes(source)
    preview = work / "film-b-sample.mp4"
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(original), "-ss", str(sample["start"]),
                    "-t", str(sample["duration"]), "-an", "-vf", "scale=960:-2", "-c:v", "libx264",
                    "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(preview)], check=True)
    return {"film": film["title"], "sourceSHA256": sample["sha256"],
            "playedClipSHA256": hashlib.sha256(preview.read_bytes()).hexdigest()}


class Capture:
    def __init__(self, udid, env, out, work):
        self.udid, self.env, self.out, self.work = udid, env, out, work
        self.process = None
        self.start_time = None
        self.events = []
        self.dimensions = {}

    def command(self, action):
        if action == "start":
            if self.start_time is not None:
                raise ValueError("Duplicate recording start")
            with (self.work / "simctl.log").open("w") as log:
                self.process = subprocess.Popen(["xcrun", "simctl", "io", self.udid, "recordVideo", "--codec=h264",
                                                 str(self.work / "live.mp4")], env=self.env, stdout=log, stderr=log)
            self.start_time = time.monotonic()
            time.sleep(1)
            if self.process.poll() is not None:
                raise RuntimeError((self.work / "simctl.log").read_text())
        elif action == "stop":
            if self.process is None:
                raise ValueError("Recording did not start")
            self.stop()
        elif action in SCREENSHOTS:
            original = self.work / (action + ".png")
            sim._run(["xcrun", "simctl", "io", self.udid, "screenshot", str(original)], env=self.env)
            info = sim._png_info(original)
            size = [info["width"], info["height"]]
            if size[0] * 9 != size[1] * 16 or size[0] < 1920:
                raise ValueError(f"Unexpected simulator framebuffer size: {size}")
            self.dimensions[action] = size
            target = self.out / original.name
            if size == [1920, 1080]:
                shutil.copyfile(original, target)
            else:
                # Preserve the full frame when only a 4K device type is available.
                sim._run(["sips", "--resampleWidth", "1920", str(original), "--out", str(target)], env=self.env)
        else:
            raise ValueError("Unknown capture command")
        self.events.append({"action": action, "secondsSinceRecordingStart": round(time.monotonic() - self.start_time, 2)})

    def stop(self):
        p, self.process = self.process, None
        if p is not None and p.poll() is None:
            p.send_signal(signal.SIGINT)
            try:
                p.wait(timeout=18)
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait()
                raise RuntimeError("simctl did not finalize the recording")


class CaptureHandler(BaseHTTPRequestHandler):
    def __init__(self, *args, capture, nonce, **kwargs):
        self.capture, self.nonce = capture, nonce
        super().__init__(*args, **kwargs)

    def do_GET(self):
        if self.path != f"/{self.nonce}/film-b-sample.mp4":
            self.send_error(404)
            return
        sample = (self.capture.work / "film-b-sample.mp4").read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", "video/mp4")
        self.send_header("Content-Length", str(len(sample)))
        self.end_headers()
        self.wfile.write(sample)

    def do_POST(self):
        prefix = "/" + self.nonce + "/"
        if not self.path.startswith(prefix):
            self.send_error(404)
            return
        try:
            self.capture.command(self.path[len(prefix):])
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
            self.send_error(500, str(error))
            return
        self.send_response(200)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, fmt, *args):
        pass


def create_device(runtime, env):
    types = runtime.get("supportedDeviceTypes") or json.loads(
        sim._run(["xcrun", "simctl", "list", "devicetypes", "--json"], env=env).stdout
    )["devicetypes"]
    choices = [d for d in types if "Apple-TV" in d["identifier"]]
    choices.sort(key=lambda d: ("4K" in d["name"], "3rd" not in d["name"], d["name"]))
    for device in choices:
        result = sim._run(["xcrun", "simctl", "create", "MarcoMovie-Discover", device["identifier"],
                           runtime["identifier"]], env=env, check=False)
        if result.returncode == 0:
            return result.stdout.strip(), device["name"]
    raise RuntimeError("No supported Apple TV simulator device type")


def sample_pixels(path, video=False):
    filters = ("fps=5," if video else "") + "scale=64:36:flags=area,format=rgb24"
    return subprocess.check_output(["ffmpeg", "-nostdin", "-v", "error", "-i", str(path), "-vf", filters,
                                    "-f", "rawvideo", "-an", "-"])


def validate_recording(video, shots):
    probe = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "v:0",
                                                "-show_entries", "stream=codec_name,width,height:format=duration",
                                                "-of", "json", str(video)]))
    stream = probe["streams"][0]
    duration = float(probe["format"]["duration"])
    if (stream["width"], stream["height"], stream["codec_name"]) != (1920, 1080, "h264"):
        raise ValueError("Expected a full-frame 1080p H.264 video")
    if not 3 <= duration <= 60 or video.stat().st_size >= 32 * 1024 * 1024:
        raise ValueError(f"Unexpected showcase duration or size: {duration}s / {video.stat().st_size} bytes")
    # Verify the order of movie art observed in the continuous simulator
    # recording by comparing video frames with independent framebuffer captures.
    a, b = (sample_pixels(shots / (name + ".png")) for name in ("film-a", "film-b"))
    stride = len(a)
    separation = sum(abs(x-y) for x, y in zip(a, b)) / stride
    if separation < 6:
        raise ValueError("The two movie frames are visually indistinguishable")
    data = sample_pixels(video, video=True)
    observed = []
    for i in range(0, len(data) - stride + 1, stride):
        f = data[i:i+stride]
        distances = [sum(abs(x-y) for x, y in zip(f, ref)) / stride for ref in (a, b)]
        if min(distances) < max(10, separation * 0.43) and abs(distances[0]-distances[1]) > separation * 0.25:
            name = "film-a" if distances[0] < distances[1] else "film-b"
            if not observed or observed[-1] != name:
                observed.append(name)
    if observed[:4] != ["film-a", "film-b", "film-a", "film-b"]:
        raise ValueError(f"Frame samples failed the A → B → A → B check: {observed}")
    return {**stream, "durationSeconds": duration, "bytes": video.stat().st_size, "filmOrderInRecordedFrames": observed}


def record(out):
    assets = sim.TVOS_DIR / "Tests" / "DiscoverShowcaseAssets"
    readme = assets / "README.md"
    credits = [readme] + [p for p in sorted(assets.glob("*.md")) if p != readme]
    (out / "film-credits.md").write_text("\n\n".join(p.read_text().strip() for p in credits) + "\n")
    dev, runtime, xcode = sim._select_developer_dir_and_tvos_runtime()
    env = {**os.environ, "DEVELOPER_DIR": dev}
    udid, device = create_device(runtime, env)
    project = sim.TVOS_DIR / "RunnerProject" / "MarcoMovieTV.xcodeproj"
    schemes = project / "xcshareddata" / "xcschemes"
    scheme = schemes / f"DiscoverShowcase-{udid}.xcscheme"
    try:
        sim._run(["xcrun", "simctl", "boot", udid], env=env)
        sim._run(["xcrun", "simctl", "bootstatus", udid, "-b"], env=env)
        with tempfile.TemporaryDirectory(prefix="marco-discover-") as temp:
            work = Path(temp)
            sample = prepare_film_sample(work)
            capture = Capture(udid, env, out, work)
            nonce = secrets.token_hex(16)
            handler = partial(CaptureHandler, capture=capture, nonce=nonce)
            with HTTPServer(("127.0.0.1", 0), handler) as listener:
                host, port = listener.server_address
                endpoint = urlunsplit(("http", f"{host}:{port}", "/" + nonce, "", ""))
                tree = ET.parse(schemes / "MarcoMovieTV.xcscheme")
                action = tree.find("TestAction")
                action.set("shouldUseLaunchSchemeArgsEnv", "NO")
                variables = ET.SubElement(action, "EnvironmentVariables")
                ET.SubElement(variables, "EnvironmentVariable", key="MARCO_SHOWCASE_CAPTURE", value=endpoint, isEnabled="YES")
                tree.write(scheme, encoding="utf-8", xml_declaration=True)
                threading.Thread(target=listener.serve_forever, daemon=True).start()
                try:
                    cmd = ["xcodebuild", "test", "-project", str(project), "-scheme", scheme.stem,
                           "-destination", "id=" + udid, "-parallel-testing-enabled", "NO",
                           "-resultBundlePath", str(work / "Discover.xcresult"),
                           "-only-testing:MarcoMovieTVRemoteTests/DiscoverCarouselTests",
                           "CODE_SIGNING_ALLOWED=YES", "CODE_SIGN_IDENTITY=-", "CODE_SIGNING_REQUIRED=NO"]
                    with (out / "xcodebuild.log").open("w") as log:
                        subprocess.run(cmd, env=env, check=True, stdout=log, stderr=subprocess.STDOUT)
                finally:
                    listener.shutdown()
                    capture.stop()
            if [e["action"] for e in capture.events] != ["start", "film-a", "film-b", "first-row", "stop", "detail"]:
                raise ValueError(f"Incomplete recording or stills: {capture.events}")
            video = out / "discover-remote.mp4"
            subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(work / "live.mp4"), "-an",
                            "-vf", "fps=30,scale=1920:1080:flags=lanczos", "-c:v", "libx264", "-pix_fmt", "yuv420p",
                            "-preset", "fast", "-crf", "18", "-maxrate", "6M", "-bufsize", "10M",
                            "-movflags", "+faststart", str(video)], check=True)
            proof = validate_recording(video, out)
            proof.update({"xcode": xcode, "runtime": runtime["name"], "device": device,
                          "commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=sim.REPO_ROOT, text=True).strip(),
                          "captureTool": "simctl io recordVideo", "captureEvents": capture.events,
                          "originalFramebufferSizes": capture.dimensions, "playbackTarget": sample})
            (out / "capture.json").write_text(json.dumps(proof, ensure_ascii=False, indent=2) + "\n")
    finally:
        scheme.unlink(missing_ok=True)
        sim._run(["xcrun", "simctl", "shutdown", udid], env=env, check=False)
        sim._run(["xcrun", "simctl", "delete", udid], env=env, check=False)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", required=True, type=Path)
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    record(args.output_dir)
