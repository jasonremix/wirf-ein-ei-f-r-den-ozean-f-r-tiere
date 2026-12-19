--!strict
-- Datenschema des Spielerprofils: Standardwerte, Migration zwischen Versionen, Abgleich mit
-- fehlenden Feldern und Bereinigung ungültiger Werte (NaN/Inf), bevor gespeichert wird.

local Config = script.Parent.Parent.Config
local Cosmetics = require(Config.Cosmetics)
local Catapults = require(Config.Catapults)
local Eggs = require(Config.Eggs)
local Worlds = require(Config.Worlds)

local DataSchema = {}

DataSchema.Version = 3

function DataSchema.default(): { [string]: any }
	local owned = {}
	for _, id in pairs(Cosmetics.Defaults) do
		owned[id] = true
	end
	return {
		version = DataSchema.Version,
		coins = 0,
		gems = 25,
		rebirthPoints = 0,
		totalCoins = 0,
		level = 1,
		xp = 0,
		rebirths = 0,
		stats = {
			throws = 0,
			hatched = 0,
			bestDistance = 0,
			totalDistance = 0,
			evolutions = 0,
			trades = 0,
			visits = 0,
			likes = 0,
			playTime = 0,
			gemsEarned = 0,
			bestByWorld = {},
		},
		catapults = {
			owned = { [Catapults.Default] = true },
			equipped = Catapults.Default,
			levels = {},
		},
		eggs = {},
		selectedEgg = Eggs.DefaultEgg,
		pets = {},
		petCounter = 0,
		autoDelete = {},
		worlds = {
			unlocked = { [Worlds.First] = true },
			current = Worlds.First,
		},
		island = {
			expansion = 1,
			items = {},
			itemCounter = 0,
			pending = 0,
			likes = 0,
			access = { mode = "all", friendsBuild = false, banned = {} },
			lab = { stored = 0, last = 0 },
		},
		decorations = {},
		perks = {},
		boosts = { active = {}, inventory = {} },
		daily = { streak = 0, last = 0 },
		offline = { pending = 0, seconds = 0 },
		lastSeen = 0,
		firstJoin = 0,
		sessions = 0,
		cosmetics = {
			owned = owned,
			equipped = table.clone(Cosmetics.Defaults),
		},
		events = {},
		codes = {}, -- eingelöste Codes: CODE -> Zeitpunkt
		discovered = {}, -- bereits gefundene Tierarten: Tier-ID -> true (für "NEU!" und das Lexikon)
		collection = {}, -- abgeholte Lexikon-Stufen: Welt-ID -> Anzahl
		badges = {}, -- auf Roblox vergebene Abzeichen: Schlüssel -> true (Config/Badges)
		receipts = {},
		likesGiven = {},
		visitsGiven = {},
		settings = {
			music = true,
			musicVolume = 0.5,
			sfx = true,
			sfxVolume = 0.7,
			lowGraphics = false,
			showOtherPets = true,
			trajectory = true,
			autoThrow = false,
			followCam = true,
			showHints = true,
		},
		tradeLog = {},
	}
end

-- Migrationen: Index = Zielversion. Jede Funktion hebt die Daten um genau eine Version an.
local migrations: { [number]: (data: { [string]: any }) -> () } = {
	-- v1 -> v2: Einzelnes Katapult-Upgrade-Feld wurde zu Upgrades pro Katapult
	[2] = function(data)
		if data.catapult then
			local old = data.catapult
			data.catapults = data.catapults
				or {
					owned = { [Catapults.Default] = true },
					equipped = Catapults.Default,
					levels = {},
				}
			if type(old.upgrades) == "table" then
				data.catapults.levels[Catapults.Default] = old.upgrades
			end
			data.catapult = nil
		end
	end,
	-- v2 -> v3: Inselzugriff von "permissions" zu "access" umbenannt, Labor eingeführt
	[3] = function(data)
		local island = data.island
		if type(island) == "table" then
			if island.permissions then
				island.access = island.permissions
				island.permissions = nil
			end
			island.lab = island.lab or { stored = 0, last = 0 }
		end
	end,
}

