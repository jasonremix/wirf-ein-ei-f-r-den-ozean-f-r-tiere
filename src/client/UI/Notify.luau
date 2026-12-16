--!strict
-- Meldungen: kurze Hinweise (Toasts), große Ankündigungen, modale Dialoge,
-- Belohnungskarten (Schlüpfen) und aufsteigende Texte.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Animals = require(Shared.Config.Animals)
local Rarities = require(Shared.Config.Rarities)
local Progression = require(Shared.Config.Progression)
local Format = require(Shared.Logic.Format)
local AnimalModels = require(Shared.Visual.AnimalModels)

local Theme = require(script.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Root = require(script.Parent.Root)
local Sound = require(script.Parent.Parent.Core.Sound)

local C = Theme.Colors
local Notify = {}

local toastList: Frame? = nil
local announceQueue: { any } = {}
local announcing = false
local hatchHolder: Frame? = nil

local function toasts(): Frame
	if not toastList then
		local f = Kit.frame(Root.layer("Toasts"), {
			name = "ToastList",
			size = UDim2.fromOffset(460, 300),
			pos = UDim2.new(0.5, 0, 0, Root.topInset + 64),
			anchor = Vector2.new(0.5, 0),
		})
		Kit.list(f, "y", 6, Enum.HorizontalAlignment.Center)
		toastList = f
	end
	return toastList :: Frame
end

local toastCounter = 0
function Notify.toast(text: string, kind: string?)
	local list = toasts()
	toastCounter += 1
	local items = {}
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("Frame") then
			table.insert(items, c)
		end
	end
	if #items >= 4 then
		items[1]:Destroy()
	end
	local color = Theme.Toast[kind or "info"] or Theme.Toast.info
	local card = Kit.frame(list, {
		name = "Toast",
		size = UDim2.fromOffset(440, 44),
		color = C.panel,
		radius = 12,
		stroke = color,
		order = toastCounter,
	})
	local stripe = Kit.frame(card, { size = UDim2.new(0, 10, 1, 0), color = color })
	Kit.corner(stripe, 8)
	Kit.label(card, text, {
		name = "Text",
		size = UDim2.new(1, -28, 1, -4),
		pos = UDim2.fromOffset(20, 2),
		align = "left",
		textSize = 17,
		scaled = true,
	})
	if kind == "error" then
		Sound.play("error")
	elseif kind == "success" or kind == "reward" then
		Sound.play("coin")
	end
	task.delay(3.4, function()
		if card.Parent then
			Kit.tween(card, 0.25, { BackgroundTransparency = 1 })
			task.delay(0.25, function()
				card:Destroy()
			end)
		end
	end)
end

------------------------------------------------------------------------------------------
-- Ankündigungen (für alle Spieler: seltene Tiere, Rebirths, Events)
------------------------------------------------------------------------------------------
local function showNextAnnounce()
	if announcing or #announceQueue == 0 then
		return
	end
	announcing = true
	local a = table.remove(announceQueue, 1)
	local color = Theme.hex(a.color or "#FFD84D")
	local banner = Kit.frame(Root.layer("Toasts"), {
		name = "Announce",
		size = UDim2.fromOffset(700, 58),
		pos = UDim2.new(0.5, 0, 0, Root.topInset + 6),
		anchor = Vector2.new(0.5, 0),
		color = C.dark,
		transparency = 0.1,
		radius = 16,
		stroke = color,
		strokeThickness = 4,
	})
	local rarity = a.rarity and Rarities.ById[a.rarity]
	if rarity and rarity.order >= 7 then
		Kit.new("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)),
				ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 230, 90)),
				ColorSequenceKeypoint.new(0.66, Color3.fromRGB(90, 220, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 110, 255)),
			}),
		}, banner)
	end
	Kit.label(banner, a.text or "", {
		size = UDim2.new(1, -24, 1, -8),
		pos = UDim2.fromOffset(12, 4),
		textSize = 22,
		scaled = true,
		color = C.white,
		stroke = true,
	})
	if rarity then
		Sound.reward(rarity.order)
	else
		Sound.jingle({ 0, 7 }, 0.12, 0.3)
	end
	task.delay(4.5, function()
		banner:Destroy()
		announcing = false
		showNextAnnounce()
	end)
end

