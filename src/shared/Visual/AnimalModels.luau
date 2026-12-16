--!strict
-- Prozedurale Tiermodelle. Jedes Tier wird aus seiner Modellbeschreibung (Animals.model)
-- zusammengesetzt: Grundform je Typ (Vierbeiner, Vogel, Fisch, Drache, ...) plus Merkmale wie
-- Ohren, Schwanz, Hörner, Flügel, Muster, Hüte, Heiligenschein, Leuchten und Partikel.
-- Entwicklungsstufen: 1 = Gold, 2 = Diamant, 3 = Regenbogen (größer und mit Effekten).
--
-- Konvention: Ursprung = Bodenmitte, Blickrichtung = -Z (LookVector).

local Config = script.Parent.Parent.Config
local Animals = require(Config.Animals)
local Rarities = require(Config.Rarities)
local Util = require(script.Parent.Util)

local AnimalModels = {}

local RAINBOW = {
	Color3.fromRGB(255, 90, 90),
	Color3.fromRGB(255, 170, 60),
	Color3.fromRGB(255, 235, 80),
	Color3.fromRGB(90, 230, 110),
	Color3.fromRGB(80, 180, 255),
	Color3.fromRGB(170, 110, 255),
}
local GOLD = Color3.fromRGB(255, 205, 60)
local DIAMOND = Color3.fromRGB(170, 240, 255)
local BLACK = Color3.fromRGB(25, 25, 30)
local WHITE = Color3.fromRGB(255, 255, 255)

type Builder = {
	add: (
		name: string,
		shape: string,
		size: Vector3,
		pos: Vector3,
		rot: Vector3?,
		role: string,
		color: Color3?
	) -> BasePart,
	spec: any,
	c: { [string]: Color3 },
	bodyY: number?,
}

local function rad(x: number, y: number, z: number): Vector3
	return Vector3.new(math.rad(x), math.rad(y), math.rad(z))
end

------------------------------------------------------------------------------------------
-- Gemeinsame Merkmale
------------------------------------------------------------------------------------------
local BLUSH = Color3.fromRGB(255, 120, 160)
local MOUTH = Color3.fromRGB(80, 35, 40)

-- Punkt auf der Vorderseite (-Z) eines Ellipsoids mit Mittelpunkt c und Halbachsen h
local function surf(c: Vector3, h: Vector3, dx: number, dy: number): Vector3
	local k = 1 - (dx / h.X) ^ 2 - (dy / h.Y) ^ 2
	return c + Vector3.new(dx, dy, -h.Z * math.sqrt(math.max(k, 0)))
end

-- Großes glänzendes Auge mit zwei Lichtpunkten (Lichtpunkte immer oben links, wie bei Stickern)
local function eye(b: Builder, pos: Vector3, size: number)
	b.add("Eye", "ellipsoid", Vector3.new(size, size * 1.22, size * 0.5), pos, nil, "fixed", b.c.eyes)
	b.add(
		"Shine",
		"ball",
		Vector3.one * size * 0.42,
		pos + Vector3.new(size * 0.17, size * 0.27, -size * 0.2),
		nil,
		"fixed",
		WHITE
	)
	b.add(
		"Shine",
		"ball",
		Vector3.one * size * 0.2,
		pos + Vector3.new(-size * 0.16, -size * 0.24, -size * 0.19),
		nil,
		"fixed",
		WHITE
	)
end

-- Lächeln aus zwei schrägen Strichen (äußere Enden oben)
local function smile(b: Builder, pos: Vector3, width: number, tilt: number?)
	for _, sx in ipairs({ -1, 1 }) do
		b.add(
			"Mouth",
			"block",
			Vector3.new(width * 0.55, math.min(width * 0.14, 0.07), math.min(width * 0.14, 0.07)),
			pos + Vector3.new(sx * width * 0.22, 0, 0),
			rad(0, 0, sx * (tilt or 28)),
			"fixed",
			MOUTH
		)
	end
end

-- Kawaii-Gesicht auf einem Kopf-Ellipsoid (Mittelpunkt c, Halbachsen h): Augen, Wangen, Mund.
-- o.mouth: eigener Mundpunkt (z. B. auf der Schnauze), o.noMouth / o.noBlush schalten Teile ab.
type FaceOpts = {
	spread: number,
	y: number,
	size: number,
	mouthY: number?,
	mouth: Vector3?,
	noMouth: boolean?,
	noBlush: boolean?,
}
local function face(b: Builder, c: Vector3, h: Vector3, o: FaceOpts)
	for _, sx in ipairs({ -1, 1 }) do
		local pos = surf(c, h, sx * o.spread, o.y) + Vector3.new(0, 0, o.size * 0.1)
		eye(b, pos, o.size)
		if not o.noBlush then
			local bx = sx * math.min(o.spread + o.size * 0.62, h.X * 0.86)
			local blush = b.add(
				"Blush",
				"ellipsoid",
				Vector3.new(o.size * 0.8, o.size * 0.4, o.size * 0.3),
				surf(c, h, bx, o.y - o.size * 0.8) + Vector3.new(0, 0, o.size * 0.06),
				nil,
				"fixed",
				BLUSH
			)
			blush.Transparency = 0.1
		end
	end
	if not o.noMouth then
		local m = o.mouth or surf(c, h, 0, o.mouthY or (o.y - o.size * 1.1))
		smile(b, m, o.size * 0.75)
	end
end

-- Einfache Augen ohne Wangen/Mund (Sonderformen)
local function eyes(b: Builder, center: Vector3, spread: number, size: number)
	for _, sx in ipairs({ -1, 1 }) do
		eye(b, center + Vector3.new(sx * spread, 0, 0), size)
	end
end

