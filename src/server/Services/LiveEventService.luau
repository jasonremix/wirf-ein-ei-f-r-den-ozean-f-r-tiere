--!strict
-- Weltweite Wetter- und Admin-Events (siehe Config/LiveEvents).
--
--  * Zeitplan: LiveSchedule rechnet aus der UTC-Zeit – alle Server sind ohne Absprache synchron.
--  * Admin-Events: Der Ersteller des Spiels startet/beendet sie im Admin-Fenster. Der Server
--    verteilt sie per MessagingService an alle Server und legt sie zusätzlich im MemoryStore ab.
--    So übernehmen auch Server, die später starten oder eine Nachricht verpasst haben, das Event
--    (Abgleich alle PollInterval Sekunden). Neuere Einträge (issuedAt) gewinnen immer.
--  * Wirkung: DataService.ctx übernimmt die Faktoren (Münzen, Glück, Wurfkraft) in jede
--    Berechnung. Offline-Einnahmen, Käufe und Codes sind davon ausgenommen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local LiveEvents = require(Shared.Config.LiveEvents)
local LiveSchedule = require(Shared.Logic.LiveSchedule)
local Format = require(Shared.Logic.Format)

local LiveEventService = {}
local Reg: any

export type Record = {
	id: string?,
	startsAt: number,
	endsAt: number,
	issuedAt: number,
	stop: boolean?,
}

local Admin = LiveEvents.Admin
local adminRecord: Record? = nil
local lastIssued = 0
local currentKey = ""
local messaging: any = nil
local memoryMap: any = nil
local cacheTime = -1
local cacheMult: any = nil

------------------------------------------------------------------------------------------
-- Zustand
------------------------------------------------------------------------------------------
local function finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function validRecord(r: any): boolean
	if type(r) ~= "table" or not finite(r.issuedAt) then
		return false
	end
	if r.stop == true then
		return true
	end
	if type(r.id) ~= "string" or not LiveEvents.ById[r.id] then
		return false
	end
	if not finite(r.startsAt) or not finite(r.endsAt) or r.endsAt <= r.startsAt then
		return false
	end
	return r.endsAt - r.startsAt <= Admin.MaxDuration + 5
end

-- Übernimmt einen Admin-Eintrag (von hier, MessagingService oder MemoryStore).
-- Gibt true zurück, wenn sich etwas geändert hat.
function LiveEventService.adopt(r: any): boolean
	if not validRecord(r) or r.issuedAt < lastIssued then
		return false
	end
	if r.issuedAt == lastIssued then
		return false
	end
	lastIssued = r.issuedAt
	if r.stop == true then
		adminRecord = nil
	else
		adminRecord = { id = r.id, startsAt = r.startsAt, endsAt = r.endsAt, issuedAt = r.issuedAt }
	end
	cacheTime = -1
	return true
end

-- Aktives Event zum Zeitpunkt now: (Event, Start, Ende, istAdminEvent)
function LiveEventService.activeAt(now: number): (LiveEvents.LiveEvent?, number, number, boolean)
	local a = adminRecord
	if a and a.id and now >= a.startsAt and now < a.endsAt then
		return LiveEvents.ById[a.id], a.startsAt, a.endsAt, true
	end
	local e, startsAt, endsAt = LiveSchedule.activeAt(now)
	return e, startsAt, endsAt, false
end

function LiveEventService.info(): any
	local e, startsAt, endsAt, isAdmin = LiveEventService.activeAt(os.time())
	if not e then
		return nil
	end
	return { id = e.id, startsAt = startsAt, endsAt = endsAt, admin = isAdmin }
end

-- Faktoren für DataService.ctx (je Sekunde zwischengespeichert)
function LiveEventService.multipliers(): LiveEvents.Multipliers?
	local now = os.time()
	if now ~= cacheTime then
		cacheTime = now
		local e = LiveEventService.activeAt(now)
		cacheMult = LiveSchedule.multipliers(e)
	end
	return cacheMult
end

------------------------------------------------------------------------------------------
-- Berechtigung
------------------------------------------------------------------------------------------
function LiveEventService.isAdmin(player: Player): boolean
	if table.find(Admin.UserIds, player.UserId) then
		return true
	end
	if RunService:IsStudio() then
		return true -- lokales Testen in Studio
	end
	local creatorId = game.CreatorId
	if creatorId == 0 then
		return false
	end
	if game.CreatorType == Enum.CreatorType.Group then
		local ok, rank = pcall(function()
			return player:GetRankInGroup(creatorId)
		end)
		return ok and rank >= 255
	end
	return player.UserId == creatorId
end

------------------------------------------------------------------------------------------
-- Verteilung an alle Server
------------------------------------------------------------------------------------------
local function store(r: Record)
	if not memoryMap then
		return
	end
	local ttl = if r.stop then 600 else math.max(60, math.floor(r.endsAt - os.time()) + 60)
	local ok, err = pcall(function()
		memoryMap:SetAsync(Admin.MemoryKey, r, ttl)
	end)
	if not ok then
		warn("[LiveEvent] MemoryStore nicht erreichbar: " .. tostring(err))
	end
end

local function publish(r: Record)
	if not messaging then
		return
	end
	local ok, err = pcall(function()
		messaging:PublishAsync(Admin.Topic, r)
	end)
	if not ok then
		warn("[LiveEvent] MessagingService nicht erreichbar: " .. tostring(err))
	end
