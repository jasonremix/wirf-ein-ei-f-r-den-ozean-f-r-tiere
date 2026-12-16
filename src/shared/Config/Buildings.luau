--!strict
-- Gebäude, Tierstationen, Inselerweiterungen und Dekorationen der Tycoon-Insel.

export type Building = {
	id: string,
	name: string,
	description: string,
	size: number, -- Grundfläche in Zellen (quadratisch)
	unique: boolean,
	basePrice: number,
	growth: number,
	maxLevel: number,
	color: string,
	roof: string,
	icon: string,
}

export type Expansion = {
	level: number,
	cells: number,
	maxStations: number,
	price: number,
}

export type Decoration = {
	id: string,
	name: string,
	size: number,
	currency: string, -- "coins" | "gems"
	price: number,
	charm: number,
	style: string,
	color: string,
	color2: string,
	world: string?,
}

local buildings: { Building } = {
	{ id = "station", name = "Tierstation", description = "Ein Gehege für ein Tier. Platzierte Tiere erzeugen passiv Münzen. +15 % Einkommen pro Stufe.",
		size = 2, unique = false, basePrice = 120, growth = 2.55, maxLevel = 10, color = "#C98B4B", roof = "#E8452C", icon = "🏠" },
	{ id = "lab", name = "Eier-Labor", description = "+5 % Glück pro Stufe und brütet regelmäßig kostenlose Eier aus.",
		size = 3, unique = true, basePrice = 1500, growth = 3.4, maxLevel = 15, color = "#E8F4FF", roof = "#3FA9FF", icon = "🧪" },
	{ id = "feed", name = "Futterhaus", description = "+10 % passives Tiereinkommen pro Stufe.",
		size = 3, unique = true, basePrice = 5000, growth = 3.6, maxLevel = 15, color = "#F2C94C", roof = "#8A5A2B", icon = "🥕" },
	{ id = "bank", name = "Schatzhaus", description = "Mehr Offline-Einnahmen: +2 Stunden Speicher und +3 % Offline-Rate pro Stufe.",
		size = 3, unique = true, basePrice = 8000, growth = 3.6, maxLevel = 15, color = "#FFE08A", roof = "#B8860B", icon = "💰" },
	{ id = "shelter", name = "Tierheim", description = "+15 Tierplätze im Inventar pro Stufe.",
		size = 3, unique = true, basePrice = 3000, growth = 3.3, maxLevel = 15, color = "#FFC2D1", roof = "#FF4F8B", icon = "🐾" },
	{ id = "lighthouse", name = "Leuchtturm", description = "+6 % Münzen pro Wurf und Stufe.",
		size = 2, unique = true, basePrice = 12000, growth = 3.7, maxLevel = 15, color = "#FFFFFF", roof = "#E8322C", icon = "🗼" },
	{ id = "guesthouse", name = "Gästehaus", description = "+25 % Besucher-Trinkgeld und +3 Charme pro Stufe.",
		size = 3, unique = true, basePrice = 6000, growth = 3.5, maxLevel = 15, color = "#B8E0D2", roof = "#2E9E8A", icon = "🛎️" },
}

local expansions: { Expansion } = {
	{ level = 1, cells = 10, maxStations = 3, price = 0 },
	{ level = 2, cells = 12, maxStations = 5, price = 2500 },
	{ level = 3, cells = 14, maxStations = 7, price = 150000 },
	{ level = 4, cells = 16, maxStations = 10, price = 15000000 },
	{ level = 5, cells = 18, maxStations = 13, price = 1500000000 },
	{ level = 6, cells = 20, maxStations = 16, price = 150000000000 },
	{ level = 7, cells = 22, maxStations = 20, price = 15000000000000 },
}

