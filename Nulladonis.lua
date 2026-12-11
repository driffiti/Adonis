-- language: Luau, file: Nulladonis.lua, target: Roblox client
-- Minimal Adonis soft shield — no heavy getgc, no second namecall stack.
-- Ascent owns __namecall for combat. This file only:
--   * blocks client Kick
--   * soft-stubs detector tables once
--   * silences LogService.MessageOut connections
--   * never Destroy/Disable Adonis scripts (avoids Error 267)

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

pcall(function()
	if not getconnections then return end
	for _, c in ipairs(getconnections(LogService.MessageOut)) do
		pcall(function() c:Disable() end)
		pcall(function() c:Disconnect() end)
	end
end)

-- one light table pass — no debug.getconstants, no full function scan
local function softStub()
	if not getgc then return end
	local dead = function() return false end
	local live = function(a) if a == "_" then return true end return true end
	for _, obj in ipairs(getgc(true)) do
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
	end
end

pcall(softStub)

-- rare refresh only; never every frame / never getconstants
task.spawn(function()
	while task.wait(30) do
		pcall(softStub)
		pcall(function()
			if not getconnections then return end
			for _, c in ipairs(getconnections(LogService.MessageOut)) do
				pcall(function() c:Disable() end)
			end
		end)
	end
end)

if DEBUG then print("[Nulladonis] minimal shield") end
