--!strict
-- Landschafts-Requisiten der Welten (Palmen, Eisberge, Dschungelbäume, Vulkanfelsen,
-- Wolken, Kristalle, Asteroiden, Bojen) – auch von Dekorationen genutzt.
-- Ursprung = Bodenmitte.

local Util = require(script.Parent.Util)

local Props = {}

local function p(
	parent: Instance,
	name: string,
	shape: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): BasePart
	return Util.part(parent, { name = name, shape = shape, size = size, cf = cf, color = color, material = material })
end

local Builders: { [string]: (m: Model, k: number, v: number) -> () } = {}

-- v: Variante 0..1 für leichte Unterschiede
Builders.palm = function(m, k, v)
	local trunk = Color3.fromRGB(140, 95, 55)
	local leaf = Color3.fromRGB(60, 175, 70):Lerp(Color3.fromRGB(110, 200, 60), v)
	local h = (7 + v * 4) * k
	local lean = (v - 0.5) * 0.4
	local segs = 5
	for i = 0, segs - 1 do
		local t = (i + 0.5) / segs
		local cf = CFrame.new(math.sin(lean) * h * t * t, h * t, 0) * CFrame.Angles(0, 0, -lean * t)
		p(
			m,
			"Trunk",
			"cylinder",
			Vector3.new(h / segs + 0.2, (1.1 - t * 0.35) * k, (1.1 - t * 0.35) * k),
			cf * Util.vcyl(),
			trunk:Lerp(Color3.fromRGB(110, 75, 40), i % 2),
			Enum.Material.Wood
		)
	end
	local top = Vector3.new(math.sin(lean) * h, h, 0)
	for i = 0, 6 do
		local a = i / 7 * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local cf = CFrame.lookAt(
			top + dir * 2.3 * k + Vector3.new(0, -0.5 * k, 0),
			top + dir * 5 * k + Vector3.new(0, -2.2 * k, 0)
		)
		p(m, "Leaf", "ellipsoid", Vector3.new(1.6 * k, 0.25 * k, 5 * k), cf, leaf, Enum.Material.Grass)
	end
	for i = 0, 2 do
		p(
			m,
			"Coconut",
			"ball",
			Vector3.new(0.8, 0.8, 0.8) * k,
			CFrame.new(top + Vector3.new(math.cos(i * 2.1) * 0.6, -0.7, math.sin(i * 2.1) * 0.6) * k),
			Color3.fromRGB(110, 70, 35)
		)
	end
end

Builders.iceberg = function(m, k, v)
	local ice = Color3.fromRGB(215, 240, 255)
	local blue = Color3.fromRGB(150, 210, 245)
	p(
		m,
		"Ice",
		"wedge",
		Vector3.new(8, 9 + v * 5, 7) * k,
		CFrame.new(0, (4.5 + v * 2.5) * k, 0) * CFrame.Angles(0, v * 6, 0),
		ice,
		Enum.Material.Ice
	)
	p(
		m,
		"Ice",
		"wedge",
		Vector3.new(6, 6, 6) * k,
		CFrame.new(2.5 * k, 3 * k, 2 * k) * CFrame.Angles(0, math.pi + v * 3, 0),
		blue,
		Enum.Material.Glacier
	)
	p(m, "Ice", "block", Vector3.new(10, 2, 9) * k, CFrame.new(0, 1 * k, 0), ice, Enum.Material.Glacier)
	p(
		m,
		"Snow",
		"ellipsoid",
		Vector3.new(6, 1.5, 5) * k,
		CFrame.new(-1.5 * k, 2.2 * k, -1 * k),
		Color3.fromRGB(250, 252, 255),
		Enum.Material.Snow
	)
end

