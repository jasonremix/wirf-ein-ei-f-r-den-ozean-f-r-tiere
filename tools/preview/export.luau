--!nocheck
-- Exportiert prozedurale Spielmodelle und ganze Szenen als JSON für die 3D-Vorschau
-- (tools/preview/shot.mjs). So lassen sich Änderungen an Modellen und Welten ohne Roblox Studio
-- als Bild prüfen.
--
--   lune run tests/run.luau --script tools/preview/export.luau <ausgabe.json> models <art:id,...>
--   lune run tests/run.luau --script tools/preview/export.luau <ausgabe.json> scene <weltIndex> [ausbau] [nachbarn]
--
-- Arten für "models": animal (id[:evo]), egg, catapult (id[:ausbaustufe]), building (id[:level]),
-- decoration, prop (id[:variante])

local Shared = game:GetService("ReplicatedStorage").Shared
local ServerScriptService = game:GetService("ServerScriptService")

local out, mode = ARGS[1], ARGS[2]

local function shapeOf(d)
	if d:IsA("WedgePart") then
		return "wedge"
	elseif d:IsA("CornerWedgePart") then
		return "cornerwedge"
	elseif d:FindFirstChildOfClass("SpecialMesh") then
		return "ellipsoid"
	elseif d.Shape == Enum.PartType.Ball then
		return "ball"
	elseif d.Shape == Enum.PartType.Cylinder then
		return "cylinder"
	end
	return "block"
end

local function round(x, k)
	local m = 10 ^ (k or 3)
	return math.floor(x * m + 0.5) / m
end

local function hex(c)
	return string.format(
		"#%02X%02X%02X",
		math.floor(c.R * 255 + 0.5),
		math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5)
	)
end

local function cf(c)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = c:GetComponents()
	return {
		p = { round(x), round(y), round(z) },
		r = {
			round(r00, 4),
			round(r01, 4),
			round(r02, 4),
			round(r10, 4),
			round(r11, 4),
			round(r12, 4),
			round(r20, 4),
			round(r21, 4),
			round(r22, 4),
		},
	}
end

local function partOf(d)
	local c = cf(d.CFrame)
	return {
		n = d.Name,
		s = shapeOf(d),
		z = { round(d.Size.X), round(d.Size.Y), round(d.Size.Z) },
		p = c.p,
		r = c.r,
		c = hex(d.Color),
		t = round(d.Transparency, 2),
		m = string.match(tostring(d.Material), "([%w]+)$"),
	}
end

-- Teile, Lichter und Partikel eines Baums
local function dump(root)
	local parts, lights, fx = {}, {}, {}
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			if d.Transparency < 0.98 then
				table.insert(parts, partOf(d))
			end
		elseif d:IsA("PointLight") or d:IsA("SpotLight") then
			local host = d.Parent
			if host and host:IsA("BasePart") then
				local p = host.CFrame.Position
				table.insert(
					lights,
					{ p = { round(p.X), round(p.Y), round(p.Z) }, c = hex(d.Color), range = d.Range, b = d.Brightness }
				)
			end
		elseif d:IsA("ParticleEmitter") then
			local host = d.Parent
			if host and host:IsA("BasePart") then
				local p = host.CFrame.Position
				table.insert(fx, { p = { round(p.X), round(p.Y), round(p.Z) }, name = d.Name })
			end
		end
	end
	return parts, lights, fx
end

local function build(kind, id)
	if kind == "animal" then
		local name, evo = string.match(id, "^([^:]+):?(%d*)$")
		return require(Shared.Visual.AnimalModels).build(name, tonumber(evo) or 0)
	elseif kind == "egg" then
		return require(Shared.Visual.EggModels).build(id)
	elseif kind == "catapult" then
		-- id[:ausbaustufe 0–4]
		local name, tier = string.match(id, "^([^:]+):?(%d*)$")
		local CatapultModels = require(Shared.Visual.CatapultModels)
		local m = CatapultModels.build(name)
		if tier ~= "" then
			CatapultModels.decorate(m, tonumber(tier) :: number)
		end
		return m
	elseif kind == "building" then
		local name, level = string.match(id, "^([^:]+):?(%d*)$")
		return require(Shared.Visual.BuildingModels).build(name, tonumber(level) or 1, 6)
	elseif kind == "decoration" then
		return require(Shared.Visual.DecorationModels).build(id, 6)
	elseif kind == "prop" then
		local name, variant = string.match(id, "^([^:]+):?([%d%.]*)$")
		return require(Shared.Visual.Props).build(name, 1, tonumber(variant) or 0.5)
	end
	error("unbekannte Art " .. tostring(kind))
end

-- Terrain-Operationen mitschreiben (TerrainKit protokolliert, wenn log eine Tabelle ist)
local TerrainKit
do
	local ok, mod = pcall(function()
		return require(Shared.Visual.TerrainKit)
	end)
	if ok then
		TerrainKit = mod
		TerrainKit.log = {}
	end
end

local function terrainOps()
	if not TerrainKit or not TerrainKit.log then
		return {}
	end
	local list = {}
	for _, op in ipairs(TerrainKit.log) do
		local c = cf(op.cf)
		table.insert(list, {
			k = op.kind,
			p = c.p,
			r = c.r,
			z = { round(op.size.X), round(op.size.Y), round(op.size.Z) },
			m = string.match(tostring(op.material), "([%w]+)$"),
		})
	end
	return list
