# SMASH KARTS — a Smash-Karts-style Roblox arena shooter

A complete, self-contained Roblox game: kart combat in a neon arena against bots
and friends. Everything (arena, karts, physics, HUD, effects) is built from Luau
code at runtime — no external assets, no plugins, no DataStores.

![status](https://img.shields.io/badge/status-playable-00e6ff)

## What's in the box

- **Arcade kart driving** — WASD throttle/steer via `VehicleSeat`, smooth 62 studs/s
  top speed, snappy turning, client-owned physics for low input latency.
- **Arena** — 360×360 neon arena with walls, cover blocks, corner towers and a
  glowing centre ring, plus 8 spawn points.
- **Combat** — hold Space / left click to fire plasma bolts. 100 HP, 25 damage per
  hit, 0.42 s cooldown, server-authoritative hit detection and cooldowns.
- **Bots** — 3 AI karts (Rusty, Nitro, Bolt) that chase, circle-strafe, lead their
  shots and respawn automatically. Great for solo play.
- **HUD** — health bar, live scoreboard, kill feed, respawn overlay, hit flash,
  crosshair, cooldown bar, controls hint, mobile FIRE button.
- **Scoring** — per-player Kills/Deaths leaderstats, kill credit for players and bots.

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
docs/PUBLISHING.md                   <- step-by-step local play + publishing guide
```

## Play it locally (2 minutes)

1. Install **Roblox Studio**: https://www.roblox.com/download/studio
2. Open `SmashKarts.rbxlx` (double-click it, or Studio → **File → Open from File**).
3. Press **Play** (F5). You spawn in a kart with 3 bots. Drive with **WASD**,
   shoot with **Space** or **left click**.
4. For multiplayer testing in Studio: **Test → Start Server** (or the Clients/
   Server buttons in the Test tab), then start 2–3 players.

The full walkthrough, including publishing to roblox.com, is in
[docs/PUBLISHING.md](docs/PUBLISHING.md).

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
