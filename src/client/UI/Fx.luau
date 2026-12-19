--!strict
-- Oberflächen-Effekte für Belohnungen: Konfetti, Funkenkranz, Hüpfer, zum Zähler fliegende
-- Symbole und ein pulsierender Knopf. Jeder Effekt ist kurz, räumt sich selbst auf und wird im
-- Grafik-Sparmodus stark reduziert. Ohne Bildschirmlayout (Tests) passiert einfach nichts Sichtbares.

local Kit = require(script.Parent.Kit)
local Root = require(script.Parent.Root)
local State = require(script.Parent.Parent.Core.State)
local Signal = require(script.Parent.Parent.Core.Signal)

local Fx = {}

Fx.Confetti = {
	Color3.fromRGB(255, 90, 90),
	Color3.fromRGB(255, 210, 60),
	Color3.fromRGB(90, 230, 110),
	Color3.fromRGB(80, 180, 255),
	Color3.fromRGB(200, 110, 255),
	Color3.fromRGB(255, 140, 210),
}

-- (upgradeId, neue Stufe, neue Ausbaustufe oder nil): der Katapult-Controller zeigt den Effekt in der Welt
Fx.upgraded = Signal.new()

-- Ziele für fliegende Belohnungen (die HUD trägt ihre Währungsanzeigen ein)
Fx.targets = {} :: { [string]: GuiObject }

local seq = 0

function Fx.low(): boolean
	local d = State.data
	return d ~= nil and d.settings ~= nil and d.settings.lowGraphics == true
end

local function later(seconds: number, inst: Instance)
	task.delay(seconds, function()
		if inst.Parent then
			inst:Destroy()
		end
	end)
end

-- Mittelpunkt eines Elements in Design-Pixeln der Ebenen (nil, solange kein Layout existiert)
function Fx.center(g: GuiObject): Vector2?
	local pos = Kit.read(g, "AbsolutePosition", nil)
	local size = Kit.read(g, "AbsoluteSize", nil)
	if typeof(pos) ~= "Vector2" or typeof(size) ~= "Vector2" or size.X <= 0 or size.Y <= 0 then
		return nil
	end
	return (pos + size / 2) / math.max(Root.scale, 0.01)
end

