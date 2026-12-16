-- Client-Rauchtests: Kernmodule, UI und Controller laufen headless gegen eine nachgebildete
-- Client-Umgebung (siehe tests/client_harness.luau).

ClientHarness.install()
local H = ClientHarness

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Shared = game:GetService("ReplicatedStorage").Shared
local DataSchema = require(Shared.Logic.DataSchema)

local Signal = require(Client.Core.Signal)
local errors = {}
Signal.reportError = function(err)
	table.insert(errors, tostring(err))
end
local function expectNoErrors()
	if #errors > 0 then
		local msg = table.concat(errors, "\n---\n")
		table.clear(errors)
		error("Fehler in Handlern:\n" .. msg)
	end
end

local Net = require(Client.Core.Net)
local State = require(Client.Core.State)

-- Simulierter Server: protokolliert Anfragen und antwortet mit ok
local requests = {}
local responders = {}
Net.setTransport(function(action, ...)
	table.insert(requests, { action = action, args = { ... } })
	local r = responders[action]
	if r then
		return r(...)
	end
	return { ok = true }
end)
local function lastRequest(action)
	for i = #requests, 1, -1 do
		if requests[i].action == action then
			return requests[i]
		end
	end
	return nil
end

local function sampleProfile()
	local p = DataSchema.default()
	p.coins = 1e9
	p.gems = 5000
	p.rebirthPoints = 30
	p.level = 25
	p.eggs = { egg_kokos = 5, egg_muschel = 2 }
	p.pets = {
		p1 = { id = "trop_krabbe", evo = 0, locked = false, equipped = true },
		p2 = { id = "trop_krabbe", evo = 0, locked = false, equipped = false },
		p3 = { id = "trop_krabbe", evo = 0, locked = true, equipped = false },
		p4 = { id = "trop_krabbe", evo = 0, locked = false, equipped = false },
		p5 = { id = "trop_krabbe", evo = 0, locked = false, equipped = false },
		p6 = { id = "trop_phoenix", evo = 2, locked = false, equipped = false, station = "i1" },
	}
	p.island.items = {
		i1 = { kind = "building", id = "station", x = 0, z = 0, r = 0, level = 3 },
		i2 = { kind = "building", id = "lab", x = 4, z = 0, r = 0, level = 1 },
		i3 = { kind = "decoration", id = "deco_palme", x = 0, z = 6, r = 0 },
	}
	p.decorations = { deco_palme = 2 }
	p.worlds.unlocked.frozen = true
	p.stats.bestDistance = 812.5
	p.boosts.inventory = { coins = 2 }
	return p
end

describe("Client-Kern", function()
	it("übernimmt vollständige Daten und Teil-Updates", function()
		local seen = {}
		State.changed:Connect(function(key)
			seen[key] = true
		end)
		Net.on("DataFull", State.applyFull)
		Net.on("Data", State.applyPatch)
		Net.dispatch("DataFull", sampleProfile())
		expect(State.loaded).toBe(true)
		expect(seen["*"]).toBe(true)
		Net.dispatch(
			"Data",
			{ coins = 5, __pets = { p2 = false, p9 = { id = "trop_krabbe", evo = 1 } }, ["island.pending"] = 12 }
		)
		expect(State.data.coins).toBe(5)
		expect(State.data.pets.p2).toBe(nil)
		expect(State.data.pets.p9.evo).toBe(1)
		expect(State.data.island.pending).toBe(12)
		expect(seen.pets and seen.coins and seen["island.pending"]).toBeTruthy()
		expectNoErrors()
	end)
	it("liefert Antworten und meldet Fehler", function()
		local messages = {}
		Net.onError = function(m)
			table.insert(messages, m)
		end
		responders.Fail = function()
			return { ok = false, err = "Nicht genug Münzen" }
		end
		local ok, _, err = Net.call("Fail")
		expect(ok).toBe(false)
		expect(err).toBe("Nicht genug Münzen")
		expect(messages[1]).toBe("Nicht genug Münzen")
		Net.onError = function() end
	end)
	it("spielt Musik und Effekte ohne Fehler", function()
		local Sound = require(Client.Core.Sound)
		Sound.applySettings(State.data.settings)
		Sound.setWorld("tropical")
		for _ = 1, 40 do
			Sound._tick(0.1)
		end
		Sound.play("click")
		Sound.reward(8)
		Sound.setWorld("galaxy")
		Sound._tick(0.5)
	end)
end)

