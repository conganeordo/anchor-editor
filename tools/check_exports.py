"""Check decoded media streams, including MP4 audio duration and PNG coverage."""
import json
import subprocess
from pathlib import Path
from PIL import Image, ImageSequence

directory = Path(__file__).resolve().parents[1] / ".local/workflow"
paths = (directory / "encodes.txt").read_text(encoding="utf8").splitlines()
assert len(paths) == 3
for file in paths:
    path = Path(file)
    if path.suffix == ".mp4":
        result = subprocess.run(["ffprobe", "-v", "error", "-show_streams", "-of", "json", path],
                                capture_output=True, check=True)
        streams = json.loads(result.stdout)["streams"]
        video, = [s for s in streams if s["codec_type"] == "video"]
        audio, = [s for s in streams if s["codec_type"] == "audio"]
        assert (video["width"], video["height"]) == (384, 240)
        assert int(video["nb_frames"]) == 12
        assert abs(float(video["duration"]) - 0.5) < 0.01
        assert abs(float(audio["duration"]) - 0.5) < 0.03, audio["duration"]
        print("PASS MP4 12 frames, video", video["duration"], "audio", audio["duration"])
    else:
        with Image.open(path) as image:
            assert image.size == (384, 240)
            assert image.n_frames == 12
            for frame in ImageSequence.Iterator(image):
                assert frame.convert("RGBA").getpixel((0, 0))[3] == 0
        print("PASS", path.name, "12 frames with transparency")

sequence = Path((directory / "sequence.txt").read_text(encoding="utf8"))
images = sorted(sequence.glob("*.png"))
assert len(images) == 48
for path in images:
    with Image.open(path) as img:
        assert img.size == (1024, 1024)
        alpha = img.getchannel("A")
        box = alpha.getbbox()
        assert box and box[0] > 0 and box[1] > 0 and box[2] < img.width and box[3] < img.height
print("PASS full sequence, all 48 PNGs nonempty and inside camera")