local function ears(b: Builder, kind: string?, head: Vector3, r: number)
	if kind == "pointy" then
		for _, sx in ipairs({ -1, 1 }) do
			b.add(
				"Ear",
				"wedge",
				Vector3.new(0.14, 0.45, 0.32) * (r / 0.5),
				head + Vector3.new(sx * r * 0.55, r * 0.95, 0.05),
				rad(0, 0, -sx * 12),
				"body"
			)
			b.add(
				"EarIn",
				"wedge",
				Vector3.new(0.06, 0.3, 0.2) * (r / 0.5),
				head + Vector3.new(sx * r * 0.55, r * 0.9, -0.04),
				rad(0, 0, -sx * 12),
				"accent"
			)
		end
	elseif kind == "round" then
		for _, sx in ipairs({ -1, 1 }) do
			b.add(
				"Ear",
				"ellipsoid",
				Vector3.new(0.16, 0.38, 0.38) * (r / 0.5),
				head + Vector3.new(sx * r * 0.78, r * 0.7, 0.05),
				nil,
				"body"
			)
		end
	elseif kind == "long" then
		for _, sx in ipairs({ -1, 1 }) do
			b.add(
				"Ear",
				"ellipsoid",
				Vector3.new(0.2, 0.95, 0.3) * (r / 0.5),
				head + Vector3.new(sx * r * 0.42, r * 1.55, 0.08),
				rad(-8, 0, -sx * 10),
				"body"
			)
			b.add(
				"EarIn",
				"ellipsoid",
				Vector3.new(0.1, 0.7, 0.16) * (r / 0.5),
				head + Vector3.new(sx * r * 0.42, r * 1.55, 0.0),
				rad(-8, 0, -sx * 10),
				"accent"
			)
		end
	end
end

local function horns(b: Builder, kind: string?, head: Vector3, r: number)
	if kind == "pair" then
		for _, sx in ipairs({ -1, 1 }) do
			b.add(
				"Horn",
				"cylinder",
				Vector3.new(0.55 * r / 0.5, 0.14, 0.14),
				head + Vector3.new(sx * r * 0.45, r * 1.05, 0.15),
				rad(0, 0, 90 - sx * 25) + rad(30, 0, 0),
				"fixed",
				Color3.fromRGB(245, 235, 210)
			)
		end
	elseif kind == "single" then
		b.add(
			"Horn",
			"cylinder",
			Vector3.new(1.1 * r / 0.5, 0.12, 0.12),
			head + Vector3.new(0, r * 0.75, -r * 0.75),
			rad(55, 90, 0),
			"fixed",
			Color3.fromRGB(255, 240, 180)
		)
	elseif kind == "antlers" then
		for _, sx in ipairs({ -1, 1 }) do
			local base = head + Vector3.new(sx * r * 0.45, r * 1.0, 0.1)
			b.add(
				"Antler",
				"cylinder",
				Vector3.new(0.7, 0.1, 0.1),
				base,
				rad(0, 0, 90 - sx * 30),
				"fixed",
				Color3.fromRGB(140, 95, 55)
			)
			b.add(
				"Antler",
				"cylinder",
				Vector3.new(0.4, 0.08, 0.08),
				base + Vector3.new(sx * 0.25, 0.3, -0.1),
				rad(0, 0, 90 + sx * 30),
				"fixed",
				Color3.fromRGB(140, 95, 55)
			)
		end
	end
end

local function wings(b: Builder, kind: string?, center: Vector3, span: number)
	if not kind then
		return
	end
	for _, sx in ipairs({ -1, 1 }) do
		if kind == "feather" then
			b.add(
				"Wing",
				"ellipsoid",
				Vector3.new(0.14, 0.7, 1.3) * span,
				center + Vector3.new(sx * 0.62 * span, 0.3 * span, 0.15),
				rad(15, 0, -sx * 50),
				"fixed",
				WHITE
			)
			b.add(
				"Wing",
				"ellipsoid",
				Vector3.new(0.12, 0.5, 0.95) * span,
				center + Vector3.new(sx * 0.92 * span, 0.62 * span, 0.25),
				rad(15, 0, -sx * 62),
				"accent"
			)
		elseif kind == "bat" then
			b.add(
				"Wing",
				"wedge",
				Vector3.new(0.1, 0.9, 1.3) * span,
				center + Vector3.new(sx * 0.7 * span, 0.45 * span, 0.2),
				rad(180, 0, -sx * 55),
				"accent"
			)
			b.add(
				"Wing",
				"wedge",
				Vector3.new(0.1, 0.7, 1.05) * span,
				center + Vector3.new(sx * 1.12 * span, 0.78 * span, 0.3),
				rad(180, 0, -sx * 65),
				"body"
			)
		elseif kind == "fairy" then
			local p = b.add(
				"Wing",
				"ellipsoid",
				Vector3.new(0.06, 0.9, 0.6) * span,
				center + Vector3.new(sx * 0.6 * span, 0.6 * span, 0.25),
				rad(0, 0, -sx * 40),
				"fixed",
				Color3.fromRGB(200, 240, 255)
			)
			p.Transparency = 0.35
			p.Material = Enum.Material.Neon
		elseif kind == "flipper" then
			b.add(
				"Flipper",
				"ellipsoid",
				Vector3.new(0.12, 0.75, 0.35) * span,
				center + Vector3.new(sx * 0.55 * span, -0.05, 0),
				rad(0, 0, -sx * 20),
				"body"
			)
		end
	end
end

local function hat(b: Builder, kind: string?, head: Vector3, r: number)
	local top = head + Vector3.new(0, r * 0.85, 0)
	if kind == "santa" then
		b.add("Hat", "cylinder", Vector3.new(0.2, r * 1.9, r * 1.9), top, rad(0, 0, 90), "fixed", WHITE)
		local cone = { 1.6, 1.25, 0.9, 0.55 }
		for i, w in ipairs(cone) do
			b.add(
				"Hat",
				"cylinder",
				Vector3.new(0.22, r * w, r * w),
				top + Vector3.new(0, 0.18 * i, 0.05 * i),
				rad(0, 0, 90),
				"fixed",
				Color3.fromRGB(220, 30, 40)
			)
		end
		b.add("Pom", "ball", Vector3.new(0.3, 0.3, 0.3), top + Vector3.new(0, 0.95, 0.3), nil, "fixed", WHITE)
	elseif kind == "witch" then
		b.add(
			"Hat",
			"cylinder",
			Vector3.new(0.08, r * 2.6, r * 2.6),
			top,
			rad(0, 0, 90),
			"fixed",
			Color3.fromRGB(35, 20, 50)
		)
		for i, w in ipairs({ 1.3, 1.0, 0.7, 0.42, 0.2 }) do
			b.add(
				"Hat",
				"cylinder",
				Vector3.new(0.26, r * w, r * w),
				top + Vector3.new(0, 0.2 * i, 0.04 * i * i),
				rad(0, 0, 90),
				"fixed",
				Color3.fromRGB(35, 20, 50)
			)
		end
		b.add(
			"Band",
			"cylinder",
			Vector3.new(0.1, r * 1.35, r * 1.35),
			top + Vector3.new(0, 0.12, 0),
			rad(0, 0, 90),
			"fixed",
			Color3.fromRGB(255, 140, 0)
		)
	elseif kind == "flower" then
		local colors = { Color3.fromRGB(255, 120, 180), Color3.fromRGB(255, 230, 90), Color3.fromRGB(255, 160, 220) }
		for i = 0, 4 do
			local a = i / 5 * math.pi * 2
			b.add(
				"Petal",
				"ellipsoid",
				Vector3.new(0.3, 0.12, 0.3),
				top + Vector3.new(math.cos(a) * 0.22 + r * 0.3, 0.05, math.sin(a) * 0.22),
				nil,
				"fixed",
				colors[(i % 3) + 1]
			)
		end
		b.add(
			"Center",
			"ball",
			Vector3.new(0.2, 0.2, 0.2),
			top + Vector3.new(r * 0.3, 0.1, 0),
			nil,
			"fixed",
			Color3.fromRGB(255, 200, 40)
		)
	elseif kind == "helmet" then
		local g = b.add(
			"Helmet",
			"ball",
			Vector3.new(r * 2.6, r * 2.6, r * 2.6),
			head,
			nil,
			"fixed",
			Color3.fromRGB(200, 235, 255)
		)
		g.Transparency = 0.65
		g.Material = Enum.Material.Glass
		b.add(
			"Antenna",
			"cylinder",
			Vector3.new(0.6, 0.06, 0.06),
			head + Vector3.new(0, r * 1.5, 0),
			rad(0, 0, 90),
			"fixed",
			Color3.fromRGB(180, 180, 190)
		)
		b.add(
			"AntennaTip",
			"ball",
			Vector3.new(0.2, 0.2, 0.2),
			head + Vector3.new(0, r * 1.85, 0),
			nil,
			"fixed",
			Color3.fromRGB(255, 60, 60)
		).Material =
			Enum.Material.Neon
	end