describe("Oberfläche", function()
	local Root = require(Client.UI.Root)
	local HUD = require(Client.UI.HUD)
	local Notify = require(Client.UI.Notify)
	it("baut Wurzel und HUD und reagiert auf Daten", function()
		require(Client.Core.App).start()
		expect(H.playerGui:FindFirstChild("WirfEinEi_HUD") ~= nil).toBeTruthy()
		Net.dispatch("Session", nil)
		State.applySession({
			plot = 1,
			serverTime = os.time(),
			daily = { available = true, day = 1, wait = 0 },
			event = { id = "ozeanfest", endsAt = os.time() + 3600 },
		})
		Net.dispatch("Data", { coins = 123456, gems = 77 })
		HUD._tick(1.1)
		expect(HUD.refs.coins.Text).toBe("123K")
		expect(HUD.refs.gems.Text).toBe("77")
		HUD.throw.setVisible(true)
		HUD.throw.setState("charging")
		HUD.throw.setMeter(0.8)
		HUD.throw.setAngle(42)
		HUD.throw.setWind(-0.7)
		HUD.throw.setEgg("egg_kokos", 5)
		HUD.throw.setPrediction(1234)
		HUD.throw.setState("reload", 1.5)
		expectNoErrors()
	end)
	it("zeigt Meldungen, Dialoge und Schlüpf-Karten", function()
		Notify.toast("Hallo", "success")
		Notify.announce("Test hat etwas geschlüpft", "#FF00FF", "secret")
		local close = Notify.confirm("Sicher?", "Wirklich?", "Ja", function() end)
		close()
		Notify.hatch({
			distance = 120.5,
			coins = 500,
			gems = 3,
			tokens = 2,
			record = true,
			hatch = { animal = "trop_phoenix", rarity = "divine" },
		})
		Notify.bigReveal("trop_phoenix", 2, "Testfund")
		Notify.float("+100 🪙")
		Notify.levelUp(10, 5)
		expectNoErrors()
	end)
	it("Ziel-Tracker schlägt passende Ziele vor", function()
		local Goals = require(Client.UI.Goals)
		local p = DataSchema.default()
		expect(Goals.next(p).id).toBe("firstThrow")
		p.stats.throws = 3
		expect(Goals.next(p).id).toBe("station")
		local full = sampleProfile()
		full.stats.throws = 10
		full.catapults.levels = { cat_holz = { power = 2 } }
		expect(string.sub(Goals.next(full).id, 1, 5)).toBe("world")
	end)
end)

