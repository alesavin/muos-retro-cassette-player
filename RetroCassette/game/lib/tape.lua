-- One side of a tape: the folder's tracks laid end to end with short blank gaps,
-- on a single timeline measured in seconds.
local Tape = {}
Tape.__index = Tape

-- Blank tape between songs. The music sensor finds songs by these gaps.
Tape.GAP = 4
-- Length assumed for a track until its real duration is known.
Tape.DEFAULT_DURATION = 210

-- What a tape with sides this long (in seconds) is sold as: "C60" has two
-- sides of 30 minutes. The shortest usual tape the side fits on; past C120,
-- the next ten minutes.
function Tape.size(side)
	local minutes = 2 * side / 60
	for _, c in ipairs({ 46, 60, 90, 120 }) do
		if minutes <= c then
			return "C" .. c
		end
	end
	return string.format("C%d", math.ceil(minutes / 10) * 10)
end

function Tape.new(paths)
	local self = setmetatable({ tracks = {} }, Tape)
	for i, p in ipairs(paths) do
		self.tracks[i] = { path = p }
	end
	self:layout()
	return self
end

-- True when the tape holds exactly these songs, in this order.
function Tape:hasPaths(paths)
	if #paths ~= #self.tracks then
		return false
	end
	for i, p in ipairs(paths) do
		if self.tracks[i].path ~= p then
			return false
		end
	end
	return true
end

function Tape:estimate()
	local sum, n = 0, 0
	for _, tr in ipairs(self.tracks) do
		if tr.duration and not tr.bad then
			sum, n = sum + tr.duration, n + 1
		end
	end
	return n > 0 and sum / n or Tape.DEFAULT_DURATION
end

-- Lays the tracks out on the tape. version changes every time, so a player
-- holding a position can tell the layout moved under it.
function Tape:layout()
	self.version = (self.version or 0) + 1
	local est = self:estimate()
	local t = 0
	for i, tr in ipairs(self.tracks) do
		tr.start = t
		tr.length = tr.bad and 0 or tr.duration or est
		t = t + tr.length
		if i < #self.tracks then
			t = t + Tape.GAP
		end
	end
	self.length = t
end

function Tape:setDuration(i, d)
	local tr = self.tracks[i]
	if tr and d and d > 0 and tr.duration ~= d then
		tr.duration = d
		self:layout()
	end
end

-- An unreadable file takes up no tape.
function Tape:markBad(i)
	self.tracks[i].bad = true
	self:layout()
end

-- Returns the track at tape position t, the offset into it, and whether t is
-- on blank tape. In a gap it returns the upcoming track; past the end, the last one.
function Tape:locate(t)
	for i, tr in ipairs(self.tracks) do
		if t < tr.start + tr.length then
			if t < tr.start then
				return i, 0, true
			end
			return i, t - tr.start, false
		end
	end
	local n = #self.tracks
	return n, self.tracks[n].length, true
end

-- Start and index of the next song after t, or nil on the last one.
function Tape:nextStart(t)
	for i, tr in ipairs(self.tracks) do
		if tr.start > t + 0.01 then
			return tr.start, i
		end
	end
	return nil
end

-- Start and index of the current song, or of the previous one when t is in
-- its first 3 seconds.
function Tape:prevStart(t)
	local target, index = 0, 1
	for i, tr in ipairs(self.tracks) do
		if tr.start <= t - 3 then
			target, index = tr.start, i
		end
	end
	return target, index
end

return Tape
