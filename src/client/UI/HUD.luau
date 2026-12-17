--!strict
-- Hauptanzeige: Level & XP, Währungen, Einkommen, Menüleiste, Ziel-Tracker, aktive Tränke,
-- Event-Anzeige, Schnellreise und das Wurf-Panel (Winkel, Kraftmesser, Wind, Ei-Auswahl).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared.Config.Worlds)
local Eggs = require(Shared.Config.Eggs)
local Progression = require(Shared.Config.Progression)
local GameConfig = require(Shared.Config.GameConfig)
local Format = require(Shared.Logic.Format)
local Formulas = require(Shared.Logic.Formulas)
local Stats = require(Shared.Logic.Stats)
local Collection = require(Shared.Logic.Collection)

local Theme = require(script.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Root = require(script.Parent.Root)
local Fx = require(script.Parent.Fx)
local Panels = require(script.Parent.Panels)
local Goals = require(script.Parent.Goals)
local Notify = require(script.Parent.Notify)
local Core = script.Parent.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)
local Signal = require(Core.Signal)
local Sound = require(Core.Sound)

local C = Theme.Colors
local HUD = {}

HUD.onThrowPressed = Signal.new()
HUD.onAngle = Signal.new() -- (delta)
HUD.onAutoAim = Signal.new()
HUD.onBuildPressed = Signal.new()

-- primary: große Knöpfe links (Handy: gut treffbar); der Rest liegt hinter "Mehr"
HUD.MENU = {
	{ id = "eggs", icon = "🥚", caption = "Eier", color = C.orange, primary = true },
	{ id = "pets", icon = "🐾", caption = "Tiere", color = C.green, primary = true },
	{ id = "upgrades", icon = "🏹", caption = "Werkstatt", color = C.blue, primary = true },
	{ id = "island", icon = "🏝️", caption = "Insel", color = C.teal, primary = true },
	{ id = "worlds", icon = "🗺️", caption = "Welten", color = C.purple, primary = true },
	{ id = "shop", icon = "🛒", caption = "Shop", color = C.pink, primary = true },
	{ id = "daily", icon = "🎁", caption = "Täglich", color = C.red, primary = true },
	{ id = "index", icon = "📖", caption = "Lexikon", color = Theme.hex("#8B5CF6") },
	{ id = "badges", icon = "🏅", caption = "Abzeichen", color = Theme.hex("#E8A317") },
	{ id = "rebirth", icon = "🔄", caption = "Rebirth", color = C.yellow },
	{ id = "events", icon = "🎉", caption = "Event", color = C.teal },
	{ id = "cosmetics", icon = "🎨", caption = "Stil", color = Theme.hex("#FF8AD8") },
	{ id = "trade", icon = "🤝", caption = "Handel", color = C.orange },
	{ id = "leaderboards", icon = "🏆", caption = "Ränge", color = Theme.hex("#E8B400") },
	{ id = "settings", icon = "⚙️", caption = "Optionen", color = C.gray },
	{ id = "codes", icon = "🎟️", caption = "Codes", color = C.pink },
	{ id = "admin", icon = "🛠️", caption = "Admin", color = C.dark, adminOnly = true },
}

local refs: { [string]: any } = {}
HUD.refs = refs

------------------------------------------------------------------------------------------
-- Bausteine
------------------------------------------------------------------------------------------
local function pill(
	parent: Instance,
	name: string,
	icon: string,
	color: Color3,
	width: number,
	order: number
): TextLabel
	local f = Kit.frame(parent, {
		name = name,
		size = UDim2.fromOffset(width, 44),
		color = C.panel,
		radius = 22,
		stroke = true,
		order = order,
	})
	Kit.gradient(f, Color3.new(1, 1, 1), Color3.fromRGB(236, 226, 206))
	local circle = Kit.frame(f, {
		name = "Icon",
		size = UDim2.fromOffset(54, 54),
		pos = UDim2.new(0, -10, 0.5, 0),
		anchor = Vector2.new(0, 0.5),
		color = color,
		stroke = true,
		z = 2,
	})
	Kit.round(circle)
	Kit.new("UIGradient", { Color = Kit.ButtonShade, Rotation = 90 }, circle)
	Kit.shine(circle, 10, 0.3, 12)
	Kit.label(circle, icon, { size = UDim2.fromScale(1, 1), textSize = 28, z = 3 })
	return Kit.label(f, "0", {
		name = "Value",
		size = UDim2.new(1, -58, 1, -6),
		pos = UDim2.fromOffset(48, 3),
		textSize = 26,
		scaled = true,
		color = C.ink,
	})
