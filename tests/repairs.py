"""Things that once went wrong, each in its own short story with fresh players. GPL-3.0-only (see LICENSE).

    python tests/repairs.py

tests/cases.py has the ways to find each other; here are requests that got stuck, pages and notes that said the wrong
thing, and clicks that hit somebody else. A fixed bug gets a story here.
"""
import sys

from cases import APART, LISTED, PLAYER, TANK, knows, meet, reload
from client import Client
from flow import go, hear, label, line, row, rows, run, set_group, tanks

OTHER_TANK = "Ayla Reed"
YES = "Yes! Their invite is on its way"


class Nothing(dict):
    """A Lua table that holds nothing."""

    def __missing__(self, key):
        return None


class Silent:
    """A player who is online and has no TankMe."""

    SENT, IN, GROUP = Nothing(), Nothing(), Nothing()

    class ME:
        guild = None
        leader = False

    class lua:
        @staticmethod
        def table():
            return Nothing()

    def __init__(self, name):
        self.name, self.g = name, self

    def tick(self, seconds):
        pass

    def errors(self):
        return []

    def Fire(self, *words):
        pass


def ask(s, tank=TANK, seconds=1):
    """The player opens the window and asks a tank."""
    if not s.player.ev("UI.IsShown()"):
        s.player.slash("")
        s.step(1)
    s.player.click(go("Find", tank))
    s.step(seconds)


def second_tank(s):
    warrior = s.join(Client(OTHER_TANK, "WARRIOR", 50))
    s.step(20)
    warrior.do("W.StartTanking()")
    s.step(3)
    return warrior


def asks(s, name, more="1~", number="1"):
    """Somebody outside the story asks the tank. They are online, so an answer does not come back."""
    if name not in [client.name for client in s.clients]:
        s.join(Silent(name))
    hear(s.tank, f"R~2~{number}~MAGE~44~{more}", "WHISPER", name)


def sent(s, kind, to=None, sender=None):
    return sum(text.startswith(kind + "~") and (to is None or target == to) and (sender is None or name == sender) for name, text, _, target in s.log)


# ---------------------------------------------------------------------------------------------------------------------
# Requests
# ---------------------------------------------------------------------------------------------------------------------
def a_tanks_reload_keeps_who_waits(s):
    meet(s)
    ask(s)
    s.same("the tank has it", line(s.player, "Find", TANK), "They have your request")
    reload(s, 5)
    s.step(45)
    s.same("the request is back after the tank's /reload", s.tank.ev("W.Waiting()"), 1)
    s.same("and was never called off", s.player.ev("W.AskCount()"), 1)
    s.errors("reload")


def a_request_right_after_a_reload(s):
    meet(s)
    saved = s.tank
    s.clients.remove(saved)
    s.tank = s.join(Client(TANK, "PALADIN", 48, setup=f"NOW = {saved.g.NOW}", db="{ chars = { ['torvald stone'] = { open = 1800000000 } } }"))
    s.tank.do("W.Char().open = time() W.restoring = true")
    s.player.slash("")
    ask(s, seconds=.25)
    s.check("no 'stopped tanking'", "topped" not in (line(s.player, "Find", TANK) or ""), line(s.player, "Find", TANK))
    s.step(12)
    s.same("the next try arrives", s.tank.ev("W.Waiting()"), 1)


def the_tank_has_no_place_left(s):
    meet(s)
    ask(s)
    asks(s, "Group Lead", "3~", "901")
    asks(s, "Single Soul", "1~", "902")
    s.step(1)
    s.tank.g.ME.leader = True
    set_group(s.tank, ["Single Soul"])
    s.step(1)
    s.same("a group can't join my group", [c.name for c in s.tank.ev("W.queue").values()], [PLAYER])
    s.same("and hears it", sent(s, "N", "Group Lead"), 1)
    s.same("nor can it ask now", s.tank.do("W.Wire.Receive('R~2~903~PRIEST~45~3~', 'WHISPER', 'Group Lead') return W.Waiting()"), 1)
    set_group(s.tank, ["Single Soul", "Una", "Dorn", "Peli"])
    s.step(1)
    s.same("a full group needs nobody", s.tank.ev("#W.queue"), 0)
    s.same("the player knows", line(s.player, "Find", TANK), "Paladin 48 · Can't right now")
    s.same("accepting comes too late", s.tank.do("""
        set = W.queue W.queue = { { id = "1", key = "x", name = "X", size = 1, state = "waiting" } }
        local ok, why = W.Accept("1") W.queue = set return why"""), "full")
    s.errors("no place")


def a_group_that_fell_apart(s):
    meet(s)
    s.player.g.ME.leader = True
    set_group(s.player, ["Una"])
    ask(s)
    set_group(s.player, [])
    s.step(1)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    s.same("the player invites the tank anyway", s.player.g.INVITED, TANK)
    s.player.g.INVITED = None
    s.player.click(go("Find", TANK))
    s.same("and can do it again", s.player.g.INVITED, TANK)
    s.errors("fell apart")


