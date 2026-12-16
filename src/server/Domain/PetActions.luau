--!strict
-- Tierinventar: Hinzufügen, Ausrüsten, Sperren, Löschen, Evolution, Platzierung auf Stationen,
-- Belohnungen des Tierlexikons.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Animals = require(Shared.Config.Animals)
local Rarities = require(Shared.Config.Rarities)
local Progression = require(Shared.Config.Progression)
local GameConfig = require(Shared.Config.GameConfig)
local Formulas = require(Shared.Logic.Formulas)
local Stats = require(Shared.Logic.Stats)
local Collection = require(Shared.Logic.Collection)
local Worlds = require(Shared.Config.Worlds)
local Actions = require(script.Parent.Actions)

local PetActions = {}

-- Fügt ein Tier hinzu. Gibt uid zurück oder nil + Grund (Inventar voll).
function PetActions.give(profile: any, ctx: Actions.Ctx, animalId: string, evo: number?): (string?, string?)
	if not Animals.ById[animalId] then
		return nil, "Unbekanntes Tier"
	end
	if Stats.petCount(profile) >= Stats.petSlots(profile, Actions.stats(ctx)) then
		return nil, "Dein Tierinventar ist voll!"
	end
	local uid = Actions.newPetUid(profile, ctx)
	profile.pets[uid] = { id = animalId, evo = evo or 0, locked = false, equipped = false, t = ctx.now }
	ctx.dirty("pets")
	if not profile.discovered[animalId] then
		profile.discovered[animalId] = true
		ctx.dirty("discovered")
	end
	ctx.dirty("petCounter")
	return uid, nil
end

local function getPet(profile: any, uid: any): any
	if type(uid) ~= "string" then
		return nil
	end
	return profile.pets[uid]
end

function PetActions.equip(profile: any, ctx: Actions.Ctx, uid: string): (boolean, string?)
	local pet = getPet(profile, uid)
	if not pet then
		return false, "Tier nicht gefunden"
	end
	if pet.equipped then
		return true, nil
	end
	if Stats.equippedCount(profile) >= Stats.equipSlots(profile, Actions.stats(ctx)) then
		return false, "Alle Ausrüstungsplätze sind belegt"
	end
	pet.station = nil
	pet.equipped = true
	ctx.dirty("pets")
	return true, nil
end

function PetActions.unequip(profile: any, ctx: Actions.Ctx, uid: string): (boolean, string?)
	local pet = getPet(profile, uid)
	if not pet then
		return false, "Tier nicht gefunden"
	end
	pet.equipped = false
	ctx.dirty("pets")
	return true, nil
end

function PetActions.unequipAll(profile: any, ctx: Actions.Ctx): (boolean, string?)
	for _, pet in pairs(profile.pets) do
		pet.equipped = false
	end
	ctx.dirty("pets")
	return true, nil
end

