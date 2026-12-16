--!strict
-- Handel zwischen zwei Spielern. Die Ausführung ist atomar: Erst wird ALLES geprüft,
-- dann wird ohne Unterbrechung (kein Yield) getauscht. Schlägt eine Prüfung fehl,
-- wird nichts verändert. Übertragene Tiere bekommen im Zielprofil eine neue UID.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Animals = require(Shared.Config.Animals)
local Stats = require(Shared.Logic.Stats)
local Actions = require(script.Parent.Actions)

local TradeLogic = {}

export type Offer = { pets: { string }, gems: number }

function TradeLogic.emptyOffer(): Offer
	return { pets = {}, gems = 0 }
end

-- Prüft ein einzelnes Angebot gegen das Profil des Anbietenden
function TradeLogic.validateOffer(profile: any, offer: Offer): (boolean, string?)
	if type(offer) ~= "table" or type(offer.pets) ~= "table" then
		return false, "Ungültiges Angebot"
	end
	if #offer.pets > GameConfig.Trade.MaxPetsPerSide then
		return false, "Zu viele Tiere im Angebot"
	end
	local seen = {}
	for _, uid in ipairs(offer.pets) do
		if type(uid) ~= "string" or seen[uid] then
			return false, "Ungültiges Tier im Angebot"
		end
		seen[uid] = true
		local pet = profile.pets[uid]
		if not pet then
			return false, "Ein angebotenes Tier existiert nicht mehr"
		end
		if pet.locked then
			return false, "Gesperrte Tiere können nicht gehandelt werden"
		end
		if not Animals.ById[pet.id] then
			return false, "Unbekanntes Tier im Angebot"
		end
	end
	local gems = offer.gems
	if
		type(gems) ~= "number"
		or gems ~= gems
		or gems < 0
		or gems ~= math.floor(gems)
		or gems > GameConfig.Trade.MaxGems
	then
		return false, "Ungültige Gem-Anzahl"
	end
	if profile.gems < gems then
		return false, "Nicht genug Gems"
	end
	return true, nil
end

-- Führt den Handel aus. ctxA/ctxB enthalten die Gamepässe (für Inventarplätze).
function TradeLogic.execute(
	profileA: any,
	ctxA: Actions.Ctx,
	offerA: Offer,
	profileB: any,
	ctxB: Actions.Ctx,
	offerB: Offer
): (boolean, string?, any)
	if profileA == profileB then
		return false, "Handel mit sich selbst ist nicht möglich", nil
	end
	local okA, errA = TradeLogic.validateOffer(profileA, offerA)
	if not okA then
		return false, errA, nil
	end
	local okB, errB = TradeLogic.validateOffer(profileB, offerB)
	if not okB then
		return false, errB, nil
	end
	if #offerA.pets == 0 and #offerB.pets == 0 and offerA.gems == 0 and offerB.gems == 0 then
		return false, "Das Angebot ist leer", nil
	end
	-- Inventarplätze prüfen
	local countA = Stats.petCount(profileA) - #offerA.pets + #offerB.pets
	local countB = Stats.petCount(profileB) - #offerB.pets + #offerA.pets
	if countA > Stats.petSlots(profileA, Actions.stats(ctxA)) then
		return false, "Das Tierinventar des ersten Spielers ist zu voll", nil
	end
	if countB > Stats.petSlots(profileB, Actions.stats(ctxB)) then
		return false, "Das Tierinventar des zweiten Spielers ist zu voll", nil
	end

	-- Ab hier: atomarer Tausch (keine Yields, keine Fehlerpfade mehr)
	local movedA, movedB = {}, {}
	for _, uid in ipairs(offerA.pets) do
		local pet = profileA.pets[uid]
		profileA.pets[uid] = nil
		table.insert(movedA, pet)
	end
	for _, uid in ipairs(offerB.pets) do
		local pet = profileB.pets[uid]
		profileB.pets[uid] = nil
		table.insert(movedB, pet)
	end
	local receivedA, receivedB = {}, {}
	for _, pet in ipairs(movedB) do
		local uid = Actions.newPetUid(profileA, ctxA)
		profileA.pets[uid] = { id = pet.id, evo = pet.evo or 0, locked = false, equipped = false, t = ctxA.now }
		table.insert(receivedA, uid)
	end
	for _, pet in ipairs(movedA) do
		local uid = Actions.newPetUid(profileB, ctxB)
		profileB.pets[uid] = { id = pet.id, evo = pet.evo or 0, locked = false, equipped = false, t = ctxB.now }
		table.insert(receivedB, uid)
	end
	profileA.gems = profileA.gems - offerA.gems + offerB.gems
	profileB.gems = profileB.gems - offerB.gems + offerA.gems
	profileA.stats.trades += 1
	profileB.stats.trades += 1

	local function log(
		profile: any,
		partner: string,
		gave: { any },
		got: { any },
		gemsOut: number,
		gemsIn: number,
		now: number
	)
		local function names(list)
			local out = {}
			for _, p in ipairs(list) do
				table.insert(out, p.id .. ":" .. tostring(p.evo or 0))
			end
			return out
		end
		table.insert(
			profile.tradeLog,
			1,
			{ t = now, partner = partner, gave = names(gave), got = names(got), gemsOut = gemsOut, gemsIn = gemsIn }
		)
		while #profile.tradeLog > 20 do
			table.remove(profile.tradeLog)
		end
	end
	log(profileA, tostring(ctxB.userId or "?"), movedA, movedB, offerA.gems, offerB.gems, ctxA.now)
	log(profileB, tostring(ctxA.userId or "?"), movedB, movedA, offerB.gems, offerA.gems, ctxB.now)

	for _, ctx in ipairs({ ctxA, ctxB }) do
		ctx.dirty("pets")
		ctx.dirty("gems")
		ctx.dirty("stats")
		ctx.dirty("tradeLog")
		ctx.dirty("petCounter")
	end
	return true, nil, { receivedA = receivedA, receivedB = receivedB }
end

return TradeLogic