function Notify.announce(text: string, color: string?, rarity: string?)
	if #announceQueue > 6 then
		table.remove(announceQueue, 1)
	end
	table.insert(announceQueue, { text = text, color = color, rarity = rarity })
	showNextAnnounce()
end

------------------------------------------------------------------------------------------
-- Modale Dialoge
------------------------------------------------------------------------------------------
export type PopupButton = { text: string, color: Color3?, onClick: (() -> ())?, keepOpen: boolean? }
export type PopupOpts = {
	title: string,
	text: string?,
	icon: string?,
	color: Color3?,
	buttons: { PopupButton }?,
	width: number?,
	build: ((Frame) -> ())?,
	height: number?,
}

local openPopups = 0
local closers: { [() -> ()]: boolean } = {}

-- Alle offenen Dialoge ohne Aktion schließen (z. B. beim Weltwechsel oder Teleport)
function Notify.closeAll()
	local list = {}
	for fn in pairs(closers) do
		table.insert(list, fn)
	end
	for _, fn in ipairs(list) do
		fn()
	end
end

function Notify.popupCount(): number
	return openPopups
end

function Notify.popup(opts: PopupOpts): () -> ()
	local layer = Root.layer("Popups")
	openPopups += 1
	local dim = Kit.new("TextButton", {
		Name = "Popup",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		ZIndex = 10 + openPopups * 5,
	}, layer)
	local z = dim.ZIndex + 1
	local width = opts.width or 520
	local height = opts.height or 300
	local card = Kit.frame(dim, {
		name = "Card",
		size = UDim2.fromOffset(width, height),
		pos = UDim2.fromScale(0.5, 0.5),
		anchor = Vector2.new(0.5, 0.5),
		color = C.panel,
		radius = 20,
		stroke = true,
		strokeThickness = 4,
		z = z,
	})
	local header = Kit.frame(card, {
		name = "Header",
		size = UDim2.new(1, 0, 0, 56),
		color = opts.color or C.blue,
		z = z,
	})
	Kit.corner(header, 18)
	Kit.label(header, (opts.icon and (opts.icon .. "  ") or "") .. opts.title, {
		size = UDim2.new(1, -20, 1, 0),
		pos = UDim2.fromOffset(10, 0),
		textSize = 26,
		color = C.white,
		stroke = true,
		z = z + 1,
	})
	local body = Kit.frame(card, {
		name = "Body",
		size = UDim2.new(1, -32, 1, -140),
		pos = UDim2.fromOffset(16, 66),
		z = z,
	})
	if opts.text then
		Kit.label(body, opts.text, {
			name = "Text",
			size = UDim2.fromScale(1, 1),
			textSize = 20,
			font = Theme.FontBody,
			rich = true,
			z = z + 1,
		})
	end
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		closers[close] = nil
		openPopups -= 1
		dim:Destroy()
	end
	closers[close] = true
	if opts.build then
		opts.build(body)
	end
	local row = Kit.frame(card, {
		name = "Buttons",
		size = UDim2.new(1, -32, 0, 54),
		pos = UDim2.new(0, 16, 1, -66),
		z = z,
	})
	Kit.list(row, "x", 12, Enum.HorizontalAlignment.Center)
	local buttons = opts.buttons or { { text = "OK", color = C.green } }
	for i, def in ipairs(buttons) do
		local b = Kit.button(row, def.text, {
			size = UDim2.fromOffset(math.min(220, (width - 60) / #buttons), 52),
			color = def.color or C.green,
			order = i,
			z = z + 1,
			onClick = function()
				if not def.keepOpen then
					close()
				end
				if def.onClick then
					def.onClick()
				end
			end,
		})
		b.Name = "Button" .. i
	end
	Sound.play("open")
	local scale = Kit.new("UIScale", { Scale = 0.85 }, card)
	Kit.tween(scale, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
	return close
end

function Notify.confirm(title: string, text: string, confirmText: string, onConfirm: () -> (), color: Color3?)
	return Notify.popup({
		title = title,
		text = text,
		color = color or C.orange,
		buttons = {
			{ text = "Abbrechen", color = C.gray },
			{ text = confirmText, color = color or C.green, onClick = onConfirm },
		},
	})
end

------------------------------------------------------------------------------------------
-- Aufsteigende Texte (Münzen, Weite)
------------------------------------------------------------------------------------------
function Notify.float(text: string, color: Color3?, offset: Vector2?)
	local layer = Root.layer("Toasts")
	local o = offset or Vector2.new(0, 0)
	local l = Kit.label(layer, text, {
		name = "Float",
		size = UDim2.fromOffset(420, 44),
		pos = UDim2.new(0.5, o.X, 0.42, o.Y),
		anchor = Vector2.new(0.5, 0.5),
		textSize = 32,
		color = color or C.coin,
		stroke = true,
		z = 20,
	})
	Kit.tween(l, 1.4, { Position = UDim2.new(0.5, o.X, 0.32, o.Y), TextTransparency = 1 })
	task.delay(1.45, function()
		l:Destroy()
	end)
end

------------------------------------------------------------------------------------------
-- Schlüpf-Karte nach einem Wurf (nicht modal, damit weiter geworfen werden kann)
------------------------------------------------------------------------------------------
local function holder(): Frame
	if not hatchHolder then
		local f = Kit.frame(Root.layer("Popups"), {
			name = "HatchHolder",
			size = UDim2.fromOffset(300, 420),
			pos = UDim2.new(1, -16, 0.5, 0),
			anchor = Vector2.new(1, 0.5),
		})
		Kit.list(f, "y", 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
		hatchHolder = f
	end
	return hatchHolder :: Frame
end

local hatchCounter = 0
function Notify.hatch(result: any)
	local hatch = result.hatch or {}
	local animal = Animals.ById[hatch.animal]
	if not animal then
		return
	end
	local rarity = Rarities.ById[animal.rarity]
	local rColor = Theme.hex(rarity.color)
	hatchCounter += 1
	local h = holder()
	local cards = {}
	for _, c in ipairs(h:GetChildren()) do
		if c:IsA("Frame") then
			table.insert(cards, c)
		end
	end
	if #cards >= 2 then
		cards[1]:Destroy()
	end
	local card = Kit.frame(h, {
		name = "HatchCard",
		size = UDim2.fromOffset(290, 214),
		color = C.panel,
		radius = 16,
		stroke = rColor,
		strokeThickness = 4,
		order = hatchCounter,
	})
	local top = Kit.frame(card, { size = UDim2.new(1, 0, 0, 34), color = rColor })
	Kit.corner(top, 14)
	Kit.label(top, (if hatch.new then "NEU! • " else "") .. Format.upper(rarity.name), {
		name = "Rarity",
		size = UDim2.fromScale(1, 1),
		textSize = 20,
		color = C.white,
		stroke = true,
	})
	local vf = Kit.viewport(card, nil, {
		size = UDim2.fromOffset(110, 110),
		pos = UDim2.fromOffset(6, 40),
	})
	Kit.setViewportModel(vf, AnimalModels.build(animal.id, 0), 210)
	local info = Kit.frame(card, { size = UDim2.new(1, -124, 1, -44), pos = UDim2.fromOffset(118, 40) })
	Kit.list(info, "y", 2)
	Kit.label(info, animal.name, { textSize = 20, scaled = true, color = rColor, stroke = true, order = 1 })
	Kit.label(info, "📏 " .. Format.distance(result.distance or 0), { textSize = 17, align = "left", order = 2 })
	Kit.label(info, "🪙 +" .. Format.number(result.coins or 0), {
		textSize = 17,
		align = "left",
		order = 3,
		color = Theme.darken(C.coin, 0.25),
	})
	if (result.gems or 0) > 0 then
		Kit.label(info, "💎 +" .. Format.number(result.gems), {
			textSize = 17,
			align = "left",
			order = 4,
			color = Theme.darken(C.gem, 0.3),
		})
	end
	if (result.tokens or 0) > 0 then
		Kit.label(info, "🎉 +" .. Format.number(result.tokens), { textSize = 16, align = "left", order = 5 })
	end
	if type(result.luck) == "number" then
		Kit.label(info, "🍀 " .. Format.multiplier(result.luck) .. " Glück", {
			name = "Luck",
			textSize = 16,
			align = "left",
			order = 6,
			color = Theme.darken(C.green, 0.35),
		})
	end
	local note = ""
	if hatch.autoDeleted then
		note = "Automatisch gelöscht (+" .. Format.number(hatch.refund or 0) .. " 🪙)"
	elseif hatch.full then
		note = "Inventar voll! (+" .. Format.number(hatch.refund or 0) .. " 🪙)"
	elseif result.record then
		note = "🏆 NEUER REKORD!"
	end
	if note ~= "" then
		Kit.label(card, note, {
			name = "Note",
			size = UDim2.new(1, -12, 0, 26),
			pos = UDim2.new(0, 6, 1, -30),
			textSize = 16,
			scaled = true,
			color = if result.record and not hatch.full then C.orange else C.red,
			stroke = false,
		})
	end
	local scale = Kit.new("UIScale", { Scale = 0.6 }, card)
	Kit.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	Sound.reward(rarity.order)
	task.delay(5, function()
		if card.Parent then
			card:Destroy()
		end
	end)
	return card
end

------------------------------------------------------------------------------------------
-- Große Enthüllung (neue Art oder sehr seltener Fund): Vollbild mit Strahlen, Tier, Name,
-- Seltenheit, Einkommen, Glück, "NEU!" und Konfetti. Ein Tippen irgendwo überspringt sie.
------------------------------------------------------------------------------------------
export type RevealOpts = {
	animal: string,
	evo: number?,
	subtitle: string?,
	isNew: boolean?,
	luck: number?, -- Wurfglück
	income: number?, -- Münzen pro Sekunde auf einer Station
	duration: number?, -- schließt danach von selbst
}

local CONFETTI = {
	Color3.fromRGB(255, 90, 90),
	Color3.fromRGB(255, 210, 60),
	Color3.fromRGB(90, 230, 110),
	Color3.fromRGB(80, 180, 255),
	Color3.fromRGB(200, 110, 255),
	Color3.fromRGB(255, 140, 210),
}

local revealClose: (() -> ())? = nil
local revealCount = 0

function Notify.revealOpen(): boolean
	return revealClose ~= nil
end

function Notify.reveal(o: RevealOpts): (() -> ())?
	local animal = Animals.ById[o.animal]
	if not animal then
		return nil
	end
	if revealClose then
		revealClose()
	end
	revealCount += 1
	local rarity = Rarities.ById[animal.rarity]
	local color = Theme.hex(rarity.color)
	if math.max(color.R, color.G, color.B) < 0.4 then
		color = Color3.fromRGB(200, 120, 255) -- dunkle Seltenheiten leuchten violett
	end
	local evoDef = Progression.Evolution[(o.evo or 0) + 1]
	local title = animal.name
	if o.evo and o.evo > 0 and evoDef then
		title = evoDef.name .. " " .. title
	end
	local screen = Kit.new("TextButton", {
		Name = "Reveal",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		ZIndex = 60,
	}, Root.layer("Popups"))

	-- Lichtstrahlen in der Seltenheitsfarbe
	local rays = Kit.frame(screen, {
		name = "Rays",
		size = UDim2.fromOffset(980, 980),
		pos = UDim2.fromScale(0.5, 0.4),
		anchor = Vector2.new(0.5, 0.5),
		z = 61,
	})
	for i = 1, 12 do
		local ray = Kit.frame(rays, {
			name = "Ray",
			size = UDim2.fromOffset(64, 980),
			pos = UDim2.fromScale(0.5, 0.5),
			anchor = Vector2.new(0.5, 0.5),
			color = color,
			transparency = 0.8,
			z = 61,
		})
		ray.Rotation = i * 15
	end
	Kit.tween(rays, 9, { Rotation = 100 }, Enum.EasingStyle.Linear)

	-- Das Tier
	local vf = Kit.viewport(screen, nil, {
		name = "Model",
		size = UDim2.fromOffset(320, 320),
		pos = UDim2.fromScale(0.5, 0.4),
		anchor = Vector2.new(0.5, 0.5),
		z = 63,
	})
	Kit.setViewportModel(vf, AnimalModels.build(o.animal, o.evo or 0), 200)
	local pop = Kit.new("UIScale", { Scale = 0.3 }, vf)
	Kit.tween(pop, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)

	if o.isNew then
		local badge = Kit.label(screen, "NEU!", {
			name = "New",
			size = UDim2.fromOffset(130, 48),
			pos = UDim2.new(0.5, 150, 0.4, -140),
			anchor = Vector2.new(0.5, 0.5),
			textSize = 38,
			color = Color3.fromRGB(255, 228, 60),
			stroke = Color3.fromRGB(200, 40, 40),
			z = 65,
		})
		badge.Rotation = 14
		local bs = Kit.new("UIScale", { Scale = 2 }, badge)
		Kit.tween(bs, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	end

	-- Texte unter dem Tier
	local info = Kit.frame(screen, {
		name = "Info",
		size = UDim2.fromOffset(640, 170),
		pos = UDim2.new(0.5, 0, 0.4, 160),
		anchor = Vector2.new(0.5, 0),
		z = 64,
	})
	Kit.list(info, "y", 2, Enum.HorizontalAlignment.Center)
	Kit.label(info, title, {
		name = "Name",
		size = UDim2.new(1, 0, 0, 56),
		textSize = 52,
		scaled = true,
		color = C.white,
		stroke = true,
		order = 1,
		z = 64,
	})
	Kit.label(info, Format.upper(rarity.name), {
		name = "Rarity",
		size = UDim2.new(1, 0, 0, 34),
		textSize = 30,
		color = color,
		stroke = true,
		order = 2,
		z = 64,
	})
	local parts = {}
	if o.income and o.income > 0 then
		table.insert(parts, "🪙 " .. Format.number(o.income) .. "/s")
	end
	if o.luck then
		table.insert(parts, "🍀 " .. Format.multiplier(o.luck) .. " Glück")
	end
	if #parts > 0 then
		Kit.label(info, table.concat(parts, "   •   "), {
			name = "Stats",
			size = UDim2.new(1, 0, 0, 30),
			textSize = 26,
			color = C.white,
			stroke = true,
			order = 3,
			z = 64,
		})
	end
	if o.subtitle then
		Kit.label(info, o.subtitle, {
			name = "Subtitle",
			size = UDim2.new(1, 0, 0, 26),
			textSize = 20,
			color = Theme.lighten(color, 0.4),
			stroke = true,
			order = 4,
			z = 64,
		})
	end
	Kit.label(screen, "Zum Überspringen tippen", {
		name = "Skip",
		size = UDim2.new(1, 0, 0, 26),
		pos = UDim2.new(0, 0, 1, -42),
		textSize = 20,
		color = C.white,
		stroke = true,
		z = 64,
	})

	-- Konfetti
	local rng = Random.new(revealCount * 7919)
	local pieces = if rarity.order >= 5 or o.isNew then 36 else 18
	for i = 1, pieces do
		local x = rng:NextNumber(0.02, 0.98)
		local c = Kit.frame(screen, {
			name = "Confetti",
			size = UDim2.fromOffset(rng:NextInteger(8, 14), rng:NextInteger(14, 22)),
			pos = UDim2.new(x, 0, 0, -30 - rng:NextInteger(0, 160)),
			color = CONFETTI[(i % #CONFETTI) + 1],
			z = 62,
		})
		c.Rotation = rng:NextInteger(0, 180)
		Kit.tween(c, rng:NextNumber(2.2, 3.6), {
			Position = UDim2.new(x + rng:NextNumber(-0.08, 0.08), 0, 1, 40),
			Rotation = c.Rotation + rng:NextInteger(180, 720),
		}, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
	end

	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		closers[close] = nil
		if revealClose == close then
			revealClose = nil
		end
		if screen.Parent then
			screen:Destroy()
		end
	end
	closers[close] = true
	revealClose = close
	screen.MouseButton1Click:Connect(close)
	Sound.jingle({ 0, 4, 7, 12 }, 0.07, 0.45)
	task.delay(o.duration or 4.5, close)
	return close
end

-- Große Enthüllung für sehr seltene Funde und Entwicklungen
function Notify.bigReveal(animalId: string, evo: number?, subtitle: string?)
	Notify.reveal({ animal = animalId, evo = evo, subtitle = subtitle, duration = 6 })
end

function Notify.levelUp(level: number, gems: number?)
	Notify.announce(
		string.format("⭐ Level %d erreicht!%s", level, if gems and gems > 0 then "  +" .. gems .. " 💎" else ""),
		"#7CFF6B"
	)
	Sound.jingle({ 0, 4, 7, 12 }, 0.1, 0.5)
end

return Notify
