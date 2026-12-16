--!strict
-- Wurzel der Benutzeroberfläche: getrennte ScreenGuis pro Ebene (HUD, Menüs, Popups, Meldungen)
-- mit gemeinsamer Skalierung. Alle Elemente werden in einer Designauflösung von 1280×720
-- gebaut und per UIScale auf jede Bildschirmgröße (PC, Tablet, Handy, Konsole) angepasst.

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent.Theme)
local Signal = require(script.Parent.Parent.Core.Signal)

local Root = {}

Root.scale = 1
Root.size = Theme.DesignSize -- Größe des Containers in Design-Pixeln
Root.topInset = 58
Root.changed = Signal.new()

local LAYERS = {
	{ name = "World", order = 0 },
	{ name = "HUD", order = 2 },
	{ name = "Panels", order = 5 },
	{ name = "Popups", order = 8 },
	{ name = "Toasts", order = 10 },
}

local containers: { [string]: Frame } = {}
local scales: { UIScale } = {}

function Root.layer(name: string): Frame
	return containers[name]
end

local function computeScale(viewport: Vector2): number
	local s = math.min(viewport.X / Theme.DesignSize.X, viewport.Y / Theme.DesignSize.Y)
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		-- Touch-Geräte: etwas größer für gut treffbare Buttons
		s *= 1.12
	end
	if GuiService:IsTenFootInterface() then
		s *= 1.05
	end
	return math.clamp(s, 0.45, 1.6)
end

local function update()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	-- (pcall: headless-Testumgebung kennt keine Bildschirmgröße)
	local ok, size = pcall(function()
		return camera.ViewportSize
	end)
	local vp = if ok and size then size else Theme.DesignSize
	if vp.X < 10 or vp.Y < 10 then
		return
	end
	local s = computeScale(vp)
	Root.scale = s
	Root.size = Vector2.new(vp.X / s, vp.Y / s)
	local inset = GuiService:GetGuiInset()
	Root.topInset = math.max(44, inset.Y / s + 6)
	for _, us in ipairs(scales) do
		us.Scale = s
	end
	for _, c in pairs(containers) do
		c.Size = UDim2.fromOffset(Root.size.X, Root.size.Y)
	end
	Root.changed:Fire()
end

local initialized = false

function Root.init()
	if initialized then
		return
	end
	initialized = true
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
	for _, l in ipairs(LAYERS) do
		local gui = Instance.new("ScreenGui")
		gui.Name = "WirfEinEi_" .. l.name
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.DisplayOrder = l.order
		gui.Parent = playerGui
		local c = Instance.new("Frame")
		c.Name = "Container"
		c.BackgroundTransparency = 1
		c.Size = UDim2.fromOffset(Theme.DesignSize.X, Theme.DesignSize.Y)
		c.Parent = gui
		local us = Instance.new("UIScale")
		us.Parent = c
		table.insert(scales, us)
		containers[l.name] = c
	end
	update()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		local cam = Workspace.CurrentCamera
		if cam then
			cam:GetPropertyChangedSignal("ViewportSize"):Connect(update)
			update()
		end
	end)
end

Root.update = update

return Root
