--!strict
-- Landschafts-Requisiten im Cartoon-Stil: Pflanzen, Felsen, Eis, Lava, Wolken, Kristalle und
-- kleine versteckte Details (Seestern, Muschel, Schatztruhe, Flaschenpost ...). Auch von
-- Dekorationen genutzt. Ursprung = Bodenmitte, Blickrichtung -Z.
--
-- Props.build(art, maßstab, variante 0..1, look?) – look ist optional die Weltgestaltung
-- (Config.WorldLooks), damit Felsen und Gras die Farben der Welt übernehmen.

local Util = require(script.Parent.Util)

local Props = {}

local C = Util.color
local SMOOTH = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon

type Look = { [string]: any }

local function p(
	parent: Instance,
	name: string,
	shape: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	shadow: boolean?
): BasePart
	return Util.part(parent, {
		name = name,
		shape = shape,
		size = size,
		cf = cf,
		color = color,
		material = material or SMOOTH,
		shadow = shadow ~= false,
	})
end

-- CFrame in der Mitte zwischen a und b, X-Achse entlang a→b (für liegende Zylinder)
local function along(a: Vector3, b: Vector3): CFrame
	local mid = (a + b) / 2
	if (b - a).Magnitude < 1e-4 then
		return CFrame.new(mid)
	end
	local up = if math.abs((b - a).Unit.Y) > 0.98 then Vector3.new(1, 0, 0) else Vector3.new(0, 1, 0)
	return CFrame.lookAt(mid, b, up) * CFrame.Angles(0, math.pi / 2, 0)
end

-- CFrame in der Mitte zwischen a und b, Z-Achse entlang a→b (für Blätter aus Ellipsoiden)
local function facing(a: Vector3, b: Vector3): CFrame
	return CFrame.lookAt((a + b) / 2, b)
end

local function cylinderBetween(
	m: Model,
	name: string,
	a: Vector3,
	b: Vector3,
	d: number,
	color: Color3,
	mat: Enum.Material?
)
	return p(m, name, "cylinder", Vector3.new((b - a).Magnitude, d, d), along(a, b), color, mat)
end

local function hash(v: number, i: number): number
	local x = math.sin(v * 127.1 + i * 311.7) * 43758.5453
	return x - math.floor(x)
end

local Builders: { [string]: (m: Model, k: number, v: number, look: Look?, n: number?) -> () } = {}

------------------------------------------------------------------------------------------
-- Tropen
------------------------------------------------------------------------------------------
Builders.palm = function(m, k, v)
	local barkA, barkB = C("#A8794A"), C("#8C6237")
	local leafA, leafB = C("#62C94B"):Lerp(C("#7AD857"), v), C("#45A93D")
	local h = (8.5 + v * 3) * k
	local bend = (1.4 + v * 1.6) * k * (if v > 0.5 then 1 else -1)
	local segs = 5
	local function at(t: number): Vector3
		return Vector3.new(bend * t * t, h * t, 0)
	end
	for i = 0, segs - 1 do
		local a, b = at(i / segs), at((i + 1) / segs)
		local d = (1.25 - i * 0.12) * k
		cylinderBetween(m, "Trunk", a, b + (b - a).Unit * 0.15 * k, d, if i % 2 == 0 then barkA else barkB)
	end
	local top = at(1)
	p(m, "Crown", "ball", Vector3.new(1.3, 1.3, 1.3) * k, CFrame.new(top), C("#3E8F35"))
	local n = 7
	for j = 0, n - 1 do
		local a = j / n * math.pi * 2 + v * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local droop = 0.8 + hash(v, j) * 0.5
		local p0 = top + Vector3.new(0, 0.2 * k, 0)
		local p1 = top + dir * 3.2 * k + Vector3.new(0, 0.8 * k, 0)
		local p2 = top + dir * 6.4 * k - Vector3.new(0, 1.9 * droop * k, 0)
		local col = if j % 2 == 0 then leafA else leafB
		p(
			m,
			"Leaf",
			"ellipsoid",
			Vector3.new(2.3 * k, 0.32 * k, (p1 - p0).Magnitude + 0.9 * k),
			facing(p0, p1),
			col,
			SMOOTH,
			false
		)
		p(
			m,
			"Leaf",
			"ellipsoid",
			Vector3.new(1.8 * k, 0.28 * k, (p2 - p1).Magnitude + 0.9 * k),
			facing(p1, p2),
			col,
			SMOOTH,
			false
		)
	end
	for i = 0, 1 do
		p(
			m,
			"Coconut",
			"ball",
			Vector3.new(0.8, 0.8, 0.8) * k,
			CFrame.new(top + Vector3.new(math.cos(i * 2.1) * 0.55, -0.75, math.sin(i * 2.1) * 0.55) * k),
			C("#7A4E2A"),
			SMOOTH,
			false
		)
	end
end

-- Runder Cartoon-Laubbaum
Builders.tree = function(m, k, v, look)
	local trunk = C("#8B5A33")
	local light = C(look and look.grass or "#7CD653"):Lerp(C("#9BE36A"), 0.25)
	local dark = C(look and look.grassDark or "#5CB83E")
	local h = (5 + v * 2) * k
	cylinderBetween(m, "Trunk", Vector3.new(0, 0, 0), Vector3.new(0, h * 0.6, 0), 1.3 * k, trunk)
	cylinderBetween(m, "Trunk", Vector3.new(0, h * 0.55, 0), Vector3.new(0.3 * k, h, 0), 0.95 * k, trunk)
	cylinderBetween(m, "Branch", Vector3.new(0, h * 0.5, 0), Vector3.new(1.4 * k, h * 0.8, 0.3 * k), 0.5 * k, trunk)
	p(m, "Canopy", "ellipsoid", Vector3.new(6.2, 5.2, 6.2) * k, CFrame.new(0.2 * k, h + 1.6 * k, 0), light)
	for i = 0, 2 do
		local a = i * 2.1 + v * 3
		p(
			m,
			"Canopy",
			"ellipsoid",
			Vector3.new(3.8, 3.3, 3.8) * k,
			CFrame.new(math.cos(a) * 2.4 * k, h + 0.4 * k, math.sin(a) * 2.4 * k),
			dark
		)
	end
	if v > 0.55 then
		for i = 0, 2 do
			local a = i * 2.3 + 0.7
			p(
				m,
				"Fruit",
				"ball",
				Vector3.new(0.6, 0.6, 0.6) * k,
				CFrame.new(math.cos(a) * 2.8 * k, h + 1.1 * k, math.sin(a) * 2.8 * k),
				C("#FF5A4A"),
				SMOOTH,
				false
			)
		end
	end
