-- Reads track lengths on a background thread so the reels and the window scale
-- can show the whole tape without stalling the screen. Lengths come from file
-- headers (lib/probe.lua); only small files are ever decoded to find them.
local Durations = {}

-- Thread code shared with lib/lengths.lua: measure(path) gives a song's
-- length in seconds, or nil. Needs Probe and maxDecode in scope.
Durations.MEASURE = [[
local function measure(path)
	-- Headers first: a few kilobytes, whatever the file's size.
	local d = Probe.duration(path)
	if d then
		return d
	end
	-- Otherwise decode, which loads the file whole: small files only.
	local f = io.open(path, "rb")
	local size = f and f:seek("end") or math.huge
	if f then
		f:close()
	end
	if size > maxDecode then
		return nil
	end
	local ok, res = pcall(function()
		local f = io.open(path, "rb")
		local data = f:read("*a")
		f:close()
		return love.sound.newDecoder(love.filesystem.newFileData(data, path:match("([^/]+)$"))):getDuration()
	end)
	return ok and res or nil
end
]]

local THREAD = [[
require("love.filesystem")
require("love.sound")
local probeSource, maxDecode, jobsName, resultsName = ...
local Probe = loadstring(probeSource)()
local jobs = love.thread.getChannel(jobsName)
local results = love.thread.getChannel(resultsName)
]] .. Durations.MEASURE .. [[
while true do
	local job = jobs:demand()
	results:push({ tape = job.tape, index = job.index, duration = measure(job.path) or -1 })
	collectgarbage()
end
]]

-- Files the thread may decode whole when their header doesn't give a length.
Durations.MAX_DECODE = 32 * 1024 * 1024

-- lib/probe.lua's source, handed to the thread (threads don't share modules).
function Durations.probeSource()
	local src = love.filesystem.read("lib/probe.lua")
	if not src then
		local path = package.searchpath("lib.probe", package.path)
		local f = path and io.open(path, "rb")
		src = f and f:read("*a")
		if f then
			f:close()
		end
	end
	return src
end

local thread, jobs, results
local generation = 0

-- Jobs { tape, index, path, name } on the jobs channel, results
-- { tape, index, duration (-1: unknown) } back.
function Durations.init()
	thread = love.thread.newThread(THREAD)
	thread:start(Durations.probeSource(), Durations.MAX_DECODE, "rc_duration_jobs", "rc_duration_results")
	jobs, results = love.thread.getChannel("rc_duration_jobs"), love.thread.getChannel("rc_duration_results")
end

-- Queues every track on the tape; results for older tapes are ignored.
function Durations.probe(tape)
	generation = generation + 1
	jobs:clear()
	results:clear()
	for i, tr in ipairs(tape.tracks) do
		jobs:push({
			tape = generation,
			index = i,
			path = tr.path,
			name = tr.path:match("([^/]+)$"),
		})
	end
end

-- Applies finished results to the tape; returns true if any arrived.
function Durations.update(tape)
	local err = thread:getError()
	if err and not Durations.failed then
		Durations.failed = true
		print("durations thread: " .. err)
	end
	local changed = false
	local r = results:pop()
	while r do
		if tape and r.tape == generation and r.duration > 0 then
			tape:setDuration(r.index, r.duration)
			changed = true
		end
		r = results:pop()
	end
	return changed
end

return Durations
