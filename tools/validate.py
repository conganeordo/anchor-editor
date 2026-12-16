import json
import base64
from pathlib import Path
from jsonschema import Draft202012Validator

root = Path(__file__).resolve().parents[1]
for kind, file in [("project", "demo.anchor.json"), ("motion", "demo.motion.json")]:
    schema = json.loads((root/"spec"/f"{kind}.schema.json").read_text(encoding="utf-8"))
    Draft202012Validator.check_schema(schema)
    data = json.loads((root/".local"/file).read_text(encoding="utf-8"))
    Draft202012Validator(schema).validate(data)
    if kind == "motion":
        for frame in data["frames"]:
            assert len(frame) == len(data["layers"])
            for layer, state in zip(data["layers"], frame):
                assert len(base64.b64decode(state["xy"], validate=True)) == 8*len(layer["uv"])
                assert state["variant"] < len(layer["images"])
                assert max(layer["triangles"]) < len(layer["uv"])
    else:
        for layer in data["layers"]:
            assert len(layer["local"]) == len(layer["ids"])
            assert all(0 <= i < len(data["points"]) for i in layer["ids"])
    print("PASS", file)
