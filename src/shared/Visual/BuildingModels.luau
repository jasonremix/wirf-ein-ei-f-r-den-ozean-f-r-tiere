--!strict
-- Gebäude der Tycoon-Insel: Tierstation, Eier-Labor, Futterhaus, Schatzhaus, Tierheim,
-- Leuchtturm und Gästehaus. Höhere Stufen bekommen sichtbare Verzierungen.
-- Ursprung = Bodenmitte, Vorderseite = -Z. Grundfläche = size * cellSize (quadratisch).
-- Markierungen: "AnimalSpot" (Station), "Output" (Labor), "Sign" (Schild für Beschriftungen).

local Config = script.Parent.Parent.Config
local Buildings = require(Config.Buildings)
local Util = require(script.Parent.Util)

local BuildingModels = {}

local WOOD = Color3.fromRGB(150, 105, 60)
local DARK = Color3.fromRGB(70, 50, 35)
local GOLD = Color3.fromRGB(255, 205, 60)
local GLASS = Color3.fromRGB(200, 235, 255)
local GRASS = Color3.fromRGB(110, 190, 80)

local function p(
	parent: Instance,
	name: string,
	shape: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): BasePart
	return Util.part(parent, {
		name = name,
		shape = shape,
		size = size,
		cf = cf,
		color = color,
		material = material,
		collide = name == "Wall" or name == "Floor",
	})
end

-- Haus mit Satteldach (First entlang X)
local function house(m: Model, cf: CFrame, w: number, d: number, h: number, wall: Color3, roof: Color3, roofH: number?)
	local rh = roofH or h * 0.55
	p(m, "Wall", "block", Vector3.new(w, h, d), cf * CFrame.new(0, h / 2, 0), wall, Enum.Material.SmoothPlastic)
	p(
		m,
		"Door",
		"block",
		Vector3.new(w * 0.2, h * 0.58, 0.25),
		cf * CFrame.new(0, h * 0.29, -d / 2 - 0.1),
		DARK,
		Enum.Material.Wood
	)
	for _, sx in ipairs({ -1, 1 }) do
		local win = p(
			m,
			"Window",
			"block",
			Vector3.new(w * 0.18, h * 0.24, 0.2),
			cf * CFrame.new(sx * w * 0.3, h * 0.6, -d / 2 - 0.08),
			GLASS,
			Enum.Material.Glass
		)
		win.Transparency = 0.2
		p(
			m,
			"Frame",
			"block",
			Vector3.new(w * 0.21, h * 0.04, 0.24),
			cf * CFrame.new(sx * w * 0.3, h * 0.47, -d / 2 - 0.1),
			Color3.new(1, 1, 1)
		)
	end
	p(
		m,
		"Roof",
		"wedge",
		Vector3.new(w + 0.8, rh, d / 2 + 0.4),
		cf * CFrame.new(0, h + rh / 2, -d / 4 - 0.2),
		roof,
		Enum.Material.SmoothPlastic
	)
	p(
		m,
		"Roof",
		"wedge",
		Vector3.new(w + 0.8, rh, d / 2 + 0.4),
		cf * CFrame.new(0, h + rh / 2, d / 4 + 0.2) * CFrame.Angles(0, math.pi, 0),
		roof,
		Enum.Material.SmoothPlastic
	)
	return h + rh
end

local function sign(m: Model, cf: CFrame, color: Color3)
	p(m, "SignPost", "block", Vector3.new(0.35, 3.2, 0.35), cf * CFrame.new(0, 1.6, 0), WOOD, Enum.Material.Wood)
	local board =
		p(m, "Sign", "block", Vector3.new(2.8, 1.4, 0.3), cf * CFrame.new(0, 3.2, 0), color, Enum.Material.Wood)
	return board
end

local function floor(m: Model, f: number, color: Color3, material: Enum.Material)
	p(m, "Floor", "block", Vector3.new(f - 0.6, 0.4, f - 0.6), CFrame.new(0, 0.2, 0), color, material)
end

