--!strict
-- Shop: Gamepässe (Robux), Gem-Pakete und Produkte (Robux) sowie Tränke (Gems).
-- Käufe mit Robux laufen über den MarketplaceService; der Server vergibt die Belohnungen
-- ausschließlich in ProcessReceipt bzw. nach geprüftem Pass-Besitz.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Monetization = require(Shared.Config.Monetization)
local Progression = require(Shared.Config.Progression)
local Format = require(Shared.Logic.Format)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors

local Shop = {}

function Shop.promptPass(key: string)
	local pass = Monetization.PassByKey[key]
	if not pass then
		return
	end
	if pass.id == 0 then
		Notify.toast("Dieser Gamepass ist noch nicht eingerichtet (ID fehlt in Config/Monetization).", "warning")
		return
	end
	local ok, err = pcall(function()
		MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, pass.id)
	end)
	if not ok then
		Notify.toast("Kauf konnte nicht gestartet werden: " .. tostring(err), "error")
	end
end

function Shop.promptProduct(key: string)
	local product = Monetization.ProductByKey[key]
	if not product then
		return
	end
	if product.id == 0 then
		Notify.toast("Dieses Produkt ist noch nicht eingerichtet (ID fehlt in Config/Monetization).", "warning")
		return
	end
	local ok, err = pcall(function()
		MarketplaceService:PromptProductPurchase(Players.LocalPlayer, product.id)
	end)
	if not ok then
		Notify.toast("Kauf konnte nicht gestartet werden: " .. tostring(err), "error")
	end
end

local function passesTab(container: Frame, focus: string?)
	local s = Kit.scroll(container, { size = UDim2.fromScale(1, 1) })
	Kit.grid(s, Vector2.new(290, 190), 10)
	Kit.padding(s, 4)
	for i, pass in ipairs(Monetization.Gamepasses) do
		local owned = State.has(pass.key)
		local card = Kit.card(s, {
			name = "Pass_" .. pass.key,
			order = i,
			stroke = if focus == pass.key then C.yellow elseif owned then C.green else C.panelDark,
			strokeThickness = if focus == pass.key then 5 else 3,
		})
		Kit.label(card, pass.icon, { size = UDim2.fromOffset(56, 56), pos = UDim2.fromOffset(6, 6), textSize = 40 })
		Kit.label(card, pass.name, {
			size = UDim2.new(1, -74, 0, 30),
			pos = UDim2.fromOffset(66, 14),
			align = "left",
			textSize = 21,
			scaled = true,
		})
		Kit.label(card, pass.description, {
			size = UDim2.new(1, -16, 0, 62),
			pos = UDim2.fromOffset(8, 66),
			align = "left",
			valign = "top",
			textSize = 14,
			font = Theme.FontBody,
			color = C.inkSoft,
		})
		local b = Kit.button(card, if owned then "✔ Gekauft" else "R$ " .. pass.robux, {
			name = "Buy",
			size = UDim2.new(1, -16, 0, 44),
			pos = UDim2.new(0, 8, 1, -52),
			color = if owned then C.gray else C.green,
			textSize = 19,
			onClick = function()
				Shop.promptPass(pass.key)
			end,
		})
		Kit.setEnabled(b, not owned)
	end
end

local function productsTab(container: Frame)
	local s = Kit.scroll(container, { size = UDim2.fromScale(1, 1) })
	Kit.grid(s, Vector2.new(290, 170), 10)
	Kit.padding(s, 4)
	for i, p in ipairs(Monetization.Products) do
		local card = Kit.card(s, { name = "Product_" .. p.key, order = i })
		Kit.label(card, p.icon, { size = UDim2.fromOffset(56, 56), pos = UDim2.fromOffset(6, 6), textSize = 40 })
		Kit.label(card, p.name, {
			size = UDim2.new(1, -74, 0, 30),
			pos = UDim2.fromOffset(66, 14),
			align = "left",
			textSize = 20,
			scaled = true,
		})
		Kit.label(card, p.description, {
			size = UDim2.new(1, -16, 0, 40),
			pos = UDim2.fromOffset(8, 66),
			align = "left",
			valign = "top",
			textSize = 14,
			font = Theme.FontBody,
			color = C.inkSoft,
		})
		Kit.button(card, "R$ " .. p.robux, {
			name = "Buy",
			size = UDim2.new(1, -16, 0, 44),
			pos = UDim2.new(0, 8, 1, -52),
			color = C.green,
			textSize = 19,
			onClick = function()
				Shop.promptProduct(p.key)
			end,
		})
	end
