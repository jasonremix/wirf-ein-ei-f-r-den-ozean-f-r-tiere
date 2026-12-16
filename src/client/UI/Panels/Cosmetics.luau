--!strict
-- Kosmetik: Titel (über dem Kopf), Ei-Spuren, Ei-Skins und Katapult-Farben. Freischalten über
-- Erfolge, Gems, Events oder VIP. Rein optisch – kein Einfluss auf das Gleichgewicht.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared.Config.Cosmetics)
local Events = require(Shared.Config.Events)
local Format = require(Shared.Logic.Format)
local EggModels = require(Shared.Visual.EggModels)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors

local CosmeticsPanel = {}

local UNLOCK_TEXT = {
	level = "Erreiche Level %s",
	throws = "Wirf %s Eier",
	bestDistance = "Wirf %s m weit",
	hatched = "Lass %s Tiere schlüpfen",
	rebirths = "Erreiche %s Rebirths",
	trades = "Schließe %s Handel ab",
}

function CosmeticsPanel.requirement(c: any): string
	if c.vipOnly then
		return "👑 Nur für VIP"
	end
	if c.unlock then
		local fmt = UNLOCK_TEXT[c.unlock.kind] or "%s"
		return string.format(fmt, Format.number(c.unlock.value))
	end
	if c.event then
		local e = Events.ById[c.event]
		return "🎉 Event: " .. (e and e.name or c.event)
	end
	return ""
end

function CosmeticsPanel.def()
	return {
		id = "cosmetics",
		title = "Stil & Kosmetik",
		icon = "🎨",
		color = Theme.hex("#FF8AD8"),
		size = Vector2.new(940, 580),
		build = function(body: Frame)
			local slot = "title"
			local status: { [string]: boolean } = {}
			local content =
				Kit.scroll(body, { name = "Content", size = UDim2.new(1, 0, 1, -50), pos = UDim2.fromOffset(0, 50) })
			Kit.grid(content, Vector2.new(214, 200), 10)
			Kit.padding(content, 4)
			local refresh: (any?) -> ()
			local items = {}
			for _, s in ipairs(Cosmetics.Slots) do
				table.insert(items, { id = s, label = Cosmetics.SlotNames[s] })
			end
			Kit.tabs(body, items, function(id)
				slot = id
				refresh(nil)
			end, { size = UDim2.fromOffset(700, 42) })

			local function load()
				task.spawn(function()
					local ok, data = Net.callOnce("CosmeticStatus")
					if ok and data then
						status = data
						refresh(nil)
					end
				end)
			end

			refresh = function(_args: any?)
				local d = State.data
				Kit.clear(content)
				local order = 0
				for _, c in ipairs(Cosmetics.List) do
					if c.slot == slot then
						order += 1
						local equipped = d.cosmetics.equipped[c.slot] == c.id
						local unlocked = status[c.id] == true or d.cosmetics.owned[c.id] == true
						local card = Kit.card(content, {
							name = "Cos_" .. c.id,
							order = order,
							stroke = if equipped then C.green else C.panelDark,
							strokeThickness = if equipped then 5 else 3,
						})
						local color = Theme.hex(c.color or "#FFFFFF")
						-- Vorschau je Slot
						if c.slot == "title" then
							Kit.label(card, c.text or c.name, {
								size = UDim2.new(1, -16, 0, 60),
								pos = UDim2.fromOffset(8, 16),
								textSize = 26,
								scaled = true,
								color = color,
								stroke = true,
							})
						elseif c.slot == "eggSkin" then
							local vf = Kit.viewport(
								card,
								nil,
								{ size = UDim2.new(1, -20, 0, 84), pos = UDim2.fromOffset(10, 4) }
							)
							Kit.setViewportModel(vf, EggModels.build("egg_kokos", c.id), 180)
						else
							local bar = Kit.frame(card, {
								size = UDim2.new(1, -40, 0, 50),
								pos = UDim2.fromOffset(20, 22),
								color = color,
								radius = 14,
								stroke = true,
							})
							Kit.gradient(bar, color, Theme.hex(c.color2 or c.color or "#FFFFFF"), 0)
						end
						Kit.label(card, c.name, {
							size = UDim2.new(1, -16, 0, 24),
							pos = UDim2.fromOffset(8, 92),
							textSize = 18,
							scaled = true,
						})
						local req = if unlocked then "✔ Freigeschaltet" else CosmeticsPanel.requirement(c)
						Kit.label(card, req, {
							size = UDim2.new(1, -16, 0, 34),
							pos = UDim2.fromOffset(8, 116),
							textSize = 13,
							font = Theme.FontBody,
							color = C.inkSoft,
						})
						local text, color2, enabled = "", C.green, true
						if equipped then
							text, color2, enabled = "✔ Angelegt", C.gray, false
						elseif unlocked then
							text, color2 = "Anlegen", C.blue
						elseif c.price then
							text, color2 = string.format("Kaufen • %d 💎", c.price), C.green
							enabled = d.gems >= c.price
								and (not c.event or (State.activeEvent() ~= nil and State.activeEvent().id == c.event))
						else
							text, color2, enabled = "🔒 Gesperrt", C.gray, false
						end
						local b = Kit.button(card, text, {
							name = "Action",
							size = UDim2.new(1, -16, 0, 40),
							pos = UDim2.new(0, 8, 1, -48),
							color = color2,
							textSize = 16,
							onClick = function()
								if unlocked then
									Net.callOnce("EquipCosmetic", c.id)
								else
									if Net.callOnce("BuyCosmetic", c.id) then
										status[c.id] = true
									end
								end
							end,
						})
						Kit.setEnabled(b, enabled)
					end
				end
			end

			return {
				refresh = refresh,
				onOpen = function()
					load()
				end,
				watch = { "cosmetics", "gems", "level", "stats", "rebirths", "passes" },
			}
		end,
	}
end

return CosmeticsPanel
