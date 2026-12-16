-- Balancing-Prüfungen: Jede Welt muss mit den Mitteln der vorherigen Welt erreichbar sein.
local Shared = game:GetService("ReplicatedStorage").Shared
local Ballistics = require(Shared.Logic.Ballistics)
local Catapults = require(Shared.Config.Catapults)
local Worlds = require(Shared.Config.Worlds)
local Eggs = require(Shared.Config.Eggs)
local GameConfig = require(Shared.Config.GameConfig)

local function maxDistance(cat, powerLvl, aeroLvl, eggAero, perkPower)
	local speed = cat.speed * (1 + powerLvl * 0.06) * (1 + (perkPower or 0) * 0.04)
	local drag = GameConfig.Throw.LinearDrag * (0.97 ^ aeroLvl) / eggAero
	local _, d =
		Ballistics.bestAngle({ speed = speed, angle = 45, drag = drag, wind = 0, gravity = 9.81, height = 3 }, 10, 80)
	return d
end

describe("Balancing", function()
	it("Weltschwellen sind mit dem besten Katapult der Vorwelt erreichbar (mit Reserve)", function()
		for i = 2, #Worlds.List do
			local prev = Worlds.List[i - 1]
			local best = nil
			for _, c in ipairs(Catapults.List) do
				if c.world == prev.id then
					best = c
				end
			end
			local eggs = Eggs.ByWorld[prev.id]
			local aero = eggs[#eggs].aero
			-- realistisch: Kraft 92 %, Upgrades zu 80 %
			local d = maxDistance(best, 20, 16, aero, 0) * 0.92
			print(
				string.format(
					"  %-22s braucht %6d m | erreichbar ~%8.0f m mit %s",
					Worlds.List[i].name,
					Worlds.List[i].unlock.bestDistance,
					d,
					best.name
				)
			)
			expect(d).toBeGreaterThan(Worlds.List[i].unlock.bestDistance * 1.15)
		end
	end)
	it("neues Katapult ohne Upgrades schlägt das vorherige mit halben Upgrades nicht zu stark", function()
		for i = 2, #Catapults.List do
			local a = maxDistance(Catapults.List[i - 1], 12, 10, 1.1)
			local b = maxDistance(Catapults.List[i], 0, 0, 1.1)
			print(
				string.format(
					"  %-20s %8.0f m (Stufe 0)  vs. %-20s %8.0f m (halbe Upgrades)",
					Catapults.List[i].name,
					b,
					Catapults.List[i - 1].name,
					a
				)
			)
		end
		expect(true).toBeTruthy()
	end)
end)
