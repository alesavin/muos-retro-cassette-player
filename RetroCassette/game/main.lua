local Battery = require("lib.battery")
local Browser = require("lib.browser")
local Deck = require("lib.deck")
local Durations = require("lib.durations")
local Frame = require("lib.frame")
local Input = require("lib.input")
local Lengths = require("lib.lengths")
local LibraryView = require("lib.library_view")
local Loader = require("lib.loader")
local Probe = require("lib.probe")
local Scaler = require("lib.scaler")
local Settings = require("lib.settings")
local Sfx = require("lib.sfx")
local Tape = require("lib.tape")
local Update = require("lib.update")
local Walkman = require("lib.walkman")
local fs = require("lib.fs")
local ui = require("lib.ui")

-- Buttons for the player's keys. L2 (EJECT) and B don't reach the deck: they
-- switch between the player and the library, and the tape keeps playing.
local KEY_FOR_ACTION = { l1 = "rew", r2 = "play", r1 = "ff", a = "play" }

local screen = "library" -- library | deck
local deck, browser, library, walkman, updater
local stillSince = 0 -- when the library's choice last changed, and what it was
local lastView = {}
local TAPE_SAVE_EVERY = 30 -- seconds: a handheld may be switched off without closing the app
local tapeSavedAt = 0
local nowPlaying -- path of the song at the tape's current position, or nil

local function clunk()
	Sfx.clunk(0.5)
end

-- Notes the tape in the player and where it is, to put it back next time. One
-- that has run to its end isn't kept: PLAY would do nothing on it.
local function saveTape()
	local tape = deck.tape
	tapeSavedAt = love.timer.getTime()
	if not tape or deck.t >= tape.length then
		Settings.saveTape(nil)
		return
	end
	local track = deck:currentTrack()
	Settings.saveTape(track.path, math.max(0, deck.t - track.start))
end

-- Puts back the tape that was in the player when the app closed, paused where
-- it was, and shows the player.
local function restoreTape()
	local path, offset = Settings.loadTape()
	if not path then
		return
	end
	local paths, index = browser:tapeWith(path)
	if not paths then
		return
	end
	local tape = Tape.new(paths)
	tape:setDuration(index, Probe.duration(path)) -- a few kilobytes of its header
	deck:insertPaused(tape, index, offset)
	Durations.probe(tape)
	walkman:settle(deck:progress())
	screen = "deck"
end

local function insertTape(paths, index)
	if not paths then
		return
	end
	Loader.clear() -- the old tape's read-ahead isn't needed any more
	local tape = Tape.new(paths)
	deck:insert(tape, tape.tracks[index].start)
	Durations.probe(tape)
	deck:press("play")
	screen = "deck"
	Settings.values.lastDir = browser.path or ""
	Settings.save()
	saveTape()
end

-- Back to the player, the tape as it was.
local function toPlayer()
	clunk()
	screen = "deck"
end

-- R2 / A in the library: puts the chosen tape in and plays it. Choosing the
-- tape that's already in (its album, or the song playing now) only goes back
-- to the player, unless that tape has run to its end.
local function playChosen()
	local e = browser.entries[browser.sel]
	local paths, index = browser:playSelection()
	if not paths then
		return
	end
	local tape = deck.tape
	local over = tape and deck.mode == "stop" and deck.t >= tape.length
	if tape and not over and tape:hasPaths(paths) and (e.kind == "dir" or deck:currentTrack() == tape.tracks[index]) then
		toPlayer()
	else
		insertTape(paths, index)
	end
end

