--!strict
-- Katapult & Eierflug (Client): Laden, Kraftmesser, Zielen, Abwurf, Flugbahn, Kamera, Spritzer und
-- Schlüpf-Enthüllung. Der Server entscheidet über Weite und Belohnung (ThrowBegin/ThrowRelease);
-- der Client zeichnet nur die vom Server gelieferte Flugbahn nach und zeigt eine Vorschau mit
-- derselben Physik (Ballistics) an.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Eggs = require(Shared.Config.Eggs)
local Animals = require(Shared.Config.Animals)
local Rarities = require(Shared.Config.Rarities)
local Cosmetics = require(Shared.Config.Cosmetics)
local Ballistics = require(Shared.Logic.Ballistics)
local Formulas = require(Shared.Logic.Formulas)
local Stats = require(Shared.Logic.Stats)
local Format = require(Shared.Logic.Format)
local Layout = require(Shared.Logic.Layout)
local CatapultModels = require(Shared.Visual.CatapultModels)
local EggModels = require(Shared.Visual.EggModels)
local Util = require(Shared.Visual.Util)

local Client = script.Parent.Parent
local State = require(Client.Core.State)
local Net = require(Client.Core.Net)
local Sound = require(Client.Core.Sound)
local Anim = require(Client.Core.Anim)
local Signal = require(Client.Core.Signal)
local HUD = require(Client.UI.HUD)
local Notify = require(Client.UI.Notify)
local Fx = require(Client.UI.Fx)
local Hatch = require(script.Parent.Hatch)

local T = GameConfig.Throw
local LocalPlayer = Players.LocalPlayer

local Catapult = {}

-- "idle" | "starting" | "charging" | "releasing" | "reload"
Catapult.state = "idle"
Catapult.angle = T.DefaultAngle
Catapult.wind = 0
Catapult.near = false
Catapult.blocked = false -- z. B. im Baumodus
Catapult.chargeElapsed = 0
Catapult.reloadLeft = 0
Catapult.landed = Signal.new() -- (result) nach dem Aufschlag eines eigenen Wurfs
Catapult.flights = 0 -- aktuell fliegende Eier (alle Spieler)

local PREVIEW_DOTS = 22
local OTHER_RANGE = 900 -- Würfe anderer nur in der Nähe darstellen

local fxFolder: Folder? = nil
local previewFolder: Folder? = nil
local previewDots: { BasePart } = {}
local previewDirty = true
local previewTimer = 0
local scanTimer = 0
local loaded: { [number]: { egg: Model, cat: Model } } = {}
local camToken = 0
local fovBase: number? = nil -- Sichtfeld vor laufenden Kamera-Impulsen
local fovToken = 0
local clock = 0 -- aufsummierte Spielzeit (Heartbeat)
local autoPauseUntil = 0

