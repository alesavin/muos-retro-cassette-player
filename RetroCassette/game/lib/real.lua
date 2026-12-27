-- The real cassette's sizes in millimetres, and its rendered pictures
-- (assets/real, made by tools/pictures.py with the same numbers). Player
-- pictures are drawn pixel for pixel on the 720x480 canvas.
local lg = love.graphics

local Real = {
	MM = 685 / 100.4, -- canvas pixels per millimetre in the player
	X = 360, Y = 222, -- the cassette's middle on the canvas
	HUB_X = 21, HUB_Y = -1.7, -- the hubs, either side of the middle
	PACK_MIN = 11, PACK_MAX = 24, PACK_FRAME = 50, -- tape packs: radius empty and full, the picture's width
	ROLL_X = 40, ROLL_Y = 27.4, ROLL_R = 3.2, -- the guide rollers in the lower corners
	WIN_TOP = -11, WIN_BOTTOM = 6.8, -- the window's edges
	-- In the box: pixels per millimetre, and where in
	-- its picture the tape's left end and the middle of its top edge are.
	-- A tape is a little wider than the screen: its right end runs off the edge.
	SPINE = 6.9,
	SPINE_LEFT = 1.8, SPINE_TOP = 6,
	STRIP_X = 15, STRIP_W = 84, STRIP_H = 6.1, -- the paper strip on a tape's top edge
}

local cache = {}

-- What newImage loads for a picture; tools/harness replaces this because it
-- runs the app from outside the game folder.
function Real.source(name)
	return "assets/real/" .. name .. ".png"
end

function Real.image(name)
	local img = cache[name]
	if not img then
		img = lg.newImage(Real.source(name))
		cache[name] = img
	end
	return img
end

-- One shell's big player pictures are kept at a time: a new tape's take their place.
local shellShown
function Real.shellImage(layer, shell)
	if shell ~= shellShown then
		for _, l in ipairs({ "back", "front", "tint" }) do
			local key = l .. "-" .. (shellShown or "")
			if cache[key] then
				cache[key]:release()
				cache[key] = nil
			end
		end
		shellShown = shell
	end
	return Real.image(layer .. "-" .. shell)
end

-- A soft shadow: layers of black, fading out over blur pixels round a rectangle.
function Real.shadow(x, y, w, h, radius, blur, alpha)
	local n = 5
	lg.setColor(0, 0, 0, 1 - (1 - alpha) ^ (1 / n))
	for i = 0, n - 1 do
		local g = blur * (n - i) / n - blur / 2
		local r = math.max(0, radius + g)
		lg.rectangle("fill", x - g, y - g, w + 2 * g, h + 2 * g, r, r)
	end
end

return Real
