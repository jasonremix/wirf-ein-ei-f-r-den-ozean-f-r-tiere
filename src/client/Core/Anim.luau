--!strict
-- Kleiner Animations-Planer: zeitbasierte Abläufe (Flug, Spritzer, Arm-Schwung) werden pro Frame
-- über RunService.Heartbeat fortgeschrieben. Tests treiben die Zeit über Anim.tick(dt).

local RunService = game:GetService("RunService")

local Signal = require(script.Parent.Signal)

local Anim = {}

export type Handle = { cancelled: boolean, cancel: (Handle) -> () }

type Job = {
	duration: number,
	elapsed: number,
	step: (alpha: number, elapsed: number, dt: number) -> (),
	done: (() -> ())?,
	handle: Handle,
}

local jobs: { Job } = {}

local function cancel(self: Handle)
	self.cancelled = true
end

-- step(alpha 0..1, vergangene Sekunden, dt); done() nach Ablauf (nicht bei Abbruch)
function Anim.run(duration: number, step: (number, number, number) -> (), done: (() -> ())?): Handle
	local handle: Handle = { cancelled = false, cancel = cancel }
	table.insert(jobs, { duration = math.max(duration, 1e-3), elapsed = 0, step = step, done = done, handle = handle })
	return handle
end

-- Nach einer Verzögerung ausführen (über denselben Takt, damit Tests deterministisch bleiben)
function Anim.after(seconds: number, fn: () -> ()): Handle
	return Anim.run(seconds, function() end, fn)
end

function Anim.tick(dt: number)
	if #jobs == 0 then
		return
	end
	local list = jobs
	jobs = {}
	local keep: { Job } = {}
	for _, job in ipairs(list) do
		if not job.handle.cancelled then
			job.elapsed += dt
			local alpha = math.min(1, job.elapsed / job.duration)
			local ok, err = pcall(job.step, alpha, job.elapsed, dt)
			if not ok then
				Signal.reportError("[Anim] " .. tostring(err))
				job.handle.cancelled = true
			elseif alpha >= 1 then
				if job.done then
					local ok2, err2 = pcall(job.done)
					if not ok2 then
						Signal.reportError("[Anim] " .. tostring(err2))
					end
				end
			else
				table.insert(keep, job)
			end
		end
	end
	-- Während des Ticks neu gestartete Abläufe anhängen
	for _, job in ipairs(jobs) do
		table.insert(keep, job)
	end
	jobs = keep
end

function Anim.count(): number
	return #jobs
end

function Anim.clear()
	table.clear(jobs)
end

function Anim.init()
	RunService.Heartbeat:Connect(Anim.tick)
end

-- Weiche Kurven
function Anim.easeOut(a: number): number
	return 1 - (1 - a) ^ 3
end

function Anim.easeInOut(a: number): number
	return if a < 0.5 then 4 * a ^ 3 else 1 - (-2 * a + 2) ^ 3 / 2
end

return Anim