end

Builders.bush = function(m, k, v, look)
	local light = C(look and look.grass or "#7CD653")
	local dark = C(look and look.grassDark or "#5CB83E"):Lerp(C("#2F7A2A"), 0.2)
	p(m, "Bush", "ellipsoid", Vector3.new(3.4, 2.7, 3.2) * k, CFrame.new(0, 1.15 * k, 0), dark)
	p(m, "Bush", "ellipsoid", Vector3.new(2.4, 2.1, 2.3) * k, CFrame.new(1.2 * k, 1.5 * k, -0.4 * k), light)
	p(m, "Bush", "ellipsoid", Vector3.new(2.1, 1.8, 2.0) * k, CFrame.new(-1.1 * k, 1.3 * k, 0.5 * k), light)
	if v > 0.35 then
		local petal = if v > 0.7 then C("#FFD93D") else C("#FF7AB8")
		p(
			m,
			"Bloom",
			"ball",
			Vector3.new(0.55, 0.55, 0.55) * k,
			CFrame.new(0.6 * k, 2.5 * k, -0.9 * k),
			petal,
			SMOOTH,
			false
		)
		p(
			m,
			"Bloom",
			"ball",
			Vector3.new(0.5, 0.5, 0.5) * k,
			CFrame.new(-0.9 * k, 2.1 * k, -0.6 * k),
			petal,
			SMOOTH,
			false
		)
	end
end

local PETALS = { "#FF7AB8", "#FFD93D", "#FFFFFF", "#B47CFF", "#FF9A3D", "#6FD3FF" }

