# Messages between players

This describes what TankMe sends to other players and how it reads what they send. It is written for protocol version 2 (`W.PROTO` in `Core/Base.lua`), which came with TankMe 0.4.0.

The code: `Net/Wire.lua` sends and receives, `Net/Meet.lua` holds who tanks and who asks whom, `Net/Finder.lua` reads the game's Group Finder, `Net/Chat.lua` reads public chat.

If you only want to know what others can see about you, go to [What others can learn about you](#what-others-can-learn-about-you).

## Why whispers

WoW Forever runs on several servers at once, and each zone has layers. A custom channel can be refused by the game, or a client can sit in a copy of the channel where nobody else hears it. TankMe up to 0.3.0 needed the channel, so two players could miss each other.

An addon whisper reaches a player on every layer and every server. So since 0.4.0 whispers carry everything that matters. The channels, the guild and the group only help to meet people nobody knew before.

## The way a message travels

| | |
|---|---|
| Kind | Hidden addon messages, `C_ChatInfo.SendAddonMessage`. They do not show in the chat window. |
| Prefix | `TANKMEHIRE` (`W.PREFIX`) |
| Channels | `TankMeHire` and `TankMeHireTwo` (`W.CHANNELS`), normal custom channels. Two, because the game sometimes refuses one. |
| To everyone in reach | `Wire.Broadcast`: every channel that is joined, the guild, and the group or raid |
| To one player | `Wire.Whisper` and `Wire.Question` after something the player did, `Wire.Answer` for an answer the addon gives by itself, `Wire.Crowd` for the answer to a question everybody heard, `Wire.Around` for looking around |

**Joining the channels.** `Wire.Join` runs 12 seconds after login. It waits until the game's own first channel exists, so General and Trade keep their numbers, but at most four tries. Each channel has its own tries: again after 3 seconds, then 8, 12, 16 ... seconds, 300 at most. A joined channel is hidden from the chat windows.

**Refused.** The game keeps a refused channel in the player's list with its number, and takes nothing there. So the number alone does not count as joined: TankMe waits for the game's notice (`CHAT_MSG_CHANNEL_NOTICE`), for 3 seconds at most. A notice that says no, or a message that comes back with "not in that channel" (7), makes the channel refused. It is left and joined anew, with the waits above.

**Locked.** Whoever was in a channel first can put a password on it. TankMe closes the game's password question for its own channels and tries again after half an hour.

**Battlegrounds.** The game refuses every join there, so TankMe neither joins nor leaves a channel inside.

**Lost.** Once a minute, and whenever somebody looks or switches on, `Wire.Ensure` joins a channel again that the client is not in any more.

**In again.** A client that looks for a tank, or switches on as one, leaves the channels and joins them again when it heard nobody else there for five minutes (`Wire.Renew`). That can bring it back to the copy where the others are. It happens at most once in five minutes while the page is open, and once in ten minutes for a tank on the list.

## The circle

`W.Circle()` in `Net/Meet.lua` is the list of people a client may ask by whisper, in this order:

1. the player who is the target right now,
2. friends who are online, then Battle.net friends who play WoW Forever on the same side,
3. the last ten players somebody whispered with since login,
4. players with TankMe this client heard from before, tanks first. They are saved for 14 days, 40 at most (`W.db.people`).

At most 25 of them get a message at a time. The tanks on the list go first, so they do not fall off it. Then whoever waited longest, so a long list of friends leaves nobody out; people who tanked before and all others take turns.

Left out: hidden players, and for five minutes everybody the game called "not playing". Earlier again when there is a reason: the game shows them online, they whisper, or somebody types their name.

The game answers a whisper to somebody who is offline with "No player named ... is currently playing". TankMe counts its own whispers to each player and keeps that many of these lines out of the chat, for ten seconds (`Wire.Bounced`). A line about your own whisper stays.

## Encoding

A message is text with `~` between the parts:

```
KIND ~ version ~ field 1 ~ field 2 ...

D~2~open~PALADIN~48~1~chill runs, any dungeon
```

- `Wire.Pack` turns every field into text. It replaces `~`, `|` and control characters with a space. The whole message is cut to 250 bytes, never in the middle of a letter. Free text always stands last.
- `Wire.Parse` splits the text again. An empty field is an empty string. Fields after the last known one are ignored.
- Players are not named in a message, except in `K`: the game says who sent it.

**Another version.** A message whose version is not exactly `W.PROTO` is not read. The first one in a session makes TankMe tell the player that somebody has an older or newer TankMe. So:

- A new field at the end does not need a new version. Old clients ignore it. The reader must accept that it is missing.
- Any other change (order, meaning, a new required field) needs a new `W.PROTO`.

## The messages

| Kind | Fields | Way | Meaning |
|---|---|---|---|
| `D` | state, class, level, size, note | everyone, whisper | A tank is there. State: `open` or `busy`. Size: how many are in the group, 1 for alone. Note: 60 letters, 120 bytes at most. |
| `X` | | everyone, whisper | The tank switched off. |
| `Q` | | everyone, whisper | Is anybody tanking? |
| `K` | up to six names | whisper | The answer to a whispered `Q`: I have TankMe, and these tanks are open. Without names: I know none. |
| `R` | id, class, level, size, note | whisper | A player asks the tank. Size 1: invite me. More: I lead a group of that many, I invite you. Note: 40 letters, 80 bytes at most. |
| `P` | id | whisper | The tank's TankMe has the request. |
| `A` | id, size | whisper | Yes. Size: the one from the request. |
| `N` | id, reason | whisper | No. `no`: turned down, the line is full, or there is no place for this player in the group. `closed`: not tanking any more. |
| `C` | id | whisper | The player does not need this tank any more. |

`D`, `X` and `Q` count wherever they come from. All others count only as a whisper.

**A tank switches on.** `D` goes to everyone in reach, and as a whisper to everybody who asked in the last ten minutes and to the circle. Then every 60 seconds to everyone in reach. Each person of the circle hears it by whisper once after the switch, with at most 25 whispers each time; a friend who logs in later hears it with the next sign. When something changes (the group, busy or open, the note), everybody who asked or was told in the last ten minutes hears it by whisper, 25 at most: first who asked before the tank switched on, then those who only asked by whisper, then those who also hear the channel. The state lasts through a `/reload` or a disconnect of up to 15 minutes.

**A player looks.** Opening "Find a tank" sends `Q` to everyone in reach and to the circle, and again every minute while the page is open. Somebody in the circle who did not answer is asked again after three minutes. With the window closed, a page that found nobody goes on asking the circle every three minutes for a while, so it can tell the player when a tank shows up. A tank answers with `D`, by whisper. Who asked both ways at once gets one answer. A whispered `Q` is also answered with `K` by anybody who has TankMe. Names from a `K` are only asked with `Q`. Nobody is ever listed because of somebody else's word.

**A whisper between two players** counts as a reason to look: a tank tells the other one with `D`, a player whose page is open asks with `Q`.

**A tank switches off.** Every `D` that still waits is thrown away, then `X` goes out. Who has an open request ends it with `C`, so a request that still waits to be sent does not go out later.

**A tank leaves the list** with `X`, when the game says they are offline, or 200 seconds after the last `D`. A tank who already said yes stays on the player's page until the yes ends.

**A request.** A player can ask five tanks at once.

```
player  R ------------> tank        again after 8 seconds without an answer, then every 45 seconds
player  <------------ P tank        by itself
player  <------------ A tank        the tank clicked Accept
```

- The player is alone: the tank's client invites them in the same moment as `A`.
- The player leads a group: the player's client invites the tank when `A` arrives.
- As soon as two of them are in one group, the player's other requests end with `C`.
- The same `R` again is not a new request. The tank answers it with `P`, or with `A` after a yes. Only a tank who forgot it after a `/reload` puts it in the line again.
- The tank turned the request down and the same `R` comes once more, because the two crossed: `N` again.
- Somebody joins the player while they wait: now the player's client invites the tank, also after an `A`. If the tank has a group as well, the request ends with `C`, because two groups can't become one.
- One group needs one tank: a second `A` within a minute after the player's client invited the first one is answered with `C`. Not when the first tank is in another group by now.
- An `A` to a request the player's client forgot after a `/reload` is answered with `C` when the player is in a group, or was when they asked, because nobody would invite the tank.
- The tank's group is full, or both lead a group: requests that can't work any more get an `N`. After a yes the tank's client waits 20 seconds with it, because the game may tell the names in a group a moment late.
- No `P` after 20 seconds: the page offers a whisper. A request ends by itself after 10 minutes, a yes without an invite after 5.

## Sending limits

The queue is in `Net/Wire.lua` (`pump`, `transmit`):

- Eight messages can go at once. After that, one per second.
- First comes what a player did, then answers, then the answers to a `Q` that everybody heard, then the looking around. Every third answer lets a message of the looking around go first that has waited ten seconds.
- A newer message with the same mark to the same place replaces one that still waits: only the last `D` or `X` matters.
- If the game answers that it throttles, the same message is tried again after a second, up to five times.
- While the game holds addon messages back, as in some boss fights (`InChatMessagingLockdown`, or the answer 11), everything waits and nothing is lost. The times of a request stand still, and the pages say why nothing happens. An `R` and its `C` share a mark: who gives up while the `R` still waits sends only the `C`.
- After any other error a message is dropped and counted for `/tankme status`.
- At most 6 automatic answers to one player and 60 in all can wait, counted for each of the two kinds of answers. More are dropped.
- A tank answers the same player's `Q` at most every 3 seconds when whispered, every 20 seconds otherwise.
- One player's requests: three at once, then one in five seconds. The rest get no answer.

## Receiving

Everything from another player is untrusted. `Wire.Receive` drops a message when it comes from a hidden player, when the version is different, and when a private kind did not come as a whisper. The handlers in `Net/Meet.lua` check every field: numbers are put into their range, a class must be a word in capital letters, a tank must be a Warrior, a Paladin or a Druid, free text loses the game's codes and is cut. `P`, `A` and `N` count only with the id of an open request to that very player.

## What others can learn about you

- **While you are on the list as a tank:** everybody with TankMe can learn your name, class, level, the size of your group, whether you are busy, and your note.
- **When you look for a tank:** people in reach learn that your client looked. They see nothing of it on their screen. A friend without TankMe gets nothing at all.
- **When you ask a tank:** that tank learns your class, level, group size and what you wrote in "What for?".
- **When somebody asks you by whisper:** they learn that you have TankMe, and up to six names of tanks you have on your list.

Where you are, your gear and your gold are never sent. Hide a player with a right-click and nothing from them counts any more; they are not told.

Nothing is ever written in public chat, and nothing leaves the game.

## The Group Finder and public chat

These are not messages of TankMe. `Net/Finder.lua` searches the game's own Group Finder for dungeons after a click, and shows players alone who tank, and groups without a tank. `Net/Chat.lua` reads "LF tank" and "Tank LFG" in the channels you are in, yells and guild chat. TankMe never makes or changes a listing, and the Whisper button only fills in your chat box.

Tanks found this way get a hidden `Q`, ten at a time, so that those with TankMe can be asked with one click. Groups found while you are on the list get a hidden `D`, also ten at a time. Who had none yet goes first.
