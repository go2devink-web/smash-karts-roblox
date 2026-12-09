--!nonstrict
--[[
	KartFactory
	Shared (server + client) factory and runtime helpers for arcade karts.
	The module is self-contained apart from GameConfig and uses only Instance.new.

	Server usage (builds the physical kart inside Workspace.Karts):
		local KartFactory = require(game:GetService("ReplicatedStorage").KartFactory)
		local kart = KartFactory.create({
			owner = player,          -- nil for bots
			isBot = false,
			cframe = spawnCFrame,    -- ground-level CFrame, SpawnHeight is added in Y
			index = i,               -- picks a palette color / bot name
		})
		-- Seat a player with kart.seat:Sit(humanoid); the server owns the
		-- network owner (KartFactory never calls SetNetworkOwner).

	Client usage (rebuilds the runtime table from the replicated model):
		local kart = KartFactory.fromModel(kartModel, { owner = player })
		if kart then
			KartFactory.update(kart, KartFactory.getInput(kart), dt)
		end
		-- fromModel returns nil while required children are still replicating,
		-- so callers simply retry on a later frame.

	Both sides may call update(): the server drives bots, while the owning
	client drives the player kart. All per-frame accessors tolerate destroyed
	instances and never error.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local KartFactory = {}

local KART = GameConfig.Kart
local COMBAT = GameConfig.Combat
local PALETTE = GameConfig.Palette

-- Chassis geometry required by the kart contract.
local CHASSIS_SIZE = Vector3.new(6, 1.6, 9)
local CHASSIS_HALF_Y = CHASSIS_SIZE.Y * 0.5

-- Wheels are cosmetic. They are kept close to the requested look (large
-- cylinders at x = +/-3.1, z = +/-2.9) while making sure they protrude no
-- more than ~0.3 studs below the chassis bottom (see WHEEL_Y).
local WHEEL_RADIUS = 1.05
local WHEEL_THICKNESS = 0.9
local WHEEL_X = 3.1
local WHEEL_Y = -0.05
local WHEEL_Z = 2.9

local SEAT_SIZE = Vector3.new(3.2, 0.7, 3.2)
-- Identity rotation relative to the chassis, so the seat (and its occupant)
-- faces the chassis forward direction (-Z).
local SEAT_OFFSET = CFrame.new(0, CHASSIS_HALF_Y + SEAT_SIZE.Y * 0.5, 0.6)

local DARK = Color3.fromRGB(30, 34, 42)
local WHEEL_COLOR = Color3.fromRGB(24, 26, 32)
local FALLBACK_COLOR = Color3.fromRGB(84, 190, 255)
local FALLBACK_LOOK = Vector3.new(0, 0, -1)

local function clampNumber(value, minValue, maxValue)
	if type(value) ~= "number" or value ~= value then
		return 0
	end
	if value < minValue then
		return minValue
	elseif value > maxValue then
		return maxValue
	end
	return value
end

local function newPart(name, size, cframe, color, material, shape)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.CFrame = cframe
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.Material = material or Enum.Material.SmoothPlastic
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function weldTo(chassis, part)
	local weld = Instance.new("WeldConstraint")
	weld.Name = "Weld"
	weld.Part0 = chassis
	weld.Part1 = part
	weld.Parent = chassis
	return weld
end

local function findChildOfClass(parent, name, className)
	local child = parent:FindFirstChild(name)
	if not child or not child:IsA(className) then
		return nil
	end
	return child
end

function KartFactory.create(opts)
	opts = opts or {}

	local spawnCFrame = opts.cframe
	if typeof(spawnCFrame) ~= "CFrame" then
		spawnCFrame = CFrame.new()
	end

	local isBot = opts.isBot == true
	local owner = opts.owner
	if isBot then
		owner = nil
	end

	local index = math.floor(tonumber(opts.index) or 1)
	if index < 1 then
		index = 1
	end

	local color = opts.color
	if typeof(color) ~= "Color3" then
		local colors = PALETTE.KartColors
		if colors and #colors > 0 then
			color = colors[((index - 1) % #colors) + 1]
		else
			color = FALLBACK_COLOR
		end
	end

	local ownerUserId = 0
	if not isBot and owner then
		ownerUserId = owner.UserId
	end

	local displayName = opts.displayName
	if type(displayName) ~= "string" or displayName == "" then
		if isBot then
			local names = GameConfig.Match.BotNames
			if names and #names > 0 then
				displayName = names[((index - 1) % #names) + 1]
			end
			if type(displayName) ~= "string" or displayName == "" then
				displayName = "Bot " .. tostring(index)
			end
		else
			displayName = owner and (owner.DisplayName or owner.Name) or "Player"
		end
	end

	-- Ground-level caller CFrame: keep X/Z, raise by SpawnHeight, level the
	-- orientation to the caller's heading.
	local look = spawnCFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local position = spawnCFrame.Position + Vector3.new(0, KART.SpawnHeight, 0)
	local chassisCFrame = CFrame.new(position) * CFrame.Angles(0, yaw, 0)

	local kartsFolder = workspace:FindFirstChild("Karts")
	if not kartsFolder then
		kartsFolder = Instance.new("Folder")
		kartsFolder.Name = "Karts"
		kartsFolder.Parent = workspace
	end

	local model = Instance.new("Model")
	model.Name = "Kart"
	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Shape = Enum.PartType.Block
	chassis.Size = CHASSIS_SIZE
	chassis.CFrame = chassisCFrame
	chassis.Anchored = false
	chassis.CanCollide = true
	chassis.Massless = false
	chassis.Material = Enum.Material.SmoothPlastic
	chassis.Color = color
	chassis.TopSurface = Enum.SurfaceType.Smooth
	chassis.BottomSurface = Enum.SurfaceType.Smooth
	chassis.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.3, 0.5, 1, 1)
	chassis.Parent = model
	model.PrimaryPart = chassis

	local maxHealth = COMBAT.MaxHealth
	local health = Instance.new("NumberValue")
	health.Name = "Health"
	health.Value = maxHealth
	health.Parent = model

	local attachment = Instance.new("Attachment")
	attachment.Name = "DriveAttachment"
	attachment.CFrame = CFrame.new()
	attachment.Parent = chassis

	local linearVelocity = Instance.new("LinearVelocity")
	linearVelocity.Name = "LinearVelocity"
	linearVelocity.Attachment0 = attachment
	linearVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
	linearVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	-- Per-axis with zero Y force: gravity still pulls the kart onto the floor,
	-- while the horizontal axes are driven at MaxSpeed. (Magnitude mode would
	-- also cancel gravity and leave karts hovering at spawn height.)
	linearVelocity.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	linearVelocity.MaxAxesForce = Vector3.new(KART.MaxForce, 0, KART.MaxForce)
	linearVelocity.MaxForce = KART.MaxForce
	linearVelocity.VectorVelocity = Vector3.zero
	linearVelocity.Parent = chassis

	local alignOrientation = Instance.new("AlignOrientation")
	alignOrientation.Name = "AlignOrientation"
	alignOrientation.Attachment0 = attachment
	alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOrientation.MaxTorque = KART.MaxTorque
	alignOrientation.Responsiveness = KART.TurnResponsiveness
	alignOrientation.RigidityEnabled = false
	alignOrientation.CFrame = chassisCFrame
	alignOrientation.Parent = chassis

	local seat = nil
	if isBot then
		local botSeat = newPart("BotSeat", SEAT_SIZE, chassisCFrame * SEAT_OFFSET, DARK)
		botSeat.Parent = model
		weldTo(chassis, botSeat)
	else
		seat = Instance.new("VehicleSeat")
		seat.Name = "Seat"
		seat.Size = SEAT_SIZE
		seat.CFrame = chassisCFrame * SEAT_OFFSET
		seat.Anchored = false
		seat.CanCollide = false
		seat.Massless = true
		seat.HeadsUpDisplay = false -- hide the default vehicle speedometer
		seat.Material = Enum.Material.SmoothPlastic
		seat.Color = DARK
		seat.TopSurface = Enum.SurfaceType.Smooth
		seat.BottomSurface = Enum.SurfaceType.Smooth
		seat.Parent = model
		weldTo(chassis, seat)
	end

	local wheelSize = Vector3.new(WHEEL_THICKNESS, WHEEL_RADIUS * 2, WHEEL_RADIUS * 2)
	for _, side in ipairs({ -1, 1 }) do
		for _, row in ipairs({ -1, 1 }) do
			local wheelName = "Wheel" .. (row > 0 and "R" or "F") .. (side < 0 and "L" or "R")
			local wheel = newPart(
				wheelName,
				wheelSize,
				chassisCFrame * CFrame.new(side * WHEEL_X, WHEEL_Y, row * WHEEL_Z),
				WHEEL_COLOR,
				Enum.Material.Rubber,
				Enum.PartType.Cylinder
			)
			wheel.Parent = model
			weldTo(chassis, wheel)
		end
	end

	for _, side in ipairs({ -1, 1 }) do
		local strut = newPart(
			"SpoilerStrut",
			Vector3.new(0.28, 0.7, 0.28),
			chassisCFrame * CFrame.new(side * 1.9, 1.15, 3.9),
			DARK
		)
		strut.Parent = model
		weldTo(chassis, strut)
	end

	local spoiler = newPart(
		"Spoiler",
		Vector3.new(5.2, 0.24, 1.15),
		chassisCFrame * CFrame.new(0, 1.55, 3.9),
		color
	)
	spoiler.Parent = model
	weldTo(chassis, spoiler)

	for _, side in ipairs({ -1, 1 }) do
		local headlight = newPart(
			"Headlight",
			Vector3.new(1.25, 0.45, 0.35),
			chassisCFrame * CFrame.new(side * 1.75, 0.28, -4.42),
			PALETTE.Neon,
			Enum.Material.Neon
		)
		headlight.Parent = model
		weldTo(chassis, headlight)
	end

	model:SetAttribute("IsKart", true)
	model:SetAttribute("Bot", isBot)
	model:SetAttribute("OwnerUserId", ownerUserId)
	model:SetAttribute("DisplayName", displayName)
	model:SetAttribute("SpeedMultiplier", 1)
	model:SetAttribute("MaxHealth", maxHealth)

	-- Floating name tag: essential once more than one player is in the arena.
	local nameTag = Instance.new("BillboardGui")
	nameTag.Name = "NameTag"
	nameTag.Adornee = chassis
	nameTag.Size = UDim2.fromOffset(190, 38)
	nameTag.StudsOffset = Vector3.new(0, 4.8, 0)
	nameTag.MaxDistance = 170
	nameTag.AlwaysOnTop = false
	nameTag.LightInfluence = 0
	nameTag.Parent = model

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "Name"
	nameLabel.Size = UDim2.fromScale(1, 1)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Text = displayName
	nameLabel.TextSize = 18
	nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	nameLabel.TextStrokeColor3 = color
	nameLabel.TextStrokeTransparency = 0.1
	nameLabel.Parent = nameTag

	model.Parent = kartsFolder
	chassis.AssemblyLinearVelocity = Vector3.zero

	return {
		model = model,
		chassis = chassis,
		seat = seat,
		owner = owner,
		isBot = isBot,
		health = health,
		maxHealth = maxHealth,
		yaw = yaw,
		alive = true,
		lastFire = 0,
		moveDir = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)),
		linearVelocity = linearVelocity,
		alignOrientation = alignOrientation,
		attachment = attachment,
	}
end

function KartFactory.fromModel(model, opts)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end

	opts = opts or {}

	local chassis = findChildOfClass(model, "Chassis", "BasePart")
	if not chassis then
		return nil
	end

	local health = findChildOfClass(model, "Health", "NumberValue")
	if not health then
		return nil
	end

	local attachment = findChildOfClass(chassis, "DriveAttachment", "Attachment")
	if not attachment then
		return nil
	end

	local linearVelocity = findChildOfClass(chassis, "LinearVelocity", "LinearVelocity")
	if not linearVelocity then
		return nil
	end

	local alignOrientation = findChildOfClass(chassis, "AlignOrientation", "AlignOrientation")
	if not alignOrientation then
		return nil
	end

	local seat = findChildOfClass(model, "Seat", "VehicleSeat")

	local isBot = opts.isBot
	if isBot == nil then
		local botAttribute = model:GetAttribute("Bot")
		if botAttribute ~= nil then
			isBot = botAttribute == true
		else
			isBot = seat == nil
		end
	end
	isBot = isBot == true

	-- A player kart without a replicated VehicleSeat is not ready yet: return
	-- nil so the client retries on a later frame instead of building a
	-- seat-less runtime table.
	if not isBot and not seat then
		return nil
	end

	local look = chassis.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)

	if model.PrimaryPart ~= chassis then
		model.PrimaryPart = chassis
	end

	local speedMultiplier = tonumber(model:GetAttribute("SpeedMultiplier")) or 1
	local maxHealth = tonumber(model:GetAttribute("MaxHealth")) or COMBAT.MaxHealth

	return {
		model = model,
		chassis = chassis,
		seat = seat,
		owner = isBot and nil or opts.owner,
		isBot = isBot,
		health = health,
		maxHealth = maxHealth,
		speedMultiplier = speedMultiplier,
		yaw = yaw,
		alive = true,
		lastFire = 0,
		moveDir = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)),
		linearVelocity = linearVelocity,
		alignOrientation = alignOrientation,
		attachment = attachment,
	}
