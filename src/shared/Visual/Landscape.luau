--!strict
-- Gestaltete Inseln im Cartoon-Stil: abgerundete Grasplatte mit überhängender Kante und
-- „Tropfen“, geschichtete Klippe, Sandstrand mit Hügeln, nasser Saum und Gischt. Dazu kleine
-- Inselchen für den Ozean. Genutzt für Spielerinseln, Hafen-Insel (Hub) und freie Grundstücke.
--
-- Gischt-Teile tragen den Tag "Foam" (der Client lässt sie sanft pulsieren).

local CollectionService = game:GetService("CollectionService")

local Util = require(script.Parent.Util)
local Props = require(script.Parent.Props)

local Landscape = {}

export type RNGLike = { next: (any) -> number }

-- Abgerundete Platte aus Teilen: zwei Quader + vier Eckzylinder
function Landscape.slab(
	parent: Instance,
	name: string,
	cx: number,
	cz: number,
	w: number,
	d: number,
	radius: number,
	bottom: number,
	top: number,
	color: Color3,
	material: Enum.Material,
	collide: boolean,
	shadow: boolean?
): { BasePart }
	local r = math.min(radius, w / 2 - 0.05, d / 2 - 0.05)
	local h = top - bottom
	local y = (top + bottom) / 2
	local list = {}
	local function add(shape: string, size: Vector3, cf: CFrame)
		table.insert(
			list,
			Util.part(parent, {
				name = name,
				shape = shape,
				size = size,
				cf = cf,
				color = color,
				material = material,
				collide = collide,
				shadow = shadow ~= false,
			})
		)
	end
	add("block", Vector3.new(w - 2 * r, h, d), CFrame.new(cx, y, cz))
	add("block", Vector3.new(w, h, d - 2 * r), CFrame.new(cx, y, cz))
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			add(
				"cylinder",
				Vector3.new(h, 2 * r, 2 * r),
				CFrame.new(cx + sx * (w / 2 - r), y, cz + sz * (d / 2 - r)) * Util.vcyl()
			)
		end
	end
	return list
end

-- Punkte entlang des Umrisses einer abgerundeten Platte (Mittelpunkt 0,0), etwa alle `step`
-- Studs. Jeder Punkt: Position (x, z) und Außennormale (nx, nz).
function Landscape.outline(w: number, d: number, radius: number, step: number): { { number } }
	local r = math.min(radius, w / 2, d / 2)
	local hw, hd = w / 2 - r, d / 2 - r
	local pts = {}
	-- Segmente im Uhrzeigersinn: gerade Kante, dann Viertelkreis
	local edges = {
		{ -hw, hd + r, hw, hd + r, 0, 1, hw, hd, 0 }, -- vorne (+Z), danach Ecke +X+Z
		{ hw + r, hd, hw + r, -hd, 1, 0, hw, -hd, -math.pi / 2 }, -- rechts (+X)
		{ hw, -hd - r, -hw, -hd - r, 0, -1, -hw, -hd, math.pi }, -- hinten (-Z)
		{ -hw - r, -hd, -hw - r, hd, -1, 0, -hw, hd, math.pi / 2 }, -- links (-X)
	}
	for _, e in ipairs(edges) do
		local len = math.sqrt((e[3] - e[1]) ^ 2 + (e[4] - e[2]) ^ 2)
		local n = math.max(1, math.floor(len / step + 0.5))
		for i = 0, n - 1 do
			local t = (i + 0.5) / n
			table.insert(pts, { e[1] + (e[3] - e[1]) * t, e[2] + (e[4] - e[2]) * t, e[5], e[6] })
		end
		-- Ecke: Viertelkreis um (e[7], e[8]), beginnend bei der Normalen dieser Kante
		local arc = r * math.pi / 2
		local m = math.max(1, math.floor(arc / step + 0.5))
		local a0 = math.atan2(e[6], e[5])
		for i = 0, m - 1 do
			local a = a0 - (i + 0.5) / m * math.pi / 2
			local nx, nz = math.cos(a), math.sin(a)
			table.insert(pts, { e[7] + nx * r, e[8] + nz * r, nx, nz })
		end
	end
	return pts
end

