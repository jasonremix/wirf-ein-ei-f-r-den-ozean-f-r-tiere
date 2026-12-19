--!strict
-- Ablauf beim Beitreten/Verlassen, Spielerwerte (leaderstats), Titel über dem Kopf,
-- ausgerüstete Tiere als Attribut (für die Darstellung auf allen Clients) und der
-- Sekundentakt für Tiereinkommen, Labor, Spielzeit und Tränke.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Cosmetics = require(Shared.Config.Cosmetics)
local Format = require(Shared.Logic.Format)
local Stats = require(Shared.Logic.Stats)
local Domain = script.Parent.Parent.Domain
local IslandActions = require(Domain.IslandActions)
local EconomyActions = require(Domain.EconomyActions)
local Actions = require(Domain.Actions)

local PlayerService = {}
local Reg: any
local sessionStart: { [Player]: number } = {}

function PlayerService.sessionSeconds(player: Player): number
	local t = sessionStart[player]
	return if t then os.clock() - t else 0
end

------------------------------------------------------------------------------------------
-- Anzeige-Attribute
------------------------------------------------------------------------------------------
local function equippedString(profile: any): string
	local parts = {}
	for _, pet in pairs(profile.pets) do
		if pet.equipped then
			table.insert(parts, pet.id .. ":" .. tostring(pet.evo or 0))
		end
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

function PlayerService.refreshAppearance(player: Player)
	local profile = Reg.DataService.get(player)
	if not profile then
		return
	end
	player:SetAttribute("EquippedPets", equippedString(profile))
	local titleId = profile.cosmetics.equipped.title
	local title = Cosmetics.ById[titleId]
	player:SetAttribute("Title", title and title.text or "")
	player:SetAttribute("TitleColor", title and title.color or "#FFFFFF")
	player:SetAttribute("Trail", profile.cosmetics.equipped.trail)
	player:SetAttribute("EggSkin", profile.cosmetics.equipped.eggSkin)
	player:SetAttribute("CatapultSkin", profile.cosmetics.equipped.catapultSkin)
	player:SetAttribute("Level", profile.level)
	player:SetAttribute("Rebirths", profile.rebirths)
	player:SetAttribute("World", profile.worlds.current)
end

local function updateLeaderstats(player: Player)
	local profile = Reg.DataService.get(player)
	local ls = player:FindFirstChild("leaderstats")
	if not profile or not ls then
		return
	end
	local coins = ls:FindFirstChild("Münzen") :: StringValue?
	local best = ls:FindFirstChild("Bestweite") :: StringValue?
	local rebirths = ls:FindFirstChild("Rebirths") :: IntValue?
	if coins then
		coins.Value = Format.number(profile.coins)
	end
	if best then
		best.Value = Format.distance(profile.stats.bestDistance)
	end
	if rebirths then
		rebirths.Value = profile.rebirths
	end
end

local function createLeaderstats(player: Player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local coins = Instance.new("StringValue")
	coins.Name = "Münzen"
	coins.Parent = ls
	local best = Instance.new("StringValue")
	best.Name = "Bestweite"
	best.Parent = ls
	local reb = Instance.new("IntValue")
	reb.Name = "Rebirths"
	reb.Parent = ls
	ls.Parent = player
end

-- Titel-Schild über dem Kopf
local function attachNameplate(player: Player, character: Model)
	local head = character:WaitForChild("Head", 10) :: BasePart?
	if not head then
		return
	end
	local old = head:FindFirstChild("Nameplate")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "Nameplate"
	gui.Size = UDim2.fromOffset(220, 60)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 120
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 0.45)
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextStrokeTransparency = 0.3
	title.Parent = gui
	local level = Instance.new("TextLabel")
	level.Name = "Level"
	level.BackgroundTransparency = 1
	level.Position = UDim2.fromScale(0, 0.5)
	level.Size = UDim2.fromScale(1, 0.4)
	level.Font = Enum.Font.FredokaOne
	level.TextScaled = true
	level.TextColor3 = Color3.fromRGB(255, 255, 255)
	level.TextStrokeTransparency = 0.4
	level.Parent = gui
	gui.Parent = head
	local function update()
		title.Text = player:GetAttribute("Title") or ""
		local ok, color = pcall(Color3.fromHex, player:GetAttribute("TitleColor") or "#FFFFFF")
		title.TextColor3 = if ok then color else Color3.new(1, 1, 1)
		local vip = if player:GetAttribute("VIP") then "👑 " else ""
		level.Text = string.format(
			"%sLv. %d  •  %d🔄",
			vip,
			player:GetAttribute("Level") or 1,
			player:GetAttribute("Rebirths") or 0
		)
	end
	update()
	local connections = {}
	for _, attr in ipairs({ "Title", "TitleColor", "Level", "Rebirths", "VIP" }) do
		table.insert(connections, player:GetAttributeChangedSignal(attr):Connect(update))
	end
	gui.Destroying:Connect(function()
		for _, c in ipairs(connections) do
			c:Disconnect()
		end
	end)
