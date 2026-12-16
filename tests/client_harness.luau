--!nocheck
-- Client-Umgebung für Rauchtests unter Lune: bildet Roblox-Signale (Ereignisse), fehlende
-- Methoden/Eigenschaften und Client-Services nach, damit UI und Controller headless gebaut,
-- angeklickt und mit simulierten Server-Nachrichten getestet werden können.
-- Eigenschaftsnamen und Enums werden weiterhin von Lune gegen die Reflexionsdatenbank geprüft.

local roblox, task, STUB_SERVICES, ROBLOX_GLOBALS = ...

local H = {}
local Instance = roblox.Instance
local Vector2 = roblox.Vector2
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Enum = roblox.Enum

------------------------------------------------------------------------------------------
-- Signale
------------------------------------------------------------------------------------------
local function newSignal()
	local s = { handlers = {} }
	function s:Connect(fn)
		local entry = { fn = fn }
		table.insert(self.handlers, entry)
		local c = { Connected = true }
		function c.Disconnect()
			c.Connected = false
			local i = table.find(s.handlers, entry)
			if i then
				table.remove(s.handlers, i)
			end
		end
		return c
	end
	function s:Once(fn)
		local c
		c = self:Connect(function(...)
			c.Disconnect()
			fn(...)
		end)
		return c
	end
	function s:Wait()
		return nil
	end
	function s:Fire(...)
		for _, entry in ipairs(table.clone(self.handlers)) do
			entry.fn(...)
		end
	end
	return s
end
H.newSignal = newSignal

-- Starke Schlüssel: Lune erzeugt für eine Instanz ohne Lua-Referenz ein neues Userdata-Objekt
local store = {}
function H.event(inst, name)
	local t = store[inst]
	if not t then
		t = {}
		store[inst] = t
	end
	if not t[name] then
		t[name] = newSignal()
	end
	return t[name]
end
function H.fire(inst, name, ...)
	H.event(inst, name):Fire(...)
end
function H.connections(inst, name)
	local t = store[inst]
	return t and t[name] and #t[name].handlers or 0
end

local EVENTS = {
	"Activated",
	"MouseButton1Click",
	"MouseButton1Down",
	"MouseButton1Up",
	"MouseButton2Click",
	"MouseEnter",
	"MouseLeave",
	"MouseMoved",
	"MouseWheelForward",
	"MouseWheelBackward",
	"InputBegan",
	"InputEnded",
	"InputChanged",
	"FocusLost",
	"Focused",
	"Changed",
	"ChildAdded",
	"ChildRemoved",
	"DescendantAdded",
	"DescendantRemoving",
	"Destroying",
	"AncestryChanged",
	"Touched",
	"TouchEnded",
	"Triggered",
	"TriggerEnded",
	"PromptShown",
	"PromptHidden",
	"SelectionGained",
	"SelectionLost",
	"Died",
	"Running",
	"StateChanged",
	"CharacterAdded",
	"CharacterRemoving",
	"OnClientEvent",
	"Ended",
	"Played",
	"Stopped",
	"MoveToFinished",
	"Completed",
}
for _, name in ipairs(EVENTS) do
	roblox.implementProperty("Instance", name, function(inst)
		return H.event(inst, name)
	end)
end
roblox.implementMethod("Instance", "GetPropertyChangedSignal", function(inst, prop)
	return H.event(inst, "Changed:" .. prop)
end)
roblox.implementMethod("Instance", "GetAttributeChangedSignal", function(inst, attr)
	return H.event(inst, "Attr:" .. attr)
end)
roblox.implementMethod("Instance", "WaitForChild", function(inst, name, timeout)
	local c = inst:FindFirstChild(name)
	if not c then
		-- Mit Zeitlimit liefert Roblox nil; ohne würde es ewig warten -> im Test ein Fehler
		if timeout ~= nil then
			return nil
		end
		error("WaitForChild: '" .. tostring(name) .. "' fehlt in " .. inst:GetFullName(), 2)
	end
	return c
end)
local noop = function() end
for _, m in ipairs({ "Play", "Stop", "Pause", "Resume" }) do
	roblox.implementMethod("Sound", m, noop)
end
roblox.implementMethod("ParticleEmitter", "Emit", noop)
roblox.implementMethod("TextBox", "CaptureFocus", noop)
roblox.implementMethod("TextBox", "ReleaseFocus", noop)
roblox.implementMethod("Humanoid", "MoveTo", noop)
roblox.implementMethod("Humanoid", "ChangeState", noop)
-- Erweiterungspunkte für die Integrationsumgebung (Methoden lassen sich nur einmal registrieren)
H.hooks = {}
roblox.implementMethod("Player", "IsFriendsWith", function(p, otherId)
	if H.hooks.isFriendsWith then
		return H.hooks.isFriendsWith(p, otherId)
	end
	return false
end)

