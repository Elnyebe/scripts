-- Tiny Trace v5 · compact remote recorder
print("[TinyTrace] loading v5")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")

local plr = Players.LocalPlayer
local pg = plr:WaitForChild("PlayerGui")

local old = pg:FindFirstChild("TinyTraceGui")
if old then old:Destroy() end

local unpackFn = unpack or table.unpack

local function pack(...)
	return { n = select("#", ...), ... }
end

local function upk(a, f)
	return unpackFn(a, f or 1, a.n)
end

local genv = getgenv or function() return _G end
local G = genv()
local RT = G.__TinyTraceState or {}
G.__TinyTraceState = RT

local function stopAll()
	RT.enabled = false
	RT.log = nil

	for _, c in ipairs(RT.conns or {}) do
		pcall(function() c:Disconnect() end)
	end
	RT.conns = {}

	if type(hookfunction) == "function" then
		for name, repl in pairs(RT.replacements or {}) do
			local orig = RT.originals and RT.originals[name]
			if orig then
				pcall(function() hookfunction(repl, orig) end)
			end
		end
	end

	RT.originals = {}
	RT.replacements = {}
end

stopAll()

RT.enabled = true
RT.paused = false
RT.conns = {}
RT.originals = {}
RT.replacements = {}

local logs = {}
local views = {}
local lastEmit = {}
local dirty = true
local noisy = {
	JunkyardUpdated = true,
	InventoryUpdated = true,
	MoneyUpdated = true,
	ClientDataUpdated = true,
	PlayerDataUpdated = true,
}

local function emit(cat, msg, dedupe)
	if not RT.enabled or RT.paused then return end

	dedupe = dedupe or 0
	local sig = cat .. "|" .. msg
	local now = os.clock()

	if dedupe > 0 and lastEmit[sig] and now - lastEmit[sig] < dedupe then return end
	lastEmit[sig] = now

	logs[#logs + 1] = {
		cat = cat,
		text = ("%s %-4s %s"):format(os.date("%H:%M:%S"), cat, msg),
	}

	if #logs > 1000 then table.remove(logs, 1) end
	dirty = true
end

RT.log = function(cat, msg, dedupe)
	pcall(emit, cat, msg, dedupe)
end

local function dd(inst)
	if inst and inst.Name and noisy[inst.Name] then return 1.5 end
	return 0
end

local function path(o)
	if typeof and typeof(o) == "Instance" then
		local ok, f = pcall(function() return o:GetFullName() end)
		if ok and f ~= "" then return f end
		return o.ClassName .. ":" .. o.Name
	end
	return tostring(o)
end

local function val(v, d, seen)
	d = d or 0
	seen = seen or {}

	if d > 2 then return "{...}" end
	if v == nil then return "nil" end

	local t = typeof and typeof(v) or type(v)

	if t == "Instance" then return path(v) end

	if t == "CFrame" or t == "Vector3" then
		local p = t == "CFrame" and v.Position or v
		return t .. "(" .. math.floor(p.X * 100) / 100 .. ","
			.. math.floor(p.Y * 100) / 100 .. ","
			.. math.floor(p.Z * 100) / 100 .. ")"
	end

	if type(v) == "number" then
		if v == math.floor(v) then return tostring(v) end
		return tostring(math.floor(v * 1000) / 1000)
	end

	if type(v) == "boolean" then return v and "true" or "false" end
	if type(v) == "function" then return "function" end

	if type(v) == "string" then
		local s = v
		if #s > 120 then s = s:sub(1, 117) .. "..." end
		s = s:gsub("\\", "\\\\")
		s = s:gsub('"', '\\"')
		s = s:gsub("\n", "\\n")
		return '"' .. s .. '"'
	end

	if type(v) == "table" then
		if seen[v] then return "<cycle>" end
		seen[v] = true

		local keys, n = {}, 0
		for k in pairs(v) do
			if n < 14 then n = n + 1; keys[n] = k end
		end

		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)

		local out = {}
		for i = 1, n do
			local k = keys[i]
			local ok, x = pcall(function() return v[k] end)
			out[i] = tostring(k) .. "=" .. val(ok and x or "<err>", d + 1, seen)
		end

		seen[v] = nil
		return "{" .. table.concat(out, ", ") .. "}"
	end

	return tostring(v)
end

