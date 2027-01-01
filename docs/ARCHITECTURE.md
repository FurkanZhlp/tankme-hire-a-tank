# How TankMe is built

For contributors who know Lua but not this code. The messages between players are in [PROTOCOL.md](PROTOCOL.md).

## Names

The player sees "TankMe". The folder, the saved variables and the one global table are called `TankMeHire`, because other addons already use the names TankMe and TankMe Forever. Do not rename them. A frame that needs a global name starts with `TankMeHire` too.

Every file starts with `local _, W = ...`. `W` is the addon's own table, and it is also the global `TankMeHire`. In the code: `W` = everything, `T` = `W.Theme`, `UI` = `W.UI`, `K` = `UI.K` (measures and helpers), `ui` = `UI.state` (what is open now).

## Folders and load order

`TankMeHire.toc` lists the files. They load from top to bottom.

| Folder | What is in it | Frames? |
|---|---|---|
| `Core/` | names, saved variables, events, timers, text helpers | no |
| `Theme/` | colours, fonts, looks, and the building blocks: text, buttons, cards, rows, sheets | building blocks |
| `FX/` | the effect engine and the moving looks | effects |
| `Net/` | messages, who tanks and who asks whom, the Group Finder, public chat | no |
| `UI/` | the window and its pages, notes on screen, the minimap button | yes |
| `Media/` | pictures and the font | |
| `tests/`, `tools/`, `docs/` | not loaded by the game | |

Keep rules and data in `Core/` and `Net/`, and drawing in `UI/`. `Net/` never touches a frame. It changes a table and fires an event.

`Core/Registry.lua`, `Locale.lua`, `Runtime.lua`, all of `Theme/` and all of `FX/` come from Wuber. Most pages in `UI/` contain parts of Wuber's code, changed and extended for TankMe; `Net/Wire.lua` follows Wuber's. The other files were written for TankMe. Each file says so at its top, and [CREDITS.md](../CREDITS.md) has the details.

### Comments in the files from Wuber

These files keep Wuber's comments. They sometimes name files of Wuber's own project: `tests/theme/...`, `tools/...`, `SPEC.md`, `docs/...`. Those files are **not in this repository**. The same goes for `/wuber` commands and for version numbers such as "(2.9.1)": they are Wuber's. The code has parts that TankMe does not use, for example drivers and summons.

## Start-up

`Core/Runtime.lua`:

1. All files run. They define functions and register for events. `W.db` does not exist yet.
2. `ADDON_LOADED`: `W.InitDB` (`Core/Base.lua`) reads the saved variables into `W.db` and adds missing fields.
3. `PLAYER_LOGIN`: the character's name is learned (`W.myName`, `W.myKey`), `W.CheckModules` runs, then every function given to `W.OnLogin(fn)`, in load order.
4. 12 seconds later `Wire.Join` joins the channels.

The window is built when it is opened for the first time (`UI.Build`), a tab when it is first shown.

## Modules

`W.Module("Theme.Anim", { "Theme.Tokens" })` registers a file and the files it needs. It returns a private table; `W.Mod("Theme.Anim")` gives the same table to another file. `W.CheckModules` reports a missing or late file at login.

Only the files from Wuber use this. TankMe's own files put their functions on `W` or `UI`.

## Events

There are two kinds. Both run each handler protected: an error goes to `W.Error`, the other handlers still run.

- **The game's events:** `W.On("GROUP_ROSTER_UPDATE", fn)`.
- **TankMe's own events:** `W.Listen("RIDE", fn)` and `W.Fire("RIDE", state)`.

| Event | Arguments | When | Fired in |
|---|---|---|---|
| `TANKS` | key, true if new, true if free now and not before | the list of tanks changed | Net/Meet |
| `QUEUE` | | the tank's line or state changed | Net/Meet |
| `REQUESTED`, `CANCELLED`, `JOINED` | row; `CANCELLED` also `"away"` | a player asks the tank, needs nobody any more or logged out, is in the group | Net/Meet |
| `ASK` | request, state | a request of the player moved on | Net/Meet |
| `ASKEND` | request, why | it ended: `no`, `closed`, `away`, `timeout` (no answer), `expired` (a yes without an invite), `unsent` (it never went out), `cancelled`, `grouped`, `over` | Net/Meet |
| `ANSWERED` | key | somebody who was asked by whisper answered, or is not online | Net/Meet |
| `AWAY` | key | the game says this player is not online | Net/Wire |
| `VERSION` | name, true if older | somebody has another version of TankMe | Net/Wire |
| `NETWORK` | | a channel is joined | Net/Wire |
| `OTHERS` | | people from the Group Finder or from chat changed | Net/Finder, Net/Chat |
| `HEARD` | person | a line in public chat had a tank or a group | Net/Chat |
| `SETTINGS` | key | a setting changed | `W.Set` and Theme |
| `THEME` | look id | another look | Theme |

