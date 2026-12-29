"""One simulated game client running TankMe, and a painter for what its frames hold. GPL-3.0-only (see LICENSE).

    from client import Client

    tank = Client("Torvald Stone", "PALADIN", 48)
    tank.slash("")                              # types /tankme
    tank.tick(1)                                # one second passes
    tank.click("UI.pages.Tank.welcome.go")      # presses a button
    tank.ev("W.TankState()")                    # asks the addon something
    tank.paint("tank.png")                      # paints the app window
    tank.errors()                               # the Lua errors so far

tests/stub.lua stands in for the game; its first lines say what is simulated and what is not. Every client has a Lua
state of its own, so several players can be online at once (tests/flow.py).

The environment variable TM_BG="r,g,b" sets the colour behind the pictures.
"""
import functools
import os
import re

from lupa import lua51
from PIL import Image, ImageChops, ImageDraw, ImageFont

import standins

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
TOC = "TankMeHire.toc"

# ---------------------------------------------------------------------------------------------------------------------
# The addon's files
# ---------------------------------------------------------------------------------------------------------------------
ADDON_FOLDER = "addons/tankmehire/"


def read(*path):
    with open(os.path.join(*path), encoding="utf-8") as file:
        return file.read()


def spelling_on_disk(path):
    """How a path inside the repository is really spelled, or None when there is no such file."""
    folder, found = ROOT, []
    for part in path.split("/"):
        names = os.listdir(folder) if os.path.isdir(folder) else []
        if part not in names:
            part = next((name for name in names if name.lower() == part.lower()), None)
        if part is None:
            return None
        found.append(part)
        folder = os.path.join(folder, part)
    return "/".join(found) if os.path.isfile(folder) else None


def addon_file(path, endings=("",)):
    """The file behind a path like Interface\\AddOns\\TankMeHire\\Media\\pin, or None for one of the game's own files.

    Raises FileNotFoundError when the addon has no such file, or spells it with other upper and lower case letters: the
    game and Windows would not care, but Linux does.
    """
    path = path.replace("\\", "/")
    start = path.lower().find(ADDON_FOLDER)
    if start < 0:
        return None
    inside = path[start + len(ADDON_FOLDER):]
    for ending in endings:
        wanted = inside + ending
        real = spelling_on_disk(wanted)
        if real == wanted:
            return os.path.join(ROOT, real)
        if real:
            raise FileNotFoundError(f"{wanted} is spelled {real} on disk; write it the same way in the addon")
    raise FileNotFoundError(f"the addon has no file {inside}")


@functools.lru_cache(None)
def picture(path):
    """One of the addon's pictures, or None for one of the game's own."""
    file = addon_file(path, ("", ".tga", ".png"))
    return Image.open(file).convert("RGBA") if file else None


@functools.lru_cache(None)
def missing_picture(path):
    """What is wrong with the path of one of the addon's pictures, or None. The game shows a wrong one as a green square."""
    try:
        addon_file(path, ("", ".tga", ".png"))
    except FileNotFoundError as problem:
        return str(problem)
    return None


# ---------------------------------------------------------------------------------------------------------------------
# Text
# ---------------------------------------------------------------------------------------------------------------------
STAND_IN_FONT = os.path.join(ROOT, "Media", "fonts", "Inter-Regular.ttf")  # for the game's own fonts
COLOUR_CODE = re.compile(r"(\|c[0-9a-fA-F]{8}|\|r)")
CODES = re.compile(r"\|c[0-9a-fA-F]{8}|\|r|\|T.*?\|t|\|cn.*?:")


@functools.lru_cache(None)
def font(path, pixels):
    """A font in one size. Pillow's BASIC layout engine measures the same everywhere; its other one may be missing."""
    file = addon_file(path) or STAND_IN_FONT
    return ImageFont.truetype(file, max(1, pixels), layout_engine=ImageFont.Layout.BASIC)


def plain(text):
    """The text without the game's codes for colours and pictures."""
    return CODES.sub("", text)


def measure(text, path, size):
    """The width of the longest line. Measured large and scaled down, so it does not jump with rounded sizes."""
    large = font(path, 100)
    return max((large.getlength(line) for line in plain(text).split("\n")), default=0) * size / 100


def wrap(text, path, size, width):
    """The lines of a text that may be this wide."""
    lines = []
    for paragraph in text.split("\n"):
        line = ""
        for word in paragraph.split(" "):
            longer = f"{line} {word}" if line else word
            if line and measure(longer, path, size) > width + .5:
                lines.append(line)
                line = word
            else:
                line = longer
        lines.append(line)
    return lines


