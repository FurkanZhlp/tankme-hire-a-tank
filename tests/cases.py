"""How players reach each other and what happens around that, each in its own short story.
GPL-3.0-only (see LICENSE).

    python tests/cases.py

Unlike tests/flow.py, the steps do not build on each other: each one starts with fresh players.
"""
import sys

from client import Client
from flow import go, hear, label, line, row, rows, run, set_group, tanks

PLAYER, TANK = "Mirelle Dawn", "Torvald Stone"
APART = "COPY = 2"  # the tank sits in another copy of every channel, the way layers and servers part people


def meet(s, tank_setup="", player_setup="", player_db=None, seconds=20, switch_on=True):
    """A fresh tank who is on the list and a fresh player; the setups run before the addon loads."""
    s.clients, s.log = [], []
    s.tank = s.join(Client(TANK, "PALADIN", 48, setup=tank_setup))
    s.player = s.join(Client(PLAYER, "MAGE", 44, db=player_db, setup=player_setup))
    s.step(seconds)
    if switch_on:
        s.tank.do("W.StartTanking()")
        s.step(3)


def knows(name):
    """The saved settings of a player who met somebody with TankMe before."""
    return f"{{ people = {{ ['{name.lower()}'] = {{ name = '{name}', at = 1799990000, tank = true }} }} }}"


# ---------------------------------------------------------------------------------------------------------------------
# Finding each other without a common channel
# ---------------------------------------------------------------------------------------------------------------------
def strangers_apart_do_not_see_each_other(s):
    meet(s, APART)
    s.player.slash("")
    s.step(10)
    s.same("the test keeps them apart", tanks(s.player), [])


def a_friend_is_found(s):
    meet(s, APART, f"FRIENDS = {{ {{ name = '{TANK}', connected = true }}, {{ name = 'Una', connected = false }} }}")
    s.player.slash("")
    s.step(2)
    s.same("a friend on another layer", tanks(s.player), [TANK])
    s.check("who is offline is not asked", not any(to == "Una" for _, _, _, to in s.log))
    s.player.click(go("Find", TANK))
    s.step(1)
    s.same("the request arrives there", s.tank.ev("W.Waiting()"), 1)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    s.same("and the answer comes back", line(s.player, "Find", TANK), "Yes! Their invite is on its way")
    s.errors("friend")


def the_tanks_friend_hears_of_it(s):
    meet(s, APART + f" FRIENDS = {{ {{ name = '{PLAYER}', connected = true }} }}")
    s.same("the tank told a friend who did not even look", tanks(s.player), [TANK])
    s.tank.do("W.StopTanking()")
    s.step(2)
    s.same("and told them that it is over", tanks(s.player), [])


def a_battle_net_friend_is_found(s):
    meet(s, APART, f"BNET = {{ {{ characterName = '{TANK}', isOnline = true, factionName = 'Horde' }}, {{ characterName = 'Alma', isOnline = true, factionName = 'Alliance' }} }}")
    s.player.slash("")
    s.step(2)
    s.same("a Battle.net friend", tanks(s.player), [TANK])
    s.check("nobody of the other side is asked", not any(to == "Alma" for _, _, _, to in s.log))


def somebody_met_before_is_found(s):
    meet(s, APART, player_db=knows(TANK))
    s.player.slash("")
    s.step(2)
    s.same("somebody met with TankMe before", tanks(s.player), [TANK])


def a_whisper_is_enough(s):
    meet(s, APART)
    s.player.g.Fire("CHAT_MSG_WHISPER", "hey, I tank", TANK)
    s.player.slash("")
    s.step(2)
    s.same("whoever whispered is asked", tanks(s.player), [TANK])


def the_target_is_asked(s):
    meet(s, APART)
    s.player.g.ME.target = TANK
    s.player.slash("")
    s.step(2)
    s.same("the player in front of me", tanks(s.player), [TANK])


def asked_by_name(s):
    meet(s, APART)
    s.player.slash(TANK.replace(" ", "-").lower())
    s.step(2)
    s.same("/tankme name, in small letters", tanks(s.player), [TANK])
    s.player.slash(TANK)
    s.step(1)
    s.same("the page says so", s.player.ev("UI.pages.Find.byName.word:GetText()"), f"{TANK} is on the list")
    s.tank.do("W.StopTanking()")
    s.step(2)
    s.player.type("UI.pages.Find.byName.field", TANK)
    s.step(2)
    s.same("they have TankMe", s.player.ev("UI.pages.Find.byName.word:GetText()"), f"{TANK} has TankMe and is not tanking now")
    s.player.type("UI.pages.Find.byName.field", "Nobody Atall")
    s.step(2)
    s.same("nobody there", s.player.ev("UI.pages.Find.byName.word:GetText()"), "Nobody Atall is not online, or the name is different")
    s.errors("by name")


