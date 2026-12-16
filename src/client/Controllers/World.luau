--!strict
-- Welt-Controller: erkennt die Welt, in der sich der Spieler befindet (Zonen entlang der X-Achse),
-- blendet Atmosphäre/Licht/Musik passend über, animiert Inseltiere und drehende Deko-Teile
-- (nur in der Nähe, gedrosselt) und setzt die Grafikeinstellung "Wenig Grafik" um.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared.Config.Worlds)
local WorldLooks = require(Shared.Config.WorldLooks)
local Layout = require(Shared.Logic.Layout)
local Util = require(Shared.Visual.Util)
local AnimalRig = require(Shared.Visual.AnimalRig)

local Client = script.Parent.Parent
local State = require(Client.Core.State)
local Sound = require(Client.Core.Sound)

local LocalPlayer = Players.LocalPlayer

local World = {}
World.current = nil :: string?
World.lowGraphics = false

local ANIM_RANGE = 140
local zoneTimer = 0
local scanTimer = 10 -- sofort beim ersten Takt scannen
local clock = 0
type Living = { base: CFrame, rig: AnimalRig.Rig }
local animals: { [Model]: Living } = setmetatable({}, { __mode = "k" }) :: any
local DETAIL_RANGE = 70 -- näher dran: Flügel, Schwanz, Ohren und Blinzeln
local spinners: { [BasePart]: CFrame } = setmetatable({}, { __mode = "k" }) :: any
local foam: { [BasePart]: number } = setmetatable({}, { __mode = "k" }) :: any
local FOAM_RANGE = 260
local foamTimer = 0

local function ensure(className: string, name: string): any
	local inst = Lighting:FindFirstChild(name)
	if not inst then
		inst = Instance.new(className)
		inst.Name = name
		inst.Parent = Lighting
	end
	return inst
end

local function tween(inst: Instance, goals: { [string]: any }, time: number)
	TweenService:Create(inst, TweenInfo.new(time, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), goals):Play()
end

-- Atmosphere einer Welt anwenden (weich überblendet)
function World.apply(worldId: string, instant: boolean?)
	local w = Worlds.ById[worldId]
	if not w then
		return
	end
	World.current = worldId
	local a = w.atmosphere
	local t = if instant then 0 else 2.5
	tween(Lighting, {
		ClockTime = a.clockTime,
		Brightness = a.brightness,
		Ambient = Util.color(a.ambient),
		OutdoorAmbient = Util.color(a.outdoorAmbient),
		FogColor = Util.color(a.fogColor),
		FogEnd = a.fogEnd,
	}, t)
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmo then
		atmo = Instance.new("Atmosphere")
		atmo.Parent = Lighting
	end
	tween(atmo :: Atmosphere, {
		Density = if World.lowGraphics then a.density * 0.6 else a.density,
		Haze = a.haze,
		Color = Util.color(a.atmosphereColor),
		Decay = Util.color(a.decay),
	}, t)
	local grade = ensure("ColorCorrectionEffect", "Grade") :: ColorCorrectionEffect
	tween(grade, { TintColor = Util.color(a.tint), Saturation = a.saturation, Contrast = a.contrast }, t)
	local bloom = ensure("BloomEffect", "Bloom") :: BloomEffect
	tween(bloom, { Intensity = a.bloom }, t)
	World.applyLook(worldId, t)
	Sound.setWorld(worldId)
end

local function terrain(): Terrain?
	local t = Workspace:FindFirstChildOfClass("Terrain")
	return t
end

-- Wasser, Wolken und Sonnenstrahlen aus WorldLooks (Terrain-Wasser gibt es nur in Wasserwelten,
-- die Einstellungen gelten aber global und werden deshalb beim Weltwechsel umgestellt)
function World.applyLook(worldId: string, t: number)
	local look = WorldLooks[worldId]
	if not look then
		return
	end
	local ter = terrain()
	if ter then
		local wa = look.water
		if wa then
			tween(ter, {
				WaterColor = Util.color(wa.color),
				WaterTransparency = wa.transparency,
				WaterReflectance = wa.reflectance,
				WaterWaveSize = if World.lowGraphics then wa.waveSize * 0.5 else wa.waveSize,
				WaterWaveSpeed = wa.waveSpeed,
			}, t)
		end
		local clouds = ter:FindFirstChildOfClass("Clouds")
		if not clouds then
			clouds = Instance.new("Clouds")
			clouds.Parent = ter
		end
		local c = look.clouds
		local cl = clouds :: Clouds
		cl.Enabled = c.cover > 0 and not World.lowGraphics
		tween(cl, { Cover = c.cover, Density = c.density, Color = Util.color(c.color) }, t)
	end
	local rays = ensure("SunRaysEffect", "Rays") :: SunRaysEffect
	rays.Enabled = look.sunRays > 0 and not World.lowGraphics
	tween(rays, { Intensity = look.sunRays, Spread = 0.6 }, t)
