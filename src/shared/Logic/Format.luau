--!strict
-- Formatierung von Zahlen, Zeiten und Distanzen für die Benutzeroberfläche (deutsch).

local Format = {}

local SUFFIXES = { "", "K", "M", "Mrd", "Bio", "Brd", "Trio", "Trd", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

local function comma(s: string): string
	return (string.gsub(s, "%.", ","))
end

-- 1234 -> "1.234", 1234567 -> "1,23M"
function Format.number(n: number): string
	if n ~= n then
		return "0"
	end
	if n == math.huge then
		return "∞"
	end
	local neg = n < 0
	n = math.abs(n)
	local out: string
	if n < 10000 then
		if n < 10 and n ~= math.floor(n) then
			out = comma(string.format("%.1f", n))
		else
			out = Format.grouped(math.floor(n))
		end
	else
		local idx = 1
		while n >= 1000 and idx < #SUFFIXES do
			n /= 1000
			idx += 1
		end
		local digits = if n >= 100 then "%.0f" elseif n >= 10 then "%.1f" else "%.2f"
		out = comma(string.format(digits, math.floor(n * 100) / 100)) .. SUFFIXES[idx]
	end
	return (if neg then "-" else "") .. out
end

-- Tausendertrennung mit Punkt
function Format.grouped(n: number): string
	local s = tostring(math.floor(math.abs(n)))
	local result = ""
	local len = #s
	for i = 1, len do
		result ..= string.sub(s, i, i)
		local remaining = len - i
		if remaining > 0 and remaining % 3 == 0 then
			result ..= "."
		end
	end
	return (if n < 0 then "-" else "") .. result
end

function Format.distance(meters: number): string
	if meters < 1000 then
		return comma(string.format("%.1f", meters)) .. " m"
	elseif meters < 100000 then
		return comma(string.format("%.2f", meters / 1000)) .. " km"
	end
	return Format.number(meters / 1000) .. " km"
end

function Format.time(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local d = math.floor(seconds / 86400)
	local h = math.floor(seconds % 86400 / 3600)
	local m = math.floor(seconds % 3600 / 60)
	local s = seconds % 60
	if d > 0 then
		return string.format("%dT %02dh", d, h)
	elseif h > 0 then
		return string.format("%dh %02dm", h, m)
	elseif m > 0 then
		return string.format("%dm %02ds", m, s)
	end
	return string.format("%ds", s)
end

function Format.percent(fraction: number): string
	local p = fraction * 100
	if p >= 10 then
		return comma(string.format("%.0f", p)) .. " %"
	elseif p >= 1 then
		return comma(string.format("%.1f", p)) .. " %"
	elseif p >= 0.01 then
		return comma(string.format("%.2f", p)) .. " %"
	end
	return comma(string.format("%.4f", p)) .. " %"
end

-- Multiplikator: 1.347 -> "×1,35", 12.4 -> "×12,4", 250 -> "×250", 12500 -> "×12,5K"
function Format.multiplier(m: number): string
	if m ~= m or m <= 0 then
		return "×1"
	end
	local out: string
	if m >= 1000 then
		out = Format.number(m)
	elseif m >= 100 then
		out = string.format("%d", math.floor(m + 0.5))
	elseif m >= 10 then
		out = comma(string.format("%.1f", math.floor(m * 10 + 0.5) / 10))
	else
		out = comma(string.format("%.2f", math.floor(m * 100 + 0.5) / 100))
	end
	out = string.gsub(out, ",0+$", "")
	out = string.gsub(out, "(,%d-)0+$", "%1")
	return "×" .. out
end

function Format.chance(percent: number): string
	return Format.percent(percent / 100)
end

-- Großbuchstaben inklusive deutscher Umlaute (string.upper kennt nur ASCII)
local UMLAUTS = { ["ä"] = "Ä", ["ö"] = "Ö", ["ü"] = "Ü" }
function Format.upper(s: string): string
	local out = string.upper(s)
	for lower, upper in pairs(UMLAUTS) do
		out = string.gsub(out, lower, upper)
	end
	return out
end

return Format
