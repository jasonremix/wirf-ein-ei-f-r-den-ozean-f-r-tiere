--!strict
-- Eier. Ein Ei wird gekauft (Münzen / Event-Tokens), mit dem Katapult geworfen und
-- schlüpft bei der Landung. Je weiter der Wurf, desto mehr Glück beim Schlüpfen.

local Animals = require(script.Parent.Animals)

export type PoolEntry = { animal: string, chance: number }

export type Egg = {
	id: string,
	name: string,
	world: string, -- Welt, in deren Shop das Ei angeboten wird ("event" für Event-Eier)
	currency: string, -- "free" | "coins" | "tokens"
	price: number,
	pool: { PoolEntry },
	color: string,
	spots: string,
	aero: number, -- Flugeigenschaft: >1 fliegt weiter
	order: number,
	event: string?,
	labEgg: boolean?, -- kann vom Eier-Labor erzeugt werden
}

local list: { Egg } = {}
local byId: { [string]: Egg } = {}

local function egg(def: Egg)
	assert(byId[def.id] == nil, "Doppelte Ei-ID " .. def.id)
	local total = 0
	for _, e in ipairs(def.pool) do
		assert(Animals.ById[e.animal], "Unbekanntes Tier im Ei " .. def.id .. ": " .. e.animal)
		total += e.chance
	end
	assert(math.abs(total - 100) < 0.001, "Chancen von " .. def.id .. " ergeben nicht 100 %, sondern " .. total)
	table.insert(list, def)
	byId[def.id] = def
end

local function basic(prefix: string, c1: string, c2: string, u1: string, u2: string, r1: string): { PoolEntry }
	return {
		{ animal = prefix .. c1, chance = 40 },
		{ animal = prefix .. c2, chance = 34 },
		{ animal = prefix .. u1, chance = 15 },
		{ animal = prefix .. u2, chance = 9 },
		{ animal = prefix .. r1, chance = 2 },
	}
end

local function advanced(
	prefix: string,
	c2: string,
	u1: string,
	u2: string,
	r1: string,
	r2: string,
	e: string
): { PoolEntry }
	return {
		{ animal = prefix .. c2, chance = 20 },
		{ animal = prefix .. u1, chance = 30 },
		{ animal = prefix .. u2, chance = 25 },
		{ animal = prefix .. r1, chance = 14 },
		{ animal = prefix .. r2, chance = 8 },
		{ animal = prefix .. e, chance = 3 },
	}
end

local function premium(
	prefix: string,
	u2: string,
	r1: string,
	r2: string,
	e: string,
	l: string,
	m: string,
	d: string,
	s: string
): { PoolEntry }
	return {
		{ animal = prefix .. u2, chance = 20 },
		{ animal = prefix .. r1, chance = 30 },
		{ animal = prefix .. r2, chance = 25 },
		{ animal = prefix .. e, chance = 15 },
		{ animal = prefix .. l, chance = 7 },
		{ animal = prefix .. m, chance = 2.7 },
		{ animal = prefix .. d, chance = 0.29 },
		{ animal = prefix .. s, chance = 0.01 },
	}
end

-- 1) Tropisches Paradies
egg({
	id = "egg_strand",
	name = "Strand-Ei",
	world = "tropical",
	currency = "free",
	price = 0,
	order = 1,
	color = "#FFF4D6",
	spots = "#E8C36A",
	aero = 1.0,
	labEgg = false,
	pool = basic("trop_", "krabbe", "papagei", "schildkroete", "flamingo", "delfin"),
})
egg({
	id = "egg_kokos",
	name = "Kokos-Ei",
	world = "tropical",
	currency = "coins",
	price = 350,
	order = 2,
	color = "#8A5A2B",
	spots = "#E8D2A6",
	aero = 1.03,
	labEgg = true,
	pool = advanced("trop_", "papagei", "schildkroete", "flamingo", "delfin", "tukan", "affe"),
})
egg({
	id = "egg_muschel",
	name = "Muschel-Ei",
	world = "tropical",
	currency = "coins",
	price = 7500,
	order = 3,
	color = "#FFB3C7",
	spots = "#FFFFFF",
	aero = 1.06,
	pool = premium("trop_", "flamingo", "delfin", "tukan", "affe", "manta", "kraken", "phoenix", "goldwal"),
})

