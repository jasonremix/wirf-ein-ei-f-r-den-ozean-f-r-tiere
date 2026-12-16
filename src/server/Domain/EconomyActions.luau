--!strict
-- Wirtschaft & Fortschritt: Katapult-Upgrades und -Käufe, Welten, Rebirth, Rebirth-Shop,
-- Tränke, tägliche Belohnungen, Offline-Einnahmen, Kosmetik und Einstellungen.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Catapults = require(Shared.Config.Catapults)
local Worlds = require(Shared.Config.Worlds)
local Progression = require(Shared.Config.Progression)
local Cosmetics = require(Shared.Config.Cosmetics)
local Eggs = require(Shared.Config.Eggs)
local Formulas = require(Shared.Logic.Formulas)
local Stats = require(Shared.Logic.Stats)
local Actions = require(script.Parent.Actions)
local IslandActions = require(script.Parent.IslandActions)

local EconomyActions = {}

------------------------------------------------------------------------------------------
-- Katapult
------------------------------------------------------------------------------------------
function EconomyActions.buyUpgrade(profile: any, ctx: Actions.Ctx, upgradeId: string): (boolean, string?, any)
	local upg = Catapults.UpgradeById[upgradeId]
	if not upg then
		return false, "Unbekanntes Upgrade", nil
	end
	local catId = profile.catapults.equipped
	local levels = profile.catapults.levels[catId]
	if not levels then
		levels = {}
		profile.catapults.levels[catId] = levels
	end
	local level = levels[upgradeId] or 0
	if level >= upg.maxLevel then
		return false, "Maximale Stufe erreicht", nil
	end
	local cost = Formulas.upgradeCost(catId, upgradeId, level)
	if not Actions.spend(profile, ctx, "coins", cost) then
		return false, "Nicht genug Münzen", nil
	end
	levels[upgradeId] = level + 1
	ctx.dirty("catapults")
	return true, nil, { level = level + 1, cost = cost }
end

function EconomyActions.buyCatapult(profile: any, ctx: Actions.Ctx, catId: string): (boolean, string?)
	local cat = Catapults.ById[catId]
	if not cat then
		return false, "Unbekanntes Katapult"
	end
	if profile.catapults.owned[catId] then
		return false, "Du besitzt dieses Katapult bereits"
	end
	if not profile.worlds.unlocked[cat.world] then
		return false, "Schalte zuerst die Welt " .. Worlds.ById[cat.world].name .. " frei"
	end
	-- Reihenfolge: das vorherige Katapult muss besessen werden
	local prev = Catapults.List[cat.order - 1]
	if prev and not profile.catapults.owned[prev.id] then
		return false, "Kaufe zuerst " .. prev.name
	end
	if not Actions.spend(profile, ctx, "coins", cat.price) then
		return false, "Nicht genug Münzen"
	end
	profile.catapults.owned[catId] = true
	profile.catapults.equipped = catId
	ctx.dirty("catapults")
	return true, nil
end

function EconomyActions.equipCatapult(profile: any, ctx: Actions.Ctx, catId: string): (boolean, string?)
	if not profile.catapults.owned[catId] then
		return false, "Du besitzt dieses Katapult nicht"
	end
	profile.catapults.equipped = catId
	ctx.dirty("catapults")
	return true, nil
end

------------------------------------------------------------------------------------------
-- Welten
------------------------------------------------------------------------------------------
-- Prüft alle Freischaltbedingungen. Gibt eine Liste offener Bedingungen zurück.
function EconomyActions.worldRequirements(profile: any, worldId: string): (boolean, { string })
	local w = Worlds.ById[worldId]
	local missing = {}
	if not w then
		return false, { "Unbekannte Welt" }
	end
	local prev = Worlds.List[w.index - 1]
	if prev then
		if not profile.worlds.unlocked[prev.id] then
			table.insert(missing, "Schalte zuerst " .. prev.name .. " frei")
		end
		local best = profile.stats.bestByWorld[prev.id] or 0
		if best < w.unlock.bestDistance then
			table.insert(
				missing,
				string.format(
					"Bestweite in %s: %d m (aktuell %d m)",
					prev.name,
					w.unlock.bestDistance,
					math.floor(best)
				)
			)
		end
	end
	if profile.rebirths < w.unlock.rebirths then
		table.insert(missing, string.format("%d Rebirth(s) nötig", w.unlock.rebirths))
	end
	if profile.level < w.unlock.level then
		table.insert(missing, string.format("Level %d nötig", w.unlock.level))
	end
	if profile.coins < w.unlock.coins then
		table.insert(missing, "Nicht genug Münzen")
	end
	return #missing == 0, missing
