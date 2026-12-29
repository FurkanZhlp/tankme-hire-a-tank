"""Prices for each dungeon, automatic prices, gear scores and the gear page. GPL-3.0-only (see LICENSE).

    python tests/offers.py                            runs the checks
    python tests/offers.py --pictures DIR [NAME ...]  also paints the pages into DIR

Built like tests/flow.py: functions that follow each other, with the same Story.
"""
import sys

from client import Client
from flow import hear, run

PRICES = "UI.pages.Tank.sheets.prices"
CONFIRM = "UI.Screen('confirm')"


def close_sheets(client):
    client.do("for i = 1, 9 do local sheet = _G['TankMeHireSheet' .. i] if sheet and sheet.open then sheet:Close() end end")


def sent(story, sender, kind):
    """The messages of that kind the player sent so far."""
    return [text for name, text in story.log if name == sender.name and text.startswith(kind + "~")]


def type_price(tank, dungeon, text):
    """Types into the small box of a dungeon and leaves it."""
    tank.do(f"""
        for _, row in ipairs({PRICES}.rows) do
            if row.dungeon == '{dungeon}' then
                row.field.edit:SetFocus()
                row.field.edit:SetText('{text}')
                row.field.edit:ClearFocus()
            end
        end
    """)


def prices_of(client, tank, *dungeons):
    """What a player's list says that tank asks for these dungeons, in copper."""
    return [client.ev(f"W.tanks['{tank.key}'].prices.{dungeon}") for dungeon in dungeons]


# ---------------------------------------------------------------------------------------------------------------------
# Prices by hand
# ---------------------------------------------------------------------------------------------------------------------
def everybody_logs_in(s):
    s.player = s.join(Client("Mirelle Dawn", "MAGE", 46))
    s.tank = s.join(Client("Torvald Stone", "PALADIN", 60))
    s.warrior = s.join(Client("Ayla Reed", "WARRIOR", 60))
    s.druid = s.join(Client("Borgut", "DRUID", 58))
    for client, gear in ((s.player, "cloth"), (s.tank, "plate"), (s.warrior, "plate"), (s.druid, "cloth")):
        client.do(f"Wear('{gear}')")
        client.slash("")
    s.step(20)
    s.errors("start")


def one_price(s):
    tank = s.tank
    tank.do("""
        local me = W.Char()
        me.setUp, me.price = true, 20000
        me.dungeons = { ubrs = true, scholo = true, stratl = true, brd = true, zf = true, smcath = true }
        UI.SelectTab('Tank')
        UI.pages.Tank.OpenPrices()
    """)
    s.step(1)
    s.picture(tank, "70_prices_one")
    s.same("one price counts for every dungeon", tank.ev("W.MyPrices()"), (20000, 20000))


def a_price_for_each_dungeon(s):
    tank = s.tank
    tank.click(PRICES + ".mode.buttons[2]")
    s.step(1)
    type_price(tank, "ubrs", "9g")
    type_price(tank, "stratl", "7g 50s")
    type_price(tank, "zf", "1g 50s")
    type_price(tank, "brd", "6g")
    type_price(tank, "smcath", "free")
    type_price(tank, "scholo", "a lot")
    s.step(1)
    s.same("typed prices are kept", (tank.W.MyPrice("zf"), tank.W.MyPrice("brd")), (15000, 60000))
    s.same("free is a price", tank.ev("W.Char().prices.smcath"), 0)
    s.same("nonsense keeps the usual price", (tank.W.MyPrice("scholo"), tank.ev("W.Char().prices.scholo")), (20000, None))
    s.picture(tank, "71_prices_each")
    type_price(tank, "smcath", "")
    s.same("an empty box is the usual price again", tank.W.MyPrice("smcath"), 20000)
    type_price(tank, "smcath", "free")
    tank.do(PRICES + ":Close() W.OpenService()")
    s.step(5)
    s.errors("prices by hand")
    s.same("every dungeon arrives with its price", prices_of(s.player, tank, "zf", "brd", "smcath", "scholo"), [15000, 60000, 0, 20000])
    s.same("a dungeon they do not tank does not", prices_of(s.player, tank, "wc"), [None])


def player_sees_the_price_of_the_dungeon(s):
    player = s.player
    player.do("UI.SetSearch('')")
    s.step(1)
    s.picture(player, "72_list")
    player.do(f"UI.PickDungeon('zf') UI.Show('confirm', '{s.tank.key}')")
    s.step(1)
    s.same("the page shows the price of that dungeon", player.ev(CONFIRM + ".price:GetText()"), "1g 50s")
    s.picture(player, "73_confirm")
    player.do(CONFIRM + ".change:Click()")
    s.step(1)
    s.picture(player, "74_other_dungeon")
    close_sheets(player)
    s.step(1)
    s.errors("confirm")


