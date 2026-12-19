--!strict
-- Katapulte (zwei pro Welt) und ihre Upgrades. Jedes Katapult hat eigene Upgrade-Stufen,
-- deren Kosten an die Wirtschaft seiner Welt angepasst sind.

export type Style = {
	wood: string,
	metal: string,
	accent: string,
	material: string,
	glow: boolean?,
	shape: string, -- "classic" | "trebuchet" | "cannon" | "sling"
}

export type Catapult = {
	id: string,
	name: string,
	world: string,
	order: number, -- globale Reihenfolge
	price: number,
	speed: number, -- Basis-Abwurfgeschwindigkeit (m/s)
	upgradeBase: number, -- Basiskosten für Upgrades
	style: Style,
	description: string,
}

export type Upgrade = {
	id: string,
	name: string,
	description: string,
	maxLevel: number,
	costFactor: number,
	growth: number,
	perLevel: number,
	icon: string,
}

local catapults: { Catapult } = {
	{
		id = "cat_holz",
		name = "Holzkatapult",
		world = "tropical",
		order = 1,
		price = 0,
		speed = 24,
		upgradeBase = 22,
		style = { wood = "#A0703C", metal = "#6B6B6B", accent = "#E8C36A", material = "Wood", shape = "classic" },
		description = "Ein einfaches, aber treues Katapult aus Treibholz.",
	},
	{
		id = "cat_kokos",
		name = "Kokos-Schleuder",
		world = "tropical",
		order = 2,
		price = 2500,
		speed = 30,
		upgradeBase = 100,
		style = { wood = "#7A4E26", metal = "#3FBF7F", accent = "#FFE08A", material = "WoodPlanks", shape = "sling" },
		description = "Eine elastische Palmenschleuder mit viel Schwung.",
	},
	{
		id = "cat_eis",
		name = "Eis-Katapult",
		world = "frozen",
		order = 3,
		price = 100000,
		speed = 38,
		upgradeBase = 900,
		style = { wood = "#CFE8F7", metal = "#8FD3FF", accent = "#FFFFFF", material = "Ice", shape = "classic" },
		description = "Aus ewigem Eis geschnitzt – rutschfrei und präzise.",
	},
	{
		id = "cat_frost",
		name = "Frost-Trebuchet",
		world = "frozen",
		order = 4,
		price = 400000,
		speed = 47,
		upgradeBase = 4000,
		style = { wood = "#5E7FA3", metal = "#DDE6F0", accent = "#8FD3FF", material = "Glacier", shape = "trebuchet" },
		description = "Ein gewaltiges Trebuchet mit Gegengewicht aus Gletschereis.",
	},
	{
		id = "cat_lianen",
		name = "Lianen-Schleuder",
		world = "jungle",
		order = 5,
		price = 4000000,
		speed = 58,
		upgradeBase = 40000,
		style = { wood = "#5E7A2E", metal = "#8A5A2B", accent = "#F2C94C", material = "Wood", shape = "sling" },
		description = "Gespannte Dschungellianen schleudern Eier weit über den Fluss.",
	},
	{
		id = "cat_tempel",
		name = "Tempel-Balliste",
		world = "jungle",
		order = 6,
		price = 15000000,
		speed = 72,
		upgradeBase = 150000,
		style = {
			wood = "#8A7A5A",
			metal = "#D9B44A",
			accent = "#2F9E3F",
			material = "Cobblestone",
			shape = "trebuchet",
		},
		description = "Eine uralte Steinballiste aus dem verborgenen Tempel.",
	},
	{
		id = "cat_obsidian",
		name = "Obsidian-Katapult",
		world = "volcano",
		order = 7,
		price = 200000000,
		speed = 89,
		upgradeBase = 2000000,
		style = {
			wood = "#20151F",
			metal = "#FF5A1F",
			accent = "#FFB300",
			material = "Basalt",
			glow = true,
			shape = "classic",
		},
		description = "Glühendes Vulkangestein, gehärtet in der Lava.",
	},
	{
		id = "cat_magma",
		name = "Magma-Kanone",
		world = "volcano",
		order = 8,
		price = 800000000,
		speed = 110,
		upgradeBase = 8000000,
		style = {
			wood = "#3A1A10",
			metal = "#FF3D00",
			accent = "#FFD600",
			material = "CrackedLava",
			glow = true,
			shape = "cannon",
		},
		description = "Eine Vulkankanone, die Eier mit Magmadruck abfeuert.",
	},
	{
		id = "cat_wolken",
		name = "Wolken-Schleuder",
		world = "sky",
		order = 9,
		price = 10000000000,
		speed = 136,
		upgradeBase = 100000000,
		style = { wood = "#FFFFFF", metal = "#FFD86B", accent = "#BFD8FF", material = "SmoothPlastic", shape = "sling" },
		description = "Federleicht und mit Windkraft gespannt.",
	},
	{
		id = "cat_sturm",
		name = "Sturm-Trebuchet",
		world = "sky",
		order = 10,
		price = 40000000000,
		speed = 168,
		upgradeBase = 400000000,
		style = {
			wood = "#5A6B8C",
			metal = "#FFF200",
			accent = "#2A4BFF",
			material = "Metal",
			glow = true,
			shape = "trebuchet",
		},
		description = "Gebaut aus Gewitterwolken, geladen mit Blitzen.",
	},
	{
		id = "cat_galaxie",
		name = "Galaxie-Katapult",
		world = "galaxy",
		order = 11,
		price = 500000000000,
		speed = 208,
		upgradeBase = 5000000000,
		style = {
			wood = "#140A33",
			metal = "#4DFFF3",
			accent = "#FF3BF5",
			material = "Glass",
			glow = true,
			shape = "classic",
		},
		description = "Schleudert Eier mit Sternenenergie in die Unendlichkeit.",
	},
	{
		id = "cat_quasar",
		name = "Quasar-Werfer",
		world = "galaxy",
		order = 12,
		price = 5000000000000,
		speed = 257,
		upgradeBase = 50000000000,
		style = {
			wood = "#050505",
			metal = "#B44DFF",
			accent = "#FFFFFF",
			material = "Neon",
			glow = true,
			shape = "cannon",
		},
		description = "Die stärkste Wurfmaschine des Universums.",
	},
}