end

if mode == "models" then
	local list = {}
	for item in string.gmatch(ARGS[3], "[^,]+") do
		local kind, id = string.match(item, "^(%w+):(.+)$")
		local m = build(kind, id)
		local parts, lights, fx = dump(m)
		table.insert(list, {
			name = id,
			kind = kind,
			pivot = cf(m:GetPivot()),
			height = m:GetAttribute("Height"),
			parts = parts,
			lights = lights,
			fx = fx,
		})
	end
	writeFile(out, jsonEncode(list))
	print(#list .. " Modelle → " .. out)
elseif mode == "scene" then
	local Worlds = require(Shared.Config.Worlds)
	local Animals = require(Shared.Config.Animals)
	local DataSchema = require(Shared.Logic.DataSchema)
	local Layout = require(Shared.Logic.Layout)
	local IslandBuilder = require(ServerScriptService.Server.World.IslandBuilder)
	local WorldBuilder = require(ServerScriptService.Server.World.WorldBuilder)

	local index = tonumber(ARGS[3]) or 1
	local expansion = tonumber(ARGS[4]) or 2
	local world = Worlds.List[index]

	local profile = DataSchema.default()
	profile.worlds.current = world.id
	profile.worlds.unlocked[world.id] = true
	profile.island.expansion = expansion
	-- Ein typisch ausgebautes Grundstück mit Tieren aus dieser Welt auf den Stationen
	local worldAnimals = {}
	for _, a in ipairs(Animals.List) do
		if a.world == world.id and not a.event then
			table.insert(worldAnimals, a.id)
		end
	end
	local items = {
		{ kind = "building", id = "station", x = 0, z = 0 },
		{ kind = "building", id = "station", x = 2, z = 0 },
		{ kind = "building", id = "station", x = 4, z = 0 },
		{ kind = "building", id = "lighthouse", x = 6, z = 0 },
		{ kind = "decoration", id = "deco_palme", x = 0, z = 3 },
		{ kind = "decoration", id = "deco_fackel", x = 2, z = 3 },
		{ kind = "decoration", id = "deco_blumen", x = 4, z = 3 },
	}
	local pi = 0
	for i, it in ipairs(items) do
		local itemId = "i" .. i
		profile.island.items[itemId] = { kind = it.kind, id = it.id, x = it.x, z = it.z, r = 0, level = 2 }
		if it.id == "station" and #worldAnimals > 0 then
			pi += 1
			local animalId = worldAnimals[((pi * 3) % #worldAnimals) + 1]
			profile.pets["p" .. pi] = { id = animalId, evo = 0, station = itemId, locked = false }
		end
	end
	local player = { UserId = 1, DisplayName = "Spieler", Name = "Spieler" }
	local zone = WorldBuilder.buildZone(index, Instance.new("Folder"))
	local island = IslandBuilder.build(1, index, profile, player)
	WorldBuilder.setPlotOccupied(zone, 1, true)
	local iparts, ilights, ifx = dump(island)
	-- weitere bewohnte Grundstücke (Nachbarn) für einen Eindruck der Inselstadt
	local neighbours = tonumber(ARGS[5]) or 0
	for plot = 2, neighbours + 1 do
		local np = DataSchema.default()
		np.worlds.current = world.id
		np.island.expansion = 1 + (plot * 7) % 5
		local other = IslandBuilder.build(plot, index, np, { UserId = plot, DisplayName = "N" .. plot, Name = "N" })
		WorldBuilder.setPlotOccupied(zone, plot, true)
		local op = dump(other)
		table.move(op, 1, #op, #iparts + 1, iparts)
	end
	local zparts, zlights, zfx = dump(zone.model)
	local labels = {}
	for _, d in ipairs(zone.model:GetDescendants()) do
		if d:IsA("BillboardGui") then
			local host = d.Parent
			local text = d:FindFirstChildWhichIsA("TextLabel", true)
			if host and host:IsA("BasePart") and text then
				local p = host.CFrame.Position + d.StudsOffsetWorldSpace
				table.insert(labels, { text = text.Text, p = { round(p.X), round(p.Y), round(p.Z) } })
			end
		end
	end
	local ox = Layout.zoneOrigin(index)
	local look = require(Shared.Config.WorldLooks)[world.id]
	local terrainColors = {}
	if look and look.shallowMaterial then
		terrainColors[look.shallowMaterial] = look.shallow
	end
	writeFile(
		out,
		jsonEncode({
			world = world,
			look = look,
			terrainColors = terrainColors,
			origin = ox,
			island = {
				cx = island:GetAttribute("CX"),
				cy = island:GetAttribute("CY"),
				cz = island:GetAttribute("CZ"),
				size = island:GetAttribute("Size"),
			},
			parts = iparts,
			zone = zparts,
			lights = table.move(zlights, 1, #zlights, #ilights + 1, ilights),
			fx = table.move(zfx, 1, #zfx, #ifx + 1, ifx),
			labels = labels,
			terrain = terrainOps(),
		})
	)
	print(
		string.format(
			"%s: %d Inselteile, %d Zonenteile, %d Terrain-Operationen → %s",
			world.id,
			#iparts,
			#zparts,
			#terrainOps(),
			out
		)
	)
else
	error("Modus: models | scene")
end
