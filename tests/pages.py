"""Pages that once showed something wrong, each in its own short story. GPL-3.0-only (see LICENSE).

    python tests/pages.py

Like tests/cases.py: every step starts with fresh players.
"""
import sys

from cases import tank_and_player
from client import Client
from flow import hear, run, set_group

PRICES = "UI.pages.Tank.sheets.prices"
CONFIRM = "UI.Screen('confirm')"
TANK = "UI.pages.Tank.view"


def look(client, tab):
    client.do(f"UI.Toggle(true) UI.SelectTab('{tab}')")


def price_sheet(s, pricing, dungeons="zf"):
    """The tank's sheet with the prices, open."""
    tank_and_player(s)
    look(s.tank, "Tank")
    listed = " ".join(f"{dungeon} = true," for dungeon in dungeons.split())
    s.tank.do(f"local me = W.Char() me.dungeons, me.pricing = {{ {listed} }}, '{pricing}' UI.pages.Tank.OpenPrices()")
    s.step(1)


def row(dungeon):
    return f"""(function()
        for _, row in ipairs({PRICES}.rows) do if row.dungeon == '{dungeon}' then return row end end
    end)()"""


# ---------------------------------------------------------------------------------------------------------------------
# The tank's prices
# ---------------------------------------------------------------------------------------------------------------------
def escape_takes_typing_back(s):
    price_sheet(s, "each")
    s.tank.do("W.Char().prices.zf = 20000 " + PRICES + ".Fill()")
    edit = row("zf") + ".field.edit"
    s.tank.do(f"local edit = {edit} edit:SetFocus() edit:SetText('9g') edit:Run('OnEscapePressed')")
    s.same("the box shows the price that counts", s.tank.ev(edit + ":GetText()"), "2g")
    s.same("which is the old one", s.tank.ev("W.Char().prices.zf"), 20000)
    s.tank.do(f"local edit = {PRICES}.price.edit edit:SetFocus() edit:SetText('7g') edit:Run('OnEscapePressed')")
    s.same("the usual price too", s.tank.ev(PRICES + ".price.edit:GetText()"), "2g")
    s.errors("escape")


def the_box_holds_a_price(s):
    price_sheet(s, "each")
    room, needed = s.tank.do(f"return {row('zf')}.field.edit:GetWidth(), W.Theme.MeasureText('100g 50s', 'body', 'medium')")
    s.check("a long price can be read in its box", room >= needed, f"{room} < {needed}")


def tab_goes_to_a_box_that_can_be_seen(s):
    ids = "rfc wc vc sfk bfd stocks gnomer zf mara brd scholo ubrs"
    price_sheet(s, "each", ids)
    s.tank.do(f"local rows = {PRICES}.rows for _, row in ipairs(rows) do if row.field and row.field:IsShown() then row.field.edit:SetFocus() break end end")
    hidden = 0
    for _ in ids.split():
        s.tank.do(f"for _, row in ipairs({PRICES}.rows) do if row.field and row.field.focused then row.field.edit:Run('OnTabPressed') break end end")
        s.step(1.5)
        hidden += s.tank.do(f"""
            for _, row in ipairs({PRICES}.rows) do
                if row.field and row.field.focused then
                    local _, y, _, h = Rect(row)
                    local _, low, _, high = Rect({PRICES}.body)
                    return y >= low - 1 and y + h <= low + high + 1 and 0 or 1
                end
            end
            return 1
        """)
    s.same("the box with the cursor is always on the page", hidden, 0)
    s.errors("tab")


def open_sheet_follows_the_automatic_price(s):
    price_sheet(s, "auto", "zf brd")
    for name in ("Ayla Reed", "Borgut"):
        hear(s.tank, "D~1~open~WARRIOR~60~0~4~3~40~6000~5000~300~S~n~1~3~500~00kO,00kT~~", "CHANNEL", name)
    s.step(70)
    for dungeon in ("zf", "brd"):
        shown, real = s.tank.do(f"return {row(dungeon)}.cost:GetText(), UI.K.money(W.MyPrice('{dungeon}'))")
        s.same(f"the sheet shows today's price for {dungeon}", shown, real)
    s.errors("automatic sheet")


