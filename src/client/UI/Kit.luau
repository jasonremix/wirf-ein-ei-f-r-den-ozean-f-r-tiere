--!strict
-- Baukasten für UI-Elemente: einheitliche Rahmen, Texte, Buttons, Listen, Fortschrittsbalken,
-- Tabs, Schalter, Schieberegler und 3D-Vorschauen (ViewportFrame).

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)
local Sound = require(script.Parent.Parent.Core.Sound)
local Signal = require(script.Parent.Parent.Core.Signal)

local C = Theme.Colors
local Kit = {}

export type Props = { [string]: any }

------------------------------------------------------------------------------------------
-- Grundbausteine
------------------------------------------------------------------------------------------
function Kit.new(className: string, props: Props?, parent: Instance?): any
	local inst = Instance.new(className)
	if props then
		for k, v in pairs(props) do
			(inst :: any)[k] = v
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Kit.corner(parent: Instance, radius: number?): UICorner
	return Kit.new("UICorner", { CornerRadius = UDim.new(0, radius or 12) }, parent)
end

function Kit.round(parent: Instance): UICorner
	return Kit.new("UICorner", { CornerRadius = UDim.new(1, 0) }, parent)
end

function Kit.stroke(parent: Instance, color: Color3?, thickness: number?, transparency: number?): UIStroke
	return Kit.new("UIStroke", {
		Color = color or C.outline,
		Thickness = thickness or 3,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, parent)
end

function Kit.textStroke(parent: Instance, color: Color3?, thickness: number?): UIStroke
	return Kit.new("UIStroke", {
		Color = color or C.outline,
		Thickness = thickness or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, parent)
end

function Kit.padding(parent: Instance, all: number, horizontal: number?): UIPadding
	local h = horizontal or all
	return Kit.new("UIPadding", {
		PaddingTop = UDim.new(0, all),
		PaddingBottom = UDim.new(0, all),
		PaddingLeft = UDim.new(0, h),
		PaddingRight = UDim.new(0, h),
	}, parent)
end

function Kit.gradient(parent: Instance, top: Color3, bottom: Color3, rotation: number?): UIGradient
	return Kit.new("UIGradient", {
		Color = ColorSequence.new(top, bottom),
		Rotation = rotation or 90,
	}, parent)
end

-- 3D-Look für Buttons und Plaketten: oben hell, unten ein dunklerer "Sockel"
Kit.ButtonShade = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(238, 238, 238)),
	ColorSequenceKeypoint.new(0.74, Color3.fromRGB(222, 222, 222)),
	ColorSequenceKeypoint.new(0.76, Color3.fromRGB(172, 172, 172)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 160, 160)),
})

-- Weicher Glanzstreifen im oberen Drittel (liegt über der Fläche, fängt keine Eingaben ab)
function Kit.shine(parent: Instance, inset: number?, height: number?, radius: number?): Frame
	local i = inset or 6
	local f = Kit.new("Frame", {
		Name = "Shine",
		Size = UDim2.new(1, -2 * i, height or 0.34, 0),
		Position = UDim2.fromOffset(i, 3),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = (parent :: any).ZIndex or 1,
	}, parent)
	Kit.new("UICorner", { CornerRadius = UDim.new(0, radius or 8) }, f)
	Kit.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, f)
	return f
end

function Kit.list(
	parent: Instance,
	direction: string?,
	gap: number?,
	hAlign: Enum.HorizontalAlignment?,
	vAlign: Enum.VerticalAlignment?
): UIListLayout
	return Kit.new("UIListLayout", {
		FillDirection = if direction == "x" then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap or 8),
		HorizontalAlignment = hAlign or Enum.HorizontalAlignment.Left,
		VerticalAlignment = vAlign or Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, parent)
end

function Kit.grid(parent: Instance, cell: Vector2, gap: number?): UIGridLayout
	return Kit.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(cell.X, cell.Y),
		CellPadding = UDim2.fromOffset(gap or 10, gap or 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
	}, parent)
end

function Kit.tween(
	inst: Instance,
	time: number,
	goals: Props,
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
): Tween
	local t = TweenService:Create(
		inst,
		TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		goals
	)
	t:Play()
	return t
end

