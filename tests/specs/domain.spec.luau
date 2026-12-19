local Shared = game:GetService("ReplicatedStorage").Shared
local Domain = game:GetService("ServerScriptService").Server.Domain
local DataSchema = require(Shared.Logic.DataSchema)
local RNG = require(Shared.Logic.RNG)
local Stats = require(Shared.Logic.Stats)
local Formulas = require(Shared.Logic.Formulas)
local GameConfig = require(Shared.Config.GameConfig)
local Eggs = require(Shared.Config.Eggs)
local Animals = require(Shared.Config.Animals)
local PetActions = require(Domain.PetActions)
local EggActions = require(Domain.EggActions)
local ThrowActions = require(Domain.ThrowActions)
local IslandActions = require(Domain.IslandActions)
local EconomyActions = require(Domain.EconomyActions)
local TradeLogic = require(Domain.TradeLogic)
local Collection = require(Shared.Logic.Collection)

local function makeCtx(opts)
	opts = opts or {}
	local dirty = {}
	return {
		now = opts.now or 1800000000,
		passes = opts.passes or {},
		eventBonus = opts.eventBonus or 0,
		activeEvent = opts.activeEvent,
		rng = RNG.new(opts.seed or 1),
		dirty = function(k)
			dirty[k] = true
		end,
		dirtyKeys = dirty,
		userId = opts.userId or 1,
	}
end

local function throwInput(egg)
	return { angle = 40, power = 1, eggId = egg or "egg_strand", wind = 0, worldId = "tropical" }
end

describe("Wurf", function()
	it("vergibt Münzen, XP, ein Tier und Statistik", function()
		local p, ctx = DataSchema.default(), makeCtx()
		local ok, err, r = ThrowActions.perform(p, ctx, throwInput())
		expect(ok).toBe(true)
		expect(r.distance).toBeGreaterThan(10)
		expect(p.coins).toBe(r.coins)
		expect(r.coins).toBe(math.floor(r.distance * 1 * 1))
		expect(p.stats.throws).toBe(1)
		expect(p.stats.bestDistance).toBe(r.distance)
		expect(p.stats.bestByWorld.tropical).toBe(r.distance)
		expect(Stats.petCount(p)).toBe(1)
		expect(r.hatch.uid ~= nil).toBeTruthy()
		expect(ctx.dirtyKeys.coins and ctx.dirtyKeys.pets and ctx.dirtyKeys.stats).toBeTruthy()
	end)
	it("Weite hängt von Kraft und Winkel ab", function()
		local p1, p2 = DataSchema.default(), DataSchema.default()
		local _, _, weak = ThrowActions.perform(
			p1,
			makeCtx({ seed = 5 }),
			{ angle = 40, power = 0.4, eggId = "egg_strand", wind = 0, worldId = "tropical" }
		)
		local _, _, strong = ThrowActions.perform(
			p2,
			makeCtx({ seed = 5 }),
			{ angle = 40, power = 1, eggId = "egg_strand", wind = 0, worldId = "tropical" }
		)
		expect(strong.distance).toBeGreaterThan(weak.distance * 2)
	end)
	it("Client kann Kraft und Winkel nicht überschreiten", function()
		local p = DataSchema.default()
		local _, _, r = ThrowActions.perform(
			p,
			makeCtx(),
			{ angle = 9999, power = 50, eggId = "egg_strand", wind = 99, worldId = "tropical" }
		)
		expect(r.params.angle).toBe(GameConfig.Throw.MaxAngle)
		expect(r.params.wind).toBe(GameConfig.Throw.MaxWind)
		expect(r.params.speed).toBeAtMost(24 * 1.031)
	end)
	it("lehnt ungültige Eingaben ab", function()
		local p = DataSchema.default()
		expect(
			(
				ThrowActions.perform(
					p,
					makeCtx(),
					{ angle = 0 / 0, power = 1, eggId = "egg_strand", wind = 0, worldId = "tropical" }
				)
			)
		).toBe(false)
		expect((ThrowActions.perform(p, makeCtx(), throwInput("egg_kokos")))).toBe(false) -- keine Kokos-Eier
		expect(
			(
				ThrowActions.perform(
					p,
					makeCtx(),
					{ angle = 40, power = 1, eggId = "egg_strand", wind = 0, worldId = "galaxy" }
				)
			)
		).toBe(false)
		expect(p.stats.throws).toBe(0)
	end)
	it("verbraucht gekaufte Eier und fällt auf das Gratis-Ei zurück", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 10000
		expect((EggActions.buy(p, ctx, "egg_kokos", 2))).toBe(true)
		expect(p.eggs.egg_kokos).toBe(2)
		expect(p.selectedEgg).toBe("egg_kokos")
		ThrowActions.perform(p, ctx, throwInput("egg_kokos"))
		expect(p.eggs.egg_kokos).toBe(1)
		ThrowActions.perform(p, ctx, throwInput("egg_kokos"))
		expect(p.eggs.egg_kokos).toBe(nil)
		expect(p.selectedEgg).toBe("egg_strand")
	end)
	it("Rekorde geben Gems", function()
		local p, ctx = DataSchema.default(), makeCtx({ seed = 3 })
		local _, _, r = ThrowActions.perform(p, ctx, throwInput())
		expect(r.record).toBe(true)
		expect(p.gems).toBeAtLeast(25 + Formulas.recordGems(r.distance))
	end)
	it("markiert die erste Begegnung mit einer Tierart als neu", function()
		local p, ctx = DataSchema.default(), makeCtx()
		local seen = {}
		local news = 0
		for _ = 1, 40 do
			local _, _, r = ThrowActions.perform(p, ctx, throwInput())
			-- "neu" genau dann, wenn die Art vorher noch nie geschlüpft ist
			expect(r.hatch.new).toBe(not seen[r.hatch.animal])
			if r.hatch.new then
				news += 1
			end
			seen[r.hatch.animal] = true
			expect(p.discovered[r.hatch.animal]).toBe(true)
		end
		expect(news).toBeGreaterThan(1)
		expect(ctx.dirtyKeys.discovered).toBe(true)
		-- auch automatisch gelöschte Tiere gelten als entdeckt
		local q = DataSchema.default()
		for _, rar in ipairs({ "common", "uncommon", "rare" }) do
			PetActions.setAutoDelete(q, ctx, rar, true)
		end
		local _, _, r2 = ThrowActions.perform(q, ctx, throwInput())
		expect(r2.hatch.new).toBe(true)
		expect(q.discovered[r2.hatch.animal]).toBe(true)
		-- alte Spielstände: vorhandene Tiere zählen beim Laden als entdeckt
		local old = DataSchema.default()
		old.discovered = nil
		old.pets.p1 = { id = "trop_phoenix", evo = 0, locked = false, equipped = false, t = 0 }
		local loaded = DataSchema.prepare(old)
		expect(loaded.discovered.trop_phoenix).toBe(true)
		-- Tiere aus Tausch & Co. werden ebenfalls entdeckt
		local t = DataSchema.default()
		PetActions.give(t, ctx, "trop_phoenix", 0)
		expect(t.discovered.trop_phoenix).toBe(true)
	end)
	it("Auto-Löschen wandelt Tiere in Münzen um", function()
		local p, ctx = DataSchema.default(), makeCtx()
		for _, r in ipairs({ "common", "uncommon", "rare" }) do
			PetActions.setAutoDelete(p, ctx, r, true)
		end
		for _ = 1, 20 do
			ThrowActions.perform(p, ctx, throwInput())
		end
		expect(Stats.petCount(p)).toBe(0)
		expect((PetActions.setAutoDelete(p, ctx, "legendary", true))).toBe(false)
	end)
	it("volles Inventar verhindert neue Tiere, Münzen gibt es trotzdem", function()
		local p, ctx = DataSchema.default(), makeCtx()
		for i = 1, GameConfig.Pets.BaseSlots do
			PetActions.give(p, ctx, "trop_krabbe")
		end
		local _, _, r = ThrowActions.perform(p, ctx, throwInput())
		expect(r.hatch.full).toBe(true)
		expect(Stats.petCount(p)).toBe(GameConfig.Pets.BaseSlots)
		expect(r.coins).toBeGreaterThan(0)
	end)
	it("Event-Tokens nur während eines Events", function()
		local p = DataSchema.default()
		ThrowActions.perform(p, makeCtx(), throwInput())
		expect(next(p.events)).toBe(nil)
		local _, _, r = ThrowActions.perform(p, makeCtx({ activeEvent = "ozeanfest" }), throwInput())
		expect(p.events.ozeanfest.tokens).toBe(r.tokens)
	end)
	it("Level steigt mit XP", function()
		local p, ctx = DataSchema.default(), makeCtx()
		for _ = 1, 40 do
			ThrowActions.perform(p, ctx, throwInput())
		end
		expect(p.level).toBeGreaterThan(1)
	end)
end)