# ---------------------------------------------------------------------------------------------------------------------
# The client
# ---------------------------------------------------------------------------------------------------------------------
# What every piece of Lua given to do(), ev() and click() can use, with the names the addon's own files use
NAMES = "local W = TankMeHire; local UI = W.UI; local ui = UI.state; "

BIT_LIBRARY = {
    "band": lambda a, b: int(a) & int(b),
    "bor": lambda a, b: int(a) | int(b),
    "bxor": lambda a, b: int(a) ^ int(b),
    "lshift": lambda a, b: int(a) << int(b),
    "rshift": lambda a, b: int(a) >> int(b),
}


class Client:
    """One player's game with TankMe loaded and logged in.

    name    the character's name
    g       the globals of its Lua state: client.g.GROUP, client.g.ME.inside = True, client.g.Fire("READY_CHECK", ...)
    W       the addon's table
    """

    def __init__(self, name, cls="MAGE", level=42, db=None, map_id=1413, zone="The Barrens", x=.46, y=.36,
                 locale="enUS"):
        """Starts the game for a character. db: Lua text of the saved variable TankMeHireDB, for a returning player.
        locale: the language of the client."""
        self.name = name
        self.lua = lua51.LuaRuntime(unpack_returned_tuples=True, encoding="utf-8")
        self.g = self.lua.globals()
        self._start_game({"name": name, "class": cls, "level": level, "map": map_id, "zone": zone, "x": x, "y": y, "locale": locale})
        if db:
            self.g.TankMeHireDB = self.lua.eval(db)
        self._load_addon()
        self.W = self.g.TankMeHire
        self.do("""
            function W.Error(where, problem) ERRORS[#ERRORS + 1] = tostring(where) .. ": " .. tostring(problem) end
        """)
        self.g.Fire("ADDON_LOADED", "TankMeHire")
        self.g.Fire("PLAYER_LOGIN")
        self.g.Fire("PLAYER_ENTERING_WORLD", True, False)

    def _start_game(self, me):
        self.g.ME = self.lua.table_from(me)
        self.g.BIT = self.lua.table_from(BIT_LIBRARY)
        self.g.MeasureText = measure
        self.g.MissingPicture = missing_picture
        self.g.WrapCount = lambda text, path, size, width: len(wrap(text, path, size, width))
        self._run_file(read(HERE, "stub.lua"), "tests/stub.lua")

    def _load_addon(self):
        """Runs the files of the .toc in order, each with the addon's name and its private table, as the game does."""
        private = self.lua.table()
        for line in read(ROOT, TOC).splitlines():
            line = line.strip()
            if line and not line.startswith("#"):
                self._run_file(read(ROOT, line.replace("\\", "/")), line, "TankMeHire", private)

    def _run_file(self, source, name, *arguments):
        run = self.lua.eval("""function(source, name, ...)
            local chunk, problem = loadstring(source, "@" .. name)
            if not chunk then error(problem, 0) end
            return chunk(...)
        end""")
        run(source, name, *arguments)

    def do(self, code):
        """Runs Lua statements and returns what they return. W, UI and ui are the addon's own tables."""
        return self.lua.execute(NAMES + code)

    def ev(self, expression):
        """The value of a Lua expression. W, UI and ui are the addon's own tables."""
        return self.do("return " + expression)

    @property
    def key(self):
        """The name under which other players' clients keep this character."""
        return self.W.myKey

    def slash(self, text):
        """Types /tankme and a text."""
        self.g.SlashCmdList.TANKMEHIRE(text)

    def click(self, expression):
        """Clicks the button a Lua expression gives. It must exist and be visible."""
        button = self.ev(expression)
        if button is None:
            raise AssertionError(f"{self.name} has no button {expression}")
        if not button.IsVisible(button):
            raise AssertionError(f"{self.name} cannot see the button {expression}")
        button.Click(button)

    def hover_everything(self):
        """Moves the mouse over every visible frame and away again, so every tooltip is made once."""
        self.do("""
            for i = 1, #ALL do
                local frame = ALL[i]
                if frame:IsVisible() then
                    frame:Run("OnEnter")
                    frame:Run("OnLeave")
                end
            end
        """)

    def tick(self, seconds, step=.05):
        """Lets time pass: timers, animations and OnUpdate run every step."""
        self.g.Tick(seconds, step)

    def errors(self):
        """The Lua errors since the last call."""
        found = list(self.g.ERRORS.values())
        self.g.ERRORS = self.lua.table()
        return found

    def paint(self, file, box=None, scale=2):
        """Paints the screen into a picture file and returns the texts that did not fit their place.

        box: left, bottom, right and top in screen units; without it, the app window and a little around it.
        """
        if box is None:
            left, bottom, width, height = self.g.Rect(self.g.TankMeHireFrame)
            box = (left - 20, bottom - 34, left + width + 20, bottom + height + 46)
        painter = Painter(self.g, box, scale)
        painter.paint()
        os.makedirs(os.path.dirname(os.path.abspath(file)), exist_ok=True)
        painter.image.convert("RGB").save(file)
        return painter.cut