------------------------------------------------------------------------------------------
-- Hilfen
------------------------------------------------------------------------------------------
local function fx(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	local f = Instance.new("Folder")
	f.Name = "ThrowEffects"
	f.Parent = Workspace
	fxFolder = f
	return f
end

local function settings(): any
	return State.data and State.data.settings or {}
end

local function makeVisualOnly(model: Instance)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		end
	end
end

function Catapult.islandOf(userId: number): Model?
	local folder = Workspace:FindFirstChild("Islands")
	if not folder then
		return nil
	end
	for _, m in ipairs(folder:GetChildren()) do
		if m:GetAttribute("OwnerUserId") == userId then
			return m :: Model
		end
	end
	return nil
end

function Catapult.catapultOf(userId: number): Model?
	local island = Catapult.islandOf(userId)
	local cat = island and island:FindFirstChild("Catapult")
	return if cat and cat:IsA("Model") then cat else nil
end

local function slotPosition(cat: Model): Vector3
	local slot = cat:FindFirstChild("EggSlot", true)
	if slot and slot:IsA("BasePart") then
		return slot.CFrame.Position
	end
	return cat:GetPivot().Position + Vector3.new(0, 6, 0)
end

local function armAngles(cat: Model): (number, number)
	local rest = cat:GetAttribute("RestAngle")
	local fire = cat:GetAttribute("FireAngle")
	return (if type(rest) == "number" then rest else 0), (if type(fire) == "number" then fire else 1)
end

local function setArm(cat: Model, angle: number)
	if cat.Parent then
		CatapultModels.setArmAngle(cat, angle)
	end
end

local function rootPosition(): Vector3?
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.CFrame.Position
	end
	return nil
end

------------------------------------------------------------------------------------------
-- Physik-Vorschau und Flugbahn
------------------------------------------------------------------------------------------
function Catapult.params(power: number): Ballistics.Params
	local d = State.data
	local egg = Eggs.ById[d.selectedEgg] or Eggs.ById[Eggs.DefaultEgg]
	return {
		speed = Stats.launchSpeed(d, State.statsCtx()) * power,
		angle = math.clamp(Catapult.angle, T.MinAngle, T.MaxAngle),
		drag = Stats.drag(d, egg.aero),
		wind = math.clamp(Catapult.wind, -T.MaxWind, T.MaxWind),
		gravity = T.Gravity,
		height = 3,
	}
end

function Catapult.predict(power: number): number
	return Ballistics.solve(Catapult.params(power)).distance
end

-- Glück eines Wurfs über diese Weite (Basisglück inkl. Boosts, Pässen und Wetter × Weitenbonus)
function Catapult.luckAt(meters: number): number
	return Stats.luck(State.data, State.statsCtx()) * Formulas.distanceLuck(math.max(0, meters))
end

local function showPrediction(power: number)
	local meters = Catapult.predict(power)
	HUD.throw.setPrediction(meters)
	HUD.throw.setLuck(Catapult.luckAt(meters))
end

-- Aufschlagpunkt auf dem Ozean: dieselbe Abbildung wie die Distanzbojen der Welt
function Catapult.landingPoint(start: Vector3, studs: number): Vector3
	return Vector3.new(start.X, 0.3, Layout.landingZ(start.X, start.Z, studs))
end

-- Liefert eine Funktion a (0..1 Flugzeit) -> Weltposition.
-- Mit Parametern folgt die Kurve exakt der Server-Physik (Wind, Luftwiderstand), auf die
-- sichtbare Strecke skaliert; ohne Parameter (Würfe anderer) eine Wurfparabel.
function Catapult.buildPath(
	start: Vector3,
	landing: Vector3,
	params: Ballistics.Params?,
	angle: number?
): (number) -> Vector3
	local flat = Vector3.new(landing.X - start.X, 0, landing.Z - start.Z)
	local targetApex = math.clamp(flat.Magnitude * 0.32, 14, 190)
	if params then
		local solved = Ballistics.solve(params)
		local dist = math.max(solved.distance, 0.01)
		local h = params.height
		local maxLift = 0.01
		for i = 0, 32 do
			local x, y = Ballistics.position(params, solved.flightTime * i / 32)
			local u = math.clamp(x / dist, 0, 1)
			maxLift = math.max(maxLift, y - h * (1 - u))
		end
		local k = targetApex / maxLift
		return function(a: number): Vector3
			if a >= 1 then
				return landing
			end
			local x, y = Ballistics.position(params, solved.flightTime * a)
			local u = math.clamp(x / dist, 0, 1)
			local lift = math.max(0, y - h * (1 - u)) * k
			return start:Lerp(landing, u) + Vector3.new(0, lift, 0)
		end
	end
	local apex = targetApex * math.clamp(math.sin(math.rad(angle or 40)) * 1.3, 0.4, 1.2)
	return function(a: number): Vector3
		return start:Lerp(landing, a) + Vector3.new(0, 4 * apex * a * (1 - a), 0)
	end
end

local function hidePreview()
	for _, dot in ipairs(previewDots) do
		dot.Transparency = 1
	end
end

local function drawPreview(power: number)
	local cat = Catapult.catapultOf(LocalPlayer.UserId)
	if not cat then
		hidePreview()
		return
	end
	if not previewFolder or not previewFolder.Parent then
		local f = Instance.new("Folder")
		f.Name = "TrajectoryPreview"
		f.Parent = Workspace
		previewFolder = f
		table.clear(previewDots)
		for i = 1, PREVIEW_DOTS do
			table.insert(
				previewDots,
				Util.part(f, {
					name = "Dot" .. i,
					shape = "ball",
					size = Vector3.new(0.9, 0.9, 0.9),
					cf = CFrame.new(),
					color = Color3.fromRGB(255, 255, 255),
					material = Enum.Material.Neon,
					transparency = 1,
					shadow = false,
				})
			)
		end
	end
	local params = Catapult.params(power)
	local solved = Ballistics.solve(params)
	local studs = Ballistics.visualDistance(solved.distance, T.VisualScale, T.VisualDivisor)
	local start = slotPosition(cat)
	local landing = Catapult.landingPoint(start, studs)
	local path = Catapult.buildPath(start, landing, params)
	for i, dot in ipairs(previewDots) do
		local a = i / PREVIEW_DOTS
		dot.CFrame = CFrame.new(path(a))
		dot.Transparency = 0.15 + 0.6 * a
		dot.Color = if i == PREVIEW_DOTS then Color3.fromRGB(255, 220, 80) else Color3.fromRGB(255, 255, 255)
		local s = if i == PREVIEW_DOTS then 2.4 else 0.9
		dot.Size = Vector3.new(s, s, s)
	end
end

------------------------------------------------------------------------------------------
-- Effekte
------------------------------------------------------------------------------------------
local function trailColors(trailId: string?): (Color3, Color3)
	local c = trailId and Cosmetics.ById[trailId]
	if c then
		return Util.color(c.color), Util.color(c.color2 or c.color)
	end
	return Color3.new(1, 1, 1), Color3.new(1, 1, 1)
end

local function attachTrail(egg: Model, trailId: string?)
	local root = egg.PrimaryPart
	if not root then
		return
	end
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.8, 0)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.8, 0)
	a1.Parent = root
	local c1, c2 = trailColors(trailId)
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.6
	trail.LightEmission = 0.6
	trail.Color = ColorSequence.new(c1, c2)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Parent = root
