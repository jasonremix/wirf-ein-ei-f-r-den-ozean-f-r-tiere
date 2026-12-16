--!strict
-- Baut eine Welt-Zone: Ozean mit Meeresboden, Hafen-Insel (Hub) mit Portalen, Läden,
-- Bestenlisten und VIP-Lounge, Steg mit Brücken zu den 8 Inselplätzen, Platzhalter für
-- freie Grundstücke, Distanzbojen über dem Ozean und Landschafts-Requisiten im Weltthema.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Worlds = require(Shared.Config.Worlds)
local Layout = require(Shared.Logic.Layout)
local Ballistics = require(Shared.Logic.Ballistics)
local Format = require(Shared.Logic.Format)
local WorldLooks = require(Shared.Config.WorldLooks)
local Util = require(Shared.Visual.Util)
local Props = require(Shared.Visual.Props)
local Landscape = require(Shared.Visual.Landscape)
local TerrainKit = require(Shared.Visual.TerrainKit)
local DecorationModels = require(Shared.Visual.DecorationModels)
local RNG = require(Shared.Logic.RNG)

local WorldBuilder = {}

export type Zone = {
	index: number,
	world: any,
	model: Model,
	portals: { [string]: BasePart },
	plots: { [number]: Model },
	boards: { [string]: Frame },
}

local WHITE = Color3.new(1, 1, 1)

local function part(parent: Instance, opts: Util.PartOpts): BasePart
	return Util.part(parent, opts)
end

-- Lange Teile (Stege, Schwimmerleinen) in Stücke ≤ 2000 Studs zerlegen (Roblox-Grenze 2048)
local function strip(parent: Instance, opts: Util.PartOpts, length: number, axis: string)
	local n = math.max(1, math.ceil(length / 2000))
	local seg = length / n
	local size = opts.size :: Vector3
	for k = 0, n - 1 do
		local off = (k + 0.5) * seg - length / 2
		local o = table.clone(opts)
		o.size = if axis == "x" then Vector3.new(seg, size.Y, size.Z) else Vector3.new(size.X, size.Y, seg)
		o.cf = (opts.cf :: CFrame) * CFrame.new(if axis == "x" then off else 0, 0, if axis == "z" then off else 0)
		part(parent, o)
	end
end

local function placeProp(parent: Instance, kind: string, cf: CFrame, scale: number, variant: number, look: any?)
	local m = Props.build(kind, scale, variant, look)
	m:PivotTo(cf)
	m.Parent = parent
end

local function promptOn(
	parent: Instance,
	action: string,
	actionText: string,
	objectText: string,
	attrs: { [string]: any }?
): ProximityPrompt
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = actionText
	pp.ObjectText = objectText
	pp.HoldDuration = 0
	pp.MaxActivationDistance = 12
	pp.RequiresLineOfSight = false
	pp.KeyboardKeyCode = Enum.KeyCode.E
	pp.GamepadKeyCode = Enum.KeyCode.ButtonX
	pp:SetAttribute("Action", action)
	if attrs then
		for k, v in pairs(attrs) do
			pp:SetAttribute(k, v)
		end
	end
	pp.Parent = parent
	return pp
end

------------------------------------------------------------------------------------------
-- Ozean
------------------------------------------------------------------------------------------
-- Ausdehnung der Meeresfläche einer Zone (breiter als die Wurfbahn, damit kein Rand sichtbar ist)
local SEA_HALF_X = Layout.OceanHalfWidth + 500
local SEA_MIN_Z = Layout.OceanMinZ - 400
local SEA_MAX_Z = 3100
local TOWN_HALF = Layout.TownWidth / 2
local WATER_DEPTH = 12

-- Große, flache Fläche aus Kacheln (Teile dürfen höchstens 2048 Studs lang sein)
local function tiledPlane(
	parent: Instance,
	name: string,
	ox: number,
	top: number,
	thick: number,
	color: Color3,
	mat: Enum.Material,
	transparency: number?
)
	local width = SEA_HALF_X * 2
	local depth = SEA_MAX_Z - SEA_MIN_Z
	local nx, nz = math.ceil(width / 2000), math.ceil(depth / 2000)
	for i = 0, nx - 1 do
		for j = 0, nz - 1 do
			local sx, sz = width / nx, depth / nz
			local plane = part(parent, {
				name = name,
				size = Vector3.new(sx, thick, sz),
				cf = CFrame.new(ox - width / 2 + sx * (i + 0.5), top - thick / 2, SEA_MIN_Z + sz * (j + 0.5)),
				color = color,
				material = mat,
				transparency = transparency or 0,
				shadow = false,
			})
			plane.CanQuery = true
		end
	end
end

