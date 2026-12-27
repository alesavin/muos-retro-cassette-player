-- Drives the app with scripted input and saves screenshots to the LÖVE save
-- folder (~/.local/share/love/rc-harness). Run it with scripts/screenshots.sh.
local GAME = os.getenv("GAME")
package.path = GAME .. "/?.lua;" .. package.path
dofile(GAME .. "/main.lua")
local Input = require("lib.input")

local function tap(key)
	Input.keypressed(key)
	Input.keyreleased(key)
end

local Frame = require("lib.frame")
local Fonts = require("lib.fonts")
local Real = require("lib.real")

-- The app's assets aren't in this game's folder, so read them directly.
local function asset(path)
	local f = assert(io.open(GAME .. "/assets/" .. path, "rb"))
	local data = f:read("*a")
	f:close()
	return love.filesystem.newFileData(data, path:match("([^/]+)$"))
end

function Fonts.source(name)
	return asset("fonts/" .. name .. ".ttf")
end

function Real.source(name)
	return asset("real/" .. name .. ".png")
end

local function shot(name)
	return function()
		Frame.invalidate() -- static screens are only drawn on change
		love.graphics.captureScreenshot(name .. ".png")
	end
end

-- Frame number -> step (the loop runs at 30 per second). scripts/screenshots.sh
-- makes nine albums, in this order: After Hours Jazz Club, Backseat Summer,
-- Coastal Drive, Garage Band Demos and Other Loud Mistakes, Kitchen Radio, Midnight Synth, ..., then
-- two singles loose at the top: Paper Planes, Rooftop Summer.
-- Keys: arrows = D-pad, z = A, x = B, a/s/d/f = L1 (REW) / L2 (STOP) / R2 (PLAY) / R1 (FF).
local steps = {
	[30] = shot("01-library"),
	[32] = function() tap("right") end, -- open it: its songs as tapes
	[34] = function() tap("down") end,
	[50] = shot("02-album"),
	[60] = function() tap("d") end, -- PLAY: tape in, from song 2
	[200] = shot("03-playing"),
	[202] = function() tap("d") end, -- PLAY again: pause
	[230] = shot("04-paused"),
	[232] = function() tap("d") tap("right") end, -- resume, D-pad right: next song
	[236] = shot("05a-skip"),
	[250] = shot("05b-skipped"),
	[252] = function() Input.keypressed("f") end, -- hold FF: cue
	[290] = shot("05-cue"),
	[292] = function() Input.keyreleased("f") tap("s") end, -- EJECT: to the library, still playing
	[330] = shot("06-library-playing"),
	[332] = function() tap("s") end, -- EJECT in the library: back to the player
	[360] = shot("07-back"),
	[362] = function() tap("s") tap("left") end, -- to the library, up a folder
	[380] = shot("08-up"),
	[382] = function() tap("down") tap("down") tap("down") end, -- Midnight Synth
	[400] = function() tap("d") end, -- PLAY: swaps the tape
	[540] = shot("09-another-tape"),
	[542] = function() tap("s") for _ = 1, 4 do tap("down") end end, -- library: the single Paper Planes
	[600] = shot("10-singles"),
	[602] = function() tap("d") end, -- PLAY: a single is a tape of its own
	[740] = shot("11-single-playing"),
	[742] = function() tap("s") for _ = 1, 6 do tap("up") end tap("right") tap("right") end, -- Garage Band Demos and Other Loud Mistakes / Rehearsals
	[750] = shot("12-nested"), -- under 0.5 s: lengths known from Garage Band Demos and Other Loud Mistakes' measurement
	-- Updates (scripts/screenshots.sh serves a v9.9.9 release from a folder):
	-- the hint rolls up to "START  check update" after 15 s.
	[1648] = shot("13a-hint-rolling"),
	[1690] = shot("13-hint-start"),
	[1692] = function() tap("space") end, -- START: check
	[1693] = shot("14-checking"),
	[1720] = shot("15-found"),
	[1990] = shot("15b-found-answer"), -- rolled to "A  update  ·  B  no"
	[1992] = function() tap("z") end, -- A: download, unpack, then the app quits with 42
	[1994] = shot("16-updating"),
	[2060] = function() love.event.quit() end,
}

-- First leave the box alone for a while: the lengths of all the tapes in view
-- fill in. Then go down to Coastal Drive. The steps above run after this.
local REST = 150
local shifted = {}
for f, step in pairs(steps) do
	shifted[f + REST] = step
end
steps = shifted
steps[REST - 60] = shot("00-lengths")
steps[REST] = function() tap("down") tap("down") end

-- Started a second time (scripts/screenshots.sh): the tape from the first run
-- is still in, paused where it was; PLAY carries on.
if os.getenv("RC_HARNESS_AGAIN") == "1" then
	steps = {
		[60] = shot("17-reopened"),
		[62] = function() tap("d") end,
		[180] = shot("18-carries-on"),
		-- The README's four pictures, one after another: Midnight Synth plays; in
		-- the box Backseat Summer is chosen; its fourth song plays; inside it.
		[190] = function() tap("s") for _ = 1, 5 do tap("down") end tap("d") end,
		[330] = shot("readme-deck"),
		[332] = function() tap("s") for _ = 1, 4 do tap("up") end end,
		[480] = shot("readme-library"),
		[482] = function() tap("right") for _ = 1, 3 do tap("down") end tap("d") end,
		[690] = shot("readme-deck-2"),
		[692] = function() tap("s") end,
		[780] = shot("readme-album"),
		[790] = function() love.event.quit() end,
	}
end

-- The run with long tapes: albums and songs of an hour and more (Night Sessions, Two
-- Sides, the single Rain on a Tent), and Very Long Names.
if os.getenv("RC_HARNESS_AGAIN") == "long" then
	steps = {
		[90] = shot("long-library"),
		[92] = function() tap("d") end, -- Night Sessions
		[200] = shot("long-album"),
		[202] = function() tap("right") end,
		[330] = shot("long-album-second"),
		[332] = function() tap("s") tap("right") end,
		[400] = shot("long-songs"),
		[402] = function() tap("left") tap("down") tap("d") end,
		[520] = shot("long-two-hours"),
		[522] = function() tap("s") tap("down") tap("down") tap("d") end,
		[640] = shot("long-single"),
		[642] = function() tap("s") tap("up") tap("right") end,
		[700] = shot("long-names"),
		[702] = function() tap("down") tap("down") tap("d") end,
		[820] = shot("long-names-playing"),
		[830] = function() love.event.quit() end,
	}
end

local frame = 0
local update = love.update
love.update = function()
	frame = frame + 1
	if steps[frame] then
		steps[frame]()
	end
	update(1 / 60)
end