end

local function halo(b: Builder, head: Vector3, r: number)
	local h = b.add(
		"Halo",
		"cylinder",
		Vector3.new(0.08, r * 1.6, r * 1.6),
		head + Vector3.new(0, r * 1.5, 0),
		rad(0, 0, 90),
		"fixed",
		Color3.fromRGB(255, 230, 110)
	)
	h.Material = Enum.Material.Neon
	local inner = b.add(
		"HaloInner",
		"cylinder",
		Vector3.new(0.1, r * 1.2, r * 1.2),
		head + Vector3.new(0, r * 1.5, 0),
		rad(0, 0, 90),
		"fixed",
		Color3.fromRGB(255, 255, 255)
	)
	inner.Transparency = 0.9
end

local function spots(b: Builder, kind: string?, center: Vector3, size: Vector3)
	if kind == "spots" then
		local pts = {
			{ 0.5, 0.35, -0.2 },
			{ -0.45, 0.3, 0.15 },
			{ 0.2, 0.45, 0.35 },
			{ -0.15, 0.48, -0.3 },
			{ 0.48, 0.1, 0.3 },
			{ -0.5, 0.05, -0.25 },
		}
		for _, p in ipairs(pts) do
			b.add(
				"Spot",
				"ellipsoid",
				Vector3.new(0.32, 0.12, 0.32) * (size.X / 1.3),
				center + Vector3.new(p[1] * size.X, p[2] * size.Y, p[3] * size.Z),
				rad(0, 0, p[1] * 70),
				"accent"
			)
		end
	elseif kind == "stripes" then
		for i = -1, 1 do
			b.add(
				"Stripe",
				"ellipsoid",
				Vector3.new(size.X * 1.02, size.Y * 0.95, 0.14),
				center + Vector3.new(0, 0.02, i * size.Z * 0.25),
				nil,
				"accent"
			)
		end
	end
end

------------------------------------------------------------------------------------------
-- Grundformen
------------------------------------------------------------------------------------------
local Types: { [string]: (b: Builder) -> (Vector3, number, boolean) } = {}

Types.quadruped = function(b)
	-- Chibi-Proportionen: großer Kopf, runder Körper, kurze dicke Beine
	local s = b.spec
	local legH = if s.legs == "short" then 0.38 elseif s.legs == "long" then 0.85 else 0.55
	local bodyY = legH + 0.5
	b.bodyY = bodyY
	local bodySize = Vector3.new(1.3, 1.05, 1.7)
	b.add("Body", "ellipsoid", bodySize, Vector3.new(0, bodyY, 0.1), nil, "body")
	if s.belly then
		b.add("Belly", "ellipsoid", Vector3.new(1.0, 0.75, 1.35), Vector3.new(0, bodyY - 0.2, 0.05), nil, "belly")
	end
	spots(b, s.pattern, Vector3.new(0, bodyY, 0.1), bodySize)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			b.add(
				"Leg",
				"ellipsoid",
				Vector3.new(0.5, legH + 0.55, 0.52),
				Vector3.new(sx * 0.4, legH / 2 + 0.2, sz * 0.55 + 0.1),
				nil,
				"body"
			)
			b.add(
				"Paw",
				"ellipsoid",
				Vector3.new(0.52, 0.26, 0.58),
				Vector3.new(sx * 0.4, 0.13, sz * 0.55 + 0.04),
				nil,
				if s.belly then "belly" else "accent"
			)
		end
	end
	local neck = if b.spec.type == "dragon" then 0.45 else 0
	local head = Vector3.new(0, bodyY + 0.85 + neck, -0.95 - neck * 0.4)
	if neck > 0 then
		b.add(
			"Neck",
			"ellipsoid",
			Vector3.new(0.65, 1.25, 0.65),
			Vector3.new(0, bodyY + 0.55, -0.75),
			rad(-30, 0, 0),
			"body"
		)
	end
	local r = 0.64
	local half = Vector3.new(0.65, 0.6, 0.6)
	b.add("Head", "ellipsoid", half * 2, head, nil, "body")
	local snout = head + Vector3.new(0, -0.28, -0.5)
	local snoutHalf = Vector3.new(0.31, 0.21, 0.23)
	b.add("Snout", "ellipsoid", snoutHalf * 2, snout, nil, if s.belly then "belly" else "accent")
	b.add("Nose", "ellipsoid", Vector3.new(0.22, 0.15, 0.14), surf(snout, snoutHalf, 0, 0.1), nil, "fixed", BLACK)
	face(b, head, half, {
		spread = 0.28,
		y = 0.1,
		size = 0.3,
		mouth = surf(snout, snoutHalf, 0, -0.1) + Vector3.new(0, 0, -0.01),
		noMouth = s.beak ~= nil,
	})
	ears(b, s.ears, head, r)
	horns(b, s.horns, head, r)
	if s.mane then
		b.add(
			"Mane",
			"ellipsoid",
			Vector3.new(1.45, 1.35, 0.8),
			Vector3.new(0, bodyY + 0.5, -0.6),
			rad(-15, 0, 0),
			"accent"
		)
	end
	if s.tusks then
		for _, sx in ipairs({ -1, 1 }) do
			b.add(
				"Tusk",
				"cylinder",
				Vector3.new(0.4, 0.11, 0.11),
				head + Vector3.new(sx * 0.22, -0.5, -0.6),
				rad(0, 0, 90),
				"fixed",
				WHITE
			)
		end
	end
	if s.beak then
		b.add(
			"Beak",
			"wedge",
			Vector3.new(0.32, 0.3, 0.5),
			head + Vector3.new(0, -0.15, -0.8),
			rad(0, 180, 0),
			"fixed",
			Color3.fromRGB(255, 190, 50)
		)
	end
	-- Schwanz
	local tailBase = Vector3.new(0, bodyY + 0.15, 0.95)
	if s.tail == "long" then
		local len = if b.spec.type == "dragon" then 1.8 else 1.1
		b.add(
			"Tail",
			"cylinder",
			Vector3.new(len, 0.26, 0.26),
			tailBase + Vector3.new(0, 0.25, len * 0.4),
			rad(0, 90, -35),
			"body"
		)
		b.add(
			"TailTip",
			"ellipsoid",
			Vector3.new(0.38, 0.38, 0.46),
			tailBase + Vector3.new(0, 0.55, len * 0.8),
			nil,
			"accent"
		)
	elseif s.tail == "bushy" then
		b.add(
			"Tail",
			"ellipsoid",
			Vector3.new(0.6, 0.6, 1.2),
			tailBase + Vector3.new(0, 0.35, 0.4),
			rad(35, 0, 0),
			"body"
		)
		b.add(
			"TailTip",
			"ellipsoid",
			Vector3.new(0.44, 0.44, 0.44),
			tailBase + Vector3.new(0, 0.74, 0.84),
			nil,
			"accent"
		)
	elseif s.tail == "short" then
		b.add("Tail", "ball", Vector3.new(0.42, 0.42, 0.42), tailBase + Vector3.new(0, 0.1, 0.05), nil, "belly")
	end
	wings(b, s.wings, Vector3.new(0, bodyY + 0.35, -0.05), if b.spec.type == "dragon" then 1.25 else 1)
	return head, r, false