local upgrades: { Upgrade } = {
	{
		id = "power",
		name = "Spannkraft",
		description = "+6 % Abwurfgeschwindigkeit pro Stufe",
		maxLevel = 25,
		costFactor = 1,
		growth = 1.32,
		perLevel = 0.06,
		icon = "💪",
	},
	{
		id = "reload",
		name = "Nachladen",
		description = "-3 % Nachladezeit pro Stufe",
		maxLevel = 20,
		costFactor = 1.6,
		growth = 1.36,
		perLevel = 0.03,
		icon = "⏱️",
	},
	{
		id = "luck",
		name = "Glück",
		description = "+5 % Schlüpfglück pro Stufe",
		maxLevel = 20,
		costFactor = 2.2,
		growth = 1.36,
		perLevel = 0.05,
		icon = "🍀",
	},
	{
		id = "coins",
		name = "Münzbonus",
		description = "+8 % Münzen pro Wurf und Stufe",
		maxLevel = 25,
		costFactor = 1.3,
		growth = 1.32,
		perLevel = 0.08,
		icon = "🪙",
	},
	{
		id = "aero",
		name = "Aerodynamik",
		description = "-3 % Luftwiderstand pro Stufe",
		maxLevel = 20,
		costFactor = 1.8,
		growth = 1.36,
		perLevel = 0.03,
		icon = "🌬️",
	},
}

local byId: { [string]: Catapult } = {}
for _, c in ipairs(catapults) do
	byId[c.id] = c
end
local upgradeById: { [string]: Upgrade } = {}
for _, u in ipairs(upgrades) do
	upgradeById[u.id] = u
end

-- Ausbaustufen nach der Summe aller Upgrades des Katapults: am Modell (Fahnen, Edelsteine,
-- Funkeln) und am Schild sichtbar
export type UpgradeTier = { need: number, name: string, color: string }
local upgradeTiers: { UpgradeTier } = {
	{ need = 10, name = "Bronze", color = "#D08A4A" },
	{ need = 30, name = "Silber", color = "#DDE6EE" },
	{ need = 60, name = "Gold", color = "#FFC83D" },
	{ need = 100, name = "Diamant", color = "#7FE8FF" },
}

return {
	List = catapults,
	ById = byId,
	Upgrades = upgrades,
	UpgradeById = upgradeById,
	UpgradeTiers = upgradeTiers,
	Default = "cat_holz",
}
