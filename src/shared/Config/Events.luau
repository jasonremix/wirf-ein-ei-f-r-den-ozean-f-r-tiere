--!strict
-- Exklusive Events. Geplante Events haben feste Zeiträume (UTC). Ist keines aktiv,
-- läuft automatisch ein rotierendes Wochen-Event, damit immer etwas los ist.

export type Event = {
	id: string,
	name: string,
	description: string,
	tokenName: string,
	tokenIcon: string,
	egg: string,
	coinBonus: number, -- zusätzlicher Münzbonus während des Events
	color: string,
	color2: string,
	startTime: number?, -- Unix-Zeit (UTC); nil = nur in der Rotation
	endTime: number?,
	rotation: boolean,
	cosmetic: string?,
}

local list: { Event } = {
	-- Steht vor dem Winterzauber: Laufen zwei geplante Events gleichzeitig, gilt das erste.
	-- Danach geht der Winterzauber bis zum 08.01. weiter.
	{
		id = "silvester",
		name = "Silvester-Feuerwerk",
		description = "Feuerwerk über dem Ozean! Sammle Raketen für das Feuerwerk-Ei und finde die Glückstiere fürs neue Jahr.",
		tokenName = "Raketen",
		tokenIcon = "🎆",
		egg = "egg_evt_silvester",
		coinBonus = 0.3,
		color = "#1B1F5E",
		color2 = "#FFD23F",
		startTime = 1798502400, -- 29.12.2026 00:00 UTC
		endTime = 1799020800, -- 04.01.2027 00:00 UTC
		rotation = false,
		cosmetic = "title_silvester",
	},
	{
		id = "winterzauber",
		name = "Winterzauber-Fest",
		description = "Schneeflocken sammeln, Schneeflocken-Eier werfen und den exklusiven Polarstern-Rentier finden!",
		tokenName = "Schneeflocken",
		tokenIcon = "❄️",
		egg = "egg_evt_winter",
		coinBonus = 0.25,
		color = "#E8F4FF",
		color2 = "#FF3B3B",
		startTime = 1796083200, -- 01.12.2026 00:00 UTC
		endTime = 1799366400, -- 08.01.2027 00:00 UTC
		rotation = false,
		cosmetic = "title_winter",
	},
	{
		id = "ozeanfest",
		name = "Ozean-Festival",
		description = "Konfetti über dem Meer! Sammle Festival-Muscheln für das Festival-Ei.",
		tokenName = "Festival-Muscheln",
		tokenIcon = "🐚",
		egg = "egg_evt_ozeanfest",
		coinBonus = 0.2,
		color = "#FF6FD8",
		color2 = "#FFD23F",
		rotation = true,
	},
	{
		id = "gruselnacht",
		name = "Gruselnacht",
		description = "Kürbisse treiben auf dem Ozean. Sammle Kürbisse für das Grusel-Ei.",
		tokenName = "Kürbisse",
		tokenIcon = "🎃",
		egg = "egg_evt_grusel",
		coinBonus = 0.2,
		color = "#2E1A3A",
		color2 = "#FF7518",
		rotation = true,
	},
	{
		id = "fruehlingsfest",
		name = "Frühlingsfest",
		description = "Blüten wehen über die Inseln. Sammle Blüten für das Blüten-Ei.",
		tokenName = "Blüten",
		tokenIcon = "🌸",
		egg = "egg_evt_fruehling",
		coinBonus = 0.2,
		color = "#FFD1E8",
		color2 = "#7FD957",
		rotation = true,
	},
}

local byId: { [string]: Event } = {}
local rotation: { Event } = {}
for _, e in ipairs(list) do
	byId[e.id] = e
	if e.rotation then
		table.insert(rotation, e)
	end
end

return {
	List = list,
	ById = byId,
	Rotation = rotation,
	RotationEpoch = 1767225600, -- 01.01.2026 (Donnerstag) als Bezugspunkt für die Wochenrotation
	RotationLength = 7 * 86400,
}
