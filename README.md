# SMASH KARTS — a Smash-Karts-style Roblox arena shooter

A complete, self-contained Roblox game: kart combat in a neon arena against bots
and friends. Everything (arena, karts, physics, HUD, effects) is built from Luau
code at runtime — no external assets, no plugins, no DataStores.

![status](https://img.shields.io/badge/status-playable-00e6ff)

## What's in the box

- **Arcade kart driving** — WASD/arrows throttle and steer via `VehicleSeat`,
  speed-sensitive turning, a little drift, client-owned physics for low latency.
- **Arena** — 360×360 neon-sunset arena with tiled floor, glowing lanes, a central
  reactor, cover lanes, corner towers and a branded wall sign.
- **Combat** — hold Space / left click to fire plasma bolts. 100 HP, 25 damage per
  hit, 0.42 s cooldown, server-authoritative hit detection, wall collision.
- **Spawn protection** — 4 second shield after every spawn, with a HUD countdown.
- **Bots** — 3 AI karts (Rusty, Nitro, Bolt) that chase, circle-strafe, lead their
  shots and respawn automatically. Great for solo play.
- **Lobby** — die and you respawn in a floating neon lobby; press
  **ENTER THE ARENA** to jump back in.
- **Multiplayer** — server-authoritative free-for-all for any player count; every
  player gets their own kart, health, score, spawn point, lobby slot and name tag.
- **HUD** — health bar, live scoreboard, kill feed, respawn overlay, hit flash,
  crosshair, cooldown bar, controls hint, mobile FIRE button.
- **Scoring** — per-player Kills/Deaths leaderstats, kill credit for players and bots.
- **Game passes** - three optional Robux upgrades: **2x Speed** (100 R$),
  **Gold Kart** (250 R$, +50 HP and gold body) and **Explosive Bullets**
  (100 R$, splash damage). A **SHOP** button in the top-right opens the GAME
  PASSES panel with live prices. Setup: [docs/GAMEPASSES.md](docs/GAMEPASSES.md).

## Files

```
SmashKarts.rbxlx                     <- open this in Roblox Studio (ready to play)
default.project.json                 <- optional Rojo project
src/ReplicatedStorage/GameConfig.luau
src/ReplicatedStorage/KartFactory.luau
src/ServerScriptService/SmashKarts.server.luau
src/ServerScriptService/ArenaBuilder.luau
src/ServerScriptService/BotAI.luau
src/StarterPlayer/StarterPlayerScripts/SmashKartsClient.client.luau
tools/build_place.py                 <- rebuilds SmashKarts.rbxlx from src/
tools/check_syntax.ps1               <- Luau syntax check for all sources
tools/publish_opencloud.ps1          <- optional CLI publish helper
docs/SPEC.md                         <- architecture / interfaces
docs/GAMEPASSES.md                   <- create, price and wire up the three game passes
docs/QUICKSTART.md                   <- one-page "play it now" guide
docs/screenshots/gameplay.png        <- in-arena screenshot
docs/screenshots/lobby.png           <- lobby screenshot
docs/thumbnails/smash-karts-thumbnail-1920x1080.png  <- ready-to-upload thumbnail
docs/thumbnails/smash-karts-icon-512.png             <- ready-to-upload icon
docs/PUBLISHING.md                   <- step-by-step local play + publishing guide
```

## Play it locally (2 minutes)

1. Install **Roblox Studio**: https://www.roblox.com/download/studio
2. Open `SmashKarts.rbxlx` (double-click it, or Studio → **File → Open from File**).
3. Press **Play** (F5). You spawn in a kart with 3 bots. Drive with **WASD**
   (or the arrow keys), shoot with **Space** or **left click**. When you die you
   land in the lobby - press **ENTER THE ARENA** to get back in.
4. For multiplayer testing in Studio: **Test → Server & Clients**, set 2 clients,
   press Play. On roblox.com the same place supports any number of players.

The full walkthrough, including publishing to roblox.com, is in
[docs/PUBLISHING.md](docs/PUBLISHING.md).

![Smash Karts gameplay](docs/screenshots/gameplay.png)

![Smash Karts lobby](docs/screenshots/lobby.png)

## Multiplayer

The server owns every kart, projectile and score, so the same place works for one
player or a full lobby.

- **Test locally:** Studio → **Test → Server & Clients**, choose 2+ clients, Play.
  Each client gets its own kart and camera; kills and deaths update live for both.
- **Online:** publish once (see [docs/PUBLISHING.md](docs/PUBLISHING.md)), set the
  experience public, then share the game link. Friends join the same server and
  play free-for-all with the bots.
- **Lobby:** dead players wait in the floating lobby (separate spots per player)
  and rejoin with the **ENTER THE ARENA** button.

## Rebuild the place file

```powershell
python tools/build_place.py
powershell -ExecutionPolicy Bypass -File tools/check_syntax.ps1
```

`build_place.py` embeds every `.luau` file into the `.rbxlx` as the right
Script/ModuleScript/LocalScript and validates the generated XML.

## Tuning

All gameplay numbers live in `src/ReplicatedStorage/GameConfig.luau`
(speed, turn rate, damage, cooldown, bot count, respawn time, palette). Edit,
rebuild, and the whole game picks up the change.
