# Contributing

Bug reports, code and pictures are all welcome. For anything bigger than a fix, open an issue first so nobody works for nothing.

## Set up

1. Clone the repository. The folder in `Interface/AddOns` must be called **TankMeHire**, so either clone it straight there:

   ```
   git clone https://github.com/FurkanZhlp/tankme-hire-a-tank TankMeHire
   ```

   or keep it anywhere and copy a build into the game (this replaces the `TankMeHire` folder there):

   ```
   python tools/build.py --install "C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns"
   ```

2. For the tests: Python 3.12 or newer, then `python -m pip install -r tests/requirements.txt`.

A new file in the `.toc` needs a log out to the character screen and in again. Anything else needs `/reload`.

## Test

```
python tests/run.py
```

This needs no game. It checks the files (`lint.py`), starts the addon once (`smoke.py`), lets a simulated player and three tanks meet (`flow.py`), tries every way two players can find each other (`cases.py`), and repeats everything that once went wrong (`repairs.py`). To see every page as a picture:

```
python tests/flow.py --pictures pictures
```

The simulation is not the game. Say in your pull request whether you tried the change in WoW Forever.

## Where things are

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains the folders and how a page is built, [docs/PROTOCOL.md](docs/PROTOCOL.md) the messages between players.

## House rules

- **Never write in public chat, and never trade gold, for the player.** The addon may fill in the chat box; the player presses Enter.
- **Never send more about a player than a meeting needs**, and describe every new field in `docs/PROTOCOL.md`.
- Treat everything that arrives from another player as untrusted: check the type, the length and the range.
- Old versions stay around. A changed message needs a new `W.PROTO` or must still be readable by the old one.
- Wrap text for players in `W.L["..."]`. Short, plain sentences.
- Colours of text and surfaces come from the tokens in `Theme/Tokens.lua`, so that they follow every look.
- Lua 5.1, tabs, no new globals.
- TankMe is small on purpose: it brings a tank and a player together. Prices, scores and dungeon guides were here once (0.3.0) and are gone for a reason.

## Licence

TankMe is GPL-3.0-only. By sending a pull request you agree that your work is published under it. Only bring in code and art whose licence allows that, and add it to [CREDITS.md](CREDITS.md). A file taken from somewhere else says so in its first line, with what you changed and when.

## Releasing (maintainers)

1. Set the version in `TankMeHire.toc`, `Core/Base.lua` and at the top of `CHANGELOG.md`.
2. Open a pull request with it and merge it once the three checks of `test.yml` are green. `main` accepts changes only this way, from maintainers too.
3. Tag the merged commit on `main` with exactly that version and push the tag:

   ```
   git switch main
   git pull
   git tag -a 0.4.0 -m 0.4.0
   git push origin 0.4.0
   ```

GitHub Actions tests, packages and publishes it: on CurseForge first when the secret `CF_API_TOKEN` is set, then as a GitHub release. If the upload to CurseForge fails there is no GitHub release either: fix the reason and run the job again. A version with `beta` or `alpha` in it (`0.5.0-beta1`) is released as one.