describe("Schlüpfen", function()
	it("Chancen ergeben 100 % und Glück erhöht seltene Tiere", function()
		local egg = Eggs.ById.egg_muschel
		local base = EggActions.chances(egg, 1)
		local lucky = EggActions.chances(egg, 3)
		local sum = 0
		for _, v in pairs(lucky) do
			sum += v
		end
		expect(sum).toBeNear(100, 1e-6)
		expect(lucky.trop_goldwal).toBeGreaterThan(base.trop_goldwal * 5)
		expect(lucky.trop_manta).toBeGreaterThan(base.trop_manta)
		expect(lucky.trop_flamingo).toBeLessThan(base.trop_flamingo)
	end)
	it("Verteilung entspricht den Chancen", function()
		local egg = Eggs.ById.egg_strand
		local rng = RNG.new(99)
		local counts = {}
		for _ = 1, 20000 do
			local a = EggActions.roll(egg, 1, rng)
			counts[a] = (counts[a] or 0) + 1
		end
		expect(math.abs(counts.trop_krabbe / 20000 - 0.40)).toBeLessThan(0.02)
	end)
	it("Event-Eier nur während des Events kaufbar", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.events.ozeanfest = { tokens = 500 }
		expect((EggActions.buy(p, ctx, "egg_evt_ozeanfest", 1))).toBe(false)
		local ctx2 = makeCtx({ activeEvent = "ozeanfest" })
		expect((EggActions.buy(p, ctx2, "egg_evt_ozeanfest", 2))).toBe(true)
		expect(p.events.ozeanfest.tokens).toBe(500 - 120)
	end)
	it("Eier anderer Welten erst nach Freischaltung", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e12
		expect((EggActions.buy(p, ctx, "egg_schnee", 1))).toBe(false)
		p.worlds.unlocked.frozen = true
		expect((EggActions.buy(p, ctx, "egg_schnee", 1))).toBe(true)
	end)
	it("ungültige Kaufmengen werden abgelehnt", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e9
		expect((EggActions.buy(p, ctx, "egg_kokos", 0))).toBe(false)
		expect((EggActions.buy(p, ctx, "egg_kokos", -5))).toBe(false)
		expect((EggActions.buy(p, ctx, "egg_kokos", 1000))).toBe(false)
		expect((EggActions.buy(p, ctx, "egg_strand", 1))).toBe(false)
		expect(p.coins).toBe(1e9)
	end)
end)

