--!strict
-- Berechnet alle abgeleiteten Spielerwerte (Multiplikatoren, Glück, Einkommen, Plätze ...)
-- aus dem Profil und dem Laufzeitkontext (Gamepässe, Boosts, Event). Wird auf dem Server für
-- alle Belohnungen und auf dem Client für die Anzeige genutzt – so stimmen beide überein.

local Config = script.Parent.Parent.Config
local GameConfig = require(Config.GameConfig)
local Catapults = require(Config.Catapults)
local Buildings = require(Config.Buildings)
local Progression = require(Config.Progression)
local Monetization = require(Config.Monetization)
local Animals = require(Config.Animals)
local Worlds = require(Config.Worlds)
local Formulas = require(script.Parent.Formulas)
local Collection = require(script.Parent.Collection)

local Stats = {}

-- live: Faktoren des gerade laufenden weltweiten Wetter-/Admin-Events (nil = keins)
export type Live = { coins: number, luck: number, power: number }

export type Context = {
	passes: { [string]: boolean },
	now: number,
	eventBonus: number,
	live: Live?,
}

function Stats.context(passes: { [string]: boolean }?, now: number?, eventBonus: number?, live: Live?): Context
	return { passes = passes or {}, now = now or os.time(), eventBonus = eventBonus or 0, live = live }
end

-- Kontext ohne zeitlich begrenzte Wirkungen des Wetters (für feste Belohnungen wie Codes und Käufe)
function Stats.withoutLive(ctx: Context): Context
	return { passes = ctx.passes, now = ctx.now, eventBonus = ctx.eventBonus, live = nil }
end

function Stats.perk(profile: any, perkId: string): number
	return tonumber(profile.perks[perkId]) or 0
end

function Stats.upgradeLevel(profile: any, upgradeId: string, catapultId: string?): number
	local levels = profile.catapults.levels[catapultId or profile.catapults.equipped]
	if not levels then
		return 0
	end
	return tonumber(levels[upgradeId]) or 0
end

-- Summe aller Upgrade-Stufen eines Katapults
function Stats.upgradeTotal(profile: any, catapultId: string?): number
	local levels = profile.catapults.levels[catapultId or profile.catapults.equipped]
	local total = 0
	if type(levels) == "table" then
		for _, v in pairs(levels) do
			total += tonumber(v) or 0
		end
	end
	return total
end

-- Ausbaustufe (0 = keine) zu einer Upgrade-Summe
function Stats.upgradeTier(total: number): number
	local tier = 0
	for i, t in ipairs(Catapults.UpgradeTiers) do
		if total >= t.need then
			tier = i
		end
	end
	return tier
end

-- Gesamtwirkung eines Upgrades auf einer Stufe als Anteil (0.24 = 24 %), genau wie unten
-- verrechnet: Nachladen und Luftwiderstand sinken multiplikativ, der Rest steigt linear.
function Stats.upgradeEffect(upgradeId: string, level: number): number
	local upg = Catapults.UpgradeById[upgradeId]
	if not upg then
		return 0
	end
	if upgradeId == "reload" or upgradeId == "aero" then
		return 1 - (1 - upg.perLevel) ^ level
	end
	return level * upg.perLevel
end

function Stats.boostActive(profile: any, boostId: string, now: number): boolean
	local t = profile.boosts.active[boostId]
	return t ~= nil and t > now
end

-- Stufe eines einzigartigen Gebäudes (0 = nicht gebaut)
function Stats.buildingLevel(profile: any, buildingId: string): number
	for _, item in pairs(profile.island.items) do
		if item.kind == "building" and item.id == buildingId then
			return item.level or 1
		end
	end
	return 0
end

function Stats.highestWorldIndex(profile: any): number
	local best = 1
	for id in pairs(profile.worlds.unlocked) do
		local w = Worlds.ById[id]
		if w and w.index > best then
			best = w.index
		end
	end
	return best
end

function Stats.charm(profile: any): number
	local total = 0
	for _, item in pairs(profile.island.items) do
		if item.kind == "decoration" then
			local d = Buildings.DecorationById[item.id]
			if d then
				total += d.charm
			end
		end
	end
	total += 3 * Stats.buildingLevel(profile, "guesthouse")
	return total
