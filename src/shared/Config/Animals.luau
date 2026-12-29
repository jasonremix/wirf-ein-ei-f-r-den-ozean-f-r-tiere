--!strict
-- Alle Tiere des Spiels. Jedes Tier hat eine eindeutige ID, eine Welt, eine Seltenheit,
-- Werte für passives Einkommen (Münzen/Sekunde auf einer Tierstation) und Wurfkraft-Bonus
-- (in Prozent, wenn ausgerüstet) sowie eine Modellbeschreibung für die prozedurale Modellfabrik.

local Worlds = require(script.Parent.Worlds)

export type ModelSpec = {
	type: string,
	body: string,
	accent: string?,
	belly: string?,
	eyes: string?,
	scale: number?,
	ears: string?,
	tail: string?,
	horns: string?,
	wings: string?,
	mane: boolean?,
	pattern: string?,
	beak: string?,
	neck: number?,
	legs: string?,
	glow: boolean?,
	material: string?,
	particle: string?,
	tusks: boolean?,
	flat: boolean?,
	hat: string?,
	halo: boolean?,
}

export type Animal = {
	id: string,
	name: string,
	world: string,
	rarity: string,
	income: number,
	power: number,
	model: ModelSpec,
	event: string?,
	description: string?,
}

-- Basiswerte je Seltenheit (Welt 1)
local RARITY_INCOME: { [string]: number } = {
	common = 5,
	uncommon = 12,
	rare = 30,
	epic = 75,
	legendary = 200,
	mythic = 600,
	divine = 2000,
	secret = 7500,
	exclusive = 3500,
}

local RARITY_POWER: { [string]: number } = {
	common = 2,
	uncommon = 4,
	rare = 8,
	epic = 15,
	legendary = 30,
	mythic = 60,
	divine = 120,
	secret = 260,
	exclusive = 180,
}

-- Wurfkraft-Skalierung je Welt (Index)
local WORLD_POWER_SCALE = { 1, 1.5, 2.2, 3.2, 4.6, 6.5 }

local list: { Animal } = {}
local byId: { [string]: Animal } = {}

local function worldIndexOf(worldId: string): number
	local w = Worlds.ById[worldId]
	return if w then w.index else 1
end

local function add(
	id: string,
	name: string,
	world: string,
	rarity: string,
	factor: number,
	model: ModelSpec,
	extra: { [string]: any }?
)
	assert(byId[id] == nil, "Doppelte Tier-ID: " .. id)
	local refWorld = world
	local eventId: string? = nil
	if extra and extra.refWorld then
		refWorld = extra.refWorld
		eventId = extra.event
	end
	local w = Worlds.ById[refWorld]
	assert(w, "Unbekannte Welt für Tier " .. id)
	local income = RARITY_INCOME[rarity] * w.incomeMultiplier * factor
	local power = RARITY_POWER[rarity] * WORLD_POWER_SCALE[worldIndexOf(refWorld)] * factor
	local animal: Animal = {
		id = id,
		name = name,
		world = world,
		rarity = rarity,
		income = math.floor(income * 100 + 0.5) / 100,
		power = math.floor(power * 10 + 0.5) / 10,
		model = model,
		event = eventId,
		description = extra and extra.description or nil,
	}
	table.insert(list, animal)
	byId[id] = animal
end

