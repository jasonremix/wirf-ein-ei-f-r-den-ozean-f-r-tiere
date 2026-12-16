--!strict
-- Eiermodelle (Schale mit Tupfen) inkl. Ei-Skins (Gold, Diamant, Galaxie, Regenbogen).
-- Ursprung = Mitte der Schale (Primärteil "Shell").

local Config = script.Parent.Parent.Config
local Eggs = require(Config.Eggs)
local Cosmetics = require(Config.Cosmetics)
local Util = require(script.Parent.Util)

local EggModels = {}

local RAINBOW = {
	Color3.fromRGB(255, 90, 90),
	Color3.fromRGB(255, 200, 60),
	Color3.fromRGB(90, 230, 110),
	Color3.fromRGB(80, 180, 255),
	Color3.fromRGB(190, 110, 255),
	Color3.fromRGB(255, 120, 200),
}

-- Punkte auf der Oberfläche eines Ellipsoids (deterministisch)
local SPOTS = {
	{ 0.0, 0.55, 0.9 },
	{ 1.6, 0.2, 0.8 },
	{ 3.1, 0.7, 0.75 },
	{ 4.4, 0.1, 0.85 },
	{ 5.5, 0.6, 0.7 },
	{ 0.9, -0.35, 0.7 },
	{ 2.4, -0.25, 0.8 },
	{ 3.9, -0.4, 0.65 },
	{ 5.2, -0.2, 0.75 },
	{ 0.4, 1.05, 0.55 },
}

function EggModels.build(eggId: string, skinId: string?, size: number?): Model
	local egg = Eggs.ById[eggId] or Eggs.ById[Eggs.DefaultEgg]
	local k = size or 1
	local model = Instance.new("Model")
	model.Name = "Egg_" .. egg.id
	local w, h = 2 * k, 2.6 * k
	local shellColor = Util.color(egg.color)
	local spotColor = Util.color(egg.spots)
	local material = Enum.Material.SmoothPlastic
	local transparency = 0
	local reflectance = 0
	local skin = skinId and Cosmetics.ById[skinId]
	local rainbow = false
	local fx: string? = nil
	if skin and skin.id ~= "skin_normal" then
		if skin.id == "skin_gold" then
			shellColor = Util.color(skin.color)
			spotColor = Color3.fromRGB(255, 240, 170)
			material = Enum.Material.Foil
			reflectance = 0.2
			fx = "sparkle"
		elseif skin.id == "skin_diamant" then
			shellColor = Util.color(skin.color)
			spotColor = Color3.fromRGB(255, 255, 255)
			material = Enum.Material.Glass
			transparency = 0.15
			reflectance = 0.25
			fx = "sparkle"
		elseif skin.id == "skin_galaxie" then
			shellColor = Util.color(skin.color)
			spotColor = Util.color(skin.color2)
			fx = "stars"
		elseif skin.id == "skin_regenbogen" then
			rainbow = true
			fx = "rainbow"
		else
			shellColor = Util.color(skin.color)
			spotColor = Util.color(skin.color2 or egg.spots)
		end
	end
	local shell = Util.part(model, {
		name = "Shell",
		shape = "ellipsoid",
		size = Vector3.new(w, h, w),
		cf = CFrame.new(),
		color = shellColor,
		material = material,
		transparency = transparency,
		reflectance = reflectance,
	})
	model.PrimaryPart = shell
	for i, sp in ipairs(SPOTS) do
		local a, y, r = sp[1], sp[2], sp[3]
		local yy = y * h * 0.42
		local ring = math.sqrt(math.max(0, 1 - (yy / (h / 2)) ^ 2)) * (w / 2)
		local pos = Vector3.new(math.cos(a) * ring, yy, math.sin(a) * ring)
		local normal = Vector3.new(pos.X / (w / 2) ^ 2, pos.Y / (h / 2) ^ 2, pos.Z / (w / 2) ^ 2).Unit
		local spotSize = 0.55 * k * r
		local c = if rainbow then RAINBOW[(i % #RAINBOW) + 1] else spotColor
		local p = Util.part(model, {
			name = "Spot",
			shape = "ellipsoid",
			size = Vector3.new(spotSize, spotSize, spotSize * 0.3),
			cf = CFrame.lookAt(pos + normal * spotSize * 0.08, pos + normal * 2),
			color = c,
			material = if skin and skin.id == "skin_galaxie" then Enum.Material.Neon else material,
			shadow = false,
		})
		p.Transparency = transparency
	end
	if fx then
		Util.particles(shell, fx, spotColor, 0.6)
	end
	if egg.world == "event" or egg.currency == "tokens" then
		Util.light(shell, spotColor, 6 * k, 0.8)
	end
	model:SetAttribute("EggId", egg.id)
	return model
end

return EggModels