-- Verzierungen je Stufe (für einzigartige Gebäude)
local function levelDecor(m: Model, top: Vector3, level: number, accent: Color3)
	if level >= 5 then
		p(
			m,
			"FlagPole",
			"cylinder",
			Vector3.new(3.5, 0.2, 0.2),
			CFrame.new(top + Vector3.new(0, 1.75, 0)) * Util.vcyl(),
			Color3.fromRGB(220, 220, 220),
			Enum.Material.Metal
		)
		p(
			m,
			"Flag",
			"block",
			Vector3.new(0.1, 1.1, 1.8),
			CFrame.new(top + Vector3.new(0, 3, 0.95)),
			accent,
			Enum.Material.Fabric
		)
	end
	if level >= 10 then
		local star = p(
			m,
			"Star",
			"ball",
			Vector3.new(0.8, 0.8, 0.8),
			CFrame.new(top + Vector3.new(0, 3.8, 0)),
			GOLD,
			Enum.Material.Neon
		)
		Util.light(star, GOLD, 10, 1)
	end
	if level >= 15 then
		Util.particles(m:FindFirstChild("Wall") or m.PrimaryPart :: Instance, "sparkle", GOLD, 0.8)
	end
end

local Builders: { [string]: (m: Model, f: number, level: number, b: any) -> () } = {}

Builders.station = function(m, f, level, b)
	floor(m, f, GRASS, Enum.Material.Grass)
	local half = f / 2 - 0.5
	local postColor = if level >= 6 then GOLD else WOOD
	local postMat = if level >= 6 then Enum.Material.Foil else Enum.Material.Wood
	-- Zaun (vorne mit Öffnung)
	local corners = {
		Vector3.new(-half, 0, -half),
		Vector3.new(half, 0, -half),
		Vector3.new(half, 0, half),
		Vector3.new(-half, 0, half),
	}
	for _, c in ipairs(corners) do
		p(m, "Post", "block", Vector3.new(0.5, 2.2, 0.5), CFrame.new(c + Vector3.new(0, 1.1, 0)), postColor, postMat)
		if level >= 6 then
			p(
				m,
				"PostCap",
				"ball",
				Vector3.new(0.6, 0.6, 0.6),
				CFrame.new(c + Vector3.new(0, 2.35, 0)),
				GOLD,
				Enum.Material.Neon
			)
		end
	end
	for _, y in ipairs({ 0.8, 1.7 }) do
		p(m, "Rail", "block", Vector3.new(0.25, 0.25, f - 1), CFrame.new(-half, y, 0), WOOD, Enum.Material.Wood)
		p(m, "Rail", "block", Vector3.new(0.25, 0.25, f - 1), CFrame.new(half, y, 0), WOOD, Enum.Material.Wood)
		p(m, "Rail", "block", Vector3.new(f - 1, 0.25, 0.25), CFrame.new(0, y, half), WOOD, Enum.Material.Wood)
		for _, sx in ipairs({ -1, 1 }) do
			p(
				m,
				"Rail",
				"block",
				Vector3.new(f * 0.3, 0.25, 0.25),
				CFrame.new(sx * (half - f * 0.15), y, -half),
				WOOD,
				Enum.Material.Wood
			)
		end
	end
	-- kleine Hütte hinten rechts
	house(m, CFrame.new(half - 2.2, 0.4, half - 1.9), 3.2, 2.8, 2.3, Util.color(b.color), Util.color(b.roof), 1.3)
	-- Futtertrog
	p(
		m,
		"Trough",
		"block",
		Vector3.new(2.2, 0.6, 0.9),
		CFrame.new(-half + 1.8, 0.7, half - 1.2),
		DARK,
		Enum.Material.Wood
	)
	p(
		m,
		"Food",
		"block",
		Vector3.new(1.9, 0.2, 0.6),
		CFrame.new(-half + 1.8, 1.05, half - 1.2),
		Color3.fromRGB(240, 190, 70),
		Enum.Material.Sand
	)
	if level >= 3 then
		for i = 0, 3 do
			p(
				m,
				"Flower",
				"ball",
				Vector3.new(0.45, 0.45, 0.45),
				CFrame.new(-half + 0.8 + i * 0.6, 0.6, -half + 0.9),
				if i % 2 == 0 then Color3.fromRGB(255, 120, 180) else Color3.fromRGB(255, 230, 90)
			)
		end
	end
	if level >= 10 then
		local lamp = p(
			m,
			"Lamp",
			"ball",
			Vector3.new(0.7, 0.7, 0.7),
			CFrame.new(half - 0.1, 3, -half + 0.1),
			GOLD,
			Enum.Material.Neon
		)
		Util.light(lamp, GOLD, 12, 1)
		Util.particles(lamp, "sparkle", GOLD, 0.5)
	end
	local spot = p(m, "AnimalSpot", "block", Vector3.new(1, 0.2, 1), CFrame.new(-0.6, 0.4, -0.4), Color3.new(1, 1, 1))
	spot.Transparency = 1
	sign(m, CFrame.new(-half + 0.2, 0.4, -half - 0.4), Util.color(b.roof))
