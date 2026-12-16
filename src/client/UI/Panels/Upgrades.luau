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
local Root = require(UI.Root)
local Fx = require(UI.Fx)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)
local Sound = require(Core.Sound)

local C = Theme.Colors

local Upgrades = {}

-- Wirkung je Upgrade für "jetzt ➜ nächste Stufe"
local EFFECT: { [string]: { sign: string, label: string } } = {
	power = { sign = "+", label = "Abwurf" },
	reload = { sign = "-", label = "Nachladezeit" },
	luck = { sign = "+", label = "Glück" },
	coins = { sign = "+", label = "Wurfmünzen" },
	aero = { sign = "-", label = "Luftwiderstand" },
}

local function pct(fraction: number): string
	local r = math.floor(fraction * 1000 + 0.5) / 10
	if r == math.floor(r) then
		return tostring(math.floor(r))
	end
	return (string.gsub(string.format("%.1f", r), "%.", ","))
end

-- z. B. "+24 % ➜ +30 % Abwurf" (nächste Stufe grün); auf Maximum nur der Endwert
function Upgrades.effectText(upgradeId: string, level: number, maxed: boolean): string
	local e = EFFECT[upgradeId] or { sign = "+", label = "" }
	local now = e.sign .. pct(Stats.upgradeEffect(upgradeId, level)) .. " %"
	if maxed then
		return string.format("<b>%s</b> %s  •  Maximum!", now, e.label)
	end
	local nextValue = e.sign .. pct(Stats.upgradeEffect(upgradeId, level + 1)) .. " %"
	return string.format('%s ➜ <font color="#2E9E3A"><b>%s</b></font> %s', now, nextValue, e.label)
end

-- Ausbaustufe des Katapults mit Abstand zur nächsten, z. B. "⭐ Silber • 37 / 60 bis Gold"
function Upgrades.tierText(total: number): string
	local tier = Stats.upgradeTier(total)
	local nextTier = Catapults.UpgradeTiers[tier + 1]
	local name = if tier > 0 then Catapults.UpgradeTiers[tier].name else "Ohne Stufe"
	if nextTier then
		return string.format("⭐ %s • %d / %d bis %s", name, total, nextTier.need, nextTier.name)
	end
	return string.format("⭐ %s • voll ausgebaut!", name)
end

-- Rückmeldung nach einem gekauften Upgrade (Funken, Stufe, ggf. neue Ausbaustufe)
function Upgrades.celebrate(card: GuiObject, button: GuiObject, upg: any, level: number, totalBefore: number)
	local tierBefore = Stats.upgradeTier(totalBefore)
	local tierAfter = Stats.upgradeTier(totalBefore + 1)
	Sound.jingle({ 0, 4, 7 }, 0.05, 0.35)
	Fx.burst(button, Theme.hex("#FFE066"), 10)
	Fx.pop(card, 0.05)
	Fx.floatAt(card, string.format("%s Stufe %d!", upg.icon, level), C.blue)
	local newTier = if tierAfter > tierBefore then tierAfter else nil
	Fx.upgraded:Fire(upg.id, level, newTier)
	if newTier then
		local info = Catapults.UpgradeTiers[newTier]
		Notify.announce(string.format("⭐ Dein Katapult ist jetzt %s!", info.name), info.color)
		Fx.confetti(Root.layer("Toasts"), 30, 40)
		Sound.jingle({ 0, 4, 7, 12, 16 }, 0.08, 0.5)
	end
end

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
				local total = Stats.upgradeTotal(d, eq.id)
				local tier = Stats.upgradeTier(total)
				local sig = eq.id .. "|" .. d.cosmetics.equipped.catapultSkin .. "|" .. tier
				if sig ~= previewSig then
					previewSig = sig
					local m = CatapultModels.build(eq.id, d.cosmetics.equipped.catapultSkin)
					CatapultModels.decorate(m, tier)
					Kit.setViewportModel(preview, m, 235)
				end
				statsText.Text = string.format(
					"<b>%s</b>\n🚀 Abwurf: %s m/s\n⏱️ Nachladen: %s s\n🍀 Glück: %s\n🪙 Wurfmünzen: ×%s\n%s",
					eq.name,
					Format.number(Stats.launchSpeed(d, ctx)),
					(string.gsub(string.format("%.2f", Stats.reload(d, ctx)), "%.", ",")),
					Format.percent(Stats.luck(d, ctx) - 1),
					Format.number(Stats.throwCoinMultiplier(d, ctx)),
					Upgrades.tierText(total)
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
					Kit.label(card, Upgrades.effectText(upg.id, level, maxed), {
						name = "Effect",
						size = UDim2.new(1, -240, 0, 18),
						pos = UDim2.fromOffset(68, 30),
						align = "left",
						textSize = 14,
						wrap = false,
						font = Theme.FontBody,
						color = C.inkSoft,
						rich = true,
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
					})
					Kit.onClick(b, function()
						local totalBefore = Stats.upgradeTotal(State.data, eq.id)
						local ok, data = Net.callOnce("BuyUpgrade", upg.id)
						if ok then
							local newLevel = if type(data) == "table" and data.level then data.level else level + 1
							Upgrades.celebrate(card, b, upg, newLevel, totalBefore)
						end
					end)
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