Builders.pine = function(m, k, v)
	p(
		m,
		"Trunk",
		"cylinder",
		Vector3.new(3 * k, 1 * k, 1 * k),
		CFrame.new(0, 1.5 * k, 0) * Util.vcyl(),
		Color3.fromRGB(110, 75, 45),
		Enum.Material.Wood
	)
	for i = 0, 3 do
		local w = (6 - i * 1.3) * k
		local c = Color3.fromRGB(40, 110, 70):Lerp(Color3.fromRGB(235, 245, 255), if i == 3 then 0.8 else 0.15 * i)
		p(
			m,
			"Needles",
			"cylinder",
			Vector3.new(2.2 * k, w, w),
			CFrame.new(0, (3.5 + i * 2 + v) * k, 0) * Util.vcyl(),
			c,
			Enum.Material.Grass
		)
	end
	p(
		m,
		"SnowTop",
		"ball",
		Vector3.new(1.4, 1.4, 1.4) * k,
		CFrame.new(0, (11 + v) * k, 0),
		Color3.fromRGB(250, 252, 255),
		Enum.Material.Snow
	)
end

Builders.jungletree = function(m, k, v)
	local h = (9 + v * 5) * k
	p(
		m,
		"Trunk",
		"cylinder",
		Vector3.new(h, 1.6 * k, 1.6 * k),
		CFrame.new(0, h / 2, 0) * Util.vcyl(),
		Color3.fromRGB(95, 65, 40),
		Enum.Material.Wood
	)
	for i = 0, 3 do
		local a = i * 1.7 + v
		p(
			m,
			"Root",
			"wedge",
			Vector3.new(0.7, 2.2, 2.2) * k,
			CFrame.new(math.cos(a) * 1.2 * k, 1.1 * k, math.sin(a) * 1.2 * k) * CFrame.Angles(0, -a + math.pi / 2, 0),
			Color3.fromRGB(95, 65, 40),
			Enum.Material.Wood
		)
	end
	local greens = { Color3.fromRGB(40, 140, 50), Color3.fromRGB(30, 110, 45), Color3.fromRGB(70, 160, 60) }
	for i = 0, 4 do
		local a = i * 1.3 + v * 2
		local r = if i == 0 then 0 else 2.6 * k
		p(
			m,
			"Canopy",
			"ellipsoid",
			Vector3.new(7, 4, 7) * k * (1 - i * 0.06),
			CFrame.new(math.cos(a) * r, h + (i % 2) * 1.2 * k, math.sin(a) * r),
			greens[(i % 3) + 1],
			Enum.Material.Grass
		)
	end
	p(
		m,
		"Vine",
		"cylinder",
		Vector3.new(h * 0.6, 0.25 * k, 0.25 * k),
		CFrame.new(1.6 * k, h * 0.65, 0) * Util.vcyl(),
		Color3.fromRGB(60, 150, 50),
		Enum.Material.Grass
	)
end

Builders.fern = function(m, k, v)
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2 + v
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		p(
			m,
			"Frond",
			"ellipsoid",
			Vector3.new(0.9, 0.2, 3.2) * k,
			CFrame.lookAt(dir * 1.2 * k + Vector3.new(0, 1 * k, 0), dir * 3 * k + Vector3.new(0, 1.8 * k, 0)),
			Color3.fromRGB(50, 150, 60),
			Enum.Material.Grass
		)
	end
end

Builders.volcanorock = function(m, k, v)
	local dark = Color3.fromRGB(45, 35, 35)
	p(
		m,
		"Rock",
		"wedge",
		Vector3.new(6, 5 + v * 4, 6) * k,
		CFrame.new(0, (2.5 + v * 2) * k, 0) * CFrame.Angles(0, v * 5, 0),
		dark,
		Enum.Material.Basalt
	)
	p(
		m,
		"Rock",
		"block",
		Vector3.new(5, 3, 4) * k,
		CFrame.new(1.5 * k, 1.5 * k, 1 * k) * CFrame.Angles(0.2, v * 2, 0.15),
		Color3.fromRGB(60, 45, 40),
		Enum.Material.Basalt
	)
	local lava = p(
		m,
		"Lava",
		"block",
		Vector3.new(0.6, 4, 0.5) * k,
		CFrame.new(-0.5 * k, 2.5 * k, -2.8 * k) * CFrame.Angles(0.3, 0, 0),
		Color3.fromRGB(255, 90, 20),
		Enum.Material.Neon
	)
	if v > 0.5 then
		Util.particles(lava, "fire", nil, 0.5)
	end
