--!strict
-- Ein Katapultwurf: Weite berechnen (serverseitig, deterministisch), Ei verbrauchen,
-- Münzen/XP/Gems/Event-Tokens vergeben, Tier schlüpfen lassen und Rekorde aktualisieren.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Eggs = require(Shared.Config.Eggs)
local Worlds = require(Shared.Config.Worlds)
local Animals = require(Shared.Config.Animals)
local Rarities = require(Shared.Config.Rarities)
local Ballistics = require(Shared.Logic.Ballistics)
local Formulas = require(Shared.Logic.Formulas)
local Stats = require(Shared.Logic.Stats)
local Actions = require(script.Parent.Actions)
local EggActions = require(script.Parent.EggActions)
local PetActions = require(script.Parent.PetActions)

local ThrowActions = {}

export type Input = {
	angle: number,
	power: number,
	eggId: string,
	wind: number,
	worldId: string,
}

function ThrowActions.launchHeight(): number
	return 3
end

-- Berechnet nur die Flugbahn-Parameter (ohne Seiteneffekte) – auch für die Client-Vorschau
function ThrowActions.params(profile: any, ctx: Actions.Ctx, input: Input, spread: number): Ballistics.Params
	local egg = Eggs.ById[input.eggId] or Eggs.ById[Eggs.DefaultEgg]
	local sctx = Actions.stats(ctx)
	local angle = math.clamp(input.angle, GameConfig.Throw.MinAngle, GameConfig.Throw.MaxAngle)
	local power = math.clamp(input.power, GameConfig.Throw.MeterMin, 1)
	local speed = Stats.launchSpeed(profile, sctx) * power * (1 + spread)
	return {
		speed = speed,
		angle = angle,
		drag = Stats.drag(profile, egg.aero),
		wind = math.clamp(input.wind, -GameConfig.Throw.MaxWind, GameConfig.Throw.MaxWind),
		gravity = GameConfig.Throw.Gravity,
		height = ThrowActions.launchHeight(),
	}
end

function ThrowActions.perform(profile: any, ctx: Actions.Ctx, input: Input): (boolean, string?, any)
	local egg = Eggs.ById[input.eggId]
	if not egg then
		return false, "Unbekanntes Ei", nil
	end
	local world = Worlds.ById[input.worldId]
	if not world or not profile.worlds.unlocked[input.worldId] then
		return false, "Ungültige Welt", nil
	end
	if type(input.angle) ~= "number" or input.angle ~= input.angle then
		return false, "Ungültiger Winkel", nil
	end
	if type(input.power) ~= "number" or input.power ~= input.power then
		return false, "Ungültige Kraft", nil
	end
	-- Event-Eier nur während ihres Events werfen (Eier bleiben sonst im Inventar)
	if egg.world == "event" and ctx.activeEvent ~= egg.event then
		return false, "Dieses Event-Ei kann erst beim nächsten Event geworfen werden", nil
	end
	local consumed, err = EggActions.consume(profile, ctx, egg.id)
	if not consumed then
		return false, err, nil
	end

	local spread = ctx.rng:range(-GameConfig.Throw.RandomSpread, GameConfig.Throw.RandomSpread)
	local params = ThrowActions.params(profile, ctx, input, spread)
	local solved = Ballistics.solve(params)
	local distance = math.floor(solved.distance * 10) / 10
	local sctx = Actions.stats(ctx)

	-- Münzen
	local coins = math.max(1, math.floor(distance * world.coinMultiplier * Stats.throwCoinMultiplier(profile, sctx)))
	Actions.addCoins(profile, ctx, coins)

	-- Schlüpfen
	local luck = Stats.luck(profile, sctx) * Formulas.distanceLuck(distance)
	local animalId = EggActions.roll(egg, luck, ctx.rng)
	local animal = Animals.ById[animalId]
	local rarity = Rarities.ById[animal.rarity]
	local hatch = {
		animal = animalId,
		rarity = animal.rarity,
		uid = nil :: string?,
		autoDeleted = false,
		full = false,
		refund = 0,
		new = not profile.discovered[animalId], -- erste Begegnung mit dieser Art
	}
	if hatch.new then
		profile.discovered[animalId] = true
		ctx.dirty("discovered")
	end
	if profile.autoDelete[animal.rarity] then
		hatch.autoDeleted = true
		hatch.refund = math.floor(animal.income * 20)
		Actions.addCoins(profile, ctx, hatch.refund)
	else
		local uid, giveErr = PetActions.give(profile, ctx, animalId, 0)
		if uid then
			hatch.uid = uid
		else
			hatch.full = giveErr ~= nil
			hatch.refund = math.floor(animal.income * 20)
			Actions.addCoins(profile, ctx, hatch.refund)
		end
	end

	-- Statistik & Rekorde
	local st = profile.stats
	st.throws += 1
	st.hatched += 1
	st.totalDistance += distance
	local previousBest = st.bestDistance
	local isRecord = distance > previousBest
	if isRecord then
		st.bestDistance = distance
	end
	local worldBest = st.bestByWorld[world.id] or 0
	if distance > worldBest then
		st.bestByWorld[world.id] = distance
	end
	ctx.dirty("stats")

	-- Gems: Rekord (mind. 1 % besser) und seltener Zufallsfund
	local gems = 0
	if isRecord and distance - previousBest >= math.max(1, previousBest * 0.01) then
		gems += Formulas.recordGems(distance)
	end
	if ctx.rng:next() < 0.03 then
		gems += ctx.rng:int(1, 3)
	end
	if gems > 0 then
		Actions.addGems(profile, ctx, gems)
	end

	-- Event-Tokens
	local tokens = 0
	if ctx.activeEvent then
		tokens = Formulas.eventTokens(distance)
		local ev = profile.events[ctx.activeEvent]
		if not ev then
			ev = { tokens = 0, earned = 0 }
			profile.events[ctx.activeEvent] = ev
		end
		ev.tokens = (ev.tokens or 0) + tokens
		ev.earned = (ev.earned or 0) + tokens
		ctx.dirty("events")
	end

	-- XP
	local xp = Formulas.xpFromThrow(distance) + rarity.order * 3
	local levelUps, levelGems = Actions.addXp(profile, ctx, xp)

	-- Ausgewähltes Ei leer? Auf kostenloses Ei zurückfallen
	if egg.currency ~= "free" and (profile.eggs[egg.id] or 0) <= 0 then
		profile.selectedEgg = Eggs.DefaultEgg
		ctx.dirty("selectedEgg")
	end

	return true,
		nil,
		{
			params = params,
			distance = distance,
			flightTime = solved.flightTime,
			coins = coins,
			gems = gems + levelGems,
			tokens = tokens,
			xp = xp,
			levelUps = levelUps,
			record = isRecord,
			previousBest = previousBest,
			hatch = hatch,
			luck = luck,
			egg = egg.id,
			world = world.id,
		}
end

return ThrowActions
