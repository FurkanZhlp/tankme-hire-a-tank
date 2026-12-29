"""Small things that once went wrong, each in its own short story. GPL-3.0-only (see LICENSE).

    python tests/cases.py

Unlike tests/flow.py, the steps do not build on each other: each one starts with fresh players.
"""
import sys

from client import Client
from flow import hear, run, set_group


def tank_and_player(s, seconds=20):
    """A fresh tank who is open for Zul'Farrak and a fresh player, both known to each other."""
    s.clients = []
    s.player = s.join(Client("Mirelle Dawn", "MAGE", 44))
    s.tank = s.join(Client("Torvald Stone", "PALADIN", 48))
    s.step(seconds)
    s.tank.do("local me = W.Char() me.dungeons, me.price = { zf = true }, 20000 W.OpenService()")
    s.step(3)


def book(s):
    """The player books the tank and joins the group."""
    s.player.do(f"W.Request('{s.tank.key}', 'zf')")
    s.step(2)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(2)
    s.tank.do("W.InviteCustomer(W.queue[1].id) ME.leader = true")
    s.step(2)
    s.group(s.player, s.tank)
    s.step(2)


def the_first_question_is_not_lost(s):
    s.clients = []
    tank = s.join(Client("Torvald Stone", "PALADIN", 48))
    s.step(20)
    tank.do("local me = W.Char() me.dungeons = { zf = true } W.OpenService()")
    s.step(20)
    player = s.join(Client("Mirelle Dawn", "MAGE", 44))
    s.step(2)
    player.slash("")  # (before the channel is joined, so this question goes nowhere)
    s.step(28)  # (less than a minute since the tank's last beacon: only an answer can bring them here)
    s.same("a window opened right after login still finds the tanks", player.ev("#W.TanksSorted()"), 1)
    s.errors("early window")


def requests_count_only_as_whispers(s):
    tank_and_player(s)
    hear(s.tank, "R~1~77~zf~20000~MAGE~44~DAMAGER~1~0~0", "CHANNEL", "Stranger")
    s.same("a request on the channel is ignored", s.tank.ev("W.QueueCount()"), 0)
    hear(s.tank, "R~1~77~zf~20000~MAGE~44~DAMAGER~1~0~0", "WHISPER", "Stranger")
    s.same("as a whisper it counts", s.tank.ev("W.QueueCount()"), 1)
    s.step(3700)
    s.same("a player who never comes back leaves the line", s.tank.ev("W.QueueCount()"), 0)
    s.errors("requests")


def one_player_cannot_fill_the_line_of_messages(s):
    tank_and_player(s)
    for i in range(100):
        hear(s.tank, f"R~1~{i}~brd~20000~MAGE~44~DAMAGER~1~0~0", "WHISPER", "Stranger")
    s.player.do(f"W.Request('{s.tank.key}', 'zf')")
    s.step(1)
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(12)
    s.same("an answer still gets through", s.player.ev("W.ride.state"), "accepted")


def a_hidden_tank_still_finishes_the_booking(s):
    tank_and_player(s)
    book(s)
    s.same("in the group", s.player.ev("W.ride.state"), "ingroup")
    s.player.do(f"W.db.blocked['{s.tank.key}'] = 'Torvald Stone'")
    s.tank.do("W.FinishRun()")
    s.step(2)
    s.same("the end of the run arrives", s.player.ev("W.ride.state"), "done")
    s.same("one run for the tank", s.tank.ev("W.Char().runCount"), 1)
    hear(s.tank, f"S~1~{s.tank.ev('W.Char().log[1].id')}~x", "WHISPER", s.player.name)
    hear(s.tank, f"S~1~{s.tank.ev('W.Char().log[1].id')}~4.5", "WHISPER", s.player.name)
    s.same("nonsense is no rating", s.tank.ev("W.Char().starCount"), 0)
    s.errors("hidden tank")


def leaving_early(s):
    tank_and_player(s)
    book(s)
    s.group()
    s.step(25)
    s.same("a group of a minute is no run", (s.tank.ev("W.Char().runCount"), s.tank.ev("#W.Char().log")), (0, 0))
    s.step(420)
    s.player.do("W.DismissRide()")
    book(s)
    s.clients = [s.tank]  # (the player's game is gone: nothing is heard from it)
    s.group()
    s.step(35)
    s.same("nor is one that comes much later", (s.tank.ev("W.Char().runCount"), s.tank.ev("#W.Char().log")), (0, 0))
    s.errors("leaving early")


