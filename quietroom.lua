-- language: Luau, file: quietroom.lua, target: Roblox client (Adonis client neutralizer)
-- Soft shield twin of Nulladonis. Never Destroy/Disable Adonis scripts (Error 267).
-- load: loadstring(game:HttpGet("https://raw.githubusercontent.com/whosnetworph/Ascent/main/quietroom.lua"))()

local Players = game:GetService("Players")
local LogService = game:GetService("LogService")
local lp = Players.LocalPlayer

local env = (getgenv and getgenv()) or _G
local DEBUG = env.__AscentDebug == true

local function lowerName(o)
	local ok, n = pcall(function() return tostring(o.Name):lower() end)
	return ok and n or ""
end

pcall(function()
	if hookfunction and newcclosure then
		pcall(hookfunction, lp.Kick, newcclosure(function() return nil end))
		local kick = lp.Kick
		if type(kick) == "function" then
			pcall(hookfunction, kick, newcclosure(function() return nil end))
		end
	end
end)

local DROP_KEYS = { "kick", "ban", "crash", "detect", "exploit", "cheat", "punish", "tamper" }
local KEEP_KEYS = { "clientcheck", "clientloaded", "ping", "keepalive", "uikeepalive", "heartbeat", "givereturn", "getreturn" }
local function matchesWord(blob, word)
	return blob:find("%f[%a]" .. word .. "%f[%A]") ~= nil
end
local function shouldDropRemote(self, args)
	local n = lowerName(self)
	local parent = ""
	pcall(function() parent = lowerName(self.Parent) end)
	local adonisRemote = n:find("adonis", 1, true) or parent:find("adonis", 1, true) or n:find("processremote", 1, true)
	if not adonisRemote then return false end
	local blob = ""
	for i = 1, math.min(#args, 6) do
		blob = blob .. " " .. tostring(args[i]):lower()
	end
	for _, k in ipairs(KEEP_KEYS) do
		if matchesWord(blob, k) then return false end
	end
	for _, k in ipairs(DROP_KEYS) do
		if matchesWord(blob, k) then return true end
	end
	return false
end

if hookmetamethod and newcclosure and getnamecallmethod then
	local oldnc
	oldnc = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		local method = getnamecallmethod()
		if method == "Kick" or method == "kick" then
			return nil
		end
		if method == "FireServer" or method == "InvokeServer" then
			local args = { ... }
			local drop = false
			pcall(function() drop = shouldDropRemote(self, args) end)
			if drop then return nil end
		end
		return oldnc(self, ...)
	end))
end

pcall(function()
	if getconnections then
		for _, c in ipairs(getconnections(LogService.MessageOut)) do
			pcall(function() c:Disable() end)
			pcall(function() c:Disconnect() end)
		end
	end
end)

local function stubDetectors()
	if not getgc then return end
	pcall(function()
		for _, obj in ipairs(getgc(true)) do
			if type(obj) == "table" then
				local hit = rawget(obj, "Detected") ~= nil
					or rawget(obj, "Detect") ~= nil
					or rawget(obj, "AntiCheat") ~= nil
					or rawget(obj, "Detection") ~= nil
					or rawget(obj, "Detectors") ~= nil
				if hit then
					for k, v in pairs(obj) do
						if type(v) == "function" then
							local lk = tostring(k):lower()
							if not (lk:find("client", 1, true) or lk:find("ping", 1, true) or lk:find("alive", 1, true)) then
								obj[k] = function() return false end
							end
						elseif v == true and type(k) == "string" then
							local lk = k:lower()
							if lk:find("detect", 1, true) or lk:find("check", 1, true) or lk:find("anti", 1, true) then
								obj[k] = false
							end
						end
					end
					if type(rawget(obj, "Detectors")) == "table" then
						table.clear(obj.Detectors)
					end
				end
			end
		end
	end)
end

stubDetectors()
task.spawn(function()
	while task.wait(2.5) do
		pcall(stubDetectors)
		pcall(function()
			if getconnections then
				for _, c in ipairs(getconnections(LogService.MessageOut)) do
					pcall(function() c:Disable() end)
				end
			end
		end)
	end
end)

if DEBUG then warn("[Quietroom] soft shield active") end
return true
