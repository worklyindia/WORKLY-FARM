from pathlib import Path
from urllib.request import urlopen
from io import BytesIO
from PIL import Image

LOGO_URL = "https://bwbzcohfordgshszwggg.supabase.co/storage/v1/object/public/WORKLY%20FARM%20Logo/file_0000000065748207beed521e8824c386.png"
source = Image.open(BytesIO(urlopen(LOGO_URL, timeout=30).read())).convert("RGBA")
for folder, size in [
    ("mipmap-mdpi", 48),
    ("mipmap-hdpi", 72),
    ("mipmap-xhdpi", 96),
    ("mipmap-xxhdpi", 144),
    ("mipmap-xxxhdpi", 192),
]:
    canvas = Image.new("RGBA", (size, size), (23, 107, 58, 255))
    mark = source.copy()
    mark.thumbnail((int(size * 0.82), int(size * 0.82)), Image.Resampling.LANCZOS)
    canvas.alpha_composite(mark, ((size - mark.width) // 2, (size - mark.height) // 2))
    destination = Path("android/app/src/main/res") / folder / "ic_launcher.png"
    destination.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(destination)
print("WORKLY FARM launcher icons generated.")
