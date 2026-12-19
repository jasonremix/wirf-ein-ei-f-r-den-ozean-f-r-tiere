--!strict
-- Gemeinsame Hilfsfunktionen für alle Domänen-Aktionen.
-- Domänenmodule sind REIN: Sie arbeiten nur auf Profil-Tabellen und einem Kontext
-- und liefern (ok, fehlertext, daten) zurück. Dadurch sind sie vollständig in Lune testbar.
-- Jede Aktion ruft ctx.dirty(key) für jeden geänderten Top-Level-Schlüssel auf.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Formulas = require(Shared.Logic.Formulas)
local Stats = require(Shared.Logic.Stats)

local Actions = {}

export type Ctx = {
	now: number,
	passes: { [string]: boolean },
	eventBonus: number,
	activeEvent: string?,
	rng: any,
	dirty: (key: string) -> (),
	newPetId: (() -> string)?,
	userId: number?,
	live: Stats.Live?, -- Faktoren des weltweiten Wetter-/Admin-Events
}

function Actions.stats(ctx: Ctx)
	return Stats.context(ctx.passes, ctx.now, ctx.eventBonus, ctx.live)
end

-- Münzpaket im Wert von `seconds` Sekunden Einkommen plus Wurfwert, mindestens minCoins.
-- Ohne Wetter-Faktoren, damit gekaufte oder geschenkte Pakete immer gleich viel wert sind.
function Actions.coinRainAmount(profile: any, ctx: Ctx, seconds: number, minCoins: number?): number
	local sctx = Stats.withoutLive(Actions.stats(ctx))
	local perSecond = Stats.incomePerSecond(profile, sctx)
	local throwValue = (profile.stats.bestDistance or 0) * 10
	return math.max(minCoins or 0, math.floor((perSecond + throwValue / 60) * seconds))
end

function Actions.canAfford(profile: any, currency: string, amount: number): boolean
	if amount ~= amount or amount < 0 or amount == math.huge then
		return false
	end
	if currency == "coins" then
		return profile.coins >= amount
	elseif currency == "gems" then
		return profile.gems >= amount
	elseif currency == "rebirthPoints" then
		return profile.rebirthPoints >= amount
	end
	return false
end

-- Zieht einen Betrag ab. Gibt false zurück, wenn nicht genug vorhanden ist (dann ändert sich nichts).
function Actions.spend(profile: any, ctx: Ctx, currency: string, amount: number): boolean
	if not Actions.canAfford(profile, currency, amount) then
		return false
	end
	profile[currency] -= amount
	ctx.dirty(currency)
	return true
end

function Actions.addCoins(profile: any, ctx: Ctx, amount: number)
	amount = Formulas.finite(amount)
	if amount <= 0 then
		return
	end
	profile.coins += amount
	profile.totalCoins += amount
	ctx.dirty("coins")
	ctx.dirty("totalCoins")
end

function Actions.addGems(profile: any, ctx: Ctx, amount: number)
	amount = math.floor(Formulas.finite(amount))
	if amount <= 0 then
		return
	end
	profile.gems += amount
	profile.stats.gemsEarned += amount
	ctx.dirty("gems")
	ctx.dirty("stats")
end

function Actions.addEggs(profile: any, ctx: Ctx, eggId: string, count: number)
	profile.eggs[eggId] = (profile.eggs[eggId] or 0) + count
	ctx.dirty("eggs")
end

-- XP vergeben; gibt die Anzahl der Levelaufstiege und erhaltene Gems zurück
function Actions.addXp(profile: any, ctx: Ctx, amount: number): (number, number)
	local GameConfig = require(Shared.Config.GameConfig)
	profile.xp += math.max(0, math.floor(amount))
	local ups, gems = 0, 0
	while profile.level < GameConfig.Level.MaxLevel and profile.xp >= Formulas.xpForLevel(profile.level) do
		profile.xp -= Formulas.xpForLevel(profile.level)
		profile.level += 1
		ups += 1
		gems += Formulas.levelUpGems(profile.level)
	end
	if profile.level >= GameConfig.Level.MaxLevel then
		profile.xp = 0
	end
	if gems > 0 then
		Actions.addGems(profile, ctx, gems)
	end
	ctx.dirty("xp")
	ctx.dirty("level")
	return ups, gems
end

-- Neue, im Profil eindeutige Tier-ID (kurz, base36)
function Actions.newPetUid(profile: any, ctx: Ctx): string
	if ctx.newPetId then
		return ctx.newPetId()
	end
	profile.petCounter += 1
	local n = profile.petCounter
	local digits = "0123456789abcdefghijklmnopqrstuvwxyz"
	local s = ""
	repeat
		local d = n % 36
		s = string.sub(digits, d + 1, d + 1) .. s
		n = math.floor(n / 36)
	until n == 0
	local uid = "p" .. s
	while profile.pets[uid] do
		uid ..= "x"
	end
	return uid
end

function Actions.newItemId(profile: any): string
	profile.island.itemCounter += 1
	return "i" .. tostring(profile.island.itemCounter)
end

return Actions