end

function EconomyActions.unlockWorld(profile: any, ctx: Actions.Ctx, worldId: string): (boolean, string?)
	local w = Worlds.ById[worldId]
	if not w then
		return false, "Unbekannte Welt"
	end
	if profile.worlds.unlocked[worldId] then
		return false, "Diese Welt ist bereits freigeschaltet"
	end
	local ok, missing = EconomyActions.worldRequirements(profile, worldId)
	if not ok then
		return false, missing[1]
	end
	if not Actions.spend(profile, ctx, "coins", w.unlock.coins) then
		return false, "Nicht genug Münzen"
	end
	profile.worlds.unlocked[worldId] = true
	profile.worlds.current = worldId
	-- Das erste Katapult der neuen Welt gibt es als Willkommensgeschenk
	for _, cat in ipairs(Catapults.List) do
		if cat.world == worldId then
			if not profile.catapults.owned[cat.id] then
				profile.catapults.owned[cat.id] = true
				profile.catapults.equipped = cat.id
				ctx.dirty("catapults")
			end
			break
		end
	end
	-- Startpaket: 3 Eier der neuen Welt
	local first = (Eggs.ByWorld[worldId] or {})[1]
	if first then
		Actions.addEggs(profile, ctx, first.id, 3)
	end
	ctx.dirty("worlds")
	return true, nil
end

function EconomyActions.travel(profile: any, ctx: Actions.Ctx, worldId: string): (boolean, string?)
	if not Worlds.ById[worldId] then
		return false, "Unbekannte Welt"
	end
	if not profile.worlds.unlocked[worldId] then
		return false, "Diese Welt ist noch gesperrt"
	end
	profile.worlds.current = worldId
	ctx.dirty("worlds")
	return true, nil
end

------------------------------------------------------------------------------------------
-- Rebirth
------------------------------------------------------------------------------------------
function EconomyActions.rebirth(profile: any, ctx: Actions.Ctx): (boolean, string?, any)
	local cost = Formulas.rebirthCost(profile.rebirths)
	if profile.coins < cost then
		return false, "Nicht genug Münzen für einen Rebirth", nil
	end
	local gained = Formulas.rebirthPoints(profile.rebirths)
	-- Zurückgesetzt: Münzen, Katapult-Upgrades, normale Eier, ungesammeltes Einkommen
	profile.coins = 0
	profile.catapults.levels = {}
	for eggId in pairs(profile.eggs) do
		local egg = Eggs.ById[eggId]
		if not egg or egg.world ~= "event" then
			profile.eggs[eggId] = nil
		end
	end
	profile.selectedEgg = Eggs.DefaultEgg
	profile.island.pending = 0
	-- Erhalten: Tiere, Welten, Insel, Gems, Kosmetik
	profile.rebirths += 1
	profile.rebirthPoints += gained
	for _, key in ipairs({ "coins", "catapults", "eggs", "selectedEgg", "island", "rebirths", "rebirthPoints" }) do
		ctx.dirty(key)
	end
	return true, nil, { rebirths = profile.rebirths, points = gained }
end

function EconomyActions.buyPerk(profile: any, ctx: Actions.Ctx, perkId: string): (boolean, string?, any)
	local perk = Progression.PerkById[perkId]
	if not perk then
		return false, "Unbekannter Bonus", nil
	end
	local level = profile.perks[perkId] or 0
	if level >= perk.maxLevel then
		return false, "Maximale Stufe erreicht", nil
	end
	local cost = Formulas.perkCost(perkId, level)
	if not Actions.spend(profile, ctx, "rebirthPoints", cost) then
		return false, "Nicht genug Rebirth-Punkte", nil
	end
	profile.perks[perkId] = level + 1
	ctx.dirty("perks")
	return true, nil, { level = level + 1 }
end

------------------------------------------------------------------------------------------
-- Tränke / Boosts
------------------------------------------------------------------------------------------
function EconomyActions.buyBoost(profile: any, ctx: Actions.Ctx, boostId: string): (boolean, string?)
	local b = Progression.BoostById[boostId]
	if not b then
		return false, "Unbekannter Trank"
	end
	if not Actions.spend(profile, ctx, "gems", b.gemPrice) then
		return false, "Nicht genug Gems"
	end
	profile.boosts.inventory[boostId] = (profile.boosts.inventory[boostId] or 0) + 1
	ctx.dirty("boosts")
	return true, nil
