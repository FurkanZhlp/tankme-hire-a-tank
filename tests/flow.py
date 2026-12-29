"""Four simulated players go through whole bookings, and every page is looked at. GPL-3.0-only (see LICENSE).

    python tests/flow.py                              runs the checks
    python tests/flow.py --pictures DIR               also paints every page into DIR
    python tests/flow.py --pictures DIR 07_home ...   paints only the named pages

The story is told by the functions in STEPS, one after the other. They build on each other: a step finds the players as
the step before left them. To test something new, add checks to the step where it happens, or a new function to STEPS.

    s.player.click("UI.Screen('confirm').request")    presses a button (tests/client.py explains the names)
    s.step(1)                                         one second passes for everybody, messages arrive
    s.same("what must be true", got, wanted)          prints "ok" or "FAIL" with both values
    s.picture(s.player, "13_finding")                 hovers over everything and paints the page when asked to
    s.errors("request")                               fails when any player had a Lua error since the last call
"""
import argparse
import os
import sys
import traceback

from client import Client

QUARTER = .25  # seconds: messages between the players arrive this often


class Story:
    """The players, the messages between them, the checks and the pictures: what every step shares."""

    def __init__(self, folder=None, only=()):
        """folder: where pictures go, None for no pictures. only: the names of the pictures to paint, empty for all."""
        self.folder, self.only = folder, set(only)
        self.painted, self.failed = set(), []
        self.log = []  # every message sent so far: the name of the sender, the text
        self.realm = ""  # what the game writes behind the name of a sender, like "-Realm"
        # The first step fills these in
        self.clients = []
        self.player = None   # Mirelle Dawn, a mage who looks for a tank
        self.tank = None     # Torvald Stone, a paladin who tanks for her
        self.warrior = None  # Ayla Reed, tanks for free
        self.druid = None    # Borgut, tanks too

    def join(self, client):
        self.clients.append(client)
        return client

    # Time and messages -----------------------------------------------------------------------------------------------
    def step(self, seconds):
        """Lets time pass for everybody, at least a quarter of a second."""
        for _ in range(max(1, int(seconds / QUARTER))):
            for client in self.clients:
                client.tick(QUARTER)
            self.deliver()

    def deliver(self):
        """Carries the addon messages: a whisper to one player, a channel message to all others."""
        for sender in self.clients:
            messages = list(sender.g.SENT.values())
            sender.g.SENT = sender.lua.table()
            for message in messages:
                prefix, text, route, target = message.values()
                self.log.append((sender.name, text))
                for client in self.clients:
                    if client is sender or (route == "WHISPER" and target != client.name):
                        continue
                    client.g.Fire("CHAT_MSG_ADDON", prefix, text, route, sender.name + self.realm)

    def group(self, *members):
        """Puts these players into one group. Everybody else, or everybody without a name, is alone."""
        for client in self.clients:
            others = [member.name for member in members if member is not client] if client in members else []
            set_group(client, others)

    # Checks ----------------------------------------------------------------------------------------------------------
    def check(self, name, ok, more=""):
        """Prints the result of one check; more: what to know when it failed."""
        print(("ok   " if ok else "FAIL ") + name, "" if ok else more)
        if not ok:
            self.failed.append(name)

    def same(self, name, got, wanted):
        self.check(name, got == wanted, f"got {got!r}, wanted {wanted!r}")

    def errors(self, where, *clients):
        """Fails when a player had a Lua error since the last call. clients: only these, otherwise everybody."""
        for client in clients or self.clients:
            found = client.errors()
            if found:
                self.check(f"{where} ({client.name})", False, "\n".join(error[:700] for error in found[:4]))

    def note(self, *words):
        print("    ", *words)

    # Pages -----------------------------------------------------------------------------------------------------------
    def page(self):
        """The page of the Book tab the player sees: home, confirm, finding, found, done or sorry."""
        return self.player.ev("ui.screen")

    def ride(self):
        """How far the player's booking is."""
        return self.player.ev("W.ride.state")

    def picture(self, client, name):
        """Hovers over everything on the page, so tooltips are tested too, and paints it when asked to."""
        client.hover_everything()
        self.errors(f"hover on {name}", client)
        if self.folder is None or (self.only and name not in self.only):
            return
        cut = client.paint(os.path.join(self.folder, name + ".png"), scale=1.2)
        self.painted.add(name)
        if cut:
            self.note("cut on", name, sorted(set(cut)))


