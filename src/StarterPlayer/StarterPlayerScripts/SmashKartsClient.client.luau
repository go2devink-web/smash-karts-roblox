--!nonstrict
-- SmashKartsClient.client.luau
-- Client-side driving, chase camera, shooting, and code-built HUD.
-- No external assets; everything is created at runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local MarketplaceService = game:GetService("MarketplaceService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Shared modules and remotes. pcall the requires so a module error cannot take
-- down the whole client silently.
local configOk, GameConfig = pcall(require, ReplicatedStorage:WaitForChild("GameConfig"))
if not configOk then
	warn("[SmashKartsClient] Could not load GameConfig: " .. tostring(GameConfig))
	return
end

local factoryOk, KartFactory = pcall(require, ReplicatedStorage:WaitForChild("KartFactory"))
if not factoryOk then
	warn("[SmashKartsClient] Could not load KartFactory: " .. tostring(KartFactory))
	return
end

local Shoot = ReplicatedStorage:WaitForChild("Shoot")
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local RefreshPasses = ReplicatedStorage:WaitForChild("RefreshPasses")
local EnterArena = ReplicatedStorage:WaitForChild("EnterArena")
local kartValue = player:WaitForChild("Kart")

local FIRE_COOLDOWN = GameConfig.Combat.FireCooldown
local MAX_HEALTH = GameConfig.Combat.MaxHealth
local CAMERA_FOV = 78
local CAMERA_HEIGHT = 8.5
local CAMERA_BACK = 19
local CAMERA_LOOK_AHEAD = 14

local COLOR_WHITE = Color3.fromRGB(240, 244, 255)
local COLOR_NEON = Color3.fromRGB(0, 234, 255)
local COLOR_DIM = Color3.fromRGB(150, 158, 178)
local COLOR_BG = Color3.fromRGB(10, 12, 20)
local COLOR_HEALTH_LOW = Color3.fromRGB(255, 64, 72)
local COLOR_HEALTH_FULL = Color3.fromRGB(86, 255, 130)
local COLOR_PLAYER_KILL = Color3.fromRGB(255, 236, 120)
local COLOR_BOT_KILL = Color3.fromRGB(170, 176, 190)
local COLOR_SYSTEM = Color3.fromRGB(150, 200, 255)

local touchEnabled = UserInputService.TouchEnabled
local GAME_PASSES = GameConfig.GamePasses or {}

-- ----------------------------------------------------------------------------
-- Camera
-- ----------------------------------------------------------------------------

local camera = workspace.CurrentCamera
while not camera do
	task.wait()
	camera = workspace.CurrentCamera
end

local cameraReady = false

local function ensureCameraSettings()
	if not camera then
		camera = workspace.CurrentCamera
	end
	if not camera then
		return
	end
	-- In the lobby the player walks around, so use Roblox's normal character
	-- camera. In the arena we take over with the chase camera.
	if player:GetAttribute("InLobby") == true then
		if camera.CameraType ~= Enum.CameraType.Custom then
			camera.CameraType = Enum.CameraType.Custom
		end
		if camera.FieldOfView ~= 70 then
			camera.FieldOfView = 70
		end
		return
	end
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	if camera.FieldOfView ~= CAMERA_FOV then
		camera.FieldOfView = CAMERA_FOV
	end
end

ensureCameraSettings()

workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	camera = workspace.CurrentCamera
	cameraReady = false
	ensureCameraSettings()
end)

script.Destroying:Connect(function()
	local cam = workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
	end
end)

-- ----------------------------------------------------------------------------
-- Runtime state
-- ----------------------------------------------------------------------------

local currentModel = nil
local kart = nil
local healthValue = nil
local healthConn = nil

local mouseFiring = false
local spaceFiring = false
local touchFiring = false
local lastFire = 0

local healthTween = nil
local hitTween = nil
local scoreAccum = 0
local feedItems = {}
local feedOrder = 0
local buildErrorWarned = false

-- ----------------------------------------------------------------------------
-- HUD helpers
-- ----------------------------------------------------------------------------

local function create(className, parent, props)
	local instance = Instance.new(className)
	if props then
		for key, value in pairs(props) do
			instance[key] = value
		end
	end
	instance.Parent = parent
	return instance
end

local hud = {}