end

-- Kurzer Sichtfeld-Impuls (Abschuss, großer Fund); überlappende Impulse kehren zum selben Wert zurück
function Catapult.fovKick(amount: number, seconds: number)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local base = fovBase or cam.FieldOfView
	fovBase = base
	fovToken += 1
	local token = fovToken
	Anim.run(seconds, function(a)
		if token == fovToken then
			cam.FieldOfView = base + amount * math.sin(math.pi * a)
		end
	end, function()
		if token == fovToken then
			cam.FieldOfView = base
			fovBase = nil
		end
	end)
end

-- Abschuss: Staubwolke am Boden und Funken am Wurfarm (fremde Würfe sparsamer, bei
-- "Wenig Grafik" nur der eigene)
function Catapult.launchFx(cat: Model, own: boolean, color: Color3?)
	local root = cat.PrimaryPart
	if not root or (not own and settings().lowGraphics == true) then
		return
	end
	local holder = Util.part(fx(), {
		name = "LaunchFx",
		size = Vector3.new(1, 1, 1),
		cf = CFrame.new(root.CFrame.Position + Vector3.new(0, 0.6, 0)),
		transparency = 1,
		shadow = false,
	})
	holder.CanCollide = false
	holder.CanQuery = false
	Util.particles(holder, "dust", nil, 1):Emit(if own then 16 else 6)
	if own and not settings().lowGraphics then
		local spark = Util.particles(holder, "sparkle", color or Color3.fromRGB(255, 230, 120), 1)
		spark.Rate = 0
		spark.Speed = NumberRange.new(10, 18)
		spark.Acceleration = Vector3.new(0, -12, 0)
		spark.SpreadAngle = Vector2.new(50, 50)
		spark:Emit(18)
	end
	Anim.after(1.6, function()
		holder:Destroy()
	end)
end

local function cameraFollow(pos: Vector3, dt: number)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	if cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Scriptable
	end
	local want = CFrame.lookAt(pos + Vector3.new(30, 16, -38), pos)
	cam.CFrame = cam.CFrame:Lerp(want, math.clamp(dt * 5, 0, 1))
end

function Catapult.releaseCamera()
	camToken += 1
	local cam = Workspace.CurrentCamera
	if cam and cam.CameraType == Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Custom
	end
end