end

-- Kleiner "+"-Knopf an einer Währung (führt in den Shop)
local function plusButton(pillValue: TextLabel, tab: string)
	local f = pillValue.Parent :: Frame
	local b = Kit.button(f, "+", {
		name = "Plus",
		size = UDim2.fromOffset(30, 30),
		pos = UDim2.new(1, 6, 0.5, 0),
		anchor = Vector2.new(1, 0.5),
		color = C.green,
		textSize = 22,
		radius = 15,
		z = 3,
		onClick = function()
			Panels.open("shop", { tab = tab })
		end,
	})
	pillValue.Size = UDim2.new(1, -86, 1, -6)
	return b
end

local function buildProfile(layer: Frame)
	local f = Kit.frame(layer, {
		name = "Profile",
		size = UDim2.fromOffset(300, 74),
		pos = UDim2.fromOffset(14, Root.topInset + 4),
	})
	local lvl = Kit.frame(f, { size = UDim2.fromOffset(70, 70), color = C.yellow, stroke = true })
	Kit.round(lvl)
	Kit.gradient(lvl, Color3.new(1, 1, 1), Color3.fromRGB(220, 200, 150))
	refs.level = Kit.label(lvl, "1", {
		name = "Level",
		size = UDim2.new(1, 0, 0.6, 0),
		pos = UDim2.fromScale(0, 0.28),
		textSize = 28,
		scaled = true,
		color = C.white,
		stroke = true,
	})
	Kit.label(lvl, "LEVEL", {
		size = UDim2.new(1, 0, 0.26, 0),
		pos = UDim2.fromScale(0, 0.08),
		textSize = 12,
		color = C.white,
		stroke = true,
	})
	refs.xp = Kit.progress(f, {
		name = "XP",
		size = UDim2.fromOffset(216, 24),
		pos = UDim2.fromOffset(78, 8),
	}, C.xp)
	refs.world = Kit.label(f, "", {
		name = "World",
		size = UDim2.fromOffset(216, 30),
		pos = UDim2.fromOffset(78, 38),
		align = "left",
		textSize = 18,
		color = C.white,
		stroke = true,
	})
end

local function buildCurrencies(layer: Frame)
	local f = Kit.frame(layer, {
		name = "Currencies",
		size = UDim2.fromOffset(700, 46),
		pos = UDim2.new(0.5, 0, 0, Root.topInset + 6),
		anchor = Vector2.new(0.5, 0),
	})
	Kit.list(f, "x", 24, Enum.HorizontalAlignment.Center)
	refs.coins = pill(f, "Coins", "🪙", C.coin, 200, 1)
	refs.gems = pill(f, "Gems", "💎", C.gem, 160, 2)
	refs.rp = pill(f, "RebirthPoints", "🔄", C.rebirth, 116, 3)
	refs.tokens = pill(f, "Tokens", "🎉", C.teal, 130, 4)
	refs.gemsPlus = plusButton(refs.gems, "products")
	Fx.targets.coins = refs.coins.Parent :: GuiObject
	Fx.targets.gems = refs.gems.Parent :: GuiObject
	refs.rpFrame = refs.rp.Parent
	refs.tokenFrame = refs.tokens.Parent
	refs.tokenIcon = (refs.tokens.Parent :: Instance):FindFirstChild("Icon")

	local sub = Kit.frame(layer, {
		name = "SubBar",
		size = UDim2.fromOffset(560, 36),
		pos = UDim2.new(0.5, 0, 0, Root.topInset + 58),
		anchor = Vector2.new(0.5, 0),
	})
	Kit.list(sub, "x", 10, Enum.HorizontalAlignment.Center)
	refs.income = Kit.label(sub, "📈 +0/s", {
		name = "Income",
		size = UDim2.fromOffset(170, 32),
		textSize = 18,
		color = C.white,
		stroke = true,
		order = 1,
		bg = Color3.fromRGB(40, 50, 70),
	})
	refs.income.BackgroundTransparency = 0.35
	Kit.corner(refs.income, 16)
	refs.collect = Kit.button(sub, "💰 Einsammeln", {
		name = "Collect",
		size = UDim2.fromOffset(220, 34),
		color = C.yellow,
		textSize = 17,
		order = 2,
		onClick = function()
			local ok, data = Net.callOnce("Collect")
			if ok and data and data.amount then
				Notify.float("+" .. Format.number(data.amount) .. " 🪙", C.coin)
				Sound.play("coin")
			end
		end,
	})
	refs.collect.Visible = false
