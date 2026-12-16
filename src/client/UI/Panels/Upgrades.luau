--!strict
-- Katapult-Werkstatt: Katapulte kaufen/ausrüsten (je Welt neue Modelle) und die Upgrades des
-- ausgerüsteten Katapults verbessern. Zeigt die resultierenden Wurfwerte an.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catapults = require(Shared.Config.Catapults)
local Worlds = require(Shared.Config.Worlds)
local Format = require(Shared.Logic.Format)
local Formulas = require(Shared.Logic.Formulas)
local Stats = require(Shared.Logic.Stats)
local CatapultModels = require(Shared.Visual.CatapultModels)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors

local Upgrades = {}

-- Status eines Katapults für die Anzeige
function Upgrades.catapultState(profile: any, cat: any): (string, string?)
	if profile.catapults.equipped == cat.id then
		return "equipped", nil
	end
	if profile.catapults.owned[cat.id] then
		return "owned", nil
	end
	if not profile.worlds.unlocked[cat.world] then
		local w = Worlds.ById[cat.world]
		return "locked", "🔒 " .. (w and w.name or cat.world)
	end
	local prev = Catapults.List[cat.order - 1]
	if prev and not profile.catapults.owned[prev.id] then
		return "locked", "Erst " .. prev.name
	end
	return "buy", nil
end

