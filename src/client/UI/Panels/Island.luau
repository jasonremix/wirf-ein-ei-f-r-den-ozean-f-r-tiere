--!strict
-- Insel-Menü: Gebäude kaufen/verbessern, Dekorationen kaufen/platzieren, Insel erweitern,
-- Zugangsrechte (alle / Freunde / niemand, Baurecht für Freunde, Sperrliste) und
-- andere Inseln auf dem Server besuchen und liken.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buildings = require(Shared.Config.Buildings)
local Worlds = require(Shared.Config.Worlds)
local Format = require(Shared.Logic.Format)
local Formulas = require(Shared.Logic.Formulas)
local Stats = require(Shared.Logic.Stats)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors

local Island = {}

-- Wird von Main gesetzt: startet den Baumodus (kind, id, itemId?) – sonst automatische Platzierung
Island.startBuild = nil :: ((string, string, string?) -> ())?

local function itemsOf(kind: string, id: string?): { { id: string, item: any } }
	local list = {}
	for itemId, item in pairs(State.data.island.items) do
		if item.kind == kind and (id == nil or item.id == id) then
			table.insert(list, { id = itemId, item = item })
		end
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

function Island.upgradeCost(profile: any, item: any): number?
	local def = Buildings.ById[item.id]
	if not def or (item.level or 1) >= def.maxLevel then
		return nil
	end
	if def.unique then
		return Formulas.buildingCost(item.id, (item.level or 1) + 1)
	end
	return Formulas.stationUpgradeCost(item.level or 1, Stats.highestWorldIndex(profile))
end

local function build(kind: string, id: string)
	if Island.startBuild then
		Island.startBuild(kind, id, nil)
	elseif kind == "building" then
		Net.callOnce("BuyBuilding", id)
	end
end