# ---------------------------------------------------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------------------------------------------------
BIG_BUTTON = "UI.pages.Tank.view.hero"  # the tank's: open, accept, invite, join or finish, whatever comes next


def set_group(client, others):
    """The names of the other members of a client's group, party1 first."""
    client.g.GROUP = client.lua.table_from(others)
    client.g.Fire("GROUP_ROSTER_UPDATE")


def said(client):
    """What a client wrote in chat, like "PARTY: Wait for mana, then we go on."."""
    return list(client.g.SAID.values())


def hear(client, text, route, sender):
    """An addon message from somebody outside the story."""
    client.g.Fire("CHAT_MSG_ADDON", "TANKMEHIRE", text, route, sender)


def open_as_tank(client, dungeons, price):
    """A tank with 34 runs behind them opens, without going through the pages."""
    client.do(f"""
        local me = W.Char()
        me.dungeons = {{}}
        for id in ("{dungeons}"):gmatch("%S+") do me.dungeons[id] = true end
        me.price, me.runCount, me.starSum, me.starCount = {price}, 34, 48, 10
        W.OpenService()
    """)


def card_of(tank):
    """The button of a tank on the player's list."""
    return f"""(function()
        for _, card in ipairs(UI.Screen('home').cards) do
            if card.tank and card.tank.key == '{tank.key}' then return card end
        end
    end)()"""


# ---------------------------------------------------------------------------------------------------------------------
# One player books one tank
# ---------------------------------------------------------------------------------------------------------------------
def everybody_logs_in(s):
    s.player = s.join(Client("Mirelle Dawn", "MAGE", 44, zone="Tanaris", map_id=1446, x=.42, y=.25))
    s.tank = s.join(Client("Torvald Stone", "PALADIN", 48))
    s.warrior = s.join(Client("Ayla Reed", "WARRIOR", 60))
    s.druid = s.join(Client("Borgut", "DRUID", 46))
    s.step(1)
    s.errors("login")
    for client, gear in ((s.player, "cloth"), (s.tank, "plate"), (s.warrior, "plate"), (s.druid, "cloth")):
        client.do(f"Wear('{gear}')")
        client.slash("")
    s.step(20)
    s.errors("open")
    s.check("channel joined", s.player.ev("W.Wire.Online()"))
    s.picture(s.player, "01_home_nobody")
    s.player.do("UI.SetSearch('')")
    s.step(1)
    s.picture(s.player, "02_list_empty")


def tank_opens(s):
    tank = s.tank
    tank.do("UI.SelectTab('Tank')")
    s.step(.5)
    s.picture(tank, "03_tank_welcome")
    tank.click("UI.pages.Tank.welcome.go")
    s.step(1)
    s.picture(tank, "04_tank_sheet")
    s.errors("welcome")

    tank.do("""
        local me = W.Char()
        me.dungeons = { zf = true, st = true, mara = true }
        me.price, me.note = 20000, 'smooth and patient'
    """)
    s.note("dungeon ids:", tank.do("""
        local ids = {}
        for i, dungeon in ipairs(W.DUNGEONS) do ids[i] = dungeon.id end
        return table.concat(ids, ' ')
    """))
    tank.do("TankMeHireSheet1:Close()")
    s.step(1)
    s.picture(tank, "05_tank_closed")

    tank.click(BIG_BUTTON)
    s.step(3)
    s.same("tank is open", tank.ev("W.TankState()"), "open")
    s.picture(tank, "06_tank_idle")
    s.errors("open shop")