def a_client_in_another_language(s):
    for locale in ("ruRU", "frFR", "deDE", "koKR"):
        s.clients = []
        client = s.join(Client("Mirelle Dawn", "MAGE", 44, locale=locale))
        s.same(f"{locale}: English words with English plurals",
               (client.ev("W.Plural(0, '%d run', '%d runs')"), client.ev("W.Plural(3, '%d run', '%d runs')"),
                client.ev("W.Locale.Decimal('4.8')")), ("0 runs", "3 runs", "4.8"))
        client.slash("")
        s.step(3)
        s.errors(locale)


def questions_every_second(s):
    tank_and_player(s)
    start = len(s.log)
    for i in range(230):  # (without an answer to the list, a tank is gone after 200 seconds)
        hear(s.tank, f"R~1~{i}~zf~100~ROGUE~20~DAMAGER~1~0~0", "WHISPER", "Griefer")
        s.step(1)
    s.same("one player who asks all the time takes no tank off the list", s.player.ev("#W.TanksSorted()"), 1)
    beacons = [text for name, text in s.log[start:] if name == s.tank.name and text.startswith("D~")]
    s.check("and does not make them shout", len(beacons) <= 18, str(len(beacons)))
    for i in range(230):
        for n in range(3):
            hear(s.tank, f"R~1~{i}~zf~100~ROGUE~20~DAMAGER~1~0~0", "WHISPER", f"Griefer{(i + n * 7) % 30}")
        s.step(1)
    s.same("nor do thirty of them", s.player.ev("#W.TanksSorted()"), 1)
    s.errors("questions")


def a_click_goes_before_sixty_answers(s):
    tank_and_player(s)
    s.player.do(f"W.Request('{s.tank.key}', 'zf')")
    s.step(1)
    for i in range(30):
        for n in range(3):
            hear(s.tank, f"R~1~{n}~brd~100~ROGUE~20~DAMAGER~1~0~0", "WHISPER", f"Stranger{i}")
    s.tank.do("W.Accept(W.queue[1].id)")
    s.step(3)
    s.same("the player hears at once that the tank takes them", s.player.ev("W.ride.state"), "accepted")


def a_player_asks_again_and_again(s):
    tank_and_player(s)
    s.tank.do("SOUNDS = 0 function PlaySoundFile() SOUNDS = SOUNDS + 1 return true end PlaySound = PlaySoundFile")
    for i in range(20):
        hear(s.tank, f"R~1~{i}~zf~20000~ROGUE~44~DAMAGER~1~0~0", "WHISPER", "Griefer")
        s.step(1)
    s.same("one sound, not twenty", s.tank.ev("SOUNDS"), 1)
    s.tank.do("UI.Toggle(true) UI.SelectTab('Tank')")
    s.step(1)
    s.tank.do("UI.pages.Tank.view.rows[1].look:Click('RightButton')")
    s.same("a right-click takes them out of the line", s.tank.ev("W.QueueCount()"), 0)
    s.step(20)
    hear(s.tank, "R~1~77~zf~20000~ROGUE~44~DAMAGER~1~0~0", "WHISPER", "Griefer")
    s.same("and they stay out", s.tank.ev("W.QueueCount()"), 0)
    s.errors("again and again")


def nobody_waits_who_was_told_nothing(s):
    tank_and_player(s)
    hear(s.tank, "R~1~77~zf~20000~MAGE~44~DAMAGER~1~0~0", "WHISPER", "Stranger")
    s.step(80)
    s.same("their own client waits a minute", s.tank.ev("W.QueueCount()"), 1)
    s.step(20)
    s.same("then the row goes too", s.tank.ev("W.QueueCount()"), 0)


