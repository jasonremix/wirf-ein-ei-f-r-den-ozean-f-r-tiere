--!strict
-- Deterministischer Zufallszahlengenerator (xorshift32). Wird für testbare, reproduzierbare
-- Spiellogik verwendet. Auf dem Server wird er mit einem Seed aus Zeit + UserId gestartet.

local RNG = {}
RNG.__index = RNG

export type RNG = typeof(setmetatable({} :: { state: number }, RNG))

function RNG.new(seed: number?): RNG
	local s = math.floor(math.abs(seed or (os.time() * 7919 + math.floor(os.clock() * 100000)))) % 4294967296
	if s == 0 then
		s = 2463534242
	end
	local self = setmetatable({ state = s }, RNG)
	-- ein paar Runden aufwärmen
	for _ = 1, 4 do
		self:nextInt32()
	end
	return self
end

function RNG.nextInt32(self: RNG): number
	local x = self.state
	x = bit32.bxor(x, bit32.lshift(x, 13))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	x = bit32.bxor(x, bit32.lshift(x, 5))
	self.state = x
	return x
end

-- Gleichverteilt in [0, 1)
function RNG.next(self: RNG): number
	return self:nextInt32() / 4294967296
end

-- Ganzzahl in [a, b]
function RNG.int(self: RNG, a: number, b: number): number
	return a + math.floor(self:next() * (b - a + 1))
end

-- Fließkommazahl in [a, b)
function RNG.range(self: RNG, a: number, b: number): number
	return a + self:next() * (b - a)
end

-- Gewichtete Auswahl: weights = { {key=..., weight=...}, ... }
function RNG.weighted(self: RNG, entries: { { key: any, weight: number } }): any
	local total = 0
	for _, e in ipairs(entries) do
		total += math.max(0, e.weight)
	end
	if total <= 0 then
		return entries[1] and entries[1].key
	end
	local roll = self:next() * total
	local acc = 0
	for _, e in ipairs(entries) do
		acc += math.max(0, e.weight)
		if roll < acc then
			return e.key
		end
	end
	return entries[#entries].key
end

return RNG
