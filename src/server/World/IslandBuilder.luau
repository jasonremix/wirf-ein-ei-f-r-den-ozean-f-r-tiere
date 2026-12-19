--!strict
-- Baut und aktualisiert die Tycoon-Insel eines Spielers: Inselkörper, Baufeld, Katapult-Plattform,
-- Katapult, Gebäude, Dekorationen, Tiere auf Stationen, Sammelfeld und Schilder.
-- sync() arbeitet inkrementell: nur geänderte Objekte werden neu gebaut.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Worlds = require(Shared.Config.Worlds)
local Animals = require(Shared.Config.Animals)
local Buildings = require(Shared.Config.Buildings)
local Catapults = require(Shared.Config.Catapults)
local Rarities = require(Shared.Config.Rarities)
local Layout = require(Shared.Logic.Layout)
local Grid = require(Shared.Logic.Grid)
local Stats = require(Shared.Logic.Stats)
local Formulas = require(Shared.Logic.Formulas)
local Format = require(Shared.Logic.Format)
local Util = require(Shared.Visual.Util)
local AnimalModels = require(Shared.Visual.AnimalModels)
local CatapultModels = require(Shared.Visual.CatapultModels)
local BuildingModels = require(Shared.Visual.BuildingModels)
local DecorationModels = require(Shared.Visual.DecorationModels)
local Props = require(Shared.Visual.Props)
local Landscape = require(Shared.Visual.Landscape)
local WorldLooks = require(Shared.Config.WorldLooks)
local RNG = require(Shared.Logic.RNG)

local IslandBuilder = {}

local CELL = GameConfig.CellSize

local function worldOf(profile: any): any
	return Worlds.ById[profile.worlds.current] or Worlds.List[1]
end

local function prompt(
	parent: Instance,
	action: string,
	actionText: string,
	objectText: string,
	extra: { [string]: any }?
): ProximityPrompt
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = actionText
	pp.ObjectText = objectText
	pp.HoldDuration = 0
	pp.MaxActivationDistance = 14
	pp.RequiresLineOfSight = false
	pp.KeyboardKeyCode = Enum.KeyCode.E
	pp.GamepadKeyCode = Enum.KeyCode.ButtonX
	pp.Style = Enum.ProximityPromptStyle.Default
	pp:SetAttribute("Action", action)
	if extra then
		for k, v in pairs(extra) do
			pp:SetAttribute(k, v)
		end
	end
	pp.Parent = parent
	return pp
end

local function labelGui(parent: Instance, offset: Vector3, lines: number, maxDistance: number?): BillboardGui
	local gui = Util.billboard(parent, UDim2.fromOffset(240, 26 * lines), offset, maxDistance or 90)
	gui.Name = "Label"
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = gui
	for i = 1, lines do
		local t = Util.text(gui, "", { name = "Line" .. i, size = UDim2.new(1, 0, 1 / lines, 0) })
		t.LayoutOrder = i
	end
	return gui
end

local function setLine(gui: Instance?, i: number, text: string, color: Color3?)
	if not gui then
		return
	end
	local t = gui:FindFirstChild("Line" .. i) :: TextLabel?
	if t then
		if t.Text ~= text then
			t.Text = text
		end
		if color then
			t.TextColor3 = color
		end
	end
end

------------------------------------------------------------------------------------------
-- Objekte auf dem Baufeld
------------------------------------------------------------------------------------------
local function itemSignature(profile: any, itemId: string, item: any, occupants: { [string]: string }): string
	local sig = string.format("%s|%s|%d|%d|%d|%d", item.kind, item.id, item.x, item.z, item.r or 0, item.level or 1)
	if item.kind == "building" and item.id == "station" then
		local uid = occupants[itemId]
		local pet = uid and profile.pets[uid]
		if pet then
			sig ..= "|" .. pet.id .. ":" .. tostring(pet.evo or 0)
		end
	end
	return sig
end

local function itemCFrame(model: Model, item: any, profile: any): CFrame
	local cx, cy, cz =
		model:GetAttribute("CX") :: number, model:GetAttribute("CY") :: number, model:GetAttribute("CZ") :: number
	local size = Grid.itemSize(item.kind, item.id) or 1
	local lx, lz = Grid.toLocal(item.x, item.z, size, profile.island.expansion)
	return CFrame.new(cx + lx, cy, cz + lz) * CFrame.Angles(0, (item.r or 0) * math.pi / 2, 0)
end

