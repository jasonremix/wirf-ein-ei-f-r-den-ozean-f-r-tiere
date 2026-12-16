--!strict
-- Tycoon-Inseln: Grundstücksvergabe, Aufbau und Aktualisierung der Inselmodelle,
-- Bau-Aktionen, Besuche, Likes, Zugriffskontrolle (Freunde/Sperrliste) und Einkommen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Worlds = require(Shared.Config.Worlds)
local Layout = require(Shared.Logic.Layout)
local Grid = require(Shared.Logic.Grid)
local Stats = require(Shared.Logic.Stats)
local Formulas = require(Shared.Logic.Formulas)
local Format = require(Shared.Logic.Format)
local Domain = script.Parent.Parent.Domain
local IslandActions = require(Domain.IslandActions)
local Actions = require(Domain.Actions)
local IslandBuilder = require(script.Parent.Parent.World.IslandBuilder)
local Streaming = require(script.Parent.Parent.World.Streaming)

local IslandService = {}
local Reg: any

local plotOwner: { [number]: Player } = {}
local playerPlot: { [Player]: number } = {}
local islands: { [Player]: Model } = {}
local refreshQueued: { [Player]: boolean } = {}
local friendCache: { [string]: { value: boolean, t: number } } = {}
local islandsFolder: Folder

------------------------------------------------------------------------------------------
-- Hilfen
------------------------------------------------------------------------------------------
function IslandService.plotOf(player: Player): number?
	return playerPlot[player]
end

function IslandService.islandOf(player: Player): Model?
	return islands[player]
end

local function worldIndexOf(profile: any): number
	local w = Worlds.ById[profile.worlds.current]
	return if w then w.index else 1
end

function IslandService.isFriend(a: Player, b: Player): boolean
	if a == b then
		return true
	end
	local key = if a.UserId < b.UserId then a.UserId .. ":" .. b.UserId else b.UserId .. ":" .. a.UserId
	local cached = friendCache[key]
	if cached and os.clock() - cached.t < 120 then
		return cached.value
	end
	local ok, result = pcall(function()
		return a:IsFriendsWith(b.UserId)
	end)
	local value = ok and result == true
	friendCache[key] = { value = value, t = os.clock() }
	return value
end

local function ownerByUserId(userId: number?): Player?
	if not userId then
		return nil
	end
	local p = Players:GetPlayerByUserId(userId)
	if p and playerPlot[p] then
		return p
	end
	return nil
end

function IslandService.catapultPosition(player: Player): Vector3?
	local profile = Reg.DataService.get(player)
	local plot = playerPlot[player]
	if not profile or not plot then
		return nil
	end
	local size = Grid.islandSize(profile.island.expansion)
	local x, y, z = Layout.catapultPosition(worldIndexOf(profile), plot, size)
	return Vector3.new(x, y, z)
end

------------------------------------------------------------------------------------------
-- Aufbau
------------------------------------------------------------------------------------------
local function build(player: Player)
	local profile = Reg.DataService.get(player)
	local plot = playerPlot[player]
	if not profile or not plot then
		return
	end
	local old = islands[player]
	if old then
		old:Destroy()
	end
	local model = IslandBuilder.build(plot, worldIndexOf(profile), profile, player)
	Streaming.atomic(model)
	model.Parent = islandsFolder
	Streaming.persistFor(model, player)
	islands[player] = model
	-- Einsammelfeld
	local collector = model:FindFirstChild("Collector", true) :: BasePart?
	if collector then
		local debounce = 0
		collector.Touched:Connect(function(hit)
			if os.clock() - debounce < 1 then
				return
			end
			local char = hit:FindFirstAncestorOfClass("Model")
			if char and Players:GetPlayerFromCharacter(char) == player then
				debounce = os.clock()
				local p = Reg.DataService.get(player)
				if p and p.island.pending >= 1 then
					local ok, _, data = IslandActions.collect(p, Reg.DataService.ctx(player))
					if ok then
						Reg.Network.push(player, "Collected", data)
					end
				end
			end
		end)
	end
	Reg.WorldService.setPlotOccupied(worldIndexOf(profile), plot, true)