def two_more_tanks_open(s):
    open_as_tank(s.warrior, "zf brd ubrs", price=0)
    open_as_tank(s.druid, "zf ulda", price=5000)
    s.step(3)
    s.same("player sees three tanks", s.player.ev("#W.TanksSorted()"), 3)


def player_looks_for_a_tank(s):
    player = s.player
    player.do("ui.list = false UI.Refresh()")
    s.step(1)
    s.picture(player, "07_home")
    player.click("UI.Screen('home').where.all")
    s.step(1)
    s.picture(player, "08_list")
    s.errors("list")
    player.do("UI.SetSearch('zf')")
    s.step(1)
    s.picture(player, "09_search")
    player.do("UI.SetSearch('qqq')")
    s.step(1)
    s.picture(player, "10_search_none")
    player.do("UI.SetSearch('zf')")
    s.step(.5)


def player_asks_the_tank(s):
    player, tank = s.player, s.tank
    player.click(card_of(tank))
    s.step(1)
    s.same("confirm page", s.page(), "confirm")
    s.picture(player, "11_confirm")
    s.errors("confirm")
    player.do("UI.DungeonSheet(ui.bodies.Book, 'Where they tank', W.DUNGEONS, function() end)")
    s.step(1)
    s.picture(player, "12_dungeon_sheet")
    player.do("ui.bodies.Book.dungeonSheet:Close()")
    s.step(.5)
    s.errors("sheet")

    player.click("UI.Screen('confirm').request")
    s.step(.75)
    s.same("finding page", s.page(), "finding")
    s.picture(player, "13_finding")
    s.step(1)
    s.same("tank got it", tank.ev("W.QueueCount('waiting')"), 1)
    s.picture(tank, "14_tank_request")
    s.errors("request")


def tank_accepts_and_invites(s):
    player, tank = s.player, s.tank
    tank.click(BIG_BUTTON)
    s.step(1.5)
    s.same("accepted", s.ride(), "accepted")
    s.same("run page", s.page(), "found")
    s.picture(player, "15_accepted")
    s.picture(tank, "16_tank_invite")

    tank.click(BIG_BUTTON)
    s.same("tank invited", tank.g.INVITED, "Mirelle Dawn")
    player.do("POPUP = { which = 'PARTY_INVITE' }")
    player.g.Fire("PARTY_INVITE_REQUEST", "Torvald Stone")
    s.step(1)
    s.same("invited", s.ride(), "invited")
    s.picture(player, "17_invited")
    s.picture(tank, "18_tank_wait")
    player.click("UI.Screen('found').action")
    s.same("invite accepted by a click", player.g.ACCEPTED, True)
    s.same("the game's box is closed without turning it down", (player.g.POPUP, player.g.DECLINED), (None, None))

    tank.g.ME.leader = True
    s.group(player, tank)
    s.step(2)
    s.same("grouped", s.ride(), "ingroup")
    s.picture(player, "19_grouped")
    s.picture(tank, "20_tank_grouped")


def player_looks_at_home_meanwhile(s):
    player = s.player
    player.do("UI.Show('home')")
    s.step(1)
    s.same("home while booked stays", s.page(), "home")
    s.picture(player, "21_home_live")
    player.click("ui.phone.island")
    s.step(1)
    s.same("pill opens the run", s.page(), "found")


def they_run_the_dungeon(s):
    player, tank = s.player, s.tank
    for client in (player, tank):
        client.g.ME.inside = True
        client.g.Fire("PLAYER_ENTERING_WORLD", False, False)
    s.step(4)
    s.same("inside", s.ride(), "inside")
    s.step(20)
    s.picture(player, "22_inside")
    s.picture(tank, "23_tank_inside")
    s.errors("inside")

    tank.click(BIG_BUTTON)
    s.step(3)
    s.same("done", s.ride(), "done")
    s.picture(player, "24_done")
    s.same("tank logged one run", (tank.ev("W.Char().runCount"), tank.ev("#W.Char().log")), (1, 1))
    player.click("UI.Screen('done').stars[5]")
    s.step(1.5)
    s.same("tank got the stars", tank.ev("W.Char().starSum"), 5)
    s.picture(player, "25_rated")
    s.picture(tank, "26_tank_after")
    s.errors("done")


