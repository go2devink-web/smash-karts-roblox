--!nonstrict
-- ArenaBuilder: builds the SmashKarts arena entirely from code (no assets).
-- Public: ArenaBuilder.build() -> (arena: Folder, spawnPoints: {CFrame})
--
-- Layout: sunset neon arena with a dark tiled floor, glowing lanes, a central
-- reactor, mixed cover lanes, corner towers, wall pylons and a branded sign.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local ArenaConfig = GameConfig.Arena
local Palette = GameConfig.Palette

local ArenaBuilder = {}

local TAU = math.pi * 2
local NEON = Enum.Material.Neon
local SMOOTH = Enum.SurfaceType.Smooth

local function createPart(name, size, cframe, color, material, parent, canCollide)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = canCollide == true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	p.CastShadow = material ~= NEON
	p.Parent = parent
	return p
end

local function addPostProcessing()
	Lighting.ClockTime = 17.2
	Lighting.Brightness = 3.0
	Lighting.ExposureCompensation = 0.15
	Lighting.Ambient = Color3.fromRGB(122, 102, 128)
	Lighting.OutdoorAmbient = Color3.fromRGB(168, 140, 156)
	Lighting.EnvironmentDiffuseScale = 0.55
	Lighting.EnvironmentSpecularScale = 0.5
	Lighting.GlobalShadows = true
	Lighting.FogStart = 300
	Lighting.FogEnd = 1200
	Lighting.FogColor = Color3.fromRGB(206, 132, 132)

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Parent = Lighting
	end
	atmosphere.Density = 0.22
	atmosphere.Offset = 0.1
	atmosphere.Color = Color3.fromRGB(255, 198, 164)
	atmosphere.Decay = Color3.fromRGB(118, 100, 148)
	atmosphere.Glare = 0.2
	atmosphere.Haze = 1.1

	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if not bloom then
		bloom = Instance.new("BloomEffect")
		bloom.Parent = Lighting
	end
	bloom.Intensity = 0.9
	bloom.Size = 28
	bloom.Threshold = 1.05

	local color = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if not color then
		color = Instance.new("ColorCorrectionEffect")
		color.Parent = Lighting
	end
	color.Brightness = 0.02
	color.Contrast = 0.14
	color.Saturation = 0.22
	color.TintColor = Color3.fromRGB(255, 242, 232)
end

local function buildFloor(arena)
	local size = ArenaConfig.FloorSize
	local floor = createPart(
		"Floor",
		Vector3.new(size, 2, size),
		CFrame.new(0, -1, 0),
		Palette.Floor,
		Enum.Material.Slate,
		arena,
		true
	)
	floor.CanCollide = true

	-- Four large tiles with a 2-stud glowing gap between them.
	local tile = 176
	local offset = 89
	local tileColors = {
		Color3.fromRGB(62, 64, 86),
		Color3.fromRGB(72, 64, 94),
		Color3.fromRGB(62, 76, 98),
		Color3.fromRGB(78, 62, 90),
	}
	local index = 1
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			createPart(
				"FloorTile" .. index,
				Vector3.new(tile, 0.08, tile),
				CFrame.new(sx * offset, 0.04, sz * offset),
				tileColors[index],
				Enum.Material.Slate,
				arena
			)
			index += 1
		end
	end

	-- Cross seams + arena rim.
	for _, alongX in ipairs({ true, false }) do
		for _, sign in ipairs({ -1, 1 }) do
			local seamSize = alongX and Vector3.new(size, 0.06, 1.2) or Vector3.new(1.2, 0.06, size)
			local pos = alongX and Vector3.new(0, 0.09, sign * 1.5) or Vector3.new(sign * 1.5, 0.09, 0)
			createPart("FloorSeam", seamSize, CFrame.new(pos), Palette.Neon, NEON, arena)
		end
	end

	-- Ring lanes and spokes leading toward the centre.
	local ringRadius = 44
	local segments = 22
	local segmentLength = (TAU * ringRadius) / segments + 0.9
	for i = 0, segments - 1 do
		local angle = (i / segments) * TAU
		local pos = Vector3.new(math.cos(angle) * ringRadius, 0.1, math.sin(angle) * ringRadius)
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		createPart(
			"RingSegment" .. i,
			Vector3.new(1.4, 0.08, segmentLength),
			CFrame.lookAt(pos, pos + tangent),
			(i % 6 == 0) and Palette.NeonPink or Palette.Neon,
			NEON,
			arena
		)
	end

	for i = 0, 7 do
		local angle = (i / 8) * TAU
		local from = Vector3.new(math.cos(angle) * 52, 0.1, math.sin(angle) * 52)
		local to = Vector3.new(math.cos(angle) * 110, 0.1, math.sin(angle) * 110)
		local mid = (from + to) * 0.5
		local length = (to - from).Magnitude
		createPart(
			"Lane" .. i,
			Vector3.new(1.2, 0.08, length),
			CFrame.lookAt(mid, to),
			Palette.Neon,
			NEON,
			arena
		)
	end

	-- Central reactor pad.
	local disc = createPart(
		"CenterPad",
		Vector3.new(0.2, 64, 64),
		CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(24, 34, 48),
		Enum.Material.Slate,
		arena
	)
	disc.CanCollide = false
	createPart(
		"CenterDiscRing",
		Vector3.new(0.22, 52, 52),
		CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Palette.NeonPink,
		NEON,
		arena
	)