def open_sheet_grows_with_its_rows(s):
    price_sheet(s, "auto", "zf brd")
    s.tank.do('''
        local real = W.Lf
        function W.Lf(text, ...)
            if text == "About %d minutes" then return "A line about this dungeon that is long enough to need a second line under the name" end
            return real(text, ...)
        end
    ''')
    s.step(400)
    end_of_list, end_of_page = s.tank.do(f'''
        local sheet = {PRICES}
        local _, list = Rect(sheet.group)
        local _, page = Rect(sheet.group:GetParent())
        return list, page
    ''')
    s.check("the page ends below the last row", end_of_page <= end_of_list, f"{end_of_page} > {end_of_list}")
    s.errors("sheet height")


def prices_and_gold_have_room(s):
    tank_and_player(s)
    look(s.tank, "Tank")
    overlaps = []
    for pricing in ("each", "auto"):
        for low, high in ((0, 0), (15000, 125000), (15050, 4665500)):
            for earned in (0, 370000, 1234500):
                s.tank.do(f"""
                    local me = W.Char()
                    me.pricing, me.price, me.dungeons, me.prices = '{pricing}', {low}, {{}}, {{ brd = {high} }}
                    for i, dungeon in ipairs(W.DUNGEONS) do if i <= 26 then me.dungeons[dungeon.id] = true end end
                    me.log = {{ {{ at = time(), price = {earned}, name = 'x', key = 'x', dungeon = 'zf' }} }}
                    UI.RefreshNow()
                """)
                pill, gold = s.tank.do(f"""
                    local pill, gold
                    for i = 1, #ALL do
                        local text = ALL[i].text
                        if ALL[i].chev and type(text) == 'table' and ALL[i]:IsVisible() then pill = ALL[i] break end
                    end
                    local strip = pill:GetParent()
                    local left, _, width = Rect(pill)
                    local at = Rect(strip.gold)
                    return left + width, at
                """)
                if pill > gold:
                    overlaps.append((pricing, low, high, earned, round(pill - gold)))
    s.same("the prices never lie over today's gold", overlaps, [])
    s.errors("status line")


# ---------------------------------------------------------------------------------------------------------------------
# What the player sees
# ---------------------------------------------------------------------------------------------------------------------
def headline_beside_the_price(s):
    tank_and_player(s)
    look(s.player, "Book")
    wrapped = []
    offers = [(dungeon, 125000) for dungeon in s.player.do("""
        local ids = {}
        for i, dungeon in ipairs(W.DUNGEONS) do ids[i] = dungeon.id end
        return table.concat(ids, ' ')
    """).split()]
    s.player.do(f"UI.Show('confirm', '{s.tank.key}')")
    for dungeon, price in [*offers, ("smcath", 4665500), (None, 125000)]:
        s.player.do(f"""
            local tank = W.Tank('{s.tank.key}')
            tank.prices = {{ rfc = 0, {dungeon or 'zf'} = {price} }}
            tank.dungeons, tank.low, tank.high = tank.prices, 27500, {price}
            ui.dungeon = {repr(dungeon) if dungeon else 'nil'}
            {CONFIRM}.update()
        """)
        lines = s.player.do(f"""
            local text = {CONFIRM}.headline
            return WrapCount(text:GetText(), text._font, text._fontSize, text:GetWidth())
        """)
        if lines > 1:
            wrapped.append(dungeon)
    s.same("the name of every dungeon stays on one line", wrapped, [])
    s.errors("headline")


def a_search_for_two_dungeons(s):
    tank_and_player(s)
    #                         Zul'Farrak 1g 50s, Stratholme: Live 8g            Stratholme: Undead 2g
    live, undead, zf = s.player.do("return W.Dungeon('stratl').code, W.Dungeon('stratu').code, W.Dungeon('zf').code")
    beacon = "D~1~open~WARRIOR~60~0~4~3~40~6000~5000~300~S~n~1~3~500~"
    hear(s.player, f"{beacon}046{zf},0m8{live}~~", "CHANNEL", "Ayla Reed")
    hear(s.player, f"{beacon}05k{undead}~~", "CHANNEL", "Borgut")
    look(s.player, "Book")
    s.player.do("ui.list = true UI.SetSearch('strat')")
    s.step(1)
    cards = s.player.do("""
        local out = {}
        for _, card in ipairs(UI.Screen('home').cards) do
            if card.tank then out[#out + 1] = card.tank.name .. ' ' .. card.value:GetText() end
        end
        return table.concat(out, ', ')
    """)
    s.same("only what was searched has a price, the cheaper first", cards, "Borgut 2g, Ayla Reed 8g")
    s.errors("search")


