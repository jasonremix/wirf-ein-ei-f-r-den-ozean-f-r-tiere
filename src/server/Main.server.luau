--!strict
-- Einstiegspunkt des Servers. Lädt alle Services in fester Reihenfolge,
-- ruft erst Init (Aufbau, keine Abhängigkeiten nach außen) und dann Start (Remotes, Schleifen) auf.

local Services = script.Parent.Services

local ORDER = {
	"Network",
	"EventService",
	"LiveEventService",
	"MonetizationService",
	"DataService",
	"SecurityService",
	"WorldService",
	"IslandService",
	"ThrowService",
	"InventoryService",
	"EconomyService",
	"TradeService",
	"LeaderboardService",
	"BadgeAwardService",
	"PlayerService", -- zuletzt: verarbeitet beitretende Spieler, wenn alles bereit ist
}

local registry: { [string]: any } = {}

for _, name in ipairs(ORDER) do
	local module = Services:FindFirstChild(name)
	assert(module, "Service fehlt: " .. name)
	registry[name] = require(module) :: any
end

for _, name in ipairs(ORDER) do
	if not registry[name].Init then
		continue
	end
	local ok, err = pcall(registry[name].Init, registry)
	if not ok then
		warn(string.format("[Main] Init von %s fehlgeschlagen: %s", name, tostring(err)))
	end
end

for _, name in ipairs(ORDER) do
	if not registry[name].Start then
		continue
	end
	local ok, err = pcall(registry[name].Start)
	if not ok then
		warn(string.format("[Main] Start von %s fehlgeschlagen: %s", name, tostring(err)))
	end
end

print("[WirfEinEi] Server bereit.")