end

Types.dragon = function(b)
	if not b.spec.tail then
		b.spec = table.clone(b.spec)
		b.spec.tail = "long"
	end
	local head, r, hover = Types.quadruped(b)
	-- Rückenzacken
	local y = (b.bodyY or 1) + 0.55
	for i = 0, 3 do
		b.add(
			"Spike",
			"wedge",
			Vector3.new(0.14, 0.34, 0.32),
			Vector3.new(0, y - i * 0.04, -0.35 + i * 0.36),
			nil,
			"accent"
		)
	end
	return head, r, hover
end

Types.biped = function(b)
	local s = b.spec
	for _, sx in ipairs({ -1, 1 }) do
		b.add("Leg", "ellipsoid", Vector3.new(0.5, 0.75, 0.55), Vector3.new(sx * 0.32, 0.35, 0), nil, "body")
		b.add(
			"Foot",
			"ellipsoid",
			Vector3.new(0.5, 0.25, 0.7),
			Vector3.new(sx * 0.32, 0.1, -0.12),
			nil,
			if s.belly then "belly" else "accent"
		)
	end
	b.add("Body", "ellipsoid", Vector3.new(1.35, 1.55, 1.05), Vector3.new(0, 1.3, 0), nil, "body")
	if s.belly then
		b.add("Belly", "ellipsoid", Vector3.new(0.95, 1.1, 0.5), Vector3.new(0, 1.22, -0.33), nil, "belly")
	end
	for _, sx in ipairs({ -1, 1 }) do
		b.add(
			"Arm",
			"ellipsoid",
			Vector3.new(0.38, 1.1, 0.4),
			Vector3.new(sx * 0.82, 1.3, -0.05),
			rad(0, 0, sx * 18),
			"body"
		)
		b.add(
			"Hand",
			"ball",
			Vector3.new(0.34, 0.34, 0.34),
			Vector3.new(sx * 0.98, 0.8, -0.08),
			nil,
			if s.belly then "belly" else "accent"
		)
	end
	local head = Vector3.new(0, 2.6, -0.05)
	local r = 0.68
	local half = Vector3.new(0.7, 0.64, 0.62)
	b.add("Head", "ellipsoid", half * 2, head, nil, "body")
	local muzzle = head + Vector3.new(0, -0.22, -0.46)
	local muzzleHalf = Vector3.new(0.4, 0.28, 0.2)
	b.add("Face", "ellipsoid", muzzleHalf * 2, muzzle, nil, if s.belly then "belly" else "accent")
	b.add("Nose", "ellipsoid", Vector3.new(0.22, 0.15, 0.14), surf(muzzle, muzzleHalf, 0, 0.08), nil, "fixed", BLACK)
	face(b, head, half, {
		spread = 0.27,
		y = 0.16,
		size = 0.32,
		mouth = surf(muzzle, muzzleHalf, 0, -0.1) + Vector3.new(0, 0, -0.01),
	})
	ears(b, s.ears, head, r)
	horns(b, s.horns, head, r)
	if s.tail == "long" then
		b.add("Tail", "cylinder", Vector3.new(1.3, 0.18, 0.18), Vector3.new(0, 1.0, 0.95), rad(0, 90, -40), "body")
	end
	wings(b, s.wings, Vector3.new(0, 1.6, 0.3), 1)
	return head, r, false
end

