-- The library as a box of tapes: every folder (album) and song is a cassette
-- standing on black cloth, its top edge towards you (pictures rendered for the
-- Android app, lib/real.lua) with a paper strip naming it. The selected tape slides out.
-- Songs wear their folder's style, the same as the cassette in the player.
local Battery = require("lib.battery")
local Browser = require("lib.browser")
local Fonts = require("lib.fonts")
local Keys = require("lib.keys")
local Labels = require("lib.labels")
local Lengths = require("lib.lengths")
local Real = require("lib.real")
local Style = require("lib.style")
local fs = require("lib.fs")
local ui = require("lib.ui")
local lg = love.graphics

local View = {}
View.__index = View

local W = 720
local SPINE_X, SPINE_W, SPINE_H = 46, 693, 60
local STACK_Y, PITCH = 54, 64
local TEXT_RIGHT = 704 -- numbers and lengths end here, just inside the screen
local SLIDE = 30
local FLOOR = 438 -- the box ends here; the keys are below

-- The player's keys at the bottom, with the buttons that do the same printed
-- small beside each symbol: L1/R1 jump a letter, R2 (A) plays, L2 (B) goes back
-- to the player while a tape is in it, otherwise back up (as ‹ does).
local TWINS = { stop = { "B", "‹" }, play = { "A" } }
local TWINS_TAPE_IN = { stop = { "B" }, play = { "A" } }

-- The inside of the box, and the play sign beside the tape in the player (the
-- battery line's green).
local BOX = { 0.035, 0.035, 0.038 }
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

-- What a tape's number and length say; either may be missing.
local function numberAndLength(number, length)
	return number and length and number .. "  ·  " .. length or number or length
end

-- The title's room on a tape: what's left when it's slid out and shows a length
-- of ten hours or more. Always the same, so a title keeps its size when its
-- length is measured and while it slides.
local function titleRoom(number)
	local left = SPINE_X + SLIDE + Real.STRIP_X * Real.SPINE + Labels.TOP_TITLE
	return TEXT_RIGHT - left - Fonts.get("print", 20):getWidth(numberAndLength(number, "00:00:00")) - 12
end

-- A tape in the box: the rendered tape, the title's paper strip printed on its
-- top edge, with its number in the folder and its length, if any. x: its left end; y: the top of its place in the stack.
local function drawSpine(st, title, number, length, x, y, lifted)
	local mid = y + SPINE_H / 2
	if lifted then
		Real.shadow(x + 4, mid - 18, SPINE_W, 56, 8, 14, 0.7)
	end
	lg.setColor(1, 1, 1)
	lg.draw(Real.image("spine-" .. st.shell.name), x - Real.SPINE_LEFT * Real.SPINE, mid - Real.SPINE_TOP * Real.SPINE)
	local w, h = Real.STRIP_W * Real.SPINE, Real.STRIP_H * Real.SPINE
	Labels.top(st, title, numberAndLength(number, length), x + Real.STRIP_X * Real.SPINE, mid - h / 2, w, h, TEXT_RIGHT, titleRoom(number))
end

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

-- An index card in the box's left margin, between the last tape of one letter
-- and the first of the next. y: the top of the new letter's first tape.
local function drawDivider(letter, y)
	local x, top, w, h = 7, y - 12, 32, 26
	lg.setColor(0, 0, 0, 0.35)
	lg.rectangle("fill", x + 2, top + 2, w, h, 4, 4)
	lg.setColor(0.97, 0.95, 0.88)
	lg.rectangle("fill", x, top, w, h, 4, 4)
	local f = Fonts.get("marker", 18)
	lg.setFont(f)
	lg.setColor(0.70, 0.10, 0.10)
	lg.printf(letter, x, top + (h - f:getHeight()) / 2, w, "center")
end

-- The play sign in the box's left margin, beside the tape that's in the player
-- (a little low, clear of a letter's card).
local function drawPlaying(y)
	local size = 20
	local x, top = 12, y + (SPINE_H - size) / 2 + 4
	lg.setColor(0, 0, 0, 0.4)
	ui.playSign(x + 1, top + 2, size)
	lg.setColor(PLAYING)
	ui.playSign(x, top, size)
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
	local function drawEntry(i)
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
			local number = not single and string.format("%02d", songNo[i]) or nil
			drawSpine(View.tapeStyle(e.path, single), View.songTitle(e.path), number, lengthOf(e.path), x, y, i == browser.sel)
		else
			-- At the top level the folders are the cards' MUSIC folders: name them by card.
			local name = browser.path and e.name or fs.rootLabel(e.path)
			drawSpine(Style.of(browser.path and fs.basename(e.path) or name), ui.safe(name), nil, lengthOf(e.path), x, y, i == browser.sel)
		end
	end
	-- Each tape covers the front of the one above; the chosen one lies over all.
	for i = first, math.min(#entries, first + Browser.ROWS + 2) do
		if i ~= browser.sel then
			drawEntry(i)
		end
	end
	if entries[browser.sel] then
		drawEntry(browser.sel)
	end

	-- In a long box of albums, divider cards mark where each letter starts.
	local long = browser:isLong()
	if long and browser.path then
		for i = first, math.min(#entries, first + Browser.ROWS + 2) do
			local e = entries[i]
			local y = STACK_Y + (i - self.offset) * PITCH
			if e.kind == "dir" and y < FLOOR then
				local letter = Browser.initial(e.name)
				if i == 1 or entries[i - 1].kind ~= "dir" or Browser.initial(entries[i - 1].name) ~= letter then
					drawDivider(ui.safe(letter), y)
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
	lg.rectangle("fill", 0, FLOOR, W, 480 - FLOOR)
	Keys.draw(self.keyDepth, playing and TWINS_TAPE_IN or TWINS)
	self:drawHint()
	Battery.draw()
end

return View
