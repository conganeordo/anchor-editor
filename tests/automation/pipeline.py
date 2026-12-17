"""Run in an environment with anchor-animation installed and ANCHOR_CLI configured."""
from pathlib import Path
import json
import os
import subprocess
import tempfile
import time
import unittest

from anchor import AnchorError, Project, connect, invoke

EDITOR = Path(__file__).resolve().parents[2]
CAT = EDITOR.parent / "anchor-orbit/art/Orbit.anchor.json"
BOX = EDITOR / "examples/gallery/chest.anchor.json"


class Automation(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.out = Path(tmp.name)

    def test_wave(self):
        p = Project(CAT)
        source = json.loads(CAT.read_bytes())
        wrist = p.pin("右腕")
        x, y = wrist["position"]
        p.derive("wave", "idle", length=24)
        for t, dy in [(0, 0), (12, -90), (24, 0)]:
            p.keyframe("wave", wrist["id"], t, x + dy * 0.4, y + dy)
        order = p.info["order"].copy()
        order.remove(p.layer("右臂 · 柔性")["id"])
        order.append(p.layer("右臂 · 柔性")["id"])
        p.order("wave", 0, order)
        dest = self.out / "wave.json"
        p.apply(out=dest, dry_run=True)
        self.assertFalse(dest.exists())
        saved = p.save_as(dest)
        self.assertEqual(saved.info["order"], order)
        # Godot reads coordinates into Vector2 (float32). Compare every
        # field, tolerating only sub-micropixel JSON float round trips.
        def canonical(path):
            return json.loads(path.read_bytes(), parse_float=lambda v: round(float(v), 6))
        self.assertEqual(canonical(CAT)["clips"], canonical(dest)["clips"][:-1])
        self.assertGreater(abs(saved.call("inspect", frame=12)["pins"][13]["position"][1]-y), 20)
        self.assertFalse(any(d["clip"] == "wave" for d in saved.validate()["loop_differences"]))
        png = self.out / "wave.png"
        saved.preview(png, "wave", [0, 12, 24], pins=[13])
        self.assertEqual(png.read_bytes()[:4], b"\x89PNG")
        if os.getenv("ANCHOR_PROOF"):
            (Path(os.environ["ANCHOR_PROOF"]) / "wave.png").write_bytes(png.read_bytes())
        self.assertEqual(source, json.loads(CAT.read_bytes()))

    def test_atomic(self):
        p = Project(BOX)
        p.derive("other", "open")
        p.keyframe("other", 99, 0, 1, 2)
        new = self.out / "new.json"
        with self.assertRaises(AnchorError) as ctx:
            p.apply(out=new)
        self.assertEqual(ctx.exception.index, 1)
        self.assertFalse(new.exists())
        p.ops.pop()
        new.write_bytes(b"original")
        with self.assertRaises(AnchorError):
            p.apply(out=new)
        self.assertEqual(new.read_bytes(), b"original")
        p.info["version"] = "stale"
        with self.assertRaisesRegex(AnchorError, "stale"):
            p.apply(dry_run=True)

    def test_incremental(self):
        raw = json.loads(BOX.read_bytes())
        src = self.out / "box.json"
        for clip in raw["clips"]:
            clip["render"] = dict(width=96, height=96, view_height=512, x=0, y=0, start=0, until=3, audio=False)
        src.write_text(json.dumps(raw))
        p = Project(src)
        p.validate()
        p.preview(self.out / "box.png", "open", [0, 9, 18])
        opts = dict(sheet=True, png=True, limit=256)
        first = self.out / "first"
        plan = p.call("export", out=first, dry_run=True, **opts)
        self.assertFalse(first.exists())
        result = p.call("export", out=first, **opts)
        self.assertEqual(plan["clips"]["open"]["files"], result["clips"]["open"]["files"])
        for kind in ["clip", "texture", "options"]:
            if kind == "clip":
                raw["clips"][0]["fps"] += 1
            elif kind == "texture":
                raw["layers"][0]["assets"][0] = raw["layers"][1]["assets"][0]
            else:
                opts["pad"] = 3
            src.write_text(json.dumps(raw))
            dest = self.out / kind
            inc = p.call("export", out=dest, previous=str(first), **opts)
            full = p.call("export", out=self.out / (kind+"-all"), **opts)
            self.assertEqual(inc["clips"], full["clips"])
            self.assertEqual(inc["reused"], ["close"] if kind == "clip" else [])
            first = dest

    def test_session(self):
        directory = self.out / "ipc"
        proc = subprocess.Popen([os.environ["GODOT"].replace("_console.exe", ".exe"), "--path", str(EDITOR), "--audio-driver", "Dummy",
                                 "--", "--template", str(CAT), "--ipc", str(directory), "--ipc-write"])
        try:
            for _ in range(150):
                if (directory / "active").exists():
                    break
                time.sleep(.1)
            client = connect(directory)
            client.seek(0, "idle")
            client.derive("unsaved", "idle")
            with self.assertRaisesRegex(AnchorError, "preview"):
                client.apply()
            client.apply(dry_run=True)
            client.apply()
            original = client.info
            self.assertTrue(original["dirty"])
            ops = [dict(op="order", clip="unsaved", frame=0, value=original["order"][::-1])]
            for dry in (True, False):
                invoke("session", directory, action="apply", ops=ops, version=original["version"], dry_run=dry)
            with self.assertRaisesRegex(AnchorError, "stale"):
                invoke("session", directory, action="apply", ops=ops, version=original["version"])
            self.assertTrue(client.screenshot().startswith(b"\x89PNG"))
            client.info = client.call("inspect")
            self.assertEqual(client.info["order"], original["order"][::-1])
            client.undo()
            self.assertEqual(client.info["order"], original["order"])
            self.assertTrue(client.info["dirty"])
            self.assertEqual(client.info["clip"], "unsaved")
        finally:
            proc.terminate()
            proc.wait(timeout=10)
        with self.assertRaises(AnchorError):
            connect(self.out / "missing")


if __name__ == "__main__":
    unittest.main(verbosity=2)
