--!nocheck
-- UI-Vorschau: Baut die echte Oberfläche headless (Client-Harness) mit Beispieldaten auf und
-- schreibt den Baum aller ScreenGuis als JSON. tools/preview/ui.html rendert ihn im Browser.
--
--   lune run tests/run.luau --script tools/preview/ui-export.luau <out.json> <BxH> [touch|mouse] [menü] [reiter]
--
-- BxH ist die Bildschirmgröße in Punkten (Handy quer z. B. 844x390, PC 1920x1080).

ClientHarness.install()
local H = ClientHarness

local out = ARGS[1] or "/tmp/ui.json"
local w, h = string.match(ARGS[2] or "1280x720", "^(%d+)x(%d+)$")
w, h = tonumber(w) or 1280, tonumber(h) or 720
local touch = ARGS[3] == "touch"
local panel = ARGS[4]
if panel == "-" or panel == "" then
	panel = nil
end
local tab = ARGS[5]

H.inputState.touch = touch

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Shared = game:GetService("ReplicatedStorage").Shared
local DataSchema = require(Shared.Logic.DataSchema)
local Animals = require(Shared.Config.Animals)
local Net = require(Client.Core.Net)
local State = require(Client.Core.State)

Net.setTransport(function(action)
	if action == "IslandList" then
		return { ok = true, data = {} }
	end
	return { ok = true }
end)

-- Beispielspieler mitten im Spiel: einige Tiere jeder Seltenheit, Eier, Fortschritt
local function sampleProfile()
	local p = DataSchema.default()
	p.coins = 48_250_000
	p.gems = 1240
	p.rebirthPoints = 12
	p.level = 37
	p.xp = 0
	p.eggs = { egg_kokos = 14, egg_muschel = 3 }
	p.worlds.unlocked.frozen = true
	p.worlds.unlocked.jungle = true
	p.stats.bestDistance = 1812.5
	p.stats.throws = 2140
	p.boosts.inventory = { coins = 2 }
	local n = 0
	local byRarity = {}
	for _, a in ipairs(Animals.List) do
		byRarity[a.rarity] = (byRarity[a.rarity] or 0) + 1
		if byRarity[a.rarity] <= 3 and n < 18 then
			n += 1
			p.pets["p" .. n] = { id = a.id, evo = n % 3, locked = n == 2, equipped = n <= 4 }
		end
	end
	-- Lexikon: gefundene Arten (inkl. aller Tiere im Inventar), erste Tropen-Stufe schon abgeholt
	for _, pet in pairs(p.pets) do
		p.discovered[pet.id] = true
	end
	for i, a in ipairs(Animals.List) do
		if a.world == "tropical" and i % 2 == 0 then
			p.discovered[a.id] = true
		end
	end
	p.collection = { tropical = 1 }
	p.badges = { welcome = true, firstThrow = true, kilometer = true }
	p.catapults.levels = { [p.catapults.equipped] = { power = 14, reload = 8, luck = 9, coins = 6 } }
	return p
end

local App = require(Client.Core.App)
App.start()
Net.dispatch("DataFull", sampleProfile())
State.applySession({
	plot = 1,
	serverTime = os.time(),
	daily = { available = true, day = 3, wait = 0 },
	event = { id = "ozeanfest", endsAt = os.time() + 3600 },
})

-- Bildschirmgröße wie Root.computeScale (das Harness kennt keine ViewportSize)
local Root = require(Client.UI.Root)
local s = math.min(w / 1280, h / 720)
if touch then
	s *= 1.12
end
s = math.clamp(s, 0.45, 1.6)
Root.scale = s
Root.size = Vector2.new(w / s, h / s)
for _, gui in ipairs(H.playerGui:GetChildren()) do
	local c = gui:FindFirstChild("Container")
	if c then
		c.Size = UDim2.fromOffset(w / s, h / s)
		local us = c:FindFirstChildOfClass("UIScale")
		if us then
			us.Scale = s
		end
	end
end
Root.changed:Fire()

for _ = 1, 40 do
	H.step(1 / 20)