type FrameOpts = {
	name: string?,
	size: UDim2?,
	pos: UDim2?,
	anchor: Vector2?,
	color: Color3?,
	transparency: number?,
	radius: number?,
	stroke: boolean | Color3 | nil,
	strokeThickness: number?,
	z: number?,
	order: number?,
	clip: boolean?,
	auto: Enum.AutomaticSize?,
}

function Kit.frame(parent: Instance?, o: FrameOpts?): Frame
	local opts: FrameOpts = o or {}
	local f = Kit.new("Frame", {
		Name = opts.name or "Frame",
		Size = opts.size or UDim2.fromScale(1, 1),
		Position = opts.pos or UDim2.new(),
		AnchorPoint = opts.anchor or Vector2.zero,
		BackgroundColor3 = opts.color or C.card,
		BackgroundTransparency = opts.transparency or (if opts.color then 0 else 1),
		BorderSizePixel = 0,
		ZIndex = opts.z or 1,
		LayoutOrder = opts.order or 0,
		ClipsDescendants = opts.clip == true,
		AutomaticSize = opts.auto or Enum.AutomaticSize.None,
	}, parent)
	if opts.radius then
		Kit.corner(f, opts.radius)
	end
	if opts.stroke then
		Kit.stroke(
			f,
			if typeof(opts.stroke) == "Color3" then opts.stroke :: Color3 else C.outline,
			opts.strokeThickness or 3
		)
	end
	return f
end

type LabelOpts = {
	name: string?,
	size: UDim2?,
	pos: UDim2?,
	anchor: Vector2?,
	textSize: number?,
	scaled: boolean?,
	color: Color3?,
	font: Enum.Font?,
	align: string?, -- "left" | "center" | "right"
	valign: string?,
	stroke: boolean | Color3 | nil,
	wrap: boolean?,
	rich: boolean?,
	order: number?,
	z: number?,
	auto: Enum.AutomaticSize?,
	bg: Color3?,
}

function Kit.label(parent: Instance?, text: string, o: LabelOpts?): TextLabel
	local opts: LabelOpts = o or {}
	local align = opts.align or "center"
	local l = Kit.new("TextLabel", {
		Name = opts.name or "Label",
		Text = text,
		Size = opts.size or UDim2.new(1, 0, 0, (opts.textSize or 18) + 6),
		Position = opts.pos or UDim2.new(),
		AnchorPoint = opts.anchor or Vector2.zero,
		BackgroundTransparency = if opts.bg then 0 else 1,
		BackgroundColor3 = opts.bg or C.card,
		BorderSizePixel = 0,
		TextColor3 = opts.color or C.ink,
		Font = opts.font or Theme.Font,
		TextSize = opts.textSize or 18,
		TextScaled = opts.scaled == true,
		TextWrapped = opts.wrap ~= false,
		RichText = opts.rich == true,
		TextXAlignment = if align == "left"
			then Enum.TextXAlignment.Left
			elseif align == "right" then Enum.TextXAlignment.Right
			else Enum.TextXAlignment.Center,
		TextYAlignment = if opts.valign == "top"
			then Enum.TextYAlignment.Top
			elseif opts.valign == "bottom" then Enum.TextYAlignment.Bottom
			else Enum.TextYAlignment.Center,
		LayoutOrder = opts.order or 0,
		ZIndex = opts.z or 1,
		AutomaticSize = opts.auto or Enum.AutomaticSize.None,
	}, parent)
	if opts.scaled then
		Kit.new("UITextSizeConstraint", { MaxTextSize = opts.textSize or 40, MinTextSize = 8 }, l)
	end
	if opts.stroke then
		Kit.textStroke(l, if typeof(opts.stroke) == "Color3" then opts.stroke :: Color3 else C.outline, 2)
	end
	return l
end

------------------------------------------------------------------------------------------
-- Buttons
------------------------------------------------------------------------------------------
type ButtonOpts = {
	name: string?,
	size: UDim2?,
	pos: UDim2?,
	anchor: Vector2?,
	color: Color3?,
	textColor: Color3?,
	textSize: number?,
	order: number?,
	z: number?,
	radius: number?,
	onClick: (() -> ())?,
	sound: string?,
	font: Enum.Font?,
	strokeText: boolean?,
}

