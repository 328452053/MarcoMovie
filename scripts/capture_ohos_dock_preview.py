#!/usr/bin/env python3
"""Capture the SDK ArkUI Previewer's own frames and input events (macOS/Linux)."""
import argparse
import asyncio
from contextlib import suppress
from hashlib import sha256
import io
import json
import os
from pathlib import Path
import platform
import re
import secrets
import shutil
import socket
import subprocess
import tempfile
import time

from PIL import Image, ImageChops
from websockets.asyncio.client import connect


def write_json(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def available_port():
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def previewer_path(tools):
    preview = tools / "sdk/default/openharmony/previewer"
    for name in (preview / "common/bin/Previewer", *preview.rglob("Previewer")):
        if name.is_file() and os.access(name, os.X_OK):
            return name
    raise FileNotFoundError(f"No executable Previewer in {preview}")


async def capture(workspace, tools, directory, device, width, height):
    previewer = previewer_path(tools)
    directory.mkdir(parents=True, exist_ok=False)
    frame_dir = directory / "frames"
    frame_dir.mkdir()
    started = time.monotonic()
    received = []
    events = []
    native_actions = []
    materials = []
    selected_in_tree = set()
    state = {"command": None, "branch": None, "error": None}
    sdk = tools / "sdk/default"
    intermediate = workspace / "entry/build/default/intermediates"
    compiled = intermediate / "loader_out/default/ets"
    abc = (compiled / "modules.abc").read_bytes()
    port = available_port()
    ident = "marco" + secrets.token_hex(5)
    sid = secrets.token_hex(12)
    pipe_path = Path("/tmp") / f"{ident}_commandPipe"
    report = {
        "device": device, "viewportPixels": [width, height], "dpi": 160,
        "source": "Official HarmonyOS SDK ArkUI Previewer, isolated native component host",
        "host": platform.platform(), "sdkVersion": (tools / "version.txt").read_text(),
        "modulesAbcSha256": sha256(abc).hexdigest(),
    }

    async def commands(reader, writer):
        state["command"] = writer
        try:
            while True:
                message = json.loads((await reader.readuntil(b"\0"))[:-1])
                events.append({"seconds": time.monotonic() - started, "fromPreviewer": message})
                if message.get("command") == "inspector":
                    tree = message.get("result", "")
                    selected_in_tree.update(
                        int(index) for index in re.findall(r"marco-preview-selection-([0-3])", str(tree))
                    )
                    for key in ("marco-native-dock-tabs", "marco-native-dock-solid"):
                        if key in str(tree):
                            state["branch"] = key
        except (asyncio.IncompleteReadError, ConnectionError):
            pass
        finally:
            writer.close()

    async def log_output(proc):
        size = 0
        carry = ""
        with (directory / "previewer.log").open("wb") as output:
            while chunk := await proc.stdout.read(16384):
                if size < 2_000_000:
                    output.write(chunk[:2_000_000 - size])
                size += len(chunk)
                content = carry + chunk.decode(errors="replace")
                carry = content[-100:]
                for kind, index in re.findall(r"MARCO_DOCK_ACTION\s+(select|longPress)\s+(\d+)", content):
                    if (kind, int(index)) not in native_actions:
                        native_actions.append((kind, int(index)))
                materials.extend(re.findall(r"MARCO_DOCK_MATERIAL\s+(true|false|unavailable)", content))
                if "[JsEngine Crash]" in content and state["error"] is None:
                    state["error"] = "SDK reported a native Previewer crash"
                    with suppress(ProcessLookupError):
                        proc.kill()

    async def frame_stream(proc):
        deadline = time.monotonic() + 35
        ws = None
        while time.monotonic() < deadline and proc.returncode is None:
            try:
                ws = await connect(
                    f"ws://127.0.0.1:{port}/{sid}", subprotocols=["ws"],
                    max_size=16 * 1024 * 1024, open_timeout=2, proxy=None,
                )
                break
            except (OSError, TimeoutError):
                await asyncio.sleep(.1)
        if ws is None:
            return
        async with ws:
            async for packet in ws:
                # Rich Previewer full refresh is a binary header followed by JPEG.
                if not isinstance(packet, bytes) or len(packet) < 40:
                    continue
                start = packet.find(b"\xff\xd8", 0, 128)
                if start == -1:
                    raise ValueError(f"Unexpected SDK frame header {packet[:40].hex()}")
                jpeg = packet[start:]
                with Image.open(io.BytesIO(jpeg)) as image:
                    if image.format != "JPEG" or image.size != (width, height):
                        raise ValueError(f"Unexpected SDK frame dimensions {image.size}")
                    image.verify()
                filename = f"{len(received):05d}.jpg"
                (frame_dir / filename).write_bytes(jpeg)
                received.append({"seconds": time.monotonic() - started, "file": filename})

    def snapshot(name):
        source = frame_dir / received[-1]["file"]
        shutil.copyfile(source, directory / f"{name}.jpg")
        with Image.open(source) as original:
            original.save(directory / f"{name}.png")
        return source

    async def wait_for(predicate, description, timeout=20):
        stop = time.monotonic() + timeout
        while not predicate():
            if state["error"] or proc.returncode is not None:
                raise RuntimeError(state["error"] or f"Previewer exited {proc.returncode}")
            if stream.done():
                stream.result()
                raise RuntimeError(f"Previewer image stream closed before {description}")
            if time.monotonic() >= stop:
                raise TimeoutError(f"Timed out waiting for {description}")
            await asyncio.sleep(.08)

    async def mouse(command, x, y):
        message = {"version": "1.0.1", "type": "action", "command": command,
                   "args": {"x": round(x), "y": round(y)}}
        events.append({"seconds": time.monotonic() - started, "sentToPreviewer": message})
        state["command"].write(json.dumps(message).encode() + b"\0")
        await state["command"].drain()

    server = await asyncio.start_unix_server(commands, str(pipe_path), limit=8 * 1024 * 1024)
    with tempfile.TemporaryDirectory(prefix="marco-preview-libs-") as libdir:
        env = os.environ.copy()
        if platform.system() == "Linux":
            # Some Linux SDK distributions omit the compatibility soname for zlib.
            system_zlib = Path("/lib/x86_64-linux-gnu/libz.so.1")
            if system_zlib.is_file():
                (Path(libdir) / "libshared_libz.so").symlink_to(system_zlib)
            env["LD_LIBRARY_PATH"] = os.pathsep.join(
                [libdir, str(previewer.parent), str(sdk / "hms/toolchains/lib"), env.get("LD_LIBRARY_PATH", "")]
            )
        args = [
            str(previewer), "-j", str(compiled), "-arp", str(intermediate / "res/default"),
            "-ljPath", str(intermediate / "loader/default/loader.json"), "-hsp", str(sdk / "hms"),
            "-s", ident, "-sid", sid, "-lws", str(port), "-n", "entry", "-url", "pages/Index",
            "-pm", "Stage", "-pages", "main_pages", "-av", "ACE_2_0", "-device", device,
            "-or", str(width), str(height), "-cr", str(width), str(height), "-sd", "160",
            "-o", "portrait" if width < height else "landscape", "-cm", "dark", "-l", "zh_CN",
            "-shape", "rect", "-refresh", "full", "-cpm", "false",
        ]
        proc = await asyncio.create_subprocess_exec(
            *args, cwd=previewer.parent, env=env, stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.STDOUT,
        )
        logger = asyncio.create_task(log_output(proc))
        stream = asyncio.create_task(frame_stream(proc))
        try:
            await wait_for(lambda: received and state["command"], "first native frame", 40)
            await asyncio.sleep(1.5)
            original = snapshot("home")
            count = len(received)
            dock_width = 284 if width < 600 else 332
            x = width / 2 + dock_width / 8
            y = height - 36
            await mouse("MousePress", x, y)
            await asyncio.sleep(.12)
            await mouse("MouseRelease", x, y)
            await wait_for(lambda: len(received) > count, "native response to tab input")
            await asyncio.sleep(1.3)
            selected = snapshot("library")
            with Image.open(original) as first, Image.open(selected) as last:
                region = (int((width - dock_width) / 2), height - 64, int((width + dock_width) / 2), height - 8)
                different = ImageChops.difference(first.crop(region), last.crop(region)).getbbox()
                if not different:
                    raise RuntimeError("Native tab input produced no visible change in the Dock")
            await wait_for(
                lambda: ("select", 2) in native_actions or 2 in selected_in_tree,
                "ArkTS selection callback or its resulting state in the native inspector",
            )
            report["clickedTab"] = 2
            report["changedDockPixelsBoundingBox"] = different
            report["status"] = "passed"
        except Exception as error:
            report["status"] = "failed"
            report["failure"] = str(error)
            raise
        finally:
            if proc.returncode is None:
                with suppress(ProcessLookupError):
                    proc.kill()
            stream.cancel()
            with suppress(Exception, asyncio.CancelledError):
                await stream
            await logger
            await proc.wait()
            server.close()
            await server.wait_closed()
            pipe_path.unlink(missing_ok=True)
            report.update({
                "inspectedNativeControl": state["branch"],
                "reportedMaterialCapability": list(dict.fromkeys(materials)),
                "componentCallbacks": native_actions, "inspectedSelections": sorted(selected_in_tree),
                "framesReceived": len(received),
            })
            write_json(directory / "report.json", report)
            write_json(directory / "frames.json", received)
            write_json(directory / "events.json", events)
    if len(received) > 1 and shutil.which("ffmpeg"):
        manifest = directory / "timeline.ffconcat"
        lines = ["ffconcat version 1.0"]
        for index, entry in enumerate(received):
            lines.append(f"file 'frames/{entry['file']}'")
            if index + 1 < len(received):
                duration = received[index + 1]["seconds"] - entry["seconds"]
                lines.append(f"duration {max(.001, duration):.6f}")
        manifest.write_text("\n".join(lines) + "\n")
        subprocess.run([
            "ffmpeg", "-loglevel", "error", "-nostdin", "-y", "-f", "concat", "-safe", "0",
            "-i", str(manifest), "-fps_mode", "vfr", "-an", "-c:v", "libx264",
            "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(directory / "preview.mp4"),
        ], check=True)


async def run(args):
    failures = []
    for device, width, height in (("phone", 390, 844), ("tablet", 1100, 760)):
        try:
            await capture(args.workspace.resolve(), args.tools.resolve(), args.out.resolve() / device,
                          device, width, height)
        except Exception as error:
            failures.append(f"{device}: {error}")
    if failures:
        raise SystemExit("\n".join(failures))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tools", type=Path, required=True, help="SDK command-line-tools directory")
    parser.add_argument("--workspace", type=Path, required=True, help="Built build_ohos_dock_preview.py workspace")
    parser.add_argument("--out", type=Path, required=True, help="Fresh directory for raw Previewer evidence")
    asyncio.run(run(parser.parse_args()))