-- The library uses the player's keys: L1/R1 jump a letter among albums (a pile
-- of tapes among songs), R2 (PLAY) or A puts the tape in, D-pad right opens an
-- album to show its songs and D-pad left goes back up. L2 (EJECT) or B goes
-- back to the player while a tape is in it, otherwise back up too.
local function libraryAction(action, isRepeat)
	-- While an update asks or works, A and B answer it.
	local u = updater.state
	if (action == "a" or action == "b") and u ~= "idle" then
		if not isRepeat then
			if action == "a" then
				updater:accept(love.timer.getTime())
			else
				updater:cancel(love.timer.getTime())
			end
		end
		return
	end
	if action == "up" then
		browser:move(-1, not isRepeat)
	elseif action == "down" then
		browser:move(1, not isRepeat)
	elseif isRepeat then
		return
	elseif action == "l1" then
		browser:flip(-1)
	elseif action == "r1" then
		browser:flip(1)
	elseif action == "right" then
		browser:openSelection()
	elseif action == "r2" or action == "a" then
		playChosen()
	elseif (action == "l2" or action == "b") and deck.tape then
		toPlayer()
	elseif action == "l2" or action == "b" or action == "left" then
		browser:back()
	end
end

-- How far each library key is pressed: a key also goes down for its twin.
local function libraryKeys()
	local function down(...)
		for _, a in ipairs({ ... }) do
			if Input.isDown(a) then
				return 1
			end
		end
		return 0
	end
	local stop = deck.tape and down("l2", "b") or down("l2", "b", "left")
	return { rew = down("l1"), stop = stop, play = down("r2", "a"), ff = down("r1") }
end

local function deckAction(action)
	if action == "left" or action == "right" then
		deck:skip(action == "right" and 1 or -1)
		return
	end
	if action == "l2" or action == "b" then
		-- EJECT: to the library; the tape plays on.
		deck:letGo()
		clunk()
		screen = "library"
		return
	end
	local key = KEY_FOR_ACTION[action]
	if key then
		deck:press(key)
		if deck.mode == "pause" then
			saveTape()
		end
	end
end

local function onAction(action, isRepeat)
	Frame.invalidate()
	if action == "quit" then
		love.event.quit()
	elseif screen == "library" then
		libraryAction(action, isRepeat)
	elseif not isRepeat then
		deckAction(action)
	end
end

local function onRelease(action)
	-- START in the library checks for a new version. On release, and not with
	-- Select held, as Select + Start quits.
	if action == "start" and screen == "library" and not Input.isDown("select") then
		updater:check(love.timer.getTime())
	end
	local key = KEY_FOR_ACTION[action]
	if screen == "deck" and key then
		deck:release(key)
	end
	Frame.invalidate()
end

function love.load()
	love.mouse.setVisible(false)
	Settings.load()
	Scaler.init(Walkman.WIDTH, Walkman.HEIGHT)
	Sfx.init()
	Durations.init()
	Loader.init()
	Lengths.init()
	Battery.find()

	deck = Deck.new({ onClunk = clunk })
	deck:setVolume(1) -- the device's volume buttons set the level
	walkman = Walkman.new()
	library = LibraryView.new()
	updater = Update.new({ appDir = os.getenv("RC_APP_DIR"), api = os.getenv("RC_UPDATE_API") })
	updater:started()
	library.version = updater.current and Update.label(updater.current) -- shown in the library's corner

	browser = Browser.new(fs.musicRoots())
	local last = Settings.values.lastDir
	if last ~= "" and fs.isDir(last) then
		browser:open(last)
	else
		browser:openRoots()
	end
	restoreTape()

	Input.onAction = onAction
	Input.onRelease = onRelease
end