# ---------------------------------------------------------------------------------------------------------------------
# The painter
# ---------------------------------------------------------------------------------------------------------------------
LAYERS = {name: i for i, name in enumerate(("BACKGROUND", "BORDER", "ARTWORK", "OVERLAY", "HIGHLIGHT"))}
STRATA = {name: i for i, name in enumerate((
    "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP"))}
WHITE = (1, 1, 1, 1)
LARGEST = 6000  # pixels: nothing on a page is this large, except by mistake


def numbers(table, count, default):
    """The first values of a Lua table, or the default when there is no table."""
    return [table[i] for i in range(1, count + 1)] if table else list(default)


def limited(value, low=0, high=1):
    return max(low, min(high, value))


def overlap(a, b):
    """The part two boxes (left, low, right, high) share; b may be None: everything."""
    if b is None:
        return a
    return max(a[0], b[0]), max(a[1], b[1]), min(a[2], b[2]), min(a[3], b[3])


def tinted(image, colour, alpha):
    """The picture times a vertex colour, and as see-through as its frame."""
    factors = [limited(value) for value in colour]
    factors[3] *= alpha
    channels = [channel.point(lambda v, f=factor: int(v * f)) for channel, factor in zip(image.split(), factors)]
    return Image.merge("RGBA", channels)


def faded(image, orientation, alpha_from, alpha_to):
    """The picture with a gradient of alpha: left to right, or bottom to top."""
    ramp = Image.linear_gradient("L")
    ramp = ramp.rotate(90) if orientation == "HORIZONTAL" else ramp.transpose(Image.FLIP_TOP_BOTTOM)
    ramp = ramp.resize(image.size).point(lambda v: int(255 * (alpha_from + (alpha_to - alpha_from) * v / 255)))
    image.putalpha(ImageChops.multiply(image.getchannel("A"), ramp))
    return image