local buttonColors: { [Instance]: Color3 } = setmetatable({}, { __mode = "k" }) :: any
local disabled: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

function Kit.button(parent: Instance?, text: string, o: ButtonOpts?): TextButton
	local opts: ButtonOpts = o or {}
	local color = opts.color or C.green
	local b = Kit.new("TextButton", {
		Name = opts.name or "Button",
		Text = text,
		Size = opts.size or UDim2.fromOffset(160, 48),
		Position = opts.pos or UDim2.new(),
		AnchorPoint = opts.anchor or Vector2.zero,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		TextColor3 = opts.textColor or C.white,
		Font = opts.font or Theme.Font,
		TextSize = opts.textSize or 20,
		TextWrapped = true,
		RichText = true,
		LayoutOrder = opts.order or 0,
		ZIndex = opts.z or 1,
		Selectable = true,
	}, parent)
	buttonColors[b] = color
	Kit.corner(b, opts.radius or 14)
	Kit.stroke(b, C.outline, 3)
	Kit.new("UIGradient", { Color = Kit.ButtonShade, Rotation = 90 }, b)
	if opts.strokeText ~= false then
		Kit.textStroke(b, C.outline, 2.5)
	end
	local h = (opts.size or UDim2.fromOffset(160, 48)).Y.Offset
	if h == 0 or h >= 30 then
		Kit.shine(b, math.clamp(math.floor(h / 8), 4, 10), 0.32, math.max(4, (opts.radius or 14) - 4))
	end
	local scale = Kit.new("UIScale", { Scale = 1 }, b)
	b.MouseEnter:Connect(function()
		if not disabled[b] then
			Kit.tween(scale, 0.08, { Scale = 1.05 })
		end
	end)
	b.MouseLeave:Connect(function()
		Kit.tween(scale, 0.08, { Scale = 1 })
	end)
	b.MouseButton1Down:Connect(function()
		if not disabled[b] then
			Kit.tween(scale, 0.05, { Scale = 0.93 })
		end
	end)
	b.MouseButton1Up:Connect(function()
		Kit.tween(scale, 0.08, { Scale = 1 })
	end)
	if opts.onClick then
		Kit.onClick(b, opts.onClick, opts.sound)
	end
	return b
end

-- Klick-Handler: läuft in eigenem Thread, Button ist währenddessen gesperrt (kein Doppelklick)
function Kit.onClick(b: GuiButton, fn: () -> (), soundName: string?)
	local busy = false
	b.Activated:Connect(function()
		if busy or disabled[b] then
			if disabled[b] then
				Sound.play("error")
			end
			return
		end
		busy = true
		Sound.play(soundName or "click")
		task.spawn(function()
			local ok, err = xpcall(fn, function(e)
				return tostring(e) .. "\n" .. debug.traceback()
			end)
			busy = false
			if not ok then
				Signal.reportError("[UI] " .. tostring(err))
			end
		end)
	end)
end

function Kit.setEnabled(b: GuiButton, enabled: boolean)
	disabled[b] = not enabled
	local base = buttonColors[b] or C.green
	b.BackgroundColor3 = if enabled then base else C.gray
end

function Kit.setColor(b: GuiButton, color: Color3)
	buttonColors[b] = color
	if not disabled[b] then
		b.BackgroundColor3 = color
	end
end

function Kit.isEnabled(b: GuiButton): boolean
	return not disabled[b]
end

-- Quadratischer Menü-Button mit Emoji und Beschriftung
function Kit.iconButton(
	parent: Instance,
	icon: string,
	caption: string,
	color: Color3,
	size: number,
	onClick: () -> ()
): TextButton
	local b = Kit.button(
		parent,
		"",
		{ size = UDim2.fromOffset(size, size), color = color, onClick = onClick, radius = math.floor(size * 0.24) }
	)
	b.Name = "Menu_" .. caption
	Kit.label(b, icon, {
		name = "Icon",
		size = UDim2.new(1, 0, 0.6, 0),
		pos = UDim2.fromScale(0, 0.03),
		textSize = math.floor(size * 0.5),
		font = Theme.Font,
		color = C.white,
		z = 2, -- über dem Glanzstreifen
	})
	Kit.label(b, caption, {
		name = "Caption",
		size = UDim2.new(1, -6, 0.27, 0),
		pos = UDim2.new(0, 3, 0.66, 0),
		textSize = math.max(12, math.floor(size * 0.2)),
		scaled = true,
		color = C.white,
		stroke = true,
		z = 2,
	})
	return b