# ---------------------------------------------------------------------------------------------------------------------
# Players in line, and gear
# ---------------------------------------------------------------------------------------------------------------------
def a_player_in_line(s):
    tank_and_player(s)
    look(s.tank, "Tank")
    hear(s.tank, "R~1~77~zf~20000~MAGE~44~DAMAGER~3~0~287", "WHISPER", "Lumi Vale")
    s.step(1)
    s.check("the row says what they pay", "2g" in s.tank.ev(TANK + ".rows[1].what:GetText()"), s.tank.ev(TANK + ".rows[1].what:GetText()"))
    s.same("a group shows its leader's score", s.tank.ev(TANK + ".rows[1].gear:GetText()"), "GS 287")


def price_and_dungeon_of_a_row_fit(s):
    tank_and_player(s)
    look(s.tank, "Tank")
    cut = []
    ids = s.tank.do("local ids = {} for i, dungeon in ipairs(W.DUNGEONS) do ids[i] = dungeon.id end return table.concat(ids, ' ')").split()
    s.tank.do("local me = W.Char() me.price = 25000 for _, dungeon in ipairs(W.DUNGEONS) do me.dungeons[dungeon.id] = true end")
    for number, dungeon in enumerate(ids):
        hear(s.tank, f"R~1~{number}~{dungeon}~25000~WARLOCK~60~HEALER~1~0~612", "WHISPER", f"Seraphina {number}")
        s.tank.do("UI.RefreshNow()")
        room, text = s.tank.do(f"local what = {TANK}.rows[1].what return what:GetWidth(), what:GetText()")
        text = " · ".join(text.split(" · ")[:2])
        needed = s.tank.do(f"return W.Theme.MeasureText([[{text}]], 'caption', 'medium')")
        if needed > room + 1 or not text.startswith("2g 50s"):
            cut.append((text, round(needed), room))
        s.tank.do("W.Decline(W.queue[1].id)")
    s.same("price and dungeon can always be read", cut, [])
    s.errors("row text")


def two_gear_pages(s):
    tank_and_player(s)
    s.player.do("Wear('cloth')")
    s.tank.do("Wear('plate')")
    look(s.player, "Book")
    s.player.do(f"UI.ShowGear(ui.bodies.Book, W.Tank('{s.tank.key}')) UI.SelectTab('Party') UI.ShowGear(ui.bodies.Party)")
    s.step(4)
    s.same("the first page gets its answer too", s.player.ev("ui.bodies.Book.gearSheet.page.word:IsShown()"), False)

    for share, wanted in (("true", "This is what others see"), ("false", "Only you see this")):
        s.player.do(f"W.Set('shareGear', {share})")
        s.same(f"my own page with the switch at {share}", s.player.ev("ui.bodies.Party.gearSheet.card.sub:GetText()"), wanted)
    s.errors("gear pages")


def the_gear_tab(s):
    tank_and_player(s)
    s.player.do("Wear('cloth')")
    for client, tab in ((s.tank, "Tank"), (s.player, "Gear")):
        look(client, "Tank")
        s.same(f"the fourth tab of a {client.g.ME['class']}", client.ev("ui.tab"), tab)
    s.same("a mage has no Tank page", s.player.ev("UI.pages.Tank == nil and ui.bodies.Tank == nil"), True)
    page = "UI.pages.Gear.page"
    s.step(1)
    s.same("my own body", s.player.ev(page + ".figure.model._body"), "player")
    look(s.player, "Book")
    s.step(1)
    s.same("a hidden figure is empty, as in the game", s.player.ev(page + ".figure.model._body"), None)
    s.player.do("UI.Toggle(false)")
    s.step(1)
    look(s.player, "Gear")
    s.step(1)
    s.same("and filled again when the page comes back", s.player.ev(page + ".figure.model._body"), "player")
    s.same("three numbers: my score needs no second one", s.player.ev(page + ".top.cells[4].value:IsVisible()"), False)
    s.same("the switch on the page", s.player.ev("W.db.shareGear"), True)
    s.player.do("UI.pages.Gear.row.switch:Click()")
    s.same("is the one in the settings", s.player.ev("W.db.shareGear"), False)
    s.player.slash("tank")
    s.same("/tankme tank says who can", s.player.ev("ui.tab"), "Gear")
    s.player.slash("gear")
    s.tank.slash("gear")
    s.step(1)
    s.same("/tankme gear for a tank", s.tank.ev("ui.bodies.Tank.gearSheet.open"), True)
    s.errors("gear tab")


