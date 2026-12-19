--!strict
-- Tierlexikon: alle Arten jeder Welt – gefundene in Farbe, unbekannte als Schattenriss mit
-- Seltenheit als Hinweis. Pro Welt gibt es Sammelstufen mit Gems und für eine komplette Welt
-- dauerhaft mehr Münzen (abgeholt und geprüft auf dem Server, siehe PetActions.claimCollection).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rarities = require(Shared.Config.Rarities)
local Worlds = require(Shared.Config.Worlds)
local Format = require(Shared.Logic.Format)
local Formulas = require(Shared.Logic.Formulas)
local Collection = require(Shared.Logic.Collection)
local AnimalModels = require(Shared.Visual.AnimalModels)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Root = require(UI.Root)
local Fx = require(UI.Fx)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)
local Sound = require(Core.Sound)

local C = Theme.Colors
local VIOLET = Theme.hex("#8B5CF6")
local BAR_WIDTH = 560

local IndexPanel = {}

-- Reiter: alle Welten (auch gesperrte – das macht neugierig) und die Event-Tiere
function IndexPanel.tabs(profile: any): { { id: string, label: string } }
	local items = {}
	for _, w in ipairs(Worlds.List) do
		local found, total = Collection.found(profile, w.id)
		table.insert(items, { id = w.id, label = string.format("%s %d/%d", w.icon, found, total) })
	end
	local found, total = Collection.found(profile, "event")
	table.insert(items, { id = "event", label = string.format("🎉 %d/%d", found, total) })
	return items
end

-- Text und Zustand des Abhol-Knopfs
function IndexPanel.claimInfo(st: Collection.Status): (string, boolean)
	if not st.nextTier then
		return "✅ Welt komplett!", false
	end
	local gems = Collection.reward(st.world, st.nextTier :: number)
	if st.claimable then
		return string.format("🎁 Abholen: +%d 💎", gems), true
	end
	local missing = (st.nextNeed or st.total) - st.found
	return string.format("Noch %d %s bis +%d 💎", missing, if missing == 1 then "Art" else "Arten", gems), false
end

