--!strict
-- Katapultmodelle in vier Bauformen: klassisch (Torsion), Trebuchet, Kanone, Riesenschleuder.
-- Ursprung = Bodenmitte, Wurfrichtung = +Z.
--
-- Der bewegliche Teil ist das Untermodell "Arm" (Primärteil "Pivot"). Animation:
--   arm:PivotTo(root.CFrame * CFrame.new(PivotOffset) * CFrame.Angles(winkel, 0, 0))
-- mit den Attributen RestAngle (geladen) und FireAngle (abgefeuert) in Radiant.
-- Das Teil "EggSlot" im Arm markiert die Position des geladenen Eis.

local Config = script.Parent.Parent.Config
local Catapults = require(Config.Catapults)
local Cosmetics = require(Config.Cosmetics)
local Util = require(script.Parent.Util)

local CatapultModels = {}

type Ctx = {
	model: Model,
	arm: Model,
	wood: Color3,
	metal: Color3,
	accent: Color3,
	material: Enum.Material,
	glow: boolean,
}

local function p(
	parent: Instance,
	name: string,
	shape: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): BasePart
	return Util.part(parent, { name = name, shape = shape, size = size, cf = cf, color = color, material = material })
end

local function accentMaterial(c: Ctx): Enum.Material
	return if c.glow then Enum.Material.Neon else Enum.Material.Metal
end

local function wheel(c: Ctx, pos: Vector3, radius: number)
	p(c.model, "Wheel", "cylinder", Vector3.new(0.6, radius * 2, radius * 2), CFrame.new(pos), c.wood, c.material)
	p(
		c.model,
		"Hub",
		"cylinder",
		Vector3.new(0.75, radius * 0.6, radius * 0.6),
		CFrame.new(pos),
		c.metal,
		Enum.Material.Metal
	)
	for i = 0, 1 do
		p(
			c.model,
			"Spoke",
			"block",
			Vector3.new(0.65, radius * 1.8, 0.25),
			CFrame.new(pos) * CFrame.Angles(i * math.pi / 2, 0, 0),
			c.metal,
			Enum.Material.Metal
		)
	end
end

-- Arm-Teile werden relativ zum Drehpunkt (lokales +Y = Armrichtung) erzeugt
local function armPart(
	c: Ctx,
	pivot: CFrame,
	name: string,
	shape: string,
	size: Vector3,
	localCf: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): BasePart
	local part = p(c.arm, name, shape, size, pivot * localCf, color, material)
	if transparency then
		part.Transparency = transparency
	end
	return part
end

local Shapes: { [string]: (c: Ctx) -> (Vector3, number, number, CFrame) } = {}

-- Rückgabe: Drehpunkt (relativ zur Wurzel), Ruhewinkel, Abschusswinkel, lokale Lage des Eis
Shapes.classic = function(c)
	for _, sx in ipairs({ -1, 1 }) do
		p(c.model, "Frame", "block", Vector3.new(0.9, 0.9, 11), CFrame.new(sx * 2.2, 1.5, 0), c.wood, c.material)
		wheel(c, Vector3.new(sx * 2.95, 1.25, 3.6), 1.25)
		wheel(c, Vector3.new(sx * 2.95, 1.25, -3.6), 1.25)
		p(c.model, "Post", "block", Vector3.new(0.9, 5, 0.9), CFrame.new(sx * 1.6, 4.4, 0.9), c.wood, c.material)
		p(
			c.model,
			"Brace",
			"block",
			Vector3.new(0.6, 4.2, 0.6),
			CFrame.new(sx * 1.6, 3.6, 2.4) * CFrame.Angles(math.rad(35), 0, 0),
			c.wood,
			c.material
		)
	end
	for _, z in ipairs({ -5, 0, 5 }) do
		p(c.model, "Cross", "block", Vector3.new(5.3, 0.8, 0.8), CFrame.new(0, 1.5, z), c.wood, c.material)
	end
	p(c.model, "StopBar", "block", Vector3.new(4.1, 0.9, 0.9), CFrame.new(0, 6.6, 0.9), c.accent, accentMaterial(c))
	p(
		c.model,
		"Torsion",
		"cylinder",
		Vector3.new(3.4, 1.3, 1.3),
		CFrame.new(0, 2.6, -0.6),
		c.accent,
		Enum.Material.Fabric
	)
	local pivotOffset = Vector3.new(0, 2.6, -0.6)
	return pivotOffset, math.rad(-72), math.rad(14), CFrame.new(0, 7.3, 1.05)
end

