--!nocheck
-- Testläufer für Lune (https://lune-org.github.io).
-- Emuliert Roblox-Style-Requires (script.Parent.X, game:GetService("ReplicatedStorage").Shared...)
-- über die Dateistruktur aus default.project.json, damit reine Spiel-Logik ohne Roblox Studio
-- getestet werden kann.
--
-- Aufruf:  lune run tests/run.luau [filter]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local task = require("@lune/task")

-- Roblox-Datentypen und Instanzen (mit Prüfung der Eigenschaftsnamen gegen die Reflexionsdatenbank)
-- für Rauchtests der Modellfabriken. Fehlende Methoden werden minimal nachgebildet.
local ROBLOX_GLOBALS = {}
for _, name in ipairs({
	"Axes",
	"BrickColor",
	"CFrame",
	"Color3",
	"ColorSequence",
	"ColorSequenceKeypoint",
	"Enum",
	"Faces",
	"Font",
	"Instance",
	"NumberRange",
	"NumberSequence",
	"NumberSequenceKeypoint",
	"PhysicalProperties",
	"Ray",
	"Rect",
	"Region3",
	"UDim",
	"UDim2",
	"Vector2",
	"Vector3",
	"Vector3int16",
}) do
	ROBLOX_GLOBALS[name] = roblox[name]
end
ROBLOX_GLOBALS.task = task
ROBLOX_GLOBALS.Random = {
	new = function(seed)
		local state = seed or 12345
		local r = {}
		function r:NextNumber(a, b)
			state = (state * 1103515245 + 12345) % 2147483648
			local x = state / 2147483648
			if a then
				return a + (b - a) * x
			end
			return x
		end
		function r:NextInteger(a, b)
			return math.floor(r:NextNumber(a, b + 1))
		end
		return r
	end,
}
ROBLOX_GLOBALS.TweenInfo = {
	new = function(...)
		return { ... }
	end,
}

local function pivotOf(inst)
	if inst:IsA("BasePart") then
		return inst.CFrame
	end
	if inst.PrimaryPart then
		return inst.PrimaryPart.CFrame
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			return d.CFrame
		end
	end
	return roblox.CFrame.new()
end
local function pivotTo(inst, target)
	local current = pivotOf(inst)
	local delta = target * current:Inverse()
	if inst:IsA("BasePart") then
		inst.CFrame = target
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CFrame = delta * d.CFrame
		end
	end
end
for _, className in ipairs({ "Model", "BasePart" }) do
	roblox.implementMethod(className, "GetPivot", pivotOf)
	roblox.implementMethod(className, "PivotTo", pivotTo)
end

local ROOT = process.cwd
if string.sub(ROOT, -1) ~= "/" then
	ROOT ..= "/"
end

-- Abbildung der Roblox-Services auf Ordner (entspricht default.project.json)
local SERVICE_MAP = {
	ReplicatedStorage = { Shared = "src/shared" },
	ServerScriptService = { Server = "src/server" },
	StarterPlayer = { StarterPlayerScripts = { Client = "src/client" } },
}

local STUB_SERVICES
local moduleCache = {}
local loading = {}
local makeProxy
local loadModule

-- Alle Quelldateien vorab einlesen: Lune-Dateizugriffe sind asynchron und dürfen nicht
-- innerhalb von Metamethoden (Proxy-__index) aufgerufen werden.
local FILES = {}
local DIRS = {}
local function scan(dir)
	DIRS[dir] = true
	for _, name in ipairs(fs.readDir(ROOT .. dir)) do
		local full = dir .. "/" .. name
		if fs.isDir(ROOT .. full) then
			scan(full)
		elseif string.match(name, "%.luau$") then
			FILES[full] = fs.readFile(ROOT .. full)
		end
	end
end
scan("src")
scan("tests")

local function isFile(path)
	return FILES[path] ~= nil
end
local function isDir(path)
	return DIRS[path] == true
end

local function resolveChild(dirPath, name)
	if isFile(dirPath .. "/" .. name .. ".luau") then
		return makeProxy({ kind = "file", path = dirPath .. "/" .. name .. ".luau", dir = dirPath, name = name })
	end
	if isDir(dirPath .. "/" .. name) then
		return makeProxy({ kind = "dir", path = dirPath .. "/" .. name, dir = dirPath, name = name })
	end
	return nil
end

local proxyMeta = {}
proxyMeta.__index = function(self, key)
	local info = rawget(self, "__info")
	if key == "Parent" then
		if info.kind == "service" then
			return nil
		end
		if info.kind == "virtual" then
			return info.parent
		end
		local parentDir = info.dir
		if parentDir == nil then
			return nil
		end
		local parentName = string.match(parentDir, "([^/]+)$")
		local grand = string.match(parentDir, "^(.*)/[^/]+$")
		return makeProxy({ kind = "dir", path = parentDir, dir = grand, name = parentName })
	elseif key == "Name" then
		return info.name
	elseif key == "WaitForChild" or key == "FindFirstChild" then
		return function(_, childName)
			return self[childName]
		end
	elseif key == "IsA" then
		return function(_, className)
			return className == "ModuleScript" and info.kind == "file"
		end
	end
	if info.kind == "service" or info.kind == "virtual" then
		local child = info.children[key]
		if type(child) == "string" then
			return makeProxy({ kind = "dir", path = child, dir = string.match(child, "^(.*)/[^/]+$"), name = key })
		elseif type(child) == "table" then
			return makeProxy({ kind = "virtual", children = child, name = key, parent = self })
		end
		return nil
	end
	local base = info.kind == "dir" and info.path or nil
	if base then
		return resolveChild(base, key)
	end
	return nil
end
proxyMeta.__tostring = function(self)
	return "Proxy(" .. tostring(rawget(self, "__info").path or rawget(self, "__info").name) .. ")"
end

function makeProxy(info)
	return setmetatable({ __info = info }, proxyMeta)
end

-- Minimale Nachbildungen für Rauchtests (keine Signale/Netzwerk)
local tags = {}
STUB_SERVICES = {
	CollectionService = {
		AddTag = function(_, inst, tag)
			tags[inst] = tags[inst] or {}
			tags[inst][tag] = true
		end,
		HasTag = function(_, inst, tag)
			return tags[inst] ~= nil and tags[inst][tag] == true
		end,
		RemoveTag = function(_, inst, tag)
			if tags[inst] then
				tags[inst][tag] = nil
			end
		end,
	},
}

-- Client-Umgebung (optional, von Client-Specs über ClientHarness.install() aktiviert)
local ClientHarness = luau.load(fs.readFile(ROOT .. "tests/client_harness.luau"), {
	debugName = "tests/client_harness.luau",
	environment = { roblox = roblox, task = task, os = os, warn = print },
})(roblox, task, STUB_SERVICES, ROBLOX_GLOBALS)

-- Integrationsumgebung (echter Server + echter Client in einem Prozess)
local Integration = luau.load(fs.readFile(ROOT .. "tests/integration.luau"), {
	debugName = "tests/integration.luau",
	environment = { roblox = roblox, os = os, warn = print },
})(roblox, ROBLOX_GLOBALS, STUB_SERVICES, ClientHarness, FILES, luau, serde)

local services = {}
local game = {
	GetService = function(_, name)
		if services[name] then
			return services[name]
		end
		local map = SERVICE_MAP[name]
		if map then
			services[name] = makeProxy({ kind = "service", children = map, name = name })
			return services[name]
		end
		if STUB_SERVICES[name] then
			return STUB_SERVICES[name]
		end
		error("Service in Tests nicht verfügbar: " .. tostring(name))
	end,
}

local baseEnv

local function customRequire(target)
	if type(target) == "string" then
		error("String-Requires werden in Spielmodulen nicht verwendet: " .. target)
	end
	local info = rawget(target, "__info")
	assert(info, "require: kein Modul-Proxy")
	local path = info.path
	if info.kind == "dir" then
		if isFile(path .. "/init.luau") then
			path = path .. "/init.luau"
		else
			error("require auf Ordner ohne init.luau: " .. path)
		end
	end
	return loadModule(path, target)
end

function loadModule(path, proxy)
	if moduleCache[path] ~= nil then
		return moduleCache[path]
	end
	if loading[path] then
		error("Zyklischer require: " .. path)
	end
	loading[path] = true
	local source = FILES[path]
	local env = { script = proxy, require = customRequire, game = game }
	for k, v in pairs(ROBLOX_GLOBALS) do
		env[k] = v
	end
	local fn = luau.load(source, { debugName = path, environment = env })
	local result = fn()
	loading[path] = nil
	moduleCache[path] = result
	return result
end

---------------------------------------------------------------------------------------------
-- Mini-Testframework
---------------------------------------------------------------------------------------------
local results = { passed = 0, failed = 0, failures = {} }
local currentSuite = ""

local function deepEqual(a, b)
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in pairs(a) do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function fmt(v)
	if type(v) == "string" then
		return string.format("%q", v)
	end
	return tostring(v)
end

local function expect(actual)
	local e = {}
	function e.toBe(expected)
		if actual ~= expected then
			error(string.format("erwartet %s, erhalten %s", fmt(expected), fmt(actual)), 2)
		end
	end
	function e.toEqual(expected)
		if not deepEqual(actual, expected) then
			error("Tabellen sind nicht gleich", 2)
		end
	end
	function e.toBeNear(expected, eps)
		eps = eps or 1e-6
		if type(actual) ~= "number" or math.abs(actual - expected) > eps then
			error(string.format("erwartet ~%s (±%s), erhalten %s", fmt(expected), fmt(eps), fmt(actual)), 2)
		end
	end
	function e.toBeTruthy()
		if not actual then
			error("erwartet wahr, erhalten " .. fmt(actual), 2)
		end
	end
	function e.toBeFalsy()
		if actual then
			error("erwartet falsch, erhalten " .. fmt(actual), 2)
		end
	end
	function e.toBeGreaterThan(x)
		if not (actual > x) then
			error(string.format("erwartet > %s, erhalten %s", fmt(x), fmt(actual)), 2)
		end
	end
	function e.toBeLessThan(x)
		if not (actual < x) then
			error(string.format("erwartet < %s, erhalten %s", fmt(x), fmt(actual)), 2)
		end
	end
	function e.toBeAtLeast(x)
		if not (actual >= x) then
			error(string.format("erwartet >= %s, erhalten %s", fmt(x), fmt(actual)), 2)
		end
	end
	function e.toBeAtMost(x)
		if not (actual <= x) then
			error(string.format("erwartet <= %s, erhalten %s", fmt(x), fmt(actual)), 2)
		end
	end
	function e.toThrow()
		local ok = pcall(actual)
		if ok then
			error("erwartet Fehler, aber Funktion lief durch", 2)
		end
	end
	return e
end

local function describe(name, fn)
	local prev = currentSuite
	currentSuite = (prev ~= "" and (prev .. " › ") or "") .. name
	fn()
	currentSuite = prev
end

local function it(name, fn)
	local ok, err = xpcall(fn, function(msg)
		return tostring(msg) .. "\n" .. debug.traceback(nil, 2)
	end)
	if ok then
		results.passed += 1
	else
		results.failed += 1
		table.insert(results.failures, { name = currentSuite .. " › " .. name, err = err })
	end
end

baseEnv = {
	game = game,
	describe = describe,
	it = it,
	expect = expect,
	ROOT = ROOT,
	FILES = FILES,
	ClientHarness = ClientHarness,
	Integration = Integration,
}
for k, v in pairs(ROBLOX_GLOBALS) do
	baseEnv[k] = v
end

-- Werkzeug-Modus: lune run tests/run.luau --script <datei> [args...]
if process.args[1] == "--script" then
	local path = process.args[2]
	local source = FILES[path] or fs.readFile(if string.sub(path, 1, 1) == "/" then path else ROOT .. path)
	local env = {
		require = customRequire,
		game = game,
		ARGS = { table.unpack(process.args, 3) },
		writeFile = fs.writeFile,
		jsonEncode = function(v)
			return serde.encode("json", v)
		end,
	}
	for k, v in pairs(baseEnv) do
		env[k] = v
	end
	luau.load(source, { debugName = path, environment = env })()
	return
end

local filter = process.args[1]
local specDir = "tests/specs"
local files = {}
for path in pairs(FILES) do
	local name = string.match(path, "^tests/specs/(.+)$")
	if name then
		table.insert(files, name)
	end
end
table.sort(files)
local count = 0
for _, file in ipairs(files) do
	if string.match(file, "%.spec%.luau$") and (filter == nil or string.find(file, filter, 1, true)) then
		count += 1
		moduleCache = {}
		local path = specDir .. "/" .. file
		local source = FILES[path]
		local env = { require = customRequire, game = game }
		for k, v in pairs(baseEnv) do
			env[k] = v
		end
		local ok, err = pcall(function()
			local fn = luau.load(source, { debugName = path, environment = env })
			describe(file, fn)
		end)
		if not ok then
			results.failed += 1
			table.insert(results.failures, { name = file .. " (Laden)", err = tostring(err) })
		end
	end
end

print(string.format("\n%d Spec-Dateien, %d bestanden, %d fehlgeschlagen", count, results.passed, results.failed))
for _, f in ipairs(results.failures) do
	print("\n✗ " .. f.name .. "\n  " .. string.gsub(f.err, "\n", "\n  "))
end
-- Explizit beenden: Die Client-Specs planen echte task.delay-Aufräumarbeiten (Toasts, Banner), die
-- sonst nach der Auswertung auf bereits zurückgesetzter Test-Oberfläche laufen würden.
process.exit(if results.failed > 0 then 1 else 0)