def one_group_needs_one_tank(s):
    meet(s)
    warrior = second_tank(s)
    s.player.g.ME.leader = True
    set_group(s.player, ["Una", "Dorn"])
    ask(s)
    ask(s, OTHER_TANK)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    warrior.do("W.Accept(W.queue[1].id)")
    s.step(1)
    s.same("only the first one is invited", list(s.player.g.INVITES.values()), [TANK])
    s.same("the other one is free again", [warrior.ev("#W.queue"), label(s.player, "Find", OTHER_TANK)], [0, "Ask"])
    set_group(s.player, ["Una", "Dorn", TANK])
    s.step(1)
    s.same("together", line(s.player, "Find", TANK), "Paladin 48 · in your group")
    ask(s, OTHER_TANK, 10)
    s.same("the leader can ask for one more", line(s.player, "Find", OTHER_TANK), "They have your request")
    s.errors("one tank")


def a_yes_to_a_question_nobody_knows(s):
    meet(s)
    s.player.g.ME.leader = True
    set_group(s.player, ["Una"])
    ask(s)
    s.player.do("W.asks = {}")  # (what a /reload does)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    s.same("the tank need not wait for an invite", s.tank.ev("#W.queue"), 0)


def a_group_that_is_full(s):
    meet(s)
    s.player.g.ME.leader = True
    set_group(s.player, ["Una", "Dorn", "Peli"])
    ask(s)
    set_group(s.player, ["Una", "Dorn", "Peli", "Rolf"])
    s.step(1)
    s.same("the request ends", [s.player.ev("W.AskCount()"), s.tank.ev("#W.queue")], [0, 0])


def who_waits_logs_out(s):
    meet(s)
    ask(s)
    s.step(2)
    s.clients.remove(s.player)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(4)
    s.same("the row goes", s.tank.ev("#W.queue"), 0)
    s.same("with a word", s.tank.note(), "Mirelle is not online any more")


def switched_off_with_an_open_request(s):
    meet(s)
    s.tank.do("W.Wire.On('R', function() end)")
    ask(s, seconds=25)
    s.tank.do("W.StopTanking()")
    s.step(1)
    s.same("nothing is left behind", s.player.ev("W.AskCount()"), 0)
    s.same("the player hears why the row is gone", s.player.note(), "Torvald stopped tanking")


def a_yes_outlives_the_switch(s):
    meet(s)
    ask(s)
    s.tank.do("W.Accept(W.queue[1].id) W.StopTanking()")
    s.step(2)
    s.same("still a yes", line(s.player, "Find", TANK), YES)
    s.step(305)
    s.same("until it runs out", [s.player.ev("W.AskCount()"), rows(s.player, "Find")], [0, []])
    s.check("and nobody says they did not answer", all("answer" not in t for t in s.player.g.CHAT.values()))
    s.errors("yes outlives")


def again_keeps_a_yes_alive(s):
    meet(s)
    ask(s)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(280)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(30)
    s.same("the yes is as fresh as the last invite", line(s.player, "Find", TANK), YES)


def a_crowd_does_not_hold_up_a_request(s):
    meet(s)
    s.player.slash("")
    s.step(1)
    for i in range(150):
        s.join(Silent(f"Crowd {i}"))
        hear(s.tank, "Q~2", "CHANNEL", f"Crowd {i}")
    s.step(3)
    ask(s, seconds=1.5)
    s.same("the tank's sign that it arrived", line(s.player, "Find", TANK), "They have your request")
    s.errors("crowd")


# ---------------------------------------------------------------------------------------------------------------------
# Finding each other
# ---------------------------------------------------------------------------------------------------------------------
def a_lost_channel_is_joined_again(s):
    meet(s)
    s.player.do("IN = {}")
    s.step(62)
    s.same("dropped by the game", s.player.ev("W.Wire.Online()"), True)
    s.clients, s.log = [], []
    meet(s, APART, "LEAVE_TAKES = 3")
    s.step(300)
    s.tank.do("COPY = 1")
    s.player.slash("")
    s.step(65)
    s.same("left more slowly than joined", s.player.ev("W.Wire.Online()"), True)
    s.errors("lost channel")


def apart_and_patient(s):
    """Nobody clicks anything: the page is open, the tank is on, each in a copy of their own."""
    meet(s, APART)
    s.tank.do("COPY = 1")
    s.player.slash("")
    s.step(400)
    s.same("the page finds the tank by itself", tanks(s.player), [TANK])


def offline_and_back(s):
    meet(s, APART, player_db=knows(TANK), switch_on=False)
    tank = s.tank
    s.clients.remove(tank)
    s.player.slash("")
    s.step(65)
    s.check("nobody there", s.player.ev(f"W.Wire.Away('{TANK.lower()}')"))
    s.join(tank)
    tank.do("W.StartTanking()")
    s.step(2)
    s.player.do(f"FRIENDS = {{ {{ name = '{TANK}', connected = true }} }}")
    s.step(62)
    s.same("the game shows them online: asked again", tanks(s.player), [TANK])
    s.errors("back")


def a_whisper_helps_at_once(s):
    meet(s, APART)
    s.player.slash("")
    s.step(5)
    s.player.g.Fire("CHAT_MSG_WHISPER", "I am on, do you see me?", TANK)
    s.step(1)
    s.same("the player asks", tanks(s.player), [TANK])
    meet(s, APART)
    s.player.slash("")
    s.step(5)
    s.tank.g.Fire("CHAT_MSG_WHISPER_INFORM", "I am on, do you see me?", PLAYER)
    s.step(1)
    s.same("or the tank says it", tanks(s.player), [TANK])


