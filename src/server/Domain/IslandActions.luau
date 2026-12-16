--!strict
-- Tycoon-Insel: Gebäude und Tierstationen kaufen, platzieren, verschieben, verbessern,
-- Dekorationen, Inselerweiterung, Einkommen einsammeln, Eier-Labor und Zugriffsrechte.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Buildings = require(Shared.Config.Buildings)
local Eggs = require(Shared.Config.Eggs)
local Worlds = require(Shared.Config.Worlds)
local Formulas = require(Shared.Logic.Formulas)
local Stats = require(Shared.Logic.Stats)
local Grid = require(Shared.Logic.Grid)
local Actions = require(script.Parent.Actions)

local IslandActions = {}

local function validRotation(r: any): number
	r = math.floor(tonumber(r) or 0)
	return r % 4
end

-- Kauft ein Gebäude (Station oder einzigartiges Gebäude) und platziert es bei (x, z).
-- Fehlt die Position, wird automatisch der erste freie Platz gewählt.
function IslandActions.buyBuilding(
	profile: any,
	ctx: Actions.Ctx,
	buildingId: string,
	x: number?,
	z: number?,
	r: number?
): (boolean, string?, any)
	local def = Buildings.ById[buildingId]
	if not def then
		return false, "Unbekanntes Gebäude", nil
	end
	local island = profile.island
	local price: number
	if def.unique then
		if Stats.buildingLevel(profile, buildingId) > 0 then
			return false, "Du besitzt dieses Gebäude bereits", nil
		end
		price = Formulas.buildingCost(buildingId, 1)
	else
		local count = Stats.stationCount(profile)
		local exp = Buildings.Expansions[island.expansion]
		if count >= exp.maxStations then
			return false, "Erweitere deine Insel für mehr Tierstationen", nil
		end
		price = Formulas.stationPrice(count)
	end
	local px, pz = x, z
	if px == nil or pz == nil then
		px, pz = Grid.findFree(island, "building", buildingId)
		if px == nil then
			return false, "Kein Platz mehr auf der Insel", nil
		end
	end
	local ok, err = Grid.canPlace(island, "building", buildingId, px :: number, pz :: number, nil)
	if not ok then
		return false, err, nil
	end
	if not Actions.spend(profile, ctx, "coins", price) then
		return false, "Nicht genug Münzen", nil
	end
	local itemId = Actions.newItemId(profile)
	island.items[itemId] = { kind = "building", id = buildingId, x = px, z = pz, r = validRotation(r), level = 1 }
	ctx.dirty("island")
	return true, nil, { itemId = itemId, price = price }
end

-- Dekoration im Shop kaufen (landet im Dekorationsinventar)
function IslandActions.buyDecoration(
	profile: any,
	ctx: Actions.Ctx,
	decoId: string,
	count: number
): (boolean, string?, any)
	local def = Buildings.DecorationById[decoId]
	if not def then
		return false, "Unbekannte Dekoration", nil
	end
	count = math.floor(tonumber(count) or 0)
	if count < 1 or count > 10 then
		return false, "Ungültige Anzahl", nil
	end
	if def.world and not profile.worlds.unlocked[def.world] then
		return false, "Schalte zuerst die passende Welt frei", nil
	end
	if not Actions.spend(profile, ctx, def.currency, def.price * count) then
		return false, if def.currency == "gems" then "Nicht genug Gems" else "Nicht genug Münzen", nil
	end
	profile.decorations[decoId] = (profile.decorations[decoId] or 0) + count
	ctx.dirty("decorations")
	return true, nil, { deco = decoId, count = count }
end

function IslandActions.placeDecoration(
	profile: any,
	ctx: Actions.Ctx,
	decoId: string,
	x: number,
	z: number,
	r: number?
): (boolean, string?, any)
	if not Buildings.DecorationById[decoId] then
		return false, "Unbekannte Dekoration", nil
	end
	if (profile.decorations[decoId] or 0) <= 0 then
		return false, "Diese Dekoration hast du nicht im Inventar", nil
	end
	if Stats.decorationCount(profile) >= Buildings.MaxDecorations then
		return false, "Maximale Anzahl an Dekorationen erreicht", nil
	end
	local ok, err = Grid.canPlace(profile.island, "decoration", decoId, x, z, nil)
	if not ok then
		return false, err, nil
	end
	profile.decorations[decoId] -= 1
	if profile.decorations[decoId] <= 0 then
		profile.decorations[decoId] = nil
	end
	local itemId = Actions.newItemId(profile)
	profile.island.items[itemId] = { kind = "decoration", id = decoId, x = x, z = z, r = validRotation(r), level = 1 }
	ctx.dirty("decorations")
	ctx.dirty("island")
	return true, nil, { itemId = itemId, left = profile.decorations[decoId] or 0 }
