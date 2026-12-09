# SMASH KARTS CLONE — BUILD SPEC (single source of truth)

Roblox arena kart shooter, Smash-Karts style. Two runtime scripts + shared modules.
Everything is built from code at runtime (arena, karts, UI) so the place file only
contains scripts. No external assets, no asset IDs, no plugins required.

## File map / ownership

| Path | Class / Rojo name | Owner |
|---|---|---|
| `src/ReplicatedStorage/GameConfig.luau` | ModuleScript `GameConfig` | lead (done) |
| `src/ReplicatedStorage/KartFactory.luau` | ModuleScript `KartFactory` | agent-kart |
| `src/ServerScriptService/ArenaBuilder.luau` | ModuleScript `ArenaBuilder` | agent-arena |
| `src/ServerScriptService/BotAI.luau` | ModuleScript `BotAI` | agent-bot |
| `src/ServerScriptService/SmashKarts.server.luau` | Script `SmashKarts` | agent-server |
| `src/StarterPlayer/StarterPlayerScripts/SmashKartsClient.client.luau` | LocalScript `SmashKartsClient` | agent-client |
| `tools/build_place.py` | builds `SmashKarts.rbxlx` | lead |
| `docs/PUBLISHING.md`, `tools/publish_opencloud.ps1` | docs / publish helper | agent-publish |

Never edit a file you do not own. The lead integrates and fixes.

## Runtime layout

```
ReplicatedStorage
  GameConfig (ModuleScript)
  KartFactory (ModuleScript)
  Shoot (RemoteEvent, created by server at runtime)
  GameEvent (RemoteEvent, created by server at runtime)
ServerScriptService
  SmashKarts (Script)
  ArenaBuilder (ModuleScript)
  BotAI (ModuleScript)
StarterPlayer/StarterPlayerScripts
  SmashKartsClient (LocalScript)
Workspace
  Arena (Folder, built by server)
  Karts (Folder, built by server)
  Projectiles (Folder, built by server)
```

## GameConfig API (already written, read it)

`GameConfig.Arena`, `GameConfig.Kart`, `GameConfig.Combat`, `GameConfig.Match`,
`GameConfig.Palette`. All numbers are tuned, use them, do not hardcode duplicates.

## Kart runtime table (KartFactory)

```lua
type Kart = {
  model: Model,             -- PrimaryPart = chassis
  chassis: BasePart,
  seat: VehicleSeat?,       -- nil for bots
  owner: Player?,           -- nil for bots
  isBot: boolean,
  health: NumberValue,      -- child "Health" of model, value = current HP
  maxHealth: number,
  yaw: number,              -- radians, current heading
  alive: boolean,
  lastFire: number,         -- os.clock() of last shot, owned by server
  linearVelocity: LinearVelocity,
  alignOrientation: AlignOrientation,
  attachment: Attachment,
}
```

Kart model contract (exact child names, used by client `fromModel`):

- Model attributes: `IsKart` (boolean true), `Bot` (boolean), `OwnerUserId` (number, 0 for bots), `DisplayName` (string).
- `chassis` Part: `Name = "Chassis"`, unanchored, CanCollide true, size ~ (6, 1.6, 9).
- `Seat` VehicleSeat (`Name = "Seat"`, welded on top, CanCollide false, Massless true) — only for player karts; bots get a cosmetic `BotSeat` block in the same spot instead of a VehicleSeat (or no seat).
- `Health` NumberValue.
- `DriveAttachment` Attachment on chassis, CFrame identity.
- `LinearVelocity` LinearVelocity (`Attachment0 = DriveAttachment`, `RelativeTo = World`, `VelocityConstraintMode = Vector`, `ForceLimitMode = Magnitude`, `MaxForce = Config.Kart.MaxForce`).
- `AlignOrientation` AlignOrientation (`Attachment0 = DriveAttachment`, `Mode = OneAttachment`, `MaxTorque = Config.Kart.MaxTorque`, `Responsiveness = Config.Kart.TurnResponsiveness`, `RigidityEnabled = false`).
- `Body` visual parts welded with WeldConstraint, CanCollide false, Massless true; 4 wheels (cylinders, axis along X), spoiler, headlights. Neon/colored.
- Spawn: caller passes a ground-level CFrame; factory adds `Config.Kart.SpawnHeight` to Y.

