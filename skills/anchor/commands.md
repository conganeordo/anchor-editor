# Schema 1

Run `anchor-runtime ACTION FILE --stdin` with one JSON object on stdin. Alternatively pass `--json` with one JSON argument. A missing payload means `{}`. Read stdout as JSON, check schema 1 and ok. Exit 2 indicates an error. Logs use stderr. Operation indices start at zero.

| Action | Payload and flags |
|---|---|
| inspect | Optional clip, frame and fields array (pins, layers, order, clips). Frames 0 through length inclusive. Coordinates in pixels with positive Y down. |
| validate | Returns errors, notes and loop_differences by object. Invalid projects may fail decoding before detailed checks. |
| apply | version and ops from the wave example. Use --dry-run then --out NEW_FILE on a filesystem supporting hard links. |
| preview | clip, frames, optional pins and square size (32–1024). Up to 32 frames, four columns. Use --out NEW_PNG. Requires graphics. |
| export | --out NEW_DIR. Optional titles array, motion (default true), png, sheet, limit, pad, loop, markers, previous (absolute prior output folder). Run --dry-run first. Images require graphics. Check manifest.json for completion. |
| session | Replace FILE with the session directory. Set action to inspect, validate, seek, play, screenshot, apply or undo. Screenshots return base64 PNG. Seek and play accept clip and frame. Apply requires identical --dry-run first. Undo needs version. |

Launch the editor with `godot --path EDITOR -- --open ABSOLUTE_FILE --ipc NEW_ABSOLUTE_DIRECTORY` in a private user directory. Add --ipc-write only to allow document changes. Anyone with access to that directory can control the session. No network listener. One directory per process. On timeout inspect before retrying.
