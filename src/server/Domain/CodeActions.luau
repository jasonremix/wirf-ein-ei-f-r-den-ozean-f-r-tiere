--!strict
-- Codes einlösen. Rein (nur Profil + Kontext), damit vollständig in Lune testbar.
-- Jeder Code wird im Profil unter profile.codes[CODE] = Zeitpunkt vermerkt und gilt nur einmal.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Progression = require(Shared.Config.Progression)
local Actions = require(script.Parent.Actions)
local EconomyActions = require(script.Parent.EconomyActions)

local CodeActions = {}

-- Eingabe vereinheitlichen: Leerzeichen/Bindestriche weg, Großbuchstaben.
-- Gibt nil zurück, wenn die Eingabe kein gültiger Code sein kann.
function CodeActions.normalize(input: any, minLength: number, maxLength: number): string?
	if type(input) ~= "string" or #input > 64 then
		return nil
	end
	local s = string.upper((string.gsub(input, "[%s%-_]", "")))
	if #s < minLength or #s > maxLength or string.match(s, "^[A-Z0-9]+$") == nil then
		return nil
	end
	return s
end

-- Belohnungen gutschreiben; liefert eine Zusammenfassung für die Anzeige
local function grant(profile: any, ctx: Actions.Ctx, rewards: any): { [string]: any }
	local summary = { gems = 0, coins = 0, boosts = {} :: { [string]: number } }
	if (rewards.gems or 0) > 0 then
		Actions.addGems(profile, ctx, rewards.gems)
		summary.gems = rewards.gems
	end
	if (rewards.coinSeconds or 0) > 0 or (rewards.minCoins or 0) > 0 then
		local amount = Actions.coinRainAmount(profile, ctx, rewards.coinSeconds or 0, rewards.minCoins)
		Actions.addCoins(profile, ctx, amount)
		summary.coins = amount
	end
	for id, n in pairs(rewards.boosts or {}) do
		if Progression.BoostById[id] and n > 0 then
			EconomyActions.grantBoost(profile, ctx, id, n)
			summary.boosts[id] = n
		end
	end
	return summary
end

function CodeActions.redeem(profile: any, ctx: Actions.Ctx, input: any, codes: any): (boolean, string?, any)
	local code = CodeActions.normalize(input, codes.MinLength, codes.MaxLength)
	if not code then
		return false, "Bitte gib einen gültigen Code ein", nil
	end
	local def = codes.ByCode[code]
	if not def then
		return false, "Diesen Code gibt es nicht", nil
	end
	if def.expires and ctx.now >= def.expires then
		return false, "Dieser Code ist abgelaufen", nil
	end
	if profile.codes[code] then
		return false, "Du hast diesen Code schon eingelöst", nil
	end
	local summary = grant(profile, ctx, def.rewards)
	profile.codes[code] = ctx.now
	ctx.dirty("codes")
	summary.code = code
	summary.creator = def.creator
	return true, nil, summary
end

-- Lesbare Beschreibung der Belohnung ("+100 💎, 1× Glückstrank")
function CodeActions.describe(summary: any, formatNumber: (number) -> string): string
	local parts = {}
	if (summary.gems or 0) > 0 then
		table.insert(parts, "+" .. formatNumber(summary.gems) .. " 💎")
	end
	if (summary.coins or 0) > 0 then
		table.insert(parts, "+" .. formatNumber(summary.coins) .. " 🪙")
	end
	for _, b in ipairs(Progression.Boosts) do
		local n = summary.boosts and summary.boosts[b.id]
		if n then
			table.insert(parts, string.format("%d× %s %s", n, b.icon, b.name))
		end
	end
	return table.concat(parts, ", ")
end

return CodeActions