Types.bird = function(b)
	local s = b.spec
	local legH = if s.legs == "long" then 1.1 else 0.35
	local legColor = Color3.fromRGB(255, 170, 60)
	for _, sx in ipairs({ -1, 1 }) do
		b.add(
			"Leg",
			"cylinder",
			Vector3.new(legH + 0.1, 0.12, 0.12),
			Vector3.new(sx * 0.2, legH / 2, 0),
			rad(0, 0, 90),
			"fixed",
			legColor
		)
		b.add("Foot", "block", Vector3.new(0.22, 0.06, 0.32), Vector3.new(sx * 0.2, 0.03, -0.1), nil, "fixed", legColor)
	end
	local bodyY = legH + 0.55
	b.add("Body", "ellipsoid", Vector3.new(1.1, 1.15, 1.3), Vector3.new(0, bodyY, 0), nil, "body")
	if s.belly then
		b.add("Belly", "ellipsoid", Vector3.new(0.8, 0.85, 0.55), Vector3.new(0, bodyY - 0.08, -0.38), nil, "belly")
	end
	spots(b, s.pattern, Vector3.new(0, bodyY, 0), Vector3.new(1.1, 1.15, 1.3))
	local neck = s.neck or 1
	local head = Vector3.new(0, bodyY + 0.75 + (neck - 1) * 1.3, -0.45)
	if neck > 1 then
		b.add(
			"Neck",
			"cylinder",
			Vector3.new((neck - 1) * 1.4 + 0.4, 0.26, 0.26),
			Vector3.new(0, bodyY + 0.45 + (neck - 1) * 0.65, -0.4),
			rad(0, 0, 90),
			"body"
		)
	end
	local r = 0.5
	b.add("Head", "ball", Vector3.new(1.0, 1.0, 1.0), head, nil, "body")
	face(b, head, Vector3.new(0.5, 0.5, 0.5), { spread = 0.21, y = 0.1, size = 0.25, noMouth = true })
	local beakColor = b.c.accentRaw
	if s.beak == "short" then
		b.add(
			"Beak",
			"wedge",
			Vector3.new(0.26, 0.22, 0.38),
			head + Vector3.new(0, -0.12, -0.6),
			rad(0, 180, 0),
			"fixed",
			Color3.fromRGB(255, 180, 40)
		)
	elseif s.beak == "long" then
		b.add(
			"Beak",
			"cylinder",
			Vector3.new(0.8, 0.1, 0.1),
			head + Vector3.new(0, -0.22, -0.75),
			rad(0, 90, -25),
			"fixed",
			beakColor
		)
	elseif s.beak == "big" then
		b.add(
			"Beak",
			"ellipsoid",
			Vector3.new(0.42, 0.45, 1.05),
			head + Vector3.new(0, -0.12, -0.85),
			rad(-10, 0, 0),
			"fixed",
			beakColor
		)
	end
	ears(b, s.ears, head, r)
	horns(b, s.horns, head, r)
	if s.wings == "bat" or s.wings == "flipper" then
		wings(b, s.wings, Vector3.new(0, bodyY + 0.1, 0.05), 0.9)
	else
		for _, sx in ipairs({ -1, 1 }) do
			b.add(
				"Wing",
				"ellipsoid",
				Vector3.new(0.18, 0.75, 1.05),
				Vector3.new(sx * 0.58, bodyY + 0.05, 0.08),
				rad(10, 0, -sx * 12),
				"accent"
			)
		end
	end
	if s.tail == "long" then
		b.add(
			"Tail",
			"block",
			Vector3.new(0.35, 0.08, 1.3),
			Vector3.new(0, bodyY - 0.15, 1.05),
			rad(25, 0, 0),
			"accent"
		)
	elseif s.tail == "fan" then
		for i = -2, 2 do
			b.add(
				"Feather",
				"ellipsoid",
				Vector3.new(0.3, 0.08, 1.2),
				Vector3.new(i * 0.18, bodyY + 0.1 + math.abs(i) * -0.05, 0.95),
				rad(35, i * 18, 0),
				if i % 2 == 0 then "accent" else "belly"
			)
		end
	else
		b.add(
			"Tail",
			"wedge",
			Vector3.new(0.45, 0.12, 0.45),
			Vector3.new(0, bodyY - 0.2, 0.75),
			rad(20, 0, 0),
			"accent"
		)
	end
	return head, r, false
end

Types.fish = function(b)
	local s = b.spec
	local y = 1.0
	local head: Vector3
	if s.flat then
		b.add("Body", "ellipsoid", Vector3.new(2.6, 0.38, 1.7), Vector3.new(0, y, 0), nil, "body")
		b.add("Belly", "ellipsoid", Vector3.new(2.2, 0.3, 1.4), Vector3.new(0, y - 0.07, 0), nil, "belly")
		for _, sx in ipairs({ -1, 1 }) do
			b.add("Horn", "ellipsoid", Vector3.new(0.18, 0.12, 0.5), Vector3.new(sx * 0.35, y, -0.95), nil, "body")
		end
		head = Vector3.new(0, y + 0.1, -0.6)
		eyes(b, Vector3.new(0, y + 0.2, -0.7), 0.4, 0.22)
		smile(b, Vector3.new(0, y - 0.02, -0.86), 0.2)
		b.add("Tail", "cylinder", Vector3.new(1.8, 0.08, 0.08), Vector3.new(0, y, 1.6), rad(0, 90, 0), "body")
		return head, 0.4, true
	end
	b.add("Body", "ellipsoid", Vector3.new(0.95, 1.05, 2.3), Vector3.new(0, y, 0), nil, "body")
	if s.belly then
		b.add("Belly", "ellipsoid", Vector3.new(0.8, 0.6, 2.0), Vector3.new(0, y - 0.25, -0.05), nil, "belly")
	end
	spots(b, s.pattern, Vector3.new(0, y, 0), Vector3.new(0.95, 1.05, 2.3))
	head = Vector3.new(0, y + 0.1, -0.75)
	face(b, Vector3.new(0, y, 0), Vector3.new(0.475, 0.525, 1.15), { spread = 0.24, y = 0.14, size = 0.26 })
	b.add("Fin", "wedge", Vector3.new(0.1, 0.55, 0.7), Vector3.new(0, y + 0.7, 0.1), nil, "body")
	for _, sx in ipairs({ -1, 1 }) do
		b.add(
			"SideFin",
			"ellipsoid",
			Vector3.new(0.08, 0.3, 0.55),
			Vector3.new(sx * 0.5, y - 0.2, -0.3),
			rad(0, 0, sx * 45),
			"body"
		)
	end
	if s.tail == "fin" then
		b.add("Fluke", "ellipsoid", Vector3.new(1.4, 0.12, 0.55), Vector3.new(0, y, 1.35), nil, "body")
	elseif s.tail == "fan" then
		for _, sy in ipairs({ -1, 1 }) do
			b.add(
				"TailFin",
				"ellipsoid",
				Vector3.new(0.1, 0.75, 0.6),
				Vector3.new(0, y + sy * 0.35, 1.3),
				rad(-sy * 35, 0, 0),
				"accent"
			)
		end
	else
		b.add("TailFin", "wedge", Vector3.new(0.1, 0.8, 0.6), Vector3.new(0, y, 1.35), nil, "body")
	end
	if s.horns == "single" then
		b.add(
			"Horn",
			"cylinder",
			Vector3.new(1.4, 0.1, 0.1),
			Vector3.new(0, y + 0.15, -1.75),
			rad(0, 90, 0),
			"fixed",
			Color3.fromRGB(250, 245, 225)
		)
	end
	wings(b, s.wings, Vector3.new(0, y + 0.2, 0), 0.8)
	return head, 0.45, true
