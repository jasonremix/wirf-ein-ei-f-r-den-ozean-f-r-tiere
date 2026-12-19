--!strict
-- Tierlexikon: Welche Arten einer Welt schon gefunden wurden, welche Sammelstufen erreicht und
-- abgeholt sind und welcher dauerhafte Münzbonus daraus folgt. Rein, damit Server (Abholen) und
-- Client (Anzeige) dieselben Zahlen verwenden.

local Config = script.Parent.Parent.Config
local Animals = require(Config.Animals)
local Rarities = require(Config.Rarities)
local Worlds = require(Config.Worlds)
local Progression = require(Config.Progression)

local Collection = {}

Collection.Tiers = Progression.Collection.Tiers

local byWorld: { [string]: { Animals.Animal } } = {}

-- Arten einer Welt (oder "event"), von häufig nach selten sortiert
function Collection.animalsOf(worldId: string): { Animals.Animal }
	local cached = byWorld[worldId]
	if cached then
		return cached
	end
	local list = {}
	local position: { [string]: number } = {}
	for i, a in ipairs(Animals.List) do
		if a.world == worldId then
			table.insert(list, a)
			position[a.id] = i
		end
	end
	table.sort(list, function(a, b)
		local ra, rb = Rarities.ById[a.rarity].order, Rarities.ById[b.rarity].order
		if ra ~= rb then
			return ra < rb
		end
		return position[a.id] < position[b.id]
	end)
	byWorld[worldId] = list
	return list
end

function Collection.isDiscovered(profile: any, animalId: string): boolean
	local d = profile.discovered
	return type(d) == "table" and d[animalId] == true
end

function Collection.found(profile: any, worldId: string): (number, number)
	local list = Collection.animalsOf(worldId)
	local n = 0
	for _, a in ipairs(list) do
		if Collection.isDiscovered(profile, a.id) then
			n += 1
		end
	end
	return n, #list
end

-- Benötigte Arten für eine Stufe (aufgerundet, mindestens 1)
function Collection.need(tier: number, total: number): number
	local t = Collection.Tiers[tier]
	return math.max(1, math.ceil(t.share * total - 1e-9))
end

function Collection.claimed(profile: any, worldId: string): number
	local c = profile.collection
	local n = if type(c) == "table" then tonumber(c[worldId]) else nil
	return math.clamp(math.floor(n or 0), 0, #Collection.Tiers)
end

function Collection.reward(worldId: string, tier: number): (number, number)
	local t = Collection.Tiers[tier]
	local w = Worlds.ById[worldId]
	local scale = 1 + Progression.Collection.WorldGemScale * ((if w then w.index else 1) - 1)
	local gems = math.floor(t.gems * scale / 5 + 0.5) * 5
	return gems, t.coinBonus or 0
end

export type Status = {
	world: string,
	found: number,
	total: number,
	claimed: number, -- abgeholte Stufen
	reached: number, -- erreichte Stufen
	nextTier: number?, -- nächste noch nicht abgeholte Stufe
	nextNeed: number?, -- dafür benötigte Arten
	claimable: boolean,
}

function Collection.status(profile: any, worldId: string): Status
	local found, total = Collection.found(profile, worldId)
	local claimed = Collection.claimed(profile, worldId)
	local reached = 0
	for tier = 1, #Collection.Tiers do
		if total > 0 and found >= Collection.need(tier, total) then
			reached = tier
		end
	end
	local nextTier = if claimed < #Collection.Tiers then claimed + 1 else nil
	return {
		world = worldId,
		found = found,
		total = total,
		claimed = claimed,
		reached = reached,
		nextTier = nextTier,
		nextNeed = if nextTier and total > 0 then Collection.need(nextTier, total) else nil,
		claimable = nextTier ~= nil and reached >= nextTier,
	}
end

-- Dauerhafter Münzbonus aus abgeholten Stufen (Summe, z. B. 0.1 = +10 %)
function Collection.bonus(profile: any): number
	local c = profile.collection
	if type(c) ~= "table" then
		return 0
	end
	local sum = 0
	for _, w in ipairs(Worlds.List) do
		for tier = 1, Collection.claimed(profile, w.id) do
			local _, bonus = Collection.reward(w.id, tier)
			sum += bonus
		end
	end
	return sum
end

-- Anzahl Welten mit abholbarer Belohnung (für Abzeichen)
function Collection.claimableCount(profile: any): number
	local n = 0
	for _, w in ipairs(Worlds.List) do
		if Collection.status(profile, w.id).claimable then
			n += 1
		end
	end
	return n
end

return Collection