def a_friend_who_logs_in_later(s):
    s.clients, s.log = [], []
    s.tank = s.join(Client(TANK, "PALADIN", 48, setup=APART))
    s.step(20)
    s.tank.do("W.StartTanking()")
    s.step(30)
    s.player = s.join(Client(PLAYER, "MAGE", 44))
    s.tank.do(f"FRIENDS = {{ {{ name = '{PLAYER}', connected = true }} }}")
    s.step(65)
    s.same("the tank tells them, too", tanks(s.player), [TANK])
    told = sent(s, "D", PLAYER)
    s.step(600)
    s.same("once", sent(s, "D", PLAYER), told)


def many_friends(s):
    friends = ", ".join(f"{{ name = 'Friend {i}', connected = true }}" for i in range(30))
    crowd = f"FRIENDS = {{ {friends} }}"
    meet(s, APART, crowd, player_db=knows(TANK))
    for i in range(30):
        s.join(Silent(f"Friend {i}"))
    s.player.slash("")
    s.step(95)
    s.same("a known tank behind thirty friends", tanks(s.player), [TANK])
    meet(s, APART, crowd)
    for i in range(30):
        s.join(Silent(f"Friend {i}"))
    s.player.slash(TANK)
    s.step(3)
    s.same("a typed name goes first", s.player.ev("UI.pages.Find.byName.word:GetText()"), f"{TANK} is on the list")


def the_same_name_twice(s):
    meet(s, APART, switch_on=False)
    for wait in (1, 2, 4):
        s.player.slash(TANK)
        s.step(wait)
        s.player.slash(TANK)
        s.step(10)
        s.same(f"{wait} s later", s.player.ev("UI.pages.Find.byName.word:GetText()"), f"{TANK} has TankMe and is not tanking now")
        s.step(5)


def asked_before_the_switch(s):
    people = ", ".join(f"['tank {i}'] = {{ name = 'Tank {i}', at = 1799999990, tank = true }}" for i in range(38))
    meet(s, switch_on=False)
    s.clients.remove(s.tank)
    s.tank = s.join(Client(TANK, "PALADIN", 48, db=f"{{ people = {{ {people} }} }}", setup=APART + f" NOW = {s.player.g.NOW}"))
    s.step(20)
    s.player.slash(TANK)
    s.step(2)
    s.tank.do("W.StartTanking()")
    s.step(2)
    s.same("who asked a moment ago hears it first", tanks(s.player), [TANK])


def the_tank_types_a_name(s):
    meet(s, APART)
    s.player.slash("")
    s.step(3)
    s.tank.slash(PLAYER)
    s.step(1)
    s.same("the player sees the tank", tanks(s.player), [TANK])


def names_in_small_letters(s):
    for name in ("Ömer Kaya", "Élise Dorn", "Яна Дорн"):
        s.clients, s.log = [], []
        s.tank = s.join(Client(name, "PALADIN", 48, setup=APART))
        s.player = s.join(Client(PLAYER, "MAGE", 44))
        s.step(20)
        s.tank.do("W.StartTanking()")
        s.player.slash(name.lower())
        s.step(2)
        s.same(name, s.player.ev("UI.pages.Find.byName.word:GetText()"), f"{name} is on the list")


def the_window_opened_again(s):
    meet(s, APART, f"FRIENDS = {{ {{ name = '{TANK}', connected = true }} }}")
    s.player.slash("")
    s.step(2)
    for seconds in (150, 185, 210, 230, 250):
        s.player.slash("")
        s.step(seconds)
        s.player.slash("")
        s.step(2)
        s.same(f"closed for {seconds} s", tanks(s.player), [TANK])


def the_page_keeps_its_promise(s):
    """Nobody there, window closed; a friend logs in later and tanks, in another copy of the channel."""
    meet(s, APART, switch_on=False)
    s.clients.remove(s.tank)
    s.player.slash("")
    s.step(3)
    s.player.slash("")
    s.step(60)
    s.join(s.tank)
    s.player.do(f"FRIENDS = {{ {{ name = '{TANK}', connected = true }} }}")
    s.tank.do("W.StartTanking()")
    heard = []
    for _ in range(220):
        s.step(1)
        heard.append(s.player.note())
    s.check("a note", "Torvald is tanking now. Click to ask." in heard, set(heard))
    s.check("without noise", sent(s, "Q", sender=PLAYER) < 10, sent(s, "Q", sender=PLAYER))


def busy_first_and_free_later(s):
    meet(s, switch_on=False)
    s.player.slash("")
    s.step(3)
    s.player.slash("")
    set_group(s.tank, ["Una"])
    s.tank.do("W.StartTanking()")
    s.step(10)
    s.same("busy: no note", s.player.note(), None)
    set_group(s.tank, [])
    s.step(3)
    s.same("free: a note", s.player.note(), "Torvald is tanking now. Click to ask.")


def no_note_for_who_needs_none(s):
    for name, code in (("a tank", "ME.class = 'PALADIN' W.StartTanking()"), ("a full group", "GROUP = { 'A', 'B', 'C', 'D' } ME.leader = true")):
        meet(s, switch_on=False)
        s.player.slash("")
        s.step(3)
        s.player.slash("")
        s.step(5)
        s.player.do(code)
        s.tank.do("W.StartTanking()")
        s.step(3)
        s.same(f"{name} is not told", s.player.note(), None)