end

function EconomyActions.grantBoost(profile: any, ctx: Actions.Ctx, boostId: string, count: number)
	profile.boosts.inventory[boostId] = (profile.boosts.inventory[boostId] or 0) + count
	ctx.dirty("boosts")
end

function EconomyActions.useBoost(profile: any, ctx: Actions.Ctx, boostId: string): (boolean, string?, any)
	local b = Progression.BoostById[boostId]
	if not b then
		return false, "Unbekannter Trank", nil
	end
	local n = profile.boosts.inventory[boostId] or 0
	if n <= 0 then
		return false, "Du hast keinen solchen Trank", nil
	end
	profile.boosts.inventory[boostId] = if n == 1 then nil else n - 1
	local current = profile.boosts.active[boostId] or 0
	local endsAt = math.max(current, ctx.now) + b.duration
	-- höchstens 4 Stunden im Voraus stapelbar
	endsAt = math.min(endsAt, ctx.now + 4 * 3600)
	profile.boosts.active[boostId] = endsAt
	ctx.dirty("boosts")
	return true, nil, { endsAt = endsAt }
end

function EconomyActions.cleanupBoosts(profile: any, ctx: Actions.Ctx)
	for id, t in pairs(profile.boosts.active) do
		if t <= ctx.now then
			profile.boosts.active[id] = nil
			ctx.dirty("boosts")
		end
	end
end