------------------------------------------------------------------------------------------
-- 1) Tropisches Paradies
------------------------------------------------------------------------------------------
add("trop_krabbe", "Strandkrabbe", "tropical", "common", 1.0, { type = "crab", body = "#E8452C", accent = "#FF8A6A" })
add(
	"trop_papagei",
	"Papagei",
	"tropical",
	"common",
	1.1,
	{ type = "bird", body = "#2FBF4A", accent = "#E8322C", belly = "#FFD23F", beak = "short", tail = "long" }
)
add(
	"trop_schildkroete",
	"Meeresschildkröte",
	"tropical",
	"uncommon",
	1.0,
	{ type = "turtle", body = "#7BC96F", accent = "#4E7A3A" }
)
add(
	"trop_flamingo",
	"Flamingo",
	"tropical",
	"uncommon",
	1.1,
	{ type = "bird", body = "#FF8FB8", accent = "#222222", beak = "long", neck = 1.6, legs = "long" }
)
add(
	"trop_delfin",
	"Delfin",
	"tropical",
	"rare",
	1.0,
	{ type = "fish", body = "#7FA8C9", belly = "#E6F0F7", tail = "fin" }
)
add(
	"trop_tukan",
	"Tukan",
	"tropical",
	"rare",
	1.12,
	{ type = "bird", body = "#1E1E1E", belly = "#FFFFFF", accent = "#FF9A1F", beak = "big" }
)
add(
	"trop_affe",
	"Kokos-Affe",
	"tropical",
	"epic",
	1.0,
	{ type = "biped", body = "#8A5A2B", belly = "#E8C79A", ears = "round", tail = "long" }
)
add(
	"trop_manta",
	"Mantarochen",
	"tropical",
	"legendary",
	1.0,
	{ type = "fish", body = "#2B3A55", belly = "#F2F2F2", flat = true, tail = "long", particle = "bubbles" }
)
add(
	"trop_kraken",
	"Riffkraken",
	"tropical",
	"mythic",
	1.0,
	{ type = "octopus", body = "#9B4DCA", accent = "#E0A6FF", particle = "bubbles" }
)
add("trop_phoenix", "Sonnen-Phönix", "tropical", "divine", 1.0, {
	type = "bird",
	body = "#FFB800",
	accent = "#FF4E00",
	belly = "#FFF2A8",
	beak = "short",
	tail = "fan",
	glow = true,
	particle = "fire",
})
add("trop_goldwal", "Goldener Wal", "tropical", "secret", 1.0, {
	type = "fish",
	body = "#FFD54A",
	belly = "#FFF4C2",
	scale = 1.5,
	tail = "fin",
	glow = true,
	particle = "sparkle",
	material = "Foil",
})

------------------------------------------------------------------------------------------
-- 2) Eiskönigreich
------------------------------------------------------------------------------------------
add(
	"ice_pinguin",
	"Pinguin",
	"frozen",
	"common",
	1.0,
	{ type = "bird", body = "#1F2833", belly = "#FFFFFF", accent = "#FFA62B", beak = "short", wings = "flipper" }
)
add(
	"ice_hase",
	"Schneehase",
	"frozen",
	"common",
	1.1,
	{ type = "quadruped", body = "#F4F7FB", accent = "#FFC2D1", ears = "long", tail = "short", legs = "short" }
)
add("ice_robbe", "Robbe", "frozen", "uncommon", 1.0, { type = "seal", body = "#9AA7B4", belly = "#D9E0E7" })
add(
	"ice_polarfuchs",
	"Polarfuchs",
	"frozen",
	"uncommon",
	1.1,
	{ type = "quadruped", body = "#FFFFFF", accent = "#DDE6F0", ears = "pointy", tail = "bushy" }
)
add(
	"ice_walross",
	"Walross",
	"frozen",
	"rare",
	1.0,
	{ type = "seal", body = "#9C6B4E", belly = "#C49A7E", tusks = true, scale = 1.15 }
)
add("ice_eule", "Schneeeule", "frozen", "rare", 1.12, {
	type = "bird",
	body = "#F5F5F5",
	accent = "#3A3A3A",
	belly = "#FFFFFF",
	eyes = "#FFC400",
	beak = "short",
	pattern = "spots",
})
add(
	"ice_eisbaer",
	"Eisbär",
	"frozen",
	"epic",
	1.0,
	{ type = "quadruped", body = "#F2F5F8", accent = "#1E1E1E", ears = "round", tail = "short", scale = 1.25 }
)
add(
	"ice_narwal",
	"Narwal",
	"frozen",
	"legendary",
	1.0,
	{ type = "fish", body = "#6E8FB3", belly = "#DCE7F2", horns = "single", tail = "fin", particle = "snow" }
)
add("ice_yeti", "Yeti", "frozen", "mythic", 1.0, {
	type = "biped",
	body = "#E8F1FA",
	belly = "#9EC9F0",
	ears = "none",
	horns = "pair",
	scale = 1.2,
	particle = "snow",
})
add("ice_drache", "Frostdrache", "frozen", "divine", 1.0, {
	type = "dragon",
	body = "#8FD3FF",
	accent = "#FFFFFF",
	belly = "#D6F1FF",
	horns = "pair",
	wings = "bat",
	glow = true,
	particle = "snow",
	material = "Ice",
})
add("ice_orca", "Kristall-Orca", "frozen", "secret", 1.0, {
	type = "fish",
	body = "#A8F0FF",
	belly = "#FFFFFF",
	scale = 1.5,
	tail = "fin",
	glow = true,
	particle = "sparkle",
	material = "Glass",
})

