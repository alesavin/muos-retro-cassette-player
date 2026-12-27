-- Colours and stripes shared by the labels in the box and in the player.
local lg = love.graphics

local TapeArt = {}

local TWO = { { 0.95, 0.55, 0.15 }, { 0.85, 0.24, 0.20 } }
local RED_BLUE = { { 0.84, 0.12, 0.16 }, { 0.12, 0.20, 0.62 } }

function TapeArt.setColor(c, a)
	lg.setColor(c[1], c[2], c[3], a or c[4] or 1)
end

-- Fills x, y, w, h with the style's stripes: horizontal bands stacked top to bottom.
-- Returns false when the style has none.
function TapeArt.stripes(st, x, y, w, h)
	local bands
	if st.stripe == "two" then
		bands = TWO
	elseif st.stripe == "redblue" then
		bands = RED_BLUE
	elseif st.stripe == "band" then
		bands = { st.ink }
	else
		return false
	end
	local bh = h / #bands
	for i, c in ipairs(bands) do
		TapeArt.setColor(c, 0.95)
		lg.rectangle("fill", x, y + (i - 1) * bh, w, bh + 0.5)
	end
	return true
end

return TapeArt