local function buildOcean(zone: Model, world: any, look: any, ox: number, rng: any)
	local ocean = Instance.new("Folder")
	ocean.Name = "Ocean"
	ocean.Parent = zone
	-- unsichtbarer Boden: wer durchfällt, landet hier und wird zurückgebracht
	tiledPlane(ocean, "Seabed", ox, -40, 4, Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, 1)
	for _, d in ipairs(ocean:GetChildren()) do
		(d :: BasePart).CanCollide = true
	end
	local style = look.oceanStyle
	local depth = SEA_MAX_Z - SEA_MIN_Z
	if style == "water" then
		-- echtes Terrain-Wasser mit Wellen (Farbe/Wellen stellt der Client je Welt ein)
		TerrainKit.block(
			CFrame.new(ox, -WATER_DEPTH / 2, (SEA_MIN_Z + SEA_MAX_Z) / 2),
			Vector3.new(SEA_HALF_X * 2, WATER_DEPTH, depth),
			Enum.Material.Water
		)
		-- Lagune: heller Grund unter Hub und Inselreihe, darum eine zweite, tiefere Stufe
		local mat = Util.material(look.shallowMaterial, Enum.Material.Sand)
		-- Terrain-Farben gelten weltweit; jede Wasserwelt hat deshalb ihr eigenes Grund-Material
		TerrainKit.setColor(mat, Util.color(look.shallow))
		local span = Layout.TownWidth
		local _, _, hz = Layout.hubCenter(Layout.worldIndexAt(ox))
		local z0, z1 = hz - Layout.HubSize.z / 2 - 45, 110
		TerrainKit.roundedSlab(ox, (z0 + z1) / 2, span + 120, z1 - z0, 60, -WATER_DEPTH, -4, mat)
		TerrainKit.roundedSlab(ox, (z0 + z1) / 2, span + 260, z1 - z0 + 140, 120, -WATER_DEPTH, -8, mat)
		return
	end
	local sea = look.sea or { world.oceanColor, world.oceanColor2, world.oceanColor2 }
	if style == "lava" then
		tiledPlane(ocean, "Water", ox, 0, 1, Util.color(sea[1]), Enum.Material.Neon)
		-- erstarrte Krusten treiben auf der Lava
		for _ = 1, 160 do
			local r = 5 + rng:next() * 16
			local x = ox + (rng:next() - 0.5) * SEA_HALF_X * 1.9
			local z = SEA_MIN_Z + 200 + rng:next() * (depth - 300)
			part(ocean, {
				name = "Crust",
				shape = "cylinder",
				size = Vector3.new(0.6, r * 2, r * (1.4 + rng:next() * 0.8)),
				cf = CFrame.new(x, 0.15, z) * CFrame.Angles(0, rng:next() * 6, 0) * Util.vcyl(),
				color = Util.color(sea[3]),
				material = Enum.Material.CrackedLava,
				shadow = false,
			})
		end
		for _ = 1, 40 do
			local r = 1.5 + rng:next() * 2.5
			part(ocean, {
				name = "Bubble",
				shape = "ball",
				size = Vector3.new(r, r, r),
				cf = CFrame.new(ox + (rng:next() - 0.5) * TOWN_HALF * 2, -r * 0.2, 40 + rng:next() * 2400),
				color = Util.color(sea[2]),
				material = Enum.Material.Neon,
				shadow = false,
			})
		end
	elseif style == "clouds" then
		tiledPlane(ocean, "Water", ox, 0, 1, Util.color(sea[1]), Enum.Material.SmoothPlastic)
		tiledPlane(ocean, "CloudShade", ox, -3, 1, Util.color(sea[3]), Enum.Material.SmoothPlastic)
		-- Wolkenbuckel: groß an den Rändern, klein in der Wurfbahn (dort schlüpfen die Eier)
		for _ = 1, 260 do
			local x = (rng:next() - 0.5) * SEA_HALF_X * 1.95
			local lane = math.abs(x) < TOWN_HALF + 100
			local r = if lane then 2.5 + rng:next() * 3 else 7 + rng:next() * 12
			local z = SEA_MIN_Z + 300 + rng:next() * (depth - 400)
			part(ocean, {
				name = "Puff",
				shape = "ball",
				size = Vector3.new(r * 2, r * 2, r * 2),
				cf = CFrame.new(ox + x, -r * (if lane then 0.7 else 0.5), z),
				color = if rng:next() < 0.5 then Util.color(sea[1]) else Util.color(sea[2]),
				material = Enum.Material.SmoothPlastic,
				shadow = false,
			})
		end
	else -- "cosmos"
		local plane = Instance.new("Folder")
		plane.Name = "Cosmos"
		plane.Parent = ocean
		tiledPlane(plane, "Water", ox, 0, 1, Util.color(sea[1]), Enum.Material.Glass)
		for _, d in ipairs(plane:GetChildren()) do
			(d :: BasePart).Reflectance = 0.25
		end
		-- Nebel und Sternenstaub direkt unter der Oberfläche
		for _ = 1, 44 do
			local s = 60 + rng:next() * 160
			part(ocean, {
				name = "Nebula",
				shape = "ellipsoid",
				size = Vector3.new(s, 2, s * (0.4 + rng:next() * 0.6)),
				cf = CFrame.new(
					ox + (rng:next() - 0.5) * SEA_HALF_X * 1.8,
					-0.6,
					SEA_MIN_Z + 300 + rng:next() * (depth - 400)
				) * CFrame.Angles(0, rng:next() * 6, 0),
				color = if rng:next() < 0.5 then Util.color(sea[2]) else Util.color("#B45CFF"),
				material = Enum.Material.Neon,
				transparency = 0.82,
				shadow = false,
			})
		end
		for _ = 1, 260 do
			local s = 0.5 + rng:next() * 1.1
			part(ocean, {
				name = "Star",
				shape = "ball",
				size = Vector3.new(s, s, s),
				cf = CFrame.new(ox + (rng:next() - 0.5) * TOWN_HALF * 2, 0.05, rng:next() * 2600),
				color = if rng:next() < 0.7 then Util.color("#FFFFFF") else Util.color(sea[3]),
				material = Enum.Material.Neon,
				shadow = false,
			})
		end
	end
