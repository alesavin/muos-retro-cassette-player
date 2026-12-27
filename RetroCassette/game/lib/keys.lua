-- The four transport keys along the bottom edge, above the real shoulder
-- buttons (L1 L2 ... R2 R1 on the RG34XXSP hinge). Used by the player and the
-- library, so the same button always looks the same. Rendered in Blender under
-- the cassette's lamp.
local Fonts = require("lib.fonts")
local Real = require("lib.real")
local lg = love.graphics

local Keys = {}

-- Left to right, with the action each one maps to.
Keys.LAYOUT = {
	{ name = "rew", action = "l1", x = 8 },
	{ name = "stop", action = "l2", x = 124 },
	{ name = "play", action = "r2", x = 486 },
	{ name = "ff", action = "r1", x = 602 },
}

local TOP, TRAVEL = 444, 16
local TWIN_SIZE = 13 -- the optional twin buttons are printed small and grey

-- Where the twins are printed: past the symbol, which is moulded into the key's
-- picture (tools/render_parts.py).
local TWIN_X = { rew = 64, stop = 64, play = 77, ff = 64 }

Keys.TWIN_INK = { 0.10, 0.10, 0.12, 0.85 }

-- depth[name]: 0 up .. 1 fully down. twins[name]: a list of other buttons that
-- do the same thing, printed small and grey beside the symbol (optional).
function Keys.draw(depth, twins)
	for _, k in ipairs(Keys.LAYOUT) do
		local down = depth[k.name] or 0
		local top = TOP + down * TRAVEL
		local img = Real.image("key-" .. k.name)
		Real.shadow(k.x + 3, top + 1, img:getWidth() - 4, img:getHeight(), 7, 7 - 3 * down, 0.6)
		-- A key pressed in gets a little less light.
		local light = 1 - 0.18 * down
		lg.setColor(light, light, light)
		lg.draw(img, k.x, top)
		local twin = twins and twins[k.name] and table.concat(twins[k.name], " ")
		if twin then
			local f = Fonts.get("print", TWIN_SIZE)
			lg.setFont(f)
			lg.setColor(Keys.TWIN_INK)
			lg.print(twin, k.x + TWIN_X[k.name], top + 18 - f:getHeight() / 2)
		end
	end
end

return Keys
