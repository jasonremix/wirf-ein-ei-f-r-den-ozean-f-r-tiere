local Shared = game:GetService("ReplicatedStorage").Shared
local Ballistics = require(Shared.Logic.Ballistics)
local Formulas = require(Shared.Logic.Formulas)
local Format = require(Shared.Logic.Format)
local RNG = require(Shared.Logic.RNG)
local Grid = require(Shared.Logic.Grid)
local Layout = require(Shared.Logic.Layout)
local DataSchema = require(Shared.Logic.DataSchema)
local Stats = require(Shared.Logic.Stats)
local GameConfig = require(Shared.Config.GameConfig)

local function params(speed, angle, wind)
	return { speed = speed, angle = angle, drag = 0.02, wind = wind or 0, gravity = 9.81, height = 3 }
end

describe("Ballistik", function()
	it("ohne Widerstand entspricht die Weite der Wurfparabel", function()
		local p = { speed = 30, angle = 45, drag = 1e-6, wind = 0, gravity = 9.81, height = 0 }
		local r = Ballistics.solve(p)
		expect(r.distance).toBeNear(30 * 30 / 9.81, 0.05)
	end)
	it("landet bei y = 0", function()
		local p = params(60, 38)
		local r = Ballistics.solve(p)
		local _, y = Ballistics.position(p, r.flightTime)
		expect(y).toBeNear(0, 1e-6)
	end)
	it("ist deterministisch", function()
		local a = Ballistics.solve(params(123.4, 41.2, 0.7))
		local b = Ballistics.solve(params(123.4, 41.2, 0.7))
		expect(a.distance).toBe(b.distance)
	end)
	it("mehr Geschwindigkeit = mehr Weite", function()
		expect(Ballistics.solve(params(80, 40)).distance).toBeGreaterThan(Ballistics.solve(params(40, 40)).distance)
	end)
	it("Rückenwind erhöht, Gegenwind verringert die Weite", function()
		local base = Ballistics.solve(params(50, 40)).distance
		expect(Ballistics.solve(params(50, 40, 1)).distance).toBeGreaterThan(base)
		expect(Ballistics.solve(params(50, 40, -1)).distance).toBeLessThan(base)
	end)
	it("optimaler Winkel liegt mit Widerstand unter 45°", function()
		local a = Ballistics.bestAngle(params(300, 45), 10, 80)
		expect(a).toBeLessThan(45)
		expect(a).toBeGreaterThan(20)
	end)
	it("Sichtabbildung ist monoton und umkehrbar", function()
		local prev = -1
		for _, m in ipairs({ 0, 10, 100, 1000, 10000, 100000 }) do
			local v = Ballistics.visualDistance(m, 600, 20)
			expect(v).toBeGreaterThan(prev)
			prev = v
			expect(Ballistics.inverseVisual(v, 600, 20)).toBeNear(m, math.max(1e-6, m * 1e-9))
		end
	end)
	it("Flugzeit der Darstellung ist begrenzt", function()
		expect(Ballistics.visualTime(1, 1.8, 5.5)).toBeAtLeast(1.8)
		expect(Ballistics.visualTime(1e7, 1.8, 5.5)).toBeAtMost(5.5)
	end)
end)

