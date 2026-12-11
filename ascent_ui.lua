
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local HttpService = game:GetService("HttpService")

local rgb = Color3.fromRGB

local Library = {
	Flags = {},
	Options = {},
	Name = "ascent",
	Font = Enum.Font.Arimo,
	TextSize = 13,
	TitleSize = 12,
	Folder = "ascent",
	EasingStyle = "Quint",
	TweenTime = 0.22,
	NotifySide = "Top Left",
	OptimisedDragging = true,
	CustomCursor = true,
	PlayerStatus = {}, -- [UserId] = "Friendly" | "Priority" | "Enemy" | "Whitelist"
	DragSpeed = 18, -- lower is floatier
	Effects = {
		Glimmer = true, GlimmerSpeed = 62, GlimmerSpacing = 240,
		TitleColor = true, ColorSpeed = 1.1, ColorA = rgb(150, 205, 255), ColorB = rgb(255, 255, 255),
		TitleWave = true, WaveSpeed = 4, WaveHeight = 1,
	},
	Theme = {
		Accent = rgb(186, 201, 220), Text = rgb(204, 204, 208), Unselected = rgb(140, 141, 150),
		Inactive = rgb(88, 88, 96), Stroke = rgb(0, 0, 0), Background = rgb(19, 18, 23),
		Page = rgb(17, 17, 19), Section = rgb(18, 18, 21), Element = rgb(28, 28, 33),
		Border = rgb(34, 33, 40), Shine = rgb(255, 255, 255),
	},
	Presets = {
		ascent = {Accent = rgb(186, 201, 220), Shine = rgb(255, 255, 255)},
		rose = {Accent = rgb(226, 170, 188), Shine = rgb(255, 225, 235)},
		mint = {Accent = rgb(166, 218, 196), Shine = rgb(220, 255, 240)},
		amber = {Accent = rgb(224, 192, 128), Shine = rgb(255, 240, 205)},
	},
	_themed = {}, _conns = {}, _playerViews = {}, _popups = {}, _binds = {}, _frames = {}, _order = 0,
}
local Theme = Library.Theme


local function waveColor(t, i)
	local E = Library.Effects
	return E.ColorA:Lerp(E.ColorB, 0.5 + 0.5 * math.sin(t * E.ColorSpeed * 3 - i * 0.55))
end

local function new(class, props, parent)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
	for k, v in pairs(props or {}) do o[k] = v end
	o.Parent = parent
	return o
end

local function connect(signal, fn)
	local c = signal:Connect(fn)
	table.insert(Library._conns, c)
	return c
end

local function onFrame(fn) table.insert(Library._frames, fn) end

local motion = {}

local function pack(v)
	local kind = typeof(v)
	if kind == "UDim2" then return {v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset} end
	if kind == "Color3" then return {v.R, v.G, v.B} end
	return {v}
end

local function unpackValue(kind, c)
	if kind == "UDim2" then return UDim2.new(c[1], c[2], c[3], c[4]) end
	if kind == "Color3" then return Color3.new(math.clamp(c[1], 0, 1), math.clamp(c[2], 0, 1), math.clamp(c[3], 0, 1)) end
	return c[1]
end

local function set(o, prop, v)
	if motion[o] then motion[o][prop] = nil end
	o[prop] = v
end

local function glide(o, prop, goal, speed)
	if Library.TweenTime <= 0.001 then return set(o, prop, goal) end
	local props = motion[o]
	local entry = props and props[prop]
	if not entry then
		if o[prop] == goal then return end
		entry = {cur = pack(o[prop])}
		if not props then
			props = {}
			motion[o] = props
		end
		props[prop] = entry
	end
	entry.kind, entry.value, entry.goal, entry.speed = typeof(goal), goal, pack(goal), speed or 16
end

local function stepMotion(dt)
	local scale = 0.22 / math.max(Library.TweenTime, 0.01)
	for o, props in pairs(motion) do
		for prop, e in pairs(props) do
			local a = 1 - math.exp(-dt * e.speed * scale)
			local done = true
			for i, g in ipairs(e.goal) do
				e.cur[i] += (g - e.cur[i]) * a
				if math.abs(g - e.cur[i]) > (if e.kind == "UDim2" and i % 2 == 0 then 0.4 else 0.002) then done = false end
			end
			if done then
				o[prop] = e.value
				props[prop] = nil
			else
				o[prop] = unpackValue(e.kind, e.cur)
			end
		end
		if next(props) == nil then motion[o] = nil end
	end
end

local function paint(o, prop, key)
	local first = true
	local function apply()
		local v = if type(key) == "function" then key() else Theme[key]
		if first then
			first = false
			o[prop] = v
		else
			glide(o, prop, v, 18)
		end
	end
	apply()
	table.insert(Library._themed, {o, apply})
	return apply
end

function Library:Repaint()
	for i = #self._themed, 1, -1 do
		if self._themed[i][1].Parent == nil then table.remove(self._themed, i) end
	end
	for _, entry in ipairs(self._themed) do entry[2]() end
end

local function tween(o, props, time, style, direction)
	local info = TweenInfo.new((time or Library.TweenTime) * (if time then Library.TweenTime / 0.22 else 1),
		style or Enum.EasingStyle[Library.EasingStyle], direction or Enum.EasingDirection.Out)
	local t = TweenService:Create(o, info, props)
	t:Play()
	return t
end

local MARGIN = 16
local transitions = {}

local function finishTransition(o, t)
	transitions[o] = nil
	o.Parent = t.parent
	o.Position = UDim2.fromOffset(t.x, t.y)
	o.Visible = t.target == 1
	t.holder:Destroy()
	if t.done then t.done() end
end

local function placeTransition(o, t)
	local size = o.AbsoluteSize / math.max(t.scale.Scale, 0.05)
	if t.home and t.target == 1 then t.x, t.y = t.home(size) end
	local w, h = math.floor(size.X + 0.5), math.floor(size.Y + 0.5)
	t.holder.Size = UDim2.fromOffset(w + MARGIN * 2, h + MARGIN * 2)
	t.holder.Position = UDim2.fromOffset(t.x + w / 2, t.y + h / 2 + math.floor((1 - t.p) * t.rise + 0.5))
	t.holder.GroupTransparency = math.clamp(1 - t.p, 0, 1)
	t.scale.Scale = 0.94 + 0.06 * t.p
	o.Position = UDim2.fromOffset(MARGIN + math.floor(o.AnchorPoint.X * w), MARGIN + math.floor(o.AnchorPoint.Y * h))
end

local function appear(o, visible, opts)
	opts = opts or {}
	local t = transitions[o]
	if not t then
		if o.Visible == visible then return end
		t = {parent = o.Parent, p = if visible then 0 else 1, v = 0, x = o.Position.X.Offset, y = o.Position.Y.Offset}
		t.holder = new("CanvasGroup", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = o.ZIndex,
			GroupTransparency = 1 - t.p}, t.parent)
		t.scale = new("UIScale", {Scale = 0.94 + 0.06 * t.p}, t.holder)
		transitions[o] = t
		o.Parent = t.holder
		o.Visible = true
	end
	t.target = if visible then 1 else 0
	t.rise, t.home, t.done = opts.rise or 12, opts.home, opts.done
	placeTransition(o, t)
	if Library.TweenTime <= 0.001 then
		t.p = t.target
		finishTransition(o, t)
	end
end

local function stepTransitions(dt)
	local speed = 0.22 / math.max(Library.TweenTime, 0.01)
	for o, t in pairs(table.clone(transitions)) do
		local w = (if t.target == 1 then 20 else 28) * speed
		local left = math.min(dt, 0.05)
		while left > 0 do
			local h = math.min(left, 1 / 240)
			t.v += ((t.target - t.p) * w * w - t.v * 1.7 * w) * h
			t.p += t.v * h
			left -= h
		end
		local done = if t.target == 1 then math.abs(1 - t.p) < 0.003 and math.abs(t.v) < 0.05 else t.p < 0.01
		if done then
			t.p = t.target
			placeTransition(o, t)
			finishTransition(o, t)
		else
			placeTransition(o, t)
		end
	end
end

local function frame(parent, key, props)
	local f = new("Frame", props, parent)
	if key then paint(f, "BackgroundColor3", key) else f.BackgroundTransparency = 1 end
	return f
end

local function button(parent, key, props)
	local b = new("TextButton", {Text = "", AutoButtonColor = false}, parent)
	if not key then b.BackgroundTransparency = 1 end
	for k, v in pairs(props or {}) do b[k] = v end
	if key then paint(b, "BackgroundColor3", key) end
	return b
end

local function label(parent, text, key, props)
	local l = new("TextLabel", {
		BackgroundTransparency = 1, Font = Library.Font, TextSize = Library.TextSize,
		Text = text, TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0.5,
		Size = UDim2.new(1, 0, 1, 0),
	}, parent)
	for k, v in pairs(props or {}) do l[k] = v end
	paint(l, "TextStrokeColor3", "Stroke")
	local apply = paint(l, "TextColor3", key or "Text")
	return l, apply
end

local function stroke(o, key)
	local s = new("UIStroke", {Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, o)
	paint(s, "Color", key or "Border")
	return s
end

local function corner(o, r) new("UICorner", {CornerRadius = UDim.new(0, r or 2)}, o) end

local function hover(o, fn)
	o.MouseEnter:Connect(function() fn(true) end)
	o.MouseLeave:Connect(function() fn(false) end)
end

local function textCursor(o)
	hover(o, function(v) Library._hoverCursor = if v then "text" else nil end)
end

local function surface(o)
	local over = false
	local apply = paint(o, "BackgroundColor3", function()
		return if over then Theme.Element:Lerp(Theme.Accent, 0.09) else Theme.Element
	end)
	hover(o, function(v)
		over = v
		apply()
	end)
end
local function list(o, pad, horizontal, align)
	return new("UIListLayout", {
		Padding = UDim.new(0, pad or 0), SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
	}, o)
end

local function pad(o, l, t, r, b)
	new("UIPadding", {
		PaddingLeft = UDim.new(0, l), PaddingTop = UDim.new(0, t),
		PaddingRight = UDim.new(0, r), PaddingBottom = UDim.new(0, b),
	}, o)
end

local function shade(o, rotation, from, to)
	return new("UIGradient", {Rotation = rotation or 90, Color = ColorSequence.new(from or rgb(255, 255, 255), to or rgb(170, 170, 170))}, o)
end

local function fade(o, points, rotation)
	local keys = {}
	for _, p in ipairs(points) do table.insert(keys, NumberSequenceKeypoint.new(p[1], p[2])) end
	return new("UIGradient", {Transparency = NumberSequence.new(keys), Rotation = rotation or 0}, o)
end

local function order()
	Library._order += 1
	return Library._order
end

local function textWidth(text, size, wrap)
	return TextService:GetTextSize(text, size or Library.TextSize, Library.Font, Vector2.new(wrap or 4000, 4000))
end


local root -- full screen frame, set by CreateWindow

-- carries configs saved under the old folder name over to the new one, once
local function migrateConfigs()
	if not (writefile and readfile and isfolder and makefolder and listfiles) then return end
	pcall(function()
		if isfolder(Library.Folder) or not isfolder("momohax") then return end
		makefolder(Library.Folder)
		for _, file in ipairs(listfiles("momohax")) do
			local base = file:match("([^/\\]+)$")
			if base then writefile(Library.Folder .. "/" .. base, readfile(file)) end
		end
	end)
end
local function mouse()
	-- GetMouseLocation is already viewport space, same as GuiObject.AbsolutePosition.
	-- Adding root.AbsolutePosition shifted every slider/drag so range never tracked the cursor.
	return UIS:GetMouseLocation()
end

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function draggable(handle, onMove, onStart, onStop)
	connect(handle.InputBegan, function(input)
		if not isPress(input) then return end
		if onStart then onStart() end
		onMove(mouse())
		Library._drag = {move = onMove, stop = onStop}
	end)
end

local function ripple(o)
	local p = mouse() - o.AbsolutePosition
	local dot = frame(o, "Accent", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(p.X, p.Y),
		Size = UDim2.fromOffset(0, 0), BackgroundTransparency = 0.7})
	corner(dot, 200)
	local size = o.AbsoluteSize.X * 2
	tween(dot, {Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1}, 0.45, Enum.EasingStyle.Quad)
		.Completed:Connect(function() dot:Destroy() end)
end

local function makeMovable(handle, target)
	local offset, ghost, goal
	draggable(handle, function(m)
		if not offset or transitions[target] then return end
		local p = m - offset - target.Parent.AbsolutePosition
		local x, y = math.floor(p.X + 0.5), math.floor(p.Y + 0.5)
		if target.Parent.AbsoluteSize == root.AbsoluteSize then
			-- keep at least a grabbable strip of the title on screen
			local view, size = root.AbsoluteSize, target.AbsoluteSize
			x = math.floor(math.clamp(x, 48 - size.X, math.max(48 - size.X, view.X - 48)))
			y = math.floor(math.clamp(y, 0, math.max(0, view.Y - 24)))
		end
		goal = UDim2.fromOffset(x, y)
		if ghost then glide(ghost, "Position", goal, 30) else glide(target, "Position", goal, Library.DragSpeed) end
	end, function()
		-- measured from the anchor point, so centred frames do not jump
		offset = mouse() - target.AbsolutePosition - target.AbsoluteSize * target.AnchorPoint
		goal = nil
		if Library.OptimisedDragging then
			ghost = new("Frame", {BackgroundTransparency = 1, AnchorPoint = target.AnchorPoint, Position = target.Position,
				Size = UDim2.fromOffset(target.AbsoluteSize.X, target.AbsoluteSize.Y), ZIndex = 90}, target.Parent)
			stroke(ghost, "Accent")
		end
	end, function()
		if ghost then
			if goal then glide(target, "Position", goal, Library.DragSpeed) end
			ghost:Destroy()
			ghost = nil
		end
	end)
end

---------------------------------------------------------------- shine (top line + moving glints)
local function onScreen(o)
	while o and o:IsA("GuiObject") do
		if not o.Visible then return false end
		o = o.Parent
	end
	return o ~= nil
end

-- one bright dash that rides the top edge. tall blobs were drawing above the window.
local function glint(holder, z)
	local s = frame(holder, nil, {Size = UDim2.fromOffset(42, 2), ZIndex = z})
	local strip = frame(s, "Shine", {Size = UDim2.fromOffset(42, 2), ZIndex = z})
	fade(strip, {{0, 1}, {0.5, 0.05}, {1, 1}})
	return s
end

