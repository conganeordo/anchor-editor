"""Build an auditable Windows preview from a clean verified Git checkout."""
from __future__ import annotations

import argparse
import hashlib
import json
import io
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile
import player_bundle

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / ".local"
WORK = LOCAL / "workflow"
MANIFEST = "packages/rust/Cargo.toml"
COMPONENTS = ("addons/anchor", "packages/rust", "packages/spec")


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
    metadata = json.loads(output("cargo", "metadata", "--manifest-path", MANIFEST, "--locked", "--offline", "--format-version", "1"))
    with (dir_ / "crates.txt").open("w", encoding="utf-8") as out:
        for package in metadata["packages"]:
            name = package["name"]
            if name == "anchor-runtime":
                continue
            out.write(f"\n{name} {package['version']} ({package['license']})\n")
            src = Path(package["manifest_path"]).parent
            files = sorted(src.glob("LICENSE*"))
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


def build(engine, out, report):
    if output("git", "status", "--porcelain"):
        raise RuntimeError("commit local edits before packaging")
    rev = output("git", "rev-parse", "HEAD")
    if output("git", "rev-parse", "main") != rev:
        raise RuntimeError("checkout main to include this revision in the Git bundle")
    out.mkdir(parents=True, exist_ok=False)
    src = out / "Anchor-source.zip"
    run("git", "archive", "--format=zip", "--prefix=Anchor/", "-o", src, rev)
    app = out / "Anchor"
    with zipfile.ZipFile(src) as z:
        z.extractall(out)
    # Git archive omits gitlink contents. Export each exact pinned revision,
    # never a working directory (which may contain caches or credentials).
    for component in COMPONENTS:
        pin = output("git", "rev-parse", f"{rev}:{component}")
        if output("git", "-C", component, "rev-parse", "HEAD") != pin:
            raise RuntimeError(f"initialize pinned submodule {component}")
        data = subprocess.check_output(
            ["git", "-C", component, "archive", "--format=zip", pin], cwd=ROOT)
        with zipfile.ZipFile(io.BytesIO(data)) as part:
            part.extractall(app / component)
        name = "godot" if component == "addons/anchor" else Path(component).name
        bundle = out / f"Anchor-{name}.bundle"
        run("git", "-C", component, "bundle", "create", bundle, "HEAD")
        run("git", "-C", component, "bundle", "verify", bundle)
    archive(app, src.with_suffix(".full.zip"))
    src.with_suffix(".full.zip").replace(src)
    (app / "runtime").mkdir()
    shutil.copy2(engine, app / "runtime/Godot.exe")
    (app / "runtime/.gdignore").touch()
    licenses(app / "notices", engine)
    run("cargo", "build", "--manifest-path", MANIFEST, "--release", "--locked", "--offline")
    cargo = json.loads(output("cargo", "metadata", "--manifest-path", MANIFEST, "--no-deps", "--format-version", "1"))
    rust = Path(cargo["target_directory"]) / "release/anchor-runtime.exe"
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
    (app / "BUILD.txt").write_text(
        f"Anchor preview\nCommit {rev}\nGodot {output(engine, '--version')}\n{output('rustc','--version')}\n",
        encoding="utf-8")
    player = out / "GodotPlayer"
    player_bundle.install(app, player, samples)
    archive(player, out / "Anchor-Godot.zip")
    dist = out / "Anchor-Windows-x64.zip"
    archive(app, dist)
    smoke(dist)
    run("git", "bundle", "create", out / "Anchor.bundle", "main", "--tags")
    run("git", "bundle", "verify", out / "Anchor.bundle")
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
    print(f"PASS verified portable preview {out}")


if __name__ == "__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("engine", type=Path)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--log", type=Path)
    args=parser.parse_args()
    build(args.engine.resolve(strict=True), args.directory.resolve(), args.log)