describe("Tiere", function()
	it("Ausrüsten respektiert das Limit", function()
		local p, ctx = DataSchema.default(), makeCtx()
		local uids = {}
		for i = 1, 5 do
			uids[i] = PetActions.give(p, ctx, "trop_krabbe")
		end
		for i = 1, 3 do
			expect((PetActions.equip(p, ctx, uids[i]))).toBe(true)
		end
		expect((PetActions.equip(p, ctx, uids[4]))).toBe(false)
		local ctxPass = makeCtx({ passes = { extraEquip = true } })
		expect((PetActions.equip(p, ctxPass, uids[4]))).toBe(true)
	end)
	it("Bestes ausrüsten wählt die stärksten Tiere", function()
		local p, ctx = DataSchema.default(), makeCtx()
		local weak = PetActions.give(p, ctx, "trop_krabbe")
		local strong = PetActions.give(p, ctx, "trop_kraken")
		PetActions.give(p, ctx, "trop_papagei")
		PetActions.give(p, ctx, "trop_delfin")
		PetActions.equipBest(p, ctx)
		expect(p.pets[strong].equipped).toBe(true)
		expect(p.pets[weak].equipped).toBe(false)
	end)
	it("Evolution braucht 5 gleiche Tiere und verbraucht 4", function()
		local p, ctx = DataSchema.default(), makeCtx()
		local first = PetActions.give(p, ctx, "trop_krabbe")
		for _ = 1, 3 do
			PetActions.give(p, ctx, "trop_krabbe")
		end
		expect((PetActions.evolve(p, ctx, first))).toBe(false)
		PetActions.give(p, ctx, "trop_krabbe")
		local ok, _, r = PetActions.evolve(p, ctx, first)
		expect(ok).toBe(true)
		expect(p.pets[first].evo).toBe(1)
		expect(Stats.petCount(p)).toBe(1)
		expect(p.stats.evolutions).toBe(1)
	end)
	it("gesperrte Tiere werden nicht verbraucht oder gelöscht", function()
		local p, ctx = DataSchema.default(), makeCtx()
		local first = PetActions.give(p, ctx, "trop_krabbe")
		local others = {}
		for i = 1, 4 do
			others[i] = PetActions.give(p, ctx, "trop_krabbe")
		end
		PetActions.setLocked(p, ctx, others[1], true)
		expect((PetActions.evolve(p, ctx, first))).toBe(false)
		expect((PetActions.delete(p, ctx, { others[1] }))).toBe(false)
		expect(p.pets[others[1]] ~= nil).toBeTruthy()
		local ok, _, r = PetActions.delete(p, ctx, { others[2], others[2], others[3] })
		expect(ok).toBe(true)
		expect(r.removed).toBe(2)
	end)
	it("Platzieren auf Stationen und Austausch", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e6
		local _, _, b = IslandActions.buyBuilding(p, ctx, "station")
		local a = PetActions.give(p, ctx, "trop_krabbe")
		local c = PetActions.give(p, ctx, "trop_delfin")
		PetActions.equip(p, ctx, a)
		expect((PetActions.place(p, ctx, a, b.itemId))).toBe(true)
		expect(p.pets[a].equipped).toBe(false)
		expect((PetActions.place(p, ctx, c, b.itemId))).toBe(true)
		expect(p.pets[a].station).toBe(nil)
		expect(p.pets[c].station).toBe(b.itemId)
		expect((PetActions.place(p, ctx, a, "gibtsnicht"))).toBe(false)
	end)
	it("Stationen automatisch füllen", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e6
		IslandActions.buyBuilding(p, ctx, "station")
		IslandActions.buyBuilding(p, ctx, "station")
		PetActions.give(p, ctx, "trop_krabbe")
		local best = PetActions.give(p, ctx, "trop_kraken")
		local _, _, r = PetActions.fillStations(p, ctx)
		expect(r.placed).toBe(2)
		expect(p.pets[best].station ~= nil).toBeTruthy()
		expect(Stats.incomePerSecond(p, Stats.context({}, 0, 0))).toBeGreaterThan(Animals.ById.trop_kraken.income)
	end)
end)

