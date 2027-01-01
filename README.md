<p align="center"><img src="docs/images/logo.png" width="180" alt="TankMe: a crimson shield with a golden T in front of a castle"></p>

<h1 align="center">TankMe - Hire a Tank</h1>

<p align="center"><b>Need a tank? Ask one. Are you the tank? Flip the switch.</b><br>
An addon for World of Warcraft: Forever. Free and open source.</p>

![Three pages of TankMe: the tanks who are free, a tank who was asked, and a tank who said yes](docs/images/find.png)

TankMe does one thing: it brings a dungeon tank and the players who need one together, on every layer.

## You need a tank

1. Type `/tankme`. You see every tank who is free, with class, level and their note.
2. Click **Ask**. If you like, say what for: "Zul'Farrak, 2 quests".
3. The tank accepts, and the invite arrives by itself. Do you lead a group? Then your group invites the tank.

You can ask up to five tanks at once. The first one who groups with you gets you, the others are told.

## You are the tank

1. Open the tab **Be the tank** and flip the switch.
2. Write a note, or don't. Whoever is on the list tanks every dungeon.
3. TankMe rings when a player wants you. Click **Accept**, and the invite goes out.

You can close the window while you wait. A full group or a dungeon shows you as busy, and a /reload keeps you on the list. Warriors, Paladins and Druids can switch on.

![Three pages of TankMe for tanks: switched off, a player who wants this tank, and groups that need a tank](docs/images/tank.png)

<sub>The pictures are painted by the tests, not taken in the game.</sub>

## How two players find each other

Layers and servers can keep an addon's channel apart, so TankMe does not rely on it. It also asks with hidden whispers, which reach a player everywhere:

- your friends and Battle.net friends,
- the people you whispered with, and your target,
- everybody you met with TankMe before, and the tanks they know,
- your guild and your group.

**You know who tanks?** Type the name under "Ask a player by name", or `/tankme Name`. That works on every layer, always.

**Nobody has TankMe yet?** TankMe also shows tanks and groups from the game's own Group Finder and from public chat ("LF1M tank ZF", "Tank LFG"), with a Whisper button. It fills in your chat box, you press Enter. TankMe never writes in public chat by itself.

## Install

Download the file `TankMeHire-<version>-forever.zip` (not "Source code") from [Releases](https://github.com/FurkanZhlp/tankme-hire-a-tank/releases) and unpack it into `World of Warcraft/_forever_/Interface/AddOns`, so that there is a folder `TankMeHire`. Restart the game, then type `/tankme`. Both players need version 0.4.0 or newer.

| Command | What it does |
|---|---|
| `/tankme` | Open or close (`/hiretank` does the same) |
| `/tankme Name` | Ask this player if they tank |
| `/tankme tank` | Be the tank |
| `/tankme settings` | The settings |
| `/tankme minimap` | The minimap button on or off |
| `/tankme status` | How TankMe reaches other players |

The shield on the minimap opens it too. 22 looks are in the settings, among them one each for Warriors, Paladins and Druids.

## Good to know

- Two players still do not see each other? Type `/tankme status` on both sides and [send us the lines](https://github.com/FurkanZhlp/tankme-hire-a-tank/issues/new?template=bug.yml). Asking by name helps at once.
- [docs/PROTOCOL.md](docs/PROTOCOL.md) lists everything TankMe sends. Where you are, your gear and your gold are never sent.
- Right-click hides somebody you never want to hear from again.
- English only for now.
- Not related to the enemy list addons called TankMe and TankMe Forever.

## Take part

Bug reports and pull requests are welcome: [CONTRIBUTING.md](CONTRIBUTING.md) shows how to set up and test, without the game.

## Credits and licence

Inspired by and credits to **[Wuber](https://www.curseforge.com/projects/1813140) by Anita Lift**. TankMe is also built on Wuber's code (2.9.31, GPL-3.0-only): the theme and component engine, parts of the pages, the moving looks, the base interface pictures and the phone design. [CREDITS.md](CREDITS.md) lists what comes from where. TankMe is not made or endorsed by Wuber's author.

TankMe: Copyright (C) 2026 Fletch. Parts from Wuber are by Anita Lift, see [CREDITS.md](CREDITS.md). It is free software under [GPL-3.0-only](LICENSE), without any warranty. The Inter font is under the [SIL Open Font License](Media/fonts/OFL.txt).
