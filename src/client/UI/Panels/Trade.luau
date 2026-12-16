--!strict
-- Handel: Spieler auf dem Server anfragen, Angebote (bis zu 9 Tiere + Gems) zusammenstellen,
-- beide bestätigen, Countdown läuft – jede Änderung setzt die Bestätigungen zurück.
-- Der Server prüft und führt den Tausch atomar aus; der Client zeigt nur an.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Animals = require(Shared.Config.Animals)
local Rarities = require(Shared.Config.Rarities)
local Progression = require(Shared.Config.Progression)
local GameConfig = require(Shared.Config.GameConfig)
local Format = require(Shared.Logic.Format)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)
local Signal = require(Core.Signal)

local C = Theme.Colors

local Trade = {}

-- Aktuelle Sitzung (TradeUpdate) und offene Anfragen an mich
Trade.session = nil :: any
Trade.requests = {} :: { [number]: { name: string, expires: number } }
Trade.changed = Signal.new()

function Trade.onUpdate(payload: any)
	Trade.session = payload
	Trade.requests = {}
	Trade.changed:Fire()
end

function Trade.onClosed(payload: any)
	if Trade.session and payload and Trade.session.id ~= payload.id then
		return
	end
	Trade.session = nil
	Trade.changed:Fire()
	if payload and not payload.success and payload.reason then
		Notify.toast(payload.reason, "info")
	end
end

function Trade.onRequest(payload: any)
	Trade.requests[payload.userId] = { name = payload.name, expires = payload.expires }
	Trade.changed:Fire()
	Notify.popup({
		title = "Handelsanfrage",
		icon = "🤝",
		text = payload.name .. " möchte mit dir handeln!",
		buttons = {
			{
				text = "Ablehnen",
				color = C.red,
				onClick = function()
					Trade.requests[payload.userId] = nil
					Net.call("TradeRespond", payload.userId, false)
					Trade.changed:Fire()
				end,
			},
			{
				text = "Annehmen",
				color = C.green,
				onClick = function()
					Trade.requests[payload.userId] = nil
					local ok = Net.call("TradeRespond", payload.userId, true)
					Trade.changed:Fire()
					if ok then
						local Panels = require(UI.Panels) :: any
						Panels.open("trade")
					end
				end,
			},
		},
	})
end

function Trade.onDone(payload: any)
	Trade.session = nil
	Trade.changed:Fire()
	local n = payload and payload.received and #payload.received or 0
	Notify.announce(
		string.format("🤝 Handel mit %s abgeschlossen! %d Tier(e) erhalten", payload.partner or "?", n),
		"#3DDC97"
	)
end

function Trade.pendingCount(): number
	local n = 0
	local now = State.now()
	for _, r in pairs(Trade.requests) do
		if r.expires > now then
			n += 1
		end
	end
	return n
end

local function petLine(p: any): string
	local a = Animals.ById[p.id]
	local tier = Progression.Evolution[(p.evo or 0) + 1]
	local name = if a then a.name else p.id
	if tier and (p.evo or 0) > 0 then
		name = tier.name .. " " .. name
	end
	local r = a and Rarities.ById[a.rarity]
	return string.format('<font color="%s">●</font> %s', if r then r.color else "#FFFFFF", name)
end

