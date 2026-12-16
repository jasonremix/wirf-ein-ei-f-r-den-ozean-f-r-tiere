--!strict
-- Zielanzeige ("Was mache ich als Nächstes?"): wählt aus dem Profil das nächste sinnvolle Ziel
-- und liefert Text, Fortschritt und die passende Aktion. Reine Funktion – testbar.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared.Config.Worlds)
local Formulas = require(Shared.Logic.Formulas)
local Format = require(Shared.Logic.Format)
local Stats = require(Shared.Logic.Stats)
local Collection = require(Shared.Logic.Collection)

local Goals = {}

export type Goal = {
	id: string,
	text: string,
	progress: number?,
	progressText: string?,
	panel: string?,
	action: string?, -- "catapult" | "collect"
}

local function upgradeTotal(profile: any): number
	local total = 0
	for _, lv in pairs(profile.catapults.levels[profile.catapults.equipped] or {}) do
		total += lv
	end
	return total
end

local function placedPets(profile: any): number
	local n = 0
	for _, pet in pairs(profile.pets) do
		if pet.station then
			n += 1
		end
	end
	return n
end

function Goals.next(profile: any): Goal?
	if not profile then
		return nil
	end
	local st = profile.stats
	if st.throws == 0 then
		return {
			id = "firstThrow",
			text = "Wirf dein erstes Ei über den Ozean!",
			action = "catapult",
		}
	end
	if Stats.stationCount(profile) == 0 then
		return { id = "station", text = "Baue eine Tierstation auf deiner Insel", panel = "island" }
	end
	if placedPets(profile) == 0 and Stats.petCount(profile) > 0 then
		return { id = "place", text = "Setze ein Tier auf deine Station – es verdient Münzen", panel = "pets" }
	end
	if upgradeTotal(profile) == 0 and profile.rebirths == 0 then
		return { id = "upgrade", text = "Verbessere dein Katapult in der Werkstatt", panel = "upgrades" }
	end
	if (profile.island.pending or 0) >= math.max(100, profile.coins * 0.25) then
		return {
			id = "collect",
			text = "Sammle " .. Format.number(profile.island.pending) .. " 🪙 von deiner Insel ein",
			action = "collect",
		}
	end
	-- Erreichte Lexikon-Stufe wartet aufs Abholen
	for _, w in ipairs(Worlds.List) do
		local c = Collection.status(profile, w.id)
		if c.claimable then
			local gems = Collection.reward(w.id, c.nextTier :: number)
			return {
				id = "index",
				text = string.format("Tierlexikon %s: Hole +%d 💎 ab", w.icon, gems),
				progress = 1,
				progressText = string.format("%d / %d Arten", c.found, c.total),
				panel = "index",
			}
		end
	end
	-- Nächste Welt
	for _, w in ipairs(Worlds.List) do
		if not profile.worlds.unlocked[w.id] then
			local prev = Worlds.List[w.index - 1]
			local best = prev and (st.bestByWorld[prev.id] or 0) or 0
			local u = w.unlock
			if best < u.bestDistance then
				return {
					id = "world_distance",
					text = string.format(
						"Wirf %s in %s für %s %s",
						Format.distance(u.bestDistance),
						prev and prev.name or "",
						w.icon,
						w.name
					),
					progress = best / u.bestDistance,
					progressText = Format.distance(best) .. " / " .. Format.distance(u.bestDistance),
					action = "catapult",
				}
			end
			if profile.level < u.level then
				return {
					id = "world_level",
					text = string.format("Erreiche Level %d für %s %s", u.level, w.icon, w.name),
					progress = profile.level / u.level,
					progressText = string.format("Lv. %d / %d", profile.level, u.level),
				}
			end
			if profile.rebirths < u.rebirths then
				local cost = Formulas.rebirthCost(profile.rebirths)
				return {
					id = "world_rebirth",
					text = string.format("%s %s braucht %d Rebirth(s)", w.icon, w.name, u.rebirths),
					progress = profile.coins / cost,
					progressText = Format.number(profile.coins) .. " / " .. Format.number(cost) .. " 🪙",
					panel = "rebirth",
				}
			end
			return {
				id = "world_unlock",
				text = string.format("Schalte %s %s frei!", w.icon, w.name),
				progress = profile.coins / math.max(1, u.coins),
				progressText = Format.number(profile.coins) .. " / " .. Format.number(u.coins) .. " 🪙",
				panel = "worlds",
			}
		end
	end
	local cost = Formulas.rebirthCost(profile.rebirths)
	return {
		id = "rebirth",
		text = string.format("Nächster Rebirth (#%d)", profile.rebirths + 1),
		progress = profile.coins / cost,
		progressText = Format.number(profile.coins) .. " / " .. Format.number(cost) .. " 🪙",
		panel = "rebirth",
	}
end

return Goals
