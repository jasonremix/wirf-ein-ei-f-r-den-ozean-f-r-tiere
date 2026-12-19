--!strict
-- Tierinventar: Sortieren, Seiten, Ausrüsten (Wurfkraft), Sperren, Entwickeln (5 gleiche → nächste
-- Stufe), auf Stationen setzen (Einkommen), Löschen (einzeln/mehrfach) und Auto-Löschen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Animals = require(Shared.Config.Animals)
local Rarities = require(Shared.Config.Rarities)
local Progression = require(Shared.Config.Progression)
local GameConfig = require(Shared.Config.GameConfig)
local Format = require(Shared.Logic.Format)
local Formulas = require(Shared.Logic.Formulas)
local Stats = require(Shared.Logic.Stats)
local AnimalModels = require(Shared.Visual.AnimalModels)

local UI = script.Parent.Parent
local Theme = require(UI.Theme)
local Kit = require(UI.Kit)
local Notify = require(UI.Notify)
local Core = UI.Parent.Core
local State = require(Core.State)
local Net = require(Core.Net)

local C = Theme.Colors
local PER_PAGE = 15 -- 5 × 3 Karten passen ins Raster

local PetsPanel = {}

local SORTS = {
	{ id = "rarity", label = "Seltenheit" },
	{ id = "income", label = "Einkommen" },
	{ id = "power", label = "Wurfkraft" },
	{ id = "new", label = "Neueste" },
}

local EVO_BADGE = { [1] = "⭐", [2] = "💎", [3] = "🌈" }

local function rarityOf(pet: any): any
	local a = Animals.ById[pet.id]
	return Rarities.ById[a and a.rarity or "common"]
end

-- Sortierte Liste {uid, pet}
function PetsPanel.sorted(pets: { [string]: any }, sortId: string): { { uid: string, pet: any } }
	local list = {}
	for uid, pet in pairs(pets) do
		if Animals.ById[pet.id] then
			table.insert(list, { uid = uid, pet = pet })
		end
	end
	local function key(e: any): number
		local a = Animals.ById[e.pet.id]
		local evo = e.pet.evo or 0
		if sortId == "income" then
			return Formulas.petIncome(a.income, evo, 1)
		elseif sortId == "power" then
			return Formulas.petPower(a.power, evo)
		elseif sortId == "new" then
			return e.pet.t or 0
		end
		return rarityOf(e.pet).order * 10 + evo
	end
	table.sort(list, function(x, y)
		local kx, ky = key(x), key(y)
		if kx == ky then
			return x.uid < y.uid
		end
		return kx > ky
	end)
	return list
end

-- Anzahl gleicher, nicht gesperrter Tiere (für die Entwicklung)
function PetsPanel.sameCount(pets: { [string]: any }, uid: string): number
	local pet = pets[uid]
	if not pet then
		return 0
	end
	local n = 1
	for other, p in pairs(pets) do
		if other ~= uid and p.id == pet.id and (p.evo or 0) == (pet.evo or 0) and not p.locked then
			n += 1
		end
	end
	return n
end

local function stations(): { { id: string, item: any } }
	local list = {}
	for id, item in pairs(State.data.island.items) do
		if item.kind == "building" and item.id == "station" then
			table.insert(list, { id = id, item = item })
		end
	end
	table.sort(list, function(a, b)
		return (a.item.level or 1) > (b.item.level or 1)
	end)
	return list
end