end

Types.crab = function(b)
	b.add("Body", "ellipsoid", Vector3.new(1.55, 0.65, 1.15), Vector3.new(0, 0.55, 0), nil, "body")
	b.add("Top", "ellipsoid", Vector3.new(1.2, 0.3, 0.85), Vector3.new(0, 0.8, 0), nil, "accent")
	for _, sx in ipairs({ -1, 1 }) do
		b.add(
			"Stalk",
			"cylinder",
			Vector3.new(0.45, 0.08, 0.08),
			Vector3.new(sx * 0.22, 1.0, -0.35),
			rad(0, 0, 90),
			"body"
		)
		b.add(
			"Claw",
			"ellipsoid",
			Vector3.new(0.55, 0.42, 0.65),
			Vector3.new(sx * 1.0, 0.65, -0.65),
			rad(0, sx * 20, 0),
			"body"
		)
		b.add("ClawTip", "wedge", Vector3.new(0.2, 0.3, 0.35), Vector3.new(sx * 1.05, 0.72, -1.0), nil, "accent")
		for i = -1, 1 do
			b.add(
				"Leg",
				"block",
				Vector3.new(0.6, 0.1, 0.1),
				Vector3.new(sx * 0.85, 0.35, i * 0.3 + 0.15),
				rad(0, 0, sx * 35),
				"body"
			)
		end
	end
	eyes(b, Vector3.new(0, 1.28, -0.4), 0.22, 0.27)
	smile(b, surf(Vector3.new(0, 0.55, 0), Vector3.new(0.775, 0.325, 0.575), 0, -0.02), 0.24)
	for _, sx in ipairs({ -1, 1 }) do
		local blush = b.add(
			"Blush",
			"ellipsoid",
			Vector3.new(0.24, 0.12, 0.08),
			surf(Vector3.new(0, 0.55, 0), Vector3.new(0.775, 0.325, 0.575), sx * 0.42, 0.02),
			nil,
			"fixed",
			BLUSH
		)
		blush.Transparency = 0.1
	end
	return Vector3.new(0, 1.0, -0.3), 0.35, false
end

Types.turtle = function(b)
	b.add("Rim", "ellipsoid", Vector3.new(1.8, 0.35, 2.05), Vector3.new(0, 0.45, 0), nil, "body")
	b.add("Shell", "ellipsoid", Vector3.new(1.6, 1.05, 1.85), Vector3.new(0, 0.7, 0.02), nil, "accent")
	for i = 0, 2 do
		b.add(
			"Plate",
			"ellipsoid",
			Vector3.new(0.45, 0.2, 0.45),
			Vector3.new((i - 1) * 0.42, 1.15 - math.abs(i - 1) * 0.12, 0),
			nil,
			"body"
		)
	end
	local head = Vector3.new(0, 0.78, -1.3)
	local half = Vector3.new(0.42, 0.39, 0.42)
	b.add("Head", "ellipsoid", half * 2, head, nil, "body")
	face(b, head, half, { spread = 0.17, y = 0.08, size = 0.22, mouthY = -0.14 })
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			b.add(
				"Flipper",
				"ellipsoid",
				Vector3.new(0.75, 0.14, 0.4),
				Vector3.new(sx * 0.95, 0.3, sz * 0.65),
				rad(0, sx * sz * 25, 0),
				"body"
			)
		end
	end
	return head, 0.3, false
end

Types.octopus = function(b)
	local y = 1.55
	b.add("Head", "ellipsoid", Vector3.new(1.45, 1.6, 1.4), Vector3.new(0, y, 0), nil, "body")
	b.add("Spot", "ellipsoid", Vector3.new(0.4, 0.3, 0.15), Vector3.new(0.35, y + 0.45, -0.6), nil, "accent")
	b.add("Spot", "ellipsoid", Vector3.new(0.3, 0.25, 0.15), Vector3.new(-0.4, y + 0.2, -0.62), nil, "accent")
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		b.add(
			"Tentacle",
			"ellipsoid",
			Vector3.new(0.3, 1.2, 0.3),
			Vector3.new(0, 0.5, 0) + dir * 0.65,
			Vector3.new(-dir.Z * 0.6, 0, dir.X * 0.6),
			"body"
		)
		b.add("TentacleTip", "ball", Vector3.new(0.24, 0.24, 0.24), Vector3.new(0, 0.05, 0) + dir * 1.0, nil, "accent")
	end
	face(
		b,
		Vector3.new(0, y, 0),
		Vector3.new(0.725, 0.8, 0.7),
		{ spread = 0.3, y = -0.08, size = 0.38, mouthY = -0.45 }
	)
	return Vector3.new(0, y, 0), 0.75, false
end

Types.seal = function(b)
	local s = b.spec
	b.add("Body", "ellipsoid", Vector3.new(1.15, 1.0, 2.1), Vector3.new(0, 0.6, 0.15), rad(-12, 0, 0), "body")
	if s.belly then
		b.add("Belly", "ellipsoid", Vector3.new(0.9, 0.7, 1.7), Vector3.new(0, 0.48, -0.05), rad(-12, 0, 0), "belly")
	end
	local head = Vector3.new(0, 1.42, -0.85)
	local half = Vector3.new(0.53, 0.5, 0.5)
	b.add("Head", "ellipsoid", half * 2, head, nil, "body")
	local snout = head + Vector3.new(0, -0.2, -0.42)
	local snoutHalf = Vector3.new(0.3, 0.19, 0.2)
	b.add("Snout", "ellipsoid", snoutHalf * 2, snout, nil, if s.belly then "belly" else "body")
	b.add("Nose", "ellipsoid", Vector3.new(0.2, 0.13, 0.12), surf(snout, snoutHalf, 0, 0.08), nil, "fixed", BLACK)
	face(b, head, half, {
		spread = 0.22,
		y = 0.12,
		size = 0.27,
		mouth = surf(snout, snoutHalf, 0, -0.08) + Vector3.new(0, 0, -0.01),
	})
	for _, sx in ipairs({ -1, 1 }) do
		b.add(
			"Flipper",
			"ellipsoid",
			Vector3.new(0.7, 0.12, 0.4),
			Vector3.new(sx * 0.6, 0.25, -0.35),
			rad(0, sx * 25, sx * -15),
			"body"
		)
		if s.tusks then
			b.add(
				"Tusk",
				"cylinder",
				Vector3.new(0.6, 0.1, 0.1),
				head + Vector3.new(sx * 0.13, -0.5, -0.45),
				rad(0, 0, 90),
				"fixed",
				WHITE
			)
		end
	end
	b.add("Tail", "ellipsoid", Vector3.new(0.9, 0.12, 0.45), Vector3.new(0, 0.2, 1.25), nil, "body")
	return head, 0.43, false
