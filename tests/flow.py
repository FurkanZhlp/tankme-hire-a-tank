"""A tank and players meet, from the first switch to the group, and every page is looked at. GPL-3.0-only (see LICENSE).

    python tests/flow.py                              runs the checks
    python tests/flow.py --pictures DIR               also paints every page into DIR
    python tests/flow.py --pictures DIR 04_list ...   paints only the named pages

The story is told by the functions in STEPS, one after the other. They build on each other: a step finds the players as
the step before left them. To test something new, add checks to the step where it happens, or a new function to STEPS.

    s.player.click(go(s.player, "Find", s.tank))      presses a button (tests/client.py explains the names)
    s.step(1)                                         one second passes for everybody, messages arrive
    s.same("what must be true", got, wanted)          prints "ok" or "FAIL" with both values
    s.picture(s.player, "04_list")                    hovers over everything and paints the page when asked to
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
        self.log = []  # every message sent so far: the name of the sender, the text, the way, who it was for
        self.realm = ""  # what the game writes behind the name of a sender, like "-Realm"
        # The first step fills these in
        self.clients = []
        self.player = None   # Mirelle Dawn, a mage who looks for a tank
        self.tank = None     # Torvald Stone, a paladin who tanks for her
        self.warrior = None  # Ayla Reed, tanks too
        self.druid = None    # Borgut, leads a group later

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
        """Carries the addon messages the way the game does: a whisper to one player, wherever they are; a channel
        message to everybody in the same copy of the channel; guild and group messages to their members."""
        for sender in list(self.clients):
            messages = list(sender.g.SENT.values())
            sender.g.SENT = sender.lua.table()
            for message in messages:
                prefix, text, route, target = message.values()
                self.log.append((sender.name, text, route, target))
                heard = [client for client in self.clients if self.hears(client, sender, route, target)]
                for client in heard:
                    client.g.Fire("CHAT_MSG_ADDON", prefix, text, route, sender.name + self.realm)
                if route == "WHISPER" and not heard:
                    sender.g.SystemLine(f"No player named '{target}' is currently playing.")

    @staticmethod
    def hears(client, sender, route, target):
        if route == "WHISPER":
            return client.name.lower() == target.lower()
        if route == "CHANNEL":
            return sender.g.IN[target] is not None and client.g.IN[target] == sender.g.IN[target]
        if route == "GUILD":
            return sender.g.ME.guild is not None and client.g.ME.guild == sender.g.ME.guild
        return client is sender or client.name in list(sender.g.GROUP.values())

    def group(self, *members):
        """Puts these players into one group, the first one leads it. Everybody else, or everybody without a name, is alone."""
        for client in self.clients:
            others = [member.name for member in members if member is not client] if client in members else []
            client.g.ME.leader = bool(members) and client is members[0]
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
    def picture(self, client, name):
        """Hovers over everything on the page, so tooltips are tested too, and paints it when asked to."""
        client.hover_everything()
        self.errors(f"hover on {name}", client)
        if self.folder is None or (self.only and name not in self.only):
            return
        cut = client.paint(os.path.join(self.folder, name + ".png"), scale=1.2)
        self.painted.add(name)
        if cut:
            self.check(f"everything fits on {name}", False, sorted(set(cut)))


# ---------------------------------------------------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------------------------------------------------
def set_group(client, others):
    """The names of the other members of a client's group, party1 first."""
    client.g.GROUP = client.lua.table_from(others)
    client.g.Fire("GROUP_ROSTER_UPDATE")


def hear(client, text, route, sender):
    """An addon message from somebody outside the story."""
    client.g.Fire("CHAT_MSG_ADDON", "TANKMEHIRE", text, route, sender)


def row(tab, name):
    """The row of a player on a page's list."""
    return f"""(function()
        for _, r in ipairs(UI.pages.{tab}.list.rows) do if r:IsShown() and r.what.name == '{name}' then return r end end
    end)()"""


def go(tab, name):
    """The button of a player's row."""
    return row(tab, name) + ".go"


def line(client, tab, name):
    """What a player's row says, None without one."""
    return client.do(f"local r = {row(tab, name)} return r and r.line:GetText()")


def label(client, tab, name):
    """The word on the button of a player's row."""
    return client.do(f"local r = {row(tab, name)} return r and r.go:IsShown() and r.go.label:GetText() or nil")