function Trade.def()
	return {
		id = "trade",
		title = "Handeln",
		icon = "🤝",
		color = C.green,
		size = Vector2.new(1000, 600),
		build = function(body: Frame)
			local content = Kit.frame(body, { name = "Content", size = UDim2.fromScale(1, 1) })
			local selected: { [string]: boolean } = {}
			local gems = 0
			local lastVersion = -1

			local function sendOffer()
				local list = {}
				for uid in pairs(selected) do
					table.insert(list, uid)
				end
				table.sort(list)
				Net.call("TradeSetOffer", list, gems)
			end

			local function buildLobby()
				Kit.label(
					content,
					"Wähle einen Spieler für einen Handel (ab Level " .. GameConfig.Trade.MinLevel .. ")",
					{
						size = UDim2.new(1, 0, 0, 34),
						textSize = 20,
					}
				)
				local s = Kit.scroll(
					content,
					{ name = "Players", size = UDim2.new(1, 0, 1, -44), pos = UDim2.fromOffset(0, 44) }
				)
				Kit.list(s, "y", 8)
				local me = Players.LocalPlayer
				local count = 0
				for _, p in ipairs(Players:GetPlayers()) do
					if p ~= me then
						count += 1
						local row = Kit.card(
							s,
							{ name = "Player_" .. p.UserId, size = UDim2.new(1, -12, 0, 60), order = count }
						)
						Kit.label(row, p.DisplayName, {
							size = UDim2.new(1, -360, 1, 0),
							pos = UDim2.fromOffset(16, 0),
							align = "left",
							textSize = 20,
						})
						local lvl = p:GetAttribute("Level")
						Kit.label(row, if lvl then "Lv. " .. tostring(lvl) else "", {
							size = UDim2.fromOffset(100, 60),
							pos = UDim2.new(1, -330, 0, 0),
							textSize = 16,
							color = C.inkSoft,
						})
						local incoming = Trade.requests[p.UserId]
						if incoming and incoming.expires > State.now() then
							Kit.button(row, "Annehmen", {
								name = "Accept",
								size = UDim2.fromOffset(200, 46),
								pos = UDim2.new(1, -10, 0.5, 0),
								anchor = Vector2.new(1, 0.5),
								color = C.green,
								textSize = 18,
								onClick = function()
									Trade.requests[p.UserId] = nil
									Net.call("TradeRespond", p.UserId, true)
								end,
							})
						else
							Kit.button(row, "Anfragen", {
								name = "Request",
								size = UDim2.fromOffset(200, 46),
								pos = UDim2.new(1, -10, 0.5, 0),
								anchor = Vector2.new(1, 0.5),
								color = C.blue,
								textSize = 18,
								onClick = function()
									local ok = Net.callOnce("TradeRequest", p.UserId)
									if ok then
										Notify.toast("Anfrage an " .. p.DisplayName .. " gesendet", "info")
									end
								end,
							})
						end
					end
				end
				if count == 0 then
					Kit.label(s, "Keine anderen Spieler auf diesem Server.", {
						size = UDim2.new(1, -12, 0, 50),
						textSize = 18,
						color = C.inkSoft,
					})
				end
			end

			local function offerColumn(
				parent: Instance,
				title: string,
				offer: any,
				ready: boolean,
				pos: UDim2,
				name: string
			)
				local col = Kit.card(parent, { name = name, size = UDim2.new(0.5, -6, 0, 220), pos = pos })
				Kit.label(col, title .. (if ready then "  ✔ bereit" else ""), {
					size = UDim2.new(1, -16, 0, 30),
					pos = UDim2.fromOffset(8, 4),
					align = "left",
					textSize = 19,
					color = if ready then Theme.darken(C.green, 0.25) else C.ink,
				})
				local lines = {}
				for _, p in ipairs(offer.pets) do
					table.insert(lines, petLine(p))
				end
				if offer.gems > 0 then
					table.insert(lines, "💎 " .. Format.number(offer.gems) .. " Gems")
				end
				if #lines == 0 then
					table.insert(lines, '<font color="#9A8A78">(noch nichts angeboten)</font>')
				end
				Kit.label(col, table.concat(lines, "\n"), {
					name = "Items",
					size = UDim2.new(1, -16, 1, -40),
					pos = UDim2.fromOffset(8, 36),
					align = "left",
					valign = "top",
					textSize = 15,
					font = Theme.FontBody,
					rich = true,
				})
			end

			local function buildSession(s: any)
				if s.version ~= lastVersion then
					-- Server-Stand übernehmen (z. B. nach Zurücksetzen)
					selected = {}
					for _, p in ipairs(s.mine.pets) do
						selected[p.uid] = true
					end
					gems = s.mine.gems
					lastVersion = s.version
				end
				offerColumn(content, "Dein Angebot", s.mine, s.myReady, UDim2.new(), "Mine")
				offerColumn(
					content,
					s.partner.name .. "s Angebot",
					s.theirs,
					s.theirReady,
					UDim2.new(0.5, 6, 0, 0),
					"Theirs"
				)

				-- Auswahl eigener Tiere
				local pick = Kit.scroll(content, {
					name = "MyPets",
					size = UDim2.new(1, -260, 1, -232),
					pos = UDim2.fromOffset(0, 232),
				})
				Kit.grid(pick, Vector2.new(170, 54), 6)
				local list = {}
				for uid, pet in pairs(State.data.pets) do
					table.insert(list, { uid = uid, pet = pet })
				end
				table.sort(list, function(a, b)
					local ra = Animals.ById[a.pet.id]
					local rb = Animals.ById[b.pet.id]
					local oa = if ra then Rarities.ById[ra.rarity].order else 0
					local ob = if rb then Rarities.ById[rb.rarity].order else 0
					if oa ~= ob then
						return oa > ob
					end
					return a.uid < b.uid
				end)
				local count = 0
				for _ in pairs(selected) do
					count += 1
				end
				for i, entry in ipairs(list) do
					local pet = entry.pet
					local a = Animals.ById[pet.id]
					local isSel = selected[entry.uid] == true
					local tradable = not pet.locked
					local b = Kit.button(
						pick,
						(if a then a.name else pet.id) .. (if (pet.evo or 0) > 0 then " ★" .. pet.evo else ""),
						{
							name = "Pet_" .. entry.uid,
							color = if isSel then C.green elseif tradable then C.cardAlt else C.gray,
							textColor = C.ink,
							textSize = 14,
							order = i,
							onClick = function()
								if selected[entry.uid] then
									selected[entry.uid] = nil
								elseif count < GameConfig.Trade.MaxPetsPerSide then
									selected[entry.uid] = true
								else
									Notify.toast(
										"Höchstens " .. GameConfig.Trade.MaxPetsPerSide .. " Tiere pro Handel",
										"error"
									)
									return
								end
								sendOffer()
							end,
						}
					)
					Kit.setEnabled(b, tradable)
				end

				-- Gems, Bereit, Abbrechen
				local side = Kit.frame(content, {
					name = "Controls",
					size = UDim2.new(0, 248, 1, -232),
					pos = UDim2.new(1, 0, 0, 232),
					anchor = Vector2.new(1, 0),
				})
				Kit.list(side, "y", 8, Enum.HorizontalAlignment.Center)
				Kit.label(
					side,
					"💎 Gems: " .. Format.number(gems),
					{ name = "Gems", size = UDim2.new(1, 0, 0, 28), textSize = 18, order = 1 }
				)
				local gemRow = Kit.frame(side, { size = UDim2.new(1, 0, 0, 40), order = 2 })
				Kit.list(gemRow, "x", 4, Enum.HorizontalAlignment.Center)
				for i, step in ipairs({ -100, -10, 10, 100 }) do
					local b = Kit.button(gemRow, (if step > 0 then "+" else "") .. step, {
						name = "Gems" .. step,
						size = UDim2.fromOffset(56, 38),
						color = if step > 0 then C.teal else C.gray,
						textSize = 14,
						order = i,
						onClick = function()
							gems = math.clamp(gems + step, 0, math.min(State.data.gems, GameConfig.Trade.MaxGems))
							sendOffer()
						end,
					})
					b.Name = "Gems" .. (if step > 0 then "Plus" else "Minus") .. math.abs(step)
				end
				local readyButton = Kit.button(side, if s.myReady then "✔ Bereit" else "Bereit", {
					name = "Ready",
					size = UDim2.new(1, -10, 0, 56),
					color = if s.myReady then C.green else C.blue,
					textSize = 22,
					order = 3,
					onClick = function()
						Net.call("TradeReady", not s.myReady)
					end,
				})
				if s.countdownEndsAt then
					-- Countdown sichtbar herunterzählen, solange diese Version gilt
					local version = s.version
					local function tick()
						if readyButton.Parent == nil or not Trade.session or Trade.session.version ~= version then
							return
						end
						readyButton.Text =
							string.format("⏳ Tausch in %d …", math.max(0, s.countdownEndsAt - State.now()))
						task.delay(0.5, tick)
					end
					tick()
				end
				Kit.button(side, "Abbrechen", {
					name = "Cancel",
					size = UDim2.new(1, -10, 0, 46),
					color = C.red,
					textSize = 18,
					order = 4,
					onClick = function()
						Net.call("TradeCancel")
					end,
				})
				Kit.label(
					side,
					"🔒 Gesperrte Tiere können nicht gehandelt werden. Abgegebene Tiere verlassen auch Stationen und Team.",
					{
						size = UDim2.new(1, 0, 0, 60),
						textSize = 12,
						font = Theme.FontBody,
						color = C.inkSoft,
						order = 5,
					}
				)
			end

			local function refresh(_args: any?)
				Kit.clear(content)
				if Trade.session then
					buildSession(Trade.session)
				else
					lastVersion = -1
					buildLobby()
				end
			end

			Trade.changed:Connect(function()
				local Panels = require(UI.Panels) :: any
				if Panels.isOpen("trade") then
					refresh()
				end
			end)
			return { refresh = refresh, watch = { "pets", "gems" } }
		end,
	}
end

return Trade