# ---------------------------------------------------------------------------------------------------------------------
# Gear
# ---------------------------------------------------------------------------------------------------------------------
def scores(s):
    s.high, s.low = s.tank.W.MyGearScore(), s.player.W.MyGearScore()
    s.check("a set of level 60 dungeon plate scores near 600", 520 < s.high < 680, str(s.high))
    s.check("a few pieces score far less", 0 < s.low < 250, str(s.low))
    s.same("the score is on the tank's beacon", s.player.ev(f"W.tanks['{s.tank.key}'].gear"), s.high)


def player_looks_at_the_tanks_gear(s):
    player, tank = s.player, s.tank
    gear = f"W.gear['{tank.key}']"
    s.same("gear is asked for with a click only", len(sent(s, player, "G")), 0)
    player.do(CONFIRM + ".tough.cells[4]:Click()")
    s.step(4)
    s.same("one question", len(sent(s, player, "G")), 1)
    pieces = player.do(f"local n = 0 for _ in pairs({gear}.pieces) do n = n + 1 end return n")
    s.same("every piece arrives", pieces, 16)
    s.same("the enchant comes along", player.ev(gear + ".pieces[1].enchant"), 1503)
    s.same("the pieces give the score they told", player.ev(f"W.RateGear({gear}.pieces).score"), s.high)
    s.picture(player, "75_gear")
    s.check("the game's own tooltip shows the piece", str(player.g.TIP_LINK).startswith("item:"), str(player.g.TIP_LINK))
    player.do(f"W.AskGear('{tank.key}', 'Torvald Stone')")
    s.step(2)
    s.same("asked again soon: no new message", len(sent(s, player, "G")), 1)

    player.do("LOADING[12640] = true W.Fire('GEAR')")
    s.step(1)
    s.same("a piece that still loads is no error", player.ev(f"W.RateGear({gear}.pieces).loading"), True)
    player.do("LOADING = {} Fire('GET_ITEM_INFO_RECEIVED', 12640, true)")
    s.step(1)
    s.same("and shows when it has loaded", player.ev(f"W.RateGear({gear}.pieces).loading"), False)
    close_sheets(player)
    s.errors("the tank's gear")


def tank_looks_at_the_players_gear(s):
    player, tank = s.player, s.tank
    player.do(f"UI.PickDungeon('zf') W.Request('{tank.key}', 'zf', 'HEALER')")
    s.step(3)
    s.same("the request holds that dungeon's price and a score", tank.do("return W.queue[1].price, W.queue[1].gear"), (15000, s.low))
    s.picture(tank, "76_queue")
    tank.do("UI.pages.Tank.view.rows[1].look:Click()")
    s.step(4)
    s.same("the tank can look at the player's gear", tank.ev(f"W.gear['{player.key}'].state"), "have")
    s.picture(tank, "77_player_gear")
    close_sheets(tank)

    before = len(sent(s, player, "E"))
    s.warrior.do(f"W.AskGear('{player.key}', 'Mirelle Dawn')")
    s.step(14)
    s.same("a player does not answer a stranger", len(sent(s, player, "E")), before)
    s.same("who then knows there was no answer", s.warrior.ev(f"W.gear['{player.key}'].state"), "silent")
    player.do("W.CancelRide() W.DismissRide()")
    s.step(2)
    s.errors("the player's gear")


def gear_is_not_shown(s):
    player, tank = s.player, s.tank
    tank.do("W.Set('shareGear', false) W.SendBeacon()")
    s.step(3)
    s.same("hidden gear has no score", player.ev(f"W.tanks['{tank.key}'].gear"), 0)
    player.do(f"W.gear['{tank.key}'] = nil W.AskGear('{tank.key}', 'Torvald Stone')")
    s.step(3)
    s.same("and is not sent", player.ev(f"W.gear['{tank.key}'].state"), "hidden")
    tank.do("W.Set('shareGear', true)")
    s.errors("hidden gear")


# ---------------------------------------------------------------------------------------------------------------------
# Automatic prices
# ---------------------------------------------------------------------------------------------------------------------
def automatic_prices(s):
    tank = s.tank
    tank.do("UI.pages.Tank.OpenPrices()")
    tank.click(PRICES + ".mode.buttons[3]")
    s.step(1)
    fair = tank.W.MyPrice("brd")
    s.check("a longer, higher dungeon costs more", fair > tank.W.MyPrice("smcath") > 0)
    s.picture(tank, "78_prices_auto")
    tank.click(PRICES + ".auto.buttons[3]")
    s.check("High asks more than Fair", tank.W.MyPrice("brd") > fair)
    tank.click(PRICES + ".auto.buttons[1]")
    s.check("Low asks less than Fair", tank.W.MyPrice("brd") < fair)
    tank.click(PRICES + ".auto.buttons[2]")
    tank.do(PRICES + ":Close()")
    s.step(3)


