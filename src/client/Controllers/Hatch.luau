--!strict
-- Schlüpfen am Landepunkt (Client, rein visuell): Das geworfene Ei taucht aus dem Wasser auf,
-- bekommt leuchtende Risse und platzt auf – das Tier springt aus der Schale und steht in der
-- Eierschale auf dem Wasser. Jede Welt hat ihre eigene Brut-Animation (Schaukeln, Zittern im
-- Eisblock, Blätterwirbel, Lava-Kochen, Wolkenschweben, Sternenportal, Party-Hüpfer); Spannung,
-- Licht und Splitter steigen mit der Seltenheit. Welches Tier schlüpft, entscheidet allein der
-- Server (Wurf-Ergebnis) – hier wird nur gezeigt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Eggs = require(Shared.Config.Eggs)
local Animals = require(Shared.Config.Animals)
local Rarities = require(Shared.Config.Rarities)
local Format = require(Shared.Logic.Format)
local EggModels = require(Shared.Visual.EggModels)
local AnimalModels = require(Shared.Visual.AnimalModels)
local AnimalRig = require(Shared.Visual.AnimalRig)
local Util = require(Shared.Visual.Util)

local Client = script.Parent.Parent
local Anim = require(Client.Core.Anim)
local Sound = require(Client.Core.Sound)
local State = require(Client.Core.State)

local Hatch = {}

export type Style = {
	label: string, -- Name der Animation (Doku/Tests)
	motion: string, -- Bewegung des Eis: rock | shiver | spin | boil | float | orbit | bounce
	burst: string, -- Partikelart beim Aufplatzen (Util.particles)
	extra: string, -- Zusatz: fountain | ice | leaves | heat | cloud | portal | confetti
}

-- Brut-Animation je Welt der Eier
Hatch.Styles = {
	tropical = { label = "Wellen-Schaukeln", motion = "rock", burst = "bubbles", extra = "fountain" },
	frozen = { label = "Eis-Zittern", motion = "shiver", burst = "snow", extra = "ice" },
	jungle = { label = "Blätter-Wirbel", motion = "spin", burst = "leaves", extra = "leaves" },
	volcano = { label = "Lava-Kochen", motion = "boil", burst = "fire", extra = "heat" },
	sky = { label = "Wolken-Schweben", motion = "float", burst = "sparkle", extra = "cloud" },
	galaxy = { label = "Sternen-Portal", motion = "orbit", burst = "stars", extra = "portal" },
	event = { label = "Party-Hüpfer", motion = "bounce", burst = "rainbow", extra = "confetti" },
} :: { [string]: Style }

Hatch.Settle = GameConfig.Hatch.Settle -- Auftauchen nach dem Aufschlag
Hatch.EggSize = 1.3
Hatch.AnimalSize = 1.6
Hatch.active = 0 -- laufende Schlüpf-Szenen

local CONFETTI = {
	Color3.fromRGB(255, 90, 90),
	Color3.fromRGB(255, 210, 60),
	Color3.fromRGB(90, 230, 110),
	Color3.fromRGB(80, 180, 255),
	Color3.fromRGB(200, 110, 255),
}

function Hatch.styleFor(eggId: string): Style
	local egg = Eggs.ById[eggId] or Eggs.ById[Eggs.DefaultEgg]
	return Hatch.Styles[egg.world] or Hatch.Styles.tropical
end

-- Dauer der Spannung (bis zum Aufplatzen), Zeigedauer des Tiers und Gesamtdauer
function Hatch.timing(rarityOrder: number): (number, number, number)
	local burst = GameConfig.hatchDelay(rarityOrder)
	local show = if rarityOrder >= 5 then GameConfig.Hatch.ShowRare else GameConfig.Hatch.Show
	return burst - Hatch.Settle, show, burst + show
end

-- Leuchtfarbe einer Seltenheit (dunkle Farben wie "Geheim" leuchten violett)
function Hatch.glowColor(rarityId: string?): Color3
	local r = rarityId and Rarities.ById[rarityId]
	if not r then
		return Color3.new(1, 1, 1)
	end
	local c = Util.color(r.color)
	if math.max(c.R, c.G, c.B) < 0.4 then
		return Color3.fromRGB(200, 120, 255)
	end
	return c
end

local function lowGraphics(): boolean
	local d = State.data
	return d ~= nil and d.settings ~= nil and d.settings.lowGraphics == true
end

local function visual(model: Instance)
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

