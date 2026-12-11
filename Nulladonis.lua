-- language: Luau, file: Nulladonis.lua
-- SYNCHRONOUS Detected/Detectors neuter before any script installs __namecall.
local env = (getgenv and getgenv()) or _G
if env.__Nulladonis then return end
env.__Nulladonis = true

local ncc = newcclosure or function(f) return f end
local lp = game:GetService("Players").LocalPlayer
local live = function(a) if a == "_" then return true end return true end
local dead = function() return false end

local function clog(msg)
	env.__AscentCrashLog = env.__AscentCrashLog or {}
	local line = string.format("[Nulladonis %s] %s", os.date("%H:%M:%S"), tostring(msg))
	env.__AscentCrashLog[#env.__AscentCrashLog+1] = line
	pcall(function() if writefile then writefile("AscentCrashLog.txt", table.concat(env.__AscentCrashLog, "\n")) end end)
end

pcall(function()
	if hookfunction and lp and type(lp.Kick) == "function" then
		hookfunction(lp.Kick, ncc(function() end))
		clog("Kick hooked")
	end
end)

pcall(function()
	local LS = game:GetService("LogService")
	if getconnections then
		for _, c in ipairs(getconnections(LS.MessageOut)) do pcall(function() c:Disable() end) end
	end
end)

local function neuterList(list)
	for i = 1, #list do
		local obj = list[i]
		if type(obj) == "table" then
			local d = rawget(obj, "Detected")
			if type(d) == "function" and hookfunction then
				pcall(hookfunction, d, ncc(live))
			elseif d ~= nil then
				pcall(function() obj.Detected = live end)
			end
			local dets = rawget(obj, "Detectors") or rawget(obj, "Detections")
			if type(dets) == "table" then
				for k, v in pairs(dets) do
					if type(v) == "function" then dets[k] = dead
					elseif type(v) == "table" then
						if type(rawget(v, "Run")) == "function" then v.Run = dead end
						rawset(v, "Enabled", false)
					end
				end
			end
			for _, key in ipairs({
				"namecallInstance", "NamecallInstance", "indexInstance", "IndexInstance",
				"IndexInstanceDetector", "namecall", "Namecall",
			}) do
				local v = rawget(obj, key)
				if type(v) == "function" then pcall(function() obj[key] = dead end)
				elseif type(v) == "table" then
					rawset(v, "Enabled", false)
					if type(rawget(v, "Run")) == "function" then v.Run = dead end
				end
			end
		end
	end
end

if getgc then
	local t0 = os.clock()
	local ok, list = pcall(getgc, true)
	if ok then
		neuterList(list)
		clog(string.format("sync neuter %d objs in %.3fs", #list, os.clock() - t0))
	end
end
env.__AscentShieldReady = true
env.__NulladonisReady = true
clog("ready (sync)")

task.spawn(function()
	while task.wait(25) do
		if getgc then
			local ok, list = pcall(getgc, true)
			if ok then neuterList(list) end
		end
	end
end)