end

local MENU_SIZE = 78 -- Hauptknöpfe (auf dem Handy etwa 48 pt)
local MORE_SIZE = 70
local MENU_GAP = 10

function HUD.setMoreOpen(open: boolean)
	local more = refs.more :: Frame?
	if not more then
		return
	end
	more.Visible = open
	if open then
		local sc = more:FindFirstChildOfClass("UIScale") or Kit.new("UIScale", {}, more)
		sc.Scale = 0.85
		Kit.tween(sc, 0.16, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	if refs.moreButton then
		(refs.moreButton :: any).Icon.Text = if open then "✖️" else "☰"
	end
end

local function buildMenu(layer: Frame)
	local f = Kit.frame(layer, {
		name = "Menu",
		size = UDim2.fromOffset(2 * MENU_SIZE + MENU_GAP, 4 * MENU_SIZE + 3 * MENU_GAP),
		pos = UDim2.fromOffset(14, Root.topInset + 96),
	})
	Kit.grid(f, Vector2.new(MENU_SIZE, MENU_SIZE), MENU_GAP)
	-- Ausklappfeld für die übrigen Menüs, rechts neben den Hauptknöpfen
	local more = Kit.frame(layer, {
		name = "More",
		size = UDim2.fromOffset(3 * MORE_SIZE + 2 * 10 + 24, 3 * MORE_SIZE + 2 * 10 + 24),
		pos = UDim2.fromOffset(14 + 2 * MENU_SIZE + MENU_GAP + 12, Root.topInset + 96),
		color = C.panel,
		radius = 20,
		stroke = true,
		strokeThickness = 4,
		z = 4,
	})
	Kit.padding(more, 12)
	Kit.grid(more, Vector2.new(MORE_SIZE, MORE_SIZE), 10)
	more.Visible = false
	refs.more = more
	refs.menu = {}
	local order = 0
	for i, m in ipairs(HUD.MENU) do
		local parent = if m.primary then f else more
		local size = if m.primary then MENU_SIZE else MORE_SIZE
		local b = Kit.iconButton(parent, m.icon, m.caption, m.color, size, function()
			HUD.setMoreOpen(false)
			Panels.toggle(m.id)
		end)
		b.LayoutOrder = i
		if not m.primary then
			b.ZIndex = 5
		end
		refs.menu[m.id] = b
		order = i
	end
	refs.moreButton = Kit.iconButton(f, "☰", "Mehr", Theme.hex("#7C8AA5"), MENU_SIZE, function()
		HUD.setMoreOpen(not more.Visible)
	end)
	refs.moreButton.LayoutOrder = order + 1
	refs.moreButton.Name = "Menu_Mehr"
	Panels.opened:Connect(function()
		HUD.setMoreOpen(false)
	end)
	-- Admin-Knopf nur für Admins (der Server setzt das Attribut und prüft jede Aktion selbst)
	local adminButton = refs.menu.admin
	local function updateAdmin()
		adminButton.Visible = Players.LocalPlayer:GetAttribute("Admin") == true
	end
	updateAdmin()
	Players.LocalPlayer:GetAttributeChangedSignal("Admin"):Connect(updateAdmin)
	refs.dailyBadge = Kit.badge(refs.menu.daily)
	refs.eventBadge = Kit.badge(refs.menu.events)
	refs.tradeBadge = Kit.badge(refs.menu.trade)
	refs.indexBadge = Kit.badge(refs.menu.index, "🎁")
	refs.moreBadge = Kit.badge(refs.moreButton)

	-- Schnellreise: zwei Reihen breiter Knöpfe mit Beschriftung
	local travel = Kit.frame(layer, {
		name = "Travel",
		size = UDim2.fromOffset(2 * MENU_SIZE + MENU_GAP, 2 * 46 + 8),
		pos = UDim2.fromOffset(14, Root.topInset + 96 + 4 * MENU_SIZE + 3 * MENU_GAP + 12),
	})
	Kit.grid(travel, Vector2.new(MENU_SIZE, 46), 8).CellPadding = UDim2.fromOffset(MENU_GAP, 8)
	local function travelButton(text: string, target: string, color: Color3, order: number): TextButton
		local b = Kit.button(travel, text, {
			size = UDim2.fromOffset(MENU_SIZE, 46),
			color = color,
			textSize = 16,
			order = order,
			onClick = function()
				Net.callOnce("Teleport", target)
			end,
		})
		b.Name = "Travel_" .. target
		return b
	end
	travelButton("🏹 Wurf", "catapult", C.blue, 1)
	travelButton("🏠 Heim", "home", C.green, 2)
	travelButton("⚓ Hafen", "hub", C.purple, 3)
	refs.build = Kit.button(travel, "🔨 Bauen", {
		name = "Build",
		size = UDim2.fromOffset(MENU_SIZE, 46),
		color = C.orange,
		textSize = 16,
		order = 4,
		onClick = function()
			HUD.onBuildPressed:Fire()
		end,
	})
end

local function buildRight(layer: Frame)
	local col = Kit.frame(layer, {
		name = "Right",
		size = UDim2.fromOffset(310, 400),
		pos = UDim2.new(1, -14, 0, Root.topInset + 4),
		anchor = Vector2.new(1, 0),
	})
	Kit.list(col, "y", 8, Enum.HorizontalAlignment.Right)
	-- Ziel
	local goal = Kit.new("TextButton", {
		Name = "Goal",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(300, 92),
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		LayoutOrder = 1,
	}, col)
	Kit.corner(goal, 14)
	Kit.stroke(goal, C.outline, 3)
	Kit.label(goal, "🎯 NÄCHSTES ZIEL", {
		size = UDim2.new(1, -16, 0, 20),
		pos = UDim2.fromOffset(8, 4),
		align = "left",
		textSize = 14,
		color = C.inkSoft,
	})
	refs.goalText = Kit.label(goal, "", {
		name = "GoalText",
		size = UDim2.new(1, -16, 0, 38),
		pos = UDim2.fromOffset(8, 22),
		align = "left",
		textSize = 17,
		scaled = true,
	})
	refs.goalBar = Kit.progress(goal, {
		name = "GoalBar",
		size = UDim2.new(1, -16, 0, 20),
		pos = UDim2.fromOffset(8, 64),
	}, C.blue)
	refs.goal = goal
	Kit.onClick(goal, function()
		local g = refs.currentGoal
		if not g then
			return
		end
		if g.panel then
			Panels.open(g.panel)
		elseif g.action == "catapult" then
			Net.callOnce("Teleport", "catapult")
		elseif g.action == "collect" then
			Net.callOnce("Collect")
		end
	end)
	-- Event
	refs.eventPill = Kit.button(col, "", {
		name = "EventPill",
		size = UDim2.fromOffset(300, 40),
		color = C.teal,
		textSize = 17,
		order = 2,
		onClick = function()
			Panels.open("events")
		end,
	})
	refs.eventPill.Visible = false
	-- Weltweites Wetter-/Admin-Event
	refs.livePill = Kit.button(col, "", {
		name = "LivePill",
		size = UDim2.fromOffset(300, 40),
		color = C.blue,
		textSize = 17,
		order = 3,
		onClick = function()
			local e = State.activeLive()
			if e then
				Notify.toast(e.icon .. " " .. e.description, "info")
			end
		end,
	})
	refs.livePill.Visible = false
	-- Tränke
	refs.boosts = Kit.frame(col, { name = "Boosts", size = UDim2.fromOffset(300, 0), order = 4 })
	refs.boosts.AutomaticSize = Enum.AutomaticSize.Y
	Kit.list(refs.boosts, "y", 6, Enum.HorizontalAlignment.Right)
end

------------------------------------------------------------------------------------------
-- Wurf-Panel
------------------------------------------------------------------------------------------
local throwRefs: { [string]: any } = {}
HUD.throwRefs = throwRefs

local function buildThrowPanel(layer: Frame)
	local panel = Kit.frame(layer, {
		name = "ThrowPanel",
		size = UDim2.fromOffset(700, 136),
		pos = UDim2.new(0.5, 0, 1, -14),
		anchor = Vector2.new(0.5, 1),
		color = C.panel,
		transparency = 0.05,
		radius = 20,
		stroke = true,
		strokeThickness = 4,
	})
	throwRefs.panel = panel
	-- obere Zeile: Wind, Ei, Vorhersage, Glück
	local top = Kit.frame(panel, { size = UDim2.new(1, -20, 0, 34), pos = UDim2.fromOffset(10, 8) })
	Kit.list(top, "x", 8, Enum.HorizontalAlignment.Center)
	throwRefs.wind = Kit.label(top, "🌬️ 0 m/s", {
		name = "Wind",
		size = UDim2.fromOffset(140, 34),
		textSize = 17,
		order = 1,
		bg = C.cardAlt,
	})
	Kit.corner(throwRefs.wind, 10)
	throwRefs.egg = Kit.button(top, "🥚 Strand-Ei", {
		name = "Egg",
		size = UDim2.fromOffset(212, 34),
		color = C.orange,
		textSize = 16,
		order = 2,
		onClick = function()
			Panels.open("eggs", { tab = "mine" })
		end,
	})
	throwRefs.predict = Kit.label(top, "", {
		name = "Predict",
		size = UDim2.fromOffset(160, 34),
		textSize = 16,
		order = 3,
		bg = C.cardAlt,
	})
	Kit.corner(throwRefs.predict, 10)
	-- Glücks-Multiplikator für diesen Wurf (steigt mit der Weite)
	throwRefs.luck = Kit.label(top, "🍀 ×1", {
		name = "Luck",
		size = UDim2.fromOffset(140, 34),
		textSize = 18,
		order = 4,
		bg = C.cardAlt,
		color = Theme.darken(C.green, 0.35),
	})
	Kit.corner(throwRefs.luck, 10)

	-- untere Zeile: Winkel, Kraftmesser, Wurf-Button
	local row = Kit.frame(panel, { size = UDim2.new(1, -20, 0, 76), pos = UDim2.fromOffset(10, 50) })
	Kit.list(row, "x", 10, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	local angleBox = Kit.frame(row, { name = "Angle", size = UDim2.fromOffset(168, 70), order = 1 })
	Kit.button(angleBox, "−", {
		name = "AngleDown",
		size = UDim2.fromOffset(40, 40),
		pos = UDim2.fromOffset(0, 2),
		color = C.blue,
		textSize = 24,
		onClick = function()
			HUD.onAngle:Fire(-5)
		end,
	})
	throwRefs.angle = Kit.label(angleBox, "40°", {
		name = "Value",
		size = UDim2.fromOffset(76, 40),
		pos = UDim2.fromOffset(44, 2),
		textSize = 26,
	})
	Kit.button(angleBox, "+", {
		name = "AngleUp",
		size = UDim2.fromOffset(40, 40),
		pos = UDim2.fromOffset(124, 2),
		color = C.blue,
		textSize = 24,
		onClick = function()
			HUD.onAngle:Fire(5)
		end,
	})
	Kit.button(angleBox, "🎯 Bester Winkel", {
		name = "AutoAim",
		size = UDim2.fromOffset(164, 24),
		pos = UDim2.fromOffset(0, 46),
		color = C.teal,
		textSize = 13,
		onClick = function()
			HUD.onAutoAim:Fire()
		end,
	})
	local meter = Kit.frame(row, {
		name = "Meter",
		size = UDim2.fromOffset(250, 44),
		color = C.panelDark,
		radius = 12,
		stroke = true,
		order = 2,
		clip = true,
	})
	local fill = Kit.frame(meter, { name = "Gradient", size = UDim2.fromScale(1, 1), color = C.white })
	Kit.new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(255, 210, 70)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 220, 90)),
		}),
	}, fill)
	fill.BackgroundTransparency = 0.35
	throwRefs.meterFill = fill
	throwRefs.needle = Kit.frame(meter, {
		name = "Needle",
		size = UDim2.new(0, 8, 1, 8),
		pos = UDim2.new(0.35, 0, 0.5, 0),
		anchor = Vector2.new(0.5, 0.5),
		color = C.ink,
		z = 3,
	})
	Kit.corner(throwRefs.needle, 4)
	throwRefs.meterText = Kit.label(meter, "Kraft", {
		name = "Text",
		size = UDim2.fromScale(1, 1),
		textSize = 18,
		color = C.white,
		stroke = true,
		z = 4,
	})
	throwRefs.button = Kit.button(row, "WERFEN!", {
		name = "Throw",
		size = UDim2.fromOffset(170, 66),
		color = C.green,
		textSize = 26,
		order = 3,
		onClick = function()
			HUD.onThrowPressed:Fire()
		end,
		sound = "charge",
	})
	throwRefs.hint = Kit.label(panel, "[F] laden/werfen  •  [↑/↓] Winkel  •  [G] bester Winkel", {
		name = "Hint",
		size = UDim2.new(1, 0, 0, 18),
		pos = UDim2.new(0, 0, 1, 2),
		textSize = 14,
		color = C.white,
		stroke = true,
	})
	-- Hinweis, wenn man nicht am Katapult steht
	throwRefs.goButton = Kit.button(layer, "🏹 Zum Katapult", {
		name = "GoCatapult",
		size = UDim2.fromOffset(240, 56),
		pos = UDim2.new(0.5, 0, 1, -18),
		anchor = Vector2.new(0.5, 1),
		color = C.blue,
		textSize = 22,
		onClick = function()
			Net.callOnce("Teleport", "catapult")
		end,
	})
	-- Wegweiser-Hinweis für Einsteiger (über dem Knopf "Zum Katapult")
	throwRefs.guideHint = Kit.label(layer, "", {
		name = "GuideHint",
		size = UDim2.fromOffset(700, 30),
		pos = UDim2.new(0.5, 0, 1, -84),
		anchor = Vector2.new(0.5, 1),
		textSize = 22,
		color = C.white,
		stroke = true,
	})
	throwRefs.guideHint.Visible = false
	panel.Visible = false
