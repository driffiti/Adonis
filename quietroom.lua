-- language: Luau, file: quietroom.lua
-- Companion to Nulladonis. Safe to load second. Never destroys Adonis scripts.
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
	if getconnections then
		for _, c in ipairs(getconnections(LogService.MessageOut)) do
			pcall(function() c:Disable() end)
			pcall(function() c:Disconnect() end)
		end
	end
end)

-- soft GC stub only (Detected is owned by Nulladonis)
local function stub()
	if not getgc then return end
	for _, obj in ipairs(getgc(true)) do
		if type(obj) == "table" and (rawget(obj, "Detectors") or rawget(obj, "Detected")) then
			if type(rawget(obj, "Detectors")) == "table" then
				for k, v in pairs(obj.Detectors) do
					if type(v) == "function" then obj.Detectors[k] = function() return false end end
				end
			end
		end
	end
end
pcall(stub)
task.spawn(function()
	while task.wait(2.5) do pcall(stub) end
end)

return true
