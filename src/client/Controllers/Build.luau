--!strict
-- Baumodus: Gebäude und Deko mit einer Vorschau (Geist) auf dem Inselraster platzieren, drehen,
-- verschieben und entfernen – auf der eigenen Insel oder auf Inseln von Freunden mit Baurecht.
-- Bedienung: Maus (zeigen + klicken), Touch (tippen, dann ✔), Gamepad/Tastatur über die
-- Werkzeugleiste (Pfeile, Drehen, Bestätigen). Der Server prüft jede Platzierung (Grid.canPlace).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buildings = require(Shared.Config.Buildings)
local GameConfig = require(Shared.Config.GameConfig)
local Grid = require(Shared.Logic.Grid)
local BuildingModels = require(Shared.Visual.BuildingModels)
local DecorationModels = require(Shared.Visual.DecorationModels)
local Util = require(Shared.Visual.Util)

local Client = script.Parent.Parent
local State = require(Client.Core.State)
local Net = require(Client.Core.Net)
local Sound = require(Client.Core.Sound)
local Signal = require(Client.Core.Signal)
local Theme = require(Client.UI.Theme)
local Kit = require(Client.UI.Kit)
local Root = require(Client.UI.Root)
local Notify = require(Client.UI.Notify)
local Catapult = require(script.Parent.Catapult)

local C = Theme.Colors
local LocalPlayer = Players.LocalPlayer

local Build = {}

-- mode: nil | "place" | "edit"
Build.mode = nil :: string?
Build.changed = Signal.new()

type Session = {
	ownerId: number,
	island: any, -- { items, expansion, decorations }
	model: Model,
	kind: string?,
	id: string?,
	itemId: string?, -- beim Verschieben
	x: number,
	z: number,
	r: number,
	valid: boolean,
	reason: string?,
	selected: string?, -- Bearbeiten: ausgewähltes Objekt
}

local ISLAND_MARGIN = 14 -- Rand um das Baufeld, der noch zur Insel zählt
local session: Session? = nil
local ghost: Model? = nil
local highlight: SelectionBox? = nil
local toolbar: Frame? = nil
local refs: { [string]: any } = {}

------------------------------------------------------------------------------------------
-- Insel bestimmen
------------------------------------------------------------------------------------------
local function islands(): { Model }
	local folder = Workspace:FindFirstChild("Islands")
	local list = {}
	if folder then
		for _, m in ipairs(folder:GetChildren()) do
			if m:IsA("Model") then
				table.insert(list, m)
			end
		end
	end
	return list
end

local function islandModelOf(userId: number): Model?
	for _, m in ipairs(islands()) do
		if m:GetAttribute("OwnerUserId") == userId then
			return m
		end
	end
	return nil
end

-- Insel, auf der der Spieler gerade steht (oder nil)
function Build.islandAtPlayer(): Model?
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local p = root.CFrame.Position
	for _, m in ipairs(islands()) do
		local cx, cz, size = m:GetAttribute("CX"), m:GetAttribute("CZ"), m:GetAttribute("Size")
		if type(cx) == "number" and type(cz) == "number" and type(size) == "number" then
			local half = size / 2 + ISLAND_MARGIN
			if math.abs(p.X - cx) <= half and math.abs(p.Z - cz) <= half then
				return m
			end
		end
	end
	return nil
end

-- Inseldaten: eigene aus dem Profil, fremde vom Server (prüft Baurecht)
local function islandData(ownerId: number): any
	if ownerId == LocalPlayer.UserId then
		-- Kopie, damit vorläufige Einträge den Profilspiegel nicht verändern
		local d = State.data
		return { items = table.clone(d.island.items), expansion = d.island.expansion, decorations = d.decorations }
	end
	local ok, data = Net.call("FriendIsland", ownerId)
	if ok and type(data) == "table" then
		return data
	end
	return nil
end

local function ownerArg(s: Session): number?
	return if s.ownerId == LocalPlayer.UserId then nil else s.ownerId
end

