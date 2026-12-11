-- language: Luau, file: Nulladonis.lua
-- Soft Adonis shield. Kick + log first. getgc neuter is DEFERRED so inject
-- does not freeze on large heaps. Ascent installs namecall after one frame.

local env = (getgenv and getgenv()) or _G
if env.__Nulladonis then return end
env.__Nulladonis = true
local DEBUG = env.__AscentDebug == true

local Players = game:GetService("Players")
local LogService = game:GetService("LogService")
local lp = Players.LocalPlayer
local ncc = newcclosure or function(f) return f end

local function clog(msg)
	local line = string.format("[Nulladonis %s] %s", os.date("%H:%M:%S"), tostring(msg))
	env.__AscentCrashLog = env.__AscentCrashLog or {}
	local log = env.__AscentCrashLog
	log[#log + 1] = line
	if #log > 100 then table.remove(log, 1) end
	pcall(function()
		if writefile then writefile("AscentCrashLog.txt", table.concat(log, "\n")) end
	end)
	if DEBUG then print(line) end
end

pcall(function()
	if hookfunction and lp and type(lp.Kick) == "function" then
		hookfunction(lp.Kick, ncc(function() end))
		clog("Kick hooked")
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

env.__GCScan = env.__GCScan or { list = nil, time = 0 }
local function sharedGC(maxAge)
	if not getgc then return nil end
	local now = os.clock()
	local cache = env.__GCScan
	if cache.list and (now - cache.time) < (maxAge or 5) then return cache.list end
	local t0 = os.clock()
	local ok, list = pcall(getgc, true)
	if not ok then clog("getgc failed: " .. tostring(list)); return nil end
	cache.list, cache.time = list, now
	clog(string.format("getgc %d objs in %.3fs", #list, os.clock() - t0))
	return list
end

local function dead() return false end
local function live(a) if a == "_" then return true end return true end

local function processOne(obj)
	if type(obj) ~= "table" then return end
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

-- DEFERRED first neuter — never block inject
task.spawn(function()
	task.wait(0.05)
	local list = sharedGC(5)
	if not list then return end
	local n = #list
	local i = 1
	local per = 250
	while i <= n do
		local stop = math.min(i + per - 1, n)
		for j = i, stop do pcall(processOne, list[j]) end
		i = stop + 1
		if i <= n then task.wait() end
	end
	clog("first neuter done")
	env.__NulladonisReady = true
end)

task.spawn(function()
	while task.wait(30) do
		pcall(silenceLog)
		local list = sharedGC(1)
		if list then
			local n, i, per = #list, 1, 400
			while i <= n do
				local stop = math.min(i + per - 1, n)
				for j = i, stop do pcall(processOne, list[j]) end
				i = stop + 1
				if i <= n then task.wait() end
			end
		end
	end
end)

clog("loaded (neuter deferred)")