end

function IslandService.refresh(player: Player)
	refreshQueued[player] = true
end

local function processRefresh()
	for player in pairs(refreshQueued) do
		refreshQueued[player] = nil
		local model = islands[player]
		local profile = Reg.DataService.get(player)
		if model and profile then
			local ok, result = pcall(IslandBuilder.sync, model, profile, player)
			if not ok then
				warn("[IslandService] Sync-Fehler, baue neu: " .. tostring(result))
				build(player)
			elseif result == false then
				build(player)
			end
		end
	end
end

function IslandService.assign(player: Player)
	if playerPlot[player] then
		return
	end
	for i = 1, GameConfig.MaxPlots do
		if not plotOwner[i] then
			plotOwner[i] = player
			playerPlot[player] = i
			player:SetAttribute("Plot", i)
			build(player)
			return
		end
	end
	-- Ohne eigene Insel ist das Spiel nicht spielbar. Normalerweise verhindert die
	-- Spielereinstellung "Max. Spieler = GameConfig.MaxPlots" diesen Fall.
	warn("[IslandService] Kein freies Grundstück für " .. player.Name)
	player:Kick("Dieser Server ist voll – alle Inseln sind vergeben. Bitte tritt einem anderen Server bei.")
end

function IslandService.release(player: Player)
	local plot = playerPlot[player]
	local profile = Reg.DataService.get(player)
	if islands[player] then
		islands[player]:Destroy()
		islands[player] = nil
	end
	if plot then
		plotOwner[plot] = nil
		if profile then
			Reg.WorldService.setPlotOccupied(worldIndexOf(profile), plot, false)
		end
	end
	playerPlot[player] = nil
	refreshQueued[player] = nil
end

-- Nach einem Weltwechsel: Insel in der neuen Welt aufbauen
function IslandService.relocate(player: Player, oldWorldIndex: number)
	local plot = playerPlot[player]
	if plot then
		Reg.WorldService.setPlotOccupied(oldWorldIndex, plot, false)
	end
	build(player)
	IslandService.spawnAtHome(player)
end

function IslandService.homeCFrame(player: Player): CFrame?
	local profile = Reg.DataService.get(player)
	local plot = playerPlot[player]
	if not profile or not plot then
		return nil
	end
	local size = Grid.islandSize(profile.island.expansion)
	local x, y, z = Layout.islandSpawn(worldIndexOf(profile), plot, size)
	return CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(x, y, z + 50))
end

function IslandService.spawnAtHome(player: Player)
	local cf = IslandService.homeCFrame(player)
	if cf then
		Reg.SecurityService.teleport(player, cf)
	end
end

------------------------------------------------------------------------------------------
-- Zugriffskontrolle
------------------------------------------------------------------------------------------
local function canAccess(owner: Player, visitor: Player): boolean
	if owner == visitor then
		return true
	end
	local profile = Reg.DataService.get(owner)
	if not profile then
		return true
	end
	local access = profile.island.access
	if access.banned[tostring(visitor.UserId)] then
		return false
	end
	if access.mode == "all" then
		return true
	elseif access.mode == "none" then
		return false
	end
	return IslandService.isFriend(owner, visitor)
end
IslandService.canAccess = canAccess

