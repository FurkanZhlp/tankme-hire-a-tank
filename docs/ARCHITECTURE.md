# How TankMe is built

For contributors who know Lua but not this code. The messages between players are in [PROTOCOL.md](PROTOCOL.md).

## Names

The player sees "TankMe". The folder, the saved variables and the one global table are called `TankMeHire`, because other addons already use the names TankMe and TankMe Forever. Do not rename them. A frame that needs a global name starts with `TankMeHire` too.

Every file starts with `local _, W = ...`. `W` is the addon's own table, and it is also the global `TankMeHire`. In the code: `W` = everything, `T` = `W.Theme`, `UI` = `W.UI`, `K` = `UI.K` (measures and helpers), `ui` = `UI.state` (what is open now).

## Folders and load order

`TankMeHire.toc` lists the files. They load from top to bottom.

| Folder | What is in it | Frames? |
|---|---|---|
| `Core/` | names, saved variables, events, timers, text helpers, dungeons, tank facts, prices, gear, dungeon notes | no |
| `Theme/` | colours, fonts, looks, and the building blocks: text, buttons, cards, rows, sheets | building blocks |
| `FX/` | the effect engine and the moving looks | effects |
| `Net/` | messages, bookings, gear of others, the group, public chat | no |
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
4. 12 seconds later `Wire.Join` joins the channel.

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
| `TANKS` | key or nil | the list of tanks changed | Net/Booking |
| `RIDE` | state or nil | the player's booking changed | Net/Booking |
| `QUEUE` | | the tank's line changed | Net/Booking |
| `REQUESTED` | row | a player asks the tank | Net/Booking |
| `CANCELLED` | row | a player cancelled | Net/Booking |
| `RATED` | log entry | the tank got stars | Net/Booking |
| `WATCHED` | tank, dungeon id, true if from chat | a tank opened for a dungeon you wait for | Net/Booking, Net/Chat |
| `GEAR` | key or nil | gear changed, an answer arrived, or an item finished loading | Core/Gear, Net/Gear |
| `HEARD` | line | public chat had a tank or a group | Net/Chat |
| `PARTY` | | group, roles, ready check or run changed | Net/Party |
| `NETWORK` | true | the channel is joined | Net/Wire |
| `SETTINGS` | key | a setting changed | `W.Set` and Theme |
| `THEME` | look id | another look | Theme |

Timers: `W.After(seconds, fn)` once, `W.Every(seconds, fn)` again and again. `W.Now()` is the game's clock.

**Secret values.** The client can hide some values from addons. Ask first: `W.Plain(v)`, `W.Str(v)` and `W.Num(v)` (`Core/Base.lua`) return nil for a hidden value.

## State

Not saved, gone after a `/reload`:

| Table | What | File |
|---|---|---|
| `W.tanks[key]` | the tanks that are online | Net/Booking |
| `W.ride` | my booking as a player | Net/Booking |
| `W.service`, `W.queue` | am I open, who wants me | Net/Booking |
| `W.gear[key]` | what other players wear, for those I asked | Net/Gear |
| `W.run`, `W.lastRun` | the dungeon run: start, deaths | Net/Party |
| `W.roles`, `W.ready` | roles set by hand, answers to a ready check | Net/Party |
| `W.heard` | lines from public chat | Net/Chat |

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
| `homeMapHidden` | false | the map on Home is folded away |
| `listenChat` | true | read public chat |
| `gearView` | `"look"` | how gear is shown: `look`, the figure, or `list` |
| `shareGear` | true | others see my gear score and, when they ask, my gear |
| `streamHide` | false | hide names on my screen |
| `role`, `groupHealer` | `"DAMAGER"`, false | what I booked as last; my group has a healer |
| `lastDungeon` | none | the dungeon picked last |
| `favourites`, `blocked` | {} | `[key] = name` |
| `watch` | {} | `[dungeon id] = true`: tell me when a tank opens |
| `runs` | {} | my runs as a player, newest first, 200 at most: `at, tank, key, class, dungeon, price, took, deaths, role, stars` |
| `chars` | {} | `[key]` = one table per character, see below |
| `bgAlerts` | false | notes on screen in battlegrounds too; no row in the settings |
| `blockedBuild`, `provenBuild`, `blockedSure` | | Wuber's notes on what a game version forbids |

`W.Char()` returns this character's table, with the defaults of `W.CHAR_DEFAULTS`. It is the tank's side:

| Field | Default | Meaning |
|---|---|---|
| `price` | 0 | the usual price, in copper |
| `pricing` | `"one"` | `one` price, a price for `each` dungeon, or `auto` |
| `prices` | {} | `[dungeon id] = copper`, for `each`; a dungeon without one costs `price` |
| `autoLevel` | `"fair"` | `low`, `fair`, `high`, for `auto` |
| `dungeons` | {} | `[dungeon id] = true` |
| `note`, `reserve` | `""` | text for players; loot I keep |
| `style` | `"steady"` | `calm`, `steady`, `fast` |
| `newbies`, `full`, `quests` | true, false, false | the traits |
| `keepHealer` | true | keep a place for a healer |
| `setUp` | false | the welcome page is done: "Set up tanking" was clicked, or the tank opened once |
| `runCount`, `starSum`, `starCount` | 0 | for rank and rating |
| `log` | {} | runs as a tank, newest first, 300 at most: `id, key, at, name, dungeon, price, size, role, deaths, stars` |