end

local function potionsTab(container: Frame)
	local d = State.data
	local now = State.now()
	local s = Kit.scroll(container, { size = UDim2.fromScale(1, 1) })
	Kit.list(s, "y", 8)
	Kit.padding(s, 4)
	for i, b in ipairs(Progression.Boosts) do
		local count = d.boosts.inventory[b.id] or 0
		local endsAt = d.boosts.active[b.id]
		local active = endsAt and endsAt > now
		local card = Kit.card(s, { name = "Boost_" .. b.id, size = UDim2.new(1, -12, 0, 90), order = i })
		Kit.label(card, b.icon, { size = UDim2.fromOffset(64, 64), pos = UDim2.fromOffset(8, 13), textSize = 44 })
		Kit.label(card, b.name, {
			size = UDim2.new(1, -420, 0, 28),
			pos = UDim2.fromOffset(80, 8),
			align = "left",
			textSize = 21,
		})
		Kit.label(
			card,
			b.description
				.. string.format(
					"\n🎒 Im Inventar: %d%s",
					count,
					if active then "   •   ⏳ aktiv: " .. Format.time(endsAt - now) else ""
				),
			{
				size = UDim2.new(1, -420, 0, 46),
				pos = UDim2.fromOffset(80, 36),
				align = "left",
				valign = "top",
				textSize = 14,
				font = Theme.FontBody,
				color = C.inkSoft,
			}
		)
		local buy = Kit.button(card, string.format("Kaufen • %d 💎", b.gemPrice), {
			name = "Buy",
			size = UDim2.fromOffset(160, 46),
			pos = UDim2.new(1, -180, 0.5, 0),
			anchor = Vector2.new(1, 0.5),
			color = C.blue,
			textSize = 16,
			onClick = function()
				Net.callOnce("BuyBoost", b.id)
			end,
		})
		Kit.setEnabled(buy, d.gems >= b.gemPrice)
		local use = Kit.button(card, if active then "Verlängern" else "Benutzen", {
			name = "Use",
			size = UDim2.fromOffset(150, 46),
			pos = UDim2.new(1, -10, 0.5, 0),
			anchor = Vector2.new(1, 0.5),
			color = C.green,
			textSize = 16,
			onClick = function()
				if Net.callOnce("UseBoost", b.id) then
					Notify.toast(b.icon .. " " .. b.name .. " aktiviert!", "success")
				end
			end,
		})
		Kit.setEnabled(use, count > 0)
	end
end

function Shop.def()
	return {
		id = "shop",
		title = "Shop",
		icon = "🛒",
		color = C.pink,
		size = Vector2.new(940, 580),
		build = function(body: Frame)
			local tab = "passes"
			local focus: string? = nil
			local content =
				Kit.frame(body, { name = "Content", size = UDim2.new(1, 0, 1, -50), pos = UDim2.fromOffset(0, 50) })
			local refresh: (any?) -> ()
			local tabs = Kit.tabs(body, {
				{ id = "passes", label = "👑 Gamepässe" },
				{ id = "products", label = "💎 Gems & Pakete" },
				{ id = "potions", label = "🧪 Tränke" },
			}, function(id)
				tab = id
				refresh(nil)
			end, { size = UDim2.fromOffset(600, 42) })
			refresh = function(_args: any?)
				Kit.clear(content)
				if tab == "passes" then
					passesTab(content, focus)
				elseif tab == "products" then
					productsTab(content)
				else
					potionsTab(content)
				end
			end
			return {
				refresh = refresh,
				onOpen = function(args: any?)
					focus = args and args.focus or nil
					if args and args.tab and args.tab ~= tab then
						tab = args.tab
						tabs.select(args.tab)
					elseif focus and tab ~= "passes" then
						tab = "passes"
						tabs.select("passes")
					end
				end,
				watch = { "passes", "gems", "boosts" },
			}
		end,
	}
end

return Shop
