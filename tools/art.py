"""Draws TankMe's own pictures: python tools/art.py <Wuber's Media folder> [--out DIR] [--preview FILE]

The first argument is the Media folder of an installed Wuber 2.9.31 (GPL-3.0-only), for example
"C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/Wuber/Media". It is only read.

Drawn here from nothing: the shield in all its sizes, the badge and the class signs. Made from Wuber's
pictures: the phone, the screen and the window keep Wuber's outlines and get TankMe's colours, and the
shared icon sheet gets six icons of our own.

The files go to Media/, or to --out. Chance has a fixed seed: the same input gives the same bytes.
Needs Pillow: python -m pip install -r tests/requirements.txt
"""
import argparse
import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEDIA = os.path.join(ROOT, "Media")
FONT = os.path.join(MEDIA, "fonts", "Inter-Bold.ttf")

CLEAR = (0, 0, 0, 0)
WHITE = (255, 255, 255, 255)
WALL = (14, 16, 19, 255)
GOLD = (255, 214, 120, 255)

# Colours from dark to light, for Wuber's outlines.
SCREEN_METAL = [(10, 12, 15), (17, 20, 25), (26, 31, 38), (42, 49, 58)]
PHONE_METAL = [(8, 9, 11), (52, 59, 68), (124, 136, 150), (222, 230, 238)]


# Basic shapes ---------------------------------------------------------------------------------------

def shield(width, height, detail=4):
    """A solid shield as a mask, drawn `detail` times larger and scaled down for smooth edges."""
    w = width * detail
    h = height * detail
    middle = w / 2
    shoulder = h * .12
    steps = 40

    def half_width(t):
        if t < .35:
            return middle
        return middle * math.sqrt(max(0, 1 - ((t - .35) / .65) ** 2))

    points = []
    for i in range(steps + 1):  # the top edge: two shallow dips and a point in the middle
        t = i / steps
        points.append((w * t, shoulder - shoulder * (1 - abs(2 * t - 1)) ** 1.6))
    for i in range(1, steps + 1):  # down the right side
        t = i / steps
        points.append((middle + half_width(t), shoulder + (h - shoulder) * t))
    for i in range(steps, 0, -1):  # and up the left side
        t = i / steps
        points.append((middle - half_width(t), shoulder + (h - shoulder) * t))

    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).polygon(points, fill=255)
    return mask.resize((width, height), Image.LANCZOS)