Builders.flowers = function(m, k, v, look)
	local stem = C(look and look.grassDark or "#4FA334")
	for i = 0, 2 do
		local a = i * 2.1 + v * 4
		local x, z = math.cos(a) * 0.75 * k, math.sin(a) * 0.75 * k
		local h = (1.0 + hash(v, i) * 0.7) * k
		local petal = C(PETALS[(math.floor(v * 10) + i) % #PETALS + 1])
		p(
			m,
			"Stem",
			"cylinder",
			Vector3.new(h, 0.14 * k, 0.14 * k),
			CFrame.new(x, h / 2, z) * Util.vcyl(),
			stem,
			SMOOTH,
			false
		)
		p(m, "Petal", "ellipsoid", Vector3.new(1.05, 0.22, 1.05) * k, CFrame.new(x, h, z), petal, SMOOTH, false)
		p(
			m,
			"Center",
			"ball",
			Vector3.new(0.34, 0.34, 0.34) * k,
			CFrame.new(x, h + 0.08 * k, z),
			C("#FFC21F"),
			SMOOTH,
			false
		)
	end
	Builders.grass(m, k * 0.7, v, look, 3)
end

-- Grasbüschel aus schmalen Keilen
Builders.grass = function(m, k, v, look, n)
	local a1 = C(look and look.grass or "#7CD653")
	local a2 = C(look and look.grassDark or "#5CB83E")
	local blades = n or 4
	for i = 0, blades - 1 do
		local yaw = i / blades * math.pi * 2 + v * 3
		local h = (0.8 + hash(v, i + 3) * 0.5) * k
		p(
			m,
			"Blade",
			"wedge",
			Vector3.new(0.14 * k, h, 0.42 * k),
			CFrame.Angles(0, yaw, 0) * CFrame.new(0, h / 2, 0.3 * k) * CFrame.Angles(-0.45, 0, 0),
			if i % 2 == 0 then a1 else a2,
			SMOOTH,
			false
		)
	end
end

-- Kantiger Low-Poly-Felsen
-- Gestapelte, leicht gekippte Platten ergeben einen kantigen Low-Poly-Felsen
local function boulder(m: Model, k: number, v: number, c1: Color3, c2: Color3, c3: Color3, y0: number): (CFrame, CFrame)
	local a = v * 6.28
	local main = CFrame.new(0, (y0 + 0.6) * k, 0) * CFrame.Angles(0.26, a, 0.2)
	local top = CFrame.new(0.5 * k, (y0 + 1.35) * k, 0.25 * k) * CFrame.Angles(-0.3, a + 0.9, 0.28)
	p(m, "Rock", "block", Vector3.new(3.0, 1.5, 2.5) * k, main, c1)
	p(m, "Rock", "block", Vector3.new(2.0, 1.2, 1.7) * k, top, c2)
	p(
		m,
		"Rock",
		"block",
		Vector3.new(1.3, 0.9, 1.2) * k,
		CFrame.new(-1.5 * k, (y0 + 0.35) * k, 0.7 * k) * CFrame.Angles(0.3, a + 2.1, -0.35),
		c3,
		SMOOTH,
		false
	)
	return main, top
end

Builders.rock = function(m, k, v, look)
	local palette = look and look.rock or { "#B3AA9E", "#9A9185", "#C9C1B5" }
	boulder(m, k, v, C(palette[1]), C(palette[2]), C(palette[3]), 0)
end

------------------------------------------------------------------------------------------
-- Versteckte Details am Strand
------------------------------------------------------------------------------------------
Builders.starfish = function(m, k, v)
	local c = if v > 0.5 then C("#FF8A4C") else C("#FF6F91")
	p(m, "Star", "ellipsoid", Vector3.new(0.8, 0.3, 0.8) * k, CFrame.new(0, 0.12 * k, 0), c, SMOOTH, false)
	for i = 0, 4 do
		local a = i / 5 * math.pi * 2
		p(
			m,
			"Arm",
			"ellipsoid",
			Vector3.new(0.45, 0.24, 1.15) * k,
			CFrame.Angles(0, a, 0) * CFrame.new(0, 0.1 * k, -0.55 * k),
			c,
			SMOOTH,
			false
		)
	end
	p(m, "Dot", "ball", Vector3.new(0.2, 0.2, 0.2) * k, CFrame.new(0, 0.27 * k, 0), C("#FFF1D6"), SMOOTH, false)
end

Builders.shell = function(m, k, v)
	local c = if v > 0.5 then C("#FFC9B5") else C("#FFE3C9")
	p(m, "Shell", "ellipsoid", Vector3.new(1.1, 0.45, 1.0) * k, CFrame.new(0, 0.18 * k, 0), c, SMOOTH, false)
	for i = -1, 1 do
		p(
			m,
			"Ridge",
			"ellipsoid",
			Vector3.new(0.16, 0.5, 0.95) * k,
			CFrame.new(i * 0.3 * k, 0.2 * k, 0) * CFrame.Angles(0, i * 0.35, 0),
			c:Lerp(C("#FF9A84"), 0.35),
			SMOOTH,
			false
		)
	end
end

Builders.sandcastle = function(m, k, _v, look)
	local s = C(look and look.sand or "#F7E4AA"):Lerp(C("#C9A86A"), 0.35)
	p(m, "Base", "block", Vector3.new(3, 0.9, 3) * k, CFrame.new(0, 0.45 * k, 0), s)
	for _, x in ipairs({ -1.2, 1.2 }) do
		for _, z in ipairs({ -1.2, 1.2 }) do
			p(
				m,
				"Tower",
				"cylinder",
				Vector3.new(1.9, 0.9, 0.9) * k,
				CFrame.new(x * k, 0.95 * k, z * k) * Util.vcyl(),
				s
			)
		end
	end
	p(m, "Keep", "cylinder", Vector3.new(2.6, 1.4, 1.4) * k, CFrame.new(0, 1.3 * k, 0) * Util.vcyl(), s)
	p(
		m,
		"Pole",
		"cylinder",
		Vector3.new(1.2, 0.08, 0.08) * k,
		CFrame.new(0, 3.1 * k, 0) * Util.vcyl(),
		C("#6B4A2E"),
		SMOOTH,
		false
	)
	p(
		m,
		"Flag",
		"block",
		Vector3.new(0.05, 0.4, 0.6) * k,
		CFrame.new(0, 3.45 * k, -0.3 * k),
		C("#FF4B4B"),
		SMOOTH,
		false
	)
end

Builders.chest = function(m, k, _v)
	local wood, gold = C("#8B5A2B"), C("#FFC83D")
	p(m, "Body", "block", Vector3.new(2.2, 1.2, 1.4) * k, CFrame.new(0, 0.6 * k, 0), wood)
	p(m, "Lid", "cylinder", Vector3.new(2.2, 1.4, 1.4) * k, CFrame.new(0, 1.2 * k, 0), wood:Lerp(C("#A86E38"), 0.5))
	for _, x in ipairs({ -0.75, 0.75 }) do
		p(
			m,
			"Band",
			"block",
			Vector3.new(0.22, 1.22, 1.44) * k,
			CFrame.new(x * k, 0.6 * k, 0),
			gold,
			Enum.Material.Foil,
			false
		)
		p(
			m,
			"Band",
			"cylinder",
			Vector3.new(0.22, 1.44, 1.44) * k,
			CFrame.new(x * k, 1.2 * k, 0),
			gold,
			Enum.Material.Foil,
			false
		)
	end
	local lock = p(
		m,
		"Lock",
		"block",
		Vector3.new(0.4, 0.5, 0.16) * k,
		CFrame.new(0, 1.05 * k, -0.74 * k),
		gold,
		Enum.Material.Foil,
		false
	)
	for i = 0, 2 do
		p(
			m,
			"Coin",
			"cylinder",
			Vector3.new(0.12, 0.6, 0.6) * k,
			CFrame.new((1.5 + i * 0.25) * k, (0.06 + i * 0.12) * k, (-0.7 + i * 0.1) * k) * Util.vcyl(),
			gold,
			Enum.Material.Foil,
			false
		)
	end
	local fx = Util.particles(lock, "sparkle", C("#FFE27A"), 0.4)
	fx.Lifetime = NumberRange.new(0.6, 1.2)
end

Builders.bottle = function(m, k, v)
	local glass = if v > 0.5 then C("#7FD6A8") else C("#8FC9FF")
	local tilt = CFrame.Angles(0, v * 6, 0.12)
	local b = p(
		m,
		"Bottle",
		"cylinder",
		Vector3.new(1.6, 0.62, 0.62) * k,
		tilt * CFrame.new(0, 0.28 * k, 0),
		glass,
		Enum.Material.Glass,
		false
	)
	b.Transparency = 0.35
	local n = p(
		m,
		"Neck",
		"cylinder",
		Vector3.new(0.5, 0.3, 0.3) * k,
		tilt * CFrame.new(1.0 * k, 0.28 * k, 0),
		glass,
		Enum.Material.Glass,
		false
	)
	n.Transparency = 0.35
	p(
		m,
		"Cork",
		"cylinder",
		Vector3.new(0.25, 0.32, 0.32) * k,
		tilt * CFrame.new(1.35 * k, 0.28 * k, 0),
		C("#B07A45"),
		SMOOTH,
		false
	)
	p(
		m,
		"Note",
		"cylinder",
		Vector3.new(1.0, 0.3, 0.3) * k,
		tilt * CFrame.new(0, 0.28 * k, 0),
		C("#FFF4D6"),
		SMOOTH,
		false
	)
end

Builders.umbrella = function(m, k, v)
	local a = if v > 0.5 then C("#FF5A5A") else C("#3FA9FF")
	p(m, "Pole", "cylinder", Vector3.new(5, 0.18, 0.18) * k, CFrame.new(0, 2.5 * k, 0) * Util.vcyl(), C("#F2F2F2"))
	p(m, "Canopy", "ellipsoid", Vector3.new(5.6, 1.7, 5.6) * k, CFrame.new(0, 4.7 * k, 0), a)
	p(m, "Canopy", "ellipsoid", Vector3.new(3.0, 1.3, 3.0) * k, CFrame.new(0, 5.05 * k, 0), C("#FFFFFF"))
	p(m, "Tip", "ball", Vector3.new(0.4, 0.4, 0.4) * k, CFrame.new(0, 5.65 * k, 0), a, SMOOTH, false)
	p(
		m,
		"Towel",
		"block",
		Vector3.new(2.2, 0.08, 4) * k,
		CFrame.new(1.2 * k, 0.04 * k, 1.4 * k) * CFrame.Angles(0, 0.3, 0),
		C("#2FD3C6"),
		SMOOTH,
		false
	)
end

------------------------------------------------------------------------------------------
-- Eis
------------------------------------------------------------------------------------------
Builders.pine = function(m, k, v, look)
	local snowy = look ~= nil and look.oceanStyle == "water" and look.grass == "#FBFDFF"
	cylinderBetween(m, "Trunk", Vector3.new(0, 0, 0), Vector3.new(0, 3 * k, 0), 1.0 * k, C("#7A5030"))
	local tiers = { { 6.2, 3.8, 3.3 }, { 4.8, 3.4, 5.4 }, { 3.4, 3.0, 7.2 }, { 1.9, 2.2, 8.7 } }
	for i, t in ipairs(tiers) do
		local c = C("#2E7D4F"):Lerp(C("#46A367"), i / 5 + v * 0.1)
		p(m, "Needles", "ellipsoid", Vector3.new(t[1], t[2], t[1]) * k, CFrame.new(0, t[3] * k, 0), c)
		if snowy or v > 0.6 then
			p(
				m,
				"Snow",
				"ellipsoid",
				Vector3.new(t[1] * 0.72, t[2] * 0.45, t[1] * 0.72) * k,
				CFrame.new(0, (t[3] + t[2] * 0.32) * k, 0),
				C("#FFFFFF"),
				SMOOTH,
				false
			)
		end
	end
end

Builders.pinesmall = function(m, k, v, look)
	Builders.pine(m, k * 0.55, v, look)
end

Builders.iceberg = function(m, k, v)
	local ice, deep, light = C("#D6F0FF"), C("#9DD0F2"), C("#EEF9FF")
	local a = v * 6.28
	p(m, "Base", "ellipsoid", Vector3.new(12, 2.2, 10) * k, CFrame.new(0, 0.1 * k, 0), deep)
	p(m, "Ice", "block", Vector3.new(7, 3, 6) * k, CFrame.new(0, 1.4 * k, 0) * CFrame.Angles(0.1, a, 0.08), ice)
	p(
		m,
		"Peak",
		"wedge",
		Vector3.new(5.5, 7 + v * 2, 4) * k,
		CFrame.new(0, (6.3 + v) * k, 0.6 * k) * CFrame.Angles(0, a, 0),
		light
	)
	p(
		m,
		"Peak",
		"wedge",
		Vector3.new(4.5, 4.5, 3.4) * k,
		CFrame.new(1.8 * k, 5.0 * k, -1.4 * k) * CFrame.Angles(0, a + math.pi, 0),
		deep
	)
end

Builders.icecrystal = function(m, k, v)
	local ice = C("#BDE9FF")
	local heights = { 3.4, 2.4, 1.8 }
	for i, h in ipairs(heights) do
		local a = i * 2.2 + v * 3
		local c = p(
			m,
			"Crystal",
			"block",
			Vector3.new(0.9 - i * 0.12, h, 0.9 - i * 0.12) * k,
			CFrame.new(math.cos(a) * 0.5 * k, h / 2 * k, math.sin(a) * 0.5 * k)
				* CFrame.Angles(math.cos(a) * 0.35, a, math.sin(a) * 0.35),
			ice:Lerp(C("#8FD8FF"), i / 4),
			Enum.Material.Ice
		)
		c.Transparency = 0.15
	end
	p(m, "Snow", "ellipsoid", Vector3.new(2.6, 0.7, 2.4) * k, CFrame.new(0, 0.15 * k, 0), C("#FFFFFF"), SMOOTH, false)
end

Builders.snowmound = function(m, k, v)
	p(m, "Snow", "ellipsoid", Vector3.new(4 + v, 1.6, 3.2) * k, CFrame.new(0, 0.3 * k, 0), C("#FFFFFF"), SMOOTH, false)
	p(
		m,
		"Snow",
		"ellipsoid",
		Vector3.new(2.2, 1.2, 2) * k,
		CFrame.new(1.4 * k, 0.4 * k, 0.6 * k),
		C("#EAF4FF"),
		SMOOTH,
		false
	)
end

Builders.snowman = function(m, k, _v)
	local snow, black = C("#FFFFFF"), C("#1E1E24")
	p(m, "Body", "ball", Vector3.new(2.3, 2.3, 2.3) * k, CFrame.new(0, 1.0 * k, 0), snow)
	p(m, "Body", "ball", Vector3.new(1.7, 1.7, 1.7) * k, CFrame.new(0, 2.6 * k, 0), snow)
	p(m, "Head", "ball", Vector3.new(1.25, 1.25, 1.25) * k, CFrame.new(0, 3.85 * k, 0), snow)
	for _, x in ipairs({ -0.22, 0.22 }) do
		p(
			m,
			"Eye",
			"ball",
			Vector3.new(0.17, 0.17, 0.17) * k,
			CFrame.new(x * k, 4.0 * k, -0.55 * k),
			black,
			SMOOTH,
			false
		)
	end
	p(
		m,
		"Nose",
		"cylinder",
		Vector3.new(0.6, 0.17, 0.17) * k,
		CFrame.new(0, 3.85 * k, -0.85 * k) * CFrame.Angles(0, math.pi / 2, 0),
		C("#FF8A2A"),
		SMOOTH,
		false
	)
	p(
		m,
		"Scarf",
		"cylinder",
		Vector3.new(0.3, 1.45, 1.45) * k,
		CFrame.new(0, 3.3 * k, 0) * Util.vcyl(),
		C("#FF4B4B"),
		SMOOTH,
		false
	)
	p(
		m,
		"Hat",
		"cylinder",
		Vector3.new(0.9, 0.8, 0.8) * k,
		CFrame.new(0, 4.75 * k, 0) * Util.vcyl(),
		black,
		SMOOTH,
		false
	)
	p(
		m,
		"Brim",
		"cylinder",
		Vector3.new(0.1, 1.25, 1.25) * k,
		CFrame.new(0, 4.35 * k, 0) * Util.vcyl(),
		black,
		SMOOTH,
		false
	)
end

------------------------------------------------------------------------------------------
-- Dschungel
------------------------------------------------------------------------------------------
Builders.fern = function(m, k, v, look)
	local a1 = C(look and look.grass or "#45B24E")
	local a2 = C(look and look.grassDark or "#33933D")
	for i = 0, 6 do
		local a = i / 7 * math.pi * 2 + v * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local base = Vector3.new(0, 0.3 * k, 0)
		local tip = dir * 2.8 * k + Vector3.new(0, (1.0 + hash(v, i) * 0.6) * k, 0)
		p(
			m,
			"Frond",
			"ellipsoid",
			Vector3.new(0.85 * k, 0.16 * k, 3.4 * k),
			facing(base, tip),
			if i % 2 == 0 then a1 else a2,
			SMOOTH,
			false
		)
	end
	p(m, "Heart", "ball", Vector3.new(0.6, 0.6, 0.6) * k, CFrame.new(0, 0.4 * k, 0), a2, SMOOTH, false)
end

Builders.mushroom = function(m, k, v)
	local cap = if v > 0.5 then C("#E8453C") else C("#FF8A3D")
	p(m, "Stem", "cylinder", Vector3.new(1.6, 0.75, 0.75) * k, CFrame.new(0, 0.8 * k, 0) * Util.vcyl(), C("#FFF1DC"))
	p(m, "Cap", "ellipsoid", Vector3.new(2.6, 1.4, 2.6) * k, CFrame.new(0, 1.75 * k, 0), cap)
	for i = 0, 2 do
		local a = i * 2.1 + v
		p(
			m,
			"Spot",
			"ellipsoid",
			Vector3.new(0.45, 0.2, 0.45) * k,
			CFrame.new(math.cos(a) * 0.7 * k, 2.3 * k, math.sin(a) * 0.7 * k),
			C("#FFFFFF"),
			SMOOTH,
			false
		)
	end
	p(
		m,
		"Stem",
		"cylinder",
		Vector3.new(0.9, 0.4, 0.4) * k,
		CFrame.new(1.1 * k, 0.45 * k, 0.6 * k) * Util.vcyl(),
		C("#FFF1DC"),
		SMOOTH,
		false
	)
	p(
		m,
		"Cap",
		"ellipsoid",
		Vector3.new(1.3, 0.75, 1.3) * k,
		CFrame.new(1.1 * k, 0.95 * k, 0.6 * k),
		cap:Lerp(C("#FFFFFF"), 0.15),
		SMOOTH,
		false
	)
end

Builders.jungletree = function(m, k, v, look)
	local bark = C("#6B4A2E")
	local g1 = C(look and look.grass or "#45B24E")
	local g2 = C(look and look.grassDark or "#33933D")
	local h = (10 + v * 4) * k
	cylinderBetween(m, "Trunk", Vector3.new(0, 0, 0), Vector3.new(0, h * 0.55, 0), 1.7 * k, bark)
	cylinderBetween(m, "Trunk", Vector3.new(0, h * 0.5, 0), Vector3.new(0.6 * k, h, 0.2 * k), 1.25 * k, bark)
	for i = 0, 2 do
		local a = i * 2.1 + v
		p(
			m,
			"Root",
			"wedge",
			Vector3.new(0.5, 2.0, 1.6) * k,
			CFrame.Angles(0, a, 0) * CFrame.new(0, 1.0 * k, 1.3 * k),
			bark:Lerp(C("#4A3320"), 0.3),
			SMOOTH,
			false
		)
	end
	p(m, "Canopy", "ellipsoid", Vector3.new(10, 3.4, 9) * k, CFrame.new(0.6 * k, h + 0.4 * k, 0), g2)
	p(m, "Canopy", "ellipsoid", Vector3.new(7.5, 3.0, 7) * k, CFrame.new(-0.8 * k, h + 1.9 * k, 0.5 * k), g1)
	p(
		m,
		"Canopy",
		"ellipsoid",
		Vector3.new(5, 2.6, 5) * k,
		CFrame.new(1.4 * k, h + 3.0 * k, -0.6 * k),
		g1:Lerp(C("#9BE36A"), 0.2)
	)
	for i = 0, 1 do
		local x = (if i == 0 then -2.8 else 3.2) * k
		cylinderBetween(
			m,
			"Vine",
			Vector3.new(x, h, 0.5 * k),
			Vector3.new(x, h - (3 + v * 2) * k, 0.5 * k),
			0.18 * k,
			C("#3A8A3A")
		)
	end
end

------------------------------------------------------------------------------------------
-- Vulkan
------------------------------------------------------------------------------------------
Builders.volcanorock = function(m, k, v)
	local glow = C("#FF7A1F")
	local main, top = boulder(m, k * 1.2, v, C("#2E2626"), C("#3E3232"), C("#352B2B"), 0)
	p(m, "Crack", "block", Vector3.new(3.4, 0.2, 0.22) * k, main * CFrame.new(0, 0.3 * k, -1.45 * k), glow, NEON, false)
	p(m, "Crack", "block", Vector3.new(0.2, 1.3, 0.22) * k, top * CFrame.new(0.3 * k, 0, -1.0 * k), glow, NEON, false)
end

Builders.lavaflower = function(m, k, v)
	p(
		m,
		"Stem",
		"cylinder",
		Vector3.new(1.3, 0.16, 0.16) * k,
		CFrame.new(0, 0.65 * k, 0) * Util.vcyl(),
		C("#3A2A2A"),
		SMOOTH,
		false
	)
	local glow = if v > 0.5 then C("#FF8A2A") else C("#FF4F6B")
	for r = 0, 1 do
		p(
			m,
			"Petal",
			"ellipsoid",
			Vector3.new(1.2, 0.2, 0.5) * k,
			CFrame.new(0, 1.3 * k, 0) * CFrame.Angles(0, v + r * math.pi / 2, 0),
			glow,
			NEON,
			false
		)
	end
	p(m, "Center", "ball", Vector3.new(0.38, 0.38, 0.38) * k, CFrame.new(0, 1.38 * k, 0), C("#FFE27A"), NEON, false)
end

Builders.ember = function(m, k, _v)
	p(
		m,
		"Rock",
		"block",
		Vector3.new(1.4, 0.9, 1.2) * k,
		CFrame.new(0, 0.4 * k, 0) * CFrame.Angles(0.3, 0.5, 0.2),
		C("#2A2222")
	)
	local core = p(
		m,
		"Core",
		"ball",
		Vector3.new(0.8, 0.8, 0.8) * k,
		CFrame.new(0.2 * k, 0.75 * k, 0),
		C("#FF6A1F"),
		NEON,
		false
	)
	local fx = Util.particles(core, "fire", nil, 0.35)
	fx.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4 * k), NumberSequenceKeypoint.new(1, 0) })