describe("Formeln", function()
	it("Kraftmesser schwingt zwischen Minimum und 1", function()
		expect(Formulas.meterValue(0)).toBeNear(GameConfig.Throw.MeterMin, 1e-9)
		expect(Formulas.meterValue(GameConfig.Throw.MeterPeriod / 2)).toBeNear(1, 1e-9)
		for t = 0, 5, 0.07 do
			local v = Formulas.meterValue(t)
			expect(v).toBeAtLeast(GameConfig.Throw.MeterMin - 1e-9)
			expect(v).toBeAtMost(1 + 1e-9)
		end
	end)
	it("Kosten steigen mit der Stufe", function()
		expect(Formulas.upgradeCost("cat_holz", "power", 1)).toBeGreaterThan(
			Formulas.upgradeCost("cat_holz", "power", 0)
		)
		expect(Formulas.stationPrice(3)).toBeGreaterThan(Formulas.stationPrice(2))
		expect(Formulas.rebirthCost(2)).toBeGreaterThan(Formulas.rebirthCost(1))
		expect(Formulas.xpForLevel(10)).toBeGreaterThan(Formulas.xpForLevel(9))
	end)
	it("unbekannte IDs sind unbezahlbar", function()
		expect(Formulas.upgradeCost("x", "power", 0)).toBe(math.huge)
		expect(Formulas.buildingCost("x", 1)).toBe(math.huge)
	end)
	it("Distanzglück wächst", function()
		expect(Formulas.distanceLuck(0)).toBe(1)
		expect(Formulas.distanceLuck(1000)).toBeGreaterThan(Formulas.distanceLuck(100))
	end)
	it("Ranglisten-Kodierung ist monoton und umkehrbar", function()
		local prev = -1
		for _, v in ipairs({ 0, 5, 1e6, 9.99e8, 1e9, 5e12, 1e20 }) do
			local e = Formulas.encodeLeaderboard(v)
			expect(e).toBeAtLeast(prev)
			prev = e
			expect(e).toBeLessThan(2 ^ 53)
			local d = Formulas.decodeLeaderboard(e)
			expect(math.abs(d - v) <= math.max(1, v * 1e-6)).toBeTruthy()
		end
	end)
	it("Evolution vervielfacht das Einkommen", function()
		expect(Formulas.petIncome(10, 1, 1)).toBe(30)
		expect(Formulas.petIncome(10, 0, 3)).toBeNear(13, 1e-9)
	end)
end)