local function choosePlacement(uid: string)
	local list = stations()
	if #list == 0 then
		Notify.toast("Baue zuerst eine Tierstation auf deiner Insel (Insel-Menü)", "warning")
		return
	end
	local occupants = Stats.stationOccupants(State.data)
	local close: () -> ()
	close = Notify.popup({
		title = "Station wählen",
		icon = "🏠",
		color = C.teal,
		width = 520,
		height = 460,
		buttons = { { text = "Abbrechen", color = C.gray } },
		build = function(body)
			local s = Kit.scroll(body, { size = UDim2.fromScale(1, 1), z = body.ZIndex + 1 })
			Kit.list(s, "y", 6)
			for i, st in ipairs(list) do
				local occ = occupants[st.id]
				local occPet = occ and State.data.pets[occ]
				local occName = occPet and Animals.ById[occPet.id] and Animals.ById[occPet.id].name or "leer"
				local b = Kit.button(s, string.format("Station Lv. %d  –  %s", st.item.level or 1, occName), {
					size = UDim2.new(1, -12, 0, 46),
					color = if occ then C.orange else C.green,
					textSize = 17,
					order = i,
					z = body.ZIndex + 2,
					onClick = function()
						if Net.callOnce("PlacePet", uid, st.id) then
							Notify.toast("🏠 Tier platziert – es verdient jetzt Münzen!", "success")
							close()
						end
					end,
				})
				b.Name = "Station_" .. st.id
			end
		end,
	})
end

local function autoDeletePopup()
	Notify.popup({
		title = "Auto-Löschen",
		icon = "♻️",
		color = C.purple,
		width = 520,
		height = 480,
		text = nil,
		buttons = { { text = "Fertig", color = C.green } },
		build = function(body)
			Kit.label(body, "Geschlüpfte Tiere dieser Seltenheiten werden sofort gegen Münzen getauscht:", {
				size = UDim2.new(1, 0, 0, 44),
				textSize = 16,
				font = Theme.FontBody,
				z = body.ZIndex + 1,
			})
			local s = Kit.scroll(body, {
				size = UDim2.new(1, 0, 1, -50),
				pos = UDim2.fromOffset(0, 50),
				z = body.ZIndex + 1,
			})
			Kit.list(s, "y", 4)
			for i, r in ipairs(Rarities.List) do
				if r.order <= 5 then
					local row = Kit.toggle(s, r.name, State.data.autoDelete[r.id] == true, function(v)
						Net.spawn("SetAutoDelete", nil, r.id, v)
					end, i)
					row.Name = "Auto_" .. r.id
					local lbl = row:FindFirstChildOfClass("TextLabel")
					if lbl then
						lbl.TextColor3 = Theme.darken(Theme.hex(r.color), 0.3)
						lbl.ZIndex = body.ZIndex + 2
					end
					for _, d in ipairs(row:GetDescendants()) do
						if d:IsA("GuiObject") then
							d.ZIndex = body.ZIndex + 2
						end
					end
				end
			end
		end,
	})
end