def the_figure(s):
    tank_and_player(s)
    s.player.do("Wear('cloth')")
    s.tank.do("Wear('plate') ME.sex = 3")
    look(s.player, "Book")
    s.player.do(f"UI.ShowGear(ui.bodies.Book, W.Tank('{s.tank.key}'))")
    page = "ui.bodies.Book.gearSheet.page"
    s.same("not while the page moves", s.player.ev(page + ".figure.model:IsShown()"), False)
    s.step(3)
    s.same("then it stands there", s.player.ev(page + ".figure.model:IsShown()"), True)
    s.same("somebody far away: their race and sex", s.player.ev(page + ".figure.model._body"), "race 2 1")
    worn = s.player.do(f"return table.concat({page}.figure.model._wears, ' ')").split()
    seen = s.player.do(f"local n = 0 for _, slot in ipairs({{ 1, 3, 5, 6, 7, 8, 9, 10, 15, 16, 17 }}) do if W.gear['{s.tank.key}'].pieces[slot] then n = n + 1 end end return n")
    s.same("in all their pieces, after the game loaded the body", len(worn), seen)

    for view, places in (("list", "rows"), ("look", "slots")):
        s.player.do(f"{page}.view:SetValue('{view}') W.db.gearView = '{view}' {page}:Fill()")
        wrong = s.player.do(f'''
            local bad, pieces = 0, W.gear['{s.tank.key}'].pieces
            for _, place in ipairs({page}.{places}) do
                if not place:IsVisible() or place.icon:IsShown() ~= (pieces[place.slot] ~= nil) then bad = bad + 1 end
            end
            return bad, #{page}.{places}
        ''')
        s.same(f"every place in the {view}", wrong, (0, 17))
    s.step(1)
    s.same("the figure is dressed when it comes back", s.player.do(f"return table.concat({page}.figure.model._wears, ' ')").split(), worn)

    s.player.do(f"NEAR = true set = nil W.gear['{s.tank.key}'].pieces[1] = nil {page}:Fill()")
    s.step(1)
    s.same("a piece less is seen", len(s.player.do(f"return table.concat({page}.figure.model._wears, ' ')").split()), seen - 1)
    set_group(s.player, [s.tank.name])
    s.player.do(f"W.gear['{s.tank.key}'].pieces[3] = nil {page}:Fill()")
    s.same("somebody of my group beside me: as they are", s.player.ev(page + ".figure.model._body"), "party1")

    s.player.do("ui.bodies.Book.gearSheet:Close()")
    s.same("gone as soon as the page goes", s.player.ev(page + ".figure.model:IsShown()"), False)
    s.errors("figure")


def a_body_that_loads_slowly(s):
    tank_and_player(s)
    s.tank.do("Wear('plate')")
    s.player.do(f"BODY_LOADS = 0.8 UI.Toggle(true) UI.SelectTab('Book') UI.ShowGear(ui.bodies.Book, W.Tank('{s.tank.key}'))")
    s.step(1)
    page = "ui.bodies.Book.gearSheet.page"
    s.player.do(f"W.gear['{s.tank.key}'].pieces[1] = nil {page}:Fill()")
    for _ in range(4):
        s.step(0.5)
    wears = s.player.do(f"return table.concat({page}.figure.model._wears, ' ')")
    s.check("two loads one after the other: it wears the pieces, not its own clothes", wears and "own" not in wears, str(wears))
    s.errors("slow body")


def one_thing_at_a_time(s):
    tank_and_player(s)
    look(s.tank, "Tank")
    s.tank.do("W.Char().setUp = true UI.RefreshNow()")
    for opened in ("OpenPrices", "OpenHow"):
        s.tank.do(f"UI.pages.Tank.{opened}()")
        s.step(1)
        s.tank.slash("gear")
        s.step(1)
        s.same(f"/tankme gear after {opened}", s.tank.do('''
            local other = 0
            for _, sheet in pairs(UI.pages.Tank.sheets) do if sheet.open then other = other + 1 end end
            return ui.bodies.Tank.gearSheet.open, other
        '''), (True, 0))
    s.tank.do("UI.OpenSettings()")
    s.step(1)
    s.check("the settings lie over the gear", s.tank.do('''
        local highest = 0
        local function look(frame)
            if frame.GetFrameLevel and frame:IsVisible() then highest = math.max(highest, frame:GetFrameLevel()) end
            for _, child in ipairs(frame._children or {}) do look(child) end
        end
        look(ui.bodies.Tank.gearSheet)
        for i = 1, #ALL do
            local settings = ALL[i]
            if settings._parent == ui.win and settings:IsVisible() and settings:GetFrameLevel() == ui.win:GetFrameLevel() + 70 then return settings:GetFrameLevel() > highest end
        end
    '''))
    s.tank.do("UI.CloseSettings(true)")
    s.tank.slash("tank")
    s.step(1)
    s.same("/tankme tank shows the tank page", s.tank.ev("ui.bodies.Tank.gearSheet.open and true or false"), False)

    look(s.player, "Book")
    s.player.do(f"UI.Show('confirm', '{s.tank.key}')")
    s.same("a tank's page has no settings button", s.player.ev("ui.gear:IsVisible()"), False)
    for tab in ("Gear", "Runs", "Party"):
        s.player.do(f"UI.SelectTab('{tab}')")
        s.same(f"but {tab} has", s.player.ev("ui.gear:IsVisible()"), True)
    for tab in ("Party", "Gear"):  # (the second time the list is the screen of the hidden Book tab already)
        s.player.do(f"UI.SelectTab('{tab}')")
        s.player.slash("zf")
        s.same(f"/tankme zf shows the tanks from {tab}", s.player.do("return ui.tab, ui.screen"), ("Book", "home"))
    s.errors("one at a time")