describe("Katapult-Upgrades", function()
	it("angezeigte Wirkung entspricht der Verrechnung", function()
		local ctx = Stats.context({}, 0, 0)
		local base = DataSchema.default()
		local p = DataSchema.default()
		p.catapults.levels[p.catapults.equipped] = { power = 4, reload = 5, coins = 3, luck = 2 }
		expect(Stats.launchSpeed(p, ctx) / Stats.launchSpeed(base, ctx)).toBeNear(
			1 + Stats.upgradeEffect("power", 4),
			1e-9
		)
		expect(Stats.reload(p, ctx) / Stats.reload(base, ctx)).toBeNear(1 - Stats.upgradeEffect("reload", 5), 1e-9)
		expect(Stats.luck(p, ctx) - Stats.luck(base, ctx)).toBeNear(Stats.upgradeEffect("luck", 2), 1e-9)
		expect(Stats.drag(p, 1)).toBeNear(Stats.drag(base, 1), 1e-12)
		p.catapults.levels[p.catapults.equipped].aero = 6
		expect(Stats.drag(p, 1) / Stats.drag(base, 1)).toBeNear(1 - Stats.upgradeEffect("aero", 6), 1e-9)
		expect(Stats.upgradeEffect("gibtsnicht", 3)).toBe(0)
	end)
	it("Ausbaustufen nach der Summe aller Upgrades", function()
		local p = DataSchema.default()
		expect(Stats.upgradeTotal(p)).toBe(0)
		expect(Stats.upgradeTier(0)).toBe(0)
		expect(Stats.upgradeTier(9)).toBe(0)
		expect(Stats.upgradeTier(10)).toBe(1)
		expect(Stats.upgradeTier(59)).toBe(2)
		expect(Stats.upgradeTier(60)).toBe(3)
		expect(Stats.upgradeTier(110)).toBe(4)
		p.catapults.levels[p.catapults.equipped] = { power = 7, luck = 5 }
		expect(Stats.upgradeTotal(p)).toBe(12)
		expect(Stats.upgradeTier(Stats.upgradeTotal(p))).toBe(1)
		-- die höchste Stufe ist mit allen Upgrades auf Maximum erreichbar
		local Catapults = require(Shared.Config.Catapults)
		local max = 0
		for _, u in ipairs(Catapults.Upgrades) do
			max += u.maxLevel
		end
		expect(Stats.upgradeTier(max)).toBe(#Catapults.UpgradeTiers)
	end)
end)

describe("Formatierung", function()
	it("formatiert Zahlen", function()
		expect(Format.number(0)).toBe("0")
		expect(Format.number(1234)).toBe("1.234")
		expect(Format.number(12345)).toBe("12,3K")
		expect(Format.number(2500000)).toBe("2,50M")
		expect(Format.number(0 / 0)).toBe("0")
	end)
	it("schreibt Seltenheiten mit Umlauten groß", function()
		expect(Format.upper("Legendär")).toBe("LEGENDÄR")
		expect(Format.upper("Göttlich")).toBe("GÖTTLICH")
		expect(Format.upper("Über")).toBe("ÜBER")
	end)
	it("formatiert Distanzen und Zeiten", function()
		expect(Format.distance(12.34)).toBe("12,3 m")
		expect(Format.distance(1500)).toBe("1,50 km")
		expect(Format.time(65)).toBe("1m 05s")
		expect(Format.time(3700)).toBe("1h 01m")
	end)
	it("formatiert Glücks-Multiplikatoren", function()
		expect(Format.multiplier(1)).toBe("×1")
		expect(Format.multiplier(1.347)).toBe("×1,35")
		expect(Format.multiplier(1.5)).toBe("×1,5")
		expect(Format.multiplier(2.004)).toBe("×2")
		expect(Format.multiplier(12.46)).toBe("×12,5")
		expect(Format.multiplier(40)).toBe("×40")
		expect(Format.multiplier(100)).toBe("×100")
		expect(Format.multiplier(250.4)).toBe("×250")
		expect(Format.multiplier(12500)).toBe("×12,5K")
		expect(Format.multiplier(0 / 0)).toBe("×1")
		expect(Format.multiplier(-3)).toBe("×1")
	end)
end)

describe("Zufall", function()
	it("ist reproduzierbar und im Intervall", function()
		local a, b = RNG.new(42), RNG.new(42)
		for _ = 1, 100 do
			local x = a:next()
			expect(x).toBe(b:next())
			expect(x >= 0 and x < 1).toBeTruthy()
		end
	end)
	it("gewichtete Auswahl folgt den Gewichten", function()
		local r = RNG.new(7)
		local counts = { a = 0, b = 0 }
		for _ = 1, 20000 do
			local k = r:weighted({ { key = "a", weight = 75 }, { key = "b", weight = 25 } })
			counts[k] += 1
		end
		expect(math.abs(counts.a / 20000 - 0.75)).toBeLessThan(0.02)
	end)
end)

describe("Raster", function()
	it("prüft Grenzen und Überlappungen", function()
		local island = { expansion = 1, items = {} }
		expect((Grid.canPlace(island, "building", "station", 0, 0))).toBeTruthy()
		expect((Grid.canPlace(island, "building", "station", 9, 0))).toBeFalsy()
		expect((Grid.canPlace(island, "building", "station", -1, 0))).toBeFalsy()
		expect((Grid.canPlace(island, "building", "station", 0.5, 0))).toBeFalsy()
		island.items.a = { kind = "building", id = "station", x = 0, z = 0 }
		expect((Grid.canPlace(island, "building", "station", 1, 1))).toBeFalsy()
		expect((Grid.canPlace(island, "building", "station", 2, 0))).toBeTruthy()
		expect((Grid.canPlace(island, "building", "station", 1, 1, "a"))).toBeTruthy()
	end)
	it("rechnet zwischen Zellen und Studs um", function()
		local lx, lz = Grid.toLocal(3, 4, 2, 1)
		local x, z = Grid.fromLocal(lx, lz, 2, 1)
		expect(x).toBe(3)
		expect(z).toBe(4)
	end)
	it("findet freie Plätze", function()
		local island = { expansion = 1, items = { a = { kind = "building", id = "station", x = 0, z = 0 } } }
		local x, z = Grid.findFree(island, "building", "station")
		expect(x).toBe(2)
		expect(z).toBe(0)
	end)
end)

describe("Layout", function()
	it("ordnet Positionen der richtigen Welt zu", function()
		for i = 1, 6 do
			local x = Layout.plotCenter(i, 1)
			expect(Layout.worldIndexAt(x)).toBe(i)
			local h = Layout.hubCenter(i)
			expect(Layout.worldIndexAt(h)).toBe(i)
		end
	end)
	it("Inseln überlappen sich nicht", function()
		local maxSize = Grid.islandSize(7)
		expect(GameConfig.PlotSpacing).toBeGreaterThan(maxSize + 8)
		-- Reihen: Katapultdeck einer Reihe bleibt hinter dem Steg der Reihe davor
		local deckFront = maxSize / 2 + Layout.CatapultGap + Layout.DeckSize / 2
		expect(GameConfig.RowSpacing - Layout.BoardwalkBehind - Layout.BoardwalkWidth / 2).toBeGreaterThan(deckFront)
	end)
	it("Plätze pro Welt: jeder genau einmal, von der Mitte aus vergeben", function()
		expect(GameConfig.MaxPlots).toBe(GameConfig.PlotColumns * GameConfig.PlotRows)
		expect(GameConfig.MaxPlots).toBe(4) -- 4 Spieler pro Server (serverSize auf Roblox)
		local seen = {}
		for plot = 1, GameConfig.MaxPlots do
			local col, row = Layout.plotSlot(plot)
			expect(col >= 0 and col < Layout.Columns).toBeTruthy()
			expect(row >= 0 and row < Layout.Rows).toBeTruthy()
			local key = col .. ":" .. row
			expect(seen[key]).toBe(nil)
			seen[key] = true
		end
		-- die ersten Plätze liegen vorne an der Küste, mittig
		local x1, _, z1 = Layout.plotCenter(1, 1)
		local ox, _, oz = Layout.zoneOrigin(1)
		expect(math.abs(x1 - ox)).toBeLessThan(GameConfig.PlotSpacing)
		expect(z1).toBe(oz)
		local _, rowLast = Layout.plotSlot(GameConfig.MaxPlots)
		expect(rowLast).toBe(Layout.Rows - 1)
		-- alle Plätze gehören zur richtigen Welt
		for w = 1, 6 do
			local cols = GameConfig.PlotColumns
			for _, plot in ipairs({ 1, cols, math.min(cols + 1, GameConfig.MaxPlots), GameConfig.MaxPlots }) do
				expect(Layout.worldIndexAt((Layout.plotCenter(w, plot)))).toBe(w)
			end
		end
	end)
	it("Wurfweite zählt ab der Küste, auch aus hinteren Reihen", function()
		local ox, _, oz = Layout.zoneOrigin(2)
		local front = Layout.landingZ(ox, oz + 20, 300)
		local back = Layout.landingZ(ox, oz + Layout.BackRowZ + 20, 300)
		expect(front).toBe(oz + Layout.CoastZ + 300)
		expect(back).toBe(front)
		-- sehr kurze Würfe landen nie hinter dem Katapult
		expect(Layout.landingZ(ox, oz + 55, 0)).toBe(oz + 67)
	end)
end)

describe("Datenschema", function()
	it("liefert vollständige Standarddaten", function()
		local d = DataSchema.default()
		expect(d.version).toBe(DataSchema.Version)
		expect(d.catapults.owned[d.catapults.equipped]).toBe(true)
	end)
	it("migriert v1-Daten", function()
		local old = {
			version = 1,
			coins = 500,
			catapult = { upgrades = { power = 4 } },
			island = { permissions = { mode = "friends" }, items = {} },
		}
		local d = DataSchema.prepare(old)
		expect(d.version).toBe(DataSchema.Version)
		expect(d.coins).toBe(500)
		expect(d.catapults.levels.cat_holz.power).toBe(4)
		expect(d.island.access.mode).toBe("friends")
		expect(d.catapult).toBe(nil)
		expect(d.island.lab ~= nil).toBeTruthy()
	end)
	it("ergänzt fehlende Felder und repariert falsche Typen", function()
		local d = DataSchema.prepare({ version = DataSchema.Version, coins = "kaputt", stats = { throws = 5 } })
		expect(d.coins).toBe(0)
		expect(d.stats.throws).toBe(5)
		expect(d.stats.hatched).toBe(0)
		expect(type(d.settings)).toBe("table")
	end)
	it("entfernt NaN/Inf und negative Währungen", function()
		local d = DataSchema.default()
		d.coins = 0 / 0
		d.gems = -5
		d.stats.bestDistance = math.huge
		DataSchema.sanitize(d)
		expect(d.coins).toBe(0)
		expect(d.gems).toBe(0)
		expect(d.stats.bestDistance).toBe(0)
	end)
	it("entfernt unbekannte Tiere und verwaiste Stationen", function()
		local d = DataSchema.default()
		d.pets.a = { id = "gibtsnicht", evo = 0 }
		d.pets.b = { id = "trop_krabbe", evo = 9, station = "fehlt" }
		DataSchema.prepare(d)
		expect(d.pets.a).toBe(nil)
		expect(d.pets.b.evo).toBe(3)
		expect(d.pets.b.station).toBe(nil)
	end)
	it("verarbeitet leere Daten", function()
		expect(DataSchema.prepare(nil).version).toBe(DataSchema.Version)
	end)
end)

describe("Werte", function()
	it("Grundwerte eines neuen Spielers", function()
		local d = DataSchema.default()
		local ctx = Stats.context({}, 1000, 0)
		expect(Stats.luck(d, ctx)).toBe(1)
		expect(Stats.throwCoinMultiplier(d, ctx)).toBe(1)
		expect(Stats.petSlots(d, ctx)).toBe(GameConfig.Pets.BaseSlots)
		expect(Stats.equipSlots(d, ctx)).toBe(GameConfig.Pets.BaseEquip)
		expect(Stats.reload(d, ctx)).toBe(GameConfig.Throw.BaseReload)
		expect(Stats.incomePerSecond(d, ctx)).toBe(0)
	end)
	it("Gamepässe und Boosts wirken", function()
		local d = DataSchema.default()
		d.boosts.active.coins = 2000
		local ctx = Stats.context({ doubleCoins = true, vip = true }, 1000, 0)
		expect(Stats.throwCoinMultiplier(d, ctx)).toBeNear(2 * 1.25 * 2, 1e-9)
		local later = Stats.context({}, 3000, 0)
		expect(Stats.throwCoinMultiplier(d, later)).toBe(1)
	end)
	it("Einkommen platzierter Tiere", function()
		local d = DataSchema.default()
		d.island.items.s1 = { kind = "building", id = "station", x = 0, z = 0, level = 1 }
		d.pets.p1 = { id = "trop_krabbe", evo = 0, station = "s1" }
		local ctx = Stats.context({}, 0, 0)
		local Animals = require(Shared.Config.Animals)
		expect(Stats.incomePerSecond(d, ctx)).toBeNear(Animals.ById.trop_krabbe.income, 1e-9)
	end)
	it("ausgerüstete Tiere erhöhen Münzen pro Wurf", function()
		local d = DataSchema.default()
		d.pets.p1 = { id = "trop_krabbe", evo = 0, equipped = true }
		local ctx = Stats.context({}, 0, 0)
		expect(Stats.throwCoinMultiplier(d, ctx)).toBeGreaterThan(1)
	end)
end)

describe("Weltweites Wetter", function()
	local LiveEvents = require(Shared.Config.LiveEvents)
	local LiveSchedule = require(Shared.Logic.LiveSchedule)
	local S = LiveEvents.Schedule

	it("Zufall des Zeitplans ist gleichverteilt und reproduzierbar", function()
		local sum, n = 0, 4000
		for slot = 0, n - 1 do
			local r = LiveSchedule.rand(slot, 1)
			expect(r >= 0 and r < 1).toBeTruthy()
			expect(LiveSchedule.rand(slot, 1)).toBe(r)
			sum += r
		end
		expect(sum / n).toBeNear(0.5, 0.03)
		expect(LiveSchedule.rand(5, 1) ~= LiveSchedule.rand(5, 2)).toBeTruthy()
		expect(LiveSchedule.rand(5, 1) ~= LiveSchedule.rand(6, 1)).toBeTruthy()
	end)

	it("Events liegen vollständig in ihrem Zeitfenster und überlappen nie", function()
		local lastEnd = -math.huge
		for slot = 0, 24 * 60 do
			local e, startsAt, endsAt = LiveSchedule.slotEvent(slot)
			if e then
				local slotStart = S.Epoch + slot * S.SlotLength
				expect(startsAt >= slotStart).toBeTruthy()
				expect(endsAt <= slotStart + S.SlotLength - S.Gap).toBeTruthy()
				expect(endsAt - startsAt).toBe(e.duration)
				expect(startsAt % 60).toBe(0)
				expect(startsAt >= lastEnd).toBeTruthy()
				lastEnd = endsAt
				-- activeAt findet genau dieses Event innerhalb, aber nicht davor/danach
				expect(LiveSchedule.activeAt(startsAt)).toBe(e)
				expect(LiveSchedule.activeAt(endsAt - 1)).toBe(e)
				expect(LiveSchedule.activeAt(endsAt)).toBe(nil)
				expect(LiveSchedule.activeAt(startsAt - 1)).toBe(nil)
			end
		end
	end)

	it("Häufigkeit: etwa 60 % der Stunden, Galaxie selten, Goldrausch nie automatisch", function()
		local counts, total, slots = {}, 0, 24 * 90
		for slot = 0, slots - 1 do
			local e = LiveSchedule.slotEvent(slot)
			if e then
				counts[e.id] = (counts[e.id] or 0) + 1
				total += 1
			end
		end
		print(string.format("  90 Tage: %d Events (%.1f pro Tag)", total, total / 90))
		for _, e in ipairs(LiveEvents.List) do
			print(string.format("    %-12s %4d  (%.2f pro Tag)", e.id, counts[e.id] or 0, (counts[e.id] or 0) / 90))
		end
		expect(total / slots).toBeNear(S.Chance, 0.05)
		expect(counts.goldrausch).toBe(nil)
		local galaxyShare = (counts.galaxie or 0) / total
		expect(galaxyShare > 0.02 and galaxyShare < 0.11).toBeTruthy()
		expect((counts.regen or 0) > (counts.galaxie or 0)).toBeTruthy()
	end)

	it("nextAfter findet das nächste Event in der Zukunft", function()
		local now = S.Epoch + 12345
		local e, startsAt = LiveSchedule.nextAfter(now)
		expect(e ~= nil).toBeTruthy()
		expect(startsAt > now).toBeTruthy()
		for t = now + 1, startsAt - 1, 60 do
			local a, aStart = LiveSchedule.activeAt(t)
			expect(a == nil or aStart <= now).toBeTruthy()
		end
	end)

	it("Neujahr: fester Termin geht vor dem Zufallsplan", function()
		local f = S.Fixed[1]
		local ny = LiveEvents.ById.neujahr
		expect(f.id).toBe("neujahr")
		expect(f.startsAt).toBe(LiveEvents.NewYear)
		expect(f.endsAt - f.startsAt).toBe(3600)
		local e, startsAt, endsAt = LiveSchedule.activeAt(f.startsAt)
		expect(e).toBe(ny)
		expect(startsAt).toBe(f.startsAt)
		expect(endsAt).toBe(f.endsAt)
		expect((LiveSchedule.activeAt(f.endsAt - 1))).toBe(ny)
		expect((LiveSchedule.activeAt(f.endsAt)) ~= ny).toBeTruthy()
		expect((LiveSchedule.activeAt(f.startsAt - 1)) ~= ny).toBeTruthy()
		-- kurz vorher ist Neujahr das nächste Event (die Stunde davor endet mit Abstand)
		local n, ns, ne = LiveSchedule.nextAfter(f.startsAt - 30)
		expect(n).toBe(ny)
		expect(ns).toBe(f.startsAt)
		expect(ne).toBe(f.endsAt)
		-- nie im Zufallsplan, Wirkung wie angezeigt
		expect(ny.weight).toBe(0)
		local m = LiveSchedule.multipliers(ny) :: any
		expect(m.luck).toBe(10)
		expect(m.coins).toBe(2)
		expect(ny.visual).toBe("fireworks")
	end)

	it("Wetter-Faktoren wirken auf Münzen, Glück und Wurfkraft", function()
		local d = DataSchema.default()
		d.island.items.s1 = { kind = "building", id = "station", x = 0, z = 0, level = 1 }
		d.pets.p1 = { id = "trop_krabbe", evo = 0, station = "s1" }
		local base = Stats.context({}, 1000, 0)
		local rain = Stats.context({}, 1000, 0, LiveSchedule.multipliers(LiveEvents.ById.regen))
		local galaxy = Stats.context({}, 1000, 0, LiveSchedule.multipliers(LiveEvents.ById.galaxie))
		local storm = Stats.context({}, 1000, 0, LiveSchedule.multipliers(LiveEvents.ById.sturm))
		expect(Stats.throwCoinMultiplier(d, rain)).toBeNear(3 * Stats.throwCoinMultiplier(d, base), 1e-9)
		expect(Stats.incomePerSecond(d, rain)).toBeNear(3 * Stats.incomePerSecond(d, base), 1e-9)
		expect(Stats.luck(d, galaxy)).toBeNear(100 * Stats.luck(d, base), 1e-9)
		expect(Stats.luck(d, rain)).toBe(Stats.luck(d, base))
		expect(Stats.launchSpeed(d, storm)).toBeNear(1.25 * Stats.launchSpeed(d, base), 1e-9)
		-- ohne Wetter (für Codes/Käufe)
		expect(Stats.incomePerSecond(d, Stats.withoutLive(rain))).toBe(Stats.incomePerSecond(d, base))
		expect(LiveSchedule.multipliers(nil)).toBe(nil)
	end)
end)

describe("Abzeichen-Regeln", function()
	local BadgeRules = require(Shared.Logic.BadgeRules)
	local Badges = require(Shared.Config.Badges)
	local Animals = require(Shared.Config.Animals)
	local B = Badges.ByKey

	local function keys(list)
		local out = {}
		for _, b in ipairs(list) do
			table.insert(out, b.key)
		end
		table.sort(out)
		return table.concat(out, ",")
	end

	local function firstOf(rarity)
		for _, a in ipairs(Animals.List) do
			if a.rarity == rarity then
				return a.id
			end
		end
		error("keine Art mit Seltenheit " .. rarity)
	end

	it("liest Fortschritt aus dem Profil und meldet fällige Abzeichen", function()
		local p = DataSchema.default()
		-- "Willkommen!" ist mit jedem geladenen Spielstand fällig, alles andere noch nicht
		expect(keys(BadgeRules.due(p))).toBe("welcome")
		expect(BadgeRules.met(B.welcome, p)).toBe(true)
		expect(BadgeRules.fraction(B.welcome, p)).toBe(1)
		expect(BadgeRules.progressText(B.welcome, p)).toBe("Beim ersten Besuch")
		p.badges.welcome = true
		expect(keys(BadgeRules.due(p))).toBe("")
		expect(BadgeRules.progressText(B.firstThrow, p)).toBe("0 / 1 Wurf")
		expect(BadgeRules.progressText(B.kilometer, p)).toBe("0,0 m / 1,00 km")
		expect(BadgeRules.progressText(B.legendary, p)).toBe("Noch kein Tier gefunden")
		expect(BadgeRules.progressText(B.collector, p)).toBe("0 / 25 Arten")
		expect(BadgeRules.progressText(B.rebirth, p)).toBe("0 / 1 Wiedergeburt")

		p.stats.throws = 3
		p.stats.bestDistance = 412.34
		p.discovered[firstOf("epic")] = true
		p.discovered[firstOf("common")] = true
		expect(keys(BadgeRules.due(p))).toBe("firstThrow")
		expect(BadgeRules.progressText(B.firstThrow, p)).toBe("1 / 1 Wurf")
		expect(BadgeRules.progressText(B.kilometer, p)).toBe("412,3 m / 1,00 km")
		expect(math.abs(BadgeRules.fraction(B.kilometer, p) - 0.41234) < 1e-9).toBeTruthy()
		expect(BadgeRules.progressText(B.legendary, p)).toBe("Bisher seltenstes: Episch")
		expect(BadgeRules.progressText(B.collector, p)).toBe("2 / 25 Arten")
		expect(BadgeRules.fraction(B.collector, p)).toBe(2 / 25)

		-- ab Legendär zählt, auch noch seltenere Arten
		p.discovered[firstOf("mythic")] = true
		expect(BadgeRules.met(B.legendary, p)).toBe(true)
		expect(BadgeRules.progressText(B.legendary, p)).toBe("Gefunden: Mythisch")
		p.stats.bestDistance = 1000
		p.rebirths = 1
		expect(keys(BadgeRules.due(p))).toBe("firstThrow,kilometer,legendary,rebirth")
		expect(BadgeRules.progressText(B.kilometer, p)).toBe("1,00 km / 1,00 km")

		-- schon vergebene Abzeichen sind nicht mehr fällig
		p.badges.firstThrow = true
		p.badges.rebirth = true
		expect(keys(BadgeRules.due(p))).toBe("kilometer,legendary")
		expect(BadgeRules.owned(p, "firstThrow")).toBe(true)
		expect(BadgeRules.owned(p, "kilometer")).toBe(false)
	end)

	it("zählt Tierarten wie das Lexikon und übersteht kaputte Daten", function()
		local p = DataSchema.default()
		for i = 1, 25 do
			p.discovered[Animals.List[i].id] = true
		end
		p.discovered.gibt_es_nicht = true
		p.discovered[Animals.List[30].id] = false
		expect(BadgeRules.species(p)).toBe(25)
		expect(BadgeRules.met(B.collector, p)).toBe(true)
		expect(BadgeRules.progressText(B.collector, p)).toBe("25 / 25 Arten")

		local broken = { stats = "kaputt", discovered = 7, rebirths = 0 / 0, badges = "x" }
		for _, b in ipairs(Badges.List) do
			-- nur "Willkommen!" gilt trotzdem: Der Spieler ist ja da
			local joined = b.rule.kind == "joined"
			expect(BadgeRules.met(b, broken)).toBe(joined)
			expect(BadgeRules.fraction(b, broken)).toBe(if joined then 1 else 0)
			expect(type(BadgeRules.progressText(b, broken))).toBe("string")
		end
		expect(keys(BadgeRules.due(broken))).toBe("welcome")
		expect(BadgeRules.owned(broken, "firstThrow")).toBe(false)
	end)
end)