function love.update(dt)
	Input.update(dt)
	if Durations.update(deck.tape) then
		Frame.invalidate() -- the tape's length changed: redraw the window scale
	end
	Loader.update()
	-- The library shows the length of every folder in view (all the songs under
	-- it) once it's measured; inside a folder of songs, that folder is measured
	-- so its songs show their lengths.
	local now = love.timer.getTime()
	if lastView.path ~= browser.path or lastView.sel ~= browser.sel or lastView.screen ~= screen then
		lastView = { path = browser.path, sel = browser.sel, screen = screen }
		stillSince = now
	end
	Lengths.want(screen == "library" and browser:nextToMeasure(Lengths.measured) or nil, stillSince)
	if Lengths.update(now) then
		Frame.invalidate()
	end
	if Battery.update(love.timer.getTime()) then
		Frame.invalidate() -- the charge changed: redraw the battery line
	end
	deck:update(dt)
	if deck.mode == "play" and now - tapeSavedAt >= TAPE_SAVE_EVERY then
		saveTape()
	end
	local keys = deck:keysDown()
	keys.stop = (Input.isDown("l2") or Input.isDown("b")) and 1 or 0
	walkman:update(dt, {
		speed = deck:tapeSpeed(),
		progress = deck:progress(),
		keys = keys,
		head = deck:headPosition(),
	})
	if updater:update(love.timer.getTime()) then
		Frame.invalidate()
	end
	if updater.quit then
		love.event.quit(Update.RESTART) -- mux_launch.sh installs the new version and starts it
	end
	local lkeys = libraryKeys()
	if updater.state == "downloading" or updater.state == "installing" or updater.state == "restart" then
		lkeys.play = 1 -- PLAY stays down while the new version is recorded
	end
	library:update(dt, browser, lkeys, updater:lines(), updater:available())
	Sfx.update(deck)
	local moving = screen == "deck" and walkman:isMoving() or screen == "library" and library:isMoving()
	-- The library marks the song playing, so it changes when the tape moves on.
	local track = deck:currentTrack()
	local playing = track and track.path or nil
	if playing ~= nowPlaying then
		nowPlaying = playing
		Frame.invalidate()
	end
	Frame.update(moving)
end

function love.quit()
	saveTape()
end

function love.draw()
	Scaler.begin()
	if screen == "deck" then
		local track = deck:currentTrack()
		local single = track and browser:isSingle(track.path)
		walkman:draw({
			title = track and LibraryView.songTitle(track.path) or "",
			-- A single has no album to name.
			subtitle = track and not single and ui.safe(fs.basename(fs.parent(track.path))) or "",
			tapeLength = deck.tape and deck.tape.length,
			position = deck.t,
			style = LibraryView.tapeStyle(track and track.path or "", single),
		})
	else
		library:draw(browser, nowPlaying)
	end
	Scaler.finish()
end

-- LÖVE's standard loop, paced by lib/frame.lua: sleeps out each period, redraws
-- when something changed or moves, and otherwise re-shows the last frame.
function love.run()
	love.load(love.arg.parseGameArguments(arg), arg)
	love.timer.step()
	return function()
		local start = love.timer.getTime()
		love.event.pump()
		for name, a, b, c, d, e, f in love.event.poll() do
			if name == "quit" and not (love.quit and love.quit()) then
				return a or 0
			end
			love.handlers[name](a, b, c, d, e, f)
		end
		love.update(love.timer.step())
		local frame = love.graphics.isActive() and Frame.next(love.timer.getTime())
		if frame then
			love.graphics.origin()
			love.graphics.clear(love.graphics.getBackgroundColor())
			if frame == "draw" then
				love.draw()
			else
				Scaler.finish() -- the last frame again, without redrawing the scene
			end
			love.graphics.present()
		end
		local rest = Frame.period() - (love.timer.getTime() - start)
		love.timer.sleep(rest > 0.001 and rest or 0.001)
	end
end

function love.keypressed(key, _, isRepeat)
	if not isRepeat then
		Input.keypressed(key)
	end
end

function love.keyreleased(key)
	Input.keyreleased(key)
end

function love.gamepadpressed(_, button)
	Input.gamepadpressed(button)
end

function love.gamepadreleased(_, button)
	Input.gamepadreleased(button)
end

function love.gamepadaxis(_, axis, value)
	Input.gamepadaxis(axis, value)
end

function love.resize()
	Frame.invalidate()
end