end

-- Hinweistext der Wegweiser-Pfeile (nil = ausblenden)
function HUD.setGuideHint(text: string?)
	local l = throwRefs.guideHint
	if not l then
		return
	end
	l.Visible = text ~= nil and not throwRefs.panel.Visible
	l.Text = text or ""
end

-- API für den Katapult-Controller
HUD.throw = {}

function HUD.throw.setVisible(visible: boolean)
	throwRefs.panel.Visible = visible
	throwRefs.goButton.Visible = not visible and State.loaded
end

function HUD.throw.setState(state: string, seconds: number?)
	local b = throwRefs.button :: TextButton
	if state == "idle" then
		b.Text = "WERFEN!"
		Kit.setColor(b, C.green)
		Kit.setEnabled(b, true)
		throwRefs.meterText.Text = "Kraft"
	elseif state == "charging" then
		b.Text = "LOS!"
		Kit.setColor(b, C.red)
		Kit.setEnabled(b, true)
	elseif state == "flying" then
		b.Text = "🥚 …"
		Kit.setEnabled(b, false)
	elseif state == "reload" then
		b.Text = string.format("⏳ %.1fs", math.max(0, seconds or 0))
		Kit.setEnabled(b, false)
	end
end

function HUD.throw.setMeter(power: number?)
	if power then
		throwRefs.needle.Position = UDim2.new(math.clamp(power, 0, 1), 0, 0.5, 0)
		throwRefs.meterText.Text = string.format("%d %%", math.floor(power * 100 + 0.5))
	else
		throwRefs.needle.Position = UDim2.new(GameConfig.Throw.MeterMin, 0, 0.5, 0)
	end
