-- Updating the app from its GitHub releases, only when asked: START in the
-- library checks, A takes the new version. Downloads run in the background
-- (curl, or wget) so the screen never freezes. The new version is unpacked
-- into data/update/new; the app then quits with Update.RESTART and
-- mux_launch.sh swaps the folders and starts it, keeping the old one until the
-- new one has started (see mux_launch.sh for the swap and the rollback).
local fs = require("lib.fs")
local quote = fs.quote

local Update = {}
Update.__index = Update

Update.RESTART = 42 -- exit code that asks mux_launch.sh to install data/update/new
Update.API = "https://api.github.com/repos/alesavin/muos-retro-cassette-player/releases/latest"
Update.SHOW = { uptodate = 3, offline = 6, failed = 6 } -- seconds a result stays in the hint
Update.RESTART_DELAY = 1 -- seconds "restarting..." shows before the app quits
Update.POLL = 0.25 -- seconds between looks at a background job

-- "v0.3.7" -> { 0, 3, 7 }; nil for anything else (a dev build).
function Update.parseVersion(s)
	if not s then
		return nil
	end
	local a, b, c = s:match("^v?(%d+)%.(%d+)%.?(%d*)")
	if not a then
		return nil
	end
	return { tonumber(a), tonumber(b), tonumber(c) or 0 }
end

-- How a version reads in the hint: "v0.3.7" (package.sh writes it without the v).
function Update.label(v)
	if v and v:match("^%d") then
		return "v" .. v
	end
	return v or "dev"
end

-- Whether version a is newer than b. Any release is newer than a dev build.
function Update.newer(a, b)
	local va, vb = Update.parseVersion(a), Update.parseVersion(b)
	if not va then
		return false
	end
	if not vb then
		return true
	end
	for i = 1, 3 do
		if va[i] ~= vb[i] then
			return va[i] > vb[i]
		end
	end
	return false
end

-- The parts of GitHub's "latest release" answer that matter: the tag and the
-- .muxapp asset's address, size and sha256 (when GitHub gives one).
function Update.parseRelease(json)
	local tag = json:match('"tag_name"%s*:%s*"([^"]+)"')
	if not tag then
		return nil
	end
	for size, between, url in json:gmatch('"size"%s*:%s*(%d+)(.-)"browser_download_url"%s*:%s*"([^"]+)"') do
		if url:match("%.muxapp$") then
			return {
				tag = tag,
				url = url,
				size = tonumber(size),
				sha256 = between:match('"digest"%s*:%s*"sha256:(%x+)"'),
			}
		end
	end
	return nil
end

local function exists(path)
	local f = io.open(path, "rb")
	if f then
		f:close()
		return true
	end
	return false
end

local function readAll(path)
	local f = io.open(path, "rb")
	if not f then
		return nil
	end
	local s = f:read("*a")
	f:close()
	return s
end

local function fileSize(path)
	local f = io.open(path, "rb")
	if not f then
		return 0
	end
	local n = f:seek("end")
	f:close()
	return n or 0
end

local function ok(r)
	return r == 0 or r == true
end

-- opts: appDir (the RetroCassette folder; without it there are no updates),
-- api (release address), exec (runs a shell command, os.execute by default).
function Update.new(opts)
	opts = opts or {}
	local self = setmetatable({}, Update)
	self.exec = opts.exec or os.execute
	self.api = opts.api or Update.API
	self.appDir = opts.appDir
	self.state = "idle"
	if self.appDir then
		self.dir = fs.join(self.appDir, "data/update")
		local v = readAll(fs.join(self.appDir, "version.txt"))
		self.current = v and v:match("^%s*(%S+)") or "dev"
		self.fetcher = self:findFetcher()
	end
	return self
end

-- Where TLS certificates usually are; handed to curl and wget in case theirs
-- were built to look elsewhere.
Update.CA_FILES = {
	"/etc/ssl/certs/ca-certificates.crt",
	"/etc/pki/tls/certs/ca-bundle.crt",
	"/etc/ssl/cert.pem",
}

