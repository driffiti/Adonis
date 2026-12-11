-- language: Luau, file: Nulladonis.lua, target: Roblox client
-- Minimal Adonis soft shield — no heavy getgc, no second namecall stack.
-- Ascent owns __namecall for combat. This file only:
--   * blocks client Kick
--   * soft-stubs detector tables once
--   * silences LogService.MessageOut connections
--   * never Destroy/Disable Adonis scripts (avoids Error 267)
--
-- Fix vs previous version: getgc(true) is now scanned once and shared
-- (env.__GCScan) across Nulladonis/quietroom/Ascent instead of each file
-- walking the whole heap on its own, and every heap walk is chunked with
-- task.wait() between batches so a large Adonis heap can't block a frame
-- for multiple seconds at inject time.

local env = (getgenv and getgenv()) or _G
if env.__Nulladonis then return end
env.__Nulladonis = true
local DEBUG = env.__AscentDebug == true

local Players = game:GetService("Players")
local LogService = game:GetService("LogService")
local lp = Players.LocalPlayer
local ncc = newcclosure or function(f) return f end

pcall(function()
	if hookfunction and lp and type(lp.Kick) == "function" then
		hookfunction(lp.Kick, ncc(function() end))
	end
end)

local function silenceLog()
	if not getconnections then return end
	for _, c in ipairs(getconnections(LogService.MessageOut)) do
		pcall(function() c:Disable() end)
		pcall(function() c:Disconnect() end)
	end
end
pcall(silenceLog)

-- Shared, rate-limited getgc(true) cache. Any of Nulladonis/quietroom/Ascent
-- calling this within `maxAge` seconds of each other gets the same list
-- instead of re-walking the whole VM heap again.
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

-- Chunked walk: processes `perStep` objects then yields a frame, so a
-- 30k+ object Adonis heap spreads across ~60 frames instead of one block.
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

local function dead() return false end
local function live(a) if a == "_" then return true end return true end

local function softStub()
	local list = sharedGC(1)
	if not list then return end
	chunkedEach(list, function(obj)
		if type(obj) == "table" then
			local d = rawget(obj, "Detected")
			if type(d) == "function" and hookfunction then
				pcall(hookfunction, d, ncc(live))
			elseif d ~= nil then
				obj.Detected = live
			end
			local dets = rawget(obj, "Detectors")
			if type(dets) == "table" then
				for k, v in pairs(dets) do
					if type(v) == "function" then dets[k] = dead end
				end
			end
		end
	end)
end

-- Run the first pass off the inject thread so UI/library load isn't
-- stuck waiting behind a full heap walk.
task.spawn(function()
	pcall(softStub)
end)

task.spawn(function()
	while task.wait(30) do
		pcall(softStub)
		pcall(silenceLog)
	end
end)

if DEBUG then print("[Nulladonis] minimal shield (chunked)") end
