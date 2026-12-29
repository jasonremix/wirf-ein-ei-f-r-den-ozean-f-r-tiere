--!nocheck
-- Integrationstests: echte Server-Services + echter Client in einer simulierten Roblox-Welt
-- (siehe tests/integration.luau). Geprüft wird das Zusammenspiel über Remotes, DataStore,
-- Spielerlebenszyklus und mehrere Server.

local H = ClientHarness
local I = Integration
local Enum = Enum

-- Jeder Test bekommt eine frische Welt; sie wird auch bei Fehlern sauber beendet.
local function scenario(name, fn)
	it(name, function()
		H.reset()
		local world = I.newWorld()
		local ok, err = xpcall(fn, function(e)
			return tostring(e) .. "\n" .. debug.traceback(nil, 2)
		end, world)
		I.stopWorld(world)
		if not ok then
			error(err, 0)
		end
	end)
end

local function profileOf(server, player)
	return server:service("DataService").get(player)
end

-- Werte direkt im Profil setzen (wie ein Admin-Werkzeug) und zum Client replizieren
local function grant(server, player, fn)
	local profile = profileOf(server, player)
	fn(profile)
	for _, key in ipairs({ "coins", "gems", "eggs", "pets", "level", "xp", "stats", "upgrades", "worlds", "island" }) do
		server:service("DataService").markDirty(player, key)
	end
	return profile
end

-- Spieler neben das eigene Katapult stellen (über den Server, wie die Teleport-Aktion)
local function standAtCatapult(server, player)
	local pos = server:service("IslandService").catapultPosition(player)
	assert(pos, "kein Katapult")
	server:service("SecurityService").teleport(player, CFrame.new(pos + Vector3.new(0, 3, -8)))
end

local STORE = "WirfEinEi_PlayerData_v1"

local function ctxOf(server, player)
	return server:service("DataService").ctx(player)
end

-- Tier direkt vergeben (wie aus einem Ei geschlüpft)
local function givePet(server, player, animalId)
	local PetActions = server:require("Server.Domain.PetActions")
	local uid = PetActions.give(profileOf(server, player), ctxOf(server, player), animalId or "trop_krabbe")
	assert(uid, "Tier konnte nicht vergeben werden")
	return uid
end

-- Ein vollständiger Wurf über die Remotes (ohne Client-Controller)
local function throwOnce(world, server, player, charge)
	standAtCatapult(server, player)
	local begin = server:request(player, "ThrowBegin")
	if not begin.ok and begin.data and begin.data.wait then
		world:advance(begin.data.wait + 0.05)
		begin = server:request(player, "ThrowBegin")
	end
	assert(begin.ok, "ThrowBegin: " .. tostring(begin.err))
	world:advance(charge or 0.8)
	local res = server:request(player, "ThrowRelease", 40, charge or 0.8)
	assert(res.ok, "ThrowRelease: " .. tostring(res.err))
	return res.data
end

local function kicksFor(world, userId)
	local out = {}
	for _, k in ipairs(world.kicks) do
		if k.userId == userId then
			table.insert(out, k)
		end
	end
	return out
end

local function joinWithClient(world)
	local server = world:startServer({ jobId = "server-A" })
	local player = server:addPlayer({ client = true })
	world:advance(0.5)
	local client = world:startClient(server)
	world:advance(1)
	return server, player, client
end