end

Builders.volcano = function(m, k, _v)
	local rock = Color3.fromRGB(70, 50, 45)
	for i = 0, 4 do
		local w = (40 - i * 7) * k
		p(
			m,
			"Cone",
			"cylinder",
			Vector3.new(6 * k, w, w),
			CFrame.new(0, (3 + i * 5.5) * k, 0) * Util.vcyl(),
			rock:Lerp(Color3.fromRGB(40, 30, 30), i * 0.15),
			Enum.Material.Basalt
		)
	end
	local crater = p(
		m,
		"Crater",
		"cylinder",
		Vector3.new(1 * k, 10 * k, 10 * k),
		CFrame.new(0, 28 * k, 0) * Util.vcyl(),
		Color3.fromRGB(255, 100, 20),
		Enum.Material.Neon
	)
	Util.particles(crater, "fire", nil, 2)
	Util.light(crater, Color3.fromRGB(255, 120, 40), 40, 2)
	local smoke = Util.particles(crater, "bubbles", Color3.fromRGB(70, 60, 60), 1)
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 10) })
	smoke.Lifetime = NumberRange.new(4, 7)
	smoke.Speed = NumberRange.new(4, 6)
	smoke.LightEmission = 0
end

Builders.cloud = function(m, k, v)
	local white = Color3.fromRGB(255, 255, 255)
	for i = 0, 4 do
		local x = (i - 2) * 2.6 * k
		local s = (4 + math.sin(i * 1.7 + v * 3) * 1.4) * k
		p(
			m,
			"Puff",
			"ball",
			Vector3.new(s, s, s),
			CFrame.new(x, s * 0.45, (i % 2) * 1.2 * k),
			white:Lerp(Color3.fromRGB(225, 235, 255), (i % 2) * 0.5),
			Enum.Material.SmoothPlastic
		)
	end
end

Builders.crystal = function(m, k, v)
	local colors = { Color3.fromRGB(77, 255, 243), Color3.fromRGB(180, 90, 255), Color3.fromRGB(255, 80, 230) }
	for i = 0, 3 do
		local a = i * 1.9 + v
		local h = (3 + ((i * 7 + math.floor(v * 10)) % 5)) * k
		local cf = CFrame.new(math.cos(a) * 1.2 * k, h / 2, math.sin(a) * 1.2 * k)
			* CFrame.Angles(math.cos(a) * 0.3, a, math.sin(a) * 0.3)
		local c =
			p(m, "Crystal", "block", Vector3.new(1.1 * k, h, 1.1 * k), cf, colors[(i % 3) + 1], Enum.Material.Neon)
		c.Transparency = 0.15
	end
	p(
		m,
		"Base",
		"ellipsoid",
		Vector3.new(4, 1.2, 4) * k,
		CFrame.new(0, 0.3 * k, 0),
		Color3.fromRGB(40, 30, 70),
		Enum.Material.Slate
	)
end

Builders.asteroid = function(m, k, v)
	local rock = Color3.fromRGB(90, 85, 110)
	p(m, "Rock", "ball", Vector3.new(6, 6, 6) * k, CFrame.new(0, 3 * k, 0), rock, Enum.Material.Slate)
	for i = 0, 3 do
		local a = i * 1.6 + v * 4
		p(
			m,
			"Crater",
			"ellipsoid",
			Vector3.new(1.6, 0.4, 1.6) * k,
			CFrame.lookAt(
				Vector3.new(math.cos(a) * 2.9, 3 + math.sin(a * 2) * 1.5, math.sin(a) * 2.9) * k,
				Vector3.new(0, 3, 0) * k
			) * CFrame.Angles(math.pi / 2, 0, 0),
			Color3.fromRGB(60, 55, 80),
			Enum.Material.Slate
		)
	end
	local ring = p(
		m,
		"Ring",
		"cylinder",
		Vector3.new(0.2, 10, 10) * k,
		CFrame.new(0, 3 * k, 0) * CFrame.Angles(0.4, 0, math.pi / 2),
		Color3.fromRGB(77, 255, 243),
		Enum.Material.Neon
	)
	ring.Transparency = 0.6