def player_goes_home(s):
    player = s.player
    for client in (player, s.tank):
        client.g.ME.inside = False
    s.group()
    player.click("UI.Screen('done').done")
    s.step(2)
    s.same("back home", (s.page(), player.ev("W.ride")), ("home", None))
    player.do("UI.SelectTab('Runs')")
    s.step(2)
    s.picture(player, "27_runs")
    s.same("run saved with stars", player.ev("W.db.runs[1].stars"), 5)


# ---------------------------------------------------------------------------------------------------------------------
# Bookings that come to nothing
# ---------------------------------------------------------------------------------------------------------------------
def tank_declines_then_stays_silent(s):
    player, warrior = s.player, s.warrior
    player.do(f"W.Request('{warrior.key}', 'zf', 'HEALER')")
    s.step(2)
    warrior.do("W.Decline(W.queue[1].id)")
    s.step(2)
    s.same("declined", s.ride(), "declined")
    s.picture(player, "28_declined")
    s.errors("declined")
    player.do("UI.Dismiss()")
    s.step(1)

    s.same("second request to the same tank", player.ev(f"W.Request('{warrior.key}', 'zf')"), True)
    s.step(67)
    s.same("no answer", s.ride(), "timeout")
    s.picture(player, "29_timeout")
    s.same("tank's queue is empty again", warrior.ev("W.QueueCount()"), 0)
    player.do("UI.Dismiss()")
    s.step(1)


def an_old_price_is_not_booked(s):
    player, warrior = s.player, s.warrior
    warrior.do("W.Char().price = 70000")  # (the player still sees the old price)
    player.do(f"W.Request('{warrior.key}', 'zf')")
    s.step(2)
    s.same("an old price is refused", player.ev("W.ride.why"), "price")
    warrior.do("W.Char().price = 0 W.SendBeacon()")
    player.do("UI.Dismiss()")
    s.step(1)


# ---------------------------------------------------------------------------------------------------------------------
# A group books a tank: its leader sends the invite
# ---------------------------------------------------------------------------------------------------------------------
def group_leader_books(s):
    player, tank = s.player, s.tank
    player.g.ME.leader = True
    set_group(player, ["Zed", "Mira"])
    s.step(1)
    player.do(f"UI.PickDungeon('zf') UI.Show('confirm', '{tank.key}')")
    s.step(1)
    s.picture(player, "30_confirm_group")
    player.click("UI.Screen('confirm').request")
    s.step(1)
    tank.do("W.Accept(W.queue[1].id)")
    s.step(2)
    s.picture(player, "31_group_accepted")
    s.picture(tank, "32_tank_group_wait")

    player.click("UI.Screen('found').action")
    s.same("leader invites the tank", player.g.INVITED, "Torvald Stone")
    tank.g.Fire("PARTY_INVITE_REQUEST", "Mirelle Dawn")
    s.step(1)
    s.same("tank's button joins", tank.ev("W.TankPlan().act"), "join")
    tank.click(BIG_BUTTON)
    s.same("tank accepted the invite", tank.g.ACCEPTED, True)

    player.click("UI.Screen('found').cancel")
    s.step(2)
    s.same("cancel clears the tank's queue", tank.ev("W.QueueCount()"), 0)
    s.errors("group")
    set_group(player, [])


