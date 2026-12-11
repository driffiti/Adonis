-- language: Luau, file: Nulladonis.lua, target: Roblox client
-- Soft Adonis shield. IndexInstanceDetector-safe.
-- load BEFORE other scripts:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/driffiti/Adonis/refs/heads/main/Nulladonis.lua"))()
--
-- Error 267 "Adonis :: Communication following disconnect" is the server
-- ClientTimeout: client.LastUpdate stops advancing because ClientCheck /
-- ClientLoaded never reach the server, or Adonis client scripts were
-- Destroy/Disabled so the keepalive loop dies.
--
-- Rules that stop freezes / 267 / IndexInstanceDetector:
--   * never hook Instance.__index
--   * never Destroy / Disable Adonis LocalScripts (keepalive lives there)
--   * never drop ClientCheck / ClientLoaded / Ping / keepalive remotes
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
-- Keepalive / heartbeat words must NEVER be dropped or 267 fires.
local DROP = {
	detect = true, detected = true, detection = true,
	kick = true, ban = true, crash = true, punish = true,
	exploit = true, cheater = true, cheat = true,
	anticheat = true, indexinstance = true, indexinstancedetector = true,
	tamper = true, antispy = true, antiidle = true,
}
local KEEP = {
	clientcheck = true, clientloaded = true, ping = true,
	keepalive = true, uikeepalive = true, heartbeat = true,
	givereturn = true, getreturn = true, sessiondata = true,
}

local function matchesWord(s, w)
	return s:find("%f[%a]" .. w .. "%f[%A]") ~= nil
end

local function payloadLooksDetect(args)
	-- first string arg often is the command name
	for i = 1, math.min(#args, 6) do
		local a = args[i]
		if type(a) == "string" then
			local s = lower(a)
			for w in pairs(KEEP) do
				if matchesWord(s, w) or s == w then return false end
			end
			for w in pairs(DROP) do
				if matchesWord(s, w) then return true end
			end
		elseif type(a) == "table" then
			local mode = lower(a.Mode or a.mode or a.Command or a.command or a.Action or a.action or a.Name or a.name)
			for w in pairs(KEEP) do
				if matchesWord(mode, w) or mode == w then return false end
			end
			for w in pairs(DROP) do
				if matchesWord(mode, w) then return true end
			end
			for _, v in pairs(a) do
				if type(v) == "string" then
					local s = lower(v)
					for w in pairs(KEEP) do
						if matchesWord(s, w) or s == w then return false end
					end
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
								-- keep anything that looks like a keepalive probe
								if not (lk:find("client", 1, true) or lk:find("ping", 1, true) or lk:find("alive", 1, true)) then
									obj[k] = function() return false end
								end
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

if DEBUG then print("[Nulladonis] soft shield active — keepalive remotes left alone") end
