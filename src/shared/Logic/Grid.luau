--!strict
-- Raster-Logik der Tycoon-Insel: Platzierungsprüfung, Überlappung und Umrechnung in Studs.
-- Koordinaten (x, z) sind 0-basierte Zellindizes ab der Ecke (-X, -Z) des Rasters.

local Config = script.Parent.Parent.Config
local Buildings = require(Config.Buildings)
local GameConfig = require(Config.GameConfig)

local Grid = {}

function Grid.cells(expansionLevel: number): number
	local e = Buildings.Expansions[math.clamp(expansionLevel, 1, #Buildings.Expansions)]
	return e.cells
end

function Grid.itemSize(kind: string, id: string): number?
	if kind == "building" then
		local b = Buildings.ById[id]
		return b and b.size
	elseif kind == "decoration" then
		local d = Buildings.DecorationById[id]
		return d and d.size
	end
	return nil
end

local function overlaps(ax: number, az: number, as: number, bx: number, bz: number, bs: number): boolean
	return ax < bx + bs and bx < ax + as and az < bz + bs and bz < az + as
end

-- Prüft, ob ein Objekt an (x, z) platziert werden darf. ignoreId: beim Verschieben das Objekt selbst.
function Grid.canPlace(
	island: any,
	kind: string,
	id: string,
	x: number,
	z: number,
	ignoreId: string?
): (boolean, string?)
	local size = Grid.itemSize(kind, id)
	if not size then
		return false, "Unbekanntes Objekt"
	end
	if x ~= math.floor(x) or z ~= math.floor(z) then
		return false, "Ungültige Position"
	end
	local n = Grid.cells(island.expansion)
	if x < 0 or z < 0 or x + size > n or z + size > n then
		return false, "Außerhalb der Insel"
	end
	for itemId, item in pairs(island.items) do
		if itemId ~= ignoreId then
			local s = Grid.itemSize(item.kind, item.id) or 1
			if overlaps(x, z, size, item.x, item.z, s) then
				return false, "Der Platz ist belegt"
			end
		end
	end
	return true, nil
end

-- Sucht den ersten freien Platz (für automatische Platzierung)
function Grid.findFree(island: any, kind: string, id: string): (number?, number?)
	local size = Grid.itemSize(kind, id)
	if not size then
		return nil, nil
	end
	local n = Grid.cells(island.expansion)
	for z = 0, n - size do
		for x = 0, n - size do
			if Grid.canPlace(island, kind, id, x, z, nil) then
				return x, z
			end
		end
	end
	return nil, nil
end

-- Mittelpunkt eines Objekts relativ zur Inselmitte in Studs (X, Z)
function Grid.toLocal(x: number, z: number, size: number, expansionLevel: number): (number, number)
	local n = Grid.cells(expansionLevel)
	local cs = GameConfig.CellSize
	return (x + size / 2 - n / 2) * cs, (z + size / 2 - n / 2) * cs
end

-- Umkehrung: lokale Studs -> Zelle (linke obere Ecke des Objekts)
function Grid.fromLocal(lx: number, lz: number, size: number, expansionLevel: number): (number, number)
	local n = Grid.cells(expansionLevel)
	local cs = GameConfig.CellSize
	local x = math.floor(lx / cs + n / 2 - size / 2 + 0.5)
	local z = math.floor(lz / cs + n / 2 - size / 2 + 0.5)
	return x, z
end

function Grid.islandSize(expansionLevel: number): number
	return Grid.cells(expansionLevel) * GameConfig.CellSize
end

return Grid
