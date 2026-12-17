---
name: anchor
description: Inspect, edit, validate and preview local Anchor 2D animation projects using anchor-runtime.
---

# Anchor animation

1. Locate `anchor-runtime` on PATH or use ANCHOR_CLI. Confirm `--help` lists inspect and apply. Set ANCHOR_EDITOR to the editor checkout with its matching addons/anchor and GODOT to Godot 4.8. Never guess a project path.
2. Read [commands](commands.md). Inspect the requested clip and frame, use returned IDs within that version, and confirm the correct side, layer order and coordinate system. Report ambiguous names. Prefer partial inspection for large projects.
3. Generate one batch in memory. Derive a clip from the evaluated pose and key only requested pins. Sample both ends for a cycle. Inspect overlays with [the wave example](wave.md).
4. Preview the exact batch using --dry-run, review changes, write a new file and validate. If the revision changed, inspect again. Do not overwrite the source or automatically save live edits.
5. Preview the start, contact and end frames and visually check silhouettes, occlusion and planted feet. Compare sampled coordinates with inspect. Loop differences on one-shot clips are advisory. Report remaining problems and paths. For existing sessions use only the requested session directory.