class Painter:
    """Paints the frames of one client from back to front.

    A drawing method gets a region, its place in pixels and its alpha, and returns a layer: a picture and the pixel of
    its top left corner. put() lays it on the picture so far. Rotation, masks and the second colour of a gradient are
    not painted.
    """

    def __init__(self, g, box, scale):
        self.g, self.box, self.scale = g, box, scale
        self.size = int((box[2] - box[0]) * scale), int((box[3] - box[1]) * scale)
        background = tuple(int(v) for v in os.environ.get("TM_BG", "58,72,60").split(","))
        self.image = Image.new("RGBA", self.size, background + (255,))
        self.found = []  # what collect() finds
        self.cut = []    # texts that did not fit

    def paint(self):
        self.collect(self.g.UIParent, 1, None, "MEDIUM")
        self.found.sort(key=lambda item: item[0])
        for _, region, alpha, clip in self.found:
            self.draw(region, alpha, clip)

    # What there is to paint ------------------------------------------------------------------------------------------
    def collect(self, frame, alpha, clip, strata):
        """Finds everything visible in a frame: (its place from back to front, region, alpha, clipping box)."""
        if not frame._shown:
            return
        alpha *= 1 if frame._alpha is None else frame._alpha
        strata = frame._strata or strata
        if frame._clips:
            left, bottom, width, height = self.g.Rect(frame)
            if left is None or bottom is None:
                return
            clip = overlap((left, bottom, left + width, bottom + height), clip)

        def add(region, layer, sublevel, is_text, region_alpha):
            order = STRATA.get(strata, 2), frame._level, layer, sublevel, is_text, region._seq
            self.found.append((order, region, region_alpha, clip))

        for region in frame._regions.values():
            if region._shown and region._layer != "HIGHLIGHT" and region._type != "MaskTexture":
                own_alpha = 1 if region._alpha is None else region._alpha
                add(region, LAYERS[region._layer], region._sublevel, 1 if region._isText else 0, alpha * own_alpha)
        if frame._type == "StatusBar" and frame._barColor:
            add(frame, LAYERS["ARTWORK"], 0, 0, alpha)
        if frame._type == "DressUpModel" and frame._body:
            add(frame, LAYERS["ARTWORK"], 0, 0, alpha)
        if frame._type == "EditBox" and frame._text:
            add(frame, LAYERS["OVERLAY"], 0, 1, alpha)
        for child in frame._children.values():
            if child._parent._seq == frame._seq:
                self.collect(child, alpha, clip, strata)

    # One region ------------------------------------------------------------------------------------------------------
    def draw(self, region, alpha, clip):
        left, bottom, width, height = self.g.Rect(region)
        if alpha <= .003 or left is None or bottom is None or width <= 0 or height <= 0:
            return
        exact = (
            (left - self.box[0]) * self.scale,
            (self.box[3] - bottom - height) * self.scale,
            (left + width - self.box[0]) * self.scale,
            (self.box[3] - bottom) * self.scale,
        )
        x0, y0 = round(exact[0]), round(exact[1])
        place = x0, y0, max(x0 + 1, round(exact[2])), max(y0 + 1, round(exact[3]))
        if place[2] <= 0 or place[3] <= 0 or place[0] >= self.size[0] or place[1] >= self.size[1]:
            return

        if region._type == "StatusBar":
            layer = self.status_bar(region, place, alpha)
        elif region._type == "DressUpModel":
            layer = self.figure(place, alpha)
        elif region._isText or region._type == "EditBox":
            layer = self.text(region, place, exact, alpha)
        else:
            layer = self.texture(region, place, alpha)
        if layer:
            self.put(*layer, clip, region._blend == "ADD")

    def put(self, layer, corner, clip, add):
        """Lays a layer on the picture, inside the clipping box."""
        x, y = corner
        seen = overlap((x, y, x + layer.width, y + layer.height), (0, 0, *self.size))
        if clip:
            seen = overlap(seen, (
                round((clip[0] - self.box[0]) * self.scale),
                round((self.box[3] - clip[3]) * self.scale),
                round((clip[2] - self.box[0]) * self.scale),
                round((self.box[3] - clip[1]) * self.scale),
            ))
        if seen[2] <= seen[0] or seen[3] <= seen[1]:
            return
        above = layer.crop((seen[0] - x, seen[1] - y, seen[2] - x, seen[3] - y))
        below = self.image.crop(seen)
        if add:
            red, green, blue, alpha = above.split()
            light = Image.merge("RGB", [ImageChops.multiply(channel, alpha) for channel in (red, green, blue)])
            result = ImageChops.add(below.convert("RGB"), light)
        else:
            result = Image.alpha_composite(below, above)
        self.image.paste(result, seen[:2])

    def figure(self, place, alpha):
        x0, y0, x1, y1 = place
        height = int((y1 - y0) * .96)
        image = standins.figure().resize((height // 2, height), Image.LANCZOS)
        return tinted(image, WHITE, alpha), (x0 + (x1 - x0 - image.width) // 2, y1 - image.height)

    def status_bar(self, bar, place, alpha):
        full = limited((bar._value or 0) / max(1e-6, bar._high or 1))
        if full <= 0:
            return None
        x0, y0, x1, y1 = place
        x1 = max(x0 + 1, round(x0 + (x1 - x0) * full))
        colour = tuple(int(255 * min(1, value)) for value in numbers(bar._barColor, 3, WHITE))
        return Image.new("RGBA", (x1 - x0, y1 - y0), colour + (int(255 * alpha),)), (x0, y0)

    # Textures --------------------------------------------------------------------------------------------------------
    def texture(self, region, place, alpha):
        size = place[2] - place[0], place[3] - place[1]
        if max(size) > LARGEST:
            return None
        if region._color:
            image = Image.new("RGBA", size, tuple(int(255 * value) for value in numbers(region._color, 4, WHITE)))
        elif isinstance(region._file, str) and "\\UI-PaperDoll-Slot-" in region._file:
            place_name = region._file.rsplit("-", 1)[1].lower().removesuffix("slot")
            image = standins.empty_place(place_name).resize(size, Image.LANCZOS)
        elif isinstance(region._file, str):
            image = self.stretched(region, size)
        elif region._file and self.g.IconKind(region._file):  # a number: the icon of an item
            image = standins.item_icon(self.g.IconKind(region._file)).resize(size, Image.LANCZOS)
        elif region._file:  # another number: a map tile of the game, painted as a plain one
            image = Image.new("RGBA", size, (150, 140, 120, 255) if int(region._file) % 2 else (120, 125, 110, 255))
        else:
            image = None
        if image is None:
            return None

        colour = numbers(region._vertexColor, 4, WHITE)
        if region._gradient:
            orientation, *start, start_alpha, _, _, _, end_alpha = numbers(region._gradient, 9, ())
            image = faded(image, orientation, start_alpha, end_alpha)
            colour = [*start, 1]
        return tinted(image, colour, alpha), place[:2]

    def stretched(self, region, size):
        """The part of a picture file that the texture coordinates give, in the size of the region."""
        image = picture(region._file)
        if image is None:
            return None
        left, right, top, bottom = numbers(region._texCoord, 4, (0, 1, 0, 1))
        part = (
            limited(min(left, right) * image.width, 0, image.width - 1),  # (a picture that scrolls past its edge)
            limited(min(top, bottom) * image.height, 0, image.height - 1),
            min(max(left, right) * image.width, image.width),
            min(max(top, bottom) * image.height, image.height),
        )
        if part[2] - part[0] < .01 or part[3] - part[1] < .01:
            return None
        image = image.resize(size, Image.BILINEAR, box=part)
        if left > right:
            image = image.transpose(Image.FLIP_LEFT_RIGHT)
        if top > bottom:
            image = image.transpose(Image.FLIP_TOP_BOTTOM)
        return image

    # Text ------------------------------------------------------------------------------------------------------------
    def text(self, region, place, exact, alpha):
        if not region._text:
            return None
        path, size = region._font or "", region._fontSize
        scale = region.GetEffectiveScale(region)
        pixels = size * scale * self.scale
        _, _, width, _ = self.g.Rect(region)
        lines = self.lines(region, path, size, width / scale)

        line_height = pixels * 1.2
        height = line_height * len(lines)
        vertical = region._justifyV or "MIDDLE"
        if vertical == "TOP":
            top = place[1]
        elif vertical == "BOTTOM":
            top = place[3] - height
        else:
            top = (exact[1] + exact[3] - height) / 2

        layer = Image.new("RGBA", self.size, (0, 0, 0, 0))
        pen = ImageDraw.Draw(layer)
        letters = font(path, max(1, round(pixels)))
        colour = numbers(region._textColor, 4, WHITE)
        horizontal = region._justifyH or ("LEFT" if region._type == "EditBox" else "CENTER")
        for i, line in enumerate(lines):
            width = letters.getlength(plain(line))
            if horizontal == "LEFT":
                x = exact[0]
            elif horizontal == "RIGHT":
                x = exact[2] - width
            else:
                x = (exact[0] + exact[2] - width) / 2
            self.write(pen, (x, top + i * line_height + line_height / 2), line, letters, colour, alpha)
        return layer, (0, 0)

    def lines(self, region, path, size, width):
        """The lines as the game would show them, with dots where something is left out."""
        text = region._text
        if region._isText and region._wrap is not False and region._maxLines != 1:
            lines = wrap(text, path, size, width)
        else:
            lines = text.split("\n")
        if region._isText and region._maxLines and 0 < region._maxLines < len(lines):
            lines = lines[:int(region._maxLines)]
            lines[-1] += "..."
        if len(lines) == 1 and measure(lines[0], path, size) > width + 1.5:
            self.cut.append(plain(lines[0]))
            lines = [self.shortened(lines[0], path, size, width)]
        return lines

    @staticmethod
    def shortened(line, path, size, width):
        while plain(line) and measure(line + "...", path, size) > width:
            line = line[:-1]
        return line + "..."

    @staticmethod
    def write(pen, at, line, letters, colour, alpha):
        """Writes one line, changing colour where the text says so (|cAARRGGBB ... |r)."""
        x, y = at
        now = colour
        for part in COLOUR_CODE.split(line):
            if part == "|r":
                now = colour
            elif COLOUR_CODE.fullmatch(part):
                now = [int(part[i:i + 2], 16) / 255 for i in (4, 6, 8)] + [colour[3]]
            else:
                part = plain(part)
                ink = tuple(int(255 * limited(value)) for value in now[:3]) + (int(255 * now[3] * alpha),)
                pen.text((x, y), part, font=letters, fill=ink, anchor="lm")
                x += letters.getlength(part)
