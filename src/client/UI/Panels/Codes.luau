--!strict
-- Codes einlösen: Eingabefeld + Knopf. Geprüft und gutgeschrieben wird nur auf dem Server
-- (RedeemCode); welche Codes es gibt, weiß der Client nicht.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)
local Sound = require(Core.Sound)

local C = Theme.Colors

local Codes = {}

function Codes.def()
	return {
		id = "codes",
		title = "Codes",
		icon = "🎟️",
		color = C.pink,
		size = Vector2.new(640, 440),
		build = function(body: Frame)
			Kit.label(body, "Hast du einen Code? Gib ihn hier ein und hol dir deine Belohnung!", {
				name = "Intro",
				size = UDim2.new(1, -20, 0, 50),
				pos = UDim2.fromOffset(10, 0),
				textSize = 20,
				scaled = true,
			})
			local input = Kit.textBox(body, {
				name = "CodeInput",
				placeholder = "CODE EINGEBEN",
				size = UDim2.new(1, -200, 0, 60),
				pos = UDim2.fromOffset(10, 62),
				textSize = 26,
			})
			local result = Kit.label(body, "", {
				name = "Result",
				size = UDim2.new(1, -20, 0, 44),
				pos = UDim2.fromOffset(10, 132),
				textSize = 20,
				scaled = true,
			})
			local function redeem()
				local text = input.Text
				if string.gsub(text, "%s", "") == "" then
					result.Text = "Bitte gib zuerst einen Code ein."
					result.TextColor3 = C.red
					return
				end
				local ok, data, err = Net.callOnce("RedeemCode", string.sub(text, 1, 64))
				if ok and data then
					input.Text = ""
					result.Text = "✅ " .. tostring(data.text or "Code eingelöst!")
					result.TextColor3 = Theme.darken(C.green, 0.25)
					Notify.float("🎟️ " .. tostring(data.code), C.pink)
					Sound.play("gem")
				elseif err then
					result.Text = "❌ " .. err
					result.TextColor3 = C.red
				end
			end
			Kit.button(body, "Einlösen", {
				name = "Redeem",
				size = UDim2.fromOffset(170, 60),
				pos = UDim2.new(1, -10, 0, 62),
				anchor = Vector2.new(1, 0),
				color = C.green,
				textSize = 24,
				onClick = redeem,
			})
			input.FocusLost:Connect(function(enterPressed: boolean)
				if enterPressed then
					task.spawn(redeem)
				end
			end)
			local redeemed = Kit.label(body, "", {
				name = "Redeemed",
				size = UDim2.new(1, -20, 0, 60),
				pos = UDim2.fromOffset(10, 186),
				textSize = 17,
				scaled = true,
				color = C.inkSoft,
			})
			local hint = Kit.label(body, "💡 " .. GameConfig.Codes.Hint, {
				name = "Hint",
				size = UDim2.new(1, -20, 0, 70),
				pos = UDim2.new(0, 10, 1, -76),
				textSize = 18,
				scaled = true,
				bg = C.cardAlt,
			})
			Kit.corner(hint, 12)

			local function refresh(_args: any?)
				local list = {}
				for code in pairs(State.data and State.data.codes or {}) do
					table.insert(list, code)
				end
				table.sort(list)
				if #list == 0 then
					redeemed.Text = "Du hast noch keine Codes eingelöst."
				else
					redeemed.Text = string.format("Eingelöst (%d): %s", #list, table.concat(list, ", "))
				end
			end
			return { refresh = refresh, watch = { "codes" } }
		end,
	}
end

return Codes