local function shine(parent, z, line, enabledFn)
	z = z or 20
	local holder = new("Frame", {BackgroundTransparency = 1, ClipsDescendants = true,
		Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 0), ZIndex = z}, parent)
	local function active()
		return Library.Effects.Glimmer and (not enabledFn or enabledFn())
	end
	if line ~= false then
		local top = frame(holder, "Shine", {Size = UDim2.new(1, 0, 0, 1), Position = UDim2.fromOffset(0, 0)})
		fade(top, {{0, 0.75}, {0.5, 0.08}, {1, 0.75}})
		onFrame(function() top.Visible = active() end)
	end
	local spots = {}
	onFrame(function(t)
		if not onScreen(holder) then return end
		local gap = Library.Effects.GlimmerSpacing
		local count = math.ceil(holder.AbsoluteSize.X / gap) + 2
		while #spots < count do table.insert(spots, glint(holder, z)) end
		local on = active()
		local shift = (t * Library.Effects.GlimmerSpeed) % gap
		for i, s in ipairs(spots) do
			s.Visible = on
			s.Position = UDim2.fromOffset(math.floor((i - 1) * gap + shift - 56), 0)
		end
	end)
end

-- rounded tab shape: the glowing top edge bends down round both corners and fades away
-- carefully sized so the side lines meet the page border with no overhang
local function cap(o, height, key)
	corner(o, 4)
	-- foot sits exactly on the page top edge so the tab blends cleanly
	local foot = frame(o, nil, {Position = UDim2.new(0, 0, 1, -4), Size = UDim2.new(1, 0, 0, 4)})
	foot.BackgroundTransparency = 0
	paint(foot, "BackgroundColor3", key)
	for i = 0, 1 do
		local side = frame(o, "Border", {Position = UDim2.new(i, i - 1, 0, 3), Size = UDim2.new(0, 1, 1, -3)})
		fade(side, {{0, 1}, {0.35, 0.15}, {0.7, 0}, {1, 0}}, 90)
	end
	local edge = new("UIStroke", {Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, o)
	paint(edge, "Color", "Shine")
	-- tighter fade so the top shine stops cleanly at the corners instead of sticking out
	fade(edge, {{0, 0.4}, {math.min(2.5 / height, 0.35), 0.65}, {math.min(6 / height, 0.55), 0.88}, {math.min(10 / height, 0.75), 1}, {1, 1}}, 90)
end

---------------------------------------------------------------- popups
local function newPopup(width, options)
	options = options or {}
	local p = {}
	local layer = button(root, nil, {Size = UDim2.fromScale(1, 1), Visible = false})
	local panel = button(layer, "Background", {Size = UDim2.fromOffset(width, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false})
	stroke(panel)
	local body = frame(panel, nil, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y})
	list(body, 0)
	if not options.Bare then
		pad(body, 8, 4, 8, 5)
		local handle = button(panel, nil, {Size = UDim2.new(1, 0, 0, 20), ZIndex = 2})
		makeMovable(handle, panel)
	end
	local edge = frame(panel, "Accent", {Size = UDim2.new(1, 0, 0, 1), ZIndex = 5})
	p.Layer, p.Panel, p.Body = layer, panel, body
	local token = 0

	local function hide(self)
		token += 1
		local mine = token
		if self.OnClose then self.OnClose() end
		tween(edge, {Size = UDim2.new(0, 0, 0, 1)}, 0.14)
		appear(panel, false, {rise = -6, done = function()
			if token == mine then layer.Visible = false end
		end})
	end
	p._hide = hide

	function p:Close()
		local i = table.find(Library._popups, self)
		if not i then return end
		for n = #Library._popups, i, -1 do
			local top = table.remove(Library._popups, n)
			top:_hide()
		end
	end

	function p:Open(anchor)
		if table.find(Library._popups, self) then return self:Close() end
		table.insert(Library._popups, self)
		token += 1
		layer.ZIndex = 100 + #Library._popups * 10
		layer.Visible = true
		edge.Size = UDim2.new(0, 0, 0, 1)
		tween(edge, {Size = UDim2.new(1, 0, 0, 1)}, 0.35)
		appear(panel, true, {rise = -6, home = function(size)
			local rel = anchor.AbsolutePosition - root.AbsolutePosition
			local view = root.AbsoluteSize
			local x = math.clamp(rel.X, 4, math.max(4, view.X - size.X - 4))
			local y = rel.Y + anchor.AbsoluteSize.Y + 5
			if y + size.Y > view.Y - 4 then y = math.max(4, rel.Y - size.Y - 5) end
			return math.floor(x), math.floor(y)
		end})
	end

	connect(layer.MouseButton1Click, function() p:Close() end)
	return p
end

local function closePopups()
	if Library._popups[1] then Library._popups[1]:Close() end
end
---------------------------------------------------------------- elements
local Container = {}
Container.__index = Container

local function container(parentFrame)
	return setmetatable({Frame = parentFrame}, Container)
end

local function row(self, height)
	return frame(self.Frame, nil, {Size = UDim2.new(1, 0, 0, height), LayoutOrder = order()})
end

local function register(opts, kind, get, set)
	local flag = opts.Flag or ((opts.Name or kind) .. "_" .. order())
	local option = {Type = kind, Flag = flag, NoSave = opts.NoSave, Default = get()}
	function option:Get() return get() end
	function option:Set(v) set(v) end
	Library.Options[flag] = option
	Library.Flags[flag] = get()
	return option, function(value)
		Library.Flags[flag] = value
		if opts.Callback then
			if type(value) == "table" and kind == "Color" then
				task.spawn(opts.Callback, value.Color, value.Alpha)
			else
				task.spawn(opts.Callback, value)
			end
		end
	end
end

local function riskColor(opts, base)
	if opts.Risk == "danger" then return rgb(190, 90, 90) end
	if opts.Risk == "warning" then return rgb(214, 190, 100) end
	return Theme[base]
end


local function listbox(parent, opts, onPick)
	local box = new("ScrollingFrame", {Size = UDim2.new(1, 0, 0, opts.Height or 54), LayoutOrder = order(),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 2}, parent)
	paint(box, "BackgroundColor3", "Element")
	paint(box, "ScrollBarImageColor3", "Accent")
	stroke(box)
	list(box, 0)
	local api = {Box = box, Items = {}, Selected = {}}
	local rows = {}
	local function refresh()
		for _, r in ipairs(rows) do r.update() end
	end
	function api:SetItems(items)
		for _, r in ipairs(rows) do r.button:Destroy() end
		rows, self.Items = {}, items
		local shown = if #items > 0 then items else {"Nothing Here"}
		for i, item in ipairs(shown) do
			local b = button(box, nil, {Size = UDim2.new(1, 0, 0, 17), LayoutOrder = i})
			local over, text = false, nil
			local function selected() return table.find(self.Selected, item) ~= nil end
			local apply
			text, apply = label(b, item, function()
				if selected() then return Theme.Accent:Lerp(Theme.Text, 0.4) end
				return if over then Theme.Text else Theme.Inactive
			end, {Position = UDim2.fromOffset(6, 0)})
			local function update()
				text.Font = if selected() then Enum.Font.GothamBold else Library.Font
				text.TextSize = if selected() then Library.TitleSize else Library.TextSize
				glide(text, "Position", UDim2.fromOffset(if over then 9 else 6, 0))
				apply()
			end
			table.insert(rows, {button = b, update = update})
			if #items > 0 then
				hover(b, function(v)
					over = v
					update()
				end)
				b.MouseButton1Click:Connect(function() onPick(item) end)
			end
		end
	end
	function api:SetSelected(selected)
		self.Selected = selected
		refresh()
	end
	api:SetItems(opts.Items or {})
	return api
end
local function pick(selected, item, multi)
	if not multi then return {item} end
	local copy = table.clone(selected)
	local i = table.find(copy, item)
	if i then table.remove(copy, i) else table.insert(copy, item) end
	return copy
end

local function asList(v)
	if type(v) == "table" then return table.clone(v) end
	return if v then {v} else {}
end

function Container:List(opts)
	if opts.Name then label(row(self, 18), opts.Name) end
	local selected, lb, option, fire = asList(opts.Default), nil, nil, nil
	local function value() if opts.Multi then return table.clone(selected) end return selected[1] end
	local function set(v)
		selected = asList(v)
		lb:SetSelected(selected)
		fire(value())
	end
	local holder = row(self, (opts.Height or 54) + 6)
	lb = listbox(holder, opts, function(item)
		if not opts.Multi and not opts.Required and selected[1] == item then return set(nil) end
		set(pick(selected, item, opts.Multi))
	end)
	lb.Box.Position = UDim2.fromOffset(0, 3)
	lb:SetSelected(selected)
	option, fire = register(opts, "List", value, set)
	function option:SetItems(items) lb:SetItems(items) end
	return option
end

function Container:Dropdown(opts)
	if opts.Name then label(row(self, 18), opts.Name) end
	local holder = row(self, 24)
	local box = button(holder, "Element", {Position = UDim2.fromOffset(0, 3), Size = UDim2.new(1, 0, 0, 18), ClipsDescendants = true})
	surface(box)
	stroke(box)
	local text = label(box, "", "Text", {Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -22, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd})
	local arrow = label(box, "▼", "Text", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(10, 10), TextSize = 7, TextXAlignment = Enum.TextXAlignment.Center})
	local popup = newPopup(180, {Bare = true})
	local items = opts.Items or {}
	local selected, lb, option, fire = asList(opts.Default), nil, nil, nil
	local function value() if opts.Multi then return table.clone(selected) end return selected[1] end
	local function show()
		local s = if #selected > 0 then table.concat(selected, ", ") else "None"
		if text.Text == s then return end
		text.Text = s
		set(text, "Position", UDim2.fromOffset(6, 6))
		glide(text, "Position", UDim2.fromOffset(6, 0))
	end
	local function assign(v)
		selected = asList(v)
		show()
		lb:SetSelected(selected)
		fire(value())
	end
	local function height() return math.clamp(#items, 1, 6) * 17 end
	lb = listbox(popup.Body, {Items = items, Height = height()}, function(item)
		assign(pick(selected, item, opts.Multi))
		if not opts.Multi then popup:Close() end
	end)
	lb:SetSelected(selected)
	show()
	popup.OnClose = function() tween(arrow, {Rotation = 0}) end
	box.MouseButton1Click:Connect(function()
		ripple(box)
		popup.Panel.Size = UDim2.fromOffset(box.AbsoluteSize.X, 0)
		tween(arrow, {Rotation = 180})
		set(lb.Box, "Size", UDim2.new(1, 0, 0, 0))
		glide(lb.Box, "Size", UDim2.new(1, 0, 0, height()))
		popup:Open(box)
	end)
	option, fire = register(opts, "Dropdown", value, assign)
	function option:SetItems(new_)
		items = new_
		lb:SetItems(new_)
		lb:SetSelected(selected)
		set(lb.Box, "Size", UDim2.new(1, 0, 0, height()))
	end
	return option
end

function Container:Slider(opts)
	local min, max, step = opts.Min or 0, opts.Max or 100, opts.Step or 1
	local ranged = opts.Range == true
	if opts.Name then
		label(row(self, 18), opts.Name, function() return riskColor(opts, "Text") end)
	end
	local holder = row(self, 18)
	local bar = button(holder, "Element", {Position = UDim2.fromOffset(0, 3), Size = UDim2.new(1, 0, 0, 12), Active = not opts.Locked})
	surface(bar)
	stroke(bar)
	local fill = frame(bar, "Accent", {Size = UDim2.new(0, 0, 1, 0)})
	shade(fill, 0, rgb(255, 255, 255), rgb(165, 170, 180))
	local anchors, handles = {}, {}
	for i = 1, if ranged then 2 else 1 do
		anchors[i] = frame(bar, nil, {Size = UDim2.new(0, 0, 1, 0), ZIndex = 2})
		handles[i] = frame(anchors[i], "Shine", {Position = UDim2.fromOffset(-1, 0), Size = UDim2.fromOffset(3, 12)})
	end
	local text = label(bar, "", "Text", {TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3, TextStrokeTransparency = 0.2,
		Font = Enum.Font.GothamBold, TextSize = 11})
	if opts.Locked then bar.BackgroundTransparency, fill.BackgroundTransparency = 0.5, 0.6 end

	local current = if ranged then table.clone(opts.Default or {min, max}) else {opts.Default or min}
	local option, fire
	local function snap(v)
		return math.clamp(math.floor((v - min) / step + 0.5) * step + min, min, max)
	end
	local function fmt(v)
		local places = if step < 0.01 then 3 elseif step < 0.1 then 2 elseif step < 1 then 1 else 0
		return string.format("%." .. places .. "f", v) .. (opts.Suffix or "")
	end
	local function draw(animate)
		local a = (current[1] - min) / (max - min)
		local b = if ranged then (current[2] - min) / (max - min) else a
		local move = if animate then function(o, p, v) glide(o, p, v, Library.DragSpeed) end else set
		local w = bar.AbsoluteSize.X
		local pa, pb = math.floor(a * w + 0.5), math.floor(b * w + 0.5)
		local function at(px) return UDim2.fromOffset(math.clamp(px, 1, math.max(1, w - 2)), 0) end
		move(fill, "Position", UDim2.fromOffset(if ranged then pa else 0, 0))
		move(fill, "Size", UDim2.new(0, if ranged then pb - pa else pa, 1, 0))
		move(anchors[1], "Position", at(pa))
		if ranged then move(anchors[2], "Position", at(pb)) end
		text.Text = if ranged then fmt(current[1]) .. " - " .. fmt(current[2]) else fmt(current[1])
	end
	local function value() if ranged then return table.clone(current) end return current[1] end
	local function assign(v)
		if ranged then current = {snap(v[1]), snap(v[2])} else current = {snap(v)} end
		draw(true)
		fire(value())
	end
	option, fire = register(opts, "Slider", value, assign)
	draw(false)
	bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() draw(false) end)
	local active, held, over = 1, false, false
	local function grip()
		for i, h in ipairs(handles) do
			local big = (held and i == active) or (over and not held)
			glide(h, "Size", UDim2.fromOffset(if big then 5 else 3, if big then 16 else 12))
			glide(h, "Position", UDim2.fromOffset(if big then -2 else -1, if big then -2 else 0))
		end
	end
	hover(bar, function(v)
		over = v and not opts.Locked
		grip()
	end)
	local function move(m)
		if opts.Locked then return end
		local v = snap(min + (max - min) * math.clamp((m.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1))
		if ranged then
			current[active] = if active == 1 then math.min(v, current[2]) else math.max(v, current[1])
		else
			current[1] = v
		end
		draw(true)
		fire(value())
	end
	draggable(bar, move, function()
		if ranged then
			local v = min + (max - min) * (mouse().X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X
			active = if math.abs(v - current[1]) <= math.abs(v - current[2]) then 1 else 2
		end
		held = not opts.Locked
		grip()
	end, function()
		held = false
		grip()
	end)
	return option
end

function Container:Textbox(opts)
	if opts.Name then label(row(self, 18), opts.Name) end
	local holder = row(self, 24)
	local bg = frame(holder, "Element", {Position = UDim2.fromOffset(0, 3), Size = UDim2.new(1, 0, 0, 18)})
	local focused = false
	local edge = new("UIStroke", {Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, bg)
	local applyEdge = paint(edge, "Color", function() return if focused then Theme.Accent else Theme.Border end)
	local input = new("TextBox", {BackgroundTransparency = 1, Font = Library.Font, TextSize = Library.TextSize,
		Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -12, 1, 0), Text = opts.Default or "",
		PlaceholderText = opts.Placeholder or "", TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false}, bg)
	paint(input, "TextColor3", "Text")
	paint(input, "PlaceholderColor3", "Inactive")
	textCursor(input)
	local option, fire
	local function assign(v)
		input.Text = tostring(v)
		fire(input.Text)
	end
	option, fire = register(opts, "Textbox", function() return input.Text end, assign)
	input.Focused:Connect(function()
		focused = true
		applyEdge()
		glide(input, "Position", UDim2.fromOffset(10, 0))
	end)
	input.FocusLost:Connect(function()
		focused = false
		applyEdge()
		glide(input, "Position", UDim2.fromOffset(6, 0))
		fire(input.Text)
	end)
	return option
end

-- Buttons({ {Name=, Callback=, Confirm=}, ... }) places them side by side
function Container:Buttons(items)
	local holder = row(self, 24)
	local n, gap = #items, 6
	local made = {}
	for i, item in ipairs(items) do
		local b = button(holder, "Element", {Position = UDim2.new((i - 1) / n, math.floor((i - 1) * gap / n + 0.5), 0, 3),
			Size = UDim2.new(1 / n, -math.floor(gap * (n - 1) / n + 0.5), 0, 18), ClipsDescendants = true})
		if not item.Locked then surface(b) end
		stroke(b)
		local waiting, token = false, 0
		local text, apply = label(b, item.Name, function()
			if item.Locked then return Theme.Inactive end
			return if waiting then Theme.Accent else Theme.Text
		end, {TextXAlignment = Enum.TextXAlignment.Center})
		local function show(s)
			text.Text = s
			apply()
			set(text, "Position", UDim2.fromOffset(0, 8))
			glide(text, "Position", UDim2.new())
		end
		b.MouseButton1Down:Connect(function()
			if not item.Locked then glide(text, "Position", UDim2.fromOffset(0, 1), 30) end
		end)
		b.MouseButton1Up:Connect(function() glide(text, "Position", UDim2.new()) end)
		b.MouseLeave:Connect(function() glide(text, "Position", UDim2.new()) end)
		b.MouseButton1Click:Connect(function()
			if item.Locked then
				set(text, "Position", UDim2.fromOffset(6, 0))
				tween(text, {Position = UDim2.new()}, 0.4, Enum.EasingStyle.Elastic)
				return
			end
			ripple(b)
			if item.Confirm and not waiting then
				waiting, token = true, token + 1
				local mine = token
				show("Confirm?")
				task.delay(2, function()
					if waiting and token == mine then
						waiting = false
						show(item.Name)
					end
				end)
				return
			end
			if waiting then
				waiting = false
				show(item.Name)
			end
			if item.Callback then task.spawn(item.Callback) end
		end)
		made[i] = b
	end
	holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		local w = math.floor(holder.AbsoluteSize.X + 0.5)
		for i, b in ipairs(made) do
			local x = math.floor((i - 1) * (w + gap) / n)
			b.Position = UDim2.fromOffset(x, 3)
			b.Size = UDim2.fromOffset(math.floor(i * (w + gap) / n) - gap - x, 18)
		end
	end)
	return made
end

function Container:Button(opts) return self:Buttons({opts})[1] end

function Container:Label(name, value)
	local r = row(self, 18)
	local left = label(r, name)
	local right = label(r, value or "", "Unselected", {TextXAlignment = Enum.TextXAlignment.Right})
	local function change(l, t)
		if l.Text == t then return end
		l.Text = t
		set(l, "Position", UDim2.fromOffset(0, 6))
		glide(l, "Position", UDim2.new())
	end
	return {
		SetText = function(_, t) change(left, t) end,
		SetValue = function(_, t, instant) if instant then right.Text = t else change(right, t) end end,
	}
end

---------------------------------------------------------------- colour picker
local function colorPicker(swatchParent, opts)
	local swatch = button(swatchParent, nil, {Size = UDim2.fromOffset(20, 12), LayoutOrder = order(), BackgroundTransparency = 0})
	shade(swatch, 30, rgb(255, 255, 255), rgb(150, 150, 150))
	stroke(swatch, "Stroke")
	local swatchScale = new("UIScale", {}, swatch)
	hover(swatch, function(v) tween(swatchScale, {Scale = if v then 1.15 else 1}, 0.18, Enum.EasingStyle.Back) end)
	local popup = newPopup(182) -- 8px padding, 166px of content
	local body = popup.Body
	local header = frame(body, nil, {Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order()})
	label(header, opts.Name or "Color", "Text", {Font = Enum.Font.GothamBold, TextSize = Library.TitleSize,
		Size = UDim2.new(1, -28, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd})
	local preview = new("Frame", {Position = UDim2.new(1, -20, 0, 5), Size = UDim2.fromOffset(20, 12)}, header)
	stroke(preview, "Stroke")

	local tabs = frame(body, "Element", {Size = UDim2.new(1, 0, 0, 20), LayoutOrder = order()})
	local marker = frame(tabs, "Accent", {Size = UDim2.fromOffset(83, 1), Position = UDim2.fromOffset(0, 19)})
	local pages, applies, currentPage = {}, {}, 1
	local holder = frame(body, nil, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order(), ClipsDescendants = true})
	for i = 1, 2 do
		pages[i] = frame(holder, nil, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = i == 1})
		list(pages[i], 0)
		pad(pages[i], 0, 8, 0, if i == 1 then 0 else 3)
		local b = button(tabs, nil, {Size = UDim2.fromOffset(83, 19), Position = UDim2.fromOffset((i - 1) * 83, 0), ZIndex = 2})
		local text, apply = label(b, if i == 1 then "Color" else "Animations", function()
			return if currentPage == i then Theme.Text else Theme.Unselected
		end, {TextXAlignment = Enum.TextXAlignment.Center})
		applies[i] = function()
			text.Font = if currentPage == i then Enum.Font.GothamBold else Library.Font
			text.TextSize = if currentPage == i then Library.TitleSize else Library.TextSize
			apply()
		end
		b.MouseButton1Click:Connect(function()
			if currentPage == i then return end
			currentPage = i
			glide(marker, "Position", UDim2.fromOffset((i - 1) * 83, 19))
			pages[1].Visible, pages[2].Visible = i == 1, i == 2
			set(pages[i], "Position", UDim2.fromOffset(if i == 2 then 60 else -60, 0))
			glide(pages[i], "Position", UDim2.new())
			for _, fn in ipairs(applies) do fn() end
		end)
	end
	for _, fn in ipairs(applies) do fn() end

	-- square 132 + 6 + hue 11 + 6 + alpha 11 = 166
	local area = frame(pages[1], nil, {Size = UDim2.new(1, 0, 0, 132), LayoutOrder = 1})
	local sv = button(area, nil, {Size = UDim2.fromOffset(132, 132), BackgroundTransparency = 0})
	local white = new("Frame", {BackgroundColor3 = rgb(255, 255, 255), Size = UDim2.fromScale(1, 1)}, sv)
	fade(white, {{0, 0}, {1, 1}})
	local black = new("Frame", {BackgroundColor3 = rgb(0, 0, 0), Size = UDim2.fromScale(1, 1), ZIndex = 2}, sv)
	fade(black, {{0, 1}, {1, 0}}, 90)
	-- white ring with a dark outer ring, so it reads on any colour
	local dot = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(10, 10), ZIndex = 3, BackgroundTransparency = 1}, sv)
	corner(dot, 6)
	stroke(dot, "Stroke")
	local ring = frame(dot, nil, {Position = UDim2.fromOffset(1, 1), Size = UDim2.fromOffset(8, 8)})
	corner(ring, 5)
	stroke(ring, "Shine")
	local hueBar = button(area, nil, {Position = UDim2.fromOffset(138, 0), Size = UDim2.fromOffset(11, 132), BackgroundTransparency = 0, BackgroundColor3 = rgb(255, 255, 255)})
	local keys = {}
	for i = 0, 6 do table.insert(keys, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i % 6) / 6, 1, 1))) end
	new("UIGradient", {Rotation = 90, Color = ColorSequence.new(keys)}, hueBar)
	local alphaBar = button(area, nil, {Position = UDim2.fromOffset(155, 0), Size = UDim2.fromOffset(11, 132), BackgroundTransparency = 1})
	local alphaFill
	local checked = false
	local function checker() -- built on first open to keep load time low
		if checked then return end
		checked = true
		for y = 0, 32 do
			for x = 0, 2 do
				new("Frame", {BackgroundColor3 = if (x + y) % 2 == 0 then rgb(205, 205, 205) else rgb(150, 150, 150),
					Position = UDim2.fromOffset(x * 4, y * 4), Size = UDim2.fromOffset(if x == 2 then 3 else 4, 4)}, alphaBar)
			end
		end
	end
	alphaFill = new("Frame", {Size = UDim2.fromScale(1, 1), ZIndex = 2}, alphaBar)
	fade(alphaFill, {{0, 0}, {1, 1}}, 90)
	local function cursor(parent)
		local c = new("Frame", {AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.new(1, 2, 0, 3), BackgroundColor3 = rgb(255, 255, 255), ZIndex = 4}, parent)
		stroke(c, "Stroke")
		return c
	end
	local hueCursor, alphaCursor = cursor(hueBar), cursor(alphaBar)

	local function field(layoutOrder)
		local wrap = frame(pages[1], nil, {Size = UDim2.new(1, 0, 0, 24), LayoutOrder = layoutOrder})
		local box = new("TextBox", {Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 18), Font = Library.Font,
			TextSize = Library.TextSize, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left}, wrap)
		paint(box, "BackgroundColor3", "Element")
		paint(box, "TextColor3", "Text")
		pad(box, 6, 0, 6, 0)
		stroke(box)
		textCursor(box)
		return box
	end
	local rgbaBox, hexBox = field(2), field(3)

	local start = opts.Default or Theme.Accent
	local h, s, v = start:ToHSV()
	local a = opts.Alpha or 1
	local mode, speed = "None", 1
	local option, fire

	local function value() return {Color = Color3.fromHSV(h, s, v), Alpha = a, Mode = mode, Speed = speed} end
	local function draw()
		local c = Color3.fromHSV(h, s, v)
		swatch.BackgroundColor3 = c
		preview.BackgroundColor3 = c
		sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		alphaFill.BackgroundColor3 = c
		glide(dot, "Position", UDim2.fromScale(s, 1 - v), Library.DragSpeed)
		glide(hueCursor, "Position", UDim2.new(0, -1, h, 0), Library.DragSpeed)
		glide(alphaCursor, "Position", UDim2.new(0, -1, 1 - a, 0), Library.DragSpeed)
		local r, g, b = math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)
		rgbaBox.Text = string.format("%d, %d, %d, %.2f", r, g, b, a)
		hexBox.Text = string.format("#%02X%02X%02X%02X", r, g, b, math.floor(a * 255 + 0.5))
	end
	local function changed()
		draw()
		fire(value())
	end

	local animations = container(pages[2])
	local modeOption = animations:Dropdown({Name = "Animation", Items = {"None", "Rainbow", "Pulse"}, Default = "None", NoSave = true,
		Callback = function(m)
			if m == mode then return end
			mode = m
			if fire then changed() end
		end})
	local speedOption = animations:Slider({Name = "Speed", Min = 0.1, Max = 3, Step = 0.1, Default = 1, NoSave = true,
		Callback = function(x) speed = x end})

	local function assign(val)
		if typeof(val) == "Color3" then val = {Color = val, Alpha = a} end
		h, s, v = val.Color:ToHSV()
		a = val.Alpha or 1
		if val.Mode then
			mode = val.Mode
			modeOption:Set(mode)
		end
		if val.Speed then speedOption:Set(val.Speed) end
		changed()
	end
	option, fire = register(opts, "Color", value, assign)
	draw()
	draggable(sv, function(m)
		local p = (m - sv.AbsolutePosition) / sv.AbsoluteSize
		s, v = math.clamp(p.X, 0, 1), 1 - math.clamp(p.Y, 0, 1)
		changed()
	end)
	draggable(hueBar, function(m)
		h = math.clamp((m.Y - hueBar.AbsolutePosition.Y) / hueBar.AbsoluteSize.Y, 0, 0.999)
		changed()
	end)
	draggable(alphaBar, function(m)
		a = 1 - math.clamp((m.Y - alphaBar.AbsolutePosition.Y) / alphaBar.AbsoluteSize.Y, 0, 1)
		changed()
	end)
	rgbaBox.FocusLost:Connect(function()
		local r, g, b, x = rgbaBox.Text:match("(%d+)%D+(%d+)%D+(%d+)%D*([%d%.]*)")
		if r then
			h, s, v = rgb(math.min(tonumber(r), 255), math.min(tonumber(g), 255), math.min(tonumber(b), 255)):ToHSV()
			a = math.clamp(tonumber(x) or a, 0, 1)
		end
		changed()
	end)
	hexBox.FocusLost:Connect(function()
		local hex = hexBox.Text:gsub("#", "")
		if hex:match("^%x%x%x%x%x%x") then
			h, s, v = rgb(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)):ToHSV()
			if #hex >= 8 then a = (tonumber(hex:sub(7, 8), 16) or 255) / 255 end
		end
		changed()
	end)


	local phase = 0
	onFrame(function(_, dt)
		if mode == "None" then return end
		phase += dt * speed
		if mode == "Rainbow" then h = (h + dt * speed * 0.2) % 1 else a = 0.55 + 0.45 * math.sin(phase * 4) end
		changed()
	end)
	swatch.MouseButton1Click:Connect(function()
		checker()
		popup:Open(swatch)
	end)
	return option
