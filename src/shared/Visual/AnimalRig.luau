--!strict
-- Lebendige Tiere ohne Animations-Assets. Ein Rig merkt sich die Lage jedes Teils relativ zum
-- Modell und bewegt pro Bild einzelne Gruppen (Flügel schlagen, Schwanz wedelt, Ohren zucken,
-- Tentakel schwingen, Augen blinzeln) sowie den ganzen Körper passend zur Tierart (atmen, hüpfen,
-- watscheln, schweben, schlängeln). Alle Teile werden mit einem BulkMoveTo-Aufruf gesetzt.
--
--   local rig = AnimalRig.new(model)
--   rig:update(baseCFrame, zeit, laeuft, details)   -- details = false: nur Körperbewegung

local AnimalRig = {}
AnimalRig.__index = AnimalRig

local GROUP: { [string]: string } = {
	Wing = "wing",
	Tail = "tail",
	TailTip = "tail",
	TailFin = "tail",
	Fluke = "tail",
	Feather = "tail",
	Ear = "ear",
	EarIn = "ear",
	Tentacle = "tentacle",
	TentacleTip = "tentacle",
	SideFin = "fin",
}

-- Bewegungsstil je Grundform
local STYLE: { [string]: string } = {
	quadruped = "trot",
	dragon = "trot",
	biped = "waddle",
	bird = "hop",
	fish = "swim",
	jelly = "float",
	spirit = "float",
	octopus = "float",
	snake = "slither",
	crab = "scuttle",
	turtle = "trot",
	seal = "waddle",
	frog = "hop",
}

export type Rig = typeof(setmetatable(
	{} :: {
		model: Model,
		parts: { BasePart },
		offsets: { CFrame },
		groups: { string },
		hinges: { Vector3 },
		sides: { number },
		phases: { number },
		cfs: { CFrame },
		eyes: { SpecialMesh },
		eyeScale: { Vector3 },
		shines: { BasePart },
		shineT: { number },
		style: string,
		scale: number,
		phase: number,
		nextBlink: number,
		blinkUntil: number,
		blinking: boolean,
		rng: Random,
	},
	AnimalRig
))

local bulkOk = true
local function moveAll(parts: { BasePart }, cfs: { CFrame })
	if bulkOk then
		local ok = pcall(function()
			(workspace :: any):BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		end)
		if ok then
			return
		end
		bulkOk = false
	end
	for i, p in ipairs(parts) do
		p.CFrame = cfs[i]
	end
end

function AnimalRig.new(model: Model): Rig
	local pivot = model:GetPivot()
	local scale = model:GetAttribute("Scale")
	local S = if type(scale) == "number" then scale else 1
	local kind = model:GetAttribute("Kind")
	local self = setmetatable({
		model = model,
		parts = {},
		offsets = {},
		groups = {},
		hinges = {},
		sides = {},
		phases = {},
		cfs = {},
		eyes = {},
		eyeScale = {},
		shines = {},
		shineT = {},
		style = STYLE[if type(kind) == "string" then kind else ""] or "trot",
		scale = S,
		phase = (pivot.Position.X * 0.37 + pivot.Position.Z * 0.11) % 6.28,
		nextBlink = 0,
		blinkUntil = 0,
		blinking = false,
		rng = Random.new(math.floor(pivot.Position.X * 13 + pivot.Position.Z * 7)),
	}, AnimalRig)
	if model:GetAttribute("Hover") == true and self.style ~= "swim" then
		self.style = "float"
	end

	-- Gruppen sammeln
	local tailMinZ, tailY, tailN = math.huge, 0, 0
	local tentTop = -math.huge
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local off = pivot:ToObjectSpace(d.CFrame)
			local g = GROUP[d.Name] or "static"
			table.insert(self.parts, d)
			table.insert(self.offsets, off)
			table.insert(self.groups, g)
			table.insert(self.cfs, d.CFrame)
			table.insert(self.sides, if off.Position.X >= 0 then 1 else -1)
			table.insert(self.phases, math.atan2(off.Position.Z, off.Position.X))
			if g == "tail" then
				tailMinZ = math.min(tailMinZ, off.Position.Z)
				tailY += off.Position.Y
				tailN += 1
			elseif g == "tentacle" then
				tentTop = math.max(tentTop, off.Position.Y)
			end
			if d.Name == "Eye" then
				local mesh = d:FindFirstChildOfClass("SpecialMesh")
				if mesh then
					table.insert(self.eyes, mesh)
					table.insert(self.eyeScale, mesh.Scale)
				end
			elseif d.Name == "Shine" then
				table.insert(self.shines, d)
				table.insert(self.shineT, d.Transparency)
			end
		end
	end
	local tailHinge = Vector3.new(0, if tailN > 0 then tailY / tailN else 0, tailMinZ - 0.35 * S)
	local tentHinge = Vector3.new(0, tentTop + 0.5 * S, 0)
	for i, g in ipairs(self.groups) do
		local pos = self.offsets[i].Position
		if g == "wing" or g == "fin" then
			self.hinges[i] = Vector3.new(self.sides[i] * 0.35 * S, pos.Y, pos.Z)
		elseif g == "tail" then
			self.hinges[i] = tailHinge
		elseif g == "ear" then
			self.hinges[i] = pos - Vector3.new(0, 0.18 * S, 0)
		elseif g == "tentacle" then
			self.hinges[i] = tentHinge
		else
			self.hinges[i] = pos
		end
	end
	return self
