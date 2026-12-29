--!strict
-- Start des Clients: verbindet Server-Nachrichten mit Zustand und Oberfläche, registriert alle
-- Menüs und startet die Controller. Main.client.luau ruft nur App.start() auf (testbar headless).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Format = require(Shared.Logic.Format)
local Formulas = require(Shared.Logic.Formulas)

local Client = script.Parent.Parent
local Core = script.Parent
local Net = require(Core.Net)
local State = require(Core.State)
local Sound = require(Core.Sound)
local Anim = require(Core.Anim)

local UI = Client.UI
local Theme = require(UI.Theme)
local Root = require(UI.Root)
local HUD = require(UI.HUD)
local Notify = require(UI.Notify)
local Panels = require(UI.Panels)
local IslandPanel = require(UI.Panels.Island)
local TradePanel = require(UI.Panels.Trade)
local BadgesPanel = require(UI.Panels.Badges)

local Controllers = Client.Controllers
local Catapult = require(Controllers.Catapult)
local World = require(Controllers.World)
local Prompts = require(Controllers.Prompts)
local PetFollow = require(Controllers.Pets)
local Build = require(Controllers.Build)
local ChatTags = require(Controllers.Chat)
local Weather = require(Controllers.Weather)
local Fireworks = require(Controllers.Fireworks)
local Guide = require(Controllers.Guide)

local C = Theme.Colors

local App = {}
App.started = false

local PANELS = {
	"Eggs",
	"Pets",
	"Index",
	"Badges",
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

-- Willkommen zurück: Offline-Einnahmen einsammeln (optional verdoppeln gegen Gems)
function App.offlinePopup(payload: any)
	if type(payload) ~= "table" or (payload.amount or 0) <= 0 then
		return
	end
	local cost = GameConfig.Offline.DoubleGemCost
	Notify.popup({
		title = "Willkommen zurück!",
		icon = "🌙",
		color = C.purple,
		text = string.format(
			"Deine Tiere haben in %s fleißig gearbeitet:\n<b>%s 🪙</b>",
			Format.time(payload.seconds or 0),
			Format.number(payload.amount)
		),
		buttons = {
			{
				text = "Einsammeln",
				color = C.green,
				onClick = function()
					local ok, data = Net.callOnce("ClaimOffline", false)
					if ok and data then
						Notify.float("+" .. Format.number(data.amount) .. " 🪙", Theme.Colors.coin)
						Sound.play("coin")
					end
				end,
			},
			{
				text = string.format("×2 für %d 💎", cost),
				color = C.gem,
				onClick = function()
					local ok, data = Net.callOnce("ClaimOffline", true)
					if ok and data then
						Notify.float("+" .. Format.number(data.amount) .. " 🪙", Theme.Colors.coin)
						Sound.play("coin")
					else
						-- Nicht genug Gems: normal einsammeln, damit nichts verloren geht
						Net.callOnce("ClaimOffline", false)
					end
				end,
			},
		},
	})
end

local lastLevel: number? = nil
local function onLevel()
	local level = State.data.level
	if lastLevel and level > lastLevel then
		Notify.levelUp(level, Formulas.levelUpGems(level))
	end
	lastLevel = level
end

local function updateTradeBadge()
	HUD.setTradeBadge(TradePanel.pendingCount() > 0 or TradePanel.session ~= nil)
end

function App.wire()
	Net.onError = function(err: string)
		Notify.toast(err, "error")
	end
	Net.on("DataFull", function(data)
		State.applyFull(data)
		lastLevel = State.data.level
	end)
	Net.on("Data", State.applyPatch)
	Net.on("Session", function(session)
		if type(session) == "table" then
			State.applySession(session)
			if State.mockData then
				Notify.toast("⚠️ Testmodus: Spielstände werden nicht gespeichert", "warning")
			end
		end
	end)
	Net.on("Passes", State.setPasses)
	Net.on("Event", function(info)
		local before = State.event and State.event.id
		State.setEvent(info)
		local e = State.activeEvent()
		if e and e.id ~= before then
			Notify.announce("🎉 Neues Event: " .. e.name .. "!", e.color)
		end
	end)
	Net.on("Live", function(info)
		local before = State.live and State.live.id
		State.setLive(info)
		local e = State.activeLive()
		if e and e.id ~= before then
			Sound.jingle({ 0, 4, 7, 12 }, 0.12, 0.35)
		end
	end)
	Net.on("Leaderboards", State.setLeaderboards)
	Net.on("Toast", function(p)
		if type(p) == "table" and type(p.text) == "string" then
			Notify.toast(p.text, p.kind)
		end
	end)
	Net.on("Announce", function(p)
		if type(p) == "table" and type(p.text) == "string" then
			Notify.announce(p.text, p.color, p.rarity)
		end
	end)
	Net.on("Offline", App.offlinePopup)
	Net.on("Badge", BadgesPanel.celebrate)
	Net.on("Collected", function(p)
		if type(p) == "table" and (p.amount or 0) > 0 then
			Notify.float("+" .. Format.number(p.amount) .. " 🪙", Theme.Colors.coin)
			Sound.play("coin")
		end
	end)
	Net.on("OpenPanel", function(p)
		if type(p) == "table" and type(p.panel) == "string" then
			Panels.open(p.panel, p)
		end
	end)
	Net.on("Splash", function()
		Sound.play("splash")
		Notify.toast("🌊 Platsch! Zurück auf deine Insel", "info")
	end)
	Net.on("TradeRequest", function(p)
		TradePanel.onRequest(p)
		updateTradeBadge()
	end)
	Net.on("TradeUpdate", function(p)
		local started = TradePanel.session == nil
		TradePanel.onUpdate(p)
		updateTradeBadge()
		if started and not Panels.isOpen("trade") then
			Panels.open("trade")
		end
	end)
	Net.on("TradeClosed", function(p)
		TradePanel.onClosed(p)
		updateTradeBadge()
	end)
	Net.on("TradeDone", function(p)
		TradePanel.onDone(p)
		updateTradeBadge()
	end)
	State.watch({ "level" }, onLevel)
end

function App.registerPanels()
	for _, name in ipairs(PANELS) do
		local mod = require(UI.Panels:FindFirstChild(name) :: any) :: any
		Panels.register(mod.def())
	end
end

function App.start()
	if App.started then
		return
	end
	App.started = true
	App.wire()
	Root.init()
	HUD.init()
	App.registerPanels()
	Panels.init()
	Anim.init()
	Sound.start()
	World.init()
	Catapult.init()
	Prompts.init()
	PetFollow.init()
	Build.init()
	ChatTags.init()
	Weather.init()
	Fireworks.init()
	Guide.init()
	IslandPanel.startBuild = function(kind: string, id: string, itemId: string?)
		Panels.close()
		Build.start(kind, id, itemId)
	end
	HUD.onBuildPressed:Connect(function()
		Panels.close()
		Build.toggleEdit()
	end)
	HUD.setBuildVisible(true)
	Net.init()
end

return App