# ---------------------------------------------------------------------------------------------------------------------
# The queue, broken messages and the watch
# ---------------------------------------------------------------------------------------------------------------------
WAITING = (  # name, class, level, role, size of the group, gear score
    ("Dorn", "ROGUE", 43, "DAMAGER", 1, 318),
    ("Lumi Vale", "PRIEST", 44, "HEALER", 1, 402),
    ("Krag", "ROGUE", 45, "DAMAGER", 3, 287),
    ("Selwyn Ash", "ROGUE", 46, "DAMAGER", 1, 0),
)
BROKEN = (  # text, route
    ("R~1~~", "WHISPER"),
    ("D~1~open~x~~~zzz~~~~~", "CHANNEL"),
    ("D~1~open~WARRIOR~60~~~~~~~~~~nan~0~-1~zzz,!!!AB,0000~~", "CHANNEL"),
    ("junk", "CHANNEL"),
)


def players_wait_in_line(s):
    tank = s.tank
    for i, (name, cls, level, role, size, gear) in enumerate(WAITING):
        hear(tank, f"R~1~{i}9~zf~20000~{cls}~{level}~{role}~{size}~0~{gear}", "WHISPER", name)
    s.step(1)
    s.picture(tank, "33_tank_queue")
    tank.click("UI.pages.Tank.view.ad")
    s.check("the advert is for the LookingForGroup channel", str(tank.g.OPENCHAT).startswith("/4 Tank LFG: "), str(tank.g.OPENCHAT))
    s.same("a group shows its leader's gear score", tank.ev("UI.pages.Tank.view.rows[3].score"), 287)
    s.errors("queue")


def broken_messages_arrive(s):
    for text, route in BROKEN:
        hear(s.tank, text, route, "Bad")
    s.step(1)
    s.errors("junk messages")


def player_watches_a_dungeon(s):
    player, druid = s.player, s.druid
    player.do("W.ride = nil UI.ToggleWatch('ulda')")
    druid.do("W.CloseService()")
    s.step(2)
    s.same("closed tank is gone", player.ev("#W.TanksSorted()"), 2)
    druid.do("W.OpenService()")
    s.step(3)
    s.check("watch told once", player.ev("next(W.db.watch) == nil"))


# ---------------------------------------------------------------------------------------------------------------------
# What a tank shows of themselves
# ---------------------------------------------------------------------------------------------------------------------
def tank_shows_numbers(s):
    player, tank = s.player, s.tank
    tank.do("W.queue, W.ride, W.run, W.lastRun = {}, nil, nil, nil")
    tank.do("""
        ME.hp, ME.armour, ME.shield, ME.form = 8420, 7135, true, 2
        local me = W.Char()
        me.runCount, me.style, me.reserve, me.full = 23, 'fast', 'Sul Hammer', true
        W.SendBeacon()
    """)
    s.step(2)
    seen = player.do(f"""
        local t = W.Tank('{tank.key}')
        local full, healer = tostring(t.traits.full), tostring(t.healer)
        return table.concat({{ t.hp, t.armour, t.defence, tostring(t.style), t.reserve, full, healer, t.dps }}, ' ')
    """)
    s.same("the beacon carries the tank's numbers", seen, "8420 7135 340 fast Sul Hammer true true 3")

    player.do(f"""
        UI.SelectTab('Book')
        W.db.role = 'DAMAGER'
        UI.PickDungeon('zf')
        UI.Show('confirm', '{tank.key}')
    """)
    s.step(1)
    s.picture(player, "50_confirm_profile")
    s.errors("confirm profile")

    tank.do("UI.SelectTab('Tank')")
    s.step(1)
    tank.do("UI.pages.Tank.OpenHow()")
    s.step(1)
    s.picture(tank, "51_how_you_tank")
    tank.do("UI.pages.Tank.sheets.how:Close()")
    s.step(1)
    s.errors("tank sheet")


# ---------------------------------------------------------------------------------------------------------------------
# The Party tab, inside a dungeon
# ---------------------------------------------------------------------------------------------------------------------
def party_page_alone(s):
    s.tank.do("UI.SelectTab('Party')")
    s.step(1)
    s.picture(s.tank, "52_party_alone")
    s.errors("party alone")