-- Dialog an einer Tierstation (über den Inselprompt): Tier einsetzen, tauschen oder entfernen
function PetsPanel.stationDialog(stationId: string)
	local item = State.data.island.items[stationId]
	if not item then
		return
	end
	local occupants = Stats.stationOccupants(State.data)
	local occUid = occupants[stationId]
	local candidates = {}
	for uid, pet in pairs(State.data.pets) do
		local a = Animals.ById[pet.id]
		if a and not pet.station then
			table.insert(
				candidates,
				{ uid = uid, pet = pet, income = Formulas.petIncome(a.income, pet.evo or 0, item.level or 1) }
			)
		end
	end
	table.sort(candidates, function(x, y)
		if x.income ~= y.income then
			return x.income > y.income
		end
		return x.uid < y.uid
	end)
	local close: () -> ()
	local buttons = { { text = "Schließen", color = C.gray } }
	if occUid then
		table.insert(buttons, 1, {
			text = "Tier entfernen",
			color = C.red,
			onClick = function()
				Net.callOnce("UnplacePet", occUid)
			end,
		})
	end
	close = Notify.popup({
		title = "Tierstation Lv. " .. (item.level or 1),
		icon = "🏠",
		color = C.teal,
		width = 560,
		height = 500,
		buttons = buttons,
		build = function(body)
			local occPet = occUid and State.data.pets[occUid]
			local occAnimal = occPet and Animals.ById[occPet.id]
			Kit.label(
				body,
				if occAnimal
					then "Hier wohnt: " .. occAnimal.name .. " – wähle ein Tier zum Tauschen"
					else "Wähle ein Tier für diese Station",
				{ size = UDim2.new(1, 0, 0, 28), textSize = 17, z = body.ZIndex + 1 }
			)
			local s =
				Kit.scroll(body, { size = UDim2.new(1, 0, 1, -34), pos = UDim2.fromOffset(0, 34), z = body.ZIndex + 1 })
			Kit.list(s, "y", 6)
			if #candidates == 0 then
				Kit.label(s, "Keine freien Tiere – schlüpfe neue durch Würfe!", {
					size = UDim2.new(1, -12, 0, 40),
					textSize = 16,
					z = body.ZIndex + 2,
				})
			end
			for i, c in ipairs(candidates) do
				if i > 30 then
					break
				end
				local a = Animals.ById[c.pet.id]
				local r = Rarities.ById[a.rarity]
				local b = Kit.button(
					s,
					string.format(
						"%s%s  •  %s/s",
						a.name,
						if (c.pet.evo or 0) > 0 then " ★" .. c.pet.evo else "",
						Format.number(c.income)
					),
					{
						name = "Pick_" .. c.uid,
						size = UDim2.new(1, -12, 0, 44),
						color = Theme.hex(r.color),
						textColor = C.ink,
						textSize = 16,
						order = i,
						z = body.ZIndex + 2,
						onClick = function()
							if Net.callOnce("PlacePet", c.uid, stationId) then
								Notify.toast("🏠 " .. a.name .. " wohnt jetzt in der Station!", "success")
								close()
							end
						end,
					}
				)
				b.TextStrokeTransparency = 0.6
			end
		end,
	})
end

