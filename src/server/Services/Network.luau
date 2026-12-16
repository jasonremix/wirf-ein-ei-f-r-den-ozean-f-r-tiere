--!strict
-- Netzwerkschicht: Eine RemoteFunction "Request" für alle Client-Anfragen und ein
-- RemoteEvent "Push" für Server->Client-Nachrichten.
--
-- Sicherheit:
--  * Jede Aktion muss registriert sein (Whitelist).
--  * Argumente werden typgeprüft (inkl. NaN/Inf, String-Länge, Tabellengröße).
--  * Token-Bucket-Ratenbegrenzung pro Spieler und Aktion sowie global pro Spieler.
--  * Flut-Erkennung: Extrem viele Anfragen führen zum Kick.
--  * Handler laufen in pcall: Fehler werden protokolliert, nie an den Client durchgereicht.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local Network = {}
local Reg: any

type Spec = {
	args: { string },
	rate: number?, -- Anfragen pro Sekunde
	burst: number?,
	needsProfile: boolean?,
}

type Handler = { spec: Spec, fn: (Player, ...any) -> (boolean, string?, any) }

local handlers: { [string]: Handler } = {}
local buckets: { [Player]: { [string]: { tokens: number, last: number } } } = {}
local globalCounters: { [Player]: { count: number, windowStart: number, flood: number, floodStart: number } } = {}

local remotes: Folder
local requestRemote: RemoteFunction
local pushRemote: RemoteEvent

------------------------------------------------------------------------------------------
-- Argumentprüfung
------------------------------------------------------------------------------------------
local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local validators: { [string]: (any) -> boolean } = {
	string = function(v)
		return type(v) == "string" and #v <= GameConfig.Security.MaxStringLength
	end,
	number = isFiniteNumber,
	int = function(v)
		return isFiniteNumber(v) and v == math.floor(v)
	end,
	boolean = function(v)
		return type(v) == "boolean"
	end,
	any = function(v)
		return v ~= nil
	end,
	-- Liste von Strings (z. B. Tier-UIDs)
	stringList = function(v)
		if type(v) ~= "table" then
			return false
		end
		local n = 0
		for k, item in pairs(v) do
			n += 1
			if type(k) ~= "number" or k ~= math.floor(k) or k < 1 or n > GameConfig.Security.MaxTableEntries then
				return false
			end
			if type(item) ~= "string" or #item > GameConfig.Security.MaxStringLength then
				return false
			end
		end
		return n == #v
	end,
}

local function validateArgs(spec: Spec, args: { any }, n: number): boolean
	if n > #spec.args then
		return false
	end
	for i, typeName in ipairs(spec.args) do
		local optional = string.sub(typeName, -1) == "?"
		local base = if optional then string.sub(typeName, 1, -2) else typeName
		local v = args[i]
		if v == nil then
			if not optional then
				return false
			end
		else
			local check = validators[base]
			if not check or not check(v) then
				return false
			end
		end
	end
	return true
end

------------------------------------------------------------------------------------------
-- Ratenbegrenzung
------------------------------------------------------------------------------------------
local function takeToken(player: Player, action: string, spec: Spec): boolean
	local rate = spec.rate or 4
	local burst = spec.burst or math.max(2, rate * 2)
	local pb = buckets[player]
	if not pb then
		pb = {}
		buckets[player] = pb
	end
	local now = os.clock()
	local b = pb[action]
	if not b then
		b = { tokens = burst, last = now }
		pb[action] = b
	end
	b.tokens = math.min(burst, b.tokens + (now - b.last) * rate)
	b.last = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

local function globalCheck(player: Player): boolean
	local now = os.clock()
	local g = globalCounters[player]
	if not g then
		g = { count = 0, windowStart = now, flood = 0, floodStart = now }
		globalCounters[player] = g
	end
	if now - g.windowStart >= 1 then
		g.windowStart = now
		g.count = 0
	end
	if now - g.floodStart >= 10 then
		g.floodStart = now
		g.flood = 0
	end
	g.count += 1
	g.flood += 1
	if g.flood > GameConfig.Security.FloodKickThreshold then
		if Reg and Reg.SecurityService then
			Reg.SecurityService.flag(player, "Anfrage-Flut", 1000)
		end
		return false
	end
	return g.count <= GameConfig.Security.GlobalRequestsPerSecond
end

------------------------------------------------------------------------------------------
-- Öffentliche API
------------------------------------------------------------------------------------------
function Network.handle(action: string, spec: Spec, fn: (Player, ...any) -> (boolean, string?, any))
	assert(handlers[action] == nil, "Aktion doppelt registriert: " .. action)
	handlers[action] = { spec = spec, fn = fn }
end

function Network.push(player: Player, kind: string, payload: any)
	if player.Parent == Players then
		pushRemote:FireClient(player, kind, payload)
	end
end

function Network.pushAll(kind: string, payload: any)
	pushRemote:FireAllClients(kind, payload)
end

function Network.pushOthers(except: Player, kind: string, payload: any)
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= except then
			pushRemote:FireClient(p, kind, payload)
		end
	end
end