describe("Integration", function()
	describe("Testumgebung", function()
		it("prüft Remote- und DataStore-Werte wie Roblox", function()
			local copy = I.strictCopy({ a = { 1, 2, 3 }, b = "x" }, "remote", "t")
			expect(copy.a[3]).toBe(3)
			expect(function()
				I.strictCopy({ 1, 2, x = 3 }, "remote", "t")
			end).toThrow()
			expect(function()
				I.strictCopy({ [1] = 1, [3] = 3 }, "remote", "t")
			end).toThrow()
			expect(function()
				I.strictCopy({ f = print }, "remote", "t")
			end).toThrow()
			expect(function()
				I.strictCopy(setmetatable({}, {}), "remote", "t")
			end).toThrow()
			expect(function()
				I.strictCopy({ v = Vector3.new(1, 2, 3) }, "store", "t")
			end).toThrow()
			expect(function()
				I.strictCopy({ n = 0 / 0 }, "store", "t")
			end).toThrow()
			local backend = I.DataBackend.new()
			local store = backend:dataStore("Test")
			store:SetAsync("k", { list = { 1, 2 }, map = { a = true } })
			local got = store:GetAsync("k")
			expect(got.list[2]).toBe(2)
			got.list[2] = 99 -- Kopie, nicht Referenz
			expect(store:GetAsync("k").list[2]).toBe(2)
			backend.failNext = 1
			expect(function()
				store:GetAsync("k")
			end).toThrow()
			expect(store:GetAsync("k").map.a).toBe(true)
		end)

		it("virtuelle Zeit: task.wait/delay/cancel in Reihenfolge", function()
			H.reset()
			local world = I.newWorld()
			local sched = world.scheduler
			local t = sched:makeTask("test")
			local log = {}
			t.spawn(function()
				table.insert(log, "a0")
				local dt = t.wait(1)
				table.insert(log, string.format("a%.0f", dt))
			end)
			local cancelled = t.delay(0.5, function()
				table.insert(log, "nie")
			end)
			t.cancel(cancelled)
			t.delay(0.2, function()
				table.insert(log, "d")
			end)
			world:advance(2)
			expect(table.concat(log, ",")).toBe("a0,d,a1")
			expect(sched:clock()).toBeNear(2, 1e-6)
			I.stopWorld(world)
		end)
	end)

	describe("Beitritt und Laden", function()
		scenario("neuer Spieler: Profil, Insel, Session und Client-Zustand", function(world)
			local server, player, client = joinWithClient(world)
			local profile = profileOf(server, player)
			expect(profile ~= nil).toBe(true)
			expect(profile.sessions).toBe(1)

			local session = server:lastPush(player, "Session")
			expect(type(session.plot)).toBe("number")
			expect(session.mockData).toBe(false)
			expect(#server:pushes(player, "DataFull")).toBe(1)

			-- Charakter steht auf der eigenen Insel
			local home = server:service("IslandService").homeCFrame(player)
			expect((H.rootPart.CFrame.Position - home.Position).Magnitude).toBeLessThan(60)

			-- Client hat die Daten über die echten Remotes erhalten
			local State = client:require("Core.State")
			expect(State.loaded).toBe(true)
			expect(State.data.coins).toBe(profile.coins)
			expect(State.plot).toBe(session.plot)
			expect(player:FindFirstChild("leaderstats") ~= nil).toBe(true)
			expect(player:GetAttribute("Level")).toBe(profile.level)

			-- Änderungen auf dem Server kommen gebündelt beim Client an
			grant(server, player, function(p)
				p.coins += 12345
			end)
			world:advance(0.5)
			expect(State.data.coins).toBe(profile.coins)
			world:assertClean()
		end)
	end)
	describe("Werfen", function()
		scenario("Wurf über den Client-Katapult: Laden, Kraftmesser, Abwurf, Belohnung", function(world)
			local server, player, client = joinWithClient(world)
			standAtCatapult(server, player)
			world:advance(0.5)
			local Catapult = client:require("Controllers.Catapult")
			local State = client:require("Core.State")
			expect(Catapult.near).toBe(true)
			local profile = profileOf(server, player)
			local coins0, hatched0 = profile.coins, profile.stats.hatched

			world:clientRun(H.key, Enum.KeyCode.F)
			expect(Catapult.state).toBe("charging")
			expect(player:GetAttribute("Charging")).toBe(true)
			world:advance(0.8)
			world:clientRun(H.key, Enum.KeyCode.F)
			expect(Catapult.state).toBe("reload")
			expect(player:GetAttribute("Charging")).toBe(false)

			expect(profile.stats.throws).toBe(1)
			expect(profile.stats.hatched).toBe(hatched0 + 1)
			expect(profile.coins).toBeGreaterThan(coins0)
			expect(profile.stats.bestDistance).toBeGreaterThan(0)

			-- Flug, Landung und Nachladen laufen im Client ab; das Tier schlüpft aus dem gelandeten Ei
			local landed = nil
			local eggBeforeHatch = false
			Catapult.landed:Connect(function(result)
				landed = result
			end)
			for _ = 1, 100 do
				world:advance(0.1)
				if landed then
					break
				end
				if H.workspace.ThrowEffects:FindFirstChild("HatchEgg", true) then
					eggBeforeHatch = true
				end
			end
			expect(eggBeforeHatch).toBe(true)
			expect(landed ~= nil).toBe(true)
			expect(H.workspace.ThrowEffects:FindFirstChild("HatchAnimal", true) ~= nil).toBe(true)
			world:advance(10)
			expect(landed.distance).toBe(profile.stats.bestDistance)
			-- Erste Begegnung: als neu markiert, gespeichert und beim Client angekommen
			expect(landed.hatch.new).toBe(true)
			expect(profile.discovered[landed.hatch.animal]).toBe(true)
			expect(State.data.discovered[landed.hatch.animal]).toBe(true)
			expect(landed.luck >= 1).toBe(true)
			expect(Catapult.state).toBe("idle")
			expect(State.data.coins).toBe(profile.coins)
			expect(State.data.stats.throws).toBe(1)
			world:assertClean()
		end)

		scenario("Wurf-Schutz: Entfernung, Nachladezeit, gefälschte Zeitmessung, Winkel", function(world)
			local server = world:startServer()
			local p = server:addPlayer({ userId = 501, name = "Wurfi" })
			world:advance(1)
			local Formulas = server:require("Shared.Logic.Formulas")
			local GameConfig = server:require("Shared.Config.GameConfig")

			-- Abwurf ohne Laden
			expect(server:request(p, "ThrowRelease", 40, 0.8).ok).toBe(false)
			-- zu weit weg vom Katapult
			server:service("SecurityService").teleport(p, CFrame.new(5000, 10, 5000))
			expect(server:request(p, "ThrowBegin").ok).toBe(false)

			-- Client behauptet perfektes Timing, tatsächlich nur 0,3 s geladen
			standAtCatapult(server, p)
			expect(server:request(p, "ThrowBegin").ok).toBe(true)
			world:advance(0.3)
			local res = server:request(p, "ThrowRelease", 40, 0.8)
			expect(res.ok).toBe(true)
			expect(res.data.power).toBeNear(Formulas.meterValue(0.3), 0.03)

			-- Nachladezeit wird serverseitig erzwungen
			local again = server:request(p, "ThrowBegin")
			expect(again.ok).toBe(false)
			expect(type(again.data.wait)).toBe("number")
			world:advance(res.data.reload + 0.05)
			expect(server:request(p, "ThrowBegin").ok).toBe(true)

			-- unsinnige Werte
			world:advance(0.8)
			expect(server:request(p, "ThrowRelease", 0 / 0, 0.8).ok).toBe(false)
			expect(server:request(p, "ThrowRelease", math.huge, 0.8).ok).toBe(false)
			local wild = server:request(p, "ThrowRelease", 999, 0.8)
			expect(wild.ok).toBe(true)
			expect(wild.data.params.angle).toBeAtMost(GameConfig.Throw.MaxAngle)

			-- zu lange geladen
			world:advance(wild.data.reload + 0.05)
			expect(server:request(p, "ThrowBegin").ok).toBe(true)
			world:advance(GameConfig.Throw.MaxChargeTime + 1)
			expect(server:request(p, "ThrowRelease", 40, 0.8).ok).toBe(false)
			world:assertClean()
		end)

		scenario("Eier werden verbraucht; ohne Vorrat zurück zum kostenlosen Ei", function(world)
			local server = world:startServer()
			local p = server:addPlayer({ userId = 502, name = "Eierlos" })
			world:advance(1)
			local Eggs = server:require("Shared.Config.Eggs")
			local profile = grant(server, p, function(pr)
				pr.coins = 10000
			end)
			expect(server:request(p, "SelectEgg", "egg_kokos").ok).toBe(false) -- noch keins
			expect(server:request(p, "BuyEgg", "egg_kokos", 1).ok).toBe(true)
			expect(server:request(p, "SelectEgg", "egg_kokos").ok).toBe(true)
			local res = throwOnce(world, server, p)
			expect(res.egg).toBe("egg_kokos")
			expect(profile.eggs.egg_kokos).toBe(nil)
			expect(profile.selectedEgg).toBe(Eggs.DefaultEgg)
			-- auch eine veraltete Auswahl ohne Vorrat wird abgelehnt
			profile.selectedEgg = "egg_kokos"
			world:advance(5)
			standAtCatapult(server, p)
			expect(server:request(p, "ThrowBegin").ok).toBe(false)
			world:assertClean()
		end)
	end)

	describe("Wirtschaft und Insel", function()
		scenario("über den Client: Eier kaufen, Upgrade, Station bauen, Tier einsetzen, Einkommen", function(world)
			local server, player, client = joinWithClient(world)
			local Net = client:require("Core.Net")
			local State = client:require("Core.State")
			local profile = grant(server, player, function(p)
				p.coins = 1000000
			end)
			world:advance(0.3)
			expect(State.data.coins).toBe(1000000)

			local ok, _, err = world:clientRun(Net.call, "BuyEgg", "egg_kokos", 3)
			expect(ok).toBe(true)
			expect(err).toBe(nil)
			expect(profile.eggs.egg_kokos).toBe(3)
			expect(profile.coins).toBe(1000000 - 3 * 350)
			expect((world:clientRun(Net.call, "SelectEgg", "egg_kokos"))).toBe(true)

			local before = profile.coins
			expect((world:clientRun(Net.call, "BuyUpgrade", "power"))).toBe(true)
			expect(profile.coins).toBeLessThan(before)

			expect((world:clientRun(Net.call, "BuyBuilding", "station"))).toBe(true)
			local stationId = nil
			for id, item in pairs(profile.island.items) do
				if item.id == "station" then
					stationId = id
				end
			end
			expect(stationId ~= nil).toBe(true)
			-- Die Station steht als Modell auf der Insel
			world:advance(0.5)
			local island = server:service("IslandService").islandOf(player)
			local found = false
			for _, d in ipairs(island:GetDescendants()) do
				if d:GetAttribute("ItemId") == stationId then
					found = true
				end
			end
			expect(found).toBe(true)

			local uid = givePet(server, player, "trop_delfin")
			expect((world:clientRun(Net.call, "PlacePet", uid, stationId))).toBe(true)
			expect(profile.pets[uid].station).toBe(stationId)

			-- Einkommen sammelt sich an und wird über die Station eingesammelt
			local pending0 = profile.island.pending
			world:advance(12)
			expect(profile.island.pending).toBeGreaterThan(pending0)
			expect(State.data.island.pending).toBe(profile.island.pending)
			local coins0 = profile.coins
			local pending = profile.island.pending
			expect((world:clientRun(Net.call, "Collect"))).toBe(true)
			expect(profile.coins).toBeGreaterThan(coins0 + pending - 1)
			world:advance(0.3)
			expect(State.data.coins).toBe(profile.coins)

			-- Ohne Geld nichts kaufen
			grant(server, player, function(p)
				p.coins = 0
			end)
			local ok2, _, err2 = world:clientRun(Net.call, "BuyEgg", "egg_kokos", 1)
			expect(ok2).toBe(false)
			expect(type(err2)).toBe("string")
			world:assertClean()
		end)

		scenario("jeder Spieler erhält eine eigene Insel; ein voller Server weist höflich ab", function(world)
			local server = world:startServer()
			local GameConfig = server:require("Shared.Config.GameConfig")
			local plots = {}
			local players = {}
			for i = 1, GameConfig.MaxPlots do
				local p = server:addPlayer({ userId = 6100 + i, name = "Insulaner" .. i })
				table.insert(players, p)
			end
			world:advance(2)
			for _, p in ipairs(players) do
				local plot = server:service("IslandService").plotOf(p)
				expect(type(plot)).toBe("number")
				expect(plots[plot]).toBe(nil)
				plots[plot] = true
			end
			local extra = server:addPlayer({ userId = 6199, name = "Zuspät" })
			world:advance(2)
			expect(extra.Parent).toBe(nil)
			expect(#kicksFor(world, 6199)).toBe(1)
			-- Wird eine Insel frei, kann wieder jemand beitreten
			server:removePlayer(players[1])
			world:advance(1)
			local late = server:addPlayer({ userId = 6200, name = "Nachrücker" })
			world:advance(2)
			expect(type(server:service("IslandService").plotOf(late))).toBe("number")
			world:assertClean({ "Kein freies Grundstück" })
		end)

		scenario("Freunde dürfen mitbauen, Fremde nicht; Bann wirkt sofort", function(world)
			local server = world:startServer()
			local owner = server:addPlayer({ userId = 601, name = "Besitzer" })
			local friend = server:addPlayer({ userId = 602, name = "Freund" })
			local stranger = server:addPlayer({ userId = 603, name = "Fremder" })
			world:friend(601, 602)
			world:advance(1)
			grant(server, owner, function(p)
				p.coins = 100000
			end)
			expect(server:request(owner, "BuyDecoration", "deco_palme", 2).ok).toBe(true)
			expect(server:request(owner, "SetAccess", "all", true).ok).toBe(true)

			-- Besuch und Bau auf der Insel des Besitzers
			expect(server:request(friend, "Visit", 601).ok).toBe(true)
			world:advance(0.5)
			local free = server:require("Shared.Logic.Grid")
			local fx, fz = free.findFree(profileOf(server, owner).island, "decoration", "deco_palme")
			local r = server:request(friend, "PlaceDecoration", "deco_palme", fx, fz, 0, 601)
			expect(r.ok).toBe(true)
			expect(server:request(stranger, "Visit", 601).ok).toBe(true)
			world:advance(0.5)
			local fx2, fz2 = free.findFree(profileOf(server, owner).island, "decoration", "deco_palme")
			expect(server:request(stranger, "PlaceDecoration", "deco_palme", fx2, fz2, 0, 601).ok).toBe(false)

			-- Bann: Fremder wird von der Insel entfernt und darf nicht mehr besuchen
			expect(server:request(owner, "SetBanned", 603, true).ok).toBe(true)
			world:advance(2)
			expect(server:request(stranger, "Visit", 601).ok).toBe(false)
			world:assertClean()
		end)
	end)

	describe("Handel", function()
		scenario("zwei Spieler tauschen Tiere und Gems über die Handels-Oberfläche", function(world)
			local server, player, client = joinWithClient(world)
			local other = server:addPlayer({ userId = 777, name = "Partner" })
			world:advance(1)
			local mine = grant(server, player, function(p)
				p.level = 5
				p.gems = 500
			end)
			local theirs = grant(server, other, function(p)
				p.level = 5
				p.gems = 100
			end)
			local myPet = givePet(server, player, "trop_delfin")
			local theirPet = givePet(server, other, "trop_flamingo")
			local Net = client:require("Core.Net")
			local Trade = client:require("UI.Panels.Trade")

			-- zu früh nach dem Beitreten
			local ok0 = world:clientRun(Net.call, "TradeRequest", 777)
			expect(ok0).toBe(false)
			world:advance(31)

			expect((world:clientRun(Net.call, "TradeRequest", 777))).toBe(true)
			expect(server:lastPush(other, "TradeRequest").userId).toBe(42)
			expect(server:request(other, "TradeRespond", 42, true).ok).toBe(true)
			world:advance(0.2)
			expect(Trade.session ~= nil).toBe(true)
			expect(Trade.session.partner.userId).toBe(777)

			expect((world:clientRun(Net.call, "TradeSetOffer", { myPet }, 50))).toBe(true)
			expect(server:request(other, "TradeSetOffer", { theirPet }, 0).ok).toBe(true)
			-- Angebot kann nicht doppelt ausgegeben werden: Löschen während des Handels gesperrt
			expect(server:request(other, "DeletePets", { theirPet }).ok).toBe(false)
			-- mehr Gems anbieten als vorhanden geht nicht
			expect(server:request(other, "TradeSetOffer", { theirPet }, 101).ok).toBe(false)

			expect((world:clientRun(Net.call, "TradeReady", true))).toBe(true)
			expect(server:request(other, "TradeReady", true).ok).toBe(true)
			world:advance(0.2)
			expect(Trade.session.countdownEndsAt ~= nil).toBe(true)
			world:advance(5)

			expect(mine.pets[myPet]).toBe(nil)
			expect(theirs.pets[theirPet]).toBe(nil)
			expect(mine.gems).toBe(450)
			expect(theirs.gems).toBe(150)
			local gotFlamingo, gotDelfin = false, false
			for _, pet in pairs(mine.pets) do
				gotFlamingo = gotFlamingo or pet.id == "trop_flamingo"
			end
			for _, pet in pairs(theirs.pets) do
				gotDelfin = gotDelfin or pet.id == "trop_delfin"
			end
			expect(gotFlamingo).toBe(true)
			expect(gotDelfin).toBe(true)
			expect(#server:pushes(player, "TradeDone")).toBe(1)
			expect(Trade.session).toBe(nil)

			-- sofort gespeichert
			world:advance(0.5)
			expect(world.data:raw(STORE, "player_777").data.gems).toBe(150)
			expect(world.data:raw(STORE, "player_42").data.gems).toBe(450)
			world:assertClean()
		end)

		scenario("Änderung im Countdown und Verlassen brechen den Handel ab", function(world)
			local server = world:startServer()
			local a = server:addPlayer({ userId = 801, name = "A" })
			local b = server:addPlayer({ userId = 802, name = "B" })
			world:advance(31)
			for _, p in ipairs({ a, b }) do
				grant(server, p, function(pr)
					pr.level = 5
					pr.gems = 100
				end)
			end
			local petA = givePet(server, a, "trop_delfin")
			expect(server:request(a, "TradeRequest", 802).ok).toBe(true)
			expect(server:request(b, "TradeRespond", 801, true).ok).toBe(true)
			expect(server:request(a, "TradeSetOffer", { petA }, 10).ok).toBe(true)
			expect(server:request(a, "TradeReady", true).ok).toBe(true)
			expect(server:request(b, "TradeReady", true).ok).toBe(true)
			world:advance(2)
			-- A ändert im Countdown sein Angebot -> keine Ausführung
			expect(server:request(a, "TradeSetOffer", {}, 10).ok).toBe(true)
			world:advance(5)
			expect(profileOf(server, a).pets[petA] ~= nil).toBe(true)
			expect(profileOf(server, b).gems).toBe(100)

			-- B verlässt das Spiel -> Handel geschlossen
			server:removePlayer(b)
			world:advance(0.5)
			local closed = server:lastPush(a, "TradeClosed")
			expect(closed ~= nil).toBe(true)
			expect(closed.success).toBe(false)
			expect(server:service("TradeService").isTrading(a)).toBe(false)
			world:assertClean()
		end)
	end)

	describe("Speichern und Sitzungen", function()
		scenario("Verlassen speichert und gibt frei; neuer Server lädt denselben Stand", function(world)
			local a = world:startServer({ jobId = "A" })
			local p = a:addPlayer({ userId = 2001, name = "Sparer" })
			world:advance(1)
			grant(a, p, function(pr)
				pr.coins = 4242
				pr.gems = 77
			end)
			givePet(a, p, "trop_papagei")
			a:removePlayer(p)
			world:advance(1)
			local raw = world.data:raw(STORE, "player_2001")
			expect(raw.data.coins).toBe(4242)
			expect(raw.lock).toBe(nil)

			local b = world:startServer({ jobId = "B" })
			local p2 = b:addPlayer({ userId = 2001, name = "Sparer" })
			world:advance(1)
			local profile = profileOf(b, p2)
			expect(profile.coins).toBe(4242)
			expect(profile.gems).toBe(77)
			expect(profile.sessions).toBe(2)
			local n = 0
			for _, pet in pairs(profile.pets) do
				if pet.id == "trop_papagei" then
					n += 1
				end
			end
			expect(n).toBe(1)
			world:assertClean()
		end)

		scenario("Sitzungssperre: zweiter Server wartet auf Freigabe, kein Datenverlust", function(world)
			local a = world:startServer({ jobId = "A" })
			local pa = a:addPlayer({ userId = 2002, name = "Wechsler" })
			world:advance(2)
			grant(a, pa, function(pr)
				pr.coins = 1000
			end)
			local b = world:startServer({ jobId = "B" })
			local pb = b:addPlayer({ userId = 2002, name = "Wechsler" })
			world:advance(5)
			expect(profileOf(b, pb)).toBe(nil) -- wartet noch
			grant(a, pa, function(pr)
				pr.coins = 1500
			end)
			world:advance(115)
			-- A hat gespeichert, freigegeben und den Spieler entfernt; B hat den neuesten Stand
			expect(pa.Parent).toBe(nil)
			expect(#kicksFor(world, 2002)).toBe(1)
			local profile = profileOf(b, pb)
			expect(profile ~= nil).toBe(true)
			expect(profile.coins).toBe(1500)
			world:assertClean({ "Sitzungssperre" })
		end)

		scenario("schneller Serverwechsel: alter Server gibt beim Verlassen frei", function(world)
			local a = world:startServer({ jobId = "A" })
			local pa = a:addPlayer({ userId = 2010, name = "Hüpfer" })
			world:advance(2)
			grant(a, pa, function(pr)
				pr.coins = 777
			end)
			-- Roblox trennt die alte Verbindung, sobald das Konto einem neuen Server beitritt
			local b = world:startServer({ jobId = "B" })
			local pb = b:addPlayer({ userId = 2010, name = "Hüpfer" })
			a:removePlayer(pa)
			world:advance(8)
			local profile = profileOf(b, pb)
			expect(profile ~= nil).toBe(true)
			expect(profile.coins).toBe(777)
			expect(#kicksFor(world, 2010)).toBe(0)
			world:assertClean()
		end)

		scenario("alte Spielstände (Version 1) werden beim Laden migriert", function(world)
			world.data:setRaw(STORE, "player_2011", {
				version = 1,
				savedAt = 1,
				data = {
					version = 1,
					coins = 50,
					gems = 3,
					catapult = { upgrades = { power = 3 } },
					island = {
						expansion = 2,
						items = {},
						permissions = { mode = "friends", friendsBuild = true, banned = {} },
					},
					pets = { p1 = { id = "trop_krabbe", evo = 1 } },
				},
			})
			local a = world:startServer({ jobId = "A" })
			local p = a:addPlayer({ userId = 2011, name = "Veteran" })
			world:advance(2)
			local profile = profileOf(a, p)
			local DataSchema = a:require("Shared.Logic.DataSchema")
			local Catapults = a:require("Shared.Config.Catapults")
			expect(profile.version).toBe(DataSchema.Version)
			expect(profile.coins).toBe(50)
			expect(profile.catapult).toBe(nil)
			expect(profile.catapults.levels[Catapults.Default].power).toBe(3)
			expect(profile.island.access.mode).toBe("friends")
			expect(profile.island.permissions).toBe(nil)
			expect(type(profile.island.lab.stored)).toBe("number")
			expect(profile.pets.p1.evo).toBe(1)
			expect(type(profile.settings.music)).toBe("boolean")
			a:removePlayer(p)
			world:advance(1)
			expect(world.data:raw(STORE, "player_2011").data.version).toBe(DataSchema.Version)
			world:assertClean()
		end)

		scenario("Serverabsturz: verwaiste Sperre wird übernommen", function(world)
			local a = world:startServer({ jobId = "A" })
			local pa = a:addPlayer({ userId = 2003, name = "Pechvogel" })
			world:advance(2)
			grant(a, pa, function(pr)
				pr.coins = 900
			end)
			a:service("DataService").saveNow(pa)
			a:crash()
			local b = world:startServer({ jobId = "B" })
			local pb = b:addPlayer({ userId = 2003, name = "Pechvogel" })
			world:advance(110)
			local profile = profileOf(b, pb)
			expect(profile ~= nil).toBe(true)
			expect(profile.coins).toBe(900)
			expect(pb.Parent).toBe(b.players)
			world:assertClean({ "Sitzung übernommen" })
		end)

		scenario("DataStore-Fehler: Laden wiederholt, Speichern wiederholt, Mock bei fehlendem Zugriff", function(world)
			local a = world:startServer({ jobId = "A" })
			world.data.failNext = 2
			local p = a:addPlayer({ userId = 2004, name = "Wackel" })
			world:advance(15)
			expect(profileOf(a, p) ~= nil).toBe(true)
			grant(a, p, function(pr)
				pr.coins = 31337
			end)
			world.data.failNext = 1
			a:removePlayer(p)
			world:advance(5)
			expect(world.data:raw(STORE, "player_2004").data.coins).toBe(31337)
			world:assertClean({ "fehlgeschlagen" })
		end)

		scenario("ohne DataStore-Zugriff: temporärer Speicher mit Hinweis an den Client", function(world)
			world.data.failAll = true
			local server, player, client = joinWithClient(world)
			world.data.failAll = false
			expect(server:lastPush(player, "Session").mockData).toBe(true)
			expect(client:require("Core.State").mockData).toBe(true)
			expect(profileOf(server, player) ~= nil).toBe(true)
			world:assertClean({ "DataStore nicht erreichbar", "Leaderboard" })
		end)

		scenario("Herunterfahren (BindToClose) speichert alle Spieler", function(world)
			local a = world:startServer({ jobId = "A" })
			local p1 = a:addPlayer({ userId = 2005, name = "Eins" })
			local p2 = a:addPlayer({ userId = 2006, name = "Zwei" })
			world:advance(1)
			grant(a, p1, function(pr)
				pr.coins = 11
			end)
			grant(a, p2, function(pr)
				pr.coins = 22
			end)
			expect(a:shutdown()).toBe(true)
			expect(world.data:raw(STORE, "player_2005").data.coins).toBe(11)
			expect(world.data:raw(STORE, "player_2006").data.coins).toBe(22)
			expect(world.data:raw(STORE, "player_2005").lock).toBe(nil)
			world:assertClean()
		end)

		scenario("Offline-Einnahmen und tägliche Belohnung über die Zeit", function(world)
			local a = world:startServer({ jobId = "A" })
			local p = a:addPlayer({ userId = 2007, name = "Schläfer" })
			world:advance(1)
			local profile = grant(a, p, function(pr)
				pr.coins = 100000
			end)
			expect(a:request(p, "BuyBuilding", "station").ok).toBe(true)
			expect(a:request(p, "FillStations").data.placed).toBe(0) -- noch keine Tiere
			givePet(a, p, "trop_delfin")
			expect(a:request(p, "FillStations").data.placed).toBe(1)
			local daily = a:request(p, "ClaimDaily")
			expect(daily.ok).toBe(true)
			expect(a:request(p, "ClaimDaily").ok).toBe(false)
			a:removePlayer(p)
			world:advance(1)

			-- 3 Stunden offline
			world.scheduler.baseTime += 3 * 3600
			local p2 = a:addPlayer({ userId = 2007, name = "Schläfer" })
			world:advance(1)
			local offline = a:lastPush(p2, "Offline")
			expect(offline ~= nil).toBe(true)
			expect(offline.amount).toBeGreaterThan(0)
			local before = profileOf(a, p2).coins
			expect(a:request(p2, "ClaimOffline", false).ok).toBe(true)
			expect(profileOf(a, p2).coins).toBe(before + offline.amount)
			expect(a:request(p2, "ClaimOffline", false).ok).toBe(false)

			-- nächster Tag: Serie geht weiter
			world.scheduler.baseTime += 21 * 3600
			local d2 = a:request(p2, "ClaimDaily")
			expect(d2.ok).toBe(true)
			expect(profileOf(a, p2).daily.streak).toBe(2)
			expect(profile ~= profileOf(a, p2)).toBe(true)
			world:assertClean()
		end)
	end)

	describe("Käufe", function()
		local function withIds(server)
			local M = server:require("Shared.Config.Monetization")
			local nextId = 9000
			for _, pass in ipairs(M.Gamepasses) do
				nextId += 1
				pass.id = nextId
				M.PassById[nextId] = pass
			end
			for _, product in ipairs(M.Products) do
				nextId += 1
				product.id = nextId
				M.ProductById[nextId] = product
			end
			return M
		end

		scenario("Entwicklerprodukt: einmalige Gutschrift pro Kauf, auch bei Wiederholung", function(world)
			local M
			local server = world:startServer({
				setup = function(s)
					M = withIds(s)
				end,
			})
			local p = server:addPlayer({ userId = 3001, name = "Käufer" })
			world:advance(1)
			local gemsProduct
			for _, product in ipairs(M.Products) do
				if product.gems and not gemsProduct then
					gemsProduct = product
				end
			end
			local before = profileOf(server, p).gems
			local d1 = server:processReceipt(p, gemsProduct.id, "kauf-1")
			expect(d1).toBe(Enum.ProductPurchaseDecision.PurchaseGranted)
			expect(profileOf(server, p).gems).toBe(before + gemsProduct.gems)
			-- Roblox ruft ProcessReceipt erneut auf (z. B. nach Verbindungsabbruch)
			local d2 = server:processReceipt(p, gemsProduct.id, "kauf-1")
			expect(d2).toBe(Enum.ProductPurchaseDecision.PurchaseGranted)
			expect(profileOf(server, p).gems).toBe(before + gemsProduct.gems)
			-- Kaufbeleg ist gespeichert, aber nicht an den Client gesendet
			expect(world.data:raw(STORE, "player_3001").data.receipts["kauf-1"] ~= nil).toBe(true)
			expect(server:lastPush(p, "DataFull").receipts).toBe(nil)
			-- Unbekannter Spieler -> später erneut
			local ghost = server:processReceipt({ UserId = 999999 }, gemsProduct.id, "kauf-2")
			expect(ghost).toBe(Enum.ProductPurchaseDecision.NotProcessedYet)
			world:assertClean()
		end)

		scenario("Gamepass-Kauf schaltet Vorteile sofort frei und bleibt nach Neubeitritt", function(world)
			local M
			local server, player, client = nil, nil, nil
			server = world:startServer({
				setup = function(s)
					M = withIds(s)
				end,
			})
			player = server:addPlayer({ client = true })
			world:advance(0.5)
			client = world:startClient(server)
			world:advance(0.5)
			local State = client:require("Core.State")
			expect(State.has("vip")).toBe(false)
			local vip = M.PassByKey and M.PassByKey.vip or nil
			if not vip then
				for _, pass in ipairs(M.Gamepasses) do
					if pass.key == "vip" then
						vip = pass
					end
				end
			end
			server:buyPass(player, vip.id)
			world:advance(0.5)
			expect(State.has("vip")).toBe(true)
			expect(player:GetAttribute("VIP")).toBe(true)
			expect(server:service("MonetizationService").has(player, "vip")).toBe(true)
			world:assertClean()
		end)
	end)

	describe("Sicherheit", function()
		scenario("ungültige Argumente, unbekannte Aktionen und Ratenbegrenzung", function(world)
			local server = world:startServer()
			local p = server:addPlayer({ userId = 4001, name = "Hacker" })
			world:advance(1)
			grant(server, p, function(pr)
				pr.coins = 1000000
			end)
			local function req(...)
				return server:request(p, ...)
			end
			expect(req("GibMirAlles").ok).toBe(false)
			expect(req(12345).ok).toBe(false)
			expect(req("BuyEgg", "egg_kokos", 1.5).ok).toBe(false)
			expect(req("BuyEgg", "egg_kokos", -5).ok).toBe(false)
			expect(req("BuyEgg", "egg_kokos", 0).ok).toBe(false)
			expect(req("BuyEgg", "egg_kokos", 1e12).ok).toBe(false)
			expect(req("BuyEgg", string.rep("x", 500), 1).ok).toBe(false)
			expect(req("BuyEgg", { "egg_kokos" }, 1).ok).toBe(false)
			expect(req("BuyEgg", "egg_kokos", 1, "extra").ok).toBe(false)
			expect(req("DeletePets", { 1, 2, 3 }).ok).toBe(false)
			expect(req("SetSetting", "coins", 999999999).ok).toBe(false)
			expect(req("EquipPet", "gibts_nicht").ok).toBe(false)
			expect(req("UnlockWorld", "galaxy").ok).toBe(false)
			expect(req("Travel", "galaxy").ok).toBe(false)
			expect(profileOf(server, p).coins).toBe(1000000)

			-- Ratenbegrenzung pro Aktion
			world:advance(5)
			local limited = 0
			for _ = 1, 20 do
				local r = req("EggChances", "egg_strand")
				if r.rate then
					limited += 1
				end
			end
			expect(limited).toBeGreaterThan(5)
			-- nach kurzer Pause wieder erlaubt
			world:advance(3)
			expect(req("EggChances", "egg_strand").ok).toBe(true)
			expect(p.Parent).toBe(server.players)
			world:assertClean()
		end)

		scenario("Anfrage-Flut führt zum Kick, Geschwindigkeits-Hack wird zurückgesetzt", function(world)
			local server = world:startServer()
			local p = server:addPlayer({ userId = 4002, name = "Flut" })
			local q = server:addPlayer({ userId = 4003, name = "Renner" })
			world:advance(6)
			for _ = 1, 450 do
				server:request(p, "EggChances", "egg_strand")
			end
			world:advance(0.5)
			expect(p.Parent).toBe(nil)
			expect(#kicksFor(world, 4002)).toBe(1)

			-- Teleport ohne Server -> zurückgesetzt
			local root = q.Character.HumanoidRootPart
			world:advance(1)
			local safe = root.CFrame
			q.Character:PivotTo(safe + Vector3.new(800, 0, 0))
			world:advance(1)
			expect((root.CFrame.Position - safe.Position).Magnitude).toBeLessThan(50)
			expect(q.Parent).toBe(server.players)
			world:assertClean({ "entfernt" })
		end)
	end)

	describe("Mehrspieler-Darstellung", function()
		scenario("Würfe anderer Spieler und Rettung aus dem Wasser kommen beim Client an", function(world)
			local server, player, client = joinWithClient(world)
			local other = server:addPlayer({ userId = 901, name = "Nachbar" })
			world:advance(1)
			local Catapult = client:require("Controllers.Catapult")
			-- Client steht in der Nähe des Nachbar-Katapults
			local pos = server:service("IslandService").catapultPosition(other)
			server:service("SecurityService").teleport(player, CFrame.new(pos + Vector3.new(30, 3, 0)))
			world:advance(0.5)

			standAtCatapult(server, other)
			expect(server:request(other, "ThrowBegin").ok).toBe(true)
			world:advance(0.3)
			expect(H.workspace.ThrowEffects:FindFirstChild("LoadedEgg_901") ~= nil).toBe(true)
			world:advance(0.5)
			expect(server:request(other, "ThrowRelease", 45, 0.8).ok).toBe(true)
			world:advance(0.2)
			expect(Catapult.flights).toBe(1)
			world:advance(8)
			expect(Catapult.flights).toBe(0)

			-- ins Wasser gefallen -> Server bringt den Spieler nach Hause
			H.rootPart.CFrame = CFrame.new(H.rootPart.CFrame.Position.X, -20, H.rootPart.CFrame.Position.Z)
			server:service("SecurityService").grace(player, 3)
			world:advance(2)
			expect(H.rootPart.CFrame.Position.Y).toBeGreaterThan(0)
			expect(#server:pushes(player, "Splash")).toBe(1)

			-- im Terrain-Wasser treibt man an der Oberfläche: nach zwei Takten geht es auch nach Hause
			H.rootPart.CFrame = CFrame.new(H.rootPart.CFrame.Position.X, 0.4, H.rootPart.CFrame.Position.Z)
			server:service("SecurityService").grace(player, 4)
			world:advance(1.2)
			expect(#server:pushes(player, "Splash")).toBe(1)
			world:advance(2)
			expect(H.rootPart.CFrame.Position.Y).toBeGreaterThan(2)
			expect(#server:pushes(player, "Splash")).toBe(2)
			world:assertClean()
		end)
	end)

	describe("Sichtweite und Ansagen", function()
		scenario("Würfe gehen nur an Spieler in Sichtweite", function(world)
			local server = world:startServer({ jobId = "server-A" })
			local thrower = server:addPlayer({ userId = 1101, name = "Werfer" })
			local neighbour = server:addPlayer({ userId = 1102, name = "Nachbar" })
			local far = server:addPlayer({ userId = 1103, name = "Fern" })
			world:advance(1)
			local sec = server:service("SecurityService")
			local pos = server:service("IslandService").catapultPosition(thrower)
			sec.teleport(neighbour, CFrame.new(pos + Vector3.new(40, 3, -20)))
			sec.teleport(far, CFrame.new(pos + Vector3.new(3000, 3, 0)))
			throwOnce(world, server, thrower)
			expect(#server:pushes(neighbour, "ThrowCharge")).toBe(1)
			expect(#server:pushes(neighbour, "ThrowVisual")).toBe(1)
			expect(#server:pushes(far, "ThrowCharge")).toBe(0)
			expect(#server:pushes(far, "ThrowVisual")).toBe(0)
			expect(#server:pushes(thrower, "ThrowVisual")).toBe(0)

			-- Zuschauer in mittlerer Entfernung bekommen nur ein Kontingent pro Sekunde
			local N = server:service("Network")
			sec.teleport(far, CFrame.new(pos + Vector3.new(500, 3, 0)))
			for _ = 1, 6 do
				N.pushNear(thrower, "Probe", {}, { from = pos, radius = 900, near = 260, perSecond = 2 })
			end
			expect(#server:pushes(neighbour, "Probe")).toBe(6)
			expect(#server:pushes(far, "Probe")).toBe(2)
			expect(N.flatDistance(Vector3.new(5, 0, 50), Vector3.new(0, 0, 0), Vector3.new(0, 0, 100))).toBe(5)

			-- serverweite Ansagen werden gedrosselt, geheime Funde kommen immer durch
			local T = server:service("ThrowService")
			local passed = 0
			for _ = 1, 6 do
				if T.announceAllowed(5) then
					passed += 1
				end
			end
			expect(passed <= 3).toBeTruthy()
			expect(T.announceAllowed(8)).toBe(true)
			world:assertClean()
		end)
	end)

	describe("Bestenlisten", function()
		scenario("Rekordwürfe landen in der globalen Bestenliste", function(world)
			local server = world:startServer()
			local p = server:addPlayer({ userId = 5001, name = "Weitwerfer" })
			world:advance(1)
			local res = throwOnce(world, server, p)
			expect(res.record).toBe(true)
			world:advance(200)
			local r = server:request(p, "GetLeaderboards")
			expect(r.ok).toBe(true)
			local found = false
			for _, board in pairs(r.data.boards or r.data) do
				if type(board) == "table" then
					for _, entry in ipairs(board.entries or board) do
						if type(entry) == "table" and entry.userId == 5001 then
							found = true
							expect(entry.name).toBe("Weitwerfer")
						end
					end
				end
			end
			expect(found).toBe(true)
			world:assertClean()
		end)
	end)
	describe("Codes und weltweite Events", function()
		local LiveSchedule = require(game:GetService("ReplicatedStorage").Shared.Logic.LiveSchedule)

		scenario("Silvester-Feuerwerk geht vor, danach läuft der Winterzauber weiter", function(world)
			local server = world:startServer()
			local ES = server:service("EventService")
			local Events = server:require("Shared.Config.Events")
			local Eggs = server:require("Shared.Config.Eggs")
			local s, w = Events.ById.silvester, Events.ById.winterzauber
			local e1, end1 = ES.activeAt(s.startTime + 60)
			expect(e1.id).toBe("silvester")
			expect(end1).toBe(s.endTime)
			expect((ES.activeAt(s.startTime - 60)).id).toBe("winterzauber")
			local e2, end2 = ES.activeAt(s.endTime)
			expect(e2.id).toBe("winterzauber")
			expect(end2).toBe(w.endTime)
			-- Feuerwerk-Ei mit den drei Glückstieren
			local egg = Eggs.ById[s.egg]
			expect(egg.event).toBe("silvester")
			expect(#egg.pool).toBe(3)
			world:assertClean()
		end)

		-- Wie scenario, aber mit eigener Startzeit der virtuellen Welt
		local function scenarioAt(name, baseTime, fn)
			it(name, function()
				H.reset()
				local world = I.newWorld({ baseTime = baseTime })
				local ok, err = xpcall(fn, function(e)
					return tostring(e) .. "\n" .. debug.traceback(nil, 2)
				end, world)
				I.stopWorld(world)
				if not ok then
					error(err, 0)
				end
			end)
		end

		-- Server ohne automatisches Wetter (für eindeutige Admin-Tests)
		local function noSchedule(server)
			server:require("Shared.Config.LiveEvents").Schedule.Chance = 0
		end

		local function texts(server, player, kind)
			local out = {}
			for _, p in ipairs(server:pushes(player, kind)) do
				table.insert(out, p.text)
			end
			return table.concat(out, " | ")
		end

		scenario("Code einlösen: Belohnung, nur einmal, gespeichert über Serverwechsel", function(world)
			local a = world:startServer({ jobId = "A" })
			local p = a:addPlayer({ userId = 5001, name = "Coder" })
			world:advance(1)
			local gems = profileOf(a, p).gems
			local r = a:request(p, "RedeemCode", "  Willkommen ")
			expect(r.ok).toBe(true)
			expect(r.data.code).toBe("WILLKOMMEN")
			expect(profileOf(a, p).gems).toBe(gems + 100)
			expect(profileOf(a, p).boosts.inventory.luck).toBe(1)
			expect(string.find(texts(a, p, "Toast"), "WILLKOMMEN", 1, true) ~= nil).toBeTruthy()
			-- sofort gespeichert
			expect(world.data:raw(STORE, "player_5001").data.codes.WILLKOMMEN ~= nil).toBeTruthy()
			local again = a:request(p, "RedeemCode", "WILLKOMMEN")
			expect(again.ok).toBe(false)
			expect(again.err).toBe("Du hast diesen Code schon eingelöst")
			world:advance(3)
			local wrong = a:request(p, "RedeemCode", "FALSCH123")
			expect(wrong.ok).toBe(false)
			expect(wrong.err).toBe("Diesen Code gibt es nicht")
			-- Raten wird gebremst
			local limited = 0
			for i = 1, 12 do
				local x = a:request(p, "RedeemCode", "RATE" .. i)
				if x.rate then
					limited += 1
				end
			end
			expect(limited).toBeGreaterThan(5)
			a:removePlayer(p)
			world:advance(1)
			local b = world:startServer({ jobId = "B" })
			local p2 = b:addPlayer({ userId = 5001, name = "Coder" })
			world:advance(1)
			expect(profileOf(b, p2).codes.WILLKOMMEN ~= nil).toBeTruthy()
			expect(profileOf(b, p2).gems).toBe(gems + 100)
			world:advance(3)
			expect(b:request(p2, "RedeemCode", "willkommen").ok).toBe(false)
			expect(b:request(p2, "RedeemCode", "ozean").ok).toBe(true)
			world:assertClean()
		end)

		scenario("Tierlexikon: Stufe abholen, nur einmal, gespeichert über Serverwechsel", function(world)
			local a = world:startServer({ jobId = "A" })
			local p = a:addPlayer({ userId = 5201, name = "Sammlerin" })
			world:advance(1)
			local Collection = a:require("Shared.Logic.Collection")
			local tropical = Collection.animalsOf("tropical")
			local gems = profileOf(a, p).gems
			-- noch nichts gefunden: abgelehnt
			local early = a:request(p, "ClaimCollection", "tropical")
			expect(early.ok).toBe(false)
			expect(early.err).toBe("Finde erst 3 von 11 Tierarten")
			grant(a, p, function(pr)
				for i = 1, 3 do
					pr.discovered[tropical[i].id] = true
				end
			end)
			world:advance(1)
			local r = a:request(p, "ClaimCollection", "tropical")
			expect(r.ok).toBe(true)
			expect(r.data.tier).toBe(1)
			expect(profileOf(a, p).gems).toBe(gems + r.data.gems)
			expect(profileOf(a, p).collection.tropical).toBe(1)
			expect(string.find(texts(a, p, "Toast"), "Lexikon", 1, true) ~= nil).toBeTruthy()
			world:advance(1)
			local again = a:request(p, "ClaimCollection", "tropical")
			expect(again.ok).toBe(false)
			expect(again.err).toBe("Finde erst 6 von 11 Tierarten")
			expect(a:request(p, "ClaimCollection", 42).ok).toBe(false)
			expect(profileOf(a, p).gems).toBe(gems + r.data.gems)
			a:removePlayer(p)
			world:advance(1)
			local b = world:startServer({ jobId = "B" })
			local p2 = b:addPlayer({ userId = 5201, name = "Sammlerin" })
			world:advance(1)
			expect(profileOf(b, p2).collection.tropical).toBe(1)
			expect(profileOf(b, p2).discovered[tropical[1].id]).toBe(true)
			expect(profileOf(b, p2).gems).toBe(gems + r.data.gems)
			world:assertClean()
		end)

		-- Abzeichen-IDs wie auf Roblox (im Test fest, unabhängig von der Konfiguration)
		local function badgeIds(server)
			local Badges = server:require("Shared.Config.Badges")
			local ids = {}
			for i, b in ipairs(Badges.List) do
				b.id = 9000 + i
				ids[b.key] = b.id
			end
			return ids
		end

		scenario("Abzeichen: bei erfüllter Bedingung auf Roblox vergeben, gemerkt, nie doppelt", function(world)
			local a = world:startServer({ jobId = "A" })
			local ids = badgeIds(a)
			local p = a:addPlayer({ userId = 5301, name = "Abzeichenjaegerin" })
			world:advance(2)
			-- frischer Spielstand: nur "Willkommen!" ist erfüllt und wird gleich beim Beitritt vergeben
			expect(#world.badgeAwards).toBe(1)
			expect(world.badges[5301][ids.welcome]).toBe(true)
			expect(profileOf(a, p).badges.welcome).toBe(true)
			expect(profileOf(a, p).badges.firstThrow).toBe(nil)
			expect(a:lastPush(p, "Badge").key).toBe("welcome")

			-- erster Wurf
			grant(a, p, function(pr)
				pr.stats.throws = 1
			end)
			world:advance(1.5)
			expect(#world.badgeAwards).toBe(2)
			expect(world.badges[5301][ids.firstThrow]).toBe(true)
			expect(profileOf(a, p).badges.firstThrow).toBe(true)
			expect(a:lastPush(p, "Badge").key).toBe("firstThrow")

			-- Weite, Seltenheit und Sammlung zugleich
			local Animals = a:require("Shared.Config.Animals")
			grant(a, p, function(pr)
				pr.stats.bestDistance = 1000.4
				local n = 0
				for _, animal in ipairs(Animals.List) do
					if animal.rarity == "legendary" and not pr.discovered[animal.id] then
						pr.discovered[animal.id] = true
						break
					end
				end
				for _, animal in ipairs(Animals.List) do
					if n >= 24 then
						break
					end
					if not pr.discovered[animal.id] then
						pr.discovered[animal.id] = true
						n += 1
					end
				end
			end)
			world:advance(1.5)
			expect(#world.badgeAwards).toBe(5)
			local pr = profileOf(a, p)
			expect(pr.badges.kilometer).toBe(true)
			expect(pr.badges.legendary).toBe(true)
			expect(pr.badges.collector).toBe(true)
			expect(pr.badges.rebirth).toBe(nil)

			-- Abzeichen auf Roblox deaktiviert: nicht vergeben, nicht gemerkt; später erneut versucht
			local service = a:service("BadgeAwardService")
			service.RetryAfter = 5
			service.InfoTtl = 3
			world.badgeDisabled[ids.rebirth] = true
			grant(a, p, function(pr2)
				pr2.rebirths = 1
			end)
			world:advance(2)
			expect(profileOf(a, p).badges.rebirth).toBe(nil)
			expect(#world.badgeAwards).toBe(5)
			world.badgeDisabled[ids.rebirth] = nil
			world:advance(7)
			expect(profileOf(a, p).badges.rebirth).toBe(true)
			expect(#world.badgeAwards).toBe(6)
			expect(#a:pushes(p, "Badge")).toBe(6)

			-- alles vergeben: keine weiteren Anfragen an Roblox
			local calls = world.badgeCalls
			world:advance(5)
			expect(world.badgeCalls).toBe(calls)

			-- gespeichert über Serverwechsel, dort ebenfalls keine Anfragen
			a:removePlayer(p)
			world:advance(1)
			local b = world:startServer({ jobId = "B" })
			badgeIds(b)
			local p2 = b:addPlayer({ userId = 5301, name = "Abzeichenjaegerin" })
			world:advance(3)
			expect(profileOf(b, p2).badges.welcome).toBe(true)
			expect(profileOf(b, p2).badges.collector).toBe(true)
			expect(profileOf(b, p2).badges.rebirth).toBe(true)
			expect(world.badgeCalls).toBe(calls)
			expect(#world.badgeAwards).toBe(6)
			world:assertClean()
		end)

		scenario(
			"Abzeichen: schon auf Roblox besessen wird nur vermerkt, Störung wird später nachgeholt",
			function(world)
				local a = world:startServer({ jobId = "A" })
				local ids = badgeIds(a)
				a:service("BadgeAwardService").RetryAfter = 4
				-- Spieler hat "Erster Wurf" schon (z. B. aus einem älteren Spielstand)
				world.badges[5302] = { [ids.firstThrow] = true }
				world.badgesDown = true
				local p = a:addPlayer({ userId = 5302, name = "Veteran" })
				world:advance(1)
				grant(a, p, function(pr)
					pr.stats.throws = 12
					pr.rebirths = 2
				end)
				-- Dienst gestört: nichts gemerkt, nichts gemeldet
				world:advance(2)
				expect(next(profileOf(a, p).badges)).toBe(nil)
				expect(#a:pushes(p, "Badge")).toBe(0)
				world.badgesDown = false
				world:advance(6)
				local pr = profileOf(a, p)
				expect(pr.badges.welcome).toBe(true)
				expect(pr.badges.firstThrow).toBe(true)
				expect(pr.badges.rebirth).toBe(true)
				-- nur die neuen Abzeichen wurden vergeben und gefeiert, "Erster Wurf" nur vermerkt
				expect(#world.badgeAwards).toBe(2)
				local awarded, celebrated = {}, {}
				for _, award in ipairs(world.badgeAwards) do
					awarded[award.badgeId] = true
				end
				for _, payload in ipairs(a:pushes(p, "Badge")) do
					table.insert(celebrated, payload.key)
				end
				table.sort(celebrated)
				expect(awarded[ids.welcome] and awarded[ids.rebirth]).toBe(true)
				expect(table.concat(celebrated, ",")).toBe("rebirth,welcome")
				-- Abzeichen ohne Roblox-ID werden nie vergeben
				local Badges = a:require("Shared.Config.Badges")
				Badges.ByKey.kilometer.id = 0
				grant(a, p, function(pr2)
					pr2.stats.bestDistance = 5000
				end)
				world:advance(3)
				expect(profileOf(a, p).badges.kilometer).toBe(nil)
				expect(#world.badgeAwards).toBe(2)
				-- die Störung wurde gemeldet, sonst ist alles sauber
				expect(#world:problems()).toBe(3)
				world:assertClean({ "[Abzeichen] Besitz von" })
			end
		)

		scenario("Admin-Event gilt auf allen Servern, auch auf später gestarteten", function(world)
			world.creatorId = 777
			local a = world:startServer({ jobId = "A", setup = noSchedule })
			local b = world:startServer({ jobId = "B", setup = noSchedule })
			local owner = a:addPlayer({ userId = 777, name = "Besitzer" })
			local guest = b:addPlayer({ userId = 5101, name = "Gast" })
			world:advance(2)
			expect(owner:GetAttribute("Admin")).toBe(true)
			expect(guest:GetAttribute("Admin")).toBe(false)

			-- Ohne Berechtigung passiert nichts
			local denied = b:request(guest, "AdminLiveEvent", "start", "galaxie", 600)
			expect(denied.ok).toBe(false)
			expect(denied.err).toBe("Keine Berechtigung")
			world:advance(1)
			expect(b:service("LiveEventService").info()).toBe(nil)
			expect(ctxOf(b, guest).live).toBe(nil)

			local Stats = b:require("Shared.Logic.Stats")
			local Actions = b:require("Server.Domain.Actions")
			local before = Stats.throwCoinMultiplier(profileOf(b, guest), Actions.stats(ctxOf(b, guest)))

			local r = a:request(owner, "AdminLiveEvent", "start", "regen", 300)
			expect(r.ok).toBe(true)
			expect(r.data.id).toBe("regen")
			expect(r.data.admin).toBe(true)
			expect(r.data.endsAt - r.data.startsAt).toBe(300)
			expect(a:lastPush(owner, "Live").id).toBe("regen")
			world:advance(1)
			-- anderer Server: per MessagingService übernommen
			expect(b:lastPush(guest, "Live").id).toBe("regen")
			expect(ctxOf(b, guest).live.coins).toBe(3)
			local after = Stats.throwCoinMultiplier(profileOf(b, guest), Actions.stats(ctxOf(b, guest)))
			expect(after).toBeNear(3 * before, 1e-9)
			expect(string.find(texts(b, guest, "Announce"), "Admin-Event: Münzregen", 1, true) ~= nil).toBeTruthy()

			-- später gestarteter Server holt es aus dem MemoryStore
			local c = world:startServer({ jobId = "C", setup = noSchedule })
			local late = c:addPlayer({ userId = 5102, name = "Spät" })
			world:advance(1)
			expect(c:service("LiveEventService").info().id).toBe("regen")
			local session = c:lastPush(late, "Session")
			expect(session.live.id).toBe("regen")

			-- beenden
			world:advance(2)
			local stop = a:request(owner, "AdminLiveEvent", "stop")
			expect(stop.ok).toBe(true)
			world:advance(1)
			expect(b:service("LiveEventService").info()).toBe(nil)
			expect(c:service("LiveEventService").info()).toBe(nil)
			expect(ctxOf(b, guest).live).toBe(nil)
			expect(string.find(texts(b, guest, "Toast"), "Münzregen ist vorbei", 1, true) ~= nil).toBeTruthy()

			-- endet von selbst; ungültige Eingaben werden abgefangen
			world:advance(3)
			expect(a:request(owner, "AdminLiveEvent", "start", "gibtsnicht", 60).ok).toBe(false)
			world:advance(2)
			local g = a:request(owner, "AdminLiveEvent", "start", "galaxie", 5) -- auf 60 s angehoben
			expect(g.ok).toBe(true)
			expect(g.data.endsAt - g.data.startsAt).toBe(60)
			world:advance(1)
			expect(ctxOf(b, guest).live.luck).toBe(100)
			world:advance(61)
			expect(b:service("LiveEventService").info()).toBe(nil)
			expect(a:service("LiveEventService").info()).toBe(nil)
			world:assertClean()
		end)

		scenario("ohne MessagingService gleicht der MemoryStore die Server ab", function(world)
			world.creatorId = 777
			world.messagingDown = true
			local a = world:startServer({ jobId = "A", setup = noSchedule })
			local b = world:startServer({ jobId = "B", setup = noSchedule })
			local owner = a:addPlayer({ userId = 777, name = "Besitzer" })
			world:advance(2)
			expect(a:request(owner, "AdminLiveEvent", "start", "regenbogen", 600).ok).toBe(true)
			world:advance(1)
			expect(b:service("LiveEventService").info()).toBe(nil) -- Nachricht ging verloren
			world:advance(31)
			expect(b:service("LiveEventService").info().id).toBe("regenbogen")
			world:assertClean({ "MessagingService", "Abonnieren fehlgeschlagen" })
		end)

		-- erstes automatisches Münzregen-Event nach dem Bezugspunkt suchen
		local regenStart, regenEnd = nil, nil
		do
			local LiveEvents = require(game:GetService("ReplicatedStorage").Shared.Config.LiveEvents)
			for slot = 0, 500 do
				local e, s0, e0 = LiveSchedule.slotEvent(slot)
				if e and e.id == "regen" then
					regenStart, regenEnd = s0, e0
					break
				end
			end
			assert(regenStart and LiveEvents.ById.regen, "kein Münzregen im Zeitplan gefunden")
		end

		scenarioAt(
			"automatisches Wetter: alle Server gleichzeitig, mit Ansage und Ende",
			regenStart - 30,
			function(world)
				local a = world:startServer({ jobId = "A" })
				local b = world:startServer({ jobId = "B" })
				local pa = a:addPlayer({ userId = 5201, name = "Insel A" })
				local pb = b:addPlayer({ userId = 5202, name = "Insel B" })
				world:advance(5)
				expect(a:service("LiveEventService").info()).toBe(nil)
				world:advance(30)
				for _, pair in ipairs({ { a, pa }, { b, pb } }) do
					local server, player = pair[1], pair[2]
					local info = server:service("LiveEventService").info()
					expect(info.id).toBe("regen")
					expect(info.admin).toBe(false)
					expect(info.startsAt).toBe(regenStart)
					expect(server:lastPush(player, "Live").id).toBe("regen")
					expect(ctxOf(server, player).live.coins).toBe(3)
					expect(string.find(texts(server, player, "Announce"), "Münzregen", 1, true) ~= nil).toBeTruthy()
				end
				-- neu beitretende Spieler bekommen es mit der Sitzung
				local late = b:addPlayer({ userId = 5203, name = "Spät" })
				world:advance(1)
				expect(b:lastPush(late, "Session").live.id).toBe("regen")
				world:advance(regenEnd - regenStart)
				expect(a:service("LiveEventService").info()).toBe(nil)
				expect(ctxOf(a, pa).live).toBe(nil)
				expect(string.find(texts(a, pa, "Toast"), "Münzregen ist vorbei", 1, true) ~= nil).toBeTruthy()
				world:assertClean()
			end
		)

		scenario("Codes-Fenster gegen den echten Server", function(world)
			local server, player, client = joinWithClient(world)
			local Panels = client:require("UI.Panels")
			local State = client:require("Core.State")
			local gems = profileOf(server, player).gems
			world:clientRun(function()
				Panels.open("codes")
				Panels.flushNow()
			end)
			local window = Panels.window("codes")
			local input = window:FindFirstChild("CodeInput", true)
			input.Text = "eierregen"
			world:click(window:FindFirstChild("Redeem", true))
			world:advance(1)
			expect(profileOf(server, player).gems).toBe(gems + 50)
			expect(profileOf(server, player).coins >= 1000).toBeTruthy()
			expect(State.data.codes.EIERREGEN ~= nil).toBeTruthy()
			expect(State.data.gems).toBe(gems + 50)
			world:clientRun(function()
				Panels.flushNow()
			end)
			expect(string.find(window:FindFirstChild("Redeemed", true).Text, "EIERREGEN", 1, true) ~= nil).toBeTruthy()
			expect(string.find(window:FindFirstChild("Result", true).Text, "+50", 1, true) ~= nil).toBeTruthy()
			world:assertClean()
		end)
	end)

	describe("Oberfläche gegen den echten Server", function()
		scenario("alle Menüs öffnen und jeden Knopf bedienen: keine ungültigen Anfragen", function(world)
			-- Der Spieler ist Besitzer des Spiels, damit auch das Admin-Fenster echt bedient wird
			world.creatorId = 42
			local server, player, client = joinWithClient(world)
			expect(player:GetAttribute("Admin")).toBe(true)
			local partner = server:addPlayer({ userId = 778, name = "Lobbygast" })
			local profile = grant(server, player, function(p)
				p.coins = 1e9
				p.gems = 5000
				p.rebirthPoints = 30
				p.level = 25
				p.eggs = { egg_kokos = 5, egg_muschel = 2 }
				p.worlds.unlocked.frozen = true
				p.boosts.inventory = { coins = 2 }
				p.decorations = { deco_palme = 2 }
				p.stats.bestDistance = 812.5
			end)
			grant(server, partner, function(p)
				p.level = 25
			end)
			for _ = 1, 6 do
				givePet(server, player, "trop_krabbe")
			end
			givePet(server, player, "trop_delfin")
			expect(server:request(player, "BuyBuilding", "station").ok).toBe(true)
			expect(server:request(player, "BuyBuilding", "lab").ok).toBe(true)
			world:advance(31)

			-- Sicherheitsmeldungen mitschneiden
			local Security = server:service("SecurityService")
			local flags = {}
			local originalFlag = Security.flag
			Security.flag = function(p, reason, weight)
				table.insert(flags, reason)
				return originalFlag(p, reason, weight)
			end

			local Panels = client:require("UI.Panels")
			local Notify = client:require("UI.Notify")
			local popups = H.playerGui:FindFirstChild("WirfEinEi_Popups")
			local totalClicks = 0
			-- Rebirth setzt Münzen zurück: zuletzt bedienen, vorher jedes Menü mit vollem Konto
			local ids = {}
			for _, id in ipairs(Panels.ids()) do
				if id ~= "rebirth" then
					table.insert(ids, id)
				end
			end
			table.insert(ids, "rebirth")
			for _, id in ipairs(ids) do
				grant(server, player, function(p)
					p.coins = 1e9
					p.gems = 5000
				end)
				world:advance(0.3)
				world:clientRun(function()
					Panels.open(id)
					Panels.flushNow()
				end)
				world:advance(0.3)
				local window = Panels.window(id)
				local done = {}
				local clicked = 0
				for _ = 1, 300 do
					if Panels.current() ~= id then
						world:clientRun(function()
							Panels.open(id)
							Panels.flushNow()
						end)
						window = Panels.window(id)
					end
					local target, tabTarget = nil, nil
					for _, b in ipairs(H.buttons(window)) do
						local ok, key = pcall(function()
							if b.Name == "Close" or not b.Visible then
								return nil
							end
							return b:GetFullName()
						end)
						if ok and key and not done[key] then
							if string.sub(b.Name, 1, 4) == "Tab_" then
								tabTarget = tabTarget or b
							else
								target = b
								break
							end
						end
					end
					target = target or tabTarget
					if not target then
						break
					end
					done[target:GetFullName()] = true
					world:click(target)
					clicked += 1
					world:advance(0.4)
					local confirm = nil
					for _, d in ipairs(popups:GetDescendants()) do
						if d:IsA("TextButton") and string.match(d.Name, "^Button%d") then
							if not confirm or d.Name > confirm.Name then
								confirm = d
							end
						end
					end
					if confirm then
						world:click(confirm)
						world:advance(0.4)
					end
					world:clientRun(Notify.closeAll)
					-- Bau-Modus o. Ä. wieder verlassen
					world:clientRun(function()
						local Build = client:require("Controllers.Build")
						if Build.session() then
							Build.stop()
						end
					end)
				end
				totalClicks += clicked
				world:clientRun(Notify.closeAll)
			end
			expect(totalClicks).toBeGreaterThan(150)

			-- Alle Knöpfe der HUD-Leiste (Einsammeln, Teleports, Schnellzugriffe)
			world:clientRun(Panels.close)
			grant(server, player, function(p)
				p.coins = 1e9
				p.island.pending = 500
			end)
			local hud = H.playerGui:FindFirstChild("WirfEinEi_HUD")
			local hudDone = {}
			for _ = 1, 80 do
				local target = nil
				for _, b in ipairs(H.buttons(hud)) do
					local ok, key = pcall(function()
						return if b.Visible then b:GetFullName() else nil
					end)
					if ok and key and not hudDone[key] then
						target = b
						break
					end
				end
				if not target then
					break
				end
				hudDone[target:GetFullName()] = true
				world:click(target)
				world:advance(2.1) -- Teleport ist auf 0,5/s begrenzt
				world:clientRun(Notify.closeAll)
				world:clientRun(Panels.close)
				world:clientRun(function()
					local Build = client:require("Controllers.Build")
					if Build.session() then
						Build.stop()
					end
				end)
			end
			expect(next(hudDone) ~= nil).toBe(true)

			-- Keine Anfrage darf an der Argumentprüfung scheitern oder einen Serverfehler auslösen
			local bad = {}
			for _, entry in ipairs(world.requestLog) do
				local r = entry.response
				if type(r) ~= "table" then
					table.insert(bad, tostring(entry.action) .. ": keine Tabelle")
				elseif
					r.err == "Ungültige Eingabe"
					or r.err == "Unbekannte Aktion"
					or r.err == "Ungültige Anfrage"
					or (r.err and string.find(r.err, "Serverfehler", 1, true))
				then
					table.insert(bad, tostring(entry.action) .. ": " .. tostring(r.err))
				end
			end
			if #bad > 0 then
				error("Fehlerhafte Anfragen aus der Oberfläche:\n  " .. table.concat(bad, "\n  "))
			end
			expect(#flags).toBe(0)
			expect(#world.requestLog).toBeGreaterThan(50)
			-- Das stark veränderte Profil muss sich weiterhin speichern lassen (nur JSON-fähige Werte)
			expect(server:service("DataService").saveNow(player)).toBe(true)
			expect(world.data:raw(STORE, "player_42").data.level).toBe(profileOf(server, player).level)
			expect(profile ~= nil).toBe(true)
			world:assertClean()
		end)
	end)
end)
