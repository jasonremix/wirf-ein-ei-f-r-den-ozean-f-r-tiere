--!strict
-- Kosmetik: Titel (über dem Kopf), Ei-Spuren, Ei-Skins und Katapult-Farben.
-- "unlock" beschreibt eine serverseitig geprüfte Bedingung, alternativ ein Gem-Preis.

export type Cosmetic = {
	id: string,
	slot: string, -- "title" | "trail" | "eggSkin" | "catapultSkin"
	name: string,
	price: number?, -- Gems
	unlock: { kind: string, value: number }?,
	color: string,
	color2: string?,
	text: string?,
	vipOnly: boolean?,
	event: string?,
}

local list: { Cosmetic } = {
	-- Titel
	{
		id = "title_neuling",
		slot = "title",
		name = "Neuling",
		text = "Neuling",
		color = "#FFFFFF",
		unlock = { kind = "level", value = 1 },
	},
	{
		id = "title_eierwerfer",
		slot = "title",
		name = "Eierwerfer",
		text = "Eierwerfer",
		color = "#FFE08A",
		unlock = { kind = "throws", value = 100 },
	},
	{
		id = "title_weitwurf",
		slot = "title",
		name = "Weitwurf-Profi",
		text = "Weitwurf-Profi",
		color = "#3FA9FF",
		unlock = { kind = "bestDistance", value = 1000 },
	},
	{
		id = "title_ozeanbezwinger",
		slot = "title",
		name = "Ozeanbezwinger",
		text = "Ozeanbezwinger",
		color = "#4DFFF3",
		unlock = { kind = "bestDistance", value = 10000 },
	},
	{
		id = "title_tierfreund",
		slot = "title",
		name = "Tierfreund",
		text = "Tierfreund",
		color = "#5BD15B",
		unlock = { kind = "hatched", value = 250 },
	},
	{
		id = "title_sammler",
		slot = "title",
		name = "Meistersammler",
		text = "Meistersammler",
		color = "#B45CFF",
		unlock = { kind = "hatched", value = 2500 },
	},
	{
		id = "title_wiedergeboren",
		slot = "title",
		name = "Wiedergeboren",
		text = "Wiedergeboren",
		color = "#FF8A3D",
		unlock = { kind = "rebirths", value = 1 },
	},
	{
		id = "title_phoenix",
		slot = "title",
		name = "Phönix",
		text = "Phönix",
		color = "#FF4F8B",
		unlock = { kind = "rebirths", value = 10 },
	},
	{
		id = "title_haendler",
		slot = "title",
		name = "Händler",
		text = "Händler",
		color = "#F2C94C",
		unlock = { kind = "trades", value = 10 },
	},
	{ id = "title_vip", slot = "title", name = "VIP", text = "⭐ VIP ⭐", color = "#FFD54A", vipOnly = true },
	{ id = "title_eiskoenig", slot = "title", name = "Eiskönig", text = "Eiskönig", color = "#8FD3FF", price = 150 },
	{ id = "title_legende", slot = "title", name = "Legende", text = "Legende", color = "#FF2E63", price = 600 },
	{
		id = "title_winter",
		slot = "title",
		name = "Winterzauber",
		text = "❄ Winterzauber ❄",
		color = "#E8F4FF",
		event = "winterzauber",
		price = 80,
	},
	{
		id = "title_silvester",
		slot = "title",
		name = "Neujahr 2027",
		text = "🎆 Neujahr 2027 🎆",
		color = "#FFD23F",
		event = "silvester",
		price = 80,
	},
	-- Ei-Spuren
	{
		id = "trail_weiss",
		slot = "trail",
		name = "Wolkenspur",
		color = "#FFFFFF",
		unlock = { kind = "level", value = 1 },
	},
	{
		id = "trail_regenbogen",
		slot = "trail",
		name = "Regenbogen",
		color = "#FF4F4F",
		color2 = "#3FA9FF",
		price = 200,
	},
	{ id = "trail_feuer", slot = "trail", name = "Feuerschweif", color = "#FF7A00", color2 = "#FFE000", price = 150 },
	{ id = "trail_sterne", slot = "trail", name = "Sternenstaub", color = "#4DFFF3", color2 = "#FF3BF5", price = 300 },
	{ id = "trail_herzen", slot = "trail", name = "Herzchen", color = "#FF7AB8", color2 = "#FFFFFF", price = 120 },
	{ id = "trail_gold", slot = "trail", name = "Goldstaub", color = "#FFD54A", color2 = "#FFF4C2", vipOnly = true },
	{
		id = "trail_schnee",
		slot = "trail",
		name = "Schneegestöber",
		color = "#E8F4FF",
		color2 = "#8FD3FF",
		unlock = { kind = "bestDistance", value = 500 },
	},
	-- Ei-Skins
	{
		id = "skin_normal",
		slot = "eggSkin",
		name = "Standard",
		color = "#FFFFFF",
		unlock = { kind = "level", value = 1 },
	},
	{ id = "skin_gold", slot = "eggSkin", name = "Goldei", color = "#FFD54A", price = 250 },
	{ id = "skin_diamant", slot = "eggSkin", name = "Diamantei", color = "#A8F0FF", price = 450 },
	{ id = "skin_galaxie", slot = "eggSkin", name = "Galaxie-Ei", color = "#3A1C8C", color2 = "#4DFFF3", price = 700 },
	{
		id = "skin_regenbogen",
		slot = "eggSkin",
		name = "Regenbogen-Ei",
		color = "#FF4F4F",
		color2 = "#3FA9FF",
		unlock = { kind = "hatched", value = 1000 },
	},
	-- Katapult-Farben
	{
		id = "cskin_standard",
		slot = "catapultSkin",
		name = "Standard",
		color = "#FFFFFF",
		unlock = { kind = "level", value = 1 },
	},
	{
		id = "cskin_pink",
		slot = "catapultSkin",
		name = "Zuckerwatte",
		color = "#FF9AD5",
		color2 = "#FFFFFF",
		price = 100,
	},
	{
		id = "cskin_schwarz",
		slot = "catapultSkin",
		name = "Mitternacht",
		color = "#1E1E2E",
		color2 = "#B45CFF",
		price = 180,
	},
	{
		id = "cskin_gold",
		slot = "catapultSkin",
		name = "Königlich",
		color = "#FFD54A",
		color2 = "#B8860B",
		vipOnly = true,
	},
}

local byId: { [string]: Cosmetic } = {}
for _, c in ipairs(list) do
	byId[c.id] = c
end

return {
	List = list,
	ById = byId,
	Slots = { "title", "trail", "eggSkin", "catapultSkin" },
	SlotNames = { title = "Titel", trail = "Ei-Spur", eggSkin = "Ei-Skin", catapultSkin = "Katapult-Farbe" },
	Defaults = {
		title = "title_neuling",
		trail = "trail_weiss",
		eggSkin = "skin_normal",
		catapultSkin = "cskin_standard",
	},
}
