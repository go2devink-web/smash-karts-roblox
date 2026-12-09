--!nonstrict
-- SmashKarts.server.luau
-- Authoritative game server for the Smash Karts clone.
--
-- * builds the arena and shared instances at runtime,
-- * spawns/respawns player karts on character spawn and death,
-- * spawns and drives BotAI bots on Heartbeat,
-- * validates shots, moves projectiles, resolves hits/damage/kills,
-- * owns leaderstats and the GameEvent kill feed.
--
-- The client is never trusted: directions are clamped/normalized and the
-- fire cooldown is enforced here with os.clock().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))
local KartFactory = require(ReplicatedStorage:WaitForChild("KartFactory"))
local ArenaBuilder = require(script.Parent:WaitForChild("ArenaBuilder"))
local BotAI = require(script.Parent:WaitForChild("BotAI"))

local ARENA_HALF = GameConfig.Arena.FloorSize / 2
local MATCH = GameConfig.Match
local COMBAT = GameConfig.Combat
local PALETTE = GameConfig.Palette
local PASSES = GameConfig.GamePasses or {}

-- State

local kartRegistry = {}     -- [Model] -> kart (players + bots)
local stats = {}            -- [Player] -> { kills = IntValue, deaths = IntValue }
local playerKart = {}       -- [Player] -> kart
local playerInArena = {}    -- [Player] -> boolean (false while waiting in the lobby)
local playerIndex = {}      -- [Player] -> join index (used for colors)
local spawnGeneration = {}  -- [Player] -> number, guards duplicate kart spawns
local handledPlayers = {}   -- [Player] -> true
local nextPlayerIndex = 0

local botSlots = {}         -- array of { index, kart, ai, pending, removed }
local botSlotByKart = {}    -- [kart] -> slot
local activeProjectiles = {} -- array of projectile records

local projectilesFolder -- Workspace.Projectiles
local arenaFolder       -- Workspace.Arena (excluded from projectile overlaps)
local shootRemote       -- ReplicatedStorage.Shoot
local gameEventRemote   -- ReplicatedStorage.GameEvent
local refreshPassesRemote -- ReplicatedStorage.RefreshPasses
local enterArenaRemote  -- ReplicatedStorage.EnterArena
local spawnPoints = {}  -- { CFrame }
local overlapParams     -- OverlapParams reused by every projectile

-- Small utilities

local function ensureFolder(parent, name)
	local existing = parent:FindFirstChild(name)
	if existing then
		if existing:IsA("Folder") then return existing end
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function ensureRemote(name)
	local existing = ReplicatedStorage:FindFirstChild(name)
	if existing then
		if existing:IsA("RemoteEvent") then return existing end
		existing:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = ReplicatedStorage
	return remote
end

-- Fallback spawn ring, used only if ArenaBuilder does not return one.
local function makeDefaultSpawnPoints()
	local points = {}
	local count = GameConfig.Arena.SpawnCount
	local radius = GameConfig.Arena.SpawnRadius
	for i = 1, count do
		local angle = ((i - 1) / count) * math.pi * 2
		local position = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		points[i] = CFrame.lookAt(position, Vector3.zero)
	end
	return points
end

local function pickSpawnCFrame()
	if #spawnPoints == 0 then return CFrame.new(0, 0, 0) end

	-- With several players, pick the spawn point farthest from every live kart
	-- so nobody materialises inside a teammate or a bot.
	local bestPoint = spawnPoints[1]
	local bestDistance = -math.huge
	for _, point in ipairs(spawnPoints) do
		if typeof(point) == "CFrame" then
			local minDistance = math.huge
			for _, kart in pairs(kartRegistry) do
				if kart.alive and kart.chassis and kart.chassis.Parent then
					local distance = (kart.chassis.Position - point.Position).Magnitude
					if distance < minDistance then minDistance = distance end
				end
			end
			if minDistance == math.huge then minDistance = 1000 end
			if minDistance > bestDistance then
				bestDistance = minDistance
				bestPoint = point
			end
		end
	end

	if typeof(bestPoint) ~= "CFrame" then return CFrame.new(0, 0, 0) end
	return bestPoint
end