describe("Menüs", function()
	local Panels = require(Client.UI.Panels)
	local PANEL_MODULES = {
		"Eggs",
		"Pets",
		"Upgrades",
		"Island",
		"Worlds",
		"Shop",
		"Cosmetics",
		"Rebirth",
		"Daily",
		"Events",
		"Trade",
		"Leaderboards",
		"Settings",
		"Codes",
		"Admin",
	}
	local mods = {}
	responders.RedeemCode = function(code)
		return { ok = true, data = { code = string.upper(code), text = "+100 💎", gems = 100 } }
	end
	responders.AdminLiveEvent = function(action, id, seconds)
		if action == "stop" then
			return { ok = true, data = nil }
		end
		return {
			ok = true,
			data = { id = id, startsAt = os.time(), endsAt = os.time() + (seconds or 600), admin = true },
		}
	end
	responders.WorldInfo = function()
		return {
			ok = true,
			data = {
				tropical = { unlocked = true, ready = true, missing = {} },
				frozen = { unlocked = true, ready = true, missing = {} },
				jungle = { unlocked = false, ready = false, missing = { "Bester Wurf 2 km" } },
			},
		}
	end
	responders.IslandList = function()
		return {
			ok = true,
			data = {
				{
					userId = 7,
					name = "Freund",
					world = "tropical",
					likes = 3,
					mode = "all",
					charm = 10,
					stations = 2,
					canVisit = true,
					canBuild = false,
					expansion = 2,
					plot = 2,
				},
			},
		}
	end
	responders.CosmeticStatus = function()
		return { ok = true, data = { title_neuling = true } }
	end
	responders.EggChances = function(eggId)
		return { ok = true, data = { luck = 1.5, chances = {}, luckText = "x1.5", egg = eggId } }
	end
	responders.GetLeaderboards = function()
		return {
			ok = true,
			data = {
				{
					id = "distance",
					title = "Weiteste Würfe",
					icon = "🎯",
					format = "distance",
					entries = {
						{ userId = 42, name = "Tester", value = 812.5, rank = 1 },
						{ userId = 7, name = "Freund", value = 500, rank = 2 },
					},
				},
			},
		}
	end
	responders.Rebirth = function()
		return { ok = true, data = { rebirths = 1, points = 1 } }
	end
	responders.ClaimDaily = function()
		return { ok = true, data = { day = 1, kind = "coins", amount = 600 } }
	end
	responders.EvolvePet = function()
		return { ok = true, data = { uid = "p20", evo = 1, consumed = 5 } }
	end

	it("registriert alle Menüs", function()
		for _, name in ipairs(PANEL_MODULES) do
			local m = require(Client.UI.Panels[name])
			mods[name] = m
			Panels.register(m.def())
		end
		Panels.init()
		expect(#Panels.ids()).toBe(#PANEL_MODULES)
	end)

	it("öffnet jedes Menü und bedient alle Knöpfe", function()
		local data = sampleProfile()
		Net.dispatch("DataFull", data)
		State.setLeaderboards({})
		for _, id in ipairs(Panels.ids()) do
			Panels.open(id)
			Panels.flushNow()
			expect(Panels.current()).toBe(id)
			local window = Panels.window(id)
			expect(window ~= nil).toBeTruthy()
			expectNoErrors()
			-- Wiederholt alle noch nicht geklickten, sichtbaren Knöpfe bedienen (auch nach Tab-Wechseln
			-- neu entstandene). Öffnet ein Klick einen Dialog, wird dessen letzter Knopf (Bestätigen) gedrückt.
			local done = {}
			local clicked = 0
			local Notify = require(Client.UI.Notify)
			local popups = H.playerGui:FindFirstChild("WirfEinEi_Popups")
			for _ = 1, 300 do
				if Panels.current() ~= id then
					Panels.open(id)
					Panels.flushNow()
				end
				-- Erst Inhalte des aktuellen Tabs, dann den nächsten Tab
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
				if target then
					done[target:GetFullName()] = true
				end
				if not target then
					break
				end
				if DEBUG_CLICKS then
					print(id, target:GetFullName())
				end
				H.click(target)
				clicked += 1
				Panels.flushNow()
				local confirm = nil
				for _, d in ipairs(popups:GetDescendants()) do
					if d:IsA("TextButton") and string.match(d.Name, "^Button%d") then
						if not confirm or d.Name > confirm.Name then
							confirm = d
						end
					end
				end
				if confirm then
					H.click(confirm)
					Panels.flushNow()
				end
				Notify.closeAll()
				expectNoErrors()
			end
			-- Offene Dialoge schließen, ohne zu bestätigen
			require(Client.UI.Notify).closeAll()
			expectNoErrors()
			if clicked == 0 and id ~= "trade" then -- Handel ohne andere Spieler: nur Hinweis
				error("Keine Knöpfe im Menü " .. id)
			end
		end
		Panels.close()
	end)

	it("aktualisiert offene Menüs bei Datenänderungen", function()
		Panels.open("rebirth")
		Net.dispatch("Data", { coins = 1, rebirthPoints = 0 })
		Panels.flushNow()
		local w = Panels.window("rebirth")
		local btn = w:FindFirstChild("DoRebirth", true)
		local Kit = require(Client.UI.Kit)
		expect(Kit.isEnabled(btn)).toBe(false)
		Net.dispatch("Data", { coins = 1e12 })
		Panels.flushNow()
		expect(Kit.isEnabled(btn)).toBe(true)
		Panels.close()
		expectNoErrors()
	end)

	it("Handelsmenü folgt den Server-Nachrichten", function()
		local Trade = mods.Trade
		Panels.open("trade")
		Trade.onRequest({ userId = 7, name = "Freund", expires = State.now() + 30 })
		Trade.onUpdate({
			id = "t1",
			partner = { userId = 7, name = "Freund" },
			mine = { pets = { { uid = "p2", id = "trop_krabbe", evo = 0 } }, gems = 10 },
			theirs = { pets = {}, gems = 50 },
			myReady = true,
			theirReady = false,
			countdownEndsAt = nil,
			version = 3,
		})
		Panels.flushNow()
		local w = Panels.window("trade")
		expect(w:FindFirstChild("Mine", true) ~= nil).toBeTruthy()
		H.click(w:FindFirstChild("Pet_p4", true))
		local req = lastRequest("TradeSetOffer")
		expect(#req.args[1]).toBe(2)
		expect(req.args[2]).toBe(10)
		H.click(w:FindFirstChild("GemsPlus100", true))
		expect(lastRequest("TradeSetOffer").args[2]).toBe(110)
		H.click(w:FindFirstChild("Ready", true))
		expect(lastRequest("TradeReady").args[1]).toBe(false)
		Trade.onClosed({ id = "t1", reason = "Abgebrochen", success = false })
		expect(Trade.session).toBe(nil)
		expect(w:FindFirstChild("Players", true) ~= nil).toBeTruthy()
		Panels.close()
		expectNoErrors()
	end)

	it("Ei-Wahrscheinlichkeiten stimmen mit dem Server überein", function()
		local EggActions = require(game:GetService("ServerScriptService").Server.Domain.EggActions)
		local Eggs = require(Shared.Config.Eggs)
		for _, egg in ipairs(Eggs.List) do
			for _, luck in ipairs({ 1, 2.5, 10 }) do
				local server = EggActions.chances(egg, luck)
				local client = mods.Eggs.chances(egg, luck)
				expect(#client).toBe(#egg.pool)
				for _, c in ipairs(client) do
					expect(math.abs(c.percent - server[c.animal]) < 1e-6).toBeTruthy()
				end
			end
		end
	end)
end)

describe("Controller", function()
	local Catapult = require(Client.Controllers.Catapult)
	local World = require(Client.Controllers.World)
	local Prompts = require(Client.Controllers.Prompts)
	local PetFollow = require(Client.Controllers.Pets)
	local Build = require(Client.Controllers.Build)
	local Anim = require(Client.Core.Anim)
	local Notify = require(Client.UI.Notify)
	local Panels = require(Client.UI.Panels)
	local IslandBuilder = require(game:GetService("ServerScriptService").Server.World.IslandBuilder)
	local Layout = require(Shared.Logic.Layout)
	local GameConfig = require(Shared.Config.GameConfig)
	local Worlds = require(Shared.Config.Worlds)

	local island
	local function step(seconds, dt)
		dt = dt or 1 / 30
		local t = 0
		while t < seconds do
			H.step(dt)
			t += dt
		end
	end

	it("baut die eigene Insel und erkennt das Katapult", function()
		Panels.close()
		local profile = sampleProfile()
		profile.settings.trajectory = true
		profile.settings.followCam = true
		Net.dispatch("DataFull", profile)
		local folder = Instance.new("Folder")
		folder.Name = "Islands"
		folder.Parent = H.workspace
		island = IslandBuilder.build(1, 1, State.data, H.player)
		island.Parent = folder
		local cat = island:FindFirstChild("Catapult")
		expect(cat ~= nil).toBeTruthy()
		H.rootPart.CFrame = CFrame.new(cat:GetPivot().Position + Vector3.new(0, 3, -8))
		step(0.4)
		expect(Catapult.near).toBe(true)
		local preview = H.workspace:FindFirstChild("TrajectoryPreview")
		expect(preview ~= nil).toBeTruthy()
		expect(#preview:GetChildren()).toBe(22)
		expectNoErrors()
	end)

	it("lädt, wirft und landet ein Ei mit Server-Ergebnis", function()
		responders.ThrowBegin = function()
			return { ok = true, data = { wind = 0.4, egg = "egg_kokos" } }
		end
		local cat = island:FindFirstChild("Catapult")
		local origin = cat:GetPivot().Position
		responders.ThrowRelease = function(angle, elapsed)
			return {
				ok = true,
				data = {
					params = { speed = 30, angle = angle, drag = 0.02, wind = 0.4, gravity = 9.81, height = 3 },
					distance = 85.2,
					flightTime = 4,
					coins = 120,
					gems = 1,
					tokens = 0,
					xp = 10,
					levelUps = 0,
					record = true,
					previousBest = 50,
					hatch = { animal = "trop_phoenix", rarity = "divine", uid = "p77" },
					egg = "egg_kokos",
					world = "tropical",
					studs = 380,
					visualTime = 2,
					origin = origin,
					reload = 3,
					wind = 0.4,
					nextWind = -0.2,
					power = 0.9,
				},
			}
		end
		local landed = nil
		Catapult.landed:Connect(function(r)
			landed = r
		end)
		Catapult.setAngle(44)
		Catapult.press()
		expect(Catapult.state).toBe("charging")
		expect(H.workspace.ThrowEffects:FindFirstChild("LoadedEgg_42") ~= nil).toBeTruthy()
		step(0.8)
		Catapult.press()
		local req = lastRequest("ThrowRelease")
		expect(req.args[1]).toBe(44)
		expect(math.abs(req.args[2] - 0.8) < 0.1).toBeTruthy()
		expect(Catapult.state).toBe("reload")
		expect(Catapult.flights).toBe(1)
		expect(Catapult.wind).toBe(-0.2)
		step(1)
		expect(H.camera.CameraType).toBe(Enum.CameraType.Scriptable)
		step(1.2)
		expect(landed ~= nil).toBeTruthy()
		expect(Catapult.flights).toBe(0)
		step(3)
		expect(Catapult.state).toBe("idle")
		expect(H.camera.CameraType).toBe(Enum.CameraType.Custom)
		Notify.closeAll()
		expectNoErrors()
	end)

	it("Flugbahn landet bei der Bojen-Abbildung und steigt über die Startlinie", function()
		local start = Vector3.new(0, 10, 50)
		local landing = Catapult.landingPoint(start, 300)
		expect(landing.Z).toBe(360)
		local path = Catapult.buildPath(
			start,
			landing,
			{ speed = 40, angle = 45, drag = 0.02, wind = 0, gravity = 9.81, height = 3 }
		)
		expect((path(0) - start).Magnitude < 0.01).toBeTruthy()
		expect((path(1) - landing).Magnitude < 0.01).toBeTruthy()
		expect(path(0.5).Y > 20).toBeTruthy()
		local other = Catapult.buildPath(start, landing, nil, 30)
		expect(other(0.5).Y > start.Y).toBeTruthy()
	end)

	it("zeigt Würfe anderer Spieler und den besten Winkel", function()
		Net.dispatch("ThrowCharge", { userId = 7 })
		Net.dispatch("ThrowVisual", {
			userId = 7,
			name = "Freund",
			origin = Vector3.new(100, 4, 60),
			studs = 200,
			visualTime = 1.5,
			distance = 40,
			egg = "egg_kokos",
			animal = "trop_krabbe",
			rarity = "common",
			angle = 35,
			skin = "skin_gold",
			trail = "trail_feuer",
		})
		expect(Catapult.flights).toBe(1)
		step(2)
		expect(Catapult.flights).toBe(0)
		Catapult.autoAim()
		expect(Catapult.angle >= GameConfig.Throw.MinAngle and Catapult.angle <= GameConfig.Throw.MaxAngle).toBeTruthy()
		H.key(Enum.KeyCode.Up)
		step(0.1)
		expectNoErrors()
	end)

	it("Welt-Controller blendet Atmosphäre und animiert Inseltiere", function()
		step(0.6)
		expect(World.current).toBe("tropical")
		local animals = World.counts()
		expect(animals > 0).toBeTruthy()
		local saved = H.rootPart.CFrame
		H.rootPart.CFrame = CFrame.new(GameConfig.ZoneSpacing, 10, 0)
		step(0.6)
		expect(World.current).toBe("frozen")
		local L = game:GetService("Lighting")
		expect(math.abs(L.ClockTime - Worlds.ById.frozen.atmosphere.clockTime) < 0.01).toBeTruthy()
		H.rootPart.CFrame = saved
		step(0.6)
		Net.dispatch("Data", {
			settings = (function()
				local st = table.clone(State.data.settings)
				st.lowGraphics = true
				return st
			end)(),
		})
		expect(World.lowGraphics).toBe(true)
		expect(L.GlobalShadows).toBe(false)
		expectNoErrors()
	end)

	it("Prompts lösen die passenden Aktionen aus", function()
		local found = {}
		for _, d in ipairs(island:GetDescendants()) do
			if d:IsA("ProximityPrompt") then
				found[d:GetAttribute("Action")] = d
			end
		end
		expect(found.Throw ~= nil and found.Station ~= nil and found.LabCollect ~= nil).toBeTruthy()
		responders.LabCollect = function()
			return { ok = true, data = { egg = "egg_kokos", count = 2 } }
		end
		Prompts.trigger(found.LabCollect)
		expect(lastRequest("LabCollect") ~= nil).toBeTruthy()
		Prompts.trigger(found.Station)
		expect(Notify.popupCount()).toBe(1)
		local popups = H.playerGui:FindFirstChild("WirfEinEi_Popups")
		local pick = nil
		for _, d in ipairs(popups:GetDescendants()) do
			if d:IsA("TextButton") and string.sub(d.Name, 1, 5) == "Pick_" then
				pick = d
				break
			end
		end
		expect(pick ~= nil).toBeTruthy()
		H.click(pick)
		local req = lastRequest("PlacePet")
		expect(req.args[2]).toBe(found.Station:GetAttribute("ItemId"))
		expect(Notify.popupCount()).toBe(0)
		local foreign = Instance.new("ProximityPrompt")
		foreign:SetAttribute("Action", "Station")
		foreign:SetAttribute("Owner", 999)
		Prompts.filter(foreign)
		expect(foreign.Enabled).toBe(false)
		local kiosk = Instance.new("ProximityPrompt")
		kiosk:SetAttribute("Action", "OpenPanel")
		kiosk:SetAttribute("Panel", "eggs")
		Prompts.trigger(kiosk)
		expect(Panels.current()).toBe("eggs")
		Panels.close()
		expectNoErrors()
	end)

	it("Begleiter folgen dem Spieler", function()
		H.player:SetAttribute("EquippedPets", "trop_krabbe:0,trop_phoenix:2,unbekannt:1")
		step(0.7)
		expect(PetFollow.count(H.player)).toBe(2)
		step(1)
		local pets = H.workspace.ClientPets:GetChildren()
		expect(#pets).toBe(2)
		local dist = (pets[1]:GetPivot().Position - H.rootPart.CFrame.Position).Magnitude
		expect(dist < 15).toBeTruthy()
		H.player:SetAttribute("EquippedPets", "")
		step(0.6)
		expect(PetFollow.count(H.player)).toBe(0)
		expectNoErrors()
	end)

	it("Baumodus: platzieren, drehen, verschieben, einlagern", function()
		Build.start("decoration", "deco_palme")
		expect(Build.mode).toBe("place")
		expect(Catapult.blocked).toBe(true)
		expect(H.workspace:FindFirstChild("BuildGhost") ~= nil).toBeTruthy()
		local s = Build.session()
		Build.moveTo(0, 0) -- Station i1 steht hier
		expect(s.valid).toBe(false)
		local free = false
		for z = 0, 8 do
			for x = 0, 8 do
				if not free then
					Build.moveTo(x, z)
					free = s.valid
				end
			end
		end
		expect(free).toBe(true)
		Build.rotate()
		expect(s.r).toBe(1)
		local px, pz = s.x, s.z
		responders.PlaceDecoration = function()
			return { ok = true, data = { itemId = "i9", left = 1 } }
		end
		Build.confirm()
		local req = lastRequest("PlaceDecoration")
		expect(req.args[1]).toBe("deco_palme")
		expect(req.args[2]).toBe(px)
		expect(req.args[3]).toBe(pz)
		expect(req.args[4]).toBe(1)
		expect(req.args[5]).toBe(nil)
		expect(Build.mode).toBe("place")
		expect(s.x ~= px or s.z ~= pz).toBeTruthy()
		Build.stop()
		expect(Build.mode).toBe(nil)
		expect(Catapult.blocked).toBe(false)

		-- Bearbeiten: auswählen, einlagern, verschieben
		Build.edit(42)
		Build.select("i3")
		local bar = H.playerGui:FindFirstChild("BuildBar", true)
		expect(bar:FindFirstChild("remove", true).Visible).toBe(true)
		Build.removeSelected()
		local confirm = H.playerGui:FindFirstChild("WirfEinEi_Popups"):FindFirstChild("Button2", true)
		H.click(confirm)
		expect(lastRequest("RemoveItem").args[1]).toBe("i3")
		Build.select("i2")
		Build.moveSelected()
		expect(Build.mode).toBe("place")
		expect(Build.session().itemId).toBe("i2")
		local ms = Build.session()
		local okMove = false
		for z = 0, 10 do
			for x = 0, 10 do
				if not okMove and (x ~= 4 or z ~= 0) then
					Build.moveTo(x, z)
					okMove = ms.valid
				end
			end
		end
		expect(okMove).toBe(true)
		local tx, tz = ms.x, ms.z
		Build.confirm()
		local mv = lastRequest("MoveItem")
		expect(mv.args[1]).toBe("i2")
		expect(mv.args[2]).toBe(tx)
		expect(mv.args[3]).toBe(tz)
		expect(Build.mode).toBe(nil)

		-- Zeiger: Bildschirmmitte zeigt auf die Inselmitte
		Build.start("building", "feed")
		local c = Vector3.new(island:GetAttribute("CX"), island:GetAttribute("CY"), island:GetAttribute("CZ"))
		H.camera.CFrame = CFrame.lookAt(c + Vector3.new(0, 60, -40), c)
		local point = Build.screenToIsland(Build.session(), Vector2.new(640, 360))
		expect(point ~= nil and (point - c).Magnitude < 1).toBeTruthy()
		Build.pointAt(Vector2.new(640, 360))
		local n = require(Shared.Logic.Grid).cells(State.data.island.expansion)
		expect(math.abs(Build.session().x - (n / 2 - 1)) <= 1).toBeTruthy()
		Build.stop()
		Notify.closeAll()
		expectNoErrors()
	end)

	it("VIP-Spieler bekommen im Chat einen goldenen Tag", function()
		local Chat = require(Client.Controllers.Chat)
		Chat.init()
		expect(game:GetService("TextChatService").OnIncomingMessage).toBe(Chat.onIncomingMessage)
		local msg = { TextSource = { UserId = H.player.UserId }, PrefixText = "Spieler:" } :: any
		H.player:SetAttribute("VIP", nil)
		expect(Chat.onIncomingMessage(msg)).toBe(nil)
		H.player:SetAttribute("VIP", true)
		local props = Chat.onIncomingMessage(msg) :: any
		expect(props ~= nil).toBeTruthy()
		expect(props.PrefixText).toBe(Chat.VipTag .. "Spieler:")
		-- Systemnachrichten und unbekannte Absender bleiben unverändert
		expect(Chat.onIncomingMessage({ TextSource = nil, PrefixText = "System" } :: any)).toBe(nil)
		expect(Chat.onIncomingMessage({ TextSource = { UserId = 999 }, PrefixText = "X:" } :: any)).toBe(nil)
		H.player:SetAttribute("VIP", nil)
	end)

	it("Codes, weltweites Wetter und Admin-Knopf", function()
		local HUD = require(Client.UI.HUD)
		local Weather = require(Client.Controllers.Weather)
		local Kit = require(Client.UI.Kit)
		-- Codes einlösen (Knopf und Enter-Taste)
		Panels.open("codes")
		Panels.flushNow()
		local window = Panels.window("codes") :: any
		local input = window:FindFirstChild("CodeInput", true)
		input.Text = "willkommen"
		H.click(window:FindFirstChild("Redeem", true))
		expect(lastRequest("RedeemCode").args[1]).toBe("willkommen")
		expect(string.find(window:FindFirstChild("Result", true).Text, "+100", 1, true) ~= nil).toBeTruthy()
		expect(input.Text).toBe("")
		local before = #requests
		H.fire(input, "FocusLost", true) -- leeres Feld: keine Anfrage
		expect(#requests).toBe(before)
		input.Text = "ozean"
		H.fire(input, "FocusLost", true)
		expect(lastRequest("RedeemCode").args[1]).toBe("ozean")
		Net.dispatch("Data", { codes = { WILLKOMMEN = 1, OZEAN = 2 } })
		Panels.flushNow()
		expect(string.find(window:FindFirstChild("Redeemed", true).Text, "OZEAN", 1, true) ~= nil).toBeTruthy()
		Panels.close()

		-- Wetter: Anzeige, Faktoren für die Anzeige-Berechnung, Partikel
		local now = State.now()
		Net.dispatch("Live", { id = "regen", startsAt = now, endsAt = now + 600, admin = false })
		HUD._tick(1.1)
		expect(HUD.refs.livePill.Visible).toBe(true)
		expect(string.find(HUD.refs.livePill.Text, "Münzregen", 1, true) ~= nil).toBeTruthy()
		expect(State.statsCtx().live.coins).toBe(3)
		local emitter = Weather.emitter() :: any
		expect(emitter ~= nil).toBeTruthy()
		expect(#emitter:GetChildren()).toBe(2)
		expect(game:GetService("Lighting"):FindFirstChild("WeatherGrade") ~= nil).toBeTruthy()
		Net.dispatch("Live", { id = "galaxie", startsAt = now, endsAt = now + 300, admin = true })
		expect(State.statsCtx().live.luck).toBe(100)
		expect(Weather.current).toBe("galaxy|" .. tostring(State.data.settings.lowGraphics == true))
		step(0.2)
		expect(Weather.emitter() ~= emitter).toBeTruthy()
		-- abgelaufen: verschwindet auch ohne neue Server-Nachricht
		Net.dispatch("Live", { id = "galaxie", startsAt = now - 400, endsAt = now - 1, admin = true })
		step(1.2)
		expect(Weather.emitter()).toBe(nil)
		expect(HUD.refs.livePill.Visible).toBe(false)
		expect(State.statsCtx().live).toBe(nil)

		-- Admin-Knopf nur für Admins; Fenster startet und beendet Events
		-- (die Testumgebung feuert das Änderungssignal nicht selbst, Roblox schon)
		H.player:SetAttribute("Admin", nil)
		H.fire(H.player, "Attr:Admin")
		expect(HUD.refs.menu.admin.Visible).toBe(false)
		H.player:SetAttribute("Admin", true)
		H.fire(H.player, "Attr:Admin")
		expect(HUD.refs.menu.admin.Visible).toBe(true)
		Panels.open("admin")
		Panels.flushNow()
		local admin = Panels.window("admin") :: any
		H.click(admin:FindFirstChild("Dur5", true))
		H.click(admin:FindFirstChild("Start_regenbogen", true))
		local req = lastRequest("AdminLiveEvent")
		expect(req.args[1]).toBe("start")
		expect(req.args[2]).toBe("regenbogen")
		expect(req.args[3]).toBe(300)
		expect(State.activeLive().id).toBe("regenbogen")
		Panels.flushNow()
		expect(string.find(admin:FindFirstChild("Status", true).Text, "Regenbogen", 1, true) ~= nil).toBeTruthy()
		H.click(admin:FindFirstChild("Stop", true))
		expect(lastRequest("AdminLiveEvent").args[1]).toBe("stop")
		expect(State.activeLive()).toBe(nil)
		Panels.close()
		H.player:SetAttribute("Admin", nil)
		H.fire(H.player, "Attr:Admin")
		expect(HUD.refs.menu.admin.Visible).toBe(false)
		expect(Kit ~= nil).toBeTruthy()
		expectNoErrors()
	end)

	it("Animationsplaner räumt fertige Abläufe ab", function()
		step(6)
		expect(Anim.count()).toBe(0)
		expect(#H.workspace.ThrowEffects:GetChildren()).toBe(0)
	end)
end)

return {
	H = H,
	State = State,
	Net = Net,
	requests = requests,
	responders = responders,
	lastRequest = lastRequest,
	expectNoErrors = expectNoErrors,
	sampleProfile = sampleProfile,
}
