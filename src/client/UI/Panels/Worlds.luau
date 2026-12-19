--!strict
-- Weltkarte: alle sechs Welten mit Biom, Multiplikatoren und Freischaltbedingungen.
-- Freischalten und Reisen (die eigene Insel zieht mit um).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared.Config.Worlds)
local Format = require(Shared.Logic.Format)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors

local WorldsPanel = {}

function WorldsPanel.def()
	return {
		id = "worlds",
		title = "Weltkarte",
		icon = "🗺️",
		color = C.purple,
		size = Vector2.new(1000, 590),
		build = function(body: Frame)
			local info: { [string]: any } = {}
			local focus: string? = nil
			local grid = Kit.frame(body, { name = "Grid", size = UDim2.fromScale(1, 1) })
			Kit.grid(grid, Vector2.new(312, 240), 10) -- 3 × 2 Karten passen ins Fenster
			local refresh: (any?) -> ()

			local lastLoad = 0
			local function load()
				lastLoad = os.clock()
				task.spawn(function()
					local ok, data = Net.callOnce("WorldInfo")
					if ok and data then
						info = data
						refresh(nil)
					end
				end)
			end

			refresh = function(_args: any?)
				local d = State.data
				-- Bedingungen kommen vom Server; bei Änderungen (Münzen, Level …) gelegentlich neu laden
				if os.clock() - lastLoad > 3 then
					load()
				end
				Kit.clear(grid)
				for i, w in ipairs(Worlds.List) do
					local unlocked = d.worlds.unlocked[w.id] == true
					local current = d.worlds.current == w.id
					local wi = info[w.id]
					local card = Kit.frame(grid, {
						name = "World_" .. w.id,
						color = Theme.hex(w.groundTopColor),
						radius = 18,
						stroke = if focus == w.id then C.yellow elseif current then C.green else C.outline,
						strokeThickness = if focus == w.id or current then 5 else 3,
						order = i,
						clip = true,
					})
					Kit.gradient(card, Theme.lighten(Theme.hex(w.accentColor), 0.3), Theme.hex(w.oceanColor), 90)
					Kit.label(card, w.icon .. " " .. w.name, {
						size = UDim2.new(1, -16, 0, 34),
						pos = UDim2.fromOffset(8, 6),
						textSize = 24,
						scaled = true,
						color = C.white,
						stroke = true,
					})
					Kit.label(card, w.description, {
						size = UDim2.new(1, -16, 0, 60),
						pos = UDim2.fromOffset(8, 42),
						textSize = 14,
						font = Theme.FontBody,
						color = C.white,
						stroke = true,
					})
					Kit.label(
						card,
						string.format(
							"🪙 Würfe ×%s   •   💰 Tiere ×%s",
							Format.number(w.coinMultiplier),
							Format.number(w.incomeMultiplier)
						),
						{
							size = UDim2.new(1, -16, 0, 22),
							pos = UDim2.fromOffset(8, 104),
							textSize = 15,
							color = C.white,
							stroke = true,
						}
					)
					local reqText = ""
					if not unlocked then
						if wi and #wi.missing > 0 then
							reqText = "• " .. table.concat(wi.missing, "\n• ")
						elseif not wi then
							reqText = "Bedingungen werden geladen …"
						end
					else
						local best = d.stats.bestByWorld[w.id] or 0
						reqText = "🏆 Bestweite hier: " .. Format.distance(best)
					end
					Kit.label(card, reqText, {
						name = "Requirements",
						size = UDim2.new(1, -16, 0, 58),
						pos = UDim2.fromOffset(8, 128),
						textSize = 13,
						font = Theme.FontBody,
						color = C.white,
						stroke = true,
						valign = "top",
						align = "left",
					})
					local text, color = "", C.green
					if current then
						text, color = "✔ Du bist hier", C.gray
					elseif unlocked then
						text, color = "✈️ Reisen", C.blue
					elseif wi and wi.ready then
						text, color = "🔓 Freischalten • " .. Format.number(w.unlock.coins) .. " 🪙", C.green
					else
						text, color = "🔒 Gesperrt", C.gray
					end
					local b = Kit.button(card, text, {
						name = "Action",
						size = UDim2.new(1, -16, 0, 42),
						pos = UDim2.new(0, 8, 1, -50),
						color = color,
						textSize = 16,
						onClick = function()
							if unlocked and not current then
								if Net.callOnce("Travel", w.id) then
									Notify.toast("✈️ Willkommen in " .. w.name .. "!", "success")
									local Panels = require(UI.Panels)
									Panels.close()
								end
							elseif not unlocked then
								Notify.confirm(
									"Welt freischalten?",
									string.format(
										"%s %s für %s 🪙 freischalten? Deine Insel zieht mit um.",
										w.icon,
										w.name,
										Format.number(w.unlock.coins)
									),
									"Freischalten",
									function()
										if Net.callOnce("UnlockWorld", w.id) then
											Notify.announce(
												"🎉 Neue Welt: " .. w.icon .. " " .. w.name .. "!",
												w.accentColor
											)
											load()
										end
									end
								)
							end
						end,
					})
					Kit.setEnabled(b, (unlocked and not current) or (not unlocked and wi ~= nil and wi.ready == true))
				end
			end

			return {
				refresh = refresh,
				onOpen = function(args: any?)
					focus = args and args.world or nil
					load()
				end,
				watch = { "worlds", "coins", "level", "rebirths", "stats" },
			}
		end,
	}
end

return WorldsPanel