end

local function pollMemory()
	if not memoryMap then
		return
	end
	local ok, value = pcall(function()
		return memoryMap:GetAsync(Admin.MemoryKey)
	end)
	if ok and value ~= nil then
		LiveEventService.adopt(value)
	end
end

-- Admin-Aktion ausführen (Start mit id/Dauer oder Stopp) und an alle Server senden
function LiveEventService.issue(action: string, id: string?, seconds: number?): (boolean, string?, any)
	local now = os.time()
	local issuedAt = math.max(now, lastIssued + 1)
	local r: Record
	if action == "stop" then
		if not (adminRecord and now < adminRecord.endsAt) then
			return false, "Es läuft gerade kein Admin-Event", nil
		end
		r = { startsAt = now, endsAt = now, issuedAt = issuedAt, stop = true }
	elseif action == "start" then
		local e = id and LiveEvents.ById[id]
		if not e then
			return false, "Unbekanntes Event", nil
		end
		local duration = math.floor(tonumber(seconds) or e.duration)
		duration = math.clamp(duration, Admin.MinDuration, Admin.MaxDuration)
		r = { id = e.id, startsAt = now, endsAt = now + duration, issuedAt = issuedAt }
	else
		return false, "Unbekannte Aktion", nil
	end
	LiveEventService.adopt(r)
	LiveEventService.check()
	task.spawn(publish, r)
	task.spawn(store, r)
	return true, nil, LiveEventService.info()
end

------------------------------------------------------------------------------------------
-- Wechsel erkennen und allen melden
------------------------------------------------------------------------------------------
function LiveEventService.check()
	local e, startsAt, endsAt, isAdmin = LiveEventService.activeAt(os.time())
	local key = if e then string.format("%s@%d-%d", e.id, startsAt, endsAt) else ""
	if key == currentKey then
		return
	end
	local before = currentKey
	currentKey = key
	cacheTime = -1
	Reg.Network.pushAll("Live", LiveEventService.info())
	if e then
		local minutes = math.max(1, math.floor((endsAt - os.time()) / 60 + 0.5))
		Reg.Network.pushAll("Announce", {
			text = string.format(
				"%s %s%s! %s für %d Min.",
				e.icon,
				if isAdmin then "Admin-Event: " else "",
				e.name,
				e.effect,
				minutes
			),
			color = e.color,
		})
	elseif before ~= "" then
		local id = string.match(before, "^([^@]+)@")
		local old = id and LiveEvents.ById[id]
		if old then
			Reg.Network.pushAll("Toast", { text = old.icon .. " " .. old.name .. " ist vorbei.", kind = "info" })
		end
	end
end

------------------------------------------------------------------------------------------
-- Lebenszyklus
------------------------------------------------------------------------------------------
function LiveEventService.Init(registry: any)
	Reg = registry
	local okM, m = pcall(function()
		return game:GetService("MessagingService")
	end)
	messaging = if okM then m else nil
	local okS, ms = pcall(function()
		return game:GetService("MemoryStoreService")
	end)
	if okS and ms then
		local okMap, map = pcall(function()
			return ms:GetSortedMap(Admin.MemoryMap)
		end)
		memoryMap = if okMap then map else nil
	end
end

function LiveEventService.Start()
	local function markAdmin(player: Player)
		player:SetAttribute("Admin", LiveEventService.isAdmin(player))
	end
	Players.PlayerAdded:Connect(markAdmin)
	for _, p in ipairs(Players:GetPlayers()) do
		markAdmin(p)
	end

	if messaging then
		task.spawn(function()
			local ok, err = pcall(function()
				messaging:SubscribeAsync(Admin.Topic, function(message: any)
					if LiveEventService.adopt(message and message.Data) then
						LiveEventService.check()
					end
				end)
			end)
			if not ok then
				warn("[LiveEvent] Abonnieren fehlgeschlagen: " .. tostring(err))
			end
		end)
	end

	currentKey = ""
	task.spawn(function()
		pollMemory()
		local sincePoll = 0
		while true do
			local ok, err = pcall(LiveEventService.check)
			if not ok then
				warn("[LiveEvent] Fehler: " .. tostring(err))
			end
			task.wait(1)
			sincePoll += 1
			if sincePoll >= Admin.PollInterval then
				sincePoll = 0
				pollMemory()
			end
		end
	end)

	Reg.Network.handle(
		"AdminLiveEvent",
		{ args = { "string", "string?", "int?" }, rate = 0.5, burst = 3, needsProfile = false },
		function(player, action, id, seconds)
			if not LiveEventService.isAdmin(player) then
				Reg.SecurityService.flag(player, "Admin-Aktion ohne Berechtigung", 3)
				return false, "Keine Berechtigung"
			end
			local ok, err, data = LiveEventService.issue(action, id, seconds)
			if ok then
				print(
					string.format(
						"[LiveEvent] %s: %s %s (%s)",
						player.Name,
						action,
						tostring(id or ""),
						if data then Format.time(data.endsAt - os.time()) else "-"
					)
				)
			end
			return ok, err, data
		end
	)
end

-- Für Tests
function LiveEventService._reset()
	adminRecord = nil
	lastIssued = 0
	currentKey = ""
	cacheTime = -1
end

return LiveEventService
