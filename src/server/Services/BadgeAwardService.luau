--!strict
-- Roblox-Abzeichen vergeben. Jede Sekunde werden die Profile aller Spieler gegen die Bedingungen
-- geprüft (Logic/BadgeRules); erfüllte Abzeichen gehen über BadgeService an Roblox. Vergebene
-- Abzeichen merkt sich das Profil (profile.badges), damit Roblox nicht bei jedem Beitritt erneut
-- gefragt wird. Hat der Spieler ein Abzeichen schon (z. B. aus einem früheren Spielstand), wird es
-- nur vermerkt. Fehler (Dienst gestört, Abzeichen auf Roblox deaktiviert) werden nach einer Minute
-- erneut versucht und nie als vergeben gespeichert.

local Players = game:GetService("Players")
local BadgeService = game:GetService("BadgeService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Badges = require(Shared.Config.Badges)
local BadgeRules = require(Shared.Logic.BadgeRules)

local BadgeAwardService = {}
local Reg: any

BadgeAwardService.CheckInterval = 1
BadgeAwardService.RetryAfter = 60
BadgeAwardService.InfoTtl = 600

type Outcome = "awarded" | "owned" | "failed"

local busy: { [Player]: { [string]: boolean } } = {}
local retryAt: { [Player]: { [string]: number } } = {}
local infoCache: { [number]: { enabled: boolean, at: number } } = {}

-- Ist das Abzeichen auf Roblox aktiv? (zwischengespeichert; nil = unbekannt, Abfrage fehlgeschlagen)
local function isEnabled(badgeId: number): boolean?
	local cached = infoCache[badgeId]
	if cached and os.clock() - cached.at < BadgeAwardService.InfoTtl then
		return cached.enabled
	end
	local ok, info = pcall(BadgeService.GetBadgeInfoAsync, BadgeService, badgeId)
	if not ok or type(info) ~= "table" then
		warn(string.format("[Abzeichen] Info zu %d nicht abrufbar: %s", badgeId, tostring(info)))
		return nil
	end
	local enabled = info.IsEnabled == true
	infoCache[badgeId] = { enabled = enabled, at = os.clock() }
	return enabled
end

local function award(userId: number, badgeId: number): Outcome
	local okHas, has = pcall(BadgeService.UserHasBadgeAsync, BadgeService, userId, badgeId)
	if not okHas then
		warn(string.format("[Abzeichen] Besitz von %d nicht prüfbar: %s", badgeId, tostring(has)))
		return "failed"
	end
	if has == true then
		return "owned"
	end
	if isEnabled(badgeId) ~= true then
		return "failed"
	end
	local ok, result = pcall(BadgeService.AwardBadgeAsync, BadgeService, userId, badgeId)
	if not ok or result == false then
		warn(string.format("[Abzeichen] %d nicht vergeben: %s", badgeId, tostring(result)))
		return "failed"
	end
	return "awarded"
end

local function finish(player: Player, badge: Badges.Badge, outcome: Outcome)
	if player.Parent ~= Players then
		return
	end
	local profile = Reg.DataService.get(player)
	if not profile then
		return
	end
	if outcome == "failed" then
		local r = retryAt[player]
		if r then
			r[badge.key] = os.clock() + BadgeAwardService.RetryAfter
		end
		return
	end
	profile.badges[badge.key] = true
	Reg.DataService.markDirty(player, "badges")
	if outcome == "awarded" then
		Reg.Network.push(player, "Badge", { key = badge.key })
	end
end

-- Fällige Abzeichen eines Spielers anstoßen (jede Vergabe läuft in eigenem Thread)
function BadgeAwardService.check(player: Player)
	local profile = Reg.DataService.get(player)
	if not profile or type(profile.badges) ~= "table" then
		return
	end
	local due = BadgeRules.due(profile)
	if #due == 0 then
		return
	end
	local b = busy[player]
	local r = retryAt[player]
	if not b or not r then
		b, r = {}, {}
		busy[player] = b
		retryAt[player] = r
	end
	local now = os.clock()
	for _, badge in ipairs(due) do
		if badge.id > 0 and not b[badge.key] and (r[badge.key] or 0) <= now then
			b[badge.key] = true
			task.spawn(function()
				local ok, outcome = pcall(award, player.UserId, badge.id)
				b[badge.key] = nil
				finish(player, badge, if ok then outcome else "failed")
			end)
		end
	end
end

function BadgeAwardService.Init(registry: any)
	Reg = registry
end

function BadgeAwardService.Start()
	Reg.DataService.onLoaded(function(player)
		BadgeAwardService.check(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		retryAt[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(BadgeAwardService.CheckInterval)
			for player in pairs(Reg.DataService.all()) do
				local ok, err = pcall(BadgeAwardService.check, player)
				if not ok then
					warn("[Abzeichen] Prüfung fehlgeschlagen: " .. tostring(err))
				end
			end
		end
	end)
end

return BadgeAwardService
