--!nocheck
-- Rauchtests der Modellfabriken mit echten Roblox-Instanzen (Lune). Jede ungültige
-- Eigenschaft oder falsche Typzuweisung würde hier einen Fehler auslösen.

local Shared = game:GetService("ReplicatedStorage").Shared
local Animals = require(Shared.Config.Animals)

local function countParts(model)
	local n = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end

describe("Tiermodelle", function()
	local AnimalModels = require(Shared.Visual.AnimalModels)
	it("baut jedes Tier in allen Entwicklungsstufen", function()
		for _, a in ipairs(Animals.List) do
			for evo = 0, 3 do
				local ok, model = pcall(AnimalModels.build, a.id, evo)
				if not ok then
					error(a.id .. " (Stufe " .. evo .. "): " .. tostring(model))
				end
				expect(model.PrimaryPart ~= nil).toBeTruthy()
				local n = countParts(model)
				if n < 6 or n > 70 then
					error(a.id .. " hat unplausible Teileanzahl " .. n)
				end
				expect(model:GetAttribute("Height")).toBeGreaterThan(0.5)
			end
		end
	end)
	it("Entwicklung vergrößert das Tier", function()
		expect(AnimalModels.scaleOf("trop_krabbe", 3)).toBeGreaterThan(AnimalModels.scaleOf("trop_krabbe", 0))
	end)
end)

describe("Tier-Animationen", function()
	local AnimalModels = require(Shared.Visual.AnimalModels)
	local AnimalRig = require(Shared.Visual.AnimalRig)

	it("jedes Tier hat ein Gesicht und eine Bewegungsart", function()
		for _, a in ipairs(Animals.List) do
			local m = AnimalModels.build(a.id, 0)
			expect(m:FindFirstChild("Eye") ~= nil).toBeTruthy()
			expect(type(m:GetAttribute("Kind"))).toBe("string")
			local rig = AnimalRig.new(m)
			rig:update(CFrame.new(10, 0, 5), 1.3, true, true)
			rig:update(CFrame.new(10, 0, 5), 2.1, false, true)
		end
	end)

	it("Flügel schlagen, Körper folgt der Grundlage, Augen blinzeln", function()
		local m = AnimalModels.build("trop_papagei", 0)
		local rig = AnimalRig.new(m)
		local wing = m:FindFirstChild("Wing")
		local before = wing.CFrame
		local mesh = m:FindFirstChild("Eye"):FindFirstChildOfClass("SpecialMesh")
		local open = mesh.Scale.Y
		rig:update(CFrame.new(50, 0, 0), 0.2, true, true)
		local wingA = wing.CFrame
		rig:update(CFrame.new(50, 0, 0), 0.25, true, true)
		-- Flügel dreht sich relativ zum Körper
		local rel1 = m.PrimaryPart.CFrame:ToObjectSpace(wingA)
		local rel2 = m.PrimaryPart.CFrame:ToObjectSpace(wing.CFrame)
		expect((rel1.LookVector - rel2.LookVector).Magnitude + (rel1.UpVector - rel2.UpVector).Magnitude > 0.01).toBeTruthy()
		expect((m.PrimaryPart.CFrame.Position - Vector3.new(50, 0, 0)).Magnitude < 3).toBeTruthy()
		expect((before.Position - wing.CFrame.Position).Magnitude > 10).toBeTruthy()
		-- Blinzeln: die Augen werden kurz flach und kommen zurück
		rig:update(CFrame.new(50, 0, 0), 0.3, false, true)
		expect(mesh.Scale.Y < open).toBeTruthy()
		rig:update(CFrame.new(50, 0, 0), 0.6, false, true)
		expect(math.abs(mesh.Scale.Y - open) < 1e-4).toBeTruthy()
	end)

	it("seltene Tiere zeigen ihre Seltenheit", function()
		local Rarities = require(Shared.Config.Rarities)
		for _, a in ipairs(Animals.List) do
			local r = Rarities.ById[a.rarity]
			local m = AnimalModels.build(a.id, 0)
			if r.effect == "aura" or r.effect == "rainbow" then
				expect(m:FindFirstChild("AuraRing") ~= nil).toBeTruthy()
			elseif r.effect == nil then
				expect(m:FindFirstChild("AuraRing") == nil).toBeTruthy()
			end
		end
	end)
end)