end

function HUD.throw.setAngle(angle: number)
	throwRefs.angle.Text = string.format("%d°", math.floor(angle + 0.5))
end

function HUD.throw.setWind(wind: number)
	local arrow = if wind > 0.05 then "➡️" elseif wind < -0.05 then "⬅️" else "•"
	throwRefs.wind.Text = string.format("🌬️ %s %+.1f m/s²", arrow, wind)
	throwRefs.wind.TextColor3 = if wind > 0.05 then Theme.darken(C.green, 0.3) elseif wind < -0.05 then C.red else C.ink
end

function HUD.throw.setEgg(eggId: string, count: number?)
	local egg = Eggs.ById[eggId]
	local name = egg and egg.name or "?"
	if egg and egg.currency == "free" then
		throwRefs.egg.Text = "🥚 " .. name .. "  (∞)"
	else
		throwRefs.egg.Text = string.format("🥚 %s  ×%d", name, count or 0)
	end
end

function HUD.throw.setPrediction(meters: number?)
	throwRefs.predict.Text = if meters then "🎯 max. ≈ " .. Format.distance(meters) else ""
end

-- Glück: grün, ab ×10 gold, ab ×50 pink (z. B. Galaxie-Nacht)
function HUD.throw.setLuck(luck: number)
	local l = throwRefs.luck :: TextLabel
	l.Text = "🍀 " .. Format.multiplier(luck)
	l.TextColor3 = if luck >= 50
		then Color3.fromRGB(235, 60, 200)
		elseif luck >= 10 then Theme.darken(C.coin, 0.3)
		else Theme.darken(C.green, 0.35)