local function buildItem(
	model: Model,
	itemId: string,
	item: any,
	profile: any,
	occupants: { [string]: string },
	ownerId: number
): Model?
	local cf = itemCFrame(model, item, profile)
	local m: Model
	if item.kind == "building" then
		m = BuildingModels.build(item.id, item.level or 1, CELL)
	elseif item.kind == "decoration" then
		m = DecorationModels.build(item.id, CELL)
	else
		return nil
	end
	m.Name = itemId
	m:SetAttribute("ItemId", itemId)
	m:SetAttribute("Kind", item.kind)
	m:SetAttribute("Id", item.id)
	m:SetAttribute("Sig", itemSignature(profile, itemId, item, occupants))
	m:PivotTo(cf)
	if item.kind == "building" then
		local b = Buildings.ById[item.id]
		local signPart = m:FindFirstChild("Sign") :: BasePart?
		local anchor: Instance = signPart or (m.PrimaryPart :: Instance)
		if item.id == "station" then
			local uid = occupants[itemId]
			local pet = uid and profile.pets[uid]
			local spot = m:FindFirstChild("AnimalSpot") :: BasePart?
			if pet and spot then
				local animal = AnimalModels.build(pet.id, pet.evo or 0, 1.35)
				animal.Name = "Animal"
				local floorCf = spot.CFrame * CFrame.new(0, spot.Size.Y / 2, 0)
				animal:PivotTo(floorCf)
				animal.Parent = m
				CollectionService:AddTag(animal, "IslandAnimal")
				local a = Animals.ById[pet.id]
				local gui = labelGui(anchor, Vector3.new(0, 2.2, 0), 2, 70)
				setLine(gui, 1, a and a.name or "?", Util.color(Rarities.ById[a and a.rarity or "common"].color))
				setLine(gui, 2, "")
			else
				local gui = labelGui(anchor, Vector3.new(0, 2.2, 0), 2, 70)
				setLine(gui, 1, "Leere Station", Color3.fromRGB(255, 230, 150))
				setLine(gui, 2, "Tier platzieren!")
			end
			prompt(
				spot or anchor,
				"Station",
				if pet then "Verwalten" else "Tier platzieren",
				"Tierstation Lv. " .. (item.level or 1),
				{ ItemId = itemId, Owner = ownerId }
			)
		else
			local gui = labelGui(anchor, Vector3.new(0, 2.2, 0), 2, 80)
			setLine(
				gui,
				1,
				string.format("%s %s Lv. %d", b and b.icon or "", b and b.name or item.id, item.level or 1),
				Color3.fromRGB(255, 240, 190)
			)
			setLine(gui, 2, "")
			if item.id == "lab" then
				local out = m:FindFirstChild("Output") :: BasePart?
				prompt(out or anchor, "LabCollect", "Eier abholen", "Eier-Labor", { ItemId = itemId, Owner = ownerId })
			end
			prompt(
				m.PrimaryPart :: Instance,
				"Building",
				"Ansehen",
				(b and b.name or item.id),
				{ ItemId = itemId, Owner = ownerId }
			)
		end
	end
	return m
end

local function syncItems(model: Model, profile: any, ownerId: number)
	local folder = model:FindFirstChild("Items") :: Folder
	local occupants = Stats.stationOccupants(profile)
	for _, child in ipairs(folder:GetChildren()) do
		local item = profile.island.items[child.Name]
		if not item or child:GetAttribute("Sig") ~= itemSignature(profile, child.Name, item, occupants) then
			child:Destroy()
		end
	end
	for itemId, item in pairs(profile.island.items) do
		if not folder:FindFirstChild(itemId) then
			local m = buildItem(model, itemId, item, profile, occupants, ownerId)
			if m then
				m.Parent = folder
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Katapult
------------------------------------------------------------------------------------------
local function catapultSignature(profile: any): string
	local levels = profile.catapults.levels[profile.catapults.equipped] or {}
	local total = 0
	for _, v in pairs(levels) do
		total += v
	end
	return string.format(
		"%s|%s|%d",
		profile.catapults.equipped,
		tostring(profile.cosmetics.equipped.catapultSkin),
		total
	)
end

