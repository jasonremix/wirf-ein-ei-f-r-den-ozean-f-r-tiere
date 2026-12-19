--!strict
-- Wirtschafts-Remotes: Katapulte & Upgrades, Welten (Freischalten/Reisen), Rebirth,
-- Rebirth-Shop, Tränke, tägliche Belohnungen, Offline-Einnahmen, Codes, Kosmetik, Einstellungen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Worlds = require(Shared.Config.Worlds)
local Catapults = require(Shared.Config.Catapults)
local Cosmetics = require(Shared.Config.Cosmetics)
local Format = require(Shared.Logic.Format)
local Domain = script.Parent.Parent.Domain
local EconomyActions = require(Domain.EconomyActions)
local CodeActions = require(Domain.CodeActions)
local Codes = require(script.Parent.Parent.Config.Codes)

local EconomyService = {}
local Reg: any

local function worldIndex(profile: any): number
	local w = Worlds.ById[profile.worlds.current]
	return if w then w.index else 1
end

-- Welt wechseln inkl. Umzug der Insel
function EconomyService.travel(player: Player, worldId: string): (boolean, string?)
	local profile = Reg.DataService.get(player)
	if not profile then
		return false, "Daten nicht geladen"
	end
	if profile.worlds.current == worldId then
		Reg.IslandService.spawnAtHome(player)
		return true, nil
	end
	if Reg.TradeService.isTrading(player) then
		return false, "Beende zuerst deinen Handel"
	end
	local oldIndex = worldIndex(profile)
	local ok, err = EconomyActions.travel(profile, Reg.DataService.ctx(player), worldId)
	if ok then
		Reg.IslandService.relocate(player, oldIndex)
		Reg.PlayerService.refreshAppearance(player)
		Reg.PlayerService.sendSession(player)
	end
	return ok, err
end

function EconomyService.worldInfo(profile: any): { [string]: any }
	local info = {}
	for _, w in ipairs(Worlds.List) do
		local ok, missing = EconomyActions.worldRequirements(profile, w.id)
		info[w.id] = { unlocked = profile.worlds.unlocked[w.id] == true, ready = ok, missing = missing }
	end
	return info
end

function EconomyService.Init(registry: any)
	Reg = registry
end

