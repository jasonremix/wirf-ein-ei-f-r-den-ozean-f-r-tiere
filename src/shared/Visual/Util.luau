--!strict
-- Hilfsfunktionen für die prozeduralen Modellfabriken (Server und Client).
-- Alle Teile sind verankert und nicht kollidierend, sofern nicht anders angegeben.
-- Modelle werden per Model:PivotTo bewegt.

local Util = {}

local colorCache: { [string]: Color3 } = {}

function Util.color(hex: string?): Color3
	if not hex then
		return Color3.new(1, 1, 1)
	end
	local cached = colorCache[hex]
	if cached then
		return cached
	end
	local ok, c = pcall(Color3.fromHex, hex)
	local result = if ok then c else Color3.new(1, 1, 1)
	colorCache[hex] = result
	return result
end

function Util.material(name: string?, fallback: Enum.Material?): Enum.Material
	if name then
		local ok, m = pcall(function()
			return (Enum.Material :: any)[name]
		end)
		if ok and m then
			return m
		end
	end
	return fallback or Enum.Material.SmoothPlastic
end

function Util.lerpColor(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, t)
end

export type PartOpts = {
	name: string?,
	shape: string?, -- "block" | "ball" | "ellipsoid" | "cylinder" | "wedge" | "cornerwedge"
	size: Vector3,
	cf: CFrame,
	color: Color3?,
	material: Enum.Material?,
	transparency: number?,
	reflectance: number?,
	collide: boolean?,
	shadow: boolean?,
	anchored: boolean?,
}

-- Erstellt ein Teil. "ellipsoid" nutzt ein SpecialMesh (Kugel), das die Teilegröße ausfüllt.
function Util.part(parent: Instance, o: PartOpts): BasePart
	local shape = o.shape or "block"
	local p: BasePart
	if shape == "wedge" then
		p = Instance.new("WedgePart")
	elseif shape == "cornerwedge" then
		p = Instance.new("CornerWedgePart")
	else
		local part = Instance.new("Part")
		if shape == "ball" then
			part.Shape = Enum.PartType.Ball
		elseif shape == "cylinder" then
			part.Shape = Enum.PartType.Cylinder
		end
		p = part
	end
	p.Name = o.name or "Part"
	p.Anchored = if o.anchored == nil then true else o.anchored
	p.CanCollide = o.collide == true
	p.CanTouch = o.collide == true
	p.CanQuery = o.collide == true
	p.CastShadow = o.shadow ~= false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = o.size
	p.CFrame = o.cf
	p.Color = o.color or Color3.new(1, 1, 1)
	p.Material = o.material or Enum.Material.SmoothPlastic
	p.Transparency = o.transparency or 0
	p.Reflectance = o.reflectance or 0
	if shape == "ellipsoid" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Parent = parent
	return p
end

-- Vertikaler Zylinder (Roblox-Zylinder liegen entlang der X-Achse)
function Util.vcyl(): CFrame
	return CFrame.Angles(0, 0, math.pi / 2)
end