hud.gui = create("ScreenGui", playerGui, {
	Name = "SmashKartsHUD",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	DisplayOrder = 20,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

-- Health bar (bottom-left) ---------------------------------------------------

local healthRoot = create("Frame", hud.gui, {
	Name = "HealthRoot",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 24, 1, -24),
	Size = UDim2.fromOffset(300, 54),
	BackgroundTransparency = 1,
	ZIndex = 10,
})

hud.healthLabel = create("TextLabel", healthRoot, {
	Name = "HealthLabel",
	Position = UDim2.fromOffset(2, 0),
	Size = UDim2.new(1, -4, 0, 22),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "HP 100",
	TextSize = 17,
	TextColor3 = COLOR_WHITE,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
	TextStrokeTransparency = 0.75,
	ZIndex = 11,
})

local healthBarBg = create("Frame", healthRoot, {
	Name = "HealthBarBackground",
	Position = UDim2.fromOffset(0, 28),
	Size = UDim2.fromOffset(300, 18),
	BackgroundColor3 = COLOR_BG,
	BackgroundTransparency = 0.2,
	BorderSizePixel = 0,
	ClipsDescendants = true,
	ZIndex = 11,
})
create("UICorner", healthBarBg, { CornerRadius = UDim.new(1, 0) })
create("UIStroke", healthBarBg, {
	Color = Color3.fromRGB(255, 255, 255),
	Transparency = 0.82,
	Thickness = 1,
})

hud.healthFill = create("Frame", healthBarBg, {
	Name = "HealthFill",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = COLOR_HEALTH_FULL,
	BorderSizePixel = 0,
	ZIndex = 12,
})
create("UICorner", hud.healthFill, { CornerRadius = UDim.new(1, 0) })

hud.shieldLabel = create("TextLabel", healthRoot, {
	Name = "ShieldLabel",
	Position = UDim2.fromOffset(0, -22),
	Size = UDim2.new(1, -4, 0, 20),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "",
	TextSize = 14,
	TextColor3 = COLOR_NEON,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
	TextStrokeTransparency = 0.6,
	Visible = false,
	ZIndex = 12,
})

-- Scoreboard (top-right) -----------------------------------------------------

local scoreRoot = create("Frame", hud.gui, {
	Name = "Scoreboard",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -20, 0, 20),
	Size = UDim2.fromOffset(272, 288),
	BackgroundColor3 = COLOR_BG,
	BackgroundTransparency = 0.22,
	BorderSizePixel = 0,
	ZIndex = 10,
})
create("UICorner", scoreRoot, { CornerRadius = UDim.new(0, 12) })
create("UIStroke", scoreRoot, {
	Color = COLOR_NEON,
	Transparency = 0.72,
	Thickness = 1,
})

create("TextLabel", scoreRoot, {
	Name = "Title",
	Position = UDim2.fromOffset(16, 10),
	Size = UDim2.new(1, -32, 0, 26),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "ARENA",
	TextSize = 21,
	TextColor3 = COLOR_NEON,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 11,
})

create("Frame", scoreRoot, {
	Name = "Divider",
	Position = UDim2.fromOffset(16, 42),
	Size = UDim2.new(1, -32, 0, 1),
	BackgroundColor3 = COLOR_NEON,
	BackgroundTransparency = 0.55,
	BorderSizePixel = 0,
	ZIndex = 11,
})

local scoreList = create("Frame", scoreRoot, {
	Name = "Rows",
	Position = UDim2.fromOffset(14, 50),
	Size = UDim2.new(1, -28, 0, 182),
	BackgroundTransparency = 1,
	ZIndex = 11,
})
create("UIListLayout", scoreList, {
	Padding = UDim.new(0, 2),
	SortOrder = Enum.SortOrder.LayoutOrder,
})

hud.scoreRows = {}
for i = 1, 8 do
	local row = create("Frame", scoreList, {
		Name = "Row" .. i,
		LayoutOrder = i,
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundColor3 = COLOR_NEON,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 12,
	})
	create("UICorner", row, { CornerRadius = UDim.new(0, 5) })

	local nameLabel = create("TextLabel", row, {
		Name = "Name",
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(1, -60, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = "",
		TextSize = 14,
		TextColor3 = COLOR_WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 13,
	})

	local scoreLabel = create("TextLabel", row, {
		Name = "Score",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -6, 0, 0),
		Size = UDim2.fromOffset(50, 20),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = "0",
		TextSize = 14,
		TextColor3 = COLOR_DIM,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 13,
	})

	hud.scoreRows[i] = { row = row, name = nameLabel, score = scoreLabel }
end

hud.localStats = create("TextLabel", scoreRoot, {
	Name = "LocalStats",
	Position = UDim2.fromOffset(16, 250),
	Size = UDim2.new(1, -32, 0, 20),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "Kills / Deaths   0 / 0",
	TextSize = 13,
	TextColor3 = Color3.fromRGB(190, 205, 225),
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 11,
})

-- Kill feed (top-center) -----------------------------------------------------