Public functions:

```lua
KartFactory.create(opts) -> Kart
-- opts = { owner: Player?, isBot: boolean, cframe: CFrame (ground level), color: Color3?, index: number? }
-- builds model in workspace.Karts, sets PrimaryPart, health = Config.Combat.MaxHealth,
--   yaw from cframe.LookVector, alive = true. Does NOT call SetNetworkOwner (server does).
KartFactory.fromModel(model: Model, opts) -> Kart?
-- opts = { owner: Player?, isBot: boolean }; rebuilds the runtime table on the client
--   by finding Chassis/Seat/Health/DriveAttachment/LinearVelocity/AlignOrientation.
--   Returns nil (do not error) if any required child is missing; client retries later.
KartFactory.update(kart, input, dt)
-- input = { throttle: number (-1..1), steer: number (-1..1) }
-- yaw += steer * Config.Kart.TurnRate * dt
-- ao.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)   (level, world CFrame)
-- speed = throttle >= 0 and MaxSpeed or ReverseSpeed
-- lv.VectorVelocity = Vector3.new(math.sin? ... ) -- use horizontal look vector:
--   Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)) * throttle * speed
-- must be safe if kart.alive == false or parts destroyed (check kart.model.Parent)
KartFactory.getInput(kart) -> {throttle, steer}
-- seat.Throttle / seat.Steer clamped; zeros if no seat/occupant
KartFactory.teleport(kart, cframe)
-- PivotTo(cframe + Vector3.new(0, SpawnHeight, 0)); yaw = heading of cframe; zero velocity
KartFactory.destroy(kart)
-- alive=false, destroy model (pcall), optional small explosion is caller's job
KartFactory.getLook(kart) -> Vector3  -- horizontal unit look vector
```

`KartFactory` runs on server AND client, so it must not touch server-only APIs.

## ArenaBuilder

```lua
ArenaBuilder.build() -> (arena: Folder, spawnPoints: {CFrame})
```

- Destroys/creates `workspace.Arena`. Baseplate top surface at `y = 0`, size
  `Arena.FloorSize`, thickness 2.
- 4 walls at ±FloorSize/2, height `Arena.WallHeight`, anchored, CanCollide.
- 6–10 cover objects (boxes/cylinders) inside the arena, plus neon trim, 4 corner
  towers, center decorative ring. Nothing taller than 12 studs inside the playfield.
- No ramps, no holes, no Terrain. All anchored. Use `GameConfig.Palette`.
- `spawnPoints`: `Arena.SpawnCount` CFrames on a circle of radius `SpawnRadius`,
  ground level (`y = 0`), each `CFrame.lookAt(pos, Vector3.zero)` so karts face the
  center. Keep the ring clear of cover objects.
- Return spawn points in a deterministic order.

## BotAI

```lua
local BotAI = {}
function BotAI.new(kart, ctx) -> bot
-- ctx = {
--   getTargets = function() -> {Kart},   -- alive player karts only
--   fire = function(kart, direction),    -- server combat fire (has cooldown check)
--   arenaHalf = number,
-- }
function bot:update(dt, now) -> input   -- input = {throttle, steer}, may call ctx.fire
function bot:destroy()
```

Behaviour: pick nearest target every ~0.75 s (with jitter), drive toward it, orbit
when closer than ~35 studs, fire when target within ~140 studs and roughly ahead
(server still validates cooldown). Stuck detection: if speed < 5 for 1.2 s, steer
hard for 0.8 s. Keep inside arena bounds. No pathfinding service (flat arena).

