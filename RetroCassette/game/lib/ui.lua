-- Drawing and text helpers shared by the screens.
local utf8 = require("utf8")
local lg = love.graphics

local ui = {}

-- File names aren't guaranteed to be UTF-8, and LÖVE errors when printing invalid text.
function ui.safe(s)
	if utf8.len(s) then
		return s
	end
	return (s:gsub("[\128-\255]", "?"))
end

-- Cuts text short with "..." to fit maxw, not leaving a dash or an open bracket before it.
function ui.ellipsize(font, text, maxw)
	if font:getWidth(text) <= maxw then
		return text
	end
	while #text > 0 and font:getWidth(text .. "...") > maxw do
		local off = utf8.offset(text, -1)
		text = off and text:sub(1, off - 1) or ""
	end
	return (text:gsub("[%s%-%(%[,:;&]+$", "")) .. "..."
end

function ui.setScissor(x, y, w, h)
	if x then
		lg.setScissor(x, y, w, h)
	else
		lg.setScissor()
	end
end

-- Clips to a rectangle given in the current transform's coordinates
-- (love.graphics.setScissor ignores transforms).
local function transformedRect(x, y, w, h)
	local x1, y1 = lg.transformPoint(x, y)
	local x2, y2 = lg.transformPoint(x + w, y + h)
	return math.floor(x1), math.floor(y1), math.ceil(x2 - x1), math.ceil(y2 - y1)
end

function ui.clip(x, y, w, h)
	lg.setScissor(transformedRect(x, y, w, h))
end

-- The green play sign beside a tape.
function ui.playSign(x, y, s)
	lg.polygon("fill", x, y, x, y + s, x + s * 0.85, y + s / 2)
end

return ui
