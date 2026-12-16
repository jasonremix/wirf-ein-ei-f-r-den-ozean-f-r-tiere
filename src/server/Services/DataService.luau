--!strict
-- Persistenz der Spielerdaten mit DataStoreService.
--
--  * Session-Locking: Ein Profil kann immer nur von EINEM Server geladen sein. Lädt ein anderer
--    Server das Profil (z. B. schneller Serverwechsel), fordert er die Freigabe an; dieser Server
--    speichert beim nächsten Autosave und gibt das Profil frei. Bleibt die Antwort aus
--    (Absturz), wird die Sitzung nach GameConfig.SessionForceSteal Sekunden übernommen; der alte
--    Server kann danach nichts mehr überschreiben (er erkennt die fremde Sperre beim Speichern).
--    -> Schutz vor Duplikation über Server hinweg.
--  * Migration & Bereinigung beim Laden (DataSchema.prepare).
--  * Autosave, Speichern beim Verlassen und beim Herunterfahren (BindToClose).
--  * Wiederholungsversuche mit Backoff, Budget-Prüfung.
--  * Replikation: Geänderte Schlüssel werden gebündelt an den Client gesendet, Tiere als Diff.
--  * Ohne API-Zugriff in Studio wird ein Speicher im Arbeitsspeicher verwendet (mit Warnung).

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local DataSchema = require(Shared.Logic.DataSchema)
local RNG = require(Shared.Logic.RNG)

local DataService = {}
local Reg: any

type Profile = {
	data: { [string]: any },
	dirty: { [string]: boolean },
	sentPets: { [string]: string },
	loadedAt: number,
	lastSave: number,
	saving: boolean,
	released: boolean,
	rng: any,
}

local profiles: { [Player]: Profile } = {}
local loading: { [Player]: boolean } = {}
local loadedCallbacks: { (Player, Profile) -> () } = {}
local store: any
local usingMock = false

------------------------------------------------------------------------------------------
-- Speicher im Arbeitsspeicher (nur Studio ohne API-Zugriff)
------------------------------------------------------------------------------------------
local MockStore = {}
MockStore.__index = MockStore
function MockStore.new()
	return setmetatable({ values = {} }, MockStore)
end
function MockStore:GetAsync(key: string)
	local v = self.values[key]
	return if v then HttpService:JSONDecode(v) else nil
end
function MockStore:UpdateAsync(key: string, fn: (any) -> any)
	local old = self.values[key] and HttpService:JSONDecode(self.values[key]) or nil
	local new = fn(old)
	if new ~= nil then
		self.values[key] = HttpService:JSONEncode(new)
	end
	return new
end

local function keyFor(player: Player): string
	return GameConfig.DataKeyPrefix .. tostring(player.UserId)
end

local function waitForBudget(requestType: Enum.DataStoreRequestType)
	if usingMock then
		return
	end
	local start = os.clock()
	while DataStoreService:GetRequestBudgetForRequestType(requestType) < 1 and os.clock() - start < 15 do
		task.wait(0.5)
	end
end

------------------------------------------------------------------------------------------
-- Laden
------------------------------------------------------------------------------------------
local function loadRaw(player: Player): (boolean, any)
	local key = keyFor(player)
	local deadline = os.clock() + 120
	local attempt = 0
	while player.Parent == Players and os.clock() < deadline do
		attempt += 1
		local outcome = "error"
		local loaded = nil
		local stolen = false
		waitForBudget(Enum.DataStoreRequestType.UpdateAsync)
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(old)
				old = old or {}
				local lock = old.lock
				local now = os.time()
				stolen = false
				if
					lock
					and lock.job ~= game.JobId
					and now - (tonumber(lock.t) or 0) < GameConfig.SessionLockTimeout
				then
					if old.force ~= game.JobId then
						-- Freigabe beim anderen Server anfordern
						outcome = "locked"
						old.force = game.JobId
						old.forceAt = now
						return old
					end
					if now - (tonumber(old.forceAt) or now) < GameConfig.SessionForceSteal then
						outcome = "locked"
						return nil
					end
					-- Keine Antwort auf die Anforderung: Server gilt als abgestürzt
					stolen = true
				end
				outcome = "ok"
				old.lock = { job = game.JobId, t = now }
				old.force = nil
				old.forceAt = nil
				loaded = old.data
				return old
			end)
		end)
		if ok and outcome == "ok" then
			if stolen then
				warn(
					string.format(
						"[DataService] Sitzung übernommen (keine Freigabe vom alten Server): %s",
						player.Name
					)
				)
			end
			return true, loaded
		end
		if not ok then
			warn(
				string.format(
					"[DataService] Laden fehlgeschlagen (%s, Versuch %d): %s",
					player.Name,
					attempt,
					tostring(err)
				)
			)
		end
		task.wait(math.min(10, GameConfig.LoadRetryDelay * attempt))
	end
	return false, nil