local function syncCatapult(model: Model, profile: any, ownerId: number)
	local sig = catapultSignature(profile)
	local existing = model:FindFirstChild("Catapult")
	if existing and existing:GetAttribute("Sig") == sig then
		return
	end
	if existing then
		existing:Destroy()
	end
	local cat = Catapults.ById[profile.catapults.equipped] or Catapults.ById[Catapults.Default]
	local c = CatapultModels.build(cat.id, profile.cosmetics.equipped.catapultSkin)
	c:SetAttribute("Sig", sig)
	c:SetAttribute("Owner", ownerId)
	local size = Grid.islandSize(profile.island.expansion)
	local x, y, z = Layout.catapultPosition(worldOf(profile).index, model:GetAttribute("Plot") :: number, size)
	c:PivotTo(CFrame.new(x, y, z))
	local root = c.PrimaryPart :: BasePart
	local anchor = Util.part(c, {
		name = "PromptAnchor",
		size = Vector3.new(1, 1, 1),
		cf = CFrame.new(x, y + 3, z - 4),
		transparency = 1,
		shadow = false,
	})
	prompt(anchor, "Throw", "Werfen", cat.name, { Owner = ownerId }).MaxActivationDistance = 18
	local levels = profile.catapults.levels[cat.id] or {}
	local total = 0
	for _, v in pairs(levels) do
		total += v
	end
	local tier = Stats.upgradeTier(total)
	CatapultModels.decorate(c, tier)
	local gui = labelGui(root, Vector3.new(0, 16, 0), 2, 120)
	setLine(gui, 1, "🏹 " .. cat.name, Color3.fromRGB(255, 230, 150))
	if tier > 0 then
		local info = Catapults.UpgradeTiers[tier]
		setLine(gui, 2, string.format("⭐ %s • %d Upgrades", info.name, total), Util.color(info.color))
	else
		setLine(gui, 2, string.format("Upgrades: %d", total))
	end
	c.Parent = model
end