-- Laufzeit-Eigenschaften ohne Standardwert
roblox.implementProperty("GuiBase2d", "AbsoluteSize", function()
	return Vector2.new(400, 300)
end)
roblox.implementProperty("GuiBase2d", "AbsolutePosition", function()
	return Vector2.new(0, 0)
end)
roblox.implementProperty("UIGridStyleLayout", "AbsoluteContentSize", function()
	return Vector2.new(300, 600)
end)
for _, cls in ipairs({ "TextLabel", "TextButton", "TextBox" }) do
	roblox.implementProperty(cls, "TextBounds", function()
		return Vector2.new(120, 24)
	end)
end
roblox.implementProperty("Camera", "ViewportSize", function()
	return Vector2.new(1280, 720)
end)
roblox.implementProperty("BasePart", "Position", function(p)
	return p.CFrame.Position
end, function(p, v)
	p.CFrame = CFrame.new(v) * p.CFrame.Rotation
end)

------------------------------------------------------------------------------------------
-- Welt, Spieler, Kamera
------------------------------------------------------------------------------------------
local workspaceInst = Instance.new("Workspace")
local camera = Instance.new("Camera")
camera.Name = "Camera"
camera.Parent = workspaceInst
roblox.implementProperty("Workspace", "CurrentCamera", function()
	return camera
end)
roblox.implementMethod("Workspace", "GetServerTimeNow", function()
	if H.hooks.serverTime then
		return H.hooks.serverTime()
	end
	return os.time()
end)
roblox.implementMethod("Workspace", "Raycast", function()
	return nil
end)
H.workspace = workspaceInst
H.camera = camera

local player = Instance.new("Player")
player.Name = "Tester"
player.DisplayName = "Tester"
player.UserId = 42
local playerGui = Instance.new("PlayerGui")
playerGui.Name = "PlayerGui"
playerGui.Parent = player
local character = Instance.new("Model")
character.Name = "Tester"
local hrp = Instance.new("Part")
hrp.Name = "HumanoidRootPart"
hrp.Size = Vector3.new(2, 2, 1)
hrp.Parent = character
character.PrimaryPart = hrp
local humanoid = Instance.new("Humanoid")
-- Eigenschaften ohne Standardwert in Lune explizit setzen
humanoid.Health = 100
humanoid.MaxHealth = 100
humanoid.Parent = character
hrp.AssemblyLinearVelocity = Vector3.new()
character.Parent = workspaceInst
-- Character ist eine echte Ref-Eigenschaft mit Standardwert: direkt setzen
player.Character = character
H.player = player
H.character = character
H.rootPart = hrp
H.playerGui = playerGui

local lighting = Instance.new("Lighting")
local soundService = Instance.new("SoundService")

------------------------------------------------------------------------------------------
-- Services
------------------------------------------------------------------------------------------
local services = {}

services.Players = {
	LocalPlayer = player,
	PlayerAdded = newSignal(),
	PlayerRemoving = newSignal(),
	GetPlayers = function()
		return { player }
	end,
	GetPlayerByUserId = function(_, id)
		return if id == player.UserId then player else nil
	end,
	GetPlayerFromCharacter = function(_, model)
		return if model == character then player else nil
	end,
	GetUserThumbnailAsync = function()
		return "rbxasset://textures/ui/GuiImagePlaceholder.png", true
	end,
}

H.inputState = { touch = false, gamepad = false, lastInput = Enum.UserInputType.MouseButton1 }
services.UserInputService = setmetatable({
	InputBegan = newSignal(),
	InputEnded = newSignal(),
	InputChanged = newSignal(),
	LastInputTypeChanged = newSignal(),
	TouchTap = newSignal(),
	GetLastInputType = function()
		return H.inputState.lastInput
	end,
	GetMouseLocation = function()
		return Vector2.new(640, 360)
	end,
	IsKeyDown = function()
		return false
	end,
	GetFocusedTextBox = function()
		return nil
	end,
	GetConnectedGamepads = function()
		return {}
	end,
}, {
	__index = function(_, key)
		if key == "TouchEnabled" then
			return H.inputState.touch
		elseif key == "GamepadEnabled" then
			return H.inputState.gamepad
		elseif key == "KeyboardEnabled" or key == "MouseEnabled" then
			return not H.inputState.touch
		end
		return nil
	end,
})

services.TweenService = {
	Create = function(_, inst, _info, goals)
		local tween = { Completed = newSignal(), PlaybackState = Enum.PlaybackState.Begin }
		function tween.Play()
			for k, v in pairs(goals) do
				inst[k] = v
			end
			tween.Completed:Fire(Enum.PlaybackState.Completed)
		end
		function tween.Cancel() end
		function tween.Pause() end
		function tween.Destroy() end
		return tween
	end,
}

services.RunService = {
	Heartbeat = newSignal(),
	RenderStepped = newSignal(),
	Stepped = newSignal(),
	IsStudio = function()
		return false
	end,
	IsClient = function()
		return true
	end,
	IsServer = function()
		return false
	end,
	BindToRenderStep = function(_, _name, _prio, fn)
		services.RunService.RenderStepped:Connect(fn)
	end,
	UnbindFromRenderStep = noop,
}

