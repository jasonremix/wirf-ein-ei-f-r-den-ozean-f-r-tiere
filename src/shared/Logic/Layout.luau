--!strict
-- Geometrie der Spielwelt (in Studs). Server und Client nutzen dieselben Werte, damit
-- Inseln, Katapulte und Flugbahnen übereinstimmen. Reine Zahlen, keine Roblox-Typen.
--
-- Jede Welt ist eine "Zone" entlang der X-Achse. In jeder Zone liegt eine Inselstadt aus
-- PlotColumns × PlotRows Grundstücken: Reihe 0 an der Küste (z = 0), die weiteren Reihen dahinter
-- (-Z), hinter jeder Reihe ein Steg, ganz hinten die Hafen-Insel (Hub). Geworfen wird in Richtung
-- +Z über den Ozean; gemessen wird ab der Küstenlinie, darum fliegen Eier hinterer Reihen über die
-- vorderen Inseln hinweg. Grundstücke werden von der Mitte der vorderen Reihe aus vergeben.

local Config = script.Parent.Parent.Config
local GameConfig = require(Config.GameConfig)
local Worlds = require(Config.Worlds)

local Layout = {}

Layout.Columns = GameConfig.PlotColumns
Layout.Rows = GameConfig.PlotRows
Layout.TownWidth = GameConfig.PlotColumns * GameConfig.PlotSpacing -- Breite der Inselstadt (X)
Layout.BackRowZ = -(GameConfig.PlotRows - 1) * GameConfig.RowSpacing
Layout.HubOffsetZ = Layout.BackRowZ - 250
Layout.HubSize = { x = 240, z = 150 }
Layout.BoardwalkBehind = 112 -- Steg liegt so weit hinter der Inselmitte seiner Reihe
Layout.BoardwalkZ = -Layout.BoardwalkBehind -- Steg der vordersten Reihe
Layout.BoardwalkWidth = 14
Layout.OceanMinZ = Layout.HubOffsetZ - 170
Layout.OceanMaxZ = 2700
Layout.OceanHalfWidth = math.max(900, Layout.TownWidth / 2 + 200)
Layout.CoastZ = 60 -- Küstenlinie (0 m) vor der vordersten Reihe
Layout.CatapultGap = 12 -- Abstand Inselrand -> Katapultmitte
Layout.IslandRim = 8 -- begehbarer Rand um das Baufeld (Spawn, Schild, Sammelfeld)
Layout.DeckSize = 20 -- Katapult-Plattform
Layout.CatapultHeight = 6 -- Abwurfhöhe über der Insel (Studs)
Layout.MetersPerStudHeight = 0.28

function Layout.zoneOrigin(worldIndex: number): (number, number, number)
	return (worldIndex - 1) * GameConfig.ZoneSpacing, 0, 0
end

function Layout.worldIndexAt(x: number): number
	local idx = math.floor((x + GameConfig.ZoneSpacing / 2) / GameConfig.ZoneSpacing) + 1
	return math.clamp(idx, 1, #Worlds.List)
end

-- Spalte (0-basiert) und Reihe (0 = Küste) eines Grundstücks. Innerhalb einer Reihe wird von der
-- Mitte nach außen vergeben (1 = Mitte, 2 = rechts daneben, 3 = links daneben, ...), damit wenige
-- Spieler nah beieinander wohnen.
function Layout.plotSlot(plot: number): (number, number)
	local cols = GameConfig.PlotColumns
	local i = math.clamp(math.floor(plot), 1, GameConfig.MaxPlots) - 1
	local row = math.floor(i / cols)
	local k = i % cols
	local center = math.floor((cols - 1) / 2)
	local step = math.floor((k + 1) / 2)
	local col = if k % 2 == 1 then center + step else center - step
	return math.clamp(col, 0, cols - 1), row
end

-- Z-Mitte einer Reihe (relativ zum Zonenursprung)
function Layout.rowZ(row: number): number
	return -row * GameConfig.RowSpacing
end

function Layout.plotCenter(worldIndex: number, plot: number): (number, number, number)
	local ox, _, oz = Layout.zoneOrigin(worldIndex)
	local col, row = Layout.plotSlot(plot)
	local offset = (col - (GameConfig.PlotColumns - 1) / 2) * GameConfig.PlotSpacing
	return ox + offset, GameConfig.IslandHeight, oz + Layout.rowZ(row)
end

-- Reihe eines Grundstücks und Z des Stegs dahinter
function Layout.boardwalkZ(row: number): number
	return Layout.rowZ(row) - Layout.BoardwalkBehind
end

function Layout.hubCenter(worldIndex: number): (number, number, number)
	local ox, _, oz = Layout.zoneOrigin(worldIndex)
	return ox, GameConfig.IslandHeight, oz + Layout.HubOffsetZ
end

-- Mittelpunkt des Katapults einer Insel (abhängig von der Inselgröße)
function Layout.catapultPosition(worldIndex: number, plot: number, islandSize: number): (number, number, number)
	local x, y, z = Layout.plotCenter(worldIndex, plot)
	return x, y, z + islandSize / 2 + Layout.CatapultGap
end

-- Spawnpunkt des Besitzers / der Besucher (hinterer Inselrand, außerhalb des Baufelds)
function Layout.islandSpawn(worldIndex: number, plot: number, islandSize: number): (number, number, number)
	local x, y, z = Layout.plotCenter(worldIndex, plot)
	return x, y + 4, z - islandSize / 2 - Layout.IslandRim / 2
end

-- Aufschlag eines Wurfs (z): Weite zählt ab der Küste, egal aus welcher Reihe geworfen wird
function Layout.landingZ(x: number, z: number, studs: number): number
	local _, _, oz = Layout.zoneOrigin(Layout.worldIndexAt(x))
	return math.max(oz + Layout.CoastZ + studs, z + 12)
end

-- Begrenzung einer Insel für Zutrittskontrolle (inkl. Katapultplattform)
function Layout.islandBounds(worldIndex: number, plot: number, islandSize: number): (number, number, number, number)
	local x, _, z = Layout.plotCenter(worldIndex, plot)
	local half = islandSize / 2 + Layout.IslandRim
	return x - half - 2, x + half + 2, z - half - 2, z + islandSize / 2 + Layout.CatapultGap + Layout.DeckSize / 2 + 2
end

return Layout
