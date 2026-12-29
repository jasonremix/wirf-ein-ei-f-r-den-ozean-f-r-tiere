--!strict
-- Feuerwerk über dem Ozean. Läuft nur auf dem Client und nur zur Schau:
--  * Silvester-Event aktiv: ab und zu eine Rakete vor der Kamera.
--  * Live-Event mit visual = "fireworks" (Neujahrs-Glück, auch per Admin): dichtes Feuerwerk.
--  * Neujahr (LiveEvents.NewYear): Countdown 10 … 1 in der Bildmitte, danach 90 s Finale
--    und "Frohes neues Jahr 2027!".
-- Raketen steigen mit Funkenschweif auf und zerplatzen in einen Partikelstoß mit Lichtblitz.
-- "Wenig Grafik" zündet seltener und mit weniger Funken.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Client = script.Parent.Parent
local State = require(Client.Core.State)
local Sound = require(Client.Core.Sound)
local Theme = require(Client.UI.Theme)
local LiveEvents = require(game:GetService("ReplicatedStorage").Shared.Config.LiveEvents)

local Fireworks = {}

Fireworks.NewYear = LiveEvents.NewYear
Fireworks.FinaleLength = 90
Fireworks.MaxRockets = 8
Fireworks.clock = function(): number
	return State.now()
end

local COLORS = {
	Color3.fromRGB(255, 210, 60),
	Color3.fromRGB(255, 90, 180),
	Color3.fromRGB(90, 220, 255),
	Color3.fromRGB(120, 255, 140),
	Color3.fromRGB(180, 120, 255),
	Color3.fromRGB(255, 80, 80),
	Color3.fromRGB(255, 255, 255),
}
local GOLD = Color3.fromRGB(255, 200, 80)

type Rocket = { part: BasePart, from: Vector3, to: Vector3, t: number, dur: number, colors: { Color3 }, kind: string }

local rng = Random.new()
local folder: Folder? = nil
local rockets: { Rocket } = {}
local untilNext = 1.5
local label: TextLabel? = nil
local announced = false
local lastMode = ""
Fireworks.bursts = 0 -- gezündete Stöße (für Tests)

local function low(): boolean
	return State.data ~= nil and State.data.settings ~= nil and State.data.settings.lowGraphics == true
end

local function container(): Folder
	if not folder or not folder.Parent then
		local f = Instance.new("Folder")
		f.Name = "Fireworks"
		f.Parent = Workspace
		folder = f
	end
	return folder :: Folder
end

