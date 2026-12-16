--!strict
-- Events: zeitlich begrenzte Feste mit eigener Währung (Tokens aus Würfen), exklusivem Ei mit
-- Event-Tieren, Event-Titel und Münzbonus. Wechseln wöchentlich (plus feste Saison-Events).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Events = require(Shared.Config.Events)
local Eggs = require(Shared.Config.Eggs)
local Animals = require(Shared.Config.Animals)
local Rarities = require(Shared.Config.Rarities)
local Cosmetics = require(Shared.Config.Cosmetics)
local Format = require(Shared.Logic.Format)
local EggModels = require(Shared.Visual.EggModels)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors

local EventsPanel = {}

function EventsPanel.def()
	return {
		id = "events",
		title = "Events",
		icon = "🎉",
		color = C.teal,
		size = Vector2.new(920, 560),
		build = function(body: Frame)
			local content = Kit.frame(body, { name = "Content", size = UDim2.fromScale(1, 1) })

			local function refresh(_args: any?)
				Kit.clear(content)
				local e = State.activeEvent()
				if not e then
					Kit.label(content, "Gerade läuft kein Event. Schau bald wieder vorbei!", {
						size = UDim2.new(1, 0, 0, 60),
						textSize = 22,
					})
					local s = Kit.scroll(content, { size = UDim2.new(1, 0, 1, -70), pos = UDim2.fromOffset(0, 70) })
					Kit.list(s, "y", 8)
					for i, ev in ipairs(Events.List) do
						local c = Kit.card(s, { size = UDim2.new(1, -12, 0, 70), order = i })
						Kit.label(c, ev.tokenIcon .. " " .. ev.name .. "\n" .. ev.description, {
							size = UDim2.new(1, -20, 1, -8),
							pos = UDim2.fromOffset(10, 4),
							align = "left",
							textSize = 15,
							font = Theme.FontBody,
						})
					end
					return
				end
				local banner = Kit.frame(content, {
					name = "Banner",
					size = UDim2.new(1, 0, 0, 120),
					color = Theme.hex(e.color),
					radius = 18,
					stroke = true,
				})
				Kit.gradient(banner, Theme.hex(e.color), Theme.hex(e.color2), 0)
				Kit.label(banner, e.tokenIcon .. " " .. e.name, {
					size = UDim2.new(1, -20, 0, 44),
					pos = UDim2.fromOffset(10, 8),
					textSize = 34,
					color = C.white,
					stroke = true,
				})
				Kit.label(banner, e.description, {
					size = UDim2.new(1, -20, 0, 30),
					pos = UDim2.fromOffset(10, 52),
					textSize = 16,
					font = Theme.FontBody,
					color = C.white,
					stroke = true,
				})
				local endsAt = State.event and State.event.endsAt or State.now()
				Kit.label(
					banner,
					string.format(
						"⏳ Endet in %s   •   %s %s: %s   •   🪙 +%d %% Münzen",
						Format.time(endsAt - State.now()),
						e.tokenIcon,
						e.tokenName,
						Format.number(State.tokens()),
						math.floor(e.coinBonus * 100)
					),
					{
						name = "Status",
						size = UDim2.new(1, -20, 0, 28),
						pos = UDim2.fromOffset(10, 86),
						textSize = 17,
						color = C.white,
						stroke = true,
					}
				)
				-- Event-Ei
				local egg = Eggs.ById[e.egg]
				if egg then
					local card = Kit.card(content, {
						name = "EventEgg",
						size = UDim2.new(0.5, -6, 1, -132),
						pos = UDim2.fromOffset(0, 132),
					})
					local vf =
						Kit.viewport(card, nil, { size = UDim2.fromOffset(120, 120), pos = UDim2.fromOffset(8, 8) })
					Kit.setViewportModel(vf, EggModels.build(egg.id), 180)
					Kit.label(card, egg.name, {
						size = UDim2.new(1, -140, 0, 30),
						pos = UDim2.fromOffset(134, 10),
						align = "left",
						textSize = 22,
					})
					local lines = {}
					for _, entry in ipairs(egg.pool) do
						local a = Animals.ById[entry.animal]
						if a then
							local r = Rarities.ById[a.rarity]
							table.insert(
								lines,
								string.format(
									'<font color="%s">●</font> %s – %s',
									r.color,
									a.name,
									Format.chance(entry.chance)
								)
							)
						end
					end
					Kit.label(card, table.concat(lines, "\n"), {
						size = UDim2.new(1, -140, 0, 100),
						pos = UDim2.fromOffset(134, 42),
						align = "left",
						valign = "top",
						textSize = 14,
						font = Theme.FontBody,
						rich = true,
					})
					local owned = State.data.eggs[egg.id] or 0
					local tokens = State.tokens()
					local row = Kit.frame(card, { size = UDim2.new(1, -16, 0, 50), pos = UDim2.new(0, 8, 1, -58) })
					Kit.list(row, "x", 8, Enum.HorizontalAlignment.Center)
					for i, n in ipairs({ 1, 5 }) do
						local b = Kit.button(
							row,
							string.format("×%d • %s %s", n, Format.number(egg.price * n), e.tokenIcon),
							{
								name = "Buy" .. n,
								size = UDim2.fromOffset(150, 48),
								color = C.green,
								textSize = 16,
								order = i,
								onClick = function()
									Net.callOnce("BuyEgg", egg.id, n)
								end,
							}
						)
						Kit.setEnabled(b, tokens >= egg.price * n)
					end
					local sel = Kit.button(row, "Wählen (" .. owned .. ")", {
						name = "Select",
						size = UDim2.fromOffset(130, 48),
						color = C.blue,
						textSize = 15,
						order = 3,
						onClick = function()
							Net.callOnce("SelectEgg", egg.id)
						end,
					})
					Kit.setEnabled(sel, owned > 0 and State.data.selectedEgg ~= egg.id)
				end
				-- Event-Kosmetik
				local cos = e.cosmetic and Cosmetics.ById[e.cosmetic]
				local right = Kit.card(content, {
					name = "EventReward",
					size = UDim2.new(0.5, -6, 1, -132),
					pos = UDim2.new(1, 0, 0, 132),
					anchor = Vector2.new(1, 0),
				})
				Kit.label(
					right,
					"🏅 Event-Belohnung",
					{ size = UDim2.new(1, 0, 0, 34), pos = UDim2.fromOffset(0, 8), textSize = 22 }
				)
				if cos then
					local owned = State.data.cosmetics.owned[cos.id] == true
					Kit.label(right, cos.text or cos.name, {
						size = UDim2.new(1, -20, 0, 60),
						pos = UDim2.fromOffset(10, 50),
						textSize = 30,
						color = Theme.hex(cos.color or "#FFFFFF"),
						stroke = true,
					})
					Kit.label(right, "Exklusiver Titel – nur während dieses Events erhältlich.", {
						size = UDim2.new(1, -20, 0, 40),
						pos = UDim2.fromOffset(10, 114),
						textSize = 15,
						font = Theme.FontBody,
						color = C.inkSoft,
					})
					local b = Kit.button(
						right,
						if owned then "✔ Freigeschaltet" else string.format("Kaufen • %d 💎", cos.price or 0),
						{
							name = "BuyCosmetic",
							size = UDim2.new(1, -20, 0, 50),
							pos = UDim2.new(0, 10, 1, -60),
							color = if owned then C.gray else C.green,
							textSize = 18,
							onClick = function()
								Net.callOnce("BuyCosmetic", cos.id)
							end,
						}
					)
					Kit.setEnabled(b, not owned and State.data.gems >= (cos.price or math.huge))
				else
					Kit.label(
						right,
						"Wirf Eier weit, um mehr " .. e.tokenName .. " zu sammeln – je weiter, desto mehr!",
						{
							size = UDim2.new(1, -20, 0, 120),
							pos = UDim2.fromOffset(10, 50),
							textSize = 17,
							font = Theme.FontBody,
						}
					)
				end
			end

			return { refresh = refresh, watch = { "events", "eggs", "selectedEgg", "event", "gems", "cosmetics" } }
		end,
	}
end

return EventsPanel