end

local function buildWalls(arena)
	local size = ArenaConfig.FloorSize
	local half = size * 0.5
	local height = ArenaConfig.WallHeight
	local thickness = ArenaConfig.WallThickness
	local length = size + 8

	local walls = {
		{ pos = Vector3.new(0, height * 0.5, -half), rotY = 0, name = "North" },
		{ pos = Vector3.new(0, height * 0.5, half), rotY = 0, name = "South" },
		{ pos = Vector3.new(half, height * 0.5, 0), rotY = math.rad(90), name = "East" },
		{ pos = Vector3.new(-half, height * 0.5, 0), rotY = math.rad(90), name = "West" },
	}

	for _, def in ipairs(walls) do
		local baseCFrame = CFrame.new(def.pos) * CFrame.Angles(0, def.rotY, 0)
		createPart(
			"Wall" .. def.name,
			Vector3.new(length, height, thickness),
			baseCFrame,
			Palette.Wall,
			Enum.Material.Concrete,
			arena,
			true
		)
		createPart(
			"WallTrim" .. def.name,
			Vector3.new(length, 1.1, thickness + 0.5),
			baseCFrame * CFrame.new(0, height * 0.5 + 0.5, 0),
			Palette.WallAccent,
			NEON,
			arena
		)
		createPart(
			"WallBase" .. def.name,
			Vector3.new(length, 1.4, thickness + 0.8),
			baseCFrame * CFrame.new(0, -height * 0.5 + 0.7, 0),
			Palette.NeonPink,
			NEON,
			arena
		)

		-- Vertical pylons give the long walls some rhythm.
		for i = -2, 2 do
			local along = i * 68
			if math.abs(along) <= size * 0.5 then
				local pylonCF = baseCFrame * CFrame.new(along, 0, -thickness * 0.5 - 0.8)
				createPart(
					"Pylon",
					Vector3.new(1.6, height + 4, 1.6),
					pylonCF * CFrame.new(0, 1, 0),
					Palette.Neon,
					NEON,
					arena
				)
			end
		end
	end

	-- Branded sign facing into the arena from the north wall.
	local sign = createPart(
		"ArenaSign",
		Vector3.new(84, 20, 0.5),
		CFrame.new(0, 25, -half + 2.2) * CFrame.Angles(0, math.pi, 0),
		Color3.fromRGB(10, 12, 20),
		Enum.Material.SmoothPlastic,
		arena
	)
	sign.Transparency = 1
	local surface = Instance.new("SurfaceGui")
	surface.Name = "SignGui"
	surface.Face = Enum.NormalId.Front
	surface.CanvasSize = Vector2.new(840, 200)
	surface.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.Text = "SMASH KARTS"
	label.TextColor3 = Palette.Neon
	label.TextScaled = true
	label.TextStrokeColor3 = Color3.fromRGB(255, 62, 168)
	label.TextStrokeTransparency = 0.15
	label.Parent = surface
end

local function buildTowers(arena)
	local corner = ArenaConfig.FloorSize * 0.5 + 17
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local x, z = corner * sx, corner * sz
			local label = (sx < 0 and "W" or "E") .. (sz < 0 and "N" or "S")
			createPart(
				"Tower" .. label,
				Vector3.new(26, 38, 26),
				CFrame.new(x, 19, z),
				Color3.fromRGB(34, 38, 54),
				Enum.Material.Concrete,
				arena,
				true
			)
			for band = 1, 3 do
				createPart(
					"TowerBand" .. label .. band,
					Vector3.new(27, 1.4, 27),
					CFrame.new(x, 8 + band * 9, z),
					(band % 2 == 0) and Palette.NeonPink or Palette.Neon,
					NEON,
					arena
				)
			end
			createPart(
				"TowerBeacon" .. label,
				Vector3.new(4, 8, 4),
				CFrame.new(x, 42, z),
				Palette.NeonPink,
				NEON,
				arena
			)
		end
	end
end