-- Abstand eines Punkts zur Strecke a -> b, flach gemessen (XZ)
function Network.flatDistance(p: Vector3, a: Vector3, b: Vector3): number
	local abx, abz = b.X - a.X, b.Z - a.Z
	local len2 = abx * abx + abz * abz
	local t = 0
	if len2 > 1e-6 then
		t = math.clamp(((p.X - a.X) * abx + (p.Z - a.Z) * abz) / len2, 0, 1)
	end
	local dx, dz = p.X - (a.X + abx * t), p.Z - (a.Z + abz * t)
	return math.sqrt(dx * dx + dz * dz)
end

export type NearOpts = {
	from: Vector3, -- Ausgangspunkt (z. B. Katapult)
	to: Vector3?, -- Endpunkt (z. B. Aufschlag); Abstand wird zur Strecke gemessen
	radius: number, -- darüber hinaus bekommt niemand etwas
	near: number?, -- bis hierhin immer zustellen (sonst nur mit freiem Kontingent)
	perSecond: number?, -- Kontingent für entfernte Zuschauer
}

-- Nur an Spieler in Sichtweite senden. Bei 200 Spielern pro Server würde jeder Wurf sonst an
-- alle gehen; so sehen Nachbarn alles und Entferntere eine Auswahl. Spieler ohne Figur
-- (Ladebildschirm, Respawn) bekommen nichts. Liefert die Zahl der Empfänger.
local farBudget: { [Player]: { [string]: { tokens: number, last: number } } } = {}

local function takeFar(player: Player, kind: string, perSecond: number): boolean
	local byKind = farBudget[player]
	if not byKind then
		byKind = {}
		farBudget[player] = byKind
	end
	local now = os.clock()
	local b = byKind[kind]
	if not b then
		b = { tokens = perSecond, last = now }
		byKind[kind] = b
	end
	b.tokens = math.min(perSecond, b.tokens + (now - b.last) * perSecond)
	b.last = now
	if b.tokens >= 1 then
		b.tokens -= 1
		return true
	end
	return false
end

function Network.pushNear(except: Player?, kind: string, payload: any, opts: NearOpts): number
	local count = 0
	local to = opts.to or opts.from
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= except then
			local char = p.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local d = Network.flatDistance(root.CFrame.Position, opts.from, to)
				local send = d <= (opts.near or opts.radius)
					or (d <= opts.radius and (opts.perSecond == nil or takeFar(p, kind, opts.perSecond)))
				if send then
					pushRemote:FireClient(p, kind, payload)
					count += 1
				end
			end
		end
	end
	return count
end

function Network.toast(player: Player, text: string, kind: string?)
	Network.push(player, "Toast", { text = text, kind = kind or "info" })
end

local function onRequest(player: Player, action: any, ...: any): any
	if type(action) ~= "string" then
		return { ok = false, err = "Ungültige Anfrage" }
	end
	local handler = handlers[action]
	if not handler then
		if Reg and Reg.SecurityService then
			Reg.SecurityService.flag(player, "Unbekannte Aktion", 2)
		end
		return { ok = false, err = "Unbekannte Aktion" }
	end
	if not globalCheck(player) then
		return { ok = false, err = "Zu viele Anfragen – bitte langsamer", rate = true }
	end
	if not takeToken(player, action, handler.spec) then
		return { ok = false, err = "Bitte etwas langsamer", rate = true }
	end
	local n = select("#", ...)
	local args = { ... }
	if not validateArgs(handler.spec, args, n) then
		if Reg and Reg.SecurityService then
			Reg.SecurityService.flag(player, "Ungültige Argumente: " .. action, 3)
		end
		return { ok = false, err = "Ungültige Eingabe" }
	end
	if handler.spec.needsProfile ~= false and not Reg.DataService.get(player) then
		return { ok = false, err = "Deine Daten werden noch geladen" }
	end
	local success, ok, err, data = pcall(handler.fn, player, table.unpack(args, 1, #handler.spec.args))
	if not success then
		warn(string.format("[Network] Fehler in %s für %s: %s", action, player.Name, tostring(ok)))
		return { ok = false, err = "Serverfehler – bitte erneut versuchen" }
	end
	return { ok = ok == true, err = err, data = data }
end

function Network.Init(registry: any)
	Reg = registry
	local existing = ReplicatedStorage:FindFirstChild("Remotes")
	if existing then
		existing:Destroy()
	end
	remotes = Instance.new("Folder")
	remotes.Name = "Remotes"
	requestRemote = Instance.new("RemoteFunction")
	requestRemote.Name = "Request"
	requestRemote.Parent = remotes
	pushRemote = Instance.new("RemoteEvent")
	pushRemote.Name = "Push"
	pushRemote.Parent = remotes
	remotes.Parent = ReplicatedStorage

	requestRemote.OnServerInvoke = onRequest

	Players.PlayerRemoving:Connect(function(player)
		buckets[player] = nil
		globalCounters[player] = nil
		farBudget[player] = nil
	end)
end

-- Für Tests: Zugriff auf die Prüfung
Network._validateArgs = validateArgs
Network._validators = validators

return Network