end

Builders.lab = function(m, f, level, b)
	floor(m, f, Color3.fromRGB(200, 205, 215), Enum.Material.Concrete)
	local w, d, h = f * 0.62, f * 0.5, 6
	p(
		m,
		"Wall",
		"block",
		Vector3.new(w, h, d),
		CFrame.new(0, h / 2 + 0.4, 1),
		Util.color(b.color),
		Enum.Material.SmoothPlastic
	)
	p(
		m,
		"Door",
		"block",
		Vector3.new(2.4, 3.6, 0.25),
		CFrame.new(0, 2.2, 1 - d / 2 - 0.1),
		Color3.fromRGB(60, 140, 220),
		Enum.Material.Glass
	)
	local dome = p(
		m,
		"Dome",
		"ellipsoid",
		Vector3.new(w * 0.7, 5, d * 0.85),
		CFrame.new(0, h + 0.4, 1),
		GLASS,
		Enum.Material.Glass
	)
	dome.Transparency = 0.35
	local core =
		p(m, "Core", "ball", Vector3.new(2, 2, 2), CFrame.new(0, h + 1.2, 1), Util.color(b.roof), Enum.Material.Neon)
	Util.light(core, Util.color(b.roof), 14, 1.2)
	Util.particles(dome, "bubbles", Color3.fromRGB(150, 255, 200), 0.6)
	local flaskColors = { Color3.fromRGB(90, 255, 140), Color3.fromRGB(255, 90, 200), Color3.fromRGB(90, 200, 255) }
	for i, sx in ipairs({ -1, 1 }) do
		local x = sx * (w / 2 + 1.3)
		p(
			m,
			"Tank",
			"cylinder",
			Vector3.new(4.5, 2, 2),
			CFrame.new(x, 2.65, 1) * Util.vcyl(),
			GLASS,
			Enum.Material.Glass
		).Transparency =
			0.4
		p(
			m,
			"Liquid",
			"cylinder",
			Vector3.new(3.2, 1.6, 1.6),
			CFrame.new(x, 2.0, 1) * Util.vcyl(),
			flaskColors[i],
			Enum.Material.Neon
		)
		p(
			m,
			"TankCap",
			"cylinder",
			Vector3.new(0.4, 2.2, 2.2),
			CFrame.new(x, 5, 1) * Util.vcyl(),
			Color3.fromRGB(150, 150, 160),
			Enum.Material.Metal
		)
	end
	local out = p(
		m,
		"Output",
		"cylinder",
		Vector3.new(0.4, 4, 4),
		CFrame.new(f * 0.25, 0.6, -f / 2 + 2.4) * Util.vcyl(),
		Color3.fromRGB(240, 240, 250),
		Enum.Material.SmoothPlastic
	)
	out.Name = "Output"
	sign(m, CFrame.new(-f / 2 + 1.4, 0.4, -f / 2 + 1.2), Util.color(b.roof))
	levelDecor(m, Vector3.new(w / 2 - 1, h + 0.4, 1 + d / 2 - 1), level, Util.color(b.roof))
end

