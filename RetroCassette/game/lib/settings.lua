-- Small settings files in the LÖVE save folder: settings.txt (key=value), and
-- tape.txt with the tape in the player and where it is. The tape is written
-- often, so it has its own file: a power cut in the middle loses only that.
local Settings = {
	values = {
		lastDir = "",
	},
}

local FILE = "settings.txt"
local TAPE_FILE = "tape.txt"

local savedTape -- what tape.txt holds, as far as this run knows

function Settings.load()
	local contents = love.filesystem.getInfo(FILE) and love.filesystem.read(FILE)
	if not contents then
		return
	end
	local v = Settings.values
	for key, value in contents:gmatch("([%w_]+)=([^\n]*)") do
		if key == "lastDir" then
			v.lastDir = value
		end
	end
end

function Settings.save()
	local v = Settings.values
	love.filesystem.write(FILE, string.format("lastDir=%s\n", v.lastDir))
end

-- Notes the song under the head and the seconds into it; path nil: no tape.
function Settings.saveTape(path, offset)
	local text = path and string.format("%.1f\n%s\n", offset, path) or ""
	if text ~= savedTape then
		savedTape = text
		love.filesystem.write(TAPE_FILE, text)
	end
end

-- The noted song's path and the seconds into it, or nil.
function Settings.loadTape()
	local contents = love.filesystem.getInfo(TAPE_FILE) and love.filesystem.read(TAPE_FILE)
	local offset, path = (contents or ""):match("^([%d.]+)\n([^\n]+)\n$")
	offset = tonumber(offset)
	if not offset then
		return nil
	end
	return path, offset
end

return Settings