# ---------------------------------------------------------------------------------------------------------------------
# The Group Finder and public chat
# ---------------------------------------------------------------------------------------------------------------------
def behind_many_groups(s):
    groups = ", ".join(f"{{ name = 'Lead {i}', class = 'MAGE', level = 40, members = 3 }}" for i in range(12))
    meet(s, APART, f"LISTINGS = {{ {groups}, {{ name = '{TANK}', class = 'PALADIN', level = 48, tank = true }} }}")
    s.player.slash("")
    s.step(3)
    s.same("the thirteenth listing is asked", tanks(s.player), [TANK])
    s.check("no group is", not any(str(to).startswith("Lead") for _, _, _, to in s.log))


def heard_before_the_page_was_open(s):
    meet(s, APART)
    s.player.g.Fire("CHAT_MSG_CHANNEL", "Tank LFG", TANK)
    s.step(10)
    s.player.slash("")
    s.step(2)
    s.same("a tank from chat is asked when the page opens", tanks(s.player), [TANK])


def groups_found_before_the_switch(s):
    lead = f"LISTINGS = {{ {{ name = '{PLAYER}', class = 'MAGE', level = 44, members = 3 }} }}"
    meet(s, APART + " " + lead, switch_on=False)
    s.tank.slash("tank")
    s.step(10)
    s.tank.click("UI.pages.Tank.hero")
    s.step(2)
    s.same("the leader hears of the tank", tanks(s.player), [TANK])


def listings_that_are_gone(s):
    meet(s, player_setup="LISTINGS = { { name = 'Old Tank', class = 'WARRIOR', level = 50, tank = true } }", switch_on=False)
    s.player.slash("")
    s.step(10)
    s.same("on the list", rows(s.player, "Find"), ["Old Tank"])
    s.player.do("LISTINGS = {}")
    s.player.click("UI.pages.Find.look.go")
    s.step(7)
    s.same("gone with the next search", rows(s.player, "Find"), [])


def nobody_stands_twice(s):
    meet(s)
    s.tank.slash("tank")
    s.tank.g.Fire("CHAT_MSG_CHANNEL", "LF tank zf", PLAYER)
    s.step(1)
    ask(s)
    s.same("one row for who asks and wrote in chat", rows(s.tank, "Tank"), [PLAYER])
    s.same("with the better button", label(s.tank, "Tank", PLAYER), "Accept")


# ---------------------------------------------------------------------------------------------------------------------
# Clicks and words
# ---------------------------------------------------------------------------------------------------------------------
def double_clicks(s):
    meet(s)
    s.player.slash("")
    s.step(1)
    button = s.player.ev(go("Find", TANK))
    for _ in range(2):
        button.Click(button, "LeftButton")
        s.step(.25)
    s.step(1)
    s.same("a double click asks once", [s.player.ev("W.AskCount()"), s.tank.ev("#W.queue")], [1, 1])
    s.player.click(go("Find", TANK))
    s.same("a later click cancels", s.player.ev("W.AskCount()"), 0)
    s.tank.slash("tank")
    for name in ("Ana", "Bob", "Cleo"):
        asks(s, name)
    s.step(2)
    first = s.tank.ev("UI.pages.Tank.list.rows[1].no")
    for _ in range(2):
        first.Click(first, "LeftButton")
        s.step(.25)
    s.same("a double click on x turns down one", s.tank.ev("#W.queue"), 2)
    s.errors("double clicks")


def words_without_enter(s):
    meet(s, switch_on=False)
    s.tank.slash("tank")
    s.tank.write("UI.pages.Tank.note", "chill runs")
    s.tank.click("UI.pages.Tank.hero.switch")
    s.player.slash("")
    s.step(2)
    s.same("the note is there from the start", s.player.ev(f"W.tanks['{TANK.lower()}'].note"), "chill runs")
    s.player.write("UI.pages.Find.want", "Scholo live")
    ask(s)
    s.same("and the wish", s.tank.ev("W.queue[1].note"), "Scholo live")
    s.player.write("UI.pages.Find.want", "Strat")
    s.player.click(row("Find", TANK))
    s.check("also in a whisper", s.player.g.OPENCHAT.endswith("Strat"), s.player.g.OPENCHAT)


def long_words_in_other_letters(s):
    meet(s)
    note = "Спокойные забеги, любые подземелья, говорю по-русски"
    s.tank.slash("tank")
    s.tank.type("UI.pages.Tank.note", note)
    s.step(3)
    s.same("nothing is cut", s.player.ev(f"W.tanks['{TANK.lower()}'].note"), note)


def look_again_always_says_something(s):
    meet(s, switch_on=False)
    s.tank.slash("tank")
    s.step(10)
    s.tank.g.ME.inside = True
    s.tank.click("UI.pages.Tank.look.go")
    s.same("in a dungeon", s.tank.note(), "The Group Finder can't be searched right now")
    s.step(5)
    s.tank.g.ME.inside = False
    for _ in range(4):
        s.tank.click("UI.pages.Tank.look.go")
        s.step(.5)
    s.step(1)
    s.same("too soon", s.tank.note(), "Just looked. Try again in a few seconds.")
    s.step(3)
    s.same("said once", s.tank.note(), None)


def busy_words(s):
    meet(s)
    s.tank.slash("tank")
    s.tank.g.ME.inside = True
    s.tank.do("W.CheckGroup()")
    s.step(3)
    s.same("alone in a dungeon", [s.tank.ev("UI.pages.Tank.hero.title:GetText()"), s.tank.ev("UI.pages.Tank.hero.sub:GetText()")], ["Busy", "Until you're outside again"])
    s.player.slash("")
    s.step(1)
    s.same("for the player", line(s.player, "Find", TANK), "Paladin 48 · busy")


