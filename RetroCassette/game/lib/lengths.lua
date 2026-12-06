-- Album lengths for the library, measured only when wanted: once the
-- selection has rested on an album (or a single) for DELAY seconds, its songs
-- are measured on a thread of their own (headers only, like the tape's), and
-- the total is kept for the rest of the run. Moving on cancels a measurement
-- under way. Each song's own length is kept too, so an open album shows its
-- songs' lengths: inside an album, the album itself is what's wanted.
local Durations = require("lib.durations")
local fs = require("lib.fs")

local Lengths = {}

Lengths.DELAY = 0.5

local thread, jobs, results
local cache = {} -- path -> seconds, or false when it has no songs to measure
local songs = {} -- song path -> seconds, for every song measured
local wanted, wantedKind, since -- the selection, and when it was chosen
local work -- the measurement under way: { path, id, count, got, sum }
local nextId = 0

function Lengths.init()
	thread, jobs, results = Durations.startThread("rc_length_jobs", "rc_length_results")
end

-- The total length of an album folder or single, or of a song in a measured
-- album, once known, else nil.
function Lengths.get(path)
	return cache[path] or songs[path] or nil
end

-- What the library has selected now: kind "dir" (an album), "file" (a
-- single) or nil for nothing worth measuring.
function Lengths.want(path, kind, now)
	if not kind then
		path = nil
	end
	if path == wanted then
		return
	end
	wanted, wantedKind, since = path, kind, now
	if work and work.path ~= path then
		jobs:clear()
		work = nil
	end
end

local function start(path, kind)
	local paths = {}
	if kind == "file" then
		paths[1] = path
	else
		local _, files = fs.list(path)
		for i, f in ipairs(files) do
			paths[i] = fs.join(path, f)
		end
	end
	if #paths == 0 then
		cache[path] = false
		return
	end
	nextId = nextId + 1
	work = { path = path, id = nextId, count = #paths, got = 0, sum = 0, paths = paths }
	for i, p in ipairs(paths) do
		jobs:push({ tape = nextId, index = i, path = p, name = fs.basename(p) })
	end
end

-- Starts a wanted measurement once its delay is up and picks up results.
-- Returns true when a length (an album's or a song's) has just become known.
function Lengths.update(now)
	if not thread then
		return false
	end
	local err = thread:getError()
	if err and not Lengths.failed then
		Lengths.failed = true
		print("lengths thread: " .. err)
	end
	if wanted and cache[wanted] == nil and not work and now - since >= Lengths.DELAY then
		start(wanted, wantedKind)
	end
	local changed = false
	local r = results:pop()
	while r do
		if work and r.tape == work.id then
			work.got = work.got + 1
			if r.duration > 0 then
				work.sum = work.sum + r.duration
				songs[work.paths[r.index]] = r.duration
				changed = true
			end
			if work.got == work.count then
				cache[work.path] = work.sum > 0 and work.sum or false
				work = nil
				changed = true
			end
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
