--!strict
-- Wegweiser auf der eigenen Insel (nur lokal sichtbar): leuchtende weiße Pfeile führen vom Spawn
-- am Baufeld vorbei zum Katapult, ein gestrichelter Kreis markiert die Wurfzone. Für Einsteiger
-- (die ersten Würfe), solange man nicht am Katapult steht; abschaltbar über "Ziele & Tipps".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared.Logic.Layout)
local Util = require(Shared.Visual.Util)

local Client = script.Parent.Parent
local State = require(Client.Core.State)
local HUD = require(Client.UI.HUD)
local Catapult = require(script.Parent.Catapult)

local Guide = {}

Guide.MaxThrows = 30 -- danach nur noch der Kreis der Wurfzone
Guide.Spacing = 5 -- Abstand der Pfeile (Studs)
Guide.Hint = "👣 Folge den weißen Pfeilen zu deinem Katapult und wirf dein Ei!"
Guide.visible = false

local folder: Folder? = nil
local arrows: { { BasePart } } = {}
local dashes: { BasePart } = {}
local marker: BillboardGui? = nil
local signature = ""
local clock = 0
local scan = 0

-- Wegpunkte (rein rechnerisch, testbar): hinterer Rand -> rechte Seite -> vorderer Rand -> Mitte
function Guide.path(cx: number, cy: number, cz: number, size: number): { Vector3 }
	local side = cx + size / 2 + Layout.IslandRim / 2
	local back = cz - size / 2 - 1.5 -- zwischen Baufeld und Inselschild
	local front = cz + size / 2 + 1
	local y = cy + 0.08
	return {
		Vector3.new(cx + 4, y, back),
		Vector3.new(side, y, back),
		Vector3.new(side, y, front),
		Vector3.new(cx + 3, y, front),
	}
end

-- Mittelpunkt der Wurfzone (hinter dem Katapult auf der Plattform)
function Guide.zone(cx: number, cy: number, cz: number, size: number): Vector3
	return Vector3.new(cx, cy + 0.08, cz + size / 2 + Layout.CatapultGap - 7)
end

-- Positionen und Richtungen der Pfeile entlang des Weges
function Guide.arrowSpots(points: { Vector3 }, spacing: number): { { pos: Vector3, dir: Vector3 } }
	local spots = {}
	local carry = spacing / 2
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local seg = b - a
		local len = seg.Magnitude
		if len > 1e-3 then
			local dir = seg / len
			local d = carry
			while d <= len do
				table.insert(spots, { pos = a + dir * d, dir = dir })
				d += spacing
			end
			carry = d - len
		end
	end
	return spots
end

local function clear()
	if folder then
		folder:Destroy()
	end
	folder = nil
	arrows = {}
	dashes = {}
	marker = nil
	signature = ""
end

local function build(island: Model)
	clear()
	local cx = island:GetAttribute("CX") :: number
	local cy = island:GetAttribute("CY") :: number
	local cz = island:GetAttribute("CZ") :: number
	local size = island:GetAttribute("Size") :: number
	local f = Instance.new("Folder")
	f.Name = "GuideArrows"
	local white = Color3.fromRGB(255, 255, 255)
	for _, spot in ipairs(Guide.arrowSpots(Guide.path(cx, cy, cz, size), Guide.Spacing)) do
		local frame = CFrame.lookAt(spot.pos, spot.pos + spot.dir)
		local arms = {}
		for _, side in ipairs({ -1, 1 }) do
			-- Pfeilspitze zeigt in Laufrichtung (-Z des Rahmens)
			local center = Vector3.new(0.55 * side, 0, -0.15)
			local dir = Vector3.new(1.1 * side, 0, 1.5)
			table.insert(
				arms,
				Util.part(f, {
					name = "Arrow",
					size = Vector3.new(0.65, 0.12, 1.9),
					cf = frame * CFrame.lookAt(center, center + dir),
					color = white,
					material = Enum.Material.Neon,
					transparency = 0.2,
					shadow = false,
				})
			)
		end
		table.insert(arrows, arms)
	end
	-- Gestrichelter Kreis der Wurfzone
	local zone = Guide.zone(cx, cy, cz, size)
	local radius = 3
	for i = 1, 14 do
		local a = i * math.pi * 2 / 14
		local at = zone + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
		local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
		table.insert(
			dashes,
			Util.part(f, {
				name = "ZoneDash",
				size = Vector3.new(0.35, 0.12, 0.9),
				cf = CFrame.lookAt(at, at + tangent),
				color = white,
				material = Enum.Material.Neon,
				transparency = 0.25,
				shadow = false,
			})
		)
	end
	local anchor = Util.part(f, {
		name = "ZoneMarker",
		size = Vector3.new(0.2, 0.2, 0.2),
		cf = CFrame.new(zone + Vector3.new(0, 5, 0)),
		transparency = 1,
		shadow = false,
	})
	local gui = Util.billboard(anchor, UDim2.fromOffset(200, 44), Vector3.new(0, 0, 0), 220)
	gui.Name = "ZoneLabel"
	Util.text(gui, "🏹 Hier werfen!", { color = white })
	marker = gui
	f.Parent = Workspace
	folder = f
	signature = string.format("%s|%.1f|%.1f|%.1f", island:GetFullName(), cx, cz, size)
end

local function wanted(): boolean
	local d = State.data
	if not d or not d.settings or d.settings.showHints == false then
		return false
	end
	return (d.stats.throws or 0) < Guide.MaxThrows and not Catapult.near
end

function Guide.refresh()
	if not State.loaded then
		return
	end
	local island = Catapult.islandOf(Players.LocalPlayer.UserId)
	if not island or island:GetAttribute("CX") == nil then
		clear()
		Guide.visible = false
		HUD.setGuideHint(nil)
		return
	end
	local sig = string.format(
		"%s|%.1f|%.1f|%.1f",
		island:GetFullName(),
		island:GetAttribute("CX") :: number,
		island:GetAttribute("CZ") :: number,
		island:GetAttribute("Size") :: number
	)
	if sig ~= signature or not (folder and folder.Parent) then
		build(island)
	end
	local show = wanted()
	Guide.visible = show
	for _, arms in ipairs(arrows) do
		for _, p in ipairs(arms) do
			p.Transparency = if show then p.Transparency else 1
		end
	end
	if marker then
		marker.Enabled = show
	end
	HUD.setGuideHint(if show then Guide.Hint else nil)
end

-- Lauflicht: Die Pfeile leuchten nacheinander in Laufrichtung auf
function Guide._tick(dt: number)
	clock += dt
	scan += dt
	if scan >= 0.5 then
		scan = 0
		Guide.refresh()
	end
	if not folder then
		return
	end
	if Guide.visible then
		for i, arms in ipairs(arrows) do
			local wave = (math.sin(clock * 4 - i * 0.7) + 1) / 2
			for _, p in ipairs(arms) do
				p.Transparency = 0.05 + 0.6 * (1 - wave)
			end
		end
	end
	local pulse = (math.sin(clock * 3) + 1) / 2
	for _, p in ipairs(dashes) do
		p.Transparency = if Guide.visible then 0.1 + 0.4 * pulse else 0.55 + 0.25 * pulse
	end
end

function Guide.init()
	State.watch({ "stats", "settings" }, Guide.refresh)
	RunService.Heartbeat:Connect(Guide._tick)
end

return Guide