Builders.feed = function(m, f, level, b)
	floor(m, f, Color3.fromRGB(190, 160, 110), Enum.Material.Ground)
	local top =
		house(m, CFrame.new(0, 0.4, 1.5), f * 0.62, f * 0.5, 5.5, Util.color("#C0392B"), Util.color(b.roof), 3.2)
	-- großes Karotten-Schild
	local base = Vector3.new(-f / 2 + 2.2, 0.4, -f / 2 + 2.2)
	for i, w in ipairs({ 1.6, 1.3, 1.0, 0.65, 0.35 }) do
		p(
			m,
			"Carrot",
			"cylinder",
			Vector3.new(0.9, w, w),
			CFrame.new(base + Vector3.new(0, 0.45 + (5 - i) * 0.85, 0)) * Util.vcyl(),
			Color3.fromRGB(255, 140, 30),
			Enum.Material.SmoothPlastic
		)
	end
	for i = 0, 2 do
		p(
			m,
			"Leaf",
			"ellipsoid",
			Vector3.new(0.35, 1.6, 0.6),
			CFrame.new(base + Vector3.new((i - 1) * 0.35, 5.1, 0)) * CFrame.Angles(0, 0, (i - 1) * 0.4),
			Color3.fromRGB(70, 180, 60),
			Enum.Material.Grass
		)
	end
	for i = 0, 1 do
		p(
			m,
			"Hay",
			"block",
			Vector3.new(2.4, 1.4, 1.6),
			CFrame.new(f / 2 - 2.2, 1.1 + i * 1.4, -f / 2 + 2 + i * 0.3),
			Color3.fromRGB(235, 200, 90),
			Enum.Material.Sand
		)
	end
	sign(m, CFrame.new(0, 0.4, -f / 2 + 1.0), Util.color(b.color))
	levelDecor(m, Vector3.new(0, 0.4 + top, 1.5), level, Util.color(b.color))
end

Builders.bank = function(m, f, level, b)
	floor(m, f, Color3.fromRGB(225, 220, 205), Enum.Material.Marble)
	local w, d, h = f * 0.66, f * 0.5, 6.5
	p(
		m,
		"Wall",
		"block",
		Vector3.new(w, h, d),
		CFrame.new(0, h / 2 + 0.4, 1.5),
		Color3.fromRGB(240, 235, 220),
		Enum.Material.Marble
	)
	p(
		m,
		"Step",
		"block",
		Vector3.new(w + 1, 0.6, 2.2),
		CFrame.new(0, 0.7, 1.5 - d / 2 - 1),
		Color3.fromRGB(215, 210, 195),
		Enum.Material.Marble
	)
	for i = 0, 3 do
		p(
			m,
			"Column",
			"cylinder",
			Vector3.new(h, 1, 1),
			CFrame.new(-w / 2 + 1 + i * (w - 2) / 3, h / 2 + 0.4, 1.5 - d / 2 - 1.2) * Util.vcyl(),
			Color3.fromRGB(250, 248, 240),
			Enum.Material.Marble
		)
	end
	p(
		m,
		"Roof",
		"block",
		Vector3.new(w + 1, 0.8, d + 2.4),
		CFrame.new(0, h + 0.8, 0.3),
		Util.color(b.roof),
		Enum.Material.Foil
	)
	p(
		m,
		"Pediment",
		"wedge",
		Vector3.new(w + 1, 2.4, 1.6),
		CFrame.new(0, h + 2.4, 1.5 - d / 2 - 0.4),
		Util.color(b.roof),
		Enum.Material.Foil
	)
	local coin = p(
		m,
		"Coin",
		"cylinder",
		Vector3.new(0.5, 3, 3),
		CFrame.new(0, h + 4.6, 1.5) * CFrame.Angles(0, math.pi / 2, 0),
		GOLD,
		Enum.Material.Neon
	)
	Util.light(coin, GOLD, 12, 1)
	p(
		m,
		"VaultDoor",
		"cylinder",
		Vector3.new(0.4, 3.4, 3.4),
		CFrame.new(0, 2.4, 1.5 - d / 2 - 0.15) * CFrame.Angles(0, math.pi / 2, 0),
		Color3.fromRGB(150, 150, 160),
		Enum.Material.DiamondPlate
	)
	for i = 0, 2 do
		p(
			m,
			"Gold",
			"ellipsoid",
			Vector3.new(2.2 - i * 0.5, 1 - i * 0.2, 1.8 - i * 0.4),
			CFrame.new(f / 2 - 2.2, 0.8 + i * 0.6, -f / 2 + 2.2),
			GOLD,
			Enum.Material.Foil
		)
	end
	sign(m, CFrame.new(-f / 2 + 1.4, 0.4, -f / 2 + 1.2), GOLD)
	levelDecor(m, Vector3.new(w / 2 - 1, h + 1.2, 1.5), level, Util.color(b.roof))