-- Fallendes Konfetti über die ganze Breite von `parent`
function Fx.confetti(parent: Instance, count: number, z: number?, seed: number?)
	seq += 1
	local n = if Fx.low() then math.ceil(count / 3) else count
	local rng = Random.new(seed or seq * 7919)
	for i = 1, n do
		local x = rng:NextNumber(0.02, 0.98)
		local c = Kit.frame(parent, {
			name = "Confetti",
			size = UDim2.fromOffset(rng:NextInteger(8, 14), rng:NextInteger(14, 22)),
			pos = UDim2.new(x, 0, 0, -30 - rng:NextInteger(0, 160)),
			color = Fx.Confetti[(i % #Fx.Confetti) + 1],
			z = z or 62,
		})
		c.Rotation = rng:NextInteger(0, 180)
		local life = rng:NextNumber(2.2, 3.6)
		Kit.tween(c, life, {
			Position = UDim2.new(x + rng:NextNumber(-0.08, 0.08), 0, 1, 40),
			Rotation = c.Rotation + rng:NextInteger(180, 720),
		}, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		later(life + 0.1, c)
	end
end

-- Kurzer Hüpfer (vergrößern und federnd zurück)
function Fx.pop(g: GuiObject, amount: number?)
	local us = g:FindFirstChild("FxScale") :: UIScale?
	if not us then
		if g:FindFirstChildOfClass("UIScale") then
			return -- eigene Skalierung (z. B. Fenster) nicht stören
		end
		us = Kit.new("UIScale", { Name = "FxScale" }, g)
	end
	local s = us :: UIScale
	s.Scale = 1 + (amount or 0.14)
	Kit.tween(s, 0.35, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- Funkenkranz um ein Element (in der Meldungsebene, damit nichts abgeschnitten wird)
function Fx.burst(g: GuiObject, color: Color3?, count: number?)
	local center = Fx.center(g)
	if not center then
		return
	end
	local layer = Root.layer("Toasts")
	local n = if Fx.low() then 4 else (count or 10)
	seq += 1
	local rng = Random.new(seq * 104729)
	for i = 1, n do
		local angle = (i / n) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local dist = rng:NextNumber(60, 110)
		local star = Kit.label(layer, if i % 3 == 0 then "✨" else "✦", {
			name = "Spark",
			size = UDim2.fromOffset(28, 28),
			pos = UDim2.fromOffset(center.X, center.Y),
			anchor = Vector2.new(0.5, 0.5),
			textSize = rng:NextInteger(18, 30),
			color = color or Color3.fromRGB(255, 225, 90),
			stroke = true,
			z = 30,
		})
		Kit.tween(star, 0.6, {
			Position = UDim2.fromOffset(center.X + math.cos(angle) * dist, center.Y + math.sin(angle) * dist),
			TextTransparency = 1,
			Rotation = rng:NextInteger(-90, 90),
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local stroke = star:FindFirstChildOfClass("UIStroke")
		if stroke then
			Kit.tween(stroke, 0.6, { Transparency = 1 })
		end
		later(0.65, star)
	end
end

-- Aufsteigender Text über einem Element (z. B. "Stufe 5!")
function Fx.floatAt(g: GuiObject, text: string, color: Color3?)
	local center = Fx.center(g)
	if not center then
		return
	end
	local c = center :: Vector2
	local l = Kit.label(Root.layer("Toasts"), text, {
		name = "FloatAt",
		size = UDim2.fromOffset(320, 40),
		pos = UDim2.fromOffset(c.X, c.Y),
		anchor = Vector2.new(0.5, 0.5),
		textSize = 28,
		color = color or Color3.fromRGB(255, 225, 90),
		stroke = true,
		z = 32,
	})
	Kit.tween(l, 0.9, { Position = UDim2.fromOffset(c.X, c.Y - 60) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	task.delay(0.5, function()
		if l.Parent then
			Kit.tween(l, 0.4, { TextTransparency = 1 })
			local stroke = l:FindFirstChildOfClass("UIStroke")
			if stroke then
				Kit.tween(stroke, 0.4, { Transparency = 1 })
			end
		end
	end)
	later(0.95, l)
end

-- Symbole fliegen von einem Element zu einem Zähler (z. B. Gems zur Gem-Anzeige)
function Fx.fly(icon: string, from: GuiObject, target: GuiObject, count: number?)
	local a, b = Fx.center(from), Fx.center(target)
	if not a or not b then
		return
	end
	local start = a :: Vector2
	local goal = b :: Vector2
	local layer = Root.layer("Toasts")
	local n = if Fx.low() then 2 else math.clamp(count or 6, 1, 10)
	seq += 1
	local rng = Random.new(seq * 15485863)
	for i = 1, n do
		local delay = (i - 1) * 0.06
		local spread = Vector2.new(rng:NextNumber(-40, 40), rng:NextNumber(-40, 40))
		local l = Kit.label(layer, icon, {
			name = "Fly",
			size = UDim2.fromOffset(34, 34),
			pos = UDim2.fromOffset(start.X, start.Y),
			anchor = Vector2.new(0.5, 0.5),
			textSize = 28,
			z = 31,
		})
		task.delay(delay, function()
			if not l.Parent then
				return
			end
			local mid = start + spread
			Kit.tween(l, 0.18, { Position = UDim2.fromOffset(mid.X, mid.Y) })
			task.delay(0.18, function()
				if not l.Parent then
					return
				end
				Kit.tween(
					l,
					0.42,
					{ Position = UDim2.fromOffset(goal.X, goal.Y), TextSize = 18 },
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In
				)
				task.delay(0.42, function()
					if l.Parent then
						l:Destroy()
					end
					if i == n then
						Fx.pop(target, 0.18)
					end
				end)
			end)
		end)
	end
end

-- Sanftes Pulsieren (z. B. "Abholen"-Knopf). Gibt eine Stopp-Funktion zurück.
function Fx.pulse(g: GuiObject, amount: number?): () -> ()
	local us = g:FindFirstChild("FxScale") :: UIScale?
	if not us then
		us = Kit.new("UIScale", { Name = "FxScale" }, g)
	end
	local s = us :: UIScale
	local tween = game:GetService("TweenService"):Create(
		s,
		TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1 + (amount or 0.06) }
	)
	if not Fx.low() then
		tween:Play()
	end
	return function()
		tween:Cancel()
		s.Scale = 1
	end
end

return Fx
