-- language: Luau, file: quietroom.lua, target: Roblox client (Adonis client neutralizer)
-- *Adonis client detections live in LocalScripts + a getgc detector table and LogService.MessageOut.
--  Killing the local scripts without stubbing the detector table just respawns the check.*
-- load: loadstring(game:HttpGet("https://raw.githubusercontent.com/whosnetworph/Ascent/main/quietroom.lua"))()

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LogService = game:GetService("LogService")
local lp = Players.LocalPlayer

local function lowerName(o)
	local ok, n = pcall(function() return tostring(o.Name):lower() end)
	return ok and n or ""
end

local function looksAdonis(o)
	local n = lowerName(o)
	if n == "" then return false end
	return n:find("adonis", 1, true)
		or n:find("clientadmin", 1, true)
		or n:find("adonisclient", 1, true)
		or n == "ac_client"
		or n:find("anti-cheat", 1, true)
		or n:find("anticheat", 1, true)
end

-- Kick is the client-side door Adonis uses after a detection.
pcall(function()
	if hookfunction and newcclosure then
		local ok, old = pcall(hookfunction, lp.Kick, newcclosure(function()
			return nil
		end))
		if not ok then
			-- some executors only expose hookfunction on functions, not methods
		end
		local kick = lp.Kick
		if type(kick) == "function" then
			pcall(hookfunction, kick, newcclosure(function() return nil end))
		end
	end
end)

-- Swallow detection remotes. Real gameplay remotes (MainGameEvent / ShootGun) are left alone.
local DROP_KEYS = { "kick", "ban", "crash", "detect", "exploit", "log", "cheat", "bye", "error" }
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
	if blob == "" or blob == " " then return true end
	for _, k in ipairs(DROP_KEYS) do
		if blob:find(k, 1, true) then return true end
	end
	-- unknown Adonis remote traffic is detection, not gameplay
	return true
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

-- Adonis hooks LogService.MessageOut to read executor warnings.
pcall(function()
	if getconnections then
		for _, c in ipairs(getconnections(LogService.MessageOut)) do
			pcall(function() c:Disable() end)
			pcall(function() c:Disconnect() end)
		end
	end
end)

-- Stub detector tables sitting in garbage. Functions become no-ops; bools go false.
pcall(function()
	if not getgc then return end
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
						obj[k] = function() return false end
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

local function neuter(inst)
	if not looksAdonis(inst) then return end
	if inst:IsA("LocalScript") or inst:IsA("Script") then
		pcall(function() inst.Disabled = true end)
	end
	if inst:IsA("ScreenGui") or inst:IsA("LocalScript") or inst:IsA("ModuleScript") or inst:IsA("Folder") then
		-- keep ReplicatedStorage loader folder so the server doesn't respawn-loop a missing module,
		-- but kill anything running on the client.
		if inst:IsDescendantOf(RS) and inst:IsA("Folder") then return end
		pcall(function() inst:Destroy() end)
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

task.spawn(function()
	while task.wait(1.5) do
		pcall(function()
			local ps = lp:FindFirstChild("PlayerScripts")
			local pg = lp:FindFirstChild("PlayerGui")
			sweep(ps)
			if pg then
				for _, g in ipairs(pg:GetChildren()) do
					if looksAdonis(g) then pcall(function() g:Destroy() end) end
				end
			end
			if getnilinstances then
				for _, d in ipairs(getnilinstances()) do
					if typeof(d) == "Instance" and looksAdonis(d) and (d:IsA("LocalScript") or d:IsA("ScreenGui")) then
						pcall(function() d:Destroy() end)
					end
				end
			end
		end)
	end
end)

warn("[Quietroom] client detectors stubbed")
return true