local function enforceAccess()
	for owner, plot in pairs(playerPlot) do
		local profile = Reg.DataService.get(owner)
		if profile then
			local size = Grid.islandSize(profile.island.expansion)
			local minX, maxX, minZ, maxZ = Layout.islandBounds(worldIndexOf(profile), plot, size)
			for _, visitor in ipairs(Players:GetPlayers()) do
				if visitor ~= owner then
					local char = visitor.Character
					local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root then
						local pos = root.CFrame.Position
						if pos.X > minX and pos.X < maxX and pos.Z > minZ and pos.Z < maxZ and pos.Y < 200 then
							if not canAccess(owner, visitor) then
								local hx, hy, hz = Layout.hubCenter(worldIndexOf(profile))
								Reg.SecurityService.teleport(visitor, CFrame.new(hx, hy + 5, hz))
								Reg.Network.toast(
									visitor,
									"🚫 Du hast keinen Zutritt zur Insel von " .. owner.DisplayName,
									"error"
								)
							end
						end
					end
				end
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Besuche & Likes
------------------------------------------------------------------------------------------
local function visit(visitor: Player, owner: Player): (boolean, string?)
	if visitor == owner then
		IslandService.spawnAtHome(visitor)
		return true, nil
	end
	if not canAccess(owner, visitor) then
		return false, "Diese Insel ist für dich nicht geöffnet"
	end
	local cf = IslandService.homeCFrame(owner)
	if not cf then
		return false, "Insel nicht gefunden"
	end
	Reg.SecurityService.teleport(visitor, cf + Vector3.new(math.random(-6, 6), 0, 0))
	-- Trinkgeld für den Besitzer: einmal pro Besucher und Tag
	local vp = Reg.DataService.get(visitor)
	local op = Reg.DataService.get(owner)
	if vp and op then
		local day = math.floor(os.time() / 86400)
		local key = tostring(owner.UserId)
		if vp.visitsGiven[key] ~= day then
			vp.visitsGiven[key] = day
			-- alte Einträge entfernen
			for k, d in pairs(vp.visitsGiven) do
				if d < day - 2 then
					vp.visitsGiven[k] = nil
				end
			end
			local octx = Reg.DataService.ctx(owner)
			local tip = Formulas.visitorTip(
				Stats.incomePerSecond(op, Actions.stats(octx)),
				Stats.buildingLevel(op, "guesthouse")
			)
			Actions.addCoins(op, octx, tip)
			op.stats.visits += 1
			octx.dirty("stats")
			Reg.Network.toast(
				owner,
				string.format(
					"👋 %s besucht deine Insel! +%s Münzen Trinkgeld",
					visitor.DisplayName,
					Format.number(tip)
				),
				"success"
			)
		end
	end
	return true, nil
end

local function like(visitor: Player, owner: Player): (boolean, string?)
	if visitor == owner then
		return false, "Du kannst deine eigene Insel nicht liken"
	end
	local vp = Reg.DataService.get(visitor)
	local op = Reg.DataService.get(owner)
	if not vp or not op then
		return false, "Spieler nicht gefunden"
	end
	local key = tostring(owner.UserId)
	local last = vp.likesGiven[key]
	if last and os.time() - last < GameConfig.Visit.LikeCooldown then
		return false, "Du hast diese Insel heute schon geliked"
	end
	-- Besucher muss sich in der Nähe der Insel befinden
	local home = IslandService.homeCFrame(owner)
	local char = visitor.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not home or not root or (root.CFrame.Position - home.Position).Magnitude > 180 then
		return false, "Besuche die Insel, um sie zu liken"
	end
	vp.likesGiven[key] = os.time()
	op.island.likes += 1
	op.stats.likes += 1
	Reg.DataService.markDirty(owner, "island")
	Reg.DataService.markDirty(owner, "stats")
	IslandService.refresh(owner)
	Reg.Network.toast(owner, "❤️ " .. visitor.DisplayName .. " mag deine Insel!", "success")
	return true, nil
end

------------------------------------------------------------------------------------------
-- Remotes
------------------------------------------------------------------------------------------
-- Für Bauaktionen von Freunden: Besitzer ermitteln und Berechtigung prüfen
local function resolveTarget(actor: Player, ownerUserId: number?, decorationOnly: boolean): (Player?, string?)
	if ownerUserId == nil or ownerUserId == actor.UserId then
		return actor, nil
	end
	local owner = ownerByUserId(ownerUserId)
	if not owner then
		return nil, "Insel nicht gefunden"
	end
	local profile = Reg.DataService.get(owner)
	if not profile or not decorationOnly then
		return nil, "Keine Berechtigung"
	end
	if not IslandService.isFriend(owner, actor) or not IslandActions.canBuild(profile, true) then
		return nil, "Der Besitzer erlaubt dir nicht, hier zu dekorieren"
	end
	return owner, nil
end

