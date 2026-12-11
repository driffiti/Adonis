-- language: Luau, file: Nulladonis.lua, target: Roblox client
-- Full Adonis client anti neutralization.
-- Must run BEFORE Ascent / any hookmetamethod user.
--
-- Adonis detectors (indexInstance, namecallInstance, …) all funnel through
-- client.Anti.Detected. That closure is identity-checked via debug.info and a
-- TableCheck thread. Strategy:
--   1) locate Detected via unique string constants / filtergc / getgc
--   2) spoof debug.info so identity checks still pass
--   3) hookfunction Detected in-place so signature stays (arity 3, non-vararg)
--   4) return true on action "_" (liveness probe) and no-op everything else
--   5) keep ClientCheck/ClientLoaded path alive (no script Destroy)
--   6) Kick blocked; detection FireServer payloads swallowed

local env = (getgenv and getgenv()) or _G
if env.__Nulladonis then return end
env.__Nulladonis = true
local DEBUG = env.__AscentDebug == true

local Players = game:GetService("Players")
local LogService = game:GetService("LogService")
local lp = Players.LocalPlayer

local function lower(s) return tostring(s or ""):lower() end

local ncc = newcclosure or function(f) return f end
local hfn = hookfunction
local fgc = filtergc or (getgc and function(t, opts)
	local out = {}
	for _, o in ipairs(getgc(true)) do
		if type(o) == "function" then
			local ok = true
			if opts and opts.Constants then
				local cs = {}
				pcall(function()
					if debug and debug.getconstants then
						for i, c in ipairs(debug.getconstants(o)) do cs[c] = true end
					end
				end)
				for _, need in ipairs(opts.Constants) do
					if not cs[need] then ok = false break end
				end
			end
			if ok then out[#out + 1] = o end
		end
	end
	return out
end)

-- ── Kick ─────────────────────────────────────────────────────────────────────
pcall(function()
	if hfn and ncc and lp and type(lp.Kick) == "function" then
		hfn(lp.Kick, ncc(function() end))
	end
end)

-- ── Locate + neutralize Detected ─────────────────────────────────────────────
local DetectedRef = nil

local function findDetected()
	if DetectedRef then return DetectedRef end
	-- unique constants from Anti.luau Detected body
	local constants = { " - On Xbox", " - On mobile" }
	if fgc then
		local ok, list = pcall(function()
			return fgc("function", { Constants = constants })
		end)
		if ok and type(list) == "table" then
			for _, fn in ipairs(list) do
				if type(fn) == "function" then
					DetectedRef = fn
					return fn
				end
			end
		end
	end
	if getgc then
		for _, obj in ipairs(getgc(true)) do
			if type(obj) == "function" then
				local hit = false
				pcall(function()
					if debug and debug.getconstants then
						local cs = debug.getconstants(obj)
						local a, b = false, false
						for _, c in ipairs(cs) do
							if c == " - On Xbox" then a = true end
							if c == " - On mobile" then b = true end
						end
						hit = a and b
					end
				end)
				if hit then
					DetectedRef = obj
					return obj
				end
			elseif type(obj) == "table" then
				local d = rawget(obj, "Detected")
				if type(d) == "function" then
					DetectedRef = d
					return d
				end
			end
		end
	end
	return nil
end

local function installDetectedHook()
	local det = findDetected()
	if not det or not hfn then return false end

	-- cache debug.info identity so TableCheck / self-check still pass
	local cached = {}
	pcall(function()
		cached.n = debug.info(det, "n")
		cached.s = debug.info(det, "s")
		cached.l = debug.info(det, "l")
		cached.a = select(1, debug.info(det, "a"))
		cached.f = det
	end)

	-- spoof debug.info when asked about Detected
	if hfn and debug and debug.info then
		local oldInfo
		oldInfo = hfn(debug.info, ncc(function(f, what, ...)
			if f == det or f == DetectedRef then
				if what == "n" then return cached.n or "" end
				if what == "s" then return cached.s or "[C]" end
				if what == "l" then return cached.l or -1 end
				if what == "a" then return cached.a or 3, false end
				if what == "f" then return det end
				if what == "nsl" or what == "slanf" or what == "slan" then
					return cached.n or "", cached.s or "[C]", cached.l or -1
				end
			end
			return oldInfo(f, what, ...)
		end))
	end

	-- in-place hook: arity 3, returns true on "_" (liveness), else silence
	hfn(det, ncc(function(action, info, nocrash)
		if action == "_" then return true end
		return true
	end))
	return true
end

if not env.__NulladonisDetectedHooked then
	if pcall(installDetectedHook) then env.__NulladonisDetectedHooked = true end
end

-- also blank detector tables / Anti.Detectors entries continuously
local function neuterTables()
	if not getgc then return end
	for _, obj in ipairs(getgc(true)) do
		if type(obj) == "table" then
			local hit = rawget(obj, "Detected")
				or rawget(obj, "Detectors")
				or rawget(obj, "Detection")
				or rawget(obj, "AntiCheat")
				or rawget(obj, "Checks")
				or rawget(obj, "IndexInstance")
				or rawget(obj, "namecallInstance")
			if hit ~= nil then
				if type(rawget(obj, "Detected")) == "function" then
					obj.Detected = function(a) if a == "_" then return true end return true end
				end
				if type(rawget(obj, "Detectors")) == "table" then
					for k, v in pairs(obj.Detectors) do
						if type(v) == "function" then obj.Detectors[k] = function() return false end end
					end
				end
				for k, v in pairs(obj) do
					if type(v) == "function" then
						local lk = lower(k)
						if lk:find("indexinstance", 1, true)
							or lk:find("namecallinstance", 1, true)
							or lk:find("newindexinstance", 1, true)
							or lk:find("indexenum", 1, true)
							or lk:find("namecallenum", 1, true)
							or lk:find("checkstack", 1, true)
							or lk:find("ismethamethod", 1, true)
							or (lk:find("detect", 1, true) and not lk:find("client", 1, true))
						then
							obj[k] = function() return false end
						end
					end
				end
			end
		end
	end
end
pcall(neuterTables)

-- ── namecall: Kick + detection payload drop; never touch ClientCheck ─────────
local DROP = {
	detect = true, detected = true, detection = true,
	kick = true, ban = true, crash = true, punish = true,
	exploit = true, cheater = true, cheat = true, anticheat = true,
	indexinstance = true, namecallinstance = true, tamper = true,
}
local KEEP = {
	clientcheck = true, clientloaded = true, ping = true,
	keepalive = true, uikeepalive = true, heartbeat = true,
	givereturn = true, getreturn = true, sessiondata = true,
}
local function word(s, w)
	return s:find("%f[%a]" .. w .. "%f[%A]") ~= nil
end
local function looksDetect(args)
	for i = 1, math.min(#args, 6) do
		local a = args[i]
		if type(a) == "string" then
			local s = lower(a)
			for w in pairs(KEEP) do if word(s, w) or s == w then return false end end
			for w in pairs(DROP) do if word(s, w) then return true end end
			-- Adonis sends "Detected" as first arg from Send("Detected", ...)
			if s == "detected" or s:find("detect", 1, true) == 1 then return true end
		elseif type(a) == "table" then
			local mode = lower(a.Mode or a.mode or a.Command or a.command or a.Action or a.action or a.Name or a.name or "")
			for w in pairs(KEEP) do if word(mode, w) or mode == w then return false end end
			for w in pairs(DROP) do if word(mode, w) then return true end end
		end
	end
	return false
end

if hookmetamethod and ncc and getnamecallmethod then
	local old
	old = hookmetamethod(game, "__namecall", ncc(function(self, ...)
		local method = getnamecallmethod()
		local m = type(method) == "string" and method:lower() or ""
		if m == "kick" then return nil end
		if m == "fireserver" or m == "invokeserver" then
			local args = { ... }
			local drop = false
			pcall(function() drop = looksDetect(args) end)
			if drop then return nil end
		end
		return old(self, ...)
	end))
end

-- LogService
pcall(function()
	if not getconnections then return end
	for _, c in ipairs(getconnections(LogService.MessageOut)) do
		pcall(function() c:Disable() end)
		pcall(function() c:Disconnect() end)
	end
end)

-- refresh Detected + tables; Adonis may rebuild after load
task.spawn(function()
	while task.wait(5) do
		if not env.__NulladonisDetectedHooked then
			if pcall(installDetectedHook) then env.__NulladonisDetectedHooked = true end
		end
		pcall(neuterTables)
		pcall(function()
			if getconnections then
				for _, c in ipairs(getconnections(LogService.MessageOut)) do
					pcall(function() c:Disable() end)
				end
			end
		end)
	end
end)

if DEBUG then print("[Nulladonis] Detected hooked + detectors neutered") end
