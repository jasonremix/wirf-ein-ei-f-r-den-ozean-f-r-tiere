--!strict
-- Farben, Schriften und Größen der Benutzeroberfläche (fröhlicher Cartoon-Stil).

local Theme = {}

local function hex(h: string): Color3
	return Color3.fromHex(h)
end
Theme.hex = hex

Theme.Font = Enum.Font.FredokaOne
Theme.FontBody = Enum.Font.GothamBold
Theme.FontLight = Enum.Font.GothamMedium

Theme.Colors = {
	panel = hex("#FFF7E6"),
	panelDark = hex("#F2E3C4"),
	card = hex("#FFFFFF"),
	cardAlt = hex("#FFF0D6"),
	cardLocked = hex("#E6DDD0"),
	ink = hex("#3B2A1A"),
	inkSoft = hex("#7A6248"),
	outline = hex("#3B2A1A"),
	white = hex("#FFFFFF"),
	shadow = hex("#000000"),
	green = hex("#5BD34A"),
	blue = hex("#3FA9FF"),
	red = hex("#FF5A5A"),
	yellow = hex("#FFC83D"),
	purple = hex("#A66BFF"),
	pink = hex("#FF7AC8"),
	orange = hex("#FF9A3D"),
	teal = hex("#2FD3C6"),
	gray = hex("#B9AFA3"),
	coin = hex("#FFC83D"),
	gem = hex("#4FD8FF"),
	rebirth = hex("#FF7AF2"),
	xp = hex("#7CFF6B"),
	dark = hex("#1E2433"),
}

Theme.Toast = {
	info = hex("#3FA9FF"),
	success = hex("#5BD34A"),
	error = hex("#FF5A5A"),
	warning = hex("#FF9A3D"),
	reward = hex("#FFC83D"),
}

-- Designauflösung: alle Pixelmaße beziehen sich darauf und werden per UIScale angepasst
Theme.DesignSize = Vector2.new(1280, 720)

-- Hellere Variante einer Farbe (für Verläufe)
function Theme.lighten(c: Color3, amount: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), amount)
end

function Theme.darken(c: Color3, amount: number): Color3
	return c:Lerp(Color3.new(0, 0, 0), amount)
end

return Theme