-- Cosmetic explosion with no physics side effects.
local function spawnExplosion(position, radius)
	local explosion = Instance.new("Explosion")
	explosion.BlastPressure = 0
	explosion.DestroyJointRadiusPercent = 0
	explosion.BlastRadius = radius
	explosion.Position = position
	explosion.Visible = true
	explosion.Parent = Workspace
	task.delay(2, function()
		if explosion and explosion.Parent then explosion:Destroy() end
	end)
end

-- Resolve a world part back to a registered, alive kart.
local function kartFromPart(part)
	if not part then return nil end
	local model = part:FindFirstAncestorOfClass("Model")
	if not model or model:GetAttribute("IsKart") ~= true then return nil end
	local kart = kartRegistry[model]
	if kart and kart.alive and kart.model == model then return kart end
	return nil
end

-- Forget a kart and destroy its model. Safe for players and bots.
local function unregisterKart(kart)
	if not kart then return end
	kart.alive = false

	local model = kart.model
	if model then
		if kartRegistry[model] == kart then kartRegistry[model] = nil end
		botSlotByKart[kart] = nil
	end

	local owner = kart.owner
	if owner then
		if playerKart[owner] == kart then playerKart[owner] = nil end
		local kartValue = owner:FindFirstChild("Kart")
		if kartValue and kartValue:IsA("ObjectValue") then
			pcall(function()
				if kartValue.Value == model then kartValue.Value = nil end
			end)
		end
	end

	pcall(KartFactory.destroy, kart)
end