function PetsPanel.def()
	return {
		id = "pets",
		title = "Tiere",
		icon = "🐾",
		color = C.green,
		size = Vector2.new(980, 580),
		build = function(body: Frame)
			local sortIndex = 1
			local page = 1
			local selected: string? = nil
			local multi = false
			local marked: { [string]: boolean } = {}
			local refresh: (any?) -> ()

			-- Kopfzeile
			local top = Kit.frame(body, { name = "Top", size = UDim2.new(1, 0, 0, 44) })
			local counts = Kit.label(top, "", {
				name = "Counts",
				size = UDim2.fromOffset(260, 44),
				align = "left",
				textSize = 18,
			})
			local actions = Kit.frame(top, {
				size = UDim2.new(1, -270, 1, 0),
				pos = UDim2.new(1, 0, 0, 0),
				anchor = Vector2.new(1, 0),
			})
			Kit.list(actions, "x", 6, Enum.HorizontalAlignment.Right)
			local function action(text: string, color: Color3, order: number, fn: () -> ()): TextButton
				return Kit.button(actions, text, {
					size = UDim2.fromOffset(if #text > 14 then 150 else 116, 40),
					color = color,
					textSize = 15,
					order = order,
					onClick = fn,
				})
			end
			action("⭐ Beste", C.yellow, 1, function()
				Net.callOnce("EquipBest")
			end).Name = "EquipBest"
			action("↩ Ablegen", C.gray, 2, function()
				Net.callOnce("UnequipAll")
			end).Name = "UnequipAll"
			action("🏠 Füllen", C.teal, 3, function()
				local ok, data = Net.callOnce("FillStations")
				if ok and data then
					Notify.toast(string.format("🏠 %d Tiere platziert", data.placed or 0), "success")
				end
			end).Name =
				"Fill"
			local multiButton = action("🗑️ Auswahl", C.red, 4, function()
				multi = not multi
				table.clear(marked)
				refresh(nil)
			end)
			multiButton.Name = "Multi"
			action("♻️ Auto", C.purple, 5, autoDeletePopup).Name = "AutoDelete"
			local sortButton = action("", C.blue, 6, function()
				sortIndex = (sortIndex % #SORTS) + 1
				page = 1
				refresh(nil)
			end)
			sortButton.Name = "Sort"

			local grid = Kit.frame(body, {
				name = "Grid",
				size = UDim2.new(1, -340, 1, -104),
				pos = UDim2.fromOffset(0, 52),
			})
			Kit.grid(grid, Vector2.new(112, 122), 8)
			local pager = Kit.frame(body, {
				name = "Pager",
				size = UDim2.new(1, -340, 0, 44),
				pos = UDim2.new(0, 0, 1, -44),
			})
			Kit.list(pager, "x", 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
			Kit.button(pager, "◀", {
				name = "Prev",
				size = UDim2.fromOffset(56, 40),
				color = C.blue,
				order = 1,
				onClick = function()
					page = math.max(1, page - 1)
					refresh(nil)
				end,
			})
			local pageLabel = Kit.label(pager, "1 / 1", { size = UDim2.fromOffset(110, 40), textSize = 18, order = 2 })
			Kit.button(pager, "▶", {
				name = "Next",
				size = UDim2.fromOffset(56, 40),
				color = C.blue,
				order = 3,
				onClick = function()
					page += 1
					refresh(nil)
				end,
			})
			local deleteMarked = Kit.button(pager, "Ausgewählte löschen", {
				name = "DeleteMarked",
				size = UDim2.fromOffset(220, 40),
				color = C.red,
				textSize = 16,
				order = 4,
				onClick = function()
					local uids = {}
					for uid in pairs(marked) do
						table.insert(uids, uid)
					end
					if #uids == 0 then
						return
					end
					Notify.confirm(
						"Tiere löschen?",
						string.format(
							"%d Tiere werden gegen Münzen getauscht. Das kann nicht rückgängig gemacht werden.",
							#uids
						),
						"Löschen",
						function()
							local ok, data = Net.callOnce("DeletePets", uids)
							if ok and data then
								Notify.toast(
									string.format(
										"🗑️ %d Tiere gelöscht (+%s 🪙)",
										data.removed,
										Format.number(data.refund)
									),
									"success"
								)
								table.clear(marked)
							end
						end,
						C.red
					)
				end,
			})

			local detail = Kit.card(body, {
				name = "Detail",
				size = UDim2.new(0, 330, 1, -52),
				pos = UDim2.new(1, 0, 0, 52),
				anchor = Vector2.new(1, 0),
			})

			local function showDetail()
				Kit.clear(detail)
				local pet = selected and State.data.pets[selected]
				if not pet then
					Kit.label(detail, "Wähle ein Tier aus", {
						size = UDim2.fromScale(1, 1),
						textSize = 20,
						color = C.inkSoft,
					})
					return
				end
				local uid = selected :: string
				local a = Animals.ById[pet.id]
				local r = Rarities.ById[a.rarity]
				local evo = pet.evo or 0
				local evoDef = Progression.Evolution[evo + 1]
				local vf =
					Kit.viewport(detail, nil, { size = UDim2.new(1, -20, 0, 128), pos = UDim2.fromOffset(10, 6) })
				Kit.setViewportModel(vf, AnimalModels.build(pet.id, evo), 205)
				Kit.label(detail, a.name, {
					name = "Name",
					size = UDim2.new(1, -16, 0, 30),
					pos = UDim2.fromOffset(8, 136),
					textSize = 24,
					scaled = true,
					color = Theme.hex(r.color),
					stroke = true,
				})
				Kit.label(detail, r.name .. "  •  " .. evoDef.name, {
					size = UDim2.new(1, -16, 0, 20),
					pos = UDim2.fromOffset(8, 166),
					textSize = 16,
					color = C.inkSoft,
				})
				local income = Formulas.petIncome(a.income, evo, 1)
					* Stats.incomeMultiplier(State.data, State.statsCtx())
				local status = if pet.station
					then "🏠 Auf einer Station"
					elseif pet.equipped then "⚔️ Ausgerüstet"
					else "🎒 Im Inventar"
				Kit.label(
					detail,
					string.format(
						"💰 %s/s auf Station\n💪 +%s %% Wurfmünzen\n%s%s",
						Format.number(income),
						Format.number(Formulas.petPower(a.power, evo)),
						status,
						if pet.locked then "  🔒" else ""
					),
					{
						name = "Stats",
						size = UDim2.new(1, -16, 0, 72),
						pos = UDim2.fromOffset(8, 188),
						textSize = 16,
						font = Theme.FontBody,
						align = "left",
					}
				)
				local buttons = Kit.frame(detail, {
					size = UDim2.new(1, -16, 0, 148),
					pos = UDim2.new(0, 8, 1, -154),
				})
				Kit.grid(buttons, Vector2.new(152, 44), 8)
				local function btn(name: string, text: string, color: Color3, order: number, fn: () -> ()): TextButton
					local b = Kit.button(buttons, text, { color = color, textSize = 15, order = order, onClick = fn })
					b.Name = name
					return b
				end
				if pet.equipped then
					btn("Unequip", "↩ Ablegen", C.gray, 1, function()
						Net.callOnce("UnequipPet", uid)
					end)
				else
					btn("Equip", "⚔️ Ausrüsten", C.green, 1, function()
						Net.callOnce("EquipPet", uid)
					end)
				end
				btn("Lock", if pet.locked then "🔓 Entsperren" else "🔒 Sperren", C.yellow, 2, function()
					Net.callOnce("LockPet", uid, not pet.locked)
				end)
				local same = PetsPanel.sameCount(State.data.pets, uid)
				local evolve = btn(
					"Evolve",
					if evo >= Progression.MaxEvo
						then "Max. Stufe"
						else string.format(
							"⬆️ Entwickeln %d/%d",
							math.min(same, GameConfig.Pets.EvolveCount),
							GameConfig.Pets.EvolveCount
						),
					C.purple,
					3,
					function()
						local ok, data = Net.callOnce("EvolvePet", uid)
						if ok and data then
							Notify.bigReveal(pet.id, data.evo, "wurde entwickelt!")
						end
					end
				)
				Kit.setEnabled(evolve, evo < Progression.MaxEvo and same >= GameConfig.Pets.EvolveCount)
				if pet.station then
					btn("Unplace", "🏠 Abholen", C.teal, 4, function()
						Net.callOnce("UnplacePet", uid)
					end)
				else
					btn("Place", "🏠 Platzieren", C.teal, 4, function()
						choosePlacement(uid)
					end)
				end
				local del = btn("Delete", "🗑️ Löschen", C.red, 5, function()
					local refund = Formulas.petIncome(a.income, evo, 1) * 20
					Notify.confirm(
						"Tier löschen?",
						string.format("%s wird gegen %s 🪙 getauscht.", a.name, Format.number(refund)),
						"Löschen",
						function()
							if Net.callOnce("DeletePets", { uid }) then
								selected = nil
							end
						end,
						C.red
					)
				end)
				Kit.setEnabled(del, not pet.locked)
			end

			local function card(uid: string, pet: any, order: number)
				local a = Animals.ById[pet.id]
				local r = Rarities.ById[a.rarity]
				local rc = Theme.hex(r.color)
				local isMarked = marked[uid] == true
				local b = Kit.new("TextButton", {
					Name = "Pet_" .. uid,
					Text = "",
					AutoButtonColor = false,
					BackgroundColor3 = Theme.lighten(rc, 0.72),
					LayoutOrder = order,
				}, grid)
				Kit.corner(b, 14)
				Kit.stroke(
					b,
					if isMarked then C.red elseif selected == uid then C.blue else Theme.darken(rc, 0.1),
					if isMarked or selected == uid then 4 else 3
				)
				-- Seltenheitsfarbe: hell oben, kräftiger unten, dazu ein Glanzstreifen
				Kit.gradient(b, Color3.new(1, 1, 1), Theme.lighten(rc, 0.25))
				Kit.shine(b, 6, 0.28, 8)
				local vf = Kit.viewport(b, nil, { size = UDim2.new(1, -8, 0, 78), pos = UDim2.fromOffset(4, 2) })
				Kit.setViewportModel(vf, AnimalModels.build(pet.id, pet.evo or 0), 205)
				Kit.label(b, a.name, {
					size = UDim2.new(1, -8, 0, 20),
					pos = UDim2.fromOffset(4, 80),
					textSize = 14,
					scaled = true,
					color = Theme.darken(rc, 0.45),
				})
				Kit.label(b, r.name, {
					size = UDim2.new(1, -8, 0, 16),
					pos = UDim2.fromOffset(4, 100),
					textSize = 12,
					font = Theme.FontBody,
					color = C.inkSoft,
				})
				local icons = (if pet.equipped then "⚔️" else "")
					.. (if pet.station then "🏠" else "")
					.. (if pet.locked then "🔒" else "")
				if icons ~= "" then
					Kit.label(
						b,
						icons,
						{ size = UDim2.fromOffset(70, 20), pos = UDim2.fromOffset(4, 2), align = "left", textSize = 16 }
					)
				end
				local badge = EVO_BADGE[pet.evo or 0]
				if badge then
					Kit.label(b, badge, {
						size = UDim2.fromOffset(26, 22),
						pos = UDim2.new(1, -28, 0, 2),
						textSize = 18,
					})
				end
				Kit.onClick(b, function()
					if multi then
						if pet.locked then
							Notify.toast("Gesperrte Tiere können nicht gelöscht werden", "warning")
							return
						end
						marked[uid] = if marked[uid] then nil else true
					else
						selected = uid
					end
					refresh(nil)
				end)
			end

			refresh = function(_args: any?)
				local d = State.data
				local ctx = State.statsCtx()
				counts.Text = string.format(
					"🐾 %d / %d   ⚔️ %d / %d",
					Stats.petCount(d),
					Stats.petSlots(d, ctx),
					Stats.equippedCount(d),
					Stats.equipSlots(d, ctx)
				)
				sortButton.Text = "↕ " .. SORTS[sortIndex].label
				Kit.setColor(multiButton, if multi then C.orange else C.red)
				multiButton.Text = if multi then "✖ Beenden" else "🗑️ Auswahl"
				local list = PetsPanel.sorted(d.pets, SORTS[sortIndex].id)
				local pages = math.max(1, math.ceil(#list / PER_PAGE))
				page = math.clamp(page, 1, pages)
				pageLabel.Text = string.format("%d / %d", page, pages)
				local markedCount = 0
				for uid in pairs(marked) do
					if d.pets[uid] then
						markedCount += 1
					else
						marked[uid] = nil
					end
				end
				deleteMarked.Visible = multi
				deleteMarked.Text = string.format("Ausgewählte löschen (%d)", markedCount)
				Kit.clear(grid)
				for i = (page - 1) * PER_PAGE + 1, math.min(#list, page * PER_PAGE) do
					card(list[i].uid, list[i].pet, i)
				end
				if #list == 0 then
					Kit.label(
						grid,
						"Noch keine Tiere – wirf ein Ei!",
						{ size = UDim2.fromOffset(400, 40), textSize = 18 }
					)
				end
				if selected and not d.pets[selected] then
					selected = nil
				end
				if not selected and list[1] then
					selected = list[1].uid
				end
				showDetail()
			end

			return {
				refresh = refresh,
				onClose = function()
					multi = false
					table.clear(marked)
				end,
				watch = { "pets", "autoDelete", "passes", "perks", "island" },
			}
		end,
	}
end

return PetsPanel
