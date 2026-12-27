-- Headless tests for the parts that don't need a screen.
-- Run from the repo root: luajit tests/run.lua
package.path = "RetroCassette/game/?.lua;" .. package.path

-- Minimal stand-in for a LÖVE audio source.
local function fakeSource(duration)
	local s = { pos = 0, playing = false, duration = duration, pitch = 1 }
	function s:play() self.playing = true end
	function s:pause() self.playing = false end
	function s:stop() self.playing = false end
	function s:release() end
	function s:isPlaying() return self.playing end
	function s:tell() return self.pos end
	function s:seek(t) self.pos = t end
	function s:getDuration() return self.duration end
	function s:setVolume() end
	function s:setPitch(p) self.pitch = p end
	return s
end

local fs = require("lib.fs")
local Browser = require("lib.browser")
local Deck = require("lib.deck")
local Tape = require("lib.tape")
local Style = require("lib.style")
local Probe = require("lib.probe")
local Memory = require("lib.memory")
local Battery = require("lib.battery")
local Lengths = require("lib.lengths")
local Update = require("lib.update")

local failures, count = 0, 0
local function check(name, cond)
	count = count + 1
	if not cond then
		failures = failures + 1
		print("FAIL " .. name)
	end
end

-- fs helpers
check("basename", fs.basename("/mnt/sdcard/MUSIC/Album/") == "Album")
check("parent", fs.parent("/mnt/sdcard/MUSIC/Album") == "/mnt/sdcard/MUSIC")
check("parent of top", fs.parent("/mnt") == "/")
check("stem", fs.stem("01 - Song.name.mp3") == "01 - Song.name")
check("isAudio", fs.isAudio("a.FLAC") and not fs.isAudio("cover.jpg"))
check("music roots from muOS mounts", table.concat(fs.candidateRoots("/mnt/sdcard:/mnt/mmc"), ",") == "/mnt/sdcard/MUSIC,/mnt/mmc/MUSIC")
check("music roots: other mounts first, defaults kept", table.concat(fs.candidateRoots("/mnt/usb:"), ",") == "/mnt/usb/MUSIC,/mnt/mmc/MUSIC,/mnt/sdcard/MUSIC")
check("card labels", fs.rootLabel("/mnt/mmc/MUSIC") == "SD1 · MUSIC" and fs.rootLabel("/mnt/sdcard/MUSIC") == "SD2 · MUSIC" and fs.rootLabel("/mnt/mmcx/MUSIC") == "MUSIC")
check("music roots without muOS: SD1 first", table.concat(fs.candidateRoots(nil), ",") == "/mnt/mmc/MUSIC,/mnt/sdcard/MUSIC")

-- Build a temporary music tree.
local tmp = os.tmpname()
os.remove(tmp)
local function sh(cmd) assert(os.execute(cmd) == 0 or true) end
sh("mkdir -p '" .. tmp .. "/Albums/Side B' '" .. tmp .. "/.hidden'")
for _, f in ipairs({ "b.mp3", "A.ogg", "bad.mp3", "notes.txt", "it's.wav" }) do
	local h = io.open(tmp .. "/Albums/" .. f, "wb"); h:write("x"); h:close()
end