------------------------------------------------------------------------------------------
-- 3) Wilder Dschungel
------------------------------------------------------------------------------------------
add(
	"jun_frosch",
	"Laubfrosch",
	"jungle",
	"common",
	1.0,
	{ type = "frog", body = "#4CD137", belly = "#C8F7A0", eyes = "#E8322C" }
)
add("jun_leguan", "Leguan", "jungle", "common", 1.1, {
	type = "quadruped",
	body = "#7FB241",
	accent = "#4E6E28",
	ears = "none",
	tail = "long",
	legs = "short",
	pattern = "stripes",
})
add(
	"jun_faultier",
	"Faultier",
	"jungle",
	"uncommon",
	1.0,
	{ type = "biped", body = "#9C8466", belly = "#D8C7A8", ears = "none", tail = "none" }
)
add(
	"jun_kolibri",
	"Kolibri",
	"jungle",
	"uncommon",
	1.1,
	{ type = "bird", body = "#1FD1A5", accent = "#C21EFF", belly = "#E8FFF6", beak = "long", scale = 0.8 }
)
add(
	"jun_panther",
	"Panther",
	"jungle",
	"rare",
	1.0,
	{ type = "quadruped", body = "#1B1B24", accent = "#2E2E3A", eyes = "#FFE400", ears = "round", tail = "long" }
)
add(
	"jun_gorilla",
	"Gorilla",
	"jungle",
	"rare",
	1.12,
	{ type = "biped", body = "#2E2E2E", belly = "#5A5A5A", ears = "round", scale = 1.2 }
)
add("jun_tiger", "Tiger", "jungle", "epic", 1.0, {
	type = "quadruped",
	body = "#FF8C1A",
	accent = "#1E1E1E",
	belly = "#FFFFFF",
	ears = "round",
	tail = "long",
	pattern = "stripes",
	scale = 1.15,
})
add(
	"jun_anakonda",
	"Anakonda",
	"jungle",
	"legendary",
	1.0,
	{ type = "snake", body = "#5E7A2E", accent = "#2E3A12", belly = "#D9C878", pattern = "spots", particle = "leaves" }
)
add("jun_jaguar", "Tempel-Jaguar", "jungle", "mythic", 1.0, {
	type = "quadruped",
	body = "#F2C14E",
	accent = "#6B3E00",
	ears = "round",
	tail = "long",
	pattern = "spots",
	glow = true,
	particle = "sparkle",
	material = "Foil",
})
add("jun_drache", "Smaragddrache", "jungle", "divine", 1.0, {
	type = "dragon",
	body = "#1DB954",
	accent = "#FFD700",
	belly = "#A8F0B8",
	horns = "pair",
	wings = "bat",
	glow = true,
	particle = "leaves",
})
add("jun_schattenaffe", "Schattenaffe", "jungle", "secret", 1.0, {
	type = "biped",
	body = "#140A1F",
	belly = "#7A2BD9",
	eyes = "#FF00F2",
	ears = "round",
	tail = "long",
	glow = true,
	particle = "sparkle",
	material = "Neon",
})