function Catapult.splash(pos: Vector3, big: boolean)
	Sound.play("splash", { volume = if big then 1 else 0.6 })
	local folder = fx()
	local ring = Util.part(folder, {
		name = "SplashRing",
		shape = "cylinder",
		size = Vector3.new(0.3, 2, 2),
		cf = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2),
		color = Color3.fromRGB(235, 250, 255),
		transparency = 0.2,
		shadow = false,
	})
	local column = Util.part(folder, {
		name = "SplashColumn",
		shape = "cylinder",
		size = Vector3.new(0.5, 3, 3),
		cf = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2),
		color = Color3.fromRGB(220, 245, 255),
		material = Enum.Material.Glass,
		transparency = 0.35,
		shadow = false,
	})
	local emitter = Util.particles(ring, "splash", nil, if big then 1.5 else 1)
	emitter:Emit(if big then 60 else 30)
	local maxRing = if big then 36 else 22
	local maxHeight = if big then 18 else 10
	Anim.run(1.1, function(a)
		local d = 2 + a * maxRing
		ring.Size = Vector3.new(0.3, d, d)
		ring.Transparency = 0.2 + 0.8 * a
		local hgt = maxHeight * math.sin(math.pi * math.min(1, a * 1.3))
		column.Size = Vector3.new(math.max(0.5, hgt), 3 - a * 1.5, 3 - a * 1.5)
		column.CFrame = CFrame.new(pos + Vector3.new(0, hgt / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		column.Transparency = 0.35 + 0.6 * a
	end, function()
		ring:Destroy()
		column:Destroy()
	end)
end

-- Upgrade gekauft: Lichtring und Funken am eigenen Katapult (größer bei neuer Ausbaustufe).
-- Liegt im Effektordner, weil der Server das Katapultmodell danach neu aufbaut.
function Catapult.upgradeFx(big: boolean)
	local cat = Catapult.catapultOf(LocalPlayer.UserId)
	local root = cat and cat.PrimaryPart
	if not root then
		return
	end
	local pos = root.CFrame.Position
	local color = if big then Color3.fromRGB(255, 215, 80) else Color3.fromRGB(120, 220, 255)
	local ring = Util.part(fx(), {
		name = "UpgradeRing",
		shape = "cylinder",
		size = Vector3.new(0.3, 4, 4),
		cf = CFrame.new(pos + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		color = color,
		material = Enum.Material.Neon,
		transparency = 0.15,
		shadow = false,
	})
	ring.CanCollide = false
	ring.CanQuery = false
	if not settings().lowGraphics then
		local e = Util.particles(ring, "sparkle", color, 1)
		e.Rate = 0
		e.Speed = NumberRange.new(6, 12)
		e.Acceleration = Vector3.new(0, -6, 0)
		e.SpreadAngle = Vector2.new(60, 60)
		e:Emit(if big then 60 else 24)
	end
	local maxD = if big then 30 else 18
	Anim.run(if big then 1.1 else 0.8, function(a)
		local d = 4 + a * maxD
		ring.Size = Vector3.new(0.3, d, d)
		ring.Transparency = 0.15 + 0.85 * a
	end, function()
		-- Funken noch ausklingen lassen, dann aufräumen
		Anim.after(1, function()
			ring:Destroy()
		end)
	end)
end

-- Kamera bleibt während des Schlüpfens nah am Ei (bis kurz nach dem Aufplatzen)
-- Wackeln beim Aufplatzen je Seltenheit (Studs); darunter bleibt die Kamera ruhig
function Catapult.shakeFor(rarityOrder: number): number
	if rarityOrder < 5 then
		return 0
	end
	return math.min(0.75, 0.25 + (rarityOrder - 5) * 0.15)
end

local function hatchCamera(pos: Vector3, seconds: number, token: number, shake: number?, shakeAt: number?)
	local target = CFrame.lookAt(pos + Vector3.new(13, 8, -19), pos + Vector3.new(0, 2.5, 0))
	local smooth: CFrame? = nil
	Anim.run(seconds, function(_, elapsed, dt)
		if token ~= camToken then
			return
		end
		local cam = Workspace.CurrentCamera
		if cam then
			if cam.CameraType ~= Enum.CameraType.Scriptable then
				cam.CameraType = Enum.CameraType.Scriptable
			end
			local base = (smooth or cam.CFrame):Lerp(target, math.clamp(dt * 3, 0, 1))
			smooth = base
			local offset = CFrame.new()
			if shake and shake > 0 and shakeAt then
				local t = elapsed - shakeAt
				if t >= 0 and t < 0.6 then
					local k = shake * (1 - t / 0.6)
					offset = CFrame.new(math.noise(t * 28, 1.7) * k, math.noise(t * 28, 9.3) * k, 0)
				end
			end
			cam.CFrame = base * offset
		end
	end, function()
		if token == camToken then
			Catapult.releaseCamera()
		end
	end)
end

------------------------------------------------------------------------------------------
-- Geladenes Ei im Katapult
------------------------------------------------------------------------------------------
local function unloadEgg(userId: number): Vector3?
	local l = loaded[userId]
	if not l then
		return nil
	end
	loaded[userId] = nil
	local pos = if l.egg.Parent then l.egg:GetPivot().Position else nil
	l.egg:Destroy()
	return pos
end

local function loadEgg(userId: number, eggId: string, skin: string?)
	unloadEgg(userId)
	local cat = Catapult.catapultOf(userId)
	if not cat then
		return
	end
	local egg = EggModels.build(eggId, skin, 0.75)
	makeVisualOnly(egg)
	egg.Name = "LoadedEgg_" .. userId
	egg.Parent = fx()
	egg:PivotTo(CFrame.new(slotPosition(cat) + Vector3.new(0, 4, 0)))
	loaded[userId] = { egg = egg, cat = cat }
	-- Einfallen in die Schale
	Anim.run(0.25, function(a)
		if egg.Parent and cat.Parent then
			egg:PivotTo(CFrame.new(slotPosition(cat) + Vector3.new(0, 4 * (1 - Anim.easeOut(a)), 0)))
		end
	end)
end

local function swingArm(cat: Model)
	local rest, fire = armAngles(cat)
	Anim.run(0.16, function(a)
		setArm(cat, rest + (fire - rest) * Anim.easeOut(a))
	end, function()
		Anim.run(0.8, function(a)
			setArm(cat, fire + (rest - fire) * Anim.easeInOut(a))
		end)
	end)
end

------------------------------------------------------------------------------------------
-- Flug
------------------------------------------------------------------------------------------
export type FlightOpts = {
	userId: number,
	start: Vector3,
	studs: number,
	duration: number,
	eggId: string,
	skin: string?,
	trail: string?,
	params: Ballistics.Params?,
	angle: number?,
	own: boolean,
	animal: string?,
	rarity: string?,
	luck: number?, -- tatsächliches Wurfglück (eigene Würfe)
	isNew: boolean?, -- erste Begegnung mit dieser Art
	onLand: (() -> ())?, -- sobald das Tier aus dem Ei springt
}

function Catapult.fly(o: FlightOpts)
	local landing = Catapult.landingPoint(o.start, o.studs)
	local path = Catapult.buildPath(o.start, landing, o.params, o.angle)
	local egg = EggModels.build(o.eggId, o.skin, 0.8)
	makeVisualOnly(egg)
	egg.Name = "FlyingEgg"
	egg.Parent = fx()
	attachTrail(egg, o.trail)
	Catapult.flights += 1
	local token = camToken
	local follow = o.own and settings().followCam == true
	Sound.play(if o.own then "launch" else "whoosh", { volume = if o.own then 0.8 else 0.3 })
	if follow then
		Catapult.fovKick(7, 0.45)
	end
	-- Seltene Funde kündigen sich an: das eigene Ei beginnt in der zweiten Flughälfte zu leuchten
	local rare = o.rarity and Rarities.ById[o.rarity]
	local glowPending = o.own and rare ~= nil and rare.order >= 5 and not settings().lowGraphics
	Anim.run(o.duration, function(a, _, dt)
		if glowPending and a >= 0.5 then
			glowPending = false
			local eggRoot = egg.PrimaryPart
			if eggRoot and rare then
				local rc = Util.color(rare.color)
				Util.particles(eggRoot, "sparkle", rc, 2.5)
				Util.light(eggRoot, rc, 14, 2)
			end
		end
		local p = path(a)
		local ahead = path(math.min(1, a + 0.02))
		local dir = ahead - p
		local cf = if dir.Magnitude > 1e-3 then CFrame.lookAt(p, ahead) else CFrame.new(p)
		egg:PivotTo(cf * CFrame.Angles(a * 25, 0, 0))
		if follow and token == camToken then
			cameraFollow(p, dt)
		end
	end, function()
		egg:Destroy()
		Catapult.flights -= 1
		local r = o.rarity and Rarities.ById[o.rarity]
		local big = r ~= nil and r.order >= 5
		Catapult.splash(landing, big)
		-- Das Tier schlüpft aus dem gelandeten Ei (fremde Würfe bei "Wenig Grafik" nur als Spritzer)
		local burstAt = 0
		local skip = not o.own and settings().lowGraphics == true
		if o.animal and Animals.ById[o.animal] and not skip then
			local _, at = Hatch.play({
				pos = landing,
				eggId = o.eggId,
				skin = o.skin,
				animal = o.animal,
				rarity = o.rarity,
				own = o.own,
				luck = o.luck,
				isNew = o.isNew,
				parent = fx(),
				onHatched = o.onLand,
			})
			burstAt = at
		elseif o.onLand then
			o.onLand()
		end
		if follow and token == camToken then
			local order = if r then r.order else 0
			hatchCamera(landing, burstAt + 1.6, token, Catapult.shakeFor(order), burstAt)
			if order >= 6 then
				Anim.after(burstAt, function()
					if token == camToken then
						Catapult.fovKick(-6, 0.6)
					end
				end)
			end
		end
	end)
end

------------------------------------------------------------------------------------------
-- Ablauf des eigenen Wurfs
------------------------------------------------------------------------------------------
local function setState(state: string)
	Catapult.state = state
	if state == "idle" then
		HUD.throw.setState("idle")
		HUD.throw.setMeter(nil)
	elseif state == "charging" then
		HUD.throw.setState("charging")
	elseif state == "reload" then
		HUD.throw.setState("reload", Catapult.reloadLeft)
	end
	previewDirty = true
end

function Catapult.setAngle(angle: number)
	Catapult.angle = math.clamp(math.floor(angle + 0.5), T.MinAngle, T.MaxAngle)
	HUD.throw.setAngle(Catapult.angle)
	previewDirty = true
end

function Catapult.autoAim()
	if not State.loaded then
		return
	end
	local best = Ballistics.bestAngle(Catapult.params(1), T.MinAngle, T.MaxAngle)
	Catapult.setAngle(best)
	Notify.toast(string.format("🎯 Bester Winkel bei diesem Wind: %d°", Catapult.angle), "info")
end

-- Einkommen eines frisch geschlüpften Tiers auf einer Station (mit allen Multiplikatoren)
function Catapult.incomeOf(animalId: string): number
	local a = Animals.ById[animalId]
	if not a or not State.data then
		return 0
	end
	return Formulas.petIncome(a.income, 0, 1) * Stats.incomeMultiplier(State.data, State.statsCtx())
end

-- Neue Arten und sehr seltene Funde bekommen die große Enthüllung
function Catapult.wantsReveal(hatch: any): boolean
	local animal = Animals.ById[hatch.animal]
	local rarity = animal and Rarities.ById[animal.rarity]
	if not rarity or hatch.autoDeleted then
		return false
	end
	return hatch.new == true or rarity.order >= 5
end

local function onLanded(result: any)
	local hatch = result.hatch or {}
	local animal = Animals.ById[hatch.animal]
	local rarity = animal and Rarities.ById[animal.rarity]
	Notify.hatch(result)
	if rarity and Catapult.wantsReveal(hatch) then
		Notify.reveal({
			animal = hatch.animal,
			isNew = hatch.new == true,
			luck = result.luck,
			income = Catapult.incomeOf(hatch.animal),
			subtitle = "📏 " .. Format.distance(result.distance or 0),
			duration = if rarity.order >= 5 then 5.5 else 3.5,
		})
	end
	if result.coins and result.coins > 0 then
		local label = Notify.float("+" .. Format.number(result.coins) .. " 🪙", Color3.fromRGB(255, 214, 64))
		-- ein paar Münzen fliegen zur Münzanzeige (mehr bei größeren Beträgen)
		local target = Fx.targets.coins
		if target then
			local n = math.clamp(math.floor(math.log10(math.max(10, result.coins))), 2, 7)
			Fx.fly("🪙", label, target, n)
		end
	end
	Catapult.landed:Fire(result)
end

function Catapult.release()
	if Catapult.state ~= "charging" then
		return
	end
	local elapsed = Catapult.chargeElapsed
	setState("releasing")
	HUD.throw.setState("flying")
	hidePreview()
	local cat = Catapult.catapultOf(LocalPlayer.UserId)
	local ok, result = Net.call("ThrowRelease", Catapult.angle, elapsed)
	local slotPos = unloadEgg(LocalPlayer.UserId)
	if not ok or type(result) ~= "table" then
		if cat then
			local rest = armAngles(cat)
			setArm(cat, rest)
		end
		setState("idle")
		return
	end
	if cat then
		swingArm(cat)
		-- Funken in der Farbe der Flugspur (Standardspur: golden)
		local c1 = trailColors(State.data.cosmetics.equipped.trail)
		Catapult.launchFx(cat, true, if c1 == Color3.new(1, 1, 1) then nil else c1)
	end
	if type(result.nextWind) == "number" then
		Catapult.wind = result.nextWind
		HUD.throw.setWind(Catapult.wind)
	end
	local start = slotPos or (if cat then slotPosition(cat) else nil) or (result.origin + Vector3.new(0, 6, 0))
	Catapult.fly({
		userId = LocalPlayer.UserId,
		start = start,
		studs = result.studs,
		duration = result.visualTime,
		eggId = result.egg,
		skin = State.data.cosmetics.equipped.eggSkin,
		trail = State.data.cosmetics.equipped.trail,
		params = result.params,
		own = true,
		animal = result.hatch and result.hatch.animal,
		rarity = result.hatch and result.hatch.rarity,
		luck = result.luck,
		isNew = result.hatch and result.hatch.new == true,
		onLand = function()
			onLanded(result)
		end,
	})
	Catapult.reloadLeft = result.reload or T.BaseReload
	setState("reload")
end

function Catapult.begin()
	if Catapult.state ~= "idle" or Catapult.blocked then
		return
	end
	if not Catapult.near then
		Notify.toast("Stell dich an dein Katapult, um zu werfen", "warning")
		return
	end
	setState("starting")
	local res = Net.request("ThrowBegin")
	if not res.ok then
		if res.data and type(res.data.wait) == "number" then
			Catapult.reloadLeft = res.data.wait
			setState("reload")
		else
			if res.err then
				Notify.toast(res.err, "error")
			end
			-- Auto-Wurf nach einem Fehler (z. B. keine Eier mehr) kurz pausieren
			autoPauseUntil = clock + 5
			setState("idle")
		end
		return
	end
	-- Kamera beim neuen Wurf zurück zum Spieler
	Catapult.releaseCamera()
	local data = res.data or {}
	if type(data.wind) == "number" then
		Catapult.wind = data.wind
		HUD.throw.setWind(Catapult.wind)
	end
	Catapult.chargeElapsed = 0
	loadEgg(LocalPlayer.UserId, data.egg or State.data.selectedEgg, State.data.cosmetics.equipped.eggSkin)
	Sound.play("charge")
	setState("charging")
end

function Catapult.cancel()
	if Catapult.state ~= "charging" then
		return
	end
	Net.request("ThrowCancel")
	unloadEgg(LocalPlayer.UserId)
	local cat = Catapult.catapultOf(LocalPlayer.UserId)
	if cat then
		setArm(cat, (armAngles(cat)))
	end
	setState("idle")
end

-- Ein Knopf für alles: laden, dann abwerfen
function Catapult.press()
	if Catapult.state == "idle" then
		Catapult.begin()
	elseif Catapult.state == "charging" then
		Catapult.release()
	end
end

local function autoThrowOn(): boolean
	return State.has("autoThrow") and settings().autoThrow == true
end

------------------------------------------------------------------------------------------
-- Würfe anderer Spieler
------------------------------------------------------------------------------------------
local function nearPoint(pos: Vector3): boolean
	local me = rootPosition()
	return me == nil or math.abs(me.X - pos.X) < OTHER_RANGE
end

function Catapult.onOtherCharge(payload: any)
	if type(payload) ~= "table" or payload.userId == LocalPlayer.UserId then
		return
	end
	local p = Players:GetPlayerByUserId(payload.userId)
	local eggId = Eggs.DefaultEgg
	local skin = p and p:GetAttribute("EggSkin")
	loadEgg(payload.userId, eggId, if type(skin) == "string" then skin else nil)
end

function Catapult.onOtherCancel(payload: any)
	if type(payload) == "table" then
		unloadEgg(payload.userId)
	end
end

function Catapult.onOtherThrow(payload: any)
	if type(payload) ~= "table" or payload.userId == LocalPlayer.UserId then
		return
	end
	local slotPos = unloadEgg(payload.userId)
	if typeof(payload.origin) ~= "Vector3" or not nearPoint(payload.origin) then
		return
	end
	local cat = Catapult.catapultOf(payload.userId)
	if cat then
		swingArm(cat)
		Catapult.launchFx(cat, false)
	end
	Catapult.fly({
		userId = payload.userId,
		start = slotPos or (if cat then slotPosition(cat) else payload.origin + Vector3.new(0, 6, 0)),
		studs = payload.studs,
		duration = payload.visualTime,
		eggId = payload.egg,
		skin = payload.skin,
		trail = payload.trail,
		angle = payload.angle,
		own = false,
		animal = payload.animal,
		rarity = payload.rarity,
	})
end

------------------------------------------------------------------------------------------
-- Takt
------------------------------------------------------------------------------------------
function Catapult._tick(dt: number)
	if not State.loaded then
		return
	end
	local myId = LocalPlayer.UserId
	clock += dt
	scanTimer += dt
	if scanTimer >= 0.2 then
		scanTimer = 0
		local cat = Catapult.catapultOf(myId)
		local pos = rootPosition()
		local wasNear = Catapult.near
		Catapult.near = cat ~= nil
			and pos ~= nil
			and (cat:GetPivot().Position - pos).Magnitude <= T.CatapultUseRadius
			and not Catapult.blocked
		HUD.throw.setVisible(Catapult.near)
		if wasNear ~= Catapult.near then
			previewDirty = true
		end
		local d = State.data
		HUD.throw.setEgg(d.selectedEgg, d.eggs[d.selectedEgg] or 0)
		if not Catapult.near and Catapult.state == "charging" then
			Catapult.cancel()
		end
	end

	if Catapult.state == "charging" then
		Catapult.chargeElapsed += dt
		local power = Formulas.meterValue(Catapult.chargeElapsed)
		HUD.throw.setMeter(power)
		showPrediction(power)
		local l = loaded[myId]
		if l and l.cat.Parent then
			local rest, fire = armAngles(l.cat)
			setArm(l.cat, rest - (fire - rest) * 0.12 * power)
			if l.egg.Parent then
				l.egg:PivotTo(CFrame.new(slotPosition(l.cat)))
			end
		end
		previewDirty = true
		if Catapult.chargeElapsed > T.MaxChargeTime - 0.5 then
			Catapult.cancel()
			Notify.toast("Zu lange gezielt – lade neu!", "warning")
		elseif autoThrowOn() and power >= 0.985 then
			Catapult.release()
		end
	elseif Catapult.state == "reload" then
		Catapult.reloadLeft -= dt
		if Catapult.reloadLeft <= 0 then
			Catapult.reloadLeft = 0
			setState("idle")
		else
			HUD.throw.setState("reload", Catapult.reloadLeft)
		end
	elseif Catapult.state == "idle" and Catapult.near and autoThrowOn() and clock >= autoPauseUntil then
		task.spawn(Catapult.begin)
	end

	-- Geladene Eier anderer Spieler mitbewegen
	for userId, l in pairs(loaded) do
		if userId ~= myId and l.egg.Parent and l.cat.Parent then
			l.egg:PivotTo(CFrame.new(slotPosition(l.cat)))
		end
	end

	-- Vorschau (gedrosselt)
	previewTimer += dt
	if previewDirty and previewTimer >= 0.1 then
		previewTimer = 0
		previewDirty = false
		local show = Catapult.near
			and settings().trajectory == true
			and (Catapult.state == "idle" or Catapult.state == "charging")
		if show then
			local power = if Catapult.state == "charging" then Formulas.meterValue(Catapult.chargeElapsed) else 1
			drawPreview(power)
			if Catapult.state == "idle" then
				showPrediction(1)
			end
		else
			hidePreview()
		end
	end
end

------------------------------------------------------------------------------------------
-- Eingaben
------------------------------------------------------------------------------------------
local function onInput(input: InputObject, processed: boolean)
	if processed or not Catapult.near then
		return
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.F or key == Enum.KeyCode.ButtonR2 then
		task.spawn(Catapult.press)
	elseif key == Enum.KeyCode.Up or key == Enum.KeyCode.ButtonR1 then
		Catapult.setAngle(Catapult.angle + 2)
	elseif key == Enum.KeyCode.Down or key == Enum.KeyCode.ButtonL1 then
		Catapult.setAngle(Catapult.angle - 2)
	elseif key == Enum.KeyCode.G or key == Enum.KeyCode.ButtonY then
		Catapult.autoAim()
	end
end

function Catapult.init()
	local RunService = game:GetService("RunService")
	HUD.onThrowPressed:Connect(function()
		Catapult.press()
	end)
	HUD.onAngle:Connect(function(delta: number)
		Catapult.setAngle(Catapult.angle + delta)
	end)
	HUD.onAutoAim:Connect(function()
		Catapult.autoAim()
	end)
	UserInputService.InputBegan:Connect(onInput)
	Net.on("ThrowCharge", Catapult.onOtherCharge)
	Net.on("ThrowCancel", Catapult.onOtherCancel)
	Net.on("ThrowVisual", Catapult.onOtherThrow)
	Fx.upgraded:Connect(function(_upgradeId: string, _level: number, newTier: number?)
		Catapult.upgradeFx(newTier ~= nil)
	end)
	State.watch({ "selectedEgg", "catapults", "settings" }, function()
		previewDirty = true
	end)
	State.loadedSignal:Connect(function()
		Net.spawn("ThrowInfo", function(ok, data)
			if ok and type(data) == "table" then
				Catapult.wind = data.wind or 0
				HUD.throw.setWind(Catapult.wind)
				if type(data.wait) == "number" and data.wait > 0 then
					Catapult.reloadLeft = data.wait
					setState("reload")
				end
			end
		end)
	end)
	HUD.throw.setAngle(Catapult.angle)
	RunService.Heartbeat:Connect(Catapult._tick)
end

return Catapult
