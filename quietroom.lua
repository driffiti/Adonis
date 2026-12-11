-- language: Luau, file: quietroom.lua
-- Companion to Nulladonis. Safe to load second. Never destroys Adonis scripts.
--
-- Fix vs previous version: reuses Nulladonis's shared getgc(true) cache
-- (env.__GCScan) instead of taking its own full heap snapshot, and the
-- stub pass is chunked with task.wait() so a 2.5s full-heap walk doesn't
-- stall frames on a large Adonis server.

local env = (getgenv and getgenv()) or _G
if env.__Quietroom then return end
env.__Quietroom = true

local Players = game:GetService("Players")
local LogService = game:GetService("LogService")
local lp = Players.LocalPlayer
local ncc = newcclosure or function(f) return f end

pcall(function()
	if hookfunction and lp and type(lp.Kick) == "function" then
		hookfunction(lp.Kick, ncc(function() end))
	end
end)

pcall(function()
	if not getconnections then return end
	for _, c in ipairs(getconnections(LogService.MessageOut)) do
		pcall(function() c:Disable() end)
		pcall(function() c:Disconnect() end)
	end
end)

env.__GCScan = env.__GCScan or { list = nil, time = 0 }
local function sharedGC(maxAge)
	if not getgc then return nil end
	local now = os.clock()
	local cache = env.__GCScan
	if cache.list and (now - cache.time) < (maxAge or 1) then
		return cache.list
	end
	local ok, list = pcall(getgc, true)
	if not ok then return nil end
	cache.list, cache.time = list, now
	return list
end

local function chunkedEach(list, fn, perStep)
	if not list then return end
	perStep = perStep or 400
	local n = #list
	local i = 1
	while i <= n do
		local stop = math.min(i + perStep - 1, n)
		for j = i, stop do
			pcall(fn, list[j])
		end
		i = stop + 1
		if i <= n then task.wait() end
	end
end

-- soft GC stub only (Detected is owned by Nulladonis)
local function stub()
	-- small maxAge so it still re-checks periodically, but shares the
	-- snapshot with Nulladonis if one was just taken
	local list = sharedGC(2)
	chunkedEach(list, function(obj)
		if type(obj) == "table" then
			local dets = rawget(obj, "Detectors")
			if type(dets) == "table" then
				for k, v in pairs(dets) do
					if type(v) == "function" then dets[k] = function() return false end end
				end
			end
		end
	end)
end

task.spawn(function()
	pcall(stub)
end)

-- was every 2.5s doing a full untracked heap walk; now shares the cache
-- and is chunked, so the interval can stay tight without hitching frames
task.spawn(function()
	while task.wait(5) do pcall(stub) end
end)

return true
