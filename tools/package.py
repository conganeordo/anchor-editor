"""Package a Windows release from a clean verified Git checkout."""
from __future__ import annotations

import argparse
import hashlib
import json
import io
import os
import re
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile
import player_bundle

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / ".local"
WORK = LOCAL / "workflow"
MANIFEST = ROOT.parent / "anchor-rust/Cargo.toml"
NATIVE = ROOT.parent / "anchor-godot/native/Cargo.toml"
COMPONENTS = ("anchor-godot", "anchor-rust", "anchor-spec")


def output(*args):
    return subprocess.check_output(args, cwd=ROOT, encoding="utf-8").strip()


def run(*args, cwd=ROOT, **kwargs):
    subprocess.run(args, cwd=cwd, check=True, **kwargs)


def digest(path):
    with path.open("rb") as fp:
        return hashlib.file_digest(fp, "sha256").hexdigest()


def archive(folder, path):
    with zipfile.ZipFile(path, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=5) as out:
        for file in sorted(folder.rglob("*")):
            if file.is_file():
                out.write(file, file.relative_to(folder.parent).as_posix())


def licenses(dir_, engine):
    dir_.mkdir()
    run(engine, "--headless", "--path", ROOT, "--script", "res://tools/notices.gd", "--", dir_ / "godot.txt")
    packages = {}
    for manifest in (MANIFEST, NATIVE):
        metadata = json.loads(output("cargo", "metadata", "--manifest-path", manifest,
                                     "--locked", "--format-version", "1"))
        packages.update((pkg["id"], pkg) for pkg in metadata["packages"])
    with (dir_ / "crates.txt").open("w", encoding="utf-8") as out:
        for package in packages.values():
            name = package["name"]
            if name in ("anchor-runtime", "anchor-godot"):
                continue
            out.write(f"\n{name} {package['version']} ({package['license']})\n")
            src = Path(package["manifest_path"]).parent
            files = sorted(src.glob("LICENSE*"))
            if package["license"] == "MPL-2.0" and name.startswith(("godot", "gdextension-")):
                out.write("Copyright (c) godot-rust; Bromeon and contributors.\n"
                          "Mozilla Public License 2.0 https://mozilla.org/MPL/2.0/\n"
                          f"Unmodified source: https://crates.io/api/v1/crates/{name}/{package['version']}/download\n")
                continue
            if name == "nanoserde-derive" and not files:
                parent = next(p for p in packages.values() if p["name"] == "nanoserde")
                files = [Path(parent["manifest_path"]).parent / "LICENSE-MIT"]
            if not files:
                raise RuntimeError(f"missing license for {name}")
            for file in files:
                out.write(f"\n{file.name}\n{file.read_text(encoding='utf-8')}\n")
    rust = Path(output("rustc", "--print", "sysroot")) / "share/doc/rust"
    shutil.copy2(rust / "COPYRIGHT-library.html", dir_ / "COPYRIGHT-library.html")
    shutil.copytree(rust / "licenses", dir_ / "licenses")


def smoke(archive_path):
    with tempfile.TemporaryDirectory(prefix="全新环境 ", dir=LOCAL) as tmp:
        with zipfile.ZipFile(archive_path) as package:
            package.extractall(tmp)
        app = Path(tmp) / "Anchor"
        env = os.environ.copy()
        env["APPDATA"] = str(Path(tmp) / "profile")
        env.pop("GODOT", None)
        engine = app / "runtime/Godot.exe"
        project = app / "samples/lamp.anchor.json"
        result = subprocess.run(
            [engine, "--headless", "--path", app, "--quit-after", "350",
             "--script", "res://tests/integration/portable.gd", "--", "--template", project],
            cwd=app, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            timeout=45, encoding="utf-8", errors="replace"
        )
        print(result.stdout, flush=True)
        if result.returncode or "PASS portable" not in result.stdout or "ERROR:" in result.stdout:
            raise RuntimeError("portable test failed")
        with zipfile.ZipFile(archive_path.parent / "Anchor-Godot.zip") as player:
            player.extractall(tmp)
        host = Path(tmp) / "GodotPlayer"
        check = subprocess.run(
            [engine, "--headless", "--path", host, "--quit-after", "300", "--", "--check"],
            cwd=host, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            timeout=45, encoding="utf-8", errors="replace")
        print(check.stdout, flush=True)
        if check.returncode or "PASS isolated Godot player" not in check.stdout or "ERROR:" in check.stdout:
            raise RuntimeError("extracted Godot player failed")
        for source in [project, app / "samples/lamp.motion.json"]:
            png = Path(tmp) / (source.stem + ".png")
            run(app / "anchor-runtime.exe", source, png, "24", "--size", "384x256", cwd=app, env=env)
            if png.stat().st_size < 5000:
                raise RuntimeError("unexpected empty preview")


def build_binaries():
    target = LOCAL / "release-target"
    env = os.environ.copy()
    flags = env.get("CARGO_ENCODED_RUSTFLAGS", "").split("\x1f") if "CARGO_ENCODED_RUSTFLAGS" in env else env.get("RUSTFLAGS", "").split()
    for path, alias in [(Path.home(), "/home"), (ROOT.parent, "/workspace")]:
        for spelling in sorted({str(path), path.as_posix()}):
            flags.append(f"--remap-path-prefix={spelling}={alias}")
    env["CARGO_ENCODED_RUSTFLAGS"] = "\x1f".join(flags)
    for manifest in (NATIVE, MANIFEST):
        run("cargo", "build", "--manifest-path", manifest, "--release", "--locked",
            "--target-dir", target, env=env)
    return target / "release"