describe("Weitere Modelle", function()
	local Eggs = require(Shared.Config.Eggs)
	local Catapults = require(Shared.Config.Catapults)
	local Buildings = require(Shared.Config.Buildings)
	local Cosmetics = require(Shared.Config.Cosmetics)
	local EggModels = require(Shared.Visual.EggModels)
	local CatapultModels = require(Shared.Visual.CatapultModels)
	local BuildingModels = require(Shared.Visual.BuildingModels)
	local DecorationModels = require(Shared.Visual.DecorationModels)
	local Props = require(Shared.Visual.Props)

	it("baut alle Eier mit allen Ei-Skins", function()
		for _, egg in ipairs(Eggs.List) do
			for _, c in ipairs(Cosmetics.List) do
				if c.slot == "eggSkin" then
					local m = EggModels.build(egg.id, c.id)
					expect(m.PrimaryPart ~= nil).toBeTruthy()
				end
			end
		end
	end)
	it("baut alle Katapulte mit Arm, Ei-Platz und Winkeln", function()
		for _, cat in ipairs(Catapults.List) do
			local m = CatapultModels.build(cat.id, "cskin_pink")
			local arm = m:FindFirstChild("Arm")
			expect(arm ~= nil).toBeTruthy()
			expect(arm.PrimaryPart ~= nil).toBeTruthy()
			expect(arm:FindFirstChild("EggSlot") ~= nil).toBeTruthy()
			expect(type(m:GetAttribute("RestAngle"))).toBe("number")
			expect(type(m:GetAttribute("FireAngle"))).toBe("number")
		end
	end)
	it("Katapultarm lässt sich drehen", function()
		local m = CatapultModels.build("cat_holz")
		local slot = m.Arm.EggSlot
		local before = slot.CFrame.Position
		CatapultModels.setArmAngle(m, m:GetAttribute("FireAngle"))
		local after = slot.CFrame.Position
		expect((after - before).Magnitude).toBeGreaterThan(3)
		-- abgefeuert liegt das Ei weiter vorne (+Z) und höher
		expect(after.Z).toBeGreaterThan(before.Z)
	end)
	it("Ausbaustufen schmücken das Katapult sichtbar", function()
		local function count(m, name)
			local n = 0
			local tier = m:FindFirstChild("Tier")
			if tier then
				for _, d in ipairs(tier:GetChildren()) do
					if d.Name == name then
						n += 1
					end
				end
			end
			return n
		end
		for _, cat in ipairs(Catapults.List) do
			local m = CatapultModels.build(cat.id)
			CatapultModels.decorate(m, 0)
			expect(m:FindFirstChild("Tier")).toBe(nil)
			CatapultModels.decorate(m, 1)
			expect(count(m, "Flag")).toBe(1)
			CatapultModels.decorate(m, 3)
			expect(count(m, "Flag")).toBe(2)
			expect(count(m, "Gem")).toBe(2)
			CatapultModels.decorate(m, 4)
			expect(m.PrimaryPart:FindFirstChild("FX_TierSparkle") ~= nil).toBeTruthy()
			-- Fahnen stehen neben dem Gestell, nicht im Arm
			for _, d in ipairs(m.Tier:GetChildren()) do
				expect(d.CanCollide).toBe(false)
			end
			-- zurückstufen räumt auf
			CatapultModels.decorate(m, 1)
			expect(m.PrimaryPart:FindFirstChild("FX_TierSparkle")).toBe(nil)
			expect(count(m, "Gem")).toBe(0)
			expect(m:GetAttribute("UpgradeTier")).toBe(1)
		end
	end)
	it("baut alle Gebäude in allen Stufen", function()
		for _, b in ipairs(Buildings.Buildings) do
			for level = 1, b.maxLevel do
				local m = BuildingModels.build(b.id, level, 6)
				expect(m.PrimaryPart ~= nil).toBeTruthy()
				expect(m:FindFirstChild("Sign") ~= nil).toBeTruthy()
			end
		end
		expect(BuildingModels.build("station", 1, 6):FindFirstChild("AnimalSpot") ~= nil).toBeTruthy()
		expect(BuildingModels.build("lab", 1, 6):FindFirstChild("Output") ~= nil).toBeTruthy()
	end)
	it("baut alle Dekorationen", function()
		for _, d in ipairs(Buildings.Decorations) do
			local m = DecorationModels.build(d.id, 6)
			expect(#m:GetChildren()).toBeGreaterThan(1)
		end
	end)
	it("baut alle Requisiten", function()
		for _, kind in ipairs(Props.Kinds) do
			expect(#Props.build(kind, 1, 0.5):GetChildren()).toBeGreaterThan(1)
		end
	end)
end)

describe("Welten und Inseln", function()
	local Server = game:GetService("ServerScriptService").Server
	local WorldBuilder = require(Server.World.WorldBuilder)
	local IslandBuilder = require(Server.World.IslandBuilder)
	local Worlds = require(Shared.Config.Worlds)
	local DataSchema = require(Shared.Logic.DataSchema)

	it("baut alle sechs Welten", function()
		local root = Instance.new("Folder")
		for _, w in ipairs(Worlds.List) do
			local zone = WorldBuilder.buildZone(w.index, root)
			local n = 0
			for _ in pairs(zone.portals) do
				n += 1
			end
			expect(n).toBe(#Worlds.List)
			local maxPlots = require(Shared.Config.GameConfig).MaxPlots
			expect(zone.plots[maxPlots] ~= nil).toBeTruthy()
			expect(zone.plots[maxPlots + 1]).toBe(nil)
			WorldBuilder.setPlotOccupied(zone, 3, true)
			WorldBuilder.updateBoards(
				zone,
				{ { id = "distance", format = "distance", entries = { { name = "Test", value = 123.4 } } } }
			)
		end
	end)
	it("baut eine Insel und synchronisiert Änderungen inkrementell", function()
		local profile = DataSchema.default()
		profile.island.items.i1 = { kind = "building", id = "station", x = 0, z = 0, r = 0, level = 1 }
		profile.island.items.i2 = { kind = "building", id = "lab", x = 4, z = 0, r = 1, level = 2 }
		profile.island.items.i3 = { kind = "decoration", id = "deco_palme", x = 0, z = 5, r = 0 }
		profile.pets.p1 = { id = "trop_affe", evo = 1, locked = false, equipped = false, station = "i1", t = 0 }
		local player = { UserId = 42, DisplayName = "Tester", Name = "Tester" }
		local model = IslandBuilder.build(2, 1, profile, player)
		local items = model.Items
		expect(#items:GetChildren()).toBe(3)
		expect(items.i1:FindFirstChild("Animal") ~= nil).toBeTruthy()
		expect(model:FindFirstChild("Catapult") ~= nil).toBeTruthy()
		local labBefore = items.i2
		-- Änderung: Station aufwerten, Deko entfernen
		profile.island.items.i1.level = 2
		profile.island.items.i3 = nil
		expect(IslandBuilder.sync(model, profile, player)).toBe(true)
		expect(#items:GetChildren()).toBe(2)
		expect(items.i2 == labBefore).toBeTruthy() -- unverändert, nicht neu gebaut
		expect(items.i1:GetAttribute("Sig")).toBe("building|station|0|0|0|2|trop_affe:1")
		IslandBuilder.updateLabels(model, profile, nil)
		-- Erweiterung erzwingt Neuaufbau
		profile.island.expansion = 2
		expect(IslandBuilder.sync(model, profile, player)).toBe(false)
	end)
end)