hud.feedRoot = create("Frame", hud.gui, {
	Name = "KillFeed",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 16),
	Size = UDim2.fromOffset(500, 190),
	BackgroundTransparency = 1,
	ZIndex = 20,
})
create("UIListLayout", hud.feedRoot, {
	Padding = UDim.new(0, 4),
	SortOrder = Enum.SortOrder.LayoutOrder,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Top,
})

-- Respawn overlay ------------------------------------------------------------

hud.death = create("Frame", hud.gui, {
	Name = "DeathOverlay",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(7, 4, 8),
	BackgroundTransparency = 0.32,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 40,
})

create("TextLabel", hud.death, {
	Name = "Wasted",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.38),
	Size = UDim2.new(1, 0, 0, 96),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "WASTED",
	TextSize = 76,
	TextColor3 = Color3.fromRGB(255, 66, 78),
	TextStrokeColor3 = Color3.fromRGB(40, 0, 4),
	TextStrokeTransparency = 0.35,
	ZIndex = 41,
})

hud.respawnLabel = create("TextLabel", hud.death, {
	Name = "RespawnLabel",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.53),
	Size = UDim2.new(1, 0, 0, 34),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "Respawning in 3...",
	TextSize = 22,
	TextColor3 = COLOR_WHITE,
	TextTransparency = 0.1,
	ZIndex = 41,
})

-- Lobby panel (shown after death, while the player walks around the lobby) ---

hud.lobby = create("Frame", hud.gui, {
	Name = "LobbyPanel",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -28),
	Size = UDim2.fromOffset(520, 158),
	BackgroundColor3 = COLOR_BG,
	BackgroundTransparency = 0.08,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 39,
})
create("UICorner", hud.lobby, { CornerRadius = UDim.new(0, 14) })
create("UIStroke", hud.lobby, {
	Color = COLOR_NEON,
	Transparency = 0.35,
	Thickness = 2,
})

create("TextLabel", hud.lobby, {
	Name = "LobbyTitle",
	Position = UDim2.fromOffset(20, 12),
	Size = UDim2.new(1, -40, 0, 30),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "LOBBY",
	TextSize = 24,
	TextColor3 = COLOR_NEON,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 40,
})

create("TextLabel", hud.lobby, {
	Name = "LobbySubtitle",
	Position = UDim2.fromOffset(20, 44),
	Size = UDim2.new(1, -40, 0, 22),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "You're out of the arena. Walk around, then jump back in.",
	TextSize = 13,
	TextColor3 = COLOR_DIM,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	ZIndex = 40,
})

hud.lobbyButton = create("TextButton", hud.lobby, {
	Name = "EnterArena",
	Position = UDim2.fromOffset(20, 82),
	Size = UDim2.new(1, -40, 0, 54),
	BackgroundColor3 = COLOR_NEON,
	BackgroundTransparency = 0.02,
	BorderSizePixel = 0,
	Font = Enum.Font.GothamBlack,
	Text = "ENTER THE ARENA",
	TextSize = 20,
	TextColor3 = Color3.fromRGB(8, 16, 24),
	ZIndex = 40,
})
create("UICorner", hud.lobbyButton, { CornerRadius = UDim.new(0, 10) })

hud.lobbyButton.MouseButton1Click:Connect(function()
	if player:GetAttribute("InLobby") ~= true then
		return
	end
	hud.lobbyButton.Text = "ENTERING..."
	hud.lobbyButton.Active = false
	EnterArena:FireServer()
	task.delay(2, function()
		if player:GetAttribute("InLobby") == true then
			hud.lobbyButton.Text = "ENTER THE ARENA"
			hud.lobbyButton.Active = true
		end
	end)
end)

local function updateLobby()
	local inLobby = player:GetAttribute("InLobby") == true
	hud.lobby.Visible = inLobby
	healthRoot.Visible = not inLobby
	if not inLobby then
		hud.lobbyButton.Text = "ENTER THE ARENA"
		hud.lobbyButton.Active = true
	end
end

-- Hit flash ------------------------------------------------------------------

hud.hitFlash = create("Frame", hud.gui, {
	Name = "HitFlash",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 24, 32),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 50,
})

-- Crosshair + heat bar -------------------------------------------------------

hud.crosshairRing = create("Frame", hud.gui, {
	Name = "CrosshairRing",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(18, 18),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 30,
})
create("UIStroke", hud.crosshairRing, {
	Color = Color3.fromRGB(255, 255, 255),
	Thickness = 1.5,
	Transparency = 0.15,
})
create("UICorner", hud.crosshairRing, { CornerRadius = UDim.new(1, 0) })

