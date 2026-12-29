--!strict
-- Instance Streaming (bleibt auch bei kleinen Servern an): Jeder Client lädt nur seine Umgebung.
-- Alle Aufrufe sind abgesichert. Ohne StreamingEnabled (Lune-Tests, alte Orte) passiert nichts.

local Workspace = game:GetService("Workspace")

local Streaming = {}

function Streaming.enabled(): boolean
	local ok, on = pcall(function()
		return Workspace.StreamingEnabled
	end)
	return ok and on == true
end

-- Gegend um einen Punkt vorab zum Client schicken (Teleport, Aufschlag eines Wurfs).
-- Blockiert nicht: Die Anfrage läuft im Hintergrund.
function Streaming.prefetch(player: Player, pos: Vector3, timeout: number?)
	if not Streaming.enabled() then
		return
	end
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(pos, timeout or 3)
		end)
	end)
end

-- Ein Modell immer als Ganzes streamen (nie halbe Inseln)
function Streaming.atomic(model: Model)
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end)
end

-- Die eigene Insel bleibt für ihren Besitzer immer geladen (Katapult, Bauen, Sammeln).
-- Für alle anderen verhält sie sich wie ein atomares Modell.
function Streaming.persistFor(model: Model, player: Player)
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	end)
	if Streaming.enabled() and model.Parent ~= nil then
		pcall(function()
			model:AddPersistentPlayer(player)
		end)
	end
end

return Streaming