end

function HUD.throw.setHint(text: string)
	throwRefs.hint.Text = text
end

------------------------------------------------------------------------------------------
-- Aktualisierung
------------------------------------------------------------------------------------------
-- Münzen und Gems zählen sichtbar hoch, statt zu springen (Ausgaben werden sofort angezeigt)
local COUNT_TIME = 0.6
type Counter = { label: TextLabel, shown: number, from: number, target: number, t: number }
local counters: { [string]: Counter } = {}

local function setCounter(key: string, label: TextLabel, value: number)
	local c = counters[key]
	if not c or value < c.target then
		counters[key] = { label = label, shown = value, from = value, target = value, t = COUNT_TIME }
		label.Text = Format.number(value)
		return
	end
	if value == c.target then
		return
	end
	c.from = c.shown
	c.target = value
	c.t = 0
	Fx.pop(label.Parent :: GuiObject, 0.08)
end

local function tickCounters(dt: number)
	for _, c in pairs(counters) do
		if c.t < COUNT_TIME then
			c.t = math.min(COUNT_TIME, c.t + dt)
			local p = 1 - (1 - c.t / COUNT_TIME) ^ 3
			c.shown = if c.t >= COUNT_TIME then c.target else c.from + (c.target - c.from) * p
			c.label.Text = Format.number(if c.t >= COUNT_TIME then c.target else math.floor(c.shown))
		end
	end