def no_network_yet(s):
    meet(s, "REFUSED = { TankMeHire = true, TankMeHireTwo = true }")
    s.tank.slash("tank")
    s.step(1)
    s.same("the card does not promise too much", s.tank.ev("UI.pages.Tank.hero.sub:GetText()"), "Joining TankMe's network...")


def held_back_by_the_game(s):
    meet(s)
    s.player.slash("")
    s.step(1)
    s.player.g.ME.locked = True
    ask(s, seconds=60)
    s.same("the tank is not blamed", line(s.player, "Find", TANK), "Waiting to be sent")
    s.check("the page says why", s.player.ev("UI.pages.Find.held:IsShown()"))
    s.player.slash(OTHER_TANK)
    s.step(12)
    s.same("nor a name", s.player.ev("UI.pages.Find.byName.word:GetText()"), "Waiting: the game holds messages back in here")
    s.player.g.ME.locked = False
    s.step(4)
    s.same("one request goes out", [sent(s, "R"), line(s.player, "Find", TANK)], [1, "They have your request"])
    s.player.click(go("Find", TANK))
    s.step(2)
    s.player.g.ME.locked = True
    ask(s, seconds=10)
    s.player.click(go("Find", TANK))
    s.step(1)
    s.player.g.ME.locked = False
    s.step(4)
    s.same("given up inside: the tank hears of nothing", [sent(s, "R"), s.tank.ev("#W.queue")], [1, 0])
    s.errors("held back")


def the_players_own_whisper(s):
    meet(s, player_db=knows("Gone Away"))
    s.player.slash("")
    s.step(3)
    text = "No player named 'Gone Away' is currently playing."
    s.check("TankMe's own miss is hidden", text not in s.player.g.CHAT.values())
    s.player.g.SystemLine(text)
    s.check("the player's own is shown", text in s.player.g.CHAT.values())


# ---------------------------------------------------------------------------------------------------------------------
# Notes on screen
# ---------------------------------------------------------------------------------------------------------------------
def click_note(client):
    client.do("""
        for i = 1, #ALL do
            local f = ALL[i]
            if f.disc and f.icon and f.text and f:IsVisible() and f:GetFrameStrata() == "FULLSCREEN_DIALOG" then f:Run("OnMouseUp", "LeftButton") return end
        end
    """)


def notes_follow_each_other(s):
    meet(s)
    for name in ("Ana", "Bob", "Cleo"):
        asks(s, name, "1~Uldaman")
    s.step(.5)
    s.same("the first", s.tank.note(), "Ana wants you as tank: Uldaman")
    hear(s.tank, "C~2~1", "WHISPER", "Ana")
    s.tank.do("for _, c in ipairs(W.queue) do if c.name == 'Bob' then W.Decline(c.id) break end end")
    click_note(s.tank)
    s.same("a click shows the next one that is still true", s.tank.note(), "Cleo wants you as tank: Uldaman")
    s.errors("notes")


def a_request_before_the_chat(s):
    meet(s)
    for i in range(12):
        s.tank.g.Fire("CHAT_MSG_CHANNEL", "LF tank zf", f"Chatter{chr(97 + i)} Dorn")
    asks(s, "Ana")
    s.step(4.5)
    s.same("the request is next", s.tank.note(), "Ana wants you as tank")
    s.step(4)
    s.check("one line of chat is enough", (s.tank.note() or "").startswith("Chatterl"), s.tank.note())
    s.step(4)
    s.same("and then it is quiet", s.tank.note(), None)


def long_notes_stay_on_their_card(s):
    meet(s)
    asks(s, PLAYER, "1~Scarlet Monastery Cathedral, 2 quests")
    s.step(1)
    wide, high, text_wide, text_high = s.tank.do("""
        for i = 1, #ALL do
            local f = ALL[i]
            if f.disc and f.icon and f.text and f:IsVisible() and f:GetFrameStrata() == "FULLSCREEN_DIALOG" then
                return f:GetWidth(), f:GetHeight(), f.text:GetWidth(), f.text.paraH
            end
        end
    """)
    s.check("the words fit", text_wide + 60 <= wide <= 470 and text_high < high and high > 50, (wide, high, text_wide, text_high))


def the_dot_on_the_minimap(s):
    meet(s)
    asks(s, "Ana")
    s.step(1)
    dot = "TankMeHireMinimapButton.badge:IsShown()"
    s.same("somebody waits", s.tank.ev(dot), True)
    s.tank.do("W.Decline('1')")
    s.same("nobody does", s.tank.ev(dot), False)


# ---------------------------------------------------------------------------------------------------------------------
# Found by the second look at 0.4.0
# ---------------------------------------------------------------------------------------------------------------------
BOTH = "{ TankMeHire = true, TankMeHireTwo = true }"


