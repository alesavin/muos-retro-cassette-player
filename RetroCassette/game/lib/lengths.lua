-- Folder lengths for the library, measured only when wanted: once the box has
-- been still for DELAY seconds, the chosen folder (or single) and then the
-- others in view are measured one after another. A thread of its own lists every song under it, at any depth, and reads their lengths
-- (headers only, like the tape's). The total is kept for the rest of the run,
-- and so is every subfolder's on the way down and every song's, so opening a
-- measured folder shows its folders' and songs' lengths at once. Inside a
-- folder of songs, that folder is what's wanted.
local Durations = require("lib.durations")
local fs = require("lib.fs")

local Lengths = {}

Lengths.DELAY = 0.5

-- Jobs { id, root, cmd } in; results back: { path, seconds } for each song
-- (-1: unknown) and, once the whole tree is read, for each folder holding
-- songs, then { id, done }. A new job waiting stops the one under way; songs
-- already read are remembered by the thread, so going back is quicker.
local THREAD = [[
require("love.filesystem")
require("love.sound")
local probeSource, maxDecode, jobsName, resultsName, exts = ...
local Probe = loadstring(probeSource)()
local jobs = love.thread.getChannel(jobsName)
local results = love.thread.getChannel(resultsName)
]] .. Durations.MEASURE .. [[
local audio = {}
for e in exts:gmatch("%S+") do
	audio[e] = true
end
local known = {}
local function isSong(root, path)
	local ext = path:match("%.([^%./]+)$")
	if not ext or not audio[ext:lower()] then
		return false
	end
	-- Hidden files and folders are left out, like the library leaves them out.
	return not path:sub(#root + 1):find("/%.") and path:match("([^/]*)$"):sub(1, 1) ~= "."
end
while true do
	local job = jobs:demand()
	local p = io.popen(job.cmd)
	local paths = {}
	if p then
		for line in p:lines() do
			if isSong(job.root, line) then
				paths[#paths + 1] = line
			end
		end
		p:close()
	end
	local sums, stopped = {}, false
	for _, path in ipairs(paths) do
		if jobs:getCount() > 0 then
			stopped = true
			break
		end
		local d = known[path]
		if d == nil then
			d = measure(path) or -1
			known[path] = d
			results:push({ path = path, seconds = d })
			collectgarbage()
		end
		if d > 0 then
			-- Add it to every folder from its own up to the root.
			local dir = path:match("^(.*)/[^/]*$")
			while dir and #dir >= #job.root do
				sums[dir] = (sums[dir] or 0) + d
				dir = dir:match("^(.*)/[^/]*$")
			end
		end
	end
	if not stopped then
		for dir, sum in pairs(sums) do
			results:push({ path = dir, seconds = sum })
		end
		results:push({ id = job.id, done = true })
	end
end
]]

Lengths.THREAD = THREAD -- for the tests

local thread, jobs, results
local known = {} -- path (folder or song) -> seconds, or false: nothing to measure
local wanted, since -- what to measure next, and since when the box has been still
local work -- the measurement under way: { path, root, id }
local nextId = 0

function Lengths.init()
	local exts = {}
	for e in pairs(fs.AUDIO_EXT) do
		exts[#exts + 1] = e
	end
	thread = love.thread.newThread(THREAD)
	thread:start(Durations.probeSource(), Durations.MAX_DECODE, "rc_length_jobs", "rc_length_results", table.concat(exts, " "))
	jobs, results = love.thread.getChannel("rc_length_jobs"), love.thread.getChannel("rc_length_results")
end

-- The total length of a folder, single or song, once known, else nil.
function Lengths.get(path)
	return known[path] or nil
end

-- True once a folder, single or song has been measured, whether or not that
-- found a length.
function Lengths.measured(path)
	return known[path] ~= nil
end

-- What the library wants measured now: a folder or single's path, or nil.
-- still: when the box last moved; measuring waits until DELAY after that.
function Lengths.want(path, still)
	wanted, since = path, still
end

-- Starts a wanted measurement once its delay is up and picks up results.
-- Returns true when a length has just become known.
function Lengths.update(now)
	if not thread then
		return false
	end
	local err = thread:getError()
	if err and not Lengths.failed then
		Lengths.failed = true
		print("lengths thread: " .. err)
	end
	if wanted and known[wanted] == nil and not (work and work.path == wanted) and now - since >= Lengths.DELAY then
		nextId = nextId + 1
		-- The thread names folders without a trailing slash.
		local root = wanted:gsub("(.)/+$", "%1")
		work = { path = wanted, root = root, id = nextId }
		jobs:push({ id = nextId, root = root, cmd = fs.treeCommand(root) })
	end
	local changed = false
	local r = results:pop()
	while r do
		if r.done then
			if work and r.id == work.id then
				if known[work.root] == nil then
					known[work.root] = false -- no songs under it
				end
				known[work.path] = known[work.root]
				work = nil
			end
		else
			known[r.path] = r.seconds > 0 and r.seconds or false
			changed = true
		end
		r = results:pop()
	end
	return changed
end

-- "47:12", or "1:02:40" past an hour.
function Lengths.format(t)
	t = math.floor(t + 0.5)
	local h, m, s = math.floor(t / 3600), math.floor(t / 60) % 60, t % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%d:%02d", m, s)
end

return Lengths