------------------------------------------------------------------------------------------
-- 4) Vulkaninsel
------------------------------------------------------------------------------------------
add(
	"vol_lavakrabbe",
	"Lavakrabbe",
	"volcano",
	"common",
	1.0,
	{ type = "crab", body = "#3A2A2A", accent = "#FF5A1F", glow = true }
)
add("vol_salamander", "Feuersalamander", "volcano", "common", 1.1, {
	type = "quadruped",
	body = "#1E1E1E",
	accent = "#FFB300",
	ears = "none",
	tail = "long",
	legs = "short",
	pattern = "spots",
})
add("vol_fledermaus", "Aschefledermaus", "volcano", "uncommon", 1.0, {
	type = "bird",
	body = "#4A3F3F",
	accent = "#FF6A00",
	belly = "#6B5A5A",
	wings = "bat",
	ears = "pointy",
	beak = "none",
})
add(
	"vol_schildkroete",
	"Magma-Schildkröte",
	"volcano",
	"uncommon",
	1.1,
	{ type = "turtle", body = "#5A4040", accent = "#FF4500", glow = true }
)
add(
	"vol_wolf",
	"Glutwolf",
	"volcano",
	"rare",
	1.0,
	{ type = "quadruped", body = "#3B2B2B", accent = "#FF7A00", ears = "pointy", tail = "bushy", particle = "fire" }
)
add(
	"vol_golem",
	"Obsidian-Golem",
	"volcano",
	"rare",
	1.12,
	{ type = "biped", body = "#20151F", belly = "#FF4E00", ears = "none", scale = 1.25, glow = true }
)
add("vol_phoenix", "Feuerphönix", "volcano", "epic", 1.0, {
	type = "bird",
	body = "#FF3D00",
	accent = "#FFD600",
	belly = "#FF9100",
	beak = "short",
	tail = "fan",
	glow = true,
	particle = "fire",
})
add("vol_drache", "Lavadrache", "volcano", "legendary", 1.0, {
	type = "dragon",
	body = "#B71C1C",
	accent = "#FFAB00",
	belly = "#FF6F00",
	horns = "pair",
	wings = "bat",
	particle = "fire",
})
add("vol_hund", "Inferno-Hund", "volcano", "mythic", 1.0, {
	type = "quadruped",
	body = "#2A0A0A",
	accent = "#FF2A00",
	eyes = "#FFEA00",
	ears = "pointy",
	tail = "long",
	mane = true,
	glow = true,
	particle = "fire",
})
add("vol_titan", "Vulkan-Titan", "volcano", "divine", 1.0, {
	type = "biped",
	body = "#3A1A10",
	belly = "#FFB300",
	horns = "pair",
	scale = 1.45,
	glow = true,
	particle = "fire",
	material = "CrackedLava",
})
add("vol_magmakraken", "Magma-Kraken", "volcano", "secret", 1.0, {
	type = "octopus",
	body = "#FF4500",
	accent = "#FFE000",
	scale = 1.4,
	glow = true,
	particle = "fire",
	material = "Neon",
})