def rows(client, tab):
    """The names on a page's list, from the top."""
    return list(client.do(f"""
        local names = {{}}
        for _, r in ipairs(UI.pages.{tab}.list.rows) do if r:IsShown() then names[#names + 1] = r.what.name end end
        return names
    """).values())


def tanks(client):
    """The tanks a player's addon knows."""
    return sorted(client.ev("W.TanksSorted()")[i].name for i in range(1, client.ev("#W.TanksSorted()") + 1))


# ---------------------------------------------------------------------------------------------------------------------
# The story
# ---------------------------------------------------------------------------------------------------------------------
def everybody_logs_in(s):
    s.player = s.join(Client("Mirelle Dawn", "MAGE", 44))
    s.tank = s.join(Client("Torvald Stone", "PALADIN", 48))
    s.warrior = s.join(Client("Ayla Reed", "WARRIOR", 60))
    s.druid = s.join(Client("Borgut", "DRUID", 46))
    s.step(1)
    s.errors("login")
    for client in s.clients:
        client.slash("")
    s.step(20)
    s.errors("open")
    s.check("channel joined", s.player.ev("W.Wire.Online()"))
    s.picture(s.player, "01_nobody")
    s.player.do("UI.SelectTab('Tank')")
    s.step(1)
    s.picture(s.player, "02_no_tank_class")
    s.player.do("UI.SelectTab('Find')")


def tank_switches_on(s):
    tank = s.tank
    tank.slash("tank")
    s.step(1)
    s.picture(tank, "03_tank_off")
    tank.type("UI.pages.Tank.note", "Chill runs, any dungeon")
    tank.click("UI.pages.Tank.hero")
    s.step(3)
    s.same("tank is open", tank.ev("W.TankState()"), "open")
    s.check("the switch is on", tank.ev("UI.pages.Tank.hero.switch.on"))
    s.same("the player sees the tank", rows(s.player, "Find"), ["Torvald Stone"])
    s.same("and the note", s.player.do(f"return {row('Find', 'Torvald Stone')}.words:GetText()"), "Chill runs, any dungeon")
    s.errors("switch on")


def two_more_tanks(s):
    for client in (s.warrior, s.druid):
        client.slash("tank")
        client.click("UI.pages.Tank.hero.switch")
    s.step(3)
    s.same("three tanks, the nearest level first", rows(s.player, "Find"), ["Borgut", "Torvald Stone", "Ayla Reed"])
    s.picture(s.player, "04_list")


def player_asks(s):
    player, tank = s.player, s.tank
    player.type("UI.pages.Find.want", "Zul'Farrak, 2 quests")
    for name in ("Torvald Stone", "Borgut"):
        player.click(go("Find", name))
    s.same("asking", player.ev(f"W.asks['{tank.key}'].state"), "asking")
    s.step(1)
    s.same("the tank has it", player.ev(f"W.asks['{tank.key}'].state"), "got")
    s.same("the row says so", line(player, "Find", "Torvald Stone"), "They have your request")
    s.same("one player waits", tank.ev("W.Waiting()"), 1)
    s.same("with her words", tank.ev("W.queue[1].note"), "Zul'Farrak, 2 quests")
    s.picture(player, "05_asking")
    s.picture(tank, "06_tank_wanted")
    s.errors("request")


def tank_accepts(s):
    player, tank = s.player, s.tank
    tank.click(go("Tank", "Mirelle Dawn"))
    s.same("the invite goes out with the yes", tank.g.INVITED, "Mirelle Dawn")
    s.step(1)
    s.same("the player hears yes", player.ev(f"W.asks['{tank.key}'].state"), "yes")
    s.picture(player, "07_yes")
    s.picture(tank, "08_tank_accepted")
    s.group(tank, player)
    s.step(1)
    s.same("together", line(player, "Find", "Torvald Stone"), "Paladin 48 · in your group")
    s.same("nobody waits for the tank any more", tank.ev("#W.queue"), 0)
    s.same("the other tank is free again", s.druid.ev("#W.queue"), 0)
    s.step(3)
    s.same("one in the group, still open", tank.ev("W.TankState()"), "open")
    s.same("others see the group", s.warrior.ev(f"W.tanks['{tank.key}'].size"), 2)
    s.picture(player, "09_together")
    s.errors("together")


