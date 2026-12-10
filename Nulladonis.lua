-- language: Luau, file: Nulladonis.lua, target: Roblox client
-- Adonis client neutralizer — must run BEFORE any other script.
-- load:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/driffiti/Adonis/refs/heads/main/Nulladonis.lua"))()
--
-- Error 267 "Adonis :: Communication following disconnect" = server kick after a
-- client report. Client Kick hooks alone are not enough — the detection FireServer
-- must die, and Adonis LocalScripts must never finish their check.

local env = (getgenv and getgenv()) or _G
if env.__Nulladonis then return end
env.__Nulladonis = true

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LogService = game:GetService("LogService")
local CoreGui = game:GetService("CoreGui")
local StarterGui = game:GetService("StarterGui")
local ScriptContext = game:GetService("ScriptContext")
local lp = Players.LocalPlayer

local function lowerName(o)
	local ok, n = pcall(function() return tostring(o.Name):lower() end)
	return ok and n or ""
end

local function lowerStr(s)
	return tostring(s or ""):lower()
end

local function looksAdonis(o)
	local n = lowerName(o)
	if n == "" then return false end
	if n:find("adonis", 1, true) then return true end
	if n:find("clientadmin", 1, true) then return true end
	if n:find("adonisclient", 1, true) then return true end
	if n == "ac_client" or n == "client_main" then return true end
	if n:find("anti-cheat", 1, true) or n:find("anticheat", 1, true) then return true end
	if n:find("adonis_loader", 1, true) or n:find("adonisclientmain", 1, true) then return true end
	-- common Adonis folder / event names
	if n == "adonis_events" or n == "adonis_files" or n == "adonis_loader" then return true end
	if n:find("processremote", 1, true) then return true end
	return false
end

local function parentLooksAdonis(inst)
	local p = inst
	for _ = 1, 6 do
		if not p then return false end
		if looksAdonis(p) then return true end
		p = p.Parent
	end
	return false
end

-- ── Kick (client path) ──────────────────────────────────────────────────────
local function blockKick()
	if not (hookfunction and newcclosure) then return end
	local function noop() return nil end
	pcall(function()
		local k = lp.Kick
		if type(k) == "function" then hookfunction(k, newcclosure(noop)) end
	end)
	pcall(function()
		-- method form on some executors
		hookfunction(Players.Kick, newcclosure(noop))
	end)
end
blockKick()

-- ── Drop detection traffic ───────────────────────────────────────────────────
-- Adonis ProcessRemote payloads often look like:
--   FireServer("Detected", reason) | FireServer({Mode="Detect", ...}) | command tables
local DROP_WORDS = {
	"kick", "ban", "crash", "detect", "exploit", "log", "cheat", "bye", "error",
	"punish", "mute", "kill", "crashclient", "clientcheck", "antispy", "antiidle",
	"hookmetamethod", "getrawmetatable", "namecall", "syn", "executor", "inject",
	"tamper", "speed", "teleport", "noclip", "fly",
}

local function blobHasDrop(blob)
	for _, w in ipairs(DROP_WORDS) do
		if blob:find(w, 1, true) then return true end
	end
	return false
end

local function shouldDrop(self, args)
	local n = lowerName(self)
	local under = parentLooksAdonis(self)
	local adonisRemote = under
		or n:find("adonis", 1, true)
		or n:find("processremote", 1, true)
		or n:find("remoteevent", 1, true) and under
		or n == "remote"
		or n == "_remote"
		or n == "a_remote"

	-- never touch real game combat remotes
	if n == "maingameevent" or n == "mainremoteevent" or n:find("shoot", 1, true) then
		return false
	end

	if not adonisRemote then
		-- still drop if first arg is an obvious detect command
		local a1 = args[1]
		if type(a1) == "string" then
			local s = lowerStr(a1)
			if s:find("detect", 1, true) or s == "kick" or s == "ban" or s == "log" then
				return true
			end
		elseif type(a1) == "table" then
			local mode = lowerStr(a1.Mode or a1.mode or a1.Command or a1.command or a1.Action or a1.action)
			if mode:find("detect", 1, true) or mode == "kick" or mode == "ban" or mode == "log" then
				return true
			end
		end
		return false
	end

	-- under Adonis: drop everything by default (gameplay is not on these remotes)
	return true
end

if hookmetamethod and newcclosure and getnamecallmethod then
	local old
	old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		local method = getnamecallmethod()
		local m = type(method) == "string" and method:lower() or ""
		if m == "kick" then
			return nil
		end
		if m == "fireserver" or m == "invokeserver" or m == "fire" or m == "invoke" then
			local args = { ... }
			local drop = false
			pcall(function() drop = shouldDrop(self, args) end)
			if drop then return nil end
		end
		return old(self, ...)
	end))
end