hud.crosshairDot = create("Frame", hud.gui, {
	Name = "CrosshairDot",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(4, 4),
	BackgroundColor3 = Color3.fromRGB(255, 255, 255),
	BackgroundTransparency = 0.15,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 31,
})
create("UICorner", hud.crosshairDot, { CornerRadius = UDim.new(1, 0) })

hud.heatBar = create("Frame", hud.gui, {
	Name = "HeatBar",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0.5, 18),
	Size = UDim2.fromOffset(72, 5),
	BackgroundColor3 = COLOR_BG,
	BackgroundTransparency = 0.3,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 30,
})
create("UICorner", hud.heatBar, { CornerRadius = UDim.new(1, 0) })

hud.heatFill = create("Frame", hud.heatBar, {
	Name = "HeatFill",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = COLOR_NEON,
	BorderSizePixel = 0,
	ZIndex = 31,
})
create("UICorner", hud.heatFill, { CornerRadius = UDim.new(1, 0) })

-- Watermark (top-left) -------------------------------------------------------

create("TextLabel", hud.gui, {
	Name = "Watermark",
	Position = UDim2.fromOffset(22, 16),
	Size = UDim2.fromOffset(280, 26),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "SMASH KARTS",
	TextSize = 20,
	TextColor3 = COLOR_WHITE,
	TextTransparency = 0.38,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 5,
})

create("Frame", hud.gui, {
	Name = "WatermarkAccent",
	Position = UDim2.fromOffset(24, 44),
	Size = UDim2.fromOffset(64, 2),
	BackgroundColor3 = COLOR_NEON,
	BackgroundTransparency = 0.3,
	BorderSizePixel = 0,
	ZIndex = 5,
})

-- Controls hint (bottom-center) ----------------------------------------------

hud.hint = create("TextLabel", hud.gui, {
	Name = "ControlsHint",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -22),
	Size = UDim2.fromOffset(440, 22),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "WASD drive   SPACE / CLICK shoot",
	TextSize = 15,
	TextColor3 = COLOR_WHITE,
	TextTransparency = 0.25,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
	TextStrokeTransparency = 0.65,
	ZIndex = 10,
})

task.delay(12, function()
	if hud.hint and hud.hint.Parent then
		TweenService:Create(hud.hint, TweenInfo.new(1.2), { TextTransparency = 1 }):Play()
	end
end)

-- Touch fire button ----------------------------------------------------------

hud.fireButton = create("TextButton", hud.gui, {
	Name = "FireButton",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -32, 1, -32),
	Size = UDim2.fromOffset(118, 118),
	BackgroundColor3 = Color3.fromRGB(255, 62, 120),
	BackgroundTransparency = 0.08,
	BorderSizePixel = 0,
	AutoButtonColor = true,
	Font = Enum.Font.GothamBlack,
	Text = "FIRE",
	TextSize = 20,
	TextColor3 = Color3.fromRGB(255, 255, 255),
	TextStrokeColor3 = Color3.fromRGB(80, 0, 20),
	TextStrokeTransparency = 0.4,
	Visible = touchEnabled,
	ZIndex = 35,
})
create("UICorner", hud.fireButton, { CornerRadius = UDim.new(1, 0) })
create("UIStroke", hud.fireButton, {
	Color = Color3.fromRGB(255, 255, 255),
	Transparency = 0.3,
	Thickness = 2,
})

-- Game pass shop (top-right, under the scoreboard) ---------------------------

hud.shopToggle = create("TextButton", hud.gui, {
	Name = "ShopToggle",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -20, 0, 320),
	Size = UDim2.fromOffset(128, 32),
	BackgroundColor3 = COLOR_BG,
	BackgroundTransparency = 0.15,
	BorderSizePixel = 0,
	Font = Enum.Font.GothamBold,
	Text = "SHOP",
	TextSize = 14,
	TextColor3 = COLOR_NEON,
	ZIndex = 33,
})
create("UICorner", hud.shopToggle, { CornerRadius = UDim.new(0, 8) })
create("UIStroke", hud.shopToggle, {
	Color = COLOR_NEON,
	Transparency = 0.5,
	Thickness = 1,
})

hud.shopPanel = create("Frame", hud.gui, {
	Name = "ShopPanel",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -20, 0, 20),
	Size = UDim2.fromOffset(300, 292),
	BackgroundColor3 = COLOR_BG,
	BackgroundTransparency = 0.08,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 36,
})
create("UICorner", hud.shopPanel, { CornerRadius = UDim.new(0, 12) })
create("UIStroke", hud.shopPanel, {
	Color = COLOR_NEON,
	Transparency = 0.6,
	Thickness = 1,
})