def group_is_full(s):
    for client in (s.player, s.tank):
        client.g.GROUP = client.lua.table_from([other for other in ("Mirelle Dawn", "Torvald Stone", "Una", "Dorn", "Peli") if other != client.name])
        client.g.Fire("GROUP_ROSTER_UPDATE")
    s.step(4)
    s.same("a full group is busy", s.tank.ev("W.TankState()"), "busy")
    s.same("and others see that", s.warrior.ev(f"W.tanks['{s.tank.key}'].state"), "busy")
    s.picture(s.tank, "10_tank_busy")
    s.group()
    s.step(4)
    s.same("alone again, open again", s.warrior.ev(f"W.tanks['{s.tank.key}'].state"), "open")
    s.same("no old request is left", s.player.ev("W.AskCount()"), 0)
    s.errors("full group")


def leader_of_a_group_asks(s):
    player, tank = s.player, s.tank
    player.g.ME.leader = True
    set_group(player, ["Una", "Dorn"])
    player.g.INVITED = None
    tank.g.INVITED = None
    s.step(1)
    player.click(go("Find", "Torvald Stone"))
    s.step(1)
    s.same("the tank sees a group of three", line(tank, "Tank", "Mirelle Dawn"), "Group of 3 · wants you")
    s.picture(tank, "11_tank_group")
    tank.click(go("Tank", "Mirelle Dawn"))
    s.step(1)
    s.same("the group's leader invites by itself", player.g.INVITED, "Torvald Stone")
    s.same("the tank does not", tank.g.INVITED, None)
    player.g.INVITED = None
    player.click(go("Find", "Torvald Stone"))
    s.same("Again invites again", player.g.INVITED, "Torvald Stone")
    set_group(player, ["Una", "Dorn", "Torvald Stone"])
    set_group(tank, ["Mirelle Dawn", "Una", "Dorn"])
    s.step(3)
    s.same("in somebody else's group the tank is busy", tank.ev("W.TankState()"), "busy")
    s.group()
    s.step(3)
    s.errors("group")


def no_and_never_mind(s):
    player, tank = s.player, s.tank
    player.click(go("Find", "Torvald Stone"))
    s.step(1)
    tank.click(row("Tank", "Mirelle Dawn") + ".no")
    s.step(1)
    s.same("the row says no", line(player, "Find", "Torvald Stone"), "Paladin 48 · Can't right now")
    s.same("and can be asked again", label(player, "Find", "Torvald Stone"), "Ask")
    player.click(go("Find", "Torvald Stone"))
    s.step(1)
    player.click(go("Find", "Torvald Stone"))
    s.step(1)
    s.same("a cancelled request leaves the tank", tank.ev("#W.queue"), 0)
    s.errors("no")


def tank_switches_off(s):
    player, tank = s.player, s.tank
    player.click(go("Find", "Torvald Stone"))
    s.step(1)
    tank.click("UI.pages.Tank.hero")
    s.step(1.5)
    s.same("the tank is off the list", tanks(player), ["Ayla Reed", "Borgut"])
    s.same("the request ended", player.ev("W.AskCount()"), 0)
    s.errors("switch off")


def other_pages(s):
    player, tank = s.player, s.tank
    tank.click("UI.pages.Tank.hero")
    for client in (player, tank):
        client.do("""LISTINGS = {
            { name = "Petra Vale", class = "WARRIOR", level = 47, tank = true, comment = "", activities = { 2, 3 } },
            { name = "Hana Swift", class = "HUNTER", level = 44, members = 3, comment = "need tank and heal", activities = { 2 } },
            { name = "Ilka", class = "MAGE", level = 43, members = 4, tanks = 1 },
            { name = "Rolf", class = "ROGUE", level = 43 },
        }""")
        client.g.PLAYERS["g1"] = "DRUID"
        client.g.Fire("CHAT_MSG_CHANNEL", "Tank LFG Mara or ZF", "Odo Fern", "", "", "", "", 0, 0, "", 0, 1, "g1")
        client.g.Fire("CHAT_MSG_CHANNEL", "LF tank for Scholo, last spot", "Wim Hale", "", "", "", "", 0, 0, "", 0, 1, "g2")
    s.step(10)
    player.click("UI.pages.Find.look.go")
    tank.click("UI.pages.Tank.look.go")
    s.step(8)
    s.same("tanks without TankMe", rows(player, "Find")[3:], ["Petra Vale", "Odo Fern"])
    s.same("groups without a tank", rows(tank, "Tank"), ["Hana Swift", "Wim Hale"])
    s.picture(tank, "12_tank_groups")
    player.do("UI.pages.Find.list:To(999)")
    s.step(1)
    s.picture(player, "13_others")
    player.click(go("Find", "Odo Fern"))
    s.same("Whisper fills in the chat box", player.g.OPENCHAT, "/w Odo-Fern Hi! Can you tank for me? Zul'Farrak, 2 quests")
    player.do("UI.pages.Find.list:To(0) UI.OpenSettings()")
    s.step(1)
    s.picture(player, "14_settings")
    player.do("UI.CloseSettings(true)")
    for theme in ("crusader", "daylight"):
        player.do(f"if W.Theme.THEMES['{theme}'] then W.Theme.SetTheme('{theme}') end")
        s.step(1)
        s.picture(player, f"15_look_{theme}")
    s.errors("other pages")