end

------------------------------------------------------------------------------------------
-- Distanzbojen
------------------------------------------------------------------------------------------
local MARKERS = { 10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000, 25000, 50000, 100000 }

local function buildBuoys(zone: Model, ox: number)
	local folder = Instance.new("Folder")
	folder.Name = "DistanceMarkers"
	folder.Parent = zone
	local startZ = Layout.CoastZ -- Küstenlinie: hier beginnt die Messung (0 m)
	for i, meters in ipairs(MARKERS) do
		local studs = Ballistics.visualDistance(meters, GameConfig.Throw.VisualScale, GameConfig.Throw.VisualDivisor)
		local z = startZ + studs
		if z < Layout.OceanMaxZ - 40 then
			local count = 2 * math.floor(Layout.OceanHalfWidth / 320) + 1
			for j = 0, count - 1 do
				local x = ox + (j - (count - 1) / 2) * (Layout.OceanHalfWidth * 2 - 200) / (count - 1)
				placeProp(
					folder,
					"buoy",
					CFrame.new(x, -0.4, z),
					1.4 + i * 0.12,
					if j == (count - 1) / 2 then 1 else 0.3
				)
			end
			local sign = part(folder, {
				name = "Marker",
				size = Vector3.new(2, 2, 2),
				cf = CFrame.new(ox, 12 + i * 2, z),
				transparency = 1,
				shadow = false,
			})
			local gui = Util.billboard(sign, UDim2.fromOffset(260, 70), Vector3.new(), 3000)
			gui.Name = "MarkerLabel"
			Util.text(gui, Format.distance(meters), { color = Color3.fromRGB(255, 250, 220), stroke = 0 })
			-- Linie aus Schwimmern quer über die Wurfbahn
			strip(folder, {
				name = "Line",
				size = Vector3.new(Layout.OceanHalfWidth * 2 - 200, 0.3, 0.6),
				cf = CFrame.new(ox, 0.3, z),
				color = Color3.fromRGB(255, 255, 255),
				material = Enum.Material.SmoothPlastic,
				transparency = 0.45,
				shadow = false,
			}, Layout.OceanHalfWidth * 2 - 200, "x")
		end
	end
end

------------------------------------------------------------------------------------------
-- Hub
------------------------------------------------------------------------------------------
local PANELS = {
	{ panel = "eggs", title = "🥚 Ei-Shop", color = "#FFB84D" },
	{ panel = "upgrades", title = "🏹 Katapult-Werkstatt", color = "#6BCBFF" },
	{ panel = "worlds", title = "🗺️ Weltkarte", color = "#7CFFB2" },
	{ panel = "cosmetics", title = "🎨 Kosmetik", color = "#FF8AD8" },
	{ panel = "shop", title = "💎 Shop & Pässe", color = "#B98CFF" },
	{ panel = "rebirth", title = "🔄 Rebirth-Altar", color = "#FFD84D" },
	{ panel = "daily", title = "🎁 Tägliche Belohnung", color = "#FF6B6B" },
	{ panel = "events", title = "🎉 Events", color = "#4DFFF3" },
}

