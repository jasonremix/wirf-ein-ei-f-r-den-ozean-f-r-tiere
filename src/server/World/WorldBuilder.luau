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
local Util = require(Shared.Visual.Util)
local Props = require(Shared.Visual.Props)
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

local function placeProp(parent: Instance, kind: string, cf: CFrame, scale: number, variant: number)
	local m = Props.build(kind, scale, variant)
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
local function buildOcean(zone: Model, world: any, ox: number)
	local ocean = Instance.new("Folder")
	ocean.Name = "Ocean"
	ocean.Parent = zone
	local depth = Layout.OceanMaxZ - Layout.OceanMinZ
	local tiles = math.ceil(depth / 2000)
	local tileDepth = depth / tiles
	local width = Layout.OceanHalfWidth * 2
	for i = 0, tiles - 1 do
		local z = Layout.OceanMinZ + tileDepth * (i + 0.5)
		local water = part(ocean, {
			name = "Water",
			size = Vector3.new(width, 4, tileDepth),
			cf = CFrame.new(ox, -2, z),
			color = Util.color(world.oceanColor),
			material = Util.material(world.oceanMaterial, Enum.Material.Glass),
			transparency = world.oceanTransparency or 0.25,
			shadow = false,
		})
		water.CanQuery = true
		part(ocean, {
			name = "Seabed",
			size = Vector3.new(width, 4, tileDepth),
			cf = CFrame.new(ox, -34, z),
			color = Util.color(world.oceanColor2 or world.oceanColor):Lerp(Color3.new(0, 0, 0), 0.35),
			material = Enum.Material.Sand,
			collide = true,
			shadow = false,
		})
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
	local startZ = 60 -- durchschnittliche Abwurflinie der Katapulte
	for i, meters in ipairs(MARKERS) do
		local studs = Ballistics.visualDistance(meters, GameConfig.Throw.VisualScale, GameConfig.Throw.VisualDivisor)
		local z = startZ + studs
		if z < Layout.OceanMaxZ - 40 then
			local count = 7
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
			local line = part(folder, {
				name = "Line",
				size = Vector3.new(Layout.OceanHalfWidth * 2 - 200, 0.3, 0.6),
				cf = CFrame.new(ox, 0.05, z),
				color = Color3.fromRGB(255, 255, 255),
				material = Enum.Material.SmoothPlastic,
				transparency = 0.5,
				shadow = false,
			})
			line.CanQuery = false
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
	local groundColor = Util.color(world.groundColor)
	local topColor = Util.color(world.groundTopColor)
	local topMat = Util.material(world.groundTopMaterial, Enum.Material.Grass)
	part(hub, {
		name = "Beach",
		size = Vector3.new(sx + 24, 3, sz + 24),
		cf = CFrame.new(hx, -0.6, hz),
		color = groundColor,
		material = Util.material(world.groundMaterial, Enum.Material.Sand),
		collide = true,
	})
	part(hub, {
		name = "Ground",
		size = Vector3.new(sx, 10, sz),
		cf = CFrame.new(hx, hy - 5.5, hz),
		color = groundColor,
		material = Util.material(world.groundMaterial, Enum.Material.Sand),
		collide = true,
	})
	part(hub, {
		name = "Grass",
		size = Vector3.new(sx - 4, 1, sz - 4),
		cf = CFrame.new(hx, hy - 0.5, hz),
		color = topColor,
		material = topMat,
		collide = true,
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

	-- Requisiten auf dem Hub
	local theme = Props.Themes[world.props] or Props.Themes.palms
	for i = 1, 14 do
		local edgeX = if i % 2 == 0 then -1 else 1
		local x = hx + edgeX * (sx / 2 - 6 - rng:next() * 6)
		local z = hz + (rng:next() - 0.5) * (sz - 20)
		placeProp(
			hub,
			theme[(i % #theme) + 1],
			CFrame.new(x, hy, z) * CFrame.Angles(0, rng:next() * 6, 0),
			0.8 + rng:next() * 0.5,
			rng:next()
		)
	end
	return portals, boards
end

------------------------------------------------------------------------------------------
-- Steg, Brücken und freie Grundstücke
------------------------------------------------------------------------------------------
local function buildBoardwalk(zone: Model, index: number): { [number]: Model }
	local folder = Instance.new("Model")
	folder.Name = "Boardwalk"
	folder.Parent = zone
	local ox = Layout.zoneOrigin(index)
	local y = GameConfig.IslandHeight
	local wood = Color3.fromRGB(165, 120, 75)
	local dark = Color3.fromRGB(110, 80, 50)
	local span = GameConfig.MaxPlots * GameConfig.PlotSpacing
	part(folder, {
		name = "Walk",
		size = Vector3.new(span, 1.2, Layout.BoardwalkWidth),
		cf = CFrame.new(ox, y - 0.6, Layout.BoardwalkZ),
		color = wood,
		material = Enum.Material.WoodPlanks,
		collide = true,
	})
	for i = 0, math.floor(span / 40) do
		local x = ox - span / 2 + i * 40
		for _, dz in ipairs({ -1, 1 }) do
			part(folder, {
				name = "Pile",
				shape = "cylinder",
				size = Vector3.new(y + 6, 1.2, 1.2),
				cf = CFrame.new(x, (y - 6) / 2, Layout.BoardwalkZ + dz * (Layout.BoardwalkWidth / 2 - 0.6))
					* Util.vcyl(),
				color = dark,
				material = Enum.Material.Wood,
			})
		end
	end
	-- Verbindung Hub -> Steg
	local _, _, hz = Layout.hubCenter(index)
	local hubNorth = hz + Layout.HubSize.z / 2
	local pierLen = Layout.BoardwalkZ - hubNorth + 2
	part(folder, {
		name = "Pier",
		size = Vector3.new(14, 1.2, pierLen),
		cf = CFrame.new(ox, y - 0.6, hubNorth + pierLen / 2 - 1),
		color = wood,
		material = Enum.Material.WoodPlanks,
		collide = true,
	})

	local plots = {}
	for plot = 1, GameConfig.MaxPlots do
		local px, _, pz = Layout.plotCenter(index, plot)
		-- Brücke vom Steg zur Inselrückseite (kleinste Insel)
		local startZ = Layout.BoardwalkZ + Layout.BoardwalkWidth / 2
		local endZ = pz - 30 - Layout.IslandRim + 2
		local len = endZ - startZ
		part(folder, {
			name = "Bridge",
			size = Vector3.new(10, 1, len),
			cf = CFrame.new(px, y - 0.5, startZ + len / 2),
			color = wood,
			material = Enum.Material.WoodPlanks,
			collide = true,
		})
		for _, dx in ipairs({ -1, 1 }) do
			part(folder, {
				name = "BridgeRail",
				size = Vector3.new(0.4, 1.4, len),
				cf = CFrame.new(px + dx * 4.8, y + 0.7, startZ + len / 2),
				color = dark,
				material = Enum.Material.Wood,
				collide = true,
			})
		end
		-- Platzhalter für ein freies Grundstück
		local free = Instance.new("Model")
		free.Name = "FreePlot_" .. plot
		Util.root(free, CFrame.new(px, y, pz), Vector3.new(0.4, 0.4, 0.4))
		part(free, {
			name = "Sandbank",
			shape = "cylinder",
			size = Vector3.new(2, 60, 60),
			cf = CFrame.new(px, 0.2, pz) * Util.vcyl(),
			color = Color3.fromRGB(230, 210, 150),
			material = Enum.Material.Sand,
			collide = true,
		})
		local post = part(free, {
			name = "Post",
			size = Vector3.new(0.6, 6, 0.6),
			cf = CFrame.new(px, 4, pz - 20),
			color = dark,
			material = Enum.Material.Wood,
		})
		local g = Util.billboard(post, UDim2.fromOffset(220, 50), Vector3.new(0, 4.5, 0), 200)
		Util.text(g, "Freies Grundstück", { color = Color3.fromRGB(255, 240, 200) })
		free.Parent = folder
		plots[plot] = free
	end
	return plots
end

------------------------------------------------------------------------------------------
-- Landschaft
------------------------------------------------------------------------------------------
local function buildScenery(zone: Model, world: any, index: number, rng: any)
	local folder = Instance.new("Folder")
	folder.Name = "Scenery"
	folder.Parent = zone
	local ox = Layout.zoneOrigin(index)
	local theme = Props.Themes[world.props] or Props.Themes.palms
	-- kleine Inseln entlang der Ränder der Wurfbahn
	for i = 1, 16 do
		local side = if i % 2 == 0 then -1 else 1
		local x = ox + side * (Layout.OceanHalfWidth - 60 - rng:next() * 80)
		local z = 150 + (i / 16) * (Layout.OceanMaxZ - 400) + rng:next() * 60
		local r = 18 + rng:next() * 20
		part(folder, {
			name = "Islet",
			shape = "cylinder",
			size = Vector3.new(4, r * 2, r * 2),
			cf = CFrame.new(x, 0.5, z) * Util.vcyl(),
			color = Util.color(world.groundColor),
			material = Util.material(world.groundMaterial, Enum.Material.Sand),
			collide = true,
		})
		for j = 1, 3 do
			local a = rng:next() * math.pi * 2
			local d = rng:next() * r * 0.6
			placeProp(
				folder,
				theme[((i + j) % #theme) + 1],
				CFrame.new(x + math.cos(a) * d, 2.5, z + math.sin(a) * d) * CFrame.Angles(0, rng:next() * 6, 0),
				1 + rng:next() * 0.8,
				rng:next()
			)
		end
	end
	-- Requisiten hinter den Grundstücken (zwischen Steg und Hub)
	for i = 1, 10 do
		local x = ox + (rng:next() - 0.5) * (Layout.OceanHalfWidth * 2 - 300)
		if math.abs(x - ox) > 140 then
			local z = Layout.BoardwalkZ - 30 - rng:next() * 60
			part(folder, {
				name = "Sandbar",
				shape = "cylinder",
				size = Vector3.new(2, 26, 26),
				cf = CFrame.new(x, 0.3, z) * Util.vcyl(),
				color = Util.color(world.groundColor),
				material = Util.material(world.groundMaterial, Enum.Material.Sand),
				collide = true,
			})
			placeProp(
				folder,
				theme[(i % #theme) + 1],
				CFrame.new(x, 1.3, z) * CFrame.Angles(0, rng:next() * 6, 0),
				1,
				rng:next()
			)
		end
	end
	-- Weltspezifische Kulissen
	if world.props == "volcano" then
		placeProp(folder, "volcano", CFrame.new(ox + 420, 0, Layout.HubOffsetZ - 60), 3.2, 0.5)
	elseif world.props == "clouds" then
		for _ = 1, 12 do
			placeProp(
				folder,
				"cloud",
				CFrame.new(ox + (rng:next() - 0.5) * 1600, 50 + rng:next() * 80, rng:next() * 2200),
				4 + rng:next() * 3,
				rng:next()
			)
		end
	elseif world.props == "galaxy" then
		for _ = 1, 10 do
			placeProp(
				folder,
				"asteroid",
				CFrame.new(ox + (rng:next() - 0.5) * 1600, 60 + rng:next() * 120, rng:next() * 2200)
					* CFrame.Angles(rng:next(), rng:next(), 0),
				3 + rng:next() * 4,
				rng:next()
			)
		end
	elseif world.props == "icebergs" then
		for _ = 1, 8 do
			placeProp(
				folder,
				"iceberg",
				CFrame.new(ox + (rng:next() - 0.5) * 1500, -1, 300 + rng:next() * 2000)
					* CFrame.Angles(0, rng:next() * 6, 0),
				2 + rng:next() * 2,
				rng:next()
			)
		end
	end
	if world.particle then
		local air = part(folder, {
			name = "AirFX",
			size = Vector3.new(400, 1, 400),
			cf = CFrame.new(ox, 80, 0),
			transparency = 1,
			shadow = false,
		})
		local e = Util.particles(air, world.particle, nil, 6)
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
	buildOcean(zone, world, ox)
	local portals, boards = buildHub(zone, world, index, rng)
	local plots = buildBoardwalk(zone, index)
	buildBuoys(zone, ox)
	buildScenery(zone, world, index, rng)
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
			d.Transparency = if occupied then 1 else 0
			d.CanCollide = not occupied and d.Name == "Sandbank"
		elseif d:IsA("BillboardGui") then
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
