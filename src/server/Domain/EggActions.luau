--!strict
-- Eier: Kaufen, Auswählen und das Schlüpf-Würfeln mit Glück.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Eggs = require(Shared.Config.Eggs)
local Animals = require(Shared.Config.Animals)
local Rarities = require(Shared.Config.Rarities)
local Actions = require(script.Parent.Actions)

local EggActions = {}

EggActions.MaxBuyCount = 25

-- Ist das Ei für den Spieler derzeit erhältlich? (Welt freigeschaltet bzw. Event aktiv)
function EggActions.available(profile: any, ctx: Actions.Ctx, egg: any): (boolean, string?)
	if egg.world == "event" then
		if ctx.activeEvent ~= egg.event then
			return false, "Dieses Event ist gerade nicht aktiv"
		end
		return true, nil
	end
	if not profile.worlds.unlocked[egg.world] then
		return false, "Schalte zuerst diese Welt frei"
	end
	return true, nil
end

function EggActions.buy(profile: any, ctx: Actions.Ctx, eggId: string, count: number): (boolean, string?, any)
	local egg = Eggs.ById[eggId]
	if not egg then
		return false, "Unbekanntes Ei", nil
	end
	if egg.currency == "free" then
		return false, "Dieses Ei ist kostenlos", nil
	end
	count = math.floor(tonumber(count) or 0)
	if count < 1 or count > EggActions.MaxBuyCount then
		return false, "Ungültige Anzahl", nil
	end
	local ok, err = EggActions.available(profile, ctx, egg)
	if not ok then
		return false, err, nil
	end
	local total = egg.price * count
	if egg.currency == "coins" then
		if not Actions.spend(profile, ctx, "coins", total) then
			return false, "Nicht genug Münzen", nil
		end
	elseif egg.currency == "tokens" then
		local ev = profile.events[egg.event]
		if not ev or (ev.tokens or 0) < total then
			return false, "Nicht genug Event-Tokens", nil
		end
		ev.tokens -= total
		ctx.dirty("events")
	else
		return false, "Ungültige Währung", nil
	end
	Actions.addEggs(profile, ctx, eggId, count)
	profile.selectedEgg = eggId
	ctx.dirty("selectedEgg")
	return true, nil, { egg = eggId, count = count }
end

function EggActions.select(profile: any, ctx: Actions.Ctx, eggId: string): (boolean, string?)
	local egg = Eggs.ById[eggId]
	if not egg then
		return false, "Unbekanntes Ei"
	end
	if egg.currency ~= "free" and (profile.eggs[eggId] or 0) <= 0 then
		return false, "Du hast dieses Ei nicht"
	end
	profile.selectedEgg = eggId
	ctx.dirty("selectedEgg")
	return true, nil
end

-- Gewichte inkl. Glück: Gewicht = Chance * Glück ^ luckScale (seltenere Stufen profitieren stärker).
function EggActions.weights(egg: any, luck: number): { { key: string, weight: number } }
	local entries = {}
	for _, entry in ipairs(egg.pool) do
		local a = Animals.ById[entry.animal]
		local r = Rarities.ById[a.rarity]
		local mult = math.max(1, luck) ^ r.luckScale
		table.insert(entries, { key = entry.animal, weight = entry.chance * mult })
	end
	return entries
end

-- Effektive Chancen in Prozent (für die Anzeige im Eier-Shop)
function EggActions.chances(egg: any, luck: number): { [string]: number }
	local entries = EggActions.weights(egg, luck)
	local total = 0
	for _, e in ipairs(entries) do
		total += e.weight
	end
	local out = {}
	for _, e in ipairs(entries) do
		out[e.key] = e.weight / total * 100
	end
	return out
end

function EggActions.roll(egg: any, luck: number, rng: any): string
	return rng:weighted(EggActions.weights(egg, luck))
end

-- Verbraucht ein Ei für einen Wurf. Kostenlose Eier sind unbegrenzt.
function EggActions.consume(profile: any, ctx: Actions.Ctx, eggId: string): (boolean, string?)
	local egg = Eggs.ById[eggId]
	if not egg then
		return false, "Unbekanntes Ei"
	end
	if egg.currency == "free" then
		return true, nil
	end
	local n = profile.eggs[eggId] or 0
	if n <= 0 then
		return false, "Keine Eier dieser Sorte mehr"
	end
	if n == 1 then
		profile.eggs[eggId] = nil
	else
		profile.eggs[eggId] = n - 1
	end
	ctx.dirty("eggs")
	return true, nil
end

return EggActions