def the_last_dungeon_is_switched_off(s):
    tank_and_player(s)
    s.tank.do("UI.Toggle(true) UI.SelectTab('Tank') W.Char().dungeons = {} W.BeaconSoon(1)")
    s.step(4)
    s.same("a tank without a dungeon is on no list", s.player.ev("#W.TanksSorted()"), 0)
    s.same("and is told so", s.tank.ev("UI.pages.Tank.view.hero.title:GetText()"), "No dungeon picked")
    s.tank.do("W.Char().dungeons = { zf = true } W.BeaconSoon(1)")
    s.step(4)
    s.same("the next one brings them back", s.player.ev("#W.TanksSorted()"), 1)
    s.errors("no dungeon")


def the_channel_is_left(s):
    tank_and_player(s)
    s.tank.do("UI.Toggle(true) UI.SelectTab('Tank')")
    s.step(1)
    s.same("the page says so", s.tank.do("""
        CHANNEL = nil
        UI.RefreshNow()
        return UI.pages.Tank.view.empty.text:GetText()
    """), "Not connected to TankMe's network. Trying again.")
    s.step(65)
    s.same("an open tank goes back into it", s.tank.ev("W.Wire.Online()"), True)
    s.tank.do("CHANNELS = {} OPENCHAT = nil UI.pages.Tank.view.ad:Click()")
    s.same("without the group channel the advert goes nowhere, not to /say", s.tank.g.OPENCHAT, None)
    s.errors("channel")


def the_game_holds_messages_back(s):
    tank_and_player(s)
    s.tank.g.ME.inside = True  # (busy: the player gets a place in line)
    s.player.do(f"W.Request('{s.tank.key}', 'zf')")
    s.tank.g.ME.locked = True
    s.step(30)
    s.same("nothing arrives during the fight", s.player.ev("W.ride.state"), "requesting")
    s.tank.g.ME.locked = False
    s.step(4)
    s.same("everything after it", s.player.ev("W.ride.state"), "queued")
    s.errors("lock")


def names_with_a_realm(s):
    s.realm = "-CAMWOWEU4Realm7PvE"
    try:
        tank_and_player(s)
        s.player.do(f"W.Request('{s.tank.key}', 'zf')")
        s.step(2)
        s.tank.do("W.Accept(W.queue[1].id) W.InviteCustomer(W.queue[1].id)")
        s.step(2)
        s.same("messages arrive, whatever stands behind the name", s.player.ev("W.ride.state"), "invited")
        s.same("the invite goes to the whole name", s.tank.g.INVITED, "Mirelle Dawn")
        s.tank.do("UI.K.whisper(W.queue[1].name, 'Hi')")
        s.same("the chat box takes it with a hyphen", s.tank.g.OPENCHAT, "/w Mirelle-Dawn Hi")
        s.errors("realm")
    finally:
        s.realm = ""


def an_invite_that_goes_away(s):
    tank_and_player(s)
    s.player.do(f"W.Request('{s.tank.key}', 'zf')")
    s.step(2)
    s.tank.do("W.Accept(W.queue[1].id) W.InviteCustomer(W.queue[1].id)")
    s.step(2)
    s.player.g.Fire("PARTY_INVITE_REQUEST", s.tank.name)
    s.same("there is an invite", s.player.ev("W.groupInvite"), s.tank.key)
    s.player.g.Fire("PARTY_INVITE_CANCEL")
    s.same("the game takes it back", s.player.ev("W.groupInvite"), None)
    s.player.g.Fire("PARTY_INVITE_REQUEST", s.tank.name)
    s.step(62)
    s.same("one that was turned down does not stand for ever", s.player.ev("W.groupInvite"), None)
    s.player.do("AcceptGroup = function() error('no') end POPUP = { which = 'PARTY_INVITE' }")
    s.player.g.Fire("PARTY_INVITE_REQUEST", s.tank.name)
    s.same("when joining fails", s.player.ev("W.AcceptInvite()"), False)
    s.check("the game's box stays", s.player.ev("POPUP ~= nil and DECLINED == nil"))
    s.errors("invite")


def the_group_blinks(s):
    tank_and_player(s)
    book(s)
    s.group()
    s.step(5)
    s.group(s.player, s.tank)
    s.step(25)
    s.same("a moment without the tank ends nothing", s.player.ev("W.ride.state"), "ingroup")
    s.player.g.ME.inside = True
    s.player.g.Fire("PLAYER_ENTERING_WORLD", False, False)
    s.step(100)
    s.group()
    s.step(10)
    s.same("nor inside", s.player.ev("W.ride.state"), "inside")
    s.step(12)
    s.same("then the run is over", s.player.ev("W.ride.state"), "done")
    took = s.player.ev("W.db.runs[1].took")
    s.check("without the time that was waited", 95 <= took <= 104, str(took))
    s.errors("blink")