Timers: `W.After(seconds, fn)` once, `W.Every(seconds, fn)` again and again. `W.Now()` is the game's clock.

**Secret values.** The client can hide some values from addons. Ask first: `W.Plain(v)`, `W.Str(v)` and `W.Num(v)` (`Core/Base.lua`) return nil for a hidden value.

## State

Not saved, gone after a `/reload`:

| Table | What | File |
|---|---|---|
| `W.tanks[key]` | the tanks this client knows | Net/Meet |
| `W.asks[key]` | my requests as a player, by tank | Net/Meet |
| `W.tanking`, `W.queue` | am I on the list, who wants me | Net/Meet |
| `W.others[key]` | tanks and groups without TankMe | Net/Finder |
| `Wire.stats` | sent, refused and heard, for `/tankme status` | Net/Wire |

`key` is always `W.Key(name)`: the name in lower case without the realm. Show a name with `W.ShowName(name)`, so that "Hide names" works.

### Saved variables: TankMeHireDB

One table for the account. The defaults are `W.DEFAULTS` in `Core/Base.lua`. At start-up `fill` adds what is missing and resets a field of the wrong type (not if the default is `false`).

| Field | Default | Meaning |
|---|---|---|
| `theme` | `"bulwark"` | the look |
| `fx` | `"full"` | effects: `full`, `light`, `off` |
| `reduceMotion` | false | no movement |
| `glass` | 20 | 0 to 40, how much a moving look shows through |
| `sound`, `soundMaster` | true, false | sounds; on the Master channel |
| `toasts` | true | notes on screen |
| `scale` | false | window size, a number once it is set |
| `pos` | none | window place, `{ x, y }` from the middle |
| `minimapAngle`, `minimapHidden` | 205, false | the minimap button |
| `listenChat` | true | read public chat |
| `streamHide` | false | hide names on my screen |
| `blocked` | {} | `[key] = name`: hidden players |
| `people` | {} | `[key] = { name, at, tank }`: who has TankMe, 40 at most, for 14 days |
| `chars` | {} | `[key]` = one table per character, see below |
| `bgAlerts` | false | notes on screen in battlegrounds too; no row in the settings |
| `blockedBuild`, `provenBuild`, `blockedSure` | | Wuber's notes on what a game version forbids |

`W.Char()` returns this character's table, with the defaults of `W.CHAR_DEFAULTS`:

| Field | Default | Meaning |
|---|---|---|
| `note` | `""` | the tank's words |
| `want` | `""` | what the player needs a tank for |
| `open` | 0 | when this character was last on the list (`time()`), 0: not. Puts a tank back after a `/reload` |

Use `W.Set(key, value)` for an account setting. It saves and fires `SETTINGS`.

**Who can tank.** `W.TANK_CLASS` in `Net/Meet.lua` lists the classes. The others see a short explanation on the Tank tab, cannot switch on, and a beacon or a chat offer from them is ignored.

## Theme

**Tokens.** A colour is a name for a job, not a number. The names are in `T.C` (`Theme/Tokens.lua`): `white` is the main text and is dark on a light look; `ink` is text on an accent; `black` and `nightTop` are the background; `panel`, `card`, `hover`, `line`, `raised`, `well` are surfaces; `muted` and `offText` are quiet text; `accent`, `glow`, `gold`, `red`, `amber` have a meaning; `cta` and its three relatives are the main button.

Give the name to a building block and it follows every look: `T.Text(parent, "body", "muted")`, `T.Icon(parent, "clock", 16, "accent")`, `T.Rounded(frame, "card", 12)`. If you need the numbers, use `T.RGB("accent", 0.5)` inside a function given to `T.OnTheme(frame, fn)`. It runs for each new look, but not at once: call it yourself the first time. Class colours are the exception, they stand in `K.shield`.

**Building blocks.** `T.Text`, `T.Para`, `T.Icon`, `T.Card`, `T.Pill` (button), `T.MainButton`, `T.RoundButton`, `T.Segmented`, `T.Slider`, `T.Field`, `T.Sheet`, `T.RowGroup` with `:Row{ title, sub, icon, right = "switch" or "button", ... }`, `T.Tip`. They are in `Tokens.lua`, `Widgets.lua` and `Forms.lua`. Movement is in `Anim.lua` (`T.Animate`, `T.Glide`). Check `T.FxLevel()` and `T.ReduceMotion()` before you move something yourself.

**Looks.** 13 looks are colour tables in `T.THEMES`, in the order of `T.THEME_ORDER`. "Bulwark" is the default and the only one that shows the window pictures; the others paint a gradient from their own colours. Nine more are moving looks, one file each in `Theme/Skins/`, with pictures in `Media/skins/`. They are built when they are first needed (`Theme/Skins/Registry.lua`). `T.SetTheme(id)` saves and applies a look.