def the_market_moves_them(s):
    player, tank = s.player, s.tank
    alone = tank.W.MyPrice("zf")
    s.same("the player hears the automatic price", prices_of(player, tank, "zf"), [alone])
    for client in (s.warrior, s.druid):
        client.do("""
            local me = W.Char()
            me.setUp, me.price, me.dungeons = true, 2000, { zf = true }
            W.OpenService()
        """)
    s.step(4)
    s.same("a new market does not move a fresh price", tank.W.MyPrice("zf"), alone)
    s.step(330)
    moved = tank.W.MyPrice("zf")
    s.check("others who ask little bring it down, not to nothing", alone * .7 <= moved < alone, f"{alone} -> {moved}")
    player.do("UI.Dismiss() ui.list = true UI.SetSearch('zf')")
    s.step(1)
    s.picture(player, "79_list_priced")
    s.errors("automatic prices")


def a_price_that_just_moved(s):
    tank = s.tank
    old = tank.W.MyPrice("zf")
    tank.do("for _, other in pairs(W.tanks) do other.prices.zf = 900000 end NOW = NOW + 301 W.Reprice()")
    s.check("the automatic price went up", tank.W.MyPrice("zf") > old)
    s.same("the price of a moment ago is honoured", tank.W.HonoursPrice("zf", old), True)
    s.same("any other is not", tank.W.HonoursPrice("zf", 100), False)
    tank.do("W.Reprice(true)")
    s.same("after a change by hand, only the new one", tank.W.HonoursPrice("zf", old), False)


# ---------------------------------------------------------------------------------------------------------------------
# Limits, and what strangers may send
# ---------------------------------------------------------------------------------------------------------------------
def the_longest_beacon(s):
    s.tank.do("""
        local me = W.Char()
        me.pricing, me.reserve, me.note = 'each', ('r'):rep(30), ('ö'):rep(20)
        me.runCount, me.starSum, me.starCount, me.style, me.full, me.quests = 99999, 50, 10, 'steady', true, true
        ME.hp, ME.armour = 99999, 99999
        for i, dungeon in ipairs(W.DUNGEONS) do
            me.dungeons[dungeon.id] = true
            me.prices[dungeon.id] = W.PRICE_MAX - i * 100
        end
        W.SendBeacon()
    """)
    s.step(3)
    longest = max(len(text.encode()) for _, text in s.log)
    s.check("the longest beacon fits into a message", longest <= 250, str(longest))
    wrong = s.player.do(f"""
        local wrong = 0
        for i, dungeon in ipairs(W.DUNGEONS) do
            if W.tanks['{s.tank.key}'].prices[dungeon.id] ~= W.PRICE_MAX - i * 100 then wrong = wrong + 1 end
        end
        return wrong
    """)
    s.same("and every price in it is right", wrong, 0)


NONSENSE = (
    "D~1~open", "D~1~open~WARRIOR~60~~~~~~~~~~~~~~~", "G~1", "E~1", "E~1~0~0", "E~1~1~1~1abc", "E~1~99~99~x",
    "D~1~open~WARRIOR~60~0~4~0~0~0~0~0~S~~1~3~nan~zzz,!!!AB,0000~~",
    "D~1~open~WARRIOR~60~0~4~0~0~0~0~0~S~~1~3~-5~" + "zzzA," * 40,
    "E~1~1~1~" + "1zzzzzzz.zz.zz;" * 14,
)
ODD_ANSWERS = ("E~1~1.5~2~x", "E~1~-1~2~x", "E~1~1~2~1abc.zzzzzzzzzzzzz.-1;;;.;j1;0", "E~1~2~2~" + "z" * 200)


def strangers_send_nonsense(s):
    for text in NONSENSE:
        for client in s.clients:
            hear(client, text, "WHISPER", "Stranger")
            hear(client, text, "CHANNEL", "Stranger")
    s.player.do("W.AskGear('stranger', 'Stranger')")
    for text in ODD_ANSWERS:
        hear(s.player, text, "WHISPER", "Stranger")
    s.step(2)
    s.errors("nonsense")
    s.same("an answer with odd pieces is still an answer", s.player.ev("W.gear.stranger.state"), "have")
    s.same("nobody keeps an answer they did not ask for", s.tank.ev("W.gear.stranger"), None)


def strangers_ask_all_at_once(s):
    before = len(sent(s, s.tank, "E"))
    for i in range(40):
        hear(s.tank, "G~1", "WHISPER", f"Stranger{i}")
    s.step(50)
    answers = len(sent(s, s.tank, "E")) - before
    s.check("a flood of questions gets few answers", 0 < answers <= 24, str(answers))
    s.errors("a flood")


STEPS = (
    everybody_logs_in,
    one_price,
    a_price_for_each_dungeon,
    player_sees_the_price_of_the_dungeon,
    scores,
    player_looks_at_the_tanks_gear,
    tank_looks_at_the_players_gear,
    gear_is_not_shown,
    automatic_prices,
    the_market_moves_them,
    a_price_that_just_moved,
    the_longest_beacon,
    strangers_send_nonsense,
    strangers_ask_all_at_once,
)

if __name__ == "__main__":
    sys.exit(run("Prices, automatic prices and gear.", STEPS))