end

function Stats.charmBonus(profile: any): number
	return math.min(Buildings.MaxCharmBonus, Stats.charm(profile) * Buildings.CharmIncomeBonus)
end

-- Summe der Wurfkraft (in %) aller ausgerüsteten Tiere
function Stats.equippedPower(profile: any): number
	local sum = 0
	for _, pet in pairs(profile.pets) do
		if pet.equipped then
			local a = Animals.ById[pet.id]
			if a then
				sum += Formulas.petPower(a.power, pet.evo or 0)
			end
		end
	end
	return sum
end

local function rebirthMult(profile: any): number
	return 1 + profile.rebirths * Progression.Rebirth.CoinBonusPerRebirth
end

-- Gemeinsame Münz-Multiplikatoren (Gamepässe, Boosts, Events, Rebirth, Perk, Lexikon)
local function globalCoinMult(profile: any, ctx: Context): number
	local m = rebirthMult(profile)
	m *= 1 + Stats.perk(profile, "coins") * Progression.PerkById.coins.perLevel
	m *= 1 + Collection.bonus(profile) -- komplett gesammelte Welten im Tierlexikon
	if ctx.passes.doubleCoins then
		m *= 1 + Monetization.Effects.doubleCoins
	end
	if ctx.passes.vip then
		m *= 1 + Monetization.Effects.vipCoins
	end
	if Stats.boostActive(profile, "coins", ctx.now) then
		m *= Progression.BoostById.coins.multiplier
	end
	m *= 1 + ctx.eventBonus
	if ctx.live then
		m *= ctx.live.coins
	end
	return m
end

function Stats.throwCoinMultiplier(profile: any, ctx: Context): number
	local m = globalCoinMult(profile, ctx)
	m *= 1 + Stats.upgradeLevel(profile, "coins") * Catapults.UpgradeById.coins.perLevel
	m *= 1 + 0.06 * Stats.buildingLevel(profile, "lighthouse")
	m *= 1 + Stats.equippedPower(profile) / 100
	return m
end

function Stats.incomeMultiplier(profile: any, ctx: Context): number
	local m = globalCoinMult(profile, ctx)
	m *= 1 + 0.10 * Stats.buildingLevel(profile, "feed")
	m *= 1 + Stats.charmBonus(profile)
	return m
end

-- Basisglück ohne Distanzbonus
function Stats.luck(profile: any, ctx: Context): number
	local l = 1
	l += Stats.upgradeLevel(profile, "luck") * Catapults.UpgradeById.luck.perLevel
	l += Stats.perk(profile, "luck") * Progression.PerkById.luck.perLevel
	l += 0.05 * Stats.buildingLevel(profile, "lab")
	if ctx.passes.superLuck then
		l += Monetization.Effects.superLuck
	end
	if Stats.boostActive(profile, "luck", ctx.now) then
		l *= Progression.BoostById.luck.multiplier
	end
	if ctx.live then
		l *= ctx.live.luck
	end
	return l
end

function Stats.launchSpeed(profile: any, ctx: Context): number
	local cat = Catapults.ById[profile.catapults.equipped] or Catapults.ById[Catapults.Default]
	local s = cat.speed
	s *= 1 + Stats.upgradeLevel(profile, "power") * Catapults.UpgradeById.power.perLevel
	s *= 1 + Stats.perk(profile, "power") * Progression.PerkById.power.perLevel
	if Stats.boostActive(profile, "power", ctx.now) then
		s *= Progression.BoostById.power.multiplier
	end
	if ctx.live then
		s *= ctx.live.power
	end
	return s
end

function Stats.drag(profile: any, eggAero: number): number
	local d = GameConfig.Throw.LinearDrag
	d *= (1 - Catapults.UpgradeById.aero.perLevel) ^ Stats.upgradeLevel(profile, "aero")
	return d / math.max(0.5, eggAero)
end

function Stats.reload(profile: any, ctx: Context): number
	local r = GameConfig.Throw.BaseReload
	r *= (1 - Catapults.UpgradeById.reload.perLevel) ^ Stats.upgradeLevel(profile, "reload")
	r *= 1 - Stats.perk(profile, "reload") * Progression.PerkById.reload.perLevel
	if ctx.passes.fastReload then
		r *= 1 - Monetization.Effects.fastReload
	end
	return math.max(GameConfig.Throw.MinReload, r)