------------------------------------------------------------------------------------------
-- Aufbau
------------------------------------------------------------------------------------------
function IslandBuilder.build(plot: number, worldIndex: number, profile: any, player: Player): Model
	local world = Worlds.List[worldIndex] or Worlds.List[1]
	local cx, cy, cz = Layout.plotCenter(worldIndex, plot)
	local size = Grid.islandSize(profile.island.expansion)
	local rim = Layout.IslandRim
	local total = size + rim * 2
	local model = Instance.new("Model")
	model.Name = "Island_" .. plot
	model:SetAttribute("Plot", plot)
	model:SetAttribute("World", world.id)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("OwnerName", player.DisplayName)
	model:SetAttribute("Expansion", profile.island.expansion)
	model:SetAttribute("CX", cx)
	model:SetAttribute("CY", cy)
	model:SetAttribute("CZ", cz)
	model:SetAttribute("Size", size)

	local base = Instance.new("Folder")
	base.Name = "Base"
	base.Parent = model
	local look = WorldLooks[world.id] or WorldLooks.tropical
	local rng = RNG.new(plot * 7919 + profile.island.expansion * 104729 + world.index)
	local topColor = Util.color(look.grass)
	local radius = math.clamp(total * 0.16, 8, 16)
	Landscape.island(base, {
		name = "Landform",
		cx = cx,
		cz = cz,
		w = total,
		d = total,
		top = cy,
		radius = radius,
		beach = 7,
		look = look,
		rng = rng,
		detail = 1,
		details = 3,
	})
	local area = Util.part(base, {
		name = "BuildArea",
		size = Vector3.new(size, 0.1, size),
		cf = CFrame.new(cx, cy + 0.03, cz),
		color = topColor:Lerp(Color3.new(1, 1, 1), 0.14),
		material = Enum.Material.SmoothPlastic,
		shadow = false,
	})
	area.CanQuery = true

	-- Katapult-Plattform und Steg dorthin
	local deckZ = cz + size / 2 + Layout.CatapultGap
	local deckColor = Color3.fromRGB(160, 115, 70)
	Util.part(base, {
		name = "Deck",
		size = Vector3.new(Layout.DeckSize, 1.2, Layout.DeckSize),
		cf = CFrame.new(cx, cy - 0.55, deckZ), -- knapp über dem Gras (kein Flimmern)
		color = deckColor,
		material = Enum.Material.WoodPlanks,
		collide = true,
	})
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			Util.part(base, {
				name = "Pillar",
				shape = "cylinder",
				size = Vector3.new(cy + 4, 1.4, 1.4),
				cf = CFrame.new(
					cx + sx * (Layout.DeckSize / 2 - 1),
					(cy - 4) / 2,
					deckZ + sz * (Layout.DeckSize / 2 - 1)
				) * Util.vcyl(),
				color = deckColor:Lerp(Color3.new(0, 0, 0), 0.3),
				material = Enum.Material.Wood,
			})
		end
		Util.part(base, {
			name = "Rail",
			size = Vector3.new(0.4, 1.2, Layout.DeckSize - 2),
			cf = CFrame.new(cx + sx * (Layout.DeckSize / 2 - 0.3), cy + 0.6, deckZ),
			color = deckColor,
			material = Enum.Material.Wood,
			collide = true,
		})
	end

	-- Sammelfeld (hinten links) und Inselschild (hinten rechts)
	local backZ = cz - size / 2 - rim / 2
	local collector = Util.part(base, {
		name = "Collector",
		shape = "cylinder",
		size = Vector3.new(0.5, 6, 6),
		cf = CFrame.new(cx - size / 2 + 6, cy + 0.25, backZ) * Util.vcyl(),
		color = Color3.fromRGB(255, 205, 60),
		material = Enum.Material.Neon,
	})
	collector.CanTouch = true
	Util.particles(collector, "sparkle", Color3.fromRGB(255, 215, 80), 0.8)
	local cGui = labelGui(collector, Vector3.new(0, 4, 0), 2, 80)
	setLine(cGui, 1, "💰 0", Color3.fromRGB(255, 225, 90))
	setLine(cGui, 2, "Betreten zum Einsammeln")

	Util.part(base, {
		name = "SignPost",
		size = Vector3.new(0.6, 6, 0.6),
		cf = CFrame.new(cx + size / 2 - 8, cy + 3, backZ),
		color = Color3.fromRGB(120, 85, 50),
		material = Enum.Material.Wood,
	})
	local board = Util.part(base, {
		name = "SignBoard",
		size = Vector3.new(9, 3.4, 0.5),
		cf = CFrame.new(cx + size / 2 - 8, cy + 6.5, backZ),
		color = Color3.fromRGB(170, 120, 70),
		material = Enum.Material.WoodPlanks,
		collide = true,
	})
	local sGui = labelGui(board, Vector3.new(0, 3.6, 0), 3, 160)
	sGui.Name = "IslandSign"
	setLine(sGui, 1, "🏝️ Insel von " .. player.DisplayName, Color3.fromRGB(255, 255, 255))
	setLine(sGui, 2, "")
	setLine(sGui, 3, "")

	-- Gischt um den Strand, Laternen am Steg und Landschaft am linken Inselrand
	-- (rechts und vorne verlaufen die Wegweiser-Pfeile zum Katapult)
	for _, sx in ipairs({ -1, 1 }) do
		local x = cx + sx * (Layout.DeckSize / 2 - 0.3)
		local z = deckZ - Layout.DeckSize / 2 + 0.6
		Util.part(base, {
			name = "LanternPost",
			size = Vector3.new(0.5, 5, 0.5),
			cf = CFrame.new(x, cy + 2.5, z),
			color = Color3.fromRGB(90, 65, 40),
			material = Enum.Material.Wood,
		})
		local lamp = Util.part(base, {
			name = "Lantern",
			size = Vector3.new(1.1, 1.3, 1.1),
			cf = CFrame.new(x, cy + 5.6, z),
			color = Color3.fromRGB(255, 214, 120),
			material = Enum.Material.Neon,
			shadow = false,
		})
		Util.light(lamp, Color3.fromRGB(255, 210, 130), 14, 0.8)
	end
	local scenery = Instance.new("Folder")
	scenery.Name = "Scenery"
	scenery.Parent = base
	local leftX = cx - size / 2 - rim / 2
	local corner = total / 2 - radius + (radius + 3.5) * 0.7071 -- Strand vor den runden Ecken
	local spots = {
		{ leftX - 0.5, cy, cz - size / 3, 0.95, true },
		{ leftX - 0.5, cy, cz - size / 8, 0.85, false },
		{ leftX - 0.5, cy, cz + size / 8, 0.9, false },
		{ leftX - 0.5, cy, cz + size / 4, 1.0, true },
		{ leftX + 0.5, cy, cz + size / 2 + 4, 0.75, false },
		{ cx - corner, 1.0, cz - corner, 1.05, true },
		{ cx + corner, 1.0, cz - corner, 0.9, true },
		{ cx - corner, 1.0, cz + corner, 0.95, false },
	}
	for i, spot in ipairs(spots) do
		local kind = if spot[5] then Landscape.pick(look.tall, rng) else Landscape.pick(look.flora, rng)
		local prop = Props.build(kind, spot[4], ((plot * 7 + i * 3) % 10) / 10, look)
		prop:PivotTo(CFrame.new(spot[1], spot[2], spot[3]) * CFrame.Angles(0, i * 1.7 + plot, 0))
		prop.Parent = scenery
	end
	-- Gras und Blumen entlang der linken Kante (rechts verlaufen die Wegweiser-Pfeile)
	for i = 1, 6 do
		local z = cz - size / 2 + (i - 0.5) * size / 6
		local prop = Props.build(if i % 2 == 0 then "flowers" else "grass", 0.9, rng:next(), look)
		prop:PivotTo(CFrame.new(leftX + 1.8, cy, z) * CFrame.Angles(0, rng:next() * 6, 0))
		prop.Parent = scenery
	end

	-- Brücke vom Steg hinter der Reihe zur Inselrückseite
	local _, row = Layout.plotSlot(plot)
	local _, _, oz = Layout.zoneOrigin(worldIndex)
	local walkZ = oz + Layout.boardwalkZ(row) + Layout.BoardwalkWidth / 2
	local backZ = cz - total / 2 + 2
	local bridgeLen = backZ - walkZ
	if bridgeLen > 0.5 then
		local wood = Color3.fromRGB(165, 120, 75)
		local dark = Color3.fromRGB(110, 80, 50)
		Util.part(base, {
			name = "Bridge",
			size = Vector3.new(10, 1, bridgeLen),
			cf = CFrame.new(cx, cy - 0.5, walkZ + bridgeLen / 2),
			color = wood,
			material = Enum.Material.WoodPlanks,
			collide = true,
		})
		for _, dx in ipairs({ -1, 1 }) do
			Util.part(base, {
				name = "BridgeRail",
				size = Vector3.new(0.4, 1.4, bridgeLen),
				cf = CFrame.new(cx + dx * 4.8, cy + 0.7, walkZ + bridgeLen / 2),
				color = dark,
				material = Enum.Material.Wood,
				collide = true,
			})
		end
	end

	local items = Instance.new("Folder")
	items.Name = "Items"
	items.Parent = model

	syncCatapult(model, profile, player.UserId)
	syncItems(model, profile, player.UserId)
	IslandBuilder.updateLabels(model, profile, nil)
	return model