end

-- Eingabefeld (z. B. für Codes). Text wird nicht an andere Spieler gezeigt.
function Kit.textBox(parent: Instance?, o: { [string]: any }?): TextBox
	local opts = o or {}
	local box = Kit.new("TextBox", {
		Name = opts.name or "Input",
		Text = "",
		PlaceholderText = opts.placeholder or "",
		PlaceholderColor3 = C.inkSoft,
		ClearTextOnFocus = false,
		Size = opts.size or UDim2.fromOffset(300, 54),
		Position = opts.pos or UDim2.new(),
		AnchorPoint = opts.anchor or Vector2.zero,
		BackgroundColor3 = C.card,
		BorderSizePixel = 0,
		TextColor3 = C.ink,
		Font = Theme.Font,
		TextSize = opts.textSize or 24,
		TextWrapped = false,
		ClipsDescendants = true,
		LayoutOrder = opts.order or 0,
	}, parent)
	Kit.corner(box, 12)
	Kit.stroke(box, C.outline, 3)
	return box
end

-- Kleiner roter Hinweis-Punkt (z. B. "Belohnung verfügbar")
function Kit.badge(parent: Instance, text: string?): Frame
	local f = Kit.frame(parent, {
		name = "Badge",
		size = UDim2.fromOffset(24, 24),
		pos = UDim2.new(1, -8, 0, -8),
		anchor = Vector2.new(0.5, 0.5),
		color = C.red,
		z = 5,
	})
	Kit.round(f)
	Kit.stroke(f, C.white, 2)
	Kit.label(f, text or "!", { size = UDim2.fromScale(1, 1), textSize = 14, color = C.white, z = 6 })
	f.Visible = false
	return f
end

------------------------------------------------------------------------------------------
-- Container
------------------------------------------------------------------------------------------
function Kit.scroll(parent: Instance, o: FrameOpts?): ScrollingFrame
	local opts: FrameOpts = o or {}
	local s = Kit.new("ScrollingFrame", {
		Name = opts.name or "Scroll",
		Size = opts.size or UDim2.fromScale(1, 1),
		Position = opts.pos or UDim2.new(),
		AnchorPoint = opts.anchor or Vector2.zero,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = C.inkSoft,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		LayoutOrder = opts.order or 0,
		ZIndex = opts.z or 1,
		Selectable = false,
	}, parent)
	return s
end

-- Karte (weißer Kasten mit Rahmen)
function Kit.card(parent: Instance, o: FrameOpts?): Frame
	local opts: FrameOpts = o or {}
	opts.color = opts.color or C.card
	opts.radius = opts.radius or 14
	if opts.stroke == nil then
		opts.stroke = C.panelDark
	end
	opts.strokeThickness = opts.strokeThickness or 3
	return Kit.frame(parent, opts)
end

-- Leert einen Container (Layouts/Padding bleiben erhalten)
function Kit.clear(container: Instance)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

------------------------------------------------------------------------------------------
-- Fortschritt, Tabs, Schalter, Regler
------------------------------------------------------------------------------------------
function Kit.progress(parent: Instance, o: FrameOpts?, fillColor: Color3?): Frame
	local opts: FrameOpts = o or {}
	opts.color = opts.color or C.panelDark
	opts.radius = opts.radius or 10
	opts.stroke = if opts.stroke == nil then true else opts.stroke
	opts.strokeThickness = opts.strokeThickness or 2
	local bar = Kit.frame(parent, opts)
	bar.Name = opts.name or "Progress"
	local fill = Kit.frame(bar, { name = "Fill", size = UDim2.fromScale(0, 1), color = fillColor or C.green })
	Kit.corner(fill, opts.radius)
	Kit.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(240, 240, 240)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(205, 205, 205)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 190, 190)),
		}),
	}, fill)
	Kit.shine(fill, 4, 0.3, 4)
	Kit.label(bar, "", {
		name = "Text",
		size = UDim2.fromScale(1, 1),
		textSize = 14,
		color = C.white,
		stroke = true,
		z = 2,
	})
	return bar