def words_on_a_light_look(s):
    tank_and_player(s)
    s.player.do("Wear('cloth') W.db.gearView = 'list'")
    look(s.player, "Gear")
    weak = []
    for theme in ("daylight", "parchment", "rose", "bulwark"):
        s.player.do(f"W.Set('theme', '{theme}') W.Theme.SetTheme('{theme}')")
        s.step(1)
        light = s.player.ev("W.Theme.IsLight()")
        for number in range(1, 18):
            shown = s.player.do(f'''
                local row = UI.pages.Gear.page.rows[{number}]
                if row and row.icon:IsShown() then return row.name:GetText(), row.name:GetTextColor() end
            ''')
            if shown and (max(shown[1:4]) > .75) == light:
                weak.append((theme, shown))
    s.same("names are dark on light and light on dark", weak, [])
    s.errors("light look")


def gear_without_a_figure(s):
    tank_and_player(s)
    s.player.do("Wear('cloth') local real = CreateFrame function CreateFrame(kind, ...) if kind == 'DressUpModel' then error('none here') end return real(kind, ...) end")
    s.tank.do("Wear('plate')")
    look(s.player, "Gear")
    s.step(1)
    s.same("the shield stands there", round(s.player.ev("UI.pages.Gear.page.figure.crest:GetAlpha()"), 1), 0.9)
    look(s.player, "Book")
    s.player.do(f"UI.ShowGear(ui.bodies.Book, W.Tank('{s.tank.key}'))")
    s.step(3)
    s.same("and the pieces are there all the same", s.player.ev("ui.bodies.Book.gearSheet.page.slots[1].icon:IsShown()"), True)
    s.errors("no figure")


def gear_that_is_not_there(s):
    tank_and_player(s)
    page = "ui.bodies.Book.gearSheet.page"
    look(s.player, "Book")
    clients, s.clients = s.clients, [s.player]
    s.player.do(f"UI.ShowGear(ui.bodies.Book, W.Tank('{s.tank.key}'))")

    def state():
        return s.player.do(f"return {page}.word:GetText(), {page}.again:IsShown(), {page}.view:IsShown(), {page}.figure.model:IsShown()")

    s.step(1)
    s.same("asking", state(), ("Asking Torvald what they wear...", False, False, False))
    s.step(13)
    s.same("no answer", state(), ("Torvald did not answer. They may be on a loading screen.", True, False, False))
    s.clients = clients
    s.tank.do("W.Set('shareGear', false)")
    s.player.do(f"{page}.again:Click()")
    s.same("asking again", state()[:2], ("Asking Torvald what they wear...", False))
    s.step(3)
    s.same("hidden", state(), ("Torvald keeps their gear to themselves.", False, False, False))
    s.errors("no gear")


STEPS = (
    escape_takes_typing_back,
    the_box_holds_a_price,
    tab_goes_to_a_box_that_can_be_seen,
    open_sheet_follows_the_automatic_price,
    open_sheet_grows_with_its_rows,
    prices_and_gold_have_room,
    headline_beside_the_price,
    a_search_for_two_dungeons,
    a_player_in_line,
    price_and_dungeon_of_a_row_fit,
    two_gear_pages,
    the_gear_tab,
    the_figure,
    a_body_that_loads_slowly,
    one_thing_at_a_time,
    words_on_a_light_look,
    gear_without_a_figure,
    gear_that_is_not_there,
)

if __name__ == "__main__":
    sys.exit(run("Pages that once showed something wrong.", STEPS))