-- Bewegung des Eis während der Spannung: Versatz und Drehung (p = Fortschritt 0..1)
function Hatch.motion(motion: string, p: number, t: number): (Vector3, CFrame)
	local k = 0.25 + 0.75 * p -- wird immer wilder
	if motion == "shiver" then -- zittert im Eisblock
		local j = 0.14 * k
		return Vector3.new(math.sin(t * 61) * j, 0, math.cos(t * 53) * j),
			CFrame.Angles(math.sin(t * 43) * 0.05 * k, 0, math.sin(t * 47) * 0.12 * k)
	elseif motion == "spin" then -- dreht sich immer schneller
		return Vector3.new(0, 0.25 * math.sin(t * 4), 0), CFrame.Angles(0, t * (3 + 20 * p * p), math.sin(t * 6) * 0.15)
	elseif motion == "boil" then -- hüpft wie in kochendem Wasser
		local hop = math.abs(math.sin(t * (6 + 8 * p))) * (0.3 + 1.5 * p)
		return Vector3.new(0, hop, 0), CFrame.Angles(math.sin(t * 11) * 0.16 * k, 0, math.cos(t * 9) * 0.12 * k)
	elseif motion == "float" then -- schwebt hoch und plumpst zum Schlüpfen zurück
		local q = math.min(1, p / 0.9)
		return Vector3.new(math.sin(t * 2) * 0.4, 5 * math.sin(math.pi * q), 0),
			CFrame.Angles(math.sin(t * 3) * 0.2, t * 1.5, math.cos(t * 2.5) * 0.2)
	elseif motion == "orbit" then -- schwebt über dem Portal und kreiselt
		local lift = 2.5 * math.min(1, p / 0.2) * (1 - math.clamp((p - 0.85) / 0.15, 0, 1))
		return Vector3.new(0, lift, 0), CFrame.Angles(0.35 * k, t * (2 + 16 * p), 0)
	elseif motion == "bounce" then -- fröhliche Sprünge
		local hop = math.abs(math.sin(t * 7)) * (0.8 + 1.8 * p)
		return Vector3.new(0, hop, 0), CFrame.Angles(0, 0, math.sin(t * 14) * 0.25 * k)
	end
	-- "rock": schaukelt wie eine Boje
	return Vector3.new(0, math.sin(t * 5) * 0.25, 0),
		CFrame.Angles(math.sin(t * 9) * 0.35 * k, 0, math.cos(t * 7) * 0.28 * k)
end

------------------------------------------------------------------------------------------
-- Bausteine
------------------------------------------------------------------------------------------
-- Leuchtende Risse auf der oberen Schalenhälfte (anfangs unsichtbar, Teil des Eimodells)
local function addCracks(egg: Model, count: number, color: Color3): { BasePart }
	local list = {}
	local w, h = 2 * Hatch.EggSize, 2.6 * Hatch.EggSize
	local rw, rh = w / 2, h / 2
	for i = 1, count do
		local a = i * 2.39996
		local yy = rh * (-0.15 + 0.85 * ((i * 0.618) % 1))
		local ring = math.sqrt(math.max(0, 1 - (yy / rh) ^ 2)) * rw
		local pos = Vector3.new(math.cos(a) * ring, yy, math.sin(a) * ring)
		local normal = Vector3.new(pos.X / rw ^ 2, pos.Y / rh ^ 2, pos.Z / rw ^ 2).Unit
		local tilt = if i % 2 == 0 then 0.5 else -0.45
		local len = 0.55 + 0.2 * (i % 3)
		local base = CFrame.lookAt(pos + normal * 0.03, pos + normal * 2) * CFrame.Angles(0, 0, tilt)
		local first = Util.part(egg, {
			name = "Crack",
			size = Vector3.new(0.13, len, 0.08),
			cf = base,
			color = color,
			material = Enum.Material.Neon,
			transparency = 1,
			shadow = false,
		})
		local second = Util.part(egg, {
			name = "Crack",
			size = Vector3.new(0.12, len * 0.7, 0.08),
			cf = base * CFrame.new(0, len / 2, 0) * CFrame.Angles(0, 0, -2 * tilt) * CFrame.new(0, len * 0.35, 0),
			color = color,
			material = Enum.Material.Neon,
			transparency = 1,
			shadow = false,
		})
		table.insert(list, first)
		table.insert(list, second)
	end
	return list
end

