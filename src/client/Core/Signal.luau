--!strict
-- Minimale Signal-Implementierung für Client-Module. Fehler in einem Handler blockieren
-- keine anderen Handler, werden aber über Signal.reportError gemeldet (Tests fangen sie ab).

export type Connection = { Disconnect: (Connection) -> (), Connected: boolean }

local Signal = {}
Signal.__index = Signal

Signal.reportError = function(err: any)
	warn("[Signal] " .. tostring(err))
end

function Signal.new()
	return setmetatable({ _handlers = {} :: { any } }, Signal)
end

function Signal:Connect(fn: (...any) -> ()): Connection
	local handler = { fn = fn, connected = true }
	table.insert(self._handlers, handler)
	local handlers = self._handlers
	local conn = { Connected = true }
	function conn.Disconnect(c: any)
		if not handler.connected then
			return
		end
		handler.connected = false
		c.Connected = false
		local i = table.find(handlers, handler)
		if i then
			table.remove(handlers, i)
		end
	end
	return conn :: any
end

function Signal:Once(fn: (...any) -> ()): Connection
	local conn: Connection
	conn = self:Connect(function(...)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function Signal:Fire(...: any)
	for _, h in ipairs(table.clone(self._handlers)) do
		if h.connected then
			local ok, err = xpcall(h.fn, debug.traceback, ...)
			if not ok then
				Signal.reportError(err)
			end
		end
	end
end

function Signal:DisconnectAll()
	for _, h in ipairs(self._handlers) do
		h.connected = false
	end
	table.clear(self._handlers)
end

-- Sammelt Verbindungen (RBXScriptConnection oder Signal-Verbindungen) zum gemeinsamen Trennen
local Maid = {}
Maid.__index = Maid

function Maid.new()
	return setmetatable({ _items = {} :: { any } }, Maid)
end

function Maid:Add(item: any): any
	table.insert(self._items, item)
	return item
end

function Maid:Clean()
	for _, item in ipairs(self._items) do
		if typeof(item) == "RBXScriptConnection" or (type(item) == "table" and item.Disconnect) then
			item:Disconnect()
		elseif type(item) == "function" then
			item()
		elseif typeof(item) == "Instance" then
			item:Destroy()
		end
	end
	table.clear(self._items)
end

Signal.Maid = Maid

return Signal