Use `W.Set(key, value)` for an account setting. It saves and fires `SETTINGS`.

## Prices and gear

**Prices** (`Core/Prices.lua`). Ask `W.MyPrice(dungeon)` for what this tank asks, whatever the setting, and `W.PriceOf(tank, dungeon)` for another tank. The automatic price is worked out in `W.WorkOutPrice`:

1. The usual length of the dungeon (`MINUTES`) times what an hour is worth at its level: 4 gold at level 60, less below. Both are estimates, not measured. Corrections are welcome.
2. If two or more other tanks take gold for that dungeon: half way to their middle price, which counts as no less than half and no more than twice the first step.
3. 5 % more for every player or group that is looking, 25 % at most.
4. Times 0.6, 1 or 1.6 for Low, Fair and High, then rounded to a price people type.

A price stands for five minutes, so it does not flicker. One exception: right after login no other tank is known yet, so a price without step 2 is worked out again as soon as two others are.

**Gear** (`Core/Gear.lua`). `W.RateGear(pieces)` gives the score, the average item level and what the game knows of each piece. The score is TankMe's own and not the one of another addon: ten times the item level that a full set of rare items would need to be as good, so 600 is a full set of blue items of item level 60. Slots have different weights, and an empty slot counts as nothing. Enchants and stats do not count. `UI/Gear.lua` draws one page for both places: the sheet of somebody's gear (`UI.ShowGear`) and the Gear tab. The figure is the game's `DressUpModel`. Somebody close enough is drawn as they are; for others their race is dressed with the pieces they sent. The game draws a model over everything while its page moves and does not cut it off at an edge, so `figure:Rest(true)` shows it only when the sheet stands still. `W.AskGear` in `Net/Gear.lua` sends a question: call it from a click, never from an `update`.

**Who can tank.** `W.TANK_CLASS` in `Net/Booking.lua` lists the classes. The others have no Tank tab (`UI/Window.lua` puts Gear there), cannot open, and a beacon or a chat offer from them is ignored.

## Theme

**Tokens.** A colour is a name for a job, not a number. The names are in `T.C` (`Theme/Tokens.lua`): `white` is the main text and is dark on a light look; `ink` is text on an accent; `black` and `nightTop` are the background; `panel`, `card`, `hover`, `line`, `raised`, `well` are surfaces; `muted` and `offText` are quiet text; `accent`, `glow`, `gold`, `red`, `amber` have a meaning; `cta` and its three relatives are the main button.

Give the name to a building block and it follows every look: `T.Text(parent, "body", "muted")`, `T.Icon(parent, "clock", 16, "accent")`, `T.Rounded(frame, "card", 12)`. If you need the numbers, use `T.RGB("accent", 0.5)` inside a function given to `T.OnTheme(frame, fn)`. It runs for each new look, but not at once: call it yourself the first time. Class colours are the exception, they come from `K.classColour`.

**Building blocks.** `T.Text`, `T.Para`, `T.Icon`, `T.Card`, `T.Pill` (button), `T.MainButton`, `T.RoundButton`, `T.Segmented`, `T.Slider`, `T.Field`, `T.Sheet`, `T.RowGroup` with `:Row{ title, sub, icon, right = "switch" or "button", ... }`, `T.Tip`. They are in `Tokens.lua`, `Widgets.lua` and `Forms.lua`. Movement is in `Anim.lua` (`T.Animate`, `T.Glide`). Check `T.FxLevel()` and `T.ReduceMotion()` before you move something yourself.

**Looks.** 13 looks are colour tables in `T.THEMES`, in the order of `T.THEME_ORDER`. "Bulwark" is the default and the only one that shows the window pictures; the others paint a gradient from their own colours. Nine more are moving looks, one file each in `Theme/Skins/`, with pictures in `Media/skins/`. They are built when they are first needed (`Theme/Skins/Registry.lua`). `T.SetTheme(id)` saves and applies a look.

`UI/` uses `FX/` in two places only: `K.glassBed` in `UI/Kit.lua`, and `UI/Phone.lua` for the moving looks.

## Pages

`UI/Window.lua` builds the window and decides what is shown.

- There are four tabs: Book, Party, Runs, Tank (`ORDER`).
- The **Book** tab has screens: `home`, `confirm`, `finding`, `found`, `done`, `sorry`. `UI.WantedScreen` picks one from the state of `W.ride`. `UI.Show(name)` slides to it.
- The other tabs are one page each.

A page is a builder. It runs once, makes all frames, and returns a table:

```lua
function UI.build.Runs(body)          -- body: the tab's frame
	local s = {}
	s.title = T.Text(body, "display", "white", "LEFT", "bold")
	s.title:SetPoint("TOPLEFT", body, "TOPLEFT", K.PAD, -12)
	function s.update()                -- fills in what is true now
		s.title:SetText(W.Lf("%d runs", #W.db.runs))
	end
	return s
end
```