end

Builders.deadtree = function(m, k, v)
	local bark = C("#2A2020")
	local h = (5 + v * 2) * k
	cylinderBetween(m, "Trunk", Vector3.new(0, 0, 0), Vector3.new(0.4 * k, h, 0), 1.0 * k, bark)
	cylinderBetween(
		m,
		"Branch",
		Vector3.new(0.2 * k, h * 0.55, 0),
		Vector3.new(2.2 * k, h * 0.85, 0.4 * k),
		0.45 * k,
		bark
	)
	cylinderBetween(
		m,
		"Branch",
		Vector3.new(0.3 * k, h * 0.75, 0),
		Vector3.new(-1.8 * k, h * 1.05, -0.3 * k),
		0.35 * k,
		bark
	)
	p(
		m,
		"Ember",
		"ball",
		Vector3.new(0.4, 0.4, 0.4) * k,
		CFrame.new(2.2 * k, h * 0.85, 0.4 * k),
		C("#FF6A1F"),
		NEON,
		false
	)
end

Builders.obsidian = function(m, k, v)
	local black = C("#1A1420")
	for i = 0, 2 do
		local a = i * 2.1 + v * 2
		local h = (4.5 - i) * k
		local s = p(
			m,
			"Shard",
			"block",
			Vector3.new(1.2, h, 1.0) * k,
			CFrame.new(math.cos(a) * 0.7 * k, h / 2, math.sin(a) * 0.7 * k)
				* CFrame.Angles(math.cos(a) * 0.3, a, math.sin(a) * 0.3),
			black,
			Enum.Material.Glass
		)
		s.Reflectance = 0.2
	end
	p(
		m,
		"Core",
		"block",
		Vector3.new(0.3, 2.6, 0.3) * k,
		CFrame.new(0, 1.4 * k, 0) * CFrame.Angles(0.1, v, 0.1),
		C("#B45CFF"),
		NEON,
		false
	)