def a_refused_channel_is_not_joined(s):
    """The game keeps a refused channel in the list with its number: it looks joined and takes nothing."""
    meet(s, f"REFUSED = {BOTH}")
    s.same("refused is not joined", s.tank.ev("W.Wire.Online()"), False)
    s.tank.do("REFUSED = {}")
    s.step(60)
    s.same("in, soon after the game lets them", [s.tank.ev("W.Wire.Online()"), tanks(s.player)], [True, [TANK]])
    meet(s, f"REFUSED = {BOTH} NO_NOTICE = true")
    s.step(70)
    s.same("the game did not say it: the lost messages do", s.tank.ev("W.Wire.Online()"), False)
    joins = s.tank.g.JOINS
    s.step(600)
    s.check("not asked all the time", s.tank.g.JOINS - joins < 40, s.tank.g.JOINS - joins)
    s.tank.do("REFUSED = {}")
    s.step(400)
    s.same("in again", tanks(s.player), [TANK])
    s.errors("refused")


def each_in_another_channel(s):
    """The tank is let into one channel only, the player into the other, and both hear somebody there."""
    meet(s, "REFUSED = { TankMeHire = true }", "REFUSED = { TankMeHireTwo = true }")
    for i in range(90):
        for client in (s.tank, s.player):
            hear(client, "Q~2", "CHANNEL", f"Crowd {i}")
        s.step(1)
    s.same("apart", tanks(s.player), [])
    s.tank.do("REFUSED = {}")
    s.step(120)
    s.same("tried again although the other one works", tanks(s.player), [TANK])


def a_reload_keeps_the_channels(s):
    """After a /reload the client is in already: no notice comes, and the channels count all the same."""
    meet(s, "IN = { TankMeHire = 1, TankMeHireTwo = 1 }")
    s.same("joined", [s.tank.ev("W.Wire.Online()"), tanks(s.player)], [True, [TANK]])
    s.same("without asking again", s.tank.g.JOINS, 0)


def a_password_on_the_channels(s):
    meet(s, f"LOCKED = {BOTH}")
    s.step(3)
    s.same("the game's question is closed", s.tank.g.DIALOG, None)
    s.check("/tankme status does not say 'joining'", "Channel TankMeHire: refused by the game, trying again" in list(s.tank.ev("W.StatusLines()").values()))
    joins = s.tank.g.JOINS
    s.step(1500)
    s.same("and not asked for again", s.tank.g.JOINS, joins)
    s.tank.do("LOCKED = {}")
    s.step(400)
    s.same("in, half an hour later", s.tank.ev("W.Wire.Online()"), True)
    s.tank.g.DIALOG = "world"
    s.tank.g.Fire("CHANNEL_PASSWORD_REQUEST", "world")
    s.same("other channels keep their question", s.tank.g.DIALOG, "world")
    s.errors("password")


def into_a_battleground(s):
    meet(s)
    s.clients.remove(s.player)
    joins = s.tank.g.JOINS
    s.tank.g.ME.battle = True
    s.step(1500)
    s.same("never left, never asked in there", [s.tank.g.JOINS, s.tank.ev("W.Wire.Online()")], [joins, True])
    s.clients, s.log = [], []
    late = s.join(Client(TANK, "PALADIN", 48, setup="ME.battle = true"))
    s.step(120)
    s.same("login inside", late.g.JOINS, 0)
    late.g.ME.battle = False
    s.step(12)
    s.same("in when it is over", late.ev("W.Wire.Online()"), True)
    s.errors("battleground")


def a_useless_yes_does_not_turn_away_the_next(s):
    meet(s)
    warrior = second_tank(s)
    ask(s)
    ask(s, OTHER_TANK)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    s.same("alone: the tank invites", [s.tank.g.INVITED, s.player.g.INVITED], [PLAYER, None])
    s.player.g.ME.leader = True
    set_group(s.player, ["Una"])
    s.step(1)
    s.same("a friend was faster: now the player invites the tank", s.player.g.INVITED, TANK)
    s.same("and the row says so", [line(s.player, "Find", TANK), label(s.player, "Find", TANK)], ["Yes! Invite sent", "Again"])
    s.tank.g.GROUP = s.tank.lua.table_from(["Dorn", "Peli", "Rolf"])
    s.tank.g.ME.leader = False
    s.tank.g.Fire("GROUP_ROSTER_UPDATE")
    s.step(4)
    warrior.do("W.Accept(W.queue[1].id)")
    s.step(1)
    s.same("the first tank is in another group: the second is invited", s.player.g.INVITED, OTHER_TANK)
    s.errors("useless yes")


def no_place_after_a_yes(s):
    meet(s)
    ask(s)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    s.tank.g.ME.leader = True
    set_group(s.tank, ["Una", "Dorn", "Peli", "Rolf"])
    s.step(10)
    s.same("a moment of patience", line(s.player, "Find", TANK), YES)
    s.step(20)
    s.same("then the player hears it", [s.player.ev("W.AskCount()"), s.tank.ev("#W.queue")], [0, 0])
    s.same("with a note", s.player.ev("W.tanks['torvald stone'].state"), "busy")


def a_friend_joins_while_waiting(s):
    meet(s)
    s.tank.g.ME.leader = True
    set_group(s.tank, ["Dorn"])
    s.step(4)
    ask(s)
    s.player.g.ME.leader = True
    set_group(s.player, ["Una"])
    s.step(2)
    s.same("two groups: the request ends", [s.player.ev("W.AskCount()"), s.tank.ev("#W.queue")], [0, 0])
    s.same("and the row says why", line(s.player, "Find", TANK), "Paladin 48 · has a group of 2")
    meet(s)
    ask(s)
    s.player.g.ME.leader = True
    set_group(s.player, ["Una"])
    s.step(1)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    s.same("a tank alone is invited", [s.player.g.INVITED, line(s.player, "Find", TANK), label(s.player, "Find", TANK)], [TANK, "Yes! Invite sent", "Again"])
    s.same("with the right words", s.player.note(), "Torvald says yes. Your invite is on its way to them.")
    s.errors("friend joins")


