--!strict
-- Alle Wirtschafts- und Fortschrittsformeln an einer Stelle. Reine Funktionen ohne Seiteneffekte.
-- Wird von Server (Berechnung) und Client (Anzeige) gleichermaßen verwendet.

local Config = script.Parent.Parent.Config
local GameConfig = require(Config.GameConfig)
local Catapults = require(Config.Catapults)
local Buildings = require(Config.Buildings)
local Progression = require(Config.Progression)
local Worlds = require(Config.Worlds)

local Formulas = {}

local function finite(n: number): number
	if n ~= n or n == math.huge or n == -math.huge then
		return 0
	end
	return n
end
Formulas.finite = finite

-- Kraftmesser: glatte Schwingung zwischen MeterMin und 1. Bei elapsed = Period/2 maximal.
function Formulas.meterValue(elapsed: number): number
	local t = GameConfig.Throw
	local phase = (elapsed % t.MeterPeriod) / t.MeterPeriod
	return t.MeterMin + (1 - t.MeterMin) * (0.5 - 0.5 * math.cos(2 * math.pi * phase))
end

-- Upgrade-Kosten eines Katapults für die NÄCHSTE Stufe (level = aktuelle Stufe)
function Formulas.upgradeCost(catapultId: string, upgradeId: string, level: number): number
	local cat = Catapults.ById[catapultId]
	local upg = Catapults.UpgradeById[upgradeId]
	if not cat or not upg then
		return math.huge
	end
	return math.floor(cat.upgradeBase * upg.costFactor * upg.growth ^ level)
end

function Formulas.stationPrice(ownedCount: number): number
	local b = Buildings.ById.station
	return math.floor(b.basePrice * b.growth ^ ownedCount)
end

-- Stations-Upgrade skaliert mit der höchsten freigeschalteten Welt (verhindert Billig-Exploits)
function Formulas.stationUpgradeCost(level: number, highestWorldIndex: number): number
	local w = Worlds.List[math.clamp(highestWorldIndex, 1, #Worlds.List)]
	return math.floor(200 * 2 ^ (level - 1) * w.incomeMultiplier)
end

-- Kosten für einzigartige Gebäude: Stufe 1 = Kauf, danach Upgrade auf level+1
function Formulas.buildingCost(buildingId: string, targetLevel: number): number
	local b = Buildings.ById[buildingId]
	if not b then
		return math.huge
	end
	return math.floor(b.basePrice * b.growth ^ (targetLevel - 1))
end

function Formulas.expansionPrice(targetLevel: number): number
	local e = Buildings.Expansions[targetLevel]
	return if e then e.price else math.huge
end

function Formulas.rebirthCost(rebirths: number): number
	local r = Progression.Rebirth
	return math.floor(r.BaseCost * r.CostGrowth ^ rebirths)
end

function Formulas.rebirthPoints(rebirths: number): number
	return Progression.Rebirth.BaseRP + math.floor(rebirths / 2)
end

function Formulas.perkCost(perkId: string, level: number): number
	local p = Progression.PerkById[perkId]
	if not p then
		return math.huge
	end
	return p.baseCost * (level + 1)
end

-- XP, die für den Aufstieg VON level auf level+1 nötig ist
function Formulas.xpForLevel(level: number): number
	return math.floor(40 * level ^ 1.6)
end

function Formulas.xpFromThrow(distance: number): number
	return math.floor(4 + math.sqrt(math.max(0, distance)))
end

function Formulas.levelUpGems(newLevel: number): number
	return 3 + math.floor(newLevel / 5)
end

-- Glücksbonus durch Wurfweite
function Formulas.distanceLuck(distance: number): number
	return 1 + 0.35 * math.log10(1 + math.max(0, distance) / 50)
end

function Formulas.eventTokens(distance: number): number
	return 1 + math.floor(math.log10(1 + math.max(0, distance) / 25))
end

-- Gems für einen neuen persönlichen Rekord
function Formulas.recordGems(distance: number): number
	return 2 + math.floor(math.log10(math.max(10, distance)))
end

function Formulas.visitorTip(ownerIncomePerSecond: number, guesthouseLevel: number): number
	local v = GameConfig.Visit
	return math.floor(math.max(v.MinTip, ownerIncomePerSecond * v.TipSeconds) * (1 + 0.25 * guesthouseLevel))
end

-- Eier-Labor
function Formulas.labInterval(level: number): number
	return math.max(240, 900 - 45 * level)
end
function Formulas.labCapacity(level: number): number
	return 1 + level
end

-- Münzbelohnung der Tagesbelohnung skaliert mit dem Fortschritt
function Formulas.dailyCoins(base: number, highestWorldIndex: number, rebirths: number): number
	local w = Worlds.List[math.clamp(highestWorldIndex, 1, #Worlds.List)]
	return math.floor(base * w.coinMultiplier * (1 + rebirths * Progression.Rebirth.CoinBonusPerRebirth))
end

-- Einkommen eines Tieres auf einer Station
function Formulas.petIncome(baseIncome: number, evo: number, stationLevel: number): number
	local tier = Progression.Evolution[evo + 1]
	local mult = if tier then tier.multiplier else 1
	return baseIncome * mult * (1 + Buildings.StationLevelBonus * (math.max(1, stationLevel) - 1))
end

function Formulas.petPower(basePower: number, evo: number): number
	local tier = Progression.Evolution[evo + 1]
	return basePower * (if tier then tier.multiplier else 1)
end

-- Kodierung großer Zahlen für OrderedDataStores (nur Ganzzahlen erlaubt)
function Formulas.encodeLeaderboard(value: number): number
	value = math.max(0, finite(value))
	if value < 1e9 then
		return math.floor(value)
	end
	-- oberhalb von 1 Mrd. logarithmisch, Offset sorgt für Monotonie
	return math.floor(1e9 + math.log10(value / 1e9) * 1e8)
end

function Formulas.decodeLeaderboard(stored: number): number
	if stored < 1e9 then
		return stored
	end
	return 1e9 * 10 ^ ((stored - 1e9) / 1e8)
end

return Formulas
