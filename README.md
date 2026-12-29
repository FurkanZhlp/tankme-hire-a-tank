<p align="center"><img src="docs/images/logo.png" width="180" alt="TankMe: a crimson shield with a golden T in front of a castle"></p>

<h1 align="center">TankMe - Hire a Tank</h1>

<p align="center"><b>Need a tank? Book one. Are you the tank? Let the players come to you.</b><br>
An addon for World of Warcraft: Forever. Free and open source.</p>

![Three pages of TankMe: pick a dungeon, the tanks for it, and the page where you book one](docs/images/book.png)

TankMe puts a phone on your screen that does everything around a dungeon tank: finding one, being one, and running the group once you are inside.

## For players

- **Pick a dungeon, see the tanks.** What they ask for that dungeon, class, level, gear score, health, armour and defence, how fast they pull, what loot they keep and their stars.
- **Check their gear.** Click the gear score to see the tank on a stage with every piece around them: quality, item level, enchant and the game's own tooltip. Or switch to a list with the names.
- **Book in a few clicks.** Say if you heal or deal damage. The tank accepts and invites you. Leading a group already? Then you invite the tank.
- **Get told.** Nobody open for your dungeon? TankMe tells you the moment someone is.
- **Your own gear,** the way a tank sees it, has a tab of its own.
- **Know the dungeon.** Short notes on what to watch for in 26 classic dungeons and wings.

## For tanks

Warriors, Paladins and Druids can open as a tank. The other classes have the Gear tab in that place.

- **Your prices.** Free or for gold: one price for everything, or one for each dungeon.
- **Or let TankMe work them out.** Auto looks at the length and level of a dungeon, what other tanks ask and how many players are looking. You choose Low, Fair or High.
- **Know who you take.** Each player in your line has a gear score, a group shows its leader's. Click the player to see the gear. Right-click hides somebody you never want to hear from again.
- **Your dungeons, your pace.** Calm, steady or fast pulls. Say what loot you keep.
- **One big button** that is always the next thing to do: take a player, invite them, finish the run.
- **A place for the healer** is kept open until one books.
- **Ranks on your shield**, from Recruit to Unbroken, earned by runs.
- **Ready to tank?** Shield, stance and gear at a glance, before the healer notices.

![Three pages of TankMe for tanks: players waiting, the sheet about how they tank, and groups asking in chat](docs/images/tank.png)

![Three pages of TankMe about prices and gear: a price for each dungeon, automatic prices, and the gear of a tank](docs/images/offers.png)

*These pictures are painted by the tests, without the game. In the game you see the real 3D figure and the real item icons.*

## Party: the war room

Works in any five-player group, even when nobody else has TankMe.

- The group in formation, with health, who is down and who has a monster on them
- The healer's mana, big, right above your pull button
- Ready check, pull timer and four quick calls for party chat
- The run's clock and deaths

![The Party page: the group in formation, notes for Zul'Farrak, and a booking on its way](docs/images/party.png)

<sub>The pictures are drawn by the test simulation, not taken in the game.</sub>

## Nobody has it yet?

TankMe also reads the public channels you are in, yells and guild chat. "LF1M tank ZF" and "Tank LFG Mara" show up in the app with a Whisper button. It fills in your chat box, you press Enter. TankMe never writes in public chat by itself. You can switch this off in the settings.

## Install

Download the file `TankMeHire-<version>-forever.zip` (not "Source code") from [Releases](https://github.com/FurkanZhlp/tankme-hire-a-tank/releases) and unpack it into `World of Warcraft/_forever_/Interface/AddOns`, so that there is a folder `TankMeHire`. Restart the game, then type `/tankme`.

| Command | What it does |
|---|---|
| `/tankme` | Open or close (`/hiretank` does the same) |
| `/tankme zf` | Tanks for that dungeon |
| `/tankme tank` | Your tank page |
| `/tankme gear` | Your gear |
| `/tankme party` | The Party page |
| `/tankme ready` | Ready check |
| `/tankme pull 10` | Pull timer |
| `/tankme settings` | The settings |
| `/tankme minimap` | The minimap button on or off |

The shield on the minimap opens it too. 22 looks, among them one each for Warriors, Paladins and Druids, are in the settings.

## Good to know

- Bookings need TankMe on both sides. They travel as hidden addon messages on a channel of their own, to your guild and as whispers; [docs/PROTOCOL.md](docs/PROTOCOL.md) lists everything that is sent.
- TankMe never trades gold. You open the trade and type the amount yourself.
- The gear score is TankMe's own: 600 is a full set of blue items of item level 60. It counts item level and quality, not stats or enchants.
- Do not want to show your gear? Switch off "Show my gear" in the settings.
- The dungeon notes come from the classic dungeons. Forever may have changed a fight, and its new dungeons have no notes yet. [Tell us](https://github.com/FurkanZhlp/tankme-hire-a-tank/issues/new?template=notes.yml) what you saw.
- English only for now.
- Not related to the enemy list addons called TankMe and TankMe Forever.

## Take part

Bug reports, dungeon notes and pull requests are welcome: [CONTRIBUTING.md](CONTRIBUTING.md) shows how to set up and test, without the game.

## Credits and licence

Inspired by and credits to **[Wuber](https://www.curseforge.com/projects/1813140) by Anita Lift**. TankMe is also built on Wuber's code (2.9.31, GPL-3.0-only): the theme and component engine, parts of the pages, the moving looks, the base interface pictures, the phone design and the map positions of the dungeon entrances. [CREDITS.md](CREDITS.md) lists what comes from where. TankMe is not made or endorsed by Wuber's author.

TankMe: Copyright (C) 2026 Fletch. Parts from Wuber are by Anita Lift, see [CREDITS.md](CREDITS.md). It is free software under [GPL-3.0-only](LICENSE), without any warranty. The Inter font is under the [SIL Open Font License](Media/fonts/OFL.txt).