def gear_that_comes_late(s):
    tank_and_player(s)
    for client in (s.player, s.tank):
        client.do("Wear('plate')")
    clients, s.clients = s.clients, [s.player]
    s.player.do(f"W.AskGear('{s.tank.key}', '{s.tank.name}')")
    question = s.player.g.SENT[1][2]
    s.step(13)
    s.same("no answer for a while", s.player.ev(f"W.gear['{s.tank.key}'].state"), "silent")
    s.clients = clients
    hear(s.tank, question, "WHISPER", s.player.name)
    s.step(3)
    s.same("a late one counts", s.player.ev(f"W.gear['{s.tank.key}'].state"), "have")

    book(s)
    s.tank.do("W.CloseService()")
    before = len([text for _, text in s.log if text.startswith("E~")])
    hear(s.tank, "G~1", "WHISPER", s.player.name)
    s.step(12)
    s.same("a tank who closed shows nothing", len([text for _, text in s.log if text.startswith("E~")]), before)

    s.tank.do("HEARD = 0 W.Listen('GEAR', function() HEARD = HEARD + 1 end)")
    s.tank.g.Fire("GET_ITEM_INFO_RECEIVED", 999999, None)
    s.tank.g.Fire("UNIT_INVENTORY_CHANGED", "player")
    s.step(1)
    s.same("no piece like that, and nothing new: no work", s.tank.ev("HEARD"), 0)
    s.tank.do("WORN[7] = WORN[7]:gsub('(item:%d+):', '%1:2583', 1)")
    s.tank.g.Fire("UNIT_INVENTORY_CHANGED", "player")
    s.step(1)
    s.same("an enchant on a worn piece is seen", s.tank.ev("W.MyGear()[7].enchant"), 2583)
    s.errors("late gear")


def the_automatic_price_after_login(s):
    s.clients = []
    others = [s.join(Client(name, "WARRIOR", 60)) for name in ("Ayla Reed", "Borgut")]
    s.step(20)
    for other in others:
        other.do("local me = W.Char() me.dungeons, me.price = { brd = true }, 20000 W.OpenService()")
    s.step(3)
    tank = s.join(Client("Torvald Stone", "PALADIN", 60, db="""{ chars = { ["torvald stone"] =
        { setUp = true, pricing = "auto", dungeons = { brd = true } } } }"""))
    tank.slash("")
    tank.do("UI.SelectTab('Tank')")
    s.step(1)
    alone = tank.W.MyPrice("brd")
    s.step(25)
    tank.do("W.OpenService()")
    s.step(3)
    s.same("the character is the saved one", tank.ev("W.Char().pricing"), "auto")
    s.check("the others count as soon as they are known", tank.W.MyPrice("brd") < alone, f"{alone} -> {tank.W.MyPrice('brd')}")
    s.errors("price after login")


def both_leave_at_the_same_moment(s):
    tank_and_player(s)
    book(s)
    s.step(360)
    s.group()
    s.step(35)
    s.same("six minutes in a group and no dungeon", s.player.ev("W.ride.state"), "cancelled")
    s.same("the tank believes the player: no run", (s.tank.ev("W.Char().runCount"), s.tank.ev("#W.Char().log")), (0, 0))

    tank_and_player(s)
    book(s)
    for client in (s.player, s.tank):
        client.g.ME.inside = True
        client.g.Fire("PLAYER_ENTERING_WORLD", False, False)
    s.step(200)
    s.group()
    s.step(35)
    s.same("a short one inside is a run", s.player.ev("W.ride.state"), "done")
    s.same("for both", (s.tank.ev("W.Char().runCount"), s.tank.ev("#W.Char().log")), (1, 1))
    s.errors("both leave")