end

function KartFactory.update(kart, input, dt)
	if not kart then
		return
	end

	local chassis = kart.chassis
	if not chassis or not chassis.Parent then
		return
	end

	local alignOrientation = kart.alignOrientation
	if not alignOrientation or not alignOrientation.Parent then
		return
	end

	local linearVelocity = kart.linearVelocity
	if not linearVelocity or not linearVelocity.Parent then
		return
	end

	if kart.alive == false then
		return
	end

	local step = clampNumber(dt, 0, 0.2)

	local throttle = 0
	local steer = 0
	if type(input) == "table" then
		throttle = clampNumber(input.throttle, -1, 1)
		steer = clampNumber(input.steer, -1, 1)
	end

	local yaw = kart.yaw
	if type(yaw) ~= "number" or yaw ~= yaw then
		yaw = 0
	end

	local multiplier = tonumber(kart.speedMultiplier) or 1
	multiplier = math.clamp(multiplier, 0.1, 5)

	local baseSpeed = KART.MaxSpeed
	if throttle < 0 then
		baseSpeed = KART.ReverseSpeed
	end
	local speed = baseSpeed * multiplier

	-- Steering gets faster with speed so the turning circle stays playable even
	-- with the 2x Speed / Gold Kart passes. Stationary karts can still pivot.
	local absoluteSpeed = math.abs(throttle) * speed
	local turnRadius = tonumber(KART.TurnRadius) or 26
	local minTurn = tonumber(KART.TurnRate) or 3
	local maxTurn = tonumber(KART.MaxTurnRate) or 5.2
	local turnRate = math.clamp(absoluteSpeed / turnRadius, minTurn, maxTurn)

	-- VehicleSeat.Steer follows the Roblox convention: +1 = steer right,
	-- -1 = steer left. Positive yaw turns left, so subtract the input.
	yaw = yaw - steer * turnRate * step
	kart.yaw = yaw

	-- Level world-space target at the chassis position: no pitch or roll.
	alignOrientation.CFrame = CFrame.new(chassis.Position) * CFrame.Angles(0, yaw, 0)

	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))

	-- Keep a little momentum when turning: the velocity direction eases toward
	-- the new heading instead of snapping to it. Low Grip = more drift.
	local moveDir = kart.moveDir
	if typeof(moveDir) ~= "Vector3" or moveDir.Magnitude < 0.01 then
		moveDir = forward
	else
		local alpha = 1 - math.exp(-(tonumber(KART.Grip) or 9) * step)
		moveDir = (moveDir + (forward - moveDir) * alpha).Unit
	end
	kart.moveDir = moveDir

	linearVelocity.VectorVelocity = moveDir * (throttle * speed)