def party_enters_a_dungeon(s):
    tank = s.tank
    tank.do("""
        PEOPLE = {
            ['Mirelle Dawn'] = { class = 'MAGE', role = 'DAMAGER', hp = 92, threat = 3 },
            ['Lumi Vale'] = { class = 'PRIEST', role = 'HEALER', hp = 100, mana = 28 },
            Dorn = { class = 'ROGUE', hp = 40 },
            Krag = { class = 'HUNTER', hp = 0, dead = true },
        }
        ME.leader = true
    """)
    set_group(tank, ["Mirelle Dawn", "Lumi Vale", "Dorn", "Krag"])
    tank.do("ME.inside, ME.instance, ME.instanceID = true, \"Zul'Farrak\", 209")
    s.step(75)
    s.same("the run counts a death once", tank.ev("W.run.deaths"), 1)
    s.same("the dungeon is read from the game", tank.ev("W.GroupDungeon()"), "zf")
    places = tank.do("""
        local names = {}
        for i, slot in ipairs(UI.pages.Party.slots) do names[i] = slot.member and slot.member.name or '-' end
        return table.concat(names, ',')
    """)
    tank_first_healer_last = places.startswith("Torvald Stone,") and places.endswith(",Lumi Vale")
    s.check("everyone has a place", tank_first_healer_last and "-" not in places, places)


def ready_check(s):
    tank = s.tank
    tank.click("UI.pages.Party.check")
    s.same("ready check asked", tank.g.CHECKED, True)
    tank.g.Fire("READY_CHECK", "Torvald Stone")
    tank.g.Fire("READY_CHECK_CONFIRM", "party2", True)
    tank.g.Fire("READY_CHECK_CONFIRM", "party3", False)
    s.step(.5)
    s.picture(tank, "53_party")
    s.errors("party")
    tank.do("UI.pages.Party.clip:To(400)")
    s.step(2)
    s.picture(tank, "54_party_notes")
    tank.do("UI.pages.Party.clip:To(0)")
    tank.g.Fire("READY_CHECK_FINISHED")
    s.step(8)
    s.check("the answers go away", tank.ev("next(W.ready) == nil"))


def pull_timer(s):
    tank = s.tank
    tank.click("UI.pages.Party.pulls[1]")
    s.step(1)
    s.same("pull timer", tank.g.COUNTED, 5)
    s.picture(tank, "55_party_pull")
    tank.click("UI.pages.Party.pulls[1]")
    s.same("pull stopped", tank.g.COUNTED, 0)


def calls_and_roles(s):
    tank = s.tank
    tank.do("UI.Command('say', W.CALLS[1][2])")
    s.same("a call in party chat", said(tank), ["PARTY: Wait for mana, then we go on."])
    tank.do("W.CycleRole(W.Key('Dorn'))")
    s.same("a click changes the role", tank.ev("W.RoleOf(W.Key('Dorn'))"), "HEALER")
    tank.do("W.roles = {}")
    wants_healer, damage_places = tank.ev("W.Needs()")
    s.same("needs with a healer in", (wants_healer, damage_places), (False, 0))


def tank_forgot_something(s):
    tank = s.tank
    tank.do("ME.shield, ME.form, ME.wear = false, 1, 20")  # no shield, worn gear
    s.step(2)
    s.picture(tank, "56_party_warn")


def notes_of_another_dungeon(s):
    tank = s.tank
    tank.do("UI.pages.Party.other:Click()")
    s.step(1)
    s.picture(tank, "57_notes_sheet")
    tank.do("ui.bodies.Party.dungeonSheet.rows[1]:Click()")
    s.step(1)
    s.same("other notes", tank.ev("UI.pages.Party.about"), "rfc")
    s.errors("notes")


