--!strict
-- Dekorationen der Tycoon-Insel (21 Stile). Ursprung = Bodenmitte, Vorderseite = -Z.

local Config = script.Parent.Parent.Config
local Buildings = require(Config.Buildings)
local Util = require(script.Parent.Util)
local Props = require(script.Parent.Props)

local DecorationModels = {}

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

local function copyProp(m: Model, kind: string, scale: number)
	local prop = Props.build(kind, scale, 0.4)
	for _, d in ipairs(prop:GetChildren()) do
		if d.Name ~= "Root" then
			d.Parent = m
		end
	end
	prop:Destroy()
end

local Styles: { [string]: (m: Model, f: number, c1: Color3, c2: Color3) -> () } = {}

Styles.palm = function(m, _f, _c1, _c2)
	copyProp(m, "palm", 0.55)
end

Styles.flowers = function(m, f, c1, c2)
	p(
		m,
		"Bed",
		"block",
		Vector3.new(f - 1.2, 0.6, f - 1.2),
		CFrame.new(0, 0.3, 0),
		Color3.fromRGB(120, 80, 50),
		Enum.Material.Ground
	)
	local colors = { c2, Color3.fromRGB(255, 230, 90), Color3.fromRGB(180, 120, 255), Color3.new(1, 1, 1) }
	for i = 0, 8 do
		local x = ((i % 3) - 1) * (f - 2.4) / 2.6
		local z = (math.floor(i / 3) - 1) * (f - 2.4) / 2.6
		p(
			m,
			"Stem",
			"cylinder",
			Vector3.new(0.9, 0.15, 0.15),
			CFrame.new(x, 1.0, z) * Util.vcyl(),
			c1,
			Enum.Material.Grass
		)
		p(m, "Bloom", "ball", Vector3.new(0.6, 0.6, 0.6), CFrame.new(x, 1.55, z), colors[(i % #colors) + 1])
	end
end

Styles.bench = function(m, f, c1, c2)
	local w = f - 1.2
	p(m, "Seat", "block", Vector3.new(w, 0.3, 1.4), CFrame.new(0, 1.5, 0), c1, Enum.Material.WoodPlanks)
	p(
		m,
		"Back",
		"block",
		Vector3.new(w, 1.2, 0.25),
		CFrame.new(0, 2.3, 0.65) * CFrame.Angles(math.rad(-12), 0, 0),
		c1,
		Enum.Material.WoodPlanks
	)
	for _, sx in ipairs({ -1, 1 }) do
		p(
			m,
			"Leg",
			"block",
			Vector3.new(0.3, 1.5, 1.4),
			CFrame.new(sx * (w / 2 - 0.4), 0.75, 0),
			c2,
			Enum.Material.Metal
		)
	end
end

Styles.lamp = function(m, _f, c1, c2)
	p(m, "Pole", "cylinder", Vector3.new(5, 0.4, 0.4), CFrame.new(0, 2.5, 0) * Util.vcyl(), c1, Enum.Material.Metal)
	p(m, "Foot", "cylinder", Vector3.new(0.4, 1.4, 1.4), CFrame.new(0, 0.2, 0) * Util.vcyl(), c1, Enum.Material.Metal)
	local bulb = p(m, "Bulb", "ball", Vector3.new(1.3, 1.3, 1.3), CFrame.new(0, 5.4, 0), c2, Enum.Material.Neon)
	p(m, "Hat", "cylinder", Vector3.new(0.3, 1.8, 1.8), CFrame.new(0, 6.1, 0) * Util.vcyl(), c1, Enum.Material.Metal)
	Util.light(bulb, c2, 16, 1.2)
end

Styles.rock = function(m, _f, c1, c2)
	p(m, "Rock", "ellipsoid", Vector3.new(4, 2.4, 3.4), CFrame.new(0, 1, 0), c1, Enum.Material.Slate)
	p(m, "Rock", "ellipsoid", Vector3.new(2.2, 1.6, 2), CFrame.new(1.4, 0.7, 1), c2, Enum.Material.Slate)
end

Styles.fence = function(m, f, c1, c2)
	for _, x in ipairs({ -f / 2 + 0.4, 0, f / 2 - 0.4 }) do
		p(m, "Post", "block", Vector3.new(0.45, 2.2, 0.45), CFrame.new(x, 1.1, 0), c1, Enum.Material.Wood)
	end
	for _, y in ipairs({ 0.8, 1.6 }) do
		p(m, "Rail", "block", Vector3.new(f, 0.3, 0.25), CFrame.new(0, y, 0), c2, Enum.Material.Wood)
	end
end

Styles.torch = function(m, _f, c1, c2)
	p(m, "Pole", "cylinder", Vector3.new(4, 0.5, 0.5), CFrame.new(0, 2, 0) * Util.vcyl(), c1, Enum.Material.Wood)
	p(
		m,
		"Bowl",
		"cylinder",
		Vector3.new(0.8, 1.2, 1.2),
		CFrame.new(0, 4.2, 0) * Util.vcyl(),
		Color3.fromRGB(90, 60, 40),
		Enum.Material.Wood
	)
	local flame = p(m, "Flame", "ellipsoid", Vector3.new(0.8, 1.4, 0.8), CFrame.new(0, 5.1, 0), c2, Enum.Material.Neon)
	Util.particles(flame, "fire", nil, 0.6)
	Util.light(flame, c2, 14, 1.5)
end

Styles.umbrella = function(m, _f, c1, c2)
	p(
		m,
		"Pole",
		"cylinder",
		Vector3.new(4.6, 0.3, 0.3),
		CFrame.new(0, 2.3, 0) * Util.vcyl(),
		Color3.fromRGB(220, 220, 220),
		Enum.Material.Metal
	)
	for i, w in ipairs({ 5.2, 4.0, 2.7, 1.4 }) do
		p(
			m,
			"Canopy",
			"cylinder",
			Vector3.new(0.35, w, w),
			CFrame.new(0, 4.2 + i * 0.3, 0) * Util.vcyl(),
			if i % 2 == 1 then c2 else c1,
			Enum.Material.Fabric
		)
	end
	p(m, "Knob", "ball", Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, 5.6, 0), c1)
	p(m, "Towel", "block", Vector3.new(1.8, 0.1, 3), CFrame.new(1.2, 0.05, 0), c2, Enum.Material.Fabric)
end

Styles.snowman = function(m, _f, c1, c2)
	p(m, "Ball", "ball", Vector3.new(3, 3, 3), CFrame.new(0, 1.4, 0), c1, Enum.Material.Snow)
	p(m, "Ball", "ball", Vector3.new(2.2, 2.2, 2.2), CFrame.new(0, 3.3, 0), c1, Enum.Material.Snow)
	p(m, "Ball", "ball", Vector3.new(1.6, 1.6, 1.6), CFrame.new(0, 4.8, 0), c1, Enum.Material.Snow)
	p(
		m,
		"Nose",
		"cylinder",
		Vector3.new(0.9, 0.25, 0.25),
		CFrame.new(0, 4.8, -1) * CFrame.Angles(0, math.pi / 2, 0),
		c2
	)
	for _, sx in ipairs({ -1, 1 }) do
		p(m, "Eye", "ball", Vector3.new(0.22, 0.22, 0.22), CFrame.new(sx * 0.3, 5.05, -0.7), Color3.fromRGB(20, 20, 20))
		p(
			m,
			"Arm",
			"cylinder",
			Vector3.new(1.6, 0.15, 0.15),
			CFrame.new(sx * 1.6, 3.6, 0) * CFrame.Angles(0, 0, sx * 0.5),
			Color3.fromRGB(110, 75, 45),
			Enum.Material.Wood
		)
	end
	p(m, "Hat", "cylinder", Vector3.new(1, 1.2, 1.2), CFrame.new(0, 5.9, 0) * Util.vcyl(), Color3.fromRGB(25, 25, 30))
	p(
		m,
		"Brim",
		"cylinder",
		Vector3.new(0.15, 1.8, 1.8),
		CFrame.new(0, 5.45, 0) * Util.vcyl(),
		Color3.fromRGB(25, 25, 30)
	)
	p(
		m,
		"Scarf",
		"cylinder",
		Vector3.new(0.4, 1.9, 1.9),
		CFrame.new(0, 4.15, 0) * Util.vcyl(),
		Color3.fromRGB(230, 40, 50),
		Enum.Material.Fabric
	)
end

Styles.crystal = function(m, _f, c1, c2)
	for i = 0, 4 do
		local a = i * 1.25
		local h = 2 + (i % 3) * 1.2
		local c = p(
			m,
			"Crystal",
			"block",
			Vector3.new(0.9, h, 0.9),
			CFrame.new(math.cos(a) * 0.8, h / 2, math.sin(a) * 0.8)
				* CFrame.Angles(math.cos(a) * 0.35, a, math.sin(a) * 0.35),
			if i % 2 == 0 then c1 else c2,
			Enum.Material.Ice
		)
		c.Transparency = 0.1
	end
	Util.particles(m:FindFirstChild("Crystal") :: Instance, "snow", c2, 0.5)
end

Styles.totem = function(m, _f, c1, c2)
	local faces = { c1, c2, Color3.fromRGB(220, 160, 60) }
	for i = 0, 2 do
		local y = 1 + i * 2
		p(m, "Block", "block", Vector3.new(2, 2, 2), CFrame.new(0, y, 0), faces[i + 1], Enum.Material.Wood)
		for _, sx in ipairs({ -1, 1 }) do
			p(
				m,
				"Eye",
				"block",
				Vector3.new(0.45, 0.35, 0.15),
				CFrame.new(sx * 0.5, y + 0.35, -1.05),
				Color3.new(1, 1, 1)
			)
		end
		p(m, "Mouth", "block", Vector3.new(1, 0.25, 0.15), CFrame.new(0, y - 0.45, -1.05), Color3.fromRGB(40, 25, 15))
	end
	for _, sx in ipairs({ -1, 1 }) do
		p(
			m,
			"Wing",
			"wedge",
			Vector3.new(0.3, 1.2, 1.6),
			CFrame.new(sx * 1.6, 5.4, 0) * CFrame.Angles(0, sx * math.pi / 2, 0),
			c2,
			Enum.Material.Wood
		)
	end
end

Styles.waterfall = function(m, f, c1, c2)
	p(m, "Rocks", "block", Vector3.new(f - 2, 5, 3), CFrame.new(0, 2.5, f / 2 - 2), c1, Enum.Material.Slate)
	p(m, "Rocks", "ellipsoid", Vector3.new(4, 3, 3), CFrame.new(-f / 4, 5.5, f / 2 - 2), c1, Enum.Material.Slate)
	local water =
		p(m, "Water", "block", Vector3.new(2.4, 5, 0.4), CFrame.new(0, 2.8, f / 2 - 3.6), c2, Enum.Material.Glass)
	water.Transparency = 0.25
	local pool = p(
		m,
		"Pool",
		"cylinder",
		Vector3.new(0.5, f - 3, f - 4),
		CFrame.new(0, 0.3, -0.6) * Util.vcyl(),
		c2,
		Enum.Material.Glass
	)
	pool.Transparency = 0.2
	p(
		m,
		"Rim",
		"cylinder",
		Vector3.new(0.4, f - 2.2, f - 3.2),
		CFrame.new(0, 0.2, -0.6) * Util.vcyl(),
		c1,
		Enum.Material.Slate
	)
	Util.particles(water, "bubbles", Color3.new(1, 1, 1), 1.5)
end

Styles.lavalamp = function(m, _f, c1, c2)
	p(m, "Base", "cylinder", Vector3.new(1.2, 1.6, 1.6), CFrame.new(0, 0.6, 0) * Util.vcyl(), c1, Enum.Material.Metal)
	local glass = p(
		m,
		"Glass",
		"ellipsoid",
		Vector3.new(1.4, 4, 1.4),
		CFrame.new(0, 3, 0),
		Color3.fromRGB(255, 200, 150),
		Enum.Material.Glass
	)
	glass.Transparency = 0.5
	for i = 0, 2 do
		p(
			m,
			"Blob",
			"ball",
			Vector3.new(0.7, 0.7, 0.7),
			CFrame.new(math.sin(i * 2) * 0.2, 1.8 + i * 1.1, 0),
			c2,
			Enum.Material.Neon
		)
	end
	p(m, "Cap", "cylinder", Vector3.new(0.6, 1, 1), CFrame.new(0, 5.1, 0) * Util.vcyl(), c1, Enum.Material.Metal)
	Util.light(glass, c2, 12, 1.2)
end

Styles.obelisk = function(m, _f, c1, c2)
	p(m, "Base", "block", Vector3.new(3, 0.8, 3), CFrame.new(0, 0.4, 0), c1, Enum.Material.Basalt)
	p(m, "Pillar", "block", Vector3.new(1.6, 6, 1.6), CFrame.new(0, 3.8, 0), c1, Enum.Material.Glass)
	p(m, "Tip", "wedge", Vector3.new(1.6, 1.4, 0.8), CFrame.new(0, 7.5, -0.4), c1, Enum.Material.Glass)
	p(
		m,
		"Tip",
		"wedge",
		Vector3.new(1.6, 1.4, 0.8),
		CFrame.new(0, 7.5, 0.4) * CFrame.Angles(0, math.pi, 0),
		c1,
		Enum.Material.Glass
	)
	for i = 0, 2 do
		p(m, "Rune", "block", Vector3.new(0.5, 0.5, 0.1), CFrame.new(0, 2.5 + i * 1.6, -0.85), c2, Enum.Material.Neon)
	end
end

Styles.cloud = function(m, _f, c1, c2)
	copyProp(m, "cloud", 0.7)
	for _, d in ipairs(m:GetChildren()) do
		if d:IsA("BasePart") and d.Name == "Puff" then
			d.CFrame = d.CFrame + Vector3.new(0, 2, 0)
			d.Color = c1:Lerp(c2, 0.3)
		end
	end
end

Styles.harp = function(m, _f, c1, c2)
	p(m, "Base", "block", Vector3.new(2.4, 0.5, 1.4), CFrame.new(0, 0.25, 0), c1, Enum.Material.Foil)
	p(m, "Pillar", "cylinder", Vector3.new(5, 0.5, 0.5), CFrame.new(-1, 2.9, 0) * Util.vcyl(), c1, Enum.Material.Foil)
	p(
		m,
		"Neck",
		"ellipsoid",
		Vector3.new(3, 0.5, 0.5),
		CFrame.new(0, 5.2, 0) * CFrame.Angles(0, 0, -0.3),
		c1,
		Enum.Material.Foil
	)
	p(
		m,
		"Body",
		"block",
		Vector3.new(0.5, 4.6, 0.6),
		CFrame.new(1.1, 2.8, 0) * CFrame.Angles(0, 0, -0.25),
		c1,
		Enum.Material.Foil
	)
	for i = 0, 5 do
		local x = -0.7 + i * 0.32
		local s = p(
			m,
			"String",
			"block",
			Vector3.new(0.06, 4 - i * 0.25, 0.06),
			CFrame.new(x, 2.8 + i * 0.1, 0),
			c2,
			Enum.Material.Neon
		)
		s.CastShadow = false
	end
end

Styles.planet = function(m, f, c1, c2)
	p(
		m,
		"Stand",
		"cylinder",
		Vector3.new(3, 0.5, 0.5),
		CFrame.new(0, 1.5, 0) * Util.vcyl(),
		Color3.fromRGB(60, 60, 70),
		Enum.Material.Metal
	)
	local planet =
		p(m, "Planet", "ball", Vector3.new(4.5, 4.5, 4.5), CFrame.new(0, 5.2, 0), c1, Enum.Material.SmoothPlastic)
	local ring = p(
		m,
		"Ring",
		"cylinder",
		Vector3.new(0.2, 8, 8),
		CFrame.new(0, 5.2, 0) * CFrame.Angles(0.35, 0, math.pi / 2),
		c2,
		Enum.Material.Neon
	)
	ring.Transparency = 0.3
	p(
		m,
		"Moon",
		"ball",
		Vector3.new(1, 1, 1),
		CFrame.new(f / 2 - 1.5, 7, 0),
		Color3.fromRGB(220, 220, 230),
		Enum.Material.Slate
	)
	Util.light(planet, c1, 12, 1)
	m:SetAttribute("Rotate", "Planet")
end

Styles.starlamp = function(m, _f, c1, c2)
	p(m, "Base", "cylinder", Vector3.new(0.6, 2, 2), CFrame.new(0, 0.3, 0) * Util.vcyl(), c1, Enum.Material.Metal)
	p(m, "Pole", "cylinder", Vector3.new(3.6, 0.3, 0.3), CFrame.new(0, 2.2, 0) * Util.vcyl(), c1, Enum.Material.Metal)
	local star = p(
		m,
		"Star",
		"block",
		Vector3.new(1.4, 1.4, 1.4),
		CFrame.new(0, 4.6, 0) * CFrame.Angles(math.pi / 4, 0, math.pi / 4),
		c2,
		Enum.Material.Neon
	)
	Util.light(star, c2, 16, 1.4)
	Util.particles(star, "stars", c2, 0.6)
	m:SetAttribute("Rotate", "Star")
end

Styles.fountain = function(m, f, c1, c2)
	p(
		m,
		"Basin",
		"cylinder",
		Vector3.new(1.2, f - 1.5, f - 1.5),
		CFrame.new(0, 0.6, 0) * Util.vcyl(),
		c1,
		Enum.Material.Marble
	)
	local water = p(
		m,
		"Water",
		"cylinder",
		Vector3.new(0.3, f - 2.6, f - 2.6),
		CFrame.new(0, 1.1, 0) * Util.vcyl(),
		c2,
		Enum.Material.Glass
	)
	water.Transparency = 0.25
	p(
		m,
		"Column",
		"cylinder",
		Vector3.new(3.5, 1.1, 1.1),
		CFrame.new(0, 2.6, 0) * Util.vcyl(),
		c1,
		Enum.Material.Marble
	)
	p(m, "Bowl", "cylinder", Vector3.new(0.6, 3.6, 3.6), CFrame.new(0, 4.4, 0) * Util.vcyl(), c1, Enum.Material.Foil)
	local spout = p(m, "Spout", "ball", Vector3.new(1, 1, 1), CFrame.new(0, 5.1, 0), c2, Enum.Material.Glass)
	local e = Util.particles(spout, "splash", c2, 1)
	e.Rate = 25
	e.Speed = NumberRange.new(6, 9)
	e.Acceleration = Vector3.new(0, -25, 0)
	e.Size = NumberSequence.new(0.35)
end

Styles.eggstatue = function(m, f, c1, c2)
	p(m, "Pedestal", "block", Vector3.new(f - 4, 2, f - 4), CFrame.new(0, 1, 0), c1, Enum.Material.Marble)
	p(m, "Trim", "block", Vector3.new(f - 3.6, 0.4, f - 3.6), CFrame.new(0, 2.1, 0), c2, Enum.Material.Foil)
	local egg = p(m, "Egg", "ellipsoid", Vector3.new(4, 5.4, 4), CFrame.new(0, 5, 0), c2, Enum.Material.Foil)
	egg.Reflectance = 0.2
	Util.particles(egg, "sparkle", c2, 0.8)
	Util.light(egg, c2, 14, 1)
end

Styles.rainbow = function(m, f, _c1, _c2)
	local colors = {
		Color3.fromRGB(255, 80, 80),
		Color3.fromRGB(255, 160, 60),
		Color3.fromRGB(255, 230, 80),
		Color3.fromRGB(90, 220, 110),
		Color3.fromRGB(80, 160, 255),
		Color3.fromRGB(170, 100, 255),
	}
	local r0 = f / 2 - 0.8
	for band, c in ipairs(colors) do
		local r = r0 - (band - 1) * 0.55
		for i = 0, 10 do
			local a = i / 10 * math.pi
			local pos = Vector3.new(math.cos(a) * r, math.sin(a) * r + 0.3, 0)
			local tangent = Vector3.new(-math.sin(a), math.cos(a), 0)
			local s = p(
				m,
				"Arc",
				"block",
				Vector3.new(0.55, 0.6, r * 0.33),
				CFrame.lookAt(pos, pos + tangent, Vector3.new(0, 0, 1)),
				c,
				Enum.Material.Neon
			)
			s.CastShadow = false
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		copyProp(m, "cloud", 0.25)
		for _, d in ipairs(m:GetChildren()) do
			if d:IsA("BasePart") and d.Name == "Puff" and not d:GetAttribute("Placed") then
				d.CFrame = d.CFrame + Vector3.new(sx * (r0 - 1.4), 0, 0)
				d:SetAttribute("Placed", true)
			end
		end
	end
end

function DecorationModels.build(decoId: string, cellSize: number): Model
	local d = Buildings.DecorationById[decoId]
	local m = Instance.new("Model")
	m.Name = "Deco_" .. decoId
	Util.root(m, CFrame.new(), Vector3.new(0.4, 0.4, 0.4))
	if d then
		local f = d.size * cellSize
		local style = Styles[d.style] or Styles.rock
		style(m, f, Util.color(d.color), Util.color(d.color2))
		m:SetAttribute("Footprint", f)
	end
	m:SetAttribute("DecorationId", decoId)
	return m
end

return DecorationModels