local COVER_DEFS = {
	{ name = "ContainerA", size = Vector3.new(24, 8, 10), pos = Vector3.new(-76, 4, -42), yaw = 18, color = Palette.Cover },
	{ name = "ContainerB", size = Vector3.new(24, 8, 10), pos = Vector3.new(76, 4, 42), yaw = -14, color = Palette.CoverAlt },
	{ name = "BarrierN", size = Vector3.new(42, 6, 3.5), pos = Vector3.new(0, 3, -80), yaw = 0, color = Palette.Cover },
	{ name = "BarrierS", size = Vector3.new(42, 6, 3.5), pos = Vector3.new(0, 3, 80), yaw = 0, color = Palette.CoverAlt },
	{ name = "BlockA", size = Vector3.new(14, 10, 14), pos = Vector3.new(-50, 5, -30), yaw = 32, color = Palette.CoverAlt },
	{ name = "BlockB", size = Vector3.new(16, 9, 12), pos = Vector3.new(48, 4.5, 58), yaw = -22, color = Palette.Cover },
	{ name = "WallW", size = Vector3.new(4, 8, 30), pos = Vector3.new(-86, 4, 8), yaw = 0, color = Palette.Cover },
	{ name = "WallE", size = Vector3.new(4, 8, 30), pos = Vector3.new(86, 4, -8), yaw = 0, color = Palette.CoverAlt },
}

