--!strict
-- Sichtbares Wetter für weltweite Wetter-/Admin-Events: Partikel über der Kamera (Regen,
-- Sturmböen, Regenbogen-Funken, Sterne, Gold) und eine eigene Farbtönung ("WeatherGrade"),
-- die unabhängig von der Welt-Tönung des World-Controllers ist. "Wenig Grafik" senkt die Menge.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Client = script.Parent.Parent
local State = require(Client.Core.State)

local Weather = {}
Weather.current = "" -- aktueller Schlüssel ("visual|low")

type EmitterDef = {
	color: ColorSequence,
	size: number,
	rate: number,
	speed: NumberRange,
	lifetime: NumberRange,
	accel: Vector3?,
	streak: boolean?, -- in Flugrichtung gestreckt (Regen, Böen, Meteore)
	light: number?,
	transparency: number?,
}

type Visual = {
	tint: Color3,
	brightness: number,
	saturation: number,
	contrast: number,
	emitters: { EmitterDef },
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, rgb(255, 90, 90)),
	ColorSequenceKeypoint.new(0.2, rgb(255, 180, 70)),
	ColorSequenceKeypoint.new(0.4, rgb(255, 240, 90)),
	ColorSequenceKeypoint.new(0.6, rgb(110, 230, 120)),
	ColorSequenceKeypoint.new(0.8, rgb(90, 180, 255)),
	ColorSequenceKeypoint.new(1, rgb(200, 120, 255)),
})

Weather.Visuals = {
	rain = {
		tint = rgb(205, 216, 240),
		brightness = -0.05,
		saturation = -0.15,
		contrast = 0.05,
		emitters = {
			{
				color = ColorSequence.new(rgb(175, 205, 255)),
				size = 0.14,
				rate = 260,
				speed = NumberRange.new(70, 90),
				lifetime = NumberRange.new(0.9, 1.2),
				streak = true,
				transparency = 0.25,
			},
			{
				color = ColorSequence.new(rgb(255, 214, 74)),
				size = 0.55,
				rate = 22,
				speed = NumberRange.new(14, 22),
				lifetime = NumberRange.new(2.5, 3.2),
				light = 0.6,
			},
		},
	},
	storm = {
		tint = rgb(212, 216, 226),
		brightness = -0.08,
		saturation = -0.25,
		contrast = 0.12,
		emitters = {
			{
				color = ColorSequence.new(rgb(235, 240, 250)),
				size = 0.2,
				rate = 140,
				speed = NumberRange.new(55, 75),
				lifetime = NumberRange.new(1, 1.5),
				accel = Vector3.new(140, 0, 0),
				streak = true,
				transparency = 0.45,
			},
		},
	},
	rainbow = {
		tint = rgb(255, 242, 250),
		brightness = 0.03,
		saturation = 0.25,
		contrast = 0,
		emitters = {
			{
				color = RAINBOW,
				size = 0.6,
				rate = 45,
				speed = NumberRange.new(6, 12),
				lifetime = NumberRange.new(3, 4),
				light = 0.8,
			},
		},
	},
	galaxy = {
		tint = rgb(190, 165, 255),
		brightness = -0.08,
		saturation = 0.2,
		contrast = 0.1,
		emitters = {
			{
				color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(255, 255, 255)),
					ColorSequenceKeypoint.new(0.5, rgb(190, 140, 255)),
					ColorSequenceKeypoint.new(1, rgb(120, 220, 255)),
				}),
				size = 0.35,
				rate = 80,
				speed = NumberRange.new(2, 5),
				lifetime = NumberRange.new(3, 5),
				light = 1,
			},
			{
				color = ColorSequence.new(rgb(255, 225, 170)),
				size = 0.5,
				rate = 4,
				speed = NumberRange.new(120, 160),
				lifetime = NumberRange.new(0.8, 1),
				accel = Vector3.new(60, 0, 30),
				streak = true,
				light = 1,
			},
		},
	},
	gold = {
		tint = rgb(255, 238, 185),
		brightness = 0.04,
		saturation = 0.15,
		contrast = 0.05,
		emitters = {
			{
				color = ColorSequence.new(rgb(255, 210, 60), rgb(255, 245, 170)),
				size = 0.6,
				rate = 90,
				speed = NumberRange.new(12, 20),
				lifetime = NumberRange.new(2.5, 3.5),
				light = 0.7,
			},
		},
	},
	-- Neujahr: Abendstimmung und feiner Funkenregen; die Raketen selbst zündet der Fireworks-Controller
	fireworks = {
		tint = rgb(205, 200, 255),
		brightness = -0.12,
		saturation = 0.25,
		contrast = 0.12,
		emitters = {
			{
				color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(255, 230, 140)),
					ColorSequenceKeypoint.new(0.5, rgb(255, 120, 200)),
					ColorSequenceKeypoint.new(1, rgb(120, 200, 255)),
				}),
				size = 0.3,
				rate = 40,
				speed = NumberRange.new(3, 7),
				lifetime = NumberRange.new(2, 3.5),
				light = 1,
			},
		},
	},
} :: { [string]: Visual }

