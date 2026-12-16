--!strict
-- Smooth Terrain (Wasser mit Wellen, Sand unter Wasser) aus Code. Ohne Workspace (Lune-Tests,
-- Vorschau) werden die Aufrufe nur protokolliert: Ist TerrainKit.log eine Tabelle, wird jede
-- Operation dort angehängt.

local TerrainKit = {}

export type Op = { kind: string, cf: CFrame, size: Vector3, material: Enum.Material }

TerrainKit.log = nil :: { Op }?

-- Größte Kantenlänge eines FillBlock-Aufrufs (große Flächen werden gekachelt)
TerrainKit.Tile = 512

local function terrain(): Terrain?
	local ok, t = pcall(function()
		return (game:GetService("Workspace") :: any).Terrain
	end)
	if ok and typeof(t) == "Instance" and (t :: Instance):IsA("Terrain") then
		return t :: Terrain
	end
	return nil
end
TerrainKit.terrain = terrain

local function record(kind: string, cf: CFrame, size: Vector3, material: Enum.Material)
	local log = TerrainKit.log
	if log then
		table.insert(log, { kind = kind, cf = cf, size = size, material = material })
	end
end

-- Quader (große Flächen werden in Kacheln zerlegt)
function TerrainKit.block(cf: CFrame, size: Vector3, material: Enum.Material)
	record("block", cf, size, material)
	local t = terrain()
	if not t then
		return
	end
	local tile = TerrainKit.Tile
	local nx = math.max(1, math.ceil(size.X / tile))
	local nz = math.max(1, math.ceil(size.Z / tile))
	local sx, sz = size.X / nx, size.Z / nz
	for i = 0, nx - 1 do
		for j = 0, nz - 1 do
			local offset = Vector3.new(-size.X / 2 + sx * (i + 0.5), 0, -size.Z / 2 + sz * (j + 0.5))
			pcall(function()
				t:FillBlock(cf * CFrame.new(offset), Vector3.new(sx, size.Y, sz), material)
			end)
		end
	end
end

function TerrainKit.ball(center: Vector3, radius: number, material: Enum.Material)
	record("ball", CFrame.new(center), Vector3.new(radius * 2, radius * 2, radius * 2), material)
	local t = terrain()
	if t then
		pcall(function()
			t:FillBall(center, radius, material)
		end)
	end
end

-- Senkrechter Zylinder (Achse = Y der CFrame)
function TerrainKit.cylinder(cf: CFrame, height: number, radius: number, material: Enum.Material)
	record("cylinder", cf, Vector3.new(radius * 2, height, radius * 2), material)
	local t = terrain()
	if t then
		pcall(function()
			t:FillCylinder(cf, height, radius, material)
		end)
	end
end

-- Abgerundete Platte (Rechteck mit runden Ecken), Oberkante top, Unterkante bottom
function TerrainKit.roundedSlab(
	cx: number,
	cz: number,
	w: number,
	d: number,
	radius: number,
	bottom: number,
	top: number,
	material: Enum.Material
)
	local r = math.min(radius, w / 2, d / 2)
	local h = top - bottom
	local y = (top + bottom) / 2
	if w - 2 * r > 0.5 then
		TerrainKit.block(CFrame.new(cx, y, cz), Vector3.new(w - 2 * r, h, d), material)
	end
	if d - 2 * r > 0.5 then
		TerrainKit.block(CFrame.new(cx, y, cz), Vector3.new(w, h, d - 2 * r), material)
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			TerrainKit.cylinder(CFrame.new(cx + sx * (w / 2 - r), y, cz + sz * (d / 2 - r)), h, r, material)
		end
	end
end

-- Farbe eines Terrain-Materials (wirkt für das ganze Spiel)
function TerrainKit.setColor(material: Enum.Material, color: Color3)
	local t = terrain()
	if t then
		pcall(function()
			t:SetMaterialColor(material, color)
		end)
	end
end

return TerrainKit