-- Alive player karts only; supplied to BotAI as ctx.getTargets.
local function getPlayerKartTargets()
	local targets = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local kart = playerKart[player]
		if kart and kart.alive and kart.model and kart.model.Parent then
			targets[#targets + 1] = kart
		end
	end
	return targets
end

-- World setup

ensureFolder(Workspace, "Karts")
projectilesFolder = ensureFolder(Workspace, "Projectiles")
shootRemote = ensureRemote("Shoot")
gameEventRemote = ensureRemote("GameEvent")
refreshPassesRemote = ensureRemote("RefreshPasses")
enterArenaRemote = ensureRemote("EnterArena")

Players.RespawnTime = MATCH.RespawnTime
Players.CharacterAutoLoads = true

pcall(function()
	Lighting.ClockTime = 14
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(70, 74, 90)
	Lighting.OutdoorAmbient = Color3.fromRGB(120, 126, 145)
	Lighting.FogEnd = 2000
end)

local buildOk, builtArena, builtSpawns = pcall(ArenaBuilder.build)
if buildOk and builtArena and builtArena:IsA("Folder") then
	arenaFolder = builtArena
else
	arenaFolder = ensureFolder(Workspace, "Arena")
end

-- Fallback spawn point if the arena build failed or someone opened a variant
-- place without the arena builder.
if not Workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
	local startSpawn = Instance.new("SpawnLocation")
	startSpawn.Name = "StartSpawn"
	startSpawn.Size = Vector3.new(10, 1, 10)
	startSpawn.CFrame = CFrame.new(0, 40, 0)
	startSpawn.Anchored = true
	startSpawn.CanCollide = false
	startSpawn.Transparency = 1
	startSpawn.Neutral = true
	startSpawn.Duration = 0
	startSpawn.Enabled = true
	startSpawn.Parent = Workspace
end

if buildOk and type(builtSpawns) == "table" and #builtSpawns > 0 then
	spawnPoints = builtSpawns
else
	spawnPoints = makeDefaultSpawnPoints()
end

-- Projectiles ignore other projectiles and the static arena.
overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude
overlapParams.FilterDescendantsInstances = { projectilesFolder }

-- Combat: firing

local function fireKart(kart, direction)
	if not kart or not kart.alive then return false end
	local model = kart.model
	if not model or not model.Parent or not projectilesFolder then return false end
	if typeof(direction) ~= "Vector3" then return false end
	if direction.Magnitude <= 0.001 or direction.Magnitude ~= direction.Magnitude then
		return false
	end

	local now = os.clock()
	if now - (kart.lastFire or 0) < COMBAT.FireCooldown then return false end

	-- Keep shots roughly horizontal: final Y is inside [-0.25, 0.35]; near-
	-- vertical aim falls back to the kart heading. Unit length also neutralizes
	-- huge client vectors.
	local look = direction.Unit
	if look.Magnitude ~= look.Magnitude or look.Magnitude <= 0.001 then return false end
	local y = math.clamp(look.Y, -0.25, 0.35)
	local horizontal = Vector3.new(look.X, 0, look.Z)
	local horizontalLength = horizontal.Magnitude
	if horizontalLength < 1e-4 then
		local yaw = kart.yaw or 0
		horizontal = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
		horizontalLength = 1
	end
	local dir = horizontal * (math.sqrt(math.max(0, 1 - y * y)) / horizontalLength) + Vector3.new(0, y, 0)

	local chassis = kart.chassis
	local basePosition
	if chassis and chassis.Parent then
		basePosition = chassis.Position
	else
		basePosition = model:GetPivot().Position
	end
	local origin = basePosition + dir * 6 + Vector3.new(0, 1.2, 0)
	local color = (chassis and chassis.Parent and chassis.Color) or PALETTE.Neon

	-- Explosive Bullets game pass: orange, larger shots that splash on impact.
	local explosive = false
	local kartOwner = kart.owner
	if kartOwner and not kart.isBot and kartOwner:GetAttribute("PassExplosiveBullets") == true then
		explosive = true
	end

	local part = Instance.new("Part")
	part.Name = explosive and "ExplosiveProjectile" or "Projectile"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * (explosive and (COMBAT.ProjectileSize * 1.35) or COMBAT.ProjectileSize)
	part.Material = Enum.Material.Neon
	part.Color = explosive and Color3.fromRGB(255, 138, 36) or color
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(origin)

	local light = Instance.new("PointLight")
	light.Brightness = explosive and 2.2 or 1.2
	light.Range = explosive and 13 or 8
	light.Color = part.Color
	light.Shadows = false
	light.Parent = part

	part.Parent = projectilesFolder
	activeProjectiles[#activeProjectiles + 1] = {
		part = part,
		dir = dir,
		ownerKart = kart,
		spawnTime = now,
		speed = COMBAT.ProjectileSpeed,
		explosive = explosive,
	}
	kart.lastFire = now
	return true
end

-- Bots

local spawnBot -- forward declaration; scheduleBotRespawn calls it

local function scheduleBotRespawn(slot)
	if not slot or slot.pending or slot.removed then return end
	slot.pending = true
	task.delay(MATCH.BotRespawnTime, function()
		slot.pending = false
		if slot.removed then return end
		spawnBot(slot)
	end)
end

spawnBot = function(slot)
	if slot and slot.removed then return end
	if slot and slot.kart and slot.kart.alive and slot.kart.model and slot.kart.model.Parent then
		return -- already has a live bot
	end

	-- Slots are created once and refilled on death, so BotCount stays fixed.
	if not slot then
		slot = { index = #botSlots + 1, pending = false }
		botSlots[#botSlots + 1] = slot
	end

	local index = slot.index or 1
	local colors = PALETTE.KartColors
	local color = colors[((index - 1) % #colors) + 1]

	local ok, kart = pcall(KartFactory.create, {
		isBot = true,
		cframe = pickSpawnCFrame(),
		color = color,
		index = index,
	})
	if not ok or type(kart) ~= "table" or not kart.model then
		warn("[SmashKarts] Bot kart creation failed: " .. tostring(kart))
		scheduleBotRespawn(slot)
		return
	end

	local model = kart.model
	local names = MATCH.BotNames
	local displayName = "Bot " .. tostring(index)
	if #names > 0 then
		displayName = names[((index - 1) % #names) + 1] or displayName
	end
	model:SetAttribute("DisplayName", displayName)

	if kart.chassis then
		pcall(function() kart.chassis:SetNetworkOwner(nil) end)
	end

	local aiOk, ai = pcall(BotAI.new, kart, {
		getTargets = getPlayerKartTargets,
		fire = fireKart,
		arenaHalf = ARENA_HALF,
	})
	if not aiOk or not ai then
		warn("[SmashKarts] BotAI.new failed: " .. tostring(ai))
		unregisterKart(kart)
		scheduleBotRespawn(slot)
		return
	end

	slot.kart = kart
	slot.ai = ai
	slot.pending = false
	kartRegistry[model] = kart
	botSlotByKart[kart] = slot
	print(("[SmashKarts] bot %s online"):format(displayName))
end

-- Damage and kills

local function kill(victimKart, attackerKart)
	if not victimKart or not victimKart.alive then return end
	victimKart.alive = false -- re-entry guard before any deferred work

	local victimModel = victimKart.model
	local deathPos = Vector3.zero
	if victimModel and victimModel.Parent then
		deathPos = victimModel:GetPivot().Position
	elseif victimKart.chassis and victimKart.chassis.Parent then
		deathPos = victimKart.chassis.Position
	end

	local victimIsBot = victimKart.isBot == true
	local victimPlayer = victimKart.owner
	local victimName = "?"
	if victimIsBot then
		victimName = (victimModel and victimModel:GetAttribute("DisplayName")) or "Bot"
	elseif victimPlayer then
		victimName = victimPlayer.DisplayName
	end

	local killerName = "Arena"
	local killerIsBot = false
	local attackerPlayer = nil
	if attackerKart and attackerKart ~= victimKart then
		killerIsBot = attackerKart.isBot == true
		if killerIsBot then
			local attackerModel = attackerKart.model
			killerName = (attackerModel and attackerModel:GetAttribute("DisplayName")) or "Bot"
		else
			attackerPlayer = attackerKart.owner
			if attackerPlayer then killerName = attackerPlayer.DisplayName end
		end
	end

	if attackerPlayer and attackerPlayer ~= victimPlayer then
		local attackerStats = stats[attackerPlayer]
		if attackerStats and attackerStats.kills then attackerStats.kills.Value += 1 end
	end
	if victimPlayer and not victimIsBot then
		local victimStats = stats[victimPlayer]
		if victimStats and victimStats.deaths then victimStats.deaths.Value += 1 end
	end

	if gameEventRemote then
		gameEventRemote:FireAllClients({
			kind = "kill",
			killer = killerName,
			victim = victimName,
			killerIsBot = killerIsBot,
			victimIsBot = victimIsBot,
		})
	end

	-- Bots: free the slot and schedule a delayed refill.
	if victimIsBot then
		local slot = botSlotByKart[victimKart]
		botSlotByKart[victimKart] = nil
		if slot then
			local ai = slot.ai
			slot.kart = nil
			slot.ai = nil
			if ai then pcall(function() ai:destroy() end) end
			scheduleBotRespawn(slot)
		end
	end

	unregisterKart(victimKart)
	spawnExplosion(deathPos, 8)

	-- Player: mark respawn time, then kill the humanoid after the kart model
	-- is gone so the seat weld does not fight the death.
	if victimPlayer and not victimIsBot then
		playerInArena[victimPlayer] = false
		victimPlayer:SetAttribute("RespawnAt", Workspace:GetServerTimeNow() + MATCH.RespawnTime)
		local character = victimPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		task.defer(function()
			if humanoid and humanoid.Parent and humanoid.Health > 0 then
				humanoid.Health = 0
			end
		end)
	end
end

local function damageKart(kart, amount, attackerKart)
	if not kart or not kart.alive then return end
	-- Brief spawn shield so a freshly spawned player is not deleted by bots
	-- while the camera and seat settle. The client shows the countdown.
	if kart.spawnProtectedUntil and Workspace:GetServerTimeNow() < kart.spawnProtectedUntil then
		local protectedOwner = kart.owner
		if protectedOwner and not kart.isBot and gameEventRemote then
			gameEventRemote:FireClient(protectedOwner, { kind = "shielded" })
		end
		return
	end
	local model = kart.model
	if not model or not model.Parent then return end
	local health = kart.health
	if not health then return end
	health.Value -= amount

	local owner = kart.owner
	if owner and not kart.isBot and gameEventRemote then
		gameEventRemote:FireClient(owner, { kind = "hit" })
	end

	if health.Value <= 0 then kill(kart, attackerKart) end
end

-- Projectiles (server Heartbeat)

local function updateProjectiles(dt, now)
	if #activeProjectiles == 0 then return end
	local lifetime = COMBAT.ProjectileLifetime
	local speed = COMBAT.ProjectileSpeed
	local radius = COMBAT.HitRadius

	-- Iterate backwards so table.remove is safe.
	for i = #activeProjectiles, 1, -1 do
		local projectile = activeProjectiles[i]
		local part = projectile.part
		local remove = false
		local hitKart = nil
		local blocked = false
		local hitPos = nil

		if not part or not part.Parent then
			remove = true
		elseif now - projectile.spawnTime >= lifetime then
			remove = true
		else
			local position = part.Position + projectile.dir * (speed * dt)
			part.CFrame = CFrame.new(position)

			if overlapParams then
				local nearby = Workspace:GetPartBoundsInRadius(position, radius, overlapParams)
				for _, candidate in ipairs(nearby) do
					local candidateKart = kartFromPart(candidate)
					if candidateKart and candidateKart ~= projectile.ownerKart then
						hitKart = candidateKart
						hitPos = position
						break
					elseif not candidateKart and candidate.CanCollide and candidate.Name ~= "Floor" then
						-- Concrete walls, cover and towers stop bullets. The
						-- floor is skipped: a level shot always grazes its
						-- bounding box and would detonate at the muzzle.
						if candidate:FindFirstAncestor("Arena") then
							blocked = true
							hitPos = position
							break
						end
					end
				end
			end
			if hitKart or blocked then remove = true end
		end

		if remove then
			table.remove(activeProjectiles, i)
			if part and part.Parent then part:Destroy() end
			-- A projectile damages at most one kart and is consumed on hit.
			if hitKart then
				damageKart(hitKart, COMBAT.Damage, projectile.ownerKart)

				if projectile.explosive and PASSES.ExplosiveBullets then
					-- Splash: every other kart inside the blast radius takes
					-- splash damage (the direct target already took a hit).
					local splashRadius = tonumber(PASSES.ExplosiveBullets.SplashRadius) or 18
					local splashDamage = tonumber(PASSES.ExplosiveBullets.SplashDamage) or 30
					local alreadyHit = { [hitKart] = true }
					local nearby = overlapParams
						and Workspace:GetPartBoundsInRadius(hitPos, splashRadius, overlapParams)
						or {}
					for _, candidate in ipairs(nearby) do
						local other = kartFromPart(candidate)
						if
							other
							and other ~= projectile.ownerKart
							and other.alive
							and not alreadyHit[other]
						then
							alreadyHit[other] = true
							damageKart(other, splashDamage, projectile.ownerKart)
						end
					end
					spawnExplosion(hitPos, splashRadius)
				else
					spawnExplosion(hitPos, 5)
				end
			elseif blocked then
				spawnExplosion(hitPos, 4)
			end
		end
	end
end

-- Game passes ---------------------------------------------------------------

local function isPassOwned(player, key)
	local pass = PASSES[key]
	if type(pass) ~= "table" then return false end
	if PASSES.TestUnlockInStudio == true and RunService:IsStudio() then
		return true
	end
	local passId = tonumber(pass.Id) or 0
	if passId <= 0 then return false end
	local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, passId)
	return ok and owns == true
end

-- Roblox stores the real Robux price on the website. Cache it per pass ID so
-- the shop can show "R$ 100" instead of a guess.
local passPriceCache = {}
local function getPassPrice(pass)
	local passId = tonumber(pass.Id) or 0
	if passId <= 0 then
		return tonumber(pass.Price) or 0
	end
	local cached = passPriceCache[passId]
	if cached ~= nil then
		return cached
	end
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(passId, Enum.InfoType.GamePass)
	end)
	local price = ok and tonumber(info and info.PriceInRobux) or tonumber(pass.Price) or 0
	passPriceCache[passId] = price
	return price
end

local function refreshPasses(player)
	if not player or not player.Parent then return end
	player:SetAttribute("PassDoubleSpeed", isPassOwned(player, "DoubleSpeed"))
	player:SetAttribute("PassGoldKart", isPassOwned(player, "GoldKart"))
	player:SetAttribute("PassExplosiveBullets", isPassOwned(player, "ExplosiveBullets"))

	for key, pass in pairs(PASSES) do
		if type(pass) == "table" then
			player:SetAttribute("PassPrice_" .. key, getPassPrice(pass))
		end
	end
end

-- Applies 2x Speed / Gold Kart bonuses to a freshly spawned (or currently
-- living) kart. The model attributes are replicated so the owning client's
-- local physics uses the same top speed and the HUD reads the right max HP.
local function applyPassesToKart(player, kart, fullHeal)
	if not kart or not kart.alive then return end
	local model = kart.model
	if not model or not model.Parent then return end

	local doubleSpeed = player:GetAttribute("PassDoubleSpeed") == true
	local gold = player:GetAttribute("PassGoldKart") == true

	local multiplier = 1
	if doubleSpeed then multiplier *= 2 end
	if gold then multiplier *= 1.2 end
	kart.speedMultiplier = multiplier
	model:SetAttribute("SpeedMultiplier", multiplier)

	local oldMaxHealth = tonumber(kart.maxHealth) or COMBAT.MaxHealth
	local maxHealth = COMBAT.MaxHealth + (gold and 50 or 0)
	kart.maxHealth = maxHealth
	model:SetAttribute("MaxHealth", maxHealth)
	if kart.health then
		local health = kart.health.Value
		if fullHeal then
			health = maxHealth
		elseif maxHealth > oldMaxHealth then
			-- Buying Gold Kart mid-life grants the extra 50 HP, not a full heal.
			health = health + (maxHealth - oldMaxHealth)
		end
		kart.health.Value = math.clamp(health, 0, maxHealth)
	end
	model:SetAttribute("KartTier", gold and "Gold" or "Standard")

	if gold then
		local chassis = kart.chassis
		if chassis and chassis.Parent then chassis.Color = PALETTE.Gold end
		local spoiler = model:FindFirstChild("Spoiler")
		if spoiler and spoiler:IsA("BasePart") then spoiler.Color = PALETTE.Gold end
	end
end

-- Player lifecycle

local function createPlayerKart(player, character, humanoid)
	if not player.Parent or not character then return end
	if player.Character ~= character then return end
	if not humanoid or humanoid.Health <= 0 then return end

	-- Generation token: if two CharacterAdded paths race, only the newest kart
	-- survives and the older one is cleaned up below.
	local generation = (spawnGeneration[player] or 0) + 1
	spawnGeneration[player] = generation
	playerInArena[player] = true

	local previous = playerKart[player]
	if previous then unregisterKart(previous) end

	local index = playerIndex[player] or 1
	local colors = PALETTE.KartColors
	local color = colors[((index - 1) % #colors) + 1]
	local spawnCFrame = pickSpawnCFrame()

	if player:GetAttribute("PassDoubleSpeed") == nil then
		pcall(refreshPasses, player)
	end

	local ok, kart = pcall(KartFactory.create, {
		owner = player,
		isBot = false,
		cframe = spawnCFrame,
		color = color,
		index = index,
	})
	if not ok or type(kart) ~= "table" or not kart.model then
		warn("[SmashKarts] KartFactory.create failed for " .. player.Name .. ": " .. tostring(kart))
		return
	end

	local model = kart.model
	kart.character = character

	-- Put the character at the spawn point before seating it. A place with no
	-- SpawnLocation would otherwise drop the character at the world origin,
	-- which can be inside the arena floor.
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.CFrame = spawnCFrame + Vector3.new(0, 6, 0)
	end

	applyPassesToKart(player, kart, true)

	if kart.chassis then
		pcall(function() kart.chassis:SetNetworkOwner(player) end)
	end
	if kart.seat and kart.seat:IsA("VehicleSeat") then
		local seated = pcall(function() kart.seat:Sit(humanoid) end)
		if seated and kart.seat.Occupant == humanoid then
			print(("[SmashKarts] %s is in the driver seat"):format(player.Name))
		else
			-- Parenting can lag a frame behind, so retry once. If the player
			-- still is not in the seat, respawn them: a kart with no occupant
			-- cannot be driven and would sit there until the bots kill it.
			task.delay(0.3, function()
				if not kart.alive or not kart.model or not kart.model.Parent then
					return
				end
				if kart.seat and kart.seat.Parent and humanoid.Parent and humanoid.Health > 0 then
					pcall(function() kart.seat:Sit(humanoid) end)
				end
				if kart.seat and kart.seat.Occupant == humanoid then
					print(("[SmashKarts] %s is in the driver seat"):format(player.Name))
					return
				end
				warn("[SmashKarts] could not seat " .. player.Name .. "; respawning")
				unregisterKart(kart)
				if player.Character == character then
					pcall(function() player:LoadCharacter() end)
				end
			end)
		end
	end

	-- The character rides inside the kart and must never collide with the world.
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("BasePart") then descendant.CanCollide = false end
	end
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	model:SetAttribute("DisplayName", player.DisplayName)

	-- Abort if the character or a newer spawn attempt won the race.
	if
		spawnGeneration[player] ~= generation
		or player.Character ~= character
		or humanoid.Health <= 0
		or not model.Parent
	then
		unregisterKart(kart)
		return
	end

	local kartValue = player:FindFirstChild("Kart")
	if kartValue and kartValue:IsA("ObjectValue") then kartValue.Value = model end
	player:SetAttribute("RespawnAt", nil)
	player:SetAttribute("InLobby", false)

	kartRegistry[model] = kart
	playerKart[player] = kart
	local shieldUntil = Workspace:GetServerTimeNow() + (tonumber(COMBAT.SpawnProtection) or 3)
	kart.spawnProtectedUntil = shieldUntil
	model:SetAttribute("ShieldUntil", shieldUntil)
	print(("[SmashKarts] %s spawned in a kart (speed x%.2f, %d HP)"):format(
		player.Name,
		kart.speedMultiplier or 1,
		kart.maxHealth or COMBAT.MaxHealth
	))
end

-- Death destination: a floating neon lobby where the player walks around and
-- presses ENTER THE ARENA (client button -> EnterArena RemoteEvent).
local function enterLobby(player, character, humanoid)
	if not player.Parent or not character then return end

	local lobby = Workspace:FindFirstChild("Lobby")
	local pad = lobby and lobby:FindFirstChild("LobbyPad")
	local target = CFrame.new(0, ((GameConfig.Lobby and GameConfig.Lobby.Height) or 110) + 5, 0)
	if pad and pad:IsA("BasePart") then
		-- Spread lobby players around the pad instead of stacking them.
		local slot = (playerIndex[player] or 1) - 1
		local angle = (slot % 8) / 8 * math.pi * 2
		local position = pad.Position + Vector3.new(math.cos(angle) * 8, 5, math.sin(angle) * 8)
		target = CFrame.lookAt(position, Vector3.new(pad.Position.X, position.Y, pad.Position.Z))
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.CFrame = target
	end
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("BasePart") then descendant.CanCollide = true end
	end
	humanoid.WalkSpeed = 18
	humanoid.JumpPower = 50
	humanoid.JumpHeight = 7
	player:SetAttribute("InLobby", true)
	player:SetAttribute("RespawnAt", nil)
	local kartValue = player:FindFirstChild("Kart")
	if kartValue and kartValue:IsA("ObjectValue") then kartValue.Value = nil end
	print(("[SmashKarts] %s is waiting in the lobby"):format(player.Name))
end

local function onCharacterAdded(player, character)
	if not player.Parent or not character then return end

	print(("[SmashKarts] character added for %s"):format(player.Name))

	-- Wait until the character is actually in the DataModel; CharacterAdded can
	-- fire a moment before parenting, and VehicleSeat:Sit rejects an unparented
	-- humanoid.
	if not character.Parent then
		local deadline = os.clock() + 5
		while not character.Parent and os.clock() < deadline do
			task.wait(0.05)
		end
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then humanoid = character:WaitForChild("Humanoid", 8) end
	if not humanoid then return end

	-- Spawn only after the physical root exists.
	if not character:FindFirstChild("HumanoidRootPart") then
		if not character:WaitForChild("HumanoidRootPart", 8) then return end
	end

	if player.Character ~= character or humanoid.Health <= 0 then return end

	-- Safety net for deaths that do not come through kill().
	humanoid.Died:Connect(function()
		local kart = playerKart[player]
		if kart and kart.character == character then unregisterKart(kart) end
	end)

	if playerInArena[player] == false then
		enterLobby(player, character, humanoid)
		return
	end

	createPlayerKart(player, character, humanoid)
end

local function onPlayerAdded(player)
	if handledPlayers[player] then return end
	handledPlayers[player] = true

	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"

	local kills = Instance.new("IntValue")
	kills.Name = "Kills"
	kills.Value = 0
	kills.Parent = leaderstats

	local deaths = Instance.new("IntValue")
	deaths.Name = "Deaths"
	deaths.Value = 0
	deaths.Parent = leaderstats

	leaderstats.Parent = player

	local kartValue = Instance.new("ObjectValue")
	kartValue.Name = "Kart"
	kartValue.Parent = player

	stats[player] = { kills = kills, deaths = deaths }
	nextPlayerIndex += 1
	playerIndex[player] = nextPlayerIndex
	playerInArena[player] = true
	player:SetAttribute("InLobby", false)

	-- Fill pass ownership early so the shop UI shows the right state.
	task.spawn(function()
		pcall(refreshPasses, player)
	end)

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)

	-- If the character is removed for any reason, drop its kart too.
	player.CharacterRemoving:Connect(function(character)
		local kart = playerKart[player]
		if kart and kart.character == character then unregisterKart(kart) end
	end)

	if gameEventRemote then
		gameEventRemote:FireAllClients({
			kind = "system",
			text = player.DisplayName .. " joined the arena",
		})
	end

	-- Late join / script race: handle an already loaded character now.
	if player.Character then onCharacterAdded(player, player.Character) end

	-- Some places have no spawn point and the engine never auto-loads a
	-- character. Retry once, then let CharacterAdded do the rest.
	task.delay(2, function()
		if player.Parent and not player.Character then
			pcall(function() player:LoadCharacter() end)
		end
	end)
end

local function onPlayerRemoving(player)
	handledPlayers[player] = nil
	local kart = playerKart[player]
	if kart then unregisterKart(kart) end
	playerKart[player] = nil
	playerInArena[player] = nil
	playerIndex[player] = nil
	spawnGeneration[player] = nil
	stats[player] = nil
end

-- Runtime wiring

shootRemote.OnServerEvent:Connect(function(player, direction)
	if typeof(direction) ~= "Vector3" then return end
	local kart = playerKart[player]
	if not kart or not kart.alive then return end
	fireKart(kart, direction)
end)

-- The client asks for a re-check after the Robux purchase prompt closes.
refreshPassesRemote.OnServerEvent:Connect(function(player)
	pcall(refreshPasses, player)
	local kart = playerKart[player]
	if kart and kart.alive then
		applyPassesToKart(player, kart, false)
	end
end)

-- Lobby button: build a kart for the current character and drop them back in.
enterArenaRemote.OnServerEvent:Connect(function(player)
	if playerInArena[player] ~= false then return end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then return end
	createPlayerKart(player, character, humanoid)
end)

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	local step = math.min(dt, 0.1) -- clamp huge frames after a hitch

	updateProjectiles(step, now)

	for _, slot in ipairs(botSlots) do
		local kart = slot.kart
		if kart and kart.alive and kart.model and kart.model.Parent and slot.ai then
			local health = kart.health
			if health and health.Value <= 0 then
				kill(kart, nil)
			else
				-- One bad bot must never break the loop for the others.
				local ok, input = pcall(function()
					return slot.ai:update(step, now)
				end)
				if ok and type(input) == "table" then
					pcall(KartFactory.update, kart, input, step)
				end
			end
		elseif not slot.pending and not slot.removed then
			-- Kart vanished without going through kill(): clean up and refill.
			local ai = slot.ai
			slot.kart = nil
			slot.ai = nil
			if ai then pcall(function() ai:destroy() end) end
			if kart then unregisterKart(kart) end
			scheduleBotRespawn(slot)
		end
	end
end)

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

-- Catch players that joined while the script was still yielding on requires.
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

-- Bots come online one second after the server starts.
task.delay(1, function()
	for _ = 1, MATCH.BotCount do
		spawnBot(nil)
	end
end)

print(("[SmashKarts] server ready: %d spawn points, arena %.0f studs, %d bots"):format(
	#spawnPoints,
	ARENA_HALF * 2,
	MATCH.BotCount
))
