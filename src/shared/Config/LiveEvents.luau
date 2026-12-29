--!strict
-- Weltweite Wetter- und Admin-Events. Sie laufen auf ALLEN Servern gleichzeitig:
--  * Automatisch: Der Zeitplan (Logic/LiveSchedule) wird aus der UTC-Zeit berechnet. Jeder Server
--    kommt ohne Absprache zum selben Ergebnis. Pro Zeitfenster gibt es mit einer gewissen Chance
--    ein Wetter-Event zu einer zufälligen Minute.
--  * Per Admin: Der Besitzer des Spiels startet im Admin-Fenster ein beliebiges Event. Es wird
--    über MessagingService an alle Server verteilt und im MemoryStore abgelegt, damit auch neu
--    startende Server es übernehmen. Ein Admin-Event hat Vorrang vor dem Zeitplan.
--
-- Wirkungen (Faktoren, 1 = keine Wirkung):
--   coins  – alle Münzeinnahmen (Würfe, Tiereinkommen)
--   luck   – Glück beim Schlüpfen
--   power  – Wurfkraft (Abwurfgeschwindigkeit)

export type LiveEvent = {
	id: string,
	name: string,
	icon: string,
	effect: string, -- kurze Wirkung für Anzeigen ("Münzen ×3")
	description: string,
	color: string,
	coins: number?,
	luck: number?,
	power: number?,
	duration: number, -- Sekunden (beim automatischen Start)
	weight: number, -- Häufigkeit im Zeitplan (0 = nur per Admin)
	visual: string, -- "rain" | "storm" | "rainbow" | "galaxy" | "gold" | "fireworks"
	order: number,
}

export type Multipliers = { coins: number, luck: number, power: number }

local list: { LiveEvent } = {
	{
		id = "regen",
		name = "Münzregen",
		icon = "🌧️",
		effect = "Münzen ×3",
		description = "Es regnet Münzen! Alle Würfe und Tiere bringen dreimal so viele Münzen.",
		color = "#5AB4FF",
		coins = 3,
		duration = 600,
		weight = 40,
		visual = "rain",
		order = 1,
	},
	{
		id = "sturm",
		name = "Rückenwind-Sturm",
		icon = "🌪️",
		effect = "Wurfkraft +25 %",
		description = "Ein Sturm schiebt deine Eier an – sie fliegen weiter als sonst.",
		color = "#B8C4D6",
		power = 1.25,
		duration = 480,
		weight = 25,
		visual = "storm",
		order = 2,
	},
	{
		id = "regenbogen",
		name = "Regenbogen",
		icon = "🌈",
		effect = "Glück ×5",
		description = "Ein Regenbogen über dem Ozean – seltene Tiere schlüpfen viel häufiger.",
		color = "#FF8AD8",
		luck = 5,
		duration = 480,
		weight = 25,
		visual = "rainbow",
		order = 3,
	},
	{
		id = "galaxie",
		name = "Galaxie-Nacht",
		icon = "🌌",
		effect = "Glück ×100",
		description = "Die Galaxie steht über dem Meer! Hundertfaches Glück – jetzt werfen!",
		color = "#9B6BFF",
		luck = 100,
		duration = 300,
		weight = 6,
		visual = "galaxy",
		order = 4,
	},
	{
		id = "goldrausch",
		name = "Goldrausch",
		icon = "✨",
		effect = "Münzen ×10",
		description = "Gold überall! Zehnfache Münzen – nur als Admin-Event.",
		color = "#FFD54A",
		coins = 10,
		duration = 300,
		weight = 0,
		visual = "gold",
		order = 5,
	},
	{
		id = "neujahr",
		name = "Neujahrs-Glück",
		icon = "🎆",
		effect = "Glück ×10 · Münzen ×2",
		description = "Frohes neues Jahr! Zehnfaches Glück und doppelte Münzen unter dem großen Feuerwerk.",
		color = "#FFD23F",
		luck = 10,
		coins = 2,
		duration = 1800, -- per Admin; zu Neujahr läuft es laut Fixed eine Stunde
		weight = 0,
		visual = "fireworks",
		order = 6,
	},
}

export type FixedWindow = { id: string, startsAt: number, endsAt: number }

local byId: { [string]: LiveEvent } = {}
for _, e in ipairs(list) do
	assert(byId[e.id] == nil, "Doppelte Live-Event-ID " .. e.id)
	byId[e.id] = e
end

return {
	List = list,
	ById = byId,
	Schedule = {
		Epoch = 1767225600, -- 01.01.2026 00:00 UTC
		SlotLength = 3600, -- ein Zeitfenster pro Stunde
		Chance = 0.6, -- Wahrscheinlichkeit für ein Event im Zeitfenster
		Gap = 120, -- Mindestabstand (s) zum Ende des Zeitfensters
		Seed = 7349, -- ändert die Reihenfolge, ohne die Häufigkeit zu ändern
		-- Feste Termine haben Vorrang vor dem Zufallsplan (nicht vor Admin-Events)
		Fixed = {
			-- Neujahr in Deutschland: 01.01.2027 00:00–01:00 MEZ
			{ id = "neujahr", startsAt = 1798758000, endsAt = 1798761600 },
		} :: { FixedWindow },
	},
	NewYear = 1798758000, -- 01.01.2027 00:00 MEZ (31.12.2026 23:00 UTC): Countdown und Feuerwerk
	Admin = {
		-- Zusätzliche Admins (Roblox-UserIds). Der Ersteller des Spiels ist immer Admin,
		-- bei Gruppen-Spielen der Gruppenbesitzer (Rang 255).
		UserIds = {} :: { number },
		MinDuration = 60,
		MaxDuration = 3600,
		Topic = "WirfEinEi_LiveEvent",
		MemoryKey = "admin",
		MemoryMap = "WirfEinEi_LiveEvents",
		PollInterval = 30, -- Sekunden: Abgleich mit dem MemoryStore, falls eine Nachricht fehlt
	},
	-- Während eines Events mit mindestens so viel Glück werden nur noch Tiere ab dieser Seltenheit
	-- allen angesagt (sonst laufen die Ansagen über).
	QuietAnnounceLuck = 10,
	QuietAnnounceRarity = "secret",
}
