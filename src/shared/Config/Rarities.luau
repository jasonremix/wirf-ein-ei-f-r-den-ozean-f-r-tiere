--!strict
-- Seltenheitsstufen der Tiere. "luckScale" ist der Exponent, mit dem Glück das Gewicht dieser
-- Stufe erhöht: Gewicht = Chance * Glück ^ luckScale. Seltenere Stufen profitieren stärker.

export type Rarity = {
	id: string,
	name: string,
	order: number,
	color: string,
	color2: string,
	luckScale: number,
	sizeScale: number,
	announce: boolean, -- serverweite Meldung beim Schlüpfen
	effect: string?,
}

local list: { Rarity } = {
	{
		id = "common",
		name = "Gewöhnlich",
		order = 1,
		color = "#B8C2CC",
		color2 = "#8A96A3",
		luckScale = 0,
		sizeScale = 1.0,
		announce = false,
	},
	{
		id = "uncommon",
		name = "Ungewöhnlich",
		order = 2,
		color = "#5BD15B",
		color2 = "#2E9E3A",
		luckScale = 0.25,
		sizeScale = 1.05,
		announce = false,
	},
	{
		id = "rare",
		name = "Selten",
		order = 3,
		color = "#3FA9FF",
		color2 = "#1C6FD1",
		luckScale = 0.6,
		sizeScale = 1.1,
		announce = false,
	},
	{
		id = "epic",
		name = "Episch",
		order = 4,
		color = "#B45CFF",
		color2 = "#7A2BD9",
		luckScale = 1.0,
		sizeScale = 1.15,
		announce = false,
		effect = "sparkle",
	},
	{
		id = "legendary",
		name = "Legendär",
		order = 5,
		color = "#FFB52E",
		color2 = "#E07B00",
		luckScale = 1.4,
		sizeScale = 1.25,
		announce = true,
		effect = "sparkle",
	},
	{
		id = "mythic",
		name = "Mythisch",
		order = 6,
		color = "#FF4F8B",
		color2 = "#C2185B",
		luckScale = 1.8,
		sizeScale = 1.35,
		announce = true,
		effect = "aura",
	},
	{
		id = "divine",
		name = "Göttlich",
		order = 7,
		color = "#7FFFF4",
		color2 = "#FFFFFF",
		luckScale = 2.2,
		sizeScale = 1.45,
		announce = true,
		effect = "aura",
	},
	{
		id = "secret",
		name = "Geheim",
		order = 8,
		color = "#222222",
		color2 = "#FF3BF5",
		luckScale = 2.6,
		sizeScale = 1.6,
		announce = true,
		effect = "rainbow",
	},
	{
		id = "exclusive",
		name = "Exklusiv",
		order = 9,
		color = "#FF2E63",
		color2 = "#FFD32E",
		luckScale = 1.6,
		sizeScale = 1.4,
		announce = true,
		effect = "rainbow",
	},
}

local byId: { [string]: Rarity } = {}
for _, r in ipairs(list) do
	byId[r.id] = r
end

return {
	List = list,
	ById = byId,
}
