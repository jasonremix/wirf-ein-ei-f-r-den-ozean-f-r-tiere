--!strict
-- Rebirth-Altar: Neustart gegen dauerhafte Boni (+50 % Münzen pro Rebirth) und
-- Rebirth-Punkte, die im Bonus-Shop in permanente Verbesserungen investiert werden.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared.Config.Progression)
local Format = require(Shared.Logic.Format)
local Formulas = require(Shared.Logic.Formulas)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors

local Rebirth = {}

function Rebirth.def()
	return {
		id = "rebirth",
		title = "Rebirth-Altar",
		icon = "🔄",
		color = C.yellow,
		size = Vector2.new(960, 580),
		build = function(body: Frame)
			local left = Kit.card(body, { name = "Rebirth", size = UDim2.new(0, 390, 1, 0) })
			local info = Kit.label(left, "", {
				name = "Info",
				size = UDim2.new(1, -24, 1, -170),
				pos = UDim2.fromOffset(12, 10),
				align = "left",
				valign = "top",
				textSize = 17,
				font = Theme.FontBody,
				rich = true,
			})
			local bar = Kit.progress(left, {
				name = "Progress",
				size = UDim2.new(1, -24, 0, 28),
				pos = UDim2.new(0, 12, 1, -140),
			}, C.yellow)
			local button = Kit.button(left, "🔄 REBIRTH!", {
				name = "DoRebirth",
				size = UDim2.new(1, -24, 0, 70),
				pos = UDim2.new(0, 12, 1, -94),
				color = C.yellow,
				textSize = 30,
				onClick = function()
					local d = State.data
					Notify.confirm(
						"Wirklich Rebirth?",
						string.format(
							"Münzen, Katapult-Upgrades und gekaufte Eier werden zurückgesetzt.\nDu erhältst %d Rebirth-Punkte und dauerhaft +%d %% Münzen.",
							Formulas.rebirthPoints(d.rebirths),
							math.floor(Progression.Rebirth.CoinBonusPerRebirth * 100)
						),
						"Rebirth!",
						function()
							local ok, data = Net.callOnce("Rebirth")
							if ok and data then
								Notify.announce(
									string.format("🔄 Rebirth %d geschafft! +%d Punkte", data.rebirths, data.points),
									"#FFD84D"
								)
							end
						end,
						C.yellow
					)
				end,
			})
			Kit.label(body, "⭐ Bonus-Shop (Rebirth-Punkte)", {
				size = UDim2.new(1, -404, 0, 30),
				pos = UDim2.new(1, 0, 0, 0),
				anchor = Vector2.new(1, 0),
				textSize = 22,
			})
			local perks = Kit.scroll(body, {
				name = "Perks",
				size = UDim2.new(1, -404, 1, -36),
				pos = UDim2.new(1, 0, 0, 36),
				anchor = Vector2.new(1, 0),
			})
			Kit.list(perks, "y", 8)
			Kit.padding(perks, 4)

			local function refresh(_args: any?)
				local d = State.data
				local cost = Formulas.rebirthCost(d.rebirths)
				local bonus = d.rebirths * Progression.Rebirth.CoinBonusPerRebirth
				info.Text = string.format(
					'<b>Rebirths:</b> %d\n<b>Münzbonus:</b> +%s\n<b>Rebirth-Punkte:</b> %d 🔄\n\n<b>Nächster Rebirth kostet:</b>\n%s 🪙\n<b>Belohnung:</b> %d Punkte, +%d %% Münzen\n\n<font color="#7A6248">Behalten: Tiere, Welten, Insel, Gems, Kosmetik, Boni\nZurückgesetzt: Münzen, Katapult-Upgrades, gekaufte Eier</font>',
					d.rebirths,
					Format.percent(bonus),
					d.rebirthPoints,
					Format.number(cost),
					Formulas.rebirthPoints(d.rebirths),
					math.floor(Progression.Rebirth.CoinBonusPerRebirth * 100)
				)
				Kit.setProgress(bar, d.coins / cost, Format.number(d.coins) .. " / " .. Format.number(cost))
				Kit.setEnabled(button, d.coins >= cost)

				Kit.clear(perks)
				for i, p in ipairs(Progression.Perks) do
					local level = d.perks[p.id] or 0
					local maxed = level >= p.maxLevel
					local pc = Formulas.perkCost(p.id, level)
					local card = Kit.card(perks, { name = "Perk_" .. p.id, size = UDim2.new(1, -12, 0, 76), order = i })
					Kit.label(
						card,
						p.icon,
						{ size = UDim2.fromOffset(56, 56), pos = UDim2.fromOffset(6, 10), textSize = 38 }
					)
					Kit.label(card, p.name, {
						size = UDim2.new(1, -240, 0, 24),
						pos = UDim2.fromOffset(66, 6),
						align = "left",
						textSize = 19,
					})
					Kit.label(card, p.description, {
						size = UDim2.new(1, -240, 0, 18),
						pos = UDim2.fromOffset(66, 30),
						align = "left",
						textSize = 13,
						font = Theme.FontBody,
						color = C.inkSoft,
					})
					local pb = Kit.progress(
						card,
						{ size = UDim2.new(1, -240, 0, 16), pos = UDim2.fromOffset(66, 52) },
						C.rebirth
					)
					Kit.setProgress(pb, level / p.maxLevel, string.format("%d / %d", level, p.maxLevel))
					local b = Kit.button(card, if maxed then "MAX" else string.format("%d 🔄", pc), {
						name = "Buy",
						size = UDim2.fromOffset(150, 48),
						pos = UDim2.new(1, -10, 0.5, 0),
						anchor = Vector2.new(1, 0.5),
						color = C.purple,
						textSize = 18,
						onClick = function()
							Net.callOnce("BuyPerk", p.id)
						end,
					})
					Kit.setEnabled(b, not maxed and d.rebirthPoints >= pc)
				end
			end

			return { refresh = refresh, watch = { "coins", "rebirths", "rebirthPoints", "perks" } }
		end,
	}
end

return Rebirth
