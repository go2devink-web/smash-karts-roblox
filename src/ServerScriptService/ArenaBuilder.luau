--!nonstrict
-- ArenaBuilder: builds the SmashKarts arena entirely from code (no assets).
-- Public: ArenaBuilder.build() -> (arena: Folder, spawnPoints: {CFrame})

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local ArenaConfig = GameConfig.Arena
local Palette = GameConfig.Palette

local ArenaBuilder = {}

local TAU = math.pi * 2

-- Local palette aliases (kept short for readability below).
local FLOOR_COLOR = Palette.Floor
local FLOOR_ACCENT = Palette.FloorAccent
local WALL_COLOR = Palette.Wall
local WALL_ACCENT = Palette.WallAccent
local COVER_COLOR = Palette.Cover
local COVER_ALT = Palette.CoverAlt
local NEON = Palette.Neon
local NEON_PINK = Palette.NeonPink

local NEON_MATERIAL = Enum.Material.Neon
local SMOOTH = Enum.SurfaceType.Smooth

-- Creates an anchored part with the shared defaults used everywhere in the arena.
-- Neon parts do not cast shadows (cheaper, and they read as emissive trim).
local function createPart(name, size, cframe, color, material, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	p.CastShadow = material ~= NEON_MATERIAL
	p.Parent = parent
	return p
end

-- 8 cover pieces. Polar placement keeps every piece:
--   * at least ~38 studs from the arena center (nothing within 30 studs), and
--   * no farther than ~83 studs from center, so they never touch the 118-stud
--     spawn ring. Angles are fixed so the build is fully deterministic.
local COVER_DEFS = {
	{ kind = "box", angle = 15, radius = 58, w = 18, d = 14, h = 10, color = COVER_COLOR },
	{ kind = "cylinder", angle = 60, radius = 76, diameter = 14, h = 9, color = COVER_ALT },
	{ kind = "box", angle = 105, radius = 50, w = 16, d = 16, h = 8, color = COVER_ALT },
	{ kind = "cylinder", angle = 150, radius = 72, diameter = 16, h = 11, color = COVER_COLOR },
	{ kind = "box", angle = 195, radius = 62, w = 20, d = 12, h = 7, color = COVER_ALT },
	{ kind = "box", angle = 240, radius = 48, w = 14, d = 14, h = 9, color = COVER_COLOR },
	{ kind = "cylinder", angle = 285, radius = 74, diameter = 12, h = 10, color = COVER_ALT },
	{ kind = "box", angle = 330, radius = 66, w = 16, d = 18, h = 11, color = COVER_COLOR },
}

local function buildFloor(arena)
	local floorSize = ArenaConfig.FloorSize

	-- Floor: top surface sits exactly at y = 0 (center y = -1), 2 studs thick.
	local floor = createPart(
		"Floor",
		Vector3.new(floorSize, 2, floorSize),
		CFrame.new(0, -1, 0),
		FLOOR_COLOR,
		Enum.Material.Slate,
		arena
	)
	floor.CanCollide = true

	-- Raised decorative inner plate (visual only, no collision).
	local plateSize = floorSize - 60
	local plateTop = 0.16
	local plate = createPart(
		"FloorPlate",
		Vector3.new(plateSize, 0.16, plateSize),
		CFrame.new(0, plateTop * 0.5, 0),
		FLOOR_ACCENT,
		Enum.Material.Slate,
		arena
	)
	plate.CanCollide = false

	-- Neon border strips hugging the plate edge.
	local plateHalf = plateSize * 0.5
	for i = 1, 4 do
		local alongX = i <= 2
		local sign = (i % 2 == 1) and -1 or 1
		local size, position
		if alongX then
			size = Vector3.new(plateSize, 0.14, 1.4)
			position = Vector3.new(0, 0.2, plateHalf * sign)
		else
			size = Vector3.new(1.4, 0.14, plateSize)
			position = Vector3.new(plateHalf * sign, 0.2, 0)
		end
		createPart("PlateBorder" .. i, size, CFrame.new(position), NEON, NEON_MATERIAL, arena)
	end

	return plateTop
end

local function buildWalls(arena)
	local floorSize = ArenaConfig.FloorSize
	local half = floorSize * 0.5
	local height = ArenaConfig.WallHeight
	local thickness = ArenaConfig.WallThickness
	local length = floorSize + 8

	local wallDefs = {
		{ position = Vector3.new(0, height * 0.5, -half), rotY = 0 }, -- north
		{ position = Vector3.new(0, height * 0.5, half), rotY = 0 }, -- south
		{ position = Vector3.new(half, height * 0.5, 0), rotY = math.rad(90) }, -- east
		{ position = Vector3.new(-half, height * 0.5, 0), rotY = math.rad(90) }, -- west
	}

	for i, def in ipairs(wallDefs) do
		local baseCFrame = CFrame.new(def.position) * CFrame.Angles(0, def.rotY, 0)

		local wall = createPart(
			"Wall" .. i,
			Vector3.new(length, height, thickness),
			baseCFrame,
			WALL_COLOR,
			Enum.Material.Concrete,
			arena
		)
		wall.CanCollide = true

		-- Glowing stripe along the top edge of each wall.
		createPart(
			"WallStripe" .. i,
			Vector3.new(length, 1.2, thickness + 0.4),
			baseCFrame * CFrame.new(0, height * 0.5 + 0.6, 0),
			WALL_ACCENT,
			NEON_MATERIAL,
			arena
		)
	end
end

local function buildCover(arena)
	for i, def in ipairs(COVER_DEFS) do
		local angle = math.rad(def.angle)
		local x = math.cos(angle) * def.radius
		local z = math.sin(angle) * def.radius

		if def.kind == "cylinder" then
			-- Cylinder parts use their X axis as the height; rotate +90 deg on Z
			-- so the cylinder stands upright, then place the base on the floor.
			local cf = CFrame.new(x, def.h * 0.5, z) * CFrame.Angles(0, 0, math.rad(90))
			local log = createPart(
				"Cover" .. i,
				Vector3.new(def.h, def.diameter, def.diameter),
				cf,
				def.color,
				Enum.Material.Slate,
				arena
			)
			log.CanCollide = true

			createPart(
				"CoverCap" .. i,
				Vector3.new(0.7, def.diameter * 0.88, def.diameter * 0.88),
				CFrame.new(x, def.h + 0.35, z) * CFrame.Angles(0, 0, math.rad(90)),
				NEON,
				NEON_MATERIAL,
				arena
			)
		else
			local yaw = math.rad(def.angle)
			local cf = CFrame.new(x, def.h * 0.5, z) * CFrame.Angles(0, yaw, 0)
			local box = createPart(
				"Cover" .. i,
				Vector3.new(def.w, def.h, def.d),
				cf,
				def.color,
				Enum.Material.Slate,
				arena
			)
			box.CanCollide = true

			createPart(
				"CoverCap" .. i,
				Vector3.new(def.w * 0.7, 0.7, def.d * 0.7),
				CFrame.new(x, def.h + 0.35, z) * CFrame.Angles(0, yaw, 0),
				def.color == COVER_COLOR and NEON or NEON_PINK,
				NEON_MATERIAL,
				arena
			)
		end
	end
end

local function buildCornerTowers(arena)
	local corner = ArenaConfig.FloorSize * 0.5 + 14
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			local x = corner * sx
			local z = corner * sz
			local label = (sx < 0 and "W" or "E") .. (sz < 0 and "N" or "S")

			local tower = createPart(
				"Tower" .. label,
				Vector3.new(26, 26, 26),
				CFrame.new(x, 11, z),
				WALL_COLOR,
				Enum.Material.Concrete,
				arena
			)
			tower.CanCollide = true

			createPart(
				"TowerCap" .. label,
				Vector3.new(27, 1.6, 27),
				CFrame.new(x, 24.8, z),
				WALL_ACCENT,
				NEON_MATERIAL,
				arena
			)
		end
	end
end

local function buildCenterMark(arena, plateTop)
	local y = plateTop + 0.06
	local radius = 44
	local segments = 20
	local segmentLength = (TAU * radius) / segments + 0.9

	-- Ring of short neon segments, tangent to the circle.
	for i = 0, segments - 1 do
		local angle = (i / segments) * TAU
		local pos = Vector3.new(math.cos(angle) * radius, y, math.sin(angle) * radius)
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		local cf = CFrame.lookAt(pos, pos + tangent)
		local color = (i % 5 == 0) and NEON_PINK or NEON
		createPart("CenterRing" .. i, Vector3.new(1.4, 0.12, segmentLength), cf, color, NEON_MATERIAL, arena)
	end

	-- Small center disc.
	createPart(
		"CenterDisc",
		Vector3.new(0.2, 24, 24),
		CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90)),
		NEON,
		NEON_MATERIAL,
		arena
	)

	-- Two crossing spokes.
	for i = 0, 1 do
		createPart(
			"CenterSpoke" .. i,
			Vector3.new(1.2, 0.12, 62),
			CFrame.new(0, y, 0) * CFrame.Angles(0, i * math.rad(90), 0),
			NEON_PINK,
			NEON_MATERIAL,
			arena
		)
	end