local function buildCover(arena)
	for i, def in ipairs(COVER_DEFS) do
		local cf = CFrame.new(def.pos) * CFrame.Angles(0, math.rad(def.yaw), 0)
		createPart(def.name, def.size, cf, def.color, Enum.Material.Slate, arena, true)
		createPart(
			"Cap" .. i,
			Vector3.new(def.size.X * 0.82, 0.7, def.size.Z * 0.82),
			CFrame.new(def.pos.X, def.pos.Y + def.size.Y * 0.5 + 0.35, def.pos.Z)
				* CFrame.Angles(0, math.rad(def.yaw), 0),
			(i % 2 == 0) and Palette.NeonPink or Palette.Neon,
			NEON,
			arena
		)
	end

	-- Two round reactors flanking the centre line.
	for _, def in ipairs({
		{ name = "ReactorW", x = -62, z = 62, h = 12, d = 15 },
		{ name = "ReactorE", x = 62, z = -62, h = 10, d = 13 },
	}) do
		createPart(
			def.name,
			Vector3.new(def.h, def.d, def.d),
			CFrame.new(def.x, def.h * 0.5, def.z) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(40, 44, 62),
			Enum.Material.Metal,
			arena,
			true
		)
		createPart(
			def.name .. "Ring",
			Vector3.new(2.2, def.d * 0.92, def.d * 0.92),
			CFrame.new(def.x, def.h * 0.72, def.z) * CFrame.Angles(0, 0, math.rad(90)),
			Palette.Neon,
			NEON,
			arena
		)
	end

	-- Central reactor tower: the map landmark.
	createPart(
		"CenterReactor",
		Vector3.new(22, 7.5, 7.5),
		CFrame.new(0, 11, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(30, 36, 52),
		Enum.Material.Metal,
		arena,
		true
	)
	for ring = 1, 3 do
		createPart(
			"CenterRing" .. ring,
			Vector3.new(2.4, 10 + ring * 2.4, 10 + ring * 2.4),
			CFrame.new(0, 5 + ring * 6, 0) * CFrame.Angles(0, 0, math.rad(90)),
			(ring % 2 == 0) and Palette.NeonPink or Palette.Neon,
			NEON,
			arena
		)
	end
	createPart(
		"CenterBeacon",
		Vector3.new(4, 4, 4),
		CFrame.new(0, 25, 0),
		Color3.fromRGB(255, 240, 210),
		NEON,
		arena
	)
end

local function buildSpawnPads(arena, spawnPoints)	for i, cf in ipairs(spawnPoints) do
		local p = cf.Position
		local color = (i % 2 == 0) and Palette.NeonPink or Palette.Neon
		createPart(
			"SpawnPad" .. i,
			Vector3.new(14, 0.08, 16),
			CFrame.lookAt(Vector3.new(p.X, 0.14, p.Z), Vector3.new(0, 0.14, 0)),
			color,
			NEON,
			arena
		)
		for _, side in ipairs({ -1, 1 }) do
			createPart(
				"SpawnPost" .. i .. side,
				Vector3.new(1.2, 6, 1.2),
				CFrame.new(p.X + side * 7, 3, p.Z),
				color,
				NEON,
				arena
			)
		end
	end
end

local function buildLobby()
	local height = (GameConfig.Lobby and GameConfig.Lobby.Height) or 110
	local size = (GameConfig.Lobby and GameConfig.Lobby.Size) or 84

	local existing = workspace:FindFirstChild("Lobby")
	if existing then
		existing:Destroy()
	end

	local lobby = Instance.new("Folder")
	lobby.Name = "Lobby"
	lobby.Parent = workspace

	createPart(
		"LobbyFloor",
		Vector3.new(size, 2, size),
		CFrame.new(0, height - 1, 0),
		Color3.fromRGB(38, 42, 60),
		Enum.Material.Slate,
		lobby,
		true
	)
	createPart(
		"LobbyPad",
		Vector3.new(22, 0.2, 22),
		CFrame.new(0, height + 0.1, 0),
		Palette.Neon,
		NEON,
		lobby
	)

	local railHeight = 6
	local railThickness = 1.4
	for _, def in ipairs({
		{ name = "N", size = Vector3.new(size, railHeight, railThickness), pos = Vector3.new(0, height + railHeight * 0.5, -size * 0.5) },
		{ name = "S", size = Vector3.new(size, railHeight, railThickness), pos = Vector3.new(0, height + railHeight * 0.5, size * 0.5) },
		{ name = "E", size = Vector3.new(railThickness, railHeight, size), pos = Vector3.new(size * 0.5, height + railHeight * 0.5, 0) },
		{ name = "W", size = Vector3.new(railThickness, railHeight, size), pos = Vector3.new(-size * 0.5, height + railHeight * 0.5, 0) },
	}) do
		local rail = createPart(
			"LobbyRail" .. def.name,
			def.size,
			CFrame.new(def.pos),
			Palette.Neon,
			Enum.Material.Glass,
			lobby,
			true
		)
		rail.Transparency = 0.55
		createPart(
			"LobbyRailTrim" .. def.name,
			Vector3.new(def.size.X, 0.6, def.size.Z),
			CFrame.new(def.pos.X, height + railHeight, def.pos.Z),
			Palette.NeonPink,
			NEON,
			lobby
		)
	end

	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local x, z = sx * (size * 0.5 - 4), sz * (size * 0.5 - 4)
			createPart(
				"LobbyPillar",
				Vector3.new(2.2, 24, 2.2),
				CFrame.new(x, height + 12, z),
				Color3.fromRGB(30, 34, 50),
				Enum.Material.Metal,
				lobby,
				true
			)
			createPart(
				"LobbyPillarNeon",
				Vector3.new(2.6, 2, 2.6),
				CFrame.new(x, height + 19, z),
				Palette.Neon,
				NEON,
				lobby
			)
		end
	end

	-- "LOBBY" sign over the north rail.
	local sign = createPart(
		"LobbySign",
		Vector3.new(size * 0.8, 12, 0.5),
		CFrame.new(0, height + 12, -size * 0.5 + 1.2) * CFrame.Angles(0, math.pi, 0),
		Color3.fromRGB(10, 12, 20),
		Enum.Material.SmoothPlastic,
		lobby
	)
	sign.Transparency = 1
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Front
	surface.CanvasSize = Vector2.new(700, 120)
	surface.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.Text = "LOBBY"
	label.TextColor3 = Palette.NeonPink
	label.TextScaled = true
	label.TextStrokeColor3 = Palette.Neon
	label.TextStrokeTransparency = 0.2
	label.Parent = surface

	local padLight = Instance.new("PointLight")
	padLight.Brightness = 2
	padLight.Range = 70
	padLight.Color = Palette.Neon
	padLight.Parent = lobby:FindFirstChild("LobbyPad")

	return lobby
end

function ArenaBuilder.build()
	local existing = workspace:FindFirstChild("Arena")
	if existing then
		existing:Destroy()
	end

	local arena = Instance.new("Folder")
	arena.Name = "Arena"
	arena.Parent = workspace

	addPostProcessing()
	buildFloor(arena)
	buildWalls(arena)
	buildTowers(arena)
	buildCover(arena)

	local spawnPoints = {}
	local count = ArenaConfig.SpawnCount
	if count > 0 then
		local radius = ArenaConfig.SpawnRadius
		local startAngle = -math.pi * 0.5
		local step = TAU / count
		for i = 0, count - 1 do
			local angle = startAngle + step * i
			local position = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
			spawnPoints[#spawnPoints + 1] = CFrame.lookAt(position, Vector3.new(0, 0, 0))
		end
	end
	buildSpawnPads(arena, spawnPoints)
	buildLobby()

	local startSpawn = Instance.new("SpawnLocation")
	startSpawn.Name = "StartSpawn"
	startSpawn.Size = Vector3.new(10, 1, 10)
	startSpawn.CFrame = CFrame.new(0, 60, 0)
	startSpawn.Anchored = true
	startSpawn.CanCollide = false
	startSpawn.Transparency = 1
	startSpawn.Neutral = true
	startSpawn.Duration = 0
	startSpawn.Enabled = true
	startSpawn.Parent = arena

	return arena, spawnPoints
end

return ArenaBuilder