end

Types.frog = function(b)
	b.add("Body", "ellipsoid", Vector3.new(1.35, 0.95, 1.35), Vector3.new(0, 0.55, 0), nil, "body")
	b.add("Belly", "ellipsoid", Vector3.new(1.0, 0.6, 0.8), Vector3.new(0, 0.42, -0.35), nil, "belly")
	for _, sx in ipairs({ -1, 1 }) do
		local e = Vector3.new(sx * 0.38, 1.05, -0.32)
		b.add("EyeBump", "ball", Vector3.new(0.5, 0.5, 0.5), e, nil, "body")
		b.add("Eye", "ball", Vector3.new(0.36, 0.36, 0.36), e + Vector3.new(0, 0.05, -0.13), nil, "fixed", b.c.eyes)
		b.add("Pupil", "ellipsoid", Vector3.new(0.24, 0.26, 0.1), e + Vector3.new(0, 0.05, -0.3), nil, "fixed", BLACK)
		b.add("Shine", "ball", Vector3.one * 0.1, e + Vector3.new(0.05, 0.12, -0.35), nil, "fixed", WHITE)
		b.add("Leg", "ellipsoid", Vector3.new(0.45, 0.35, 0.9), Vector3.new(sx * 0.6, 0.2, 0.35), nil, "body")
		b.add("Hand", "ellipsoid", Vector3.new(0.3, 0.15, 0.35), Vector3.new(sx * 0.45, 0.08, -0.55), nil, "belly")
	end
	local bodyC, bodyH = Vector3.new(0, 0.55, 0), Vector3.new(0.675, 0.475, 0.675)
	smile(b, surf(bodyC, bodyH, 0, 0.04), 0.46, 14)
	for _, sx in ipairs({ -1, 1 }) do
		local blush = b.add(
			"Blush",
			"ellipsoid",
			Vector3.new(0.26, 0.13, 0.08),
			surf(bodyC, bodyH, sx * 0.44, 0.02),
			nil,
			"fixed",
			BLUSH
		)
		blush.Transparency = 0.1
	end
	return Vector3.new(0, 0.95, -0.2), 0.45, false
end

Types.snake = function(b)
	-- zusammengerollt wie eine Zimtschnecke: überlappende Kugeln in zwei Windungen
	local s = b.spec
	local n = 16
	for i = 0, n - 1 do
		local t = i / (n - 1)
		local a = t * math.pi * 3.6
		local r = 0.85 - t * 0.45
		local d = 0.78 - t * 0.26
		b.add(
			"Coil",
			"ball",
			Vector3.one * d,
			Vector3.new(math.cos(a) * r, 0.32 + t * 0.5, math.sin(a) * r),
			nil,
			if i % 4 == 2 and s.pattern then "accent" else "body"
		)
	end
	b.add("Neck", "ball", Vector3.one * 0.52, Vector3.new(0, 1.05, -0.12), nil, "body")
	b.add("Neck", "ball", Vector3.one * 0.46, Vector3.new(0, 1.38, -0.3), nil, "body")
	local head = Vector3.new(0, 1.72, -0.5)
	local half = Vector3.new(0.45, 0.33, 0.48)
	b.add("Head", "ellipsoid", half * 2, head, nil, "body")
	face(b, head, half, { spread = 0.2, y = 0.1, size = 0.25, mouthY = -0.13 })
	b.add(
		"Tongue",
		"block",
		Vector3.new(0.07, 0.03, 0.32),
		surf(head, half, 0, -0.18) + Vector3.new(0, 0, -0.14),
		nil,
		"fixed",
		Color3.fromRGB(230, 60, 90)
	)
	return head, 0.4, false
end

Types.jelly = function(b)
	local y = 1.9
	local bell = b.add("Bell", "ellipsoid", Vector3.new(1.7, 1.2, 1.7), Vector3.new(0, y, 0), nil, "body")
	bell.Transparency = 0.25
	local core = b.add("Core", "ball", Vector3.new(0.8, 0.8, 0.8), Vector3.new(0, y, 0), nil, "accent")
	core.Material = Enum.Material.Neon
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local p = b.add(
			"Tentacle",
			"cylinder",
			Vector3.new(1.4, 0.08, 0.08),
			Vector3.new(math.cos(a) * 0.45, y - 1.1, math.sin(a) * 0.45),
			rad(0, 0, 90 + math.cos(a) * 8),
			"accent"
		)
		p.Transparency = 0.2
	end
	face(
		b,
		Vector3.new(0, y, 0),
		Vector3.new(0.85, 0.6, 0.85),
		{ spread = 0.26, y = -0.04, size = 0.27, mouthY = -0.3 }
	)
	return Vector3.new(0, y, 0), 0.8, true
end

Types.spirit = function(b)
	local y = 1.8
	b.add("Orb", "ellipsoid", Vector3.new(1.35, 1.45, 1.35), Vector3.new(0, y, 0), nil, "body")
	for i = 1, 4 do
		local p = b.add(
			"Wisp",
			"ball",
			Vector3.new(1, 1, 1) * (1.0 - i * 0.18),
			Vector3.new(math.sin(i) * 0.15, y - 0.45 * i, 0.25 * i),
			nil,
			"body"
		)
		p.Transparency = 0.15 * i
	end
	local ring = b.add("Ring", "cylinder", Vector3.new(0.1, 2.3, 2.3), Vector3.new(0, y, 0), rad(15, 0, 90), "accent")
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.3
	for _, sx in ipairs({ -1, 1 }) do
		local e = b.add(
			"Eye",
			"ellipsoid",
			Vector3.new(0.25, 0.4, 0.1),
			Vector3.new(sx * 0.25, y + 0.1, -0.66),
			nil,
			"fixed",
			b.c.eyes
		)
		e.Material = Enum.Material.Neon
		local blush = b.add(
			"Blush",
			"ellipsoid",
			Vector3.new(0.24, 0.12, 0.08),
			surf(Vector3.new(0, y, 0), Vector3.new(0.675, 0.725, 0.675), sx * 0.42, -0.14),
			nil,
			"fixed",
			BLUSH
		)
		blush.Transparency = 0.15
	end
	return Vector3.new(0, y, 0), 0.7, true