local function withOwner(player: Player, fn: (any, any) -> (boolean, string?, any)): (boolean, string?, any)
	local profile = Reg.DataService.get(player)
	local ok, err, data = fn(profile, Reg.DataService.ctx(player))
	if ok then
		IslandService.refresh(player)
	end
	return ok, err, data
end

local function registerRemotes()
	local N = Reg.Network
	N.handle("BuyBuilding", { args = { "string", "int?", "int?", "int?" }, rate = 3 }, function(player, id, x, z, r)
		return withOwner(player, function(profile, ctx)
			return IslandActions.buyBuilding(profile, ctx, id, x, z, r)
		end)
	end)
	N.handle("BuyDecoration", { args = { "string", "int" }, rate = 4 }, function(player, id, count)
		return withOwner(player, function(profile, ctx)
			return IslandActions.buyDecoration(profile, ctx, id, count)
		end)
	end)
	N.handle(
		"PlaceDecoration",
		{ args = { "string", "int", "int", "int?", "int?" }, rate = 6 },
		function(player, id, x, z, r, ownerUserId)
			local owner, err = resolveTarget(player, ownerUserId, true)
			if not owner then
				return false, err
			end
			return withOwner(owner, function(profile, ctx)
				return IslandActions.placeDecoration(profile, ctx, id, x, z, r)
			end)
		end
	)
	N.handle(
		"MoveItem",
		{ args = { "string", "int", "int", "int?", "int?" }, rate = 6 },
		function(player, itemId, x, z, r, ownerUserId)
			local owner, err = resolveTarget(player, ownerUserId, true)
			if not owner then
				return false, err
			end
			local profile = Reg.DataService.get(owner)
			local item = profile.island.items[itemId]
			if owner ~= player and (not item or item.kind ~= "decoration") then
				return false, "Freunde dürfen nur Dekorationen verschieben"
			end
			return withOwner(owner, function(p, ctx)
				return IslandActions.move(p, ctx, itemId, x, z, r)
			end)
		end
	)
	N.handle("RemoveItem", { args = { "string", "int?" }, rate = 6 }, function(player, itemId, ownerUserId)
		local owner, err = resolveTarget(player, ownerUserId, true)
		if not owner then
			return false, err
		end
		return withOwner(owner, function(p, ctx)
			return IslandActions.remove(p, ctx, itemId)
		end)
	end)
	N.handle("UpgradeItem", { args = { "string" }, rate = 5 }, function(player, itemId)
		return withOwner(player, function(profile, ctx)
			return IslandActions.upgrade(profile, ctx, itemId)
		end)
	end)
	N.handle("Expand", { args = {}, rate = 1 }, function(player)
		local profile = Reg.DataService.get(player)
		local ok, err, data = IslandActions.expand(profile, Reg.DataService.ctx(player))
		if ok then
			build(player)
			IslandService.spawnAtHome(player)
		end
		return ok, err, data
	end)
	N.handle("Collect", { args = {}, rate = 3 }, function(player)
		local profile = Reg.DataService.get(player)
		return IslandActions.collect(profile, Reg.DataService.ctx(player))
	end)
	N.handle("LabCollect", { args = {}, rate = 2 }, function(player)
		return withOwner(player, function(profile, ctx)
			return IslandActions.labCollect(profile, ctx)
		end)
	end)
	N.handle("SetAccess", { args = { "string", "boolean" }, rate = 2 }, function(player, mode, friendsBuild)
		local profile = Reg.DataService.get(player)
		local ok, err = IslandActions.setAccess(profile, Reg.DataService.ctx(player), mode, friendsBuild)
		if ok then
			IslandService.refresh(player)
			enforceAccess()
		end
		return ok, err
	end)
	N.handle("SetBanned", { args = { "int", "boolean" }, rate = 2 }, function(player, userId, banned)
		if userId == player.UserId then
			return false, "Du kannst dich nicht selbst sperren"
		end
		local profile = Reg.DataService.get(player)
		local ok, err = IslandActions.setBanned(profile, Reg.DataService.ctx(player), userId, banned)
		if ok then
			enforceAccess()
		end
		return ok, err
	end)
	N.handle("Visit", { args = { "int" }, rate = 1 }, function(player, userId)
		local owner = ownerByUserId(userId)
		if not owner then
			return false, "Dieser Spieler ist nicht auf dem Server"
		end
		return visit(player, owner)
	end)
	N.handle("Like", { args = { "int" }, rate = 1 }, function(player, userId)
		local owner = ownerByUserId(userId)
		if not owner then
			return false, "Dieser Spieler ist nicht auf dem Server"
		end
		return like(player, owner)
	end)
	N.handle("Home", { args = {}, rate = 1 }, function(player)
		IslandService.spawnAtHome(player)
		return true, nil
	end)
	-- Schnellreise: "home" (Inselrand), "catapult" (hinter das eigene Katapult), "hub" (Hafen der Welt)
	N.handle("Teleport", { args = { "string" }, rate = 0.5, burst = 2 }, function(player, target)
		local profile = Reg.DataService.get(player)
		if target == "home" then
			IslandService.spawnAtHome(player)
			return true, nil
		elseif target == "catapult" then
			local pos = IslandService.catapultPosition(player)
			if not pos then
				return false, "Keine Insel gefunden"
			end
			local at = pos + Vector3.new(0, 4, -7)
			Reg.SecurityService.teleport(player, CFrame.lookAt(at, at + Vector3.new(0, 0, 1)))
			return true, nil
		elseif target == "hub" then
			local x, y, z = Layout.hubCenter(worldIndexOf(profile))
			local at = Vector3.new(x, y + 4, z + 30)
			Reg.SecurityService.teleport(player, CFrame.lookAt(at, at + Vector3.new(0, 0, 1)))
			return true, nil
		end
		return false, "Unbekanntes Ziel"
	end)
	N.handle("IslandList", { args = {}, rate = 1 }, function(player)
		local list = {}
		for owner in pairs(islands) do
			local p = Reg.DataService.get(owner)
			if p then
				table.insert(list, {
					userId = owner.UserId,
					name = owner.DisplayName,
					world = p.worlds.current,
					likes = p.island.likes,
					mode = p.island.access.mode,
					charm = Stats.charm(p),
					stations = Stats.stationCount(p),
					canVisit = canAccess(owner, player),
					canBuild = owner ~= player
						and IslandService.isFriend(owner, player)
						and p.island.access.friendsBuild == true,
					expansion = p.island.expansion,
					plot = playerPlot[owner],
				})
			end
		end
		table.sort(list, function(a, b)
			return a.likes > b.likes
		end)
		return true, nil, list
	end)
	-- Für Freunde mit Baurecht: Inselinventar des Besitzers lesen (nur Dekorationen)
	N.handle("FriendIsland", { args = { "int" }, rate = 2 }, function(player, userId)
		local owner, err = resolveTarget(player, userId, true)
		if not owner then
			return false, err
		end
		local p = Reg.DataService.get(owner)
		return true,
			nil,
			{
				decorations = p.decorations,
				items = p.island.items,
				expansion = p.island.expansion,
				world = p.worlds.current,
				plot = playerPlot[owner],
			}
	end)
end

function IslandService.Init(registry: any)
	Reg = registry
	islandsFolder = Instance.new("Folder")
	islandsFolder.Name = "Islands"
	islandsFolder.Parent = Workspace
end

function IslandService.Start()
	registerRemotes()
	task.spawn(function()
		while true do
			task.wait(0.25)
			local ok, err = pcall(processRefresh)
			if not ok then
				warn("[IslandService] " .. tostring(err))
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			local ok, err = pcall(enforceAccess)
			if not ok then
				warn("[IslandService] Zugriffskontrolle: " .. tostring(err))
			end
		end
	end)
	-- Anzeigen (Einkommen, Labor) regelmäßig aktualisieren
	task.spawn(function()
		while true do
			task.wait(1)
			for player, model in pairs(islands) do
				local profile = Reg.DataService.get(player)
				if profile then
					pcall(IslandBuilder.updateLabels, model, profile, Reg.DataService.ctx(player))
				end
			end
		end
	end)
end

return IslandService
