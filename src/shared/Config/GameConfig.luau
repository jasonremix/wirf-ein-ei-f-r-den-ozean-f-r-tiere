--!strict
-- Globale Spielkonstanten. Reine Daten, keine Roblox-Abhängigkeiten (in Lune testbar).

local GameConfig = {}

GameConfig.GameName = "Wirf ein Ei über den Ozean für Tiere!"
GameConfig.Version = "1.0.0"

-- Datenhaltung
GameConfig.DataStoreName = "WirfEinEi_PlayerData_v1"
GameConfig.DataKeyPrefix = "player_"
GameConfig.AutosaveInterval = 60 -- Sekunden (erneuert dabei auch die Sitzungssperre)
GameConfig.SessionLockTimeout = 600 -- Sekunden ohne Erneuerung, danach gilt eine Sperre als verwaist
-- Antwortet der sperrende Server so lange nicht auf die Freigabe-Anforderung (er gibt beim
-- nächsten Autosave frei), gilt er als abgestürzt und die Sitzung wird übernommen.
-- Muss größer als AutosaveInterval + Prüftakt (5 s) sein.
GameConfig.SessionForceSteal = 75
GameConfig.LoadRetryDelay = 2

-- Welt-Layout: Jede Welt ist eine Inselstadt mit PlotColumns × PlotRows Grundstücken
-- (ein Grundstück pro Spieler, Servergröße = MaxPlots). Reihe 1 liegt an der Küste,
-- die Reihen dahinter werfen über die vorderen Inseln hinweg aufs Meer.
GameConfig.PlotColumns = 4
GameConfig.PlotRows = 1
GameConfig.MaxPlots = GameConfig.PlotColumns * GameConfig.PlotRows -- 4 Spieler pro Server
GameConfig.PlotSpacing = 170 -- Abstand der Inseln in einer Reihe (X)
GameConfig.RowSpacing = 240 -- Abstand der Reihen (Z)
GameConfig.ZoneSpacing = 6000
GameConfig.CellSize = 6 -- Studs pro Raster-Zelle auf der Insel
GameConfig.IslandHeight = 4 -- Oberkante der Insel (Y)
GameConfig.OceanLevel = 0

-- Wurf
GameConfig.Throw = {
	Gravity = 9.81, -- m/s² (Simulation in Metern)
	LinearDrag = 0.02, -- 1/s, Basiswiderstand (durch Ei-Aerodynamik geteilt)
	SimStep = 1 / 30,
	MaxSimTime = 600,
	MinAngle = 10,
	MaxAngle = 80,
	DefaultAngle = 40,
	MeterPeriod = 1.6, -- Sekunden für einen vollen Kraftmesser-Zyklus
	MeterMin = 0.35,
	ClientTimingTolerance = 0.25, -- Sekunden Abweichung zwischen Client- und Server-Zeitmessung
	MaxChargeTime = 20, -- danach verfällt eine Ladung
	BaseReload = 3.0, -- Sekunden
	MinReload = 0.8,
	RandomSpread = 0.03, -- ±3 % Zufallsstreuung der Abwurfgeschwindigkeit
	MaxWind = 1.6, -- m/s² horizontale Windbeschleunigung
	CatapultUseRadius = 45, -- Studs: so nah muss der Spieler am eigenen Katapult stehen
	-- Visuelle Abbildung: Meter -> Studs auf dem Ozean
	VisualScale = 600,
	VisualDivisor = 20,
	VisualMinTime = 1.8,
	VisualMaxTime = 5.5,
	-- Reichweite fremder Würfe (begrenzt die Netzlast auch bei größeren Servern)
	NearRadius = 260, -- Studs um das Katapult: Nachbarn sehen jeden Wurf (Laden, Abschuss, Abbruch)
	ViewRadius = 900, -- Studs um die Flugbahn: weiter weg wird nichts übertragen
	FarPerSecond = 3, -- höchstens so viele entfernte Würfe pro Sekunde und Zuschauer
}

-- Tiere / Inventar
GameConfig.Pets = {
	BaseSlots = 60,
	MaxSlots = 1500,
	BaseEquip = 3,
	MaxEquip = 12,
	EvolveCount = 5, -- so viele gleiche Tiere ergeben eine Stufe höher
}

-- Spielerlevel
GameConfig.Level = {
	MaxLevel = 250,
}

-- Offline-Einnahmen
GameConfig.Offline = {
	BaseHours = 2,
	BaseRate = 0.4,
	MinSeconds = 60,
	DoubleGemCost = 15,
}

-- Tägliche Belohnungen
GameConfig.Daily = {
	Cooldown = 20 * 3600,
	StreakBreak = 48 * 3600,
}

-- Handel
GameConfig.Trade = {
	MaxPetsPerSide = 9,
	MaxGems = 1000000,
	RequestTimeout = 30,
	ConfirmCountdown = 4,
	Cooldown = 8,
	MinLevel = 3,
	MinSessionSeconds = 30,
}

-- Besucher
GameConfig.Visit = {
	TipSeconds = 45, -- Besitzer erhält Trinkgeld = Einkommen/s * TipSeconds (min. siehe unten)
	MinTip = 50,
	LikeCooldown = 20 * 3600,
}

-- Anti-Exploit
GameConfig.Security = {
	GlobalRequestsPerSecond = 25,
	FloodKickThreshold = 400, -- Anfragen innerhalb von 10 Sekunden
	MaxStringLength = 64,
	MaxTableEntries = 64,
	MaxHorizontalSpeed = 140, -- Studs/s, darüber wird zurückgesetzt
	SpeedCheckInterval = 0.5,
	ViolationKickThreshold = 60,
}

GameConfig.Leaderboard = {
	RefreshInterval = 120, -- Sekunden zwischen zwei Lesungen der globalen Listen
	SubmitInterval = 60, -- Sekunden: höchstens so oft werden die Werte eines Spielers geschrieben
	TopCount = 50,
}

-- Codes (die Codes selbst stehen nur auf dem Server: src/server/Config/Codes.luau)
-- Schlüpfen am Landepunkt: Auftauchen, Spannung (wächst mit der Seltenheit) und Zeigedauer
GameConfig.Hatch = {
	Settle = 0.4, -- s, Ei taucht nach dem Aufschlag auf
	SuspenseBase = 0.75, -- s, Wackeln & Risse bei "Gewöhnlich"
	SuspenseStep = 0.2, -- s mehr je Seltenheitsstufe
	SuspenseMax = 2.2,
	Show = 2.6, -- s, Tier steht in der Schale
	ShowRare = 3.2, -- ab Legendär
}

-- Sekunden vom Aufschlag bis zum Aufplatzen des Eis (Client-Animation und Server-Ansage)
function GameConfig.hatchDelay(rarityOrder: number): number
	local h = GameConfig.Hatch
	local r = math.clamp(rarityOrder, 1, 9)
	return h.Settle + math.min(h.SuspenseMax, h.SuspenseBase + h.SuspenseStep * (r - 1))
end

GameConfig.Codes = {
	MaxLength = 24,
	-- Hinweis im Codes-Fenster, z. B. das nächste Like-Ziel
	Hint = "Neue Codes gibt es bei Like-Zielen 👍 und mit jedem Update. Like das Spiel, dann geht es schneller!",
}

return GameConfig
