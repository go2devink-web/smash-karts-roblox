--!nonstrict
-- Server-side bot brains for player-like karts (see docs/SPEC.md, section "BotAI").
-- Bot karts are built by KartFactory; this module only reads the runtime kart table
-- and never modifies it. One bot object per bot kart, updated every Heartbeat.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local BotAI = {}
BotAI.__index = BotAI

local PROJECTILE_SPEED = GameConfig.Combat.ProjectileSpeed
local DEFAULT_ARENA_HALF = GameConfig.Arena.FloorSize * 0.5

local FIRE_COOLDOWN = 0.8
local FIRE_ANGLE = 0.35
local ORBIT_ANGLE = 1.6
local STUCK_SPEED = 5
local STUCK_TIME = 1.2
local UNSTICK_TIME = 0.8
local UNSTICK_REVERSE_TIME = 0.32
local BOUNDS_MARGIN = 12
local AIM_Y_MIN = -0.15
local AIM_Y_MAX = 0.3

-- Signed horizontal angle from `fromDir` to `toDir`, positive = turn right
-- (matching VehicleSeat.Steer / KartFactory.update).
local function signedAngle(fromDir, toDir)
	local crossY = fromDir.Z * toDir.X - fromDir.X * toDir.Z
	local dot = fromDir.X * toDir.X + fromDir.Z * toDir.Z
	return -math.atan2(crossY, dot)
end

function BotAI.new(kart, ctx)
	local self = setmetatable({}, BotAI)

	self.kart = kart
	self.ctx = ctx or {}
	self.arenaHalf = tonumber(self.ctx.arenaHalf) or DEFAULT_ARENA_HALF
	self.destroyed = false

	-- Reused every frame; the only table the bot hands back to the server.
	self.input = { throttle = 0, steer = 0 }

	self.target = nil
	self.retargetAt = 0
	self.lastFireAt = 0

	self.stuckTimer = 0
	self.unstickUntil = 0
	self.unstickReverseUntil = 0
	self.unstickSign = math.random() < 0.5 and -1 or 1

	self.wanderSteer = (math.random() * 2 - 1) * 0.35
	self.wanderAt = 0

	-- Per-bot personality so bots do not stack on the same line.
	self.preferredDistance = 26 + math.random() * 16 -- 26..42
	self.fireRange = 110 + math.random() * 40 -- 110..150
	self.turnGain = 1.8 + math.random() * 0.8 -- 1.8..2.6
	self.orbitSign = math.random() < 0.5 and -1 or 1
	self.orbitBias = 0.22 + math.random() * 0.1 -- gentle tangential offset
	self.phase = math.random() * math.pi * 2

	return self
end

-- Nearest alive/valid player kart, with a small random distance bias so several bots
-- that acquire a target on the same frame spread across nearby players.
function BotAI:acquireTarget(pos)
	local getTargets = self.ctx and self.ctx.getTargets
	if type(getTargets) ~= "function" then
		return nil
	end

	local ok, list = pcall(getTargets)
	if not ok or type(list) ~= "table" then
		return nil
	end

	local selfKart = self.kart
	local best = nil
	local bestScore = math.huge

	for i = 1, #list do
		local candidate = list[i]
		if candidate and candidate ~= selfKart and candidate.alive then
			local candidateChassis = candidate.chassis
			local candidateModel = candidate.model
			if candidateChassis and candidateChassis.Parent and candidateModel and candidateModel.Parent then
				local cpos = candidateChassis.Position
				local dx = cpos.X - pos.X
				local dy = cpos.Y - pos.Y
				local dz = cpos.Z - pos.Z
				local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
				local score = dist * (0.9 + math.random() * 0.2)
				if score < bestScore then
					bestScore = score
					best = candidate
				end
			end
		end
	end

	return best
end

