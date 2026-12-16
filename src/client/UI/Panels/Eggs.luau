--!strict
-- Ei-Shop: Eier der freigeschalteten Welten und des aktiven Events kaufen, eigene Eier zum
-- Werfen auswählen und die Schlüpf-Chancen (mit aktuellem Glück) ansehen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Eggs = require(Shared.Config.Eggs)
local Animals = require(Shared.Config.Animals)
local Rarities = require(Shared.Config.Rarities)
local Worlds = require(Shared.Config.Worlds)
local Format = require(Shared.Logic.Format)
local Stats = require(Shared.Logic.Stats)
local EggModels = require(Shared.Visual.EggModels)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors

local EggsPanel = {}

-- Gleiche Formel wie EggActions.chances auf dem Server (wird in den Tests verglichen)
function EggsPanel.chances(egg: any, luck: number): { { animal: string, percent: number } }
	local total = 0
	local weights = {}
	for _, entry in ipairs(egg.pool) do
		local a = Animals.ById[entry.animal]
		local r = Rarities.ById[a.rarity]
		local w = entry.chance * math.max(1, luck) ^ r.luckScale
		table.insert(weights, { animal = entry.animal, w = w })
		total += w
	end
	local out = {}
	for _, e in ipairs(weights) do
		table.insert(out, { animal = e.animal, percent = e.w / total * 100 })
	end
	return out
end

local function priceText(egg: any): string
	if egg.currency == "free" then
		return "Kostenlos"
	elseif egg.currency == "tokens" then
		local State_ = State.activeEvent()
		return Format.number(egg.price) .. " " .. (State_ and State_.tokenIcon or "🎉")
	end
	return Format.number(egg.price) .. " 🪙"
end

local function canAfford(egg: any, count: number): boolean
	local d = State.data
	if egg.currency == "coins" then
		return d.coins >= egg.price * count
	elseif egg.currency == "tokens" then
		return State.tokens() >= egg.price * count
	end
	return false
end