end

function DataService.load(player: Player): boolean
	if profiles[player] or loading[player] then
		return profiles[player] ~= nil
	end
	loading[player] = true
	local ok, raw = loadRaw(player)
	loading[player] = nil
	if not ok then
		if player.Parent == Players then
			player:Kick("Deine Spielstände konnten nicht geladen werden. Bitte tritt in ein paar Minuten erneut bei.")
		end
		return false
	end
	if player.Parent ~= Players then
		-- Spieler ist während des Ladens gegangen: Sperre sofort wieder freigeben
		task.spawn(function()
			pcall(function()
				store:UpdateAsync(keyFor(player), function(old)
					if old and old.lock and old.lock.job == game.JobId then
						old.lock = nil
						return old
					end
					return nil
				end)
			end)
		end)
		return false
	end
	local isNew = raw == nil
	local data = DataSchema.prepare(raw)
	if isNew then
		data.firstJoin = os.time()
	end
	data.sessions += 1
	local profile: Profile = {
		data = data,
		dirty = {},
		sentPets = {},
		loadedAt = os.clock(),
		lastSave = os.clock(),
		saving = false,
		released = false,
		rng = RNG.new(os.time() * 31 + player.UserId % 100000 + math.floor(os.clock() * 1000)),
	}
	profiles[player] = profile
	for _, cb in ipairs(loadedCallbacks) do
		task.spawn(cb, player, profile)
	end
	return true
end

function DataService.onLoaded(cb: (Player, Profile) -> ())
	table.insert(loadedCallbacks, cb)
end

------------------------------------------------------------------------------------------
-- Speichern
------------------------------------------------------------------------------------------
function DataService.save(player: Player, release: boolean): boolean
	local profile = profiles[player]
	if not profile or profile.released then
		return false
	end
	-- Parallele Speichervorgänge vermeiden
	local waited = 0
	while profile.saving and waited < 30 do
		task.wait(0.2)
		waited += 0.2
	end
	profile.saving = true
	if release then
		profile.data.lastSeen = os.time()
	end
	DataSchema.sanitize(profile.data)
	local lostLock = false
	local forceRequested = false
	local success = false
	for attempt = 1, 4 do
		waitForBudget(Enum.DataStoreRequestType.UpdateAsync)
		local ok, err = pcall(function()
			store:UpdateAsync(keyFor(player), function(old)
				old = old or {}
				if old.lock and old.lock.job ~= game.JobId then
					lostLock = true
					return nil
				end
				if old.force and old.force ~= game.JobId then
					forceRequested = true
				end
				old.data = profile.data
				old.version = DataSchema.Version
				old.savedAt = os.time()
				if release or forceRequested then
					old.lock = nil
				else
					old.lock = { job = game.JobId, t = os.time() }
				end
				return old
			end)
		end)
		if ok then
			success = true
			break
		end
		warn(
			string.format(
				"[DataService] Speichern fehlgeschlagen (%s, Versuch %d): %s",
				player.Name,
				attempt,
				tostring(err)
			)
		)
		task.wait(attempt * 1.5)
	end
	profile.saving = false
	profile.lastSave = os.clock()
	if lostLock then
		-- Ein anderer Server besitzt das Profil: diese Sitzung beenden, ohne zu überschreiben
		profile.released = true
		warn("[DataService] Sitzungssperre verloren für " .. player.Name)
		if player.Parent == Players then
			player:Kick("Dein Profil wurde auf einem anderen Server geladen.")
		end
		return false
	end
	if forceRequested and not release then
		profile.released = true
		if player.Parent == Players then
			player:Kick("Du bist einem anderen Server beigetreten. Dein Fortschritt wurde gespeichert.")
		end
	end
	if release then
		profile.released = true
	end
	return success
end

-- Sofort speichern (z. B. nach Handel oder Echtgeldkauf), ohne die Sperre aufzugeben
function DataService.saveNow(player: Player): boolean
	return DataService.save(player, false)
end