end

-- Gibt false zurück, wenn ein vollständiger Neuaufbau nötig ist
function IslandBuilder.sync(model: Model, profile: any, player: Player): boolean
	if
		model:GetAttribute("Expansion") ~= profile.island.expansion
		or model:GetAttribute("World") ~= worldOf(profile).id
	then
		return false
	end
	syncCatapult(model, profile, player.UserId)
	syncItems(model, profile, player.UserId)
	return true
end

-- Laufende Anzeigen (Sammelfeld, Schild, Labor, Stationseinkommen)
function IslandBuilder.updateLabels(model: Model, profile: any, ctx: any?)
	local base = model:FindFirstChild("Base")
	if not base then
		return
	end
	local sctx = Stats.context(ctx and ctx.passes or {}, ctx and ctx.now or os.time(), ctx and ctx.eventBonus or 0)
	local mult = Stats.incomeMultiplier(profile, sctx)
	local collector = base:FindFirstChild("Collector")
	if collector then
		setLine(collector:FindFirstChild("Label"), 1, "💰 " .. Format.number(math.floor(profile.island.pending)))
	end
	local board = base:FindFirstChild("SignBoard")
	if board then
		local gui = board:FindFirstChild("IslandSign")
		setLine(
			gui,
			2,
			string.format(
				"❤️ %s   ✨ Charme %s",
				Format.number(profile.island.likes),
				Format.number(Stats.charm(profile))
			)
		)
		setLine(
			gui,
			3,
			string.format("Einkommen: %s/s", Format.number(Stats.rawIncome(profile) * mult)),
			Color3.fromRGB(255, 225, 90)
		)
	end
	local items = model:FindFirstChild("Items")
	if not items then
		return
	end
	local occupants = Stats.stationOccupants(profile)
	for _, child in ipairs(items:GetChildren()) do
		local item = profile.island.items[child.Name]
		if item and item.kind == "building" then
			local sign = child:FindFirstChild("Sign")
			local gui = sign and sign:FindFirstChild("Label")
			if item.id == "station" then
				local uid = occupants[child.Name]
				local pet = uid and profile.pets[uid]
				local a = pet and Animals.ById[pet.id]
				if pet and a then
					local income = Formulas.petIncome(a.income, pet.evo or 0, item.level or 1) * mult
					setLine(gui, 2, "+" .. Format.number(income) .. "/s", Color3.fromRGB(255, 225, 90))
				end
			elseif item.id == "lab" then
				local level = item.level or 1
				local stored = profile.island.lab.stored
				local cap = Formulas.labCapacity(level)
				local text: string
				if stored >= cap then
					text = string.format("🥚 %d/%d – voll!", stored, cap)
				else
					local remaining = math.max(0, Formulas.labInterval(level) - (os.time() - profile.island.lab.last))
					text = string.format("🥚 %d/%d – nächstes in %s", stored, cap, Format.time(remaining))
				end
				setLine(gui, 2, text, Color3.fromRGB(180, 255, 200))
			end
		end
	end
end

return IslandBuilder