end

local function updateCurrencies()
	local d = State.data
	setCounter("coins", refs.coins, d.coins)
	setCounter("gems", refs.gems, d.gems)
	refs.rp.Text = Format.number(d.rebirthPoints)
	refs.rpFrame.Visible = d.rebirths > 0 or d.rebirthPoints > 0
	local e = State.activeEvent()
	refs.tokenFrame.Visible = e ~= nil
	if e then
		refs.tokens.Text = Format.number(State.tokens())
		local icon = refs.tokenIcon and refs.tokenIcon:FindFirstChildOfClass("TextLabel")
		if icon then
			icon.Text = e.tokenIcon
		end
	end
	local pending = d.island.pending or 0
	refs.collect.Visible = pending >= 1
	refs.collect.Text = "💰 +" .. Format.number(pending) .. " einsammeln"
end

local function updateLevel()
	local d = State.data
	refs.level.Text = tostring(d.level)
	local need = Formulas.xpForLevel(d.level)
	if d.level >= GameConfig.Level.MaxLevel then
		Kit.setProgress(refs.xp, 1, "MAX")
	else
		Kit.setProgress(refs.xp, d.xp / need, string.format("XP %s / %s", Format.number(d.xp), Format.number(need)))
	end
	local w = Worlds.ById[d.worlds.current]
	refs.world.Text = (w and (w.icon .. " " .. w.name) or "")
		.. (if d.rebirths > 0 then "  •  🔄" .. d.rebirths else "")
end

local function updateIncome()
	local d = State.data
	local ips = Stats.incomePerSecond(d, State.statsCtx())
	refs.income.Text = "📈 +" .. Format.number(ips) .. "/s"
end

local function updateGoal()
	if not State.data.settings.showHints then
		refs.goal.Visible = false
		return
	end
	local g = Goals.next(State.data)
	refs.currentGoal = g
	refs.goal.Visible = g ~= nil
	if g then
		refs.goalText.Text = g.text
		refs.goalBar.Visible = g.progress ~= nil
		if g.progress then
			Kit.setProgress(refs.goalBar, g.progress, g.progressText)
		end
	end
end

local function updateBoosts()
	local d = State.data
	local now = State.now()
	local container = refs.boosts :: Frame
	Kit.clear(container)
	local order = 0
	for _, b in ipairs(Progression.Boosts) do
		local endsAt = d.boosts.active[b.id]
		if endsAt and endsAt > now then
			order += 1
			local l = Kit.label(container, string.format("%s %s  %s", b.icon, b.name, Format.time(endsAt - now)), {
				name = "Boost_" .. b.id,
				size = UDim2.fromOffset(240, 32),
				textSize = 16,
				order = order,
				bg = C.panel,
			})
			Kit.corner(l, 12)
			Kit.stroke(l, C.green, 2)
		end
	end
	if State.has("vip") then
		order += 1
		local l = Kit.label(container, "👑 VIP aktiv", {
			name = "VIP",
			size = UDim2.fromOffset(160, 30),
			textSize = 16,
			order = order,
			bg = C.yellow,
		})
		Kit.corner(l, 12)
	end
