--!strict
-- Interaktionen über ProximityPrompts (Katapult, Tierstationen, Gebäude, Eier-Labor, Kiosk-Stände
-- der Hafen-Insel, VIP-Lounge). Prompts fremder Inseln, die nur der Besitzer nutzen darf, werden
-- lokal ausgeblendet. Der Server prüft jede Aktion erneut.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Workspace = game:GetService("Workspace")

local Client = script.Parent.Parent
local State = require(Client.Core.State)
local Net = require(Client.Core.Net)
local Notify = require(Client.UI.Notify)
local Panels = require(Client.UI.Panels)
local PetsPanel = require(Client.UI.Panels.Pets)
local Catapult = require(script.Parent.Catapult)

local LocalPlayer = Players.LocalPlayer

local Prompts = {}

local OWNER_ONLY = { Throw = true, Station = true, Building = true, LabCollect = true }

local function isMine(prompt: Instance): boolean
	local owner = prompt:GetAttribute("Owner")
	return owner == nil or owner == LocalPlayer.UserId
end

-- Owner-Prompts fremder Inseln ausblenden
function Prompts.filter(prompt: ProximityPrompt)
	local action = prompt:GetAttribute("Action")
	if type(action) == "string" and OWNER_ONLY[action] and not isMine(prompt) then
		prompt.Enabled = false
	end
end

function Prompts.scan(root: Instance)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			Prompts.filter(d)
		end
	end
end

function Prompts.trigger(prompt: ProximityPrompt)
	if not State.loaded then
		return
	end
	local action = prompt:GetAttribute("Action")
	if OWNER_ONLY[action] and not isMine(prompt) then
		Notify.toast("Das gehört nicht dir", "warning")
		return
	end
	local itemId = prompt:GetAttribute("ItemId")
	if action == "Throw" then
		Catapult.press()
	elseif action == "Station" and type(itemId) == "string" then
		PetsPanel.stationDialog(itemId)
	elseif action == "Building" then
		Panels.open("island")
	elseif action == "LabCollect" then
		local ok, data = Net.callOnce("LabCollect")
		if ok and type(data) == "table" then
			Notify.toast(string.format("🥚 %d Ei(er) aus dem Labor abgeholt", data.count or 0), "success")
		end
	elseif action == "OpenPanel" then
		local panel = prompt:GetAttribute("Panel")
		if type(panel) == "string" then
			Panels.open(panel)
		end
	elseif action == "EnterVip" then
		if State.has("vip") then
			Net.callOnce("EnterVip")
		else
			Notify.toast("⭐ Nur für VIPs – hol dir den VIP-Pass!", "info")
			Panels.open("shop", { tab = "passes", focus = "vip" })
		end
	end
end

function Prompts.init()
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player?)
		if player == nil or player == LocalPlayer then
			Prompts.trigger(prompt)
		end
	end)
	Workspace.DescendantAdded:Connect(function(d: Instance)
		if d:IsA("ProximityPrompt") then
			task.defer(Prompts.filter, d)
		end
	end)
	Prompts.scan(Workspace)
end

return Prompts