def a_second_request_gets_its_note_later(s):
    tank_and_player(s)
    s.tank.do("NOTES = {} local real = UI.Toast function UI.Toast(text, ...) NOTES[#NOTES + 1] = text return real(text, ...) end")

    def notes():
        return s.tank.do("local all = table.concat(NOTES, '; ') NOTES = {} return all")

    def ask(number):
        hear(s.tank, f"R~1~{number}~zf~20000~MAGE~44~DAMAGER~1~0~0", "WHISPER", "Lumi Vale")

    def cancel(number):
        hear(s.tank, f"C~1~{number}", "WHISPER", "Lumi Vale")

    ask(1)
    s.same("the first request is told at once", notes(), "Lumi wants a tank for Zul'Farrak")
    s.step(3)
    cancel(1)
    s.same("so is the end of it", notes(), "Lumi cancelled")
    s.step(3)
    for number in (2, 3):
        ask(number)
        s.step(1)
        cancel(number)
        s.step(1)
    s.same("who asks and cancels again and again is not heard", notes(), "")
    ask(9)
    s.step(5)
    s.same("a request that stays waits for its note", notes(), "")
    s.step(20)
    s.same("and gets it", notes(), "Lumi wants a tank for Zul'Farrak")
    s.errors("notes")


def only_tank_classes_tank(s):
    tank_and_player(s)
    s.player.do("local me = W.Char() me.dungeons, me.setUp = { zf = true }, true")
    s.same("a mage cannot open", s.player.do("return W.OpenService()"), (False, "class"))
    s.same("and is not open", s.player.ev("W.service.open"), False)
    for name, tank_class, wanted in (("Ayla Reed", "WARRIOR", True), ("Borgut", "DRUID", True), ("Lumi Vale", "MAGE", False), ("Odd One", "?", False)):
        hear(s.player, f"D~1~open~{tank_class}~60~0~4~3~40~6000~5000~300~S~n~1~3~500~00kO~~", "CHANNEL", name)
        s.same(f"a beacon of a {tank_class}", s.player.ev(f"W.Tank('{name.lower()}') ~= nil"), wanted)

    s.player.do("PLAYERS['Player-1-1'], PLAYERS['Player-1-2'] = 'ROGUE', 'DRUID'")
    for name, guid, wanted in (("Sly Fox", "Player-1-1", 0), ("Big Bear", "Player-1-2", 1), ("Far Away", "Player-1-3", 2)):
        s.player.g.Fire("CHAT_MSG_CHANNEL", "tank lfg zf", name, "", "2. Trade", "", "", 0, 2, "Trade", 0, 7, guid)
        s.same(f"{name} offers to tank in chat", s.player.ev("#W.Heard('tank')"), wanted)
    s.player.g.Fire("CHAT_MSG_CHANNEL", "lf tank zf", "Sly Fox", "", "2. Trade", "", "", 0, 2, "Trade", 0, 8, "Player-1-1")
    s.same("everybody may look for one", s.player.ev("#W.Heard('group')"), 1)
    s.errors("tank classes")


def pull_without_the_games_countdown(s):
    tank_and_player(s)
    s.tank.g.C_PartyInfo.DoCountdown = None
    set_group(s.tank, ["Mirelle Dawn"])
    s.same("the pull is told in party chat", s.tank.ev("W.Pull(5)"), True)
    s.check("and the clock runs", s.tank.ev("W.pullAt ~= nil"))
    s.errors("pull")


STEPS = (
    the_first_question_is_not_lost,
    requests_count_only_as_whispers,
    one_player_cannot_fill_the_line_of_messages,
    a_hidden_tank_still_finishes_the_booking,
    leaving_early,
    a_client_in_another_language,
    questions_every_second,
    a_click_goes_before_sixty_answers,
    a_player_asks_again_and_again,
    nobody_waits_who_was_told_nothing,
    the_last_dungeon_is_switched_off,
    the_channel_is_left,
    the_game_holds_messages_back,
    names_with_a_realm,
    an_invite_that_goes_away,
    the_group_blinks,
    gear_that_comes_late,
    the_automatic_price_after_login,
    both_leave_at_the_same_moment,
    a_second_request_gets_its_note_later,
    only_tank_classes_tank,
    pull_without_the_games_countdown,
)

if __name__ == "__main__":
    sys.exit(run("Small things that once went wrong.", STEPS))