-- Rüstet die Tiere mit der höchsten Wurfkraft aus (platzierte Tiere bleiben auf ihren Stationen)
function PetActions.equipBest(profile: any, ctx: Actions.Ctx): (boolean, string?)
	local candidates = {}
	for uid, pet in pairs(profile.pets) do
		pet.equipped = false
		if not pet.station then
			local a = Animals.ById[pet.id]
			if a then
				table.insert(candidates, { uid = uid, power = Formulas.petPower(a.power, pet.evo or 0) })
			end
		end
	end
	table.sort(candidates, function(x, y)
		if x.power == y.power then
			return x.uid < y.uid
		end
		return x.power > y.power
	end)
	local slots = Stats.equipSlots(profile, Actions.stats(ctx))
	for i = 1, math.min(slots, #candidates) do
		profile.pets[candidates[i].uid].equipped = true
	end
	ctx.dirty("pets")
	return true, nil
end

function PetActions.setLocked(profile: any, ctx: Actions.Ctx, uid: string, locked: boolean): (boolean, string?)
	local pet = getPet(profile, uid)
	if not pet then
		return false, "Tier nicht gefunden"
	end
	pet.locked = locked == true
	ctx.dirty("pets")
	return true, nil
end

-- Löscht Tiere (nicht gesperrt). Gibt eine kleine Münzvergütung.
function PetActions.delete(profile: any, ctx: Actions.Ctx, uids: { string }): (boolean, string?, any)
	if type(uids) ~= "table" or #uids == 0 then
		return false, "Keine Tiere ausgewählt", nil
	end
	local refund = 0
	local removed = 0
	local seen = {}
	for _, uid in ipairs(uids) do
		local pet = getPet(profile, uid)
		if pet and not pet.locked and not seen[uid] then
			seen[uid] = true
			local a = Animals.ById[pet.id]
			if a then
				refund += Formulas.petIncome(a.income, pet.evo or 0, 1) * 20
			end
			profile.pets[uid] = nil
			removed += 1
		end
	end
	if removed == 0 then
		return false, "Gesperrte Tiere können nicht gelöscht werden", nil
	end
	ctx.dirty("pets")
	Actions.addCoins(profile, ctx, math.floor(refund))
	return true, nil, { removed = removed, refund = math.floor(refund) }
end

-- Evolution: EvolveCount gleiche Tiere (gleiche Art und Stufe) werden zu einem Tier der nächsten Stufe.
-- Das ausgewählte Tier bleibt erhalten (inkl. Ausrüstung/Station), die übrigen werden verbraucht.
function PetActions.evolve(profile: any, ctx: Actions.Ctx, uid: string): (boolean, string?, any)
	local pet = getPet(profile, uid)
	if not pet then
		return false, "Tier nicht gefunden", nil
	end
	local evo = pet.evo or 0
	if evo >= Progression.MaxEvo then
		return false, "Dieses Tier hat bereits die höchste Stufe", nil
	end
	local need = GameConfig.Pets.EvolveCount - 1
	local others = {}
	for otherUid, other in pairs(profile.pets) do
		if otherUid ~= uid and other.id == pet.id and (other.evo or 0) == evo and not other.locked then
			-- bevorzugt nicht ausgerüstete, nicht platzierte Tiere verbrauchen
			local busy = (other.equipped or other.station) and 1 or 0
			table.insert(others, { uid = otherUid, busy = busy })
		end
	end
	if #others < need then
		return false, string.format("Du brauchst %d gleiche Tiere (nicht gesperrt)", GameConfig.Pets.EvolveCount), nil
	end
	table.sort(others, function(a, b)
		if a.busy == b.busy then
			return a.uid < b.uid
		end
		return a.busy < b.busy
	end)
	for i = 1, need do
		profile.pets[others[i].uid] = nil
	end
	pet.evo = evo + 1
	profile.stats.evolutions += 1
	ctx.dirty("pets")
	ctx.dirty("stats")
	return true, nil, { uid = uid, evo = pet.evo, consumed = need }
end

-- Tier auf eine Station setzen. Ein vorhandenes Tier auf der Station wird zurück ins Inventar gelegt.
function PetActions.place(profile: any, ctx: Actions.Ctx, uid: string, stationId: string): (boolean, string?)
	local pet = getPet(profile, uid)
	if not pet then
		return false, "Tier nicht gefunden"
	end
	if type(stationId) ~= "string" then
		return false, "Ungültige Station"
	end
	local item = profile.island.items[stationId]
	if not item or item.kind ~= "building" or item.id ~= "station" then
		return false, "Station nicht gefunden"
	end
	for _, other in pairs(profile.pets) do
		if other.station == stationId then
			other.station = nil
		end
	end
	pet.equipped = false
	pet.station = stationId
	ctx.dirty("pets")
	return true, nil
end

function PetActions.unplace(profile: any, ctx: Actions.Ctx, uid: string): (boolean, string?)
	local pet = getPet(profile, uid)
	if not pet then
		return false, "Tier nicht gefunden"
	end
	pet.station = nil
	ctx.dirty("pets")
	return true, nil
end

-- Füllt leere Stationen automatisch mit den einkommensstärksten freien Tieren
function PetActions.fillStations(profile: any, ctx: Actions.Ctx): (boolean, string?, any)
	local occupied = Stats.stationOccupants(profile)
	local empty = {}
	for itemId, item in pairs(profile.island.items) do
		if item.kind == "building" and item.id == "station" and not occupied[itemId] then
			table.insert(empty, itemId)
		end
	end
	table.sort(empty, function(a, b)
		local la, lb = profile.island.items[a].level or 1, profile.island.items[b].level or 1
		if la == lb then
			return a < b
		end
		return la > lb
	end)
	local free = {}
	for uid, pet in pairs(profile.pets) do
		if not pet.station and not pet.equipped then
			local a = Animals.ById[pet.id]
			if a then
				table.insert(free, { uid = uid, income = Formulas.petIncome(a.income, pet.evo or 0, 1) })
			end
		end
	end
	table.sort(free, function(a, b)
		if a.income == b.income then
			return a.uid < b.uid
		end
		return a.income > b.income
	end)
	local placed = 0
	for i = 1, math.min(#empty, #free) do
		profile.pets[free[i].uid].station = empty[i]
		placed += 1
	end
	if placed > 0 then
		ctx.dirty("pets")
	end
	return true, nil, { placed = placed }
end

function PetActions.setAutoDelete(
	profile: any,
	ctx: Actions.Ctx,
	rarityId: string,
	enabled: boolean
): (boolean, string?)
	local r = Rarities.ById[rarityId]
	if not r then
		return false, "Unbekannte Seltenheit"
	end
	if r.order > 4 then
		return false, "Nur bis Episch möglich"
	end
	profile.autoDelete[rarityId] = if enabled then true else nil
	ctx.dirty("autoDelete")
	return true, nil
end

------------------------------------------------------------------------------------------
-- Tierlexikon
------------------------------------------------------------------------------------------
-- Holt die nächste erreichte Sammelstufe einer Welt ab (Gems, ab der letzten Stufe dauerhafter Münzbonus).
function PetActions.claimCollection(profile: any, ctx: Actions.Ctx, worldId: string): (boolean, string?, any)
	if type(worldId) ~= "string" or not Worlds.ById[worldId] then
		return false, "Unbekannte Welt", nil
	end
	local st = Collection.status(profile, worldId)
	if not st.nextTier then
		return false, "Alle Belohnungen dieser Welt sind schon abgeholt", nil
	end
	if not st.claimable then
		return false, string.format("Finde erst %d von %d Tierarten", st.nextNeed or st.total, st.total), nil
	end
	local tier = st.nextTier :: number
	local gems, coinBonus = Collection.reward(worldId, tier)
	profile.collection[worldId] = tier
	ctx.dirty("collection")
	Actions.addGems(profile, ctx, gems)
	return true,
		nil,
		{ world = worldId, tier = tier, gems = gems, coinBonus = coinBonus, found = st.found, total = st.total }
end

return PetActions