end

function IslandActions.move(
	profile: any,
	ctx: Actions.Ctx,
	itemId: string,
	x: number,
	z: number,
	r: number?
): (boolean, string?)
	local item = profile.island.items[itemId]
	if not item then
		return false, "Objekt nicht gefunden"
	end
	local ok, err = Grid.canPlace(profile.island, item.kind, item.id, x, z, itemId)
	if not ok then
		return false, err
	end
	item.x = x
	item.z = z
	item.r = validRotation(r)
	ctx.dirty("island")
	return true, nil
end

-- Nur Dekorationen können entfernt werden (zurück ins Inventar)
function IslandActions.remove(profile: any, ctx: Actions.Ctx, itemId: string): (boolean, string?)
	local item = profile.island.items[itemId]
	if not item then
		return false, "Objekt nicht gefunden"
	end
	if item.kind ~= "decoration" then
		return false, "Gebäude können nur verschoben werden"
	end
	profile.island.items[itemId] = nil
	profile.decorations[item.id] = (profile.decorations[item.id] or 0) + 1
	ctx.dirty("island")
	ctx.dirty("decorations")
	return true, nil
end

function IslandActions.upgradeCost(profile: any, item: any): (number?, string?)
	if item.kind ~= "building" then
		return nil, "Dekorationen können nicht verbessert werden"
	end
	local def = Buildings.ById[item.id]
	if not def then
		return nil, "Unbekanntes Gebäude"
	end
	local level = item.level or 1
	if level >= def.maxLevel then
		return nil, "Maximale Stufe erreicht"
	end
	if def.unique then
		return Formulas.buildingCost(item.id, level + 1), nil
	end
	return Formulas.stationUpgradeCost(level, Stats.highestWorldIndex(profile)), nil
end

function IslandActions.upgrade(profile: any, ctx: Actions.Ctx, itemId: string): (boolean, string?, any)
	local item = profile.island.items[itemId]
	if not item then
		return false, "Objekt nicht gefunden", nil
	end
	local cost, err = IslandActions.upgradeCost(profile, item)
	if not cost then
		return false, err, nil
	end
	if not Actions.spend(profile, ctx, "coins", cost) then
		return false, "Nicht genug Münzen", nil
	end
	item.level = (item.level or 1) + 1
	ctx.dirty("island")
	return true, nil, { level = item.level, cost = cost }
end

-- Insel vergrößern. Das Raster wächst auf jeder Seite um eine Zelle; alle Objekte
-- rücken um +1 Zelle, damit sie an derselben Weltposition bleiben.
function IslandActions.expand(profile: any, ctx: Actions.Ctx): (boolean, string?, any)
	local island = profile.island
	local nextLevel = island.expansion + 1
	local def = Buildings.Expansions[nextLevel]
	if not def then
		return false, "Deine Insel hat bereits die maximale Größe", nil
	end
	local oldCells = Grid.cells(island.expansion)
	local shift = math.floor((def.cells - oldCells) / 2)
	if not Actions.spend(profile, ctx, "coins", def.price) then
		return false, "Nicht genug Münzen", nil
	end
	island.expansion = nextLevel
	for _, item in pairs(island.items) do
		item.x += shift
		item.z += shift
	end
	ctx.dirty("island")
	return true, nil, { level = nextLevel }
end

-- Online-Einkommen ansammeln (vom Server jede Sekunde aufgerufen)
function IslandActions.accrue(profile: any, ctx: Actions.Ctx, seconds: number, autoCollect: boolean): number
	local income = Stats.incomePerSecond(profile, Actions.stats(ctx)) * seconds
	if income <= 0 then
		return 0
	end
	if autoCollect then
		Actions.addCoins(profile, ctx, income)
	else
		profile.island.pending += income
		ctx.dirty("island.pending")
	end
	return income