------------------------------------------------------------------------------------------
-- Tägliche Belohnungen
------------------------------------------------------------------------------------------
function EconomyActions.dailyStatus(profile: any, now: number): (boolean, number, number)
	local d = profile.daily
	local since = now - d.last
	local available = d.last == 0 or since >= GameConfig.Daily.Cooldown
	local streak = d.streak
	if d.last ~= 0 and since >= GameConfig.Daily.StreakBreak then
		streak = 0
	end
	local nextDay = (streak % #Progression.Daily) + 1
	local waitSeconds = if available then 0 else GameConfig.Daily.Cooldown - since
	return available, nextDay, waitSeconds
end

function EconomyActions.claimDaily(profile: any, ctx: Actions.Ctx): (boolean, string?, any)
	local available, day = EconomyActions.dailyStatus(profile, ctx.now)
	if not available then
		return false, "Die nächste Belohnung ist noch nicht bereit", nil
	end
	local d = profile.daily
	if d.last ~= 0 and ctx.now - d.last >= GameConfig.Daily.StreakBreak then
		d.streak = 0
	end
	local reward = Progression.Daily[day]
	local granted = { day = day, kind = reward.kind, amount = reward.amount, item = reward.item }
	if reward.kind == "coins" then
		local amount = Formulas.dailyCoins(reward.amount, Stats.highestWorldIndex(profile), profile.rebirths)
		granted.amount = amount
		Actions.addCoins(profile, ctx, amount)
	elseif reward.kind == "gems" then
		local amount = reward.amount
		if ctx.passes.vip then
			amount *= 2
		end
		granted.amount = amount
		Actions.addGems(profile, ctx, amount)
	elseif reward.kind == "eggs" then
		local eggId = IslandActions.labEgg(profile)
		granted.item = eggId
		Actions.addEggs(profile, ctx, eggId, reward.amount)
	elseif reward.kind == "boost" then
		EconomyActions.grantBoost(profile, ctx, reward.item or "luck", reward.amount)
	end
	d.streak += 1
	d.last = ctx.now
	ctx.dirty("daily")
	return true, nil, granted
end

------------------------------------------------------------------------------------------
-- Offline-Einnahmen
------------------------------------------------------------------------------------------
-- Wird beim Laden aufgerufen. Berechnet Einnahmen seit lastSeen (ohne zeitlich begrenzte Boosts).
function EconomyActions.computeOffline(profile: any, ctx: Actions.Ctx): (number, number)
	if profile.lastSeen <= 0 then
		return 0, 0
	end
	local elapsed = ctx.now - profile.lastSeen
	if elapsed < GameConfig.Offline.MinSeconds then
		return 0, 0
	end
	local offlineCtx = Actions.stats(ctx)
	offlineCtx.now = 0 -- Tränke zählen offline nicht
	offlineCtx.eventBonus = 0
	offlineCtx.live = nil -- Wetter-Events zählen offline nicht
	local capped = math.min(elapsed, Stats.offlineHours(profile, offlineCtx) * 3600)
	local amount =
		math.floor(Stats.incomePerSecond(profile, offlineCtx) * capped * Stats.offlineRate(profile, offlineCtx))
	if amount > 0 then
		profile.offline.pending += amount
		profile.offline.seconds = capped
		ctx.dirty("offline")
	end
	return amount, capped
end

function EconomyActions.claimOffline(profile: any, ctx: Actions.Ctx, double: boolean): (boolean, string?, any)
	local amount = math.floor(profile.offline.pending)
	if amount <= 0 then
		return false, "Keine Offline-Einnahmen vorhanden", nil
	end
	if double then
		if not Actions.spend(profile, ctx, "gems", GameConfig.Offline.DoubleGemCost) then
			return false, "Nicht genug Gems", nil
		end
		amount *= 2
	end
	profile.offline.pending = 0
	profile.offline.seconds = 0
	Actions.addCoins(profile, ctx, amount)
	ctx.dirty("offline")
	return true, nil, { amount = amount }
end

------------------------------------------------------------------------------------------
-- Kosmetik
------------------------------------------------------------------------------------------
function EconomyActions.cosmeticUnlocked(profile: any, ctx: Actions.Ctx, cosmeticId: string): boolean
	local c = Cosmetics.ById[cosmeticId]
	if not c then
		return false
	end
	if profile.cosmetics.owned[cosmeticId] then
		return true
	end
	if c.vipOnly then
		return ctx.passes.vip == true
	end
	if c.unlock then
		local kind, value = c.unlock.kind, c.unlock.value
		if kind == "level" then
			return profile.level >= value
		elseif kind == "throws" then
			return profile.stats.throws >= value
		elseif kind == "bestDistance" then
			return profile.stats.bestDistance >= value
		elseif kind == "hatched" then
			return profile.stats.hatched >= value
		elseif kind == "rebirths" then
			return profile.rebirths >= value
		elseif kind == "trades" then
			return profile.stats.trades >= value
		end
	end
	return false
end

function EconomyActions.buyCosmetic(profile: any, ctx: Actions.Ctx, cosmeticId: string): (boolean, string?)
	local c = Cosmetics.ById[cosmeticId]
	if not c then
		return false, "Unbekannter Gegenstand"
	end
	if EconomyActions.cosmeticUnlocked(profile, ctx, cosmeticId) then
		return false, "Bereits freigeschaltet"
	end
	if not c.price then
		return false, "Dieser Gegenstand kann nicht gekauft werden"
	end
	if c.event and ctx.activeEvent ~= c.event then
		return false, "Nur während des Events erhältlich"
	end
	if not Actions.spend(profile, ctx, "gems", c.price) then
		return false, "Nicht genug Gems"
	end
	profile.cosmetics.owned[cosmeticId] = true
	ctx.dirty("cosmetics")
	return true, nil
end

function EconomyActions.equipCosmetic(profile: any, ctx: Actions.Ctx, cosmeticId: string): (boolean, string?)
	local c = Cosmetics.ById[cosmeticId]
	if not c then
		return false, "Unbekannter Gegenstand"
	end
	if not EconomyActions.cosmeticUnlocked(profile, ctx, cosmeticId) then
		return false, "Noch nicht freigeschaltet"
	end
	profile.cosmetics.equipped[c.slot] = cosmeticId
	ctx.dirty("cosmetics")
	return true, nil
end

------------------------------------------------------------------------------------------
-- Einstellungen
------------------------------------------------------------------------------------------
local SETTING_TYPES = {
	music = "boolean",
	sfx = "boolean",
	lowGraphics = "boolean",
	showOtherPets = "boolean",
	trajectory = "boolean",
	autoThrow = "boolean",
	followCam = "boolean",
	showHints = "boolean",
	musicVolume = "number",
	sfxVolume = "number",
}

function EconomyActions.setSetting(profile: any, ctx: Actions.Ctx, key: string, value: any): (boolean, string?)
	local expected = SETTING_TYPES[key]
	if not expected or type(value) ~= expected then
		return false, "Ungültige Einstellung"
	end
	if expected == "number" then
		if value ~= value then
			return false, "Ungültiger Wert"
		end
		value = math.clamp(value, 0, 1)
	end
	if key == "autoThrow" and value == true and not ctx.passes.autoThrow then
		return false, "Dafür brauchst du den Gamepass Auto-Wurf"
	end
	profile.settings[key] = value
	ctx.dirty("settings")
	return true, nil
end

return EconomyActions
