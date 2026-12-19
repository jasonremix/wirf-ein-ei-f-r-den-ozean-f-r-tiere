-- Fortschritts-Simulation: Ein Bot spielt mit einfacher, gieriger Strategie und misst,
-- nach wie viel Spielzeit welche Meilensteine erreicht werden. Dient dem Wirtschafts-Balancing.
local Shared = game:GetService("ReplicatedStorage").Shared
local Domain = game:GetService("ServerScriptService").Server.Domain
local DataSchema = require(Shared.Logic.DataSchema)
local RNG = require(Shared.Logic.RNG)
local Stats = require(Shared.Logic.Stats)
local Formulas = require(Shared.Logic.Formulas)
local Ballistics = require(Shared.Logic.Ballistics)
local Worlds = require(Shared.Config.Worlds)
local Eggs = require(Shared.Config.Eggs)
local Catapults = require(Shared.Config.Catapults)
local Buildings = require(Shared.Config.Buildings)
local PetActions = require(Domain.PetActions)
local EggActions = require(Domain.EggActions)
local ThrowActions = require(Domain.ThrowActions)
local IslandActions = require(Domain.IslandActions)
local EconomyActions = require(Domain.EconomyActions)

local DIAG = false
local function simulate(hours)
	local p = DataSchema.default()
	local t = 0
	local ctx = { now = 0, passes = {}, eventBonus = 0, rng = RNG.new(12345), dirty = function() end }
	local milestones = {}
	local function mark(name)
		if not milestones[name] then
			milestones[name] = t
		end
	end
	local angleCache = {}
	local lastHour = -1
	local throws = 0
	while t < hours * 3600 do
		ctx.now = t
		local world = p.worlds.current
		-- Ei wählen: bestes vorhandenes Ei der aktuellen Welt
		local egg = "egg_strand"
		for _, e in ipairs(Eggs.ByWorld[world] or {}) do
			if (p.eggs[e.id] or 0) > 0 then
				egg = e.id
			end
		end
		for _, e in ipairs(Eggs.ByWorld.tropical) do
			if egg == "egg_strand" and (p.eggs[e.id] or 0) > 0 then
				egg = e.id
			end
		end
		-- besten Winkel für die aktuelle Konfiguration (gecacht pro Katapult+Stufe)
		local key = p.catapults.equipped
			.. ":"
			.. Stats.upgradeLevel(p, "power")
			.. ":"
			.. Stats.upgradeLevel(p, "aero")
			.. ":"
			.. egg
		local angle = angleCache[key]
		if not angle then
			local params =
				ThrowActions.params(p, ctx, { angle = 40, power = 0.9, eggId = egg, wind = 0, worldId = world }, 0)
			angle = Ballistics.bestAngle(params, 10, 80)
			angleCache[key] = angle
		end
		local ok, _, res =
			ThrowActions.perform(p, ctx, { angle = angle, power = 0.9, eggId = egg, wind = 0, worldId = world })
		throws += 1
		local hourMark = math.floor(t / 7200)
		if DIAG and hourMark ~= lastHour and res then
			lastHour = hourMark
			local sc = Stats.context({}, t, 0)
			print(
				string.format(
					"  t=%5.1fh W%d L%3d R%d  d=%7.0fm coins/Wurf=%s  mult=%.1f pow=%.0f%%  inc/s=%s  coins=%s  rbCost=%s",
					t / 3600,
					Worlds.ById[world].index,
					p.level,
					p.rebirths,
					res.distance,
					string.format("%.3g", res.coins),
					Stats.throwCoinMultiplier(p, sc),
					Stats.equippedPower(p),
					string.format("%.3g", Stats.incomePerSecond(p, sc)),
					string.format("%.3g", p.coins),
					string.format("%.3g", Formulas.rebirthCost(p.rebirths))
				)
			)
		end
		local dt = Stats.reload(p, Stats.context({}, t, 0)) + 0.8
		t += dt
		ctx.now = t
		IslandActions.accrue(p, ctx, dt, true)
		-- Ausgaben (gierig, günstigstes zuerst)
		for _ = 1, 30 do
			local options = {}
			local nextWorld = Worlds.List[Stats.highestWorldIndex(p) + 1]
			-- Sparen: Fehlt für die nächste Welt nur noch Geld, werden nur Kleinigkeiten gekauft
			local budget = p.coins
			if nextWorld then
				local _, missing = EconomyActions.worldRequirements(p, nextWorld.id)
				if #missing == 1 and missing[1] == "Nicht genug Münzen" then
					budget = p.coins * 0.02
				end
				-- fehlen nur Rebirths (und Münzen), wird für den Rebirth gespart
				local onlyRebirth = true
				for _, m in ipairs(missing) do
					if not (string.find(m, "Rebirth") or m == "Nicht genug Münzen") then
						onlyRebirth = false
					end
				end
				if
					onlyRebirth
					and p.rebirths < nextWorld.unlock.rebirths
					and p.coins > Formulas.rebirthCost(p.rebirths) * 0.2
				then
					budget = p.coins * 0.02
				end
			end
			local function add(cost, fn)
				if cost <= budget then
					table.insert(options, { cost = cost, fn = fn })
				end
			end
			if nextWorld and EconomyActions.worldRequirements(p, nextWorld.id) then
				EconomyActions.unlockWorld(p, ctx, nextWorld.id)
				mark("Welt " .. nextWorld.index .. " " .. nextWorld.name)
			end
			if nextWorld and p.rebirths < nextWorld.unlock.rebirths and p.coins >= Formulas.rebirthCost(p.rebirths) then
				EconomyActions.rebirth(p, ctx)
				mark("Rebirth " .. p.rebirths)
				-- Perks: Münzen zuerst
				for _ = 1, 5 do
					if not EconomyActions.buyPerk(p, ctx, "coins") then
						EconomyActions.buyPerk(p, ctx, "luck")
					end
				end
			end
			for _, u in ipairs({ "power", "coins", "aero", "reload" }) do
				local lvl = Stats.upgradeLevel(p, u)
				if lvl < Catapults.UpgradeById[u].maxLevel then
					add(Formulas.upgradeCost(p.catapults.equipped, u, lvl), function()
						EconomyActions.buyUpgrade(p, ctx, u)
					end)
				end
			end
			for _, c in ipairs(Catapults.List) do
				if not p.catapults.owned[c.id] and p.worlds.unlocked[c.world] then
					add(c.price, function()
						EconomyActions.buyCatapult(p, ctx, c.id)
					end)
					break
				end
			end
			local exp = Buildings.Expansions[p.island.expansion]
			if Stats.stationCount(p) < exp.maxStations then
				add(Formulas.stationPrice(Stats.stationCount(p)), function()
					IslandActions.buyBuilding(p, ctx, "station")
				end)
			elseif Buildings.Expansions[p.island.expansion + 1] then
				add(Formulas.expansionPrice(p.island.expansion + 1), function()
					IslandActions.expand(p, ctx)
				end)
			end
			for _, b in ipairs({ "feed", "lab", "lighthouse" }) do
				local lvl = Stats.buildingLevel(p, b)
				if lvl == 0 then
					add(Formulas.buildingCost(b, 1), function()
						IslandActions.buyBuilding(p, ctx, b)
					end)
				elseif lvl < 15 then
					for id, item in pairs(p.island.items) do
						if item.id == b then
							add(Formulas.buildingCost(b, lvl + 1), function()
								IslandActions.upgrade(p, ctx, id)
							end)
						end
					end
				end
			end
			-- Eier: bestes Ei der höchsten Welt (Preis <= 20 % der Münzen)
			local ws = Eggs.ByWorld[Worlds.List[Stats.highestWorldIndex(p)].id]
			for i = #ws, 1, -1 do
				local e = ws[i]
				if e.currency == "coins" and e.price * 5 <= budget * 0.15 and (p.eggs[e.id] or 0) < 5 then
					add(e.price * 5, function()
						EggActions.buy(p, ctx, e.id, 5)
					end)
					break
				end
			end
			if #options == 0 then
				break
			end
			table.sort(options, function(a, b)
				return a.cost < b.cost
			end)
			options[1].fn()
		end
		if throws % 25 == 0 then
			PetActions.fillStations(p, ctx)
			PetActions.equipBest(p, ctx)
			-- schwache Tiere aufräumen, damit Platz bleibt
			if Stats.petCount(p) > 50 then
				local list = {}
				for uid, pet in pairs(p.pets) do
					if not pet.equipped and not pet.station then
						table.insert(list, uid)
					end
				end
				PetActions.delete(p, ctx, list)
			end
		end
	end
	return p, milestones, throws