create("TextLabel", hud.shopPanel, {
	Name = "ShopTitle",
	Position = UDim2.fromOffset(16, 10),
	Size = UDim2.new(1, -32, 0, 24),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "GAME PASSES",
	TextSize = 16,
	TextColor3 = COLOR_NEON,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 37,
})

create("Frame", hud.shopPanel, {
	Name = "ShopDivider",
	Position = UDim2.fromOffset(16, 38),
	Size = UDim2.new(1, -32, 0, 1),
	BackgroundColor3 = COLOR_NEON,
	BackgroundTransparency = 0.6,
	BorderSizePixel = 0,
	ZIndex = 37,
})

hud.shopHint = create("TextLabel", hud.shopPanel, {
	Name = "ShopHint",
	Position = UDim2.fromOffset(16, 226),
	Size = UDim2.new(1, -32, 0, 52),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "",
	TextSize = 11,
	TextColor3 = COLOR_DIM,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 37,
})

local shopRows = {}
local SHOP_KEYS = { "DoubleSpeed", "GoldKart", "ExplosiveBullets" }
for index, key in ipairs(SHOP_KEYS) do
	local pass = GAME_PASSES[key]
	if type(pass) == "table" then
		local rowY = 48 + (index - 1) * 56
		local nameLabel = create("TextLabel", hud.shopPanel, {
			Name = "PassName" .. key,
			Position = UDim2.fromOffset(16, rowY),
			Size = UDim2.new(1, -140, 0, 24),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			Text = tostring(pass.Name or key),
			TextSize = 14,
			TextColor3 = COLOR_WHITE,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 37,
		})
		local descLabel = create("TextLabel", hud.shopPanel, {
			Name = "PassDesc" .. key,
			Position = UDim2.fromOffset(16, rowY + 22),
			Size = UDim2.new(1, -40, 0, 18),
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			Text = tostring(pass.Description or ""),
			TextSize = 11,
			TextColor3 = COLOR_DIM,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 37,
		})
		local buyButton = create("TextButton", hud.shopPanel, {
			Name = "Buy" .. key,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -16, 0, rowY),
			Size = UDim2.fromOffset(100, 28),
			BackgroundColor3 = COLOR_NEON,
			BackgroundTransparency = 0.05,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBlack,
			Text = "BUY",
			TextSize = 12,
			TextColor3 = Color3.fromRGB(8, 16, 24),
			ZIndex = 38,
		})
		create("UICorner", buyButton, { CornerRadius = UDim.new(0, 7) })
		shopRows[key] = { button = buyButton, name = nameLabel, desc = descLabel, pass = pass }

		buyButton.MouseButton1Click:Connect(function()
			if player:GetAttribute("Pass" .. key) == true then
				return
			end
			local passId = tonumber(pass.Id) or 0
			if passId <= 0 then
				hud.shopHint.Text = "This pass is not created yet. Make it in Creator Dashboard -> Monetization -> Passes, then paste its ID into GameConfig."
				return
			end
			MarketplaceService:PromptGamePassPurchase(player, passId)
		end)
	end
end

local function updateShop()
	local ownedCount = 0
	for key, row in pairs(shopRows) do
		local owned = player:GetAttribute("Pass" .. key) == true
		local price = tonumber(player:GetAttribute("PassPrice_" .. key)) or tonumber(row.pass.Price) or 0
		if owned then ownedCount += 1 end
		if owned then
			row.button.Text = "OWNED"
		elseif price > 0 then
			row.button.Text = "R$ " .. math.floor(price)
		else
			row.button.Text = "BUY"
		end
		row.button.BackgroundColor3 = owned and Color3.fromRGB(86, 220, 140) or COLOR_NEON
		row.button.TextColor3 = owned and Color3.fromRGB(10, 32, 18) or Color3.fromRGB(8, 16, 24)
	end

	local anyConfigured = false
	for _, row in pairs(shopRows) do
		if (tonumber(row.pass.Id) or 0) > 0 then
			anyConfigured = true
		end
	end
	local rowCount = 0
	for _ in pairs(shopRows) do
		rowCount += 1
	end
	if rowCount > 0 and ownedCount >= rowCount then
		hud.shopHint.Text = "All game passes unlocked. Go win the arena!"
	elseif not anyConfigured then
		hud.shopHint.Text = "Pass IDs are not set yet. Create them on the Creator Dashboard and paste the IDs into GameConfig (docs/GAMEPASSES.md)."
	else
		hud.shopHint.Text = "Game passes support the game and apply instantly after purchase."
	end
end

