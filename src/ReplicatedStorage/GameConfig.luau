--!nonstrict
-- Shared tuning for the Smash Karts clone. Required by server and client.

local GameConfig = {}

GameConfig.Arena = {
	FloorSize = 360,
	WallHeight = 16,
	WallThickness = 4,
	SpawnRadius = 118,
	SpawnCount = 8,
}

GameConfig.Kart = {
	MaxSpeed = 62,
	ReverseSpeed = 28,
	TurnRate = 2.4,
	MaxForce = 260000,
	MaxTorque = 520000,
	TurnResponsiveness = 18,
	SpawnHeight = 2.2,
}

GameConfig.Combat = {
	MaxHealth = 100,
	Damage = 25,
	FireCooldown = 0.42,
	ProjectileSpeed = 175,
	ProjectileLifetime = 1.8,
	ProjectileRadius = 3.4,
	ProjectileSize = 1.7,
	HitRadius = 4.2,
}

GameConfig.Match = {
	BotCount = 3,
	RespawnTime = 3,
	BotRespawnTime = 3,
	MaxKills = 25,
	BotNames = { "Rusty", "Nitro", "Bolt", "Crank", "Turbo" },
}

GameConfig.Palette = {
	Floor = Color3.fromRGB(38, 42, 56),
	FloorAccent = Color3.fromRGB(64, 72, 96),
	Wall = Color3.fromRGB(52, 58, 78),
	WallAccent = Color3.fromRGB(0, 200, 255),
	Cover = Color3.fromRGB(242, 92, 84),
	CoverAlt = Color3.fromRGB(255, 196, 74),
	Neon = Color3.fromRGB(0, 234, 255),
	NeonPink = Color3.fromRGB(255, 62, 168),
	KartColors = {
		Color3.fromRGB(255, 92, 92),
		Color3.fromRGB(84, 190, 255),
		Color3.fromRGB(120, 255, 140),
		Color3.fromRGB(255, 214, 84),
		Color3.fromRGB(198, 120, 255),
		Color3.fromRGB(255, 140, 60),
		Color3.fromRGB(0, 226, 214),
		Color3.fromRGB(255, 120, 198),
	},
}

return GameConfig
