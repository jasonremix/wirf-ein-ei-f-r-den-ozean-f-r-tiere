--!nocheck
-- Exportiert prozedurale Modelle als JSON (Teile mit Form, Größe, Lage, Farbe) für eine
-- grobe Vorschau-Darstellung außerhalb von Roblox (tests/tools/render_models.py).
-- Aufruf: lune run tests/run.luau --script tests/tools/dump_models.luau <ausgabe.json> <art> <id,id,...>

local Shared = game:GetService("ReplicatedStorage").Shared
local out, kind, idList = ARGS[1], ARGS[2], ARGS[3]

local function build(id)
	if kind == "animal" then
		local name, evo = string.match(id, "^([^:]+):?(%d*)$")
		return require(Shared.Visual.AnimalModels).build(name, tonumber(evo) or 0)
	elseif kind == "egg" then
		return require(Shared.Visual.EggModels).build(id)
	elseif kind == "catapult" then
		return require(Shared.Visual.CatapultModels).build(id)
	elseif kind == "building" then
		local name, level = string.match(id, "^([^:]+):?(%d*)$")
		return require(Shared.Visual.BuildingModels).build(name, tonumber(level) or 1, 6)
	elseif kind == "decoration" then
		return require(Shared.Visual.DecorationModels).build(id, 6)
	elseif kind == "prop" then
		return require(Shared.Visual.Props).build(id, 1)
	end
	error("unbekannte Art " .. tostring(kind))
end

local function hex(c)
	return string.format(
		"#%02X%02X%02X",
		math.floor(c.R * 255 + 0.5),
		math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5)
	)
end

local parts = {}
local models = {}
for id in string.gmatch(idList, "[^,]+") do
	local model = build(id)
	local list = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.95 then
			local shape = "block"
			if d:IsA("WedgePart") then
				shape = "wedge"
			elseif d:IsA("CornerWedgePart") then
				shape = "block"
			elseif d:FindFirstChildOfClass("SpecialMesh") then
				shape = "ellipsoid"
			elseif d.Shape == Enum.PartType.Ball then
				shape = "ball"
			elseif d.Shape == Enum.PartType.Cylinder then
				shape = "cylinder"
			end
			local cf = d.CFrame
			local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
			table.insert(
				list,
				string.format(
					'{"s":"%s","size":[%.3f,%.3f,%.3f],"p":[%.3f,%.3f,%.3f],"r":[%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f],"c":"%s","t":%.2f}',
					shape,
					d.Size.X,
					d.Size.Y,
					d.Size.Z,
					x,
					y,
					z,
					r00,
					r01,
					r02,
					r10,
					r11,
					r12,
					r20,
					r21,
					r22,
					hex(d.Color),
					d.Transparency
				)
			)
		end
	end
	table.insert(models, string.format('{"id":"%s","parts":[%s]}', id, table.concat(list, ",")))
end
writeFile(out, "[" .. table.concat(models, ",") .. "]")
print("geschrieben: " .. out)