function Util.light(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
	return l
end

local TEX_SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local TEX_FIRE = "rbxasset://textures/particles/fire_main.dds"
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"

Util.Textures = { sparkle = TEX_SPARKLE, fire = TEX_FIRE, smoke = TEX_SMOKE }

-- Partikel-Voreinstellungen
function Util.particles(parent: Instance, kind: string, color: Color3?, intensity: number?): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "FX_" .. kind
	local k = intensity or 1
	local c = color or Color3.new(1, 1, 1)
	e.LightEmission = 0.6
	e.Rate = 6 * k
	e.Lifetime = NumberRange.new(0.8, 1.6)
	e.Speed = NumberRange.new(0.5, 1.5)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Color = ColorSequence.new(c)
	e.Texture = TEX_SPARKLE
	if kind == "fire" then
		e.Texture = TEX_FIRE
		e.Color = ColorSequence.new(Color3.fromRGB(255, 200, 60), Color3.fromRGB(255, 60, 0))
		e.Acceleration = Vector3.new(0, 3, 0)
		e.Speed = NumberRange.new(0.5, 1)
		e.SpreadAngle = Vector2.new(25, 25)
		e.Rate = 14 * k
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0.1) })
		e.LightEmission = 1
	elseif kind == "snow" then
		e.Color = ColorSequence.new(Color3.fromRGB(235, 248, 255))
		e.Acceleration = Vector3.new(0, -1.2, 0)
		e.Rate = 8 * k
		e.LightEmission = 0.2
	elseif kind == "sparkle" then
		e.Rate = 7 * k
		e.RotSpeed = NumberRange.new(-90, 90)
	elseif kind == "stars" then
		e.Color = ColorSequence.new(Color3.fromRGB(180, 255, 250), Color3.fromRGB(255, 120, 250))
		e.Rate = 9 * k
		e.LightEmission = 1
	elseif kind == "bubbles" then
		e.Texture = TEX_SMOKE
		e.Color = ColorSequence.new(Color3.fromRGB(200, 240, 255))
		e.Acceleration = Vector3.new(0, 2, 0)
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
		e.Size = NumberSequence.new(0.25)
		e.LightEmission = 0.1
	elseif kind == "leaves" then
		e.Texture = TEX_SMOKE
		e.Color = ColorSequence.new(Color3.fromRGB(90, 200, 70), Color3.fromRGB(40, 140, 40))
		e.Acceleration = Vector3.new(0, -1, 0)
		e.RotSpeed = NumberRange.new(-120, 120)
		e.LightEmission = 0
		e.Size = NumberSequence.new(0.3)
	elseif kind == "lightning" then
		e.Color = ColorSequence.new(Color3.fromRGB(255, 250, 120), Color3.fromRGB(120, 160, 255))
		e.Rate = 12 * k
		e.Lifetime = NumberRange.new(0.15, 0.35)
		e.Speed = NumberRange.new(3, 6)
		e.LightEmission = 1
	elseif kind == "rainbow" then
		e.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
			ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 60)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 255, 120)),
			ColorSequenceKeypoint.new(0.75, Color3.fromRGB(80, 160, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 90, 255)),
		})
		e.Rate = 10 * k
		e.LightEmission = 1
	elseif kind == "coins" then
		e.Color = ColorSequence.new(Color3.fromRGB(255, 215, 70))
		e.Acceleration = Vector3.new(0, -8, 0)
		e.Speed = NumberRange.new(6, 10)
		e.SpreadAngle = Vector2.new(35, 35)
		e.Rate = 0
	elseif kind == "dust" then
		-- Staubwolke (z. B. beim Abschuss), wird mit :Emit() ausgelöst
		e.Texture = TEX_SMOKE
		e.Color = ColorSequence.new(Color3.fromRGB(240, 230, 210), Color3.fromRGB(210, 195, 170))
		e.Acceleration = Vector3.new(0, 2, 0)
		e.Drag = 5
		e.Speed = NumberRange.new(8, 14)
		e.SpreadAngle = Vector2.new(90, 90)
		e.Lifetime = NumberRange.new(0.6, 1.1)
		e.RotSpeed = NumberRange.new(-60, 60)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
		e.LightEmission = 0
		e.Rate = 0
	elseif kind == "splash" then
		e.Texture = TEX_SMOKE
		e.Color = ColorSequence.new(Color3.fromRGB(230, 250, 255))
		e.Acceleration = Vector3.new(0, -30, 0)
		e.Speed = NumberRange.new(10, 22)
		e.SpreadAngle = Vector2.new(30, 30)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0.4) })
		e.Rate = 0
		e.LightEmission = 0.2
	end
	e.Parent = parent
	return e
end

function Util.billboard(parent: Instance, size: UDim2, offset: Vector3, maxDistance: number?): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Size = size
	gui.StudsOffsetWorldSpace = offset
	gui.LightInfluence = 0
	gui.MaxDistance = maxDistance or 150
	gui.ResetOnSpawn = false
	gui.Parent = parent
	return gui
end

function Util.text(parent: Instance, text: string, opts: { [string]: any }?): TextLabel
	local o = opts or {}
	local t = Instance.new("TextLabel")
	t.Name = o.name or "Text"
	t.BackgroundTransparency = 1
	t.Size = o.size or UDim2.fromScale(1, 1)
	t.Position = o.position or UDim2.new()
	t.Font = o.font or Enum.Font.FredokaOne
	t.Text = text
	t.TextScaled = true
	t.TextColor3 = o.color or Color3.new(1, 1, 1)
	t.TextStrokeTransparency = o.stroke or 0.35
	t.TextStrokeColor3 = Color3.new(0, 0, 0)
	t.Parent = parent
	return t
end

-- Setzt die Primärteil und optional ein unsichtbares Wurzelteil
function Util.root(model: Model, cf: CFrame, size: Vector3?): BasePart
	local r = Util.part(
		model,
		{ name = "Root", size = size or Vector3.new(1, 1, 1), cf = cf, transparency = 1, shadow = false }
	)
	model.PrimaryPart = r
	return r
end

-- Alle Teile einfärben (z. B. Bau-Vorschau)
function Util.ghost(model: Instance, color: Color3, transparency: number)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			d.Color = color
			d.Material = Enum.Material.ForceField
			d.Transparency = math.max(d.Transparency, transparency)
			d.CastShadow = false
		elseif d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("BillboardGui") or d:IsA("Beam") then
			d:Destroy()
		end
	end
end

return Util