def build(engine, out, report):
    projects = [ROOT, *(ROOT.parent / name for name in COMPONENTS)]
    revisions = {}
    for repo in projects:
        if output("git", "-C", repo, "status", "--porcelain"):
            raise RuntimeError(f"commit edits in {repo.name} before packaging")
        revisions[repo.name] = output("git", "-C", repo, "rev-parse", "HEAD")
    binaries = build_binaries()
    out.mkdir(parents=True, exist_ok=False)
    app = out / "Anchor"
    with zipfile.ZipFile(out / "Anchor-source.zip", "x") as source:
        for repo in projects:
            data = subprocess.check_output(
                ["git", "-C", repo, "archive", "--format=zip", revisions[repo.name]])
            with zipfile.ZipFile(io.BytesIO(data)) as part:
                for entry in part.infolist():
                    if not entry.is_dir():
                        source.writestr(f"{repo.name}/{entry.filename}", part.read(entry),
                                        compress_type=zipfile.ZIP_DEFLATED)
                if repo == ROOT:
                    part.extractall(app)
                elif repo.name == "anchor-godot":
                    for entry in part.namelist():
                        if entry.startswith("addons/anchor/") and entry.endswith((".gd", ".gdextension")):
                            part.extract(entry, app)
                    lib = Path("addons/anchor/bin/anchor_godot.dll")
                    (app / lib.parent).mkdir(exist_ok=True)
                    shutil.copy2(binaries / lib.name, app / lib)
                    (app / "addons/anchor/LICENSE").write_bytes(part.read("LICENSE"))
    rev = "\n".join(f"{name} {sha}" for name, sha in revisions.items())
    (app / "runtime").mkdir()
    shutil.copy2(engine, app / "runtime/Godot.exe")
    (app / "runtime/.gdignore").touch()
    licenses(app / "notices", engine)
    rust = binaries / "anchor-runtime.exe"
    shutil.copy2(MANIFEST.parent / "LICENSE", app / "notices/anchor-runtime.txt")
    shutil.copy2(rust, app / rust.name)
    samples = app / "samples"
    samples.mkdir(exist_ok=True)
    for name in ["lamp.anchor.json", "lamp.motion.json", "Steps.anchor.json", "Left.motion.json", "Right.motion.json"]:
        shutil.copy2(WORK / name, samples / name)
    shutil.copytree(WORK / "灯具 parts", samples / "parts",
                    ignore=lambda folder, entries: [name for name in entries if not name.endswith(".png")])
    if len(list((samples / "parts").iterdir())) != 6:
        raise RuntimeError("unexpected sample source list")
    run(rust, samples / "lamp.anchor.json", samples / "preview.gif", "--size", "448x448")
    version = re.search(r'^config/version="([^"]+)"', (app / "project.godot").read_text(encoding="utf-8"), re.M)[1]
    (app / "BUILD.txt").write_text(
        f"Anchor {version}\n{rev}\nGodot {output(engine, '--version')}\n{output('rustc','--version')}\n",
        encoding="utf-8")
    player = out / "GodotPlayer"
    player_bundle.install(app, player, samples)
    shutil.copytree(app / "notices", player / "notices")
    archive(player, out / "Anchor-Godot.zip")
    dist = out / "Anchor-Windows-x64.zip"
    archive(app, dist)
    smoke(dist)
    if report:
        raw = report.read_bytes()
        text = raw.decode("utf-16" if raw.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8-sig")
        (out / "verification.log").write_text(text.replace(str(ROOT), ".").replace(ROOT.as_posix(), "."), encoding="utf-8")
    for name in ["reopened.png","pose.png","binding.png","curve.png","library.png","export-config.png","handles.png","help.png","studio.png","compact.png","maximized.png","commands.png","steps.png","direction.png"]:
        shutil.copy2(WORK / name, out / name)
    shutil.copy2(LOCAL / "GodotPlayer/comparison.png", out / "players.png")
    sequence = Path((WORK / "sequence.txt").read_text(encoding="utf-8").strip())
    run("ffmpeg", "-loglevel", "error", "-n", "-framerate", "24",
        "-i", sequence / "%04d.png", "-filter_complex", "color=c=0x141C2A:s=1024x1024:r=24[bg];[bg][0:v]overlay=shortest=1,format=yuv420p",
        "-c:v", "libx264", "-crf", "16", "-movflags", "+faststart", out / "lamp.mp4")
    with (out / "SHA256SUMS.txt").open("w", encoding="utf-8") as sums:
        for file in sorted(out.iterdir()):
            if file.is_file() and file.name!="SHA256SUMS.txt":
                sums.write(f"{digest(file)}  {file.name}\n")
    print(f"PASS verified portable release {out}")


if __name__ == "__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("engine", type=Path)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--log", type=Path)
    args=parser.parse_args()
    build(args.engine.resolve(strict=True), args.directory.resolve(), args.log)