describe("Tierlexikon", function()
	it("Stufen werden nach gefundenen Arten freigeschaltet und genau einmal abgeholt", function()
		local p, ctx = DataSchema.default(), makeCtx()
		local list = Collection.animalsOf("tropical")
		expect(#list).toBe(11)
		-- von häufig nach selten sortiert
		expect(list[1].rarity).toBe("common")
		expect(list[#list].rarity).toBe("secret")
		local st = Collection.status(p, "tropical")
		expect(st.found).toBe(0)
		expect(st.claimable).toBe(false)
		expect(st.nextNeed).toBe(3)
		expect((PetActions.claimCollection(p, ctx, "tropical"))).toBe(false)
		for i = 1, 3 do
			PetActions.give(p, ctx, list[i].id)
		end
		-- doppelte Art zählt nicht doppelt
		PetActions.give(p, ctx, list[1].id)
		expect((Collection.found(p, "tropical"))).toBe(3)
		local gems = p.gems
		local ok, err, r = PetActions.claimCollection(p, ctx, "tropical")
		expect(ok).toBe(true)
		expect(err).toBe(nil)
		expect(r.tier).toBe(1)
		expect(p.gems).toBe(gems + r.gems)
		expect(p.collection.tropical).toBe(1)
		expect(ctx.dirtyKeys.collection and ctx.dirtyKeys.gems).toBeTruthy()
		-- zweimal abholen geht nicht
		expect((PetActions.claimCollection(p, ctx, "tropical"))).toBe(false)
		expect(p.gems).toBe(gems + r.gems)
		expect((PetActions.claimCollection(p, ctx, "gibtsnicht"))).toBe(false)
		expect((PetActions.claimCollection(p, ctx, "event"))).toBe(false)
	end)
	it("spätere Welten geben mehr Gems, komplette Welten dauerhaft mehr Münzen", function()
		local g1 = Collection.reward("tropical", 1)
		local g6 = Collection.reward("galaxy", 1)
		expect(g6).toBeGreaterThan(g1)
		local p, ctx = DataSchema.default(), makeCtx()
		local sctx = Stats.context({}, 0, 0)
		local before = Stats.incomeMultiplier(p, sctx)
		for _, a in ipairs(Collection.animalsOf("frozen")) do
			p.discovered[a.id] = true
		end
		for tier = 1, #Collection.Tiers do
			local ok, _, r = PetActions.claimCollection(p, ctx, "frozen")
			expect(ok).toBe(true)
			expect(r.tier).toBe(tier)
		end
		expect((PetActions.claimCollection(p, ctx, "frozen"))).toBe(false)
		expect(Collection.status(p, "frozen").nextTier).toBe(nil)
		expect(Collection.bonus(p)).toBeNear(0.05, 1e-9)
		expect(Stats.incomeMultiplier(p, sctx)).toBeNear(before * 1.05, 1e-9)
		-- Lexikon und Bonus bleiben nach einem Rebirth erhalten
		p.coins = Formulas.rebirthCost(0)
		expect((EconomyActions.rebirth(p, ctx))).toBe(true)
		expect(Collection.bonus(p)).toBeNear(0.05, 1e-9)
		expect((Collection.found(p, "frozen"))).toBe(11)
	end)
	it("übersteht kaputte Speicherdaten", function()
		local p = DataSchema.prepare({ version = 3, collection = { tropical = 99, frozen = "x" } })
		expect(Collection.claimed(p, "tropical")).toBe(#Collection.Tiers)
		expect(Collection.claimed(p, "frozen")).toBe(0)
		local q = DataSchema.prepare({ version = 3, collection = "kaputt" })
		expect(type(q.collection)).toBe("table")
		expect(Collection.bonus(q)).toBe(0)
	end)
end)

describe("Insel", function()
	it("Stationen kaufen bis zum Limit der Erweiterung", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e9
		for _ = 1, 3 do
			expect((IslandActions.buyBuilding(p, ctx, "station"))).toBe(true)
		end
		expect((IslandActions.buyBuilding(p, ctx, "station"))).toBe(false)
		expect((IslandActions.expand(p, ctx))).toBe(true)
		expect((IslandActions.buyBuilding(p, ctx, "station"))).toBe(true)
	end)
	it("Erweiterung verschiebt Objekte an dieselbe Weltposition", function()
		local Grid = require(Shared.Logic.Grid)
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e9
		local _, _, r = IslandActions.buyBuilding(p, ctx, "station", 4, 4)
		local item = p.island.items[r.itemId]
		local bx, bz = Grid.toLocal(item.x, item.z, 2, 1)
		IslandActions.expand(p, ctx)
		local ax, az = Grid.toLocal(item.x, item.z, 2, 2)
		expect(ax).toBeNear(bx, 1e-9)
		expect(az).toBeNear(bz, 1e-9)
	end)
	it("einzigartige Gebäude nur einmal", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e9
		expect((IslandActions.buyBuilding(p, ctx, "lab"))).toBe(true)
		expect((IslandActions.buyBuilding(p, ctx, "lab"))).toBe(false)
		expect(Stats.buildingLevel(p, "lab")).toBe(1)
	end)
	it("nicht genug Münzen ändert nichts", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 10
		expect((IslandActions.buyBuilding(p, ctx, "station"))).toBe(false)
		expect(p.coins).toBe(10)
		expect(next(p.island.items)).toBe(nil)
	end)
	it("Upgrades erhöhen Stufe und Kosten", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e12
		local _, _, r = IslandActions.buyBuilding(p, ctx, "feed")
		local item = p.island.items[r.itemId]
		local c1 = IslandActions.upgradeCost(p, item)
		IslandActions.upgrade(p, ctx, r.itemId)
		expect(item.level).toBe(2)
		expect(IslandActions.upgradeCost(p, item)).toBeGreaterThan(c1)
		for _ = 1, 20 do
			IslandActions.upgrade(p, ctx, r.itemId)
		end
		expect(item.level).toBe(15)
	end)
	it("Dekorationen kaufen, platzieren, verschieben, entfernen", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e6
		expect((IslandActions.buyDecoration(p, ctx, "deco_palme", 2))).toBe(true)
		expect((IslandActions.buyDecoration(p, ctx, "deco_schneemann", 1))).toBe(false)
		local ok, _, r = IslandActions.placeDecoration(p, ctx, "deco_palme", 0, 0)
		expect(ok).toBe(true)
		expect(p.decorations.deco_palme).toBe(1)
		expect((IslandActions.placeDecoration(p, ctx, "deco_palme", 0, 0))).toBe(false)
		expect((IslandActions.move(p, ctx, r.itemId, 5, 5, 1))).toBe(true)
		expect((IslandActions.remove(p, ctx, r.itemId))).toBe(true)
		expect(p.decorations.deco_palme).toBe(2)
		expect(Stats.charm(p)).toBe(0)
	end)
	it("Einkommen sammelt sich und kann eingesammelt werden", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e6
		local _, _, s = IslandActions.buyBuilding(p, ctx, "station")
		local uid = PetActions.give(p, ctx, "trop_krabbe")
		PetActions.place(p, ctx, uid, s.itemId)
		local coinsBefore = p.coins
		local inc = Animals.ById.trop_krabbe.income
		IslandActions.accrue(p, ctx, 10, false)
		expect(p.island.pending).toBeNear(10 * inc, 1e-9)
		local ok, _, r = IslandActions.collect(p, ctx)
		expect(ok).toBe(true)
		expect(p.coins).toBe(coinsBefore + 10 * inc)
		IslandActions.accrue(p, ctx, 5, true)
		expect(p.coins).toBe(coinsBefore + 15 * inc)
	end)
	it("Eier-Labor brütet zeitbasiert Eier aus", function()
		local p, ctx = DataSchema.default(), makeCtx({ now = 1000 })
		p.coins = 1e9
		IslandActions.buyBuilding(p, ctx, "lab")
		IslandActions.labTick(p, ctx)
		local later = makeCtx({ now = 1000 + Formulas.labInterval(1) * 5 })
		IslandActions.labTick(p, later)
		expect(p.island.lab.stored).toBe(Formulas.labCapacity(1))
		local ok, _, r = IslandActions.labCollect(p, later)
		expect(ok).toBe(true)
		expect(p.eggs[r.egg]).toBe(Formulas.labCapacity(1))
	end)
	it("Zugriffsrechte für Besucher", function()
		local p, ctx = DataSchema.default(), makeCtx()
		expect(IslandActions.canVisit(p, 5, false)).toBe(true)
		IslandActions.setAccess(p, ctx, "friends", true)
		expect(IslandActions.canVisit(p, 5, false)).toBe(false)
		expect(IslandActions.canVisit(p, 5, true)).toBe(true)
		expect(IslandActions.canBuild(p, true)).toBe(true)
		IslandActions.setBanned(p, ctx, 5, true)
		expect(IslandActions.canVisit(p, 5, true)).toBe(false)
		IslandActions.setAccess(p, ctx, "none", false)
		expect(IslandActions.canVisit(p, 6, true)).toBe(false)
		expect((IslandActions.setAccess(p, ctx, "hacker", false))).toBe(false)
	end)
end)

describe("Wirtschaft", function()
	it("Katapult-Upgrades kosten Münzen und haben ein Maximum", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e15
		local speed0 = Stats.launchSpeed(p, Stats.context({}, 0, 0))
		for _ = 1, 30 do
			EconomyActions.buyUpgrade(p, ctx, "power")
		end
		expect(p.catapults.levels.cat_holz.power).toBe(25)
		expect(Stats.launchSpeed(p, Stats.context({}, 0, 0))).toBeNear(speed0 * 2.5, 1e-9)
	end)
	it("Welten benötigen alle Bedingungen", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e6
		expect((EconomyActions.unlockWorld(p, ctx, "frozen"))).toBe(false)
		p.stats.bestByWorld.tropical = 400
		p.level = 10
		expect((EconomyActions.unlockWorld(p, ctx, "jungle"))).toBe(false)
		expect((EconomyActions.unlockWorld(p, ctx, "frozen"))).toBe(true)
		expect(p.worlds.current).toBe("frozen")
		expect(p.catapults.owned.cat_eis).toBe(true)
		expect(p.eggs.egg_schnee).toBe(3)
		expect((EconomyActions.travel(p, ctx, "tropical"))).toBe(true)
		expect((EconomyActions.travel(p, ctx, "galaxy"))).toBe(false)
	end)
	it("Katapulte in Reihenfolge kaufen", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = 1e9
		p.worlds.unlocked.frozen = true
		expect((EconomyActions.buyCatapult(p, ctx, "cat_frost"))).toBe(false)
		expect((EconomyActions.buyCatapult(p, ctx, "cat_kokos"))).toBe(true)
		expect((EconomyActions.buyCatapult(p, ctx, "cat_eis"))).toBe(true)
		expect(p.catapults.equipped).toBe("cat_eis")
		expect((EconomyActions.equipCatapult(p, ctx, "cat_holz"))).toBe(true)
		expect((EconomyActions.equipCatapult(p, ctx, "cat_quasar"))).toBe(false)
	end)
	it("Rebirth setzt zurück und gibt Punkte", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.coins = Formulas.rebirthCost(0)
		p.catapults.levels.cat_holz = { power = 5 }
		p.eggs.egg_kokos = 4
		p.eggs.egg_evt_winter = 2
		PetActions.give(p, ctx, "trop_kraken")
		local ok, _, r = EconomyActions.rebirth(p, ctx)
		expect(ok).toBe(true)
		expect(p.coins).toBe(0)
		expect(p.rebirths).toBe(1)
		expect(p.rebirthPoints).toBe(r.points)
		expect(p.catapults.levels.cat_holz).toBe(nil)
		expect(p.eggs.egg_kokos).toBe(nil)
		expect(p.eggs.egg_evt_winter).toBe(2)
		expect(Stats.petCount(p)).toBe(1)
		expect((EconomyActions.rebirth(p, ctx))).toBe(false)
		expect(Stats.throwCoinMultiplier(p, Stats.context({}, 0, 0))).toBeGreaterThan(1)
	end)
	it("Rebirth-Shop", function()
		local p, ctx = DataSchema.default(), makeCtx()
		p.rebirthPoints = 3
		expect((EconomyActions.buyPerk(p, ctx, "luck"))).toBe(true)
		expect((EconomyActions.buyPerk(p, ctx, "luck"))).toBe(true)
		expect(p.rebirthPoints).toBe(0)
		expect((EconomyActions.buyPerk(p, ctx, "luck"))).toBe(false)
		expect(Stats.luck(p, Stats.context({}, 0, 0))).toBeNear(1.2, 1e-9)
	end)
	it("Tränke kaufen, benutzen und stapeln", function()
		local p, ctx = DataSchema.default(), makeCtx({ now = 1000 })
		p.gems = 200
		expect((EconomyActions.buyBoost(p, ctx, "coins"))).toBe(true)
		expect((EconomyActions.buyBoost(p, ctx, "coins"))).toBe(true)
		EconomyActions.useBoost(p, ctx, "coins")
		EconomyActions.useBoost(p, ctx, "coins")
		expect(p.boosts.active.coins).toBe(1000 + 1800)
		expect((EconomyActions.useBoost(p, ctx, "coins"))).toBe(false)
		EconomyActions.cleanupBoosts(p, makeCtx({ now = 5000 }))
		expect(p.boosts.active.coins).toBe(nil)
	end)
	it("tägliche Belohnungen mit Serie und Abklingzeit", function()
		local p = DataSchema.default()
		local t = 1800000000
		local ok, _, r = EconomyActions.claimDaily(p, makeCtx({ now = t }))
		expect(ok).toBe(true)
		expect(r.day).toBe(1)
		expect((EconomyActions.claimDaily(p, makeCtx({ now = t + 3600 })))).toBe(false)
		local _, _, r2 = EconomyActions.claimDaily(p, makeCtx({ now = t + 21 * 3600 }))
		expect(r2.day).toBe(2)
		expect(p.gems).toBe(25 + 10)
		-- Serie reißt nach 48 Stunden
		local _, _, r3 = EconomyActions.claimDaily(p, makeCtx({ now = t + 21 * 3600 + 49 * 3600 }))
		expect(r3.day).toBe(1)
	end)
	it("VIP verdoppelt tägliche Gems", function()
		local p = DataSchema.default()
		p.daily.streak = 1
		p.daily.last = 1
		local _, _, r = EconomyActions.claimDaily(p, makeCtx({ now = 1 + 21 * 3600, passes = { vip = true } }))
		expect(r.amount).toBe(20)
	end)
	it("Offline-Einnahmen sind begrenzt und können verdoppelt werden", function()
		local p, ctx = DataSchema.default(), makeCtx({ now = 100000 })
		p.coins = 1e6
		local _, _, s = IslandActions.buyBuilding(p, ctx, "station")
		local uid = PetActions.give(p, ctx, "trop_krabbe")
		PetActions.place(p, ctx, uid, s.itemId)
		p.lastSeen = 100000 - 10 * 3600
		local amount, secs = EconomyActions.computeOffline(p, ctx)
		expect(secs).toBe(GameConfig.Offline.BaseHours * 3600)
		expect(amount).toBe(math.floor(Animals.ById.trop_krabbe.income * secs * GameConfig.Offline.BaseRate))
		p.gems = 100
		local coins = p.coins
		local ok, _, r = EconomyActions.claimOffline(p, ctx, true)
		expect(ok).toBe(true)
		expect(p.coins).toBe(coins + amount * 2)
		expect(p.gems).toBe(100 - GameConfig.Offline.DoubleGemCost)
		expect((EconomyActions.claimOffline(p, ctx, false))).toBe(false)
	end)
	it("Kosmetik: Freischaltung, Kauf und Ausrüsten", function()
		local p, ctx = DataSchema.default(), makeCtx()
		expect((EconomyActions.equipCosmetic(p, ctx, "title_weitwurf"))).toBe(false)
		p.stats.bestDistance = 1500
		expect((EconomyActions.equipCosmetic(p, ctx, "title_weitwurf"))).toBe(true)
		expect((EconomyActions.equipCosmetic(p, ctx, "title_vip"))).toBe(false)
		expect((EconomyActions.equipCosmetic(p, makeCtx({ passes = { vip = true } }), "title_vip"))).toBe(true)
		p.gems = 500
		expect((EconomyActions.buyCosmetic(p, ctx, "trail_feuer"))).toBe(true)
		expect(p.gems).toBe(350)
		expect((EconomyActions.buyCosmetic(p, ctx, "trail_feuer"))).toBe(false)
		expect((EconomyActions.buyCosmetic(p, ctx, "title_winter"))).toBe(false)
	end)
	it("Einstellungen werden typgeprüft", function()
		local p, ctx = DataSchema.default(), makeCtx()
		expect((EconomyActions.setSetting(p, ctx, "music", false))).toBe(true)
		expect((EconomyActions.setSetting(p, ctx, "music", "nein"))).toBe(false)
		expect((EconomyActions.setSetting(p, ctx, "coins", 5))).toBe(false)
		expect((EconomyActions.setSetting(p, ctx, "musicVolume", 7))).toBe(true)
		expect(p.settings.musicVolume).toBe(1)
		expect((EconomyActions.setSetting(p, ctx, "autoThrow", true))).toBe(false)
	end)
end)

describe("Handel", function()
	local function setup()
		local a, b = DataSchema.default(), DataSchema.default()
		local ca, cb = makeCtx({ userId = 1 }), makeCtx({ userId = 2 })
		local pa = PetActions.give(a, ca, "trop_kraken")
		local pb = PetActions.give(b, cb, "trop_krabbe")
		return a, b, ca, cb, pa, pb
	end
	it("tauscht Tiere und Gems atomar", function()
		local a, b, ca, cb, pa, pb = setup()
		a.gems, b.gems = 100, 50
		local ok, err, r = TradeLogic.execute(a, ca, { pets = { pa }, gems = 30 }, b, cb, { pets = { pb }, gems = 0 })
		expect(ok).toBe(true)
		expect(a.pets[pa]).toBe(nil)
		expect(b.pets[r.receivedB[1]].id).toBe("trop_kraken")
		expect(a.pets[r.receivedA[1]].id).toBe("trop_krabbe")
		expect(a.gems).toBe(70)
		expect(b.gems).toBe(80)
		expect(a.stats.trades).toBe(1)
		expect(#a.tradeLog).toBe(1)
	end)
	it("kein Duplizieren: zweite Ausführung desselben Angebots scheitert", function()
		local a, b, ca, cb, pa, pb = setup()
		local offerA, offerB = { pets = { pa }, gems = 0 }, { pets = { pb }, gems = 0 }
		expect((TradeLogic.execute(a, ca, offerA, b, cb, offerB))).toBe(true)
		expect((TradeLogic.execute(a, ca, offerA, b, cb, offerB))).toBe(false)
		expect(Stats.petCount(a) + Stats.petCount(b)).toBe(2)
	end)
	it("lehnt gesperrte, doppelte oder fremde Tiere ab", function()
		local a, b, ca, cb, pa, pb = setup()
		PetActions.setLocked(a, ca, pa, true)
		expect((TradeLogic.execute(a, ca, { pets = { pa }, gems = 0 }, b, cb, TradeLogic.emptyOffer()))).toBe(false)
		PetActions.setLocked(a, ca, pa, false)
		expect((TradeLogic.execute(a, ca, { pets = { pa, pa }, gems = 0 }, b, cb, TradeLogic.emptyOffer()))).toBe(false)
		expect((TradeLogic.execute(a, ca, { pets = { "p999" }, gems = 0 }, b, cb, TradeLogic.emptyOffer()))).toBe(false)
		expect(a.pets[pa] ~= nil and b.pets[pb] ~= nil).toBeTruthy()
	end)
	it("lehnt ungültige Gem-Beträge ab", function()
		local a, b, ca, cb = setup()
		a.gems = 10
		for _, g in ipairs({ 11, -1, 0.5, 0 / 0, math.huge }) do
			expect((TradeLogic.execute(a, ca, { pets = {}, gems = g }, b, cb, TradeLogic.emptyOffer()))).toBe(false)
		end
		expect(a.gems).toBe(10)
	end)
	it("prüft Inventarplätze", function()
		local a, b, ca, cb, pa = setup()
		for _ = 1, GameConfig.Pets.BaseSlots - 1 do
			PetActions.give(b, cb, "trop_krabbe")
		end
		expect((TradeLogic.execute(a, ca, { pets = { pa }, gems = 0 }, b, cb, TradeLogic.emptyOffer()))).toBe(false)
		expect(a.pets[pa] ~= nil).toBeTruthy()
	end)
	it("leere Angebote sind kein Handel", function()
		local a, b, ca, cb = setup()
		expect((TradeLogic.execute(a, ca, TradeLogic.emptyOffer(), b, cb, TradeLogic.emptyOffer()))).toBe(false)
		expect((TradeLogic.execute(a, ca, TradeLogic.emptyOffer(), a, ca, TradeLogic.emptyOffer()))).toBe(false)
	end)
	it("übertragene Tiere verlieren Ausrüstung, Station und Sperre", function()
		local a, b, ca, cb, pa = setup()
		PetActions.equip(a, ca, pa)
		local _, _, r = TradeLogic.execute(a, ca, { pets = { pa }, gems = 0 }, b, cb, TradeLogic.emptyOffer())
		local got = b.pets[r.receivedB[1]]
		expect(got.equipped).toBe(false)
		expect(got.station).toBe(nil)
	end)
end)

describe("Codes", function()
	local CodeActions = require(Domain.CodeActions)
	local Format = require(Shared.Logic.Format)
	local Codes = {
		MinLength = 3,
		MaxLength = 24,
		ByCode = {
			WILLKOMMEN = { code = "WILLKOMMEN", rewards = { gems = 100, boosts = { luck = 1 } } },
			MUENZEN = { code = "MUENZEN", rewards = { coinSeconds = 600, minCoins = 1000 } },
			ALT = { code = "ALT", rewards = { gems = 5 }, expires = 1800000000 },
			STAR = { code = "STAR", rewards = { gems = 10 }, creator = "Sternchen" },
		},
	}

	it("vereinheitlicht die Eingabe", function()
		expect(CodeActions.normalize(" will-kommen ", 3, 24)).toBe("WILLKOMMEN")
		expect(CodeActions.normalize("Will_Kommen", 3, 24)).toBe("WILLKOMMEN")
		expect(CodeActions.normalize("ab", 3, 24)).toBe(nil)
		expect(CodeActions.normalize("<script>", 3, 24)).toBe(nil)
		expect(CodeActions.normalize("ÄÖÜ123", 3, 24)).toBe(nil)
		expect(CodeActions.normalize(string.rep("A", 25), 3, 24)).toBe(nil)
		expect(CodeActions.normalize(123, 3, 24)).toBe(nil)
		expect(CodeActions.normalize(nil, 3, 24)).toBe(nil)
	end)

	it("löst einen Code genau einmal ein", function()
		local p, ctx = DataSchema.default(), makeCtx()
		local gems = p.gems
		local ok, err, data = CodeActions.redeem(p, ctx, "willkommen", Codes)
		expect(ok).toBe(true)
		expect(err).toBe(nil)
		expect(p.gems).toBe(gems + 100)
		expect(p.boosts.inventory.luck).toBe(1)
		expect(p.codes.WILLKOMMEN).toBe(ctx.now)
		expect(ctx.dirtyKeys.codes and ctx.dirtyKeys.gems and ctx.dirtyKeys.boosts).toBeTruthy()
		expect(data.code).toBe("WILLKOMMEN")
		expect(CodeActions.describe(data, Format.number)).toBe("+100 💎, 1× 🍀 Glückstrank")
		local ok2, err2 = CodeActions.redeem(p, ctx, "WILLKOMMEN", Codes)
		expect(ok2).toBe(false)
		expect(err2).toBe("Du hast diesen Code schon eingelöst")
		expect(p.gems).toBe(gems + 100)
		expect(p.boosts.inventory.luck).toBe(1)
	end)

	it("lehnt unbekannte, ungültige und abgelaufene Codes ab", function()
		local p = DataSchema.default()
		local gems = p.gems
		local ok, err = CodeActions.redeem(p, makeCtx(), "GIBTSNICHT", Codes)
		expect(ok).toBe(false)
		expect(err).toBe("Diesen Code gibt es nicht")
		ok, err = CodeActions.redeem(p, makeCtx(), "!!", Codes)
		expect(ok).toBe(false)
		expect(err).toBe("Bitte gib einen gültigen Code ein")
		ok = CodeActions.redeem(p, makeCtx({ now = 1799999999 }), "alt", Codes)
		expect(ok).toBe(true)
		local q = DataSchema.default()
		ok, err = CodeActions.redeem(q, makeCtx({ now = 1800000000 }), "alt", Codes)
		expect(ok).toBe(false)
		expect(err).toBe("Dieser Code ist abgelaufen")
		expect(q.gems).toBe(gems)
		expect(q.codes.ALT).toBe(nil)
	end)

	it("Münz-Codes richten sich nach dem Fortschritt, nicht nach dem Wetter", function()
		local p = DataSchema.default()
		local ok, _, data = CodeActions.redeem(p, makeCtx(), "muenzen", Codes)
		expect(ok).toBe(true)
		expect(data.coins).toBe(1000) -- Mindestbetrag für neue Spieler
		expect(p.coins).toBe(1000)
		local rich = DataSchema.default()
		rich.stats.bestDistance = 5000
		local ctx = makeCtx()
		ctx.live = { coins = 3, luck = 1, power = 1 }
		local _, _, d2 = CodeActions.redeem(rich, ctx, "muenzen", Codes)
		expect(d2.coins).toBe(math.floor(5000 * 10 / 60 * 600))
		local _, _, d3 = CodeActions.redeem(DataSchema.default(), makeCtx(), "star", Codes)
		expect(d3.creator).toBe("Sternchen")
	end)

	it("echte Code-Liste lässt sich einlösen", function()
		local RealCodes = require(game:GetService("ServerScriptService").Server.Config.Codes)
		for _, c in ipairs(RealCodes.List) do
			local p = DataSchema.default()
			local ctx = makeCtx({ now = 1790000000 })
			local ok, err = CodeActions.redeem(p, ctx, string.lower(c.code), RealCodes)
			expect(ok).toBe(true)
			expect(err).toBe(nil)
		end
	end)
end)