Shapes.trebuchet = function(c)
	p(c.model, "Base", "block", Vector3.new(7, 0.9, 12), CFrame.new(0, 0.45, 0), c.wood, c.material)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			p(
				c.model,
				"Leg",
				"block",
				Vector3.new(0.9, 8.9, 0.9),
				CFrame.new(sx * 1.9, 4.9, sz * 1.45) * CFrame.Angles(math.rad(sz * 19), 0, 0),
				c.wood,
				c.material
			)
		end
		p(
			c.model,
			"Rail",
			"block",
			Vector3.new(0.7, 0.7, 11),
			CFrame.new(sx * 3.1, 1.25, 0),
			c.metal,
			Enum.Material.Metal
		)
	end
	p(c.model, "Axle", "cylinder", Vector3.new(4.6, 0.8, 0.8), CFrame.new(0, 9, 0), c.metal, Enum.Material.Metal)
	local pivotOffset = Vector3.new(0, 9, 0)
	return pivotOffset, math.rad(-125), math.rad(40), CFrame.new(0, 11.7, 0.7)
end

Shapes.cannon = function(c)
	p(c.model, "Carriage", "block", Vector3.new(3.6, 1.8, 5.5), CFrame.new(0, 2.0, -0.4), c.wood, c.material)
	p(
		c.model,
		"Cheek",
		"wedge",
		Vector3.new(3.8, 2.2, 3.2),
		CFrame.new(0, 3.9, -0.6) * CFrame.Angles(0, math.pi, 0),
		c.wood,
		c.material
	)
	for _, sx in ipairs({ -1, 1 }) do
		wheel(c, Vector3.new(sx * 2.35, 1.8, 0.6), 1.8)
	end
	p(
		c.model,
		"Trail",
		"block",
		Vector3.new(1.2, 0.8, 4.5),
		CFrame.new(0, 0.9, -4.2) * CFrame.Angles(math.rad(-10), 0, 0),
		c.wood,
		c.material
	)
	local pivotOffset = Vector3.new(0, 3.4, 0.2)
	return pivotOffset, math.rad(48), math.rad(41), CFrame.new(0, 6.7, 0)
end