end

function PlayerService.sendSession(player: Player)
	local profile = Reg.DataService.get(player)
	if not profile then
		return
	end
	local available, day, wait = EconomyActions.dailyStatus(profile, os.time())
	Reg.Network.push(player, "Session", {
		plot = Reg.IslandService.plotOf(player),
		event = Reg.EventService.info(),
		live = Reg.LiveEventService.info(),
		daily = { available = available, day = day, wait = wait },
		serverTime = os.time(),
		mockData = Reg.DataService.isMock(),
	})
end

-- Alles neu an den Client schicken (z. B. nach Gamepass-Kauf)
function PlayerService.refreshPlayer(player: Player)
	PlayerService.refreshAppearance(player)
	PlayerService.sendSession(player)
	Reg.DataService.fullSync(player)
end

------------------------------------------------------------------------------------------
-- Beitreten / Verlassen
------------------------------------------------------------------------------------------
local function onPlayerAdded(player: Player)
	sessionStart[player] = os.clock()
	createLeaderstats(player)
	if not Reg.DataService.load(player) then
		return
	end
	Reg.MonetizationService.loadPasses(player)
	local profile = Reg.DataService.get(player)
	if not profile then
		return
	end
	local ctx = Reg.DataService.ctx(player)
	-- Offline-Einnahmen und Labor nachholen
	local offline, seconds = EconomyActions.computeOffline(profile, ctx)
	IslandActions.labTick(profile, ctx)
	EconomyActions.cleanupBoosts(profile, ctx)
	profile.lastSeen = os.time()

	Reg.IslandService.assign(player)
	if not Reg.IslandService.plotOf(player) then
		return -- Server voll: der Spieler wird bereits entfernt
	end
	PlayerService.refreshAppearance(player)
	updateLeaderstats(player)
	Reg.DataService.fullSync(player)
	PlayerService.sendSession(player)
	if offline > 0 then
		Reg.Network.push(player, "Offline", { amount = offline, seconds = seconds })
	end
	player.CharacterAdded:Connect(function(character)
		task.defer(function()
			-- Spieler kann inzwischen gegangen bzw. der Charakter ersetzt worden sein
			if player.Parent ~= Players or character.Parent == nil then
				return
			end
			Reg.IslandService.spawnAtHome(player)
			attachNameplate(player, character)
		end)
	end)
	if player.Character then
		Reg.IslandService.spawnAtHome(player)
		attachNameplate(player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	sessionStart[player] = nil
	if Reg.TradeService then
		Reg.TradeService.cancelFor(player, "Der andere Spieler hat das Spiel verlassen")
	end
	local profile = Reg.DataService.get(player)
	if profile then
		profile.lastSeen = os.time()
	end
	Reg.LeaderboardService.submit(player, true)
	Reg.IslandService.release(player)
	Reg.DataService.release(player)
end

------------------------------------------------------------------------------------------
-- Takt
------------------------------------------------------------------------------------------
local function tick(dt: number, tickCount: number)
	for player, p in pairs(Reg.DataService.all()) do
		if not p.released then
			local profile = p.data
			local ctx = Reg.DataService.ctx(player)
			IslandActions.accrue(profile, ctx, dt, Reg.MonetizationService.has(player, "autoCollect"))
			profile.stats.playTime += dt
			-- regelmäßig aktualisieren, damit nach einem Serverabsturz keine doppelten Offline-Einnahmen entstehen
			profile.lastSeen = os.time()
			if tickCount % 10 == 0 then
				if IslandActions.labTick(profile, ctx) > 0 then
					Reg.IslandService.refresh(player)
				end
				EconomyActions.cleanupBoosts(profile, ctx)
				ctx.dirty("stats")
			end
			if tickCount % 3 == 0 then
				updateLeaderstats(player)
			end
		end
	end
end

function PlayerService.Init(registry: any)
	Reg = registry
	PlayerService.updateLeaderstats = updateLeaderstats
end

function PlayerService.Start()
	Players.PlayerAdded:Connect(function(player)
		local ok, err = pcall(onPlayerAdded, player)
		if not ok then
			warn("[PlayerService] Fehler beim Beitreten: " .. tostring(err))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local ok, err = pcall(onPlayerRemoving, player)
		if not ok then
			warn("[PlayerService] Fehler beim Verlassen: " .. tostring(err))
		end
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		local count = 0
		local last = os.clock()
		while true do
			task.wait(1)
			local now = os.clock()
			count += 1
			local ok, err = pcall(tick, math.min(5, now - last), count)
			last = now
			if not ok then
				warn("[PlayerService] Takt-Fehler: " .. tostring(err))
			end
		end
	end)

	-- Einstellungen / Abfragen ohne eigenen Service
	Reg.Network.handle("GetStats", { args = {}, rate = 2 }, function(player)
		local profile = Reg.DataService.get(player)
		local ctx = Reg.DataService.ctx(player)
		return true, nil, Stats.summary(profile, Actions.stats(ctx))
	end)
end

return PlayerService