-- also hook Instance:FireServer / InvokeServer via __index if available
pcall(function()
	if not (hookmetamethod and newcclosure) then return end
	local oldIndex
	oldIndex = hookmetamethod(game, "__index", newcclosure(function(self, key)
		local k = type(key) == "string" and key:lower() or ""
		if k == "kick" and self == lp then
			return function() end
		end
		return oldIndex(self, key)
	end))
end)

-- ── LogService / ScriptContext (executor + error telemetry) ──────────────────
local function killConns(signal)
	if not (getconnections and signal) then return end
	pcall(function()
		for _, c in ipairs(getconnections(signal)) do
			pcall(function() c:Disable() end)
			pcall(function() c:Disconnect() end)
		end
	end)
end

pcall(function() killConns(LogService.MessageOut) end)
pcall(function() killConns(LogService.MessageOut) end) -- twice; some executors rebind
pcall(function()
	if ScriptContext.Error then killConns(ScriptContext.Error) end
end)

-- ── GC detector tables ───────────────────────────────────────────────────────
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
					or rawget(obj, "Checks") ~= nil
					or rawget(obj, "Runtimes") ~= nil
				if hit then
					for k, v in pairs(obj) do
						if type(v) == "function" then
							obj[k] = function() return false end
						elseif v == true and type(k) == "string" then
							local lk = k:lower()
							if lk:find("detect", 1, true) or lk:find("check", 1, true) or lk:find("anti", 1, true) then
								obj[k] = false
							end
						end
					end
					if type(rawget(obj, "Detectors")) == "table" then table.clear(obj.Detectors) end
					if type(rawget(obj, "Checks")) == "table" then table.clear(obj.Checks) end
					if type(rawget(obj, "Runtimes")) == "table" then table.clear(obj.Runtimes) end
					if rawget(obj, "Detected") ~= nil then obj.Detected = function() end end
				end
			end
		end
	end)
end
stubDetectors()

-- ── Kill Adonis client instances ─────────────────────────────────────────────
local function neuter(inst)
	if not inst or not looksAdonis(inst) then return end
	if inst:IsA("LocalScript") or inst:IsA("Script") then
		pcall(function() inst.Disabled = true end)
		pcall(function() inst:Destroy() end)
	elseif inst:IsA("ModuleScript") then
		pcall(function() inst:Destroy() end)
	elseif inst:IsA("ScreenGui") or inst:IsA("BillboardGui") then
		pcall(function() inst:Destroy() end)
	elseif inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") or inst:IsA("BindableEvent") then
		-- leave the instance so the server doesn't respawn the tree, but
		-- FireServer is already dropped by namecall for Adonis parents
	end
end

local function sweep(root)
	if not root then return end
	pcall(function()
		for _, d in ipairs(root:GetDescendants()) do
			neuter(d)
		end
	end)
end

local function fullPass()
	pcall(blockKick)
	pcall(stubDetectors)
	pcall(function() killConns(LogService.MessageOut) end)

	local ps = lp:FindFirstChild("PlayerScripts")
	local pg = lp:FindFirstChild("PlayerGui")
	sweep(ps)
	sweep(pg)
	pcall(function() sweep(CoreGui) end)
	pcall(function() sweep(StarterGui) end)

	-- RS Adonis trees: disable scripts, do not delete root folders
	pcall(function()
		for _, d in ipairs(RS:GetDescendants()) do
			if looksAdonis(d) and (d:IsA("LocalScript") or d:IsA("ModuleScript")) then
				pcall(function() d:Destroy() end)
			end
		end
	end)

	if getnilinstances then
		pcall(function()
			for _, d in ipairs(getnilinstances()) do
				if typeof(d) == "Instance" and looksAdonis(d) then
					pcall(function()
						if d:IsA("LocalScript") then d.Disabled = true end
						d:Destroy()
					end)
				end
			end
		end)
	end
end

fullPass()

-- continuous
task.spawn(function()
	while task.wait(0.9) do
		pcall(fullPass)
	end
end)

-- live spawn
pcall(function()
	local ps = lp:FindFirstChild("PlayerScripts") or lp:WaitForChild("PlayerScripts", 5)
	if ps then
		ps.DescendantAdded:Connect(function(d)
			task.defer(function() neuter(d) end)
		end)
	end
end)
pcall(function()
	local pg = lp:FindFirstChild("PlayerGui") or lp:WaitForChild("PlayerGui", 5)
	if pg then
		pg.DescendantAdded:Connect(function(d)
			task.defer(function() neuter(d) end)
		end)
	end
end)
pcall(function()
	RS.DescendantAdded:Connect(function(d)
		if looksAdonis(d) and (d:IsA("LocalScript") or d:IsA("ModuleScript")) then
			task.defer(function() pcall(function() d:Destroy() end) end)
		end
	end)
end)

print("[Nulladonis] live — detection remotes dropped, client scripts neutered")
