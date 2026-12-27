-- Draws the cassette as seen in a closed player. The handheld's own screen
-- bezel is the player body, so only the parts that matter are drawn: the
-- cassette filling the screen and the transport keys (lib/keys.lua) along the
-- bottom edge above the real shoulder buttons. The cassette is stacked from
-- pictures rendered in Blender for the Android app (lib/real.lua): the player
-- under it, the head, the shell's back half, the tape packs and hubs, the
-- shell's front half with the lamp's reflection; the label is printed on top
-- in its tape's style, matching its spine in the library.
local Battery = require("lib.battery")
local Fonts = require("lib.fonts")
local Keys = require("lib.keys")
local Labels = require("lib.labels")
local Real = require("lib.real")
local lg = love.graphics

local Walkman = {}
Walkman.__index = Walkman

Walkman.WIDTH, Walkman.HEIGHT = 720, 480

-- Other buttons that do what each key does, printed small beside the symbol. The
-- D-pad skips straight to the previous / next song, as a tap on REW / FF does
-- by winding there.
Walkman.TWINS = { rew = { "‹" }, stop = { "B" }, play = { "A" }, ff = { "›" } }

local MM = Real.MM

-- Tape speed past the head during play, mm a second (4.76 cm/s). Reels turn at
-- speed / radius, so the nearly empty reel spins faster, as on a real cassette.
local PLAY_SPEED = 47.6

-- How far the head is pulled back from the tape when stopped, and where its
-- picture's top edge is against it: canvas pixels.
local HEAD_TRAVEL, HEAD_Y = 17, 424

local TAPE, TAPE_SHINE = { 0.26, 0.15, 0.085, 1 }, { 0.85, 0.62, 0.45, 0.35 }

-- A tape pack's radius in mm with a fraction of the tape on it.
local function packRadius(fraction)
	return math.sqrt(Real.PACK_MIN ^ 2 + fraction * (Real.PACK_MAX ^ 2 - Real.PACK_MIN ^ 2))
end

function Walkman.new()
	local self = setmetatable({}, Walkman)
	self.angleL, self.angleR, self.angleRoller = 0, 0, 0
	self.shown = 0
	self.head = 0 -- 0 = retracted, 1 = against the tape
	self.keyDepth = {}
	for _, k in ipairs(Keys.LAYOUT) do
		self.keyDepth[k.name] = 0
	end
	self.moving = false
	return self
end

-- Eases current toward target; also reports whether it is still moving.
local function approach(current, target, rate, dt)
	local v = current + (target - current) * math.min(1, dt * rate)
	if math.abs(target - v) < 0.002 then
		return target, false
	end
	return v, true
end

-- Shows the tape packs at progress at once, without winding there.
function Walkman:settle(progress)
	self.shown = progress
end

-- state: { speed, progress, keys = {rew, stop, play, ff} (0..1), head (0..1) }
function Walkman:update(dt, state)
	local m1, m2, m
	-- Ease toward the real position so a new tape or a jump winds visibly.
	self.shown, m1 = approach(self.shown, state.progress, 8, dt)
	self.head, m2 = approach(self.head, state.head, 20, dt)
	local moving = m1 or m2 or state.speed ~= 0
	for _, k in ipairs(Keys.LAYOUT) do
		self.keyDepth[k.name], m = approach(self.keyDepth[k.name], state.keys[k.name] or 0, 30, dt)
		moving = moving or m
	end
	self.moving = moving
	local rl, rr = packRadius(1 - self.shown), packRadius(self.shown)
	-- Tape runs left to right during play, so both reels turn counter-clockwise.
	local v = state.speed * PLAY_SPEED
	self.angleL = (self.angleL - v / rl * dt) % (2 * math.pi)
	self.angleR = (self.angleR - v / rr * dt) % (2 * math.pi)
	-- The guide rollers are inside the tape's loop and turn as the reels do.
	self.angleRoller = (self.angleRoller - v / Real.ROLL_R * dt) % (2 * math.pi)
end

-- True while anything on screen still moves (reels, keys, head, tape packs).
function Walkman:isMoving()
	return self.moving
end

-- A round picture, size mm wide, turned by angle, its middle at x, y (canvas pixels).
local function drawRound(name, x, y, size, angle)
	local img = Real.image(name)
	local w = img:getWidth()
	local k = size * MM / w
	lg.draw(img, x, y, angle, k, k, w / 2, w / 2)
end

-- The tape's shade on the shell's back half.
local function drawPackShadow(x, y, r)
	local n, alpha, blur = 5, 0.45, 1.6
	lg.setColor(0, 0, 0, 1 - (1 - alpha) ^ (1 / n))
	for i = 0, n - 1 do
		lg.circle("fill", x + 1.2 * MM, y - 0.9 * MM, (r + blur * (n - i) / n - blur / 2) * MM)
	end
end