function DataService.release(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	if not profile.released then
		DataService.save(player, true)
	end
	profiles[player] = nil
end

------------------------------------------------------------------------------------------
-- Zugriff & Kontext
------------------------------------------------------------------------------------------
function DataService.get(player: Player): { [string]: any }?
	local p = profiles[player]
	if p and not p.released then
		return p.data
	end
	return nil
end

function DataService.profile(player: Player): Profile?
	return profiles[player]
end

function DataService.all(): { [Player]: Profile }
	return profiles
end

function DataService.markDirty(player: Player, key: string)
	local p = profiles[player]
	if p then
		p.dirty[key] = true
	end
end

-- Kontext für Domänen-Aktionen
function DataService.ctx(player: Player): any
	local p = profiles[player]
	local event = Reg.EventService.active()
	return {
		now = os.time(),
		passes = Reg.MonetizationService.passes(player),
		eventBonus = if event then event.coinBonus else 0,
		activeEvent = if event then event.id else nil,
		live = Reg.LiveEventService.multipliers(),
		rng = p and p.rng or RNG.new(),
		dirty = function(key: string)
			DataService.markDirty(player, key)
		end,
		userId = player.UserId,
	}
end

------------------------------------------------------------------------------------------
-- Replikation zum Client
------------------------------------------------------------------------------------------
local PRIVATE_KEYS = { receipts = true, likesGiven = true, visitsGiven = true }

local function petSignature(pet: any): string
	return string.format(
		"%s|%d|%s|%s|%s",
		pet.id,
		pet.evo or 0,
		tostring(pet.locked),
		tostring(pet.equipped),
		tostring(pet.station)
	)
end

function DataService.fullSync(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	local copy = {}
	for k, v in pairs(p.data) do
		if not PRIVATE_KEYS[k] then
			copy[k] = v
		end
	end
	p.sentPets = {}
	for uid, pet in pairs(p.data.pets) do
		p.sentPets[uid] = petSignature(pet)
	end
	table.clear(p.dirty)
	Reg.Network.push(player, "DataFull", copy)
end

local function flush(player: Player, p: Profile)
	if next(p.dirty) == nil then
		return
	end
	local patch = {}
	for key in pairs(p.dirty) do
		if key == "pets" then
			local diff = {}
			local any = false
			for uid, pet in pairs(p.data.pets) do
				local sig = petSignature(pet)
				if p.sentPets[uid] ~= sig then
					diff[uid] = pet
					p.sentPets[uid] = sig
					any = true
				end
			end
			for uid in pairs(p.sentPets) do
				if p.data.pets[uid] == nil then
					diff[uid] = false
					p.sentPets[uid] = nil
					any = true
				end
			end
			if any then
				patch.__pets = diff
			end
		elseif not PRIVATE_KEYS[key] then
			local dot = string.find(key, ".", 1, true)
			if dot then
				local a, b = string.sub(key, 1, dot - 1), string.sub(key, dot + 1)
				if not p.dirty[a] and p.data[a] ~= nil then
					patch[key] = p.data[a][b]
				end
			else
				patch[key] = p.data[key]
			end
		end
	end
	table.clear(p.dirty)
	if next(patch) ~= nil then
		Reg.Network.push(player, "Data", patch)
	end
end

------------------------------------------------------------------------------------------
-- Lebenszyklus
------------------------------------------------------------------------------------------
function DataService.Init(registry: any)
	Reg = registry
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(GameConfig.DataStoreName)
	end)
	if ok then
		store = result
		-- Probe: In Studio ohne API-Zugriff schlägt jeder Aufruf fehl
		local probeOk, probeErr = pcall(function()
			return store:GetAsync("__probe")
		end)
		if not probeOk then
			warn(
				"[DataService] DataStore nicht erreichbar ("
					.. tostring(probeErr)
					.. "). Nutze temporären Speicher – Fortschritt wird NICHT dauerhaft gespeichert. In Studio: Spieleinstellungen > Sicherheit > 'Studio-Zugriff auf API-Dienste' aktivieren."
			)
			store = MockStore.new()
			usingMock = true
		end
	else
		warn("[DataService] DataStoreService nicht verfügbar: " .. tostring(result))
		store = MockStore.new()
		usingMock = true
	end
end

function DataService.Start()
	-- Replikation bündeln
	task.spawn(function()
		while true do
			task.wait(0.15)
			for player, p in pairs(profiles) do
				if not p.released then
					local ok, err = pcall(flush, player, p)
					if not ok then
						warn("[DataService] Replikationsfehler: " .. tostring(err))
					end
				end
			end
		end
	end)
	-- Autosave (zeitlich gestaffelt)
	task.spawn(function()
		while true do
			task.wait(5)
			for player, p in pairs(profiles) do
				if not p.released and not p.saving and os.clock() - p.lastSave >= GameConfig.AutosaveInterval then
					task.spawn(DataService.save, player, false)
				end
			end
		end
	end)
	game:BindToClose(function()
		local pending = 0
		for player in pairs(profiles) do
			pending += 1
			task.spawn(function()
				DataService.save(player, true)
				pending -= 1
			end)
		end
		local start = os.clock()
		while pending > 0 and os.clock() - start < 25 do
			task.wait(0.1)
		end
	end)
end

function DataService.isMock(): boolean
	return usingMock
end

return DataService