def one_knows_the_other(s):
    """The player knows Una, Una knows the tank: that is enough."""
    meet(s, APART, f"FRIENDS = {{ {{ name = 'Una', connected = true }} }}", switch_on=False)
    s.join(Client("Una", "PRIEST", 50, setup=f"COPY = 3 FRIENDS = {{ {{ name = '{TANK}', connected = true }} }}"))
    s.step(20)
    s.tank.do("W.StartTanking()")
    s.step(1)
    s.clients[2].slash("")
    s.step(3)
    s.player.slash("")
    s.step(3)
    s.same("a friend's friend", tanks(s.player), [TANK])
    s.errors("gossip")


def a_guild_is_enough(s):
    guild = "ME.guild = 'Ironhold' REFUSED = { TankMeHire = true, TankMeHireTwo = true }"
    meet(s, guild, guild)
    s.same("without any channel", s.player.ev("W.Wire.Online()"), False)
    s.same("the guild carries it", tanks(s.player), [TANK])


def one_of_two_channels_is_enough(s):
    meet(s, "REFUSED = { TankMeHire = true }", "REFUSED = { TankMeHire = true }")
    s.same("the second channel carries it", tanks(s.player), [TANK])
    s.same("joined", s.player.ev("W.Wire.Online()"), True)
    s.player.do("REFUSED = {}")
    s.step(120)
    s.check("the first is tried again", s.player.ev("W.Wire.Index('TankMeHire') ~= nil"))


def a_lonely_channel_is_joined_again(s):
    meet(s, APART)
    s.step(330)
    s.tank.do("COPY = 1")
    s.step(300)
    s.same("still apart", tanks(s.player), [])
    s.tank.slash("tank")
    s.tank.click("UI.pages.Tank.look.go")
    s.step(8)
    s.same("out and in again brings the tank back", tanks(s.player), [TANK])
    s.errors("renew")


# ---------------------------------------------------------------------------------------------------------------------
# Players who are not there
# ---------------------------------------------------------------------------------------------------------------------
def nobody_there_stays_out_of_the_chat(s):
    meet(s, player_db=knows("Gone Away"))
    s.player.slash("")
    s.step(3)
    s.check("somebody was asked who is not online", any(to == "Gone Away" for _, _, _, to in s.log))
    s.check("the game's line about it is hidden", "Gone Away" not in " ".join(s.player.g.CHAT.values()))
    asked = sum(to == "Gone Away" for _, _, _, to in s.log)
    s.step(200)
    s.same("and they are left alone for a while", sum(to == "Gone Away" for _, _, _, to in s.log), asked)
    s.player.g.SystemLine("No player named 'Pia' is currently playing.")
    s.check("a line about the player's own whisper stays", "'Pia'" in " ".join(s.player.g.CHAT.values()))


def a_tank_who_logs_out_ends_the_request(s):
    meet(s)
    s.player.slash("")
    s.step(1)
    s.clients.remove(s.tank)
    s.player.click(go("Find", TANK))
    s.step(1)
    s.same("the request ends at once", s.player.ev("W.AskCount()"), 0)
    s.same("the tank leaves the list", tanks(s.player), [])
    s.errors("gone")


def a_silent_tank(s):
    meet(s)
    s.player.slash("")
    s.step(1)
    s.tank.do("W.Wire.On('R', function() end)")
    s.player.click(go("Find", TANK))
    s.step(25)
    s.same("the row offers a whisper", label(s.player, "Find", TANK), "Whisper")
    s.same("asked twice", sum(text.startswith("R~") for _, text, _, _ in s.log), 2)
    s.player.click(row("Find", TANK) + ".no")
    s.same("and can be given up", s.player.ev("W.AskCount()"), 0)


def tanks_disappear_when_nothing_is_heard(s):
    meet(s)
    s.clients.remove(s.tank)
    s.step(230)
    s.same("off the list", tanks(s.player), [])