local function pick<T>(list: { T }, rng: RNGLike): T
	return list[math.floor(rng:next() * #list) + 1]
end
Landscape.pick = pick

local function foamBlob(parent: Instance, cf: CFrame, size: Vector3, color: Color3)
	local f = Util.part(parent, {
		name = "Foam",
		shape = "ellipsoid",
		size = size,
		cf = cf,
		color = color,
		material = Enum.Material.SmoothPlastic,
		transparency = 0.3,
		shadow = false,
	})
	CollectionService:AddTag(f, "Foam")
	return f
end

export type IslandOpts = {
	name: string?,
	cx: number,
	cz: number,
	w: number, -- Breite der Grasfläche (X)
	d: number, -- Tiefe der Grasfläche (Z)
	top: number, -- Oberkante Gras
	radius: number?,
	beach: number?, -- Strandbreite
	look: any,
	rng: RNGLike,
	detail: number?, -- 0..1: Dichte der Kleinteile
	details: number?, -- Anzahl versteckter Details am Strand
}

-- Baut eine gestaltete Insel. Gibt den Ordner und die begehbaren Hauptteile zurück.
function Landscape.island(parent: Instance, o: IslandOpts): (Folder, { [string]: BasePart })
	local look = o.look
	local rng = o.rng
	local folder = Instance.new("Folder")
	folder.Name = o.name or "Landform"
	folder.Parent = parent
	local cx, cz, w, d, top = o.cx, o.cz, o.w, o.d, o.top
	local r = o.radius or math.min(12, math.min(w, d) * 0.18)
	local beach = o.beach or 7
	local detail = o.detail or 1
	local grass = Util.color(look.grass)
	local grassDark = Util.color(look.grassDark)
	local grassDrip = Util.color(look.grassDrip)
	local sand = Util.color(look.sand)
	local wet = Util.color(look.wetSand)
	local cliff1 = Util.color(look.cliff[1])
	local cliff2 = Util.color(look.cliff[2])
	local topMat = Util.material(look.topMaterial, Enum.Material.SmoothPlastic)
	local key: { [string]: BasePart } = {}

	-- Grasplatte (begehbar), überhängende Kante und Klippe
	key.Grass = Landscape.slab(folder, "Grass", cx, cz, w, d, r, top - 1.2, top, grass, topMat, true)[1]
	Landscape.slab(folder, "Lip", cx, cz, w + 1.4, d + 1.4, r + 0.7, top - 2.3, top - 0.7, grassDark, topMat, true)
	key.Ground = Landscape.slab(
		folder,
		"Ground",
		cx,
		cz,
		w + 0.6,
		d + 0.6,
		r + 0.3,
		-2.5,
		top - 1.6,
		cliff1,
		Enum.Material.SmoothPlastic,
		true
	)[1]
	Landscape.slab(
		folder,
		"Strata",
		cx,
		cz,
		w + 1.2,
		d + 1.2,
		r + 0.6,
		0.6,
		1.5,
		cliff2,
		Enum.Material.SmoothPlastic,
		false,
		false
	)

	-- Tropfen an der Graskante
	local dripStep = 6.5 / math.max(0.4, detail)
	for i, pt in ipairs(Landscape.outline(w + 1.4, d + 1.4, r + 0.7, dripStep)) do
		local nx, nz = pt[3], pt[4]
		local hgt = 1.8 + rng:next() * 1.3
		local cf = CFrame.lookAt(
			Vector3.new(cx + pt[1] - nx * 0.4, top - 2.1 - hgt * 0.25, cz + pt[2] - nz * 0.4),
			Vector3.new(cx + pt[1] + nx, top - 2.1 - hgt * 0.25, cz + pt[2] + nz)
		)
		Util.part(folder, {
			name = "Drip",
			shape = "ellipsoid",
			size = Vector3.new(3.4 + rng:next() * 1.4, hgt, 1.6),
			cf = cf,
			color = if i % 3 == 0 then grassDrip else grassDark,
			material = topMat,
			shadow = false,
		})
	end

	-- Strand, nasser Saum, Sandhügel
	key.Beach = Landscape.slab(
		folder,
		"Beach",
		cx,
		cz,
		w + beach * 2,
		d + beach * 2,
		r + beach,
		-2.5,
		1.0,
		sand,
		Enum.Material.SmoothPlastic,
		true
	)[1]
	Landscape.slab(
		folder,
		"WetSand",
		cx,
		cz,
		w + beach * 2 + 5,
		d + beach * 2 + 5,
		r + beach + 2.5,
		-2.5,
		0.4,
		wet,
		Enum.Material.SmoothPlastic,
		true,
		false
	)
	local moundStep = 15 / math.max(0.4, detail)
	for _, pt in ipairs(Landscape.outline(w + beach * 2, d + beach * 2, r + beach, moundStep)) do
		if rng:next() < 0.6 then
			local nx, nz = pt[3], pt[4]
			local cf = CFrame.lookAt(
				Vector3.new(cx + pt[1] - nx * 1.5, 0.75, cz + pt[2] - nz * 1.5),
				Vector3.new(cx + pt[1] + nx, 0.75, cz + pt[2] + nz)
			)
			Util.part(folder, {
				name = "Mound",
				shape = "ellipsoid",
				size = Vector3.new(7 + rng:next() * 6, 1.3 + rng:next() * 0.6, 3.5 + rng:next() * 2),
				cf = cf,
				color = sand,
				material = Enum.Material.SmoothPlastic,
				collide = true,
				shadow = false,
			})
		end
	end

	-- Gischt
	local foam = Util.color(look.foam)
	local foamStep = 11 / math.max(0.4, detail)
	for _, pt in ipairs(Landscape.outline(w + beach * 2 + 7, d + beach * 2 + 7, r + beach + 3.5, foamStep)) do
		local nx, nz = pt[3], pt[4]
		local p = Vector3.new(cx + pt[1], 0.15, cz + pt[2])
		foamBlob(
			folder,
			CFrame.lookAt(p, p + Vector3.new(-nz, 0, nx)),
			Vector3.new(1.8 + rng:next() * 0.8, 0.25, 5 + rng:next() * 2.5),
			foam
		)
	end

	-- Versteckte Kleinigkeiten am Strand
	local nDetails = o.details or 0
	if nDetails > 0 and look.details and #look.details > 0 then
		local spots = Landscape.outline(w + beach, d + beach, r + beach / 2, (2 * (w + d)) / (nDetails + 0.5))
		for i = 1, math.min(nDetails, #spots) do
			local pt = spots[((i * 7) % #spots) + 1]
			local kind = pick(look.details, rng)
			local m = Props.build(kind, 0.8 + rng:next() * 0.3, rng:next())
			m:PivotTo(CFrame.new(cx + pt[1], 1.0, cz + pt[2]) * CFrame.Angles(0, rng:next() * math.pi * 2, 0))
			m.Parent = folder
		end
	end
	return folder, key
end

-- Kleines rundes Inselchen im Ozean (Durchmesser etwa 2·radius)
function Landscape.islet(parent: Instance, x: number, z: number, radius: number, look: any, rng: RNGLike): Model
	local m = Instance.new("Model")
	m.Name = "Islet"
	Util.root(m, CFrame.new(x, 0, z), Vector3.new(0.4, 0.4, 0.4))
	local sand = Util.color(look.sand)
	local grass = Util.color(look.grass)
	local topMat = Util.material(look.topMaterial, Enum.Material.SmoothPlastic)
	local stretch = 0.75 + rng:next() * 0.5
	Util.part(m, {
		name = "Sand",
		shape = "ellipsoid",
		size = Vector3.new(radius * 2 * stretch, 4.4, radius * 2),
		cf = CFrame.new(x, 0.2, z),
		color = sand,
		material = Enum.Material.SmoothPlastic,
		collide = true,
	})
	Util.part(m, {
		name = "Grass",
		shape = "ellipsoid",
		size = Vector3.new(radius * 1.25 * stretch, 3.6, radius * 1.2),
		cf = CFrame.new(x + (rng:next() - 0.5) * radius * 0.3, 1.2, z + (rng:next() - 0.5) * radius * 0.3),
		color = grass,
		material = topMat,
		collide = true,
	})
	local rockColor = Util.color(pick(look.rock, rng))
	for _ = 1, 1 do
		local a = rng:next() * math.pi * 2
		local p = Vector3.new(x + math.cos(a) * radius * 0.8 * stretch, 1.0, z + math.sin(a) * radius * 0.8)
		Util.part(m, {
			name = "Rock",
			size = Vector3.new(2 + rng:next() * 2.5, 1.6 + rng:next() * 1.5, 2 + rng:next() * 2),
			cf = CFrame.new(p) * CFrame.Angles(rng:next() * 0.8, rng:next() * 6, rng:next() * 0.8),
			color = rockColor,
			material = Enum.Material.SmoothPlastic,
			shadow = false,
		})
	end
	-- Pflanzen: ein großes Gewächs und ein paar kleine
	local tall = Props.build(pick(look.tall, rng), 0.9 + rng:next() * 0.4, rng:next())
	tall:PivotTo(CFrame.new(x, 2.6, z) * CFrame.Angles(0, rng:next() * 6.28, 0))
	tall.Parent = m
	for _ = 1, 2 do
		local a = rng:next() * math.pi * 2
		local small = Props.build(pick(look.flora, rng), 0.8 + rng:next() * 0.4, rng:next())
		small:PivotTo(
			CFrame.new(x + math.cos(a) * radius * 0.45, 2.2, z + math.sin(a) * radius * 0.45)
				* CFrame.Angles(0, rng:next() * 6.28, 0)
		)
		small.Parent = m
	end
	local foam = Util.color(look.foam)
	local n = math.clamp(math.floor(radius * 2 * math.pi / 12), 5, 9)
	for i = 1, n do
		local a = (i / n) * math.pi * 2
		local p = Vector3.new(x + math.cos(a) * (radius * stretch + 1.5), 0.15, z + math.sin(a) * (radius + 1.5))
		foamBlob(
			m,
			CFrame.lookAt(p, p + Vector3.new(-math.sin(a), 0, math.cos(a))),
			Vector3.new(1.6, 0.25, 4.5 + rng:next() * 2),
			foam
		)
	end
	m.Parent = parent
	return m
end

return Landscape