-- Untere Schalenhälfte mit gezacktem Rand: das "Boot", in dem das Tier steht
local function buildCup(parent: Instance, pos: Vector3, color: Color3): (Model, number)
	local cup = Instance.new("Model")
	cup.Name = "HatchShell"
	local w = 2 * Hatch.EggSize * 1.05
	local hh = 2.6 * Hatch.EggSize * 0.55
	local bowl = Util.part(cup, {
		name = "Bowl",
		shape = "ellipsoid",
		size = Vector3.new(w, hh, w),
		cf = CFrame.new(pos + Vector3.new(0, 0.15, 0)),
		color = color,
		shadow = false,
	})
	cup.PrimaryPart = bowl
	local r = w / 2 * 0.86
	local rimY = 0.15 + hh / 2 * math.sqrt(math.max(0, 1 - 0.86 ^ 2)) + 0.22
	for i = 1, 8 do
		local a = i * math.pi * 2 / 8
		local at = pos + Vector3.new(math.cos(a) * r, rimY, math.sin(a) * r)
		Util.part(cup, {
			name = "Tooth",
			size = Vector3.new(0.8, if i % 2 == 0 then 0.75 else 0.45, 0.18),
			cf = CFrame.lookAt(at, at + Vector3.new(math.cos(a), 0, math.sin(a)))
				* CFrame.Angles(0, 0, if i % 2 == 0 then 0.25 else -0.2),
			color = color,
			shadow = false,
		})
	end
	cup.Parent = parent
	return cup, 0.15 + hh / 2
end

type Shard = { part: BasePart, origin: Vector3, vel: Vector3, spin: Vector3 }

