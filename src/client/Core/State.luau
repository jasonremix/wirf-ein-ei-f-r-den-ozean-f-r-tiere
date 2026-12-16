--!strict
-- Spiegel des Spielerprofils auf dem Client. Wird ausschließlich durch Server-Nachrichten
-- verändert (DataFull/Data) – der Client entscheidet nie selbst über Werte, sondern zeigt
-- sie nur an und berechnet abgeleitete Anzeigen (Einkommen, Glück …) mit derselben Logik.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Events = require(Shared.Config.Events)
local LiveEvents = require(Shared.Config.LiveEvents)
local LiveSchedule = require(Shared.Logic.LiveSchedule)
local Stats = require(Shared.Logic.Stats)
local Signal = require(script.Parent.Signal)

local State = {}

State.data = nil :: any
State.passes = {} :: { [string]: boolean }
State.session = {} :: any
State.event = nil :: any -- { id, endsAt }
State.live = nil :: any -- weltweites Wetter-/Admin-Event { id, startsAt, endsAt, admin }
State.leaderboards = {} :: { any }
State.loaded = false
State.mockData = false
State.serverOffset = 0
State.plot = nil :: number?

-- Feuert mit dem geänderten Schlüssel der obersten Ebene ("*" = alles)
State.changed = Signal.new()
State.loadedSignal = Signal.new()

function State.now(): number
	return os.time() + State.serverOffset
end

local function fire(key: string)
	State.changed:Fire(key)
end

function State.applyFull(data: any)
	State.data = data
	local first = not State.loaded
	State.loaded = true
	fire("*")
	if first then
		State.loadedSignal:Fire()
	end
end

function State.applyPatch(patch: any)
	local data = State.data
	if not data or type(patch) ~= "table" then
		return
	end
	local keys: { [string]: boolean } = {}
	for key, value in pairs(patch) do
		if key == "__pets" then
			for uid, pet in pairs(value) do
				data.pets[uid] = if pet == false then nil else pet
			end
			keys.pets = true
		else
			local dot = string.find(key, ".", 1, true)
			if dot then
				local a, b = string.sub(key, 1, dot - 1), string.sub(key, dot + 1)
				if type(data[a]) == "table" then
					data[a][b] = value
				end
				-- nur den Teilschlüssel melden (z. B. "island.pending"), damit nicht bei jedem
				-- Einkommens-Tick alle Insel-Ansichten neu gebaut werden
				keys[key] = true
			else
				data[key] = value
				keys[key] = true
			end
		end
	end
	for key in pairs(keys) do
		fire(key)
	end
end

function State.applySession(session: any)
	State.session = session or {}
	if session.serverTime then
		State.serverOffset = session.serverTime - os.time()
	end
	State.event = session.event
	State.live = session.live
	State.plot = session.plot
	State.mockData = session.mockData == true
	fire("session")
	fire("event")
	fire("live")
end

function State.setPasses(passes: any)
	State.passes = passes or {}
	fire("passes")
end

function State.setEvent(info: any)
	State.event = info
	fire("event")
end

function State.setLive(info: any)
	State.live = if type(info) == "table" then info else nil
	fire("live")
end

-- Aktives Wetter-/Admin-Event (Konfiguration) oder nil
function State.activeLive(): any
	local info = State.live
	if not info or not info.endsAt or info.endsAt <= State.now() then
		return nil
	end
	return LiveEvents.ById[info.id]
end

function State.setLeaderboards(snapshot: any)
	State.leaderboards = snapshot or {}
	fire("leaderboards")
end

-- Aktives Event (Konfiguration) oder nil
function State.activeEvent(): any
	local info = State.event
	if not info then
		return nil
	end
	if info.endsAt and info.endsAt <= State.now() then
		return nil
	end
	return Events.ById[info.id]
end

function State.statsCtx(): any
	local e = State.activeEvent()
	return Stats.context(
		State.passes,
		State.now(),
		if e then e.coinBonus else 0,
		LiveSchedule.multipliers(State.activeLive())
	)
end

function State.has(passKey: string): boolean
	return State.passes[passKey] == true
end

-- Ruft fn sofort und bei jeder Änderung eines der Schlüssel auf
function State.watch(keys: { string }, fn: () -> ()): any
	local set: { [string]: boolean } = {}
	for _, k in ipairs(keys) do
		set[k] = true
	end
	if State.loaded then
		fn()
	end
	return State.changed:Connect(function(key: string)
		if State.loaded and (key == "*" or set[key]) then
			fn()
		end
	end)
end

-- Event-Tokens des aktiven Events
function State.tokens(): number
	local e = State.activeEvent()
	if not e or not State.data then
		return 0
	end
	local ev = State.data.events[e.id]
	return if ev then ev.tokens or 0 else 0
end

return State
