"""Paints the pictures of the README: python tools/gallery.py. GPL-3.0-only (see LICENSE).

Lets the test simulation (tests/flow.py and tests/offers.py) paint twelve pages on a dark background and
joins them, three at a time under a heading, into docs/images/book.png, tank.png, offers.png and party.png. Run it after a change to a
page that is shown there.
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

GALLERY = {  # name of the picture: heading, the test that paints the pages, the pages
    "book": ("Book a tank in a few clicks", "flow.py", ["07_home", "59_list_chat", "50_confirm_profile"]),
    "tank": ("Or be the tank", "flow.py", ["33_tank_queue", "51_how_you_tank", "58_tank_chat"]),
    "offers": ("Your prices, and gear you can check", "offers.py", ["71_prices_each", "78_prices_auto", "75_gear"]),
    "party": ("Run the group", "flow.py", ["53_party", "54_party_notes", "15_accepted"]),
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
    """Has the simulation paint the pages we need into the folder, with both tests at the same time."""
    env = dict(os.environ, TM_BG=",".join(map(str, BACKGROUND)), PYTHONIOENCODING="utf-8")
    running = []
    for test in sorted({test for _, test, _ in GALLERY.values()}):
        pages = [name for _, by, names in GALLERY.values() if by == test for name in names]
        command = [sys.executable, os.path.join(TESTS, test), "--pictures", folder, *pages]
        running.append((test, pages, subprocess.Popen(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)))
    for test, pages, process in running:
        output = process.communicate()[0]
        missing = [name for name in pages if not os.path.isfile(os.path.join(folder, name + ".png"))]
        if process.returncode or missing:
            print(output.decode("utf-8", "replace"))
            sys.exit(f"{test} failed." if process.returncode else "Not painted: " + ", ".join(missing))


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
        for name, (heading, _, pages) in GALLERY.items():
            image = join(heading, [load_page(os.path.join(folder, page + ".png")) for page in pages])
            path = os.path.join(IMAGES, name + ".png")
            image.save(path, optimize=True)
            print(f"{path}: {image.width} x {image.height}, {os.path.getsize(path) / 1024:.0f} KB")


if __name__ == "__main__":
    main()