end
if panel == "throw" then
	-- Wurf-Panel am Katapult
	local HUD = require(Client.UI.HUD)
	HUD.throw.setVisible(true)
	HUD.throw.setState("idle")
	HUD.throw.setMeter(0.62)
	HUD.throw.setPrediction(812)
	HUD.throw.setLuck(2.4)
	panel = nil
elseif panel == "reveal" then
	-- Enthüllung eines seltenen Fundes, dazu eine Ansage und eine Meldung
	local Notify = require(Client.UI.Notify)
	local pick = Animals.List[1].id
	for _, a in ipairs(Animals.List) do
		if a.rarity == (tab or "legendary") then
			pick = a.id
			break
		end
	end
	Notify.reveal({ animal = pick, isNew = true, luck = 12.5, income = 1234, subtitle = "aus dem Kokos-Ei" })
	Notify.announce("Tester hat einen Narwal (Legendär) bei 1,2 km geschlüpft!", "#FFC83D", "legendary")
	Notify.toast("🏠 3 Tiere platziert", "success")
	for _ = 1, 12 do
		H.step(1 / 20)
	end
	panel = nil
elseif panel == "more" then
	require(Client.UI.HUD).setMoreOpen(true)
	panel = nil
end
if panel then
	local Panels = require(Client.UI.Panels)
	Panels.open(panel, if tab then { tab = tab } else nil)
	for _ = 1, 30 do
		H.step(1 / 20)
	end
end

------------------------------------------------------------------------------------------
-- Serialisieren
------------------------------------------------------------------------------------------
local function get(inst, prop)
	local ok, v = pcall(function()
		return inst[prop]
	end)
	return if ok then v else nil
end

local function color(c)
	if typeof(c) ~= "Color3" then
		return nil
	end
	return { math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5) }
end

local function udim2(u)
	if typeof(u) ~= "UDim2" then
		return nil
	end
	return { u.X.Scale, u.X.Offset, u.Y.Scale, u.Y.Offset }
end

local function udim(u)
	if typeof(u) ~= "UDim" then
		return nil
	end
	return { u.Scale, u.Offset }
end

local function v2(v)
	if typeof(v) ~= "Vector2" then
		return nil
	end
	return { v.X, v.Y }
end

local function enumName(e)
	return if typeof(e) == "EnumItem" then e.Name else nil
end

local function seq(sq)
	if typeof(sq) == "ColorSequence" then
		local k = {}
		for _, kp in ipairs(sq.Keypoints) do
			table.insert(k, { kp.Time, color(kp.Value) })
		end
		return k
	elseif typeof(sq) == "NumberSequence" then
		local k = {}
		for _, kp in ipairs(sq.Keypoints) do
			table.insert(k, { kp.Time, kp.Value })
		end
		return k
	end
	return nil
end

local GUI = {
	Frame = true,
	TextLabel = true,
	TextButton = true,
	TextBox = true,
	ImageLabel = true,
	ImageButton = true,
	ScrollingFrame = true,
	ViewportFrame = true,
	CanvasGroup = true,
}