end

function IslandActions.collect(profile: any, ctx: Actions.Ctx): (boolean, string?, any)
	local amount = math.floor(profile.island.pending)
	if amount <= 0 then
		return false, "Noch nichts zum Einsammeln", nil
	end
	profile.island.pending -= amount
	Actions.addCoins(profile, ctx, amount)
	ctx.dirty("island")
	return true, nil, { amount = amount }
end

-- Welches Ei erzeugt das Labor? Das Labor-Ei der höchsten freigeschalteten Welt.
function IslandActions.labEgg(profile: any): string
	local idx = Stats.highestWorldIndex(profile)
	local world = Worlds.List[idx]
	for _, egg in ipairs(Eggs.ByWorld[world.id] or {}) do
		if egg.labEgg then
			return egg.id
		end
	end
	return "egg_kokos"
end

-- Labor-Fortschritt berechnen (zeitbasiert, auch offline)
function IslandActions.labTick(profile: any, ctx: Actions.Ctx): number
	local level = Stats.buildingLevel(profile, "lab")
	local lab = profile.island.lab
	if level <= 0 then
		lab.last = ctx.now
		return 0
	end
	if lab.last <= 0 then
		lab.last = ctx.now
		ctx.dirty("island")
		return 0
	end
	local interval = Formulas.labInterval(level)
	local cap = Formulas.labCapacity(level)
	if lab.stored >= cap then
		lab.last = ctx.now
		return 0
	end
	local elapsed = ctx.now - lab.last
	local produced = math.floor(elapsed / interval)
	if produced <= 0 then
		return 0
	end
	local added = math.min(produced, cap - lab.stored)
	lab.stored += added
	lab.last += produced * interval
	if lab.stored >= cap then
		lab.last = ctx.now
	end
	ctx.dirty("island")
	return added
end

function IslandActions.labCollect(profile: any, ctx: Actions.Ctx): (boolean, string?, any)
	IslandActions.labTick(profile, ctx)
	local lab = profile.island.lab
	if lab.stored <= 0 then
		return false, "Im Labor sind noch keine Eier fertig", nil
	end
	local eggId = IslandActions.labEgg(profile)
	local n = lab.stored
	lab.stored = 0
	Actions.addEggs(profile, ctx, eggId, n)
	ctx.dirty("island")
	return true, nil, { egg = eggId, count = n }
end

local ACCESS_MODES = { all = true, friends = true, none = true }

function IslandActions.setAccess(
	profile: any,
	ctx: Actions.Ctx,
	mode: string,
	friendsBuild: boolean
): (boolean, string?)
	if not ACCESS_MODES[mode] then
		return false, "Ungültiger Modus"
	end
	profile.island.access.mode = mode
	profile.island.access.friendsBuild = friendsBuild == true
	ctx.dirty("island")
	return true, nil
end

function IslandActions.setBanned(profile: any, ctx: Actions.Ctx, userId: number, banned: boolean): (boolean, string?)
	if type(userId) ~= "number" or userId <= 0 or userId ~= math.floor(userId) then
		return false, "Ungültiger Spieler"
	end
	local banList = profile.island.access.banned
	local key = tostring(userId)
	if banned then
		local n = 0
		for _ in pairs(banList) do
			n += 1
		end
		if n >= 100 then
			return false, "Sperrliste ist voll"
		end
		banList[key] = true
	else
		banList[key] = nil
	end
	ctx.dirty("island")
	return true, nil
end

-- Darf ein Besucher die Insel betreten? isFriend wird vom Service ermittelt.
function IslandActions.canVisit(ownerProfile: any, visitorUserId: number, isFriend: boolean): boolean
	local access = ownerProfile.island.access
	if access.banned[tostring(visitorUserId)] then
		return false
	end
	if access.mode == "all" then
		return true
	elseif access.mode == "friends" then
		return isFriend
	end
	return false
end

function IslandActions.canBuild(ownerProfile: any, isFriend: boolean): boolean
	return isFriend and ownerProfile.island.access.friendsBuild == true
end

return IslandActions
