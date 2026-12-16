--!strict
-- Begleitende Tiere: ausgerüstete Tiere (Spieler-Attribut "EquippedPets" = "id:evo,...") laufen
-- als lokale Modelle in Formation hinter ihrem Spieler her. Tiere anderer Spieler lassen sich in
-- den Einstellungen ausblenden. Bei bis zu 200 Spielern pro Server werden fremde Begleiter nur in
-- der Nähe gebaut, und je mehr Spieler in der Nähe sind, desto weniger Tiere zeigt jeder.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Animals = require(Shared.Config.Animals)
local GameConfig = require(Shared.Config.GameConfig)
local AnimalModels = require(Shared.Visual.AnimalModels)
local AnimalRig = require(Shared.Visual.AnimalRig)

local Client = script.Parent.Parent
local State = require(Client.Core.State)

local LocalPlayer = Players.LocalPlayer

local PetFollow = {}

type Follower = { sig: string, models: { Model }, rigs: { AnimalRig.Rig }, at: { CFrame }, last: Vector3? }

local followers: { [Player]: Follower } = {}
local folder: Folder? = nil
local timer = 1
local clock = 0
local RANGE = 220 -- so weit werden Begleiter bewegt
local BUILD_RANGE = 200 -- fremde Begleiter erscheinen ab dieser Nähe ...
local DROP_RANGE = 260 -- ... und verschwinden erst weiter weg wieder
local OTHER_BUDGET = 48 -- grobe Obergrenze für fremde Begleiter insgesamt
local MIN_PER_PLAYER = 2

local function container(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "ClientPets"
	f.Parent = Workspace
	folder = f
	return f
end

function PetFollow.parse(sig: string): { { id: string, evo: number } }
	local list = {}
	for entry in string.gmatch(sig, "[^,]+") do
		local id, evo = string.match(entry, "^([%w_]+):?(%d*)$")
		if id and Animals.ById[id] then
			table.insert(list, { id = id, evo = tonumber(evo) or 0 })
		end
		if #list >= GameConfig.Pets.MaxEquip then
			break
		end
	end
	return list
end

local function clear(f: Follower)
	for _, m in ipairs(f.models) do
		m:Destroy()
	end
	table.clear(f.models)
	table.clear(f.rigs)
	table.clear(f.at)
end

local function rebuild(player: Player, sig: string)
	local f = followers[player]
	if not f then
		f = { sig = "", models = {}, rigs = {}, at = {} }
		followers[player] = f
	end
	-- Gemeinsamer Anfang bleibt stehen: Kürzen (mehr Spieler in der Nähe) kostet fast nichts
	local want = PetFollow.parse(sig)
	local had = PetFollow.parse(f.sig)
	local keep = 0
	while
		keep < #want
		and keep < #had
		and keep < #f.models
		and want[keep + 1].id == had[keep + 1].id
		and want[keep + 1].evo == had[keep + 1].evo
	do
		keep += 1
	end
	for i = #f.models, keep + 1, -1 do
		f.models[i]:Destroy()
		table.remove(f.models, i)
		table.remove(f.rigs, i)
		table.remove(f.at, i)
	end
	f.sig = sig
	for i = keep + 1, #want do
		local p = want[i]
		local m = AnimalModels.build(p.id, p.evo, 0.8)
		m.Name = "Pet_" .. player.UserId .. "_" .. i
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
		m.Parent = container()
		table.insert(f.models, m)
		table.insert(f.rigs, AnimalRig.new(m))
		table.insert(f.at, m:GetPivot())
	end
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Die ersten n Einträge einer Signatur
function PetFollow.truncate(sig: string, n: number): string
	local out = {}
	for entry in string.gmatch(sig, "[^,]+") do
		if #out >= n then
			break
		end
		table.insert(out, entry)
	end
	return table.concat(out, ",")
end

-- Wie viele Begleiter pro fremdem Spieler, wenn `others` Spieler in der Nähe sind
function PetFollow.perPlayerCap(others: number): number
	if others <= 0 then
		return GameConfig.Pets.MaxEquip
	end
	return math.clamp(math.floor(OTHER_BUDGET / others), MIN_PER_PLAYER, GameConfig.Pets.MaxEquip)
end

-- Formationsplatz i (hinter dem Spieler, Dreierreihen)
function PetFollow.slotOffset(i: number): CFrame
	local col = (i - 1) % 3 - 1
	local row = math.floor((i - 1) / 3)
	return CFrame.new(col * 4, 0, 5 + row * 4)
end

function PetFollow._tick(dt: number)
	clock += dt
	timer += dt
	if timer >= 0.5 then
		timer = 0
		local showOthers = not State.data or State.data.settings.showOtherPets ~= false
		local myRoot = rootOf(LocalPlayer)
		local mine = myRoot and myRoot.CFrame.Position
		local present: { [Player]: boolean } = {}
		local nearby: { [Player]: boolean } = {}
		local count = 0
		for _, p in ipairs(Players:GetPlayers()) do
			present[p] = true
			local root = rootOf(p)
			if p ~= LocalPlayer and showOthers and root then
				local d = if mine then (root.CFrame.Position - mine).Magnitude else 0
				local shown = followers[p] ~= nil and #followers[p].models > 0
				if d <= BUILD_RANGE or (shown and d <= DROP_RANGE) then
					nearby[p] = true
					count += 1
				end
			end
		end
		local cap = PetFollow.perPlayerCap(count)
		for p in pairs(present) do
			local raw = p:GetAttribute("EquippedPets")
			local sig = if type(raw) == "string" then raw else ""
			if p ~= LocalPlayer then
				sig = if nearby[p] then PetFollow.truncate(sig, cap) else ""
			elseif rootOf(p) == nil then
				sig = ""
			end
			local f = followers[p]
			if (f and f.sig or "") ~= sig then
				rebuild(p, sig)
			end
		end
		for p, f in pairs(followers) do
			if not present[p] then
				clear(f)
				followers[p] = nil
			end
		end
	end
	local me = rootOf(LocalPlayer)
	for player, f in pairs(followers) do
		local root = rootOf(player)
		if root and #f.models > 0 then
			local pos = root.CFrame.Position
			if me == nil or (pos - me.CFrame.Position).Magnitude < RANGE then
				local moving = f.last ~= nil and (pos - (f.last :: Vector3)).Magnitude > dt * 2
				f.last = pos
				local _, yaw, _ = root.CFrame:ToOrientation()
				local base = CFrame.new(pos - Vector3.new(0, 2.9, 0)) * CFrame.Angles(0, yaw, 0)
				local near = me ~= nil and (pos - me.CFrame.Position).Magnitude < 80
				for i, rig in ipairs(f.rigs) do
					-- Platz in der Formation weich anlaufen, Laufanimation je Tierart
					local target = base * PetFollow.slotOffset(i)
					local current = f.at[i]
					local alpha = math.clamp(dt * 8, 0, 1)
					if (current.Position - target.Position).Magnitude > 40 then
						alpha = 1
					end
					f.at[i] = current:Lerp(target, alpha)
					rig:update(f.at[i], clock + i * 0.37, moving, near)
				end
			end
		end
	end
end

function PetFollow.count(player: Player): number
	local f = followers[player]
	return if f then #f.models else 0
end

function PetFollow.init()
	RunService.Heartbeat:Connect(PetFollow._tick)
end

return PetFollow
