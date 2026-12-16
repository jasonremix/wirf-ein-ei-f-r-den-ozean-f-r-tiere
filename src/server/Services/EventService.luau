--!strict
-- Exklusive Events: geplante Events (fester Zeitraum) haben Vorrang, sonst läuft ein
-- rotierendes Wochen-Event. Clients werden bei Wechseln informiert.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Events = require(ReplicatedStorage.Shared.Config.Events)

local EventService = {}
local Reg: any
local currentId: string? = nil

-- Liefert das aktive Event und seinen Endzeitpunkt
function EventService.activeAt(now: number): (any, number)
	for _, e in ipairs(Events.List) do
		if e.startTime and e.endTime and now >= e.startTime and now < e.endTime then
			return e, e.endTime
		end
	end
	if #Events.Rotation == 0 then
		return nil, 0
	end
	local slot = math.floor((now - Events.RotationEpoch) / Events.RotationLength)
	local idx = (slot % #Events.Rotation) + 1
	local endsAt = Events.RotationEpoch + (slot + 1) * Events.RotationLength
	-- endet die Rotation, bevor ein geplantes Event beginnt?
	for _, e in ipairs(Events.List) do
		if e.startTime and e.startTime > now and e.startTime < endsAt then
			endsAt = e.startTime
		end
	end
	return Events.Rotation[idx], endsAt
end

function EventService.active(): any
	return (EventService.activeAt(os.time()))
end

function EventService.info(): any
	local e, endsAt = EventService.activeAt(os.time())
	if not e then
		return nil
	end
	return { id = e.id, endsAt = endsAt }
end

function EventService.Init(registry: any)
	Reg = registry
end

function EventService.Start()
	local e = EventService.active()
	currentId = e and e.id
	task.spawn(function()
		while true do
			task.wait(20)
			local now = EventService.active()
			local id = now and now.id
			if id ~= currentId then
				currentId = id
				Reg.Network.pushAll("Event", EventService.info())
				if now then
					Reg.Network.pushAll(
						"Announce",
						{ text = "🎉 Neues Event: " .. now.name .. "!", color = now.color2 }
					)
				end
			end
		end
	end)
end

return EventService