end

Builders.lavapool = function(m, k, _v)
	p(m, "Rim", "ellipsoid", Vector3.new(4.6, 0.6, 3.6) * k, CFrame.new(0, 0.05 * k, 0), C("#2E2424"), SMOOTH, false)
	local pool =
		p(m, "Lava", "ellipsoid", Vector3.new(3.6, 0.4, 2.7) * k, CFrame.new(0, 0.18 * k, 0), C("#FF6A1F"), NEON, false)
	Util.light(pool, C("#FF7A2A"), 10, 1)
end

Builders.volcano = function(m, k, _v)
	local c1, c2 = C("#2E2424"), C("#3E3232")
	p(m, "Base", "ellipsoid", Vector3.new(60, 18, 60) * k, CFrame.new(0, 2 * k, 0), c1)
	p(m, "Cone", "ellipsoid", Vector3.new(40, 44, 40) * k, CFrame.new(0, 14 * k, 0), c2)
	p(m, "Cone", "ellipsoid", Vector3.new(24, 30, 24) * k, CFrame.new(0, 26 * k, 0), c1)
	local crater = p(
		m,
		"Crater",
		"cylinder",
		Vector3.new(1.2, 13, 13) * k,
		CFrame.new(0, 40.5 * k, 0) * Util.vcyl(),
		C("#FF5A1F"),
		NEON
	)
	Util.light(crater, C("#FF7A2A"), 60, 2)
	for i = 0, 2 do
		local a = i * 2.1 + 0.4
		local top = Vector3.new(math.cos(a) * 5, 39, math.sin(a) * 5) * k
		local bottom = Vector3.new(math.cos(a) * 20, 12, math.sin(a) * 20) * k
		cylinderBetween(m, "LavaFlow", top, bottom, 2.2 * k, C("#FF7A1F"), NEON)
	end
	local smoke = Util.particles(crater, "fire", nil, 1)
	smoke.Texture = Util.Textures.smoke
	smoke.Color = ColorSequence.new(C("#5A4A48"), C("#2A2222"))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 8 * k), NumberSequenceKeypoint.new(1, 22 * k) })
	smoke.Lifetime = NumberRange.new(6, 9)
	smoke.Speed = NumberRange.new(6, 10)
	smoke.LightEmission = 0
	smoke.Rate = 3