local function kiosk(parent: Instance, cf: CFrame, info: any)
	local m = Instance.new("Model")
	m.Name = "Kiosk_" .. info.panel
	local color = Util.color(info.color)
	local wood = Color3.fromRGB(150, 105, 60)
	Util.root(m, cf, Vector3.new(0.4, 0.4, 0.4))
	part(m, {
		name = "Counter",
		size = Vector3.new(9, 3.2, 3),
		cf = cf * CFrame.new(0, 1.6, -1),
		color = wood,
		material = Enum.Material.WoodPlanks,
		collide = true,
	})
	part(m, {
		name = "CounterTop",
		size = Vector3.new(9.4, 0.4, 3.4),
		cf = cf * CFrame.new(0, 3.4, -1),
		color = color,
		material = Enum.Material.SmoothPlastic,
	})
	for _, sx in ipairs({ -1, 1 }) do
		part(m, {
			name = "Pole",
			size = Vector3.new(0.5, 7, 0.5),
			cf = cf * CFrame.new(sx * 4.3, 3.5, 1.5),
			color = wood,
			material = Enum.Material.Wood,
		})
		part(m, {
			name = "Pole",
			size = Vector3.new(0.5, 7, 0.5),
			cf = cf * CFrame.new(sx * 4.3, 3.5, -2.3),
			color = wood,
			material = Enum.Material.Wood,
		})
	end
	for i = 0, 5 do
		part(m, {
			name = "Awning",
			size = Vector3.new(1.6, 0.3, 5.4),
			cf = cf * CFrame.new(-4 + i * 1.6, 7.3, -0.4) * CFrame.Angles(math.rad(-12), 0, 0),
			color = if i % 2 == 0 then color else WHITE,
			material = Enum.Material.Fabric,
		})
	end
	local signPart = part(m, {
		name = "Sign",
		size = Vector3.new(8, 1.8, 0.4),
		cf = cf * CFrame.new(0, 8.6, -2.4),
		color = color,
		material = Enum.Material.SmoothPlastic,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = signPart
	Util.text(gui, info.title, { color = WHITE, stroke = 0.2 })
	local item = part(m, {
		name = "Display",
		shape = "ellipsoid",
		size = Vector3.new(1.6, 2, 1.6),
		cf = cf * CFrame.new(0, 4.6, -1),
		color = color,
		material = Enum.Material.Neon,
	})
	promptOn(item, "OpenPanel", "Öffnen", info.title, { Panel = info.panel }).MaxActivationDistance = 14
	m.Parent = parent
end

local function portal(parent: Instance, cf: CFrame, world: any): BasePart
	local m = Instance.new("Model")
	m.Name = "Portal_" .. world.id
	local accent = Util.color(world.accentColor or world.oceanColor)
	local stone = Color3.fromRGB(200, 195, 185)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, {
			name = "Pillar",
			size = Vector3.new(2, 11, 2),
			cf = cf * CFrame.new(sx * 5, 5.5, 0),
			color = stone,
			material = Enum.Material.Marble,
			collide = true,
		})
	end
	part(m, {
		name = "Lintel",
		size = Vector3.new(12.5, 2, 2.4),
		cf = cf * CFrame.new(0, 11.8, 0),
		color = stone,
		material = Enum.Material.Marble,
		collide = true,
	})
	local surface = part(m, {
		name = "Surface",
		size = Vector3.new(8, 10, 0.4),
		cf = cf * CFrame.new(0, 5.6, 0),
		color = accent,
		material = Enum.Material.Neon,
		transparency = 0.35,
		shadow = false,
	})
	Util.particles(surface, "sparkle", accent, 1.2)
	local pad = part(m, {
		name = "Pad",
		size = Vector3.new(8, 10, 2.2),
		cf = cf * CFrame.new(0, 5.6, 0),
		transparency = 1,
		shadow = false,
	})
	pad.CanTouch = true
	part(m, {
		name = "Step",
		size = Vector3.new(13, 0.6, 6),
		cf = cf * CFrame.new(0, 0.3, 0),
		color = stone,
		material = Enum.Material.Marble,
		collide = true,
	})
	local labelPart = part(m, {
		name = "Label",
		size = Vector3.new(1, 1, 1),
		cf = cf * CFrame.new(0, 14.5, 0),
		transparency = 1,
		shadow = false,
	})
	local gui = Util.billboard(labelPart, UDim2.fromOffset(260, 80), Vector3.new(), 200)
	gui.Name = "PortalLabel"
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = gui
	Util.text(gui, world.icon .. " " .. world.name, { name = "Title", size = UDim2.new(1, 0, 0.55, 0), color = WHITE })
	Util.text(gui, "", { name = "Status", size = UDim2.new(1, 0, 0.45, 0), color = Color3.fromRGB(255, 230, 150) })
	m:SetAttribute("WorldId", world.id)
	m.Parent = parent
	return pad
end

local function board(parent: Instance, cf: CFrame, id: string, title: string, icon: string): Frame
	local m = Instance.new("Model")
	m.Name = "Board_" .. id
	local frameColor = Color3.fromRGB(70, 50, 35)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, {
			name = "Post",
			size = Vector3.new(1, 22, 1),
			cf = cf * CFrame.new(sx * 8.5, 11, 0.6),
			color = frameColor,
			material = Enum.Material.Wood,
			collide = true,
		})
	end
	local panel = part(m, {
		name = "Panel",
		size = Vector3.new(16, 18, 0.6),
		cf = cf * CFrame.new(0, 12.5, 0),
		color = Color3.fromRGB(25, 30, 45),
		material = Enum.Material.SmoothPlastic,
		collide = true,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Parent = panel
	local header =
		Util.text(gui, icon .. " " .. title, { size = UDim2.new(1, 0, 0.11, 0), color = Color3.fromRGB(255, 220, 100) })
	header.Name = "Header"
	local list = Instance.new("Frame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromScale(0.04, 0.13)
	list.Size = UDim2.fromScale(0.92, 0.85)
	list.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	for i = 1, 10 do
		local row = Instance.new("Frame")
		row.Name = "Row" .. i
		row.LayoutOrder = i
		row.BackgroundTransparency = if i % 2 == 0 then 0.92 else 1
		row.BackgroundColor3 = WHITE
		row.Size = UDim2.new(1, 0, 0.1, 0)
		row.Parent = list
		local rank = Util.text(row, tostring(i) .. ".", {
			name = "Rank",
			size = UDim2.new(0.12, 0, 1, 0),
			color = if i <= 3 then Color3.fromRGB(255, 215, 80) else WHITE,
		})
		rank.TextXAlignment = Enum.TextXAlignment.Left
		local name = Util.text(
			row,
			"—",
			{ name = "Name", size = UDim2.new(0.55, 0, 1, 0), position = UDim2.fromScale(0.12, 0), color = WHITE }
		)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local value = Util.text(row, "", {
			name = "Value",
			size = UDim2.new(0.33, 0, 1, 0),
			position = UDim2.fromScale(0.67, 0),
			color = Color3.fromRGB(150, 230, 255),
		})
		value.TextXAlignment = Enum.TextXAlignment.Right
	end
	m.Parent = parent
	return list
end

local function buildHub(zone: Model, world: any, index: number, rng: any): ({ [string]: BasePart }, { [string]: Frame })
	local hub = Instance.new("Model")
	hub.Name = "Hub"
	hub.Parent = zone
	local hx, hy, hz = Layout.hubCenter(index)
	local sx, sz = Layout.HubSize.x, Layout.HubSize.z
	local look = WorldLooks[world.id] or WorldLooks.tropical
	Landscape.island(hub, {
		name = "Landform",
		cx = hx,
		cz = hz,
		w = sx,
		d = sz,
		top = hy,
		radius = 24,
		beach = 9,
		look = look,
		rng = rng,
		detail = 0.8,
		details = 6,
	})
	part(hub, {
		name = "Plaza",
		shape = "cylinder",
		size = Vector3.new(0.3, 76, 76),
		cf = CFrame.new(hx, hy + 0.1, hz) * Util.vcyl(),
		color = Color3.fromRGB(215, 205, 190),
		material = Enum.Material.Cobblestone,
		collide = true,
	})
	part(hub, {
		name = "Path",
		size = Vector3.new(14, 0.3, sz / 2),
		cf = CFrame.new(hx, hy + 0.1, hz + sz / 4),
		color = Color3.fromRGB(215, 205, 190),
		material = Enum.Material.Cobblestone,
		collide = true,
	})

	-- Zentrales Denkmal: goldenes Ei
	local statue = DecorationModels.build("deco_statue", 9)
	statue:PivotTo(CFrame.new(hx, hy, hz))
	statue.Parent = hub

	-- Spawn nur im Tropenparadies (alle anderen werden per Teleport erreicht)
	if index == 1 then
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "HubSpawn"
		spawn.Anchored = true
		spawn.Size = Vector3.new(12, 1, 12)
		spawn.CFrame = CFrame.new(hx, hy + 0.5, hz - 25)
		spawn.Transparency = 1
		spawn.CanCollide = false
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Parent = hub
	end

	-- Portale (Südseite)
	local portals = {}
	for i, w in ipairs(Worlds.List) do
		local x = hx + (i - (#Worlds.List + 1) / 2) * 34
		portals[w.id] = portal(hub, CFrame.new(x, hy, hz - sz / 2 + 18) * CFrame.Angles(0, math.pi, 0), w)
	end

	-- Läden (West- und Ostseite)
	for i, info in ipairs(PANELS) do
		local west = i <= 4
		local row = if west then i else i - 4
		local x = if west then hx - sx / 2 + 16 else hx + sx / 2 - 16
		local z = hz - 36 + (row - 1) * 22
		local facing = if west then CFrame.Angles(0, -math.pi / 2, 0) else CFrame.Angles(0, math.pi / 2, 0)
		kiosk(hub, CFrame.new(x, hy, z) * facing, info)
	end

	-- Bestenlisten (Nordseite, Blick zur Plaza)
	local boards = {}
	local boardDefs = {
		{ id = "distance", title = "Weiteste Würfe", icon = "🎯" },
		{ id = "coins", title = "Reichste Spieler", icon = "💰" },
		{ id = "rebirths", title = "Meiste Rebirths", icon = "🔄" },
		{ id = "likes", title = "Beliebteste Inseln", icon = "❤️" },
	}
	for i, def in ipairs(boardDefs) do
		local x = hx + ({ -78, -42, 42, 78 })[i]
		boards[def.id] = board(hub, CFrame.new(x, hy, hz + 44), def.id, def.title, def.icon)
	end

	-- VIP-Lounge (Nordwest-Ecke)
	local vx, vz = hx - sx / 2 + 22, hz + sz / 2 - 18
	part(hub, {
		name = "VipFloor",
		size = Vector3.new(30, 1.2, 22),
		cf = CFrame.new(vx, hy + 0.6, vz),
		color = Color3.fromRGB(255, 215, 80),
		material = Enum.Material.Foil,
		collide = true,
	})
	for _, dx in ipairs({ -14, 14 }) do
		part(hub, {
			name = "VipWall",
			size = Vector3.new(1, 8, 22),
			cf = CFrame.new(vx + dx, hy + 4, vz),
			color = Color3.fromRGB(120, 40, 160),
			material = Enum.Material.Fabric,
			collide = true,
		})
	end
	part(hub, {
		name = "VipWall",
		size = Vector3.new(30, 8, 1),
		cf = CFrame.new(vx, hy + 4, vz + 11),
		color = Color3.fromRGB(120, 40, 160),
		material = Enum.Material.Fabric,
		collide = true,
	})
	local rope = part(hub, {
		name = "VipRope",
		size = Vector3.new(28, 3, 0.6),
		cf = CFrame.new(vx, hy + 2.5, vz - 11),
		color = Color3.fromRGB(200, 30, 60),
		material = Enum.Material.Fabric,
		collide = true,
	})
	promptOn(rope, "EnterVip", "VIP-Lounge betreten", "⭐ VIP", nil).MaxActivationDistance = 10
	local vipSign = part(hub, {
		name = "VipSign",
		size = Vector3.new(1, 1, 1),
		cf = CFrame.new(vx, hy + 9, vz - 11),
		transparency = 1,
		shadow = false,
	})
	local vg = Util.billboard(vipSign, UDim2.fromOffset(220, 50), Vector3.new(), 150)
	Util.text(vg, "⭐ VIP-LOUNGE ⭐", { color = Color3.fromRGB(255, 215, 80) })
	local fountain = DecorationModels.build("deco_brunnen", 5)
	fountain:PivotTo(CFrame.new(vx, hy + 1.2, vz + 2))
	fountain.Parent = hub
	local inside = part(hub, {
		name = "VipInside",
		size = Vector3.new(2, 2, 2),
		cf = CFrame.new(vx, hy + 4, vz - 4),
		transparency = 1,
		shadow = false,
	})
	inside:SetAttribute("VipTarget", true)

	-- Pflanzen am Hub-Rand: große Gewächse und kleine Büsche im Wechsel
	for i = 1, 18 do
		local edgeX = if i % 2 == 0 then -1 else 1
		local x = hx + edgeX * (sx / 2 - 5 - rng:next() * 7)
		local z = hz + (rng:next() - 0.5) * (sz - 26)
		local tall = i % 3 == 0
		placeProp(
			hub,
			Landscape.pick(if tall then look.tall else look.flora, rng),
			CFrame.new(x, hy, z) * CFrame.Angles(0, rng:next() * 6, 0),
			if tall then 0.9 + rng:next() * 0.4 else 0.9 + rng:next() * 0.5,
			rng:next(),
			look
		)
	end
	-- Blumen und Gras rund um die Plaza
	for i = 1, 12 do
		local a = (i + 0.5) / 12 * math.pi * 2
		local r = 41 + rng:next() * 3
		if math.abs(math.cos(a) * r) < 11 then
			continue -- Weg nach Norden und Spawn im Süden freihalten
		end
		placeProp(
			hub,
			if i % 2 == 0 then "flowers" else "grass",
			CFrame.new(hx + math.cos(a) * r, hy, hz + math.sin(a) * r) * CFrame.Angles(0, rng:next() * 6, 0),
			1,
			rng:next(),
			look
		)
	end
	return portals, boards
end

------------------------------------------------------------------------------------------
-- Steg, Brücken und freie Grundstücke
------------------------------------------------------------------------------------------
local function buildBoardwalk(zone: Model, index: number, look: any, rng: any): { [number]: Model }
	-- Inselstadt: hinter jeder Inselreihe ein Steg, in der Mitte ein Längssteg bis zum Hafen.
	-- Brücken zu den Inseln baut IslandBuilder (nur für bewohnte Grundstücke).
	local _ = rng
	local folder = Instance.new("Model")
	folder.Name = "Boardwalk"
	folder.Parent = zone
	local ox = Layout.zoneOrigin(index)
	local y = GameConfig.IslandHeight
	local wood = Color3.fromRGB(165, 120, 75)
	local dark = Color3.fromRGB(110, 80, 50)
	local span = Layout.TownWidth + 40
	local spineX = ox + GameConfig.PlotSpacing / 2 -- zwischen den beiden mittleren Spalten
	local function piles(x0: number, z0: number, x1: number, z1: number, along: string)
		local len = if along == "x" then x1 - x0 else z1 - z0
		for k = 0, math.floor(len / 120) do
			for _, d in ipairs({ -1, 1 }) do
				local off = d * (Layout.BoardwalkWidth / 2 - 0.6)
				local px = if along == "x" then x0 + k * 120 else x0 + off
				local pz = if along == "x" then z0 + off else z0 + k * 120
				part(folder, {
					name = "Pile",
					shape = "cylinder",
					size = Vector3.new(y + 6, 1.2, 1.2),
					cf = CFrame.new(px, (y - 6) / 2, pz) * Util.vcyl(),
					color = dark,
					material = Enum.Material.Wood,
				})
			end
		end
	end
	local frontZ = Layout.boardwalkZ(0)
	local backZ = Layout.boardwalkZ(GameConfig.PlotRows - 1)
	for row = 0, GameConfig.PlotRows - 1 do
		local z = Layout.boardwalkZ(row)
		strip(folder, {
			name = "Walk",
			size = Vector3.new(span, 1.2, Layout.BoardwalkWidth),
			cf = CFrame.new(ox, y - 0.6, z),
			color = wood,
			material = Enum.Material.WoodPlanks,
			collide = true,
		}, span, "x")
		piles(ox - span / 2, z, ox + span / 2, z, "x")
	end
	-- Längssteg durch die Stadt (verbindet alle Reihen) und Pier zum Hafen
	local spineLen = frontZ - backZ
	if spineLen > 0 then
		strip(folder, {
			name = "Spine",
			size = Vector3.new(Layout.BoardwalkWidth, 1.2, spineLen),
			cf = CFrame.new(spineX, y - 0.6, (frontZ + backZ) / 2),
			color = wood,
			material = Enum.Material.WoodPlanks,
			collide = true,
		}, spineLen, "z")
		piles(spineX, backZ, spineX, frontZ, "z")
	end
	local _, _, hz = Layout.hubCenter(index)
	local hubNorth = hz + Layout.HubSize.z / 2
	local pierLen = backZ - hubNorth + 2
	part(folder, {
		name = "Pier",
		size = Vector3.new(14, 1.2, pierLen),
		cf = CFrame.new(ox, y - 0.6, hubNorth + pierLen / 2 - 1),
		color = wood,
		material = Enum.Material.WoodPlanks,
		collide = true,
	})

	-- Freie Grundstücke: eine flache Sandbank (ein Teil, verschwindet mit der Insel)
	local plots = {}
	local sand = Util.color(look.sand)
	for plot = 1, GameConfig.MaxPlots do
		local px, _, pz = Layout.plotCenter(index, plot)
		local free = Instance.new("Model")
		free.Name = "FreePlot_" .. plot
		local bank = part(free, {
			name = "Sandbank",
			shape = "ellipsoid",
			size = Vector3.new(58, 2.4, 54),
			cf = CFrame.new(px, -0.6, pz),
			color = sand,
			material = Enum.Material.SmoothPlastic,
			shadow = false,
		})
		bank.CanQuery = false
		free.PrimaryPart = bank
		free.Parent = folder
		plots[plot] = free
	end
	return plots
end

------------------------------------------------------------------------------------------
-- Landschaft
------------------------------------------------------------------------------------------
local function buildScenery(zone: Model, world: any, look: any, index: number, rng: any)
	local folder = Instance.new("Folder")
	folder.Name = "Scenery"
	folder.Parent = zone
	local ox = Layout.zoneOrigin(index)
	local water = look.oceanStyle == "water"
	local shallow = Util.material(look.shallowMaterial, Enum.Material.Sand)
	-- Inselchen entlang der Ränder der Wurfbahn, mit heller Lagune darunter
	for i = 1, 16 do
		local side = if i % 2 == 0 then -1 else 1
		local x = ox + side * (Layout.OceanHalfWidth - 60 - rng:next() * 80)
		local z = 150 + (i / 16) * (Layout.OceanMaxZ - 400) + rng:next() * 60
		local r = 14 + rng:next() * 14
		Landscape.islet(folder, x, z, r, look, rng)
		if water then
			TerrainKit.cylinder(CFrame.new(x, -8, z), 8, r * 1.5 + 8, shallow)
			TerrainKit.cylinder(CFrame.new(x, -10, z), 4, r * 1.5 + 22, shallow)
		end
	end
	-- kleinere Inselchen neben dem Hafen und an den Enden der Inselstadt
	for i = 1, 8 do
		local side = if i % 2 == 0 then -1 else 1
		local x = ox + side * (200 + rng:next() * 520)
		local z = Layout.HubOffsetZ + (rng:next() - 0.5) * 140
		Landscape.islet(folder, x, z, 7 + rng:next() * 6, look, rng)
	end
	for i = 1, 10 do
		local side = if i % 2 == 0 then -1 else 1
		local x = ox + side * (TOWN_HALF + 70 + rng:next() * 60)
		local z = Layout.BackRowZ + (i / 10) * -Layout.BackRowZ + (rng:next() - 0.5) * 80
		Landscape.islet(folder, x, z, 9 + rng:next() * 8, look, rng)
	end
	-- Weltspezifische Kulissen
	if world.props == "volcano" then
		placeProp(folder, "volcano", CFrame.new(ox + 420, 0, Layout.HubOffsetZ - 60), 3.2, 0.5)
		placeProp(folder, "volcano", CFrame.new(ox - TOWN_HALF - 450, 0, 1400), 4.5, 0.2)
		placeProp(folder, "volcano", CFrame.new(ox + TOWN_HALF + 500, 0, 2300), 5, 0.8)
	elseif world.props == "clouds" then
		for _ = 1, 24 do
			placeProp(
				folder,
				"cloud",
				CFrame.new(ox + (rng:next() - 0.5) * TOWN_HALF * 2, 50 + rng:next() * 80, rng:next() * 2200),
				4 + rng:next() * 3,
				rng:next()
			)
		end
	elseif world.props == "galaxy" then
		for _ = 1, 18 do
			placeProp(
				folder,
				"asteroid",
				CFrame.new(ox + (rng:next() - 0.5) * TOWN_HALF * 2, 60 + rng:next() * 120, rng:next() * 2200)
					* CFrame.Angles(rng:next(), rng:next(), 0),
				3 + rng:next() * 4,
				rng:next()
			)
		end
	elseif world.props == "icebergs" then
		for _ = 1, 14 do
			placeProp(
				folder,
				"iceberg",
				CFrame.new(ox + (rng:next() - 0.5) * TOWN_HALF * 2, -1, 300 + rng:next() * 2000)
					* CFrame.Angles(0, rng:next() * 6, 0),
				2 + rng:next() * 2,
				rng:next()
			)
		end
	end
	if world.particle then
		local air = part(folder, {
			name = "AirFX",
			size = Vector3.new(Layout.TownWidth, 1, 600),
			cf = CFrame.new(ox, 80, Layout.BackRowZ / 2),
			transparency = 1,
			shadow = false,
		})
		local e = Util.particles(air, world.particle, nil, 18)
		e.Lifetime = NumberRange.new(6, 10)
		e.Speed = NumberRange.new(1, 3)
		e.EmissionDirection = Enum.NormalId.Bottom
	end
end

------------------------------------------------------------------------------------------
-- Öffentliche API
------------------------------------------------------------------------------------------
function WorldBuilder.buildZone(index: number, root: Instance): Zone
	local world = Worlds.List[index]
	local zone = Instance.new("Model")
	zone.Name = "Zone_" .. world.id
	zone:SetAttribute("WorldId", world.id)
	zone:SetAttribute("Index", index)
	local ox = Layout.zoneOrigin(index)
	local rng = RNG.new(1000 + index * 7919)
	local look = WorldLooks[world.id] or WorldLooks.tropical
	buildOcean(zone, world, look, ox, rng)
	local portals, boards = buildHub(zone, world, index, rng)
	local plots = buildBoardwalk(zone, index, look, rng)
	buildBuoys(zone, ox)
	buildScenery(zone, world, look, index, rng)
	zone.Parent = root
	return {
		index = index,
		world = world,
		model = zone,
		portals = portals,
		plots = plots,
		boards = boards,
	}
end

function WorldBuilder.setPlotOccupied(zone: Zone, plot: number, occupied: boolean)
	local m = zone.plots[plot]
	if not m then
		return
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			local base = d:GetAttribute("BaseT")
			if type(base) ~= "number" then
				base = d.Transparency
				d:SetAttribute("BaseT", base)
			end
			d.Transparency = if occupied then 1 else base :: number
			d.CanCollide = not occupied and d:GetAttribute("Walkable") == true
		elseif d:IsA("BillboardGui") or d:IsA("ParticleEmitter") or d:IsA("Light") then -- (ältere Platzhalter)
			d.Enabled = not occupied
		end
	end
end

function WorldBuilder.updateBoards(zone: Zone, snapshot: any)
	for _, boardData in ipairs(snapshot) do
		local list = zone.boards[boardData.id]
		if list then
			for i = 1, 10 do
				local row = list:FindFirstChild("Row" .. i)
				local entry = boardData.entries[i]
				if row then
					local name = row:FindFirstChild("Name") :: TextLabel
					local value = row:FindFirstChild("Value") :: TextLabel
					if entry then
						name.Text = entry.name
						if boardData.format == "distance" then
							value.Text = Format.distance(entry.value)
						elseif boardData.format == "number" then
							value.Text = Format.number(entry.value)
						else
							value.Text = Format.grouped(entry.value)
						end
					else
						name.Text = "—"
						value.Text = ""
					end
				end
			end
		end
	end
end

return WorldBuilder