------------------------------------------------------------------------------------------
-- 5) Himmelskönigreich
------------------------------------------------------------------------------------------
add("sky_schaf", "Wolkenschaf", "sky", "common", 1.0, {
	type = "quadruped",
	body = "#FFFFFF",
	accent = "#3A3A3A",
	ears = "round",
	tail = "short",
	legs = "short",
	mane = true,
})
add(
	"sky_spatz",
	"Himmelsspatz",
	"sky",
	"common",
	1.1,
	{ type = "bird", body = "#8FC7FF", accent = "#FFE08A", belly = "#FFFFFF", beak = "short", scale = 0.85 }
)
add("sky_hase", "Windhase", "sky", "uncommon", 1.0, {
	type = "quadruped",
	body = "#E8F0FF",
	accent = "#A6C8FF",
	ears = "long",
	tail = "short",
	legs = "short",
	wings = "fairy",
})
add(
	"sky_fisch",
	"Himmelsfisch",
	"sky",
	"uncommon",
	1.1,
	{ type = "fish", body = "#7FD8FF", belly = "#FFFFFF", tail = "fan", wings = "fairy" }
)
add("sky_pegasus", "Pegasus", "sky", "rare", 1.0, {
	type = "quadruped",
	body = "#FFFFFF",
	accent = "#B8D8FF",
	ears = "pointy",
	tail = "long",
	mane = true,
	wings = "feather",
})
add(
	"sky_greif",
	"Greif",
	"sky",
	"rare",
	1.12,
	{ type = "dragon", body = "#C8A050", accent = "#FFFFFF", belly = "#E8D2A0", wings = "feather", beak = "short" }
)
add("sky_adler", "Sturmadler", "sky", "epic", 1.0, {
	type = "bird",
	body = "#5A4A3A",
	accent = "#FFFFFF",
	belly = "#8A7A6A",
	beak = "short",
	scale = 1.2,
	particle = "sparkle",
})
add("sky_kaetzchen", "Engelskätzchen", "sky", "legendary", 1.0, {
	type = "quadruped",
	body = "#FFF4FB",
	accent = "#FFC2E2",
	ears = "pointy",
	tail = "long",
	wings = "feather",
	halo = true,
	particle = "sparkle",
})
add("sky_donnerdrache", "Donnerdrache", "sky", "mythic", 1.0, {
	type = "dragon",
	body = "#2A4BFF",
	accent = "#FFF200",
	belly = "#8FA8FF",
	horns = "pair",
	wings = "bat",
	glow = true,
	particle = "lightning",
})
add("sky_wal", "Himmelswal", "sky", "divine", 1.0, {
	type = "fish",
	body = "#F0F6FF",
	belly = "#BFD8FF",
	scale = 1.6,
	tail = "fin",
	wings = "feather",
	glow = true,
	particle = "sparkle",
})
add("sky_einhorn", "Sonnen-Einhorn", "sky", "secret", 1.0, {
	type = "quadruped",
	body = "#FFFFFF",
	accent = "#FF7AF2",
	ears = "pointy",
	tail = "long",
	mane = true,
	horns = "single",
	wings = "feather",
	glow = true,
	particle = "rainbow",
})