end

------------------------------------------------------------------------------------------
-- Himmel
------------------------------------------------------------------------------------------
Builders.cloud = function(m, k, v)
	local white, shade = C("#FFFFFF"), C("#E6E2FA")
	p(m, "Puff", "ellipsoid", Vector3.new(9, 2.2, 5) * k, CFrame.new(0, 1.2 * k, 0), shade)
	local puffs = {
		{ 0, 2.6, 0, 4.2 },
		{ -2.6, 2.0, 0.4, 3.2 },
		{ 2.7, 2.1, -0.3, 3.4 },
		{ -1.0, 3.6, -0.4, 2.8 },
		{ 1.4, 3.4, 0.6, 2.4 },
	}
	for i, q in ipairs(puffs) do
		local s = q[4] * (0.9 + hash(v, i) * 0.25)
		p(m, "Puff", "ball", Vector3.new(s, s, s) * k, CFrame.new(q[1] * k, q[2] * k, q[3] * k), white)
	end
end

Builders.cloudbush = function(m, k, v)
	local white = C("#FFFFFF")
	p(m, "Puff", "ball", Vector3.new(2.6, 2.6, 2.6) * k, CFrame.new(0, 1.1 * k, 0), white)
	p(m, "Puff", "ball", Vector3.new(1.9, 1.9, 1.9) * k, CFrame.new(1.2 * k, 0.8 * k, 0.4 * k), white)
	p(m, "Puff", "ball", Vector3.new(1.6, 1.6, 1.6) * k, CFrame.new(-1.1 * k, 0.7 * k, -0.3 * k), C("#F2EEFF"))
	local petal = if v > 0.5 then C("#FF9AD5") else C("#FFE27A")
	p(m, "Bloom", "ball", Vector3.new(0.5, 0.5, 0.5) * k, CFrame.new(0.4 * k, 2.4 * k, -0.6 * k), petal, SMOOTH, false)
	p(
		m,
		"Bloom",
		"ball",
		Vector3.new(0.45, 0.45, 0.45) * k,
		CFrame.new(-0.8 * k, 1.6 * k, -0.9 * k),
		petal,
		SMOOTH,
		false
	)