end

Builders.shelter = function(m, f, level, b)
	floor(m, f, GRASS, Enum.Material.Grass)
	local top = house(m, CFrame.new(1, 0.4, 1.5), f * 0.55, f * 0.48, 5.5, Util.color(b.color), Util.color(b.roof), 3)
	-- Pfotenabdruck an der Fassade
	local front = 1.5 - f * 0.24 - 0.2
	local pawC = Color3.fromRGB(255, 255, 255)
	p(m, "Paw", "ellipsoid", Vector3.new(1.1, 0.9, 0.2), CFrame.new(1 + f * 0.12, 4.2, front), pawC)
	for i = -1, 1 do
		p(
			m,
			"Toe",
			"ball",
			Vector3.new(0.4, 0.4, 0.2),
			CFrame.new(1 + f * 0.12 + i * 0.45, 4.95 - math.abs(i) * 0.15, front),
			pawC
		)
	end
	-- Hundehütte
	house(
		m,
		CFrame.new(-f / 2 + 2.4, 0.4, -f / 2 + 2.6),
		2.8,
		2.6,
		1.9,
		Color3.fromRGB(200, 120, 70),
		Util.color(b.roof),
		1.2
	)
	p(
		m,
		"Bowl",
		"cylinder",
		Vector3.new(0.4, 1.1, 1.1),
		CFrame.new(-f / 2 + 4.6, 0.6, -f / 2 + 1.6) * Util.vcyl(),
		Util.color(b.roof)
	)
	sign(m, CFrame.new(f / 2 - 1.4, 0.4, -f / 2 + 1.2), Util.color(b.roof))
	levelDecor(m, Vector3.new(1, 0.4 + top, 1.5), level, Util.color(b.roof))
end

Builders.lighthouse = function(m, f, level, b)
	floor(m, f, Color3.fromRGB(170, 170, 165), Enum.Material.Cobblestone)
	p(
		m,
		"Base",
		"cylinder",
		Vector3.new(1.6, 9, 9),
		CFrame.new(0, 1.2, 0) * Util.vcyl(),
		Color3.fromRGB(150, 150, 145),
		Enum.Material.Cobblestone
	)
	local y = 2
	for i = 0, 5 do
		local dia = 6.4 - i * 0.35
		local c = if i % 2 == 0 then Util.color(b.color) else Util.color(b.roof)
		p(
			m,
			"Tower",
			"cylinder",
			Vector3.new(3, dia, dia),
			CFrame.new(0, y + 1.5, 0) * Util.vcyl(),
			c,
			Enum.Material.SmoothPlastic
		)
		y += 3
	end
	p(
		m,
		"Gallery",
		"cylinder",
		Vector3.new(0.6, 6.6, 6.6),
		CFrame.new(0, y + 0.3, 0) * Util.vcyl(),
		Color3.fromRGB(50, 50, 55),
		Enum.Material.Metal
	)
	local glass = p(
		m,
		"LampRoom",
		"cylinder",
		Vector3.new(3, 3.6, 3.6),
		CFrame.new(0, y + 2.1, 0) * Util.vcyl(),
		GLASS,
		Enum.Material.Glass
	)
	glass.Transparency = 0.45
	local lamp = p(
		m,
		"Lamp",
		"ball",
		Vector3.new(2, 2, 2),
		CFrame.new(0, y + 2.1, 0),
		Color3.fromRGB(255, 240, 160),
		Enum.Material.Neon
	)
	Util.light(lamp, Color3.fromRGB(255, 240, 180), 40, 2)
	local beam = Instance.new("SpotLight")
	beam.Name = "Beam"
	beam.Range = 60
	beam.Angle = 40
	beam.Brightness = 3
	beam.Face = Enum.NormalId.Front
	beam.Color = Color3.fromRGB(255, 245, 200)
	beam.Parent = lamp
	m:SetAttribute("Rotate", "Lamp")
	p(
		m,
		"Cap",
		"cylinder",
		Vector3.new(1.2, 4, 4),
		CFrame.new(0, y + 4.2, 0) * Util.vcyl(),
		Util.color(b.roof),
		Enum.Material.SmoothPlastic
	)
	p(
		m,
		"Tip",
		"ball",
		Vector3.new(1, 1, 1),
		CFrame.new(0, y + 5.1, 0),
		Util.color(b.roof),
		Enum.Material.SmoothPlastic
	)
	sign(m, CFrame.new(-f / 2 + 1, 0.4, -f / 2 + 0.6), Util.color(b.roof))
	levelDecor(m, Vector3.new(2.6, y + 0.6, 0), level, Util.color(b.roof))
