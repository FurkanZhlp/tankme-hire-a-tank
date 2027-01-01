"""Paints the pictures of the README: python tools/gallery.py. GPL-3.0-only (see LICENSE).

Lets the test simulation (tests/flow.py) paint six pages on a dark background and joins them, three at a
time under a heading, into docs/images/find.png and tank.png. Run it after a change to a page that is
shown there.
Needs lupa and Pillow: python -m pip install -r tests/requirements.txt
"""
import os
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TESTS = os.path.join(ROOT, "tests")
FONT = os.path.join(ROOT, "Media", "fonts", "Inter-Bold.ttf")
IMAGES = os.path.join(ROOT, "docs", "images")

GALLERY = {  # name of the picture: heading, the pages
    "find": ("Need a tank? Ask one.", ["04_list", "05_asking", "07_yes"]),
    "tank": ("You are the tank? Flip the switch.", ["03_tank_off", "06_tank_wanted", "12_tank_groups"]),
}

BACKGROUND = (17, 20, 25)
CRIMSON = (201, 63, 42)
TEXT = (244, 241, 235)

PAGE_WIDTH = 480
GAP = 20
SIDE = 60
TOP = 110
BOTTOM = 34


def paint_pages(folder):
    """Has the simulation paint the pages we need into the folder."""
    env = dict(os.environ, TM_BG=",".join(map(str, BACKGROUND)), PYTHONIOENCODING="utf-8")
    wanted = [page for _, pages in GALLERY.values() for page in pages]
    done = subprocess.run([sys.executable, os.path.join(TESTS, "flow.py"), "--pictures", folder, *wanted], env=env,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    missing = [page for page in wanted if not os.path.isfile(os.path.join(folder, page + ".png"))]
    if done.returncode or missing:
        print(done.stdout.decode("utf-8", "replace"))
        sys.exit("flow.py failed." if done.returncode else "Not painted: " + ", ".join(missing))


def load_page(path):
    with Image.open(path) as image:
        page = image.convert("RGB")
    height = round(page.height * PAGE_WIDTH / page.width)
    return page.resize((PAGE_WIDTH, height), Image.LANCZOS)


def join(heading, pages):
    """The pages side by side, with a heading above them."""
    width = 2 * SIDE + len(pages) * PAGE_WIDTH + (len(pages) - 1) * GAP
    height = TOP + max(page.height for page in pages) + BOTTOM
    image = Image.new("RGB", (width, height), BACKGROUND)
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, width, 6), fill=CRIMSON)
    draw.text((width / 2, 62), heading, font=ImageFont.truetype(FONT, 46), fill=TEXT, anchor="mm")
    for i, page in enumerate(pages):
        image.paste(page, (SIDE + i * (PAGE_WIDTH + GAP), TOP))
    return image


def main():
    os.makedirs(IMAGES, exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        paint_pages(folder)
        for name, (heading, pages) in GALLERY.items():
            image = join(heading, [load_page(os.path.join(folder, page + ".png")) for page in pages])
            path = os.path.join(IMAGES, name + ".png")
            image.save(path, optimize=True)
            print(f"{path}: {image.width} x {image.height}, {os.path.getsize(path) / 1024:.0f} KB")


if __name__ == "__main__":
    main()
