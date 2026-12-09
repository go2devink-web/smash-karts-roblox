# WORKLOG

## 2026-12-09 — Build day

**Goal:** make a Smash-Karts-style Roblox game, playable locally in Roblox Studio,
and publishable to roblox.com.

**What changed**
- Wrote the architecture spec (`docs/SPEC.md`) for a server-authoritative arena
  kart shooter: shared config, kart factory, arena builder, bot AI, server,
  client HUD.
- Built the arena, kart physics (VehicleSeat + LinearVelocity/AlignOrientation),
  combat (server-side projectile hit detection), bots, leaderstats and the full
  HUD from Luau with no external assets.
- Added `tools/build_place.py`, which packs all sources into a standalone
  `SmashKarts.rbxlx` (XML place) and validates it; `tools/validate_place.luau`
  checks the generated place with Lune; `tools/check_syntax.ps1` parses every
  Luau file with the official compiler.
- Wrote `docs/PUBLISHING.md` (Studio play + publishing + optional Open Cloud
  script) and `tools/publish_opencloud.ps1`.

**Status:** playable prototype, bots + local multiplayer, publish guide ready.

**Next**
- Play-test in Studio, tune speed/damage in `GameConfig.luau`.
- Optional: add rounds, power-ups, sound.
