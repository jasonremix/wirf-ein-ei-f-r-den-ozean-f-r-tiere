--!strict
-- Client-Netzwerk: Anfragen über die RemoteFunction "Request" und Verteilung der
-- Server-Nachrichten ("Push") an registrierte Handler.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(script.Parent.Signal)

export type Response = { ok: boolean, err: string?, data: any, rate: boolean? }

local Net = {}

local invoke: ((string, ...any) -> any)? = nil
local handlers: { [string]: { (any) -> () } } = {}
local pending: { [string]: boolean } = {}

-- Wird bei Fehlern aufgerufen (Notify zeigt eine Meldung an)
Net.onError = function(_message: string) end

-- Für Tests: eigene Übertragung statt RemoteFunction
function Net.setTransport(fn: (string, ...any) -> any)
	invoke = fn
end

function Net.dispatch(kind: string, payload: any)
	local list = handlers[kind]
	if not list then
		return
	end
	for _, fn in ipairs(list) do
		local ok, err = xpcall(fn, debug.traceback, payload)
		if not ok then
			Signal.reportError("[Net] Handler " .. kind .. ": " .. tostring(err))
		end
	end
end

function Net.init()
	if invoke then
		return
	end
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local request = remotes:WaitForChild("Request") :: RemoteFunction
	local push = remotes:WaitForChild("Push") :: RemoteEvent
	invoke = function(action: string, ...: any): any
		return request:InvokeServer(action, ...)
	end
	push.OnClientEvent:Connect(Net.dispatch)
end

function Net.on(kind: string, fn: (any) -> ())
	handlers[kind] = handlers[kind] or {}
	table.insert(handlers[kind], fn)
end

-- Rohanfrage: liefert immer eine Antworttabelle
function Net.request(action: string, ...: any): Response
	if not invoke then
		return { ok = false, err = "Keine Verbindung" }
	end
	local ok, res = pcall(invoke :: any, action, ...)
	if not ok then
		return { ok = false, err = "Verbindungsfehler – bitte erneut versuchen" }
	end
	if type(res) ~= "table" then
		return { ok = false, err = "Ungültige Serverantwort" }
	end
	return res
end

-- Anfrage mit Fehlermeldung an den Spieler. Gibt (ok, data, err) zurück.
function Net.call(action: string, ...: any): (boolean, any, string?)
	local res = Net.request(action, ...)
	if not res.ok and res.err then
		Net.onError(res.err)
	end
	return res.ok, res.data, res.err
end

-- Wie call, aber verhindert doppelte gleichzeitige Anfragen derselben Aktion (Doppelklicks)
function Net.callOnce(action: string, ...: any): (boolean, any, string?)
	if pending[action] then
		return false, nil, nil
	end
	pending[action] = true
	local ok, data, err = Net.call(action, ...)
	pending[action] = nil
	return ok, data, err
end

-- Anfrage im Hintergrund (blockiert die UI nicht)
function Net.spawn(action: string, callback: ((boolean, any, string?) -> ())?, ...: any)
	local args = table.pack(...)
	task.spawn(function()
		local ok, data, err = Net.callOnce(action, table.unpack(args, 1, args.n))
		if callback then
			callback(ok, data, err)
		end
	end)
end

return Net
