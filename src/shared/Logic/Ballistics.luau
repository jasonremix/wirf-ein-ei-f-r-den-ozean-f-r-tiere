--!strict
-- Flugbahn-Berechnung für Eier (in Metern). Linearer Luftwiderstand mit konstanter
-- horizontaler Windbeschleunigung – analytisch lösbar und damit auf Server und Client
-- exakt gleich (deterministisch). Der Server berechnet die Weite, der Client zeichnet
-- dieselbe Kurve.

local Ballistics = {}

export type Params = {
	speed: number, -- Abwurfgeschwindigkeit (m/s)
	angle: number, -- Grad
	drag: number, -- 1/s (linear)
	wind: number, -- m/s² (positiv = Rückenwind)
	gravity: number,
	height: number, -- Abwurfhöhe über dem Wasser (m)
}

export type Result = {
	distance: number,
	flightTime: number,
	apexHeight: number,
	apexTime: number,
}

local MIN_DRAG = 1e-4

function Ballistics.position(p: Params, t: number): (number, number)
	local c = math.max(p.drag, MIN_DRAG)
	local a = math.rad(p.angle)
	local vx0 = p.speed * math.cos(a)
	local vy0 = p.speed * math.sin(a)
	local e = 1 - math.exp(-c * t)
	local x = (vx0 - p.wind / c) * e / c + (p.wind / c) * t
	local y = p.height - (p.gravity / c) * t + (vy0 + p.gravity / c) * e / c
	return x, y
end

function Ballistics.apexTime(p: Params): number
	local c = math.max(p.drag, MIN_DRAG)
	local vy0 = p.speed * math.sin(math.rad(p.angle))
	if vy0 <= 0 then
		return 0
	end
	return math.log(1 + c * vy0 / p.gravity) / c
end

function Ballistics.solve(p: Params): Result
	local ta = Ballistics.apexTime(p)
	local _, apexY = Ballistics.position(p, ta)
	-- obere Grenze suchen, bei der das Ei unter Wasser wäre
	local lo = ta
	local hi = math.max(ta * 2, 0.5)
	local guard = 0
	while select(2, Ballistics.position(p, hi)) > 0 and guard < 60 do
		lo = hi
		hi *= 2
		guard += 1
	end
	-- Bisektion (deterministisch, 64 Schritte)
	for _ = 1, 64 do
		local mid = (lo + hi) / 2
		local _, y = Ballistics.position(p, mid)
		if y > 0 then
			lo = mid
		else
			hi = mid
		end
	end
	local tLand = (lo + hi) / 2
	local x = Ballistics.position(p, tLand)
	return {
		distance = math.max(0, x),
		flightTime = tLand,
		apexHeight = apexY,
		apexTime = ta,
	}
end

-- Punkte entlang der Flugbahn (für Vorschau-Linien)
function Ballistics.sample(p: Params, count: number, result: Result?): { { x: number, y: number } }
	local r = result or Ballistics.solve(p)
	local pts = {}
	for i = 0, count do
		local t = r.flightTime * i / count
		local x, y = Ballistics.position(p, t)
		table.insert(pts, { x = x, y = math.max(0, y) })
	end
	return pts
end

-- Abbildung echter Meter auf sichtbare Studs über dem Ozean (logarithmisch, damit auch
-- sehr weite Würfe im sichtbaren Bereich landen). Monoton steigend.
function Ballistics.visualDistance(meters: number, scale: number, divisor: number): number
	return scale * math.log10(1 + math.max(0, meters) / divisor)
end

function Ballistics.inverseVisual(studs: number, scale: number, divisor: number): number
	return (10 ^ (studs / scale) - 1) * divisor
end

function Ballistics.visualTime(meters: number, minTime: number, maxTime: number): number
	return math.clamp(1.4 + 0.85 * math.log10(1 + meters / 15), minTime, maxTime)
end

-- Optimalen Winkel numerisch bestimmen (für Hilfen / Tests)
function Ballistics.bestAngle(p: Params, minAngle: number, maxAngle: number): (number, number)
	local bestA, bestD = minAngle, -1
	for a = minAngle, maxAngle, 0.5 do
		local q = table.clone(p)
		q.angle = a
		local d = Ballistics.solve(q).distance
		if d > bestD then
			bestA, bestD = a, d
		end
	end
	return bestA, bestD
end

return Ballistics
