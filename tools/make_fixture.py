from pathlib import Path
from PIL import Image
from psd_tools import PSDImage
from psd_layers import read

doc = PSDImage.new("RGB", (320, 240))
doc.create_pixel_layer(Image.new("RGBA", (90, 60), (10, 20, 30, 255)), "Body", top=44, left=33)
shoe = doc.create_pixel_layer(Image.new("RGBA", (40, 30), (240, 130, 45, 160)), "Shoe", top=140, left=85, opacity=128)
shoe.name="鞋子"
group=doc.create_group([shoe], name="Clothes")
group.name="服饰"
path = Path(__file__).parent / "layers.psd"
doc.save(path)
data = read(path)
assert len(data["layers"]) == 2
assert data["layers"][1]["group"] == "服饰"
