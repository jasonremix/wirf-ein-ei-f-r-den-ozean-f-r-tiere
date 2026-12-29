--!strict
-- Deterministischer Zeitplan der weltweiten Wetter-Events. Alle Server (und Tests) berechnen aus
-- derselben UTC-Zeit dasselbe Ergebnis – ohne Absprache untereinander. Dafür wird ein eigener
-- 32-Bit-Hash verwendet (kein Random.new), damit das Ergebnis überall gleich ist.

local LiveEvents = require(script.Parent.Parent.Config.LiveEvents)

local LiveSchedule = {}

local TWO32 = 4294967296

-- (a * b) mod 2^32 ohne Genauigkeitsverlust bei Gleitkommazahlen
local function mul32(a: number, b: number): number
	local al, ah = a % 65536, math.floor(a / 65536) % 65536
	local bl, bh = b % 65536, math.floor(b / 65536) % 65536
	local lo = al * bl
	local mid = (ah * bl + al * bh) % 65536
	return (lo + mid * 65536) % TWO32
end

local function mix(x: number): number
	x = x % TWO32
	x = bit32.bxor(x, bit32.rshift(x, 16))
	x = mul32(x, 0x7FEB352D)
	x = bit32.bxor(x, bit32.rshift(x, 15))
	x = mul32(x, 0x846CA68B)
	x = bit32.bxor(x, bit32.rshift(x, 16))
	return x
end

-- Gleichverteilte Zahl in [0, 1) für (Zeitfenster, Kanal)
function LiveSchedule.rand(slot: number, channel: number): number
	local s = LiveEvents.Schedule
	local h = mix(mix(slot + s.Seed) + mul32(channel, 0x9E3779B9))
	return h / TWO32
end

function LiveSchedule.slotOf(now: number): number
	local s = LiveEvents.Schedule
	return math.floor((now - s.Epoch) / s.SlotLength)
end

-- Gewichtete Auswahl unter allen Events mit weight > 0
local function pick(r: number): LiveEvents.LiveEvent?
	local total = 0
	for _, e in ipairs(LiveEvents.List) do
		total += e.weight
	end
	if total <= 0 then
		return nil
	end
	local x = r * total
	for _, e in ipairs(LiveEvents.List) do
		if e.weight > 0 then
			x -= e.weight
			if x < 0 then
				return e
			end
		end
	end
	return nil
end

-- Event eines Zeitfensters (oder nil) mit Start und Ende in Unix-Sekunden
function LiveSchedule.slotEvent(slot: number): (LiveEvents.LiveEvent?, number, number)
	local s = LiveEvents.Schedule
	if LiveSchedule.rand(slot, 1) >= s.Chance then
		return nil, 0, 0
	end
	local e = pick(LiveSchedule.rand(slot, 2))
	if not e then
		return nil, 0, 0
	end
	local room = math.max(0, s.SlotLength - e.duration - s.Gap)
	local minutes = math.floor(room / 60)
	local offset = math.floor(LiveSchedule.rand(slot, 3) * (minutes + 1)) * 60
	local startsAt = s.Epoch + slot * s.SlotLength + offset
	return e, startsAt, startsAt + e.duration
end

-- Fester Termin (z. B. Neujahr), der now enthält
function LiveSchedule.fixedAt(now: number): (LiveEvents.LiveEvent?, number, number)
	for _, f in ipairs(LiveEvents.Schedule.Fixed) do
		local e = LiveEvents.ById[f.id]
		if e and now >= f.startsAt and now < f.endsAt then
			return e, f.startsAt, f.endsAt
		end
	end
	return nil, 0, 0
end

-- Laut Zeitplan aktives Event zum Zeitpunkt now (feste Termine vor dem Zufallsplan)
function LiveSchedule.activeAt(now: number): (LiveEvents.LiveEvent?, number, number)
	local fixed, fs, fe = LiveSchedule.fixedAt(now)
	if fixed then
		return fixed, fs, fe
	end
	local e, startsAt, endsAt = LiveSchedule.slotEvent(LiveSchedule.slotOf(now))
	if e and now >= startsAt and now < endsAt then
		return e, startsAt, endsAt
	end
	return nil, 0, 0
end

-- Nächstes geplantes Event, das nach now beginnt (sucht höchstens maxSlots Zeitfenster voraus)
function LiveSchedule.nextAfter(now: number, maxSlots: number?): (LiveEvents.LiveEvent?, number, number)
	local first = LiveSchedule.slotOf(now)
	local horizon = LiveEvents.Schedule.Epoch + (first + (maxSlots or 48) + 1) * LiveEvents.Schedule.SlotLength
	-- ein fester Termin, der früher beginnt, kommt zuerst
	local best: LiveEvents.LiveEvent?, bestStart, bestEnd = nil, math.huge, 0
	for _, f in ipairs(LiveEvents.Schedule.Fixed) do
		local e = LiveEvents.ById[f.id]
		if e and f.startsAt > now and f.startsAt < bestStart and f.startsAt < horizon then
			best, bestStart, bestEnd = e, f.startsAt, f.endsAt
		end
	end
	for slot = first, first + (maxSlots or 48) do
		local e, startsAt, endsAt = LiveSchedule.slotEvent(slot)
		if e and startsAt > now then
			-- vom festen Termin verdeckte Zufallsevents überspringen
			if not LiveSchedule.fixedAt(startsAt) then
				if startsAt < bestStart then
					return e, startsAt, endsAt
				end
				break
			end
		end
	end
	if best then
		return best, bestStart, bestEnd
	end
	return nil, 0, 0
end

-- Wirkungsfaktoren eines Events (fehlende Werte = 1)
function LiveSchedule.multipliers(e: LiveEvents.LiveEvent?): LiveEvents.Multipliers?
	if not e then
		return nil
	end
	return { coins = e.coins or 1, luck = e.luck or 1, power = e.power or 1 }
end

return LiveSchedule
