--!strict
-- Globale Bestenlisten über OrderedDataStores: Bestweite, gesammelte Münzen, Rebirths, Insel-Likes.
-- Werte werden gedrosselt geschrieben (Budget schonen) und regelmäßig gelesen.
-- Ohne DataStore-Zugriff (Studio) werden die Listen aus den Spielern des Servers gebildet.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Formulas = require(Shared.Logic.Formulas)

local LeaderboardService = {}
local Reg: any

type Board = {
	id: string,
	title: string,
	icon: string,
	format: string, -- "distance" | "number" | "int"
	value: (profile: any) -> number,
	store: OrderedDataStore?,
}

local BOARDS: { Board } = {
	{
		id = "distance",
		title = "Weiteste Würfe",
		icon = "🎯",
		format = "distance",
		value = function(p)
			return math.floor((p.stats.bestDistance or 0) * 10) -- Zehntelmeter
		end,
	},
	{
		id = "coins",
		title = "Reichste Spieler",
		icon = "💰",
		format = "number",
		value = function(p)
			return Formulas.encodeLeaderboard(p.totalCoins or 0)
		end,
	},
	{
		id = "rebirths",
		title = "Meiste Rebirths",
		icon = "🔄",
		format = "int",
		value = function(p)
			return p.rebirths or 0
		end,
	},
	{
		id = "likes",
		title = "Beliebteste Inseln",
		icon = "❤️",
		format = "int",
		value = function(p)
			return p.island.likes or 0
		end,
	},
}

local usingStores = false
local lastSubmit: { [number]: { [string]: number } } = {} -- userId -> boardId -> zuletzt geschriebener Wert
local lastSubmitTime: { [number]: number } = {}
local nameCache: { [number]: string } = {}
local current: { [string]: { { userId: number, name: string, value: number } } } = {}

local function decode(board: Board, stored: number): number
	if board.format == "distance" then
		return stored / 10
	elseif board.format == "number" then
		return Formulas.decodeLeaderboard(stored)
	end
	return stored
end

local function nameFor(userId: number): string
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		nameCache[userId] = p.DisplayName
		return p.DisplayName
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and type(name) == "string" then name else ("Spieler " .. userId)
	nameCache[userId] = result
	return result
end

-- Werte eines Spielers schreiben (gedrosselt). force = beim Verlassen.
function LeaderboardService.submit(player: Player, force: boolean?)
	local profile = Reg.DataService.get(player)
	if not profile or not usingStores then
		return
	end
	local userId = player.UserId
	if userId <= 0 then
		return -- Testspieler in Studio
	end
	local now = os.clock()
	if
		not force
		and lastSubmitTime[userId]
		and now - lastSubmitTime[userId] < GameConfig.Leaderboard.SubmitInterval
	then
		return
	end
	lastSubmitTime[userId] = now
	local prev = lastSubmit[userId] or {}
	lastSubmit[userId] = prev
	local values = {}
	for _, board in ipairs(BOARDS) do
		values[board.id] = board.value(profile)
	end
	task.spawn(function()
		for _, board in ipairs(BOARDS) do
			local v = values[board.id]
			if board.store and prev[board.id] ~= v and v > 0 then
				local ok, err = pcall(function()
					(board.store :: OrderedDataStore):SetAsync(tostring(userId), v)
				end)
				if ok then
					prev[board.id] = v
				else
					warn("[Leaderboard] Schreiben fehlgeschlagen: " .. tostring(err))
				end
			end
		end
	end)
end

local function refreshFromStores()
	for _, board in ipairs(BOARDS) do
		if board.store then
			local ok, pages = pcall(function()
				return (board.store :: OrderedDataStore):GetSortedAsync(false, GameConfig.Leaderboard.TopCount)
			end)
			if ok and pages then
				local list = {}
				for rank, entry in ipairs((pages :: DataStorePages):GetCurrentPage()) do
					local userId = tonumber(entry.key)
					if userId then
						table.insert(
							list,
							{ rank = rank, userId = userId, name = nameFor(userId), value = decode(board, entry.value) }
						)
					end
				end
				current[board.id] = list
			else
				warn("[Leaderboard] Lesen fehlgeschlagen: " .. tostring(pages))
			end
		end
	end
end

local function refreshLocal()
	for _, board in ipairs(BOARDS) do
		local list = {}
		for _, player in ipairs(Players:GetPlayers()) do
			local profile = Reg.DataService.get(player)
			if profile then
				table.insert(
					list,
					{ userId = player.UserId, name = player.DisplayName, value = decode(board, board.value(profile)) }
				)
			end
		end
		table.sort(list, function(a, b)
			return a.value > b.value
		end)
		for i, e in ipairs(list) do
			e.rank = i
		end
		current[board.id] = list
	end
end

function LeaderboardService.snapshot(): any
	local out = {}
	for _, board in ipairs(BOARDS) do
		table.insert(out, {
			id = board.id,
			title = board.title,
			icon = board.icon,
			format = board.format,
			entries = current[board.id] or {},
		})
	end
	return out
end

local function publish()
	local snap = LeaderboardService.snapshot()
	Reg.Network.pushAll("Leaderboards", snap)
	if Reg.WorldService and Reg.WorldService.updateBoards then
		pcall(Reg.WorldService.updateBoards, snap)
	end
end

function LeaderboardService.Init(registry: any)
	Reg = registry
	if not Reg.DataService.isMock() then
		local ok = true
		for _, board in ipairs(BOARDS) do
			local success, store = pcall(function()
				return DataStoreService:GetOrderedDataStore("Leaderboard_" .. board.id .. "_v1")
			end)
			if success then
				board.store = store
			else
				ok = false
			end
		end
		usingStores = ok
	end
end

function LeaderboardService.Start()
	Reg.Network.handle("GetLeaderboards", { args = {}, rate = 1 }, function()
		return true, nil, LeaderboardService.snapshot()
	end)
	task.spawn(function()
		task.wait(8)
		while true do
			local ok, err = pcall(function()
				if usingStores then
					for _, player in ipairs(Players:GetPlayers()) do
						LeaderboardService.submit(player)
					end
					refreshFromStores()
				else
					refreshLocal()
				end
				publish()
			end)
			if not ok then
				warn("[Leaderboard] " .. tostring(err))
			end
			task.wait(if usingStores then GameConfig.Leaderboard.RefreshInterval else 20)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastSubmitTime[player.UserId] = nil
	end)
end

return LeaderboardService
