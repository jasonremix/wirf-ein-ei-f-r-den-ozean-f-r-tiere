--!strict
-- Handel zwischen Spielern auf demselben Server.
-- Ablauf: Anfrage -> Annahme -> beide stellen Angebote zusammen -> beide bestätigen ->
-- Countdown (jede Änderung bricht ihn ab) -> atomare Ausführung über TradeLogic -> sofortiges Speichern.
-- Schutz vor Duplikation: Angebote werden bei der Ausführung erneut gegen die Profile geprüft,
-- während des Handels sind Löschen/Evolution/Rebirth/Weltwechsel gesperrt.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Domain = script.Parent.Parent.Domain
local TradeLogic = require(Domain.TradeLogic)

local TradeService = {}
local Reg: any

type Session = {
	id: string,
	a: Player,
	b: Player,
	offers: { [Player]: any },
	ready: { [Player]: boolean },
	version: number,
	countdownEndsAt: number?,
	executing: boolean,
}

local sessions: { [Player]: Session } = {}
local requests: { [Player]: { [Player]: number } } = {} -- requests[ziel][absender] = Ablaufzeit
local lastRequest: { [Player]: number } = {}

function TradeService.isTrading(player: Player): boolean
	return sessions[player] ~= nil
end

local function partnerOf(s: Session, p: Player): Player
	return if s.a == p then s.b else s.a
end

local function describeOffer(profile: any, offer: any): any
	local pets = {}
	for _, uid in ipairs(offer.pets) do
		local pet = profile and profile.pets[uid]
		if pet then
			table.insert(pets, { uid = uid, id = pet.id, evo = pet.evo or 0 })
		end
	end
	return { pets = pets, gems = offer.gems }
end

local function sendUpdate(s: Session)
	local pa = Reg.DataService.get(s.a)
	local pb = Reg.DataService.get(s.b)
	local function payloadFor(me: Player)
		local other = partnerOf(s, me)
		return {
			id = s.id,
			partner = { userId = other.UserId, name = other.DisplayName },
			mine = describeOffer(if me == s.a then pa else pb, s.offers[me]),
			theirs = describeOffer(if other == s.a then pa else pb, s.offers[other]),
			myReady = s.ready[me] == true,
			theirReady = s.ready[other] == true,
			countdownEndsAt = s.countdownEndsAt,
			version = s.version,
		}
	end
	Reg.Network.push(s.a, "TradeUpdate", payloadFor(s.a))
	Reg.Network.push(s.b, "TradeUpdate", payloadFor(s.b))
end

local function close(s: Session, reason: string?, success: boolean)
	if sessions[s.a] == s then
		sessions[s.a] = nil
	end
	if sessions[s.b] == s then
		sessions[s.b] = nil
	end
	for _, p in ipairs({ s.a, s.b }) do
		Reg.Network.push(p, "TradeClosed", { id = s.id, reason = reason, success = success })
	end
end

function TradeService.cancelFor(player: Player, reason: string?)
	local s = sessions[player]
	if s and not s.executing then
		close(s, reason or "Der Handel wurde abgebrochen", false)
	end
	requests[player] = nil
	for _, list in pairs(requests) do
		list[player] = nil
	end
end

local function execute(s: Session)
	if s.executing or sessions[s.a] ~= s or sessions[s.b] ~= s then
		return
	end
	s.executing = true
	local pa = Reg.DataService.get(s.a)
	local pb = Reg.DataService.get(s.b)
	if not pa or not pb then
		s.executing = false
		close(s, "Ein Spieler ist nicht mehr verfügbar", false)
		return
	end
	local ok, err, data =
		TradeLogic.execute(pa, Reg.DataService.ctx(s.a), s.offers[s.a], pb, Reg.DataService.ctx(s.b), s.offers[s.b])
	s.executing = false
	if not ok then
		s.ready = {}
		s.countdownEndsAt = nil
		s.version += 1
		sendUpdate(s)
		for _, p in ipairs({ s.a, s.b }) do
			Reg.Network.toast(p, "Handel fehlgeschlagen: " .. tostring(err), "error")
		end
		return
	end
	close(s, nil, true)
	-- sofort speichern (beide parallel), damit ein Absturz nichts verdoppeln kann
	for _, p in ipairs({ s.a, s.b }) do
		task.spawn(function()
			Reg.DataService.saveNow(p)
		end)
		Reg.PlayerService.refreshAppearance(p)
		Reg.IslandService.refresh(p)
	end
	Reg.Network.push(s.a, "TradeDone", { received = data.receivedA, partner = s.b.DisplayName })
	Reg.Network.push(s.b, "TradeDone", { received = data.receivedB, partner = s.a.DisplayName })
end

local function canTrade(player: Player): (boolean, string?)
	local profile = Reg.DataService.get(player)
	if not profile then
		return false, "Daten werden geladen"
	end
	if profile.level < GameConfig.Trade.MinLevel then
		return false, string.format("Handeln ist ab Level %d möglich", GameConfig.Trade.MinLevel)
	end
	if Reg.PlayerService.sessionSeconds(player) < GameConfig.Trade.MinSessionSeconds then
		return false, "Warte kurz nach dem Beitreten, bevor du handelst"
	end
	return true, nil
end