-- One side of the tape, seen edge on: from a pack (its middle at dir * HUB_X,
-- radius r) to its guide roller, on the outer side of both, and round the roller to
-- its lowest point. Returns points in canvas pixels.
local function tapeSide(dir, r)
	local x1, y1, x2, y2 = Real.HUB_X, Real.HUB_Y, Real.ROLL_X, Real.ROLL_Y
	local dx, dy = x2 - x1, y2 - y1
	-- The tangent touches both circles at the same angle, towards the right end.
	local a = math.atan2(dy, dx) - math.acos((r - Real.ROLL_R) / math.sqrt(dx * dx + dy * dy))
	local pts = {}
	local function add(x, y)
		pts[#pts + 1] = Real.X + dir * x * MM
		pts[#pts + 1] = Real.Y + y * MM
	end
	add(x1 + r * math.cos(a), y1 + r * math.sin(a))
	for i = 0, 10 do
		local t = a + (math.pi / 2 - a) * i / 10
		add(x2 + Real.ROLL_R * math.cos(t), y2 + Real.ROLL_R * math.sin(t))
	end
	return pts
end

-- The tape from pack to pack: it swings as the packs grow and shrink.
local function drawTape(rl, rr)
	local left, right = tapeSide(-1, rl), tapeSide(1, rr)
	for _, c in ipairs({ { TAPE, 0.34 }, { TAPE_SHINE, 0.1 } }) do
		lg.setColor(c[1])
		lg.setLineWidth(math.max(1, c[2] * MM))
		lg.line(left)
		lg.line(right)
		lg.line(left[#left - 1], left[#left], right[#right - 1], right[#right])
	end
end

-- The marks for a side this many minutes long, at most four so their numbers
-- never touch: { x = canvas pixels from the cassette's middle, text }. From two
-- hours on they count hours.
function Walkman.marks(minutes)
	local step = 1
	for _, s in ipairs({ 1, 2, 5, 10, 15, 20, 30, 60 }) do
		step = s
		if minutes / s < 4 then
			break
		end
	end
	while minutes / step >= 4 do
		step = step * 2
	end
	local marks = {}
	for m = 0, minutes, step do
		marks[#marks + 1] = {
			x = (Real.HUB_X - packRadius(m / minutes)) * MM,
			text = step >= 60 and m > 0 and (m / 60) .. "h" or tostring(m),
		}
	end
	return marks
end

-- Minute marks printed on the cassette window. The edge of the take-up pack
-- passes each mark at that many minutes into the side.
local function drawScale(tapeLength)
	if not tapeLength or tapeLength <= 0 then
		return
	end
	lg.setFont(Fonts.get("print", 12))
	lg.setLineWidth(1)
	local top = Real.Y + Real.WIN_TOP * MM
	for _, mark in ipairs(Walkman.marks(tapeLength / 60)) do
		local x = Real.X + mark.x
		lg.setColor(1, 1, 1, 0.6)
		-- The numbers stand under the ridges moulded in the window.
		lg.line(x, top + 4, x, top + 30)
		lg.printf(mark.text, x - 15, top + 30, 30, "center")
	end
end

-- "12:40", or "1:02:40" past an hour.
local function clock(t)
	t = math.max(0, math.floor(t + 0.5))
	local h, m, sec = math.floor(t / 3600), math.floor(t / 60) % 60, t % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, sec)
	end
	return string.format("%d:%02d", m, sec)
end

-- Played (white) over remaining (amber) time on the tape side, low in the window
-- between the packs.
local function drawTimes(position, length)
	if not length or length <= 0 then
		return
	end
	local f = Fonts.get("print", 19)
	lg.setFont(f)
	local function line(text, y, c)
		lg.setColor(0, 0, 0, 0.7)
		lg.printf(text, Real.X - 80 + 1, y + 1, 160, "center")
		lg.setColor(c[1], c[2], c[3])
		lg.printf(text, Real.X - 80, y, 160, "center")
	end
	local bottom = Real.Y + Real.WIN_BOTTOM * MM
	line(clock(position), bottom - 53, { 1, 1, 1 })
	line("-" .. clock(length - position), bottom - 30, { 1, 0.85, 0.45 })
end

function Walkman:drawCassette(info)
	local st = info.style
	local shell = st.shell.name
	local y = Real.Y + Real.HUB_Y * MM
	local xl, xr = Real.X - Real.HUB_X * MM, Real.X + Real.HUB_X * MM
	local rl, rr = packRadius(1 - self.shown), packRadius(self.shown)

	-- The head behind the shell: against the tape while it's engaged.
	local head = Real.image("head")
	local hy = HEAD_Y + (1 - self.head) * HEAD_TRAVEL
	lg.setColor(1, 1, 1)
	lg.draw(head, Real.X - head:getWidth() / 2, hy)
	lg.draw(Real.shellImage("back", shell), 0, 0)

	drawPackShadow(xl, y, rl)
	drawPackShadow(xr, y, rr)
	lg.setColor(1, 1, 1)
	drawRound("pack", xl, y, rl / Real.PACK_MAX * Real.PACK_FRAME, 0)
	drawRound("pack", xr, y, rr / Real.PACK_MAX * Real.PACK_FRAME, 0)
	drawRound("hub", xl, y, 24, self.angleL)
	drawRound("hub", xr, y, 24, self.angleR)
	drawRound("roller", Real.X - Real.ROLL_X * MM, Real.Y + Real.ROLL_Y * MM, 10, self.angleRoller)
	drawRound("roller", Real.X + Real.ROLL_X * MM, Real.Y + Real.ROLL_Y * MM, 10, self.angleRoller)
	drawTape(rl, rr)

	-- Clear plastic tints what's seen through it; then the shell's front half.
	lg.setColor(1, 1, 1)
	if st.shell.clear then
		lg.setBlendMode("multiply", "premultiplied")
		lg.draw(Real.shellImage("tint", shell), 0, 0)
		lg.setBlendMode("alpha")
	end
	lg.draw(Real.shellImage("front", shell), 0, 0)

	lg.push()
	lg.translate(Real.X, Real.Y)
	lg.scale(MM / 10)
	Labels.cassette(st, info)
	lg.pop()
	drawScale(info.tapeLength)
	drawTimes(info.position, info.tapeLength)
end

-- info: { title, subtitle, tapeLength, position (seconds into the tape), style }
function Walkman:draw(info)
	lg.setColor(1, 1, 1)
	lg.draw(Real.image("deck"), 0, 0)
	self:drawCassette(info)

	Keys.draw(self.keyDepth, Walkman.TWINS)
	Battery.draw()
end

return Walkman
