--!strict
-- Anti-Exploit: Bewegungsprüfung (Geschwindigkeit/Teleport), Verstoßzähler und sichere
-- Server-Teleports. Alle Wirtschaftsaktionen sind ohnehin serverseitig validiert.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Streaming = require(script.Parent.Parent.World.Streaming)

local SecurityService = {}

type Track = { lastPos: Vector3?, lastTime: number, grace: number, violations: number, lastValid: CFrame? }
local tracks: { [Player]: Track } = {}

local function track(player: Player): Track
	local t = tracks[player]
	if not t then
		t = { lastPos = nil, lastTime = os.clock(), grace = os.clock() + 5, violations = 0, lastValid = nil }
		tracks[player] = t
	end
	return t
end

-- Verstoß melden. Ab einer Schwelle wird der Spieler entfernt.
function SecurityService.flag(player: Player, reason: string, weight: number?)
	local t = track(player)
	t.violations += weight or 1
	if t.violations >= GameConfig.Security.ViolationKickThreshold then
		warn(string.format("[Security] %s entfernt: %s", player.Name, reason))
		player:Kick("Verdächtige Aktivität erkannt. Bitte tritt erneut bei.")
	end
end

-- Teleport durch den Server (ohne Fehlalarm der Bewegungsprüfung)
function SecurityService.teleport(player: Player, cframe: CFrame)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local t = track(player)
	t.grace = os.clock() + 2
	t.lastPos = cframe.Position
	t.lastValid = cframe
	-- Ziel vorab laden lassen; bis es da ist, hält der Client die Figur an (StreamingIntegrityMode)
	Streaming.prefetch(player, cframe.Position)
	char:PivotTo(cframe)
end

function SecurityService.grace(player: Player, seconds: number)
	local t = track(player)
	t.grace = math.max(t.grace, os.clock() + seconds)
end

local function checkPlayer(player: Player, dt: number)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return
	end
	local t = track(player)
	local pos = root.CFrame.Position
	local now = os.clock()
	if t.lastPos == nil or now < t.grace then
		t.lastPos = pos
		t.lastValid = root.CFrame
		return
	end
	local delta = Vector3.new(pos.X - t.lastPos.X, 0, pos.Z - t.lastPos.Z).Magnitude
	local speed = delta / math.max(dt, 0.05)
	if speed > GameConfig.Security.MaxHorizontalSpeed and root.AssemblyLinearVelocity.Magnitude < 400 then
		-- unrealistisch schnelle Bewegung -> zurücksetzen
		SecurityService.flag(player, string.format("Geschwindigkeit %.0f", speed), 2)
		if t.lastValid then
			t.grace = now + 1
			char:PivotTo(t.lastValid)
		end
		return
	end
	t.lastPos = pos
	t.lastValid = root.CFrame
	-- Verstöße bauen sich langsam ab
	t.violations = math.max(0, t.violations - dt * 0.2)
end

function SecurityService.Init(_registry: any)
	Players.PlayerRemoving:Connect(function(player)
		tracks[player] = nil
	end)
	local function hook(player: Player)
		player.CharacterAdded:Connect(function()
			SecurityService.grace(player, 5)
			track(player).lastPos = nil
		end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, player in ipairs(Players:GetPlayers()) do
		hook(player)
	end
end

function SecurityService.Start()
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(GameConfig.Security.SpeedCheckInterval)
			local now = os.clock()
			local dt = now - last
			last = now
			for _, player in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(checkPlayer, player, dt)
				if not ok then
					warn("[Security] " .. tostring(err))
				end
			end
		end
	end)
end

return SecurityService