end

local function updateEvent()
	local e = State.activeEvent()
	refs.eventPill.Visible = e ~= nil
	refs.eventBadge.Visible = e ~= nil
	if e and State.event then
		refs.eventPill.Text =
			string.format("%s %s  •  %s", e.tokenIcon, e.name, Format.time(State.event.endsAt - State.now()))
		Kit.setColor(refs.eventPill, Theme.hex(e.color2))
	end
end

local function updateLive()
	local e = State.activeLive()
	refs.livePill.Visible = e ~= nil
	if e and State.live then
		refs.livePill.Text = string.format(
			"%s %s  •  %s  •  %s",
			e.icon,
			e.name,
			e.effect,
			Format.time(State.live.endsAt - State.now())
		)
		Kit.setColor(refs.livePill, Theme.hex(e.color))
	end
end
HUD.updateLive = updateLive

local function updateDaily()
	local daily = State.session and State.session.daily
	local d = State.data
	local available = false
	if d then
		local since = State.now() - d.daily.last
		available = d.daily.last == 0 or since >= GameConfig.Daily.Cooldown
	elseif daily then
		available = daily.available
	end
	refs.dailyBadge.Visible = available
end

function HUD.setTradeBadge(visible: boolean)
	refs.tradeBadge.Visible = visible
end

function HUD.setBuildVisible(visible: boolean)
	refs.build.Visible = visible
end

local elapsed = 0
local function updateMoreBadge()
	-- Hinweis auf "Mehr", solange dahinter etwas wartet
	refs.moreBadge.Visible = refs.eventBadge.Visible or refs.tradeBadge.Visible or refs.indexBadge.Visible
end

local function updateIndex()
	refs.indexBadge.Visible = State.data ~= nil and Collection.claimableCount(State.data) > 0
	updateMoreBadge()
end

local function onHeartbeat(dt: number)
	tickCounters(dt)
	elapsed += dt
	if elapsed < 1 then
		return
	end
	elapsed = 0
	if not State.loaded then
		return
	end
	updateIncome()
	updateBoosts()
	updateEvent()
	updateLive()
	updateDaily()
	updateMoreBadge()
end

local initialized = false

function HUD.init()
	if initialized then
		return
	end
	initialized = true
	local layer = Root.layer("HUD")
	buildProfile(layer)
	buildCurrencies(layer)
	buildMenu(layer)
	buildRight(layer)
	buildThrowPanel(layer)
	throwRefs.goButton.Visible = false

	State.watch(
		{ "coins", "gems", "rebirthPoints", "rebirths", "events", "island", "island.pending", "event" },
		updateCurrencies
	)
	State.watch({ "level", "xp", "worlds", "rebirths" }, updateLevel)
	State.watch({ "pets", "island", "perks", "boosts", "passes", "rebirths", "worlds", "event" }, updateIncome)
	State.watch({
		"stats",
		"island",
		"island.pending",
		"pets",
		"catapults",
		"worlds",
		"level",
		"rebirths",
		"coins",
		"settings",
		"discovered",
		"collection",
	}, updateGoal)
	State.watch({ "boosts", "passes" }, updateBoosts)
	State.watch({ "event", "session" }, updateEvent)
	State.watch({ "live", "session" }, updateLive)
	State.watch({ "live" }, updateIncome)
	State.watch({ "daily", "session" }, updateDaily)
	State.watch({ "discovered", "collection" }, updateIndex)
	RunService.Heartbeat:Connect(onHeartbeat)

	-- Hinweistext je nach Eingabegerät
	if Kit.isTouch() then
		HUD.throw.setHint("Tippe WERFEN zum Laden und erneut zum Abwerfen")
	elseif Kit.isGamepad() then
		HUD.throw.setHint("[R2] laden/werfen  •  [R1/L1] Winkel  •  [Y] bester Winkel")
	end
end

HUD._tick = onHeartbeat

return HUD