local function serialize(inst)
	local cls = inst.ClassName
	local node = { class = cls, name = inst.Name }
	if GUI[cls] then
		node.visible = get(inst, "Visible")
		node.size = udim2(get(inst, "Size"))
		node.pos = udim2(get(inst, "Position"))
		node.anchor = v2(get(inst, "AnchorPoint"))
		node.rot = get(inst, "Rotation")
		node.z = get(inst, "ZIndex")
		node.order = get(inst, "LayoutOrder")
		node.bg = color(get(inst, "BackgroundColor3"))
		node.bgT = get(inst, "BackgroundTransparency")
		node.clip = get(inst, "ClipsDescendants")
		node.auto = enumName(get(inst, "AutomaticSize"))
		if cls == "TextLabel" or cls == "TextButton" or cls == "TextBox" then
			node.text = get(inst, "Text")
			node.textColor = color(get(inst, "TextColor3"))
			node.textT = get(inst, "TextTransparency")
			node.textSize = get(inst, "TextSize")
			node.scaled = get(inst, "TextScaled")
			node.wrapped = get(inst, "TextWrapped")
			node.rich = get(inst, "RichText")
			node.xa = enumName(get(inst, "TextXAlignment"))
			node.ya = enumName(get(inst, "TextYAlignment"))
			node.strokeColor = color(get(inst, "TextStrokeColor3"))
			node.strokeT = get(inst, "TextStrokeTransparency")
			local font = get(inst, "Font")
			node.font = enumName(font)
			local face = get(inst, "FontFace")
			if typeof(face) == "Font" then
				node.family = face.Family
				node.weight = enumName(face.Weight)
			end
		end
		if cls == "ImageLabel" or cls == "ImageButton" then
			node.image = get(inst, "Image")
			node.imageColor = color(get(inst, "ImageColor3"))
			node.imageT = get(inst, "ImageTransparency")
		end
		if cls == "ScrollingFrame" then
			node.canvas = udim2(get(inst, "CanvasSize"))
		end
		if cls == "CanvasGroup" then
			node.groupT = get(inst, "GroupTransparency")
		end
	elseif cls == "UICorner" then
		node.radius = udim(get(inst, "CornerRadius"))
	elseif cls == "UIStroke" then
		node.color = color(get(inst, "Color"))
		node.thickness = get(inst, "Thickness")
		node.t = get(inst, "Transparency")
		node.mode = enumName(get(inst, "ApplyStrokeMode"))
		node.enabled = get(inst, "Enabled")
	elseif cls == "UIGradient" then
		node.color = seq(get(inst, "Color"))
		node.transparency = seq(get(inst, "Transparency"))
		node.rotation = get(inst, "Rotation")
		node.offset = v2(get(inst, "Offset"))
		node.enabled = get(inst, "Enabled")
	elseif cls == "UIPadding" then
		node.l = udim(get(inst, "PaddingLeft"))
		node.r = udim(get(inst, "PaddingRight"))
		node.t = udim(get(inst, "PaddingTop"))
		node.b = udim(get(inst, "PaddingBottom"))
	elseif cls == "UIListLayout" then
		node.dir = enumName(get(inst, "FillDirection"))
		node.padding = udim(get(inst, "Padding"))
		node.ha = enumName(get(inst, "HorizontalAlignment"))
		node.va = enumName(get(inst, "VerticalAlignment"))
		node.sort = enumName(get(inst, "SortOrder"))
		node.wraps = get(inst, "Wraps")
	elseif cls == "UIGridLayout" then
		node.cell = udim2(get(inst, "CellSize"))
		node.cellPad = udim2(get(inst, "CellPadding"))
		node.dir = enumName(get(inst, "FillDirection"))
		node.ha = enumName(get(inst, "HorizontalAlignment"))
		node.va = enumName(get(inst, "VerticalAlignment"))
		node.sort = enumName(get(inst, "SortOrder"))
	elseif cls == "UIScale" then
		node.scale = get(inst, "Scale")
	elseif cls == "UIAspectRatioConstraint" then
		node.ratio = get(inst, "AspectRatio")
		node.axis = enumName(get(inst, "DominantAxis"))
		node.atype = enumName(get(inst, "AspectType"))
	elseif cls == "UISizeConstraint" then
		node.min = v2(get(inst, "MinSize"))
		node.max = v2(get(inst, "MaxSize"))
	elseif cls == "UITextSizeConstraint" then
		node.maxText = get(inst, "MaxTextSize")
		node.minText = get(inst, "MinTextSize")
	elseif cls == "ScreenGui" then
		node.order = get(inst, "DisplayOrder")
		node.enabled = get(inst, "Enabled")
	else
		return nil
	end
	local kids = {}
	for _, c in ipairs(inst:GetChildren()) do
		local k = serialize(c)
		if k then
			table.insert(kids, k)
		end
	end
	if #kids > 0 then
		node.children = kids
	end
	return node
end

local guis = {}
for _, g in ipairs(H.playerGui:GetChildren()) do
	if g:IsA("ScreenGui") then
		table.insert(guis, serialize(g))
	end
end
table.sort(guis, function(a, b)
	return (a.order or 0) < (b.order or 0)
end)
writeFile(out, jsonEncode({ width = w, height = h, scale = s, touch = touch, panel = panel, guis = guis }))
print(string.format("UI: %dx%d, Skalierung %.2f, Menü %s -> %s", w, h, s, panel or "–", out))
