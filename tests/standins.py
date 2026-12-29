"""Stand-ins for what only the game can draw: item icons and the 3D figure. GPL-3.0-only (see LICENSE).

The test pictures use them, so a page looks roughly as it does in the game. The addon does not contain them.
"""
import functools

from PIL import Image, ImageChops, ImageDraw, ImageFilter

BIG = 256  # everything is drawn on a canvas of this size
STEEL, LEATHER, CLOTH, GOLD, WOOD = (150, 162, 178), (146, 104, 66), (112, 98, 160), (222, 182, 84), (124, 88, 54)


def mirrored(points):
    return [(BIG - x, y) for x, y in points]


def helm(draw, ink):
    draw.polygon([(70, 206), (62, 110), (92, 60), (128, 44), (164, 60), (194, 110), (186, 206), (150, 214), (106, 214)], fill=ink)
    draw.polygon([(84, 120), (172, 120), (160, 142), (138, 142), (138, 206), (118, 206), (118, 142), (96, 142)], fill=0)


def neck(draw, ink):
    draw.arc((60, 10, 196, 170), 20, 160, fill=ink, width=14)
    draw.polygon([(128, 150), (160, 186), (128, 230), (96, 186)], fill=ink)


def shoulders(draw, ink):
    side = [(116, 96), (70, 74), (30, 110), (26, 176), (64, 190), (84, 150), (116, 140)]
    draw.polygon(side, fill=ink)
    draw.polygon(mirrored(side), fill=ink)


def cloak(draw, ink):
    draw.polygon([(88, 40), (168, 40), (206, 216), (170, 204), (128, 222), (86, 204), (50, 216)], fill=ink)
    draw.line((112, 60, 100, 200), fill=0, width=5)
    draw.line((144, 60, 156, 200), fill=0, width=5)


def chest(draw, ink):
    draw.polygon([(66, 52), (100, 38), (128, 66), (156, 38), (190, 52), (222, 100), (188, 120), (182, 218), (74, 218), (68, 120), (34, 100)], fill=ink)
    draw.line((128, 78, 128, 200), fill=0, width=6)
    draw.line((78, 168, 178, 168), fill=0, width=6)


def bracer(draw, ink):
    draw.polygon([(82, 50), (174, 50), (160, 206), (96, 206)], fill=ink)
    for y in (84, 124, 164):
        draw.line((70, y, 186, y), fill=0, width=7)


def glove(draw, ink):
    draw.polygon([(86, 216), (170, 216), (174, 150), (196, 116), (182, 100), (164, 122), (162, 46), (92, 46), (84, 140)], fill=ink)
    draw.line((116, 46, 116, 108), fill=0, width=6)
    draw.line((140, 46, 140, 108), fill=0, width=6)
    draw.line((84, 176, 174, 176), fill=0, width=7)


def belt(draw, ink):
    draw.rounded_rectangle((20, 98, 236, 158), 12, fill=ink)
    draw.rounded_rectangle((94, 84, 162, 172), 10, fill=0)
    draw.rounded_rectangle((102, 92, 154, 164), 8, fill=ink)
    draw.rectangle((118, 108, 138, 148), fill=0)


def legs(draw, ink):
    draw.polygon([(72, 36), (184, 36), (196, 222), (146, 222), (128, 104), (110, 222), (60, 222)], fill=ink)
    draw.line((70, 64, 186, 64), fill=0, width=7)


def boots(draw, ink):
    draw.polygon([(84, 34), (150, 34), (150, 146), (214, 180), (214, 216), (84, 216)], fill=ink)
    draw.line((84, 70, 150, 70), fill=0, width=7)
    draw.line((84, 194, 214, 194), fill=0, width=6)


def ring(draw, ink):
    draw.ellipse((62, 88, 194, 220), outline=ink, width=22)
    draw.polygon([(128, 30), (162, 64), (128, 104), (94, 64)], fill=ink)


def trinket(draw, ink):
    draw.ellipse((56, 56, 200, 200), outline=ink, width=16)
    draw.polygon([(128, 76), (142, 114), (180, 128), (142, 142), (128, 180), (114, 142), (76, 128), (114, 114)], fill=ink)


def blade(draw, ink):
    draw.polygon([(212, 28), (216, 62), (110, 168), (88, 146), (194, 40)], fill=ink)
    draw.line((66, 146, 110, 190), fill=ink, width=18)
    draw.line((84, 172, 42, 214), fill=ink, width=20)


def shield(draw, ink):
    draw.polygon([(128, 28), (204, 54), (198, 142), (128, 228), (58, 142), (52, 54)], fill=ink)
    draw.polygon([(128, 60), (174, 76), (170, 134), (128, 186), (86, 134), (82, 76)], fill=0)
    draw.polygon([(128, 78), (158, 90), (154, 128), (128, 162), (102, 128), (98, 90)], fill=ink)


def bow(draw, ink):
    draw.arc((-60, 24, 176, 232), -72, 72, fill=ink, width=18)
    draw.line((90, 32, 90, 224), fill=ink, width=5)
    draw.line((60, 128, 216, 128), fill=ink, width=8)


