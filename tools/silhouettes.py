"""Inspect connected silhouettes after clipping, sorting and alpha compositing."""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image


def areas(mask):
    """Eight-connected components from adjacent scanline runs."""
    parent, pixels, previous = [], [], []

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    edges = np.diff(mask.astype(np.int8), axis=1, prepend=0, append=0)
    for row in edges:
        current = []
        start = 0
        for left, right in np.flatnonzero(row).reshape(-1, 2):
            idx = len(parent)
            parent.append(idx)
            pixels.append(int(right - left))
            current.append((left, right, idx))
            while start < len(previous) and previous[start][1] < left:
                start += 1
            for x, _, old in previous[start:]:
                if x > right:
                    break
                old = root(old)
                if old != idx:
                    parent[old] = idx
                    pixels[idx] += pixels[old]
        previous = current
    return sorted((n for i, n in enumerate(pixels) if parent[i] == i), reverse=True)


def alpha(path):
    with Image.open(path) as image:
        return np.asarray(image.convert("RGBA"))[:, :, 3]


def inspect(folder, reference=None, threshold=128):
    for file in sorted(folder.rglob("*.png")):
        relative = file.relative_to(folder)
        src = alpha(file)
        row = {"frame": relative.as_posix(), "areas": areas(src >= threshold)}
        if reference:
            cmp = alpha(reference / relative)
            if cmp.shape != src.shape:
                raise ValueError(f"frame size mismatch: {relative}")
            row["mask_difference_px"] = int(np.count_nonzero((src >= threshold) != (cmp >= threshold)))
            row["alpha_max"] = int(np.abs(src.astype(int) - cmp).max())
        yield row


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("frames", type=Path)
    parser.add_argument("--compare", type=Path)
    parser.add_argument("--alpha", type=int, default=128)
    args = parser.parse_args()
    if not 1 <= args.alpha <= 255:
        parser.error("alpha must be in 1..255")
    report = list(inspect(args.frames, args.compare, args.alpha))
    if not report:
        parser.error("no PNG frames")
    print(json.dumps(report, indent=2))