hud.shopToggle.MouseButton1Click:Connect(function()
	hud.shopPanel.Visible = not hud.shopPanel.Visible
	updateShop()
end)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(_, _, wasPurchased)
	if wasPurchased then
		task.delay(0.6, function()
			RefreshPasses:FireServer()
			updateShop()
		end)
	end
end)

for _, key in ipairs(SHOP_KEYS) do
	player:GetAttributeChangedSignal("Pass" .. key):Connect(updateShop)
	player:GetAttributeChangedSignal("PassPrice_" .. key):Connect(updateShop)
end

updateShop()

-- ----------------------------------------------------------------------------
-- Gameplay helpers
-- ----------------------------------------------------------------------------

local function hasLiveKart()
	if kart == nil or kart.alive ~= true or kart.model == nil or kart.model.Parent == nil then
		return false
	end
	if kart.chassis == nil or kart.chassis.Parent == nil then
		return false
	end
	if healthValue and healthValue.Value <= 0 then
		return false
	end
	return true
end

local function getKartLook(k)
	local chassis = k and k.chassis
	if chassis and chassis.Parent then
		local look = chassis.CFrame.LookVector
		look = Vector3.new(look.X, 0, look.Z)
		if look.Magnitude > 0.001 then
			return look.Unit
		end
	end
	return Vector3.new(0, 0, -1)
end

local function computeCameraCFrame(chassisPosition, look)
	local yaw = math.atan2(-look.X, -look.Z)
	local cameraPosition = chassisPosition
		+ Vector3.new(math.sin(yaw) * CAMERA_BACK, CAMERA_HEIGHT, math.cos(yaw) * CAMERA_BACK)
	local target = chassisPosition + look * CAMERA_LOOK_AHEAD + Vector3.new(0, 3.5, 0)
	return CFrame.lookAt(cameraPosition, target)
end

local function updateCamera(dt, k)
	if not camera then
		camera = workspace.CurrentCamera
		if not camera then
			return
		end
	end

	local chassis = k and k.chassis
	if not chassis or not chassis.Parent then
		return
	end

	local desired = computeCameraCFrame(chassis.Position, getKartLook(k))
	if cameraReady then
		local alpha = 1 - math.exp(-dt * 9)
		camera.CFrame = camera.CFrame:Lerp(desired, alpha)
	else
		camera.CFrame = desired
		cameraReady = true
	end
end

local function updateHealthBar()
	local maxHealth = (kart and kart.maxHealth) or MAX_HEALTH
	local hp = 0
	if healthValue then
		hp = healthValue.Value
	end
	hp = math.clamp(hp, 0, maxHealth)

	local fraction = 0
	if maxHealth > 0 then
		fraction = hp / maxHealth
	end

	hud.healthLabel.Text = "HP " .. math.floor(hp + 0.5)
	hud.healthFill.BackgroundColor3 = COLOR_HEALTH_LOW:Lerp(COLOR_HEALTH_FULL, fraction)

	if healthTween then
		healthTween:Cancel()
	end
	healthTween = TweenService:Create(
		hud.healthFill,
		TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.fromScale(fraction, 1) }
	)
	healthTween:Play()
end

local function unbindKart()
	if healthConn then
		healthConn:Disconnect()
		healthConn = nil
	end
	healthValue = nil
	kart = nil
	currentModel = nil
	updateHealthBar()
end

local function bindKart(model)
	local buildOk, built = pcall(KartFactory.fromModel, model, {
		owner = player,
		isBot = false,
	})
	if not buildOk then
		if not buildErrorWarned then
			buildErrorWarned = true
			warn("[SmashKartsClient] KartFactory.fromModel failed: " .. tostring(built))
		end
		return false
	end
	if not built then
		return false
	end

	buildErrorWarned = false
	kart = built
	currentModel = model
	cameraReady = false

	if healthConn then
		healthConn:Disconnect()
		healthConn = nil
	end
	healthValue = built.health or model:FindFirstChild("Health")
	if healthValue then
		healthConn = healthValue:GetPropertyChangedSignal("Value"):Connect(updateHealthBar)
	end
	updateHealthBar()
	print("[SmashKartsClient] kart bound, camera + HUD live")
	return true
end

