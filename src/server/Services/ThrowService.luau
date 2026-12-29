--!strict
-- Katapultwürfe: Zwei-Schritt-Ablauf mit serverseitiger Zeitmessung.
--  1. ThrowBegin: Server prüft Nähe zum eigenen Katapult, Nachladezeit und Ei, merkt sich die Startzeit.
--  2. ThrowRelease(winkel, clientZeit): Server bestimmt die Kraft aus der eigenen Zeitmessung
--     (Client-Zeit nur innerhalb einer Toleranz), berechnet die Weite deterministisch und vergibt Belohnungen.
-- Andere Spieler in Sichtweite erhalten eine "ThrowVisual"-Nachricht, um den Flug ebenfalls zu sehen
-- (Nachbarn immer, Entferntere nur bis zu einem Kontingent pro Sekunde; hält auch große Server ruhig).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Eggs = require(Shared.Config.Eggs)
local Animals = require(Shared.Config.Animals)
local Rarities = require(Shared.Config.Rarities)
local LiveEvents = require(Shared.Config.LiveEvents)
local Formulas = require(Shared.Logic.Formulas)
local Format = require(Shared.Logic.Format)
local Ballistics = require(Shared.Logic.Ballistics)
local Stats = require(Shared.Logic.Stats)
local Layout = require(Shared.Logic.Layout)
local Domain = script.Parent.Parent.Domain
local ThrowActions = require(Domain.ThrowActions)
local Actions = require(Domain.Actions)
local Streaming = require(script.Parent.Parent.World.Streaming)

local ThrowService = {}
local Reg: any

type State = { charging: boolean, startedAt: number, nextAt: number, wind: number, eggId: string? }
local states: { [Player]: State } = {}

local windRng = Random.new()

-- Serverweite Ansagen drosseln: Bei vielen Spielern würden sie sonst ständig laufen.
-- Geheime und exklusive Funde (Stufe 8+) kommen immer durch.
local ANNOUNCE_PER_SECOND = 0.4
local ANNOUNCE_BURST = 3
local ANNOUNCE_ALWAYS = 8
local announceTokens = ANNOUNCE_BURST
local announceLast = os.clock()

function ThrowService.announceAllowed(order: number): boolean
	local now = os.clock()
	announceTokens = math.min(ANNOUNCE_BURST, announceTokens + (now - announceLast) * ANNOUNCE_PER_SECOND)
	announceLast = now
	if order >= ANNOUNCE_ALWAYS then
		return true
	end
	if announceTokens >= 1 then
		announceTokens -= 1
		return true
	end
	return false
end

-- Wo steht das Katapult? (Fallback: Spielerfigur)
local function originOf(player: Player): Vector3?
	local pos = Reg.IslandService.catapultPosition(player)
	if pos then
		return pos
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.CFrame.Position else nil
end

-- An Nachbarn des Katapults senden (Laden/Abbruch des Eis)
local function pushNeighbours(player: Player, kind: string, extra: number)
	local origin = originOf(player)
	if origin then
		Reg.Network.pushNear(player, kind, { userId = player.UserId }, {
			from = origin,
			radius = GameConfig.Throw.NearRadius + extra,
		})
	end
end

local function newWind(): number
	-- leichte Tendenz zu schwachem Wind, gerundet auf 0,1 m/s
	local w = (windRng:NextNumber() * 2 - 1) ^ 3 * GameConfig.Throw.MaxWind
	return math.floor(w * 10 + 0.5) / 10
end

local function state(player: Player): State
	local s = states[player]
	if not s then
		s = { charging = false, startedAt = 0, nextAt = 0, wind = newWind(), eggId = nil }
		states[player] = s
	end
	return s
end

function ThrowService.wind(player: Player): number
	return state(player).wind
end

