-- Validates SmashKarts.rbxlx without Roblox Studio.
-- Run: lune run tools/validate_place.luau [path]
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local path = process.args[1] or "SmashKarts.rbxlx"
local contents = fs.readFile(path)
local place = roblox.deserializePlace(contents)

local function fail(message: string)
	print("FAIL: " .. message)
	process.exit(1)
end

local function child(parent, name: string)
	local found = parent:FindFirstChild(name)
	if not found then
		fail(("missing %s under %s"):format(name, parent.Name))
	end
	return found
end

local expected = {
	{ "ReplicatedStorage", "ModuleScript", "GameConfig" },
	{ "ReplicatedStorage", "ModuleScript", "KartFactory" },
	{ "ServerScriptService", "Script", "SmashKarts" },
	{ "ServerScriptService", "ModuleScript", "ArenaBuilder" },
	{ "ServerScriptService", "ModuleScript", "BotAI" },
}

print(("place: %s (%d instances)"):format(path, #place:GetDescendants()))

for _, entry in expected do
	local service, class, name = entry[1], entry[2], entry[3]
	local container = child(place, service)
	local instance = child(container, name)
	if instance.ClassName ~= class then
		fail(("%s.%s is %s, expected %s"):format(service, name, instance.ClassName, class))
	end
	local source = instance.Source or ""
	if #source < 200 then
		fail(("%s.%s source is suspiciously small (%d bytes)"):format(service, name, #source))
	end
	print(("  OK %-22s %-12s %6d bytes"):format(service .. "." .. name, class, #source))
end

local starterPlayer = child(place, "StarterPlayer")
local starterPlayerScripts = child(starterPlayer, "StarterPlayerScripts")
local client = child(starterPlayerScripts, "SmashKartsClient")
if client.ClassName ~= "LocalScript" then
	fail("SmashKartsClient is not a LocalScript")
end
local clientSource = client.Source or ""
if #clientSource < 200 then
	fail("client source is suspiciously small")
end
print(("  OK %-22s %-12s %6d bytes"):format("StarterPlayerScripts.SmashKartsClient", "LocalScript", #clientSource))

print("PASS: place structure is valid")
