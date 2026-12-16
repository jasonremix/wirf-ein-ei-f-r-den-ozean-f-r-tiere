--!strict
-- Gamepässe, Entwicklerprodukte (sichere Kaufabwicklung) und VIP.
--
-- ProcessReceipt ist idempotent: Jede PurchaseId wird im Profil vermerkt und nur einmal
-- gutgeschrieben. PurchaseGranted wird erst nach erfolgreichem Speichern gemeldet.

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Monetization = require(Shared.Config.Monetization)
local Stats = require(Shared.Logic.Stats)

local MonetizationService = {}
local Reg: any
local owned: { [Player]: { [string]: boolean } } = {}

function MonetizationService.passes(player: Player): { [string]: boolean }
	return owned[player] or {}
end

function MonetizationService.has(player: Player, key: string): boolean
	local o = owned[player]
	return o ~= nil and o[key] == true
end

local function applyAttributes(player: Player)
	local o = owned[player] or {}
	player:SetAttribute("VIP", o.vip == true)
end

local function pushPasses(player: Player)
	Reg.Network.push(player, "Passes", owned[player] or {})
	applyAttributes(player)
end

function MonetizationService.loadPasses(player: Player)
	local o = {}
	for _, pass in ipairs(Monetization.Gamepasses) do
		if RunService:IsStudio() and Monetization.StudioGrantAllPasses then
			o[pass.key] = true
		elseif pass.id ~= 0 then
			local ok, has = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.id)
			end)
			if ok and has then
				o[pass.key] = true
			end
		end
	end
	owned[player] = o
	pushPasses(player)
end

local function grantProduct(player: Player, product: any): boolean
	local profile = Reg.DataService.get(player)
	if not profile then
		return false
	end
	local ctx = Reg.DataService.ctx(player)
	local Actions = require(script.Parent.Parent.Domain.Actions)
	if product.gems then
		Actions.addGems(profile, ctx, product.gems)
		Reg.Network.toast(
			player,
			string.format("💎 +%d Gems – danke für deine Unterstützung!", product.gems),
			"success"
		)
	elseif product.coinSeconds then
		local perSecond = Stats.incomePerSecond(profile, Actions.stats(ctx))
		local throwValue = (profile.stats.bestDistance or 0) * 10
		local amount = math.max(product.minCoins or 0, math.floor((perSecond + throwValue / 60) * product.coinSeconds))
		Actions.addCoins(profile, ctx, amount)
		Reg.Network.toast(player, "🪙 Münzregen! Du hast viele Münzen erhalten.", "success")
	elseif product.boost then
		local EconomyActions = require(script.Parent.Parent.Domain.EconomyActions)
		EconomyActions.grantBoost(profile, ctx, product.boost, 3)
		Reg.Network.toast(player, "🍀 3 Glückstränke erhalten!", "success")
	end
	return true
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local profile = Reg.DataService.get(player)
	if not profile then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(receipt.PurchaseId)
	if profile.receipts[purchaseId] then
		-- bereits gutgeschrieben (z. B. vorheriger Speicherversuch fehlgeschlagen)
		if Reg.DataService.saveNow(player) then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local product = Monetization.ProductById[receipt.ProductId]
	if not product then
		warn("[Monetization] Unbekanntes Produkt: " .. tostring(receipt.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not grantProduct(player, product) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	profile.receipts[purchaseId] = os.time()
	-- Alte Belege aufräumen (max. 200 behalten)
	local count = 0
	local oldestKey, oldestTime = nil, math.huge
	for k, t in pairs(profile.receipts) do
		count += 1
		if t < oldestTime then
			oldestKey, oldestTime = k, t
		end
	end
	if count > 200 and oldestKey then
		profile.receipts[oldestKey] = nil
	end
	if Reg.DataService.saveNow(player) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function MonetizationService.Init(registry: any)
	Reg = registry
	MarketplaceService.ProcessReceipt = processReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(player: Player, passId: number, purchased: boolean)
			if not purchased then
				return
			end
			local pass = Monetization.PassById[passId]
			if pass then
				owned[player] = owned[player] or {}
				owned[player][pass.key] = true
				pushPasses(player)
				Reg.Network.toast(player, "🎉 Gamepass aktiviert: " .. pass.name, "success")
				-- Werte, die von Pässen abhängen (Plätze, Ausrüstung), neu an den Client senden
				Reg.DataService.markDirty(player, "pets")
				if Reg.PlayerService then
					Reg.PlayerService.refreshPlayer(player)
				end
			end
		end
	)

	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
	end)
end

return MonetizationService
