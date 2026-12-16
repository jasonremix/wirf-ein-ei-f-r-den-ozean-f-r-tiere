--!strict
-- Verwaltung der Menüfenster: Registrierung, Öffnen/Schließen (immer nur eines gleichzeitig),
-- Aktualisierung bei Datenänderungen und Gamepad-Auswahl.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Root = require(script.Parent.Root)
local State = require(script.Parent.Parent.Core.State)
local Sound = require(script.Parent.Parent.Core.Sound)
local Signal = require(script.Parent.Parent.Core.Signal)

local C = Theme.Colors
local Panels = {}

export type PanelApi = {
	refresh: ((args: any?) -> ())?,
	onOpen: ((args: any?) -> ())?,
	onClose: (() -> ())?,
	watch: { string }?, -- Datenschlüssel, bei deren Änderung refresh() läuft
}

export type PanelDef = {
	id: string,
	title: string,
	icon: string,
	color: Color3,
	size: Vector2?,
	build: (body: Frame, window: Frame) -> PanelApi,
}

type Entry = { def: PanelDef, window: Frame?, api: PanelApi? }

local registry: { [string]: Entry } = {}
local current: string? = nil
local watchConn: any = nil
local dirtyAt: number? = nil

-- Werte, die sich sehr oft ändern: Menüs werden dafür höchstens etwa einmal pro Sekunde neu gezeichnet
local LIGHT_KEYS = { coins = true, gems = true, ["island.pending"] = true, stats = true, xp = true, totalCoins = true }

Panels.opened = Signal.new()
Panels.closed = Signal.new()

function Panels.register(def: PanelDef)
	registry[def.id] = { def = def }
end

function Panels.current(): string?
	return current
end

function Panels.isOpen(id: string): boolean
	return current == id
end

local function firstButton(root: Instance): GuiObject?
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiButton") and d.Visible and d.Name ~= "Close" then
			return d
		end
	end
	return nil
end

local function build(entry: Entry): Frame
	local def = entry.def
	local size = def.size or Vector2.new(860, 540)
	local window = Kit.frame(Root.layer("Panels"), {
		name = "Panel_" .. def.id,
		size = UDim2.fromOffset(size.X, size.Y),
		pos = UDim2.new(0.5, 0, 0.5, 16),
		anchor = Vector2.new(0.5, 0.5),
		color = C.panel,
		radius = 22,
		stroke = true,
		strokeThickness = 4,
	})
	window.Visible = false
	-- Passt die Größe an, falls der Bildschirm in Design-Pixeln kleiner ist
	Kit.new("UISizeConstraint", { MaxSize = Vector2.new(size.X, size.Y) }, window)
	local header = Kit.frame(window, { name = "Header", size = UDim2.new(1, 0, 0, 64), color = def.color })
	Kit.corner(header, 20)
	Kit.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(232, 232, 232)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(196, 196, 196)),
		}),
	}, header)
	-- untere Ecken des Kopfes eckig halten
	local foot = Kit.frame(
		header,
		{ name = "Foot", size = UDim2.new(1, 0, 0, 20), pos = UDim2.new(0, 0, 1, -20), color = def.color }
	)
	Kit.gradient(foot, Color3.fromRGB(214, 214, 214), Color3.fromRGB(196, 196, 196))
	Kit.shine(header, 14, 0.3, 12)
	-- dunkle Trennlinie zwischen Kopf und Inhalt
	Kit.frame(header, {
		name = "Edge",
		size = UDim2.new(1, 0, 0, 4),
		pos = UDim2.new(0, 0, 1, 0),
		color = C.outline,
		z = 2,
	})
	local title = Kit.label(header, def.icon .. "  " .. def.title, {
		name = "Title",
		size = UDim2.new(1, -140, 1, -6),
		pos = UDim2.fromOffset(22, 3),
		align = "left",
		textSize = 34,
		color = C.white,
		stroke = true,
		z = 2,
	})
	local ts = title:FindFirstChildOfClass("UIStroke")
	if ts then
		ts.Thickness = 3
	end
	-- runder Schließen-Knopf, der über die Ecke ragt
	Kit.button(window, "✕", {
		size = UDim2.fromOffset(54, 54),
		pos = UDim2.new(1, 14, 0, -14),
		anchor = Vector2.new(1, 0),
		color = C.red,
		textSize = 28,
		radius = 27,
		z = 6,
		onClick = function()
			Panels.close()
		end,
	}).Name =
		"Close"
	local body = Kit.frame(window, {
		name = "Body",
		size = UDim2.new(1, -28, 1, -88),
		pos = UDim2.fromOffset(14, 78),
	})
	entry.window = window
	entry.api = def.build(body, window)
	return window
