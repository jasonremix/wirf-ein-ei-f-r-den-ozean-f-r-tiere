--!strict
-- Gamepässe und Entwicklerprodukte.
-- WICHTIG: Die IDs müssen nach dem Anlegen im Creator Dashboard eingetragen werden.
-- Eine ID von 0 bedeutet "nicht konfiguriert": Der Kaufknopf zeigt dann "Bald verfügbar".

export type Gamepass = {
	key: string,
	id: number,
	name: string,
	description: string,
	robux: number, -- nur zur Anzeige, der echte Preis kommt aus dem Dashboard
	icon: string,
}

export type Product = {
	key: string,
	id: number,
	name: string,
	description: string,
	robux: number,
	gems: number?,
	coinSeconds: number?, -- Münzpaket: Einkommen * Sekunden (mind. minCoins)
	minCoins: number?,
	boost: string?,
	icon: string,
}

local gamepasses: { Gamepass } = {
	{
		key = "vip",
		id = 2126130770,
		name = "VIP",
		description = "+25 % Münzen, doppelte tägliche Gems, VIP-Titel, VIP-Lounge und goldener Chat-Tag.",
		robux = 399,
		icon = "👑",
	},
	{
		key = "doubleCoins",
		id = 2124068837,
		name = "2x Münzen",
		description = "Verdoppelt alle Münzen aus Würfen und Tieren.",
		robux = 249,
		icon = "🪙",
	},
	{
		key = "superLuck",
		id = 2124182787,
		name = "Super-Glück",
		description = "+50 % Glück beim Schlüpfen.",
		robux = 299,
		icon = "🍀",
	},
	{
		key = "petStorage",
		id = 2125599205,
		name = "+150 Tierplätze",
		description = "Mehr Platz im Tierinventar.",
		robux = 149,
		icon = "🎒",
	},
	{
		key = "extraEquip",
		id = 2126796572,
		name = "+3 Tiere ausrüsten",
		description = "Rüste drei zusätzliche Tiere gleichzeitig aus.",
		robux = 349,
		icon = "🐾",
	},
	{
		key = "autoCollect",
		id = 2124043041,
		name = "Auto-Einsammeln",
		description = "Tiereinkommen landet automatisch in deiner Geldbörse.",
		robux = 99,
		icon = "🧲",
	},
	{
		key = "autoThrow",
		id = 2123911059,
		name = "Auto-Wurf",
		description = "Das Katapult lädt und wirft automatisch mit perfektem Timing.",
		robux = 199,
		icon = "🔁",
	},
	{
		key = "fastReload",
		id = 2123886968,
		name = "Schnelles Nachladen",
		description = "-35 % Nachladezeit des Katapults.",
		robux = 149,
		icon = "⚡",
	},
	{
		key = "offlinePro",
		id = 2123789134,
		name = "Offline-Profi",
		description = "100 % Offline-Einnahmen und +12 Stunden Speicher.",
		robux = 129,
		icon = "🌙",
	},
}

local products: { Product } = {
	{
		key = "gems_small",
		id = 3746658469,
		name = "Handvoll Gems",
		description = "120 Gems",
		robux = 49,
		gems = 120,
		icon = "💎",
	},
	{
		key = "gems_medium",
		id = 3746658475,
		name = "Beutel Gems",
		description = "650 Gems",
		robux = 199,
		gems = 650,
		icon = "💎",
	},
	{
		key = "gems_large",
		id = 3746658490,
		name = "Truhe Gems",
		description = "1.500 Gems",
		robux = 399,
		gems = 1500,
		icon = "💎",
	},
	{
		key = "gems_huge",
		id = 3746658499,
		name = "Schatz an Gems",
		description = "4.000 Gems",
		robux = 899,
		gems = 4000,
		icon = "💎",
	},
	{
		key = "coins_pack",
		id = 3746658511,
		name = "Münzregen",
		description = "Münzen im Wert von 30 Minuten Einkommen.",
		robux = 79,
		coinSeconds = 1800,
		minCoins = 2500,
		icon = "🪙",
	},
	{
		key = "luck_pack",
		id = 3746658522,
		name = "Glücks-Paket",
		description = "3 Glückstränke (je 2x Glück für 15 Minuten).",
		robux = 99,
		boost = "luck",
		icon = "🍀",
	},
}

local passByKey: { [string]: Gamepass } = {}
local passById: { [number]: Gamepass } = {}
for _, p in ipairs(gamepasses) do
	passByKey[p.key] = p
	if p.id ~= 0 then
		passById[p.id] = p
	end
end
local productByKey: { [string]: Product } = {}
local productById: { [number]: Product } = {}
for _, p in ipairs(products) do
	productByKey[p.key] = p
	if p.id ~= 0 then
		productById[p.id] = p
	end
end

return {
	Gamepasses = gamepasses,
	PassByKey = passByKey,
	PassById = passById,
	Products = products,
	ProductByKey = productByKey,
	ProductById = productById,
	-- Nur in Roblox Studio wirksam: alle Gamepässe zum Testen freischalten.
	StudioGrantAllPasses = false,
	Effects = {
		vipCoins = 0.25,
		doubleCoins = 1.0,
		superLuck = 0.5,
		petStorage = 150,
		extraEquip = 3,
		fastReload = 0.35,
		offlineProHours = 12,
	},
}