local function plainPart(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

-- Wie dicht gerade gefeuert wird: "finale" | "show" | "event" | ""
function Fireworks.mode(now: number): string
	if now >= Fireworks.NewYear and now < Fireworks.NewYear + Fireworks.FinaleLength then
		return "finale"
	end
	local live = State.activeLive()
	if live and live.visual == "fireworks" then
		return "show"
	end
	local ev = State.activeEvent()
	if ev and ev.id == "silvester" then
		return "event"
	end
	return ""
end

local INTERVAL: { [string]: { number } } = {
	finale = { 0.18, 0.45 },
	show = { 0.5, 1.2 },
	event = { 3, 6.5 },
}

-- Start und Gipfel einer Rakete: über dem Wasser vor der Kamera
local function path(): (Vector3?, Vector3?)
	local cam = Workspace.CurrentCamera
	if not cam then
		return nil, nil
	end
	local look = cam.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = if flat.Magnitude < 0.2 then Vector3.new(0, 0, 1) else flat.Unit
	local side = Vector3.new(-flat.Z, 0, flat.X)
	local base = cam.CFrame.Position + flat * rng:NextNumber(220, 420) + side * rng:NextNumber(-190, 190)
	local from = Vector3.new(base.X, 1, base.Z)
	local to = from + Vector3.new(rng:NextNumber(-18, 18), rng:NextNumber(110, 190), rng:NextNumber(-18, 18))
	return from, to
end

function Fireworks.launch(kind: string?)
	if #rockets >= Fireworks.MaxRockets then
		return
	end
	local from, to = path()
	if not from or not to then
		return
	end
	local a = COLORS[rng:NextInteger(1, #COLORS)]
	local b = COLORS[rng:NextInteger(1, #COLORS)]
	local part = plainPart("Rocket", Vector3.new(0.5, 1.4, 0.5))
	part.Material = Enum.Material.Neon
	part.Color = GOLD
	part.CFrame = CFrame.new(from)
	local att = Instance.new("Attachment")
	att.Parent = part
	local trail = Instance.new("ParticleEmitter")
	trail.Name = "Trail"
	trail.Rate = if low() then 25 else 60
	trail.Lifetime = NumberRange.new(0.35, 0.7)
	trail.Speed = NumberRange.new(2, 5)
	trail.SpreadAngle = Vector2.new(25, 25)
	trail.EmissionDirection = Enum.NormalId.Bottom
	trail.LightEmission = 1
	trail.Size = NumberSequence.new(0.5, 0)
	trail.Color = ColorSequence.new(GOLD, Color3.fromRGB(255, 120, 40))
	trail.Parent = att
	part.Parent = container()
	local pick = kind
		or (if rng:NextNumber() < 0.25 then "willow" elseif rng:NextNumber() < 0.3 then "ring" else "peony")
	table.insert(rockets, {
		part = part,
		from = from,
		to = to,
		t = 0,
		dur = rng:NextNumber(1.1, 1.6),
		colors = { a, b },
		kind = pick,
	})
	Sound.play("whoosh", { pitch = 1.5, volume = 0.35 })
end

-- Zerplatzen: Partikelstoß, Lichtblitz und ein dumpfer Knall
function Fireworks.burst(at: Vector3, colors: { Color3 }, kind: string)
	local lowG = low()
	local holder = plainPart("Burst", Vector3.new(1, 1, 1))
	holder.Transparency = 1
	holder.CFrame = CFrame.new(at) * CFrame.Angles(rng:NextNumber(0, 2 * math.pi), 0, rng:NextNumber(-0.6, 0.6))
	local att = Instance.new("Attachment")
	att.Parent = holder
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Sparks"
	pe.Rate = 0
	pe.LightEmission = 1
	pe.LightInfluence = 0
	pe.Drag = 2.2
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2),
		NumberSequenceKeypoint.new(0.7, 0.8),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.75, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	local count = 90
	if kind == "willow" then -- goldener Trauerweiden-Regen: langsam, lang, fällt stark
		pe.Color = ColorSequence.new(GOLD, Color3.fromRGB(255, 150, 40))
		pe.Speed = NumberRange.new(28, 40)
		pe.Lifetime = NumberRange.new(2.4, 3.2)
		pe.Acceleration = Vector3.new(0, -22, 0)
		pe.SpreadAngle = Vector2.new(180, 180)
		count = 70
	elseif kind == "ring" then -- flacher Ring, schräg im Himmel
		pe.Color = ColorSequence.new(colors[1])
		pe.Speed = NumberRange.new(48, 52)
		pe.Lifetime = NumberRange.new(1.4, 1.9)
		pe.Acceleration = Vector3.new(0, -8, 0)
		pe.SpreadAngle = Vector2.new(180, 0)
		count = 60
	else -- Pfingstrose: Kugel in zwei Farben
		pe.Color = ColorSequence.new(colors[1], colors[2])
		pe.Speed = NumberRange.new(40, 62)
		pe.Lifetime = NumberRange.new(1.3, 2.1)
		pe.Acceleration = Vector3.new(0, -12, 0)
		pe.SpreadAngle = Vector2.new(180, 180)
	end
	pe.Parent = att
	local light = Instance.new("PointLight")
	light.Color = colors[1]
	light.Brightness = 8
	light.Range = 90
	light.Parent = holder
	holder.Parent = container()
	pe:Emit(if lowG then math.floor(count * 0.45) else count)
	TweenService:Create(light, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { Brightness = 0 }):Play()
	Sound.play("pop", { pitch = rng:NextNumber(0.3, 0.45), volume = 0.55 })
	Fireworks.bursts += 1
	task.delay(3.5, function()
		holder:Destroy()
	end)
end

function Fireworks.count(): number
	return #rockets
end

-- Countdown und Neujahrsgruß in der Bildmitte
local function ensureLabel(): TextLabel?
	if label and label.Parent then
		return label
	end
	local player = Players.LocalPlayer
	local gui = player and player:FindFirstChildOfClass("PlayerGui")
	if not gui then
		return nil
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "NewYear"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 50
	local l = Instance.new("TextLabel")
	l.Name = "Countdown"
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromScale(0.5, 0.36)
	l.Size = UDim2.fromScale(0.9, 0.22)
	l.BackgroundTransparency = 1
	l.Font = Theme.Font
	l.TextScaled = true
	l.TextColor3 = Color3.fromRGB(255, 215, 80)
	l.TextStrokeColor3 = Color3.fromRGB(20, 24, 70)
	l.TextStrokeTransparency = 0
	l.Visible = false
	l.Parent = screen
	screen.Parent = gui
	label = l
	return l
end

function Fireworks.countdownText(now: number): string?
	local left = Fireworks.NewYear - now
	if left > 0 and left <= 10 then
		return tostring(math.ceil(left))
	end
	if left <= 0 and left > -8 then
		return "FROHES NEUES JAHR 2027!"
	end
	return nil
end

local function updateCountdown(now: number)
	local text = Fireworks.countdownText(now)
	local l = if text or (label and label.Visible) then ensureLabel() else nil
	if l then
		l.Visible = text ~= nil
		if text then
			l.Text = text
		end
	end
	local left = Fireworks.NewYear - now
	if not announced and left > 0 and left <= 60 then
		announced = true
		local Notify = require(Client.UI.Notify) :: any
		Notify.announce("🎆 Noch eine Minute bis 2027! Schau aufs Meer!", "#FFD23F")
	end
end

function Fireworks._tick(dt: number)
	local now = Fireworks.clock()
	updateCountdown(now)
	-- Raketen bewegen und zünden
	for i = #rockets, 1, -1 do
		local r = rockets[i]
		r.t += dt
		local k = math.min(1, r.t / r.dur)
		local e = 1 - (1 - k) ^ 2
		r.part.CFrame = CFrame.new(r.from:Lerp(r.to, e))
		if k >= 1 then
			table.remove(rockets, i)
			r.part:Destroy()
			Fireworks.burst(r.to, r.colors, r.kind)
		end
	end
	local mode = Fireworks.mode(now)
	if mode ~= lastMode then
		-- dichter geworden (z. B. Neujahr beginnt): nicht die lange Pause abwarten
		if mode ~= "" then
			untilNext = math.min(untilNext, INTERVAL[mode][1])
		end
		lastMode = mode
	end
	if mode == "" then
		untilNext = math.min(untilNext, 1.5)
		return
	end
	untilNext -= dt
	if untilNext <= 0 then
		local span = INTERVAL[mode]
		untilNext = rng:NextNumber(span[1], span[2]) * (if low() then 2.5 else 1)
		Fireworks.launch()
		if mode == "finale" and not low() then
			Fireworks.launch()
		end
	end
end

function Fireworks.init()
	RunService.Heartbeat:Connect(Fireworks._tick)
end

return Fireworks