end

Builders.cloudtree = function(m, k, v)
	local trunk = C("#F2E6FF")
	local a, b = C("#FFC8EA"), C("#E2CCFF")
	local h = (5 + v * 2) * k
	cylinderBetween(m, "Trunk", Vector3.new(0, 0, 0), Vector3.new(0.3 * k, h, 0), 0.9 * k, trunk)
	p(m, "Puff", "ball", Vector3.new(4.6, 4.6, 4.6) * k, CFrame.new(0.3 * k, h + 1.2 * k, 0), a)
	for i = 0, 2 do
		local ang = i * 2.1 + v * 2
		p(
			m,
			"Puff",
			"ball",
			Vector3.new(3, 3, 3) * k,
			CFrame.new(math.cos(ang) * 2 * k, h + 0.3 * k, math.sin(ang) * 2 * k),
			b
		)
	end
	local fx = Util.particles(m:FindFirstChild("Puff") :: Instance, "sparkle", C("#FFE27A"), 0.4)
	fx.Lifetime = NumberRange.new(1, 2)
end

Builders.feather = function(m, k, v)
	local gold = if v > 0.5 then C("#FFD86B") else C("#FFFFFF")
	p(
		m,
		"Vane",
		"ellipsoid",
		Vector3.new(1.0, 0.14, 3.6) * k,
		CFrame.new(0, 0.1 * k, 0) * CFrame.Angles(0, v * 6, 0),
		gold,
		SMOOTH,
		false
	)
	p(
		m,
		"Shaft",
		"cylinder",
		Vector3.new(4.0, 0.12, 0.12) * k,
		CFrame.new(0, 0.12 * k, 0) * CFrame.Angles(0, v * 6 + math.pi / 2, 0),
		C("#F5F0E6"),
		SMOOTH,
		false
	)
end