-- World-space aim direction with simple lead and a floor-safe Y component.
function BotAI:aimDirection(pos, targetPos, dist, targetChassis)
	local lead = dist / PROJECTILE_SPEED * 0.7
	local tvel = targetChassis.AssemblyLinearVelocity

	local ax = targetPos.X + tvel.X * lead
	local ay = targetPos.Y + tvel.Y * lead
	local az = targetPos.Z + tvel.Z * lead

	local dx = ax - pos.X
	local dy = ay - (pos.Y + 1.5)
	local dz = az - pos.Z
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	if len < 1e-4 then
		return nil
	end

	local ux = dx / len
	local uz = dz / len
	local y = math.clamp(dy / len, AIM_Y_MIN, AIM_Y_MAX)

	-- Keep the horizontal heading, rebuild horizontal length so the result is a unit
	-- vector whose Y stays inside the clamp (renormalising a clamped Y would not).
	local horizontal = math.sqrt(ux * ux + uz * uz)
	if horizontal < 1e-4 then
		return Vector3.new(0, y, -math.sqrt(math.max(0, 1 - y * y)))
	end
	local scale = math.sqrt(math.max(0, 1 - y * y)) / horizontal
	-- Small aim spread so bots miss sometimes instead of deleting a player.
	local spread = (math.random() * 2 - 1) * 0.045
	local cosSpread, sinSpread = math.cos(spread), math.sin(spread)
	local dxUnit, dzUnit = ux * scale, uz * scale
	return Vector3.new(
		dxUnit * cosSpread - dzUnit * sinSpread,
		y,
		dxUnit * sinSpread + dzUnit * cosSpread
	)
end