local function fmt(a, from)
	from = from or 1
	local out = {}
	for i = from, a.n do out[#out + 1] = val(a[i]) end
	return table.concat(out, ", ")
end

-- UI

local C = {
	bg = Color3.fromRGB(18, 18, 22),
	panel = Color3.fromRGB(28, 28, 34),
	surface = Color3.fromRGB(46, 46, 56),
	hover = Color3.fromRGB(62, 62, 74),
	text = Color3.fromRGB(240, 240, 246),
	muted = Color3.fromRGB(150, 150, 164),
	accent = Color3.fromRGB(96, 126, 255),
	ok = Color3.fromRGB(92, 214, 132),
	warn = Color3.fromRGB(230, 170, 70),
	bad = Color3.fromRGB(226, 74, 74),
}

local W, H = 720, 520

local gui = Instance.new("ScreenGui")
gui.Name = "TinyTraceGui"
gui.ResetOnSpawn = false

local win = Instance.new("Frame")
win.Size = UDim2.fromOffset(W, H)
win.Position = UDim2.fromOffset(24, 40)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui
gui.Parent = pg

Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)

local grad = Instance.new("UIGradient", win)
grad.Color = ColorSequence.new(Color3.fromRGB(24, 24, 32), Color3.fromRGB(12, 12, 16))
grad.Rotation = 90

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 34)
head.BackgroundColor3 = Color3.fromRGB(32, 32, 38)
head.BorderSizePixel = 0
head.Active = true
head.Parent = win
Instance.new("UICorner", head).CornerRadius = UDim.new(0, 12)

local title = Instance.new("TextLabel")
title.Text = "TINY TRACE v5"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.fromOffset(130, 34)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "starting"
status.Position = UDim2.fromOffset(145, 0)
status.Size = UDim2.new(1, -360, 1, 0)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local function setStatus(t, col)
	status.Text = tostring(t):sub(1, 120)
	status.TextColor3 = col or C.muted
end

local function btn(text, parent, x, y, w, h, col)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = col or C.surface
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.TextSize = 10
	b.TextColor3 = C.text
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	return b
end

local pauseBtn = btn("PAUSE", head, W - 200, 6, 64, 22, C.surface)
pauseBtn.MouseButton1Click:Connect(function()
	RT.paused = not RT.paused
	pauseBtn.Text = RT.paused and "RESUME" or "PAUSE"
	pauseBtn.BackgroundColor3 = RT.paused and C.warn or C.surface
	setStatus(RT.paused and "PAUSED" or "RECORDING", RT.paused and C.warn or C.ok)
end)

btn("CLEAR", head, W - 128, 6, 52, 22, C.surface).MouseButton1Click:Connect(function()
	logs = {}
	lastEmit = {}
	for _, v in pairs(views) do v.last = nil end
	dirty = true
	setStatus("logs cleared", C.muted)
end)

btn("KILL", head, W - 68, 6, 52, 22, C.bad).MouseButton1Click:Connect(function()
	stopAll()
	gui:Destroy()
end)

local side = Instance.new("Frame")
side.Position = UDim2.fromOffset(10, 42)
side.Size = UDim2.fromOffset(100, H - 52)
side.BackgroundColor3 = C.panel
side.BorderSizePixel = 0
side.Parent = win
Instance.new("UICorner", side).CornerRadius = UDim.new(0, 8)

local tabs = {}
local tabBtns = {}
local names = { "ALL", "C>S", "S>C", "INFO" }

for i, name in ipairs(names) do
	local tab = Instance.new("Frame")
	tab.Size = UDim2.fromScale(1, 1)
	tab.BackgroundTransparency = 1
	tab.Visible = i == 1
	tab.Parent = win
	tab.Position = UDim2.fromOffset(118, 42)
	tab.Size = UDim2.fromOffset(W - 128, H - 52)
	tabs[name] = tab

	local b = btn(name, side, 8, 8 + (i - 1) * 34, 84, 26, i == 1 and C.accent or C.surface)
	tabBtns[name] = b
	b.MouseButton1Click:Connect(function()
		for k, t in pairs(tabs) do t.Visible = k == name end
		for k, x in pairs(tabBtns) do x.BackgroundColor3 = k == name and C.accent or C.surface end
	end)
end

local function clip(s)
	if setclipboard and pcall(setclipboard, s) then return true end
	if toclipboard and pcall(toclipboard, s) then return true end
	return false
end