end

function Container:Color(opts)
	local r = row(self, 18)
	label(r, opts.Name)
	local right = frame(r, nil, {Size = UDim2.fromScale(1, 1)})
	local layout = list(right, 5, true, Enum.HorizontalAlignment.Right)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	return colorPicker(right, opts)
end

---------------------------------------------------------------- keybinds
local shortNames = {
	MouseButton1 = "MB1", MouseButton2 = "MB2", MouseButton3 = "MB3", Insert = "INS", Delete = "DEL",
	LeftAlt = "LALT", RightAlt = "RALT", LeftShift = "LSHIFT", RightShift = "RSHIFT",
	LeftControl = "LCTRL", RightControl = "RCTRL", CapsLock = "CAPS", Backquote = "`",
}

local function inputName(input)
	if input.UserInputType == Enum.UserInputType.Keyboard then return input.KeyCode.Name end
	local n = input.UserInputType.Name
	if n:match("^MouseButton") then return n end
	return nil
end

local function keybind(parent, opts, toggle)
	local bind = {Name = opts.ListName or opts.Name or (toggle and toggle.Name) or "Bind", Key = opts.Default or "None", Mode = opts.Mode or "Toggle", Active = false, Order = opts.ListOrder}
	local b = button(parent, nil, {Size = UDim2.fromOffset(22, 14), LayoutOrder = order()})
	local text = label(b, "", "Unselected", {TextXAlignment = Enum.TextXAlignment.Right})
	local capturing = false
	local function draw()
		capturing = false
		text.TextTransparency = 0
		local shown = if bind.Key == "None" then "-" else (shortNames[bind.Key] or bind.Key:upper())
		text.Text = "[" .. shown .. "]"
		glide(b, "Size", UDim2.fromOffset(math.ceil(textWidth(text.Text).X) + 2, 14))
	end
	local option, fire
	local function value() return {Key = bind.Key, Mode = bind.Mode} end
	local function set(v)
		if type(v) == "string" then v = {Key = v} end
		bind.Key, bind.Mode = v.Key or bind.Key, v.Mode or bind.Mode
		draw()
		fire(value())
	end
	option, fire = register({Flag = opts.Flag, Name = bind.Name .. " Bind", NoSave = opts.NoSave, Callback = opts.Changed}, "Keybind", value, set)
	draw()

	local modes = newPopup(80, {Bare = true})
	for _, m in ipairs({"Toggle", "Hold", "Always"}) do
		local mb = button(modes.Body, nil, {Size = UDim2.new(1, 0, 0, 15), LayoutOrder = order()})
		local _, apply = label(mb, m, function() return if bind.Mode == m then Theme.Accent else Theme.Unselected end,
			{Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0)})
		mb.MouseButton1Click:Connect(function()
			set({Mode = m})
			if toggle and m == "Always" then toggle:Set(true) end
			modes:Close()
			Library:Repaint()
			apply()
		end)
	end

	function bind.Press(down)
		if toggle then
			if bind.Mode == "Hold" then toggle:Set(down)
			elseif bind.Mode == "Toggle" and down then toggle:Set(not toggle:Get()) end
		else
			if bind.Mode == "Hold" then bind.Active = down
			elseif down then bind.Active = not bind.Active end
			if opts.Callback and (down or bind.Mode == "Hold") then task.spawn(opts.Callback, bind.Active) end
		end
	end
	function bind.IsActive()
		if toggle then return toggle:Get() end
		if opts.IsActive then return opts.IsActive() end
		return bind.Active
	end
	b.MouseButton1Click:Connect(function()
		text.Text = "[...]"
		capturing = true
		glide(b, "Size", UDim2.fromOffset(math.ceil(textWidth(text.Text).X) + 2, 14))
		task.defer(function() Library._capture = function(name)
			Library._capture = nil
			set({Key = if name == "Escape" or name == "Backspace" then "None" else name})
		end end)
	end)
	b.MouseButton2Click:Connect(function() modes:Open(b) end)
	onFrame(function(t)
		if capturing then text.TextTransparency = 0.35 + 0.35 * math.sin(t * 9) end
	end)
	hover(b, function(v) glide(text, "Position", UDim2.fromOffset(if v then -2 else 0, 0)) end)
	table.insert(Library._binds, bind)
	if Library._addBindRow then Library._addBindRow(bind) end
	return option