end

describe("Fortschritts-Simulation", function()
	it("erreicht alle Welten in einer motivierenden Zeitspanne", function()
		local p, ms, throws = simulate(160)
		local owned = {}
		for id in pairs(p.catapults.owned) do
			table.insert(owned, id)
		end
		print("  Katapulte: " .. table.concat(owned, ", ") .. " | ausgerüstet " .. p.catapults.equipped)
		local lv = p.catapults.levels[p.catapults.equipped] or {}
		print(
			string.format(
				"  Upgrades: power %s coins %s aero %s reload %s | Stationen %d, Erweiterung %d",
				tostring(lv.power),
				tostring(lv.coins),
				tostring(lv.aero),
				tostring(lv.reload),
				Stats.stationCount(p),
				p.island.expansion
			)
		)
		local list = {}
		for k, v in pairs(ms) do
			table.insert(list, { k = k, v = v })
		end
		table.sort(list, function(a, b)
			return a.v < b.v
		end)
		for _, m in ipairs(list) do
			print(string.format("  %6.1f h  %s", m.v / 3600, m.k))
		end
		print(
			string.format(
				"  Ende: %d Würfe, Bestweite %.0f m, Level %d, Rebirths %d, Einkommen %s/s, Münzen %s",
				throws,
				p.stats.bestDistance,
				p.level,
				p.rebirths,
				tostring(math.floor(Stats.incomePerSecond(p, Stats.context({}, 0, 0)))),
				tostring(math.floor(p.coins))
			)
		)
		expect(ms["Welt 2 Eiskönigreich"] ~= nil).toBeTruthy()
		expect(ms["Welt 2 Eiskönigreich"]).toBeLessThan(3 * 3600)
		-- Langzeitziel: letzte Welt weder zu schnell noch unerreichbar (aktive Spielzeit des Bots)
		local galaxy = ms["Welt 6 Galaxie-Ozean"]
		expect(galaxy ~= nil).toBeTruthy()
		expect(galaxy).toBeGreaterThan(10 * 3600)
		expect(galaxy).toBeLessThan(60 * 3600)
		-- Welten werden in der richtigen Reihenfolge erreicht
		local order = { "Welt 2 Eiskönigreich", "Welt 3 Wilder Dschungel", "Welt 4 Vulkaninsel" }
		table.insert(order, "Welt 5 Himmelskönigreich")
		table.insert(order, "Welt 6 Galaxie-Ozean")
		for i = 2, #order do
			expect(ms[order[i]]).toBeGreaterThan(ms[order[i - 1]])
		end
	end)
end)
