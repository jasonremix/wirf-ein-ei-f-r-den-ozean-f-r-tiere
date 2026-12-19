--!nocheck
-- Integrationsumgebung: echte Server-Services (Main.server.luau) und echter Client (App.start)
-- laufen gemeinsam in einem Lune-Prozess.
--
--  * Mini-Rojo: Der Instanzbaum wird wie in default.project.json aus src/ aufgebaut
--    (Ordner, ModuleScripts, Script/LocalScript). require() arbeitet auf echten Instanzen,
--    getrennt nach Seite (jeder Server und der Client haben eigene Modul-Caches wie in Roblox).
--  * Virtuelle Zeit: task.spawn/defer/delay/wait/cancel und os.clock/os.time laufen über einen
--    deterministischen Scheduler. world:advance(s) spult die Zeit vor (Client-Frames inklusive).
--  * DataStore im Arbeitsspeicher, aber mit den Regeln von Roblox (nur JSON-fähige Werte, keine
--    gemischten Tabellen, keine Nicht-String-Schlüssel, 4-MB-Grenze) und Fehlerinjektion.
--    Mehrere Server teilen sich einen Speicher -> Sitzungssperre und Übergabe testbar.
--  * Remotes: Argumente und Rückgaben werden wie bei Roblox kopiert und streng geprüft
--    (Funktionen, Metatabellen, gemischte/dünnbesetzte Tabellen -> Fehler). RemoteEvents werden
--    zum Client gepuffert, bis dort ein Handler verbunden ist (wie in Roblox).
--  * Spieler: Beitreten/Verlassen, Charaktere, Kick, Freundschaften, Gamepässe, Käufe.

local roblox, ROBLOX_GLOBALS, STUB_SERVICES, H, FILES, luau, serde = ...

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Enum = roblox.Enum

local I = {}
local MAIN = coroutine.running()
local activeWorld = nil

------------------------------------------------------------------------------------------
-- Hilfen
------------------------------------------------------------------------------------------
local function isArrayKey(k, count)
	return type(k) == "number" and k >= 1 and k <= count and math.floor(k) == k
end

-- Prüft eine Tabelle auf die Regeln von Roblox (Remotes/DataStore) und kopiert sie.
-- mode = "remote" erlaubt Instanzen und Roblox-Datentypen, "store" nur JSON-Werte.
local function strictCopy(value, mode, path, seen)
	local t = typeof(value)
	if t == "nil" or t == "boolean" or t == "string" then
		if t == "string" and mode == "store" and utf8.len(value) == nil then
			error(string.format("%s: kein gültiges UTF-8 bei %s", mode, path), 0)
		end
		return value
	elseif t == "number" then
		if mode == "store" and (value ~= value or value == math.huge or value == -math.huge) then
			error(string.format("%s: NaN/inf nicht speicherbar bei %s", mode, path), 0)
		end
		return value
	elseif t == "function" or t == "thread" then
		error(string.format("%s: %s kann nicht übertragen werden (%s)", mode, t, path), 0)
	elseif t ~= "table" then
		if mode == "store" then
			error(string.format("store: Typ %s nicht speicherbar bei %s", t, path), 0)
		end
		return value -- Instanzen, Vector3, CFrame, ...
	end
	if getmetatable(value) ~= nil then
		error(string.format("%s: Tabelle mit Metatabelle bei %s (Metatabellen gehen verloren)", mode, path), 0)
	end
	seen = seen or {}
	if seen[value] then
		error(string.format("%s: zyklische Tabelle bei %s", mode, path), 0)
	end
	seen[value] = true
	local count, numeric, strings = 0, 0, 0
	for k in pairs(value) do
		count += 1
		if type(k) == "number" then
			numeric += 1
		elseif type(k) == "string" then
			strings += 1
		else
			error(string.format("%s: Schlüssel vom Typ %s bei %s", mode, typeof(k), path), 0)
		end
	end
	if numeric > 0 and strings > 0 then
		error(string.format("%s: gemischte Tabelle (Zahlen- und Textschlüssel) bei %s", mode, path), 0)
	end
	local copy = {}
	for k, v in pairs(value) do
		if type(k) == "number" and not isArrayKey(k, numeric) then
			error(string.format("%s: dünnbesetztes Array/Zahlenschlüssel %s bei %s", mode, tostring(k), path), 0)
		end
		copy[k] = strictCopy(v, mode, path .. "." .. tostring(k), seen)
	end
	seen[value] = nil
	return copy
end
I.strictCopy = strictCopy

local function packCopy(mode, label, ...)
	local n = select("#", ...)
	local args = { ... }
	local out = { n = n }
	for i = 1, n do
		out[i] = strictCopy(args[i], mode, label .. "#" .. i)
	end
	return out
end

local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local c = {}
	for k, x in pairs(v) do
		c[k] = deepCopy(x)
	end
	return c
end
I.deepCopy = deepCopy

------------------------------------------------------------------------------------------
-- Scheduler (virtuelle Zeit)
------------------------------------------------------------------------------------------
local Scheduler = {}
Scheduler.__index = Scheduler

function Scheduler.new(baseTime)
	return setmetatable({
		now = 0,
		baseTime = baseTime or 1767225600, -- 01.01.2026
		queue = {},
		seq = 0,
		owners = setmetatable({}, { __mode = "k" }),
		cancelled = setmetatable({}, { __mode = "k" }),
		dead = {},
		errors = {},
		onError = nil,
	}, Scheduler)
end

function Scheduler:clock()
	return self.now
end

function Scheduler:time()
	return self.baseTime + math.floor(self.now)
end

function Scheduler:newThread(owner, fn)
	if type(fn) == "thread" then
		return fn
	end
	assert(type(fn) == "function", "task: Funktion oder Thread erwartet, erhalten " .. typeof(fn))
	local th = coroutine.create(fn)
	self.owners[th] = owner
	return th
end