local decorations: { Decoration } = {
	{ id = "deco_palme", name = "Palme", size = 1, currency = "coins", price = 150, charm = 1, style = "palm", color = "#8A5A2B", color2 = "#3FBF4A", world = "tropical" },
	{ id = "deco_blumen", name = "Blumenbeet", size = 1, currency = "coins", price = 100, charm = 1, style = "flowers", color = "#6CC24A", color2 = "#FF7AB8" },
	{ id = "deco_bank", name = "Parkbank", size = 1, currency = "coins", price = 250, charm = 1, style = "bench", color = "#A0703C", color2 = "#3A3A3A" },
	{ id = "deco_laterne", name = "Laterne", size = 1, currency = "coins", price = 400, charm = 1, style = "lamp", color = "#2E2E2E", color2 = "#FFE08A" },
	{ id = "deco_fels", name = "Felsbrocken", size = 1, currency = "coins", price = 80, charm = 0.5, style = "rock", color = "#8A8A8A", color2 = "#6B6B6B" },
	{ id = "deco_zaun", name = "Holzzaun", size = 1, currency = "coins", price = 60, charm = 0.5, style = "fence", color = "#C98B4B", color2 = "#A0703C" },
	{ id = "deco_fackel", name = "Tiki-Fackel", size = 1, currency = "coins", price = 600, charm = 1.5, style = "torch", color = "#8A5A2B", color2 = "#FF7A00", world = "tropical" },
	{ id = "deco_sonnenschirm", name = "Sonnenschirm", size = 1, currency = "coins", price = 900, charm = 1.5, style = "umbrella", color = "#FFFFFF", color2 = "#FF4F4F", world = "tropical" },
	{ id = "deco_schneemann", name = "Schneemann", size = 1, currency = "coins", price = 45000, charm = 2, style = "snowman", color = "#FFFFFF", color2 = "#FF8A1F", world = "frozen" },
	{ id = "deco_eiskristall", name = "Eiskristall", size = 1, currency = "coins", price = 90000, charm = 2.5, style = "crystal", color = "#8FD3FF", color2 = "#FFFFFF", world = "frozen" },
	{ id = "deco_totem", name = "Dschungel-Totem", size = 1, currency = "coins", price = 3500000, charm = 3, style = "totem", color = "#8A5A2B", color2 = "#2F9E3F", world = "jungle" },
	{ id = "deco_wasserfall", name = "Mini-Wasserfall", size = 2, currency = "coins", price = 9000000, charm = 5, style = "waterfall", color = "#8A8A8A", color2 = "#3FA9FF", world = "jungle" },
	{ id = "deco_lavalampe", name = "Lava-Lampe", size = 1, currency = "coins", price = 200000000, charm = 4, style = "lavalamp", color = "#2E2E2E", color2 = "#FF5A1F", world = "volcano" },
	{ id = "deco_obelisk", name = "Obsidian-Obelisk", size = 1, currency = "coins", price = 600000000, charm = 5, style = "obelisk", color = "#20151F", color2 = "#FF5A1F", world = "volcano" },
	{ id = "deco_wolke", name = "Kuschelwolke", size = 2, currency = "coins", price = 9000000000, charm = 6, style = "cloud", color = "#FFFFFF", color2 = "#E8F0FF", world = "sky" },
	{ id = "deco_harfe", name = "Goldene Harfe", size = 1, currency = "coins", price = 25000000000, charm = 7, style = "harp", color = "#FFD86B", color2 = "#FFFFFF", world = "sky" },
	{ id = "deco_planet", name = "Mini-Planet", size = 2, currency = "coins", price = 600000000000, charm = 9, style = "planet", color = "#5AD1FF", color2 = "#FF9A3D", world = "galaxy" },
	{ id = "deco_sternlampe", name = "Sternenlampe", size = 1, currency = "coins", price = 1500000000000, charm = 10, style = "starlamp", color = "#140A33", color2 = "#4DFFF3", world = "galaxy" },
	-- Gem-Dekorationen
	{ id = "deco_brunnen", name = "Goldbrunnen", size = 2, currency = "gems", price = 120, charm = 8, style = "fountain", color = "#FFD54A", color2 = "#3FA9FF" },
	{ id = "deco_statue", name = "Ei-Statue", size = 2, currency = "gems", price = 250, charm = 12, style = "eggstatue", color = "#FFFFFF", color2 = "#FFD54A" },
	{ id = "deco_regenbogen", name = "Regenbogenbogen", size = 2, currency = "gems", price = 400, charm = 16, style = "rainbow", color = "#FF4F4F", color2 = "#3FA9FF" },
}

local byId: { [string]: Building } = {}
for _, b in ipairs(buildings) do
	byId[b.id] = b
end
local decoById: { [string]: Decoration } = {}
for _, d in ipairs(decorations) do
	decoById[d.id] = d
end

return {
	Buildings = buildings,
	ById = byId,
	Expansions = expansions,
	Decorations = decorations,
	DecorationById = decoById,
	CharmIncomeBonus = 0.005, -- +0,5 % Einkommen pro Charme-Punkt
	MaxCharmBonus = 0.6,
	StationLevelBonus = 0.15,
	MaxDecorations = 80,
}
