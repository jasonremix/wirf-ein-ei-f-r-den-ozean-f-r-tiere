--!strict
-- Tägliche Belohnungen: 7-Tage-Kalender mit Serie. Die Serie reißt nach 48 Stunden ohne Abholung.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared.Config.Progression)
local GameConfig = require(Shared.Config.GameConfig)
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

local Daily = {}

-- Gleiche Logik wie EconomyActions.dailyStatus (Server)
function Daily.status(profile: any, now: number): (boolean, number, number, number)
	local d = profile.daily
	local since = now - d.last
	local available = d.last == 0 or since >= GameConfig.Daily.Cooldown
	local streak = d.streak
	if d.last ~= 0 and since >= GameConfig.Daily.StreakBreak then
		streak = 0
	end
	local nextDay = (streak % #Progression.Daily) + 1
	local wait = if available then 0 else GameConfig.Daily.Cooldown - since
	return available, nextDay, wait, streak
end

local ICONS = { coins = "🪙", gems = "💎", eggs = "🥚", boost = "🍀" }

function Daily.def()
	return {
		id = "daily",
		title = "Tägliche Belohnung",
		icon = "🎁",
		color = C.red,
		size = Vector2.new(940, 460),
		build = function(body: Frame)
			local row = Kit.frame(body, { name = "Days", size = UDim2.new(1, 0, 0, 220) })
			Kit.list(row, "x", 10, Enum.HorizontalAlignment.Center)
			local status = Kit.label(body, "", {
				name = "Status",
				size = UDim2.new(1, 0, 0, 40),
				pos = UDim2.fromOffset(0, 232),
				textSize = 20,
			})
			local claim = Kit.button(body, "🎁 Abholen!", {
				name = "Claim",
				size = UDim2.fromOffset(320, 70),
				pos = UDim2.new(0.5, 0, 1, -10),
				anchor = Vector2.new(0.5, 1),
				color = C.green,
				textSize = 28,
				onClick = function()
					local ok, data = Net.callOnce("ClaimDaily")
					if ok and data then
						local what = data.label or ""
						if data.kind == "coins" then
							what = Format.number(data.amount) .. " 🪙"
						elseif data.kind == "gems" then
							what = Format.number(data.amount) .. " 💎"
						elseif data.kind == "eggs" then
							what = data.amount .. " Eier"
						elseif data.kind == "boost" then
							what = "Glückstrank"
						end
						Notify.announce("🎁 Tag " .. data.day .. ": " .. what, "#FF6B6B")
					end
				end,
			})

			local function refresh(_args: any?)
				local d = State.data
				local available, nextDay, wait, streak = Daily.status(d, State.now())
				Kit.clear(row)
				for i, r in ipairs(Progression.Daily) do
					local claimedToday = i < nextDay
					local isNext = i == nextDay
					local card = Kit.frame(row, {
						name = "Day" .. i,
						size = UDim2.fromOffset(118, 210),
						color = if isNext
							then Theme.hex("#FFF2B8")
							elseif claimedToday then Theme.hex("#DFF7D8")
							else C.card,
						radius = 14,
						stroke = if isNext then C.orange else C.panelDark,
						strokeThickness = if isNext then 5 else 3,
						order = i,
					})
					Kit.label(
						card,
						"Tag " .. i,
						{ size = UDim2.new(1, 0, 0, 30), pos = UDim2.fromOffset(0, 6), textSize = 20 }
					)
					Kit.label(
						card,
						ICONS[r.kind] or "🎁",
						{ size = UDim2.new(1, 0, 0, 70), pos = UDim2.fromOffset(0, 40), textSize = 52 }
					)
					local amount = r.label
					if r.kind == "coins" then
						amount = Format.number(Formulas.dailyCoins(r.amount, Stats.highestWorldIndex(d), d.rebirths))
							.. " 🪙"
					elseif r.kind == "gems" and State.has("vip") then
						amount = (r.amount * 2) .. " 💎 (VIP)"
					end
					Kit.label(card, amount, {
						size = UDim2.new(1, -10, 0, 50),
						pos = UDim2.fromOffset(5, 116),
						textSize = 16,
						scaled = true,
					})
					if claimedToday then
						Kit.label(card, "✔", {
							size = UDim2.new(1, 0, 0, 34),
							pos = UDim2.new(0, 0, 1, -40),
							textSize = 28,
							color = Theme.darken(C.green, 0.2),
						})
					end
				end
				if available then
					status.Text = string.format("Serie: %d Tag(e) – Tag %d wartet auf dich!", streak, nextDay)
				else
					status.Text = string.format("Nächste Belohnung in %s  •  Serie: %d", Format.time(wait), streak)
				end
				Kit.setEnabled(claim, available)
			end

			return { refresh = refresh, watch = { "daily", "session", "worlds", "rebirths", "passes" } }
		end,
	}
end

return Daily
