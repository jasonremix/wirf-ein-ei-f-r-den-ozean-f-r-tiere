--!strict
-- Tägliche Belohnungen, Rebirth-Shop, Tränke (Boosts), Tier-Evolution und Tierlexikon.

export type DailyReward = { day: number, kind: string, amount: number, label: string, item: string? }
export type Perk = {
	id: string,
	name: string,
	description: string,
	maxLevel: number,
	baseCost: number,
	perLevel: number,
	icon: string,
}
export type Boost = {
	id: string,
	name: string,
	description: string,
	duration: number,
	gemPrice: number,
	multiplier: number,
	icon: string,
}
export type EvoTier = { tier: number, name: string, multiplier: number, color: string? }
-- Lexikon-Stufe einer Welt: Anteil gefundener Arten, Gems (× Weltfaktor), dauerhafter Münzbonus
export type CollectionTier = { share: number, gems: number, coinBonus: number? }

local daily: { DailyReward } = {
	{ day = 1, kind = "coins", amount = 600, label = "Münzen" },
	{ day = 2, kind = "gems", amount = 10, label = "10 Gems" },
	{ day = 3, kind = "eggs", amount = 3, label = "3 Labor-Eier" },
	{ day = 4, kind = "gems", amount = 25, label = "25 Gems" },
	{ day = 5, kind = "boost", amount = 1, item = "luck", label = "Glückstrank" },
	{ day = 6, kind = "coins", amount = 1800, label = "Viele Münzen" },
	{ day = 7, kind = "gems", amount = 75, label = "75 Gems + Bonus" },
}

local perks: { Perk } = {
	{
		id = "luck",
		name = "Glückspilz",
		description = "+10 % Glück pro Stufe",
		maxLevel = 15,
		baseCost = 1,
		perLevel = 0.10,
		icon = "🍀",
	},
	{
		id = "power",
		name = "Starker Arm",
		description = "+4 % Abwurfgeschwindigkeit pro Stufe",
		maxLevel = 15,
		baseCost = 1,
		perLevel = 0.04,
		icon = "💪",
	},
	{
		id = "coins",
		name = "Goldader",
		description = "+20 % Münzen pro Stufe",
		maxLevel = 20,
		baseCost = 1,
		perLevel = 0.20,
		icon = "🪙",
	},
	{
		id = "slots",
		name = "Großer Stall",
		description = "+20 Tierplätze pro Stufe",
		maxLevel = 15,
		baseCost = 1,
		perLevel = 20,
		icon = "🎒",
	},
	{
		id = "reload",
		name = "Schnellwurf",
		description = "-4 % Nachladezeit pro Stufe",
		maxLevel = 10,
		baseCost = 2,
		perLevel = 0.04,
		icon = "⏱️",
	},
	{
		id = "offline",
		name = "Zinseszins",
		description = "+8 % Offline-Rate pro Stufe",
		maxLevel = 10,
		baseCost = 1,
		perLevel = 0.08,
		icon = "🌙",
	},
	{
		id = "equip",
		name = "Rudelführer",
		description = "+1 ausrüstbares Tier pro Stufe",
		maxLevel = 3,
		baseCost = 5,
		perLevel = 1,
		icon = "🐾",
	},
}

local boosts: { Boost } = {
	{
		id = "coins",
		name = "Münztrank",
		description = "2x Münzen für 15 Minuten",
		duration = 900,
		gemPrice = 40,
		multiplier = 2,
		icon = "🪙",
	},
	{
		id = "luck",
		name = "Glückstrank",
		description = "2x Glück für 15 Minuten",
		duration = 900,
		gemPrice = 50,
		multiplier = 2,
		icon = "🍀",
	},
	{
		id = "power",
		name = "Krafttrank",
		description = "+25 % Wurfkraft für 10 Minuten",
		duration = 600,
		gemPrice = 60,
		multiplier = 1.25,
		icon = "💪",
	},
}

local evo: { EvoTier } = {
	{ tier = 0, name = "Normal", multiplier = 1 },
	{ tier = 1, name = "Gold", multiplier = 3, color = "#FFD54A" },
	{ tier = 2, name = "Diamant", multiplier = 8, color = "#A8F0FF" },
	{ tier = 3, name = "Regenbogen", multiplier = 20, color = "#FF7AF2" },
}

local perkById: { [string]: Perk } = {}
for _, p in ipairs(perks) do
	perkById[p.id] = p
end
local boostById: { [string]: Boost } = {}
for _, b in ipairs(boosts) do
	boostById[b.id] = b
end

return {
	Daily = daily,
	Perks = perks,
	PerkById = perkById,
	Boosts = boosts,
	BoostById = boostById,
	Evolution = evo,
	MaxEvo = 3,
	Collection = {
		Tiers = {
			{ share = 0.25, gems = 10 },
			{ share = 0.5, gems = 20 },
			{ share = 0.75, gems = 40 },
			{ share = 1, gems = 100, coinBonus = 0.05 }, -- Welt komplett: +5 % Münzen für immer
		} :: { CollectionTier },
		WorldGemScale = 0.5, -- +50 % Gems je weiterer Welt
	},
	Rebirth = {
		BaseCost = 5000000, -- Münzen für den ersten Rebirth
		CostGrowth = 8,
		CoinBonusPerRebirth = 0.5, -- +50 % Münzen pro Rebirth
		BaseRP = 1,
	},
}