end

function Container:Keybind(opts)
	local r = row(self, 18)
	label(r, opts.Name)
	local right = frame(r, nil, {Size = UDim2.fromScale(1, 1)})
	local layout = list(right, 0, true, Enum.HorizontalAlignment.Right)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	return keybind(right, opts)
end

---------------------------------------------------------------- toggle
function Container:Toggle(opts)
	local r = row(self, 18)
	local state, over = opts.Default == true, false
	local hit = button(r, nil, {Size = UDim2.fromScale(1, 1)})
	local box = frame(hit, "Element", {Position = UDim2.fromOffset(0, 3), Size = UDim2.fromOffset(12, 12)})
	local edge = new("UIStroke", {Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, box)
	local applyEdge = paint(edge, "Color", function()
		return if over and not opts.Locked then Theme.Accent else Theme.Stroke:Lerp(Theme.Border, 0.4)
	end)
	local fill = frame(box, "Accent", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0, 0), BackgroundTransparency = 1})
	shade(fill, 90, rgb(255, 255, 255), rgb(160, 168, 182))
	local ring = frame(fill, nil, {Position = UDim2.fromOffset(1, 1), Size = UDim2.new(1, -2, 1, -2)})
	local ringEdge = stroke(ring, "Stroke")
	local text, applyText = label(hit, opts.Name, function()
		if opts.Locked then return Theme.Inactive:Lerp(Theme.Background, 0.35) end
		if opts.Risk then return riskColor(opts, "Text") end
		if state then return Theme.Text end
		return if over then Theme.Unselected else Theme.Inactive
	end, {Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -16, 1, 0)})
	local right = frame(r, nil, {AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 2})
	local layout = list(right, 5, true)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	local function draw(time)
		tween(fill, {Size = if state then UDim2.fromScale(1, 1) else UDim2.fromScale(0, 0),
			BackgroundTransparency = if state then 0 else 1}, time or 0.26, Enum.EasingStyle.Back)
		tween(ringEdge, {Transparency = if state then 0.45 else 1}, time or 0.2)
		applyText()
	end
	hover(hit, function(v)
		over = v
		glide(text, "Position", UDim2.fromOffset(if v then 18 else 16, 0))
		applyEdge()
		applyText()
	end)
	local option, fire
	local function assign(v)
		v = v == true
		if v == state or opts.Locked then return end
		state = v
		draw()
		fire(state)
	end
	option, fire = register(opts, "Toggle", function() return state end, assign)
	option.Name = opts.Name
	draw(0)
	hit.MouseButton1Click:Connect(function()
		if opts.Locked then
			set(text, "Position", UDim2.fromOffset(22, 0))
			tween(text, {Position = UDim2.fromOffset(16, 0)}, 0.4, Enum.EasingStyle.Elastic)
		end
		assign(not state)
	end)
	function option:Color(o)
		o.Name = o.Name or opts.Name
		self.Picker = colorPicker(right, o)
		return self
	end
	function option:Keybind(o)
		self.Bind = keybind(right, o or {}, self)
		return self
	end
	-- adds the gear icon; returns a container for the options that belong to this toggle
	function option:Settings(width)
		local gear = button(right, nil, {Size = UDim2.fromOffset(12, 12), LayoutOrder = -1})
		local icon = label(gear, "⚙", "Text", {TextXAlignment = Enum.TextXAlignment.Center, TextSize = 14})
		local popup = newPopup(width or 180)
		label(frame(popup.Body, nil, {Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order()}), opts.Name .. " Settings", "Text",
			{Font = Enum.Font.GothamBold, TextSize = Library.TitleSize})
		local function visible()
			gear.Visible = state
			if state then
				icon.Rotation = -120
				tween(icon, {Rotation = 0}, 0.35)
			else
				popup:Close()
			end
		end
		local previous = draw
		draw = function(time)
			previous(time)
			visible()
		end
		visible()
		popup.OnClose = function() tween(icon, {Rotation = 0}) end
		hover(gear, function(v) tween(icon, {Rotation = if v then 45 else 0}) end)
		gear.MouseButton1Click:Connect(function()
			tween(icon, {Rotation = 90})
			popup:Open(gear)
		end)
		return container(popup.Body)
	end
	return option
end

---------------------------------------------------------------- curve editor
-- monotone cubic slopes: a smooth line through every point that never overshoots them
local function slopes(points)
	local n, d, m = #points, {}, {}
	for i = 1, n - 1 do d[i] = (points[i + 1].Y - points[i].Y) / math.max(points[i + 1].X - points[i].X, 1e-6) end
	m[1], m[n] = d[1], d[n - 1]
	for i = 2, n - 1 do
		if d[i - 1] * d[i] <= 0 then
			m[i] = 0
		else
			local h0, h1 = points[i].X - points[i - 1].X, points[i + 1].X - points[i].X
			local w0, w1 = 2 * h1 + h0, h1 + 2 * h0
			m[i] = (w0 + w1) / (w0 / d[i - 1] + w1 / d[i])
		end
	end
	return m
end

local function sampler(points, style)
	local m = if style == "Smooth" then slopes(points) else nil
	return function(x)
		local n = #points
		if x <= points[1].X then return points[1].Y end
		if x >= points[n].X then return points[n].Y end
		local i = 1
		while x > points[i + 1].X do i += 1 end
		local a, b = points[i], points[i + 1]
		local h = b.X - a.X
		local t = (x - a.X) / h
		if m then
			local t2, t3 = t * t, t * t * t
			return (2 * t3 - 3 * t2 + 1) * a.Y + (t3 - 2 * t2 + t) * h * m[i]
				+ (-2 * t3 + 3 * t2) * b.Y + (t3 - t2) * h * m[i + 1]
		end
		local e = TweenService:GetValue(t, Enum.EasingStyle[style], Enum.EasingDirection.InOut)
		return a.Y + (b.Y - a.Y) * e
	end
end