def typed_commands(s):
    tank = s.tank
    tank.slash("ready")
    tank.slash("pull 8")
    s.same("typed pull", tank.g.COUNTED, 8)
    tank.do("W.pullAt = nil")


def party_leaves(s):
    tank = s.tank
    tank.g.ME.inside = False
    set_group(tank, [])
    s.step(260)
    s.check("the run ends", tank.ev("W.run == nil and W.lastRun ~= nil"))
    s.errors("run over")
    tank.do("ME.shield, ME.form, ME.wear = true, 2, 84")


# ---------------------------------------------------------------------------------------------------------------------
# Public chat: players without the addon
# ---------------------------------------------------------------------------------------------------------------------
CHAT_LINES = (  # what somebody writes, how the addon reads it: a group that needs a tank, a tank, or None
    ("LF1M tank ZF", ("group", "zf")),
    ("LF1M any tank available for ZF?", ("group", "zf")),
    ("need a good tank here BRD", ("group", "brd")),
    ("LF healer and tank here for ZF", ("group", "zf")),
    ("LF1M ZF, need any tank available", ("group", "zf")),
    ("ZF 4/5 need last tank here pst", ("group", "zf")),
    ("LF ZF group, good tank here", ("tank", "zf")),
    ("LF Tank for |cffffffff|Hquest:1|h[Zul'Farrak]|h|r then go", ("group", "zf")),
    ("Tank LFG Mara or ST", ("tank", "mara")),
    ("prot warrior LFG brd", ("tank", "brd")),
    ("need tank and healer for SM Cath", ("group", "smcath")),
    ("WTS [Thunderfury] tank sword", None),
    ("LFM DM east need tank", ("group", "dme")),
    ("LFM Strat UD last spot tank", ("group", "stratu")),
    ("anyone selling tankards in org", None),
    ("LF2M dps ulda", None),
    ("Tank and healer LF dps for scholo", None),
    ("need tank LFM ZF", ("group", "zf")),
    ("LF tank LFM BRD", ("group", "brd")),
    ("need tank lf2m zf", ("group", "zf")),
    ("looking for tank, lfm zf", ("group", "zf")),
    ("tank lfm dps zf", ("tank", "zf")),
    ("Tank looking for group, brd", ("tank", "brd")),
    ("need a zf group, I can tank", ("tank", "zf")),
    ("looking for zf group as tank", ("tank", "zf")),
    ("LF healer for ZF, tank here", ("tank", "zf")),
    ("LFM ZF, tank here", ("tank", "zf")),
    ("need heals for BRD, tank here", ("tank", "brd")),
    ("LF group BRD, prot tank available", ("tank", "brd")),
    ("need tank here, zf", ("group", "zf")),
)
HEARD = (  # text, name
    ("LF1M tank ZF, summons up!", "Gorrak"),
    ("need tank for Mara princess run", "Selwyn Ash"),
    ("Tank LFG zf, lvl 50 warrior", "Brann Oak"),
)


def public_chat_is_read(s):
    for text, wanted in CHAT_LINES:
        s.same("chat: " + text, s.tank.W.ReadChat(text), wanted)


def groups_in_public_chat(s):
    player, tank = s.player, s.tank
    for client in (player, tank):
        for text, name in HEARD:
            client.g.Fire("CHAT_MSG_CHANNEL", text, name)
    tank.do("UI.SelectTab('Tank')")
    s.step(1)
    s.picture(tank, "58_tank_chat")
    s.same("two groups heard", tank.ev("#W.Heard('group', W.Char().dungeons)"), 2)

    tank.do("UI.pages.Tank.view.askedRows[1].button:Click()")
    whisper = tank.g.OPENCHAT
    s.note("whisper:", whisper)
    nothing_sent = len(said(tank)) == 1  # (only the call from calls_and_roles)
    s.check("the whisper is only filled in", whisper.startswith("/w ") and nothing_sent, f"{whisper} {said(tank)}")

    player.do("UI.Show('home') ui.list = true UI.SetSearch('zf')")
    s.step(1)
    s.picture(player, "59_list_chat")
    s.errors("chat")