local function spawnShards(parent: Instance, center: Vector3, colors: { Color3 }, count: number, rng: Random): { Shard }
	local list = {}
	for i = 1, count do
		local a = rng:NextNumber(0, math.pi * 2)
		local s = rng:NextNumber(4, 11)
		local size = rng:NextNumber(0.3, 0.75)
		local p = Util.part(parent, {
			name = "Shard",
			size = Vector3.new(size, size * rng:NextNumber(0.6, 1.2), 0.14),
			cf = CFrame.new(center),
			color = colors[(i % #colors) + 1],
			shadow = false,
		})
		table.insert(list, {
			part = p,
			origin = center + Vector3.new(math.cos(a), rng:NextNumber(-0.3, 0.8), math.sin(a)),
			vel = Vector3.new(math.cos(a) * s, rng:NextNumber(9, 18), math.sin(a) * s),
			spin = Vector3.new(rng:NextNumber(-9, 9), rng:NextNumber(-9, 9), rng:NextNumber(-9, 9)),
		})
	end
	return list
end

local function facing(at: Vector3): CFrame
	local cam = Workspace.CurrentCamera
	if cam then
		local look = cam.CFrame.Position - at
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.1 then
			-- Tiere schauen entlang -Z (LookVector) – also direkt zur Kamera
			return CFrame.lookAt(at, at + flat.Unit)
		end
	end
	return CFrame.new(at)
end

local function modelHeight(model: Model, baseY: number): number
	local top = baseY
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then
			top = math.max(top, d.CFrame.Position.Y + d.Size.Y / 2)
		end
	end
	return top - baseY
end

------------------------------------------------------------------------------------------
-- Ablauf
------------------------------------------------------------------------------------------
export type PlayOpts = {
	pos: Vector3, -- Aufschlagpunkt auf dem Wasser
	eggId: string,
	skin: string?,
	animal: string?,
	rarity: string?,
	own: boolean,
	luck: number?, -- tatsächliches Wurfglück (nur eigene Würfe)
	isNew: boolean?, -- erste Begegnung mit dieser Art
	onHatched: (() -> ())?, -- im Moment des Aufplatzens
	parent: Instance,
}

-- Spielt die Schlüpf-Szene ab; liefert die Gesamtdauer und den Zeitpunkt des Aufplatzens
function Hatch.play(o: PlayOpts): (number, number)
	local style = Hatch.styleFor(o.eggId)
	local rarity = o.rarity and Rarities.ById[o.rarity]
	local order = if rarity then rarity.order else 1
	local suspense, _, total = Hatch.timing(order)
	local burstAt = Hatch.Settle + suspense
	local low = lowGraphics()
	local glow = Hatch.glowColor(o.rarity)
	local seed = math.floor(math.abs(o.pos.X) * 7 + math.abs(o.pos.Z) * 13) % 100000
	local rng = Random.new(seed)
	local folder = Instance.new("Folder")
	folder.Name = "Hatch"
	folder.Parent = o.parent
	Hatch.active += 1

	-- Ei, Risse, Licht
	local egg = EggModels.build(o.eggId, o.skin, Hatch.EggSize)
	egg.Name = "HatchEgg"
	local shell = egg.PrimaryPart :: BasePart
	local shellColor = shell.Color
	local spotColor = shellColor
	for _, d in ipairs(egg:GetChildren()) do
		if d:IsA("BasePart") and d.Name == "Spot" then
			spotColor = d.Color
			break
		end
	end
	local cracks = addCracks(egg, if low then 3 else 3 + math.min(order, 6), glow)
	local light = Util.light(shell, glow, 8 + order * 2, 0)
	local eggH = 2.6 * Hatch.EggSize
	local restY = eggH * 0.36 -- leicht eingetaucht
	local base = Vector3.new(o.pos.X, 0, o.pos.Z)

	-- Zusatz je Welt
	local emitter: ParticleEmitter? = nil
	local iceBlock: BasePart? = nil
	local puffs: { BasePart } = {}
	local ring: BasePart? = nil
	if style.extra == "ice" then
		iceBlock = Util.part(egg, {
			name = "IceBlock",
			size = Vector3.new(2 * Hatch.EggSize + 0.9, eggH + 0.6, 2 * Hatch.EggSize + 0.9),
			cf = CFrame.new(),
			color = Color3.fromRGB(175, 228, 255),
			material = Enum.Material.Ice,
			transparency = 0.45,
			shadow = false,
		})
	elseif style.extra == "cloud" then
		for i = 1, 3 do
			local a = i * math.pi * 2 / 3
			table.insert(
				puffs,
				Util.part(egg, {
					name = "Puff",
					shape = "ball",
					size = Vector3.new(2.2, 2.2, 2.2),
					cf = CFrame.new(math.cos(a) * 1.2, -eggH * 0.42, math.sin(a) * 1.2),
					color = Color3.fromRGB(255, 255, 255),
					transparency = 0.1,
					shadow = false,
				})
			)
		end
	elseif style.extra == "portal" then
		ring = Util.part(folder, {
			name = "Portal",
			shape = "cylinder",
			size = Vector3.new(0.2, 0.1, 0.1),
			cf = CFrame.new(base + Vector3.new(0, 0.15, 0)) * Util.vcyl(),
			color = glow:Lerp(Color3.fromRGB(140, 80, 255), 0.5),
			material = Enum.Material.Neon,
			transparency = 0.35,
			shadow = false,
		})
	end
	if style.extra == "fountain" then
		emitter = Util.particles(shell, "bubbles", nil, if low then 0.5 else 1.5)
	elseif style.extra == "leaves" then
		emitter = Util.particles(shell, "leaves", nil, if low then 0.6 else 2)
	elseif style.extra == "heat" then
		emitter = Util.particles(shell, "fire", nil, 0)
	elseif style.extra == "portal" then
		emitter = Util.particles(shell, "stars", nil, if low then 0.6 else 1.5)
	elseif style.extra == "confetti" then
		emitter = Util.particles(shell, "rainbow", nil, if low then 0.6 else 1.5)
	end
	visual(egg)
	egg.Parent = folder
	egg:PivotTo(CFrame.new(base + Vector3.new(0, -eggH, 0)))

	-- Lichtsäule für Legendär und seltener
	local beam: BasePart? = nil
	if order >= 5 then
		beam = Util.part(folder, {
			name = "Beam",
			shape = "cylinder",
			size = Vector3.new(0.1, 2.5, 2.5),
			cf = CFrame.new(base) * Util.vcyl(),
			color = glow,
			material = Enum.Material.Neon,
			transparency = 0.55,
			shadow = false,
		})
	end

	-- Zustand nach dem Aufplatzen
	local burst = false
	local shards: { Shard } = {}
	local cup: Model? = nil
	local cupTop = 0
	local animal: Model? = nil
	local rig: AnimalRig.Rig? = nil
	local animalHeight = 3
	local from = base
	local face = CFrame.new()
	local flash: BasePart? = nil
	local crackSound = 0

	local function doBurst(center: Vector3)
		burst = true
		Sound.play("splash", { volume = 0.5, pitch = 1.4 })
		Sound.play("pop", { volume = if o.own then 0.9 else 0.4 })
		local colors = { shellColor, shellColor, spotColor }
		if style.extra == "ice" then
			colors = { Color3.fromRGB(175, 228, 255), Color3.fromRGB(230, 248, 255), shellColor }
		elseif style.extra == "confetti" then
			colors = CONFETTI
		elseif style.extra == "heat" then
			colors = { Color3.fromRGB(255, 120, 30), shellColor, Color3.fromRGB(60, 40, 40) }
		end
		local n = math.min(28, 8 + 2 * order)
		shards = spawnShards(folder, center, colors, if low then math.ceil(n / 2) else n, rng)
		local fxPart = Util.part(folder, {
			name = "BurstFX",
			size = Vector3.new(1, 1, 1),
			cf = CFrame.new(center),
			transparency = 1,
			shadow = false,
		})
		local burstEmitter = Util.particles(fxPart, style.burst, glow, 1)
		burstEmitter.Rate = 0
		burstEmitter.Speed = NumberRange.new(6, 14)
		burstEmitter:Emit(if low then 12 else 20 + 6 * order)
		local sparkle = Util.particles(fxPart, "sparkle", glow, 1)
		sparkle.Rate = 0
		sparkle.Speed = NumberRange.new(4, 9)
		sparkle:Emit(if low then 6 else 10 + 4 * order)
		flash = Util.part(folder, {
			name = "Flash",
			shape = "ball",
			size = Vector3.new(1, 1, 1),
			cf = CFrame.new(center),
			color = glow,
			material = Enum.Material.Neon,
			transparency = 0.2,
			shadow = false,
		})
		egg:Destroy()
		iceBlock = nil
		cup, cupTop = buildCup(folder, base, shellColor)
		visual(cup :: Model)
		from = center
		if o.animal and Animals.ById[o.animal] then
			local m = AnimalModels.build(o.animal, 0, Hatch.AnimalSize)
			visual(m)
			m.Name = "HatchAnimal"
			m.Parent = folder
			face = facing(base)
			m:PivotTo(CFrame.new(center) * face.Rotation)
			animalHeight = math.max(2, modelHeight(m, center.Y))
			animal = m
			rig = AnimalRig.new(m)
			-- Namensschild über dem Tier
			local tag = Util.billboard(
				(cup :: Model).PrimaryPart :: BasePart,
				UDim2.fromOffset(240, if o.own then 84 else 56),
				Vector3.new(0, cupTop + animalHeight + 2, 0),
				if o.own then 400 else 160
			)
			tag.Name = "HatchTag"
			tag.AlwaysOnTop = true
			local a = Animals.ById[o.animal]
			Util.text(tag, a.name, { name = "Name", size = UDim2.new(1, 0, 0, 30), color = glow, stroke = 0 })
			local info = if rarity then rarity.name else ""
			if o.isNew then
				info = "NEU! • " .. info
			end
			Util.text(tag, info, {
				name = "Rarity",
				size = UDim2.new(1, 0, 0, 22),
				position = UDim2.fromOffset(0, 30),
				color = if o.isNew then Color3.fromRGB(255, 225, 70) else Color3.new(1, 1, 1),
			})
			if o.own and o.luck then
				Util.text(tag, "🍀 " .. Format.multiplier(o.luck) .. " Glück", {
					name = "Luck",
					size = UDim2.new(1, 0, 0, 24),
					position = UDim2.fromOffset(0, 54),
					color = Color3.fromRGB(140, 255, 140),
				})
			end
		end
		if o.onHatched then
			o.onHatched()
		end
	end

	Anim.run(total, function(_, t)
		if not burst then
			-- 1) Auftauchen mit Nachwippen
			local settle = math.min(1, t / Hatch.Settle)
			local rise = 1 - (1 - settle) ^ 3
			local y = -eggH + (eggH + restY) * rise + math.sin(settle * math.pi) * 0.8
			-- 2) Spannung: Bewegung, Risse, Licht, Weltzusatz
			local p = math.clamp((t - Hatch.Settle) / suspense, 0, 1)
			local offset, rot = Vector3.new(), CFrame.new()
			if t > Hatch.Settle then
				offset, rot = Hatch.motion(style.motion, p, t - Hatch.Settle)
			end
			local cf = CFrame.new(base + Vector3.new(0, y, 0) + offset) * rot
			egg:PivotTo(cf)
			local shown = 0
			for i, c in ipairs(cracks) do
				if p >= (i / #cracks) * 0.92 then
					c.Transparency = 0
					shown += 1
				end
			end
			if shown > crackSound then
				crackSound = shown
				if shown % 2 == 1 then
					Sound.play("crack", { volume = if o.own then 0.5 else 0.2, pitch = 0.9 + 0.3 * p })
				end
			end
			light.Brightness = p * (1 + order * 0.6)
			if style.extra == "heat" then
				shell.Color = shellColor:Lerp(Color3.fromRGB(255, 110, 30), p)
				if emitter then
					emitter.Rate = (if low then 4 else 12) * p
				end
			elseif style.extra == "ice" and iceBlock then
				iceBlock.Transparency = 0.45 + 0.3 * p
			elseif style.extra == "cloud" then
				for i, puff in ipairs(puffs) do
					local s = 2.2 + math.sin(t * 3 + i) * 0.3
					puff.Size = Vector3.new(s, s, s)
				end
			end
			if ring then
				local d = 1 + 6 * math.min(1, t / Hatch.Settle) + math.sin(t * 6) * 0.3
				ring.Size = Vector3.new(0.2, d, d)
				ring.CFrame = CFrame.new(base + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, t * 3, 0) * Util.vcyl()
			end
			if beam then
				local hgt = 60 * p
				beam.Size = Vector3.new(math.max(0.1, hgt), 2.5 + p, 2.5 + p)
				beam.CFrame = CFrame.new(base + Vector3.new(0, hgt / 2, 0)) * Util.vcyl()
			end
			if t >= burstAt then
				doBurst(cf.Position)
			end
			return
		end

		-- 3) Nach dem Aufplatzen
		local u = t - burstAt
		for _, s in ipairs(shards) do
			if s.part.Parent then
				local pos = s.origin + s.vel * u + Vector3.new(0, -40, 0) * (0.5 * u * u)
				if pos.Y < -0.5 or u > 1.4 then
					s.part:Destroy()
				else
					s.part.CFrame = CFrame.new(pos) * CFrame.Angles(s.spin.X * u, s.spin.Y * u, s.spin.Z * u)
					s.part.Transparency = math.clamp((u - 0.7) / 0.7, 0, 1)
				end
			end
		end
		if flash and flash.Parent then
			local f = math.min(1, u / 0.45)
			local d = 1 + (8 + order * 1.5) * f
			flash.Size = Vector3.new(d, d, d)
			flash.Transparency = 0.2 + 0.8 * f
			if f >= 1 then
				flash:Destroy()
			end
		end
		if ring and ring.Parent then
			local f = math.min(1, u / 0.6)
			local d = 7 + 14 * f
			ring.Size = Vector3.new(0.2, d, d)
			ring.Transparency = 0.35 + 0.65 * f
			if f >= 1 then
				ring:Destroy()
			end
		end
		if beam and beam.Parent then
			local f = math.min(1, u / 0.8)
			local w = 2.5 + 6 * f
			beam.Size = Vector3.new(beam.Size.X, w, w)
			beam.Transparency = 0.55 + 0.45 * f
			if f >= 1 then
				beam:Destroy()
			end
		end
		local sink = math.clamp((t - (total - 0.5)) / 0.5, 0, 1)
		if cup then
			cup:PivotTo(CFrame.new(base + Vector3.new(0, 0.15 - 4 * sink, 0)))
		end
		if animal then
			local stand = base + Vector3.new(0, cupTop - 0.15, 0)
			local cf: CFrame
			if u < 0.6 then
				-- Sprung aus der Schale: Bogen mit einer Drehung
				local a = u / 0.6
				local p = from:Lerp(stand, a) + Vector3.new(0, 4.5 * math.sin(math.pi * a), 0)
				cf = CFrame.new(p) * face.Rotation * CFrame.Angles(0, (1 - a) * math.pi * 2, 0)
			else
				-- Freudentanz in der Schale: Hüpfen, Flügelschlag, Schwanzwedeln je Tierart
				local w = u - 0.6
				cf = CFrame.new(stand + Vector3.new(0, -4 * sink, 0))
					* face.Rotation
					* CFrame.Angles(0, math.sin(w * 3) * 0.25, 0)
			end
			if rig and u >= 0.6 then
				rig:update(cf, u - 0.6, sink < 0.05, true)
			else
				animal:PivotTo(cf)
			end
		end
	end, function()
		Hatch.active -= 1
		folder:Destroy()
	end)
	return total, burstAt
end

return Hatch
