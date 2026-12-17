"""Check portable fixtures against the public schemas and cross-array invariants."""
import base64
import json
import math
from pathlib import Path
import struct
from jsonschema import Draft202012Validator

root = Path(__file__).resolve().parents[1]
validators = {}
for kind in ("project", "motion", "sheet"):
    schema = json.loads((root.parent / "anchor-spec/schemas" / f"{kind}.schema.json").read_text(encoding="utf-8"))
    Draft202012Validator.check_schema(schema)
    validators[kind] = Draft202012Validator(schema)


def order(keys, count, length):
    times = [k["t"] for k in keys]
    assert times == sorted(set(times))
    assert all(0 <= t <= length for t in times)
    for key in keys:
        assert sorted(key["value"]) == list(range(count))


def motion(data):
    order(data.get("order", []), len(data["layers"]), len(data["frames"]))
    if "markers" in data:
        assert len(data["markers"]) == len(data["frames"])
    for layer in data["layers"]:
        assert len(layer["triangles"]) % 3 == 0
        assert max(layer["triangles"]) < len(layer["uv"])
        assert all(i < len(layer["images"]) for i in layer["skins"].values())
    for frame in data["frames"]:
        assert len(frame) == len(data["layers"])
        for layer, state in zip(data["layers"], frame):
            raw = base64.b64decode(state["xy"], validate=True)
            assert len(raw) == 8 * len(layer["uv"])
            assert all(math.isfinite(x) for (x,) in struct.iter_unpack("<f", raw))
            assert state["variant"] < len(layer["images"])
    assert all(0 <= k["t"] <= len(data["frames"]) for k in data["events"])


def project(data):
    clips = {c["title"]: c for c in data["clips"]}
    assert len(clips) == len(data["clips"]) and data["current"] in clips
    for layer in data["layers"]:
        assert len(set(layer["ids"])) == len(layer["local"]) == len(layer["ids"])
        assert all(0 <= i < len(data["points"]) for i in layer["ids"])
        if "asset_names" in layer:
            assert len(layer["asset_names"]) == len(layer["assets"])
        assert max([layer["variant"], *layer.get("skins", {}).values()]) < len(layer["assets"])
        if "coords" in layer:
            assert len(layer["coords"]) == len(layer["weights"])
            assert max(layer["tris"]) < len(layer["coords"]) and len(layer["tris"]) % 3 == 0
    for item in data["points"] + data["layers"]:
        for title, lanes in item.get("tracks", {}).items():
            for name, keys in lanes.items():
                times = [k["t"] for k in keys]
                assert times == sorted(set(times))
                assert all(0 <= t <= clips[title]["length"] for t in times)
                if name == "variant":
                    assert all(k["value"] < len(item["assets"]) for k in keys)
    for clip in clips.values():
        order(clip.get("order", []), len(data["layers"]), clip["length"])
        times = [entry["frame"] for entry in clip["frames"]]
        assert len(times) == len(set(times))
        assert all(0 <= t <= clip["length"] for t in times)
        poses = [entry["pose"] for entry in clip["frames"]]
        if "rest" in clip:
            poses.append(clip["rest"])
        for pose in poses:
            assert len(pose["p"]) == len(data["points"])
            assert len(pose["v"]) == len(data["layers"])
            assert all(i < len(layer["assets"]) for i, layer in zip(pose["v"], data["layers"]))


files = ["demo.anchor.json", "demo.motion.json", "workflow/工作灯.anchor.json", "workflow/lamp.motion.json"]
for mode in range(3):
    files.append(f"parity/{mode}.anchor.json")
    files.extend(f"parity/{mode}-{name}.motion.json" for name in ("fold", "network"))

for file in files:
    kind = "motion" if file.endswith(".motion.json") else "project"
    data = json.loads((root / ".local" / file).read_text(encoding="utf-8"))
    errors = list(validators[kind].iter_errors(data))
    for error in errors[:5]:
        print(file, error.json_path, error.message[:200])
    if errors:
        raise ValueError(f"{file} failed schema validation")
    (motion if kind == "motion" else project)(data)
    print("PASS schema and references", file)

sheet = json.loads((root / ".local/delivery.sheet.json").read_text(encoding="utf-8"))
validators["sheet"].validate(sheet)
assert len(sheet["frames"]) == len(sheet["markers"])
assert all(0 <= f["page"] < len(sheet["pages"]) for f in sheet["frames"])
print("PASS sheet schema and references")