function Scheduler:resume(th, ...)
	if self.cancelled[th] then
		return
	end
	if coroutine.status(th) ~= "suspended" then
		return
	end
	local owner = self.owners[th]
	if owner ~= nil and self.dead[owner] then
		return
	end
	local ok, err = coroutine.resume(th, ...)
	if not ok then
		local entry = {
			owner = owner,
			err = tostring(err),
			trace = debug.traceback(th),
		}
		table.insert(self.errors, entry)
		if self.onError then
			self.onError(entry)
		end
	end
end

function Scheduler:schedule(at, th, args)
	self.seq += 1
	table.insert(self.queue, { at = at, seq = self.seq, thread = th, args = args })
end

function Scheduler:unschedule(th)
	for i = #self.queue, 1, -1 do
		if self.queue[i].thread == th then
			table.remove(self.queue, i)
		end
	end
end

-- Führt alle fälligen Threads bis einschließlich `limit` aus (in Zeit-/Einfügereihenfolge)
function Scheduler:runDue(limit)
	local guard = 0
	while true do
		local best, bi = nil, nil
		for i, e in ipairs(self.queue) do
			if e.at <= limit + 1e-9 and (best == nil or e.at < best.at or (e.at == best.at and e.seq < best.seq)) then
				best, bi = e, i
			end
		end
		if not best then
			break
		end
		table.remove(self.queue, bi)
		if best.at > self.now then
			self.now = best.at
		end
		local args = best.args
		if type(args) == "function" then
			args = args()
		end
		if args then
			self:resume(best.thread, table.unpack(args, 1, args.n or #args))
		else
			self:resume(best.thread)
		end
		guard += 1
		if guard > 200000 then
			error("Scheduler: Endlosschleife ohne Zeitfortschritt")
		end
	end
	if limit > self.now then
		self.now = limit
	end
end

function Scheduler:kill(owner)
	self.dead[owner] = true
	for i = #self.queue, 1, -1 do
		if self.owners[self.queue[i].thread] == owner then
			table.remove(self.queue, i)
		end
	end
end

-- task-Bibliothek für eine Seite (Server/Client)
function Scheduler:makeTask(owner)
	local s = self
	local t = {}
	function t.spawn(fn, ...)
		local th = s:newThread(owner, fn)
		s:resume(th, ...)
		return th
	end
	function t.defer(fn, ...)
		local th = s:newThread(owner, fn)
		s:schedule(s.now, th, table.pack(...))
		return th
	end
	function t.delay(d, fn, ...)
		local th = s:newThread(owner, fn)
		s:schedule(s.now + math.max(0, d or 0), th, table.pack(...))
		return th
	end
	function t.wait(d)
		local th = coroutine.running()
		if th == MAIN then
			error("task.wait im Haupt-Thread der Tests – bitte world:advance() verwenden", 2)
		end
		local start = s.now
		d = math.max(d or 0, 1 / 60)
		s:schedule(s.now + d, th, function()
			return { n = 1, s.now - start }
		end)
		return coroutine.yield()
	end
	function t.cancel(th)
		s.cancelled[th] = true
		s:unschedule(th)
	end
	function t.synchronize() end
	function t.desynchronize() end
	return t
end

function Scheduler:makeOs()
	local s = self
	local o = {}
	for k, v in pairs(os) do
		o[k] = v
	end
	function o.clock()
		return s.now
	end
	function o.time(tbl)
		if tbl ~= nil then
			return os.time(tbl)
		end
		return s:time()
	end
	function o.date(fmt, t)
		return os.date(fmt, t or s:time())
	end
	return o
end

------------------------------------------------------------------------------------------
-- Signale, die Handler wie Roblox in eigenen Threads ausführen
------------------------------------------------------------------------------------------
local function fireThreaded(sched, owner, signal, ...)
	local args = table.pack(...)
	for _, entry in ipairs(table.clone(signal.handlers)) do
		local th = sched:newThread(owner, function()
			entry.fn(table.unpack(args, 1, args.n))
		end)
		sched:resume(th)
	end
end
I.fireThreaded = fireThreaded

------------------------------------------------------------------------------------------
-- DataStore im Arbeitsspeicher
------------------------------------------------------------------------------------------
local DataBackend = {}
DataBackend.__index = DataBackend

function DataBackend.new()
	return setmetatable({
		stores = {},
		ordered = {},
		calls = 0,
		failNext = 0, -- die nächsten n Aufrufe schlagen fehl
		failAll = false,
		writes = 0,
		log = {},
	}, DataBackend)
end

function DataBackend:check(kind, key)
	self.calls += 1
	table.insert(self.log, kind .. ":" .. tostring(key))
	if self.failAll then
		error("502: API Services rejected request with error. HTTP 500 (Internal Server Error)", 0)
	end
	if self.failNext > 0 then
		self.failNext -= 1
		error("502: API Services rejected request with error. HTTP 503 (Service Unavailable)", 0)
	end
	if type(key) ~= "string" or #key == 0 or #key > 50 then
		error("101: Key name can't be empty or longer than 50 characters", 0)
	end
end

local function encodeValue(value)
	local copy = strictCopy(value, "store", "Wert")
	local json = serde.encode("json", copy)
	if #json > 4194304 then
		error("105: Serialized value exceeds 4MB limit.", 0)
	end
	return json
end

local function decodeValue(json)
	if json == nil then
		return nil
	end
	return serde.decode("json", json)
end

function DataBackend:dataStore(name, scope)
	local id = name .. "/" .. (scope or "global")
	local backend = self
	if not self.stores[id] then
		self.stores[id] = { values = {} }
	end
	local data = self.stores[id]
	local store = {}
	function store.GetAsync(_, key)
		backend:check("Get", key)
		return decodeValue(data.values[key])
	end
	function store.SetAsync(_, key, value)
		backend:check("Set", key)
		data.values[key] = encodeValue(value)
		backend.writes += 1
	end
	function store.UpdateAsync(_, key, fn)
		backend:check("Update", key)
		local old = decodeValue(data.values[key])
		local co = coroutine.running()
		local new = fn(old, nil)
		assert(coroutine.running() == co, "UpdateAsync: Transformationsfunktion darf nicht pausieren")
		if new == nil then
			return nil
		end
		data.values[key] = encodeValue(new)
		backend.writes += 1
		return decodeValue(data.values[key])
	end
	function store.RemoveAsync(_, key)
		backend:check("Remove", key)
		local old = decodeValue(data.values[key])
		data.values[key] = nil
		return old
	end
	function store.IncrementAsync(_, key, delta)
		backend:check("Increment", key)
		local v = (decodeValue(data.values[key]) or 0) + (delta or 1)
		data.values[key] = encodeValue(v)
		return v
	end
	return store
end

-- Direkter Zugriff für Tests
function DataBackend:raw(name, key)
	local s = self.stores[name .. "/global"]
	return s and decodeValue(s.values[key])
end

function DataBackend:setRaw(name, key, value)
	local id = name .. "/global"
	self.stores[id] = self.stores[id] or { values = {} }
	self.stores[id].values[key] = encodeValue(value)
end

function DataBackend:orderedStore(name)
	local backend = self
	if not self.ordered[name] then
		self.ordered[name] = {}
	end
	local values = self.ordered[name]
	local store = {}
	function store.SetAsync(_, key, value)
		backend:check("OSet", key)
		assert(type(value) == "number" and math.floor(value) == value, "OrderedDataStore: nur ganze Zahlen")
		values[key] = value
	end
	function store.GetAsync(_, key)
		backend:check("OGet", key)
		return values[key]
	end
	function store.UpdateAsync(_, key, fn)
		backend:check("OUpdate", key)
		local new = fn(values[key])
		if new ~= nil then
			assert(type(new) == "number" and math.floor(new) == new, "OrderedDataStore: nur ganze Zahlen")
			values[key] = new
		end
		return new
	end
	function store.IncrementAsync(_, key, delta)
		backend:check("OIncrement", key)
		values[key] = (values[key] or 0) + (delta or 1)
		return values[key]
	end
	function store.RemoveAsync(_, key)
		values[key] = nil
	end
	function store.GetSortedAsync(_, ascending, pageSize, minValue, maxValue)
		backend:check("OSorted", "sorted")
		assert(type(pageSize) == "number" and pageSize >= 1 and pageSize <= 100, "pageSize 1..100")
		local list = {}
		for k, v in pairs(values) do
			if (minValue == nil or v >= minValue) and (maxValue == nil or v <= maxValue) then
				table.insert(list, { key = k, value = v })
			end
		end
		table.sort(list, function(a, b)
			if a.value == b.value then
				return a.key < b.key
			end
			if ascending then
				return a.value < b.value
			end
			return a.value > b.value
		end)
		local page = 1
		local pages = {}
		local function current()
			local out = {}
			for i = (page - 1) * pageSize + 1, math.min(#list, page * pageSize) do
				table.insert(out, list[i])
			end
			return out
		end
		pages.IsFinished = page * pageSize >= #list
		function pages.GetCurrentPage()
			return current()
		end
		function pages.AdvanceToNextPageAsync()
			page += 1
			pages.IsFinished = page * pageSize >= #list
		end
		return pages
	end
	return store
end
I.DataBackend = DataBackend

------------------------------------------------------------------------------------------
-- Mini-Rojo: Instanzbaum aus den Quelldateien
------------------------------------------------------------------------------------------
local PATHS = {}

local function listDir(dir)
	local files, dirs = {}, {}
	local prefix = dir .. "/"
	for path in pairs(FILES) do
		if string.sub(path, 1, #prefix) == prefix then
			local rest = string.sub(path, #prefix + 1)
			local slash = string.find(rest, "/", 1, true)
			if slash then
				dirs[string.sub(rest, 1, slash - 1)] = true
			else
				files[rest] = true
			end
		end
	end
	return files, dirs
end

local function buildTree(dir, name)
	local files, dirs = listDir(dir)
	local inst
	if files["init.luau"] then
		inst = Instance.new("ModuleScript")
		PATHS[inst] = dir .. "/init.luau"
	elseif files["init.server.luau"] then
		inst = Instance.new("Script")
		PATHS[inst] = dir .. "/init.server.luau"
	elseif files["init.client.luau"] then
		inst = Instance.new("LocalScript")
		PATHS[inst] = dir .. "/init.client.luau"
	else
		inst = Instance.new("Folder")
	end
	inst.Name = name
	local names = {}
	for f in pairs(files) do
		table.insert(names, f)
	end
	table.sort(names)
	for _, f in ipairs(names) do
		if not string.match(f, "^init%.") then
			local base, kind = string.match(f, "^(.+)%.(server)%.luau$")
			if not base then
				base, kind = string.match(f, "^(.+)%.(client)%.luau$")
			end
			if not base then
				base = string.match(f, "^(.+)%.luau$")
				kind = "module"
			end
			if base then
				local child = Instance.new(
					if kind == "server" then "Script" elseif kind == "client" then "LocalScript" else "ModuleScript"
				)
				child.Name = base
				PATHS[child] = dir .. "/" .. f
				child.Parent = inst
			end
		end
	end
	local dnames = {}
	for d in pairs(dirs) do
		table.insert(dnames, d)
	end
	table.sort(dnames)
	for _, d in ipairs(dnames) do
		buildTree(dir .. "/" .. d, d).Parent = inst
	end
	return inst
end
I.buildTree = buildTree

------------------------------------------------------------------------------------------
-- Modul-Lader pro Seite
------------------------------------------------------------------------------------------
local function makeSide(name, world, owner, game, workspaceInst)
	local side = {
		name = name,
		cache = {},
		loading = {},
		game = game,
		workspace = workspaceInst,
		task = world.scheduler:makeTask(owner),
		os = world.scheduler:makeOs(),
	}
	local function log(level, ...)
		local parts = {}
		for i = 1, select("#", ...) do
			parts[i] = tostring((select(i, ...)))
		end
		local text = table.concat(parts, " ")
		table.insert(world.logs, { side = name, level = level, text = text })
		if level == "warn" then
			table.insert(world.warnings, "[" .. name .. "] " .. text)
		end
		if world.verbose then
			print("[" .. name .. "/" .. level .. "] " .. text)
		end
	end
	side.print = function(...)
		log("print", ...)
	end
	side.warn = function(...)
		log("warn", ...)
	end

	local function makeEnv(scriptInst)
		local env = {}
		for k, v in pairs(ROBLOX_GLOBALS) do
			env[k] = v
		end
		env.script = scriptInst
		env.require = side.require
		env.game = game
		env.workspace = workspaceInst
		env.Workspace = nil
		env.task = side.task
		env.os = side.os
		env.print = side.print
		env.warn = side.warn
		env.tick = function()
			return side.os.clock()
		end
		env.time = function()
			return side.os.clock()
		end
		return env
	end

	function side.require(target)
		if typeof(target) ~= "Instance" then
			error("require: Instanz erwartet, erhalten " .. typeof(target), 2)
		end
		if not target:IsA("ModuleScript") then
			error("require: kein ModuleScript: " .. target:GetFullName(), 2)
		end
		local cached = side.cache[target]
		if cached then
			return cached.value
		end
		if side.loading[target] then
			error("Zyklischer require: " .. target:GetFullName(), 2)
		end
		local path = PATHS[target]
		assert(path, "require: keine Quelle für " .. target:GetFullName())
		side.loading[target] = true
		local fn = luau.load(FILES[path], { debugName = path, environment = makeEnv(target) })
		local results = table.pack(fn())
		side.loading[target] = nil
		if results.n ~= 1 then
			error("Modul gibt nicht genau einen Wert zurück: " .. path)
		end
		side.cache[target] = { value = results[1] }
		return results[1]
	end

	function side.runScript(scriptInst)
		local path = PATHS[scriptInst]
		assert(path, "runScript: keine Quelle")
		local fn = luau.load(FILES[path], { debugName = path, environment = makeEnv(scriptInst) })
		side.task.spawn(fn)
	end

	return side
end

------------------------------------------------------------------------------------------
-- Globale Erweiterungen der Roblox-Klassen (nur aktiv, solange eine Welt läuft)
------------------------------------------------------------------------------------------
local onServerInvoke = {}
local remoteServer = {}
local playerServer = {}

local function serverOfRemote(remote)
	local s = remoteServer[remote]
	if s then
		return s
	end
	if activeWorld then
		for _, server in ipairs(activeWorld.servers) do
			if remote:IsDescendantOf(server.replicatedStorage) then
				remoteServer[remote] = server
				return server
			end
		end
	end
	return nil
end

for _, ev in ipairs({ "PlayerAdded", "PlayerRemoving" }) do
	roblox.implementProperty("Players", ev, function(inst)
		return H.event(inst, ev)
	end)
end
roblox.implementMethod("Players", "GetPlayers", function(inst)
	local list = {}
	for _, c in ipairs(inst:GetChildren()) do
		if c:IsA("Player") then
			table.insert(list, c)
		end
	end
	return list
end)
roblox.implementMethod("Players", "GetPlayerByUserId", function(inst, id)
	for _, c in ipairs(inst:GetChildren()) do
		if c:IsA("Player") and c.UserId == id then
			return c
		end
	end
	return nil
end)
roblox.implementMethod("Players", "GetPlayerFromCharacter", function(inst, model)
	for _, c in ipairs(inst:GetChildren()) do
		if c:IsA("Player") and c.Character == model and model ~= nil then
			return c
		end
	end
	return nil
end)
roblox.implementMethod("Players", "GetNameFromUserIdAsync", function(_, id)
	if activeWorld and activeWorld.names[id] then
		return activeWorld.names[id]
	end
	if activeWorld and activeWorld.unknownNameFails then
		error("HTTP 400 (Bad Request)", 0)
	end
	return "Spieler" .. tostring(id)
end)

roblox.implementMethod("Player", "Kick", function(player, message)
	local server = playerServer[player]
	if not server or not activeWorld then
		return
	end
	-- Ein Kick trennt die Verbindung: weitere Kicks und Anfragen haben keine Wirkung mehr
	if server.kicked[player] or player.Parent ~= server.players then
		return
	end
	server.kicked[player] = true
	table.insert(activeWorld.kicks, { userId = player.UserId, message = message, server = server.jobId })
	local th = activeWorld.scheduler:newThread(server, function()
		server:removePlayer(player)
	end)
	activeWorld.scheduler:schedule(activeWorld.scheduler.now, th)
end)
H.hooks.isFriendsWith = function(player, otherId)
	if not activeWorld then
		return false
	end
	local f = activeWorld.friends[player.UserId]
	return f ~= nil and f[otherId] == true
end

roblox.implementProperty("RemoteFunction", "OnServerInvoke", function(remote)
	return onServerInvoke[remote]
end, function(remote, fn)
	onServerInvoke[remote] = fn
end)

-- Client -> Server (blockierend für den aufrufenden Client-Thread)
roblox.implementMethod("RemoteFunction", "InvokeServer", function(remote, ...)
	local world = activeWorld
	assert(world and world.client, "InvokeServer ohne laufenden Client")
	local server = serverOfRemote(remote)
	if not server or server.dead or world.client.disconnected or server.kicked[world.client.player] then
		error("InvokeServer: Verbindung zum Server getrennt", 0)
	end
	local handler = onServerInvoke[remote]
	assert(handler, "InvokeServer: OnServerInvoke nicht gesetzt")
	local args = packCopy("remote", "InvokeServer(Client->Server)", ...)
	local player = world.client.player
	local box = { done = false }
	local caller = coroutine.running()
	world.requestCount += 1
	local th = world.scheduler:newThread(server, function()
		local res = table.pack(pcall(handler, player, table.unpack(args, 1, args.n)))
		box.res = res
		box.done = true
		if box.waiting then
			world.scheduler:schedule(world.scheduler.now, caller)
		end
	end)
	world.scheduler:resume(th)
	if not box.done then
		if caller == MAIN then
			-- Aus dem Test-Thread: Zeit laufen lassen, bis der Server antwortet
			local limit = world.scheduler.now + 30
			while not box.done and world.scheduler.now < limit do
				world:advance(0.1)
			end
			assert(box.done, "InvokeServer: keine Antwort innerhalb von 30 s")
		else
			box.waiting = true
			coroutine.yield()
		end
	end
	local res = box.res
	if not res[1] then
		error(res[2], 0)
	end
	local out = packCopy("remote", "InvokeServer(Server->Client)", table.unpack(res, 2, res.n))
	table.insert(world.requestLog, { action = args[1], args = args, response = out[1] })
	return table.unpack(out, 1, out.n)
end)

local function deliverToClient(world, server, remote, args)
	local client = world.client
	if not client then
		-- Client läuft noch nicht: wie Roblox puffern, bis ein Handler verbunden ist
		table.insert(world.pendingInbox, { server = server, remote = remote, args = args })
		return
	end
	if client.server ~= server or client.disconnected then
		return
	end
	table.insert(client.inbox, { remote = remote, args = args })
	client:flushInbox()
end

roblox.implementMethod("RemoteEvent", "FireClient", function(remote, player, ...)
	local world = activeWorld
	local server = serverOfRemote(remote)
	if not world or not server or server.dead then
		return
	end
	assert(typeof(player) == "Instance" and player:IsA("Player"), "FireClient: Spieler erwartet")
	local args = packCopy("remote", "FireClient", ...)
	server:recordPush(player, args)
	if player == H.player then
		deliverToClient(world, server, remote, args)
	end
end)
roblox.implementMethod("RemoteEvent", "FireAllClients", function(remote, ...)
	local world = activeWorld
	local server = serverOfRemote(remote)
	if not world or not server or server.dead then
		return
	end
	local args = packCopy("remote", "FireAllClients", ...)
	for _, p in ipairs(server.players:GetPlayers()) do
		server:recordPush(p, args)
		if p == H.player then
			deliverToClient(world, server, remote, args)
		end
	end
end)
roblox.implementMethod("RemoteEvent", "FireServer", function()
	error("FireServer wird im Spiel nicht verwendet")
end)
H.hooks.serverTime = function()
	if activeWorld then
		return activeWorld.scheduler.baseTime + activeWorld.scheduler.now
	end
	return os.time()
end

------------------------------------------------------------------------------------------
-- Server
------------------------------------------------------------------------------------------
local Server = {}
Server.__index = Server

local function makeServerServices(world, server)
	local s = {}
	s.Players = server.players
	s.ReplicatedStorage = server.replicatedStorage
	s.ServerScriptService = server.serverScriptService
	s.Workspace = server.workspace
	s.Lighting = server.lighting
	s.CollectionService = STUB_SERVICES.CollectionService
	s.HttpService = {
		JSONEncode = function(_, v)
			return serde.encode("json", strictCopy(v, "store", "JSONEncode"))
		end,
		JSONDecode = function(_, str)
			return serde.decode("json", str)
		end,
		GenerateGUID = function(_, wrap)
			world.guidCounter += 1
			local g = string.format("%08X-0000-4000-8000-%012X", world.guidCounter, world.guidCounter * 7919)
			return if wrap == false then g else "{" .. g .. "}"
		end,
	}
	s.DataStoreService = {
		GetDataStore = function(_, name, scope)
			if world.dataStoreUnavailable then
				error("DataStoreService: Studio-Zugriff auf API-Dienste ist deaktiviert", 0)
			end
			return world.data:dataStore(name, scope)
		end,
		GetOrderedDataStore = function(_, name)
			return world.data:orderedStore(name)
		end,
		GetRequestBudgetForRequestType = function()
			return world.dataBudget
		end,
	}
	s.MarketplaceService = {
		ProcessReceipt = nil,
		PromptGamePassPurchaseFinished = H.newSignal(),
		PromptProductPurchaseFinished = H.newSignal(),
		UserOwnsGamePassAsync = function(_, userId, passId)
			local owned = world.passes[userId]
			return owned ~= nil and owned[passId] == true
		end,
		GetProductInfo = function(_, id)
			return { Name = "Produkt " .. tostring(id), PriceInRobux = 10 }
		end,
	}
	-- BadgeService: Abzeichen je Spieler; world.badgeDisabled[id] = true deaktiviert eines,
	-- world.badgesDown lässt alle Aufrufe scheitern
	s.BadgeService = {
		UserHasBadgeAsync = function(_, userId, badgeId)
			world.badgeCalls += 1
			if world.badgesDown then
				error("BadgeService: HTTP 503 (Service Unavailable)", 0)
			end
			local owned = world.badges[userId]
			return owned ~= nil and owned[badgeId] == true
		end,
		GetBadgeInfoAsync = function(_, badgeId)
			world.badgeCalls += 1
			if world.badgesDown then
				error("BadgeService: HTTP 503 (Service Unavailable)", 0)
			end
			return {
				Name = "Abzeichen " .. tostring(badgeId),
				Description = "",
				IconImageId = 0,
				IsEnabled = world.badgeDisabled[badgeId] ~= true,
			}
		end,
		AwardBadgeAsync = function(_, userId, badgeId)
			world.badgeCalls += 1
			if world.badgesDown then
				error("BadgeService: HTTP 503 (Service Unavailable)", 0)
			end
			if world.badgeDisabled[badgeId] then
				error("BadgeService: badge is disabled", 0)
			end
			world.badges[userId] = world.badges[userId] or {}
			world.badges[userId][badgeId] = true
			table.insert(world.badgeAwards, { userId = userId, badgeId = badgeId })
			return true
		end,
	}
	s.RunService = {
		Heartbeat = H.newSignal(),
		Stepped = H.newSignal(),
		IsStudio = function()
			return world.studio == true
		end,
		IsServer = function()
			return true
		end,
		IsClient = function()
			return false
		end,
	}
	s.Debris = { AddItem = function() end }
	s.TweenService = H.services.TweenService
	s.SoundService = Instance.new("SoundService")
	-- MessagingService: Nachrichten gehen (leicht verzögert) an alle laufenden Server der Welt
	s.MessagingService = {
		PublishAsync = function(_, topic, data)
			if world.messagingDown then
				error("MessagingService: Dienst nicht erreichbar", 0)
			end
			local payload = strictCopy(data, "store", "PublishAsync")
			for _, sub in ipairs(table.clone(world.subscriptions[topic] or {})) do
				if not sub.server.dead and not sub.disconnected then
					local th = world.scheduler:newThread(sub.server, function()
						sub.fn({ Data = deepCopy(payload), Sent = world.scheduler:time() })
					end)
					world.scheduler:schedule(world.scheduler.now + world.messagingDelay, th, nil)
				end
			end
			world.published += 1
		end,
		SubscribeAsync = function(_, topic, fn)
			if world.messagingDown then
				error("MessagingService: Dienst nicht erreichbar", 0)
			end
			world.subscriptions[topic] = world.subscriptions[topic] or {}
			local entry = { server = server, fn = fn, disconnected = false }
			table.insert(world.subscriptions[topic], entry)
			return {
				Disconnect = function()
					entry.disconnected = true
				end,
			}
		end,
	}
	-- MemoryStoreService: gemeinsamer, flüchtiger Speicher aller Server (mit Ablaufzeit)
	s.MemoryStoreService = {
		GetSortedMap = function(_, mapName)
			local map = {}
			function map.SetAsync(_, key, value, ttl)
				if world.memoryDown then
					error("MemoryStoreService: Dienst nicht erreichbar", 0)
				end
				assert(type(ttl) == "number" and ttl > 0 and ttl <= 3888000, "MemoryStore: ungültige Ablaufzeit")
				world.memory[mapName .. "/" .. key] =
					{ value = strictCopy(value, "store", "MemoryStore"), expires = world.scheduler:time() + ttl }
				return true
			end
			function map.GetAsync(_, key)
				if world.memoryDown then
					error("MemoryStoreService: Dienst nicht erreichbar", 0)
				end
				local e = world.memory[mapName .. "/" .. key]
				if e and e.expires > world.scheduler:time() then
					return deepCopy(e.value)
				end
				return nil
			end
			function map.RemoveAsync(_, key)
				world.memory[mapName .. "/" .. key] = nil
			end
			return map
		end,
	}
	return s
end

function I.newWorld(opts)
	opts = opts or {}
	local world = {
		scheduler = Scheduler.new(opts.baseTime),
		data = DataBackend.new(),
		dataBudget = 100,
		servers = {},
		names = {},
		friends = {},
		passes = {},
		badges = {},
		badgeDisabled = {},
		badgeAwards = {},
		badgeCalls = 0,
		badgesDown = false,
		kicks = {},
		logs = {},
		warnings = {},
		guidCounter = 0,
		requestCount = 0,
		pendingInbox = {},
		requestLog = {},
		verbose = opts.verbose == true,
		studio = false,
		client = nil,
		creatorId = opts.creatorId or 0,
		subscriptions = {},
		messagingDelay = 0.2,
		messagingDown = false,
		memoryDown = false,
		memory = {},
		published = 0,
	}
	activeWorld = world

	function world:friend(a, b)
		self.friends[a] = self.friends[a] or {}
		self.friends[b] = self.friends[b] or {}
		self.friends[a][b] = true
		self.friends[b][a] = true
	end

	-- Zeit vorspulen; Client-Frames mit `frame` Sekunden
	function world:advance(seconds, frame)
		local sched = self.scheduler
		local target = sched.now + (seconds or 0)
		frame = frame or 1 / 20
		while sched.now < target - 1e-9 do
			local step = math.min(frame, target - sched.now)
			local frameEnd = sched.now + step
			sched:runDue(frameEnd)
			if self.client and self.client.started then
				local th = sched:newThread("client", function()
					H.step(step)
				end)
				sched:resume(th)
				sched:runDue(sched.now)
			end
		end
		sched:runDue(target)
	end

	function world:pump()
		self.scheduler:runDue(self.scheduler.now)
	end

	-- Fehler aus Threads (Server und Client)
	function world:errors()
		return self.scheduler.errors
	end

	-- Warnungen, die auf Fehler hindeuten (ohne bekannte, erwartete Meldungen)
	function world:problems(allow)
		local out = {}
		for _, e in ipairs(self.scheduler.errors) do
			table.insert(out, "Thread-Fehler: " .. e.err .. "\n" .. e.trace)
		end
		for _, w in ipairs(self.warnings) do
			local ok = false
			for _, pattern in ipairs(allow or {}) do
				if string.find(w, pattern, 1, true) then
					ok = true
				end
			end
			if not ok then
				table.insert(out, w)
			end
		end
		return out
	end

	function world:assertClean(allow)
		local p = self:problems(allow)
		if #p > 0 then
			error("Probleme in der Integrationswelt:\n  " .. table.concat(p, "\n  "), 2)
		end
	end

	-- Klick in einem eigenen Client-Thread (GUI-Handler dürfen in Roblox pausieren)
	function world:click(button)
		local th = self.scheduler:newThread("client", function()
			H.click(button)
		end)
		self.scheduler:resume(th)
		self:pump()
	end

	-- Beliebige Client-Funktion in einem Client-Thread ausführen
	function world:clientRun(fn, ...)
		local result = nil
		local args = table.pack(...)
		local th = self.scheduler:newThread("client", function()
			result = table.pack(fn(table.unpack(args, 1, args.n)))
		end)
		self.scheduler:resume(th)
		local limit = self.scheduler.now + 30
		while result == nil and self.scheduler.now < limit do
			self:advance(0.05)
		end
		assert(result, "clientRun: keine Rückkehr innerhalb von 30 s")
		return table.unpack(result, 1, result.n)
	end

	function world:startServer(sopts)
		sopts = sopts or {}
		local server = setmetatable({
			world = self,
			jobId = sopts.jobId or ("job-" .. tostring(#self.servers + 1)),
			primary = sopts.primary ~= false and #self.servers == 0,
			dead = false,
			closeCallbacks = {},
			pushLog = {},
			kicked = {},
		}, Server)
		server.players = Instance.new("Players")
		server.replicatedStorage = Instance.new("ReplicatedStorage")
		server.serverScriptService = Instance.new("ServerScriptService")
		if server.primary then
			server.workspace = H.workspace
			server.lighting = H.services.Lighting
		else
			server.workspace = Instance.new("Workspace")
			server.lighting = Instance.new("Lighting")
		end
		buildTree("src/shared", "Shared").Parent = server.replicatedStorage
		buildTree("src/server", "Server").Parent = server.serverScriptService
		local services = makeServerServices(self, server)
		server.services = services
		server.game = {
			JobId = server.jobId,
			PlaceId = 0,
			PlaceVersion = 1,
			CreatorId = sopts.creatorId or self.creatorId,
			CreatorType = Enum.CreatorType.User,
			GetService = function(_, name)
				local svc = services[name]
				if svc == nil then
					error("Server-Service in der Integrationswelt nicht verfügbar: " .. tostring(name), 2)
				end
				return svc
			end,
			BindToClose = function(_, fn)
				table.insert(server.closeCallbacks, fn)
			end,
		}
		server.side = makeSide("server:" .. server.jobId, self, server, server.game, server.workspace)
		table.insert(self.servers, server)
		if sopts.setup then
			sopts.setup(server)
		end
		server.side.runScript(server.serverScriptService.Server.Main)
		self:pump()
		return server
	end

	-- Client für den Spieler H.player (UserId 42) starten
	function world:startClient(server)
		assert(not self.client, "Es läuft bereits ein Client")
		local player = H.player
		assert(player.Parent == server.players, "Client-Spieler ist nicht auf diesem Server")
		local client = {
			world = self,
			server = server,
			player = player,
			inbox = {},
			started = false,
		}
		local clientPlayers = {
			LocalPlayer = player,
			PlayerAdded = H.event(server.players, "PlayerAdded"),
			PlayerRemoving = H.event(server.players, "PlayerRemoving"),
			GetPlayers = function()
				return server.players:GetPlayers()
			end,
			GetPlayerByUserId = function(_, id)
				return server.players:GetPlayerByUserId(id)
			end,
			GetPlayerFromCharacter = function(_, model)
				return server.players:GetPlayerFromCharacter(model)
			end,
			GetUserThumbnailAsync = function()
				return "rbxasset://textures/ui/GuiImagePlaceholder.png", true
			end,
			GetNameFromUserIdAsync = function(_, id)
				return server.players:GetNameFromUserIdAsync(id)
			end,
		}
		local services = {}
		for k, v in pairs(H.services) do
			services[k] = v
		end
		services.Players = clientPlayers
		services.ReplicatedStorage = server.replicatedStorage
		services.Workspace = H.workspace
		services.Lighting = server.lighting
		client.services = services
		client.game = {
			JobId = server.jobId,
			GetService = function(_, name)
				local svc = services[name]
				if svc == nil then
					error("Client-Service in der Integrationswelt nicht verfügbar: " .. tostring(name), 2)
				end
				return svc
			end,
		}
		local starterPlayer = Instance.new("StarterPlayer")
		local sps = Instance.new("StarterPlayerScripts")
		sps.Name = "StarterPlayerScripts"
		sps.Parent = starterPlayer
		buildTree("src/client", "Client").Parent = sps
		client.root = sps.Client
		client.side = makeSide("client", self, "client", client.game, H.workspace)

		function client:require(rel)
			local inst = self.root
			for part in string.gmatch(rel, "[^%.]+") do
				inst = inst:FindFirstChild(part)
				assert(inst, "Client-Modul nicht gefunden: " .. rel)
			end
			return self.side.require(inst)
		end

		-- RemoteEvents puffern, bis der Client einen Handler verbunden hat (wie Roblox)
		function client:flushInbox()
			local sched = self.world.scheduler
			local keep = {}
			for _, item in ipairs(self.inbox) do
				if H.connections(item.remote, "OnClientEvent") > 0 then
					local args = item.args
					local th = sched:newThread("client", function()
						H.fire(item.remote, "OnClientEvent", table.unpack(args, 1, args.n))
					end)
					sched:schedule(sched.now, th)
				else
					table.insert(keep, item)
				end
			end
			self.inbox = keep
		end

		for _, item in ipairs(self.pendingInbox) do
			if item.server == server then
				table.insert(client.inbox, { remote = item.remote, args = item.args })
			end
		end
		self.pendingInbox = {}
		self.client = client
		local th = self.scheduler:newThread("client", function()
			client.App = client:require("Core.App")
			client.App.start()
			client.started = true
			client:flushInbox()
		end)
		self.scheduler:resume(th)
		self:pump()
		assert(client.started, "Client-Start fehlgeschlagen:\n" .. table.concat(self:problems(), "\n"))
		return client
	end

	return world
end

function I.stopWorld(world)
	for _, server in ipairs(world.servers) do
		if not server.dead then
			server:crash()
		end
	end
	world.scheduler.queue = {}
	if activeWorld == world then
		activeWorld = nil
	end
end

------------------------------------------------------------------------------------------
-- Server-Methoden
------------------------------------------------------------------------------------------
function Server:require(rel)
	-- "Shared.Config.X" oder "Server.Services.X"
	local first, rest = string.match(rel, "^([^%.]+)%.?(.*)$")
	local inst
	if first == "Shared" then
		inst = self.replicatedStorage.Shared
	elseif first == "Server" then
		inst = self.serverScriptService.Server
	else
		error("Server:require – Pfad muss mit Shared. oder Server. beginnen")
	end
	for part in string.gmatch(rest, "[^%.]+") do
		inst = inst:FindFirstChild(part)
		assert(inst, "Modul nicht gefunden: " .. rel)
	end
	return self.side.require(inst)
end

function Server:service(name)
	return self:require("Server.Services." .. name)
end

function Server:recordPush(player, args)
	local list = self.pushLog[player]
	if not list then
		list = {}
		self.pushLog[player] = list
	end
	table.insert(list, { kind = args[1], payload = args[2], t = self.world.scheduler.now })
end

function Server:pushes(player, kind)
	local out = {}
	for _, p in ipairs(self.pushLog[player] or {}) do
		if kind == nil or p.kind == kind then
			table.insert(out, p.payload)
		end
	end
	return out
end

function Server:lastPush(player, kind)
	local list = self:pushes(player, kind)
	return list[#list]
end

function Server:clearPushes(player)
	self.pushLog[player] = {}
end

local function makeCharacter(name)
	local character = Instance.new("Model")
	character.Name = name
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(2, 2, 1)
	hrp.CFrame = CFrame.new(0, 10, 0)
	hrp.Parent = character
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(2, 1, 1)
	head.CFrame = CFrame.new(0, 11.5, 0)
	head.Parent = character
	character.PrimaryPart = hrp
	local humanoid = Instance.new("Humanoid")
	humanoid.Health = 100
	humanoid.MaxHealth = 100
	humanoid.Parent = character
	hrp.AssemblyLinearVelocity = Vector3.new()
	return character
end

-- Spieler betritt den Server. client=true verwendet den Harness-Spieler (UserId 42).
function Server:addPlayer(opts)
	opts = opts or {}
	local world = self.world
	local player
	if opts.client then
		player = H.player
		if opts.userId then
			assert(opts.userId == player.UserId, "Client-Spieler hat UserId " .. player.UserId)
		end
	else
		player = Instance.new("Player")
		player.UserId = opts.userId or (1000 + #self.players:GetChildren())
		player.Name = opts.name or ("Spieler" .. tostring(player.UserId))
		player.DisplayName = opts.name or player.Name
	end
	world.names[player.UserId] = player.Name
	playerServer[player] = self
	player.Parent = self.players
	fireThreaded(world.scheduler, self, H.event(self.players, "PlayerAdded"), player)
	if opts.character ~= false then
		local character
		if opts.client then
			character = H.character
			if not character:FindFirstChild("Head") then
				local head = Instance.new("Part")
				head.Name = "Head"
				head.Size = Vector3.new(2, 1, 1)
				head.Parent = character
			end
		else
			character = makeCharacter(player.Name)
		end
		character.Parent = self.workspace
		player.Character = character
		fireThreaded(world.scheduler, self, H.event(player, "CharacterAdded"), character)
	end
	world:pump()
	return player
end

function Server:removePlayer(player)
	if player.Parent ~= self.players then
		return
	end
	local world = self.world
	fireThreaded(world.scheduler, self, H.event(self.players, "PlayerRemoving"), player)
	player.Parent = nil
	if player.Character and player ~= H.player then
		player.Character:Destroy()
	end
	if world.client and world.client.player == player and world.client.server == self then
		world.client.disconnected = true
	end
	world:pump()
end

-- Anfrage wie vom Client des Spielers (mit Replikationskopie beider Richtungen)
function Server:request(player, action, ...)
	if self.kicked[player] or player.Parent ~= self.players or self.dead then
		return { ok = false, err = "(Verbindung getrennt)", disconnected = true }
	end
	local remotes = self.replicatedStorage:FindFirstChild("Remotes")
	assert(remotes, "Remotes fehlen")
	local handler = onServerInvoke[remotes.Request]
	assert(handler, "Request-Handler fehlt")
	local args = packCopy("remote", "request(" .. tostring(action) .. ")", action, ...)
	local box = nil
	local th = self.world.scheduler:newThread(self, function()
		box = table.pack(pcall(handler, player, table.unpack(args, 1, args.n)))
	end)
	self.world.scheduler:resume(th)
	local limit = self.world.scheduler.now + 30
	while box == nil and self.world.scheduler.now < limit do
		self.world:advance(0.1)
	end
	assert(box, "request " .. tostring(action) .. ": keine Antwort")
	if not box[1] then
		error("Server-Fehler bei " .. tostring(action) .. ": " .. tostring(box[2]), 2)
	end
	return strictCopy(box[2], "remote", "Antwort(" .. tostring(action) .. ")")
end

-- Gamepass kaufen (wie MarketplaceService.PromptGamePassPurchaseFinished)
function Server:buyPass(player, passId)
	local world = self.world
	world.passes[player.UserId] = world.passes[player.UserId] or {}
	world.passes[player.UserId][passId] = true
	fireThreaded(
		world.scheduler,
		self,
		self.services.MarketplaceService.PromptGamePassPurchaseFinished,
		player,
		passId,
		true
	)
	world:pump()
end

-- Entwicklerprodukt kaufen: ruft ProcessReceipt wie Roblox auf (gleiche PurchaseId = Wiederholung)
function Server:processReceipt(player, productId, purchaseId)
	local cb = self.services.MarketplaceService.ProcessReceipt
	assert(cb, "ProcessReceipt nicht gesetzt")
	local result = nil
	local th = self.world.scheduler:newThread(self, function()
		result = cb({
			PlayerId = player.UserId,
			ProductId = productId,
			PurchaseId = purchaseId or ("kauf-" .. tostring(self.world.guidCounter + 1)),
			CurrencySpent = 10,
			CurrencyType = Enum.CurrencyType.Robux,
			PlaceIdWherePurchased = 0,
		})
	end)
	self.world.scheduler:resume(th)
	local limit = self.world.scheduler.now + 30
	while result == nil and self.world.scheduler.now < limit do
		self.world:advance(0.1)
	end
	return result
end

-- Geordnetes Herunterfahren (BindToClose)
function Server:shutdown()
	local world = self.world
	local remaining = #self.closeCallbacks
	for _, fn in ipairs(self.closeCallbacks) do
		local th = world.scheduler:newThread(self, function()
			fn()
			remaining -= 1
		end)
		world.scheduler:resume(th)
	end
	local limit = world.scheduler.now + 30
	while remaining > 0 and world.scheduler.now < limit do
		world:advance(0.1)
	end
	self:crash()
	return remaining == 0
end

-- Absturz: alle Threads dieses Servers stoppen sofort, ohne zu speichern
function Server:crash()
	self.dead = true
	self.world.scheduler:kill(self)
	for _, p in ipairs(self.players:GetPlayers()) do
		p.Parent = nil
	end
	if self.world.client and self.world.client.server == self then
		self.world.client.disconnected = true
	end
end

function I.active()
	return activeWorld
end

return I