# ---------------------------------------------------------------------------------------------------------------------
# Settings, looks and the closed window
# ---------------------------------------------------------------------------------------------------------------------
PAINTED_LOOKS = {
    "warlord", "crusader", "wildheart", "classic", "daylight", "ember", "molten", "frost", "arcane_plasma",
}


def settings(s):
    player = s.player
    player.do("UI.OpenSettings()")
    s.step(1)
    s.picture(player, "34_settings")
    player.do("W.Set('reduceMotion', true)")
    s.step(1)
    player.do("W.Set('reduceMotion', false)")
    player.do("W.Set('scale', 0.8)")
    s.step(1)
    player.do("W.Set('scale', 1)")
    s.errors("settings")
    player.do("UI.CloseSettings()")


def every_look(s):
    player = s.player
    player.do("UI.Show('home')")
    player.do("ui.list = true UI.SetSearch('zf')")
    looks = list(player.W.Theme.THEMES.keys())
    for look in looks:
        player.do(f"W.Theme.SetTheme('{look}')")
        s.step(.5)
        s.errors("theme " + look)
        if look in PAINTED_LOOKS:
            s.picture(player, "40_theme_" + look)
    s.note("looks tried:", len(looks))
    player.do("W.Theme.SetTheme('bulwark')")


def five_minutes_with_the_window_closed(s):
    for client in s.clients:
        client.slash("")
        if client.ev("UI.IsShown()"):
            client.slash("")
    s.step(300)
    s.errors("five minutes hidden")
    names = [name for name in s.player.g.keys() if isinstance(name, str) and "tankme" in name.lower()]
    s.note("globals:", *sorted(names))


STEPS = (
    everybody_logs_in,
    tank_opens,
    two_more_tanks_open,
    player_looks_for_a_tank,
    player_asks_the_tank,
    tank_accepts_and_invites,
    player_looks_at_home_meanwhile,
    they_run_the_dungeon,
    player_goes_home,
    tank_declines_then_stays_silent,
    an_old_price_is_not_booked,
    group_leader_books,
    players_wait_in_line,
    broken_messages_arrive,
    player_watches_a_dungeon,
    tank_shows_numbers,
    party_page_alone,
    party_enters_a_dungeon,
    ready_check,
    pull_timer,
    calls_and_roles,
    tank_forgot_something,
    notes_of_another_dungeon,
    typed_commands,
    party_leaves,
    public_chat_is_read,
    groups_in_public_chat,
    settings,
    every_look,
    five_minutes_with_the_window_closed,
)


def tell(story, steps):
    """Runs the steps. One that breaks off ends the story, because the next ones build on it."""
    for step in steps:
        try:
            step(story)
        except Exception:
            story.check(f"the step {step.__name__} breaks off", False, "\n" + traceback.format_exc())
            story.errors("before that")
            return
    unknown = story.only - story.painted
    if unknown:
        story.check("every picture asked for exists", False, "there is no " + ", ".join(sorted(unknown)))


def run(what, steps):
    """The command line of a test that is told in steps; returns the exit code."""
    parser = argparse.ArgumentParser(description=what)
    parser.add_argument(
        "--pictures", nargs="+", metavar=("DIR", "NAME"),
        help="paint every page, or only the named ones (like 07_home), into this folder")
    folder, *names = parser.parse_args().pictures or [None]
    sys.stdout.reconfigure(errors="backslashreplace")

    if folder:
        os.makedirs(folder, exist_ok=True)
    story = Story(folder, names)
    tell(story, steps)
    print("RESULT:", f"{len(story.failed)} failed: {story.failed}" if story.failed else "all good")
    return 1 if story.failed else 0


if __name__ == "__main__":
    sys.exit(run("Four simulated players go through whole bookings.", STEPS))