local function refreshScoreboard()
	local entries = {}
	local localKills = 0
	local localDeaths = 0

	for _, otherPlayer in ipairs(Players:GetPlayers()) do
		local kills = 0
		local deaths = 0
		local leaderstats = otherPlayer:FindFirstChild("leaderstats")
		if leaderstats then
			local killsValue = leaderstats:FindFirstChild("Kills")
			local deathsValue = leaderstats:FindFirstChild("Deaths")
			if killsValue and killsValue:IsA("ValueBase") then
				kills = killsValue.Value
			end
			if deathsValue and deathsValue:IsA("ValueBase") then
				deaths = deathsValue.Value
			end
		end

		local displayName = otherPlayer.DisplayName
		if displayName == "" then
			displayName = otherPlayer.Name
		end

		entries[#entries + 1] = {
			player = otherPlayer,
			name = displayName,
			kills = kills,
			deaths = deaths,
		}

		if otherPlayer == player then
			localKills = kills
			localDeaths = deaths
		end
	end

	table.sort(entries, function(a, b)
		if a.kills ~= b.kills then
			return a.kills > b.kills
		end
		if a.name ~= b.name then
			return a.name < b.name
		end
		return a.player.UserId < b.player.UserId
	end)

	for i = 1, 8 do
		local rowData = hud.scoreRows[i]
		local entry = entries[i]
		if entry then
			rowData.row.Visible = true
			rowData.row.BackgroundTransparency = if entry.player == player then 0.8 else 1
			rowData.name.Text = i .. ". " .. entry.name
			rowData.score.Text = tostring(math.floor(entry.kills))
			if entry.player == player then
				rowData.name.TextColor3 = COLOR_NEON
				rowData.score.TextColor3 = COLOR_NEON
			else
				rowData.name.TextColor3 = COLOR_WHITE
				rowData.score.TextColor3 = COLOR_DIM
			end
		else
			rowData.row.Visible = false
		end
	end

	hud.localStats.Text = "Kills / Deaths   "
		.. math.floor(localKills)
		.. " / "
		.. math.floor(localDeaths)
end

local function addFeedItem(text, color)
	-- Drop entries that have already faded away.
	for i = #feedItems, 1, -1 do
		local existing = feedItems[i]
		if not existing or not existing.Parent then
			table.remove(feedItems, i)
		end
	end

	-- Keep at most 5. Remove the oldest first.
	while #feedItems >= 5 do
		local oldest = table.remove(feedItems, 1)
		if oldest and oldest.Parent then
			oldest:Destroy()
		end
	end

	feedOrder = feedOrder + 1
	local item = create("Frame", hud.feedRoot, {
		Name = "FeedItem",
		LayoutOrder = -feedOrder,
		Size = UDim2.fromOffset(420, 26),
		BackgroundColor3 = COLOR_BG,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		ZIndex = 21,
	})
	create("UICorner", item, { CornerRadius = UDim.new(1, 0) })
	create("UIStroke", item, {
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 0.88,
		Thickness = 1,
	})

	local label = create("TextLabel", item, {
		Name = "Label",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = text,
		TextSize = 14,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 22,
	})

	feedItems[#feedItems + 1] = item

	task.delay(4, function()
		if not item.Parent then
			return
		end
		TweenService:Create(item, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(label, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		task.delay(0.45, function()
			if item.Parent then
				item:Destroy()
			end
			local index = table.find(feedItems, item)
			if index then
				table.remove(feedItems, index)
			end
		end)
	end)
end

local function flashHit()
	if not hud.hitFlash then
		return
	end
	if hitTween then
		hitTween:Cancel()
	end
	hud.hitFlash.BackgroundTransparency = 0.65
	hitTween = TweenService:Create(
		hud.hitFlash,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	)
	hitTween:Play()
end

local function updateRespawn()
	local respawnAt = player:GetAttribute("RespawnAt")
	local alive = hasLiveKart()

	if typeof(respawnAt) == "number" and not alive then
		local remaining = math.max(0, respawnAt - workspace:GetServerTimeNow())
		hud.death.Visible = true
		hud.respawnLabel.Text = "Respawning in " .. math.ceil(remaining) .. "..."
	else
		hud.death.Visible = false
	end

	if hud.fireButton then
		hud.fireButton.Visible = touchEnabled and alive
	end
end

-- Spawn shield countdown, driven by the ShieldUntil attribute the server puts
-- on every freshly spawned kart.
local function updateShield()
	local shieldUntil = currentModel and currentModel:GetAttribute("ShieldUntil")
	if type(shieldUntil) == "number" and hasLiveKart() then
		local remaining = shieldUntil - workspace:GetServerTimeNow()
		if remaining > 0 then
			hud.shieldLabel.Visible = true
			hud.shieldLabel.Text = "SPAWN SHIELD  " .. math.ceil(remaining) .. "s"
			return
		end
	end
	hud.shieldLabel.Visible = false
end

local function updateCrosshair(now)
	local alive = hasLiveKart()
	hud.crosshairRing.Visible = alive
	hud.crosshairDot.Visible = alive
	hud.heatBar.Visible = alive

	if alive then
		local readiness = math.clamp((now - lastFire) / FIRE_COOLDOWN, 0, 1)
		hud.heatFill.Size = UDim2.fromScale(readiness, 1)
		if readiness >= 1 then
			hud.heatFill.BackgroundColor3 = COLOR_NEON
		else
			hud.heatFill.BackgroundColor3 = Color3.fromRGB(255, 170, 78)
		end
	end
end

local function isFiring()
	return mouseFiring or spaceFiring or touchFiring
end

-- The chase camera looks slightly down at the kart, but shots should travel
-- almost level or they dive into the floor a few dozen studs out. Keep the
-- camera's horizontal heading and only a tiny bit of its pitch.
local function getAimDirection()
	local fallback = getKartLook(kart)
	if not camera then
		return fallback
	end
	local look = camera.CFrame.LookVector
	local aim = Vector3.new(look.X, math.clamp(look.Y, -0.03, 0.1), look.Z)
	local magnitude = aim.Magnitude
	if magnitude < 0.01 then
		return fallback
	end
	return aim * (1 / magnitude)
end

local function tryShoot(now)
	if not isFiring() then
		return
	end
	if not hasLiveKart() then
		return
	end
	if now - lastFire < FIRE_COOLDOWN then
		return
	end
	lastFire = now
	Shoot:FireServer(getAimDirection())
end

-- ----------------------------------------------------------------------------
-- Input
-- ----------------------------------------------------------------------------

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		-- Ignore clicks that landed on HUD buttons (shop, fire button, chat).
		if not gameProcessed then
			mouseFiring = true
		end
	elseif input.KeyCode == Enum.KeyCode.Space and not gameProcessed then
		spaceFiring = true
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		mouseFiring = false
	elseif input.UserInputType == Enum.UserInputType.Touch then
		touchFiring = false
	elseif input.KeyCode == Enum.KeyCode.Space then
		spaceFiring = false
	end
end)

UserInputService.WindowFocusReleased:Connect(function()
	mouseFiring = false
	spaceFiring = false
	touchFiring = false
end)

hud.fireButton.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch
		or input.UserInputType == Enum.UserInputType.MouseButton1
	then
		touchFiring = true
		tryShoot(os.clock())
	end
end)

hud.fireButton.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch
		or input.UserInputType == Enum.UserInputType.MouseButton1
	then
		touchFiring = false
	end
end)