------------------------------------------------------------------------------------------
-- 6) Galaxie-Ozean
------------------------------------------------------------------------------------------
add(
	"gal_qualle",
	"Sternenqualle",
	"galaxy",
	"common",
	1.0,
	{ type = "jelly", body = "#B07BFF", accent = "#7AF7FF", glow = true }
)
add("gal_mondhase", "Mondhase", "galaxy", "common", 1.1, {
	type = "quadruped",
	body = "#C9C9D9",
	accent = "#8A8AA8",
	ears = "long",
	tail = "short",
	legs = "short",
	pattern = "spots",
})
add(
	"gal_kometfisch",
	"Kometenfisch",
	"galaxy",
	"uncommon",
	1.0,
	{ type = "fish", body = "#4DFFF3", belly = "#FFFFFF", tail = "fan", glow = true, particle = "stars" }
)
add(
	"gal_astrokatze",
	"Astrokatze",
	"galaxy",
	"uncommon",
	1.1,
	{ type = "quadruped", body = "#3A2A6B", accent = "#FFD84D", ears = "pointy", tail = "long", hat = "helmet" }
)
add("gal_nebelfuchs", "Nebelfuchs", "galaxy", "rare", 1.0, {
	type = "quadruped",
	body = "#8E44FF",
	accent = "#FF7AE0",
	ears = "pointy",
	tail = "bushy",
	glow = true,
	particle = "stars",
})
add(
	"gal_planetkroete",
	"Planeten-Schildkröte",
	"galaxy",
	"rare",
	1.12,
	{ type = "turtle", body = "#5AD1FF", accent = "#FF9A3D", glow = true }
)
add(
	"gal_alien",
	"Alien-Oktopus",
	"galaxy",
	"epic",
	1.0,
	{ type = "octopus", body = "#6BFF5A", accent = "#1A1A1A", eyes = "#000000", glow = true, particle = "stars" }
)
add("gal_wal", "Galaxie-Wal", "galaxy", "legendary", 1.0, {
	type = "fish",
	body = "#2B1A6B",
	belly = "#8A5CFF",
	scale = 1.45,
	tail = "fin",
	pattern = "spots",
	glow = true,
	particle = "stars",
})
add("gal_drache", "Sternendrache", "galaxy", "mythic", 1.0, {
	type = "dragon",
	body = "#140A33",
	accent = "#4DFFF3",
	belly = "#6B4BFF",
	horns = "pair",
	wings = "bat",
	glow = true,
	particle = "stars",
	material = "Neon",
})
add("gal_phoenix", "Kosmos-Phönix", "galaxy", "divine", 1.0, {
	type = "bird",
	body = "#FF3BF5",
	accent = "#4DFFF3",
	belly = "#FFE0FF",
	beak = "short",
	tail = "fan",
	scale = 1.3,
	glow = true,
	particle = "stars",
	material = "Neon",
})
add("gal_schwarzesloch", "Schwarzes-Loch-Geist", "galaxy", "secret", 1.0, {
	type = "spirit",
	body = "#050505",
	accent = "#B44DFF",
	eyes = "#FFFFFF",
	scale = 1.4,
	glow = true,
	particle = "rainbow",
})

------------------------------------------------------------------------------------------
-- Exklusive Event-Tiere (nur während des jeweiligen Events erhältlich)
------------------------------------------------------------------------------------------
add("evt_weihnachtspinguin", "Weihnachts-Pinguin", "event", "legendary", 1.2, {
	type = "bird",
	body = "#1F2833",
	belly = "#FFFFFF",
	accent = "#FFA62B",
	beak = "short",
	wings = "flipper",
	hat = "santa",
	particle = "snow",
}, { refWorld = "frozen", event = "winterzauber" })
add("evt_lebkuchenhirsch", "Lebkuchen-Hirsch", "event", "mythic", 1.2, {
	type = "quadruped",
	body = "#B5651D",
	accent = "#FFFFFF",
	ears = "pointy",
	tail = "short",
	horns = "antlers",
	pattern = "spots",
	particle = "snow",
}, { refWorld = "jungle", event = "winterzauber" })
add("evt_polarstern", "Polarstern-Rentier", "event", "exclusive", 1.0, {
	type = "quadruped",
	body = "#8A5A3A",
	accent = "#FFFFFF",
	ears = "pointy",
	tail = "short",
	horns = "antlers",
	glow = true,
	particle = "sparkle",
	hat = "santa",
}, { refWorld = "volcano", event = "winterzauber" })