def note_picture(s, client, name):
    """Paints the note at the top of the screen."""
    if s.folder is None or (s.only and name not in s.only):
        return
    cut = client.paint(os.path.join(s.folder, name + ".png"), box=(SCREEN[0] / 2 - 300, SCREEN[1] - 220, SCREEN[0] / 2 + 300, SCREEN[1] - 60), scale=1.2)
    s.painted.add(name)
    if cut:
        s.check(f"everything fits on {name}", False, sorted(set(cut)))


SCREEN = (1366, 768)


def rare_states(s):
    """What a page looks like when something is in the way."""
    player, tank, warrior = s.player, s.tank, s.warrior
    for client in (player, tank):
        client.do("W.Theme.SetTheme('bulwark') LISTINGS = {} W.others = {} W.asks = {}")
    warrior.do("W.Wire.On('R', function() end)")  # (the message gets lost)
    player.g.ME.leader = True
    set_group(player, ["Una", "Dorn"])
    s.step(1)
    for name in ("Torvald Stone", "Ayla Reed"):
        player.click(go("Find", name))
    s.step(1)
    tank.click(go("Tank", "Mirelle Dawn"))
    s.step(24)
    s.same("yes, to the leader of a group", line(player, "Find", "Torvald Stone"), "Yes! Invite sent")
    s.same("no answer", line(player, "Find", "Ayla Reed"), "No answer yet")
    s.picture(player, "16_leader_yes_and_silence")
    player.do("for key in pairs(W.asks) do W.Unask(key) end")
    s.group()
    s.step(3)
    player.g.ME.locked = tank.g.ME.locked = True
    tank.g.ME.inside = True
    tank.do("W.CheckGroup()")
    s.step(1)
    player.click(go("Find", "Borgut"))
    s.step(1)
    s.same("held back", line(player, "Find", "Borgut"), "Waiting to be sent")
    s.picture(player, "17_held_back")
    s.picture(tank, "18_tank_in_a_dungeon")
    player.g.ME.locked = tank.g.ME.locked = tank.g.ME.inside = False
    s.step(20)
    tank.do("UI.Toast('Mirelle wants you as tank: Scarlet Monastery Cathedral, 2 quests', 'tank')")
    s.step(.5)
    note_picture(s, tank, "19_note")
    s.errors("rare states")


STEPS = (
    everybody_logs_in, tank_switches_on, two_more_tanks, player_asks, tank_accepts, group_is_full, leader_of_a_group_asks,
    no_and_never_mind, tank_switches_off, other_pages, rare_states,
)


# ---------------------------------------------------------------------------------------------------------------------
# Running
# ---------------------------------------------------------------------------------------------------------------------
def tell(story, steps):
    for step in steps:
        try:
            step(story)
        except Exception:  # (the next steps still tell something)
            story.check(step.__name__.replace("_", " "), False, traceback.format_exc())
    missing = story.only - story.painted
    if story.folder and missing:
        story.check("every picture asked for exists", False, sorted(missing))


def run(what, steps):
    """The command line of a test that is told in steps; returns the exit code."""
    parser = argparse.ArgumentParser(description=what)
    parser.add_argument(
        "--pictures", nargs="+", metavar=("DIR", "NAME"),
        help="paint every page, or only the named ones (like 04_list), into this folder")
    folder, *names = parser.parse_args().pictures or [None]
    sys.stdout.reconfigure(errors="backslashreplace")

    if folder:
        os.makedirs(folder, exist_ok=True)
    story = Story(folder, names)
    tell(story, steps)
    print("RESULT:", f"{len(story.failed)} failed: {story.failed}" if story.failed else "all good")
    return 1 if story.failed else 0


if __name__ == "__main__":
    sys.exit(run("A tank and players meet.", STEPS))
