--!strict
-- Soundeffekte und prozedurale Hintergrundmusik pro Welt.
-- Es werden nur in Roblox eingebaute Klänge (rbxasset://sounds/...) verwendet, damit das Spiel
-- ohne hochgeladene Assets funktioniert. Eigene Musik kann pro Welt über music.assetId
-- (Config/Worlds) eingetragen werden; dann wird diese statt des Sequenzers gespielt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared.Config.Worlds)

local Sound = {}

-- Zentrale Liste aller Klänge (bei Bedarf durch eigene rbxassetid:// ersetzen)
Sound.Library = {
	click = { id = "rbxasset://sounds/button.wav", volume = 0.45, pitch = 1.15 },
	hover = { id = "rbxasset://sounds/clickfast.wav", volume = 0.15, pitch = 1.6 },
	coin = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.35, pitch = 1.6 },
	gem = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.4, pitch = 2.1 },
	charge = { id = "rbxasset://sounds/clickfast.wav", volume = 0.35, pitch = 0.8 },
	launch = { id = "rbxasset://sounds/swoosh.wav", volume = 0.7, pitch = 0.9 },
	splash = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.8, pitch = 1 },
	error = { id = "rbxasset://sounds/button.wav", volume = 0.4, pitch = 0.55 },
	open = { id = "rbxasset://sounds/swoosh.wav", volume = 0.25, pitch = 1.6 },
	build = { id = "rbxasset://sounds/snap.wav", volume = 0.6, pitch = 1 },
	whoosh = { id = "rbxasset://sounds/swoosh.wav", volume = 0.5, pitch = 1.2 },
	crack = { id = "rbxasset://sounds/snap.wav", volume = 0.5, pitch = 1.5 },
	pop = { id = "rbxasset://sounds/swoosh.wav", volume = 0.7, pitch = 2.2 },
}

local NOTE = "rbxasset://sounds/electronicpingshort.wav"

local folder: Instance? = nil
local pools: { [string]: { Sound } } = {}
local poolIndex: { [string]: number } = {}

local settings = { music = true, musicVolume = 0.5, sfx = true, sfxVolume = 0.7 }

local function container(): Instance
	if not folder then
		local f = Instance.new("Folder")
		f.Name = "GameSounds"
		f.Parent = SoundService
		folder = f
	end
	return folder :: Instance
end

local function getSound(key: string, id: string, size: number): Sound
	local pool = pools[key]
	if not pool then
		pool = {}
		for i = 1, size do
			local s = Instance.new("Sound")
			s.Name = key .. i
			s.SoundId = id
			s.Parent = container()
			table.insert(pool, s)
		end
		pools[key] = pool
		poolIndex[key] = 0
	end
	local i = (poolIndex[key] % #pool) + 1
	poolIndex[key] = i
	return pool[i]
end

-- Effekt abspielen. opts.pitch / opts.volume multiplizieren die Bibliothekswerte.
function Sound.play(name: string, opts: { pitch: number?, volume: number? }?)
	if not settings.sfx then
		return
	end
	local def = Sound.Library[name]
	if not def then
		return
	end
	local s = getSound("sfx_" .. name, def.id, 4)
	s.PlaybackSpeed = def.pitch * (opts and opts.pitch or 1)
	s.Volume = def.volume * settings.sfxVolume * (opts and opts.volume or 1)
	s.TimePosition = 0
	s:Play()
end

-- Kurze Tonfolge (Belohnungen, Level-Up, seltene Tiere)
function Sound.jingle(steps: { number }, interval: number?, volume: number?)
	if not settings.sfx then
		return
	end
	task.spawn(function()
		for _, semi in ipairs(steps) do
			local s = getSound("jingle", NOTE, 8)
			s.PlaybackSpeed = 1.2 * 2 ^ (semi / 12)
			s.Volume = (volume or 0.45) * settings.sfxVolume
			s.TimePosition = 0
			s:Play()
			task.wait(interval or 0.09)
		end
	end)
end

function Sound.reward(rarityOrder: number)
	if rarityOrder >= 7 then
		Sound.jingle({ 0, 4, 7, 12, 16, 19, 24, 28 }, 0.08, 0.6)
	elseif rarityOrder >= 5 then
		Sound.jingle({ 0, 4, 7, 12, 16 }, 0.09, 0.5)
	elseif rarityOrder >= 3 then
		Sound.jingle({ 0, 7, 12 }, 0.1, 0.45)
	else
		Sound.jingle({ 0, 12 }, 0.1, 0.4)
	end
end

------------------------------------------------------------------------------------------
-- Musik-Sequenzer
------------------------------------------------------------------------------------------
local currentWorld: string? = nil
local step = 0
local accum = 0
local assetMusic: Sound? = nil

local function stopAsset()
	if assetMusic then
		assetMusic:Stop()
		assetMusic:Destroy()
		assetMusic = nil
	end
end

function Sound.setWorld(worldId: string)
	if worldId == currentWorld then
		return
	end
	currentWorld = worldId
	step = 0
	accum = 0
	stopAsset()
	local w = Worlds.ById[worldId]
	if w and w.music.assetId then
		local s = Instance.new("Sound")
		s.Name = "WorldMusic"
		s.SoundId = w.music.assetId
		s.Looped = true
		s.Volume = if settings.music then w.music.volume * settings.musicVolume * 2 else 0
		s.Parent = container()
		s:Play()
		assetMusic = s
	end
end

function Sound.currentWorld(): string?
	return currentWorld
end

local function tickMusic(dt: number)
	if not currentWorld or not settings.music or assetMusic then
		return
	end
	local w = Worlds.ById[currentWorld]
	if not w then
		return
	end
	local m = w.music
	local stepLength = 60 / m.tempo / 2
	accum += dt
	if accum < stepLength then
		return
	end
	accum = math.min(accum - stepLength, stepLength)
	step += 1
	local n = #m.pattern
	local i = ((step - 1) % n) + 1
	local vol = m.volume * settings.musicVolume
	local idx = m.pattern[i]
	if idx and idx > 0 and m.scale[idx] then
		local s = getSound("melody", NOTE, 6)
		s.PlaybackSpeed = m.root * 2 ^ (m.scale[idx] / 12)
		s.Volume = vol * 0.55
		s.TimePosition = 0
		s:Play()
	end
	local b = m.bass[i]
	if b and b > 0 and m.scale[b] then
		local s = getSound("bass", NOTE, 4)
		s.PlaybackSpeed = m.root * 0.5 * 2 ^ (m.scale[b] / 12)
		s.Volume = vol * 0.8
		s.TimePosition = 0
		s:Play()
	end
end

function Sound.applySettings(s: any)
	if type(s) ~= "table" then
		return
	end
	settings.music = s.music ~= false
	settings.musicVolume = tonumber(s.musicVolume) or 0.5
	settings.sfx = s.sfx ~= false
	settings.sfxVolume = tonumber(s.sfxVolume) or 0.7
	if assetMusic then
		local w = currentWorld and Worlds.ById[currentWorld]
		assetMusic.Volume = if settings.music and w then w.music.volume * settings.musicVolume * 2 else 0
	end
end

function Sound.start()
	RunService.Heartbeat:Connect(tickMusic)
end

Sound._tick = tickMusic

return Sound