end

local shown: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any

function Kit.setProgress(bar: Frame, fraction: number, text: string?)
	local fill = bar:FindFirstChild("Fill") :: Frame
	local f = math.clamp(if fraction == fraction then fraction else 0, 0, 1)
	local before = shown[fill]
	shown[fill] = f
	if before == nil or f < before or math.abs(f - before) < 0.002 then
		-- erster Wert, Zurücksetzen (z. B. Level-Aufstieg) oder winzige Änderung: sofort
		fill.Size = UDim2.fromScale(f, 1)
	else
		-- Zuwachs gleitet sichtbar nach
		Kit.tween(fill, 0.35, { Size = UDim2.fromScale(f, 1) })
	end
	fill.Visible = f > 0.001
	local label = bar:FindFirstChild("Text") :: TextLabel
	if text then
		label.Text = text
	end
end

Kit.TabIdle = Theme.hex("#C4A97E")

export type Tabs = { frame: Frame, select: (string) -> (), current: () -> string, buttons: { [string]: TextButton } }

function Kit.tabs(
	parent: Instance,
	items: { { id: string, label: string } },
	onSelect: (string) -> (),
	o: FrameOpts?
): Tabs
	local opts: FrameOpts = o or {}
	local bar = Kit.frame(parent, {
		name = "Tabs",
		size = opts.size or UDim2.new(1, 0, 0, 40),
		pos = opts.pos,
		order = opts.order,
	})
	Kit.list(bar, "x", 6)
	local buttons: { [string]: TextButton } = {}
	local current = items[1] and items[1].id or ""
	local function paint()
		for id, b in pairs(buttons) do
			Kit.setColor(b, if id == current then C.blue else Kit.TabIdle)
		end
	end
	local api: Tabs
	local function selectTab(id: string)
		current = id
		paint()
		onSelect(id)
	end
	local width = math.floor(math.min(150, (opts.size and opts.size.X.Offset or 700) / math.max(1, #items) - 6))
	for i, item in ipairs(items) do
		local b = Kit.button(bar, item.label, {
			size = UDim2.new(0, math.max(70, width), 1, 0),
			color = Kit.TabIdle,
			textSize = 16,
			order = i,
			onClick = function()
				selectTab(item.id)
			end,
		})
		b.Name = "Tab_" .. item.id
		buttons[item.id] = b
	end
	paint()
	api = {
		frame = bar,
		select = selectTab,
		current = function()
			return current
		end,
		buttons = buttons,
	}
	return api
end

function Kit.toggle(parent: Instance, text: string, value: boolean, onChange: (boolean) -> (), order: number?): Frame
	local row = Kit.frame(parent, { name = "Toggle", size = UDim2.new(1, 0, 0, 44), order = order })
	Kit.label(row, text, { size = UDim2.new(1, -110, 1, 0), align = "left", textSize = 18, font = Theme.Font })
	local state = value
	local b: TextButton
	b = Kit.button(row, "", {
		size = UDim2.fromOffset(96, 38),
		pos = UDim2.new(1, 0, 0.5, 0),
		anchor = Vector2.new(1, 0.5),
		textSize = 16,
		onClick = function()
			state = not state
			Kit.setColor(b, if state then C.green else C.red)
			b.Text = if state then "AN" else "AUS"
			onChange(state)
		end,
	})
	b.Name = "Switch"
	Kit.setColor(b, if state then C.green else C.red)
	b.Text = if state then "AN" else "AUS"
	return row
end

function Kit.stepper(
	parent: Instance,
	text: string,
	value: number,
	step: number,
	onChange: (number) -> (),
	order: number?
): Frame
	local row = Kit.frame(parent, { name = "Stepper", size = UDim2.new(1, 0, 0, 44), order = order })
	Kit.label(row, text, { size = UDim2.new(1, -200, 1, 0), align = "left", textSize = 18 })
	local current = value
	local valueLabel = Kit.label(row, "", {
		name = "Value",
		size = UDim2.fromOffset(70, 38),
		pos = UDim2.new(1, -54, 0.5, 0),
		anchor = Vector2.new(1, 0.5),
		textSize = 18,
	})
	local function show()
		valueLabel.Text = string.format("%d %%", math.floor(current * 100 + 0.5))
	end
	show()
	local function change(delta: number)
		current = math.clamp(math.floor((current + delta) * 100 + 0.5) / 100, 0, 1)
		show()
		onChange(current)
	end
	Kit.button(row, "−", {
		size = UDim2.fromOffset(44, 38),
		pos = UDim2.new(1, -130, 0.5, 0),
		anchor = Vector2.new(1, 0.5),
		color = C.orange,
		onClick = function()
			change(-step)
		end,
	}).Name =
		"Minus"
	Kit.button(row, "+", {
		size = UDim2.fromOffset(44, 38),
		pos = UDim2.new(1, 0, 0.5, 0),
		anchor = Vector2.new(1, 0.5),
		color = C.green,
		onClick = function()
			change(step)
		end,
	}).Name =
		"Plus"
	return row
end

------------------------------------------------------------------------------------------
-- 3D-Vorschau
------------------------------------------------------------------------------------------
local function bounds(model: Instance): (Vector3, Vector3)
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = Vector3.new(-math.huge, -math.huge, -math.huge)
	local any = false
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then
			any = true
			local p = d.CFrame.Position
			local h = d.Size / 2
			local r = math.max(h.X, h.Y, h.Z)
			minV = minV:Min(p - Vector3.new(r, r, r))
			maxV = maxV:Max(p + Vector3.new(r, r, r))
		end
	end
	if not any then
		return Vector3.zero, Vector3.one
	end
	return minV, maxV
end
Kit.bounds = bounds

-- Erstellt eine Vorschau. Das Modell wird nicht geklont, sondern in den ViewportFrame verschoben.
function Kit.viewport(parent: Instance, model: Model?, o: FrameOpts?, yaw: number?): ViewportFrame
	local opts: FrameOpts = o or {}
	local vf = Kit.new("ViewportFrame", {
		Name = opts.name or "Preview",
		Size = opts.size or UDim2.fromScale(1, 1),
		Position = opts.pos or UDim2.new(),
		AnchorPoint = opts.anchor or Vector2.zero,
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 170, 180),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(-0.4, -1, -0.6),
		LayoutOrder = opts.order or 0,
		ZIndex = opts.z or 1,
	}, parent)
	local cam = Kit.new("Camera", { FieldOfView = 40 }, vf)
	vf.CurrentCamera = cam
	if model then
		Kit.setViewportModel(vf, model, yaw)
	end
	return vf
end

function Kit.setViewportModel(vf: ViewportFrame, model: Model, yaw: number?)
	for _, child in ipairs(vf:GetChildren()) do
		if child:IsA("Model") or child:IsA("WorldModel") then
			child:Destroy()
		end
	end
	model:PivotTo(CFrame.new())
	model.Parent = vf
	local minV, maxV = bounds(model)
	local center = (minV + maxV) / 2
	local size = (maxV - minV).Magnitude
	local cam = vf:FindFirstChildOfClass("Camera") :: Camera
	local angle = math.rad(yaw or 200)
	local dist = size * 1.25 + 1
	local eye = center + Vector3.new(math.sin(angle) * dist, size * 0.35, math.cos(angle) * dist)
	cam.CFrame = CFrame.lookAt(eye, center)
	cam.Focus = CFrame.new(center)
end

-- Laufzeit-Eigenschaft sicher lesen (AbsoluteSize o. Ä. – in Tests nicht verfügbar)
function Kit.read(inst: Instance, prop: string, default: any): any
	local ok, v = pcall(function()
		return (inst :: any)[prop]
	end)
	return if ok and v ~= nil then v else default
end

-- Eingabegerät für Layoutentscheidungen
function Kit.isTouch(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

function Kit.isGamepad(): boolean
	local t = UserInputService:GetLastInputType()
	return t == Enum.UserInputType.Gamepad1
		or t == Enum.UserInputType.Gamepad2
		or t == Enum.UserInputType.Gamepad3
		or t == Enum.UserInputType.Gamepad4
end

return Kit