-- A command that downloads url to out: curl, then wget if curl fails, with
-- LD_LIBRARY_PATH cleared (mux_launch.sh points it at LÖVE's own libraries,
-- which the system's curl must not load). Errors go to err. Nil when neither
-- can be run.
function Update:findFetcher()
	local tools = {}
	for _, t in ipairs({ "curl", "wget" }) do
		if ok(self.exec("command -v " .. t .. " >/dev/null 2>&1")) then
			tools[#tools + 1] = t
		end
	end
	if #tools == 0 then
		return nil
	end
	local env = "LD_LIBRARY_PATH="
	for _, f in ipairs(Update.CA_FILES) do
		if exists(f) then
			env = env .. " SSL_CERT_FILE=" .. quote(f) .. " CURL_CA_BUNDLE=" .. quote(f)
			break
		end
	end
	return function(url, out, err)
		local cmds = {}
		for _, t in ipairs(tools) do
			if t == "curl" then
				cmds[#cmds + 1] = env .. " curl -fsSL --connect-timeout 10 -o " .. quote(out) .. " " .. quote(url) .. " 2>>" .. quote(err)
			else
				cmds[#cmds + 1] = env .. " wget -q -T 10 -O " .. quote(out) .. " " .. quote(url) .. " 2>>" .. quote(err)
			end
		end
		return "{ " .. table.concat(cmds, " || ") .. "; }"
	end
end

-- Adds a line to data/update-log.txt (kept across runs, unlike log.txt).
function Update:log(msg)
	local f = io.open(fs.join(self.appDir, "data/update-log.txt"), "ab")
	if f then
		f:write(os.date("%Y-%m-%d %H:%M:%S "), msg, "\n")
		f:close()
	end
end

-- What a failed download said, for the log.
function Update:errorText(name)
	local s = readAll(self:path(name .. ".err")) or ""
	s = s:gsub("%s+", " ")
	return s:sub(-300)
end

-- Whether START can check: on the device, with a way to download.
function Update:available()
	return self.fetcher ~= nil
end

function Update:path(name)
	return fs.join(self.dir, name)
end

-- Runs cmd in the background; its exit code lands in data/update/<name>.done.
function Update:spawn(name, cmd)
	local done, pid = self:path(name .. ".done"), self:path(name .. ".pid")
	os.remove(done)
	self.exec("mkdir -p " .. quote(self.dir))
	self.exec("( " .. cmd .. " & echo $! > " .. quote(pid) .. "; wait $!; echo $? > " .. quote(done .. ".tmp")
		.. "; mv " .. quote(done .. ".tmp") .. " " .. quote(done) .. " ) >/dev/null 2>&1 &")
	self.job = name
	self.nextPoll = 0
end

-- The background job's exit code once it has finished, else nil.
function Update:jobResult()
	local s = self.job and readAll(self:path(self.job .. ".done"))
	return s and tonumber(s:match("%d+"))
end

function Update:stopJob()
	if self.job then
		self.exec("kill $(cat " .. quote(self:path(self.job .. ".pid")) .. ") >/dev/null 2>&1")
		self.job = nil
	end
end

function Update:set(state, now)
	self.state = state
	self.since = now
	self.changed = true
end

-- START: ask GitHub for the latest release.
function Update:check(now)
	if not self:available() or (self.state ~= "idle" and not Update.SHOW[self.state]) then
		return
	end
	os.remove(self:path("release.json"))
	self.exec("mkdir -p " .. quote(self.dir))
	os.remove(self:path("check.err"))
	self:spawn("check", self.fetcher(self.api, self:path("release.json"), self:path("check.err")))
	self:set("checking", now)
end

-- A on "v0.3.7 > v0.4.0": download and unpack it.
function Update:accept(now)
	if self.state ~= "found" then
		return
	end
	self.received = 0
	os.remove(self:path("download.err"))
	self:spawn("download", self.fetcher(self.release.url, self:path("new.muxapp"), self:path("download.err")))
	self:set("downloading", now)
end

-- B: not now, or stop the check or download.
function Update:cancel(now)
	if self.state == "checking" or self.state == "downloading" then
		self:stopJob()
	elseif self.state ~= "found" and not Update.SHOW[self.state] then
		return
	end
	self:set("idle", now)
end

function Update:fail(now)
	self.job = nil
	self:set("failed", now)
end

-- After a download: the size and sha256 must match, then unpack beside the app.
function Update:unpack(now)
	local zip = self:path("new.muxapp")
	local r = self.release
	if r.size and fileSize(zip) ~= r.size then
		self:log("download has " .. fileSize(zip) .. " bytes, expected " .. r.size)
		return self:fail(now)
	end
	if r.sha256 then
		local p = io.popen("sha256sum " .. quote(zip) .. " 2>/dev/null")
		local out = p and p:read("*a") or ""
		if p then
			p:close()
		end
		local sum = out:match("^(%x+)")
		if sum and sum:lower() ~= r.sha256:lower() then
			self:log("download's sha256 doesn't match the release")
			return self:fail(now)
		end
	end
	local new = self:path("new")
	self:spawn("unpack", "rm -rf " .. quote(new) .. " && mkdir -p " .. quote(new) .. " && unzip -q " .. quote(zip) .. " -d " .. quote(new) .. " 2>" .. quote(self:path("unpack.err")))
	self:set("installing", now)
end

-- Advances background work. Returns true when what the hint shows changed.
function Update:update(now)
	self.changed = false
	local s = self.state
	local show = Update.SHOW[s]
	if show and now - self.since >= show then
		self:set("idle", now)
	elseif s == "restart" and now - self.since >= Update.RESTART_DELAY then
		self.quit = true
	elseif self.job and now >= self.nextPoll then
		self.nextPoll = now + Update.POLL
		local code = self:jobResult()
		if s == "downloading" then
			local got = fileSize(self:path("new.muxapp"))
			if got ~= self.received then
				self.received = got
				self.changed = true
			end
		end
		if code then
			self.job = nil
			if s == "checking" then
				local json = code == 0 and readAll(self:path("release.json"))
				local r = json and Update.parseRelease(json)
				if not json then
					self:log("check failed (exit " .. code .. "): " .. self:errorText("check"))
					self:set("offline", now)
				elseif not r then
					self:log("no .muxapp in the latest release")
					self:set("failed", now)
				elseif Update.newer(r.tag, self.current) then
					self.release = r
					self:set("found", now)
				else
					self:set("uptodate", now)
				end
			elseif s == "downloading" then
				if code == 0 then
					self:unpack(now)
				else
					self:log("download failed (exit " .. code .. "): " .. self:errorText("download"))
					self:fail(now)
				end
			elseif s == "installing" then
				local app = self:path("new/RetroCassette")
				if code == 0 and exists(fs.join(app, "mux_launch.sh")) and exists(fs.join(app, "game/main.lua")) then
					local f = io.open(self:path("ready"), "wb")
					if f then
						f:write(self.release.tag, "\n")
						f:close()
						self:log("ready to install " .. self.release.tag)
						self:set("restart", now)
					else
						self:log("can't write data/update/ready")
						self:fail(now)
					end
				else
					self:log("unpack failed (exit " .. code .. "): " .. self:errorText("unpack"))
					self:fail(now)
				end
			end
		end
	end
	return self.changed
end

-- Download progress, 0..1.
function Update:progress()
	local size = self.release and self.release.size
	if not size or size == 0 then
		return 0
	end
	return math.min(1, (self.received or 0) / size)
end

-- The lines the library's hint rolls through for the current state (nil when
-- idle), each { text, color = "amber"|"red"|nil, bar = 0..1|nil }.
function Update:lines()
	local s = self.state
	local new = Update.label(self.release and self.release.tag)
	local current = Update.label(self.current)
	if s == "checking" then
		return { { "checking update..." } }
	elseif s == "found" then
		return { { current .. "  ›  " .. new, color = "amber" }, { "A  update  ·  B  no" } }
	elseif s == "downloading" then
		return { { string.format("updating  %d%%", math.floor(self:progress() * 100)), bar = self:progress() } }
	elseif s == "installing" then
		return { { "installing..." } }
	elseif s == "restart" then
		return { { "restarting..." } }
	elseif s == "uptodate" then
		return { { "up to date  ·  " .. current } }
	elseif s == "offline" then
		return { { "offline" }, { "install by hand" } }
	elseif s == "failed" then
		return { { "update failed", color = "red" }, { "kept " .. current } }
	end
	return nil
end

-- The new version has started: forget the old one (mux_launch.sh keeps it
-- until now, to go back to if the new one doesn't start).
function Update:started()
	if self.appDir and exists(fs.join(self.appDir, "data/update-trial")) then
		os.remove(fs.join(self.appDir, "data/update-trial"))
		self.exec("rm -rf " .. quote(fs.join(self.appDir, "data/previous")))
	end
end

return Update
