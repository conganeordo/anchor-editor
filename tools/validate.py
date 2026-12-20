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
        if "cut" in layer: assert max(layer["cut"]) < len(layer["uv"])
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
    points = data["points"]
    dependencies = []
    for pin in points:
        parents = set()
        if "parent" in pin:
            parents.add(pin["parent"])
        if "attachment" in pin:
            frame = pin["attachment"]
            assert parents and frame["direction"] not in parents
            parents.add(frame["direction"])
            assert math.hypot(frame["axis"]["x"], frame["axis"]["y"]) >= 0.0001
            assert frame["min_angle"] <= frame["max_angle"]
        assert all(0 <= i < len(points) for i in parents)
        dependencies.append(parents)
    pending = set(range(len(points)))
    while pending:
        ready = {i for i in pending if not dependencies[i].intersection(pending)}
        assert ready, "cyclic frame"
        pending -= ready
    occupied = set()
    followers = [i for i, layer in enumerate(data["layers"])
                 for seam in layer.get("seams", [])
                 if not seam.get("disabled") and seam.get("mode") == "shared"]
    assert len(followers) == len(set(followers))
    for index, layer in enumerate(data["layers"]):
        if {"fields", "strip", "cut"}.intersection(layer): assert "coords" in layer
        if "cut" in layer: assert max(layer["cut"]) < len(layer["coords"])
        if "strip" in layer:
            assert max(layer["strip"]["pins"]) < len(points)
            assert layer["strip"]["from"] < layer["strip"]["to"]
            if layer["strip"].get("terminal"):
                assert len(layer["ids"]) >= 2 and layer["strip"]["pins"][2] in layer["ids"]
                assert layer["strip"]["from"] < 2
        for field in layer.get("fields", []): assert field["pin"] < len(points)
        for mask in layer.get("material", {}).values():
            assert len(mask) == len(layer["coords"])
        for seam in layer.get("seams", []):
            assert index != seam["other"] and 0 <= seam["other"] < len(data["layers"])
            mode = seam.get("mode", "weld")
            if mode in ("angle", "distance"):
                assert abs(seam.get("end", 0) - seam.get("start", 0)) >= 0.0001
            if not seam.get("disabled"):
                assert seam["other"] not in followers
                assert index not in followers or mode == "shared"
            for side, edge in ((index, seam["edge"]), (seam["other"], seam["paired"])):
                coords = data["layers"][side]["coords"]
                assert coords[edge[0]] != coords[edge[1]]
                if seam.get("disabled"):
                    continue
                if mode == "shared":
                    assert layer["coords"] == coords and layer["tris"] == data["layers"][side]["tris"]
                if mode != "weld" and (side != index or mode not in ("region", "section")):
                    continue
                for vertex in edge:
                    assert (side, vertex) not in occupied
                    occupied.add((side, vertex))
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
        intervals = {}
        for c in clip.get("contacts", []):
            assert c["start"] + c["ease_in"] + c["ease_out"] <= c["end"] <= clip["length"]
            assert len(c["pins"]) == len(c["targets"])
            for i in c["pins"]:
                assert 0 <= i < len(points)
                intervals.setdefault(i, []).append((c["start"], c["end"]))
        for spans in intervals.values():
            spans.sort()
            assert all(a[1] < b[0] for a, b in zip(spans, spans[1:]))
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


files = ["workflow/deformation.anchor.json", "workflow/deformation.motion.json", "workflow/secondary.anchor.json", "workflow/secondary.motion.json", "workflow/hose.anchor.json", "workflow/hose.motion.json", "workflow/case.anchor.json", "workflow/case.motion.json", "demo.anchor.json", "demo.motion.json", "workflow/工作灯.anchor.json", "workflow/lamp.motion.json"]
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
