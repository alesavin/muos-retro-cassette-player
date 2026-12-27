-- The paper labels, printed by the app on the rendered cassettes so they carry
-- each tape's names in its style. The cassette's are in tenths of a millimetre
-- from its middle; the box's strips in canvas pixels.
local Fonts = require("lib.fonts")
local Real = require("lib.real")
local Tape = require("lib.tape")
local TapeArt = require("lib.tapeart")
local ui = require("lib.ui")
local lg = love.graphics

local Labels = {}

local DPI = Real.MM / 10

-- Paper: the style's colour with grain.
local function paper(st, x, y, w, h, r)
	TapeArt.setColor(st.paper)
	lg.rectangle("fill", x, y, w, h, r, r)
	lg.setColor(1, 1, 1, 0.45)
	local img = Real.image("paper")
	lg.draw(img, x, y, 0, w / img:getWidth(), h / img:getHeight())
end

-- One line in the style's font and ink, shrunk to fit w and cut short if still
-- too long; handwriting sits at the style's tilt. Returns the width it takes.
local function write(st, text, x, y, w, size, alpha, dpi)
	local f = Fonts.fit(st.font, text, w, size, dpi)
	text = ui.ellipsize(f, text, w)
	lg.setFont(f)
	TapeArt.setColor(st.ink, alpha)
	lg.push()
	lg.translate(x, y + (size - f:getHeight()) / 2)
	lg.rotate(st.tilt)
	lg.print(text, 0, 0)
	lg.pop()
	return f:getWidth(text)
end

-- The side letter in a printed box: filled, or only its outline.
local function side(st, x, y, w, h, size, filled)
	TapeArt.setColor(st.ink, 0.95)
	lg.setLineWidth(3)
	lg.rectangle(filled and "fill" or "line", x, y, w, h, 4, 4)
	if filled then
		TapeArt.setColor(st.paper)
	end
	local f = Fonts.get("print", size, DPI)
	lg.setFont(f)
	lg.printf("A", x, y + (h - f:getHeight()) / 2, w, "center")
end

-- An opaque cassette's full label: a strip above the reels with the side, title
-- and album, one below with the stripes and small print; the middle is cut
-- out, so the hubs and the window show.
local function front(st, info)
	local x, y, w, h = -440, -257, 880, 418
	local cutL, cutR, cutT, cutB = -315, 315, -118, 76
	for _, c in ipairs({
		{ x - 9, y - 9, w + 18, cutT - y + 9 }, { x - 9, cutB, w + 18, y + h - cutB + 12 },
		{ x - 9, cutT, cutL - x + 9, cutB - cutT }, { cutR, cutT, x + w - cutR + 9, cutB - cutT },
	}) do
		ui.clip(c[1], c[2], c[3], c[4])
		Real.shadow(x, y + 3, w, h, 14, 6, 0.25)
		paper(st, x, y, w, h, 14)
	end
	lg.setScissor()
	side(st, x + 32, y + 20, 74, 74, 62, true)
	TapeArt.setColor(st.ink, 0.35)
	lg.setLineWidth(1.5)
	lg.line(x + 130, y + 70, x + w - 35, y + 70)
	lg.line(x + 130, y + 124, x + w - 35, y + 124)
	write(st, info.title, x + 135, y + 12, w - 180, 50, 0.93, DPI)
	write(st, info.subtitle, x + 137, y + 78, w - 180, 36, 0.88, DPI)
	TapeArt.stripes(st, x, y + 344, w, 24)
	TapeArt.setColor(st.ink, 0.8)
	local f = Fonts.get("print", 24, DPI)
	lg.setFont(f)
	lg.print("TYPE I (NORMAL) POSITION", x + 40, y + 393 - f:getHeight() / 2)
	if info.tapeLength and info.tapeLength > 0 then
		f = Fonts.get("print", 32, DPI)
		lg.setFont(f)
		lg.printf(Tape.size(info.tapeLength), x, y + 393 - f:getHeight() / 2, w - 40, "right")
	end
end

-- The slim strip a clear cassette carries under its reels.
local function strip(st, info)
	local x, y, w, h = -445, 68, 890, 68
	Real.shadow(x, y + 2, w, h, 6, 4, 0.3)
	paper(st, x, y, w, h, 6)
	side(st, x + 26, y + 12, 40, 44, 34, false)
	local right = x + w - 150
	local tw = write(st, info.title, x + 90, y + 10, (right - x - 100) * 0.62, 46, 0.93, DPI)
	local ax = x + 90 + tw + 25
	write(st, info.subtitle, ax, y + 18, right - ax, 34, 0.8, DPI)
	TapeArt.stripes(st, x + w - 140, y, 134, h)
end

-- The cassette's label; the origin is its middle, in tenths of a millimetre.
function Labels.cassette(st, info)
	if st.shell.clear then
		strip(st, info)
	else
		front(st, info)
	end
end

-- Where the title starts on the strip below.
Labels.TOP_TITLE = 36

-- The strip on a tape's top edge in the box: stripes, the title, and sub (its
-- number and length) ending at right. tw: the title's room, which must not
-- depend on whether sub is known yet or the tape moves, or the title jumps.
function Labels.top(st, title, sub, x, y, w, h, right, tw)
	paper(st, x, y, w, h, 2)
	TapeArt.stripes(st, x + 8, y, 18, h)
	if sub then
		local f = Fonts.get("print", 20)
		lg.setFont(f)
		TapeArt.setColor(st.ink, 0.8)
		lg.printf(sub, x, y + (h - f:getHeight()) / 2, right - x, "right")
	end
	write(st, title, x + Labels.TOP_TITLE, y + h * 0.12, tw, math.floor(h * 0.76), 0.93)
end

return Labels