------------------------------------------------------------------------------------------
-- Galaxie
------------------------------------------------------------------------------------------
Builders.crystal = function(m, k, v)
	local colors = { C("#4DFFF3"), C("#B45CFF"), C("#FF5AE6") }
	for i = 0, 3 do
		local a = i * 1.9 + v
		local h = (2.6 + ((i * 7 + math.floor(v * 10)) % 5) * 0.8) * k
		local c = p(
			m,
			"Crystal",
			"block",
			Vector3.new(1.0, h / k, 1.0) * k,
			CFrame.new(math.cos(a) * 1.0 * k, h / 2, math.sin(a) * 1.0 * k)
				* CFrame.Angles(math.cos(a) * 0.3, a, math.sin(a) * 0.3),
			colors[(i % 3) + 1],
			NEON
		)
		c.Transparency = 0.1
	end
	p(m, "Base", "ellipsoid", Vector3.new(3.6, 1.0, 3.6) * k, CFrame.new(0, 0.25 * k, 0), C("#2A1F55"))
end

Builders.glowmushroom = function(m, k, v)
	local cap = if v > 0.5 then C("#4DFFF3") else C("#FF5AE6")
	p(m, "Stem", "cylinder", Vector3.new(1.8, 0.6, 0.6) * k, CFrame.new(0, 0.9 * k, 0) * Util.vcyl(), C("#D8CCFF"))
	local c = p(m, "Cap", "ellipsoid", Vector3.new(2.4, 1.2, 2.4) * k, CFrame.new(0, 1.9 * k, 0), cap, NEON)
	Util.light(c, cap, 8 * k, 0.8)
	p(
		m,
		"Stem",
		"cylinder",
		Vector3.new(1.0, 0.35, 0.35) * k,
		CFrame.new(1.0 * k, 0.5 * k, 0.5 * k) * Util.vcyl(),
		C("#D8CCFF"),
		SMOOTH,
		false
	)
	p(m, "Cap", "ellipsoid", Vector3.new(1.2, 0.6, 1.2) * k, CFrame.new(1.0 * k, 1.05 * k, 0.5 * k), cap, NEON, false)
end

Builders.planet = function(m, k, v)
	local body = if v > 0.5 then C("#FF9A5A") else C("#8A6BFF")
	p(m, "Planet", "ball", Vector3.new(3.2, 3.2, 3.2) * k, CFrame.new(0, 3.2 * k, 0), body)
	local ring = p(
		m,
		"Ring",
		"cylinder",
		Vector3.new(0.12, 6.2, 6.2) * k,
		CFrame.new(0, 3.2 * k, 0) * CFrame.Angles(0.35, 0, math.pi / 2),
		C("#4DFFF3"),
		NEON,
		false
	)
	ring.Transparency = 0.45
	p(
		m,
		"Moon",
		"ball",
		Vector3.new(0.7, 0.7, 0.7) * k,
		CFrame.new(2.6 * k, 4.6 * k, 0.4 * k),
		C("#E8E0FF"),
		SMOOTH,
		false
	)
end

Builders.asteroid = function(m, k, v)
	local c1, c2, c3 = C("#5A5070"), C("#463D5C"), C("#6A5F85")
	boulder(m, k * 1.6, v, c1, c2, c3, 1.2)
	p(
		m,
		"Rock",
		"block",
		Vector3.new(2.6, 2.2, 2.4) * k,
		CFrame.new(0, 1.2 * k, 0) * CFrame.Angles(0.7, v * 3, 0.6),
		c2
	)
	local glow = p(
		m,
		"Glow",
		"ball",
		Vector3.new(0.6, 0.6, 0.6) * k,
		CFrame.new(1.6 * k, 4.6 * k, -1.2 * k),
		C("#4DFFF3"),
		NEON,
		false
	)
	glow.Transparency = 0.1
end

------------------------------------------------------------------------------------------
-- Distanzboje: schwimmend, mit Leuchte
------------------------------------------------------------------------------------------
Builders.buoy = function(m, k, v)
	local red = C("#E8443C")
	p(m, "Float", "ellipsoid", Vector3.new(3.4, 2.4, 3.4) * k, CFrame.new(0, 0.5 * k, 0), red)
	p(m, "Band", "cylinder", Vector3.new(0.6, 3.3, 3.3) * k, CFrame.new(0, 0.9 * k, 0) * Util.vcyl(), C("#FFFFFF"))
	p(
		m,
		"Pole",
		"cylinder",
		Vector3.new(2.6, 0.35, 0.35) * k,
		CFrame.new(0, 2.8 * k, 0) * Util.vcyl(),
		C("#F2F2F2"),
		SMOOTH,
		false
	)
	local lamp =
		p(m, "Lamp", "ball", Vector3.new(0.8, 0.8, 0.8) * k, CFrame.new(0, 4.6 * k, 0), C("#FFE680"), NEON, false)
	if v > 0.7 then
		Util.light(lamp, C("#FFDC78"), 10, 1)
	end
end

function Props.build(kind: string, scale: number?, variant: number?, look: Look?): Model
	local m = Instance.new("Model")
	m.Name = "Prop_" .. kind
	Util.root(m, CFrame.new(), Vector3.new(0.4, 0.4, 0.4))
	local builder = Builders[kind] or Builders.rock
	builder(m, scale or 1, variant or 0.5, look)
	return m
end

-- Welche Requisiten zu welchem Weltthema gehören (Hub-Rand, ältere Aufrufer)
Props.Themes = {
	palms = { "palm", "tree", "bush", "rock" },
	icebergs = { "pine", "pine", "icecrystal", "rock" },
	jungle = { "jungletree", "jungletree", "fern", "bush" },
	volcano = { "volcanorock", "obsidian", "deadtree" },
	clouds = { "cloudtree", "cloudbush", "crystal" },
	galaxy = { "crystal", "glowmushroom", "planet" },
}

Props.Kinds = {}
for kind in pairs(Builders) do
	table.insert(Props.Kinds, kind)
end
table.sort(Props.Kinds)

return Props