services.MarketplaceService = {
	PromptGamePassPurchase = function(_, _p, id)
		H.lastPrompt = { kind = "pass", id = id }
	end,
	PromptProductPurchase = function(_, _p, id)
		H.lastPrompt = { kind = "product", id = id }
	end,
	PromptGamePassPurchaseFinished = newSignal(),
	PromptProductPurchaseFinished = newSignal(),
}

services.ProximityPromptService = {
	PromptTriggered = newSignal(),
	PromptShown = newSignal(),
	PromptHidden = newSignal(),
	Enabled = true,
}

services.GuiService = {
	SelectedObject = nil,
	MenuIsOpen = false,
	MenuOpened = newSignal(),
	MenuClosed = newSignal(),
	IsTenFootInterface = function()
		return false
	end,
	GetGuiInset = function()
		return Vector2.new(0, 58), Vector2.new(0, 0)
	end,
}

services.StarterGui = { SetCoreGuiEnabled = noop, SetCore = noop }
services.ContextActionService = { BindAction = noop, UnbindAction = noop, BindActionAtPriority = noop }
services.TextService = {
	GetTextSize = function()
		return Vector2.new(120, 24)
	end,
}
services.Debris = { AddItem = noop }
services.TextChatService = { OnIncomingMessage = nil :: any }
services.SocialService = {
	PromptGameInvite = noop,
	CanSendGameInviteAsync = function()
		return false
	end,
}
services.Workspace = workspaceInst
services.Lighting = lighting
services.SoundService = soundService
services.CollectionService = STUB_SERVICES.CollectionService
do
	local cs = services.CollectionService
	local added, removed = {}, {}
	-- Getaggte Instanzen im Arbeitsbereich suchen (Tags verwaltet der Stub in run.luau)
	cs.GetTagged = function(self, tag)
		local list = {}
		for _, d in ipairs(workspaceInst:GetDescendants()) do
			if self:HasTag(d, tag) then
				table.insert(list, d)
			end
		end
		return list
	end
	cs.GetInstanceAddedSignal = function(_, tag)
		added[tag] = added[tag] or newSignal()
		return added[tag]
	end
	cs.GetInstanceRemovedSignal = function(_, tag)
		removed[tag] = removed[tag] or newSignal()
		return removed[tag]
	end
end
H.services = services

function H.install()
	for name, svc in pairs(services) do
		STUB_SERVICES[name] = svc
	end
	ROBLOX_GLOBALS.workspace = workspaceInst
end

-- Zustand früherer Tests entfernen (Handler an Services, Oberflächen, Weltobjekte)
function H.reset()
	for _, svc in pairs(services) do
		if type(svc) == "table" then
			for _, v in pairs(svc) do
				if type(v) == "table" and v.handlers and v.Fire then
					table.clear(v.handlers)
				end
			end
		end
	end
	for _, c in ipairs(playerGui:GetChildren()) do
		c:Destroy()
	end
	for _, c in ipairs(workspaceInst:GetChildren()) do
		if c ~= camera and c ~= character then
			c:Destroy()
		end
	end
	for name in pairs(player:GetAttributes()) do
		player:SetAttribute(name, nil)
	end
	for _, c in ipairs(player:GetChildren()) do
		if c ~= playerGui then
			c:Destroy()
		end
	end
	character.Parent = workspaceInst
	player.Character = character
	hrp.CFrame = CFrame.new(0, 10, 0)
	camera.CameraType = Enum.CameraType.Custom
	H.lastPrompt = nil
end

-- Einen Frame simulieren
function H.step(dt)
	dt = dt or 1 / 30
	services.RunService.Stepped:Fire(os.clock(), dt)
	services.RunService.RenderStepped:Fire(dt)
	services.RunService.Heartbeat:Fire(dt)
end

-- Tastendruck simulieren
function H.key(keyCode, began)
	local input = {
		KeyCode = keyCode,
		UserInputType = Enum.UserInputType.Keyboard,
		UserInputState = if began == false then Enum.UserInputState.End else Enum.UserInputState.Begin,
		Position = Vector3.new(640, 360, 0),
		Delta = Vector3.new(),
	}
	if began == false then
		services.UserInputService.InputEnded:Fire(input, false)
	else
		services.UserInputService.InputBegan:Fire(input, false)
	end
end

-- Alle Buttons unterhalb einer Instanz (für Klick-Tests)
function H.buttons(root)
	local list = {}
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiButton") then
			table.insert(list, d)
		end
	end
	return list
end

function H.click(button)
	H.fire(button, "MouseButton1Click")
	H.fire(button, "Activated")
end

function H.findText(root, pattern)
	for _, d in ipairs(root:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and string.find(d.Text, pattern, 1, true) then
			return d
		end
	end
	return nil
end

return H