end

Builders.guesthouse = function(m, f, level, b)
	floor(m, f, Color3.fromRGB(215, 190, 150), Enum.Material.WoodPlanks)
	local w, d = f * 0.62, f * 0.48
	p(
		m,
		"Wall",
		"block",
		Vector3.new(w, 4.6, d),
		CFrame.new(0, 2.7, 1.5),
		Util.color(b.color),
		Enum.Material.SmoothPlastic
	)
	local top =
		house(m, CFrame.new(0, 5, 1.5), w - 1.6, d - 1.2, 4, Color3.fromRGB(250, 245, 235), Util.color(b.roof), 2.8)
	p(m, "Door", "block", Vector3.new(2, 3.2, 0.25), CFrame.new(0, 2, 1.5 - d / 2 - 0.1), DARK, Enum.Material.Wood)
	p(
		m,
		"Balcony",
		"block",
		Vector3.new(w - 1, 0.4, 1.6),
		CFrame.new(0, 5, 1.5 - d / 2 - 0.6),
		WOOD,
		Enum.Material.Wood
	)
	p(
		m,
		"BalconyRail",
		"block",
		Vector3.new(w - 1, 0.9, 0.2),
		CFrame.new(0, 5.6, 1.5 - d / 2 - 1.3),
		Color3.new(1, 1, 1)
	)
	for _, sx in ipairs({ -1, 1 }) do
		local win = p(
			m,
			"Window",
			"block",
			Vector3.new(1.6, 1.6, 0.2),
			CFrame.new(sx * w * 0.3, 2.9, 1.5 - d / 2 - 0.08),
			Color3.fromRGB(255, 240, 190),
			Enum.Material.Neon
		)
		win.Transparency = 0.3
	end
	p(m, "Bench", "block", Vector3.new(3, 0.4, 1), CFrame.new(f / 2 - 2.6, 1.1, -f / 2 + 1.6), WOOD, Enum.Material.Wood)
	sign(m, CFrame.new(-f / 2 + 1.4, 0.4, -f / 2 + 1.2), Util.color(b.roof))
	levelDecor(m, Vector3.new(0, 5 + top, 1.5), level, Util.color(b.roof))
end

function BuildingModels.build(buildingId: string, level: number, cellSize: number): Model
	local b = Buildings.ById[buildingId]
	local m = Instance.new("Model")
	m.Name = "Building_" .. buildingId
	local f = (if b then b.size else 2) * cellSize
	Util.root(m, CFrame.new(), Vector3.new(0.4, 0.4, 0.4))
	if b then
		local builder = Builders[buildingId]
		if builder then
			builder(m, f, math.max(1, level), b)
		end
	end
	m:SetAttribute("BuildingId", buildingId)
	m:SetAttribute("Level", level)
	m:SetAttribute("Footprint", f)
	return m
end

return BuildingModels
