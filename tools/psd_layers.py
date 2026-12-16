"""Extract raster layers in PSD painter order without changing the source file."""
import base64
import io
import json
import sys
from psd_tools import PSDImage


def read(path):
    document = PSDImage.open(path)
    result = {"size": list(document.size), "layers": [], "warnings": []}

    def walk(container, parents=(), visible=True, opacity=1.0):
        for layer in container:
            alpha = opacity * layer.opacity / 255.0
            shown = visible and layer.visible
            if layer.is_group():
                walk(layer, (*parents, layer.name), shown, alpha)
                continue
            if layer.width <= 0 or layer.height <= 0 or not layer.has_pixels():
                result["warnings"].append("No raster data: " + layer.name)
                continue
            if layer.blend_mode.value != b"norm" or layer.clipping or layer.has_mask():
                result["warnings"].append("Raw pixels only: " + layer.name)
            raster = layer.topil()
            if raster is None:
                result["warnings"].append("Unsupported: " + layer.name)
                continue
            buf = io.BytesIO()
            raster.convert("RGBA").save(buf, format="PNG")
            result["layers"].append(dict(
                title=layer.name, group=" / ".join(parents),
                x=layer.left, y=layer.top, visible=shown, opacity=alpha,
                png=base64.b64encode(buf.getvalue()).decode("ascii")))
    walk(document)
    if not result["layers"]:
        raise ValueError("PSD has no raster layers")
    return result


if __name__ == "__main__":
    print(json.dumps(read(sys.argv[1]), ensure_ascii=True))