-- 2) Eiskönigreich
egg({
	id = "egg_schnee",
	name = "Schnee-Ei",
	world = "frozen",
	currency = "coins",
	price = 30000,
	order = 1,
	color = "#F4F9FF",
	spots = "#A6C8FF",
	aero = 1.08,
	labEgg = true,
	pool = basic("ice_", "pinguin", "hase", "robbe", "polarfuchs", "walross"),
})
egg({
	id = "egg_eiskristall",
	name = "Eiskristall-Ei",
	world = "frozen",
	currency = "coins",
	price = 250000,
	order = 2,
	color = "#8FD3FF",
	spots = "#FFFFFF",
	aero = 1.1,
	pool = advanced("ice_", "hase", "robbe", "polarfuchs", "walross", "eule", "eisbaer"),
})
egg({
	id = "egg_polarlicht",
	name = "Polarlicht-Ei",
	world = "frozen",
	currency = "coins",
	price = 2000000,
	order = 3,
	color = "#5CFFB0",
	spots = "#B45CFF",
	aero = 1.12,
	pool = premium("ice_", "polarfuchs", "walross", "eule", "eisbaer", "narwal", "yeti", "drache", "orca"),
})

-- 3) Wilder Dschungel
egg({
	id = "egg_lianen",
	name = "Lianen-Ei",
	world = "jungle",
	currency = "coins",
	price = 1500000,
	order = 1,
	color = "#7FB241",
	spots = "#3E5E1A",
	aero = 1.14,
	labEgg = true,
	pool = basic("jun_", "frosch", "leguan", "faultier", "kolibri", "panther"),
})
egg({
	id = "egg_dschungel",
	name = "Dschungel-Ei",
	world = "jungle",
	currency = "coins",
	price = 12000000,
	order = 2,
	color = "#2F9E3F",
	spots = "#F2C94C",
	aero = 1.16,
	pool = advanced("jun_", "leguan", "faultier", "kolibri", "panther", "gorilla", "tiger"),
})
egg({
	id = "egg_tempel",
	name = "Tempel-Ei",
	world = "jungle",
	currency = "coins",
	price = 100000000,
	order = 3,
	color = "#D9B44A",
	spots = "#5A3E00",
	aero = 1.18,
	pool = premium("jun_", "kolibri", "panther", "gorilla", "tiger", "anakonda", "jaguar", "drache", "schattenaffe"),
})

-- 4) Vulkaninsel
egg({
	id = "egg_asche",
	name = "Asche-Ei",
	world = "volcano",
	currency = "coins",
	price = 75000000,
	order = 1,
	color = "#5A5050",
	spots = "#9A8A8A",
	aero = 1.2,
	labEgg = true,
	pool = basic("vol_", "lavakrabbe", "salamander", "fledermaus", "schildkroete", "wolf"),
})
egg({
	id = "egg_magma",
	name = "Magma-Ei",
	world = "volcano",
	currency = "coins",
	price = 600000000,
	order = 2,
	color = "#FF5A1F",
	spots = "#FFD600",
	aero = 1.22,
	pool = advanced("vol_", "salamander", "fledermaus", "schildkroete", "wolf", "golem", "phoenix"),
})
egg({
	id = "egg_drachen",
	name = "Drachen-Ei",
	world = "volcano",
	currency = "coins",
	price = 5000000000,
	order = 3,
	color = "#B71C1C",
	spots = "#FFAB00",
	aero = 1.24,
	pool = premium("vol_", "schildkroete", "wolf", "golem", "phoenix", "drache", "hund", "titan", "magmakraken"),
})

-- 5) Himmelskönigreich
egg({
	id = "egg_wolken",
	name = "Wolken-Ei",
	world = "sky",
	currency = "coins",
	price = 3500000000,
	order = 1,
	color = "#FFFFFF",
	spots = "#C9D8F2",
	aero = 1.26,
	labEgg = true,
	pool = basic("sky_", "schaf", "spatz", "hase", "fisch", "pegasus"),
})
egg({
	id = "egg_sturm",
	name = "Sturm-Ei",
	world = "sky",
	currency = "coins",
	price = 30000000000,
	order = 2,
	color = "#5A6B8C",
	spots = "#FFF200",
	aero = 1.28,
	pool = advanced("sky_", "spatz", "hase", "fisch", "pegasus", "greif", "adler"),
})
egg({
	id = "egg_engel",
	name = "Engels-Ei",
	world = "sky",
	currency = "coins",
	price = 250000000000,
	order = 3,
	color = "#FFF4FB",
	spots = "#FFD86B",
	aero = 1.3,
	pool = premium("sky_", "fisch", "pegasus", "greif", "adler", "kaetzchen", "donnerdrache", "wal", "einhorn"),
})