## Server (SmashKarts Script)

Responsibilities:

1. Build arena, create remote events, set lighting, `Players.RespawnTime`.
2. Spawn a kart per player on `CharacterAdded` (after HumanoidRootPart exists),
   `seat:Sit(humanoid)`, disable character part collisions, set network owner to
   the player, set `player.Kart` ObjectValue. On death: clear ObjectValue, set
   `player:SetAttribute("RespawnAt", workspace:GetServerTimeNow() + RespawnTime)`,
   destroy kart, kill humanoid so Roblox respawns it.
3. Spawn `Match.BotCount` bots, server network owner nil, respawn 3 s after death.
4. `Shoot` RemoteEvent: server-validated fire (`kart.alive`, cooldown, direction is
   Vector3). Fires projectiles; projectiles are anchored neon parts moved every
   Heartbeat, hit-tested with `workspace:GetPartBoundsInRadius` against kart models.
5. Damage, kill credit, leaderstats (`Kills`, `Deaths`), `GameEvent` broadcasts:
   - all clients: `{ kind = "kill", killer = "<name>", victim = "<name>", killerIsBot = bool, victimIsBot = bool }`
   - victim client: `{ kind = "hit" }`
6. Bots: require BotAI, update input, call `KartFactory.update` server-side each
   Heartbeat (server owns bot physics), fire via shared `fireKart`.
7. Cleanup on PlayerRemoving / kart destroyed. Never error if instances vanish.
8. Respawn bot karts after 3 s; keep GameEvent kill feed working for bot kills.
9. `player.CharacterAutoLoads` stays true. Guard against duplicate karts.
10. Add a brief `{ kind = "system", text = "..." }` event on player join for feed? optional.

Server must be resilient: wrap risky per-frame work in checks, never yield inside
Heartbeat loops, use `task.spawn` for delays.

## Client (SmashKartsClient LocalScript)

1. Wait for `GameConfig`, `KartFactory`, remotes, `player.Kart` ObjectValue.
2. Each Heartbeat: if kart model present, `fromModel` (retry on nil), read
   `KartFactory.getInput` (VehicleSeat already maps WASD) and call
   `KartFactory.update` locally (client owns its kart physics). This gives smooth
   local driving; server only handles damage.
3. Scriptable chase camera behind/above kart, smoothed, FOV ~ 78. When dead, hold
   last camera position and show respawn overlay.
4. Shooting: hold Space / left mouse / touch button -> `Shoot:FireServer(dir)` with
   `camera.CFrame.LookVector`, throttled by `Config.Combat.FireCooldown` locally.
5. HUD built in code (ScreenGui):
   - health bar bottom-left (reads kart Health NumberValue)
   - scoreboard top-right (players sorted by Kills, update ~2/s, highlight local)
   - kill feed top-center (last 5 events, auto-fade 4 s)
   - respawn/death overlay with countdown from `RespawnAt` attribute
   - crosshair center, heat/cooldown bar, controls hint, red hit flash on `hit`
   - big touch SHOOT button on touch devices only
6. Handle `player.Kart` changes and `GameEvent` events. No external assets/audio.

## Remotes

- `Shoot` (RemoteEvent, ReplicatedStorage): client -> server, single arg `direction: Vector3`.
- `GameEvent` (RemoteEvent, ReplicatedStorage): server -> client(s), single table arg.

## Style / correctness rules

- Luau, `--!strict` optional (do not use strict if it causes noise); no `wait()`,
  use `task.wait`, `task.delay`, `os.clock`, `workspace:GetServerTimeNow`.
- No deprecated APIs (`BodyVelocity`, `BodyGyro`, `wait`, `spawn`).
- No external asset IDs, no HTTP, no DataStore.
- Everything must work in a brand-new empty Baseplate place when the scripts are
  inserted; the server builds the world.
- Keep per-frame allocations low; reuse tables where practical.