function BotAI:update(dt, now)
	local input = self.input
	input.throttle = 0
	input.steer = 0

	if self.destroyed then
		return input
	end

	local kart = self.kart
	if type(kart) ~= "table" or not kart.alive then
		return input
	end

	local chassis = kart.chassis
	if not chassis or not chassis.Parent then
		return input
	end
	if kart.model and not kart.model.Parent then
		return input
	end

	if type(dt) ~= "number" or dt ~= dt then
		dt = 0
	end
	dt = math.clamp(dt, 0, 0.25)

	if type(now) ~= "number" or now ~= now then
		now = os.clock()
	end

	local pos = chassis.Position

	-- Heading: flattened chassis look vector (fall back to kart.yaw if needed).
	local heading
	do
		local look = chassis.CFrame.LookVector
		local hm = math.sqrt(look.X * look.X + look.Z * look.Z)
		if hm > 1e-4 then
			heading = Vector3.new(look.X / hm, 0, look.Z / hm)
		elseif type(kart.yaw) == "number" then
			heading = Vector3.new(-math.sin(kart.yaw), 0, -math.cos(kart.yaw))
		else
			heading = Vector3.new(0, 0, -1)
		end
	end

	local speed = chassis.AssemblyLinearVelocity.Magnitude

	-- Stuck detection: low speed for a sustained period starts a short unstick burst.
	if speed < STUCK_SPEED then
		self.stuckTimer = self.stuckTimer + dt
	elseif self.stuckTimer > 0 then
		self.stuckTimer = 0
	end

	if self.stuckTimer > STUCK_TIME and now >= self.unstickUntil then
		self.stuckTimer = 0
		self.unstickUntil = now + UNSTICK_TIME
		self.unstickReverseUntil = now + UNSTICK_REVERSE_TIME
		self.unstickSign = math.random() < 0.5 and -1 or 1
	end

	if now < self.unstickUntil then
		input.throttle = now < self.unstickReverseUntil and -1 or 1
		input.steer = self.unstickSign
		return input
	end

	local jitter = math.sin(now * 2.3 + self.phase) * 0.06

	-- Drop a target that has died or lost its model/chassis.
	local target = self.target
	if target then
		local targetChassis = target.chassis
		if
			not target.alive
			or not targetChassis
			or not targetChassis.Parent
			or not target.model
			or not target.model.Parent
		then
			target = nil
			self.target = nil
			if self.retargetAt > now then
				self.retargetAt = now
			end
		end
	end

	if now >= self.retargetAt then
		self.retargetAt = now + 0.6 + math.random() * 0.4
		target = self:acquireTarget(pos)
		self.target = target
	end

	-- Arena bounds win over everything else: point back at the center and drive.
	local limit = self.arenaHalf - BOUNDS_MARGIN
	local centerX = -pos.X
	local centerZ = -pos.Z
	if limit > 0 and (math.abs(pos.X) > limit or math.abs(pos.Z) > limit) then
		local cm = math.sqrt(centerX * centerX + centerZ * centerZ)
		local centerAngle = 0
		if cm > 1e-4 then
			centerAngle = signedAngle(heading, Vector3.new(centerX / cm, 0, centerZ / cm))
		end
		input.throttle = 1
		input.steer = math.clamp(centerAngle * self.turnGain * 1.5 + jitter, -1, 1)
		return input
	end

	if target then
		local targetChassis = target.chassis
		local tpos = targetChassis.Position

		local dx = tpos.X - pos.X
		local dy = tpos.Y - pos.Y
		local dz = tpos.Z - pos.Z
		local dist = math.sqrt(dx * dx + dy * dy + dz * dz)

		local hLen = math.sqrt(dx * dx + dz * dz)
		local toX, toZ
		if hLen > 1e-4 then
			toX = dx / hLen
			toZ = dz / hLen
		else
			toX = heading.X
			toZ = heading.Z
		end

		local targetAngle = signedAngle(heading, Vector3.new(toX, 0, toZ))

		local orbitStart = math.max(30, self.preferredDistance)
		local steerAngle
		local throttle

		if dist < orbitStart then
			-- Circle-strafe: bias steering toward a point offset perpendicular to the
			-- target. The bias fades out when the target is far off-axis, otherwise the
			-- bot can settle into a max-rate circle with the target stuck at its side
			-- and never line up a shot.
			local perpX = -toZ * self.orbitSign
			local perpZ = toX * self.orbitSign
			local aimX = tpos.X + perpX * dist * self.orbitBias
			local aimZ = tpos.Z + perpZ * dist * self.orbitBias
			local adx = aimX - pos.X
			local adz = aimZ - pos.Z
			local am = math.sqrt(adx * adx + adz * adz)
			local orbitAngle = targetAngle
			if am > 1e-4 then
				orbitAngle = signedAngle(heading, Vector3.new(adx / am, 0, adz / am))
			end
			local biasWeight = math.clamp(1 - math.abs(targetAngle) / 0.6, 0.1, 1)
			steerAngle = targetAngle + (orbitAngle - targetAngle) * biasWeight
			-- Hold range: at point-blank the kart cannot turn tightly enough at speed
			-- to keep the target ahead, so ease off (and reverse if very close) to
			-- re-align and fire instead of spiralling with the target at its side.
			throttle = math.clamp((dist - 8) * 0.35, -0.6, 0.75)
		else
			steerAngle = targetAngle
			throttle = 1
		end

		if math.abs(steerAngle) > ORBIT_ANGLE then
			throttle = math.min(throttle, 0.45)
		end

		input.throttle = throttle
		input.steer = math.clamp(steerAngle * self.turnGain + jitter, -1, 1)

		if dist < self.fireRange
			and math.abs(targetAngle) < FIRE_ANGLE
			and (now - self.lastFireAt) > FIRE_COOLDOWN
		then
			local aim = self:aimDirection(pos, tpos, dist, targetChassis)
			if aim then
				local fire = self.ctx and self.ctx.fire
				if type(fire) == "function" then
					pcall(fire, kart, aim)
				end
				self.lastFireAt = now
			end
		end

		return input
	end

	-- No target: wander forward with a gentle, changing steer; bounds handled above.
	if now >= self.wanderAt then
		self.wanderAt = now + 1.1 + math.random() * 1.5
		self.wanderSteer = (math.random() * 2 - 1) * 0.45
	end

	input.throttle = 1
	input.steer = math.clamp(self.wanderSteer + jitter, -1, 1)
	return input
end

function BotAI:destroy()
	self.destroyed = true
	self.target = nil
	self.kart = nil
	self.ctx = nil
end

return BotAI
