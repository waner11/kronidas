# Draws the logo of Kronidas and writes assets/kronidas.svg, .ico and .res. The stem of the K is the cursor
# of a terminal, and its arms are the thunderbolt of Zeus. Run it after changing the drawing.
# usage: python tools/icon.py (needs Pillow, and llvm-rc from LLVM)
import io, pathlib, shutil, struct, subprocess, tempfile
from PIL import Image, ImageDraw

ASSETS = pathlib.Path(__file__).resolve().parent.parent / "assets"
SIZES = [16, 20, 24, 32, 40, 48, 64, 128, 256]
# Everything is on a grid of 256 by 256.
RADIUS = 56
TOP, BOTTOM = (0x2B, 0xA3, 0x90), (0x0E, 0x6F, 0x62)
STEM = (48, 48, 80, 208)
BOLT = [(160, 40), (218, 40), (166, 104), (216, 104), (108, 218), (138, 144), (94, 144)]


def color(c):
    return "#%02x%02x%02x" % c


def svg():
    x0, y0, x1, y1 = STEM
    points = " ".join(f"{x},{y}" for x, y in BOLT)
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256">
  <title>Kronidas</title>
  <linearGradient id="tile" x2="0" y2="1">
    <stop stop-color="{color(TOP)}"/>
    <stop offset="1" stop-color="{color(BOTTOM)}"/>
  </linearGradient>
  <rect width="256" height="256" rx="{RADIUS}" fill="url(#tile)"/>
  <path fill="#fff" d="M{x0} {y0}H{x1}V{y1}H{x0}z"/>
  <polygon fill="#fff" points="{points}"/>
</svg>
"""


def picture(size):
    fine = 8
    side = size * fine
    scale = side / 256
    mask = Image.new("L", (side, side))
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, side - 1, side - 1], RADIUS * scale, fill=255)
    shade = Image.new("RGB", (1, side))
    for y in range(side):
        shade.putpixel((0, y), tuple(round(a + (b - a) * y / (side - 1)) for a, b in zip(TOP, BOTTOM)))
    image = shade.resize((side, side))
    draw = ImageDraw.Draw(image)
    # The stem keeps to whole pixels, or it is a blur in the small sizes.
    x0, y0, x1, y1 = (round(v * size / 256) * fine for v in STEM)
    draw.rectangle([x0, y0, x1 - 1, y1 - 1], fill="white")
    draw.polygon([(x * scale, y * scale) for x, y in BOLT], fill="white")
    image.putalpha(mask)
    return image.resize((size, size), Image.Resampling.BOX)


def ico():
    pictures = []
    for size in SIZES:
        png = io.BytesIO()
        picture(size).save(png, "PNG", optimize=True)
        pictures.append((size, png.getvalue()))
    at = 6 + 16 * len(pictures)
    head = struct.pack("<HHH", 0, 1, len(pictures))
    for size, data in pictures:
        head += struct.pack("<BBBBHHII", size % 256, size % 256, 0, 0, 1, 32, len(data), at)
        at += len(data)
    return head + b"".join(data for _, data in pictures)


rc = shutil.which("llvm-rc") or r"C:\Program Files\LLVM\bin\llvm-rc.exe"
ASSETS.mkdir(exist_ok=True)
(ASSETS / "kronidas.svg").write_text(svg(), encoding="utf-8", newline="\n")
(ASSETS / "kronidas.ico").write_bytes(ico())
with tempfile.TemporaryDirectory() as folder:
    script = pathlib.Path(folder) / "kronidas.rc"
    # Windows shows the first icon of a program as the icon of its file.
    script.write_text('1 ICON "kronidas.ico"\n', encoding="utf-8")
    subprocess.run([rc, "-I", str(ASSETS), "-FO", str(ASSETS / "kronidas.res"), str(script)], check=True)
