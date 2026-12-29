# Messages between players

This describes what TankMe sends to other players and how it reads what they send. It is written for protocol version 1 (`W.PROTO` in `Core/Base.lua`).

The code: `Net/Wire.lua` sends and receives, `Net/Booking.lua` holds the booking and its messages, `Net/Gear.lua` the messages about gear, `Net/Party.lua` the group commands, `Net/Chat.lua` the reader for public chat. `Core/Prices.lua` and `Core/Gear.lua` turn prices and gear into text and back.

If you only want to know what others can see about you, go to [What others can learn about you](#what-others-can-learn-about-you).

## The way a message travels

| | |
|---|---|
| Kind | Hidden addon messages, `C_ChatInfo.SendAddonMessage`. They do not show in the chat window. |
| Prefix | `TANKMEHIRE` (`W.PREFIX`) |
| Channel | `TankMeHire` (`W.CHANNEL`), a normal custom channel. Everyone on it gets the same messages. |
| To everyone | `Wire.Broadcast` sends to the channel. If you are in a guild, it sends the same text to the guild too. |
| To one player | `Wire.Whisper` sends an addon whisper. |

**Joining the channel.** `Wire.Join` runs 12 seconds after login. It waits until the game's own first channel exists, so General and Trade keep their numbers, but at most four tries. It then hides the channel from the chat windows. A failed try is repeated after 5, 10, 15 ... seconds, 120 at most. Once the channel is joined, `Wire.Join` stops. If you leave the channel later, TankMe joins it again when you open the window, and within a minute while you are open as a tank.

**Not on the channel.** A broadcast for the channel is dropped. The guild copy and whispers still go out.

## Encoding

A message is text with `~` between the parts:

```
KIND ~ version ~ field 1 ~ field 2 ...

D~1~open~PALADIN~48~0~4~0~0~4200~3000~340~S~n~1~3~589~05kOQ,0dcR~Sul Hammer~smooth
```

- `Wire.Pack` turns every field into text. It replaces `~`, `|` and control characters with a space. The whole message is cut to 250 bytes, never in the middle of a letter. Only `D` can get that long: when a tank has a different price for every dungeon. Its free text stands last. With today's 35 dungeons only that gets shorter; from 38 on, offers could be cut too.
- `Wire.Parse` splits the text again. An empty field is an empty string. Fields after the last known one are ignored.
- Money is in copper, except in the offers of a `D` (see there). Players are not named in a message: the game says who sent it.
- A dungeon in `D` is one letter, its place in the list in `Core/Dungeons.lua`. In `R` it is the id, like `zf`.
- "Base 36" means the digits `0-9a-z`, in small letters.

**Another version.** `Wire.Parse` drops a message whose version is not exactly `W.PROTO`. Nothing is answered and nothing is shown. Two players with different versions do not see each other. So:

- A new field at the end does not need a new version. Old clients ignore it. The reader must accept that it is missing. (In `D` it would stand after the free text and be the first thing cut from a long message.)
- Any other change (order, meaning, a new required field) needs a new `W.PROTO`.

## Sending limits

The queue is in `Net/Wire.lua` (`pump`, `transmit`):

- Eight messages can go at once. After that, one per second.
- First come whispers after something somebody did (`Wire.Whisper`), then whispers the addon sends by itself (`Wire.Answer`: `P`, `E`, and `N` for a request that fails a check), then broadcasts. Among themselves they keep their order.
- A broadcast that has waited 10 seconds goes next, so that many questions cannot take a tank off the lists.
- A newer broadcast replaces one of the same kind that still waits. `X` replaces a waiting `D`.
- If the game answers that it throttles, the same message is tried again after a second, up to five times.
- While the game holds addon messages back, as in some boss fights (`InChatMessagingLockdown`, or the answer 11), everything waits and nothing is lost.
- After any other error a message is dropped.
- At most 8 automatic whispers to one player and 60 in all can wait. More are dropped. A newer `P` replaces one that still waits. Messages after a click have no such limit.
- A whisper goes to the whole name with its space, without the realm.

## Receiving

`Wire.Receive` drops a message without an answer when:

- it has no text or no sender, or the client keeps one of them secret
- it is your own
- you have hidden the sender (`TankMeHireDB.blocked`), unless they are the tank of your live booking
- it is not a `D`, `Q` or `X` and did not come as a whisper
- the version or the kind is unknown

Everything else goes to its handler in `Net/Booking.lua` or `Net/Gear.lua`.

Two helpers clean the fields:

- `num(value, low, high)`: not a number becomes `low`. Decimals are cut. Numbers outside the range become the nearest limit.
- `W.Clean(text, bytes)` (`Core/Runtime.lua`): removes `|`, so no colours, links or pictures. Turns `~`, tabs and line breaks into one space. Cuts the text without breaking a character.

## Messages to everyone

### D - the tank's beacon

Sent by `W.SendBeacon` while the tank is open or paused: every 60 seconds, after a change that others need to know, and after a `Q`.

| # | Field | Values | If it is bad |
|---|---|---|---|
| 1 | state | `open`, `busy`, `paused` | the whole message is ignored |
| 2 | class | `WARRIOR`, `PALADIN` or `DRUID` | the whole message is ignored |
| 3 | level | 1 to 80 | limited to the range |
| 4 | players waiting | 0 to 40 | limited to the range |
| 5 | free places | 0 to 4 | limited to the range |
| 6 | runs tanked with TankMe | 0 to 99999 | limited to the range |
| 7 | average stars times 10 | 0 to 50 | limited to the range |
| 8 | health | 0 to 99999 | limited to the range |
| 9 | armour | 0 to 99999 | limited to the range |
| 10 | defence | 0 to 999 | limited to the range |
| 11 | pace | `C` calm, `S` steady, `F` fast | not shown |
| 12 | traits | `n` new players welcome, `f` full clear, `q` time for quests | unknown letters are skipped |
| 13 | still needs a healer | `1` or `0` | everything but `0` means yes |
| 14 | places for damage dealers | 0 to 4 | limited to the range |
| 15 | gear score | 0 to 9999; 0 means not shown | limited to the range |
| 16 | offers | dungeons and prices, see below | an unreadable part is skipped; nothing readable: the whole message is ignored |
| 17 | loot the tank keeps | text, 30 bytes | cut |
| 18 | note | text, 40 bytes | cut |

**Offers.** One group for each price, with commas between them: three digits in base 36 for the price in whole silver, then one letter for each dungeon that costs that much. `05kOQ,0dcR` means 2 gold for two dungeons and 4 gold 80 silver for a third. `000` is free. The highest price is `zzz`, 466 gold 55 silver.

`busy` means: in a dungeon, or in a group that is full or that the tank does not lead (`W.TankBusy`).

A tank stays on the list for 200 seconds after the last beacon (`STALE`).

All of this is what the sender says about themselves. Nobody checks the runs, the stars, the health or the gear score.

### Q - are there any tanks?

No fields. `W.AskTanks` sends it about 2 seconds after the channel is joined, when the window opens, and from two buttons ("Ask every tank again", "Show all"). At most once in 90 seconds, or 20 for "Ask every tank again".

An open or paused tank answers with a `D` after a random 0.5 to 4.5 seconds, so that not all answer at once. No answer if the last beacon is less than 15 seconds old.

### X - closed

No fields. The tank pressed Close (`W.CloseService`), or is open but has switched off the last dungeon; then it is sent instead of the `D`. The receiver takes the tank off the list. Logging out does not send it; the tank then leaves the list after 200 seconds.

## Messages of a booking

All are whispers. The first field is always the booking's `id`: up to 12 characters, chosen by the player who books (a number that starts at a random value).

The player's side accepts a message only if sender and id are those of the live booking (`mine`). The tank's side looks for a row with that id and that sender (`byId`). Anything else is ignored.

| Kind | From, to | Fields after the id | What the receiver does |
|---|---|---|---|
| `R` request | player to tank | see below | checks it, puts the player in line |
| `P` place | tank to player | place in line, 1 to 40 | shows it; the state becomes `queued` |
| `A` accepted | tank to player | | state `accepted` |
| `N` no | tank to player | reason, 40 bytes | state `declined`, shows the reason |
| `I` invited | the one who invites, to the other | | state `invited`; the button says what to do |
| `C` cancelled | player to tank | | takes the player out of the line |
| `F` finished | either side | | the run is over and is saved |
| `S` stars | player to tank | 1 to 5 | adds the rating, once per run |

`P` is sent only while the tank is busy and only when the place changed. The reasons for `N` are `closed`, `paused`, `dungeon`, `price`, `full`, `declined` and `timeout`. An unknown reason is shown like `declined`.

`I` is only a notice. The real group invite is the game's own.

`S` counts only if the tank's log has a run with that id and that player, without stars. Anything but a whole number from 1 to 5 is ignored.

### R - request

| # | Field | Values | If it is bad |
|---|---|---|---|
| 1 | id | 1 to 12 characters | longer is cut; empty: ignored |
| 2 | dungeon | an id from `Core/Dungeons.lua` | answer `N dungeon` |
| 3 | price the player saw for that dungeon, in copper | 0 to 4665500 | answer `N price` |
| 4 | class | letters only | `?` |
| 5 | level | 1 to 80 | limited to the range |
| 6 | role | `HEALER` or `DAMAGER` | everything else is `DAMAGER` |
| 7 | group size | 1 to 4 | limited to the range |
| 8 | that group has a healer | `1` or `0` | everything but `1` means no |
| 9 | gear score | 0 to 9999; 0 means not shown | limited to the range |

The tank's side checks in this order: closed or paused, dungeon offered, price equal to what the tank asks for that dungeon now, fewer than 20 live bookings. The first check that fails is answered with `N`. After a wrong price the tank also sends a new beacon, if the last one is more than 15 seconds old.

One player can send three requests at once and then one every 5 seconds. More are dropped without an answer.

An automatic price can move by itself while the player looks at it. So the one before counts for another 200 seconds, as long as the tank does not change the setting (`W.HonoursPrice`). The booking keeps the price the player saw.

A new request from the same player replaces the earlier one, unless that one has already joined.

Group size 1 means "invite me". A bigger number means "I lead a group, I invite you".

## Gear

Whispers. They have no booking id.

| Kind | From, to | Fields | What the receiver does |
|---|---|---|---|
| `G` ask | who wants to see it, to the other | none | answers with `E`, or not at all |
| `E` equipment | the answer | part, number of parts, pieces, race, sex | puts the parts together and shows them |

`G` is sent only after a click: on a tank's gear score, on a player in the tank's line, or on "Ask again".

**Who gets an answer.** A tank who is open or paused answers everyone. A player answers only the tank of their live booking. Everyone else gets no answer, and the asker sees that after 12 seconds.

- With "Show my gear" off the answer is `E 0 0`: "not shown". The gear score is then sent as 0.
- The same player gets an answer every 10 seconds at most, all players together 12 in a minute.
- An answer has at most 4 parts of about 200 bytes. Usually it is one or two.

**Pieces.** With `;` between them: one base 36 digit for the slot, then the item id, the enchant, the random suffix and up to six bonus ids, in base 36 with dots between them. Zeros at the end are left out. `19r4.15r` is item 12640 on the head with enchant 1503. The item's name, picture and level are not sent; each client reads them from the game.

**Race and sex** are the game's numbers (`UnitRace`, `UnitSex`), for the 3D figure that wears the pieces. A race that is missing or no whole number from 1 to 999 means no figure; every sex but 3 is read as 2.

**Reading.** An `E` counts only from a player you asked, and only as the first answer to that question. It may come late, after "did not answer" is shown. A piece in an unknown slot or without a valid item is skipped. An item that does not belong in its slot does not count for the score. Answers are kept for up to 40 players, in memory only.

## The life of a booking

The player has one booking (`W.ride`):

```mermaid
stateDiagram-v2
    [*] --> requesting: R sent
    requesting --> queued: P
    requesting --> accepted: A
    queued --> accepted: A
    accepted --> invited: I, or the game's invite
    accepted --> ingroup: in one group
    invited --> ingroup: in one group
    ingroup --> inside: the player walks into a dungeon
    ingroup --> done: F
    inside --> done: F, or 20 seconds out of the group
    requesting --> declined: N
    requesting --> timeout: 60 seconds
    ingroup --> cancelled: 20 seconds out of the group
    done --> [*]: put away, with or without S
```

- `N` ends the booking from every live state, not only from `requesting`.
- Until the two are in one group, the player can cancel with a button. That sends `C`. Later the button says "The run is over" and sends `F`.
- The player's side waits 20 seconds before it believes that the group is over: a disconnect or a zone change can look like it for a moment.
- If the two are already in one group, the booking goes to `ingroup` from any earlier state (`W.CheckGroup`).

The tank has a line of players (`W.queue`). Each row goes `waiting`, `accepted`, `invited`, `joined`, and is then removed.

**Time-outs** (`W.TickBooking`, looked at every 5 seconds):

| Side | State | After | Then |
|---|---|---|---|
| player | requesting | 60 s | `timeout`, sends `C` |
| player | queued | 3600 s | `timeout`, sends `C` |
| player | accepted | 600 s | `timeout`, sends `C` |
| player | invited | 300 s | `timeout`, sends `C` |
| tank | accepted, invited | 600 s | row removed, sends `N timeout` |
| tank | waiting, was told a place in line | 3600 s | row removed |
| tank | waiting, was never told one | 90 s | row removed; the player's side gave up after 60 s |
| tank | joined, player left the group; their `C` or `F` normally comes first | 30 s | row removed; saved as a run if the group ran for over 5 minutes |

**Nothing of a live booking is saved.** After a `/reload` or a logout the player's booking, the tank's line and the tank's open state are gone. The other side is not told.

**Clicks.** Requests, accepting and turning down, asking for gear, group invites and joining a group happen only after a click. Automatic are: `D` every minute, `Q` after login, `P`, `N` for a request that fails a check, `E` when somebody who may see your gear asks (see [Gear](#gear)), `C` and `N` at a time-out, and `C` or `F` when the player leaves the group.

## What others can learn about you

The game adds your character's name to every message.

| What | When | To whom | How to stop it |
|---|---|---|---|
| That you use TankMe | From about 12 seconds after login: you are on the channel, and a `Q` is sent once | Everyone on the channel, and your guild | Switch the addon off. No setting stops it. |
| The same | A `Q` when you open the window | The same | Do not open the window |
| Prices, class, level, dungeons, places, players waiting, runs, stars, note, health, armour, defence, gear score, pace, traits, loot you keep, and if you are open, busy or paused | Every minute and after changes, while you are open **or paused** | Everyone on the channel, and your guild | Close your service on the Tank page. Note and loot are optional. "Show my gear" in the settings hides the gear score. |
| Class, level, role, gear score, group size, if your group has a healer, the dungeon | When you book | That one tank | Do not book. "Show my gear" hides the gear score. |
| Everything you wear, with enchants, and your race and sex | As a tank: when someone asks while you are open or paused. As a player: when the tank you booked asks | The player who asks | "Show my gear" in the settings |
| That you cancelled, were accepted, declined or invited, or that the run is over | During a booking | The other player of the booking | |
| Your stars for the tank | When you click a star | That tank. The others see only the new average. | Do not rate |
| That you use TankMe and are closed or paused | If a player sends you a request, your addon answers by itself | That player | Switch the addon off. Someone you hid gets no answer: right-click a tank on your list or a player in your line. |
| Ready check, countdown, quick calls | When you click or type the command | Your group. A boss mod, if you have one, also sends its own pull timer. | Do not use them |

From `busy` in the beacon others can guess that you are in a dungeon or a full group. TankMe does not say which one and does not send your position.

**Not sent:** your gold, your bags, where you are, your saved runs, your favourites, the players you hid, the dungeons you wait for, your settings, and what TankMe read in chat.

Everyone can join a custom channel and read it. Treat the beacon as public.

TankMe has no server and makes no connection of its own. Everything goes through the game.

## What TankMe reads

**Public chat** (`Net/Chat.lua`). While "Read public chat" is on in the settings, TankMe looks at messages in the channels you are in, at yells, and at guild chat. It looks for lines like "LF1M tank ZF" or "Tank LFG Mara" and keeps the name, the dungeon and up to 90 bytes of the line.

- The list is in memory only: 40 lines at most, 10 minutes each. It is not in the saved variables.
- Nothing from it is sent. `Net/Chat.lua` does not call `Net/Wire.lua`.
- The Whisper button fills in your chat box (`K.whisper` in `UI/Kit.lua`). You press Enter. The buttons on the Tank and Party pages that write a line for public chat work the same way (`K.advert`).
- TankMe calls the game's function for chat messages in one place, `W.Say` in `Net/Party.lua`, and only for party chat.

**Your group** (`Net/Party.lua`, `UI/Party.lua`). Names, classes, roles, health, mana and who a monster is on, for the Party page. This stays on your computer.

## Adding or changing a message

1. Ask first if the other side really needs it. See the house rules in [CONTRIBUTING.md](../CONTRIBUTING.md).
2. Send with `Wire.Broadcast(key, kind, ...)`, `Wire.Whisper(name, kind, ...)` after a click, or `Wire.Answer(name, kind, ...)` for something the addon says by itself. Read with `Wire.On(kind, function(fields, sender, key, route) ... end)`. `fields[1]` is the first field after the version.
3. Check every field with `num`, `W.Clean` or a list of allowed values. Never trust the type or the length.
4. Put new fields at the end and allow them to be missing. Otherwise raise `W.PROTO`.
5. Add the field to this file, also to the table in "What others can learn about you".
6. Send it in the simulation (`tests/flow.py`, `tests/offers.py`), with bad values too.