def a_no_meets_the_reminder(s):
    meet(s)
    ask(s)
    asked = next(text for _, text, _, _ in s.log if text.startswith("R~"))
    s.tank.do("W.Decline(W.queue[1].id)")
    s.step(1)
    hear(s.tank, asked, "WHISPER", PLAYER)
    s.step(1)
    s.same("still no", s.tank.ev("#W.queue"), 0)
    ask(s)
    s.same("a new request is a new one", s.tank.ev("#W.queue"), 1)


def the_leaders_again_counts(s):
    meet(s)
    s.player.g.ME.leader = True
    set_group(s.player, ["Una"])
    ask(s)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(290)
    s.player.click(go("Find", TANK))
    s.step(30)
    s.same("the yes is as fresh as the invite", line(s.player, "Find", TANK), "Yes! Invite sent")
    heard = []
    for _ in range(300):
        s.step(1)
        heard.append(s.player.note())
    s.check("and ends as the player's own invite", "Your invite to Torvald ran out" in heard, set(heard))


def a_held_request_to_a_tank_who_stopped(s):
    meet(s)
    s.player.slash("")
    s.step(1)
    s.player.g.ME.locked = True
    ask(s)
    s.tank.do("W.StopTanking()")
    s.step(2)
    s.tank.do("W.StartTanking()")
    s.step(2)
    s.player.g.ME.locked = False
    s.step(5)
    s.same("nobody waits who does not ask", [s.player.ev("W.AskCount()"), s.tank.ev("#W.queue")], [0, 0])


def a_yes_after_a_reload_and_a_lost_group(s):
    meet(s)
    s.player.g.ME.leader = True
    set_group(s.player, ["Una"])
    ask(s)
    s.player.do("W.asks = {}")
    set_group(s.player, [])
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    s.same("the tank does not wait for nobody", s.tank.ev("#W.queue"), 0)


def a_known_tank_comes_before_friends(s):
    for count in (30, 60, 100):
        friends = ", ".join(f"{{ name = 'Friend {i}', connected = true }}" for i in range(count))
        meet(s, APART, f"FRIENDS = {{ {friends} }}", player_db=knows(TANK))
        for i in range(count):
            s.join(Silent(f"Friend {i}"))
        s.player.slash("")
        s.step(4)
        s.same(f"{count} friends: there at once", tanks(s.player), [TANK])
    missing = 0
    for _ in range(40):
        s.step(15)
        missing += tanks(s.player) != [TANK]
    s.same("and never off the list", missing, 0)


def crowd(s, count):
    """So many players look at once, over the channel."""
    for i in range(count):
        if len(s.clients) < count + 2:
            s.join(Silent(f"Crowd {i}"))
        hear(s.tank, "Q~2", "CHANNEL", f"Crowd {i}")


def switched_off_in_a_crowd(s):
    meet(s)
    crowd(s, 100)
    s.step(3)
    s.log = []
    s.tank.do("W.StopTanking()")
    s.step(90)
    s.same("nobody hears 'I am here' after the end", sent(s, "D", sender=TANK), 0)
    s.same("the player's list is empty", tanks(s.player), [])
    s.tank.do("W.StartTanking()")
    s.step(3)
    crowd(s, 100)
    s.step(21)
    crowd(s, 100)
    s.step(3)
    set_group(s.tank, ["Una"])
    s.step(2)
    s.log = []
    s.step(90)
    s.same("nor 'open' when busy", [text for _, text, _, _ in s.log if text.startswith("D~2~open")], [])


def a_name_typed_in_a_crowd(s):
    meet(s, switch_on=False)
    s.tank.do("W.StartTanking()")
    crowd(s, 100)
    s.player.do("W.tanks = {}")
    s.step(1)
    s.log = []
    s.player.slash(TANK)
    s.step(2)
    s.same("answered at once", s.player.ev("UI.pages.Find.byName.word:GetText()"), f"{TANK} is on the list")
    s.step(6)
    s.same("and once", sent(s, "D", PLAYER), 1)


def apart_from_a_crowd(s):
    """The player can only be reached by whisper, a hundred others hear the channel."""
    meet(s, APART, switch_on=False)
    s.tank.do("W.StartTanking()")
    crowd(s, 100)
    s.step(5)
    s.tank.do("W.StopTanking()")
    s.step(5)
    s.player.slash(TANK)
    s.step(3)
    s.tank.do("W.StartTanking()")
    s.step(3)
    s.same("who asked in vain hears it first", tanks(s.player), [TANK])
    s.step(70)
    s.tank.do("W.StopTanking()")
    s.step(3)
    s.same("and the end, too", tanks(s.player), [])


def the_eleventh_from_chat(s):
    meet(s, APART)
    s.player.g.Fire("CHAT_MSG_CHANNEL", "Tank LFG", TANK)
    for i in range(12):
        s.step(1)
        s.join(Silent(f"Chatter {i}"))
        s.player.g.Fire("CHAT_MSG_CHANNEL", "Tank LFG", f"Chatter {i}")
    s.player.slash("")
    s.step(90)
    s.same("has a turn, too", tanks(s.player), [TANK])


