from pathlib import Path
from urllib.request import urlopen
from io import BytesIO
from PIL import Image, ImageDraw

LOGO_URL = "https://bwbzcohfordgshszwggg.supabase.co/storage/v1/object/public/Workly%20Mart/file_00000000ec1092118e98f969c668e53f.png"
source = Image.open(BytesIO(urlopen(LOGO_URL, timeout=30).read())).convert("RGBA")

# Remove a near-white background only when it touches an outer edge. Internal
# white details in the shopping-bag mark are preserved.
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

# Remove all transparent padding before scaling the real artwork.
bbox = source.getchannel("A").getbbox()
if not bbox:
    raise SystemExit("The Workly Mart logo contains no visible artwork.")
source = source.crop(bbox)

sizes = [
    ("mipmap-mdpi", 48),
    ("mipmap-hdpi", 72),
    ("mipmap-xhdpi", 96),
    ("mipmap-xxhdpi", 144),
    ("mipmap-xxxhdpi", 192),
]

for folder, size in sizes:
    destination = Path("android/app/src/main/res") / folder
    destination.mkdir(parents=True, exist_ok=True)

    # Legacy launcher icons do not apply the adaptive-icon safe-zone scaling.
    legacy = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    legacy_mark = source.copy()
    legacy_mark.thumbnail((int(size * 0.92), int(size * 0.92)), Image.Resampling.LANCZOS)
    legacy.alpha_composite(
        legacy_mark,
        ((size - legacy_mark.width) // 2, (size - legacy_mark.height) // 2),
    )
    legacy.save(destination / "ic_launcher.png")

    # Adaptive foreground uses Android's 66/108 safe zone. Filling that zone
    # maximizes visible logo size without clipping under circular/squircle masks.
    foreground = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    foreground_mark = source.copy()
    foreground_mark.thumbnail((int(size * 0.66), int(size * 0.66)), Image.Resampling.LANCZOS)
    foreground.alpha_composite(
        foreground_mark,
        ((size - foreground_mark.width) // 2, (size - foreground_mark.height) // 2),
    )
    foreground.save(destination / "ic_launcher_foreground.png")

print("Generated separate full-size legacy and Android-safe adaptive Workly Mart launcher icons.")