local part: BasePart? = nil
local grade: ColorCorrectionEffect? = nil

local function ensureGrade(): ColorCorrectionEffect
	if grade and grade.Parent then
		return grade
	end
	local g = Lighting:FindFirstChild("WeatherGrade") :: ColorCorrectionEffect?
	if not g then
		g = Instance.new("ColorCorrectionEffect")
		g.Name = "WeatherGrade"
		g.Parent = Lighting
	end
	grade = g
	return g :: ColorCorrectionEffect
end

local function tweenGrade(tint: Color3, brightness: number, saturation: number, contrast: number)
	local g = ensureGrade()
	TweenService:Create(g, TweenInfo.new(1.5, Enum.EasingStyle.Sine), {
		TintColor = tint,
		Brightness = brightness,
		Saturation = saturation,
		Contrast = contrast,
	}):Play()
end

local function clearEmitters()
	if part then
		part:Destroy()
		part = nil
	end
end

local function buildEmitters(v: Visual, low: boolean)
	local p = Instance.new("Part")
	p.Name = "WeatherEmitter"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(160, 1, 160)
	for i, def in ipairs(v.emitters) do
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "Weather" .. i
		pe.EmissionDirection = Enum.NormalId.Bottom
		pe.Color = def.color
		pe.Size = NumberSequence.new(def.size)
		pe.Rate = if low then math.max(1, math.floor(def.rate * 0.3)) else def.rate
		pe.Speed = def.speed
		pe.Lifetime = def.lifetime
		pe.Acceleration = def.accel or Vector3.zero
		pe.LightEmission = def.light or 0
		pe.Transparency = NumberSequence.new(def.transparency or 0)
		pe.SpreadAngle = Vector2.new(8, 8)
		if def.streak then
			pe.Orientation = Enum.ParticleOrientation.VelocityParallel
			pe.Squash = NumberSequence.new(2.5)
		end
		pe.Parent = p
	end
	part = p
	Weather._follow()
	p.Parent = Workspace
end

-- Emitter über der Kamera halten
function Weather._follow()
	local p = part
	local cam = Workspace.CurrentCamera
	if p and cam then
		p.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 45, 0))
	end
end

-- Darstellung an das aktive Event anpassen (idempotent)
function Weather.refresh()
	local e = State.activeLive()
	local low = State.data ~= nil and State.data.settings ~= nil and State.data.settings.lowGraphics == true
	local visual = e and Weather.Visuals[e.visual]
	local key = if visual then e.visual .. "|" .. tostring(low) else ""
	if key == Weather.current then
		return
	end
	Weather.current = key
	clearEmitters()
	if visual then
		tweenGrade(visual.tint, visual.brightness, visual.saturation, visual.contrast)
		buildEmitters(visual, low)
	else
		tweenGrade(Color3.new(1, 1, 1), 0, 0, 0)
	end
end

function Weather.emitter(): BasePart?
	return part
end

local checkTimer = 0
function Weather._tick(dt: number)
	if part then
		Weather._follow()
	end
	checkTimer += dt
	if checkTimer >= 1 then
		checkTimer = 0
		Weather.refresh() -- Ende des Events auch ohne neue Server-Nachricht erkennen
	end
end

function Weather.init()
	State.watch({ "live", "session", "settings" }, Weather.refresh)
	RunService.Heartbeat:Connect(Weather._tick)
end

return Weather