------------------------------------------------------------------------------------------
-- Raster <-> Welt
------------------------------------------------------------------------------------------
local function center(model: Model): Vector3
	return Vector3.new(
		model:GetAttribute("CX") :: number,
		model:GetAttribute("CY") :: number,
		model:GetAttribute("CZ") :: number
	)
end

function Build.cellToWorld(s: Session, x: number, z: number, size: number): CFrame
	local c = center(s.model)
	local lx, lz = Grid.toLocal(x, z, size, s.island.expansion)
	return CFrame.new(c.X + lx, c.Y, c.Z + lz) * CFrame.Angles(0, s.r * math.pi / 2, 0)
end

function Build.worldToCell(s: Session, point: Vector3, size: number): (number, number)
	local c = center(s.model)
	return Grid.fromLocal(point.X - c.X, point.Z - c.Z, size, s.island.expansion)
end

-- Bildschirmpunkt -> Punkt auf der Inseloberfläche
function Build.screenToIsland(s: Session, screen: Vector2): Vector3?
	local cam = Workspace.CurrentCamera
	if not cam then
		return nil
	end
	local origin: Vector3, dir: Vector3
	local ok, ray = pcall(function()
		return cam:ViewportPointToRay(screen.X, screen.Y)
	end)
	if ok and ray then
		origin, dir = ray.Origin, ray.Direction
	else
		local vp = Kit.read(cam, "ViewportSize", Vector2.new(1280, 720))
		local tanY = math.tan(math.rad(cam.FieldOfView) / 2)
		local nx = (screen.X / vp.X) * 2 - 1
		local ny = 1 - (screen.Y / vp.Y) * 2
		local localDir = Vector3.new(nx * tanY * vp.X / vp.Y, ny * tanY, -1).Unit
		origin, dir = cam.CFrame.Position, cam.CFrame:VectorToWorldSpace(localDir)
	end
	local y = center(s.model).Y
	if math.abs(dir.Y) < 1e-4 then
		return nil
	end
	local t = (y - origin.Y) / dir.Y
	if t <= 0 then
		return nil
	end
	return origin + dir * t
end

local function sizeOf(s: Session): number
	return (s.kind and s.id and Grid.itemSize(s.kind, s.id)) or 1
end

local function itemAt(s: Session, cx: number, cz: number): string?
	for itemId, item in pairs(s.island.items) do
		local size = Grid.itemSize(item.kind, item.id) or 1
		if cx >= item.x and cx < item.x + size and cz >= item.z and cz < item.z + size then
			return itemId
		end
	end
	return nil
end

------------------------------------------------------------------------------------------
-- Vorschau
------------------------------------------------------------------------------------------
local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
end

local function clearHighlight()
	if highlight then
		highlight:Destroy()
		highlight = nil
	end
end

local function buildGhost(s: Session)
	clearGhost()
	if not s.kind or not s.id then
		return
	end
	local m: Model
	if s.kind == "building" then
		local level = 1
		if s.itemId and s.island.items[s.itemId] then
			level = s.island.items[s.itemId].level or 1
		end
		m = BuildingModels.build(s.id, level, GameConfig.CellSize)
	else
		m = DecorationModels.build(s.id, GameConfig.CellSize)
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	m.Name = "BuildGhost"
	Util.ghost(m, C.green, 0.45)
	m.Parent = Workspace
	ghost = m
end