end

local function buildSpawnPads(arena, spawnPoints, plateTop)
	for i, cf in ipairs(spawnPoints) do
		local position = cf.Position
		local color = (i % 2 == 0) and NEON_PINK or NEON
		createPart(
			"SpawnPad" .. i,
			Vector3.new(13, 0.12, 15),
			CFrame.lookAt(Vector3.new(position.X, plateTop + 0.06, position.Z), Vector3.new(0, plateTop + 0.06, 0)),
			color,
			NEON_MATERIAL,
			arena
		)
	end
end

local function applyLighting()
	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(72, 78, 96)
	Lighting.OutdoorAmbient = Color3.fromRGB(96, 104, 126)
	Lighting.EnvironmentDiffuseScale = 0.45
	Lighting.EnvironmentSpecularScale = 0.35
	Lighting.GlobalShadows = true
	Lighting.FogStart = 400
	Lighting.FogEnd = 900
	Lighting.FogColor = Color3.fromRGB(120, 138, 168)
	-- Never assign Lighting.Technology: it is read-only at runtime.
end

function ArenaBuilder.build()
	-- Rebuild cleanly; never error if a previous Arena is missing.
	local existing = workspace:FindFirstChild("Arena")
	if existing then
		existing:Destroy()
	end

	local arena = Instance.new("Folder")
	arena.Name = "Arena"
	arena.Parent = workspace

	applyLighting()

	local plateTop = buildFloor(arena)
	buildWalls(arena)
	buildCover(arena)
	buildCornerTowers(arena)
	buildCenterMark(arena, plateTop)

	-- Deterministic spawn ring: first spawn due north (-90 degrees), then even
	-- angular steps in index order. All at ground level y = 0.
	local spawnPoints = {}
	local spawnCount = ArenaConfig.SpawnCount
	if spawnCount > 0 then
		local spawnRadius = ArenaConfig.SpawnRadius
		local startAngle = -math.pi * 0.5
		local step = TAU / spawnCount
		for i = 0, spawnCount - 1 do
			local angle = startAngle + step * i
			local position = Vector3.new(math.cos(angle) * spawnRadius, 0, math.sin(angle) * spawnRadius)
			spawnPoints[#spawnPoints + 1] = CFrame.lookAt(position, Vector3.new(0, 0, 0))
		end
	end

	buildSpawnPads(arena, spawnPoints, plateTop)

	return arena, spawnPoints
end

return ArenaBuilder
