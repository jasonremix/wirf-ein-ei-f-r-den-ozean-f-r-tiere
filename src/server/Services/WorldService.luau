--!strict
-- Baut beim Serverstart alle sechs Welten (Ozean, Hafen, Grundstücke, Bojen, Deko) und
-- verwaltet Portale, freie Grundstücke und die Bestenlisten-Tafeln im Hafen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage.Shared
local Worlds = require(Shared.Config.Worlds)
local WorldBuilder = require(script.Parent.Parent.World.WorldBuilder)

local WorldService = {}
local Reg: any

local zones: { [number]: any } = {}
local portalDebounce: { [Player]: number } = {}

function WorldService.zone(worldIndex: number): any
	return zones[worldIndex]
end

function WorldService.setPlotOccupied(worldIndex: number, plot: number, occupied: boolean)
	local zone = zones[worldIndex]
	if zone then
		WorldBuilder.setPlotOccupied(zone, plot, occupied)
	end
end

function WorldService.updateBoards(snapshot: any)
	for _, zone in pairs(zones) do
		WorldBuilder.updateBoards(zone, snapshot)
	end
end

local function onPortal(player: Player, worldId: string)
	local now = os.clock()
	if portalDebounce[player] and now - portalDebounce[player] < 2.5 then
		return
	end
	portalDebounce[player] = now
	local profile = Reg.DataService.get(player)
	if not profile then
		return
	end
	if profile.worlds.unlocked[worldId] then
		local ok, err = Reg.EconomyService.travel(player, worldId)
		if not ok and err then
			Reg.Network.toast(player, err, "error")
		end
	else
		Reg.Network.push(player, "OpenPanel", { panel = "worlds", world = worldId })
	end
end

local function applyLighting()
	Lighting.Ambient = Color3.fromRGB(110, 110, 120)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 160)
	Lighting.Brightness = 2.4
	Lighting.ClockTime = 14
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.6
	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local a = Instance.new("Atmosphere")
		a.Density = 0.25
		a.Haze = 0.6
		a.Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("Sky") then
		local sky = Instance.new("Sky")
		sky.Parent = Lighting
	end
	if not Lighting:FindFirstChild("Bloom") then
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "Bloom"
		bloom.Intensity = 0.35
		bloom.Size = 20
		bloom.Threshold = 1.6
		bloom.Parent = Lighting
	end
	if not Lighting:FindFirstChild("Grade") then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "Grade"
		cc.Saturation = 0.12
		cc.Contrast = 0.05
		cc.Parent = Lighting
	end
end

function WorldService.Init(registry: any)
	Reg = registry
	Workspace.Gravity = 196.2
	applyLighting()
	local root = Workspace:FindFirstChild("World") or Instance.new("Folder")
	root.Name = "World"
	root.Parent = Workspace
	for _, w in ipairs(Worlds.List) do
		local ok, zoneOrErr = pcall(WorldBuilder.buildZone, w.index, root)
		if ok then
			zones[w.index] = zoneOrErr
		else
			warn("[WorldService] Welt " .. w.id .. " konnte nicht gebaut werden: " .. tostring(zoneOrErr))
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		portalDebounce[player] = nil
	end)
end

-- VIP-Lounge: nur mit VIP-Pass
local function enterVip(player: Player): (boolean, string?)
	if not Reg.MonetizationService.has(player, "vip") then
		Reg.Network.push(player, "OpenPanel", { panel = "shop", focus = "vip" })
		return false, "Die Lounge ist nur für VIPs"
	end
	local profile = Reg.DataService.get(player)
	local zone = zones[(Worlds.ById[profile.worlds.current] or Worlds.List[1]).index]
	if not zone then
		return false, "Lounge nicht gefunden"
	end
	for _, d in ipairs(zone.model:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("VipTarget") then
			Reg.SecurityService.teleport(player, d.CFrame)
			return true, nil
		end
	end
	return false, "Lounge nicht gefunden"
end

-- Wer ins Wasser fällt, wird zurück auf die eigene Insel gebracht. Im Terrain-Wasser schwimmt
-- man an der Oberfläche (Wurzel knapp über 0): Wer zwei Takte lang unter SwimLine bleibt, wird
-- ebenfalls gerettet; wer tiefer als FallLine sinkt (Lava, Wolken, Kosmos), sofort.
WorldService.SwimLine = 1.5
WorldService.FallLine = -6
local swimming: { [Player]: number } = {}

local function rescueLoop()
	while true do
		task.wait(1)
		for _, player in ipairs(Players:GetPlayers()) do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local y = if root then root.CFrame.Position.Y else math.huge
			if y < WorldService.SwimLine then
				swimming[player] = (swimming[player] or 0) + 1
			else
				swimming[player] = nil
			end
			if y < WorldService.FallLine or (swimming[player] or 0) >= 2 then
				swimming[player] = nil
				Reg.IslandService.spawnAtHome(player)
				Reg.Network.push(player, "Splash", {})
			end
		end
		for player in pairs(swimming) do
			if player.Parent == nil then
				swimming[player] = nil
			end
		end
	end
end

function WorldService.Start()
	Reg.Network.handle("EnterVip", { args = {}, rate = 1 }, enterVip)
	task.spawn(rescueLoop)
	for _, zone in pairs(zones) do
		for worldId, pad in pairs(zone.portals) do
			pad.Touched:Connect(function(hit)
				local char = hit:FindFirstAncestorOfClass("Model")
				local player = char and Players:GetPlayerFromCharacter(char)
				if player then
					onPortal(player, worldId)
				end
			end)
		end
	end
end

return WorldService
