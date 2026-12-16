--!strict
-- Bestenlisten (global, über DataStore-OrderedStores; alle 60 s vom Server aktualisiert).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Logic.Format)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors

local LeaderboardsPanel = {}

function LeaderboardsPanel.formatValue(format: string, value: number): string
	if format == "distance" then
		return Format.distance(value)
	elseif format == "int" then
		return Format.grouped(math.floor(value))
	end
	return Format.number(value)
end

local MEDALS = { "🥇", "🥈", "🥉" }

function LeaderboardsPanel.def()
	return {
		id = "leaderboards",
		title = "Bestenlisten",
		icon = "🏆",
		color = C.orange,
		size = Vector2.new(820, 580),
		build = function(body: Frame)
			local current: string? = nil
			local tabsHolder = Kit.frame(body, { name = "TabsHolder", size = UDim2.new(1, 0, 0, 44) })
			local list =
				Kit.scroll(body, { name = "Entries", size = UDim2.new(1, 0, 1, -54), pos = UDim2.fromOffset(0, 54) })
			Kit.list(list, "y", 6)
			local tabIds = ""
			local refresh: (any?) -> ()

			local function boardById(id: string?): any
				for _, b in ipairs(State.leaderboards) do
					if b.id == id then
						return b
					end
				end
				return State.leaderboards[1]
			end

			refresh = function(_args: any?)
				local boards = State.leaderboards
				local ids = {}
				for _, b in ipairs(boards) do
					table.insert(ids, b.id)
				end
				local key = table.concat(ids, ",")
				if key ~= tabIds then
					tabIds = key
					Kit.clear(tabsHolder)
					local items = {}
					for _, b in ipairs(boards) do
						table.insert(items, { id = b.id, label = b.icon .. " " .. b.title })
					end
					if #items > 0 then
						local t = Kit.tabs(tabsHolder, items, function(id)
							current = id
							refresh()
						end, { size = UDim2.new(1, 0, 1, 0) })
						for _, b in pairs(t.buttons) do
							b.TextSize = 14
						end
						if current then
							for _, it in ipairs(items) do
								if it.id == current then
									t.select(current)
									return
								end
							end
						end
						current = items[1].id
					end
				end
				Kit.clear(list)
				local board = boardById(current)
				if not board then
					Kit.label(
						list,
						"Bestenlisten werden geladen …",
						{ size = UDim2.new(1, -12, 0, 60), textSize = 20 }
					)
					return
				end
				local myId = Players.LocalPlayer.UserId
				if #board.entries == 0 then
					Kit.label(list, "Noch keine Einträge – sei die erste Person auf der Liste!", {
						size = UDim2.new(1, -12, 0, 60),
						textSize = 18,
					})
				end
				for i, e in ipairs(board.entries) do
					local mine = e.userId == myId
					local row = Kit.card(list, {
						name = "Rank" .. e.rank,
						size = UDim2.new(1, -12, 0, 46),
						order = i,
						color = if mine then Theme.hex("#FFF2B8") elseif e.rank <= 3 then C.cardAlt else C.card,
					})
					Kit.label(row, MEDALS[e.rank] or ("#" .. e.rank), {
						size = UDim2.fromOffset(64, 46),
						textSize = if e.rank <= 3 then 28 else 18,
					})
					Kit.label(row, e.name, {
						size = UDim2.new(1, -300, 1, 0),
						pos = UDim2.fromOffset(70, 0),
						align = "left",
						textSize = 18,
					})
					Kit.label(row, LeaderboardsPanel.formatValue(board.format, e.value), {
						size = UDim2.fromOffset(210, 46),
						pos = UDim2.new(1, -16, 0, 0),
						anchor = Vector2.new(1, 0),
						align = "right",
						textSize = 18,
						color = Theme.darken(C.orange, 0.2),
					})
				end
			end

			return {
				refresh = refresh,
				onOpen = function()
					if #State.leaderboards == 0 then
						Net.spawn("GetLeaderboards", function(ok, data)
							if ok and data then
								State.setLeaderboards(data)
							end
						end)
					end
				end,
				watch = { "leaderboards" },
			}
		end,
	}
end

return LeaderboardsPanel
