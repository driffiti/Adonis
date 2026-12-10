-- language: Luau, file: Nulladonis.lua, target: Roblox client
-- Adonis client neutralizer — kill scripts, detectors, LogService hooks, Kick, detection remotes.
-- load like adoniscries:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/YOUR_USER/YOUR_REPO/main/Nulladonis.lua"))()
-- run this BEFORE Ascent.

local env = (getgenv and getgenv()) or _G
if env.__Nulladonis then return end
env.__Nulladonis = true

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LogService = game:GetService("LogService")
local CoreGui = game:GetService("CoreGui")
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
		or n:find("adonis_loader", 1, true)
		or n:find("adonisclientmain", 1, true)
		or n:find("client_main", 1, true) and n:find("adon", 1, true)
end

-- block client Kick (primary Adonis enforcement path)
pcall(function()
	if not (hookfunction and newcclosure) then return end
	local function noop() return nil end
	pcall(function()
		local k = lp.Kick
		if type(k) == "function" then hookfunction(k, newcclosure(noop)) end
	end)
	pcall(function()
		if typeof(lp.Kick) == "function" then
			hookfunction(lp.Kick, newcclosure(noop))
		end
	end)
end)

-- drop Adonis detection remotes only — leave MainGameEvent / ShootGun alone
local DROP = { kick = true, ban = true, crash = true, detect = true, exploit = true, log = true, cheat = true, bye = true, error = true, punish = true, mute = true }
local function shouldDrop(self, args)
	local n = lowerName(self)
	local parent = ""
	pcall(function() parent = lowerName(self.Parent) end)
	local adonis = n:find("adonis", 1, true)
		or parent:find("adonis", 1, true)
		or n:find("processremote", 1, true)
		or n:find("admin", 1, true) and parent:find("adon", 1, true)
	if not adonis then return false end
	local blob = ""
	for i = 1, math.min(#args, 8) do
		blob = blob .. " " .. tostring(args[i]):lower()
	end
	if blob == "" or blob == " " then return true end
	for k in pairs(DROP) do
		if blob:find(k, 1, true) then return true end
	end
	return true
end

if hookmetamethod and newcclosure and getnamecallmethod then
	local old
	old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		local method = getnamecallmethod()
		if method == "Kick" or method == "kick" then
			return nil
		end
		if method == "FireServer" or method == "InvokeServer" then
			local args = { ... }
			local drop = false
			pcall(function() drop = shouldDrop(self, args) end)
			if drop then return nil end
		end
		return old(self, ...)
	end))
end

-- Adonis reads LogService.MessageOut for executor noise
pcall(function()
	if not getconnections then return end
	for _, c in ipairs(getconnections(LogService.MessageOut)) do
		pcall(function() c:Disable() end)
		pcall(function() c:Disconnect() end)
	end
end)

-- stub detector tables in GC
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
				end
			end
		end
	end)
end
stubDetectors()

local function neuter(inst)
	if not looksAdonis(inst) then return end
	if inst:IsA("LocalScript") or inst:IsA("Script") then
		pcall(function() inst.Disabled = true end)
	end
	if inst:IsA("ScreenGui") or inst:IsA("LocalScript") or inst:IsA("ModuleScript") then
		pcall(function() inst:Destroy() end)
	end
	-- Folder under RS left alone so server doesn't respawn-loop missing modules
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
	local ps = lp:FindFirstChild("PlayerScripts")
	local pg = lp:FindFirstChild("PlayerGui")
	sweep(ps)
	if pg then
		for _, g in ipairs(pg:GetChildren()) do
			if looksAdonis(g) then pcall(function() g:Destroy() end) end
		end
	end
	pcall(function()
		if getnilinstances then
			for _, d in ipairs(getnilinstances()) do
				if looksAdonis(d) then
					pcall(function() d:Destroy() end)
					pcall(function() if d:IsA("LocalScript") then d.Disabled = true end end)
				end
			end
		end
	end)
	pcall(function()
		for _, d in ipairs(CoreGui:GetChildren()) do
			if looksAdonis(d) then pcall(function() d:Destroy() end) end
		end
	end)
	stubDetectors()
end

fullPass()
task.spawn(function()
	while task.wait(1.25) do
		pcall(fullPass)
	end
end)

-- ChildAdded watch on PlayerScripts / PlayerGui
pcall(function()
	local ps = lp:WaitForChild("PlayerScripts", 10)
	if ps then
		ps.DescendantAdded:Connect(function(d)
			task.defer(function() neuter(d) end)
		end)
	end
end)
pcall(function()
	local pg = lp:WaitForChild("PlayerGui", 10)
	if pg then
		pg.ChildAdded:Connect(function(g)
			if looksAdonis(g) then task.defer(function() pcall(function() g:Destroy() end) end) end
		end)
	end
end)

print("[Nulladonis] client neutralizer live")
