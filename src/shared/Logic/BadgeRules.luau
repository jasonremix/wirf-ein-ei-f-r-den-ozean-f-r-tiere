--!strict
-- Bedingungen der Roblox-Abzeichen, rein aus dem Spielerprofil gelesen: Der Server vergibt damit
-- (BadgeAwardService), das Abzeichen-Fenster zeigt damit den Fortschritt an.

local Config = script.Parent.Parent.Config
local Animals = require(Config.Animals)
local Rarities = require(Config.Rarities)
local Badges = require(Config.Badges)
local Format = require(script.Parent.Format)

local BadgeRules = {}

local function num(v: any): number
	local n = tonumber(v)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return 0
	end
	return n
end

-- Höchste Seltenheitsstufe (Rarities.order) unter den entdeckten Arten, 0 = noch keine
function BadgeRules.bestRarity(profile: any): number
	local d = profile.discovered
	if type(d) ~= "table" then
		return 0
	end
	local best = 0
	for id, seen in pairs(d) do
		local a = if seen == true then Animals.ById[id] else nil
		if a then
			local r = Rarities.ById[a.rarity]
			if r and r.order > best then
				best = r.order
			end
		end
	end
	return best
end

-- Anzahl entdeckter Tierarten (wie im Tierlexikon)
function BadgeRules.species(profile: any): number
	local d = profile.discovered
	if type(d) ~= "table" then
		return 0
	end
	local n = 0
	for id, seen in pairs(d) do
		if seen == true and Animals.ById[id] then
			n += 1
		end
	end
	return n
end

-- Aktueller Wert und Ziel eines Abzeichens
function BadgeRules.progress(badge: Badges.Badge, profile: any): (number, number)
	local rule = badge.rule
	local stats = if type(profile.stats) == "table" then profile.stats else {}
	local value = 0
	if rule.kind == "joined" then
		value = 1 -- ein geladener Spielstand heißt: Der Spieler ist da
	elseif rule.kind == "throws" then
		value = num(stats.throws)
	elseif rule.kind == "distance" then
		value = num(stats.bestDistance)
	elseif rule.kind == "rarity" then
		value = BadgeRules.bestRarity(profile)
	elseif rule.kind == "species" then
		value = BadgeRules.species(profile)
	elseif rule.kind == "rebirths" then
		value = num(profile.rebirths)
	end
	return value, rule.min
end

function BadgeRules.met(badge: Badges.Badge, profile: any): boolean
	local value, need = BadgeRules.progress(badge, profile)
	return value >= need
end

-- Hat das Profil das Abzeichen schon (auf Roblox vergeben und gemerkt)?
function BadgeRules.owned(profile: any, key: string): boolean
	local b = profile.badges
	return type(b) == "table" and b[key] == true
end

-- Abzeichen, deren Bedingung erfüllt ist, die das Profil aber noch nicht hat
function BadgeRules.due(profile: any): { Badges.Badge }
	local out = {}
	for _, badge in ipairs(Badges.List) do
		if not BadgeRules.owned(profile, badge.key) and BadgeRules.met(badge, profile) then
			table.insert(out, badge)
		end
	end
	return out
end

-- Anteil 0..1 für Fortschrittsbalken
function BadgeRules.fraction(badge: Badges.Badge, profile: any): number
	local value, need = BadgeRules.progress(badge, profile)
	return math.clamp(value / math.max(need, 1), 0, 1)
end

local function rarityName(order: number): string
	for _, r in ipairs(Rarities.List) do
		if r.order == order then
			return r.name
		end
	end
	return "?"
end

-- Fortschritt als Text, z. B. "412,3 m / 1,00 km" oder "14 / 25 Arten"
function BadgeRules.progressText(badge: Badges.Badge, profile: any): string
	local value, need = BadgeRules.progress(badge, profile)
	local kind = badge.rule.kind
	local shown = math.min(math.floor(value), need)
	if kind == "joined" then
		return "Beim ersten Besuch"
	elseif kind == "distance" then
		return Format.distance(math.min(value, need)) .. " / " .. Format.distance(need)
	elseif kind == "rarity" then
		if value >= need then
			return "Gefunden: " .. rarityName(value)
		elseif value > 0 then
			return "Bisher seltenstes: " .. rarityName(value)
		end
		return "Noch kein Tier gefunden"
	elseif kind == "species" then
		return string.format("%d / %d Arten", shown, need)
	elseif kind == "throws" then
		return string.format("%d / %d %s", shown, need, if need == 1 then "Wurf" else "Würfe")
	elseif kind == "rebirths" then
		return string.format("%d / %d %s", shown, need, if need == 1 then "Wiedergeburt" else "Wiedergeburten")
	end
	return string.format("%d / %d", shown, need)
end

return BadgeRules