# ---------------------------------------------------------------------------------------------------------------------
# Logging in, out and /reload
# ---------------------------------------------------------------------------------------------------------------------
def the_first_question_is_not_lost(s):
    s.clients = []
    s.tank = s.join(Client(TANK, "PALADIN", 48))
    s.step(20)
    s.tank.do("W.StartTanking()")
    s.step(20)
    player = s.join(Client(PLAYER, "MAGE", 44))
    s.step(2)
    player.slash("")  # (before the channel is joined, so this question goes nowhere)
    s.step(18)  # (less than a minute since the tank's last beacon: only an answer can bring them here)
    s.same("a window opened right after login still finds the tanks", tanks(player), [TANK])
    s.errors("early window")


def reload(s, seconds):
    """The tank's client again after a break, with what it saved."""
    saved = s.tank.ev("""(function()
        local function text(v)
            if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
            local parts = {}
            for k, x in pairs(v) do parts[#parts + 1] = "[" .. text(k) .. "] = " .. text(x) end
            return "{ " .. table.concat(parts, ", ") .. " }"
        end
        return text(TankMeHireDB)
    end)()""")
    s.clients.remove(s.tank)
    now = s.tank.g.NOW + seconds
    s.tank = s.join(Client(TANK, "PALADIN", 48, db=saved, setup=f"NOW = {now}"))
    s.step(20)


def a_reload_keeps_the_tank_on_the_list(s):
    meet(s)
    s.tank.do("W.SetNote('calm runs')")
    reload(s, 5)
    s.same("still tanking after a /reload", s.tank.ev("W.TankState()"), "open")
    s.same("with the same note", s.player.ev(f"W.tanks['{TANK.lower()}'].note"), "calm runs")
    reload(s, 3600)
    s.same("not after an hour", s.tank.ev("W.TankState()"), "closed")
    s.tank.do("W.StartTanking() W.StopTanking()")
    reload(s, 5)
    s.same("nor after switching off", s.tank.ev("W.TankState()"), "closed")
    s.errors("reload")


def old_settings_are_cleaned(s):
    s.clients = []
    old = s.join(Client(TANK, "PALADIN", 48, db="""{ theme = 'warlord', role = 'HEALER', favourites = { x = true }, runs = { 1 }, people = { a = 1, b = { name = 'B' } },
        chars = { ['torvald stone'] = { note = 'hello', price = 5, dungeons = { zf = true } }, odd = 5 }, blocked = { z = 'Z' } }"""))
    s.step(140)
    s.same("the note stays", old.ev("W.Char().note"), "hello")
    s.check("prices and dungeons are gone", old.ev("W.Char().price == nil and W.Char().dungeons == nil and W.db.runs == nil and W.db.role == nil"))
    s.check("the look and the hidden players stay", old.ev("W.db.theme == 'warlord' and W.db.blocked.z == 'Z'"))
    s.check("broken entries are gone", old.ev("next(W.db.people) == nil and W.db.chars.odd == nil"))
    s.errors("old settings")


# ---------------------------------------------------------------------------------------------------------------------
# What others send
# ---------------------------------------------------------------------------------------------------------------------
def requests_count_only_as_whispers(s):
    meet(s)
    hear(s.tank, "R~2~77~MAGE~44~1~hi", "CHANNEL", "Stranger")
    s.same("a request on the channel is ignored", s.tank.ev("#W.queue"), 0)
    hear(s.tank, "R~2~77~MAGE~44~1~hi", "WHISPER", "Stranger")
    s.same("as a whisper it counts", s.tank.ev("#W.queue"), 1)
    s.step(700)
    s.same("a player who never comes back leaves the line", s.tank.ev("#W.queue"), 0)
    s.errors("requests")


def a_yes_needs_a_question(s):
    meet(s)
    for text in ("A~2~5", "A~2~", "P~2~5", "N~2~5~no", "C~2~5", "K~2~Una~Dorn", "R~2~", "D~2~open", "D~2~open~MAGE~10~1~x", "D~2~~~~~", "Z~2", "~", "", "D"):
        hear(s.player, text, "WHISPER", "Stranger")
        hear(s.tank, text, "WHISPER", "Stranger")
    s.step(2)
    s.same("nobody was invited", s.player.g.INVITED, None)
    s.check("names from somebody who was not asked are ignored", not any(to in ("Una", "Dorn") for _, _, _, to in s.log))
    s.same("a mage is no tank", tanks(s.player), [TANK])
    s.errors("odd messages")


def one_player_cannot_fill_the_line_of_messages(s):
    meet(s)
    s.player.slash("")
    for i in range(100):
        hear(s.tank, f"R~2~{i}~MAGE~44~1~x", "WHISPER", "Stranger")
        hear(s.tank, "Q~2", "WHISPER", f"Crowd {i}")
    s.step(1)
    s.player.click(go("Find", TANK))
    s.step(3)
    s.tank.do("for _, c in ipairs(W.queue) do if c.name == 'Mirelle Dawn' then W.Accept(c.id) break end end")
    s.step(3)
    s.same("an answer still gets through", line(s.player, "Find", TANK), "Yes! Their invite is on its way")
    s.errors("flood")


