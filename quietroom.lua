-- language: Luau, file: quietroom.lua
-- Companion to Nulladonis. Safe to load second. Never destroys Adonis scripts.
--
-- Shares Nulladonis's getgc(true) cache (env.__GCScan) instead of taking
-- its own full heap snapshot. The first pass is synchronous for the same
-- reason as Nulladonis: it has to finish before Ascent's __namecall hook
-- goes live, or Adonis's namecallInstance detector catches the hook
-- before the detector tables are stubbed (Error 267 kick). Only the
-- periodic refresh loop is chunked.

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
	if cache.list and (now - cache.time) < (maxAge or 5) then
		return cache.list
	end
	local ok, list = pcall(getgc, true)
	if not ok then return nil end
	cache.list, cache.time = list, now
	return list
end

-- soft GC stub only (Detected is owned by Nulladonis)
local function processOne(obj)
	if type(obj) == "table" then
		local dets = rawget(obj, "Detectors")
		if type(dets) == "table" then
			for k, v in pairs(dets) do
				if type(v) == "function" then dets[k] = function() return false end end
			end
		end
	end
end

-- Synchronous first pass — reuses Nulladonis's cache from moments ago,
-- so this costs nothing extra if it's still within the shared window.
local function stub()
	local list = sharedGC(5)
	if not list then return end
	for _, obj in ipairs(list) do
		pcall(processOne, obj)
	end
end
pcall(stub)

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

task.spawn(function()
	while task.wait(30) do
		local list = sharedGC(1)
		chunkedEach(list, processOne)
	end
end)

return true