local dirs, files = fs.list(tmp .. "/Albums")
check("list dirs", #dirs == 1 and dirs[1] == "Side B")
check("list files sorted, audio only", table.concat(files, ",") == "A.ogg,b.mp3,bad.mp3,it's.wav")
check("isDir", fs.isDir(tmp) and not fs.isDir(tmp .. "/nope"))

-- Browser navigation
local b = Browser.new({ tmp })
b:openRoots()
check("single root opens directly", b.path == tmp and #b.entries == 1)
check("hidden folders skipped", b.entries[1].name == "Albums")
b:activate()
check("open folder", b.path == tmp .. "/Albums" and b.entries[1].kind == "dir")
b:move(-1, true)
check("wrap to last", b.entries[b.sel].name == "it's.wav")
b:move(-2, false)
local queue, index = b:activate()
check("queue of files", queue and #queue == 4 and index == 2)
b:back()
check("back selects folder", b.path == tmp and b.entries[b.sel].name == "Albums")
b:back()
check("back at root stays", b.path == tmp)

-- Songs loose at the top of a MUSIC folder are singles: each one a tape of its own.
do
	local root = tmp .. "/singles"
	sh("mkdir -p '" .. root .. "/Album'")
	for _, f in ipairs({ "one.mp3", "two.mp3", "Album/x.mp3", "Album/y.mp3" }) do
		local h = io.open(root .. "/" .. f, "wb"); h:write("x"); h:close()
	end
	local bs = Browser.new({ root })
	bs:openRoots()
	bs.sel = 3 -- Album, one.mp3, two.mp3
	local q, i = bs:playSelection()
	check("single plays alone", q and #q == 1 and q[1] == root .. "/two.mp3" and i == 1)
	check("isSingle", bs:isSingle(root .. "/two.mp3") and not bs:isSingle(root .. "/Album/x.mp3"))
	bs:open(root .. "/Album")
	bs.sel = 2
	q, i = bs:playSelection()
	check("album song plays the album", q and #q == 2 and i == 2)
end

-- Song lengths from headers, on files built byte by byte.
do
	local function le(n, bytes)
		local t = {}
		for i = 1, bytes do
			t[i] = string.char(n % 256)
			n = math.floor(n / 256)
		end
		return table.concat(t)
	end
	local function write(name, data)
		local path = os.tmpname() .. name
		local f = assert(io.open(path, "wb"))
		f:write(data)
		f:close()
		return path
	end
	-- WAV: 44.1 kHz stereo 16-bit, 2.5 s of samples.
	local n = 44100 * 4 * 2.5
	local wav = write(".wav", "RIFF" .. le(36 + n, 4) .. "WAVEfmt " .. le(16, 4) .. le(1, 2) .. le(2, 2)
		.. le(44100, 4) .. le(176400, 4) .. le(4, 2) .. le(16, 2) .. "data" .. le(n, 4) .. string.rep("\0", n))
	check("probe: wav", math.abs(Probe.duration(wav) - 2.5) < 1e-6)
	-- FLAC: STREAMINFO with 48 kHz and 4,800,000 samples = 100 s.
	local si = string.rep("\0", 10) .. string.char(0x0B, 0xB8, 0x01, 0xF0, 0x00, 0x49, 0x3E, 0x00) .. string.rep("\0", 16)
	local flac = write(".flac", "fLaC" .. string.char(0x80, 0, 0, 34) .. si)
	check("probe: flac", math.abs(Probe.duration(flac) - 100) < 1e-6)
	-- MP3: constant 128 kbps, MPEG-1 Layer III 44.1 kHz frames, 160,000 bytes = 10 s.
	local frame = string.char(0xFF, 0xFB, 0x90, 0x00)
	local mp3 = write(".mp3", frame .. string.rep("\0", 160000 - 4))
	check("probe: cbr mp3", math.abs(Probe.duration(mp3) - 10) < 1e-6)
	check("probe: not audio", Probe.duration(write(".txt", "hello")) == nil)
	os.remove(wav)
	os.remove(flac)
	os.remove(mp3)
end

-- Memory guard: a song may take at most 40% of the free memory.
do
	local path = os.tmpname()
	local f = io.open(path, "wb"); f:write(string.rep("x", 1000)); f:close()
	local available = Memory.available
	Memory.available = function() return 2600 end
	check("memory: fits", Memory.fits(path))
	Memory.available = function() return 2400 end
	check("memory: too big is skipped", not Memory.fits(path))
	Memory.available = function() return nil end
	check("memory: unknown free memory allows it", Memory.fits(path))
	check("memory: missing file fails", not Memory.fits(path .. ".missing"))
	Memory.available = available
	os.remove(path)
end

-- Letter jumps
check("initials", Browser.initial("kind of blue") == "K" and Browser.initial("'86 Mix") == "#" and Browser.initial("Ёлка") == "Ё")
do
	local lb = Browser.new({})
	lb.entries = {}
	for _, n in ipairs({ "Amber", "Apple", "Blue", "Bright", "Bronze", "Cold", "Zero" }) do
		lb.entries[#lb.entries + 1] = { kind = "dir", name = n }
	end
	lb.sel = 2
	lb:jumpLetter(1)
	check("jump to next letter", lb.sel == 3)
	lb:jumpLetter(1)
	check("jump again", lb.sel == 6)
	lb.sel = 5
	lb:jumpLetter(-1)
	check("back to start of this letter", lb.sel == 3)
	lb:jumpLetter(-1)
	check("then to the previous letter", lb.sel == 1)
	lb.sel = 7
	lb:jumpLetter(1)
	check("no letter after the last", lb.sel == 7)
end

-- Tape styles
check("hash is stable", Style.hash("Kind of Blue") == Style.hash("Kind of Blue") and Style.hash("a") ~= Style.hash("b"))
check("same name, same style", Style.of("Road Trip '86") == Style.of("Road Trip '86"))
do
	local shells, fonts, valid = {}, {}, true
	for i = 1, 200 do
		local st = Style.of("Album " .. i)
		shells[st.shell.name], fonts[st.font] = true, true
		valid = valid and st.paper and st.ink and st.stripe and math.abs(st.tilt) < 0.02
	end
	local ns, nf = 0, 0
	for _ in pairs(shells) do ns = ns + 1 end
	for _ in pairs(fonts) do nf = nf + 1 end
	check("styles are complete", valid)
	check("names spread over every shell and font", ns == #Style.SHELLS and nf == #Style.FONTS)
end

-- Tape timeline
local tape = Tape.new({ "a", "b", "c" })
check("estimated layout", tape.length == 3 * Tape.DEFAULT_DURATION + 2 * Tape.GAP)
tape:setDuration(1, 100)
tape:setDuration(2, 50)
check("unknown track uses average", tape.tracks[3].length == 75)
check("starts include gaps", tape.tracks[2].start == 104 and tape.tracks[3].start == 158)
local i, off, blank = tape:locate(120)
check("locate in song", i == 2 and off == 16 and not blank)
i, off, blank = tape:locate(102)
check("locate in gap", i == 2 and blank)
check("next start", tape:nextStart(10) == 104 and tape:nextStart(160) == nil)
check("prev start: restart song", tape:prevStart(120) == 104)
check("prev start: previous song", tape:prevStart(105) == 0)

-- Deck transport. Sources are fakes keyed by path; "bad" can't be opened.
local sources = {}
local function newDeck()
	sources = {}
	return Deck.new({
		open = function(path)
			if path == "bad" then return nil end
			sources[path] = fakeSource(path == "a" and 100 or 50)
			return sources[path], { release = function() end }
		end,
	})
end
local d = newDeck()
d:insert(Tape.new({ "a", "b" }), 0)
d:press("play")
d:update(0.01)
check("play starts the first song", d.mode == "play" and sources.a.playing)
sources.a.pos = 40
d:update(0.01)
check("tape follows the song", d.t == 40)

d:press("play")
check("play again pauses", d.mode == "pause" and not sources.a.playing and d:keysDown().play == 0.5 and d:headEngaged())
d:update(1)
check("pause keeps position", d.t == 40)
d:press("play")
d:update(0.01)
check("play resumes from pause", d.mode == "play" and sources.a.playing and sources.a.pos == 40)
d:press("play")
d:press("stop")
check("stop from pause", d.mode == "stop" and not d:headEngaged())
d:press("play")
d:update(0.01)
d:press("stop")
check("stop silences, keeps position", d.mode == "stop" and not sources.a.playing and d.t == 40)
check("stop again ejects", d:press("stop") == "eject")
d:press("ff")
check("ff latches while stopped", d.mode == "ff")
d:update(1)
check("ff winds", d.t > 40 and not sources.a.playing)
d:press("play")
d:update(0.01)
check("play from wound position", sources.a.playing and math.abs(sources.a.pos - d.t) < 1e-6)

-- AMS: tap FF while playing winds to the next song, then plays it.
d:press("ff")
d:update(0.1)
check("held ff cues at higher pitch", sources.a.pitch == Deck.CUE_RATE and d:keysDown().ff == 1)
d:release("ff")
check("tap ff starts music sensor", d.mode == "ams" and d.amsTarget == d.tape.tracks[2].start)
for _ = 1, 100 do d:update(0.1) end
check("ams lands on next song and plays", d.mode == "play" and d.srcIndex == 2 and sources.b.playing)

-- Tap REW early in a song goes back to the previous song.
sources.b.pos = 1
d:update(0.01)
d:press("rew")
check("held rew reviews muted", not sources.b.playing and d:keysDown().rew == 1)
d:release("rew")
check("tap rew goes to previous song", d.mode == "ams" and d.amsTarget == 0)

-- Holding FF longer winds faster: 3x with sound, then 10x, 30x and 120x muted.
do
	local dh = newDeck()
	dh:insert(Tape.new({ "a", "b" }), 0)
	dh:press("play")
	dh:update(0.01)
	dh:press("ff")
	dh:update(0.5)
	check("hold ff: 3x with sound", sources.a.playing and sources.a.pitch == Deck.CUE_RATE)
	for _ = 1, 10 do dh:update(0.1) end
	check("hold ff: still 3x with sound at 1.5 s", sources.a.playing and dh:holdRate() == Deck.CUE_RATE)
	for _ = 1, 5 do dh:update(0.1) end
	check("hold ff: 10x muted after 2 s", not sources.a.playing and dh:holdRate() == 10)
	local t = dh.t
	for _ = 1, 10 do dh:update(0.1) end
	check("hold ff: 30x after 3 s", dh:holdRate() == 30 and dh.t > t + 9)
	dh:release("ff")
	dh:update(0.01)
	check("release: plays on from there", dh.mode == "play" and sources.a.playing and sources.a.pitch == 1)
	dh:press("ff")
	dh.holdStart = dh.clock - 4 -- held for 4 s
	check("hold ff: 120x after 4 s", dh:holdRate() == 120)
	dh:release("ff")
end

-- Folder lengths: the thread reads every song under a folder, at any depth,
-- and gives the total of each folder on the way down. Run here with stand-in
-- channels; FLAC headers of 100 s each.
do
	local root = os.tmpname()
	os.remove(root)
	sh("mkdir -p '" .. root .. "/one/two/three/four' '" .. root .. "/one/.hidden'")
	local si = string.rep("\0", 10) .. string.char(0x0B, 0xB8, 0x01, 0xF0, 0x00, 0x49, 0x3E, 0x00) .. string.rep("\0", 16)
	for _, f in ipairs({ "one/a.flac", "one/two/b.flac", "one/two/three/four/1.flac", "one/.hidden/x.flac", "one/two/.y.flac", "one/notes.txt" }) do
		local h = io.open(root .. "/" .. f, "wb"); h:write("fLaC" .. string.char(0x80, 0, 0, 34) .. si); h:close()
	end
	local queue = { { id = 1, root = root .. "/one", cmd = fs.treeCommand(root .. "/one") } }
	local out = {}
	local channels = {
		jobs = {
			demand = function() return table.remove(queue, 1) or error("no more jobs", 0) end,
			getCount = function() return #queue end,
		},
		results = { push = function(_, r) out[#out + 1] = r end },
	}
	package.preload["love.filesystem"] = function() end
	package.preload["love.sound"] = function() end
	local savedLove = love
	love = { thread = { getChannel = function(name) return channels[name] end } }
	local probeFile = io.open("RetroCassette/game/lib/probe.lua", "rb")
	local probeSource = probeFile:read("*a")
	probeFile:close()
	local ok, err = pcall(assert(loadstring(Lengths.THREAD)), probeSource, 0, "jobs", "results", "flac mp3")
	love = savedLove
	local got, done = {}, false
	for _, r in ipairs(out) do
		if r.done then done = true else got[r.path:sub(#root + 2)] = r.seconds end
	end
	check("lengths thread ran to the end", not ok and err == "no more jobs" and done)
	check("lengths: folder totals at any depth", got["one"] == 300 and got["one/two"] == 200
		and got["one/two/three"] == 100 and got["one/two/three/four"] == 100)
	check("lengths: each song too", got["one/a.flac"] == 100 and got["one/two/three/four/1.flac"] == 100)
	check("lengths: hidden files and other files left out", got["one/.hidden"] == nil and got["one/.hidden/x.flac"] == nil
		and got["one/two/.y.flac"] == nil and got["one/notes.txt"] == nil)
	sh("rm -rf '" .. root .. "'")
end

check("album length format", Lengths.format(59.6) == "1:00" and Lengths.format(2832) == "47:12" and Lengths.format(3760) == "1:02:40")

-- What the box wants measured: the chosen tape, the others in view, then the
-- folder of songs shown.
do
	local root = tmp .. "/singles" -- Album (x, y), one.mp3, two.mp3
	local bm = Browser.new({ root })
	bm:openRoots()
	bm.sel = 3
	local done, order = {}, {}
	local function measured(p) return done[p] end
	for _ = 1, 4 do
		local p = bm:nextToMeasure(measured)
		order[#order + 1] = p and p:sub(#root + 2) or "-"
		if p then done[p] = true end
	end
	check("measure: chosen first, then from the top", table.concat(order, ",") == "two.mp3,Album,one.mp3,-")
	bm:open(root .. "/Album")
	check("measure: a measured folder needs no more", bm:nextToMeasure(measured) == nil)
	done = {}
	check("measure: songs come with their folder", bm:nextToMeasure(measured) == root .. "/Album")
	bm.entries = {}
	check("measure: nothing in an empty box", bm:nextToMeasure(measured) == nil)

	-- The tape a noted song is on.
	local paths, i = bm:tapeWith(root .. "/Album/y.mp3")
	check("tape with a song: its album", paths and #paths == 2 and i == 2)
	paths, i = bm:tapeWith(root .. "/one.mp3")
	check("tape with a song: a single alone", paths and #paths == 1 and i == 1)
	check("tape with a song: gone, or outside the music", bm:tapeWith(root .. "/Album/z.mp3") == nil
		and bm:tapeWith(root .. "/Nope/z.mp3") == nil and bm:tapeWith(tmp .. "/Albums/b.mp3") == nil)
end

-- The noted tape survives a restart; a torn or empty note is no tape.
do
	local Settings = require("lib.settings")
	local files, writes, old = {}, 0, love
	love = { filesystem = {
		getInfo = function(n) return files[n] end,
		read = function(n) return files[n] end,
		write = function(n, s) files[n] = s; writes = writes + 1 end,
	} }
	check("noted tape: none at first", Settings.loadTape() == nil)
	Settings.saveTape("/m/It's = 100%.mp3", 312.04)
	Settings.saveTape("/m/It's = 100%.mp3", 312.04)
	local p, o = Settings.loadTape()
	check("noted tape: path and place", p == "/m/It's = 100%.mp3" and o == 312 and writes == 1)
	files["tape.txt"] = "312.0\n/m/It"
	check("noted tape: torn", Settings.loadTape() == nil)
	Settings.saveTape(nil)
	check("noted tape: cleared", Settings.loadTape() == nil)
	love = old
end

-- Put back paused, deep in a song whose length isn't known yet.
do
	local dp = newDeck()
	local t = Tape.new({ "a", "b", "c" })
	dp:insertPaused(t, 2, 1500)
	check("put back: paused in the right song", dp.mode == "pause" and dp:currentTrack().path == "b")
	t:setDuration(2, 3000)
	t:setDuration(1, 60)
	dp:update(0.01)
	check("put back: stays there as lengths come in", dp:currentTrack().path == "b" and math.abs(dp.t - 1564) < 0.01)
end

check("tape sizes", Tape.size(20 * 60) == "C46" and Tape.size(30 * 60) == "C60" and Tape.size(31 * 60) == "C90"
	and Tape.size(60 * 60) == "C120" and Tape.size(61 * 60) == "C130")

-- A tape knows whether it holds a given list of songs.
check("tape has these paths", Tape.new({ "a", "b" }):hasPaths({ "a", "b" }))
check("tape: other order or length", not Tape.new({ "a", "b" }):hasPaths({ "b", "a" }) and not Tape.new({ "a", "b" }):hasPaths({ "a" }))

-- Leaving the player while FF is held ends the cue without a skip.
do
	local dl = newDeck()
	dl:insert(Tape.new({ "a", "b" }), 0)
	dl:press("play")
	dl:update(0.01)
	dl:press("ff")
	dl:update(0.1)
	dl:letGo()
	dl:release("ff")
	dl:update(0.1)
	check("let go: plays on, no skip", dl.mode == "play" and not dl.hold and dl:currentTrack().path == "a")
end

-- End of a song runs into the gap, then the next song; end of tape stops.
d = newDeck()
d:insert(Tape.new({ "a", "b" }), 0)
d:press("play")
d:update(0.01)
sources.a.playing = false
d:update(0.01)
check("song end enters gap", d.mode == "play" and select(3, d.tape:locate(d.t)))
for _ = 1, 50 do d:update(0.1) end
check("gap leads to next song", sources.b and sources.b.playing)
sources.b.playing = false
for _ = 1, 3 do d:update(0.1) end
check("end of tape stops and pops PLAY", d.mode == "stop" and d.t == d.tape.length and d:keysDown().play == 0)

-- Putting the tape in at a later song survives the real lengths arriving.
d = newDeck()
local t3 = Tape.new({ "a", "b", "c" })
d:insert(t3, t3.tracks[2].start)
d:press("play")
d:update(0.01)
check("starts the chosen song", d.srcIndex == 2 and sources.b.playing and sources.b.pos == 0)
t3:setDuration(1, 30)
t3:setDuration(3, 70)
d:update(0.01)
check("position follows the layout", d.t == t3.tracks[2].start and d:currentTrack() == t3.tracks[2])
d:press("stop")
t3:setDuration(1, 20)
d:update(0.01)
check("stopped position follows too", d.t == t3.tracks[2].start)

-- D-pad skip: straight to the next / previous song, keeping play or pause.
d = newDeck()
local t4 = Tape.new({ "a", "b", "c" })
d:insert(t4, 0)
d:press("play")
d:update(0.01)
sources.a.pos = 20
d:update(0.01)
check("skip forward", d:skip(1) and d.t == t4.tracks[2].start and d:tapeSpeed() > 0 and d:winding())
d:update(0.01)
check("skip keeps playing the new song", d.mode == "play" and d.srcIndex == 2 and sources.b.playing and sources.b.pos == 0)
sources.b.pos = 10
d:update(0.01)
check("skip back restarts the song", d:skip(-1) and d.t == t4.tracks[2].start)
d:update(0.01)
check("skip back again goes to the previous song", d:skip(-1) and d.t == 0)
d:press("play")
check("skip while paused stays paused", d:skip(1) and d.mode == "pause" and d.t == t4.tracks[2].start)
d:update(1)
check("whir ends", d:tapeSpeed() == 0 and not d:winding())
d:skip(1)
check("no skip past the last song", not d:skip(1) and d.t == t4.tracks[3].start)
d:press("ff")
check("no skip while winding", not d:skip(-1))

-- While a song's file is still being read, PLAY is down and the deck waits.
do
	sources = {}
	local waits = 3
	local dl = Deck.new({
		open = function(path)
			if waits > 0 then
				waits = waits - 1
				return nil, "pending"
			end
			sources[path] = fakeSource(50)
			return sources[path], { release = function() end }
		end,
	})
	dl:insert(Tape.new({ "a", "b" }), 0)
	dl:press("play")
	dl:update(0.2)
	check("loading: waits for the file", dl:loading() and dl.t == 0 and not sources.a)
	local early = dl:keysDown().play
	dl:update(0.4)
	check("loading: PLAY sinks and the head rises", dl:keysDown().play > early and dl:headPosition() > 0.1 and dl:headPosition() < 1)
	dl:update(0.1)
	dl:update(0.1)
	check("loading: plays once ready", not dl:loading() and sources.a.playing and dl:keysDown().play == 1 and dl:headPosition() == 1)
	waits = 2
	dl:press("stop")
	check("loading state ends on stop", not dl:loading())
end
do
	local fetched = {}
	local dp = Deck.new({
		open = function(path)
			sources[path] = fakeSource(50)
			return sources[path], { release = function() end }
		end,
		prefetch = function(path) fetched[#fetched + 1] = path end,
	})
	dp:insert(Tape.new({ "a", "b", "c" }), 0)
	dp:press("play")
	dp:update(0.01)
	check("reads the next song ahead", fetched[1] == "b")
end

-- Unreadable files are skipped as blank tape.
d = newDeck()
d:insert(Tape.new({ "bad", "b" }), 0)
d:press("play")
for _ = 1, 200 do d:update(0.1) end
check("unreadable file skipped", sources.b and sources.b.playing)

d:setVolume(2)
check("volume clamps", d.volume == 1)

-- Battery: a fake sysfs with a charger and a battery.
do
	local sys = tmp .. "/power_supply"
	sh("mkdir -p '" .. sys .. "/axp-usb' '" .. sys .. "/axp-battery'")
	local function put(path, text)
		local h = io.open(path, "w"); h:write(text .. "\n"); h:close()
	end
	put(sys .. "/axp-usb/type", "USB")
	put(sys .. "/axp-battery/type", "Battery")
	put(sys .. "/axp-battery/capacity", "73")
	put(sys .. "/axp-battery/status", "Discharging")
	Battery.SYSFS = sys
	local noEnv = function() return nil end
	check("battery found by scanning", Battery.find(noEnv))
	check("battery read", Battery.update(0) and Battery.level == 73 and not Battery.charging)
	put(sys .. "/axp-battery/capacity", "72")
	check("battery not re-read before the poll", not Battery.update(10) and Battery.level == 73)
	check("battery re-read after the poll", Battery.update(Battery.POLL) and Battery.level == 72)
	check("battery unchanged: no redraw", not Battery.update(2 * Battery.POLL))
	put(sys .. "/axp-battery/status", "Charging")
	check("battery charging from status", Battery.update(3 * Battery.POLL) and Battery.charging)
	local phase = Battery.phase
	check("charging segment moves", Battery.update(3 * Battery.POLL + Battery.STEP) and Battery.phase == (phase + 1) % Battery.STEPS)
	check("charging segment waits for its step", not Battery.update(3 * Battery.POLL + Battery.STEP * 1.5))
	check("battery colours", select(1, Battery.color(10)) > 0.9 and select(2, Battery.color(30)) > 0.7 and select(2, Battery.color(80)) > 0.8 and select(1, Battery.color(80)) < 0.5)
	-- The files muOS names win, and its charger file says whether it's plugged in.
	put(sys .. "/axp-usb/online", "0")
	local env = { RC_BATTERY_CAPACITY = sys .. "/axp-battery/capacity", RC_BATTERY_CHARGER = sys .. "/axp-usb/online" }
	check("battery from muOS paths", Battery.find(function(k) return env[k] end))
	Battery.update(0)
	check("charger file: not charging", Battery.level == 72 and not Battery.charging)
	env.RC_BATTERY_CAPACITY = sys .. "/missing"
	Battery.SYSFS = tmp .. "/nothing"
	check("no battery on a desktop", not Battery.find(function(k) return env[k] end) and not Battery.update(1e9) and Battery.level == nil)
end


-- Updates: versions, GitHub's release answer, and a whole check, download and
-- unpack against file:// addresses (curl reads those like any other).
do
	check("version parse", table.concat(Update.parseVersion("v0.3.7"), ".") == "0.3.7" and Update.parseVersion("dev") == nil)
	check("newer", Update.newer("v0.4.0", "0.3.7") and Update.newer("v0.10.0", "v0.9.9") and not Update.newer("v0.3.7", "0.3.7") and not Update.newer("v0.3.6", "0.3.7"))
	check("any release is newer than a dev build", Update.newer("v0.1.0", "dev") and not Update.newer("nightly", "0.3.7"))
	check("version label", Update.label("0.3.7") == "v0.3.7" and Update.label("v0.3.7") == "v0.3.7" and Update.label(nil) == "dev")
	local json = '{"tag_name":"v0.4.0","assets":[{"name":"notes.txt","uploader":{"login":"x"},"size":12,"digest":"sha256:aa","browser_download_url":"https://x/notes.txt"},'
		.. '{"name":"RetroCassette-0.4.0.muxapp","uploader":{"login":"x","id":1},"content_type":"application/zip","size":531627,"digest":"sha256:AF02b9",'
		.. '"download_count":3,"browser_download_url":"https://github.com/a/b/releases/download/v0.4.0/RetroCassette-0.4.0.muxapp"}]}'
	local r = Update.parseRelease(json)
	check("release: muxapp asset", r and r.tag == "v0.4.0" and r.size == 531627 and r.sha256 == "AF02b9" and r.url:match("RetroCassette%-0%.4%.0%.muxapp$"))
	check("release without a muxapp", Update.parseRelease('{"tag_name":"v1.0.0","assets":[]}') == nil and Update.parseRelease("<html>") == nil)
	check("no updates without the app folder", not Update.new({}):available() and Update.new({}):lines() == nil)

	local u = tmp .. "/upd"
	local app = u .. "/apps/RetroCassette"
	sh("mkdir -p '" .. app .. "' '" .. u .. "/build/RetroCassette/game' '" .. u .. "/srv'")
	local function put(path, text) local h = io.open(path, "wb"); h:write(text); h:close() end
	put(app .. "/version.txt", "0.3.7\n")
	put(u .. "/build/RetroCassette/mux_launch.sh", "#!/bin/sh\n")
	put(u .. "/build/RetroCassette/game/main.lua", "-- new\n")
	sh("cd '" .. u .. "/build' && zip -qr ../srv/RetroCassette-0.4.0.muxapp RetroCassette")
	local zip = u .. "/srv/RetroCassette-0.4.0.muxapp"
	local p = io.popen("sha256sum '" .. zip .. "'"); local sum = p:read("*a"):match("^(%x+)"); p:close()
	local f = io.open(zip, "rb"); local size = f:seek("end"); f:close()
	local function release(tag, digest)
		put(u .. "/srv/latest.json", string.format('{"tag_name":"%s","assets":[{"size":%d,"digest":"sha256:%s","browser_download_url":"file://%s"}]}', tag, size, digest, zip))
	end

	local clock = 0
	local function run(up, until_)
		for _ = 1, 100 do
			clock = clock + Update.POLL
			up:update(clock)
			if until_[up.state] then
				return up.state
			end
			os.execute("sleep 0.05")
		end
		return up.state
	end

	local up = Update.new({ appDir = app, api = "file://" .. u .. "/srv/latest.json" })
	check("update: available with curl", up:available() and up.current == "0.3.7")
	check("update: idle says nothing", up:lines() == nil)
	release("v0.4.0", sum)
	up:check(clock)
	check("update: checking line", up.state == "checking" and up:lines()[1][1] == "checking update...")
	check("update: found", run(up, { found = true, failed = true, offline = true, uptodate = true }) == "found")
	local l = up:lines()
	check("update: asks with both versions", l[1][1] == "v0.3.7  ›  v0.4.0" and l[1].color == "amber" and l[2][1] == "A  update  ·  B  no")
	up:accept(clock)
	check("update: unpacked, restarting", run(up, { restart = true, failed = true }) == "restart")
	check("update: new version ready beside the app", io.open(app .. "/data/update/new/RetroCassette/game/main.lua") ~= nil and io.open(app .. "/data/update/ready") ~= nil)
	clock = clock + Update.RESTART_DELAY
	up:update(clock)
	check("update: quits for mux_launch.sh", up.quit == true)

	-- Same version: up to date, then the hint goes back to normal.
	local up2 = Update.new({ appDir = app, api = "file://" .. u .. "/srv/latest.json" })
	release("v0.3.7", sum)
	up2:check(clock)
	check("update: up to date", run(up2, { uptodate = true, found = true, failed = true, offline = true }) == "uptodate" and up2:lines()[1][1] == "up to date  ·  v0.3.7")
	up2:update(clock + Update.SHOW.uptodate + 1)
	check("update: result clears", up2.state == "idle")

	-- A broken download (wrong sha256) is refused and nothing is unpacked.
	sh("rm -rf '" .. app .. "/data'")
	release("v0.4.0", string.rep("0", 64))
	up2:check(clock)
	run(up2, { found = true, failed = true, offline = true })
	up2:accept(clock)
	check("update: bad checksum fails", run(up2, { restart = true, failed = true }) == "failed" and io.open(app .. "/data/update/ready") == nil)
	check("update: failure keeps the old version", up2:lines()[2][1] == "kept v0.3.7" and up2:lines()[1].color == "red")

	-- Nothing answers: offline.
	local up3 = Update.new({ appDir = app, api = "file://" .. u .. "/srv/missing.json" })
	up3:check(clock)
	check("update: offline", run(up3, { offline = true, found = true, failed = true }) == "offline" and up3:lines()[1][1] == "offline" and up3:lines()[2][1] == "install by hand")
	local logf = io.open(app .. "/data/update-log.txt"); local logged = logf and logf:read("*a") or ""; if logf then logf:close() end
	check("update: offline logs why", logged:match("check failed %(exit %d+%): .*curl") ~= nil)
	check("update: downloads without LÖVE's libraries", up3.fetcher("u", "o", "e"):match("^{ LD_LIBRARY_PATH= ") ~= nil)
	up3:cancel(clock)
	check("update: B closes a result", up3.state == "idle")

	-- B while downloading stops it.
	release("v0.4.0", sum)
	up3:check(clock)
	run(up3, { found = true, failed = true, offline = true })
	up3:cancel(clock)
	check("update: B says not now", up3.state == "idle")

	-- The folder swap and rollback in mux_launch.sh.
	local swap = io.popen("sh tests/update_swap.sh 2>&1; echo \"exit=$?\"")
	local out = swap:read("*a")
	swap:close()
	local swapOk = out:match("exit=0%s*$") ~= nil
	if not swapOk then
		io.write(out)
	end
	check("update: mux_launch.sh swaps and rolls back", swapOk)
end

-- mux_launch.sh finds LÖVE and muOS's helpers on each muOS version.
do
	local p = io.popen("sh tests/launch.sh 2>&1; echo \"exit=$?\"")
	local out = p:read("*a")
	p:close()
	local launchOk = out:match("exit=0%s*$") ~= nil
	if not launchOk then
		io.write(out)
	end
	check("launch: mux_launch.sh starts on muOS 2606 and 2612", launchOk)
end

-- Stand-ins for drawing: what's printed is noted, letters are half as wide as high.
local printed = {}
do
	love = love or {}
	local font
	local function noted(text)
		printed[#printed + 1] = { text = text, size = font.size }
	end
	love.graphics = setmetatable({
		newFont = function(_, size)
			return { size = size, setFallbacks = function() end, getHeight = function() return size end,
				getWidth = function(_, text) return #text * size * 0.5 end }
		end,
		newImage = function() return { getWidth = function() return 100 end, getHeight = function() return 100 end } end,
		setFont = function(f) font = f end,
		transformPoint = function(x, y) return x, y end,
		print = noted,
		printf = noted,
	}, { __index = function() return function() end end })
	package.preload.utf8 = package.preload.utf8 or function() -- LÖVE's own; plain ASCII here
		return { len = string.len, offset = function(s) return #s end }
	end
end

-- The box: a title is the same size, and cut at the same place, before and
-- after its length is measured, and while its tape slides out.
do
	local View = require("lib.library_view")
	local names = {}
	for n = 5, 120, 5 do
		names[#names + 1] = ("Songs of an Endless Summer Night at the Harbour "):rep(3):sub(1, n - 1) .. "x"
	end
	local known
	local get = Lengths.get
	Lengths.get = function() return known end
	local function titleOf(kind, name, length, slide)
		known = length
		local path = "/m/MUSIC/" .. (kind == "file" and "Album/" .. name .. ".mp3" or name)
		local box = { path = fs.parent(path), top = 1, sel = 1, entries = { { kind = kind, name = name, path = path } },
			isSingle = function() return kind == "single" end, isLong = function() return false end, isRoot = function() return false end }
		if kind == "single" then
			box.entries[1].kind = "file"
		end
		local view = View.new()
		view.slide[1] = slide
		for i = #printed, 1, -1 do
			printed[i] = nil
		end
		view:draw(box)
		for _, p in ipairs(printed) do
			local start = p.text:gsub("%.%.%.$", "")
			if #start > 3 and name:sub(1, #start) == start then
				return p.text .. " @" .. p.size, p.text ~= name
			end
		end
	end
	local jumps, cut, whole
	for _, kind in ipairs({ "dir", "file", "single" }) do
		for _, name in ipairs(names) do
			local first, short = titleOf(kind, name, nil, 0)
			cut, whole = cut or short, whole or not short
			for _, length in ipairs({ 59, 3599, 3725, 35999, 360000 - 1 }) do
				for _, slide in ipairs({ 0, 7.3, 15, 40 }) do
					if not first or titleOf(kind, name, length, slide) ~= first or titleOf(kind, name, nil, slide) ~= first then
						jumps = jumps or kind .. " " .. name
					end
				end
			end
		end
	end
	-- Real names, in whatever font each gets: still easy to read, and cut tidily.
	local small, untidy
	for _, name in ipairs({
		"Kind of Blue", "Dummy (1994)", "Miles Davis - Kind of Blue (Legacy Edition) [2009 Remaster] [FLAC 24-96]",
		"Godspeed You! Black Emperor - Lift Your Skinny Fists Like Antennas to Heaven", "Now That's What I Call Music! 47 (Disc 2)",
		"Pink Floyd - The Dark Side of the Moon (50th Anniversary)", "Various Artists - Guardians of the Galaxy - Awesome Mix Vol. 1",
		"Wolfgang Amadeus Mozart - Requiem in D minor, K. 626 (Karajan)", "Autobahnfahrtlieblingsliederzusammenstellungskassette",
	}) do
		for _, kind in ipairs({ "dir", "file", "single" }) do
			local shown = titleOf(kind, name, 3725, 0)
			small = small or tonumber(shown:match("@(%d+)$")) < 0.8 * 31 and shown
			untidy = untidy or shown:find("[%s%-%(%[,]%.%.%.") and shown
		end
	end
	Lengths.get = get
	check("box: long names are cut short before they get small (" .. tostring(small) .. ")", not small)
	check("box: no loose dash or bracket before the dots (" .. tostring(untidy) .. ")", not untidy)
	check("box: a title keeps its size when its length appears or it slides out (" .. tostring(jumps) .. ")", not jumps)
	check("box: only names too long for the tape are cut short", cut and whole)
end

-- Long albums and long songs: hour-long mixes, three-hour sets, a day of rain.
do
	local Walkman = require("lib.walkman")
	local Real = require("lib.real")
	local HOUR = 3600

	-- The window's minute numbers, about 6 pixels a letter, for every length up to a day.
	local edge = (Real.HUB_X - Real.PACK_MIN) * Real.MM
	local touching, outside, few
	for minutes = 1, 24 * 60 do
		local marks = Walkman.marks(minutes)
		if #marks < 2 or marks[1].text ~= "0" then
			few = few or minutes
		end
		for i, m in ipairs(marks) do
			if math.abs(m.x) > edge + 0.01 then
				outside = outside or minutes
			end
			local after = marks[i + 1]
			if after and m.x - after.x < 3 * (#m.text + #after.text) + 1 then
				touching = touching or minutes
			end
		end
	end
	check("long: minute numbers never touch (" .. tostring(touching) .. " min)", not touching)
	check("long: minute marks stay in the window (" .. tostring(outside) .. " min)", not outside)
	check("long: every tape has marks from 0 (" .. tostring(few) .. " min)", not few)
	local texts = {}
	for i, m in ipairs(Walkman.marks(199)) do
		texts[i] = m.text
	end
	check("long: from two hours on the marks count hours", table.concat(texts, " ") == "0 1h 2h 3h")

	-- Three songs of over an hour each.
	local long = Tape.new({ "/a/1.mp3", "/a/2.mp3", "/a/3.mp3" })
	long:setDuration(1, 3725)
	long:setDuration(2, 3980)
	long:setDuration(3, 4210)
	check("long: the side is as long as its songs", long.length == 3725 + 3980 + 4210 + 2 * Tape.GAP)
	local i, off, blank = long:locate(2 * HOUR + 1800)
	check("long: finds the place in the third hour", i == 3 and off == 9000 - long.tracks[3].start and not blank)
	check("long: next and previous song", long:nextStart(HOUR) == 3729 and select(2, long:prevStart(2 * HOUR)) == 2)
	check("long: tape size", Tape.size(long.length) == "C400" and Tape.size(24 * HOUR) == "C2880")
	check("long: lengths", Lengths.format(long.length) == "3:18:43" and Lengths.format(24 * HOUR) == "24:00:00")
end

sh("rm -rf '" .. tmp .. "'")
print(string.format("%d/%d checks passed", count - failures, count))
os.exit(failures == 0 and 0 or 1)
