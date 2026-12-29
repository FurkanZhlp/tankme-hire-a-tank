# Credits

TankMe - Hire a Tank is free software under the **GNU General Public License, version 3 only** (see [LICENSE](LICENSE)), without any warranty.

TankMe: Copyright (C) 2026 Fletch. The parts from Wuber are by Anita Lift, see below.

## Wuber by Anita Lift

TankMe is inspired by **[Wuber](https://www.curseforge.com/projects/1813140)** by **Anita Lift**, an addon that calls a warlock's summon like a ride. Thank you!

It is more than inspiration: TankMe contains parts of **Wuber 2.9.31**, which is licensed GPL-3.0-only. They were changed for TankMe in December 2026.

| Part | From Wuber | What changed |
|---|---|---|
| `Core/Registry.lua`, `Core/Runtime.lua` | yes | names and paths |
| `Core/Locale.lua` | yes (and Polestar, see below) | names and paths; plurals, decimals and dates follow the language of the words; the language command removed |
| `Theme/` (tokens, widgets, forms, animation, looks) | yes | names, paths, colours; five colour roles and four looks added |
| `FX/` (effects, moving looks) | yes | names and paths |
| `Media/skins/`, `Media/fx/`, the interface pictures in `Media/` | yes | nothing, except `phone`, `phonekey`, `screen`, `winbg`, `gradient` and `radar_vm` (recoloured) and `icons` (six icons replaced), December 2026 |
| `UI/Phone`, `Map`, `Booking`, `Runs`, `Home`, `Window`, `Settings`, `Kit`, `Tank` | partly: layout, measures and parts of the code | changed and extended for booking a dungeon tank |
| `Core/Base.lua` | `W.Plain`, `W.Str`, `W.Num` follow Wuber | the rest is TankMe's |
| `Core/Dungeons.lua` | the map positions of the entrances (`Core/Places.lua`) | the list, levels, search words and letters are TankMe's |
| `Net/Wire.lua` | follows `Net/Base.lua` and `Net/Transport.lua`; two small functions taken over | own channel, names and protocol |
| `Core/Tanking.lua`, `Core/Prices.lua`, `Core/Gear.lua`, `Core/Notes.lua`, the rest of `Net/`, `UI/Gear.lua`, `UI/Party.lua` | no | written for TankMe |
| `UI/Toasts.lua` | partly: the look of the notes and of the minimap button follow `UI/Toasts` and `UI/Minimap` | rewritten for TankMe |
| Shields (`guard`, `shield_*`), `crest`, `badge`, `header`, `icon`, `wordmark`, `gate_ring`, `hgrad`, `stage`, class and role signs (`sign_*`) | no | drawn by `tools/art.py` |

Every Lua file says at its top where it comes from. TankMe is not made or endorsed by Wuber's author. Please report TankMe's bugs here, not to them.

## Polestar

`Core/Locale.lua` came to Wuber from **Polestar**, Copyright (c) 2026 The Polestar authors, licensed GPL-3.0. Wuber's author changed it, then it was changed again for TankMe. The first lines of the file say what is Polestar's.

## Inter

The [Inter](https://rsms.me/inter/) typeface by The Inter Project Authors, under the SIL Open Font License 1.1: [Media/fonts/OFL.txt](Media/fonts/OFL.txt).

## World of Warcraft

World of Warcraft and Blizzard Entertainment are trademarks or registered trademarks of Blizzard Entertainment, Inc. TankMe is a fan project and is not affiliated with Blizzard.
