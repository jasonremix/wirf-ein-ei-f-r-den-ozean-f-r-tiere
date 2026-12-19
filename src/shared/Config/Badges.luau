--!strict
-- Roblox-Abzeichen. Die Bedingung jedes Abzeichens wird aus dem Spielerprofil gelesen
-- (Logic/BadgeRules), vergeben wird auf dem Server (Services/BadgeAwardService).
--
-- `id` ist die Abzeichen-ID auf Roblox, `image` das Bild-Asset des Abzeichens (für die Anzeige im
-- Spiel). Solange `id` 0 ist, ist das Abzeichen auf Roblox noch nicht angelegt und wird im Spiel
-- nicht vergeben. Symbole: assets/store/badges/<key>.png (512 × 512, Roblox schneidet sie rund zu).
--
-- Name und Beschreibung stehen genau so auf Roblox. Zahlen sind ausgeschrieben, weil der
-- Roblox-Textfilter Ziffern in Beschreibungen gern durch "#" ersetzt.

export type RuleKind = "joined" | "throws" | "distance" | "rarity" | "species" | "rebirths"
export type Rule = {
	kind: RuleKind,
	-- Mindestwert: Würfe, Meter, Seltenheitsstufe (Rarities.order), Tierarten oder Rebirths;
	-- "joined" ist mit jedem geladenen Spielstand erfüllt (min = 1)
	min: number,
}
export type Badge = {
	key: string,
	id: number,
	image: number,
	icon: string,
	color: string,
	name: string,
	description: string,
	rule: Rule,
}

local list: { Badge } = {
	-- früher "Willkommen bei GAME ON" (altes Abzeichen dieses Spiels, umgebaut)
	{
		key = "welcome",
		id = 3883569925560102,
		image = 120465386074577,
		icon = "👋",
		color = "#FF7A59",
		name = "Willkommen!",
		description = "Besuche das Spiel zum ersten Mal. Schön, dass du da bist!",
		rule = { kind = "joined", min = 1 },
	},
	{
		key = "firstThrow",
		id = 2961565962970951,
		image = 72658466762467,
		icon = "🥚",
		color = "#3FB6E8",
		name = "Erster Wurf",
		description = "Wirf dein erstes Ei über den Ozean.",
		rule = { kind = "throws", min = 1 },
	},
	{
		key = "kilometer",
		id = 2213548640041831,
		image = 103883189284315,
		icon = "🌊",
		color = "#18A99A",
		name = "Kilometer-Wurf",
		description = "Wirf ein Ei mindestens einen Kilometer weit über den Ozean.",
		rule = { kind = "distance", min = 1000 },
	},
	{
		key = "legendary",
		id = 44365946993544,
		image = 118520801325485,
		icon = "⭐",
		color = "#FFB52E",
		name = "Legendärer Fund",
		description = "Finde ein legendäres oder noch selteneres Tier.",
		rule = { kind = "rarity", min = 5 }, -- 5 = Legendär
	},
	{
		key = "collector",
		id = 472834233615411,
		image = 116505827645001,
		icon = "📖",
		color = "#8B5CF6",
		name = "Tier-Sammler",
		description = "Entdecke fünfundzwanzig verschiedene Tierarten für dein Tierlexikon.",
		rule = { kind = "species", min = 25 },
	},
	{
		key = "rebirth",
		id = 3279066361930741,
		image = 117777034791254,
		icon = "🔄",
		color = "#C04BE0",
		name = "Wiedergeburt",
		description = "Mach deine erste Wiedergeburt und starte stärker neu.",
		rule = { kind = "rebirths", min = 1 },
	},
}

local byKey: { [string]: Badge } = {}
for _, b in ipairs(list) do
	byKey[b.key] = b
end

return {
	List = list,
	ByKey = byKey,
}