function EconomyService.Start()
	local N = Reg.Network
	local D = Reg.DataService

	-- Katapult --------------------------------------------------------------------------
	N.handle("BuyUpgrade", { args = { "string" }, rate = 8, burst = 10 }, function(player, upgradeId)
		local ok, err, data = EconomyActions.buyUpgrade(D.get(player), D.ctx(player), upgradeId)
		if ok then
			Reg.IslandService.refresh(player)
		end
		return ok, err, data
	end)
	N.handle("BuyCatapult", { args = { "string" }, rate = 2 }, function(player, catId)
		local profile = D.get(player)
		local ok, err = EconomyActions.buyCatapult(profile, D.ctx(player), catId)
		if ok then
			EconomyActions.equipCatapult(profile, D.ctx(player), catId)
			Reg.IslandService.refresh(player)
			Reg.Network.toast(player, "🏹 Neues Katapult: " .. Catapults.ById[catId].name, "success")
		end
		return ok, err
	end)
	N.handle("EquipCatapult", { args = { "string" }, rate = 3 }, function(player, catId)
		local ok, err = EconomyActions.equipCatapult(D.get(player), D.ctx(player), catId)
		if ok then
			Reg.IslandService.refresh(player)
		end
		return ok, err
	end)

	-- Welten ----------------------------------------------------------------------------
	N.handle("WorldInfo", { args = {}, rate = 2 }, function(player)
		return true, nil, EconomyService.worldInfo(D.get(player))
	end)
	N.handle("UnlockWorld", { args = { "string" }, rate = 1 }, function(player, worldId)
		local profile = D.get(player)
		if Reg.TradeService.isTrading(player) then
			return false, "Beende zuerst deinen Handel"
		end
		local oldIndex = worldIndex(profile)
		local ok, err = EconomyActions.unlockWorld(profile, D.ctx(player), worldId)
		if ok then
			Reg.IslandService.relocate(player, oldIndex)
			Reg.PlayerService.refreshAppearance(player)
			Reg.PlayerService.sendSession(player)
			local w = Worlds.ById[worldId]
			Reg.Network.pushAll("Announce", {
				text = string.format("%s hat die Welt %s %s freigeschaltet!", player.DisplayName, w.icon, w.name),
				color = "#7CFFB2",
			})
			Reg.LeaderboardService.submit(player)
		end
		return ok, err
	end)
	N.handle("Travel", { args = { "string" }, rate = 1 }, function(player, worldId)
		return EconomyService.travel(player, worldId)
	end)

	-- Rebirth ---------------------------------------------------------------------------
	N.handle("Rebirth", { args = {}, rate = 0.5, burst = 1 }, function(player)
		if Reg.TradeService.isTrading(player) then
			return false, "Beende zuerst deinen Handel"
		end
		local ok, err, data = EconomyActions.rebirth(D.get(player), D.ctx(player))
		if ok then
			D.saveNow(player)
			Reg.IslandService.refresh(player)
			Reg.PlayerService.refreshAppearance(player)
			Reg.LeaderboardService.submit(player)
			Reg.Network.pushAll("Announce", {
				text = string.format("%s hat Rebirth Nr. %d erreicht! 🔄", player.DisplayName, data.rebirths),
				color = "#FFD84D",
			})
		end
		return ok, err, data
	end)
	N.handle("BuyPerk", { args = { "string" }, rate = 4 }, function(player, perkId)
		local ok, err, data = EconomyActions.buyPerk(D.get(player), D.ctx(player), perkId)
		if ok then
			Reg.PlayerService.refreshAppearance(player)
		end
		return ok, err, data
	end)

	-- Tränke ----------------------------------------------------------------------------
	N.handle("BuyBoost", { args = { "string" }, rate = 3 }, function(player, boostId)
		return EconomyActions.buyBoost(D.get(player), D.ctx(player), boostId)
	end)
	N.handle("UseBoost", { args = { "string" }, rate = 3 }, function(player, boostId)
		return EconomyActions.useBoost(D.get(player), D.ctx(player), boostId)
	end)

	-- Tägliche Belohnung & Offline -------------------------------------------------------
	N.handle("ClaimDaily", { args = {}, rate = 1 }, function(player)
		local ok, err, data = EconomyActions.claimDaily(D.get(player), D.ctx(player))
		if ok then
			Reg.PlayerService.sendSession(player)
		end
		return ok, err, data
	end)
	N.handle("ClaimOffline", { args = { "boolean" }, rate = 1 }, function(player, double)
		local ok, err, data = EconomyActions.claimOffline(D.get(player), D.ctx(player), double)
		if ok then
			Reg.Network.toast(
				player,
				"💤 Offline-Einnahmen: +" .. Format.number(data.amount) .. " Münzen",
				"success"
			)
		end
		return ok, err, data
	end)

	-- Codes ------------------------------------------------------------------------------
	N.handle("RedeemCode", { args = { "string" }, rate = 0.5, burst = 4 }, function(player, input)
		local profile = D.get(player)
		local ok, err, data = CodeActions.redeem(profile, D.ctx(player), input, Codes)
		if not ok then
			return false, err
		end
		D.saveNow(player)
		local text = CodeActions.describe(data, Format.number)
		data.text = text
		local from = if data.creator then " (von " .. data.creator .. ")" else ""
		Reg.Network.toast(player, "🎟️ Code " .. data.code .. from .. " eingelöst: " .. text, "success")
		return true, nil, data
	end)

	-- Kosmetik --------------------------------------------------------------------------
	N.handle("BuyCosmetic", { args = { "string" }, rate = 3 }, function(player, cosmeticId)
		local ok, err = EconomyActions.buyCosmetic(D.get(player), D.ctx(player), cosmeticId)
		if ok then
			EconomyActions.equipCosmetic(D.get(player), D.ctx(player), cosmeticId)
			Reg.PlayerService.refreshAppearance(player)
			Reg.IslandService.refresh(player)
		end
		return ok, err
	end)
	N.handle("EquipCosmetic", { args = { "string" }, rate = 4 }, function(player, cosmeticId)
		local ok, err = EconomyActions.equipCosmetic(D.get(player), D.ctx(player), cosmeticId)
		if ok then
			Reg.PlayerService.refreshAppearance(player)
			Reg.IslandService.refresh(player)
		end
		return ok, err
	end)
	N.handle("CosmeticStatus", { args = {}, rate = 2 }, function(player)
		local profile = D.get(player)
		local ctx = D.ctx(player)
		local status = {}
		for _, c in ipairs(Cosmetics.List) do
			status[c.id] = EconomyActions.cosmeticUnlocked(profile, ctx, c.id)
		end
		return true, nil, status
	end)

	-- Einstellungen ---------------------------------------------------------------------
	N.handle("SetSetting", { args = { "string", "any" }, rate = 6 }, function(player, key, value)
		if type(value) == "table" then
			return false, "Ungültiger Wert"
		end
		return EconomyActions.setSetting(D.get(player), D.ctx(player), key, value)
	end)
end

return EconomyService