function EggsPanel.def()
	return {
		id = "eggs",
		title = "Ei-Shop",
		icon = "🥚",
		color = C.orange,
		size = Vector2.new(920, 560),
		build = function(body: Frame)
			local tab = "tropical"
			local selected: string? = nil
			local tabsFrame = Kit.frame(body, { name = "TabHolder", size = UDim2.new(1, 0, 0, 42) })
			local tabs: any = nil
			local grid = Kit.scroll(body, {
				name = "Grid",
				size = UDim2.new(1, -330, 1, -52),
				pos = UDim2.fromOffset(0, 52),
			})
			Kit.padding(grid, 4)
			Kit.grid(grid, Vector2.new(168, 232), 10)
			local detail = Kit.card(body, {
				name = "Detail",
				size = UDim2.new(0, 318, 1, -52),
				pos = UDim2.new(1, 0, 0, 52),
				anchor = Vector2.new(1, 0),
			})
			local refresh: (any?) -> ()

			local function buildTabs()
				if tabs then
					tabs.frame:Destroy()
				end
				local items = {}
				for _, w in ipairs(Worlds.List) do
					if State.data.worlds.unlocked[w.id] then
						table.insert(items, { id = w.id, label = w.icon .. " " .. w.name })
					end
				end
				local e = State.activeEvent()
				if e then
					table.insert(items, { id = "event", label = e.tokenIcon .. " Event" })
				end
				table.insert(items, { id = "mine", label = "🎒 Meine Eier" })
				tabs = Kit.tabs(tabsFrame, items, function(id)
					tab = id
					refresh(nil)
				end, { size = UDim2.fromOffset(880, 40) })
				local valid = false
				for _, it in ipairs(items) do
					if it.id == tab then
						valid = true
					end
				end
				if not valid then
					tab = items[1].id
				end
				local b = tabs.buttons[tab]
				if b then
					for id, other in pairs(tabs.buttons) do
						Kit.setColor(other, if id == tab then C.blue else C.gray)
					end
				end
			end

			local function eggList(): { any }
				local list = {}
				for _, egg in ipairs(Eggs.List) do
					if tab == "mine" then
						if egg.currency == "free" or (State.data.eggs[egg.id] or 0) > 0 then
							table.insert(list, egg)
						end
					elseif tab == "event" then
						local e = State.activeEvent()
						if e and egg.id == e.egg then
							table.insert(list, egg)
						end
					elseif egg.world == tab then
						table.insert(list, egg)
					end
				end
				return list
			end

			local function showDetail()
				Kit.clear(detail)
				local egg = selected and Eggs.ById[selected]
				if not egg then
					Kit.label(
						detail,
						"Wähle ein Ei aus",
						{ size = UDim2.fromScale(1, 1), textSize = 20, color = C.inkSoft }
					)
					return
				end
				local luck = Stats.luck(State.data, State.statsCtx())
				Kit.label(detail, egg.name, {
					size = UDim2.new(1, -16, 0, 30),
					pos = UDim2.fromOffset(8, 6),
					textSize = 24,
					color = Theme.hex(egg.color),
					stroke = true,
				})
				Kit.label(
					detail,
					string.format(
						"🍀 Glück: %s   ✈️ Flug: %+d %%",
						Format.percent(luck - 1),
						math.floor((egg.aero - 1) * 100 + 0.5)
					),
					{
						size = UDim2.new(1, -16, 0, 22),
						pos = UDim2.fromOffset(8, 38),
						textSize = 15,
						font = Theme.FontBody,
						color = C.inkSoft,
					}
				)
				local list = Kit.scroll(detail, {
					name = "Chances",
					size = UDim2.new(1, -16, 1, -130),
					pos = UDim2.fromOffset(8, 64),
				})
				Kit.list(list, "y", 4)
				for i, c in ipairs(EggsPanel.chances(egg, luck)) do
					local a = Animals.ById[c.animal]
					local r = Rarities.ById[a.rarity]
					local row = Kit.frame(list, {
						name = "Chance_" .. c.animal,
						size = UDim2.new(1, -10, 0, 30),
						color = C.cardAlt,
						radius = 8,
						order = i,
					})
					local dot = Kit.frame(row, {
						size = UDim2.fromOffset(12, 12),
						pos = UDim2.new(0, 8, 0.5, 0),
						anchor = Vector2.new(0, 0.5),
						color = Theme.hex(r.color),
					})
					Kit.round(dot)
					Kit.label(row, a.name, {
						size = UDim2.new(0.62, -24, 1, 0),
						pos = UDim2.fromOffset(26, 0),
						align = "left",
						textSize = 15,
						scaled = true,
						color = Theme.darken(Theme.hex(r.color), 0.35),
					})
					Kit.label(row, Format.chance(c.percent), {
						size = UDim2.new(0.38, -8, 1, 0),
						pos = UDim2.new(0.62, 0, 0, 0),
						align = "right",
						textSize = 15,
					})
				end
				local owned = State.data.eggs[egg.id] or 0
				local isSelected = State.data.selectedEgg == egg.id
				local b = Kit.button(detail, if isSelected then "✔ Ausgewählt" else "Zum Werfen wählen", {
					name = "Select",
					size = UDim2.new(1, -16, 0, 50),
					pos = UDim2.new(0, 8, 1, -58),
					color = if isSelected then C.gray else C.blue,
					onClick = function()
						if Net.callOnce("SelectEgg", egg.id) then
							Notify.toast("🥚 " .. egg.name .. " ausgewählt", "success")
						end
					end,
				})
				Kit.setEnabled(b, not isSelected and (egg.currency == "free" or owned > 0))
			end

			local function card(egg: any, order: number)
				local owned = State.data.eggs[egg.id] or 0
				local c = Kit.card(grid, {
					name = "Egg_" .. egg.id,
					order = order,
					stroke = if selected == egg.id then C.blue else C.panelDark,
				})
				local pick = Kit.new("TextButton", {
					Name = "Pick",
					Text = "",
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 120),
				}, c)
				Kit.onClick(pick, function()
					selected = egg.id
					refresh(nil)
				end)
				local vf = Kit.viewport(c, nil, { size = UDim2.new(1, -20, 0, 96), pos = UDim2.fromOffset(10, 6) })
				Kit.setViewportModel(vf, EggModels.build(egg.id, State.data.cosmetics.equipped.eggSkin), 180)
				Kit.label(c, egg.name, {
					size = UDim2.new(1, -10, 0, 22),
					pos = UDim2.fromOffset(5, 102),
					textSize = 17,
					scaled = true,
				})
				Kit.label(c, priceText(egg) .. (if egg.currency ~= "free" then "   🎒 ×" .. owned else ""), {
					size = UDim2.new(1, -10, 0, 20),
					pos = UDim2.fromOffset(5, 124),
					textSize = 14,
					font = Theme.FontBody,
					color = C.inkSoft,
				})
				if egg.currency == "free" then
					local s = Kit.button(c, if State.data.selectedEgg == egg.id then "✔ Gewählt" else "Wählen", {
						name = "Choose",
						size = UDim2.new(1, -16, 0, 40),
						pos = UDim2.new(0, 8, 1, -48),
						color = C.blue,
						textSize = 17,
						onClick = function()
							Net.callOnce("SelectEgg", egg.id)
						end,
					})
					Kit.setEnabled(s, State.data.selectedEgg ~= egg.id)
					return
				end
				local available = tab == "mine" or tab == "event" or State.data.worlds.unlocked[egg.world]
				local function buy(n: number)
					local ok = Net.callOnce("BuyEgg", egg.id, n)
					if ok then
						selected = egg.id
					end
				end
				local b1 = Kit.button(c, "×1", {
					name = "Buy1",
					size = UDim2.new(0.5, -12, 0, 38),
					pos = UDim2.new(0, 8, 1, -92),
					color = C.green,
					textSize = 17,
					onClick = function()
						buy(1)
					end,
				})
				local b10 = Kit.button(c, "×10", {
					name = "Buy10",
					size = UDim2.new(0.5, -12, 0, 38),
					pos = UDim2.new(0.5, 4, 1, -92),
					color = C.green,
					textSize = 17,
					onClick = function()
						buy(10)
					end,
				})
				Kit.setEnabled(b1, available and canAfford(egg, 1))
				Kit.setEnabled(b10, available and canAfford(egg, 10))
				local sel = Kit.button(c, if State.data.selectedEgg == egg.id then "✔ Gewählt" else "Wählen", {
					name = "Choose",
					size = UDim2.new(1, -16, 0, 40),
					pos = UDim2.new(0, 8, 1, -48),
					color = C.blue,
					textSize = 17,
					onClick = function()
						Net.callOnce("SelectEgg", egg.id)
					end,
				})
				Kit.setEnabled(sel, owned > 0 and State.data.selectedEgg ~= egg.id)
			end

			refresh = function(args: any?)
				if args and args.tab then
					tab = args.tab
				end
				if not tabs or (args and args.rebuildTabs) then
					buildTabs()
				end
				Kit.clear(grid)
				local list = eggList()
				if not selected or not Eggs.ById[selected] then
					selected = State.data.selectedEgg
				end
				for i, egg in ipairs(list) do
					card(egg, i)
				end
				if #list == 0 then
					Kit.label(
						grid,
						"Hier gibt es noch keine Eier.",
						{ size = UDim2.fromOffset(400, 40), textSize = 18 }
					)
				end
				showDetail()
			end

			return {
				refresh = refresh,
				onOpen = function(args: any?)
					buildTabs()
					if args and args.tab then
						tab = args.tab
					end
				end,
				watch = { "coins", "eggs", "selectedEgg", "events", "worlds", "boosts", "perks", "passes" },
			}
		end,
	}
end

return EggsPanel