function IndexPanel.def()
	return {
		id = "index",
		title = "Tierlexikon",
		icon = "📖",
		color = VIOLET,
		size = Vector2.new(920, 560),
		build = function(body: Frame)
			local tab = "tropical"
			local visible = false
			local refreshGrid: () -> ()
			local tabsFrame = Kit.frame(body, { name = "TabHolder", size = UDim2.new(1, 0, 0, 42) })
			local tabs: Kit.Tabs? = nil

			-- Kopf mit Fortschritt und Belohnungen ----------------------------------------
			local head = Kit.card(body, {
				name = "Progress",
				size = UDim2.new(1, 0, 0, 104),
				pos = UDim2.fromOffset(0, 52),
			})
			Kit.gradient(head, Color3.new(1, 1, 1), Theme.lighten(VIOLET, 0.82))
			local title = Kit.label(head, "", {
				name = "WorldName",
				size = UDim2.fromOffset(400, 30),
				pos = UDim2.fromOffset(16, 6),
				align = "left",
				textSize = 24,
				scaled = true,
				color = C.ink,
			})
			local countLabel = Kit.label(head, "", {
				name = "Count",
				size = UDim2.fromOffset(400, 22),
				pos = UDim2.fromOffset(16, 36),
				align = "left",
				textSize = 16,
				font = Theme.FontBody,
				color = C.inkSoft,
			})
			local bar = Kit.progress(head, {
				name = "Bar",
				size = UDim2.fromOffset(BAR_WIDTH, 24),
				pos = UDim2.fromOffset(16, 68),
			}, VIOLET)
			local markers: { TextLabel } = {}
			for tier, t in ipairs(Collection.Tiers) do
				local m = Kit.label(bar, "", {
					name = "Tier" .. tier,
					size = UDim2.fromOffset(66, 28),
					pos = UDim2.new(t.share, 0, 0.5, 0),
					anchor = Vector2.new(if t.share >= 1 then 1 else 0.5, 0.5),
					textSize = 15,
					color = C.white,
					stroke = true,
					z = 4,
				})
				m.BackgroundTransparency = 0
				Kit.corner(m, 14)
				Kit.stroke(m, C.outline, 2)
				markers[tier] = m
			end
			local bonusLabel = Kit.label(head, "", {
				name = "Bonus",
				size = UDim2.fromOffset(276, 22),
				pos = UDim2.new(1, -16, 0, 6),
				anchor = Vector2.new(1, 0),
				textSize = 15,
				font = Theme.FontBody,
				color = Theme.darken(VIOLET, 0.25),
			})
			local claimButton: TextButton
			local stopPulse: (() -> ())? = nil
			claimButton = Kit.button(head, "", {
				name = "Claim",
				size = UDim2.fromOffset(276, 58),
				pos = UDim2.new(1, -16, 1, -10),
				anchor = Vector2.new(1, 1),
				color = C.green,
				textSize = 20,
				onClick = function()
					local worldId = tab
					local ok, data = Net.callOnce("ClaimCollection", worldId)
					if ok and type(data) == "table" then
						Sound.jingle({ 0, 4, 7, 12, 16 }, 0.08, 0.5)
						Fx.burst(claimButton, C.gem, 14)
						local gemsTarget = Fx.targets.gems
						if gemsTarget then
							Fx.fly("💎", claimButton, gemsTarget, 8)
						end
						if (data.coinBonus or 0) > 0 then
							Notify.announce(
								string.format(
									"📖 %s komplett! Dauerhaft +%d %% Münzen",
									(Worlds.ById[worldId] :: any).name,
									math.floor(data.coinBonus * 100 + 0.5)
								),
								"#8B5CF6"
							)
							Fx.confetti(Root.layer("Toasts"), 40, 40)
						end
					end
				end,
			})

			-- Raster der Arten ---------------------------------------------------------------
			local grid = Kit.scroll(body, {
				name = "Grid",
				size = UDim2.new(1, 0, 1, -166),
				pos = UDim2.fromOffset(0, 166),
			})
			Kit.padding(grid, 4)
			Kit.grid(grid, Vector2.new(138, 142), 8)

			local function card(a: any, order: number)
				local r = Rarities.ById[a.rarity]
				local rc = Theme.hex(r.color)
				local known = Collection.isDiscovered(State.data, a.id)
				local b = Kit.new("TextButton", {
					Name = "Animal_" .. a.id,
					Text = "",
					AutoButtonColor = false,
					BackgroundColor3 = if known then Theme.lighten(rc, 0.72) else C.cardLocked,
					LayoutOrder = order,
				}, grid)
				Kit.corner(b, 14)
				Kit.stroke(b, if known then Theme.darken(rc, 0.1) else Theme.darken(C.cardLocked, 0.25), 3)
				if known then
					Kit.gradient(b, Color3.new(1, 1, 1), Theme.lighten(rc, 0.25))
					Kit.shine(b, 6, 0.28, 8)
				end
				local vf = Kit.viewport(b, nil, { size = UDim2.new(1, -8, 0, 88), pos = UDim2.fromOffset(4, 4) })
				Kit.setViewportModel(vf, AnimalModels.build(a.id, 0), 205)
				if not known then
					-- Schattenriss: Form ist zu erkennen, Farben nicht
					vf.ImageColor3 = Color3.fromRGB(58, 46, 40)
					Kit.label(b, "?", {
						name = "Unknown",
						size = UDim2.new(1, 0, 0, 88),
						pos = UDim2.fromOffset(0, 4),
						textSize = 46,
						color = C.white,
						stroke = true,
						z = 3,
					})
				end
				Kit.label(b, if known then a.name else "???", {
					name = "Name",
					size = UDim2.new(1, -8, 0, 20),
					pos = UDim2.fromOffset(4, 94),
					textSize = 15,
					scaled = true,
					color = if known then Theme.darken(rc, 0.45) else C.inkSoft,
				})
				Kit.label(b, r.name, {
					name = "Rarity",
					size = UDim2.new(1, -8, 0, 18),
					pos = UDim2.fromOffset(4, 116),
					textSize = 13,
					font = Theme.FontBody,
					color = Theme.darken(rc, 0.4),
				})
				Kit.onClick(b, function()
					if known then
						Notify.toast(
							string.format(
								"%s • %s • 🪙 %s/s auf einer Station • 💪 +%s %%",
								a.name,
								r.name,
								Format.number(Formulas.petIncome(a.income, 0, 1)),
								Format.number(a.power)
							),
							"info"
						)
					else
						Notify.toast(
							string.format("Noch nicht entdeckt (%s). Wirf weiter, um es zu finden!", r.name),
							"info"
						)
					end
				end)
			end

			local function paintHead()
				local d = State.data
				if tab == "event" then
					local found, total = Collection.found(d, "event")
					title.Text = "🎉 Event-Tiere"
					countLabel.Text = string.format("%d / %d Arten gefunden", found, total)
					Kit.setProgress(bar, found / math.max(1, total), "")
					for _, m in ipairs(markers) do
						m.Visible = false
					end
					bonusLabel.Text = "Nur während Events erhältlich"
					claimButton.Visible = false
					return
				end
				local w = Worlds.ById[tab]
				local st = Collection.status(d, tab)
				title.Text = w.icon .. " " .. w.name
				countLabel.Text = string.format("%d / %d Arten gefunden", st.found, st.total)
				Kit.setProgress(bar, st.found / math.max(1, st.total), "")
				for tier, m in ipairs(markers) do
					m.Visible = true
					local gems = Collection.reward(tab, tier)
					if tier <= st.claimed then
						m.Text = "✓"
						m.BackgroundColor3 = C.green
					elseif tier <= st.reached then
						m.Text = "🎁 " .. gems
						m.BackgroundColor3 = C.yellow
					else
						m.Text = "💎 " .. gems
						m.BackgroundColor3 = C.gray
					end
				end
				local total = Collection.bonus(d)
				bonusLabel.Text = if total > 0
					then string.format("Sammelbonus: +%d %% 🪙", math.floor(total * 100 + 0.5))
					else "Welt komplett: +5 % 🪙 für immer"
				local text, enabled = IndexPanel.claimInfo(st)
				claimButton.Visible = true
				claimButton.Text = text
				Kit.setColor(claimButton, C.green)
				Kit.setEnabled(claimButton, enabled)
				if not st.nextTier then
					claimButton.BackgroundColor3 = C.yellow -- komplett: golden statt grau
				end
				if stopPulse then
					stopPulse()
					stopPulse = nil
				end
				if enabled then
					stopPulse = Fx.pulse(claimButton, 0.05)
				end
			end

			local function buildTabs()
				if tabs then
					tabs.frame:Destroy()
				end
				tabs = Kit.tabs(tabsFrame, IndexPanel.tabs(State.data), function(id)
					tab = id
					refreshGrid()
				end, { size = UDim2.fromOffset(880, 40) })
				local t = tabs :: Kit.Tabs
				-- Abholbare Welten bekommen ein Abzeichen am Reiter
				for _, w in ipairs(Worlds.List) do
					local b = t.buttons[w.id]
					if b then
						local badge = Kit.badge(b, "🎁")
						badge.Visible = Collection.status(State.data, w.id).claimable
					end
				end
				t.select(tab)
			end

			refreshGrid = function()
				Kit.clear(grid)
				for i, a in ipairs(Collection.animalsOf(tab)) do
					card(a, i)
				end
				paintHead()
			end

			local function pickTab(args: any?)
				local wanted = if type(args) == "table" then args.world or args.tab else nil
				if type(wanted) == "string" and (wanted == "event" or Worlds.ById[wanted]) then
					tab = wanted
					return
				end
				-- sonst: zuerst eine Welt mit abholbarer Belohnung, dann die aktuelle Welt
				for _, w in ipairs(Worlds.List) do
					if Collection.status(State.data, w.id).claimable then
						tab = w.id
						return
					end
				end
				local current = State.data.worlds and State.data.worlds.current
				if type(current) == "string" and Worlds.ById[current] then
					tab = current
				end
			end

			return {
				onOpen = function(args: any?)
					pickTab(args)
					if visible and tabs then
						(tabs :: Kit.Tabs).select(tab) -- schon offen: nur Reiter wechseln
					end
				end,
				refresh = function(_args: any?)
					visible = true
					buildTabs()
				end,
				onClose = function()
					visible = false
					if stopPulse then
						stopPulse()
						stopPulse = nil
					end
				end,
				watch = { "discovered", "collection" },
			}
		end,
	}
end

return IndexPanel