def a_click_overtakes_the_looking_around(s):
    """The tank tells fifty people that they are open; a player's request must not wait for that."""
    friends = ", ".join(f"{{ name = 'Friend {i}', connected = true }}" for i in range(25))
    meet(s, f"FRIENDS = {{ {friends} }}", switch_on=False)
    s.player.slash("")
    s.tank.do("W.StartTanking()")
    s.step(14)
    s.player.click(go("Find", TANK))
    s.step(1.5)
    s.same("the tank has it", line(s.player, "Find", TANK), "They have your request")
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1.5)
    s.same("and says yes", line(s.player, "Find", TANK), "Yes! Their invite is on its way")
    s.errors("overtaking")


def names_come_late_in_a_new_group(s):
    meet(s)
    s.player.slash("")
    s.step(1)
    s.player.click(go("Find", TANK))
    s.step(1)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(1)
    set_group(s.player, ["Unknown"])
    s.step(1)
    s.same("still waiting for the tank", s.player.ev("W.AskCount()"), 1)
    set_group(s.player, [TANK])
    s.step(1)
    s.same("then together", line(s.player, "Find", TANK), "Paladin 48 · in your group")


def another_version_is_told_once(s):
    meet(s)
    hear(s.player, "D~1~open~WARRIOR~60~0~4~3~40", "CHANNEL", "Olaf Old")
    hear(s.player, "D~1~open~WARRIOR~60~0~4~3~40", "CHANNEL", "Olga Old")
    s.step(1)
    said = [text for text in s.player.g.CHAT.values() if "older TankMe" in text]
    s.same("one line about the old version", len(said), 1)
    s.check("with the name", said and "Olaf Old" in said[0])
    s.same("not on the list", tanks(s.player), [TANK])
    s.errors("version")


def realms_behind_names(s):
    s.realm = "-CAMWOWEU4Realm7PvE"
    try:
        meet(s)
        s.player.slash("")
        s.step(1)
        s.player.click(go("Find", TANK))
        s.step(1)
        s.tank.do("W.Accept(W.queue[1].id)")
        s.same("the invite has no realm", s.tank.g.INVITED, PLAYER)
        s.step(1)
        s.same("the yes arrives", line(s.player, "Find", TANK), "Yes! Their invite is on its way")
    finally:
        s.realm = ""


def hidden_players(s):
    meet(s)
    s.player.slash("")
    s.step(1)
    s.player.click(row("Find", TANK), "RightButton")
    s.step(70)
    s.same("a hidden tank stays away", tanks(s.player), [])
    s.player.do("UI.OpenSettings() W.ShowEverybody()")
    s.step(3)
    s.same("until everybody is shown again", tanks(s.player), [TANK])
    s.errors("hidden")


# ---------------------------------------------------------------------------------------------------------------------
# The game says no
# ---------------------------------------------------------------------------------------------------------------------
def nothing_is_lost_in_a_boss_fight(s):
    meet(s)
    s.player.slash("")
    s.step(1)
    s.player.g.ME.locked = True
    s.player.click(go("Find", TANK))
    s.step(6)
    s.same("held back", s.tank.ev("#W.queue"), 0)
    s.player.g.ME.locked = False
    s.step(3)
    s.same("sent after the fight", s.tank.ev("#W.queue"), 1)


def a_trial_account_is_told(s):
    meet(s, player_setup="ME.trial = true")
    s.player.slash("")
    s.step(1)
    s.check("the page says why nobody answers", s.player.ev("UI.pages.Find.mute:IsShown()"))
    s.errors("trial")


def no_more_than_five_tanks_at_once(s):
    meet(s, switch_on=False)
    s.player.slash("")
    for i in range(7):
        hear(s.player, f"D~2~open~WARRIOR~{40 + i}~1~x", "CHANNEL", f"Tank {chr(65 + i)}")
    s.step(.5)
    s.player.do("for _, t in ipairs(W.TanksSorted()) do W.Ask(t.key) end")
    s.same("five are asked", s.player.ev("W.AskCount()"), 5)
    s.step(1)
    s.errors("five")


