local RS = game:GetService("ReplicatedStorage")
local Config = RS.Shared.Config
local Rarities = require(Config.Rarities)
local Worlds = require(Config.Worlds)
local Animals = require(Config.Animals)
local Eggs = require(Config.Eggs)
local Catapults = require(Config.Catapults)
local Buildings = require(Config.Buildings)
local Cosmetics = require(Config.Cosmetics)
local Progression = require(Config.Progression)
local Events = require(Config.Events)
local Monetization = require(Config.Monetization)

describe("Konfiguration", function()
	it("Schlüpf-Spannung wächst mit der Seltenheit und ist begrenzt", function()
		local GameConfig = require(Config.GameConfig)
		local prev = 0
		for _, r in ipairs(Rarities.List) do
			local d = GameConfig.hatchDelay(r.order)
			expect(d >= prev).toBe(true)
			expect(d <= GameConfig.Hatch.Settle + GameConfig.Hatch.SuspenseMax).toBe(true)
			prev = d
		end
		expect(GameConfig.hatchDelay(1)).toBeNear(1.15, 1e-9)
		expect(GameConfig.hatchDelay(8) > GameConfig.hatchDelay(1) + 1).toBe(true)
	end)
	it("hat mindestens sieben Seltenheitsstufen", function()
		expect(#Rarities.List >= 7).toBeTruthy()
	end)
	it("hat genau sechs Welten in Reihenfolge", function()
		expect(#Worlds.List).toBe(6)
		for i, w in ipairs(Worlds.List) do
			expect(w.index).toBe(i)
		end
	end)
	it("Welten werden schrittweise teurer", function()
		for i = 2, #Worlds.List do
			expect(Worlds.List[i].unlock.coins).toBeGreaterThan(Worlds.List[i - 1].unlock.coins)
			expect(Worlds.List[i].coinMultiplier).toBeGreaterThan(Worlds.List[i - 1].coinMultiplier)
		end
	end)
	it("jedes Tier hat gültige Seltenheit, Welt und Modell", function()
		for _, a in ipairs(Animals.List) do
			expect(Rarities.ById[a.rarity] ~= nil).toBeTruthy()
			expect(a.world == "event" or Worlds.ById[a.world] ~= nil).toBeTruthy()
			expect(type(a.model.type)).toBe("string")
			expect(a.income).toBeGreaterThan(0)
			expect(a.power).toBeGreaterThan(0)
		end
	end)
	it("jede Welt hat eigene Tiere, Eier und Katapulte", function()
		for _, w in ipairs(Worlds.List) do
			local animals, cats = 0, 0
			for _, a in ipairs(Animals.List) do
				if a.world == w.id then
					animals += 1
				end
			end
			for _, c in ipairs(Catapults.List) do
				if c.world == w.id then
					cats += 1
				end
			end
			expect(animals >= 8).toBeTruthy()
			expect(#Eggs.ByWorld[w.id] >= 3).toBeTruthy()
			expect(cats >= 1).toBeTruthy()
		end
	end)
	it("jedes Welt-Tier ist aus mindestens einem Ei erhältlich", function()
		local reachable = {}
		for _, e in ipairs(Eggs.List) do
			for _, p in ipairs(e.pool) do
				reachable[p.animal] = true
			end
		end
		for _, a in ipairs(Animals.List) do
			if not reachable[a.id] then
				error("Tier nicht erhältlich: " .. a.id)
			end
		end
	end)
	it("Ei-Chancen ergeben jeweils 100 %", function()
		for _, e in ipairs(Eggs.List) do
			local sum = 0
			for _, p in ipairs(e.pool) do
				sum += p.chance
			end
			if math.abs(sum - 100) > 1e-6 then
				error(string.format("Chancen von %s ergeben %.4f %%", e.id, sum))
			end
		end
	end)
	it("Event-Eier verweisen auf existierende Events", function()
		for _, e in ipairs(Eggs.List) do
			if e.currency == "tokens" then
				expect(Events.ById[e.event] ~= nil).toBeTruthy()
			end
		end
		for _, ev in ipairs(Events.List) do
			expect(Eggs.ById[ev.egg] ~= nil).toBeTruthy()
			if ev.cosmetic then
				expect(Cosmetics.ById[ev.cosmetic] ~= nil).toBeTruthy()
			end
		end
	end)
	it("Katapulte werden stärker und teurer", function()
		for i = 2, #Catapults.List do
			expect(Catapults.List[i].speed).toBeGreaterThan(Catapults.List[i - 1].speed)
			expect(Catapults.List[i].price).toBeGreaterThan(Catapults.List[i - 1].price)
		end
	end)
	it("Erweiterungen wachsen", function()
		for i = 2, #Buildings.Expansions do
			expect(Buildings.Expansions[i].cells).toBeGreaterThan(Buildings.Expansions[i - 1].cells)
			expect(Buildings.Expansions[i].maxStations).toBeGreaterThan(Buildings.Expansions[i - 1].maxStations)
		end
	end)
	it("Standardkosmetik existiert", function()
		for slot, id in pairs(Cosmetics.Defaults) do
			expect(Cosmetics.ById[id].slot).toBe(slot)
		end
	end)
	it("Tägliche Belohnungen decken 7 Tage ab", function()
		expect(#Progression.Daily).toBe(7)
	end)
	it("Monetarisierung hat Gamepässe und Produkte", function()
		expect(#Monetization.Gamepasses >= 5).toBeTruthy()
		expect(Monetization.PassByKey.vip ~= nil).toBeTruthy()
	end)
	it("alle Gamepässe und Produkte haben eingetragene, eindeutige IDs", function()
		local seen = {}
		for _, list in ipairs({ Monetization.Gamepasses, Monetization.Products }) do
			for _, item in ipairs(list) do
				expect(item.id > 0).toBeTruthy()
				expect(seen[item.id] == nil).toBeTruthy()
				seen[item.id] = true
			end
		end
		expect(Monetization.StudioGrantAllPasses).toBe(false)
	end)
	it("Wetter-Events sind gültig und passen in ihr Zeitfenster", function()
		local LiveEvents = require(Config.LiveEvents)
		local S = LiveEvents.Schedule
		local seen = {}
		for _, e in ipairs(LiveEvents.List) do
			expect(seen[e.id]).toBe(nil)
			seen[e.id] = true
			expect(#e.name > 0 and #e.effect > 0 and #e.description > 0).toBeTruthy()
			expect(e.duration > 0 and e.duration <= S.SlotLength - S.Gap).toBeTruthy()
			expect(e.weight >= 0).toBeTruthy()
			for _, k in ipairs({ "coins", "luck", "power" }) do
				local v = (e :: any)[k]
				expect(v == nil or v >= 1).toBeTruthy()
			end
			expect((e.coins or 1) * (e.luck or 1) * (e.power or 1) > 1).toBeTruthy()
			expect(string.match(e.color, "^#%x%x%x%x%x%x$") ~= nil).toBeTruthy()
		end
		expect(LiveEvents.ById.regen.coins).toBe(3)
		expect(LiveEvents.ById.galaxie.luck).toBe(100)
		expect(Rarities.ById[LiveEvents.QuietAnnounceRarity] ~= nil).toBeTruthy()
		expect(S.Chance > 0 and S.Chance <= 1).toBeTruthy()
	end)

	it("Codes: gültiges Format, eindeutig, mit Belohnung", function()
		local Codes = require(game:GetService("ServerScriptService").Server.Config.Codes)
		expect(#Codes.List > 0).toBeTruthy()
		for _, c in ipairs(Codes.List) do
			expect(string.match(c.code, "^[A-Z0-9]+$") ~= nil).toBeTruthy()
			expect(#c.code >= Codes.MinLength and #c.code <= Codes.MaxLength).toBeTruthy()
			expect(Codes.ByCode[c.code]).toBe(c)
			for id in pairs(c.rewards.boosts or {}) do
				expect(Progression.BoostById[id] ~= nil).toBeTruthy()
			end
		end
		-- Der Hinweis im Client verrät keine Codes
		local GameConfig = require(Config.GameConfig)
		for _, c in ipairs(Codes.List) do
			expect(string.find(string.upper(GameConfig.Codes.Hint), c.code, 1, true)).toBe(nil)
		end
	end)

	it("Abzeichen: eindeutig, gültige Bedingungen, Texte ohne Ziffern", function()
		local Badges = require(Config.Badges)
		expect(#Badges.List).toBe(6)
		-- das erste Abzeichen bekommt jeder sofort beim ersten Besuch
		expect(Badges.List[1].key).toBe("welcome")
		expect(Badges.List[1].rule.kind).toBe("joined")
		local ids = {}
		for _, b in ipairs(Badges.List) do
			expect(Badges.ByKey[b.key]).toBe(b)
			expect(string.match(b.key, "^%a+$") ~= nil).toBeTruthy()
			expect(string.match(b.color, "^#%x%x%x%x%x%x$") ~= nil).toBeTruthy()
			expect(b.rule.min > 0).toBeTruthy()
			local kinds =
				{ joined = true, throws = true, distance = true, rarity = true, species = true, rebirths = true }
			expect(kinds[b.rule.kind]).toBe(true)
			-- Roblox ersetzt Ziffern in Abzeichen-Texten gern durch "#"
			expect(string.find(b.name .. b.description, "%d")).toBe(nil)
			expect(#b.name <= 50 and #b.description <= 1000).toBeTruthy()
			-- auf Roblox angelegt (tools/roblox/badges.py): echte Abzeichen- und Bild-ID
			expect(b.id > 0 and b.image > 0).toBeTruthy()
			expect(b.id ~= b.image).toBeTruthy()
			expect(ids[b.id]).toBe(nil)
			ids[b.id] = true
		end
		-- "Legendärer Fund" heißt wirklich ab Legendär, "Tier-Sammler" ist erreichbar
		expect(Badges.ByKey.legendary.rule.min).toBe(Rarities.ById.legendary.order)
		expect(Badges.ByKey.collector.rule.min <= #Animals.List).toBeTruthy()
	end)
end)