end

function Panels.open(id: string, args: any?)
	local entry = registry[id]
	if not entry then
		warn("[Panels] Unbekanntes Menü: " .. id)
		return
	end
	if current == id then
		if entry.api and entry.api.onOpen then
			entry.api.onOpen(args)
		end
		return
	end
	Panels.close()
	local window = entry.window or build(entry)
	current = id
	window.Visible = true
	local scale = window:FindFirstChildOfClass("UIScale") or Kit.new("UIScale", {}, window)
	scale.Scale = 0.88
	Kit.tween(scale, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
	Sound.play("open")
	local api = entry.api
	if api then
		if api.onOpen then
			api.onOpen(args)
		end
		if api.refresh then
			api.refresh(args)
		end
		if api.watch and api.refresh then
			local keys = {}
			for _, k in ipairs(api.watch) do
				keys[k] = true
			end
			watchConn = State.changed:Connect(function(key)
				if key == "*" or keys[key] then
					-- gebündelt neu zeichnen; häufige Werte (Münzen, Einkommen) seltener
					local due = os.clock() + (if LIGHT_KEYS[key] then 1.2 else 0.15)
					if not dirtyAt or due < dirtyAt then
						dirtyAt = due
					end
				end
			end)
		end
	end
	if UserInputService.GamepadEnabled then
		GuiService.SelectedObject = firstButton(window)
	end
	Panels.opened:Fire(id)
end

function Panels.close()
	if not current then
		return
	end
	local entry = registry[current]
	local id = current
	current = nil
	if watchConn then
		watchConn:Disconnect()
		watchConn = nil
	end
	dirtyAt = nil
	if entry and entry.window then
		entry.window.Visible = false
	end
	if entry and entry.api and entry.api.onClose then
		entry.api.onClose()
	end
	if GuiService.SelectedObject then
		GuiService.SelectedObject = nil
	end
	Panels.closed:Fire(id)
end

function Panels.toggle(id: string, args: any?)
	if current == id then
		Panels.close()
	else
		Panels.open(id, args)
	end
end

function Panels.ids(): { string }
	local list = {}
	for id in pairs(registry) do
		table.insert(list, id)
	end
	table.sort(list)
	return list
end

function Panels.window(id: string): Frame?
	local e = registry[id]
	return e and e.window
end

-- Gebündelte Aktualisierung (siehe watch)
function Panels.flush()
	if dirtyAt and os.clock() >= dirtyAt then
		dirtyAt = nil
		Panels.refresh()
	end
end

local initialized = false

function Panels.init()
	if initialized then
		return
	end
	initialized = true
	RunService.Heartbeat:Connect(Panels.flush)
end

-- Für Tests: ausstehende Aktualisierung sofort ausführen
function Panels.flushNow()
	if dirtyAt then
		dirtyAt = nil
		Panels.refresh()
	end
end

-- Aktuelles Menü neu zeichnen (z. B. nach Server-Antworten ohne Datenänderung)
function Panels.refresh()
	if current then
		local e = registry[current]
		if e and e.api and e.api.refresh then
			e.api.refresh(nil)
		end
	end
end

return Panels