local function makeView(tab, filter)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Position = UDim2.fromOffset(8, 8)
	scroll.Size = UDim2.new(1, -16, 1, -74)
	scroll.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.CanvasSize = UDim2.new()
	scroll.Parent = tab

	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(6, 6)
	box.Size = UDim2.new(1, -12, 0, 20)
	box.BackgroundTransparency = 1
	box.Font = Enum.Font.Code
	box.TextSize = 10
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextYAlignment = Enum.TextYAlignment.Top
	box.TextWrapped = true
	pcall(function() box.MultiLine = true end)
	pcall(function() box.ReadOnly = true end)
	box.TextColor3 = C.text
	box.Text = "(empty)"
	box.Parent = scroll

	local view = { lines = {}, last = nil, box = box, scroll = scroll }
	views[filter] = view

	btn("Copy " .. filter, tab, 8, H - 64, 104, 24, C.accent).MouseButton1Click:Connect(function()
		local ok = clip(table.concat(view.lines, "\n"))
		setStatus(ok and "copied " .. filter or "clipboard blocked", ok and C.ok or C.bad)
	end)

	for i = 1, 4 do
		local b = btn("P" .. i, tab, 120 + (i - 1) * 58, H - 64, 50, 24, C.surface)
		b.MouseButton1Click:Connect(function()
			local s = table.concat(view.lines, "\n")
			local n = 4
			local per = math.ceil(#s / n)
			local chunk = s:sub((i - 1) * per + 1, i * per)
			local ok = chunk ~= "" and clip("===== " .. filter .. " " .. i .. "/4 =====\n" .. chunk)
			b.Text = "P" .. i .. (ok and " ✓" or " ✗")
		end)
	end
end

for _, name in ipairs(names) do makeView(tabs[name], name) end

local function refresh()
	if not dirty then return end

	for filter, view in pairs(views) do
		local out = {}
		for _, e in ipairs(logs) do
			if filter == "ALL" or e.cat == filter then out[#out + 1] = e.text end
		end

		view.lines = out
		local text = #out > 0 and table.concat(out, "\n") or "(empty)"

		if view.last ~= text then
			view.last = text
			view.box.Text = text
			local h = math.max(#out * 15 + 20, 20)
			view.box.Size = UDim2.new(1, -12, 0, h)
			view.scroll.CanvasSize = UDim2.new(0, 0, 0, h + 20)
		end
	end

	dirty = false
end

-- hooks

local function hookIt(originalName, classValue, method, label)
	if type(hookfunction) ~= "function" then return false end

	local okTarget, target = pcall(function() return classValue[method] end)
	if not okTarget or not target then return false end

	local repl
	repl = function(self, ...)
		local a = pack(...)
		local orig = RT.originals[originalName]

		local res = pack(pcall(function()
			return orig(self, upk(a))
		end))

		if not res[1] then
			RT.log("ERR", path(self) .. ":" .. method .. "(" .. fmt(a) .. ") -> " .. val(res[2]), 0)
			error(res[2], 0)
		end

		RT.log(label, path(self) .. ":" .. method .. "(" .. fmt(a) .. ") -> " .. fmt(res, 2), dd(self))
		return upk(res, 2)
	end

	local okHook, orig = pcall(hookfunction, target, repl)
	if okHook and orig then
		RT.originals[originalName] = orig
		RT.replacements[originalName] = repl
		return true
	end

	RT.log("INFO", "hook failed " .. originalName .. " " .. tostring(orig), 0)
	return false
end

local okRE, RE = pcall(function() return RemoteEvent end)
local okRF, RF = pcall(function() return RemoteFunction end)

if okRE and RE then
	hookIt("FireServer", RE, "FireServer", "C>S")
	hookIt("FireClient", RE, "FireClient", "S>C")
end

if okRF and RF then
	hookIt("InvokeServer", RF, "InvokeServer", "C>S")
end

-- client events

local seenEvents = {}

local function listen(e)
	if typeof and typeof(e) == "Instance" and e:IsA("RemoteEvent") and not seenEvents[e] then
		seenEvents[e] = true

		local c = e.OnClientEvent:Connect(function(...)
			local a = pack(...)
			RT.log("S>C", path(e) .. ":OnClientEvent(" .. fmt(a) .. ")", dd(e))
		end)

		RT.conns[#RT.conns + 1] = c
	end
end

for _, e in ipairs(RS:GetDescendants()) do listen(e) end
local added = RS.DescendantAdded:Connect(listen)
RT.conns[#RT.conns + 1] = added

-- dragging

local dragging, startInput, startPos, moveConn

head.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then return end

	dragging = true
	startInput = input.Position
	startPos = win.Position

	if moveConn then moveConn:Disconnect() end
	moveConn = UIS.InputChanged:Connect(function(move)
		if not dragging then return end
		local d = move.Position - startInput
		win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
			startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end)
end)

UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

emit("INFO", "tiny trace ready")
emit("INFO", "run downloaded script now")

task.spawn(function()
	while gui.Parent do
		pcall(refresh)
		setStatus("REC  all=" .. #logs .. (RT.paused and "  PAUSED" or ""), RT.paused and C.warn or C.ok)
		task.wait(0.2)
	end
end)

gui.Parent = playerGui