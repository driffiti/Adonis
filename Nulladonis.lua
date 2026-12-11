-- language: Luau, file: Nulladonis.lua, target: Roblox client
-- Adonis soft shield, IndexInstanceDetector safe.
-- load BEFORE other scripts:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/driffiti/Adonis/main/Nulladonis.lua"))()
--
-- Rules that stop freezes / 267 / indexinstancedetector:
--   * never hook Instance.__index (that is what IndexInstanceDetector watches)
--   * never Destroy / Disable Adonis LocalScripts (server sees missing keepalive → 267)
--   * never drop every Adonis remote (same)
--   * only swallow detection / kick / ban payloads on FireServer
--   * soft-stub GC detector tables; Kick via hookfunction when available

local env = (getgenv and getgenv()) or _G
if env.__Nulladonis then return end
env.__Nulladonis = true
local DEBUG = env.__AscentDebug == true

local Players = game:GetService("Players")
local LogService = game:GetService("LogService")
local lp = Players.LocalPlayer

local function lower(s)
	return tostring(s or ""):lower()
end

-- ── Kick (client path only) ──────────────────────────────────────────────────
pcall(function()
	if not (hookfunction and newcclosure and lp) then return end
	local k = lp.Kick
	if type(k) == "function" then
		hookfunction(k, newcclosure(function() end))
	end
end)

-- ── namecall: Kick + selective detection drops only ─────────────────────────
-- Do not touch __index. Do not blanket-drop under Adonis parents.
local DROP = {
	detect = true, detected = true, detection = true,
	kick = true, ban = true, crash = true, punish = true,
	exploit = true, cheater = true, cheat = true,
	clientcheck = true, anticheat = true,
	indexinstance = true, indexinstancedetector = true,
}

local function matchesWord(s, w)
	return s:find("%f[%a]" .. w .. "%f[%A]") ~= nil
end

local function payloadLooksDetect(args)
	for i = 1, math.min(#args, 6) do
		local a = args[i]
		if type(a) == "string" then
			local s = lower(a)
			for w in pairs(DROP) do
				if matchesWord(s, w) then return true end
			end
		elseif type(a) == "table" then
			local mode = lower(a.Mode or a.mode or a.Command or a.command or a.Action or a.action or a.Name or a.name)
			for w in pairs(DROP) do
				if matchesWord(mode, w) then return true end
			end
			-- nested string scan (shallow)
			for _, v in pairs(a) do
				if type(v) == "string" then
					local s = lower(v)
					for w in pairs(DROP) do
						if matchesWord(s, w) then return true end
					end
				end
			end
		end
	end
	return false
end

if hookmetamethod and newcclosure and getnamecallmethod then
	local old
	old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		local method = getnamecallmethod()
		local m = type(method) == "string" and method:lower() or ""
		if m == "kick" then
			return nil
		end
		if m == "fireserver" or m == "invokeserver" then
			local args = { ... }
			local drop = false
			pcall(function() drop = payloadLooksDetect(args) end)
			if drop then return nil end
		end
		return old(self, ...)
	end))
end

-- ── LogService noise (executor prints trip client checks) ────────────────────
pcall(function()
	if not getconnections then return end
	for _, c in ipairs(getconnections(LogService.MessageOut)) do
		pcall(function() c:Disable() end)
		pcall(function() c:Disconnect() end)
	end
end)

-- ── Soft-stub detector tables in GC (no Instance touch) ─────────────────────
local function stubDetectors()
	if not getgc then return end
	pcall(function()
		for _, obj in ipairs(getgc(true)) do
			if type(obj) == "table" then
				local hit = rawget(obj, "Detected") ~= nil
					or rawget(obj, "Detect") ~= nil
					or rawget(obj, "Detectors") ~= nil
					or rawget(obj, "Detection") ~= nil
					or rawget(obj, "AntiCheat") ~= nil
					or rawget(obj, "Checks") ~= nil
				if hit then
					for k, v in pairs(obj) do
						if type(v) == "function" then
							local lk = lower(k)
							if lk:find("detect", 1, true)
								or lk:find("check", 1, true)
								or lk:find("index", 1, true)
								or lk:find("hook", 1, true)
								or lk:find("log", 1, true) then
								obj[k] = function() return false end
							end
						elseif v == true and type(k) == "string" then
							local lk = lower(k)
							if lk:find("detect", 1, true) or lk:find("check", 1, true) then
								obj[k] = false
							end
						end
					end
					if type(rawget(obj, "Detectors")) == "table" then table.clear(obj.Detectors) end
					if type(rawget(obj, "Checks")) == "table" then table.clear(obj.Checks) end
					if rawget(obj, "Detected") ~= nil then
						obj.Detected = function() end
					end
				end
			end
		end
	end)
end

stubDetectors()
-- light refresh; not a tight destroy-loop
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

if DEBUG then print("[Nulladonis] soft shield active") end
