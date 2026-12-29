--!strict
-- Einlösbare Codes. Diese Datei liegt bewusst NUR auf dem Server (ServerScriptService), damit
-- niemand noch nicht veröffentlichte Codes aus dem Spiel auslesen kann.
--
-- Neuen Code hinzufügen: Eintrag ergänzen und das Spiel neu veröffentlichen.
--   code      – nur A–Z und 0–9, 3 bis 24 Zeichen; Groß-/Kleinschreibung spielt beim Eingeben keine Rolle
--   rewards   – gems: Anzahl Gems
--               coinSeconds: Münzen im Wert von so vielen Sekunden Einkommen (+ Wurfwert),
--               minCoins: mindestens so viele Münzen
--               boosts: Tränke { coins = n, luck = n, power = n } (landen im Trank-Inventar)
--   expires   – optional: Unix-Zeit (UTC), ab der der Code nicht mehr gilt
--   creator   – optional: Name eines Content Creators (wird beim Einlösen genannt)
--
-- Jeder Code kann pro Spieler genau einmal eingelöst werden (im Profil gespeichert).

local Progression = require(game:GetService("ReplicatedStorage").Shared.Config.Progression)

export type Rewards = {
	gems: number?,
	coinSeconds: number?,
	minCoins: number?,
	boosts: { [string]: number }?,
}

export type Code = {
	code: string,
	rewards: Rewards,
	expires: number?,
	creator: string?,
}

local list: { Code } = {
	{ code = "WILLKOMMEN", rewards = { gems = 100, boosts = { luck = 1 } } },
	{ code = "EIERREGEN", rewards = { gems = 50, coinSeconds = 600, minCoins = 1000 } },
	{ code = "OZEAN", rewards = { boosts = { coins = 2, power = 1 } } },
	{ code = "GALAXIE", rewards = { gems = 75, boosts = { luck = 2 } } },
	-- endet mit dem Winterzauber-Fest (08.01.2027 00:00 UTC)
	{ code = "WINTER2026", rewards = { gems = 150, boosts = { luck = 2 } }, expires = 1799366400 },
	-- endet mit dem Silvester-Feuerwerk (04.01.2027 00:00 UTC)
	{ code = "SILVESTER2026", rewards = { gems = 200, boosts = { luck = 2, coins = 1 } }, expires = 1799020800 },
}

local byCode: { [string]: Code } = {}
for _, c in ipairs(list) do
	assert(string.match(c.code, "^[A-Z0-9]+$") ~= nil, "Code nur aus A–Z und 0–9: " .. c.code)
	assert(#c.code >= 3 and #c.code <= 24, "Code muss 3 bis 24 Zeichen haben: " .. c.code)
	assert(byCode[c.code] == nil, "Doppelter Code " .. c.code)
	local r = c.rewards
	assert(
		(r.gems or 0) > 0 or (r.coinSeconds or 0) > 0 or (r.minCoins or 0) > 0 or r.boosts ~= nil,
		"Code ohne Belohnung: " .. c.code
	)
	for id, n in pairs(r.boosts or {}) do
		assert(Progression.BoostById[id], "Unbekannter Trank im Code " .. c.code .. ": " .. id)
		assert(n >= 1 and n == math.floor(n), "Ungültige Trankanzahl im Code " .. c.code)
	end
	byCode[c.code] = c
end

return {
	List = list,
	ByCode = byCode,
	MinLength = 3,
	MaxLength = 24,
}