-- Silvester: Glücksbringer fürs neue Jahr
add("evt_gluecksschwein", "Glücksschwein", "event", "legendary", 1.2, {
	type = "quadruped",
	body = "#FFA3C7",
	belly = "#FF77AE",
	ears = "pointy",
	tail = "short",
	legs = "short",
	particle = "sparkle",
}, { refWorld = "frozen", event = "silvester" })
add("evt_kleeblatthase", "Kleeblatt-Hase", "event", "mythic", 1.2, {
	type = "quadruped",
	body = "#F4FFF0",
	accent = "#3CB043",
	belly = "#BDF5B0",
	ears = "long",
	tail = "short",
	legs = "short",
	pattern = "spots",
	particle = "leaves",
}, { refWorld = "jungle", event = "silvester" })
add("evt_mitternachtsdrache", "Mitternachts-Drache", "event", "exclusive", 1.0, {
	type = "dragon",
	body = "#1B1F5E",
	accent = "#FFD23F",
	belly = "#4A5BD6",
	horns = "pair",
	wings = "bat",
	glow = true,
	particle = "rainbow",
}, { refWorld = "volcano", event = "silvester" })

add(
	"evt_festivaldelfin",
	"Festival-Delfin",
	"event",
	"legendary",
	1.2,
	{ type = "fish", body = "#FF6FD8", belly = "#FFFFFF", tail = "fin", particle = "sparkle" },
	{ refWorld = "frozen", event = "ozeanfest" }
)
add(
	"evt_konfettikrake",
	"Konfetti-Krake",
	"event",
	"mythic",
	1.2,
	{ type = "octopus", body = "#FFD23F", accent = "#3FA9FF", pattern = "spots", particle = "rainbow" },
	{ refWorld = "jungle", event = "ozeanfest" }
)
add(
	"evt_festivalwal",
	"Feuerwerk-Wal",
	"event",
	"exclusive",
	1.0,
	{ type = "fish", body = "#3A1C8C", belly = "#FF7AF2", scale = 1.4, tail = "fin", glow = true, particle = "rainbow" },
	{ refWorld = "volcano", event = "ozeanfest" }
)

add("evt_kuerbiskatze", "Kürbis-Katze", "event", "legendary", 1.2, {
	type = "quadruped",
	body = "#FF7518",
	accent = "#2E2E2E",
	ears = "pointy",
	tail = "long",
	hat = "witch",
	eyes = "#FFE400",
}, { refWorld = "frozen", event = "gruselnacht" })
add("evt_geisterfledermaus", "Geisterfledermaus", "event", "mythic", 1.2, {
	type = "bird",
	body = "#E8E8FF",
	accent = "#7A2BD9",
	belly = "#FFFFFF",
	wings = "bat",
	ears = "pointy",
	beak = "none",
	glow = true,
}, { refWorld = "jungle", event = "gruselnacht" })
add("evt_kuerbisdrache", "Kürbisdrache", "event", "exclusive", 1.0, {
	type = "dragon",
	body = "#FF7518",
	accent = "#2E7D32",
	belly = "#FFB74D",
	horns = "pair",
	wings = "bat",
	glow = true,
	particle = "fire",
}, { refWorld = "volcano", event = "gruselnacht" })

add(
	"evt_glueckskaefer",
	"Glückskäfer-Krabbe",
	"event",
	"legendary",
	1.2,
	{ type = "crab", body = "#E8322C", accent = "#1E1E1E", pattern = "spots", particle = "sparkle" },
	{ refWorld = "frozen", event = "fruehlingsfest" }
)
add("evt_bluetenhase", "Blütenhase", "event", "mythic", 1.2, {
	type = "quadruped",
	body = "#FFD1E8",
	accent = "#FF7AB8",
	ears = "long",
	tail = "short",
	legs = "short",
	hat = "flower",
	particle = "sparkle",
}, { refWorld = "jungle", event = "fruehlingsfest" })
add("evt_regenbogenfee", "Regenbogen-Fee", "event", "exclusive", 1.0, {
	type = "spirit",
	body = "#FFFFFF",
	accent = "#FF7AF2",
	eyes = "#3FA9FF",
	wings = "fairy",
	glow = true,
	particle = "rainbow",
}, { refWorld = "volcano", event = "fruehlingsfest" })

return {
	List = list,
	ById = byId,
	RarityIncome = RARITY_INCOME,
	RarityPower = RARITY_POWER,
}
