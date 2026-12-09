# WORKLOG

## 2026-12-09 - Build day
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

## 2026-12-09 — Game passes + shop

- Added two optional game passes in `GameConfig.luau`: **2x Speed**
  (`DoubleSpeed`) and **Gold Kart** (+50 HP, gold body, +20% speed).
  `Id = 0` means "not configured"; `TestUnlockInStudio = true` unlocks both in
  Studio for testing.
- Added a **SHOP** button (top-right) with a GAME PASSES panel (BUY/OWNED).
  After purchase the client fires `RefreshPasses`; the server re-checks
  ownership and applies bonuses instantly to the spawned kart's
  `SpeedMultiplier`/`MaxHealth` attributes.
- Wrote `docs/GAMEPASSES.md` (create → copy Pass ID → config → rebuild →
  publish → test/troubleshoot) and linked it from the README.
- Corrected the publish guide details (Studio Test modes, re-publish after a
  rebuild, passes belong to one experience).

**Next**
- Create the real passes in the Creator Dashboard and paste the IDs in.
- Play-test the purchase flow with `TestUnlockInStudio = false`.

## 2026-12-09 — Arena v2, lobby, multiplayer polish

- Rebuilt the arena: sunset lighting + atmosphere/bloom, four-tone tiled floor,
  neon ring/spokes, central reactor, new cover lanes, corner towers, wall pylons
  and a "SMASH KARTS" wall sign. Lobby is a floating neon room above the arena.
- Steering: speed-sensitive turn rate (3.0–5.2 rad/s), higher alignment
  responsiveness and a light drift model, so left/right stay responsive at
  2×/Gold Kart speeds. Fixed the inverted steer sign.
- Death flow: players now respawn in the lobby with normal walking controls and a
  big **ENTER THE ARENA** button; separate lobby spots per player.
- Added a 4-second spawn shield with a HUD countdown and `shielded` feedback.
- Added **Explosive Bullets** (splash damage) — free for everyone for now via
  `FreeForEveryone = true`.
- Multiplayer: farthest-from-others spawn selection, per-player lobby slots and
  floating name tags over every kart; docs explain Studio Server & Clients.
- Improved auto-capture tooling (DPI-aware full-window screenshots) and refreshed
  README/QUICKSTART/GAMEPASSES docs with screenshots.

## 2026-12-09 — Paid game passes

- Removed the free grant for Explosive Bullets. All three passes are now real
  paid passes: 2x Speed (100 R$), Gold Kart (250 R$), Explosive Bullets (100 R$).
- Shop shows live Robux prices fetched with `MarketplaceService:GetProductInfo`
  (config `Price` is only a fallback), with `R$` labels on the BUY buttons.
- `TestUnlockInStudio` is now `false` by default, so Studio shows the real BUY
  prompts instead of unlocking everything.
- Pass IDs still need to be created on the Creator Dashboard and pasted into
  `GameConfig.luau`; BUY intentionally shows a setup hint while `Id = 0`.