| Field | Tab | Screen of Book | Called |
|---|---|---|---|
| `update` | yes | yes | to fill in everything |
| `tick(elapsed)` | yes | yes | every frame, while shown |
| `frame` | | needed | the screen's own frame |
| `enter`, `leave` | | yes | when it slides in or out |

**Refresh.** Do not draw from an event. Change the state and fire an event, or call `UI.Refresh()`. The window then calls `update` of the open page: 0.1 seconds later at the latest after a change, every second on Tank and Party and during a booking, otherwise every 10 seconds. `UI.RefreshNow()` does it at once. So `update` must be cheap: no new frames in it, except rows that are kept and used again.

Set scripts with `K.safe(frame, "OnClick", fn)`. An error then goes to `W.Error` and does not break the window.

`UI/Toasts.lua` holds the minimap button and the short notes at the top of the screen (`UI.Toast(text, kind, onClick, quiet)`). They also show while the window is closed. With `quiet` true the player can switch them off.

## Text

Wrap text for players in `W.L["..."]`, and in `W.Lf("...", ...)` when it has values. The English text is the key. There are no other languages yet, so every key returns itself.

## Tests

`python tests/run.py` runs six programs at the same time:

- `lint.py` reads the files: the `.toc`, the versions, Lua 5.1 syntax, new globals.
- `smoke.py` starts the addon once and opens the window.
- `flow.py` lets four players go through bookings, the Party page, public chat, settings and every look. With `--pictures <folder>` it also paints the pages.
- `offers.py` tests prices, automatic prices, the gear score and the gear page, and sends broken messages. It is built like `flow.py` and has `--pictures` too.
- `cases.py` and `pages.py` hold short stories about things that once went wrong, in the messages and on the pages. A fixed bug gets one there.

How it works: `tests/client.py` starts a real Lua 5.1 (`lupa`) for each player. It runs `tests/stub.lua`, a small stand-in for the game with frames, anchors, timers and events. Then it runs every file from the `.toc` and fires the login events. A test moves the clock with `tick`, presses buttons with `click`, and asks with `ev`. Messages end up in a list, `SENT`; `flow.py` hands them to the other players. The painter in `client.py` draws the frames with Pillow. Item icons and the 3D figure belong to the game, so `standins.py` draws something in their place.

The first lines of `stub.lua` say what is **not** simulated. The important ones: combat and protected functions, secret values, and the game's own limits for messages. The players are never in a guild. Try those things in the game.

A new game function must be added to `stub.lua` if a test needs it. A new global that you read must be in `tests/globals.txt`: `python tests/lint.py --write-globals`.

## How do I add ...

**... a dungeon?** Add a `D(...)` line at the **end** of `Core/Dungeons.lua`. Its place in the list is its letter in the messages, so never reorder or remove a line. The letters allow 62, but a beacon with a different price for each dungeon holds only 37: from 38 on, `tests/offers.py` fails and the offers need a shorter form. Without a level range it is shown without one. Then add the words people type to `WORDS` in `Net/Chat.lua`, and the instance's map id to `BY_MAP` in `Net/Party.lua` if you know it. The automatic price needs the usual minutes of a run in `MINUTES` in `Core/Prices.lua`; without them it takes an hour. Old versions skip a letter they do not know.

**... a dungeon note?** Add `{ "Boss or place", "What to do" }` to the dungeon's list in `Core/Notes.lua`. The key is the id from `Core/Dungeons.lua`. The Party page shows all of them, Home shows one at random. Write your own words and keep it to one or two short sentences.

**... a look?** Copy a table in `T.THEMES` in `Theme/Tokens.lua`, change `id`, `name`, `desc` and the colours, and add the id to `T.THEME_ORDER`. Settings then lists it. Give it every colour that `bulwark` has: a missing one keeps the colour of the look before. Only the `cta` colours and `steel` may be left out. Is it a light look? Add the id to `LIGHT_THEMES`. A moving look needs a file like `Theme/Skins/Molten.lua`, its pictures, and a line in the `.toc`.

**... a page?** Write `UI/Name.lua` with `function UI.build.Name(body)`. Add it to the `.toc` after `UI/Window.lua`. Add the name to `ORDER`, `GLYPH` and `TIPS` in `UI/Window.lua`. The tabs share the width. For a screen inside Book, return a `frame`, add the name to `DEPTH`, and let `UI.WantedScreen` or a button lead to it.

**... a setting?** Add the default to `W.DEFAULTS` in `Core/Base.lua`. Add a `toggle(group, "key", title, small text, tip)` line in `build` in `UI/Settings.lua`. Read it as `W.db.key`. If something must change at once, use `W.Listen("SETTINGS", function(key) ... end)`. A setting of the tank goes into `W.CHAR_DEFAULTS` and into `buildHow` or `buildPrices` in `UI/Tank.lua`. If players should see it, it needs a field in the beacon: read [PROTOCOL.md](PROTOCOL.md) first.