end

function Stats.petSlots(profile: any, ctx: Context): number
	local s = GameConfig.Pets.BaseSlots
	s += 15 * Stats.buildingLevel(profile, "shelter")
	s += Stats.perk(profile, "slots") * Progression.PerkById.slots.perLevel
	if ctx.passes.petStorage then
		s += Monetization.Effects.petStorage
	end
	return math.min(GameConfig.Pets.MaxSlots, s)
end

function Stats.equipSlots(profile: any, ctx: Context): number
	local s = GameConfig.Pets.BaseEquip + Stats.perk(profile, "equip")
	if ctx.passes.extraEquip then
		s += Monetization.Effects.extraEquip
	end
	return math.min(GameConfig.Pets.MaxEquip, s)
end

function Stats.petCount(profile: any): number
	local n = 0
	for _ in pairs(profile.pets) do
		n += 1
	end
	return n
end

function Stats.equippedCount(profile: any): number
	local n = 0
	for _, p in pairs(profile.pets) do
		if p.equipped then
			n += 1
		end
	end
	return n
end

-- Station-Item-ID -> Tier-UID
function Stats.stationOccupants(profile: any): { [string]: string }
	local map = {}
	for uid, pet in pairs(profile.pets) do
		if pet.station then
			map[pet.station] = uid
		end
	end
	return map
end

-- Rohes Einkommen pro Sekunde (ohne globale Multiplikatoren)
function Stats.rawIncome(profile: any): number
	local sum = 0
	for _, pet in pairs(profile.pets) do
		if pet.station then
			local item = profile.island.items[pet.station]
			local a = Animals.ById[pet.id]
			if item and a then
				sum += Formulas.petIncome(a.income, pet.evo or 0, item.level or 1)
			end
		end
	end
	return sum
end

function Stats.incomePerSecond(profile: any, ctx: Context): number
	return Stats.rawIncome(profile) * Stats.incomeMultiplier(profile, ctx)
end

function Stats.offlineHours(profile: any, ctx: Context): number
	local h = GameConfig.Offline.BaseHours + 2 * Stats.buildingLevel(profile, "bank")
	if ctx.passes.offlinePro then
		h += Monetization.Effects.offlineProHours
	end
	return math.min(24, h)
end

function Stats.offlineRate(profile: any, ctx: Context): number
	if ctx.passes.offlinePro then
		return 1
	end
	local r = GameConfig.Offline.BaseRate + 0.03 * Stats.buildingLevel(profile, "bank")
	r += Stats.perk(profile, "offline") * Progression.PerkById.offline.perLevel
	return math.min(1, r)
end

function Stats.stationCount(profile: any): number
	local n = 0
	for _, item in pairs(profile.island.items) do
		if item.kind == "building" and item.id == "station" then
			n += 1
		end
	end
	return n
end

function Stats.decorationCount(profile: any): number
	local n = 0
	for _, item in pairs(profile.island.items) do
		if item.kind == "decoration" then
			n += 1
		end
	end
	return n
end

-- Zusammenfassung für die Anzeige
function Stats.summary(profile: any, ctx: Context): { [string]: number }
	return {
		throwCoinMultiplier = Stats.throwCoinMultiplier(profile, ctx),
		incomeMultiplier = Stats.incomeMultiplier(profile, ctx),
		incomePerSecond = Stats.incomePerSecond(profile, ctx),
		luck = Stats.luck(profile, ctx),
		launchSpeed = Stats.launchSpeed(profile, ctx),
		reload = Stats.reload(profile, ctx),
		petSlots = Stats.petSlots(profile, ctx),
		equipSlots = Stats.equipSlots(profile, ctx),
		petCount = Stats.petCount(profile),
		equippedPower = Stats.equippedPower(profile),
		charm = Stats.charm(profile),
		offlineHours = Stats.offlineHours(profile, ctx),
		offlineRate = Stats.offlineRate(profile, ctx),
	}
end

return Stats