Shapes.sling = function(c)
	p(c.model, "Base", "cylinder", Vector3.new(1, 6.5, 6.5), CFrame.new(0, 0.5, 0) * Util.vcyl(), c.wood, c.material)
	p(c.model, "Post", "block", Vector3.new(1.3, 4.6, 1.3), CFrame.new(0, 3.2, 0), c.wood, c.material)
	local tips = {}
	for _, sx in ipairs({ -1, 1 }) do
		p(
			c.model,
			"Prong",
			"block",
			Vector3.new(1.0, 4.3, 1.0),
			CFrame.new(sx * 1.15, 6.9, 0) * CFrame.Angles(0, 0, math.rad(-sx * 32)),
			c.wood,
			c.material
		)
		local tip = p(
			c.model,
			"Tip",
			"ball",
			Vector3.new(1.3, 1.3, 1.3),
			CFrame.new(sx * 2.3, 8.75, 0),
			c.accent,
			accentMaterial(c)
		)
		local att = Instance.new("Attachment")
		att.Name = "Band"
		att.Parent = tip
		table.insert(tips, att)
	end
	c.model:SetAttribute("BandCount", #tips)
	local pivotOffset = Vector3.new(0, 8.4, 0)
	return pivotOffset, math.rad(-95), math.rad(82), CFrame.new(0, 2.6, 0.35)
end

function CatapultModels.build(catId: string, skinId: string?): Model
	local cat = Catapults.ById[catId] or Catapults.ById[Catapults.Default]
	local style = cat.style
	local model = Instance.new("Model")
	model.Name = "Catapult"
	local root = Util.root(model, CFrame.new(), Vector3.new(0.4, 0.4, 0.4))
	local arm = Instance.new("Model")
	arm.Name = "Arm"
	local c: Ctx = {
		model = model,
		arm = arm,
		wood = Util.color(style.wood),
		metal = Util.color(style.metal),
		accent = Util.color(style.accent),
		material = Util.material(style.material, Enum.Material.Wood),
		glow = style.glow == true,
	}
	local skin = skinId and Cosmetics.ById[skinId]
	if skin and skin.id ~= "cskin_standard" then
		c.wood = Util.color(skin.color)
		c.accent = Util.color(skin.color2 or skin.color)
	end
	local shape = Shapes[style.shape] or Shapes.classic
	local pivotOffset, rest, fire, eggLocal = shape(c)
	local pivot = CFrame.new(pivotOffset) * CFrame.Angles(rest, 0, 0)

	-- Arm aufbauen (in Ruhestellung)
	local pivotPart = armPart(c, pivot, "Pivot", "block", Vector3.new(0.3, 0.3, 0.3), CFrame.new(), c.metal, nil, 1)
	arm.PrimaryPart = pivotPart
	if style.shape == "classic" then
		armPart(c, pivot, "Beam", "block", Vector3.new(0.7, 7.2, 0.7), CFrame.new(0, 3.6, 0), c.wood, c.material)
		armPart(
			c,
			pivot,
			"Bucket",
			"cylinder",
			Vector3.new(0.9, 2.4, 2.4),
			CFrame.new(0, 7.3, 0.25) * CFrame.Angles(0, math.pi / 2, 0),
			c.metal,
			Enum.Material.Metal
		)
		armPart(
			c,
			pivot,
			"BucketIn",
			"cylinder",
			Vector3.new(0.95, 1.8, 1.8),
			CFrame.new(0, 7.3, 0.3) * CFrame.Angles(0, math.pi / 2, 0),
			c.accent,
			accentMaterial(c)
		)
	elseif style.shape == "trebuchet" then
		armPart(c, pivot, "Beam", "block", Vector3.new(0.75, 14.5, 0.75), CFrame.new(0, 4, 0), c.wood, c.material)
		armPart(
			c,
			pivot,
			"Weight",
			"block",
			Vector3.new(2.8, 2.8, 2.8),
			CFrame.new(0, -3.9, 0),
			c.metal,
			Enum.Material.Metal
		)
		armPart(
			c,
			pivot,
			"WeightBand",
			"block",
			Vector3.new(2.95, 0.5, 2.95),
			CFrame.new(0, -3.9, 0),
			c.accent,
			accentMaterial(c)
		)
		armPart(
			c,
			pivot,
			"Pouch",
			"ellipsoid",
			Vector3.new(1.9, 0.9, 1.9),
			CFrame.new(0, 11.4, 0.2),
			c.accent,
			Enum.Material.Fabric
		)
	elseif style.shape == "cannon" then
		armPart(
			c,
			pivot,
			"Barrel",
			"cylinder",
			Vector3.new(7, 1.9, 1.9),
			CFrame.new(0, 2.6, 0) * CFrame.Angles(0, 0, math.pi / 2),
			c.metal,
			Enum.Material.Metal
		)
		armPart(
			c,
			pivot,
			"Muzzle",
			"cylinder",
			Vector3.new(0.7, 2.4, 2.4),
			CFrame.new(0, 6.0, 0) * CFrame.Angles(0, 0, math.pi / 2),
			c.accent,
			accentMaterial(c)
		)
		armPart(
			c,
			pivot,
			"Ring",
			"cylinder",
			Vector3.new(0.5, 2.2, 2.2),
			CFrame.new(0, 1.0, 0) * CFrame.Angles(0, 0, math.pi / 2),
			c.accent,
			accentMaterial(c)
		)
		armPart(
			c,
			pivot,
			"Breech",
			"ball",
			Vector3.new(2.1, 2.1, 2.1),
			CFrame.new(0, -0.9, 0),
			c.metal,
			Enum.Material.Metal
		)
		armPart(
			c,
			pivot,
			"Trunnion",
			"cylinder",
			Vector3.new(3.4, 0.7, 0.7),
			CFrame.new(0, 0, 0),
			c.metal,
			Enum.Material.Metal
		)
	else -- sling
		armPart(c, pivot, "Beam", "block", Vector3.new(0.2, 2.6, 0.2), CFrame.new(0, 1.3, 0), c.wood, nil, 1)
		local pouch = armPart(
			c,
			pivot,
			"Pouch",
			"ellipsoid",
			Vector3.new(2.0, 0.8, 1.4),
			CFrame.new(0, 2.6, 0),
			c.accent,
			Enum.Material.Fabric
		)
		local tips = {}
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("Attachment") and d.Name == "Band" then
				table.insert(tips, d)
			end
		end
		for i, tipAtt in ipairs(tips) do
			local att = Instance.new("Attachment")
			att.Name = "PouchBand"
			att.Position = Vector3.new(if i == 1 then -0.9 else 0.9, 0, 0)
			att.Parent = pouch
			local beam = Instance.new("Beam")
			beam.Attachment0 = tipAtt
			beam.Attachment1 = att
			beam.Width0 = 0.45
			beam.Width1 = 0.45
			beam.FaceCamera = true
			beam.Segments = 1
			beam.Color = ColorSequence.new(c.accent)
			beam.LightInfluence = 1
			beam.Parent = pouch
		end
	end
	local slot = armPart(c, pivot, "EggSlot", "block", Vector3.new(0.4, 0.4, 0.4), eggLocal, c.metal, nil, 1)
	slot.CanQuery = false
	arm.Parent = model

	if c.glow then
		Util.light(root, c.accent, 14, 1.5)
		local fxPart = arm:FindFirstChild("Beam") or arm:FindFirstChild("Barrel") or arm:FindFirstChild("Pouch")
		if fxPart then
			Util.particles(fxPart, if c.accent.R > 0.8 and c.accent.B < 0.5 then "fire" else "sparkle", c.accent, 0.6)
		end
	end
	model:SetAttribute("CatapultId", cat.id)
	model:SetAttribute("Kind", style.shape)
	model:SetAttribute("PivotOffset", pivotOffset)
	model:SetAttribute("RestAngle", rest)
	model:SetAttribute("FireAngle", fire)
	return model
end

-- Ausbaustufe sichtbar machen: Fahnen (ab Bronze/Silber), leuchtende Edelsteine (ab Gold) und
-- eine Funkel-Aura (Diamant). Die Teile liegen im Untermodell "Tier" am Boden des Gestells.
function CatapultModels.decorate(model: Model, tier: number)
	local old = model:FindFirstChild("Tier")
	if old then
		old:Destroy()
	end
	local root0 = model.PrimaryPart
	if root0 then
		for _, name in ipairs({ "FX_TierSparkle", "TierLight" }) do
			local x = root0:FindFirstChild(name)
			if x then
				x:Destroy()
			end
		end
	end
	model:SetAttribute("UpgradeTier", tier)
	if tier <= 0 then
		return
	end
	local info = Catapults.UpgradeTiers[math.min(tier, #Catapults.UpgradeTiers)]
	local color = Util.color(info.color)
	local folder = Instance.new("Model")
	folder.Name = "Tier"
	-- Grundfläche des Gestells (ohne Arm) im Modellraum; Ursprung = Bodenmitte
	local minX, maxX, minZ, maxZ = -2, 2, -2, 2
	local root = model.PrimaryPart
	local origin = if root then root.CFrame else CFrame.new()
	for _, d in ipairs(model:GetChildren()) do
		if d:IsA("BasePart") and d ~= root then
			local pos = origin:PointToObjectSpace(d.CFrame.Position)
			local half = d.Size / 2
			minX = math.min(minX, pos.X - half.X)
			maxX = math.max(maxX, pos.X + half.X)
			minZ = math.min(minZ, pos.Z - half.Z)
			maxZ = math.max(maxZ, pos.Z + half.Z)
		end
	end
	-- Fahnen stehen seitlich mittig neben dem Gestell (dort schwingt kein Arm, dort steht kein Rad),
	-- das Tuch weht nach außen
	local midZ = (minZ + maxZ) / 2
	local function flag(x: number, outward: number)
		local poleHeight = 6
		p(
			folder,
			"FlagPole",
			"cylinder",
			Vector3.new(poleHeight, 0.28, 0.28),
			origin * CFrame.new(x, poleHeight / 2, midZ) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(110, 78, 48),
			Enum.Material.Wood
		)
		p(
			folder,
			"FlagTop",
			"ball",
			Vector3.new(0.6, 0.6, 0.6),
			origin * CFrame.new(x, poleHeight + 0.2, midZ),
			color,
			Enum.Material.Metal
		)
		p(
			folder,
			"Flag",
			"block",
			Vector3.new(2.3, 1.5, 0.12),
			origin * CFrame.new(x + 1.25 * outward, poleHeight - 0.9, midZ),
			color,
			Enum.Material.Fabric
		)
		p(
			folder,
			"FlagStripe",
			"block",
			Vector3.new(2.3, 0.35, 0.14),
			origin * CFrame.new(x + 1.25 * outward, poleHeight - 0.9, midZ),
			Color3.new(1, 1, 1),
			Enum.Material.Fabric
		)
	end
	flag(minX - 0.7, -1)
	if tier >= 2 then
		flag(maxX + 0.7, 1)
	end
	if tier >= 3 then
		-- leuchtende Edelsteine vor dem Gestell
		for _, x in ipairs({ minX + 0.5, maxX - 0.5 }) do
			p(
				folder,
				"Gem",
				"ball",
				Vector3.new(0.9, 0.9, 0.9),
				origin * CFrame.new(x, 0.5, maxZ + 0.7),
				color,
				Enum.Material.Neon
			)
		end
	end
	if tier >= 4 and root then
		Util.particles(root, "sparkle", color, 0.8).Name = "FX_TierSparkle"
		Util.light(root, color, 12, 1.2).Name = "TierLight"
	end
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CastShadow = false
		end
	end
	folder.Parent = model
end

-- Setzt den Arm auf einen Winkel (für Animation auf dem Client)
function CatapultModels.setArmAngle(model: Model, angle: number)
	local arm = model:FindFirstChild("Arm") :: Model?
	local root = model.PrimaryPart
	local offset = model:GetAttribute("PivotOffset")
	if arm and root and typeof(offset) == "Vector3" then
		arm:PivotTo(root.CFrame * CFrame.new(offset) * CFrame.Angles(angle, 0, 0))
	end
end

return CatapultModels
