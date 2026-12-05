#!/usr/bin/env python3
"""Imports a release of an upstream video_player implementation, renamed.

    scripts/import_upstream.py android 2.13.0
    scripts/import_upstream.py avfoundation 2.12.1

Run it on an `upstream/<line>` branch only. It replaces the package directory
with upstream's code at that version, renamed so it can sit in an app beside
the official implementation, and records the base in upstream.json. Our cache
integration lives on the line branch and arrives by merging this branch into
it. See README.md, "Syncing with upstream".
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

PACKAGES = {
    "android": {
        "upstream": "video_player_android",
        "ours": "media_cache_video_player_android",
        "paths": [
            ("io/flutter/plugins/videoplayer", "dev/mediacache/flutter/videoplayer"),
        ],
        "contents": [
            (r"io\.flutter\.plugins\.videoplayer", "dev.mediacache.flutter.videoplayer"),
            (r"io/flutter/plugins/videoplayer", "dev/mediacache/flutter/videoplayer"),
            # Pigeon channels, the platform-view type, Dart imports, Gradle.
            (r"(?<!\w)video_player_android", "media_cache_video_player_android"),
            (r"\bAndroidVideoPlayer\b", "MediaCacheAndroidVideoPlayer"),
        ],
        # Upstream's native tests run in its example app, which isn't imported.
        "drop": ["android/src/test", "android/src/androidTest"],
        "forbidden": [r"io[./]flutter[./]plugins[./]videoplayer", r"(?<!\w)video_player_android"],
    },
    "avfoundation": {
        "upstream": "video_player_avfoundation",
        "ours": "media_cache_video_player_avfoundation",
        "paths": [],
        "contents": [
            # Module and target names, Pigeon channels, the privacy bundle.
            (r"(?<!\w)video_player_avfoundation", "media_cache_video_player_avfoundation"),
            (r"(?<![\w-])video-player-avfoundation", "media-cache-video-player-avfoundation"),
            # Obj-C has one global namespace, so every class, function and
            # constant is renamed, including SetUpFVP… and kFVP….
            (r"(?:\b|(?<=SetUp)|(?<=\bk))FVP", "MCVP"),
            (r"\bAVFoundationVideoPlayer\b", "MediaCacheAVFoundationVideoPlayer"),
            # The platform-view type and the event channel.
            (r"plugins\.flutter\.dev/video_player_ios\b", "plugins.flutter.dev/media_cache_video_player_ios"),
            (r"flutter\.dev/videoPlayer/videoEvents", "dev.mediacache.flutter/videoPlayer/videoEvents"),
        ],
        # macOS stays on the official implementation; the native tests run in
        # upstream's example app, which isn't imported.
        "drop": ["darwin/RunnerTests", "darwin/*/Sources/*_macos"],
        "forbidden": [
            r"(?<!\w)video_player_avfoundation",
            r"FVP",
            r"(?<!\w)video_player_ios",
            r"flutter\.dev/videoPlayer",
        ],
    },
}

# Never imported: upstream's own docs and example app. Ours replace them.
DROP_ALWAYS = ["example", "CHANGELOG.md", "README.md", ".dart_tool", "pubspec.lock"]


def fetch(upstream: str, version: str, into: Path) -> Path:
    cached = Path.home() / ".pub-cache/hosted/pub.dev" / f"{upstream}-{version}"
    dest = into / f"{upstream}-{version}"
    if cached.is_dir():
        shutil.copytree(cached, dest)
        return dest
    url = f"https://pub.dev/api/archives/{upstream}-{version}.tar.gz"
    archive = into / "archive.tar.gz"
    urllib.request.urlretrieve(url, archive)
    dest.mkdir()
    with tarfile.open(archive) as tar:
        tar.extractall(dest, filter="data")
    return dest


def drop(tree: Path, patterns: list) -> None:
    for pattern in patterns:
        for path in tree.glob(pattern):
            if path.is_dir():
                shutil.rmtree(path)
            else:
                path.unlink()


def rename_paths(tree: Path, spec: dict) -> None:
    for old, new in spec["paths"]:
        for src in sorted(tree.rglob("*"), key=lambda p: -len(p.parts)):
            rel = src.relative_to(tree).as_posix()
            if src.is_dir() and rel.endswith(old):
                dst = tree / (rel[: -len(old)] + new)
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.move(src, dst)
    for src in sorted(tree.rglob("*"), key=lambda p: -len(p.parts)):
        name = src.name
        new_name = name.replace(spec["upstream"], spec["ours"]) if spec["ours"] not in name else name
        new_name = re.sub(r"^FVP", "MCVP", new_name)
        new_name = new_name.replace("video-player-avfoundation", "media-cache-video-player-avfoundation")
        if new_name != name:
            src.rename(src.with_name(new_name))
    for path in sorted(tree.rglob("*"), key=lambda p: -len(p.parts)):
        if path.is_dir() and not any(path.iterdir()):
            path.rmdir()


def rename_contents(tree: Path, spec: dict) -> None:
    for path in tree.rglob("*"):
        if not path.is_file():
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        new = text
        for pattern, replacement in spec["contents"]:
            new = re.sub(pattern, replacement, new)
        if new != text:
            path.write_text(new, encoding="utf-8")


def check(tree: Path, spec: dict) -> None:
    leftovers = []
    for path in tree.rglob("*"):
        rel = path.relative_to(tree).as_posix()
        for pattern in spec["forbidden"]:
            if re.search(pattern, rel):
                leftovers.append(f"path {rel}")
        if path.is_file():
            try:
                text = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                continue
            for n, line in enumerate(text.splitlines(), 1):
                for pattern in spec["forbidden"]:
                    if re.search(pattern, line):
                        leftovers.append(f"{rel}:{n}: {line.strip()}")
    if leftovers:
        sys.exit("Official names survived the rename:\n  " + "\n  ".join(leftovers))


def main() -> None:
    if len(sys.argv) != 3 or sys.argv[1] not in PACKAGES:
        sys.exit(f"usage: {sys.argv[0]} {{{'|'.join(PACKAGES)}}} <version>")
    key, version = sys.argv[1], sys.argv[2]
    spec = PACKAGES[key]

    branch = subprocess.run(
        ["git", "-C", str(ROOT), "rev-parse", "--abbrev-ref", "HEAD"],
        capture_output=True, text=True, check=True,
    ).stdout.strip()
    if not branch.startswith("upstream/"):
        sys.exit(f"Run this on an upstream/<line> branch, not {branch}.")

    with tempfile.TemporaryDirectory() as tmp:
        tree = fetch(spec["upstream"], version, Path(tmp))
        drop(tree, DROP_ALWAYS + spec["drop"])
        rename_paths(tree, spec)
        rename_contents(tree, spec)
        check(tree, spec)

        target = ROOT / "packages" / spec["ours"]
        if target.exists():
            shutil.rmtree(target)
        shutil.copytree(tree, target)
        for path in target.rglob("*"):
            os.chmod(path, 0o755 if path.is_dir() else 0o644)

    bases_file = ROOT / "upstream.json"
    bases = json.loads(bases_file.read_text()) if bases_file.exists() else {}
    bases[spec["upstream"]] = version
    bases_file.write_text(json.dumps(dict(sorted(bases.items())), indent=2) + "\n")
    print(f"Imported {spec['upstream']} {version} into packages/{spec['ours']}.")
    print(f'Commit it as "Import {spec["upstream"]} {version}".')


if __name__ == "__main__":
    main()
