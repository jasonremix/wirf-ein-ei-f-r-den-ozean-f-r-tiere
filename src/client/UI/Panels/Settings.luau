--!strict
-- Einstellungen (serverseitig gespeichert) und Spielerstatistiken.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Logic.Format)
local Stats = require(Shared.Logic.Stats)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors

local SettingsPanel = {}

local TOGGLES = {
	{ key = "music", label = "🎵 Musik" },
	{ key = "sfx", label = "🔊 Soundeffekte" },
	{ key = "trajectory", label = "📈 Flugbahn-Vorschau" },
	{ key = "followCam", label = "🎥 Kamera folgt dem Ei" },
	{ key = "showOtherPets", label = "🐾 Tiere anderer Spieler zeigen" },
	{ key = "lowGraphics", label = "⚡ Wenig Grafik (mehr Leistung)" },
	{ key = "showHints", label = "💡 Ziele & Tipps anzeigen" },
	{ key = "autoThrow", label = "🤖 Auto-Wurf", pass = "autoThrow" },
}

-- Der Server prüft und speichert; Fehler meldet Net.call als Hinweis, der Daten-Patch
-- "settings" baut die Liste danach mit dem bestätigten Wert neu auf.
function SettingsPanel.set(key: string, value: any)
	Net.call("SetSetting", key, value)
end

function SettingsPanel.def()
	return {
		id = "settings",
		title = "Einstellungen",
		icon = "⚙️",
		color = C.gray,
		size = Vector2.new(900, 560),
		build = function(body: Frame)
			local left = Kit.scroll(body, { name = "Options", size = UDim2.new(0.55, -6, 1, 0) })
			Kit.list(left, "y", 6)
			Kit.padding(left, 6)
			local right = Kit.card(body, {
				name = "Stats",
				size = UDim2.new(0.45, -6, 1, 0),
				pos = UDim2.new(1, 0, 0, 0),
				anchor = Vector2.new(1, 0),
			})
			local statsLabel = Kit.label(right, "", {
				name = "Text",
				size = UDim2.new(1, -24, 1, -20),
				pos = UDim2.fromOffset(12, 10),
				align = "left",
				valign = "top",
				textSize = 15,
				font = Theme.FontBody,
				rich = true,
			})

			local function refresh(_args: any?)
				local d = State.data
				local st = d.settings
				Kit.clear(left)
				for i, t in ipairs(TOGGLES) do
					if t.pass and not State.has(t.pass) then
						local row =
							Kit.frame(left, { name = "Toggle_" .. t.key, size = UDim2.new(1, -12, 0, 44), order = i })
						Kit.label(row, t.label, { size = UDim2.new(1, -170, 1, 0), align = "left", textSize = 18 })
						Kit.button(row, "Gamepass", {
							name = "Shop",
							size = UDim2.fromOffset(150, 38),
							pos = UDim2.new(1, 0, 0.5, 0),
							anchor = Vector2.new(1, 0.5),
							color = C.purple,
							textSize = 16,
							onClick = function()
								local Panels = require(UI.Panels) :: any
								Panels.open("shop", { tab = "passes", focus = t.pass })
							end,
						})
					else
						local row = Kit.toggle(left, t.label, st[t.key] == true, function(v)
							SettingsPanel.set(t.key, v)
						end, i)
						row.Name = "Toggle_" .. t.key
						row.Size = UDim2.new(1, -12, 0, 44)
					end
				end
				local s1 = Kit.stepper(left, "Musik-Lautstärke", st.musicVolume, 0.1, function(v)
					SettingsPanel.set("musicVolume", v)
				end, 20)
				s1.Name = "Stepper_musicVolume"
				s1.Size = UDim2.new(1, -12, 0, 44)
				local s2 = Kit.stepper(left, "Effekt-Lautstärke", st.sfxVolume, 0.1, function(v)
					SettingsPanel.set("sfxVolume", v)
				end, 21)
				s2.Name = "Stepper_sfxVolume"
				s2.Size = UDim2.new(1, -12, 0, 44)
				if State.mockData then
					Kit.label(
						left,
						"⚠️ Testmodus: Spielstände werden nicht dauerhaft gespeichert (Studio ohne API-Zugriff).",
						{
							name = "MockWarning",
							size = UDim2.new(1, -12, 0, 50),
							textSize = 14,
							font = Theme.FontBody,
							color = C.red,
							order = 30,
						}
					)
				end

				local sum = Stats.summary(d, State.statsCtx())
				local s = d.stats
				statsLabel.Text = table.concat({
					"<b>📊 Statistiken</b>",
					"Würfe: " .. Format.grouped(s.throws),
					"Bester Wurf: " .. Format.distance(s.bestDistance),
					"Gesamtstrecke: " .. Format.distance(s.totalDistance),
					"Geschlüpfte Tiere: " .. Format.grouped(s.hatched),
					"Evolutionen: " .. Format.grouped(s.evolutions),
					"Handel: " .. Format.grouped(s.trades),
					"Inselbesuche: " .. Format.grouped(s.visits) .. "  •  ❤️ " .. Format.grouped(d.island.likes),
					"Spielzeit: " .. Format.time(s.playTime),
					"Insgesamt verdient: " .. Format.number(d.totalCoins) .. " 🪙",
					"",
					"<b>⚙️ Werte</b>",
					"Wurf-Münzen: ×" .. string.format("%.2f", sum.throwCoinMultiplier),
					"Einkommen: " .. Format.number(sum.incomePerSecond) .. "/s",
					"Glück: ×" .. string.format("%.2f", sum.luck),
					"Startgeschwindigkeit: " .. string.format("%.1f", sum.launchSpeed) .. " m/s",
					"Nachladen: " .. string.format("%.1f", sum.reload) .. " s",
					"Tiere: " .. sum.petCount .. " / " .. sum.petSlots .. "  •  Team: " .. sum.equipSlots,
					"Offline: " .. string.format("%.0f", sum.offlineHours) .. " h zu " .. Format.percent(
						sum.offlineRate
					),
				}, "\n")
			end

			return { refresh = refresh, watch = { "settings", "stats", "passes", "perks", "pets", "session" } }
		end,
	}
end

return SettingsPanel