end

function KartFactory.getInput(kart)
	local empty = { throttle = 0, steer = 0 }
	if not kart then
		return empty
	end

	local seat = kart.seat
	if not seat or not seat.Parent or not seat:IsA("VehicleSeat") then
		return empty
	end

	if not seat.Occupant then
		return empty
	end

	return {
		throttle = clampNumber(seat.Throttle, -1, 1),
		steer = clampNumber(seat.Steer, -1, 1),
	}
end

function KartFactory.teleport(kart, cframe)
	if not kart then
		return
	end

	local model = kart.model
	if not model or not model.Parent then
		return
	end

	local chassis = kart.chassis
	if not chassis or not chassis.Parent then
		return
	end

	if typeof(cframe) ~= "CFrame" then
		return
	end

	local look = cframe.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	kart.yaw = yaw
	kart.moveDir = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))

	local target = CFrame.new(cframe.Position + Vector3.new(0, KART.SpawnHeight, 0)) * CFrame.Angles(0, yaw, 0)
	model:PivotTo(target)

	chassis.AssemblyLinearVelocity = Vector3.zero
	chassis.AssemblyAngularVelocity = Vector3.zero

	local linearVelocity = kart.linearVelocity
	if linearVelocity and linearVelocity.Parent then
		linearVelocity.VectorVelocity = Vector3.zero
	end

	local alignOrientation = kart.alignOrientation
	if alignOrientation and alignOrientation.Parent then
		alignOrientation.CFrame = target
	end
end

function KartFactory.destroy(kart)
	if not kart then
		return
	end

	kart.alive = false

	local model = kart.model
	if model then
		pcall(function()
			model:Destroy()
		end)
	end
end

function KartFactory.getLook(kart)
	if not kart then
		return FALLBACK_LOOK
	end

	local yaw = kart.yaw
	if type(yaw) ~= "number" or yaw ~= yaw then
		local chassis = kart.chassis
		if chassis and chassis.Parent then
			local look = chassis.CFrame.LookVector
			yaw = math.atan2(-look.X, -look.Z)
		else
			yaw = 0
		end
	end

	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

return KartFactory