local function nearCatapult(player: Player): boolean
	local pos = Reg.IslandService.catapultPosition(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not pos or not root then
		return false
	end
	return (root.CFrame.Position - pos).Magnitude <= GameConfig.Throw.CatapultUseRadius
end

local function begin(player: Player): (boolean, string?, any)
	local profile = Reg.DataService.get(player)
	local s = state(player)
	local now = os.clock()
	if now < s.nextAt - 0.1 then
		return false, "Katapult lädt nach…", { wait = s.nextAt - now }
	end
	if not nearCatapult(player) then
		return false, "Stell dich an dein Katapult", nil
	end
	local eggId = profile.selectedEgg
	local egg = Eggs.ById[eggId]
	if not egg then
		eggId = Eggs.DefaultEgg
		egg = Eggs.ById[eggId]
	end
	if egg.currency ~= "free" and (profile.eggs[eggId] or 0) <= 0 then
		return false, "Du hast keine Eier dieser Sorte mehr", nil
	end
	s.charging = true
	s.startedAt = now
	s.eggId = eggId
	player:SetAttribute("Charging", true)
	pushNeighbours(player, "ThrowCharge", 0)
	return true, nil, { wind = s.wind, egg = eggId }
end

local function cancel(player: Player)
	local s = state(player)
	s.charging = false
	player:SetAttribute("Charging", false)
end

local function release(player: Player, angle: number, clientElapsed: number): (boolean, string?, any)
	local s = state(player)
	if not s.charging then
		return false, "Kein Wurf vorbereitet", nil
	end
	s.charging = false
	player:SetAttribute("Charging", false)
	local now = os.clock()
	local serverElapsed = now - s.startedAt
	if serverElapsed > GameConfig.Throw.MaxChargeTime then
		return false, "Zu lange gezielt – versuche es erneut", nil
	end
	-- Client-Zeit nur akzeptieren, wenn sie zur Servermessung passt (Latenzausgleich)
	local elapsed = serverElapsed
	if clientElapsed >= 0 and math.abs(clientElapsed - serverElapsed) <= GameConfig.Throw.ClientTimingTolerance then
		elapsed = clientElapsed
	end
	local power = Formulas.meterValue(elapsed)
	if not nearCatapult(player) then
		return false, "Stell dich an dein Katapult", nil
	end

	local profile = Reg.DataService.get(player)
	local ctx = Reg.DataService.ctx(player)
	local ok, err, result = ThrowActions.perform(profile, ctx, {
		angle = angle,
		power = power,
		eggId = s.eggId or profile.selectedEgg,
		wind = s.wind,
		worldId = profile.worlds.current,
	})
	if not ok then
		return false, err, nil
	end
	local sctx = Actions.stats(ctx)
	local reload = Stats.reload(profile, sctx)
	s.nextAt = now + reload
	local usedWind = s.wind
	s.wind = newWind()

	-- Darstellung: Weite in Studs (logarithmisch gestaucht) und Flugzeit für die Animation
	local studs =
		Ballistics.visualDistance(result.distance, GameConfig.Throw.VisualScale, GameConfig.Throw.VisualDivisor)
	local visualTime =
		Ballistics.visualTime(result.distance, GameConfig.Throw.VisualMinTime, GameConfig.Throw.VisualMaxTime)
	local origin = Reg.IslandService.catapultPosition(player)
	local payload = {
		userId = player.UserId,
		name = player.DisplayName,
		origin = origin,
		studs = studs,
		visualTime = visualTime,
		distance = result.distance,
		egg = result.egg,
		animal = result.hatch.animal,
		rarity = result.hatch.rarity,
		angle = result.params.angle,
		skin = player:GetAttribute("EggSkin"),
		trail = player:GetAttribute("Trail"),
	}
	result.studs = studs
	result.visualTime = visualTime
	result.origin = origin
	result.reload = reload
	result.wind = usedWind
	result.nextWind = s.wind
	result.power = power
	if origin then
		local landing = Vector3.new(origin.X, 0, Layout.landingZ(origin.X, origin.Z, studs))
		-- Der Werfer sieht den Aufschlag oft weit draußen: Wasser dort rechtzeitig laden
		Streaming.prefetch(player, landing, visualTime)
		Reg.Network.pushNear(player, "ThrowVisual", payload, {
			from = origin,
			to = landing,
			near = GameConfig.Throw.NearRadius,
			radius = GameConfig.Throw.ViewRadius,
			perSecond = GameConfig.Throw.FarPerSecond,
		})
	end

	-- Ankündigung seltener Funde
	local animal = Animals.ById[result.hatch.animal]
	local rarity = Rarities.ById[animal.rarity]
	-- Bei starken Glücks-Events nur noch die seltensten Funde ansagen (sonst laufen die Ansagen über)
	local live = Reg.LiveEventService.multipliers()
	local quiet = live ~= nil
		and live.luck >= LiveEvents.QuietAnnounceLuck
		and rarity.order < Rarities.ById[LiveEvents.QuietAnnounceRarity].order
	if rarity.announce and not quiet and ThrowService.announceAllowed(rarity.order) then
		-- erst wenn das Ei aufplatzt (sonst verrät die Ansage den Fund vorher)
		task.delay(visualTime + GameConfig.hatchDelay(rarity.order), function()
			Reg.Network.pushAll("Announce", {
				text = string.format(
					"%s hat %s (%s) bei %s geschlüpft!",
					player.DisplayName,
					animal.name,
					rarity.name,
					Format.distance(result.distance)
				),
				color = rarity.color,
				rarity = rarity.id,
			})
		end)
	end
	-- Ansicht aktualisieren (Level/Weite auf Namensschild, Rangliste)
	if result.levelUps > 0 then
		Reg.PlayerService.refreshAppearance(player)
	end
	if result.record then
		Reg.LeaderboardService.submit(player)
	end
	return true, nil, result
end

function ThrowService.Init(registry: any)
	Reg = registry
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

function ThrowService.Start()
	local N = Reg.Network
	N.handle("ThrowBegin", { args = {}, rate = 3, burst = 4 }, function(player)
		return begin(player)
	end)
	N.handle(
		"ThrowRelease",
		{ args = { "number", "number" }, rate = 3, burst = 4 },
		function(player, angle, clientElapsed)
			return release(player, angle, clientElapsed)
		end
	)
	N.handle("ThrowCancel", { args = {}, rate = 4 }, function(player)
		cancel(player)
		pushNeighbours(player, "ThrowCancel", 120)
		return true, nil
	end)
	N.handle("ThrowInfo", { args = {}, rate = 2 }, function(player)
		local s = state(player)
		return true, nil, { wind = s.wind, wait = math.max(0, s.nextAt - os.clock()) }
	end)
end

return ThrowService