local function request(player: Player, targetUserId: number): (boolean, string?)
	local target = Players:GetPlayerByUserId(targetUserId)
	if not target or target == player then
		return false, "Spieler nicht gefunden"
	end
	if sessions[player] or sessions[target] then
		return false, "Einer von euch handelt bereits"
	end
	local ok, err = canTrade(player)
	if not ok then
		return false, err
	end
	local ok2, err2 = canTrade(target)
	if not ok2 then
		return false, target.DisplayName .. ": " .. tostring(err2)
	end
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < GameConfig.Trade.Cooldown then
		return false, "Warte kurz, bevor du erneut anfragst"
	end
	lastRequest[player] = now
	-- Gegenseitige Anfrage? Dann direkt eröffnen
	local mine = requests[player]
	if mine and mine[target] and mine[target] > now then
		mine[target] = nil
		local s: Session = {
			id = HttpService:GenerateGUID(false),
			a = target,
			b = player,
			offers = { [target] = TradeLogic.emptyOffer(), [player] = TradeLogic.emptyOffer() },
			ready = {},
			version = 1,
			countdownEndsAt = nil,
			executing = false,
		}
		sessions[player] = s
		sessions[target] = s
		sendUpdate(s)
		return true, nil
	end
	requests[target] = requests[target] or {}
	requests[target][player] = now + GameConfig.Trade.RequestTimeout
	Reg.Network.push(
		target,
		"TradeRequest",
		{ userId = player.UserId, name = player.DisplayName, expires = GameConfig.Trade.RequestTimeout }
	)
	return true, nil
end

local function respond(player: Player, fromUserId: number, accept: boolean): (boolean, string?)
	local from = Players:GetPlayerByUserId(fromUserId)
	local list = requests[player]
	if not from or not list or not list[from] then
		return false, "Diese Anfrage ist nicht mehr gültig"
	end
	local expires = list[from]
	list[from] = nil
	if expires < os.clock() then
		return false, "Diese Anfrage ist abgelaufen"
	end
	if not accept then
		Reg.Network.toast(from, player.DisplayName .. " hat deine Handelsanfrage abgelehnt", "info")
		return true, nil
	end
	if sessions[player] or sessions[from] then
		return false, "Einer von euch handelt bereits"
	end
	local ok, err = canTrade(player)
	if not ok then
		return false, err
	end
	local s: Session = {
		id = HttpService:GenerateGUID(false),
		a = from,
		b = player,
		offers = { [from] = TradeLogic.emptyOffer(), [player] = TradeLogic.emptyOffer() },
		ready = {},
		version = 1,
		countdownEndsAt = nil,
		executing = false,
	}
	sessions[player] = s
	sessions[from] = s
	sendUpdate(s)
	return true, nil
end

local function setOffer(player: Player, pets: { string }, gems: number): (boolean, string?)
	local s = sessions[player]
	if not s or s.executing then
		return false, "Kein aktiver Handel"
	end
	local offer = { pets = table.clone(pets), gems = gems }
	local ok, err = TradeLogic.validateOffer(Reg.DataService.get(player), offer)
	if not ok then
		return false, err
	end
	s.offers[player] = offer
	-- jede Änderung setzt die Bestätigungen zurück
	s.ready = {}
	s.countdownEndsAt = nil
	s.version += 1
	sendUpdate(s)
	return true, nil
end

local function setReady(player: Player, ready: boolean): (boolean, string?)
	local s = sessions[player]
	if not s or s.executing then
		return false, "Kein aktiver Handel"
	end
	s.ready[player] = ready
	s.version += 1
	if ready and s.ready[partnerOf(s, player)] then
		-- vor dem Countdown nochmals prüfen
		local ok, err = TradeLogic.validateOffer(Reg.DataService.get(s.a), s.offers[s.a])
		local ok2, err2 = TradeLogic.validateOffer(Reg.DataService.get(s.b), s.offers[s.b])
		if not ok or not ok2 then
			s.ready = {}
			sendUpdate(s)
			return false, err or err2
		end
		local version = s.version
		s.countdownEndsAt = os.time() + GameConfig.Trade.ConfirmCountdown
		task.delay(GameConfig.Trade.ConfirmCountdown, function()
			if s.version == version and sessions[s.a] == s and s.ready[s.a] and s.ready[s.b] then
				execute(s)
			end
		end)
	else
		s.countdownEndsAt = nil
	end
	sendUpdate(s)
	return true, nil
end

function TradeService.Init(registry: any)
	Reg = registry
	Players.PlayerRemoving:Connect(function(player)
		TradeService.cancelFor(player, "Der andere Spieler hat das Spiel verlassen")
		lastRequest[player] = nil
	end)
end

function TradeService.Start()
	local N = Reg.Network
	N.handle("TradeRequest", { args = { "int" }, rate = 1 }, request)
	N.handle("TradeRespond", { args = { "int", "boolean" }, rate = 2 }, respond)
	N.handle("TradeSetOffer", { args = { "stringList", "int" }, rate = 6, burst = 8 }, setOffer)
	N.handle("TradeReady", { args = { "boolean" }, rate = 4 }, setReady)
	N.handle("TradeCancel", { args = {}, rate = 2 }, function(player)
		local s = sessions[player]
		if not s then
			return false, "Kein aktiver Handel"
		end
		close(s, player.DisplayName .. " hat den Handel abgebrochen", false)
		return true, nil
	end)
	-- abgelaufene Anfragen aufräumen
	task.spawn(function()
		while true do
			task.wait(10)
			local now = os.clock()
			for target, list in pairs(requests) do
				for from, t in pairs(list) do
					if t < now then
						list[from] = nil
					end
				end
				if next(list) == nil then
					requests[target] = nil
				end
			end
		end
	end)
end

return TradeService