end

local function around(hinge: Vector3, rot: CFrame, off: CFrame): CFrame
	return CFrame.new(hinge) * rot * CFrame.new(-hinge) * off
end

-- Körperbewegung relativ zur Grundlage (Höhe, Neigung, Drehung)
function AnimalRig.body(self: Rig, t: number, moving: boolean): CFrame
	local S = self.scale
	local p = t + self.phase
	local style = self.style
	if moving then
		if style == "hop" then
			return CFrame.new(0, math.abs(math.sin(p * 9)) * 0.7 * S, 0) * CFrame.Angles(-0.12, 0, 0)
		elseif style == "waddle" then
			return CFrame.new(0, math.abs(math.sin(p * 8)) * 0.25 * S, 0) * CFrame.Angles(0, 0, math.sin(p * 8) * 0.14)
		elseif style == "swim" or style == "float" then
			return CFrame.new(0, 0.6 * S + math.sin(p * 3) * 0.25 * S, 0)
				* CFrame.Angles(-0.1, math.sin(p * 3) * 0.12, math.sin(p * 3) * 0.1)
		elseif style == "slither" then
			return CFrame.Angles(0, math.sin(p * 7) * 0.3, 0)
		elseif style == "scuttle" then
			return CFrame.new(math.sin(p * 14) * 0.08 * S, math.abs(math.sin(p * 14)) * 0.12 * S, 0)
		end
		return CFrame.new(0, math.abs(math.sin(p * 10)) * 0.38 * S, 0) * CFrame.Angles(math.sin(p * 10) * 0.07, 0, 0)
	end
	if style == "swim" or style == "float" then
		return CFrame.new(0, 0.35 * S + math.sin(p * 1.7) * 0.28 * S, 0)
			* CFrame.Angles(math.sin(p * 1.1) * 0.06, math.sin(p * 0.6) * 0.35, math.sin(p * 1.7) * 0.06)
	end
	-- im Stand: atmen, ab und zu ein Freudensprung, umschauen
	local cycle = (p * 0.9) % 7
	local jump = if cycle < 0.45 then math.sin(cycle / 0.45 * math.pi) * 0.55 * S else 0
	local breathe = math.sin(p * 2.4) * 0.03 * S
	local look = math.sin(p * 0.55) * 0.35
	if style == "slither" then
		return CFrame.Angles(0, look + math.sin(p * 2) * 0.08, 0)
	end
	return CFrame.new(0, breathe + jump, 0) * CFrame.Angles(0, look, 0)
end

-- Ein Bild berechnen. base = Standort (Bodenmitte, Blick -Z); details: Gruppen und Blinzeln
function AnimalRig.update(self: Rig, base: CFrame, t: number, moving: boolean, details: boolean)
	local root = base * self:body(t, moving)
	local p = t + self.phase
	local flapSpeed = if moving then 16 else 3
	local flapAmp = if moving then 0.55 elseif self.style == "hop" then 0.12 else 0.2
	local wag = math.sin(p * (if moving then 9 else 3)) * (if self.style == "swim" then 0.35 else 0.3)
	local twitch = math.max(0, math.sin(p * 0.8) - 0.92) * 6 -- kurzes Zucken
	local offsets, groups, hinges, sides, cfs = self.offsets, self.groups, self.hinges, self.sides, self.cfs
	for i, off in ipairs(offsets) do
		local g = groups[i]
		local local_ = off
		if details and g ~= "static" then
			if g == "wing" then
				local_ = around(hinges[i], CFrame.Angles(0, 0, sides[i] * math.sin(p * flapSpeed) * flapAmp), off)
			elseif g == "fin" then
				local_ = around(hinges[i], CFrame.Angles(0, 0, sides[i] * math.sin(p * 6) * 0.25), off)
			elseif g == "tail" then
				local_ = around(hinges[i], CFrame.Angles(0, wag, 0), off)
			elseif g == "ear" then
				local_ = around(hinges[i], CFrame.Angles(0, 0, -sides[i] * twitch * 0.3), off)
			elseif g == "tentacle" then
				local a = self.phases[i]
				local sway = math.sin(p * 2.2 + a * 2) * 0.14
				local axis = Vector3.new(-math.sin(a), 0, math.cos(a))
				local_ = around(hinges[i], CFrame.fromAxisAngle(axis, sway), off)
			end
		end
		cfs[i] = root * local_
	end
	moveAll(self.parts, cfs)

	-- Blinzeln
	if details and #self.eyes > 0 then
		if not self.blinking and t >= self.nextBlink then
			self.blinking = true
			self.blinkUntil = t + 0.13
			for i, mesh in ipairs(self.eyes) do
				local sc = self.eyeScale[i]
				mesh.Scale = Vector3.new(sc.X, sc.Y * 0.12, sc.Z)
			end
			for _, s in ipairs(self.shines) do
				s.Transparency = 1
			end
		elseif self.blinking and t >= self.blinkUntil then
			self:openEyes()
			self.nextBlink = t + 2.2 + self.rng:NextNumber() * 3.5
		end
	elseif self.blinking then
		self:openEyes()
	end
end

function AnimalRig.openEyes(self: Rig)
	self.blinking = false
	for i, mesh in ipairs(self.eyes) do
		mesh.Scale = self.eyeScale[i]
	end
	for i, s in ipairs(self.shines) do
		s.Transparency = self.shineT[i]
	end
end

return AnimalRig