function DataSchema.migrate(data: { [string]: any }): ({ [string]: any }, number)
	local from = tonumber(data.version) or 1
	local steps = 0
	for v = from + 1, DataSchema.Version do
		local m = migrations[v]
		if m then
			m(data)
		end
		data.version = v
		steps += 1
	end
	return data, steps
end

-- Fehlende Felder rekursiv aus den Standardwerten ergänzen (bestehende Werte bleiben erhalten).
-- Dictionaries mit dynamischen Schlüsseln (pets, items, eggs ...) werden nicht gefüllt.
local DYNAMIC = {
	pets = true,
	items = true,
	eggs = true,
	levels = true,
	unlocked = true,
	owned = true,
	banned = true,
	decorations = true,
	perks = true,
	active = true,
	inventory = true,
	events = true,
	codes = true,
	discovered = true,
	collection = true,
	badges = true,
	receipts = true,
	likesGiven = true,
	visitsGiven = true,
	autoDelete = true,
	bestByWorld = true,
	tradeLog = true,
}

local function reconcile(target: { [string]: any }, template: { [string]: any })
	for k, v in pairs(template) do
		-- fehlend oder falscher Typ (z. B. durch alte Daten) -> Standardwert
		if target[k] == nil or type(v) ~= type(target[k]) then
			target[k] = if type(v) == "table" then table.clone(v) else v
		elseif type(v) == "table" and not DYNAMIC[k] then
			reconcile(target[k], v)
		end
	end
end

function DataSchema.reconcile(data: { [string]: any }): { [string]: any }
	reconcile(data, DataSchema.default())
	return data
end

-- Ungültige Zahlen entfernen, damit keine kaputten Werte gespeichert werden
local function sanitize(t: { [any]: any }, depth: number)
	if depth > 8 then
		return
	end
	for k, v in pairs(t) do
		if type(v) == "number" then
			if v ~= v or v == math.huge or v == -math.huge then
				t[k] = 0
			end
		elseif type(v) == "table" then
			sanitize(v, depth + 1)
		end
	end
end

function DataSchema.sanitize(data: { [string]: any }): { [string]: any }
	sanitize(data, 0)
	if data.coins < 0 then
		data.coins = 0
	end
	if data.gems < 0 then
		data.gems = 0
	end
	if data.rebirthPoints < 0 then
		data.rebirthPoints = 0
	end
	return data
end

-- Vollständige Aufbereitung frisch geladener Daten
function DataSchema.prepare(raw: { [string]: any }?): { [string]: any }
	if type(raw) ~= "table" then
		return DataSchema.default()
	end
	local data = raw :: { [string]: any }
	DataSchema.migrate(data)
	DataSchema.reconcile(data)
	DataSchema.sanitize(data)
	-- Konsistenz: aktuelles Katapult muss besessen werden
	if not data.catapults.owned[data.catapults.equipped] then
		data.catapults.equipped = Catapults.Default
		data.catapults.owned[Catapults.Default] = true
	end
	if not data.worlds.unlocked[data.worlds.current] then
		data.worlds.current = Worlds.First
	end
	data.worlds.unlocked[Worlds.First] = true
	-- Tiere mit unbekannten IDs werden entfernt, Station-Verweise auf fehlende Items gelöst
	local Animals = require(Config.Animals)
	for uid, pet in pairs(data.pets) do
		if type(pet) ~= "table" or not Animals.ById[pet.id] then
			data.pets[uid] = nil
		else
			pet.evo = math.clamp(math.floor(tonumber(pet.evo) or 0), 0, 3)
			data.discovered[pet.id] = true
			if pet.station and not data.island.items[pet.station] then
				pet.station = nil
			end
		end
	end
	return data
end

return DataSchema
