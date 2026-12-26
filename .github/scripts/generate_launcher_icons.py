from pathlib import Path
from urllib.request import urlopen
from io import BytesIO
from PIL import Image

LOGO_URL = "https://bwbzcohfordgshszwggg.supabase.co/storage/v1/object/public/Workly%20Mart/file_0000000008249211870b5aefb0df0e69.png"
source = Image.open(BytesIO(urlopen(LOGO_URL, timeout=30).read())).convert("RGBA")
for folder, size in [
    ("mipmap-mdpi", 48),
    ("mipmap-hdpi", 72),
    ("mipmap-xhdpi", 96),
    ("mipmap-xxhdpi", 144),
    ("mipmap-xxxhdpi", 192),
]:
    # Keep the supplied logo artwork untouched: no extra green tile or inset frame.
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mark = source.copy()
    mark.thumbnail((int(size * 0.98), int(size * 0.98)), Image.Resampling.LANCZOS)
    canvas.alpha_composite(mark, ((size - mark.width) // 2, (size - mark.height) // 2))
    destination = Path("android/app/src/main/res") / folder / "ic_launcher.png"
    destination.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(destination)
print("WORKLY MART launcher icons generated.")
