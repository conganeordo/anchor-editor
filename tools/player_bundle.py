"""Install only the Godot playback dependencies into a separate sample project."""
from pathlib import Path
from shutil import copy2


def install(source: Path, dest: Path, data: Path):
    for dirname in ("addons/anchor", "samples"):
        (dest / dirname).mkdir(parents=True, exist_ok=True)
    runtime = source / "addons/anchor"
    copy2(runtime / "LICENSE", dest / "addons/anchor/LICENSE")
    libraries = [runtime / "bin" / name for name in (
        "anchor_godot.dll", "libanchor_godot.so", "libanchor_godot.dylib")
        if (runtime / "bin" / name).is_file()]
    if not libraries:
        raise FileNotFoundError("Build AnchorCore before installing the player")
    for script in [*runtime.rglob("*.gd"), runtime / "anchor.gdextension", *libraries]:
        target = dest / "addons/anchor" / script.relative_to(runtime)
        target.parent.mkdir(parents=True, exist_ok=True)
        copy2(script, target)
    for name in ("lamp.anchor.json", "lamp.motion.json"):
        copy2(data / name, dest / "samples")
    for name in ("spider","chest","flag"):
        copy2(source / "examples/gallery" / f"{name}.anchor.json", dest / "samples")
    for name in ("LICENSE", "docs/RUNTIME.md"):
        copy2(source / name, dest)
    for name in ("view.gd", "view.tscn", "gallery.gd", "gallery.tscn", "project.godot"):
        copy2(source / "examples/player" / name, dest)


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    install(root, root / ".local" / "GodotPlayer", root / ".local" / "workflow")