KINDS = {
    "INVTYPE_HEAD": (helm, STEEL), "INVTYPE_NECK": (neck, GOLD), "INVTYPE_SHOULDER": (shoulders, STEEL), "INVTYPE_CLOAK": (cloak, CLOTH),
    "INVTYPE_CHEST": (chest, STEEL), "INVTYPE_ROBE": (chest, CLOTH), "INVTYPE_WRIST": (bracer, LEATHER), "INVTYPE_HAND": (glove, LEATHER),
    "INVTYPE_WAIST": (belt, LEATHER), "INVTYPE_LEGS": (legs, STEEL), "INVTYPE_FEET": (boots, LEATHER), "INVTYPE_FINGER": (ring, GOLD),
    "INVTYPE_TRINKET": (trinket, GOLD), "INVTYPE_SHIELD": (shield, STEEL), "INVTYPE_HOLDABLE": (trinket, CLOTH), "INVTYPE_RANGEDRIGHT": (bow, WOOD),
    "INVTYPE_RANGED": (bow, WOOD),
}


def shaded(mask, colour, light=1.35, dark=.55):
    """A shape in one colour, lighter at the top."""
    ramp = Image.linear_gradient("L").resize(mask.size)
    top, bottom = (tuple(min(255, int(value * factor)) for value in colour) for factor in (light, dark))
    image = Image.composite(Image.new("RGB", mask.size, bottom), Image.new("RGB", mask.size, top), ramp).convert("RGBA")
    image.putalpha(mask)
    return image


@functools.lru_cache(None)
def item_icon(kind):
    paint, colour = KINDS.get(kind, (blade, STEEL))
    mask = Image.new("L", (BIG, BIG), 0)
    paint(ImageDraw.Draw(mask), 255)
    back = shaded(Image.new("L", (BIG, BIG), 255), tuple(value // 3 for value in colour), 1.5, .4)
    shadow = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    shadow.putalpha(mask.filter(ImageFilter.GaussianBlur(7)))
    back.alpha_composite(shadow, (0, 0))
    back.alpha_composite(shaded(mask, colour))
    return back


EMPTY = {  # the game's pictures for a place where nothing is worn
    "head": "HEAD", "neck": "NECK", "shoulder": "SHOULDER", "back": "CLOAK", "chest": "CHEST", "wrist": "WRIST", "hands": "HAND", "waist": "WAIST",
    "legs": "LEGS", "feet": "FEET", "finger0": "FINGER", "finger1": "FINGER", "trinket0": "TRINKET", "trinket1": "TRINKET",
    "mainhand": "WEAPON", "secondaryhand": "SHIELD", "ranged": "RANGED",
}


@functools.lru_cache(None)
def empty_place(name):
    mask = Image.new("L", (BIG, BIG), 0)
    KINDS.get("INVTYPE_" + EMPTY.get(name, "WEAPON"), (blade, STEEL))[0](ImageDraw.Draw(mask), 255)
    image = Image.new("RGBA", (BIG, BIG), (190, 198, 208, 0))
    image.putalpha(mask)
    return image


@functools.lru_cache(None)
def figure():
    """Somebody in armour, 256 wide and 512 high."""
    wide, high = 256, 512
    parts = [  # from back to front: polygons of one half, the shade
        ([(100, 118), (156, 118), (196, 440), (60, 440)], .34),  # the cloak
        ([(94, 290), (126, 290), (124, 400), (116, 470), (88, 470), (90, 380)], .8),  # a leg
        ([(86, 420), (124, 420), (122, 486), (72, 486), (72, 472)], .62),  # a boot
        ([(70, 134), (94, 140), (88, 214), (76, 286), (56, 284), (54, 210)], .74),  # an arm
        ([(54, 252), (84, 254), (78, 304), (54, 304)], .6),  # a hand
        ([(86, 118), (128, 110), (128, 250), (92, 250), (80, 180)], 1),  # the breastplate
        ([(88, 250), (128, 250), (128, 268), (88, 268)], .55),  # the belt
        ([(86, 268), (128, 268), (124, 322), (80, 316)], .86),  # the plates below it
        ([(104, 96), (66, 100), (42, 134), (48, 168), (84, 158), (100, 128)], 1.12),  # a shoulder piece
        ([(128, 34), (108, 42), (98, 66), (102, 104), (118, 116), (128, 116)], 1.05),  # the helm
    ]
    image = Image.new("RGBA", (wide, high), (0, 0, 0, 0))
    for points, shade in parts:
        for half in (points, mirrored(points)):
            mask = Image.new("L", (wide, high), 0)
            ImageDraw.Draw(mask).polygon(half, fill=255)
            edge = ImageChops.subtract(mask, mask.filter(ImageFilter.MinFilter(3)))
            image.alpha_composite(shaded(mask, tuple(int(value * shade) for value in STEEL), 1.15, .6))
            line = Image.new("RGBA", (wide, high), (16, 19, 24, 0))
            line.putalpha(edge.point(lambda value: value * 3 // 5))
            image.alpha_composite(line)
    face = ImageDraw.Draw(image)
    face.polygon([(108, 72), (148, 72), (142, 80), (132, 82), (132, 108), (124, 108), (124, 82), (114, 80)], fill=(14, 16, 20, 255))

    def held(paint, size, turn, at):
        mask = Image.new("L", (BIG, BIG), 0)
        paint(ImageDraw.Draw(mask), 255)
        thing = shaded(mask, STEEL, 1.4, .7).rotate(turn, Image.BICUBIC).resize((size, size), Image.LANCZOS)
        image.alpha_composite(thing, at)

    held(blade, 190, 84, (0, 268))
    held(shield, 128, 0, (128, 216))
    return image