-- ----------------------------------------------------------------------------
-- Events
-- ----------------------------------------------------------------------------

kartValue:GetPropertyChangedSignal("Value"):Connect(function()
	if kartValue.Value ~= currentModel then
		unbindKart()
	end
end)

GameEvent.OnClientEvent:Connect(function(event)
	if typeof(event) ~= "table" then
		return
	end

	if event.kind == "kill" then
		local killer = tostring(event.killer or "?")
		local victim = tostring(event.victim or "?")
		local color = if event.killerIsBot then COLOR_BOT_KILL else COLOR_PLAYER_KILL
		addFeedItem(killer .. "  ->  " .. victim, color)
	elseif event.kind == "hit" then
		flashHit()
	elseif event.kind == "shielded" then
		if hud.shieldLabel then
			hud.shieldLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
			task.delay(0.15, function()
				if hud.shieldLabel then
					hud.shieldLabel.TextColor3 = COLOR_NEON
				end
			end)
		end
	elseif event.kind == "system" and event.text then
		addFeedItem(tostring(event.text), COLOR_SYSTEM)
	end
end)

-- ----------------------------------------------------------------------------
-- Main loop
-- ----------------------------------------------------------------------------

refreshScoreboard()

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	ensureCameraSettings()

	local model = kartValue.Value
	if model and model:IsA("Model") and model.Parent then
		if kart == nil then
			bindKart(model)
		elseif model ~= currentModel then
			unbindKart()
			bindKart(model)
		end

		if hasLiveKart() and kart.chassis and kart.chassis.Parent then
			local inputOk, input = pcall(KartFactory.getInput, kart)
			if inputOk and typeof(input) == "table" then
				pcall(KartFactory.update, kart, input, dt)
			end
			updateCamera(dt, kart)
			tryShoot(now)
		end
	else
		if currentModel ~= nil or kart ~= nil then
			unbindKart()
		end
	end

	updateCrosshair(now)
	updateRespawn()
	updateShield()
	updateLobby()

	scoreAccum = scoreAccum + dt
	if scoreAccum >= 0.5 then
		scoreAccum = 0
		refreshScoreboard()
	end
end)