end

------------------------------------------------------------------------------------------
-- Öffentliche API
------------------------------------------------------------------------------------------
function AnimalModels.scaleOf(animalId: string, evo: number?): number
	local a = Animals.ById[animalId]
	if not a then
		return 1
	end
	local rarity = Rarities.ById[a.rarity]
	return (a.model.scale or 1) * (if rarity then rarity.sizeScale else 1) * (1 + 0.1 * (evo or 0))
end

function AnimalModels.build(animalId: string, evo: number?, sizeFactor: number?): Model
	local animal = Animals.ById[animalId]
	local model = Instance.new("Model")
	model.Name = animalId
	if not animal then
		Util.root(model, CFrame.new())
		return model
	end
	local e = math.clamp(evo or 0, 0, 3)
	local spec = animal.model
	local S = AnimalModels.scaleOf(animalId, e) * (sizeFactor or 1)
	local bodyMat = Util.material(spec.material, Enum.Material.SmoothPlastic)
	local body = Util.color(spec.body)
	local accent = Util.color(spec.accent or spec.body)
	local belly = Util.color(spec.belly or spec.accent or spec.body)
	local accentRaw = accent
	if e == 1 then
		body = body:Lerp(GOLD, 0.6)
		accent = accent:Lerp(GOLD, 0.35)
		belly = belly:Lerp(Color3.fromRGB(255, 240, 180), 0.5)
		bodyMat = Enum.Material.Foil
	elseif e == 2 then
		body = body:Lerp(DIAMOND, 0.6)
		accent = accent:Lerp(WHITE, 0.4)
		belly = belly:Lerp(WHITE, 0.5)
		bodyMat = Enum.Material.Glass
	end
	local colors = {
		body = body,
		accent = accent,
		belly = belly,
		eyes = Util.color(spec.eyes or "#1E1E24"),
		accentRaw = accentRaw,
	}
	local rainbowIndex = 0
	local root = Util.root(model, CFrame.new(), Vector3.new(0.2, 0.2, 0.2))

	local function add(
		name: string,
		shape: string,
		size: Vector3,
		pos: Vector3,
		rot: Vector3?,
		role: string,
		color: Color3?
	): BasePart
		local c: Color3
		if role == "fixed" then
			c = color or WHITE
		else
			c = colors[role] or body
			if e == 3 and (role == "body" or role == "accent") then
				rainbowIndex += 1
				c = RAINBOW[(rainbowIndex % #RAINBOW) + 1]
			end
		end
		local cf = CFrame.new(pos * S)
		if rot then
			cf *= CFrame.Angles(rot.X, rot.Y, rot.Z)
		end
		local mat = if role == "fixed" then Enum.Material.SmoothPlastic else bodyMat
		if spec.glow and role == "accent" and e < 2 and mat == Enum.Material.SmoothPlastic then
			mat = Enum.Material.Neon
		end
		local p = Util.part(model, {
			name = name,
			shape = shape,
			size = size * S,
			cf = cf,
			color = c,
			material = mat,
			transparency = if e == 2 and role ~= "fixed" then 0.12 else 0,
			reflectance = if e == 2 then 0.15 elseif e == 1 then 0.1 else 0,
			shadow = S > 0.6,
		})
		return p
	end
	local builder: Builder = { spec = spec, c = colors, add = add }

	local typeFn = Types[spec.type] or Types.quadruped
	local head, headR, hover = typeFn(builder)
	if spec.hat then
		hat(builder, spec.hat, head, headR)
	end
	if spec.halo then
		halo(builder, head, headR)
	end
	-- Effekte
	local fxPart = model:FindFirstChild("Body")
		or model:FindFirstChild("Head")
		or model:FindFirstChild("Orb")
		or model:FindFirstChild("Bell")
		or root
	if spec.particle then
		Util.particles(fxPart :: Instance, spec.particle, accent, 0.8)
	end
	if spec.glow or e >= 2 then
		Util.light(root, if e == 3 then Color3.fromRGB(255, 160, 255) else accent, 8 * S, 1.2)
	end
	if e == 1 then
		Util.particles(fxPart :: Instance, "sparkle", GOLD, 0.5)
	elseif e == 2 then
		Util.particles(fxPart :: Instance, "sparkle", DIAMOND, 0.8)
	elseif e == 3 then
		Util.particles(fxPart :: Instance, "rainbow", nil, 1)
	end
	-- Seltenheit sichtbar machen: Glitzer ab Episch, Leuchtring am Boden ab Mythisch,
	-- Regenbogen-Ring bei Geheim/Exklusiv (Entwicklungsstufen haben eigene Effekte)
	local rarity = Rarities.ById[animal.rarity]
	if rarity and rarity.effect and e == 0 then
		local rc = Util.color(rarity.color)
		if rarity.effect == "sparkle" then
			Util.particles(fxPart :: Instance, "sparkle", rc, 0.35)
		else
			local ringColor = if rarity.effect == "rainbow" then Util.color(rarity.color2) else rc
			local ring = add(
				"AuraRing",
				"cylinder",
				Vector3.new(0.06, 2.6, 2.6),
				Vector3.new(0, 0.04, 0),
				rad(0, 0, 90),
				"fixed",
				ringColor
			)
			ring.Material = Enum.Material.Neon
			ring.Transparency = 0.55
			ring.CastShadow = false
			Util.particles(fxPart :: Instance, if rarity.effect == "rainbow" then "rainbow" else "sparkle", rc, 0.6)
			if not spec.glow then
				Util.light(root, ringColor, 7 * S, 0.9)
			end
		end
	end
	model:SetAttribute("Kind", spec.type)
	model:SetAttribute("Rarity", animal.rarity)

	local height = (head.Y + headR * 1.6) * S
	model:SetAttribute("AnimalId", animalId)
	model:SetAttribute("Evo", e)
	model:SetAttribute("Height", height)
	model:SetAttribute("Hover", hover)
	model:SetAttribute("Scale", S)
	return model
end

return AnimalModels
