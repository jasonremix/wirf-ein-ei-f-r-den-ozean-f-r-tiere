--!nocheck
-- Exportiert die echten, prozedural gebauten Spielmodelle als JSON für den Trailer (three.js).
-- Jedes Teil: Form, Größe, Lage (CFrame), Farbe, Transparenz, Material, Name und Gruppe.
--
--   lune run tests/run.luau --script trailer/tools/export_models.luau <ordner> world|models|hatch
--
-- world : Insel (Spieler-Grundstück mit Katapult) + Zone (Ozean-Bojen, Inselchen, Hub) je Welt
-- models: Eier und Tiere einzeln (lokal um den Ursprung)
-- hatch : Zeitleiste der Schlüpf-Animation je Welt (30 Bilder/s), direkt aus Hatch.play

local Shared = game:GetService("ReplicatedStorage").Shared
local Worlds = require(Shared.Config.Worlds)

local outDir, mode = ARGS[1], ARGS[2]

local function hex(c)
	return string.format(
		"#%02X%02X%02X",
		math.floor(c.R * 255 + 0.5),
		math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5)
	)
end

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

local function materialOf(d)
	local m = tostring(d.Material)
	return string.match(m, "([%w]+)$") or m
end

local function num(x)
	local s = string.format("%.3f", x)
	s = string.gsub(s, "0+$", "")
	s = string.gsub(s, "%.$", "")
	if s == "-0" then
		s = "0"
	end
	return s
end

local function partJson(d, group)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = d.CFrame:GetComponents()
	local r = {}
	for _, v in ipairs({ r00, r01, r02, r10, r11, r12, r20, r21, r22 }) do
		table.insert(r, string.format("%.4f", v))
	end
	return string.format(
		'{"n":"%s","s":"%s","z":[%s,%s,%s],"p":[%s,%s,%s],"r":[%s],"c":"%s","t":%s,"m":"%s"%s}',
		d.Name,
		shapeOf(d),
		num(d.Size.X),
		num(d.Size.Y),
		num(d.Size.Z),
		num(x),
		num(y),
		num(z),
		table.concat(r, ","),
		hex(d.Color),
		num(d.Transparency),
		materialOf(d),
		if group then string.format(',"g":"%s"', group) else ""
	)
end

-- Gruppe eines Teils: Katapult-Arm (wird animiert) oder nichts
local function groupOf(d)
	local p = d.Parent
	while p do
		if p:IsA("Model") and p.Name == "Arm" then
			return "arm"
		end
		p = p.Parent
	end
	return nil
end

local function dumpParts(root, skip)
	local list = {}
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.97 and not (skip and skip(d)) then
			table.insert(list, partJson(d, groupOf(d)))
		end
	end
	return list
end

local function cfJson(cf)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return string.format(
		'{"p":[%s,%s,%s],"r":[%s,%s,%s,%s,%s,%s,%s,%s,%s]}',
		num(x),
		num(y),
		num(z),
		num(r00),
		num(r01),
		num(r02),
		num(r10),
		num(r11),
		num(r12),
		num(r20),
		num(r21),
		num(r22)
	)
end

local function esc(s)
	return (string.gsub(string.gsub(s, "\\", "\\\\"), '"', '\\"'))
end