------------------------------------------------------------------------------------------
-- Tabs
------------------------------------------------------------------------------------------
local function buildingsTab(container: Frame)
	local d = State.data
	local s = Kit.scroll(container, { size = UDim2.fromScale(1, 1) })
	Kit.list(s, "y", 8)
	Kit.padding(s, 4)
	local exp = Buildings.Expansions[d.island.expansion]
	for i, def in ipairs(Buildings.Buildings) do
		local card = Kit.card(s, { name = "B_" .. def.id, size = UDim2.new(1, -12, 0, 92), order = i })
		Kit.label(card, def.icon, { size = UDim2.fromOffset(60, 60), pos = UDim2.fromOffset(8, 16), textSize = 40 })
		Kit.label(card, def.name, {
			size = UDim2.new(1, -330, 0, 26),
			pos = UDim2.fromOffset(74, 6),
			align = "left",
			textSize = 20,
		})
		Kit.label(card, def.description, {
			size = UDim2.new(1, -330, 0, 52),
			pos = UDim2.fromOffset(74, 34),
			align = "left",
			valign = "top",
			textSize = 13,
			font = Theme.FontBody,
			color = C.inkSoft,
		})
		local actions = Kit.frame(card, {
			size = UDim2.fromOffset(240, 80),
			pos = UDim2.new(1, -8, 0.5, 0),
			anchor = Vector2.new(1, 0.5),
		})
		Kit.list(actions, "y", 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
		if def.unique then
			local owned = itemsOf("building", def.id)[1]
			if owned then
				local cost = Island.upgradeCost(d, owned.item)
				local b = Kit.button(
					actions,
					if cost
						then string.format(
							"Lv. %d → %d  •  %s 🪙",
							owned.item.level or 1,
							(owned.item.level or 1) + 1,
							Format.number(cost)
						)
						else string.format("Lv. %d  •  MAX", owned.item.level or 1),
					{
						name = "Upgrade",
						size = UDim2.fromOffset(240, 40),
						color = C.green,
						textSize = 14,
						order = 1,
						onClick = function()
							Net.callOnce("UpgradeItem", owned.id)
						end,
					}
				)
				Kit.setEnabled(b, cost ~= nil and d.coins >= cost)
				Kit.button(actions, "↔ Verschieben", {
					name = "Move",
					size = UDim2.fromOffset(240, 32),
					color = C.blue,
					textSize = 14,
					order = 2,
					onClick = function()
						if Island.startBuild then
							Island.startBuild("building", def.id, owned.id)
						end
					end,
				})
			else
				local price = Formulas.buildingCost(def.id, 1)
				local b = Kit.button(actions, "Bauen  •  " .. Format.number(price) .. " 🪙", {
					name = "Buy",
					size = UDim2.fromOffset(240, 46),
					color = C.green,
					textSize = 16,
					order = 1,
					onClick = function()
						build("building", def.id)
					end,
				})
				Kit.setEnabled(b, d.coins >= price)
			end
		else
			local count = Stats.stationCount(d)
			local price = Formulas.stationPrice(count)
			local full = count >= exp.maxStations
			local b = Kit.button(
				actions,
				if full
					then string.format("%d/%d – Insel erweitern", count, exp.maxStations)
					else string.format("Bauen (%d/%d)  •  %s 🪙", count, exp.maxStations, Format.number(price)),
				{
					name = "Buy",
					size = UDim2.fromOffset(240, 46),
					color = C.green,
					textSize = 15,
					order = 1,
					onClick = function()
						build("building", def.id)
					end,
				}
			)
			Kit.setEnabled(b, not full and d.coins >= price)
		end
	end
	-- Vorhandene Stationen verbessern
	local stations = itemsOf("building", "station")
	if #stations > 0 then
		Kit.label(s, "Deine Tierstationen", { size = UDim2.new(1, -12, 0, 30), textSize = 20, order = 100 })
		local occupants = Stats.stationOccupants(d)
		for i, st in ipairs(stations) do
			local row = Kit.card(s, { name = "S_" .. st.id, size = UDim2.new(1, -12, 0, 56), order = 100 + i })
			local occ = occupants[st.id]
			local pet = occ and d.pets[occ]
			Kit.label(
				row,
				string.format("🏠 Station Lv. %d  –  %s", st.item.level or 1, if pet then "besetzt" else "leer"),
				{
					size = UDim2.new(1, -420, 1, 0),
					pos = UDim2.fromOffset(12, 0),
					align = "left",
					textSize = 17,
				}
			)
			local cost = Island.upgradeCost(d, st.item)
			local up = Kit.button(row, if cost then "⬆️ " .. Format.number(cost) .. " 🪙" else "MAX", {
				name = "Upgrade",
				size = UDim2.fromOffset(190, 42),
				pos = UDim2.new(1, -212, 0.5, 0),
				anchor = Vector2.new(1, 0.5),
				color = C.green,
				textSize = 15,
				onClick = function()
					Net.callOnce("UpgradeItem", st.id)
				end,
			})
			Kit.setEnabled(up, cost ~= nil and d.coins >= cost)
			Kit.button(row, "↔ Verschieben", {
				name = "Move",
				size = UDim2.fromOffset(190, 42),
				pos = UDim2.new(1, -10, 0.5, 0),
				anchor = Vector2.new(1, 0.5),
				color = C.blue,
				textSize = 15,
				onClick = function()
					if Island.startBuild then
						Island.startBuild("building", "station", st.id)
					end
				end,
			})
		end
	end
end

local function decorationsTab(container: Frame)
	local d = State.data
	local placed = Stats.decorationCount(d)
	Kit.label(
		container,
		string.format(
			"🌸 Charme: %d (+%s Einkommen)   •   Platziert: %d / %d",
			Stats.charm(d),
			Format.percent(Stats.charmBonus(d)),
			placed,
			Buildings.MaxDecorations
		),
		{
			name = "Info",
			size = UDim2.new(1, 0, 0, 28),
			textSize = 17,
		}
	)
	local s = Kit.scroll(container, { size = UDim2.new(1, 0, 1, -34), pos = UDim2.fromOffset(0, 34) })
	Kit.grid(s, Vector2.new(196, 150), 8)
	Kit.padding(s, 4)
	for i, def in ipairs(Buildings.Decorations) do
		local unlocked = not def.world or d.worlds.unlocked[def.world]
		local owned = d.decorations[def.id] or 0
		local card = Kit.card(s, {
			name = "D_" .. def.id,
			order = i,
			color = if unlocked then C.card else C.cardLocked,
		})
		local swatch = Kit.frame(card, {
			size = UDim2.fromOffset(30, 30),
			pos = UDim2.fromOffset(8, 8),
			color = Theme.hex(def.color),
			radius = 8,
			stroke = true,
			strokeThickness = 2,
		})
		swatch.Name = "Swatch"
		Kit.label(card, def.name, {
			size = UDim2.new(1, -50, 0, 30),
			pos = UDim2.fromOffset(44, 8),
			align = "left",
			textSize = 16,
			scaled = true,
		})
		local w = def.world and Worlds.ById[def.world]
		Kit.label(
			card,
			string.format(
				"🌸 +%d  •  %s %s\n🎒 ×%d%s",
				def.charm,
				Format.number(def.price),
				if def.currency == "gems" then "💎" else "🪙",
				owned,
				if not unlocked and w then "   🔒 " .. w.name else ""
			),
			{
				size = UDim2.new(1, -16, 0, 40),
				pos = UDim2.fromOffset(8, 42),
				align = "left",
				textSize = 13,
				font = Theme.FontBody,
				color = C.inkSoft,
			}
		)
		local afford = if def.currency == "gems" then d.gems >= def.price else d.coins >= def.price
		local buy = Kit.button(card, "Kaufen", {
			name = "Buy",
			size = UDim2.new(0.5, -10, 0, 40),
			pos = UDim2.new(0, 6, 1, -46),
			color = C.green,
			textSize = 15,
			onClick = function()
				Net.callOnce("BuyDecoration", def.id, 1)
			end,
		})
		Kit.setEnabled(buy, unlocked and afford)
		local place = Kit.button(card, "Platzieren", {
			name = "Place",
			size = UDim2.new(0.5, -10, 0, 40),
			pos = UDim2.new(0.5, 4, 1, -46),
			color = C.blue,
			textSize = 15,
			onClick = function()
				build("decoration", def.id)
			end,
		})
		Kit.setEnabled(place, owned > 0 and placed < Buildings.MaxDecorations and Island.startBuild ~= nil)
	end
end

local function expandTab(container: Frame)
	local d = State.data
	local ctx = State.statsCtx()
	local level = d.island.expansion
	local cur = Buildings.Expansions[level]
	local nextDef = Buildings.Expansions[level + 1]
	local card = Kit.card(container, { name = "Expansion", size = UDim2.new(1, 0, 0, 180) })
	Kit.label(
		card,
		string.format(
			"📐 Inselstufe %d / %d\nBaufläche: %d × %d Felder  •  Tierstationen: %d / %d\n💰 Einkommen: %s/s  •  🌸 Charme: %d  •  🏦 Offline: %d h zu %s",
			level,
			#Buildings.Expansions,
			cur.cells,
			cur.cells,
			Stats.stationCount(d),
			cur.maxStations,
			Format.number(Stats.incomePerSecond(d, ctx)),
			Stats.charm(d),
			Stats.offlineHours(d, ctx),
			Format.percent(Stats.offlineRate(d, ctx))
		),
		{
			name = "Text",
			size = UDim2.new(1, -24, 0, 96),
			pos = UDim2.fromOffset(12, 8),
			align = "left",
			textSize = 18,
			font = Theme.FontBody,
		}
	)
	local b = Kit.button(
		card,
		if nextDef
			then string.format(
				"Erweitern auf %d×%d  •  %s 🪙",
				nextDef.cells,
				nextDef.cells,
				Format.number(nextDef.price)
			)
			else "Maximale Größe erreicht",
		{
			name = "Expand",
			size = UDim2.new(1, -24, 0, 56),
			pos = UDim2.new(0, 12, 1, -66),
			color = C.green,
			textSize = 20,
			onClick = function()
				if nextDef then
					Notify.confirm(
						"Insel erweitern?",
						string.format(
							"Für %s 🪙 wächst deine Insel auf %d×%d Felder.",
							Format.number(nextDef.price),
							nextDef.cells,
							nextDef.cells
						),
						"Erweitern",
						function()
							if Net.callOnce("Expand") then
								Notify.toast("📐 Deine Insel ist gewachsen!", "success")
							end
						end
					)
				end
			end,
		}
	)
	Kit.setEnabled(b, nextDef ~= nil and d.coins >= nextDef.price)
	local hint = Kit.label(
		container,
		"Tipp: Gehe auf deiner Insel in den Baumodus (🔨), um Gebäude und Dekorationen zu verschieben, zu drehen oder zu entfernen.",
		{
			size = UDim2.new(1, 0, 0, 60),
			pos = UDim2.fromOffset(0, 192),
			textSize = 16,
			font = Theme.FontBody,
			color = C.inkSoft,
		}
	)
	hint.Name = "Hint"
end

local function accessTab(container: Frame)
	local d = State.data
	local access = d.island.access
	local modes = {
		{ id = "all", label = "🌍 Alle" },
		{ id = "friends", label = "👫 Nur Freunde" },
		{ id = "none", label = "🔒 Niemand" },
	}
	Kit.label(container, "Wer darf deine Insel betreten?", { size = UDim2.new(1, 0, 0, 30), textSize = 20 })
	local row = Kit.frame(container, { size = UDim2.new(1, 0, 0, 50), pos = UDim2.fromOffset(0, 34) })
	Kit.list(row, "x", 10, Enum.HorizontalAlignment.Center)
	for i, m in ipairs(modes) do
		Kit.button(row, m.label, {
			name = "Mode_" .. m.id,
			size = UDim2.fromOffset(200, 48),
			color = if access.mode == m.id then C.blue else C.gray,
			textSize = 18,
			order = i,
			onClick = function()
				Net.callOnce("SetAccess", m.id, access.friendsBuild == true)
			end,
		})
	end
	local toggleHolder = Kit.frame(container, { size = UDim2.new(1, -20, 0, 46), pos = UDim2.fromOffset(10, 94) })
	Kit.toggle(toggleHolder, "Freunde dürfen auf meiner Insel dekorieren", access.friendsBuild == true, function(v)
		Net.spawn("SetAccess", nil, access.mode, v)
	end)
	Kit.label(container, "Spieler auf diesem Server", {
		size = UDim2.new(1, 0, 0, 28),
		pos = UDim2.fromOffset(0, 150),
		textSize = 18,
	})
	local s = Kit.scroll(container, { size = UDim2.new(1, 0, 1, -184), pos = UDim2.fromOffset(0, 184) })
	Kit.list(s, "y", 6)
	local order = 0
	local shown: { [string]: boolean } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Players.LocalPlayer then
			order += 1
			local key = tostring(p.UserId)
			shown[key] = true
			local banned = access.banned[key] == true
			local r = Kit.card(s, { name = "P_" .. key, size = UDim2.new(1, -12, 0, 50), order = order })
			Kit.label(
				r,
				p.DisplayName,
				{ size = UDim2.new(1, -200, 1, 0), pos = UDim2.fromOffset(12, 0), align = "left", textSize = 18 }
			)
			Kit.button(r, if banned then "Entsperren" else "Sperren", {
				size = UDim2.fromOffset(160, 40),
				pos = UDim2.new(1, -8, 0.5, 0),
				anchor = Vector2.new(1, 0.5),
				color = if banned then C.green else C.red,
				textSize = 16,
				onClick = function()
					Net.callOnce("SetBanned", p.UserId, not banned)
				end,
			})
		end
	end
	for key in pairs(access.banned) do
		if not shown[key] then
			order += 1
			local r = Kit.card(s, { name = "B_" .. key, size = UDim2.new(1, -12, 0, 50), order = order })
			Kit.label(r, "Gesperrt: Spieler #" .. key, {
				size = UDim2.new(1, -200, 1, 0),
				pos = UDim2.fromOffset(12, 0),
				align = "left",
				textSize = 16,
			})
			Kit.button(r, "Entsperren", {
				size = UDim2.fromOffset(160, 40),
				pos = UDim2.new(1, -8, 0.5, 0),
				anchor = Vector2.new(1, 0.5),
				color = C.green,
				textSize = 16,
				onClick = function()
					Net.callOnce("SetBanned", tonumber(key) :: number, false)
				end,
			})
		end
	end
	if order == 0 then
		Kit.label(s, "Gerade keine anderen Spieler hier.", { size = UDim2.new(1, 0, 0, 40), textSize = 16 })
	end
end

local function visitTab(container: Frame, list: { any }?)
	local s = Kit.scroll(container, { size = UDim2.fromScale(1, 1) })
	Kit.list(s, "y", 6)
	Kit.padding(s, 4)
	if not list then
		Kit.label(s, "Lade Inseln …", { size = UDim2.new(1, 0, 0, 40), textSize = 18 })
		return
	end
	for i, e in ipairs(list) do
		local w = Worlds.ById[e.world]
		local me = e.userId == Players.LocalPlayer.UserId
		local r = Kit.card(s, { name = "I_" .. e.userId, size = UDim2.new(1, -12, 0, 64), order = i })
		Kit.label(
			r,
			string.format(
				"%s%s\n%s %s  •  ❤️ %d  •  🌸 %d  •  🏠 %d",
				e.name,
				if me then " (du)" else "",
				w and w.icon or "",
				w and w.name or "",
				e.likes or 0,
				e.charm or 0,
				e.stations or 0
			),
			{
				size = UDim2.new(1, -330, 1, -6),
				pos = UDim2.fromOffset(12, 3),
				align = "left",
				textSize = 16,
				font = Theme.FontBody,
			}
		)
		if not me then
			local v = Kit.button(r, if e.canVisit then "🧭 Besuchen" else "🔒 Privat", {
				name = "Visit",
				size = UDim2.fromOffset(150, 46),
				pos = UDim2.new(1, -170, 0.5, 0),
				anchor = Vector2.new(1, 0.5),
				color = C.blue,
				textSize = 16,
				onClick = function()
					Net.callOnce("Visit", e.userId)
				end,
			})
			Kit.setEnabled(v, e.canVisit == true)
			Kit.button(r, "❤️ Like", {
				name = "Like",
				size = UDim2.fromOffset(150, 46),
				pos = UDim2.new(1, -10, 0.5, 0),
				anchor = Vector2.new(1, 0.5),
				color = C.pink,
				textSize = 16,
				onClick = function()
					if Net.callOnce("Like", e.userId) then
						Notify.toast("❤️ Du hast die Insel von " .. e.name .. " geliked!", "success")
					end
				end,
			})
		end
	end
end

function Island.def()
	return {
		id = "island",
		title = "Deine Insel",
		icon = "🏝️",
		color = C.teal,
		size = Vector2.new(940, 580),
		build = function(body: Frame)
			local tab = "buildings"
			local visitList: { any }? = nil
			local content = Kit.frame(body, {
				name = "Content",
				size = UDim2.new(1, 0, 1, -50),
				pos = UDim2.fromOffset(0, 50),
			})
			local refresh: (any?) -> ()
			local tabs = Kit.tabs(body, {
				{ id = "buildings", label = "🏗️ Gebäude" },
				{ id = "decorations", label = "🌴 Deko" },
				{ id = "expand", label = "📐 Insel" },
				{ id = "access", label = "🔐 Zugang" },
				{ id = "visit", label = "🧭 Besuchen" },
			}, function(id)
				tab = id
				if id == "visit" then
					visitList = nil
					task.spawn(function()
						local ok, data = Net.callOnce("IslandList")
						if ok then
							visitList = data
							if tab == "visit" then
								refresh(nil)
							end
						end
					end)
				end
				refresh(nil)
			end, { size = UDim2.fromOffset(900, 42) })
			refresh = function(args: any?)
				if args and args.tab and args.tab ~= tab then
					tabs.select(args.tab)
					return
				end
				Kit.clear(content)
				if tab == "buildings" then
					buildingsTab(content)
				elseif tab == "decorations" then
					decorationsTab(content)
				elseif tab == "expand" then
					expandTab(content)
				elseif tab == "access" then
					accessTab(content)
				else
					visitTab(content, visitList)
				end
			end
			return {
				refresh = refresh,
				watch = { "coins", "gems", "island", "decorations", "worlds", "pets" },
			}
		end,
	}
end

return Island
