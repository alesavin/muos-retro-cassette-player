-- The library as a box of tapes: every folder (album) and song is a cassette
-- lying in a stack with its spine facing you. The selected tape slides out.
-- Songs wear their folder's style, the same as the cassette in the player.
local Battery = require("lib.battery")
local Browser = require("lib.browser")
local Fonts = require("lib.fonts")
local Keys = require("lib.keys")
local Lengths = require("lib.lengths")
local Style = require("lib.style")
local TapeArt = require("lib.tapeart")
local fs = require("lib.fs")
local ui = require("lib.ui")
local lg = love.graphics

local View = {}
View.__index = View

local W = 720
local SPINE_X, SPINE_W, SPINE_H = 40, 600, 38
local STACK_Y, PITCH = 44, 43
local SLIDE = 40

-- The player's keys at the bottom, with the buttons that do the same printed
-- small beside each symbol: L1/R1 jump a letter, R2 (A) plays, L2 (B) goes back
-- to the player while a tape is in it, otherwise back up (as ‹ does).
local TWINS = { stop = { "B", "‹" }, play = { "A" } }
local TWINS_TAPE_IN = { stop = { "B" }, play = { "A" } }

-- The inside of the box, and the play sign beside the tape in the player (the
-- battery line's green).
local BOX = { 0.10, 0.10, 0.11 }
local PLAYING = { 0.35, 0.85, 0.30 }

-- The hint between the keys. With more than one line (an update's question,
-- or "START  check update" after the usual hint) it rolls up to the next line
-- after ROLL_EVERY seconds (or the line's own hold), like a split-flap sign.
local HINT_X, HINT_Y, HINT_LINE = 234, 447, 28
local ROLL_EVERY, ROLL_TIME = 4, 0.35
local CHOOSE_HOLD = 15 -- the usual hint stays this long before "START  check update" rolls in
local HINT_COLORS = {
	plain = { 0.93, 0.88, 0.70, 0.85 },
	amber = { 0.91, 0.71, 0.30, 1 },
	red = { 0.91, 0.42, 0.37, 1 },
}

-- An album's or single's total length, once lib/lengths.lua has measured it.
local function lengthOf(path)
	local t = Lengths.get(path)
	return t and Lengths.format(t) or nil
end

-- "03 - Song Name.mp3" -> "Song Name"
function View.songTitle(path)
	local stem = fs.stem(fs.basename(path))
	return ui.safe(stem:match("^%d+[%s%.%-_]+(.+)$") or stem)
end

-- The style of the tape a song belongs to: its folder's, or for a single (a
-- song loose at the top of MUSIC) its own name's.
function View.tapeStyle(songPath, single)
	if single then
		return Style.of(fs.stem(fs.basename(songPath)))
	end
	return Style.of(fs.basename(fs.parent(songPath)))
end

function View.new()
	local self = setmetatable({}, View)
	self.offset = 1
	self.slide = {}
	self.path = false
	self.moving = false
	self.keyDepth = {}
	self.hint = { lines = {}, key = "", index = 1, wait = 0, roll = 0 }
	return self
end

local function approach(current, target, rate, dt)
	local v = current + (target - current) * math.min(1, dt * rate)
	if math.abs(target - v) < 0.01 then
		return target, false
	end
	return v, true
end

-- The hint's lines: an update's (lib/update.lua), else the usual one, with
-- "START  check update" to roll to when updates can be checked.
local function hintLines(browser, updateLines, canCheck)
	if updateLines then
		return updateLines
	end
	local e = browser.entries[browser.sel]
	local open = e and e.kind == "dir" and "  ›  open" or ""
	local lines = { { "up · down  choose" .. open, hold = CHOOSE_HOLD } }
	if canCheck then
		lines[2] = { "START  check update" }
	end
	return lines
end

-- Rolls the hint on. Returns true while it moves or just changed.
local function updateHint(h, lines, dt)
	local parts = {}
	for i, l in ipairs(lines) do
		parts[i] = l[1] .. (l.bar and string.format("%.3f", l.bar) or "")
	end
	local key = table.concat(parts, "\n")
	if key ~= h.key then
		local sameStart = h.lines[1] and lines[1] and h.lines[1][1] == lines[1][1] and #h.lines == #lines
		h.key, h.lines = key, lines
		if not sameStart then
			h.index, h.wait, h.roll = 1, 0, 0
		end
		h.index = math.min(h.index, #lines)
		return true
	end
	if #lines < 2 then
		return false
	end
	if h.roll > 0 or h.wait >= (lines[h.index].hold or ROLL_EVERY) then
		h.roll = h.roll + dt / ROLL_TIME
		if h.roll >= 1 then
			h.index, h.roll, h.wait = h.index % #lines + 1, 0, 0
		end
		return true
	end
	h.wait = h.wait + dt
	return false
end

-- keys: how far each key is pressed (0..1), by key name. updateLines: what an
-- update in progress says (nil when none); canCheck: START can check for one.
function View:update(dt, browser, keys, updateLines, canCheck)
	if browser.path ~= self.path then
		-- New folder: show it in place, no scrolling in from elsewhere.
		self.path = browser.path
		self.offset = browser.top
		self.slide = {}
	end
	local moving
	self.offset, moving = approach(self.offset, browser.top, 14, dt)
	for i = browser.top - 1, browser.top + Browser.ROWS do
		local target = i == browser.sel and SLIDE or 0
		local m
		self.slide[i], m = approach(self.slide[i] or 0, target, 16, dt)
		moving = moving or m
	end
	for _, k in ipairs(Keys.LAYOUT) do
		local m
		self.keyDepth[k.name], m = approach(self.keyDepth[k.name] or 0, keys[k.name] or 0, 30, dt)
		moving = moving or m
	end
	if updateHint(self.hint, hintLines(browser, updateLines, canCheck), dt) then
		moving = true
	end
	self.moving = moving
end

function View:isMoving()
	return self.moving
end

local function drawSpine(st, title, sub, x, y, lifted)
	local w, h = SPINE_W, SPINE_H
	lg.setColor(0, 0, 0, lifted and 0.5 or 0.3)
	lg.rectangle("fill", x + 3, y + 4, w, h, 6, 6)
	TapeArt.shell(st)
	lg.rectangle("fill", x, y, w, h, 6, 6)
	TapeArt.ribs(st, x, y, w, h, 9)
	lg.setColor(1, 1, 1, 0.12)
	lg.rectangle("fill", x + 4, y + 2, w - 8, 2, 1, 1)

	-- Paper label with the stripes at both ends.
	local lx, ly, lw, lh = x + 34, y + 5, w - 68, h - 10
	TapeArt.setColor(st.paper)
	lg.rectangle("fill", lx, ly, lw, lh, 2, 2)
	TapeArt.stripes(st, lx, ly, 14, lh)
	TapeArt.stripes(st, lx + lw - 14, ly, 14, lh)

	local tw = lw - 90
	local f = Fonts.fit(st.font, title, tw, lh * 0.85)
	lg.setFont(f)
	TapeArt.setColor(st.ink)
	lg.push()
	lg.translate(lx + 24, ly + (lh - f:getHeight()) / 2)
	lg.rotate(st.tilt)
	lg.print(ui.ellipsize(f, title, tw), 0, 0)
	lg.pop()
	if sub then
		lg.setFont(Fonts.get("print", 14))
		TapeArt.setColor(st.ink, 0.75)
		lg.printf(sub, lx, ly + lh / 2 - 10, lw - 22, "right")
	end

	-- Side letters moulded into the shell ends.
	lg.setFont(Fonts.get("print", 13))
	TapeArt.onShell(st, 0.45)
	lg.print("A", x + 13, y + h / 2 - 9)
	lg.print("A", x + w - 22, y + h / 2 - 9)
end

-- A strip of masking tape on the box with the folder's name.
-- A strip of masking tape on the box with the folder's name, and in a long
-- box a pencilled note of where you are ("40 of 87").
local function drawBoxLabel(text, note)
	local f = Fonts.get("marker", 18)
	text = ui.ellipsize(f, text, 520)
	local w = f:getWidth(text) + 28
	lg.setColor(0, 0, 0, 0.25)
	lg.rectangle("fill", 23, 11, w, 30)
	lg.setColor(0.93, 0.88, 0.70, 0.97)
	lg.rectangle("fill", 20, 8, w, 30)
	lg.setFont(f)
	lg.setColor(0.10, 0.10, 0.10)
	lg.print(text, 34, 10)
	if note then
		lg.setFont(Fonts.get("pen", 20))
		lg.setColor(0.80, 0.76, 0.68, 0.85)
		lg.print(note, 20 + w + 14, 9)
	end
end

-- An index card standing between the tapes where a new letter starts.
local function drawDivider(letter, y)
	lg.setColor(0, 0, 0, 0.3)
	lg.rectangle("fill", 688, y + 3, 30, 28, 4, 4)
	lg.setColor(0.97, 0.95, 0.88)
	lg.rectangle("fill", 685, y, 30, 28, 4, 4)
	lg.setFont(Fonts.get("marker", 18))
	lg.setColor(0.70, 0.10, 0.10)
	lg.printf(letter, 685, y + 1, 30, "center")
end

-- The play sign in the box's left margin, beside the tape that's in the player.
local function drawPlaying(y)
	local size = 20
	local x, top = 12, y + (SPINE_H - size) / 2
	lg.setColor(0, 0, 0, 0.4)
	ui.icon("play", x + 1, top + 2, size)
	lg.setColor(PLAYING)
	ui.icon("play", x, top, size)
end

local function drawNote(text)
	lg.setColor(0, 0, 0, 0.35)
	lg.rectangle("fill", 126, 156, 480, 170, 3, 3)
	lg.setColor(0.97, 0.95, 0.88)
	lg.rectangle("fill", 120, 150, 480, 170, 3, 3)
	lg.setFont(Fonts.get("pen", 20))
	lg.setColor(0.12, 0.18, 0.55)
	lg.printf(text, 140, 168, 440, "center")
end

local function drawHintLine(line, x, y, w)
	lg.setColor(HINT_COLORS[line.color or "plain"])
	lg.printf(line[1], x, y, w, "center")
	if line.bar then
		local bw = math.min(120, w - 20)
		local bx = x + (w - bw) / 2
		lg.setColor(0.23, 0.23, 0.19)
		lg.rectangle("fill", bx, y + 26, bw, 3, 1, 1)
		lg.setColor(HINT_COLORS.amber)
		lg.rectangle("fill", bx, y + 26, bw * line.bar, 3, 1, 1)
	end
end

-- The hint, left of the battery line, its letters centred on the keys' symbols.
-- While it rolls, the line leaving goes up and the next one comes in below.
function View:drawHint()
	local h = self.hint
	local lines = h.lines
	if #lines == 0 then
		return
	end
	local right = Battery.level and Battery.X - Battery.W / 2 - 6 or 486
	local w = right - HINT_X
	lg.setFont(Fonts.get("print", 17))
	ui.clip(HINT_X, 440, w, 40)
	local p = h.roll
	p = p * p * (3 - 2 * p) -- ease in and out
	local y = HINT_Y - p * HINT_LINE
	drawHintLine(lines[h.index], HINT_X, y, w)
	if h.roll > 0 then
		drawHintLine(lines[h.index % #lines + 1], HINT_X, y + HINT_LINE, w)
	end
	ui.setScissor()
end

-- playing: the path of the song the player is at, or nil when it's empty.
function View:draw(browser, playing)
	-- Inside of a box.
	lg.setColor(BOX)
	lg.rectangle("fill", 0, 0, W, 480)
	lg.setColor(0, 0, 0, 0.06)
	lg.setLineWidth(1)
	for y = 0, 480, 6 do
		lg.line(0, y, W, y + 3)
	end

	local entries = browser.entries
	if #entries == 0 then
		drawNote(browser.path and "No tapes in this folder."
			or "No music found.\n\nMake a MUSIC folder on your SD card with one folder per album.")
	end

	-- Songs in a folder are numbered in folder order.
	local songNo, n = {}, 0
	for i, e in ipairs(entries) do
		if e.kind == "file" then
			n = n + 1
			songNo[i] = n
		end
	end

	local first = math.max(1, math.floor(self.offset) - 1)
	for i = first, math.min(#entries, first + Browser.ROWS + 2) do
		local e = entries[i]
		local y = STACK_Y + (i - self.offset) * PITCH
		local x = SPINE_X + (self.slide[i] or 0)
		-- The tape in the player: its song, or the folder holding it.
		if playing and (e.path == playing or playing:sub(1, #e.path + 1) == e.path .. "/") then
			drawPlaying(y)
		end
		if e.kind == "file" then
			local single = browser:isSingle(e.path)
			-- A single shows only its length, once known; a song in a folder its
			-- number, then its length.
			local len = lengthOf(e.path)
			local sub = len
			if not single then
				sub = string.format("%02d", songNo[i]) .. (len and "  ·  " .. len or "")
			end
			drawSpine(View.tapeStyle(e.path, single), View.songTitle(e.path), sub, x, y, i == browser.sel)
		else
			-- At the top level the folders are the cards' MUSIC folders: name them by card.
			local name = browser.path and e.name or fs.rootLabel(e.path)
			local sub = lengthOf(e.path)
			drawSpine(Style.of(browser.path and fs.basename(e.path) or name), ui.safe(name), sub, x, y, i == browser.sel)
		end
	end

	-- In a long box of albums, divider cards mark where each letter starts.
	local long = browser:isLong()
	if long and browser.path then
		for i = first, math.min(#entries, first + Browser.ROWS + 2) do
			local e = entries[i]
			if e.kind == "dir" then
				local letter = Browser.initial(e.name)
				if i == 1 or entries[i - 1].kind ~= "dir" or Browser.initial(entries[i - 1].name) ~= letter then
					drawDivider(ui.safe(letter), STACK_Y + (i - self.offset) * PITCH - 6)
				end
			end
		end
	end

	-- Top edge of the box, behind the label, so a tape scrolled off the top
	-- doesn't show through it.
	lg.setColor(BOX)
	lg.rectangle("fill", 0, 0, W, 40)
	lg.setColor(0, 0, 0, 0.18)
	lg.rectangle("fill", 0, 40, W, 3)

	local box = "MUSIC"
	if browser.path then
		box = browser:isRoot(browser.path) and fs.rootLabel(browser.path) or fs.basename(browser.path)
	end
	local note
	local e = entries[browser.sel]
	if long then
		if e and e.kind == "dir" and browser.path then
			box = box .. "  ·  " .. Browser.initial(e.name)
		end
		note = string.format("%d of %d", browser.sel, #entries)
	end
	drawBoxLabel(ui.safe(box), note)
	-- The app's version, pencilled small in the box's top-right corner.
	if self.version then
		lg.setFont(Fonts.get("pen", 16))
		lg.setColor(0.80, 0.76, 0.68, 0.55)
		lg.printf(self.version, W - 220, 12, 204, "right")
	end

	-- Bottom edge: the keys, and the D-pad's part between them.
	lg.setColor(BOX)
	lg.rectangle("fill", 0, 438, W, 42)
	Keys.draw(self.keyDepth, playing and TWINS_TAPE_IN or TWINS)
	self:drawHint()
	Battery.draw()
end

return View