-- 6) Galaxie-Ozean
egg({
	id = "egg_sternen",
	name = "Sternen-Ei",
	world = "galaxy",
	currency = "coins",
	price = 180000000000,
	order = 1,
	color = "#2B1A6B",
	spots = "#FFFFFF",
	aero = 1.32,
	labEgg = true,
	pool = basic("gal_", "qualle", "mondhase", "kometfisch", "astrokatze", "nebelfuchs"),
})
egg({
	id = "egg_nebel",
	name = "Nebel-Ei",
	world = "galaxy",
	currency = "coins",
	price = 1500000000000,
	order = 2,
	color = "#8E44FF",
	spots = "#FF7AE0",
	aero = 1.34,
	pool = advanced("gal_", "mondhase", "kometfisch", "astrokatze", "nebelfuchs", "planetkroete", "alien"),
})
egg({
	id = "egg_supernova",
	name = "Supernova-Ei",
	world = "galaxy",
	currency = "coins",
	price = 12000000000000,
	order = 3,
	color = "#FF3BF5",
	spots = "#4DFFF3",
	aero = 1.36,
	pool = premium(
		"gal_",
		"astrokatze",
		"nebelfuchs",
		"planetkroete",
		"alien",
		"wal",
		"drache",
		"phoenix",
		"schwarzesloch"
	),
})

-- Event-Eier (Preis in Event-Tokens)
local function eventPool(a: string, b: string, c: string): { PoolEntry }
	return {
		{ animal = a, chance = 72 },
		{ animal = b, chance = 25 },
		{ animal = c, chance = 3 },
	}
end
egg({
	id = "egg_evt_winter",
	name = "Schneeflocken-Ei",
	world = "event",
	currency = "tokens",
	price = 60,
	order = 1,
	color = "#E8F4FF",
	spots = "#FF3B3B",
	aero = 1.15,
	event = "winterzauber",
	pool = eventPool("evt_weihnachtspinguin", "evt_lebkuchenhirsch", "evt_polarstern"),
})
egg({
	id = "egg_evt_silvester",
	name = "Feuerwerk-Ei",
	world = "event",
	currency = "tokens",
	price = 60,
	order = 1,
	color = "#1B1F5E",
	spots = "#FFD23F",
	aero = 1.15,
	event = "silvester",
	pool = eventPool("evt_gluecksschwein", "evt_kleeblatthase", "evt_mitternachtsdrache"),
})
egg({
	id = "egg_evt_ozeanfest",
	name = "Festival-Ei",
	world = "event",
	currency = "tokens",
	price = 60,
	order = 1,
	color = "#FF6FD8",
	spots = "#FFD23F",
	aero = 1.15,
	event = "ozeanfest",
	pool = eventPool("evt_festivaldelfin", "evt_konfettikrake", "evt_festivalwal"),
})
egg({
	id = "egg_evt_grusel",
	name = "Grusel-Ei",
	world = "event",
	currency = "tokens",
	price = 60,
	order = 1,
	color = "#2E1A3A",
	spots = "#FF7518",
	aero = 1.15,
	event = "gruselnacht",
	pool = eventPool("evt_kuerbiskatze", "evt_geisterfledermaus", "evt_kuerbisdrache"),
})
egg({
	id = "egg_evt_fruehling",
	name = "Blüten-Ei",
	world = "event",
	currency = "tokens",
	price = 60,
	order = 1,
	color = "#FFD1E8",
	spots = "#7FD957",
	aero = 1.15,
	event = "fruehlingsfest",
	pool = eventPool("evt_glueckskaefer", "evt_bluetenhase", "evt_regenbogenfee"),
})

local byWorld: { [string]: { Egg } } = {}
for _, e in ipairs(list) do
	byWorld[e.world] = byWorld[e.world] or {}
	table.insert(byWorld[e.world], e)
end
for _, arr in pairs(byWorld) do
	table.sort(arr, function(a, b)
		return a.order < b.order
	end)
end

return {
	List = list,
	ById = byId,
	ByWorld = byWorld,
	DefaultEgg = "egg_strand",
}
