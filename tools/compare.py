from pathlib import Path
import numpy as np
from PIL import Image

root = Path(__file__).resolve().parents[1] / ".local"
def load(name):
    pixels = np.array(Image.open(root / name).convert("RGBA"), dtype=float)
    pixels[..., :3] *= pixels[..., 3:] / 255
    return pixels

a, b = load("godot.png"), load("rust.png")
assert a.shape == b.shape == (1024, 1024, 4)
assert a[..., 3].mean() > 10 and b[..., 3].mean() > 10
mae = abs(a-b).mean()
print(f"premultiplied RGBA MAE {mae:.4f} / 255")
assert mae < 2