function Upgrades.def()
	return {
		id = "upgrades",
		title = "Katapult-Werkstatt",
		icon = "🏹",
		color = C.blue,
		size = Vector2.new(980, 580),
		build = function(body: Frame)
			local left = Kit.scroll(body, { name = "Catapults", size = UDim2.new(0, 440, 1, 0) })
			Kit.list(left, "y", 8)
			Kit.padding(left, 4)
			local right = Kit.frame(body, {
				name = "Right",
				size = UDim2.new(1, -456, 1, 0),
				pos = UDim2.new(1, 0, 0, 0),
				anchor = Vector2.new(1, 0),
			})
			local statsCard = Kit.card(right, { name = "Stats", size = UDim2.new(1, 0, 0, 132) })
			local preview =
				Kit.viewport(statsCard, nil, { size = UDim2.fromOffset(150, 124), pos = UDim2.fromOffset(4, 4) })
			local statsText = Kit.label(statsCard, "", {
				name = "Text",
				size = UDim2.new(1, -170, 1, -12),
				pos = UDim2.fromOffset(162, 6),
				align = "left",
				textSize = 16,
				font = Theme.FontBody,
				rich = true,
			})
			local list = Kit.scroll(right, {
				name = "Upgrades",
				size = UDim2.new(1, 0, 1, -142),
				pos = UDim2.fromOffset(0, 142),
			})
			Kit.list(list, "y", 8)
			Kit.padding(list, 4)
			local previewSig = ""

			local function refresh(_args: any?)
				local d = State.data
				local ctx = State.statsCtx()
				local eq = Catapults.ById[d.catapults.equipped] or Catapults.ById[Catapults.Default]
				local sig = eq.id .. "|" .. d.cosmetics.equipped.catapultSkin
				if sig ~= previewSig then
					previewSig = sig
					local m = CatapultModels.build(eq.id, d.cosmetics.equipped.catapultSkin)
					Kit.setViewportModel(preview, m, 235)
				end
				statsText.Text = string.format(
					"<b>%s</b>\n🚀 Abwurf: %s m/s\n⏱️ Nachladen: %.2f s\n🍀 Glück: %s\n🪙 Wurfmünzen: ×%s",
					eq.name,
					Format.number(Stats.launchSpeed(d, ctx)),
					Stats.reload(d, ctx),
					Format.percent(Stats.luck(d, ctx) - 1),
					Format.number(Stats.throwCoinMultiplier(d, ctx))
				)

				-- Katapulte
				Kit.clear(left)
				for i, cat in ipairs(Catapults.List) do
					local state, reason = Upgrades.catapultState(d, cat)
					local w = Worlds.ById[cat.world]
					local card = Kit.card(left, {
						name = "Cat_" .. cat.id,
						size = UDim2.new(1, -12, 0, 86),
						order = i,
						color = if state == "equipped"
							then Theme.hex("#E4F6FF")
							elseif state == "locked" then C.cardLocked
							else C.card,
						stroke = if state == "equipped" then C.blue else C.panelDark,
					})
					Kit.label(card, (w and w.icon or "") .. " " .. cat.name, {
						size = UDim2.new(1, -170, 0, 26),
						pos = UDim2.fromOffset(10, 6),
						align = "left",
						textSize = 19,
						scaled = true,
					})
					Kit.label(card, string.format("🚀 %d m/s   •   %s", cat.speed, cat.description), {
						size = UDim2.new(1, -170, 0, 44),
						pos = UDim2.fromOffset(10, 34),
						align = "left",
						valign = "top",
						textSize = 13,
						font = Theme.FontBody,
						color = C.inkSoft,
					})
					local text, color = "", C.green
					if state == "equipped" then
						text, color = "✔ Aktiv", C.gray
					elseif state == "owned" then
						text, color = "Ausrüsten", C.blue
					elseif state == "buy" then
						text, color = Format.number(cat.price) .. " 🪙", C.green
					else
						text, color = reason or "Gesperrt", C.gray
					end
					local b = Kit.button(card, text, {
						name = "Action",
						size = UDim2.fromOffset(150, 46),
						pos = UDim2.new(1, -10, 0.5, 0),
						anchor = Vector2.new(1, 0.5),
						color = color,
						textSize = 15,
						onClick = function()
							if state == "owned" then
								Net.callOnce("EquipCatapult", cat.id)
							elseif state == "buy" then
								Notify.confirm(
									"Katapult kaufen?",
									string.format("%s für %s 🪙 kaufen?", cat.name, Format.number(cat.price)),
									"Kaufen",
									function()
										Net.callOnce("BuyCatapult", cat.id)
									end
								)
							end
						end,
					})
					Kit.setEnabled(b, state == "owned" or (state == "buy" and d.coins >= cat.price))
				end

				-- Upgrades
				Kit.clear(list)
				local levels = d.catapults.levels[eq.id] or {}
				for i, upg in ipairs(Catapults.Upgrades) do
					local level = levels[upg.id] or 0
					local maxed = level >= upg.maxLevel
					local cost = Formulas.upgradeCost(eq.id, upg.id, level)
					local card = Kit.card(list, { name = "Upg_" .. upg.id, size = UDim2.new(1, -12, 0, 78), order = i })
					Kit.label(
						card,
						upg.icon,
						{ size = UDim2.fromOffset(54, 54), pos = UDim2.fromOffset(8, 12), textSize = 36 }
					)
					Kit.label(card, upg.name, {
						size = UDim2.new(1, -240, 0, 24),
						pos = UDim2.fromOffset(68, 6),
						align = "left",
						textSize = 19,
					})
					Kit.label(card, upg.description, {
						size = UDim2.new(1, -240, 0, 18),
						pos = UDim2.fromOffset(68, 30),
						align = "left",
						textSize = 13,
						scaled = true,
						font = Theme.FontBody,
						color = C.inkSoft,
					})
					local bar = Kit.progress(card, {
						size = UDim2.new(1, -240, 0, 16),
						pos = UDim2.fromOffset(68, 52),
					}, C.blue)
					Kit.setProgress(bar, level / upg.maxLevel, string.format("%d / %d", level, upg.maxLevel))
					local b = Kit.button(card, if maxed then "MAX" else Format.number(cost) .. " 🪙", {
						name = "Buy",
						size = UDim2.fromOffset(150, 50),
						pos = UDim2.new(1, -10, 0.5, 0),
						anchor = Vector2.new(1, 0.5),
						color = C.green,
						textSize = 17,
						onClick = function()
							Net.callOnce("BuyUpgrade", upg.id)
						end,
					})
					Kit.setEnabled(b, not maxed and d.coins >= cost)
				end
			end

			return {
				refresh = refresh,
				watch = { "coins", "catapults", "worlds", "cosmetics", "perks", "boosts", "passes", "pets", "island" },
			}
		end,
	}
end

return Upgrades