`UI/` uses `FX/` in two places only: `K.glassBed` in `UI/Kit.lua`, and `UI/Phone.lua` for the moving looks.

## Pages

`UI/Window.lua` builds the window and decides what is shown.

There are two tabs, `Find` and `Tank` (`ORDER`), one page each. Settings lie over them.

A page is a builder. It runs once, makes all frames, and returns a table:

```lua
function UI.build.Find(body)          -- body: the tab's frame
	local p = {}
	p.title = T.Text(body, "display", "white", "LEFT", "bold")
	p.title:SetPoint("TOPLEFT", body, "TOPLEFT", K.PAD, -12)
	function p.update()                -- fills in what is true now
		p.title:SetText(W.Plural(#W.TanksSorted(), "%d tank", "%d tanks"))
	end
	return p
end
```

`update` is called to fill in everything, `leave` (if there is one) when the window closes.

A list is made with `K.list(parent, top)`. In `update`: `list.Begin()`, then `list.Head(text)`, `list.Person{ ... }` and `list.Card(frame, shown)` from the top, then `list.Done()`. `fillRow` in `UI/Kit.lua` says what a person is made of.

**Refresh.** Do not draw from an event. Change the state and fire an event, or call `UI.Refresh()`. The window then calls `update` of the open page: 0.1 seconds later at the latest after a change, and every second. `UI.RefreshNow()` does it at once. So `update` must be cheap: no new frames in it, except rows that are kept and used again.

Set scripts with `K.safe(frame, "OnClick", fn)`. An error then goes to `W.Error` and does not break the window.

`UI/Toasts.lua` holds the minimap button and the short notes at the top of the screen (`UI.Toast(text, kind, onClick, quiet)`). They also show while the window is closed. With `quiet` true the player can switch them off.

**Searches in the Group Finder** work only inside a click or a typed command. Call `W.Finder.Search` from there, never from an `update` or a timer.

## Text

Wrap text for players in `W.L["..."]`, and in `W.Lf("...", ...)` when it has values. The English text is the key. There are no other languages yet, so every key returns itself.

## Tests

`python tests/run.py` runs five programs at the same time:

- `lint.py` reads the files: the `.toc`, the versions, Lua 5.1 syntax, new globals.
- `smoke.py` starts the addon once and opens the window.
- `flow.py` lets a player and three tanks meet, from the first switch to the group. With `--pictures <folder>` it also paints the pages.
- `cases.py` holds short stories: every way to find each other without a common channel, players who are not there, `/reload`, odd messages and the Group Finder.
- `repairs.py` holds one short story for each thing that once went wrong. A fixed bug gets one there.

How it works: `tests/client.py` starts a real Lua 5.1 (`lupa`) for each player. It runs `tests/stub.lua`, a small stand-in for the game with frames, anchors, timers and events. Then it runs every file from the `.toc` and fires the login events. A test moves the clock with `tick`, presses buttons with `click`, and asks with `ev`. Messages end up in a list, `SENT`; `flow.py` hands them to the other players the way the game does: a channel message only to clients in the same copy of the channel (`COPY` in `stub.lua`), a whisper to a player who is online, wherever they are. The painter in `client.py` draws the frames with Pillow.

The first lines of `stub.lua` say what is **not** simulated. The important ones: combat and protected functions, secret values, and the game's own limits for messages. Try those things in the game.

A new game function must be added to `stub.lua` if a test needs it. A new global that you read must be in `tests/globals.txt`: `python tests/lint.py --write-globals`.

## How do I add ...

**... words for a dungeon?** Public chat is read with the list `PLACES` at the top of `Net/Chat.lua`. Add what people type, in small letters, only letters and numbers.

**... a look?** Copy a table in `T.THEMES` in `Theme/Tokens.lua`, change `id`, `name`, `desc` and the colours, and add the id to `T.THEME_ORDER`. Settings then lists it. Give it every colour that `bulwark` has: a missing one keeps the colour of the look before. Only the `cta` colours and `steel` may be left out. Is it a light look? Add the id to `LIGHT_THEMES`. A moving look needs a file like `Theme/Skins/Molten.lua`, its pictures, and a line in the `.toc`.

**... a page?** Write `UI/Name.lua` with `function UI.build.Name(body)`. Add it to the `.toc` after `UI/Window.lua`. Add the name to `ORDER`, `GLYPH`, `NAMES` and `TIPS` in `UI/Window.lua`. The tabs share the width. But think twice: TankMe is small on purpose.

**... a setting?** Add the default to `W.DEFAULTS` in `Core/Base.lua`. Add a `toggle(group, "key", title, small text, tip)` line in `build` in `UI/Settings.lua`. Read it as `W.db.key`. If something must change at once, use `W.Listen("SETTINGS", function(key) ... end)`. A setting of one character goes into `W.CHAR_DEFAULTS`. If other players should see it, it needs a field in a message: read [PROTOCOL.md](PROTOCOL.md) first.
