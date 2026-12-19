--!strict
-- Admin-Events: Der Besitzer des Spiels startet hier Wetter-Events für ALLE Server weltweit.
-- Der Knopf im Menü erscheint nur für Admins (Attribut "Admin"); der Server prüft jede Aktion
-- selbst (AdminLiveEvent), das Fenster allein gibt keine Rechte.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LiveEvents = require(Shared.Config.LiveEvents)
local LiveSchedule = require(Shared.Logic.LiveSchedule)
local Format = require(Shared.Logic.Format)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors

local Admin = {}

Admin.Durations = { 3, 5, 10, 15, 30 } -- Minuten
Admin.selected = 10

function Admin.statusText(): string
	local now = State.now()
	local lines = {}
	local e = State.activeLive()
	if e and State.live then
		table.insert(
			lines,
			string.format(
				"Jetzt: %s %s (%s) – noch %s%s",
				e.icon,
				e.name,
				e.effect,
				Format.time(State.live.endsAt - now),
				if State.live.admin then "  •  Admin-Event" else "  •  Zeitplan"
			)
		)
	else
		table.insert(lines, "Jetzt: kein Wetter-Event")
	end
	local nextE, startsAt = LiveSchedule.nextAfter(now)
	if nextE then
		table.insert(
			lines,
			string.format(
				"Nächstes automatisches Wetter: %s %s in %s",
				nextE.icon,
				nextE.name,
				Format.time(startsAt - now)
			)
		)
	end
	return table.concat(lines, "\n")
end

function Admin.def()
	return {
		id = "admin",
		title = "Admin-Events",
		icon = "🛠️",
		color = C.dark,
		size = Vector2.new(860, 560),
		build = function(body: Frame)
			local status = Kit.label(body, "", {
				name = "Status",
				size = UDim2.new(1, -20, 0, 64),
				pos = UDim2.fromOffset(10, 0),
				textSize = 18,
				scaled = true,
				bg = C.cardAlt,
			})
			Kit.corner(status, 12)

			-- Dauer
			local durRow =
				Kit.frame(body, { name = "Durations", size = UDim2.new(1, -20, 0, 48), pos = UDim2.fromOffset(10, 74) })
			Kit.list(durRow, "x", 8, Enum.HorizontalAlignment.Center)
			Kit.label(durRow, "Dauer:", { size = UDim2.fromOffset(90, 44), textSize = 20, order = 0 })
			local chips: { [number]: TextButton } = {}
			local function paintChips()
				for minutes, b in pairs(chips) do
					Kit.setColor(b, if minutes == Admin.selected then C.green else C.gray)
				end
			end
			for i, minutes in ipairs(Admin.Durations) do
				local b = Kit.button(durRow, minutes .. " Min", {
					name = "Dur" .. minutes,
					size = UDim2.fromOffset(100, 44),
					textSize = 18,
					order = i,
					onClick = function()
						Admin.selected = minutes
						paintChips()
					end,
				})
				chips[minutes] = b
			end
			paintChips()

			-- Events
			local grid = Kit.frame(body, {
				name = "Events",
				size = UDim2.new(1, -20, 0, 196),
				pos = UDim2.fromOffset(10, 130),
			})
			Kit.grid(grid, Vector2.new(260, 92), 10)
			local result = Kit.label(body, "", {
				name = "Result",
				size = UDim2.new(1, -20, 0, 34),
				pos = UDim2.fromOffset(10, 334),
				textSize = 18,
				scaled = true,
			})
			for _, e in ipairs(LiveEvents.List) do
				local text = string.format('%s %s\n<font size="16">%s</font>', e.icon, e.name, e.effect)
				local b = Kit.button(grid, text, {
					name = "Start_" .. e.id,
					color = Theme.hex(e.color),
					textSize = 22,
					order = e.order,
					onClick = function()
						local ok, data, err = Net.callOnce("AdminLiveEvent", "start", e.id, Admin.selected * 60)
						if ok and data then
							result.Text = string.format("✅ %s %s läuft jetzt auf allen Servern.", e.icon, e.name)
							result.TextColor3 = Theme.darken(C.green, 0.25)
							State.setLive(data)
						elseif err then
							result.Text = "❌ " .. err
							result.TextColor3 = C.red
						end
					end,
				})
				b.Size = UDim2.fromOffset(260, 92)
			end

			Kit.button(body, "⏹ Admin-Event beenden", {
				name = "Stop",
				size = UDim2.fromOffset(300, 56),
				pos = UDim2.new(0.5, 0, 0, 376),
				anchor = Vector2.new(0.5, 0),
				color = C.red,
				textSize = 22,
				onClick = function()
					local ok, data, err = Net.callOnce("AdminLiveEvent", "stop")
					if ok then
						result.Text = "⏹ Admin-Event beendet."
						result.TextColor3 = C.ink
						State.setLive(data)
					elseif err then
						result.Text = "❌ " .. err
						result.TextColor3 = C.red
					end
				end,
			})
			Kit.label(
				body,
				"Gilt sofort auf allen Servern weltweit. Ein Admin-Event hat Vorrang vor dem automatischen Wetter. "
					.. "Automatisch kommt etwa jede Stunde mit 60 % Chance ein Wetter-Event (Galaxie ist selten).",
				{
					name = "Note",
					size = UDim2.new(1, -20, 0, 54),
					pos = UDim2.new(0, 10, 1, -58),
					textSize = 16,
					scaled = true,
					color = C.inkSoft,
				}
			)

			local function refresh(_args: any?)
				status.Text = Admin.statusText()
			end
			local elapsed = 0
			RunService.Heartbeat:Connect(function(dt: number)
				elapsed += dt
				if elapsed >= 1 and body.Parent ~= nil then
					elapsed = 0
					refresh()
				end
			end)
			return { refresh = refresh, watch = { "live", "session" } }
		end,
	}
end

return Admin