-- opts: Name, MaxX, MaxY, XName, YName, Default (points), Style, MinPoints, MaxPoints
-- option:Evaluate(x) reads the curve at any x
function Container:Curve(opts)
	local maxX, maxY = opts.MaxX or 30, opts.MaxY or 100
	local minPoints, maxPoints = math.max(opts.MinPoints or 2, 2), opts.MaxPoints or 12
	local start = table.clone(opts.Default or {Vector2.new(3, 18), Vector2.new(20, 78), Vector2.new(28, 40)})
	table.sort(start, function(a, b) return a.X < b.X end)
	local points = table.clone(start)
	local style = opts.Style or "Smooth"
	local gap = maxX / 100 -- smallest horizontal distance between two points
	local selected, version = nil, 0
	local option, fire

	label(row(self, 18), opts.Name or "Curve")
	local holder = row(self, 52)
	local preview = button(holder, "Element", {Position = UDim2.fromOffset(0, 3), Size = UDim2.new(1, 0, 0, 46), ClipsDescendants = true})
	surface(preview)
	stroke(preview)

	local popup = newPopup(270)
	label(frame(popup.Body, nil, {Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order()}), opts.Name or "Curve", "Text",
		{Font = Enum.Font.GothamBold, TextSize = Library.TitleSize})
	local readout = label(frame(popup.Body, nil, {Size = UDim2.new(1, 0, 0, 16), LayoutOrder = order()}), "", "Unselected")

	local plot = frame(popup.Body, nil, {Size = UDim2.new(1, 0, 0, 172), LayoutOrder = order()})
	local graph = button(plot, "Element", {Position = UDim2.fromOffset(26, 6), Size = UDim2.new(1, -32, 0, 148)})
	stroke(graph)
	for i = 0, 4 do
		frame(graph, "Border", {Position = UDim2.new(i / 4, if i == 4 then -1 else 0, 0, 0), Size = UDim2.new(0, 1, 1, 0)})
		frame(graph, "Border", {Position = UDim2.new(0, 0, i / 4, if i == 4 then -1 else 0), Size = UDim2.new(1, 0, 0, 1)})
	end
	local function axis(text, props)
		props.TextSize = 11
		label(plot, text, "Inactive", props)
	end
	for i = 0, 2 do
		axis(tostring(math.floor(maxY * (1 - i / 2) + 0.5)), {Position = UDim2.fromOffset(0, i * 74), Size = UDim2.fromOffset(21, 12),
			TextXAlignment = Enum.TextXAlignment.Right})
	end
	axis("0", {Position = UDim2.fromOffset(26, 158), Size = UDim2.fromOffset(30, 12)})
	axis(opts.XName or "Shots", {Position = UDim2.fromOffset(26, 158), Size = UDim2.new(1, -32, 0, 12), TextXAlignment = Enum.TextXAlignment.Center})
	axis(tostring(maxX), {Position = UDim2.new(1, -46, 0, 158), Size = UDim2.fromOffset(40, 12), TextXAlignment = Enum.TextXAlignment.Right})

	-- the line is drawn as one crisp 1px column per pixel, with a faint fill under it
	local function surfaceFor(parent)
		local line, under = {}, {}
		local layer = frame(parent, nil, {Size = UDim2.fromScale(1, 1), ZIndex = 2})
		return function(sample)
			local w, h = math.floor(parent.AbsoluteSize.X + 0.5), math.floor(parent.AbsoluteSize.Y + 0.5)
			if w <= 1 or h <= 1 then return end
			local function yAt(px)
				local value = math.clamp(sample(px / (w - 1) * maxX), 0, maxY)
				return math.floor((1 - value / maxY) * (h - 2) + 0.5)
			end
			local first, last = math.ceil(points[1].X / maxX * (w - 1)), math.floor(points[#points].X / maxX * (w - 1))
			local previous = yAt(first)
			for px = 0, w - 1 do
				local col, fill = line[px + 1], under[px + 1]
				if not col then
					fill = frame(layer, "Accent", {BackgroundTransparency = 0.88})
					col = frame(layer, "Accent", {ZIndex = 2})
					line[px + 1], under[px + 1] = col, fill
				end
				local inside = px >= first and px <= last
				col.Visible, fill.Visible = inside, inside
				if inside then
					local y = yAt(px)
					local top, bottom = math.min(y, previous), math.max(y, previous)
					col.Position, col.Size = UDim2.fromOffset(px, top), UDim2.fromOffset(1, bottom - top + 2)
					fill.Position, fill.Size = UDim2.fromOffset(px, y), UDim2.fromOffset(1, h - y)
					previous = y
				end
			end
			for px = w + 1, #line do line[px].Visible, under[px].Visible = false, false end
		end
	end
	local drawPreview, drawGraph = surfaceFor(preview), surfaceFor(graph)

	local dots = {}
	local function describe()
		if selected and points[selected] then
			local p = points[selected]
			readout.Text = string.format("Point %d of %d   %s %g   %s %g", selected, #points, opts.XName or "Shots", p.X, opts.YName or "Recoil", p.Y)
		else
			readout.Text = "Click to add a point, right click to remove"
		end
	end
	local function drawDots()
		local w, h = graph.AbsoluteSize.X, graph.AbsoluteSize.Y
		for i = 1, math.max(#points, #dots) do
			local d = dots[i]
			if not d then
				d = frame(graph, "Accent", {ZIndex = 5})
				stroke(d, "Stroke")
				dots[i] = d
			end
			local p = points[i]
			d.Visible = p ~= nil
			if p then
				local size = if i == selected then 9 else 7
				local x = math.floor(p.X / maxX * (w - 1) + 0.5)
				local y = math.floor((1 - p.Y / maxY) * (h - 2) + 0.5)
				d.Size = UDim2.fromOffset(size, size)
				d.Position = UDim2.fromOffset(x - (size - 1) / 2, y - (size - 1) / 2)
			end
		end
		describe()
	end
	local function render()
		local sample = sampler(points, style)
		drawPreview(sample)
		drawGraph(sample)
		drawDots()
	end
	local function value() return {Style = style, Points = table.clone(points)} end
	local function changed()
		version += 1
		render()
		fire(value())
	end

	local function round(v, step) return math.floor(v / step + 0.5) * step end
	local stepX, stepY = if maxX >= 10 then 1 else 0.1, if maxY >= 10 then 1 else 0.1
	local function insert(x, y)
		if #points >= maxPoints then return nil end
		local at = #points + 1
		for i, p in ipairs(points) do
			if math.abs(p.X - x) < gap then return nil end
			if p.X > x then
				at = i
				break
			end
		end
		table.insert(points, at, Vector2.new(x, math.clamp(y, 0, maxY)))
		return at
	end
	local function remove(i)
		if not i or not points[i] or #points <= minPoints then return end
		table.remove(points, i)
		selected = nil
		changed()
	end
	-- middle of the widest gap, so the button always lands somewhere useful
	local function addPoint()
		local best, width = 1, -1
		for i = 1, #points - 1 do
			local w = points[i + 1].X - points[i].X
			if w > width then best, width = i, w end
		end
		local x = round((points[best].X + points[best + 1].X) / 2, stepX)
		local at = insert(x, round(sampler(points, style)(x), stepY))
		if at then
			selected = at
			changed()
		end
	end

	local function cursorPoint()
		return (mouse() - graph.AbsolutePosition) / graph.AbsoluteSize
	end
	local function nearest()
		local m = mouse() - graph.AbsolutePosition
		local best, distance = nil, 10
		for i, p in ipairs(points) do
			local at = Vector2.new(p.X / maxX, 1 - p.Y / maxY) * graph.AbsoluteSize
			local d = (at - m).Magnitude
			if d < distance then best, distance = i, d end
		end
		return best
	end
	local dragging
	draggable(graph, function()
		local i = dragging
		if not i or not points[i] then return end
		local p = cursorPoint()
		local lo = if i > 1 then points[i - 1].X + gap else 0
		local hi = if i < #points then points[i + 1].X - gap else maxX
		local x = math.clamp(round(p.X * maxX, stepX), lo, math.max(lo, hi))
		local y = math.clamp(round((1 - p.Y) * maxY, stepY), 0, maxY)
		if x == points[i].X and y == points[i].Y then return end
		points[i] = Vector2.new(x, y)
		changed()
	end, function()
		dragging = nearest()
		if not dragging then
			local p = cursorPoint()
			dragging = insert(math.clamp(round(p.X * maxX, stepX), 0, maxX), round((1 - p.Y) * maxY, stepY))
			if dragging then
				selected = dragging
				changed()
			end
		end
		selected = dragging or selected
		drawDots()
	end, function() dragging = nil end)
	graph.MouseButton2Click:Connect(function() remove(nearest()) end)

	local controls = container(popup.Body)
	controls:Buttons({
		{Name = "Add Point", Callback = addPoint},
		{Name = "Remove Point", Callback = function() remove(selected or #points - 1) end},
		{Name = "Reset", Callback = function()
			points, selected = table.clone(start), nil
			changed()
		end},
	})
	controls:Dropdown({Items = {"Smooth", "Linear", "Cubic", "Quad", "Quart", "Quint", "Sine", "Back", "Bounce"}, Default = style, NoSave = true,
		Callback = function(s)
			if s == style then return end
			style = s
			if fire then changed() end
		end})

	local function assign(v)
		style = v.Style or style
		if v.Points and #v.Points >= 2 then
			points = table.clone(v.Points)
			table.sort(points, function(a, b) return a.X < b.X end)
		end
		selected = nil
		changed()
	end
	option, fire = register(opts, "Curve", value, assign)
	function option:Evaluate(x) return math.clamp(sampler(points, style)(x), 0, maxY) end
	preview:GetPropertyChangedSignal("AbsoluteSize"):Connect(render)
	graph:GetPropertyChangedSignal("AbsoluteSize"):Connect(render)
	preview.MouseButton1Click:Connect(function()
		popup:Open(preview)
		task.defer(render)
	end)
	task.defer(render)
	return option
end

---------------------------------------------------------------- sections / sub tabs
function Container:SubTabs(names)
	local strip = row(self, 22)
	frame(strip, "Accent", {Size = UDim2.new(1, 0, 0, 1)})
	local marker = frame(strip, "Element", {Size = UDim2.new(1 / #names, 0, 0, 16), Position = UDim2.fromOffset(0, 2)})
	local pages, current = {}, 1
	local applies, holders = {}, {}
	for i, name in ipairs(names) do
		local page = frame(self.Frame, nil, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = i == 1, LayoutOrder = order()})
		local slide = frame(page, nil, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y})
		list(slide)
		pages[i], holders[i] = container(slide), page
		local b = button(strip, nil, {Size = UDim2.new(1 / #names, 0, 0, 16), Position = UDim2.new((i - 1) / #names, 0, 0, 2), ZIndex = 2})
		local over = false
		local text, apply = label(b, name, function()
			if current == i then return Theme.Text end
			return if over then Theme.Unselected else Theme.Inactive
		end, {TextXAlignment = Enum.TextXAlignment.Center})
		applies[i] = apply
		hover(b, function(v)
			over = v
			glide(text, "Position", UDim2.fromOffset(0, if v then -1 else 0))
			apply()
		end)
		b.MouseButton1Click:Connect(function()
			if current == i then return end
			current = i
			glide(marker, "Position", UDim2.new((i - 1) / #names, 0, 0, 2))
			for j, h in ipairs(holders) do h.Visible = i == j end
			set(pages[i].Frame, "Position", UDim2.fromOffset(40, 0))
			glide(pages[i].Frame, "Position", UDim2.new())
			for _, fn in ipairs(applies) do fn() end
		end)
	end
	local buttons = {}
	for _, child in ipairs(strip:GetChildren()) do
		if child:IsA("TextButton") then table.insert(buttons, child) end
	end
	local function layoutStrip()
		local w, n = math.floor(strip.AbsoluteSize.X + 0.5), #names
		for i, b in ipairs(buttons) do
			local x = math.floor((i - 1) * w / n)
			b.Position, b.Size = UDim2.fromOffset(x, 2), UDim2.fromOffset(math.floor(i * w / n) - x, 17)
		end
		set(marker, "Position", UDim2.fromOffset(math.floor((current - 1) * w / n), 2))
		set(marker, "Size", UDim2.fromOffset(math.floor(current * w / n) - math.floor((current - 1) * w / n), 17))
	end
	strip:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutStrip)
	return table.unpack(pages)
end

---------------------------------------------------------------- cursor
-- drawn from frames, so it needs no uploaded image or Drawing library
local function insideTriangle(x, y, a, b, c)
	local function side(p, q) return (q.X - p.X) * (y - p.Y) - (q.Y - p.Y) * (x - p.X) end
	local d1, d2, d3 = side(a, b), side(b, c), side(c, a)
	return (d1 >= 0 and d2 >= 0 and d3 >= 0) or (d1 <= 0 and d2 <= 0 and d3 <= 0)
end

local function segmentDistance(x, y, a, b)
	local dx, dy = b.X - a.X, b.Y - a.Y
	local t = math.clamp(((x - a.X) * dx + (y - a.Y) * dy) / (dx * dx + dy * dy), 0, 1)
	return math.sqrt((x - a.X - dx * t) ^ 2 + (y - a.Y - dy * t) ^ 2)
end

-- fill only — no dark outline (menu cursor is the default arrow, borderless)
local function pointer(shape)
	local a, b, c = Vector2.new(0.5, 0.5), Vector2.new(16.5, 6.5), Vector2.new(6.5, 16.5)
	for py = 0, 16 do
		local run
		local function flush()
			if not run then return end
			frame(shape, "Accent", {Position = UDim2.fromOffset(run.x, py), Size = UDim2.fromOffset(run.w, 1),
				BackgroundTransparency = 1 - run.cover / 16})
			run = nil
		end
		for px = 0, 16 do
			local fill = 0
			for sy = 0, 3 do
				for sx = 0, 3 do
					local x, y = px + (sx + 0.5) / 4, py + (sy + 0.5) / 4
					if insideTriangle(x, y, a, b, c) then fill += 1 end
				end
			end
			if fill > 0 and run and run.cover == fill and run.x + run.w == px then
				run.w += 1
			else
				flush()
				if fill > 0 then run = {x = px, w = 1, cover = fill} end
			end
		end
		flush()
	end
end

-- # outline, o fill
local CURSOR_ART = {
	text = {hot = Vector2.new(3, 7), art = {
		"### ###", "#oo#oo#", "###o###", "  #o#", "  #o#", "  #o#", "  #o#", "  #o#", "  #o#", "  #o#", "  #o#",
		"###o###", "#oo#oo#", "### ###",
	}},
	resize = {hot = Vector2.new(6, 6), art = {
		"######", "#oooo#", "#ooo#", "#oo#o#", "#o# #o#", "##   #o#", "      #o#  ##", "       #o# #o#",
		"        #o#oo#", "         #ooo#", "        #oooo#", "        ######",
	}},
}

local function buildCursor(gui)
	local holder = new("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 1), Visible = false}, gui)
	local shapes = {}
	local function shapeAt(x, y)
		return frame(holder, nil, {Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(1, 1), Visible = false})
	end
	shapes.arrow = shapeAt(0, 0)
	pointer(shapes.arrow)
	for kind, def in pairs(CURSOR_ART) do
		local shape = shapeAt(-def.hot.X, -def.hot.Y)
		for y, line in ipairs(def.art) do
			local x = 1
			while x <= #line do
				local ch = line:sub(x, x)
				local stop = x
				while line:sub(stop + 1, stop + 1) == ch do stop += 1 end
				if ch ~= " " then
					frame(shape, if ch == "#" then "Stroke" else "Accent",
						{Position = UDim2.fromOffset(x - 1, y - 1), Size = UDim2.fromOffset(stop - x + 1, 1)})
				end
				x = stop + 1
			end
		end
		shapes[kind] = shape
	end
	return holder, shapes
end

---------------------------------------------------------------- player list
local STATUS_COLORS = {
	Friendly = rgb(120, 200, 140),
	Priority = rgb(224, 192, 128),
	Enemy = rgb(216, 104, 104),
	Whitelist = rgb(110, 185, 255),
}

function Library:GetPlayerStatus(player)
	return self.PlayerStatus[player.UserId] or "Neutral"
end

function Library:SetPlayerStatus(player, status)
	self.PlayerStatus[player.UserId] = if status == "Neutral" then nil else status
	for _, fn in ipairs(self._playerViews) do fn() end
end

-- fills a tab with every player in the server, plus details for the selected one
-- opts: Callback(player or nil), Spectate = false / Teleport = false to hide those buttons,
--       Actions = {{Name = "...", Callback = function(player) end, Confirm = true}}
-- the returned option also has :AddAction(action), :Spectate(player or nil) and :Teleport(player)
local function playerList(tab, opts)
	opts = opts or {}
	local me = Players.LocalPlayer
	local left = tab:Section({Name = "Players", Side = "Left", Height = 368})
	local search = left:Textbox({Placeholder = "Search", NoSave = true, Flag = "player_search"})
	local count = left:Label("In Server", "0")
	local body = frame(left.Frame, nil, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order()})
	list(body, 1)

	local right = tab:Section({Name = "Selected", Side = "Right", Height = 368})
	local card = row(right, 56)
	local avatarBack = frame(card, "Element", {Position = UDim2.fromOffset(0, 2), Size = UDim2.fromOffset(50, 50)})
	stroke(avatarBack)
	local avatar = new("ImageLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = ""}, avatarBack)
	local title = label(card, "Nobody", "Text", {Position = UDim2.fromOffset(58, 10), Size = UDim2.new(1, -58, 0, 16),
		Font = Enum.Font.GothamBold, TextSize = Library.TitleSize, TextTruncate = Enum.TextTruncate.AtEnd})
	local handle = label(card, "Click a player to select them", "Unselected", {Position = UDim2.fromOffset(58, 28),
		Size = UDim2.new(1, -58, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd})
	local fields = {}
	for _, name in ipairs({"User Id", "Account Age", "Team", "Health", "Distance"}) do
		fields[name] = right:Label(name, "-")
	end

	local selected, rows, statusOption = nil, {}, nil
	local option, fire
	local spectated, spectateButton, refreshSpectate

	local function live()
		local p = selected
		if not p then return end
		local character = p.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		fields.Health:SetValue(if humanoid then string.format("%d / %d", humanoid.Health, humanoid.MaxHealth) else "-", true)
		local mine = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
		local theirs = character and character:FindFirstChild("HumanoidRootPart")
		fields.Distance:SetValue(if mine and theirs then string.format("%d studs", (mine.Position - theirs.Position).Magnitude) else "-", true)
		fields.Team:SetValue(if p.Team then p.Team.Name else "None", true)
	end

	local function refreshRows()
		local query = string.lower(search:Get())
		for p, r in pairs(rows) do
			r.holder.Visible = query == "" or string.find(string.lower(p.Name .. " " .. p.DisplayName), query, 1, true) ~= nil
			r.update()
		end
	end

	local function select(p)
		selected = p
		title.Text = if p then p.DisplayName else "Nobody"
		handle.Text = if p then "@" .. p.Name else "Click a player to select them"
		avatar.Image = ""
		fields["User Id"]:SetValue(if p then tostring(p.UserId) else "-")
		fields["Account Age"]:SetValue(if p then p.AccountAge .. " days" else "-")
		for _, name in ipairs({"Team", "Health", "Distance"}) do fields[name]:SetValue("-", true) end
		live()
		refreshSpectate()
		if p then
			task.spawn(function()
				local ok, image = pcall(Players.GetUserThumbnailAsync, Players, p.UserId,
					Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
				if ok and selected == p then avatar.Image = image end
			end)
			statusOption:Set(Library:GetPlayerStatus(p))
		else
			statusOption:Set("Neutral")
		end
		refreshRows()
		fire(p)
	end

	statusOption = right:Dropdown({Name = "Status", Items = {"Neutral", "Friendly", "Priority", "Enemy", "Whitelist"}, Default = "Neutral",
		NoSave = true, Flag = "player_status", Callback = function(status)
			if selected and Library:GetPlayerStatus(selected) ~= status then Library:SetPlayerStatus(selected, status) end
		end})
	local function copy(text, what)
		if not setclipboard then return Library:Notify({Text = "Clipboard is not available"}) end
		setclipboard(text)
		Library:Notify({Text = "Copied " .. what})
	end
	-- spectate: only moves the camera, and always hands it back
	local function humanoidOf(p)
		return p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	end
	function refreshSpectate()
		if not spectateButton then return end
		local text = spectateButton:FindFirstChildOfClass("TextLabel")
		text.Text = if spectated and spectated == selected then "Stop Spectating" else "Spectate"
	end
	local _savedCamType = nil
	local function spectate(p)
		if p == me then p = nil end
		if p and not humanoidOf(p) then
			Library:Notify({Text = p.DisplayName .. " has no character"})
			p = nil
		end
		local cam = workspace.CurrentCamera
		if not cam then return end
		if p then
			if not _savedCamType then _savedCamType = cam.CameraType end
			cam.CameraType = Enum.CameraType.Custom
			local subject = humanoidOf(p)
			if subject then
				cam.CameraSubject = subject
			else
				local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if hrp then cam.CameraSubject = hrp end
			end
			spectated = p
		else
			spectated = nil
			local subject = humanoidOf(me)
			if subject then cam.CameraSubject = subject end
			if _savedCamType then
				cam.CameraType = _savedCamType
				_savedCamType = nil
			else
				cam.CameraType = Enum.CameraType.Custom
			end
		end
		refreshSpectate()
	end
	local function teleport(p)
		if not p or p == me then return end
		local mine, theirs = me.Character, p.Character
		if not (mine and theirs and theirs:FindFirstChild("HumanoidRootPart")) then
			return Library:Notify({Text = "Could not teleport to " .. p.DisplayName})
		end
		mine:PivotTo(theirs:GetPivot() * CFrame.new(0, 0, 3)) -- just behind them
	end
	Library._stopSpectating = function() if spectated then spectate(nil) end end
	local builtIn = {}
	if opts.Spectate ~= false then
		table.insert(builtIn, {Name = "Spectate", Callback = function()
			if selected then spectate(if spectated == selected then nil else selected) end
		end})
	end
	if opts.Teleport ~= false then
		table.insert(builtIn, {Name = "Teleport", Callback = function() teleport(selected) end})
	end
	if #builtIn > 0 then
		local made = right:Buttons(builtIn)
		if opts.Spectate ~= false then spectateButton = made[1] end
	end
	right:Buttons({
		{Name = "Copy Name", Callback = function() if selected then copy(selected.Name, selected.Name) end end},
		{Name = "Copy Id", Callback = function() if selected then copy(tostring(selected.UserId), "user id") end end},
	})
	local function actionButton(action)
		return {Name = action.Name, Confirm = action.Confirm, Callback = function()
			if selected and action.Callback then action.Callback(selected) end
		end}
	end
	-- two per row
	local actions = opts.Actions or {}
	for i = 1, #actions, 2 do
		local pair = {actionButton(actions[i])}
		if actions[i + 1] then table.insert(pair, actionButton(actions[i + 1])) end
		right:Buttons(pair)
	end

	local function sortRows()
		local all = {}
		for p in pairs(rows) do table.insert(all, p) end
		table.sort(all, function(a, b)
			if (a == me) ~= (b == me) then return a == me end
			return string.lower(a.DisplayName) < string.lower(b.DisplayName)
		end)
		for i, p in ipairs(all) do rows[p].holder.LayoutOrder = i end
		count:SetValue(tostring(#all))
	end

	local function add(p)
		if rows[p] then return end
		local holder = button(body, "Element", {Size = UDim2.new(1, 0, 0, 20), ClipsDescendants = true})
		local over = false
		local bar = frame(holder, "Accent", {Size = UDim2.fromOffset(2, 0)})
		local name, applyName = label(holder, p.DisplayName, function()
			if selected == p then return Theme.Accent:Lerp(Theme.Text, 0.4) end
			return if over then Theme.Text else Theme.Unselected
		end, {Position = UDim2.fromOffset(7, 0), Size = UDim2.new(1, -72, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd})
		local tag, applyTag = label(holder, "", function()
			return STATUS_COLORS[Library:GetPlayerStatus(p)] or Theme.Inactive
		end, {Position = UDim2.new(1, -66, 0, 0), Size = UDim2.fromOffset(60, 20), TextXAlignment = Enum.TextXAlignment.Right})
		local function update()
			local status = Library:GetPlayerStatus(p)
			tag.Text = if p == me then "You" elseif status ~= "Neutral" then status else ""
			name.Font = if selected == p then Enum.Font.GothamBold else Library.Font
			name.TextSize = if selected == p then Library.TitleSize else Library.TextSize
			glide(bar, "Size", UDim2.fromOffset(2, if selected == p then 20 else 0))
			glide(name, "Position", UDim2.fromOffset(if selected == p or over then 10 else 7, 0))
			applyName()
			applyTag()
		end
		rows[p] = {holder = holder, update = update}
		hover(holder, function(v)
			over = v
			update()
		end)
		-- a second click on the selected player clears the selection
		holder.MouseButton1Click:Connect(function() select(if selected == p then nil else p) end)
		sortRows()
		refreshRows()
	end

	option, fire = register({Flag = opts.Flag or "selected_player", NoSave = true, Callback = opts.Callback}, "Player",
		function() return selected end, select)

	connect(Players.PlayerAdded, add)
	connect(Players.PlayerRemoving, function(p)
		if spectated == p then spectate(nil) end
		if selected == p then select(nil) end
		if rows[p] then
			rows[p].holder:Destroy()
			rows[p] = nil
			sortRows()
		end
	end)
	for _, p in ipairs(Players:GetPlayers()) do add(p) end

	table.insert(Library._playerViews, function()
		refreshRows()
		if selected then statusOption:Set(Library:GetPlayerStatus(selected)) end
	end)
	local box = left.Frame:FindFirstChildWhichIsA("TextBox", true)
	if box then box:GetPropertyChangedSignal("Text"):Connect(refreshRows) end
	local since = 0
	onFrame(function(_, dt)
		since += dt
		if since < 0.2 then return end
		since = 0
		live()
		-- follow them through respawns
		local subject = spectated and humanoidOf(spectated)
		if subject and workspace.CurrentCamera.CameraSubject ~= subject then workspace.CurrentCamera.CameraSubject = subject end
	end)
	function option:Spectate(p) spectate(p) end
	function option:Teleport(p) teleport(p) end
	function option:AddAction(action) return right:Button(actionButton(action)) end
	return option
end

---------------------------------------------------------------- window
function Library:CreateWindow(config)
	config = config or {}
	local name = config.Name or "ascent"
	if string.lower(name) == "momohax" then name = "ascent" end
	self.Name = name
	migrateConfigs()

	local gui = new("ScreenGui", {Name = HttpService:GenerateGUID(false), IgnoreGuiInset = true,
		ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999})
	local ok = pcall(function() gui.Parent = if gethui then gethui() else game:GetService("CoreGui") end)
	if not ok or not gui.Parent then gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui") end
	self.Gui = gui
	root = frame(gui, nil, {Size = UDim2.fromScale(1, 1)})

	local player = Players.LocalPlayer
	-- always the real account; there is deliberately no override
	local user = player.Name
	local uid = tostring(player.UserId)

	local view = workspace.CurrentCamera.ViewportSize
	local DESIGN_HEIGHT = 428 -- the height that Section({Height = ...}) values are written for
	local minSize, maxSize = config.MinSize or Vector2.new(480, 446), config.MaxSize or Vector2.new(780, 680)
	local function even(v) return math.floor(v / 2) * 2 end
	local function clampSize(w, h)
		-- never larger than the screen, and always even so the two columns land on whole pixels
		local mw, mh = math.min(maxSize.X, view.X - 16), math.min(maxSize.Y, view.Y - 16)
		return even(math.clamp(w, math.min(minSize.X, mw), mw)), even(math.clamp(h, math.min(minSize.Y, mh), mh))
	end
	local startSize = config.Size or Vector2.new(560, 520)
	local width, height = clampSize(startSize.X, startSize.Y)
	local main = frame(root, "Background", {Size = UDim2.fromOffset(width, height),
		Position = UDim2.fromOffset(math.floor((view.X - width) / 2), math.floor((view.Y - height) / 2)), Visible = false})
	stroke(main)
	shine(main)
	-- frees a locked first person mouse while the menu is open
	new("TextButton", {Modal = true, Text = "", BackgroundTransparency = 1, Size = UDim2.new()}, main)

	local top = button(main, nil, {Size = UDim2.new(1, 0, 0, 28)})
	makeMovable(top, main)

	-- title with wave
	local letters, x = {}, 10
	for _, code in utf8.codes(name) do
		local ch = utf8.char(code)
		local w = math.ceil(TextService:GetTextSize(ch, Library.TitleSize, Enum.Font.GothamBold, Vector2.new(100, 30)).X)
		local l = label(top, ch, "Text", {Position = UDim2.fromOffset(x, 1), Size = UDim2.fromOffset(w + 1, 26), Font = Enum.Font.GothamBold, TextSize = Library.TitleSize})
		table.insert(letters, {label = l, x = x})
		x += w
	end
	onFrame(function(t)
		if not main.Visible then return end
		for i, item in ipairs(letters) do
			local y = if Library.Effects.TitleWave then math.sin(t * Library.Effects.WaveSpeed - i * 0.7) * Library.Effects.WaveHeight else 0
			item.label.Position = UDim2.fromOffset(item.x, 1 + math.floor(y + 0.5))
			set(item.label, "TextColor3", if Library.Effects.TitleColor then waveColor(t, i) else Theme.Text)
		end
	end)

	local function hex(c)
		return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
	end
	local function slash()
		return string.format(' <font color="%s"><b>/</b></font> ', hex(Theme.Text))
	end
	local info = label(top, "", "Unselected", {Position = UDim2.fromOffset(0, 1), Size = UDim2.new(1, -10, 1, -2), TextXAlignment = Enum.TextXAlignment.Right, RichText = true})
	paint(info, "TextColor3", function()
		info.Text = string.format('<font color="%s">%s</font>%sUid %s', hex(Theme.Text), user, slash(), uid)
		return Theme.Unselected
	end)

	local tabBar = frame(main, nil, {Position = UDim2.fromOffset(8, 28), Size = UDim2.new(1, -16, 0, 20), ZIndex = 3})
	-- indicator height matches tabBar so side lines join the page border with no overhang
	local indicator = frame(tabBar, "Page", {Size = UDim2.new(0, 0, 0, 20), Visible = false})
	cap(indicator, 20, "Page")
	local pageArea = frame(main, "Page", {Position = UDim2.fromOffset(8, 48), Size = UDim2.new(1, -16, 1, -56), ClipsDescendants = false})
	stroke(pageArea)

	local window = {Main = main, Tabs = {}, Current = nil, Visible = true}

	local TAB_GAP = 2 -- tighter gap so side lines of adjacent tabs / indicator align cleanly
	-- left tabs fill from the left; right-pinned tabs (Players / Settings) always sit on the far right
	local function orderedTabs()
		local left, right = {}, {}
		for _, tab in ipairs(window.Tabs) do
			if tab.Right then table.insert(right, tab) else table.insert(left, tab) end
		end
		local ordered = {}
		for _, t in ipairs(left) do table.insert(ordered, t) end
		for _, t in ipairs(right) do table.insert(ordered, t) end
		for i, t in ipairs(ordered) do t.Index = i end
		return ordered
	end
	local function tabBounds(i, n)
		n = n or #window.Tabs
		local w = width - 16
		local x = math.floor((i - 1) * (w + TAB_GAP) / n)
		return x, math.floor(i * (w + TAB_GAP) / n) - TAB_GAP - x
	end
	local function layoutTabs()
		local ordered = orderedTabs()
		local n = #ordered
		for i, tab in ipairs(ordered) do
			local x, w = tabBounds(i, n)
			tab.Button.Position, tab.Button.Size = UDim2.fromOffset(x, 0), UDim2.new(0, w, 1, 0)
		end
		indicator.Visible = n > 0
		if window.Current then
			local x, w = tabBounds(window.Current.Index, n)
			set(indicator, "Position", UDim2.fromOffset(x, 0))
			set(indicator, "Size", UDim2.fromOffset(w, 20))
		end
	end

	-- sections with a Height share any extra room in their column
	local fixedSections = {Left = {}, Right = {}}
	local function stretch(sections)
		local n = #sections
		local extra = height - DESIGN_HEIGHT - 16 - 2 * math.max(n - 1, 0)
		for i, section in ipairs(sections) do
			local share = math.floor(i * extra / n) - math.floor((i - 1) * extra / n)
			section.box.Size = UDim2.new(1, 0, 0, math.max(60, section.base + share))
		end
	end

	function window:SetSize(w, h)
		width, height = clampSize(w, h)
		main.Size = UDim2.fromOffset(width, height)
		layoutTabs()
		for _, tab in ipairs(self.Tabs) do
			stretch(tab.Fixed.Left)
			stretch(tab.Fixed.Right)
		end
	end
	function window:GetSize() return Vector2.new(width, height) end

	function window:Select(tab)
		local old = self.Current
		if old == tab then return end
		closePopups()
		self.Current = tab
		local direction = if old and tab.Index < old.Index then -1 else 1
		-- outgoing page slides out, fades and shrinks slightly; incoming slides in
		-- from the opposite side with a fade-in and a small overshoot scale pop
		if old then
			for _, col in ipairs(old.Columns) do
				local home = col.Home
				glide(col.Frame, "Position", home + UDim2.fromOffset(-direction * 36, 0), 22)
				tween(col.Frame, {GroupTransparency = 1}, 0.14, Enum.EasingStyle.Quad)
				if col.Scale then tween(col.Scale, {Scale = 0.96}, 0.14, Enum.EasingStyle.Quad) end
			end
			task.delay(0.14, function()
				if self.Current ~= old then old.Page.Visible = false end
			end)
		end
		tab.Page.Visible = true
		for i, col in ipairs(tab.Columns) do
			local home = col.Home
			set(col.Frame, "Position", home + UDim2.fromOffset(direction * 40, 0))
			col.Frame.GroupTransparency = 1
			if col.Scale then col.Scale.Scale = 0.94 end
			glide(col.Frame, "Position", home, if i == 1 then 20 else 16)
			tween(col.Frame, {GroupTransparency = 0}, 0.22, Enum.EasingStyle.Quad)
			if col.Scale then tween(col.Scale, {Scale = 1}, 0.32, Enum.EasingStyle.Back) end
		end
		local x, w = tabBounds(tab.Index, #self.Tabs)
		glide(indicator, "Position", UDim2.fromOffset(x, 0), 18)
		glide(indicator, "Size", UDim2.fromOffset(w, 20), 18)
		for _, t in ipairs(self.Tabs) do t.Apply() end
	end

	function window:Tab(tabName, opts)
		opts = opts or {}
		local tab = {Index = #self.Tabs + 1, Columns = {}, Fixed = {Left = {}, Right = {}}, Right = opts.Right == true}
		tab.Button = button(tabBar, nil, {ZIndex = 4})
		shine(tab.Button, 5, true, function() return window.Current == tab end)
		local over = false
		local text, apply = label(tab.Button, tabName, function()
			if window.Current == tab then return Theme.Text end
			return if over then Theme.Text:Lerp(Theme.Unselected, 0.4) else Theme.Unselected
		end, {TextXAlignment = Enum.TextXAlignment.Center})
		tab.Apply = function()
			local on = window.Current == tab
			text.Font = if on then Enum.Font.GothamBold else Library.Font
			text.TextSize = if on then Library.TitleSize else Library.TextSize
			glide(text, "Position", UDim2.fromOffset(0, if over and not on then -1 else 0))
			apply()
		end
		hover(tab.Button, function(v)
			over = v
			tab.Apply()
		end)
		tab.Page = frame(pageArea, nil, {Size = UDim2.fromScale(1, 1), Visible = false})
		local columns = {}
		for i, side in ipairs({"Left", "Right"}) do
			-- 1px wider than the sections so their outlines are not clipped
			local home = UDim2.new((i - 1) / 2, if i == 1 then 7 else 3, 0, 7)
			-- CanvasGroup wrapper so the column can fade (GroupTransparency) and scale-pop as one unit
			local wrap = new("CanvasGroup", {BackgroundTransparency = 1, Position = home, Size = UDim2.new(0.5, -10, 1, -14)}, tab.Page)
			local scale = new("UIScale", {}, wrap)
			local col = new("ScrollingFrame", {BackgroundTransparency = 1, ScrollBarThickness = 0, CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y, Position = UDim2.new(), Size = UDim2.fromScale(1, 1)}, wrap)
			list(col, 8)
			pad(col, 1, 1, 1, 1)
			columns[side] = col
			tab.Columns[i] = {Frame = wrap, Home = home, Scale = scale}
		end
		table.insert(self.Tabs, tab)
		layoutTabs()
		tab.Button.MouseButton1Click:Connect(function() window:Select(tab) end)

		function tab:Section(opts)
			local fixed = opts.Height
			local box = frame(columns[opts.Side or "Left"], "Section", {Size = UDim2.new(1, 0, 0, fixed or 0), LayoutOrder = order(),
				AutomaticSize = if fixed then Enum.AutomaticSize.None else Enum.AutomaticSize.Y, ClipsDescendants = false})
			stroke(box)
			if fixed then
				local sections = tab.Fixed[opts.Side or "Left"]
				table.insert(sections, {box = box, base = fixed})
				stretch(sections)
			end
			local inner
			if fixed then
				label(box, "| " .. opts.Name, "Text", {Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 0, 26), Font = Enum.Font.GothamBold, TextSize = Library.TitleSize})
				inner = new("ScrollingFrame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 1, -27),
					CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 2}, box)
				paint(inner, "ScrollBarImageColor3", "Accent")
				list(inner)
				pad(inner, 8, 0, 8, 4)
			else
				inner = frame(box, nil, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y})
				list(inner)
				pad(inner, 8, 0, 8, 5)
				label(frame(inner, nil, {Size = UDim2.new(1, 0, 0, 26), LayoutOrder = order()}), "| " .. opts.Name, "Text", {Font = Enum.Font.GothamBold, TextSize = Library.TitleSize})
			end
			return container(inner)
		end

		function tab:PlayerList(opts) return playerList(self, opts) end

		if not self.Current then
			self:Select(tab)
			layoutTabs()
		else
			tab.Apply()
		end
		return tab
	end

	function window:SetVisible(v)
		self.Visible = v
		if not v then
			closePopups()
			Library._hoverCursor, Library._drag = nil, nil
		end
		appear(main, v, {rise = 14})
	end

	function window:AddPlayersPage(tabName, opts)
		local tab = self:Tab(tabName or "Players", {Right = true})
		return tab, tab:PlayerList(opts)
	end

	---------------- resize grip (bottom right; the top left corner stays put)
	local grip = button(main, nil, {AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.fromOffset(16, 16), ZIndex = 40})
	-- two 1px diagonals, sitting 1px inside the 8px frame
	for i = 0, 6 do
		frame(grip, "Unselected", {Position = UDim2.fromOffset(8 + i, 14 - i), Size = UDim2.fromOffset(1, 1)})
	end
	for i = 0, 2 do
		frame(grip, "Unselected", {Position = UDim2.fromOffset(12 + i, 14 - i), Size = UDim2.fromOffset(1, 1)})
	end
	do
		local resizing, ghost, offset, pending
		hover(grip, function(v) Library._hoverCursor = if v or resizing then "resize" else nil end)
		draggable(grip, function(m)
			if not resizing then return end
			local corner_ = m + offset - main.AbsolutePosition
			-- stop at the screen edges
			local view_ = root.AbsoluteSize
			local at = main.Position
			local w, h = clampSize(math.min(corner_.X, view_.X - at.X.Offset), math.min(corner_.Y, view_.Y - at.Y.Offset))
			if ghost then
				pending = Vector2.new(w, h)
				ghost.Size = UDim2.fromOffset(w, h)
			else
				window:SetSize(w, h)
			end
		end, function()
			if transitions[main] then return end
			closePopups()
			resizing, pending = true, nil
			Library._hoverCursor = "resize"
			offset = main.AbsolutePosition + Vector2.new(width, height) - mouse()
			if Library.OptimisedDragging then
				ghost = new("Frame", {BackgroundTransparency = 1, Position = main.Position, Size = main.Size, ZIndex = 90}, main.Parent)
				stroke(ghost, "Accent")
			end
		end, function()
			resizing = false
			Library._hoverCursor = nil
			if ghost then
				ghost:Destroy()
				ghost = nil
				if pending then window:SetSize(pending.X, pending.Y) end
			end
		end)
	end

	---------------- cursor
	local cursorGui = new("ScreenGui", {Name = HttpService:GenerateGUID(false), IgnoreGuiInset = true, ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 1000000}, gui.Parent)
	self.CursorGui = cursorGui
	local cursor, shapes = buildCursor(cursorGui)
	local previousIcon
	function Library._restoreCursor()
		if previousIcon ~= nil then
			UIS.MouseIconEnabled = previousIcon
			previousIcon = nil
		end
		cursor.Visible = false
	end
	local function updateCursor()
		if not (Library.CustomCursor and UIS.MouseEnabled) then return Library._restoreCursor() end
		if previousIcon == nil then previousIcon = UIS.MouseIconEnabled end
		UIS.MouseIconEnabled = false -- repeated every frame, since many games turn it back on
		local at = UIS:GetMouseLocation()
		cursor.Position = UDim2.fromOffset(math.floor(at.X), math.floor(at.Y))
		cursor.Visible = true
		for kind, shape in pairs(shapes) do shape.Visible = kind == (Library._hoverCursor or "arrow") end
	end

	---------------- watermark
	local mark = button(root, "Background", {Position = UDim2.fromOffset(12, 14), Size = UDim2.fromOffset(160, 22), Visible = false, ZIndex = 2})
	cap(mark, 22, "Background")
	shine(mark, 25)
	local markText = label(mark, "", "Unselected", {Position = UDim2.fromOffset(8, 0), RichText = true, ZIndex = 2})
	paint(markText, "TextColor3", function() return Theme.Unselected:Lerp(Theme.Text, 0.45) end)
	makeMovable(mark, mark)
	markText:GetPropertyChangedSignal("TextBounds"):Connect(function()
		glide(mark, "Size", UDim2.fromOffset(math.ceil(markText.TextBounds.X) + 16, 22))
	end)
	window.Watermark, window.WatermarkInfo = mark, {"User", "Uid", "Fps"}
	local frames, since, fps = 0, 0, 60
	onFrame(function(_, dt)
		frames, since = frames + 1, since + dt
		if since >= 0.5 then fps, frames, since = math.floor(frames / since + 0.5), 0, 0 end
		local title = {}
		if Library.Effects.TitleColor then
			local i = 0
			for _, code in utf8.codes(name) do
				i += 1
				table.insert(title, string.format('<font color="%s">%s</font>', hex(waveColor(os.clock(), i)), utf8.char(code)))
			end
		else
			table.insert(title, string.format('<font color="%s">%s</font>', hex(Theme.Text), name))
		end
		local parts = {"<b>" .. table.concat(title) .. "</b>"}
		local want = window.WatermarkInfo
		if table.find(want, "User") then table.insert(parts, user) end
		if table.find(want, "Uid") then table.insert(parts, "Uid " .. uid) end
		if table.find(want, "Fps") then table.insert(parts, "Fps: " .. fps) end
		if table.find(want, "Ping") then table.insert(parts, "Ping: " .. math.floor(player:GetNetworkPing() * 2000)) end
		if table.find(want, "Time") then table.insert(parts, os.date("%H:%M")) end
		local s = table.concat(parts, slash())
		if markText.Text ~= s then markText.Text = s end
	end)

	---------------- keybind list
	local binds = frame(root, nil, {Position = UDim2.fromOffset(12, math.floor(view.Y * 0.45)), Size = UDim2.fromOffset(120, 0),
		AutomaticSize = Enum.AutomaticSize.Y, Visible = false, ZIndex = 3})
	local head = button(binds, "Background", {Size = UDim2.fromOffset(math.ceil(textWidth("Keybinds", Library.TitleSize).X) + 18, 22), ZIndex = 2})
	cap(head, 22, "Background")
	shine(head, 25)
	label(head, "Keybinds", "Text", {Position = UDim2.fromOffset(8, 0), Font = Enum.Font.GothamBold, TextSize = Library.TitleSize, ZIndex = 2})
	local rows = frame(binds, "Background", {Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y})
	list(rows)
	pad(rows, 8, 5, 8, 5)
	stroke(rows)
	makeMovable(head, binds)
	window.KeybindList, window.OnlyEnabled = binds, false

	local widths = {}
	local function fit()
		local widest = 120
		for _, w in pairs(widths) do widest = math.max(widest, w) end
		glide(binds, "Size", UDim2.fromOffset(widest, 0))
	end

	function Library._addBindRow(bind)
		local r = frame(rows, nil, {Size = UDim2.new(1, 0, 0, 0), LayoutOrder = bind.Order or order(), ClipsDescendants = true})
		local function colour() return if bind.IsActive() then Theme.Text else Theme.Inactive end
		local n, applyN = label(r, bind.Name, colour, {Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(-20, 0)})
		local k, applyK = label(r, "", colour, {Size = UDim2.new(1, 0, 0, 14), TextXAlignment = Enum.TextXAlignment.Right})
		local last, wasShown, lastKey
		onFrame(function()
			local on = bind.IsActive()
			local visible = bind.Key ~= "None" and (on or not window.OnlyEnabled)
			if bind.Key ~= lastKey then
				lastKey = bind.Key
				k.Text = "[" .. (shortNames[bind.Key] or bind.Key:upper()) .. "]"
				widths[bind] = math.ceil(textWidth(bind.Name).X + textWidth(k.Text).X) + 32
				fit()
			end
			if visible ~= wasShown then
				wasShown = visible
				glide(r, "Size", UDim2.new(1, 0, 0, if visible then 14 else 0))
				glide(n, "Position", UDim2.fromOffset(if visible then 0 else -20, 0))
				glide(k, "Position", UDim2.fromOffset(if visible then 0 else 20, 0))
			end
			if on ~= last then
				if last ~= nil and visible then
					set(n, "Position", UDim2.fromOffset(5, 0))
					glide(n, "Position", UDim2.new(), 10)
				end
				last = on
				applyN()
				applyK()
			end
		end)
	end

	---------------- popup dialog
	function window:Popup(opts)
		closePopups()
		local dim = button(main, nil, {Size = UDim2.fromScale(1, 1), ZIndex = 50, BackgroundColor3 = rgb(0, 0, 0), BackgroundTransparency = 1})
		tween(dim, {BackgroundTransparency = 0.45})
		local box = button(dim, "Background", {Size = UDim2.fromOffset(220, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false})
		stroke(box)
		local edge = frame(box, "Accent", {Size = UDim2.new(0, 0, 0, 1), ZIndex = 5})
		tween(edge, {Size = UDim2.new(1, 0, 0, 1)}, 0.45)
		local handle = button(box, nil, {Size = UDim2.new(1, 0, 0, 20), ZIndex = 4})
		makeMovable(handle, box)
		local body = frame(box, nil, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y})
		list(body, 3)
		pad(body, 8, 8, 8, 5)
		label(frame(body, nil, {Size = UDim2.new(1, 0, 0, 14), LayoutOrder = 1}), opts.Title or "Popup", "Text", {Font = Enum.Font.GothamBold, TextSize = Library.TitleSize})
		label(body, opts.Text or "", "Unselected", {Size = UDim2.new(1, 0, 0, textWidth(opts.Text or "", nil, 204).Y + 2), TextWrapped = true, LayoutOrder = 2})
		local checked = opts.Default == true
		if opts.Toggle then
			local r = button(body, nil, {Size = UDim2.new(1, 0, 0, 15), LayoutOrder = 3})
			local tick = frame(r, nil, {Position = UDim2.fromOffset(0, 2), Size = UDim2.fromOffset(11, 11)})
			tick.BackgroundTransparency = 0
			local applyTick = paint(tick, "BackgroundColor3", function() return if checked then Theme.Accent else Theme.Element end)
			stroke(tick)
			label(r, opts.Toggle, "Text", {Position = UDim2.fromOffset(16, 0)})
			r.MouseButton1Click:Connect(function()
				checked = not checked
				applyTick()
				ripple(r)
			end)
			r.ClipsDescendants = true
		end
		local actions = container(frame(body, nil, {Size = UDim2.new(1, 0, 0, 21), LayoutOrder = 4}))
		local closing = false
		local function finish(callback, ...)
			if closing then return end
			closing = true
			tween(dim, {BackgroundTransparency = 1}, 0.24)
			appear(box, false, {done = function() dim:Destroy() end})
			if callback then task.spawn(callback, ...) end
		end
		actions:Buttons({
			{Name = "Confirm", Callback = function() finish(opts.Confirm, checked) end},
			{Name = "Cancel", Callback = function() finish(opts.Cancel) end},
		})
		appear(box, true, {home = function(size)
			return math.floor((width - size.X) / 2), math.floor((height - size.Y) / 2)
		end})
	end

	function window:Notify(opts) Library:Notify(opts) end
	function window:AddSettingsPage(tabName) return Library:_settings(self, tabName or "Settings") end

	---------------- input
	connect(UIS.InputBegan, function(input, processed)
		local key = inputName(input)
		if not key then return end
		if Library._capture then return Library._capture(key) end
		if UIS:GetFocusedTextBox() then return end
		if key == (window.MenuKey or config.MenuKey or "Insert") then return window:SetVisible(not window.Visible) end
		if processed and key:match("^MouseButton") then return end
		for _, bind in ipairs(Library._binds) do
			if bind.Key == key then bind.Press(true) end
		end
	end)
	connect(UIS.InputEnded, function(input)
		if isPress(input) and Library._drag then
			if Library._drag.stop then Library._drag.stop() end
			Library._drag = nil
		end
		local key = inputName(input)
		for _, bind in ipairs(Library._binds) do
			if bind.Key == key and bind.Mode == "Hold" then bind.Press(false) end
		end
	end)
	connect(UIS.InputChanged, function(input)
		if Library._drag and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			Library._drag.move(mouse())
		end
	end)
	connect(Run.RenderStepped, function(dt)
		local t = os.clock()
		for _, fn in ipairs(Library._frames) do fn(t, dt) end
		stepMotion(dt)
		stepTransitions(dt)
		updateCursor()
	end)

	-- spawn animation, after the caller has had a chance to build the tabs
	task.defer(function()
		appear(main, window.Visible, {rise = 16})
		appear(mark, window.WatermarkShown ~= false, {rise = -10})
		appear(binds, window.KeybindsShown ~= false)
	end)

	Library.Window = window
	return window
end

---------------------------------------------------------------- notifications
function Library:Notify(opts)
	if type(opts) == "string" then opts = {Text = opts} end
	local side = self.NotifySide
	local right, bottom = side:match("Right") ~= nil, side:match("Bottom") ~= nil
	self._stacks = self._stacks or {}
	local stack = self._stacks[side]
	if not stack then
		stack = frame(root, nil, {AnchorPoint = Vector2.new(if right then 1 else 0, if bottom then 1 else 0),
			Position = UDim2.new(if right then 1 else 0, if right then -12 else 12, if bottom then 1 else 0, if bottom then -12 else 40),
			Size = UDim2.new(0, 240, 0.85, 0), ZIndex = 200})
		local layout = list(stack, 0, false, if right then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left)
		layout.VerticalAlignment = if bottom then Enum.VerticalAlignment.Bottom else Enum.VerticalAlignment.Top
		self._stacks[side] = stack
	end
	local text = opts.Text or ""
	local body = textWidth(text, nil, 212)
	local titleW = if opts.Title then math.ceil(textWidth(opts.Title, Library.TitleSize).X * 1.15) + 6 else 0
	local w = math.ceil(math.max(body.X, titleW)) + 18
	local head = if opts.Title then 17 else 0
	local h = body.Y + head + 15
	-- the holder grows and shrinks (including the 8px gap) so the stack slides, never jumps
	local holder = frame(stack, nil, {Size = UDim2.fromOffset(w, 0), LayoutOrder = order()})
	local away = UDim2.fromOffset(if right then w + 30 else -w - 30, 0)
	local card = frame(holder, "Background", {Size = UDim2.fromOffset(w, h), Position = away})
	stroke(card)
	if opts.Title then
		label(card, opts.Title, "Text", {Position = UDim2.fromOffset(8, 7), Size = UDim2.new(1, -16, 0, 14), Font = Enum.Font.GothamBold, TextSize = Library.TitleSize})
	end
	label(card, text, "Text", {Position = UDim2.fromOffset(8, 7 + head), Size = UDim2.fromOffset(math.ceil(body.X) + 2, body.Y), TextWrapped = true})
	local bar = frame(card, "Accent", {Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 2)})
	local duration = opts.Duration or 4
	glide(holder, "Size", UDim2.fromOffset(w, h + 8), 18)
	tween(card, {Position = UDim2.new()}, 0.4, Enum.EasingStyle.Back)
	TweenService:Create(bar, TweenInfo.new(duration, Enum.EasingStyle.Linear), {Size = UDim2.new(0, 0, 0, 2)}):Play()
	task.delay(duration, function()
		if not holder.Parent then return end
		tween(card, {Position = away}, 0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		task.wait(0.3)
		glide(holder, "Size", UDim2.fromOffset(w, 0), 18)
		task.wait(0.35)
		holder:Destroy()
	end)
end

local function encode(v)
	if typeof(v) == "Color3" then return {__t = "c", r = v.R, g = v.G, b = v.B} end
	if typeof(v) == "Vector2" then return {__t = "v", x = v.X, y = v.Y} end
	if type(v) == "table" then
		local out = {}
		for k, x in pairs(v) do out[k] = encode(x) end
		return out
	end
	return v
end

local function decode(v)
	if type(v) ~= "table" then return v end
	if v.__t == "c" then return Color3.new(v.r, v.g, v.b) end
	if v.__t == "v" then return Vector2.new(v.x, v.y) end
	local out = {}
	for k, x in pairs(v) do out[k] = decode(x) end
	return out
end

local hasFiles = writefile and readfile and isfile and isfolder and makefolder and listfiles and delfile

local function path(name) return Library.Folder .. "/" .. name:gsub("[^%w%-_ ]", "") .. ".json" end

function Library:SaveConfig(name)
	if not hasFiles or not name or name == "" then return false end
	if not isfolder(self.Folder) then makefolder(self.Folder) end
	local data = {}
	for flag, option in pairs(self.Options) do
		if not option.NoSave then data[flag] = encode(option:Get()) end
	end
	writefile(path(name), HttpService:JSONEncode(data))
	return true
end

function Library:LoadConfig(name)
	if not hasFiles or not name or not isfile(path(name)) then return false end
	local ok, data = pcall(function() return HttpService:JSONDecode(readfile(path(name))) end)
	if not ok then return false end
	for flag, value in pairs(data) do
		local option = self.Options[flag]
		if option then pcall(option.Set, option, decode(value)) end
	end
	return true
end

function Library:ListConfigs()
	local out = {}
	if hasFiles and isfolder(self.Folder) then
		for _, file in ipairs(listfiles(self.Folder)) do
			local n = file:match("([^/\\]+)%.json$")
			if n then table.insert(out, n) end
		end
	end
	return out
end

---------------------------------------------------------------- built in settings page
function Library:_settings(window, tabName)
	local tab = window:Tab(tabName or "Settings", {Right = true})
	local cfg = tab:Section({Name = "Configs", Side = "Left", Height = 278})
	local picker = cfg:List({Height = 90, Items = self:ListConfigs(), NoSave = true})
	local nameBox = cfg:Textbox({Name = "Config Name", Placeholder = "Enter A Name", NoSave = true})
	local saved
	local function target()
		local typed = nameBox:Get()
		return picker:Get() or (typed ~= "" and typed) or nil
	end
	local function report(ok, what, n)
		Library:Notify({Text = if ok then what .. " Config: " .. n else "Could not " .. what:lower() .. " config"})
	end
	local function save(n)
		local ok = Library:SaveConfig(n)
		if ok then
			picker:SetItems(Library:ListConfigs())
			saved:SetValue(os.date("%d/%m/%Y"))
		end
		report(ok, "Saved", n or "")
	end
	cfg:Button({Name = "Create Config", Callback = function() save(nameBox:Get()) end})
	cfg:Buttons({
		{Name = "Save", Callback = function() save(target()) end},
		{Name = "Load", Callback = function() local n = target() report(Library:LoadConfig(n), "Loaded", n or "") end},
	})
	cfg:Buttons({
		{Name = "Delete", Confirm = true, Callback = function()
			local n = target()
			if hasFiles and n and isfile(path(n)) then
				delfile(path(n))
				picker:Set(nil)
				picker:SetItems(Library:ListConfigs())
			end
		end},
		{Name = "Refresh", Callback = function() picker:SetItems(Library:ListConfigs()) end},
		{Name = "Reset", Confirm = true, Callback = function()
			for _, option in pairs(Library.Options) do
				if not option.NoSave then pcall(option.Set, option, option.Default) end
			end
		end},
	})
	local auto = cfg:Toggle({Name = "Auto Load Config", NoSave = true, Callback = function(on)
		if not hasFiles then return end
		if not isfolder(Library.Folder) then makefolder(Library.Folder) end
		writefile(Library.Folder .. "/autoload.txt", if on then (target() or "") else "")
	end})
	saved = cfg:Label("Last Saved", "Never")

	local fx = tab:Section({Name = "Effects", Side = "Left"})
	local E = self.Effects
	local glimmer = fx:Toggle({Name = "Glimmer", Default = E.Glimmer, Callback = function(v) E.Glimmer = v end})
	local g = glimmer:Settings()
	g:Slider({Name = "Speed", Min = 5, Max = 120, Default = E.GlimmerSpeed, Callback = function(v) E.GlimmerSpeed = v end})
	g:Slider({Name = "Spacing", Min = 150, Max = 800, Default = E.GlimmerSpacing, Callback = function(v) E.GlimmerSpacing = v end})
	local wave = fx:Toggle({Name = "Title Wave", Default = E.TitleWave, Callback = function(v) E.TitleWave = v end})
	local w = wave:Settings()
	w:Slider({Name = "Speed", Min = 1, Max = 10, Default = E.WaveSpeed, Callback = function(v) E.WaveSpeed = v end})
	w:Slider({Name = "Height", Min = 1, Max = 4, Default = E.WaveHeight, Callback = function(v) E.WaveHeight = v end})

	local tint = fx:Toggle({Name = "Title Colour", Default = E.TitleColor, Callback = function(v) E.TitleColor = v end})
	tint:Color({Name = "First Colour", Flag = "title_color_a", Default = E.ColorA, Callback = function(c) E.ColorA = c end})
	tint:Color({Name = "Second Colour", Flag = "title_color_b", Default = E.ColorB, Callback = function(c) E.ColorB = c end})
	tint:Settings():Slider({Name = "Speed", Min = 0.1, Max = 3, Step = 0.1, Default = E.ColorSpeed, Callback = function(v) E.ColorSpeed = v end})

	local menu = tab:Section({Name = "Menu", Side = "Right", Height = 164})
	menu:Keybind({Name = "Menu Bind", ListName = "Menu", IsActive = function() return window.Visible end, Default = "Insert", Flag = "menu_bind", ListOrder = -1, Changed = function(v) window.MenuKey = v.Key end})
	menu:Toggle({Name = "Watermark", Default = true, Callback = function(v)
		window.WatermarkShown = v
		appear(window.Watermark, v, {rise = -10})
	end})
	menu:Dropdown({Name = "Watermark Info", Multi = true, Items = {"User", "Uid", "Fps", "Ping", "Time"}, Default = {"User", "Uid", "Fps"},
		Callback = function(v) window.WatermarkInfo = v end})
	menu:Toggle({Name = "Keybind List", Default = true, Callback = function(v)
		window.KeybindsShown = v
		appear(window.KeybindList, v)
	end})
	menu:Toggle({Name = "Only Show Enabled Keybinds", Callback = function(v) window.OnlyEnabled = v end})
	menu:Toggle({Name = "Optimised Dragging", Default = self.OptimisedDragging, Callback = function(v) Library.OptimisedDragging = v end})
	menu:Toggle({Name = "Custom Cursor", Default = self.CustomCursor, Callback = function(v) Library.CustomCursor = v end})
	menu:Dropdown({Name = "Notifications", Items = {"Top Left", "Top Right", "Bottom Left", "Bottom Right"}, Default = "Top Left",
		Callback = function(v) Library.NotifySide = v end})
	menu:Dropdown({Name = "Easing Style", Items = {"Quint", "Quad", "Sine", "Back", "Exponential", "Linear"}, Default = "Quint",
		Callback = function(v) Library.EasingStyle = v end})
	menu:Slider({Name = "Animation Time", Min = 0, Max = 0.6, Step = 0.01, Default = 0.22, Suffix = "s",
		Callback = function(v) Library.TweenTime = v end})
	menu:Slider({Name = "Drag Speed", Min = 6, Max = 40, Default = self.DragSpeed,
		Callback = function(v) Library.DragSpeed = v end})
	menu:Button({Name = "Unload", Confirm = true, Callback = function() Library:Unload() end})

	local theming = tab:Section({Name = "Theming", Side = "Right", Height = 202})
	local pickers = {}
	theming:Dropdown({Name = "Preset", Items = {"ascent", "rose", "mint", "amber"}, Default = "ascent", NoSave = true,
		Callback = function(preset)
			for key, colour in pairs(Library.Presets[preset] or {}) do
				if pickers[key] then pickers[key]:Set({Color = colour, Alpha = 1}) end
			end
		end})
	for _, item in ipairs({
		{"Accent", "Accent"}, {"Text Color", "Text"}, {"Unselected", "Unselected"}, {"Inactive", "Inactive"},
		{"Text Stroke", "Stroke"}, {"Background", "Background"}, {"Page Background", "Page"}, {"Shine", "Shine"},
		{"Section", "Section"}, {"Element", "Element"}, {"Border", "Border"},
	}) do
		local key = item[2]
		pickers[key] = theming:Color({Name = item[1], Flag = "theme_" .. key, Default = Theme[key], Callback = function(c)
			Theme[key] = c
			Library:Repaint()
		end})
	end

	-- the menu size is saved with the config
	local default = window:GetSize()
	local sizeOption = {Type = "Size", Flag = "menu_size", Default = default}
	function sizeOption:Get() return window:GetSize() end
	function sizeOption:Set(v) window:SetSize(v.X, v.Y) end
	self.Options.menu_size = sizeOption

	task.defer(function()
		if hasFiles and isfile(self.Folder .. "/autoload.txt") then
			local n = readfile(self.Folder .. "/autoload.txt")
			if n ~= "" and self:LoadConfig(n) then
				picker:Set(n)
				auto:Set(true)
			end
		end
	end)
	return tab
end

function Library:Unload()
	for _, c in ipairs(self._conns) do c:Disconnect() end
	table.clear(self._conns)
	table.clear(self._frames)
	table.clear(self._themed)
	table.clear(self._binds)
	table.clear(self._popups)
	table.clear(self.Options)
	table.clear(self.Flags)
	table.clear(motion)
	table.clear(transitions)
	table.clear(self._playerViews)
	if self._stopSpectating then self._stopSpectating() end
	self._stopSpectating = nil
	if self._restoreCursor then self._restoreCursor() end
	if self.CursorGui then self.CursorGui:Destroy() end
	self._addBindRow, self._restoreCursor, self._hoverCursor = nil, nil, nil
	self._stacks, self._drag, self._capture = nil, nil, nil
	if self.Gui then self.Gui:Destroy() end
end

return Library
