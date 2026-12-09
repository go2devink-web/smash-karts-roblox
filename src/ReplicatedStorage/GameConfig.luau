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
	TurnRate = 3.0,
	MaxTurnRate = 5.2,
	TurnRadius = 26,
	Grip = 9,
	MaxForce = 260000,
	MaxTorque = 520000,
	TurnResponsiveness = 30,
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
	SpawnProtection = 4,
}

GameConfig.Match = {
	BotCount = 3,
	RespawnTime = 3,
	BotRespawnTime = 3,
	MaxKills = 25,
	BotNames = { "Rusty", "Nitro", "Bolt", "Crank", "Turbo" },
}

GameConfig.Lobby = {
	Height = 110,
	Size = 84,
}

-- Optional Robux game passes. Leave Id at 0 to disable a pass until you have
-- created it in the Creator Dashboard (see docs/GAMEPASSES.md), then paste the
-- numeric pass ID here and rebuild/re-publish.
GameConfig.GamePasses = {
	DoubleSpeed = {
		Id = 0,
		Name = "2x Speed",
		Description = "Double top speed, forever.",
	},
	GoldKart = {
		Id = 0,
		Name = "Gold Kart",
		Description = "+50 max HP, gold body, +20% speed.",
	},
	ExplosiveBullets = {
		Id = 0,
		Name = "Explosive Bullets",
		Description = "Shots blast an 18-stud area. Free during launch!",
		Price = 0,
		FreeForEveryone = true, -- flip to false and set Id once the pass is created
		SplashRadius = 18,
		SplashDamage = 30,
	},
	-- While testing in Roblox Studio, treat every pass as owned so you can try
	-- them without spending Robux. Set false to test the real purchase flow.
	TestUnlockInStudio = true,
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
	Gold = Color3.fromRGB(255, 196, 40),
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