end

-- "Wenig Grafik": Schatten, Bloom und Partikel der Umgebung aus
function World.setLowGraphics(low: boolean)
	if World.lowGraphics == low then
		return
	end
	World.lowGraphics = low
	Lighting.GlobalShadows = not low
	local bloom = Lighting:FindFirstChild("Bloom")
	if bloom and bloom:IsA("BloomEffect") then
		bloom.Enabled = not low
	end
	-- Gischt wieder auf Grundwert, solange sie nicht animiert wird
	if low then
		for part, base in pairs(foam) do
			part.Transparency = base
		end
	end
	local root = Workspace:FindFirstChild("World")
	if root then
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("ParticleEmitter") then
				d.Enabled = not low
			end
		end
	end
	if World.current then
		World.apply(World.current, true)
	end
end

local function rootPosition(): Vector3?
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.CFrame.Position
	end
	return nil
end

-- Welt am Standort bestimmen (Fallback: Profil)
function World.worldAt(pos: Vector3?): string
	if pos then
		local w = Worlds.List[Layout.worldIndexAt(pos.X)]
		if w then
			return w.id
		end
	end
	return if State.data then State.data.worlds.current else Worlds.First
end

local function scan()
	for _, inst in ipairs(CollectionService:GetTagged("IslandAnimal")) do
		if inst:IsA("Model") and inst.Parent and animals[inst] == nil then
			animals[inst] = { base = inst:GetPivot(), rig = AnimalRig.new(inst) }
		end
	end
	local islands = Workspace:FindFirstChild("Islands")
	if islands then
		for _, island in ipairs(islands:GetChildren()) do
			local items = island:FindFirstChild("Items")
			if items then
				for _, m in ipairs(items:GetChildren()) do
					local target = m:GetAttribute("Rotate")
					if type(target) == "string" then
						local part = m:FindFirstChild(target, true)
						if part and part:IsA("BasePart") and spinners[part] == nil then
							spinners[part] = part.CFrame
						end
					end
				end
			end
		end
	end
	for _, inst in ipairs(CollectionService:GetTagged("Foam")) do
		if inst:IsA("BasePart") and foam[inst] == nil then
			foam[inst] = inst.Transparency
		end
	end
end

-- Gischt am Strand "atmet" (nur in der Nähe, 15 Mal pro Sekunde)
local function pulseFoam(me: Vector3)
	for part, base in pairs(foam) do
		if part.Parent == nil then
			foam[part] = nil
		else
			local pos = part.CFrame.Position
			if math.abs(pos.X - me.X) < FOAM_RANGE and math.abs(pos.Z - me.Z) < FOAM_RANGE then
				local wave = math.sin(clock * 1.6 + pos.X * 0.21 + pos.Z * 0.17)
				part.Transparency = math.clamp(base + 0.22 + wave * 0.22, 0, 0.95)
			end
		end
	end
end

function World._tick(dt: number)
	clock += dt
	zoneTimer += dt
	if zoneTimer >= 0.5 then
		zoneTimer = 0
		local id = World.worldAt(rootPosition())
		if id ~= World.current then
			World.apply(id, World.current == nil)
		end
	end
	scanTimer += dt
	if scanTimer >= 1.5 then
		scanTimer = 0
		scan()
	end
	if World.lowGraphics then
		return
	end
	local me = rootPosition()
	if not me then
		return
	end
	foamTimer += dt
	if foamTimer >= 1 / 15 then
		foamTimer = 0
		pulseFoam(me)
	end
	for model, living in pairs(animals) do
		if model.Parent == nil then
			animals[model] = nil
		else
			local dist = (living.base.Position - me).Magnitude
			if dist < ANIM_RANGE then
				living.rig:update(living.base, clock, false, dist < DETAIL_RANGE)
			end
		end
	end
	for part, base in pairs(spinners) do
		if part.Parent == nil then
			spinners[part] = nil
		elseif (base.Position - me).Magnitude < ANIM_RANGE * 2 then
			part.CFrame = base * CFrame.Angles(0, clock * 0.8, 0)
		end
	end
end

function World.counts(): (number, number)
	local a, s = 0, 0
	for _ in pairs(animals) do
		a += 1
	end
	for _ in pairs(spinners) do
		s += 1
	end
	return a, s
end

function World.init()
	State.watch({ "settings" }, function()
		local st = State.data.settings
		Sound.applySettings(st)
		World.setLowGraphics(st.lowGraphics == true)
	end)
	RunService.Heartbeat:Connect(World._tick)
	-- Streaming lädt Umgebung nach: auch nachgeladene Partikel bei "Wenig Grafik" aus
	Workspace.DescendantAdded:Connect(function(d: Instance)
		if World.lowGraphics and d:IsA("ParticleEmitter") then
			local root = Workspace:FindFirstChild("World")
			if root and d:IsDescendantOf(root) then
				d.Enabled = false
			end
		end
	end)
end

return World
