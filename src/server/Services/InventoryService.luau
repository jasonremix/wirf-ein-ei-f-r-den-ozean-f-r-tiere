--!strict
-- Tier- und Ei-Inventar: Ausrüsten, Sperren, Löschen, Evolution, Stationen, Ei-Kauf und -Auswahl.
-- Alle Änderungen laufen über die reinen Domänenfunktionen. Während eines Handels sind
-- Löschen und Evolution blockiert, damit angebotene Tiere nicht verschwinden.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Eggs = require(Shared.Config.Eggs)
local Animals = require(Shared.Config.Animals)
local Worlds = require(Shared.Config.Worlds)
local Stats = require(Shared.Logic.Stats)
local Format = require(Shared.Logic.Format)
local Domain = script.Parent.Parent.Domain
local PetActions = require(Domain.PetActions)
local EggActions = require(Domain.EggActions)
local Actions = require(Domain.Actions)

local InventoryService = {}
local Reg: any

local function inTrade(player: Player): boolean
	return Reg.TradeService ~= nil and Reg.TradeService.isTrading(player)
end

-- Führt eine Domänenaktion aus und aktualisiert danach Darstellung (Begleiter, Insel)
local function run(
	player: Player,
	fn: (any, any) -> (boolean, string?, any),
	opts: { appearance: boolean?, island: boolean? }?
): (boolean, string?, any)
	local profile = Reg.DataService.get(player)
	local ok, err, data = fn(profile, Reg.DataService.ctx(player))
	if ok and opts then
		if opts.appearance then
			Reg.PlayerService.refreshAppearance(player)
		end
		if opts.island then
			Reg.IslandService.refresh(player)
		end
	end
	return ok, err, data
end

local BOTH = { appearance = true, island = true }

function InventoryService.Init(registry: any)
	Reg = registry
end

function InventoryService.Start()
	local N = Reg.Network

	-- Tiere -------------------------------------------------------------------------------
	N.handle("EquipPet", { args = { "string" }, rate = 8 }, function(player, uid)
		return run(player, function(p, ctx)
			return PetActions.equip(p, ctx, uid)
		end, BOTH)
	end)
	N.handle("UnequipPet", { args = { "string" }, rate = 8 }, function(player, uid)
		return run(player, function(p, ctx)
			return PetActions.unequip(p, ctx, uid)
		end, BOTH)
	end)
	N.handle("UnequipAll", { args = {}, rate = 2 }, function(player)
		return run(player, function(p, ctx)
			return PetActions.unequipAll(p, ctx)
		end, BOTH)
	end)
	N.handle("EquipBest", { args = {}, rate = 2 }, function(player)
		return run(player, function(p, ctx)
			return PetActions.equipBest(p, ctx)
		end, BOTH)
	end)
	N.handle("LockPet", { args = { "string", "boolean" }, rate = 8 }, function(player, uid, locked)
		if inTrade(player) then
			return false, "Während eines Handels nicht möglich"
		end
		return run(player, function(p, ctx)
			return PetActions.setLocked(p, ctx, uid, locked)
		end)
	end)
	N.handle("DeletePets", { args = { "stringList" }, rate = 3 }, function(player, uids)
		if inTrade(player) then
			return false, "Während eines Handels nicht möglich"
		end
		return run(player, function(p, ctx)
			return PetActions.delete(p, ctx, uids)
		end, BOTH)
	end)
	N.handle("EvolvePet", { args = { "string" }, rate = 3 }, function(player, uid)
		if inTrade(player) then
			return false, "Während eines Handels nicht möglich"
		end
		local ok, err, data = run(player, function(p, ctx)
			return PetActions.evolve(p, ctx, uid)
		end, BOTH)
		if ok then
			local profile = Reg.DataService.get(player)
			local pet = profile.pets[data.uid]
			if pet and data.evo >= 3 then
				local a = Animals.ById[pet.id]
				Reg.Network.pushAll("Announce", {
					text = string.format(
						"%s hat %s zur Regenbogen-Stufe entwickelt! 🌈",
						player.DisplayName,
						a and a.name or "ein Tier"
					),
					color = "#FF7AF5",
				})
			end
		end
		return ok, err, data
	end)
	N.handle("PlacePet", { args = { "string", "string" }, rate = 6 }, function(player, uid, stationId)
		return run(player, function(p, ctx)
			return PetActions.place(p, ctx, uid, stationId)
		end, BOTH)
	end)
	N.handle("UnplacePet", { args = { "string" }, rate = 6 }, function(player, uid)
		return run(player, function(p, ctx)
			return PetActions.unplace(p, ctx, uid)
		end, BOTH)
	end)
	N.handle("ClaimCollection", { args = { "string" }, rate = 3 }, function(player, worldId)
		local ok, err, data = run(player, function(p, ctx)
			return PetActions.claimCollection(p, ctx, worldId)
		end)
		if ok then
			local w = Worlds.ById[worldId]
			local text = string.format("📖 Lexikon %s: +%d Gems", w and w.name or worldId, data.gems)
			if data.coinBonus > 0 then
				text ..= string.format(" und dauerhaft +%d %% Münzen!", math.floor(data.coinBonus * 100 + 0.5))
			end
			Reg.Network.toast(player, text, "reward")
		end
		return ok, err, data
	end)
	N.handle("FillStations", { args = {}, rate = 2 }, function(player)
		return run(player, function(p, ctx)
			return PetActions.fillStations(p, ctx)
		end, BOTH)
	end)
	N.handle("SetAutoDelete", { args = { "string", "boolean" }, rate = 4 }, function(player, rarity, enabled)
		return run(player, function(p, ctx)
			return PetActions.setAutoDelete(p, ctx, rarity, enabled)
		end)
	end)

	-- Eier --------------------------------------------------------------------------------
	N.handle("BuyEgg", { args = { "string", "int" }, rate = 4 }, function(player, eggId, count)
		local ok, err, data = run(player, function(p, ctx)
			return EggActions.buy(p, ctx, eggId, count)
		end)
		if ok then
			local egg = Eggs.ById[eggId]
			Reg.Network.toast(player, string.format("🥚 %d× %s gekauft", count, egg.name), "success")
		end
		return ok, err, data
	end)
	N.handle("SelectEgg", { args = { "string" }, rate = 6 }, function(player, eggId)
		return run(player, function(p, ctx)
			return EggActions.select(p, ctx, eggId)
		end)
	end)
	-- Wahrscheinlichkeiten mit aktuellem Glück (inkl. Gamepässe/Tränke)
	N.handle("EggChances", { args = { "string" }, rate = 6 }, function(player, eggId)
		local egg = Eggs.ById[eggId]
		if not egg then
			return false, "Unbekanntes Ei"
		end
		local profile = Reg.DataService.get(player)
		local sctx = Actions.stats(Reg.DataService.ctx(player))
		local luck = Stats.luck(profile, sctx)
		return true, nil, { luck = luck, chances = EggActions.chances(egg, luck), luckText = Format.percent(luck - 1) }
	end)
end

return InventoryService