def centred_shield(size, width):
    """A square mask with a shield of that width in its middle."""
    height = int(width * 1.16)
    mask = Image.new("L", (size, size), 0)
    mask.paste(shield(width, height), ((size - width) // 2, (size - height) // 2))
    return mask


def gradient(width, height, top, bottom):
    column = Image.new("RGBA", (1, height))
    for y in range(height):
        t = y / max(1, height - 1)
        colour = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
        column.putpixel((0, y), colour + (255,))
    return column.resize((width, height))


def masked(image, mask):
    """A copy of the image that is only visible where the mask is."""
    image = image.copy()
    image.putalpha(ImageChops.multiply(image.getchannel("A"), mask))
    return image


def white(mask):
    """A white picture in the shape of the mask. The addon tints it."""
    image = Image.new("RGBA", mask.size, (255, 255, 255, 0))
    image.putalpha(mask)
    return image


def glow(width, height, x, y, radius, colour, strength):
    """A soft round light, drawn at a quarter of the size because it is blurred anyway."""
    mask = Image.new("L", (width // 4, height // 4), 0)
    box = ((x - radius) / 4, (y - radius) / 4, (x + radius) / 4, (y + radius) / 4)
    ImageDraw.Draw(mask).ellipse(box, fill=strength)
    mask = mask.filter(ImageFilter.GaussianBlur(radius / 9)).resize((width, height), Image.BICUBIC)
    image = Image.new("RGBA", (width, height), colour + (255,))
    image.putalpha(mask)
    return image


def cut_out(image, radius=None):
    """Cuts the image to a rounded square, or to a circle when no radius is given."""
    mask = Image.new("L", (image.width * 2, image.height * 2), 0)
    draw = ImageDraw.Draw(mask)
    if radius is None:
        draw.ellipse((2, 2, mask.width - 3, mask.height - 3), fill=255)
    else:
        draw.rounded_rectangle((0, 0, mask.width - 1, mask.height - 1), radius=radius * 2, fill=255)
    image.putalpha(mask.resize(image.size, Image.LANCZOS))
    return image


def dot(draw, x, y, radius, colour):
    draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=colour)


def word(size, text, colour):
    font = ImageFont.truetype(FONT, size)
    box = font.getbbox(text)
    image = Image.new("RGBA", (box[2] + 4, box[3] + 4), CLEAR)
    ImageDraw.Draw(image).text((2, 2), text, font=font, fill=colour)
    return image


# The shield with the T ------------------------------------------------------------------------------

def crest(size):
    """TankMe's mark: a crimson shield with a steel rim, four rivets and a golden T."""
    n = size * 2
    width = int(n * .80)
    height = int(n * .94)
    left = (n - width) // 2
    top = int(n * .03)
    image = Image.new("RGBA", (n, n), CLEAR)

    def plate(inset, light, dark):
        w = width - 2 * inset
        h = height - 2 * inset
        mask = shield(w, h, 2)
        return masked(gradient(w, h, light, dark), mask), mask

    rim, _ = plate(0, (226, 233, 240), (84, 95, 108))
    image.alpha_composite(rim, (left, top))

    inset = int(n * .055)
    groove, _ = plate(inset, (30, 34, 40), (18, 20, 24))
    image.alpha_composite(groove, (left + inset, top + inset))

    inset = int(n * .072)
    face, mask = plate(inset, (226, 78, 50), (104, 20, 18))
    left_half = Image.new("L", face.size, 0)
    ImageDraw.Draw(left_half).rectangle((0, 0, face.width // 2, face.height), fill=34)
    light = Image.new("RGBA", face.size, WHITE)
    light.putalpha(ImageChops.multiply(left_half, mask))
    face.alpha_composite(light)
    image.alpha_composite(face, (left + inset, top + inset))

    draw = ImageDraw.Draw(image)
    draw_t(draw, n, down=n * .045 * .45, colour=(70, 14, 10, 255))  # its shadow
    draw_t(draw, n, down=0, colour=GOLD)
    for x, y in ((.5, .075), (.135, .2), (.865, .2), (.5, .925)):  # rivets
        radius = n * .017
        dot(draw, x * n, y * n, radius, (60, 68, 78, 255))
        dot(draw, x * n, y * n, radius * .55, (238, 243, 248, 255))
    return image.resize((size, size), Image.LANCZOS)


def draw_t(draw, n, down, colour):
    middle = n / 2
    top = n * .30
    stem = n * .045
    draw.rounded_rectangle(
        (middle - n * .21, top + down, middle + n * .21, top + n * .13 + down), radius=n * .025, fill=colour)
    draw.rounded_rectangle(
        (middle - stem, top + n * .10 + down, middle + stem, top + n * .44 + down), radius=n * .02, fill=colour)


# The castle at night --------------------------------------------------------------------------------

def scene(width, height, size, x, y, title=True):
    """The shield, `size` pixels large with its middle at x, y, in front of a castle wall."""
    image = gradient(width, height, (20, 24, 30), (58, 24, 18))
    image.alpha_composite(glow(width, height, x, y + size * .1, size * .66, (240, 92, 44), 150))
    draw = ImageDraw.Draw(image, "RGBA")
    draw_embers(draw, width, height)
    draw_castle(draw, width, height)
    draw_spears(draw, size, x, y)
    image.alpha_composite(crest(int(size)), (int(x - size / 2), int(y - size / 2)))
    if title:
        name = word(int(height * .13), "TankMe", (246, 241, 232, 255))
        shadow = word(int(height * .13), "TankMe", (60, 14, 8, 255))
        left = int(x - name.width / 2)
        top = int(height * .80)
        image.alpha_composite(shadow, (left, top + 3))
        image.alpha_composite(name, (left, top))
    return image


def draw_embers(draw, width, height):
    chance = random.Random(7)
    for _ in range(int(width * height / 2400)):
        x = chance.random() * width
        y = chance.random() * height * .82
        radius = chance.choice((.7, 1.0, 1.7))
        green = chance.randint(130, 210)
        alpha = chance.randint(50, 190)
        dot(draw, x, y, radius, (255, green, 90, alpha))


def draw_castle(draw, width, height):
    wall_top = int(height * .80)
    draw.rectangle((0, wall_top, width, height), fill=WALL)
    for x in range(0, width, int(width / 22)):
        draw.rectangle((x, wall_top - height * .035, x + width / 44, wall_top), fill=WALL)
    for place in (.10, .90):  # two towers with a lit window
        middle = width * place
        half = width * .055
        draw.rectangle((middle - half, height * .52, middle + half, height), fill=WALL)
        for i in range(3):
            left = middle - half + i * half * .8
            draw.rectangle((left, height * .485, left + half * .4, height * .52), fill=WALL)
        window = (middle - half * .16, height * .60, middle + half * .16, height * .68)
        draw.rounded_rectangle(window, radius=int(half * .16), fill=(255, 170, 80, 230))


def draw_spears(draw, size, x, y):
    """Two crossed spears. The shield covers their middle."""
    for side in (-1, 1):
        x0 = x - side * size * .52
        y0 = y + size * .50
        x1 = x + side * size * .50
        y1 = y - size * .52
        draw.line((x0, y0, x1, y1), fill=(96, 74, 52, 255), width=max(2, int(size * .03)))
        length = size * .10
        angle = math.atan2(y1 - y0, x1 - x0)
        tip = [(x1 + math.cos(angle) * length, y1 + math.sin(angle) * length)]
        for turn in (1.9, -1.9):
            tip.append((x1 + math.cos(angle + turn) * length * .5, y1 + math.sin(angle + turn) * length * .5))
        draw.polygon(tip, fill=(206, 216, 226, 255))


# White signs ----------------------------------------------------------------------------------------

def sign(paint, turn=0):
    """A white sign of 64 pixels. `paint` draws it on a canvas of 512."""
    mask = Image.new("L", (512, 512), 0)
    paint(ImageDraw.Draw(mask))
    if turn:
        mask = mask.rotate(turn, Image.BICUBIC)
    return white(mask.resize((64, 64), Image.LANCZOS))


def paint_sword(draw):
    draw.polygon([(256, 30), (292, 82), (292, 330), (220, 330), (220, 82)], fill=255)
    draw.rounded_rectangle((136, 330, 376, 372), 18, fill=255)
    draw.rectangle((234, 372, 278, 450), fill=255)
    draw.ellipse((220, 436, 292, 500), fill=255)
    draw.line((256, 96, 256, 320), fill=0, width=12)


def paint_hammer(draw):
    draw.rounded_rectangle((96, 60, 416, 220), 26, fill=255)
    draw.rectangle((230, 220, 282, 480), fill=255)
    draw.rounded_rectangle((214, 440, 298, 490), 16, fill=255)
    draw.line((160, 60, 160, 220), fill=0, width=14)
    draw.line((352, 60, 352, 220), fill=0, width=14)


def paint_paw(draw):
    draw.ellipse((140, 236, 372, 452), fill=255)
    for x, y, radius in ((96, 190, 46), (196, 112, 50), (316, 112, 50), (416, 190, 46)):
        draw.ellipse((x - radius, y - radius * 1.25, x + radius, y + radius * 1.25), fill=255)


# Icons in the shared sheet --------------------------------------------------------------------------

def half_shield_icon():
    """A shield with an open left and a filled right half."""
    outer = Image.new("L", (64, 64), 0)
    outer.paste(shield(50, 58), (7, 3))
    inner = Image.new("L", (64, 64), 0)
    inner.paste(shield(38, 45), (13, 9))
    core = Image.new("L", (64, 64), 0)
    core.paste(shield(30, 36), (17, 13))
    right = Image.new("L", (64, 64), 0)
    ImageDraw.Draw(right).rectangle((32, 0, 64, 64), fill=255)
    return white(ImageChops.lighter(ImageChops.subtract(outer, inner), ImageChops.multiply(core, right)))


def sword_shield_icon():
    """A solid shield with a sword cut across it."""
    mask = Image.new("L", (256, 256), 0)
    mask.paste(shield(200, 232, 1), (28, 12))
    draw = ImageDraw.Draw(mask)
    draw.line((60, 206, 196, 52), fill=0, width=44)
    draw.line((52, 214, 204, 44), fill=255, width=20)
    draw.line((60, 160, 112, 204), fill=255, width=18)
    return white(mask.resize((64, 64), Image.LANCZOS))


def gate_icon(size):
    """A castle gate with its bars down."""
    mask = Image.new("L", (256, 256), 0)
    draw = ImageDraw.Draw(mask)
    draw.rectangle((24, 40, 232, 236), fill=255)
    for x in (24, 82, 140, 198):
        draw.rectangle((x, 16, x + 34, 44), fill=255)
    draw.pieslice((68, 84, 188, 204), 180, 360, fill=0)
    draw.rectangle((68, 143, 188, 236), fill=0)
    for x in (92, 122, 152):
        draw.rectangle((x, 92, x + 10, 236), fill=255)
    draw.rectangle((70, 150, 186, 160), fill=255)
    return white(mask.resize((size, size), Image.LANCZOS))


def icon_sheet(sheet):
    """Wuber's icon sheet with six icons replaced. The places are those of T.ATLAS in Theme/Tokens.lua."""
    def replace(x, y, icon, offset=(0, 0)):
        sheet.paste(CLEAR, (x - 2, y - 2, x + 66, y + 66))
        sheet.alpha_composite(icon, (x + offset[0], y + offset[1]))

    replace(410, 70, crest(64))  # minimap
    replace(410, 138, white(shield(24, 28)), (20, 18))  # ms_car
    replace(410, 206, gate_icon(26), (19, 19))  # ms_portal
    replace(138, 342, half_shield_icon())  # ride
    replace(410, 342, gate_icon(64))  # summon
    replace(70, 410, sword_shield_icon())  # wheel
    return sheet


# Wuber's outlines in TankMe's colours ---------------------------------------------------------------

def recolour(image, colours):
    """Gives every brightness of the image its place in the row of colours. The outline stays."""
    brightness = image.convert("L")
    brightest = max(1, brightness.getextrema()[1])
    table = []
    for channel in range(3):
        for value in range(256):
            t = min(1, value / brightest) * (len(colours) - 1)
            i = min(len(colours) - 2, int(t))
            low = colours[i][channel]
            high = colours[i + 1][channel]
            table.append(int(low + (high - low) * (t - i)))
    result = Image.merge("RGB", (brightness, brightness, brightness)).point(table).convert("RGBA")
    result.putalpha(image.getchannel("A"))
    return result


# All pictures ---------------------------------------------------------------------------------------

def own_pictures():
    full = centred_shield(128, 106)
    return {
        "badge": cut_out(scene(512, 512, 290, 256, 216), 75),
        "crest": cut_out(scene(128, 128, 92, 64, 62, title=False)),
        "icon": crest(64),
        "guard": crest(256),
        "shield_fill": white(full),
        "shield_rim": white(ImageChops.subtract(full, centred_shield(128, 90))),
        "sign_warrior": sign(paint_sword, turn=-40),
        "sign_paladin": sign(paint_hammer),
        "sign_druid": sign(paint_paw),
    }


def pictures_from_wuber(folder):
    def load(name):
        with Image.open(os.path.join(folder, name + ".tga")) as image:
            return image.convert("RGBA")

    return {
        "screen": recolour(load("screen"), SCREEN_METAL),
        "winbg": recolour(load("winbg"), SCREEN_METAL),
        "phone": recolour(load("phone"), PHONE_METAL),
        "icons": icon_sheet(load("icons")),
    }


def preview(pictures):
    """Every picture on one grey sheet, to look at them together."""
    across = 6
    cell = 200
    down = math.ceil(len(pictures) / across)
    sheet = Image.new("RGBA", (across * cell, down * cell), (70, 78, 88, 255))
    for i, name in enumerate(sorted(pictures)):
        small = pictures[name].copy()
        small.thumbnail((cell - 20, cell - 20))
        left = i % across * cell + (cell - small.width) // 2
        top = i // across * cell + (cell - small.height) // 2
        sheet.alpha_composite(small, (left, top))
    return sheet


def main():
    parser = argparse.ArgumentParser(description="Draws TankMe's own pictures.")
    parser.add_argument("wuber", help="the Media folder of an installed Wuber, whose outlines are recoloured")
    parser.add_argument("--out", metavar="DIR", default=MEDIA, help="where the .tga files go (default: Media)")
    parser.add_argument("--preview", metavar="FILE", help="also write one .png that shows all of them")
    args = parser.parse_args()
    try:
        pictures = {**own_pictures(), **pictures_from_wuber(args.wuber)}
    except FileNotFoundError as error:
        sys.exit(f"{error.filename} is missing. Is {args.wuber} the Media folder of Wuber?")

    os.makedirs(args.out, exist_ok=True)
    for name, image in pictures.items():
        image.save(os.path.join(args.out, name + ".tga"), compression=None)
    if args.preview:
        preview(pictures).save(args.preview)
    print(f"{len(pictures)} pictures written to {args.out}")


if __name__ == "__main__":
    main()