local function updateGhost()
	local s = session
	if not s then
		return
	end
	if Build.mode == "place" then
		local size = sizeOf(s)
		local ok, reason = Grid.canPlace(s.island, s.kind :: string, s.id :: string, s.x, s.z, s.itemId)
		s.valid = ok
		s.reason = reason
		if ghost then
			ghost:PivotTo(Build.cellToWorld(s, s.x, s.z, size))
			local color = if ok then C.green else C.red
			for _, d in ipairs(ghost:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Color = color
				end
			end
		end
	end
	if refs.status then
		local text
		if Build.mode == "place" then
			text = if s.valid
				then "✔ Freier Platz – bestätigen zum Bauen"
				else "✖ " .. tostring(s.reason or "Hier nicht möglich")
		elseif s.selected then
			local item = s.island.items[s.selected]
			text = "Ausgewählt: " .. (if item then Build.nameOf(item.kind, item.id) else "?")
		else
			text = "Klicke oder tippe auf ein Objekt deiner Insel"
		end
		refs.status.Text = text
	end
	if refs.confirm then
		Kit.setEnabled(refs.confirm, Build.mode == "place" and s.valid)
	end
	if refs.move then
		refs.move.Visible = Build.mode == "edit" and s.selected ~= nil
	end
	if refs.remove then
		local item = s.selected and s.island.items[s.selected]
		refs.remove.Visible = Build.mode == "edit" and item ~= nil and item.kind == "decoration"
	end
	for _, key in ipairs({ "left", "right", "up", "down", "rotate", "confirm" }) do
		if refs[key] then
			refs[key].Visible = Build.mode == "place"
		end
	end
	Build.changed:Fire()
end

function Build.nameOf(kind: string, id: string): string
	if kind == "building" then
		local b = Buildings.ById[id]
		return if b then b.name else id
	end
	local d = Buildings.DecorationById[id]
	return if d then d.name else id
end

------------------------------------------------------------------------------------------
-- Werkzeugleiste
------------------------------------------------------------------------------------------
local function ensureToolbar()
	if toolbar and toolbar.Parent then
		return
	end
	local layer = Root.layer("HUD")
	local bar = Kit.frame(layer, {
		name = "BuildBar",
		size = UDim2.fromOffset(760, 132),
		pos = UDim2.new(0.5, 0, 1, -16),
		anchor = Vector2.new(0.5, 1),
		color = C.panel,
		radius = 18,
		stroke = true,
		strokeThickness = 4,
	})
	refs.status = Kit.label(bar, "", {
		name = "Status",
		size = UDim2.new(1, -20, 0, 30),
		pos = UDim2.fromOffset(10, 6),
		textSize = 18,
	})
	local row = Kit.frame(bar, { name = "Row", size = UDim2.new(1, -20, 0, 76), pos = UDim2.fromOffset(10, 44) })
	Kit.list(row, "x", 8, Enum.HorizontalAlignment.Center)
	local function tool(key: string, text: string, color: Color3, order: number, fn: () -> (), width: number?)
		local b = Kit.button(row, text, {
			name = key,
			size = UDim2.fromOffset(width or 64, 64),
			color = color,
			textSize = 26,
			order = order,
			onClick = fn,
		})
		refs[key] = b
		return b
	end
	tool("left", "◀", C.blue, 1, function()
		Build.nudge(-1, 0)
	end)
	tool("up", "▲", C.blue, 2, function()
		Build.nudge(0, -1)
	end)
	tool("down", "▼", C.blue, 3, function()
		Build.nudge(0, 1)
	end)
	tool("right", "▶", C.blue, 4, function()
		Build.nudge(1, 0)
	end)
	tool("rotate", "⟳", C.purple, 5, function()
		Build.rotate()
	end)
	tool("confirm", "✔ Bauen", C.green, 6, function()
		Build.confirm()
	end, 140)
	tool("move", "↔ Verschieben", C.orange, 7, function()
		Build.moveSelected()
	end, 170)
	tool("remove", "🗑 Entfernen", C.red, 8, function()
		Build.removeSelected()
	end, 150)
	tool("cancel", "✖", C.gray, 9, function()
		Build.stop()
	end)
	toolbar = bar
end

local function showToolbar(visible: boolean)
	if visible then
		ensureToolbar()
	end
	if toolbar then
		toolbar.Visible = visible
	end
end

------------------------------------------------------------------------------------------
-- Ablauf
------------------------------------------------------------------------------------------
local function begin(ownerId: number): Session?
	local model = islandModelOf(ownerId)
	if not model then
		Notify.toast("Insel nicht gefunden", "error")
		return nil
	end
	local data = islandData(ownerId)
	if not data then
		return nil
	end
	local s: Session = {
		ownerId = ownerId,
		island = data,
		model = model,
		x = 0,
		z = 0,
		r = 0,
		valid = false,
	}
	return s
end

-- Platzieren eines neuen Objekts (kind "building"/"decoration") oder Verschieben (itemId)
function Build.start(kind: string, id: string, itemId: string?, ownerId: number?)
	Build.stop()
	local s = begin(ownerId or LocalPlayer.UserId)
	if not s then
		return
	end
	if kind == "building" and s.ownerId ~= LocalPlayer.UserId and not itemId then
		Notify.toast("Gebäude kann nur der Inselbesitzer kaufen", "warning")
		return
	end
	s.kind = kind
	s.id = id
	s.itemId = itemId
	if itemId and s.island.items[itemId] then
		local item = s.island.items[itemId]
		s.x, s.z, s.r = item.x, item.z, item.r or 0
	else
		local fx, fz = Grid.findFree(s.island, kind, id)
		s.x, s.z = fx or 0, fz or 0
	end
	session = s
	Build.mode = "place"
	Catapult.blocked = true
	buildGhost(s)
	showToolbar(true)
	if refs.confirm then
		refs.confirm.Text = if itemId then "✔ Hierhin" else "✔ Bauen"
	end
	updateGhost()
end

-- Bearbeiten: Objekte der Insel, auf der man steht, auswählen
function Build.edit(ownerId: number?)
	Build.stop()
	local target = ownerId
	if not target then
		local here = Build.islandAtPlayer()
		target = if here then here:GetAttribute("OwnerUserId") :: number else LocalPlayer.UserId
	end
	local s = begin(target :: number)
	if not s then
		return
	end
	session = s
	Build.mode = "edit"
	Catapult.blocked = true
	showToolbar(true)
	updateGhost()
end

function Build.toggleEdit()
	if Build.mode then
		Build.stop()
	else
		Build.edit(nil)
	end
end

function Build.stop()
	clearGhost()
	clearHighlight()
	session = nil
	Build.mode = nil
	Catapult.blocked = false
	showToolbar(false)
	Build.changed:Fire()
end

function Build.session(): Session?
	return session
end

function Build.moveTo(x: number, z: number)
	local s = session
	if not s or Build.mode ~= "place" then
		return
	end
	local n = Grid.cells(s.island.expansion)
	local size = sizeOf(s)
	s.x = math.clamp(math.floor(x), 0, math.max(0, n - size))
	s.z = math.clamp(math.floor(z), 0, math.max(0, n - size))
	updateGhost()
end

function Build.nudge(dx: number, dz: number)
	local s = session
	if s then
		Build.moveTo(s.x + dx, s.z + dz)
	end
end

function Build.rotate()
	local s = session
	if s and Build.mode == "place" then
		s.r = (s.r + 1) % 4
		updateGhost()
	end
end

function Build.select(itemId: string?)
	local s = session
	if not s or Build.mode ~= "edit" then
		return
	end
	clearHighlight()
	s.selected = itemId
	if itemId then
		local items = s.model:FindFirstChild("Items")
		local m = items and items:FindFirstChild(itemId)
		if m then
			local box = Instance.new("SelectionBox")
			box.Adornee = m
			box.Color3 = C.yellow
			box.LineThickness = 0.15
			box.Parent = m
			highlight = box
		end
	end
	updateGhost()
end

-- Zeiger (Maus/Touch) auf Bildschirmposition
function Build.pointAt(screen: Vector2)
	local s = session
	if not s then
		return
	end
	local point = Build.screenToIsland(s, screen)
	if not point then
		return
	end
	if Build.mode == "place" then
		local x, z = Build.worldToCell(s, point, sizeOf(s))
		if x ~= s.x or z ~= s.z then
			Build.moveTo(x, z)
		end
	end
end

function Build.clickAt(screen: Vector2)
	local s = session
	if not s then
		return
	end
	if Build.mode == "place" then
		Build.pointAt(screen)
		Build.confirm()
	elseif Build.mode == "edit" then
		local point = Build.screenToIsland(s, screen)
		if point then
			local cx, cz = Build.worldToCell(s, point, 1)
			Build.select(itemAt(s, cx, cz))
		end
	end
end

local function refreshIsland(s: Session)
	local data = islandData(s.ownerId)
	if data then
		s.island = data
	end
end

function Build.confirm()
	local s = session
	if not s or Build.mode ~= "place" then
		return
	end
	updateGhost()
	if not s.valid then
		Notify.toast(s.reason or "Hier kann nicht gebaut werden", "error")
		return
	end
	local ok, data
	if s.itemId then
		ok = Net.callOnce("MoveItem", s.itemId, s.x, s.z, s.r, ownerArg(s))
	elseif s.kind == "building" then
		ok, data = Net.callOnce("BuyBuilding", s.id, s.x, s.z, s.r)
		if ok then
			Notify.toast("🏗️ " .. Build.nameOf("building", s.id :: string) .. " gebaut!", "success")
		end
	else
		ok, data = Net.callOnce("PlaceDecoration", s.id, s.x, s.z, s.r, ownerArg(s))
	end
	if not ok then
		return
	end
	Sound.play("build")
	if s.kind == "decoration" and not s.itemId and type(data) == "table" and (data.left or 0) > 0 then
		-- Weitere Exemplare derselben Deko direkt platzieren: Platz vorläufig belegen, bis der
		-- Daten-Patch des Servers eintrifft
		s.island.items[data.itemId or "_pending"] =
			{ kind = "decoration", id = s.id, x = s.x, z = s.z, r = s.r, level = 1 }
		local fx, fz = Grid.findFree(s.island, "decoration", s.id :: string)
		if fx and fz then
			s.x, s.z = fx, fz
			updateGhost()
			return
		end
	end
	Build.stop()
end

function Build.moveSelected()
	local s = session
	if not s or not s.selected then
		return
	end
	local item = s.island.items[s.selected]
	if item then
		Build.start(item.kind, item.id, s.selected, s.ownerId)
	end
end

function Build.removeSelected()
	local s = session
	if not s or not s.selected then
		return
	end
	local itemId = s.selected :: string
	local item = s.island.items[itemId]
	if not item or item.kind ~= "decoration" then
		return
	end
	Notify.confirm("Deko einlagern?", "Die Deko kommt zurück in dein Inventar.", "Einlagern", function()
		if Net.callOnce("RemoveItem", itemId, ownerArg(s)) then
			Sound.play("build", { pitch = 0.8 })
			refreshIsland(s)
			Build.select(nil)
		end
	end, C.red)
end

------------------------------------------------------------------------------------------
-- Eingaben
------------------------------------------------------------------------------------------
local function onInputBegan(input: InputObject, processed: boolean)
	if not Build.mode then
		return
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.R or key == Enum.KeyCode.ButtonY then
		Build.rotate()
	elseif key == Enum.KeyCode.Escape or key == Enum.KeyCode.ButtonB then
		Build.stop()
	elseif (key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA) and Build.mode == "place" and not processed then
		Build.confirm()
	elseif not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
		Build.clickAt(Vector2.new(input.Position.X, input.Position.Y))
	end
end

local function onInputChanged(input: InputObject, processed: boolean)
	if Build.mode == "place" and not processed and input.UserInputType == Enum.UserInputType.MouseMovement then
		Build.pointAt(UserInputService:GetMouseLocation())
	end
end

function Build.init()
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputChanged:Connect(onInputChanged)
	UserInputService.TouchTap:Connect(function(positions: { Vector2 }, processed: boolean)
		if processed or not Build.mode or #positions == 0 then
			return
		end
		local p = positions[1]
		if Build.mode == "place" then
			Build.pointAt(Vector2.new(p.X, p.Y))
		else
			Build.clickAt(Vector2.new(p.X, p.Y))
		end
	end)
	-- Eigene Insel geändert (Bau, Ausbau, Kauf): Daten des laufenden Baumodus nachziehen
	State.watch({ "island", "decorations" }, function()
		local s = session
		if s and s.ownerId == LocalPlayer.UserId then
			local d = State.data
			s.island =
				{ items = table.clone(d.island.items), expansion = d.island.expansion, decorations = d.decorations }
			updateGhost()
		end
	end)
end

return Build