def offline_at_the_switch(s):
    s.clients, s.log = [], []
    s.tank = s.join(Client(TANK, "PALADIN", 48, db=knows(PLAYER), setup=APART + f" FRIENDS = {{ {{ name = '{PLAYER}', connected = false }} }}"))
    s.step(20)
    s.tank.do("W.StartTanking()")
    s.step(30)
    s.player = s.join(Client(PLAYER, "MAGE", 44))
    s.tank.do("FRIENDS[1].connected = true")
    s.step(125)
    s.same("told when they log in", tanks(s.player), [TANK])


def an_answer_after_a_long_wait(s):
    meet(s, APART, switch_on=False)
    s.player.slash("")
    s.step(3)
    s.player.g.ME.locked = True
    s.player.slash(TANK)
    s.step(120)
    s.player.g.ME.locked = False
    s.step(12)
    s.same("counts", s.player.ev("UI.pages.Find.byName.word:GetText()"), f"{TANK} has TankMe and is not tanking now")
    said = set()
    s.player.click("UI.pages.Find.look.go")
    for _ in range(40):
        s.step(.25)
        said.add(s.player.ev("UI.pages.Find.byName.word:GetText()"))
    s.same("and stays when they are asked again", said, {f"{TANK} has TankMe and is not tanking now"})


def a_note_nobody_saw(s):
    meet(s)
    asks(s, "Ana")
    asks(s, "Bob")
    s.step(1)
    hear(s.tank, "C~2~1", "WHISPER", "Bob")
    heard = set()
    for _ in range(40):
        s.step(.25)
        heard.add(s.tank.note())
    s.same("is not taken back", heard, {"Ana wants you as tank", None})


def found_one_already(s):
    meet(s, switch_on=False)
    warrior = s.join(Client(OTHER_TANK, "WARRIOR", 50))
    s.player.g.ME.leader = True
    set_group(s.player, ["Una"])
    s.player.slash("")
    s.step(15)
    s.tank.do("W.StartTanking()")
    s.step(2)
    ask(s)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    set_group(s.player, ["Una", TANK])
    s.player.slash("")
    s.step(10)
    warrior.do("W.StartTanking()")
    s.step(3)
    s.same("who has a tank needs no note about another one", s.player.note(), None)


def a_tank_while_the_settings_are_open(s):
    meet(s, switch_on=False)
    s.player.slash("")
    s.step(3)
    s.player.do("UI.OpenSettings()")
    s.step(1)
    s.tank.do("W.StartTanking()")
    s.step(3)
    s.same("the list is hidden, so a note says it", s.player.note(), "Torvald is tanking now. Click to ask.")
    s.errors("settings")


def a_sign_right_after_a_reload(s):
    """In the first seconds after a /reload the game can give back what goes into a good channel."""
    meet(s, switch_on=False)
    s.clients.remove(s.tank)
    db = "{ chars = { ['torvald stone'] = { open = 1799999990 } } }"
    s.tank = s.join(Client(TANK, "PALADIN", 48, db=db, setup=f"""
        NOW = {s.player.g.NOW}
        IN = {{ TankMeHire = 1, TankMeHireTwo = 1 }}
        C_Timer.After(0, function()
            local send, start = C_ChatInfo.SendAddonMessage, NOW
            C_ChatInfo.SendAddonMessage = function(prefix, text, route, target)
                if route == "CHANNEL" and NOW - start < 6 then BACK = (BACK or 0) + 1 return 7 end
                return send(prefix, text, route, target)
            end
        end)
    """))
    s.step(20)
    s.check("the sign came back", (s.tank.g.BACK or 0) > 0, s.tank.g.BACK)
    s.same("the channels are kept", [s.tank.g.JOINS, s.tank.ev("W.Wire.Online()"), tanks(s.player)], [0, True, [TANK]])


def one_invite_for_two_old_yeses(s):
    meet(s)
    warrior = second_tank(s)
    ask(s)
    ask(s, OTHER_TANK)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    warrior.do("W.Accept(W.queue[1].id)")
    s.step(1)
    s.same("two yeses, two invites from the tanks", [s.player.ev("W.AskCount()"), s.player.g.INVITED], [2, None])
    s.player.g.ME.leader = True
    set_group(s.player, ["Una"])
    s.step(6)
    s.same("a friend joins: one tank is invited", list(s.player.g.INVITES.values()), [TANK])
    s.same("the other one is free", [s.player.ev("W.AskCount()"), warrior.ev("#W.queue")], [1, 0])
    s.errors("two old yeses")


def a_name_that_comes_late(s):
    """The first tank joined, and the game does not say their name yet."""
    meet(s)
    warrior = second_tank(s)
    s.player.g.ME.leader = True
    set_group(s.player, ["Una"])
    ask(s)
    ask(s, OTHER_TANK)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    set_group(s.tank, [PLAYER, "Una"])
    set_group(s.player, ["Una", "Unknown"])
    s.step(4)
    warrior.do("W.Accept(W.queue[1].id)")
    s.step(1)
    s.same("the second one is not invited, too", list(s.player.g.INVITES.values()), [TANK])


STEPS = tuple(step for name, step in list(globals().items())
              if callable(step) and getattr(step, "__module__", "") == __name__ and hasattr(step, "__code__")
              and step.__code__.co_varnames[:step.__code__.co_argcount] == ("s",) and name not in ("second_tank", "crowd"))

if __name__ == "__main__":
    sys.exit(run("Things that once went wrong.", STEPS))