end

Builders.rock = function(m, k, v)
	p(
		m,
		"Rock",
		"ellipsoid",
		Vector3.new(3 + v, 2, 2.6) * k,
		CFrame.new(0, 0.8 * k, 0),
		Color3.fromRGB(130, 130, 125),
		Enum.Material.Slate
	)
	p(
		m,
		"Rock",
		"ellipsoid",
		Vector3.new(1.8, 1.3, 1.6) * k,
		CFrame.new(1.4 * k, 0.5 * k, 0.8 * k),
		Color3.fromRGB(110, 110, 105),
		Enum.Material.Slate
	)
end

Builders.bush = function(m, k, v)
	local g = Color3.fromRGB(70, 170, 60):Lerp(Color3.fromRGB(40, 130, 50), v)
	p(m, "Bush", "ball", Vector3.new(3, 3, 3) * k, CFrame.new(0, 1.2 * k, 0), g, Enum.Material.Grass)
	p(m, "Bush", "ball", Vector3.new(2.2, 2.2, 2.2) * k, CFrame.new(1.3 * k, 0.9 * k, 0.5 * k), g, Enum.Material.Grass)
	p(
		m,
		"Flower",
		"ball",
		Vector3.new(0.5, 0.5, 0.5) * k,
		CFrame.new(0.3 * k, 2.6 * k, -0.6 * k),
		Color3.fromRGB(255, 110, 170)
	)
end

-- Distanzboje: schwimmend, mit Leuchte
Builders.buoy = function(m, k, v)
	local red = Color3.fromRGB(230, 50, 50)
	p(
		m,
		"Float",
		"cylinder",
		Vector3.new(1.6, 3.2, 3.2) * k,
		CFrame.new(0, 0.6 * k, 0) * Util.vcyl(),
		red,
		Enum.Material.SmoothPlastic
	)
	p(
		m,
		"Band",
		"cylinder",
		Vector3.new(0.6, 3.3, 3.3) * k,
		CFrame.new(0, 1.1 * k, 0) * Util.vcyl(),
		Color3.fromRGB(255, 255, 255),
		Enum.Material.SmoothPlastic
	)
	p(
		m,
		"Pole",
		"cylinder",
		Vector3.new(3, 0.4, 0.4) * k,
		CFrame.new(0, 2.8 * k, 0) * Util.vcyl(),
		Color3.fromRGB(60, 60, 60),
		Enum.Material.Metal
	)
	local lamp = p(
		m,
		"Lamp",
		"ball",
		Vector3.new(0.9, 0.9, 0.9) * k,
		CFrame.new(0, 4.5 * k, 0),
		Color3.fromRGB(255, 230, 120),
		Enum.Material.Neon
	)
	if v > 0.7 then
		Util.light(lamp, Color3.fromRGB(255, 220, 120), 10, 1)
	end
end

function Props.build(kind: string, scale: number?, variant: number?): Model
	local m = Instance.new("Model")
	m.Name = "Prop_" .. kind
	Util.root(m, CFrame.new(), Vector3.new(0.4, 0.4, 0.4))
	local builder = Builders[kind] or Builders.rock
	builder(m, scale or 1, variant or 0.5)
	return m
end

-- Welche Requisiten zu welchem Weltthema gehören
Props.Themes = {
	palms = { "palm", "palm", "bush", "rock" },
	icebergs = { "iceberg", "pine", "pine", "rock" },
	jungle = { "jungletree", "jungletree", "fern", "bush" },
	volcano = { "volcanorock", "volcanorock", "rock" },
	clouds = { "cloud", "cloud", "crystal" },
	galaxy = { "crystal", "asteroid", "crystal" },
}

Props.Kinds = {
	"palm",
	"iceberg",
	"pine",
	"jungletree",
	"fern",
	"volcanorock",
	"volcano",
	"cloud",
	"crystal",
	"asteroid",
	"rock",
	"bush",
	"buoy",
}

return Props
