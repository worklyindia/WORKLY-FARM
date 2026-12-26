from pathlib import Path
from urllib.request import urlopen
from io import BytesIO
from PIL import Image, ImageDraw

LOGO_URL = "https://bwbzcohfordgshszwggg.supabase.co/storage/v1/object/public/Workly%20Mart/file_00000000ec1092118e98f969c668e53f.png"
source = Image.open(BytesIO(urlopen(LOGO_URL, timeout=30).read())).convert("RGBA")

# Remove only a near-white background connected to the image edges. This keeps
# white details inside the shopping-bag artwork intact.
rgb = source.convert("RGB")
for point in [(0, 0), (rgb.width - 1, 0), (0, rgb.height - 1), (rgb.width - 1, rgb.height - 1)]:
    px = rgb.getpixel(point)
    if min(px) >= 232 and max(px) - min(px) <= 22:
        ImageDraw.floodfill(rgb, point, (255, 0, 255), thresh=28)
pixels = rgb.load()
rgba = source.load()
for y in range(source.height):
    for x in range(source.width):
        if pixels[x, y] == (255, 0, 255):
            r, g, b, _ = rgba[x, y]
            rgba[x, y] = (r, g, b, 0)

# Trim transparent/removed margins so the actual logo artwork fills the icon.
alpha = source.getchannel("A")
bbox = alpha.getbbox()
if bbox:
    source = source.crop(bbox)

for folder, size in [
    ("mipmap-mdpi", 48),
    ("mipmap-hdpi", 72),
    ("mipmap-xhdpi", 96),
    ("mipmap-xxhdpi", 144),
    ("mipmap-xxxhdpi", 192),
]:
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mark = source.copy()
    mark.thumbnail((int(size * 0.96), int(size * 0.96)), Image.Resampling.LANCZOS)
    canvas.alpha_composite(mark, ((size - mark.width) // 2, (size - mark.height) // 2))
    destination = Path("android/app/src/main/res") / folder
    destination.mkdir(parents=True, exist_ok=True)
    canvas.save(destination / "ic_launcher.png")
    canvas.save(destination / "ic_launcher_foreground.png")
print("WORKLY MART launcher icons generated with trimmed transparent margins.")