------------------------------------------------------------------------------------------
if mode == "world" then
	local ServerScriptService = game:GetService("ServerScriptService")
	local DataSchema = require(Shared.Logic.DataSchema)
	local IslandBuilder = require(ServerScriptService.Server.World.IslandBuilder)
	local WorldBuilder = require(ServerScriptService.Server.World.WorldBuilder)
	local Layout = require(Shared.Logic.Layout)

	for index, world in ipairs(Worlds.List) do
		-- ein ausgebautes Spieler-Grundstück: echte Gebäude und Deko aus dem Bau-Menü
		local profile = DataSchema.default()
		profile.worlds.current = world.id
		profile.worlds.unlocked[world.id] = true
		profile.island.expansion = 2
		local items = {
			{ kind = "building", id = "station", x = 0, z = 0 },
			{ kind = "building", id = "lighthouse", x = 3, z = 0 },
			{ kind = "decoration", id = "deco_palme", x = 0, z = 3 },
			{ kind = "decoration", id = "deco_fackel", x = 2, z = 3 },
			{ kind = "decoration", id = "deco_blumen", x = 4, z = 3 },
		}
		for i, it in ipairs(items) do
			profile.island.items["i" .. i] = { kind = it.kind, id = it.id, x = it.x, z = it.z, r = 0, level = 2 }
		end
		local player = { UserId = 1, DisplayName = "Spieler", Name = "Spieler" }
		local island = IslandBuilder.build(3, index, profile, player)
		local cat = island:FindFirstChild("Catapult")
		local parts = dumpParts(island)
		local catJson = "null"
		if cat then
			local root = cat.PrimaryPart
			local off = cat:GetAttribute("PivotOffset")
			local rest = cat:GetAttribute("RestAngle") or 0
			local fire = cat:GetAttribute("FireAngle") or 1
			local slot = cat:FindFirstChild("EggSlot", true)
			local pivotRest = root.CFrame * CFrame.new(off) * CFrame.Angles(rest, 0, 0)
			catJson = string.format(
				'{"root":%s,"pivot":%s,"rest":%s,"fire":%s,"slot":[%s,%s,%s]}',
				cfJson(root.CFrame),
				cfJson(pivotRest),
				num(rest),
				num(fire),
				num(slot.CFrame.Position.X),
				num(slot.CFrame.Position.Y),
				num(slot.CFrame.Position.Z)
			)
		end
		local zone = WorldBuilder.buildZone(index, Instance.new("Folder"))
		local zparts = dumpParts(zone.model, function(d)
			return d.Name == "Water" or d.Name == "Seabed"
		end)
		-- Beschriftungen der Distanzbojen (BillboardGuis im Spiel)
		local labels = {}
		for _, d in ipairs(zone.model:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == "Marker" then
				local gui = d:FindFirstChild("MarkerLabel")
				local text = gui and gui:FindFirstChildWhichIsA("TextLabel", true)
				if text then
					local p = d.CFrame.Position
					table.insert(
						labels,
						string.format('{"text":"%s","p":[%s,%s,%s]}', esc(text.Text), num(p.X), num(p.Y), num(p.Z))
					)
				end
			end
		end
		local ox = Layout.zoneOrigin(index)
		local a = world.atmosphere
		local json = string.format(
			'{"id":"%s","name":"%s","origin":%s,"ocean":["%s","%s",%s],"ground":["%s","%s"],"accent":"%s",'
				.. '"atmosphere":{"clockTime":%s,"fog":"%s","fogEnd":%s,"color":"%s","decay":"%s","tint":"%s","ambient":"%s","outdoor":"%s","brightness":%s},'
				.. '"island":{"cx":%s,"cy":%s,"cz":%s,"size":%s},"catapult":%s,"parts":[%s],"zone":[%s],"labels":[%s]}',
			world.id,
			esc(world.name),
			num(ox),
			world.oceanColor,
			world.oceanColor2,
			num(world.oceanTransparency),
			world.groundColor,
			world.groundTopColor,
			world.accentColor,
			num(a.clockTime),
			a.fogColor,
			num(a.fogEnd),
			a.atmosphereColor,
			a.decay,
			a.tint,
			a.ambient,
			a.outdoorAmbient,
			num(a.brightness),
			num(island:GetAttribute("CX")),
			num(island:GetAttribute("CY")),
			num(island:GetAttribute("CZ")),
			num(island:GetAttribute("Size")),
			catJson,
			table.concat(parts, ","),
			table.concat(zparts, ","),
			table.concat(labels, ",")
		)
		writeFile(outDir .. "/world_" .. world.id .. ".json", json)
		print(world.id, #parts, "island parts", #zparts, "zone parts", #labels, "labels")
		zone.model:Destroy()
		island:Destroy()
	end
elseif mode == "models" then
	local EggModels = require(Shared.Visual.EggModels)
	local AnimalModels = require(Shared.Visual.AnimalModels)
	local Animals = require(Shared.Config.Animals)
	local Rarities = require(Shared.Config.Rarities)
	local Eggs = require(Shared.Config.Eggs)
	local out = {}
	for _, id in ipairs({
		"egg_strand",
		"egg_schnee",
		"egg_dschungel",
		"egg_magma",
		"egg_wolken",
		"egg_sternen",
		"egg_evt_silvester",
	}) do
		local m = EggModels.build(id, nil, 1)
		local e = Eggs.ById[id]
		table.insert(
			out,
			string.format(
				'{"kind":"egg","id":"%s","name":"%s","world":"%s","pivot":%s,"parts":[%s]}',
				id,
				esc(e.name),
				e.world,
				cfJson(m:GetPivot()),
				table.concat(dumpParts(m), ",")
			)
		)
	end
	for _, id in ipairs({
		"trop_phoenix",
		"trop_krabbe",
		"ice_drache",
		"jun_drache",
		"vol_drache",
		"sky_einhorn",
		"gal_drache",
		"ice_robbe",
		"ice_eule",
		"jun_tiger",
		"vol_salamander",
		"sky_schaf",
		"sky_pegasus",
		"gal_mondhase",
		"gal_nebelfuchs",
		-- Silvester und weitere Bewegungsarten (schweben, Tentakel, hüpfen, schwimmen)
		"evt_gluecksschwein",
		"evt_kleeblatthase",
		"evt_mitternachtsdrache",
		"evt_festivalwal",
		"gal_qualle",
		"trop_kraken",
		"jun_frosch",
		"ice_pinguin",
		"trop_delfin",
		"gal_schwarzesloch",
	}) do
		local a = Animals.ById[id]
		local r = Rarities.ById[a.rarity]
		local m = AnimalModels.build(id, 0, 1)
		table.insert(
			out,
			string.format(
				'{"kind":"animal","id":"%s","name":"%s","world":"%s","rarity":"%s","rarityName":"%s","color":"%s","color2":"%s","type":"%s","scale":%s,"hover":%s,"pivot":%s,"parts":[%s]}',
				id,
				esc(a.name),
				a.world,
				a.rarity,
				esc(r.name),
				r.color,
				r.color2,
				tostring(m:GetAttribute("Kind") or "quadruped"),
				num(tonumber(m:GetAttribute("Scale")) or 1),
				if m:GetAttribute("Hover") == true then "true" else "false",
				cfJson(m:GetPivot()),
				table.concat(dumpParts(m), ",")
			)
		)
	end
	writeFile(outDir .. "/models.json", "[" .. table.concat(out, ",") .. "]")
	print("models", #out)
elseif mode == "hatch" then
	ClientHarness.install()
	local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
	local Anim = require(Client.Core.Anim)
	local Hatch = require(Client.Controllers.Hatch)
	local FPS = 30
	local cases = {
		{ "egg_strand", "trop_phoenix", "divine" },
		{ "egg_schnee", "ice_drache", "divine" },
		{ "egg_dschungel", "jun_drache", "divine" },
		{ "egg_magma", "vol_drache", "legendary" },
		{ "egg_wolken", "sky_einhorn", "secret" },
		{ "egg_sternen", "gal_drache", "mythic" },
	}
	for _, c in ipairs(cases) do
		local parent = Instance.new("Folder")
		parent.Parent = game:GetService("Workspace")
		local total, burstAt = Hatch.play({
			pos = Vector3.new(0, 0.3, 0),
			eggId = c[1],
			animal = c[2],
			rarity = c[3],
			own = true,
			luck = 12.5,
			isNew = true,
			parent = parent,
		})
		local ids, statics = {}, {}
		local nextId = 0
		local frames = {}
		local tags = {}
		local frameCount = math.floor(total * FPS + 0.5)
		for f = 0, frameCount do
			local rows = {}
			for _, d in ipairs(parent:GetDescendants()) do
				if d:IsA("BasePart") and d.Transparency < 0.99 then
					local id = ids[d]
					if not id then
						id = nextId
						nextId += 1
						ids[d] = id
						table.insert(
							statics,
							string.format('{"id":%d,"n":"%s","s":"%s","m":"%s"}', id, d.Name, shapeOf(d), materialOf(d))
						)
					end
					local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = d.CFrame:GetComponents()
					local vals = { tostring(id), num(x), num(y), num(z) }
					for _, v in ipairs({ r00, r01, r02, r10, r11, r12, r20, r21, r22 }) do
						table.insert(vals, string.format("%.3f", v))
					end
					table.insert(vals, num(d.Size.X))
					table.insert(vals, num(d.Size.Y))
					table.insert(vals, num(d.Size.Z))
					table.insert(vals, '"' .. hex(d.Color) .. '"')
					table.insert(vals, num(d.Transparency))
					table.insert(rows, "[" .. table.concat(vals, ",") .. "]")
				end
				if d:IsA("TextLabel") and f == frameCount - FPS then
					table.insert(tags, string.format('{"n":"%s","text":"%s"}', d.Name, esc(d.Text)))
				end
			end
			table.insert(frames, "[" .. table.concat(rows, ",") .. "]")
			Anim.tick(1 / FPS)
		end
		local json = string.format(
			'{"egg":"%s","animal":"%s","rarity":"%s","style":"%s","fps":%d,"total":%s,"burstAt":%s,"parts":[%s],"frames":[%s],"tags":[%s]}',
			c[1],
			c[2],
			c[3],
			Hatch.styleFor(c[1]).label,
			FPS,
			num(total),
			num(burstAt),
			table.concat(statics, ","),
			table.concat(frames, ","),
			table.concat(tags, ",")
		)
		writeFile(outDir .. "/hatch_" .. c[1] .. ".json", json)
		print(c[1], c[2], "frames", #frames, "parts", nextId, "burstAt", burstAt, "total", total)
		Anim.clear()
		parent:Destroy()
	end
end