def only_the_leader_asks(s):
    meet(s)
    s.player.slash("")
    set_group(s.player, ["Una", "Dorn"])
    s.step(1)
    s.same("a member of a group can whisper", label(s.player, "Find", TANK), "Whisper")
    s.player.g.ME.leader = True
    set_group(s.player, ["Una", "Dorn", "Peli", "Rolf"])
    s.step(1)
    s.same("so can the leader of a full one", label(s.player, "Find", TANK), "Whisper")
    s.errors("leader")


# ---------------------------------------------------------------------------------------------------------------------
# The Group Finder and public chat
# ---------------------------------------------------------------------------------------------------------------------
LISTED = f"LISTINGS = {{ {{ name = '{TANK}', class = 'PALADIN', level = 48, tank = true }} }}"


def the_group_finder_brings_strangers_together(s):
    meet(s, APART, LISTED)
    s.player.slash("")
    s.step(3)
    s.same("a listed tank with TankMe is asked and found", tanks(s.player), [TANK])
    s.same("and stands on the list once", rows(s.player, "Find"), [TANK])
    s.same("one search", s.player.g.SEARCHES, 1)
    s.step(70)
    s.same("none without a click", s.player.g.SEARCHES, 1)
    s.errors("group finder")


def no_search_where_it_would_hurt(s):
    meet(s, player_setup=LISTED)
    s.player.g.ME.inside = True
    s.player.slash("")
    s.same("not inside a dungeon", s.player.g.SEARCHES, 0)
    s.player.g.ME.inside = False
    s.player.do("LFGBrowseFrame = { IsVisible = function() return true end }")
    s.player.click("UI.pages.Find.look.go")
    s.same("not while the game's own list is open", s.player.g.SEARCHES, 0)
    s.player.do("LFGBrowseFrame = nil")
    s.step(6)
    s.player.click("UI.pages.Find.look.go")
    s.same("now it does", s.player.g.SEARCHES, 1)
    s.player.g.Fire("LFG_LIST_SEARCH_FAILED", "throttled")
    s.same("a failure ends it", s.player.ev("W.Finder.Pending()"), False)
    s.errors("search")


CHAT = (
    ("LF1M tank ZF", "group"), ("lf tank for brd then go", "group"), ("need tank mara", "group"), ("LF tank", "group"), ("LF2M tank and healer dm west", "group"),
    ("looking for a good tank, uldaman", "group"), ("Tank LFG", "tank"), ("tank lfg zf or st", "tank"), ("60 prot warrior LFG brd", "tank"), ("LF group zf, can tank", "tank"),
    ("lf healer for zf, tank here", "tank"), ("tank lf group scholo", "tank"), ("WTS tank shield zf", None), ("LFG zf mage 44", None), ("my tank is great", None),
    ("who tanks better in raids", None), ("LF healer zf", None), ("anyone need a boost in sm", None),
)


def public_chat_is_read(s):
    meet(s)
    for text, wanted in CHAT:
        s.same(f"{text!r}", s.player.W.ReadChat(text), wanted)


def chat_can_be_switched_off(s):
    meet(s)
    s.player.slash("")
    s.player.do("W.Set('listenChat', false)")
    s.player.g.Fire("CHAT_MSG_CHANNEL", "Tank LFG", "Odo Fern")
    s.step(1)
    s.same("nobody from chat", rows(s.player, "Find"), [TANK])


def a_tank_who_comes_later_is_told(s):
    meet(s, switch_on=False)
    s.player.slash("")
    s.step(3)
    s.player.slash("")
    s.step(60)
    s.tank.do("W.StartTanking()")
    s.step(3)
    s.check("a note on screen", "is tanking now" in s.player.do("""
        local found = ""
        for i = 1, #ALL do local f = ALL[i] if f:IsVisible() and f.text and f.disc and f.text.GetText then found = found .. f.text:GetText() end end
        return found
    """))
    s.errors("later")


def status_tells_the_truth(s):
    meet(s, player_setup="REFUSED = { TankMeHireTwo = true }")
    s.step(20)
    s.player.slash("status")
    said = "\n".join(s.player.g.CHAT.values())
    for words in ("Channel TankMeHire: joined", "Channel TankMeHireTwo: refused", "My own message came back on the channel", "Tanks on the list: 1"):
        s.check(f"status: {words}", words in said, said)
    s.errors("status")


STEPS = tuple(step for name, step in list(globals().items())
              if callable(step) and getattr(step, "__module__", "") == __name__ and step.__code__.co_varnames[:1] == ("s",)
              and name not in ("meet", "reload"))

if __name__ == "__main__":
    sys.exit(run("How players reach each other.", STEPS))
