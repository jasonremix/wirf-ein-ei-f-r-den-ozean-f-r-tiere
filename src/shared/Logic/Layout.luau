--!strict
-- Geometrie der Spielwelt (in Studs). Server und Client nutzen dieselben Werte, damit
-- Inseln, Katapulte und Flugbahnen übereinstimmen. Reine Zahlen, keine Roblox-Typen.
--
-- Jede Welt ist eine "Zone" entlang der X-Achse. In jeder Zone liegen 8 Inselplätze nebeneinander,
-- dahinter ein Steg und die Hafen-Insel (Hub). Geworfen wird in Richtung +Z über den Ozean.

local Config = script.Parent.Parent.Config
local GameConfig = require(Config.GameConfig)
local Worlds = require(Config.Worlds)

local Layout = {}

Layout.HubOffsetZ = -250
Layout.HubSize = { x = 240, z = 150 }
Layout.BoardwalkZ = -112
Layout.BoardwalkWidth = 14
Layout.OceanMinZ = -420
Layout.OceanMaxZ = 2700
Layout.OceanHalfWidth = 900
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

function Layout.plotCenter(worldIndex: number, plot: number): (number, number, number)
	local ox, _, oz = Layout.zoneOrigin(worldIndex)
	local offset = (plot - (GameConfig.MaxPlots + 1) / 2) * GameConfig.PlotSpacing
	return ox + offset, GameConfig.IslandHeight, oz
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

-- Begrenzung einer Insel für Zutrittskontrolle (inkl. Katapultplattform)
function Layout.islandBounds(worldIndex: number, plot: number, islandSize: number): (number, number, number, number)
	local x, _, z = Layout.plotCenter(worldIndex, plot)
	local half = islandSize / 2 + Layout.IslandRim
	return x - half - 2, x + half + 2, z - half - 2, z + islandSize / 2 + Layout.CatapultGap + Layout.DeckSize / 2 + 2
end

return Layout
