--!strict
-- Abzeichen: die Roblox-Abzeichen des Spiels mit Fortschritt. Vergeben werden sie auf dem Server
-- (BadgeAwardService), sobald die Bedingung erfüllt ist; danach stehen sie auch im Roblox-Profil.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Badges = require(Shared.Config.Badges)
local BadgeRules = require(Shared.Logic.BadgeRules)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Root = require(UI.Root)
local Fx = require(UI.Fx)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Sound = require(Core.Sound)

local C = Theme.Colors
local GOLD = Theme.hex("#E8A317")

local BadgesPanel = {}

-- Erhaltene und alle Abzeichen
function BadgesPanel.count(profile: any): (number, number)
	local n = 0
	for _, b in ipairs(Badges.List) do
		if BadgeRules.owned(profile, b.key) then
			n += 1
		end
	end
	return n, #Badges.List
end

-- Feier, wenn Roblox ein neues Abzeichen vergeben hat (Push "Badge" vom Server)
function BadgesPanel.celebrate(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local b = Badges.ByKey[payload.key]
	if not b then
		return
	end
	Sound.jingle({ 0, 4, 7, 12, 16 }, 0.1, 0.4)
	Notify.announce("🏅 Abzeichen erhalten: " .. b.name .. "!", b.color)
	Fx.confetti(Root.layer("Toasts"), 36, 40)
end

-- Wohin es für den nächsten Schritt geht (ohne Fenster: zurück zum Katapult)
BadgesPanel.Goto = {
	joined = { text = "🎯 Los geht's!", panel = nil }, -- erfüllt, sobald man da ist
	throws = { text = "🎯 Jetzt werfen!", panel = nil },
	distance = { text = "🏹 Zur Werkstatt", panel = "upgrades" },
	rarity = { text = "🥚 Zu den Eiern", panel = "eggs" },
	species = { text = "📖 Zum Lexikon", panel = "index" },
	rebirths = { text = "🔄 Zum Rebirth", panel = "rebirth" },
} :: { [string]: { text: string, panel: string? } }

type Row = { row: Frame, bar: Frame, go: TextButton, done: TextLabel, medal: Frame, art: GuiObject }

function BadgesPanel.def()
	return {
		id = "badges",
		title = "Abzeichen",
		icon = "🏅",
		color = GOLD,
		size = Vector2.new(780, 560),
		build = function(body: Frame)
			local summary = Kit.label(body, "", {
				name = "Summary",
				size = UDim2.new(1, 0, 0, 30),
				align = "left",
				textSize = 22,
				color = C.ink,
			})
			Kit.label(body, "Erhaltene Abzeichen erscheinen auch in deinem Roblox-Profil.", {
				name = "Hint",
				size = UDim2.new(1, 0, 0, 20),
				pos = UDim2.fromOffset(0, 32),
				align = "left",
				textSize = 15,
				font = Theme.FontBody,
				color = C.inkSoft,
			})
			local list = Kit.scroll(body, {
				name = "List",
				size = UDim2.new(1, 0, 1, -62),
				pos = UDim2.fromOffset(0, 62),
			})
			Kit.list(list, "y", 10, Enum.HorizontalAlignment.Center)
			Kit.padding(list, 4)

			local rows: { [string]: Row } = {}
			for i, b in ipairs(Badges.List) do
				local color = Theme.hex(b.color)
				local row = Kit.card(list, {
					name = "Badge_" .. b.key,
					size = UDim2.new(1, -14, 0, 100),
					order = i,
				})
				-- Symbol: das Roblox-Bild des Abzeichens, sonst Emoji im farbigen Kreis
				local medal = Kit.frame(row, {
					name = "Medal",
					size = UDim2.fromOffset(80, 80),
					pos = UDim2.new(0, 10, 0.5, 0),
					anchor = Vector2.new(0, 0.5),
					color = color,
				})
				Kit.round(medal)
				Kit.stroke(medal, C.outline, 3)
				local art: GuiObject
				if b.image > 0 then
					local img = Kit.new("ImageLabel", {
						Name = "Art",
						Size = UDim2.fromScale(1, 1),
						BackgroundTransparency = 1,
						Image = "rbxassetid://" .. b.image,
						ScaleType = Enum.ScaleType.Crop,
					}, medal)
					Kit.round(img)
					art = img
				else
					art = Kit.label(medal, b.icon, { name = "Art", size = UDim2.fromScale(1, 1), textSize = 42 })
				end
				Kit.label(row, b.name, {
					name = "Name",
					size = UDim2.new(1, -350, 0, 30),
					pos = UDim2.fromOffset(104, 12),
					align = "left",
					textSize = 22,
					color = C.ink,
				})
				Kit.label(row, b.description, {
					name = "Description",
					size = UDim2.new(1, -350, 0, 46),
					pos = UDim2.fromOffset(104, 44),
					align = "left",
					valign = "top",
					textSize = 15,
					font = Theme.FontBody,
					color = C.inkSoft,
					wrap = true,
				})
				local bar = Kit.progress(row, {
					name = "Bar",
					size = UDim2.fromOffset(224, 28),
					pos = UDim2.new(1, -14, 0, 14),
					anchor = Vector2.new(1, 0),
				}, color)
				local target = BadgesPanel.Goto[b.rule.kind]
				local go = Kit.button(row, target.text, {
					name = "Go",
					size = UDim2.fromOffset(224, 40),
					pos = UDim2.new(1, -14, 1, -12),
					anchor = Vector2.new(1, 1),
					color = color,
					textSize = 17,
					onClick = function()
						local Panels = require(UI.Panels) :: any
						if target.panel then
							Panels.open(target.panel)
						else
							Panels.close()
						end
					end,
				})
				local done = Kit.label(row, "✅ Erhalten", {
					name = "Done",
					size = UDim2.fromOffset(224, 36),
					pos = UDim2.new(1, -14, 0.5, 0),
					anchor = Vector2.new(1, 0.5),
					textSize = 22,
					color = Theme.darken(C.green, 0.15),
				})
				rows[b.key] = { row = row, bar = bar, go = go, done = done, medal = medal, art = art }
			end

			local function refresh(_args: any?)
				local d = State.data
				if not d then
					return
				end
				local have, total = BadgesPanel.count(d)
				summary.Text = string.format("🏅 %d von %d Abzeichen", have, total)
				for _, b in ipairs(Badges.List) do
					local r = rows[b.key]
					local owned = BadgeRules.owned(d, b.key)
					local met = BadgeRules.met(b, d)
					r.done.Visible = owned
					r.bar.Visible = not owned
					r.go.Visible = not owned and not met
					-- ohne Knopf darunter steht der Balken mittig
					r.bar.Position = if r.go.Visible then UDim2.new(1, -14, 0, 14) else UDim2.new(1, -14, 0.5, -14)
					if not owned then
						local text = if met then "⏳ Wird vergeben …" else BadgeRules.progressText(b, d)
						Kit.setProgress(r.bar, BadgeRules.fraction(b, d), text)
					end
					-- noch nicht erhalten: Symbol blasser
					r.medal.BackgroundTransparency = if owned then 0 else 0.45
					if r.art:IsA("ImageLabel") then
						(r.art :: ImageLabel).ImageTransparency = if owned then 0 else 0.5
					elseif r.art:IsA("TextLabel") then
						(r.art :: TextLabel).TextTransparency = if owned then 0 else 0.45
					end
				end
			end

			return { refresh = refresh, watch = { "stats", "discovered", "rebirths", "badges" } }
		end,
	}
end

return BadgesPanel
