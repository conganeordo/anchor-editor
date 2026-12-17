"""Install only the Godot playback dependencies into a separate sample project."""
from pathlib import Path
from shutil import copy2

SCRIPTS = (
    "motion_player", "anchor_player", "document", "motion", "rig", "limb_solver",
    "artwork", "mesh_tools", "render_settings", "stage", "effects", "transform_handles",
)


def install(source: Path, dest: Path, data: Path):
    for dirname in ("addons/anchor", "samples"):
        (dest / dirname).mkdir(parents=True, exist_ok=True)
    for name in SCRIPTS:
        copy2(source / "addons/anchor" / f"{name}.gd", dest / "addons/anchor")
    for name in ("lamp.anchor.json", "lamp.motion.json"):
        copy2(data / name, dest / "samples")
    for name in ("LICENSE", "docs/RUNTIME.md"):
        copy2(source / name, dest)
    for name in ("view.gd", "view.tscn", "project.godot"):
        copy2(source / "examples/player" / name, dest)


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    install(root, root / ".local" / "GodotPlayer", root / ".local" / "workflow")
