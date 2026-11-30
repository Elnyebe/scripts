-- Universal Trace v4 · Safe Boot / Quiet / Pause
print("[Trace] loading v4 safe")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local oldGui = playerGui:FindFirstChild("UniversalTraceGui")
if oldGui then oldGui:Destroy() end

local PS = player:WaitForChild("PlayerScripts")
local Modules = PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")
local TypesRoot = Shared and Shared:FindFirstChild("Types")

local luaUnpack = unpack
if not luaUnpack then luaUnpack = table.unpack end

local function pack(...)
	return { n = select("#", ...), ... }
end

local function unpackPack(a, from)
	return luaUnpack(a, from or 1, a.n)
end

local function clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

local getgenvFn = getgenv or function() return _G end
local G = getgenvFn()
local S = G.__UniversalTraceState
if not S then
	S = {}
	G.__UniversalTraceState = S
end

local function shutdown()
	S.enabled = false
	S.paused = false
	S.log = nil

	if S.conns then
		for _, c in ipairs(S.conns) do
			pcall(function() c:Disconnect() end)
		end
	end
	S.conns = {}

	if S.globalRestore then
		for i = #S.globalRestore, 1, -1 do
			pcall(S.globalRestore[i])
		end
	end
	S.globalRestore = {}

	if S.moduleRestore then
		for i = #S.moduleRestore, 1, -1 do
			pcall(S.moduleRestore[i])
		end
	end
	S.moduleRestore = {}

	if S.hooks and type(hookfunction) == "function" then
		for _, h in pairs(S.hooks) do
			pcall(function()
				hookfunction(h.replacement, h.original)
			end)
		end
	end
	S.hooks = {}
	S.hooksInstalled = false
	S.moduleWrapped = {}
	S.globalWrapped = {}
end

shutdown()

S.enabled = true
S.paused = false
S.conns = S.conns or {}
S.globalRestore = S.globalRestore or {}
S.moduleRestore = S.moduleRestore or {}
S.hooks = S.hooks or {}
S.moduleWrapped = S.moduleWrapped or {}
S.globalWrapped = S.globalWrapped or {}

S.cats = S.cats or {}
S.cats.REMOTE = true
S.cats.WORLD = false
S.cats.MODULE = true
S.cats.DATA = true
S.cats.WORLD_ALL = false

local cfg = S.cats

local logs = {}
local views = {}
local lastEmit = {}
local lastDataSet = {}
local LOG_MAX = 1200
local dirty = true

local NOISY_REMOTE = {
	JunkyardUpdated = true,
	InventoryUpdated = true,
	MoneyUpdated = true,
	ClientDataUpdated = true,
	PlayerDataUpdated = true,
	TimeUpdated = true,
	Ping = true,
}

local function emit(cat, msg, dedupeOverride)
	if not cfg[cat] then return end
	if S.paused then return end

	local sig = cat .. "|" .. tostring(msg)
	local now = os.clock()
	local dedupe = dedupeOverride

	if dedupe == nil then
		dedupe = 0
		if cat == "WORLD" then dedupe = 0.05 end
		if cat == "DATA" then dedupe = 0.15 end
	end

	if dedupe > 0 and lastEmit[sig] and now - lastEmit[sig] < dedupe then return end
	lastEmit[sig] = now

	local line = ("%s %-6s %s"):format(os.date("%H:%M:%S"), cat, tostring(msg))
	logs[#logs + 1] = { cat = cat, text = line }

	if #logs > LOG_MAX then table.remove(logs, 1) end
	dirty = true
end

S.log = function(cat, msg, dedupe)
	pcall(emit, cat, msg, dedupe)
end

local function logCat(cat, msg, dedupe)
	if S.log then pcall(S.log, cat, msg, dedupe) end
end

local function clearLogs()
	logs = {}
	lastEmit = {}
	lastDataSet = {}

	for _, view in pairs(views) do
		view.last = nil
		view.lines = {}
	end

	dirty = true
end

local function remoteDedupe(inst)
	local n = inst and inst.Name or ""
	if NOISY_REMOTE[n] then return 1.5 end
	return 0
end

local function isInst(v)
	return typeof and typeof(v) == "Instance"
end

local function pathOf(o)
	if not isInst(o) then return tostring(o) end

	local ok, full = pcall(function() return o:GetFullName() end)
	if ok and type(full) == "string" and full ~= "" then
		if #full > 120 then return "..." .. full:sub(#full - 116) end
		return full
	end

	local okName, name = pcall(function() return o.Name end)
	local okClass, className = pcall(function() return o.ClassName end)
	return (okClass and className or "Instance") .. ":" .. (okName and name or "?")
end

local function num(n)
	n = tonumber(n)
	if not n then return "?" end
	if n ~= n then return "nan" end
	if n == math.huge then return "inf" end
	if n == -math.huge then return "-inf" end
	if n == math.floor(n) then return tostring(n) end
	return ("%.4g"):format(n)
end

local function fmtVal(v, depth, seen, maxDepth, maxKeys)
	depth = depth or 0
	seen = seen or {}
	maxDepth = maxDepth or 2
	maxKeys = maxKeys or 14

	if v == nil then return "nil" end

	local t = typeof and typeof(v) or type(v)

	if t == "Instance" then
		local bits = { "Inst", v.ClassName, pathOf(v) }
		local ok, cat = pcall(function() return v:GetAttribute("EngineCategory") end)
		if ok and cat then bits[#bits + 1] = "@" .. tostring(cat) end
		return table.concat(bits, ":")
	end

	if t == "CFrame" or t == "Vector3" then
		local p = (t == "CFrame") and v.Position or v
		return t .. "(" .. num(p.X) .. "," .. num(p.Y) .. "," .. num(p.Z) .. ")"
	end

	if t == "Vector2" then
		return "Vector2(" .. num(v.X) .. "," .. num(v.Y) .. ")"
	end

	if t == "Color3" then
		return ("Color3(%s,%s,%s)"):format(num(v.R), num(v.G), num(v.B))
	end

	if t == "UDim2" then
		return ("UDim2(%s,%s,%s,%s)"):format(
			num(v.X.Scale), num(v.X.Offset), num(v.Y.Scale), num(v.Y.Offset))
	end

	if t == "EnumItem" then return tostring(v) end

	if type(v) == "number" then return num(v) end
	if type(v) == "boolean" then return v and "true" or "false" end
	if type(v) == "function" then return "function" end

	if type(v) == "string" then
		local s = v
		if #s > 140 then s = s:sub(1, 137) .. "..." end
		s = s:gsub("\\", "\\\\")
		s = s:gsub('"', '\\"')
		s = s:gsub("\n", "\\n")
		s = s:gsub("\r", "\\r")
		return '"' .. s .. '"'
	end

	if type(v) == "table" then
		if depth >= maxDepth then return "{...}" end
		if seen[v] then return "<cycle>" end
		seen[v] = true

		local count = 0
		local okCount = pcall(function()
			for _ in pairs(v) do count = count + 1 end
		end)
		if not okCount then
			seen[v] = nil
			return "<table>"
		end

		local okIter, iter, state, init = pcall(pairs, v)
		if not okIter then
			seen[v] = nil
			return "<table>"
		end

		local keys = {}
		for k in iter, state, init do
			if #keys < maxKeys then keys[#keys + 1] = k end
		end

		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)

		local out = {}
		for _, k in ipairs(keys) do
			local okGet, val = pcall(function() return v[k] end)
			out[#out + 1] = fmtVal(k, depth + 1, seen, maxDepth, maxKeys)
				.. "=" .. fmtVal(okGet and val or "<get error>", depth + 1, seen, maxDepth, maxKeys)
		end

		if count > maxKeys then out[#out + 1] = "+..." .. (count - maxKeys) end

		seen[v] = nil
		return "{" .. table.concat(out, ", ") .. "}"
	end

	return tostring(v)
end

local function fmtPack(a, from, maxDepth, maxKeys)
	from = from or 1
	local out = {}
	for i = from, a.n do
		out[#out + 1] = fmtVal(a[i], 0, nil, maxDepth or 2, maxKeys or 14)
	end
	return table.concat(out, ", ")
end

local function safeGet(t, k)
	if type(t) ~= "table" then return nil end
	local ok, v = pcall(function() return t[k] end)
	if ok then return v end
	return nil
end

local function field(t, name, default)
	local v = safeGet(t, name)
	if v ~= nil then return v end
	return default
end

local function arrItems(t, max)
	max = max or 200
	local out = {}
	if type(t) ~= "table" then return out end

	local okLen, n = pcall(function() return #t end)
	if not okLen or type(n) ~= "number" then n = 0 end

	local limit = math.min(math.max(n, 0), max)
	for i = 1, limit do
		local ok, v = pcall(function() return t[i] end)
		if ok and v ~= nil then out[#out + 1] = v end
	end

	for i = limit + 1, math.min(limit + 8, max) do
		local ok, v = pcall(function() return t[i] end)
		if ok and v ~= nil then out[#out + 1] = v else break end
	end

	return out
end

local function reqPath(parent, ...)
	local cur = parent
	for _, name in ipairs({ ... }) do
		if not cur then return nil end

		if isInst(cur) then
			cur = cur:FindFirstChild(name)
		elseif type(cur) == "table" then
			cur = safeGet(cur, name)
		else
			return nil
		end
	end

	if isInst(cur) then
		local ok, m = pcall(require, cur)
		if ok then return m end
	end

	return cur
end

local ClientData = reqPath(Modules, "ClientData")

-- ================= UI =================

local C = {
	bg = Color3.fromRGB(18, 18, 22),
	header = Color3.fromRGB(30, 30, 36),
	panel = Color3.fromRGB(26, 26, 32),
	surface = Color3.fromRGB(44, 44, 54),
	hover = Color3.fromRGB(60, 60, 72),
	text = Color3.fromRGB(238, 238, 244),
	muted = Color3.fromRGB(148, 148, 162),
	accent = Color3.fromRGB(96, 126, 255),
	ok = Color3.fromRGB(92, 214, 132),
	bad = Color3.fromRGB(226, 74, 74),
	warn = Color3.fromRGB(230, 170, 70),
	line = Color3.fromRGB(64, 64, 78),
}

local W, H, SIDEBAR = 760, 560, 112

local gui = Instance.new("ScreenGui")
gui.Name = "UniversalTraceGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 24, 0, 42)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui

-- parent early so the GUI shows even if a later hook/module section errors
gui.Parent = playerGui

Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)

local grad = Instance.new("UIGradient", win)
grad.Color = ColorSequence.new(Color3.fromRGB(24, 24, 32), Color3.fromRGB(12, 12, 16))
grad.Rotation = 90

local stroke = Instance.new("UIStroke", win)
stroke.Color = C.line
stroke.Thickness = 1
stroke.Transparency = 0.3

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 34)
head.BackgroundColor3 = C.header
head.BorderSizePixel = 0
head.Active = true
head.Parent = win
Instance.new("UICorner", head).CornerRadius = UDim.new(0, 12)

local headCover = Instance.new("Frame")
headCover.Position = UDim2.new(0, 0, 1, -12)
headCover.Size = UDim2.new(1, 0, 0, 12)
headCover.BackgroundColor3 = C.header
headCover.BorderSizePixel = 0
headCover.Parent = head

local title = Instance.new("TextLabel")
title.Text = "UNIVERSAL TRACE v4"
title.Position = UDim2.fromOffset(14, 0)
title.Size = UDim2.fromOffset(150, 34)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local statusLabel = Instance.new("TextLabel")
statusLabel.Text = "starting"
statusLabel.Position = UDim2.fromOffset(170, 0)
statusLabel.Size = UDim2.new(1, -400, 1, 0)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 10
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusLabel.TextColor3 = C.muted
statusLabel.Parent = head

local function setStatus(t, color)
	statusLabel.Text = tostring(t):sub(1, 150)
	statusLabel.TextColor3 = color or C.muted
end

local function button(text, parent, x, y, w, h, color)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h or 26)
	b.BackgroundColor3 = color or C.surface
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.TextSize = 10
	b.TextColor3 = C.text
	b.TextWrapped = true
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)

	b.MouseEnter:Connect(function()
		if b.Parent then b.BackgroundColor3 = C.hover end
	end)
	b.MouseLeave:Connect(function()
		if b.Parent then b.BackgroundColor3 = color or C.surface end
	end)

	return b
end

local function safe(name, fn)
	local ok, err = pcall(fn)
	if not ok then
		local msg = "INIT ERR " .. name .. ": " .. tostring(err)
		emit("DATA", msg)
		setStatus(msg, C.bad)
	end
	return ok
end

local pauseBtn = button("PAUSE", head, W - 180, 6, 62, 22, Color3.fromRGB(80, 80, 96))
pauseBtn.MouseButton1Click:Connect(function()
	S.paused = not S.paused
	pauseBtn.Text = S.paused and "RESUME" or "PAUSE"
	pauseBtn.BackgroundColor3 = S.paused and Color3.fromRGB(140, 90, 40) or Color3.fromRGB(80, 80, 96)
	setStatus(S.paused and "PAUSED · no new logs" or "RECORDING", S.paused and C.warn or C.ok)
end)

local clearBtn = button("CLEAR", head, W - 112, 6, 44, 22, C.surface)
clearBtn.MouseButton1Click:Connect(function()
	clearLogs()
	setStatus("logs cleared", C.muted)
end)

local killBtn = button("KILL", head, W - 64, 6, 52, 22, Color3.fromRGB(130, 38, 38))
killBtn.MouseButton1Click:Connect(function()
	shutdown()
	pcall(function() gui.Parent = nil end)
	gui:Destroy()
end)

local sidebar = Instance.new("Frame")
sidebar.Position = UDim2.fromOffset(10, 42)
sidebar.Size = UDim2.fromOffset(SIDEBAR, H - 52)
sidebar.BackgroundColor3 = C.panel
sidebar.BorderSizePixel = 0
sidebar.Parent = win
Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 8)

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(10 + SIDEBAR + 8, 42)
content.Size = UDim2.fromOffset(W - SIDEBAR - 28, H - 52)
content.BackgroundColor3 = C.panel
content.BorderSizePixel = 0
content.Parent = win
Instance.new("UICorner", content).CornerRadius = UDim.new(0, 8)

local tabNames = { "ALL", "REMOTE", "MODULE", "DATA", "WORLD", "TOOLS" }
local tabs, tabButtons = {}, {}

for i, name in ipairs(tabNames) do
	local t = Instance.new("Frame")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Visible = (i == 1)
	t.Parent = content
	tabs[name] = t

	local b = button(name, sidebar, 8, 8 + (i - 1) * 32, SIDEBAR - 16, 26,
		i == 1 and C.accent or C.surface)
	tabButtons[name] = b

	b.MouseButton1Click:Connect(function()
		for k, tab in pairs(tabs) do
			tab.Visible = (k == name)
			tabButtons[k].BackgroundColor3 = (k == name) and C.accent or C.surface
		end
	end)
end

local function clip(text)
	if type(setclipboard) == "function" and pcall(setclipboard, text) then return true end
	if type(toclipboard) == "function" and pcall(toclipboard, text) then return true end
	return false
end

local function makeLogView(tab, filter)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Position = UDim2.fromOffset(10, 10)
	scroll.Size = UDim2.new(1, -20, 1, -88)
	scroll.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.CanvasSize = UDim2.new()
	scroll.Parent = tab
	Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 8)

	local textBox = Instance.new("TextBox")
	textBox.Position = UDim2.fromOffset(8, 6)
	textBox.Size = UDim2.new(1, -16, 0, 20)
	textBox.BackgroundTransparency = 1
	textBox.Font = Enum.Font.Code
	textBox.TextSize = 10
	textBox.TextXAlignment = Enum.TextXAlignment.Left
	textBox.TextYAlignment = Enum.TextYAlignment.Top
	textBox.TextWrapped = true
	pcall(function() textBox.MultiLine = true end)
	pcall(function() textBox.ReadOnly = true end)
	pcall(function() textBox.ClearTextOnFocus = false end)
	textBox.TextColor3 = C.text
	textBox.Text = "(empty)"
	textBox.Parent = scroll

	local view = {
		filter = filter,
		scroll = scroll,
		label = textBox,
		last = nil,
		lines = {},
	}
	views[filter] = view

	local copyAll = button("Copy " .. filter, tab, 10, H - 76, 112, 26, C.accent)
	copyAll.MouseButton1Click:Connect(function()
		local done = clip(table.concat(view.lines, "\n"))
		copyAll.Text = done and "Copied" or "Blocked"
		task.delay(1.3, function()
			if copyAll.Parent then copyAll.Text = "Copy " .. filter end
		end)
	end)

	for i = 1, 4 do
		local b = button("P" .. i, tab, 130 + (i - 1) * 62, H - 76, 56, 26, C.surface)
		b.MouseButton1Click:Connect(function()
			local text = table.concat(view.lines, "\n")
			local n = clamp(math.ceil(#text / 3000), 1, 4)
			local per = math.ceil(#text / n)

			if #text == 0 then
				b.Text = "P" .. i .. " ✗"
			else
				local chunk = text:sub((i - 1) * per + 1, i * per)
				local ok = chunk ~= "" and clip(("===== %s PART %d/%d =====\n"):format(filter, i, n) .. chunk)
				b.Text = "P" .. i .. (ok and " ✓" or " ✗")
			end

			task.delay(1.2, function()
				if b.Parent then b.Text = "P" .. i end
			end)
		end)
	end

	return view
end

for _, name in ipairs({ "ALL", "REMOTE", "MODULE", "DATA", "WORLD" }) do
	makeLogView(tabs[name], name)
end

local toolTab = tabs["TOOLS"]

local function toggleButton(name, key, x, y)
	local b = button(name .. ": " .. (cfg[key] and "ON" or "OFF"), toolTab, x, y, 150, 28,
		cfg[key] and Color3.fromRGB(50, 110, 70) or C.surface)

	b.MouseButton1Click:Connect(function()
		cfg[key] = not cfg[key]
		b.Text = name .. ": " .. (cfg[key] and "ON" or "OFF")
		b.BackgroundColor3 = cfg[key] and Color3.fromRGB(50, 110, 70) or C.surface
	end)
end

toggleButton("REMOTE", "REMOTE", 12, 12)
toggleButton("WORLD", "WORLD", 170, 12)
toggleButton("MODULE", "MODULE", 328, 12)
toggleButton("DATA", "DATA", 486, 12)
toggleButton("WORLD ALL", "WORLD_ALL", 12, 48)

local function focusLines()
	local out = {}
	for _, e in ipairs(logs) do
		if e.cat ~= "WORLD" then out[#out + 1] = e.text end
	end
	return out
end

button("Copy FOCUS", toolTab, 170, 48, 140, 28, C.accent).MouseButton1Click:Connect(function()
	local text = table.concat(focusLines(), "\n")
	local done = clip(text)
	setStatus(done and "FOCUS copied" or "clipboard blocked", done and C.ok or C.bad)
end)

local function dump(name, value)
	emit("DATA", "DUMP " .. name .. " = " .. fmtVal(value, 0, nil, 6, 250))
end

button("Dump PartStoreCatalog", toolTab, 12, 96, 170, 28, C.surface).MouseButton1Click:Connect(function()
	dump("PartStoreCatalog", reqPath(Modules, "PartStoreCatalog"))
end)

button("Dump PartVariants", toolTab, 190, 96, 150, 28, C.surface).MouseButton1Click:Connect(function()
	dump("PartVariants", reqPath(Shared, "Directory", "PartVariants"))
end)

button("Dump StockEngineParts", toolTab, 348, 96, 170, 28, C.surface).MouseButton1Click:Connect(function()
	dump("StockEngineParts", reqPath(Shared, "Directory", "StockEngineParts"))
end)

button("Dump Types.Directory", toolTab, 526, 96, 170, 28, C.surface).MouseButton1Click:Connect(function()
	dump("Types.Directory", reqPath(TypesRoot, "Directory"))
end)

button("Dump ShopMachines", toolTab, 12, 132, 170, 28, C.surface).MouseButton1Click:Connect(function()
	dump("ShopMachines", reqPath(Shared, "ShopMachines"))
end)

button("Dump CarPartCmds", toolTab, 190, 132, 150, 28, C.surface).MouseButton1Click:Connect(function()
	dump("CarPartCmds", reqPath(Modules, "CarPartCmds"))
end)

button("Dump ClientData", toolTab, 348, 132, 170, 28, C.surface).MouseButton1Click:Connect(function()
	local d
	if ClientData and type(ClientData.Get) == "function" then
		pcall(function() d = ClientData.Get(true) end)
	end
	dump("ClientData", d)
end)

local toolsInfo = Instance.new("TextLabel")
toolsInfo.Text = "Quiet mode: WORLD is OFF by default.\nCopy FOCUS = REMOTE + MODULE + DATA only.\nPAUSE stops new logs. KILL restores hooks."
toolsInfo.Position = UDim2.fromOffset(12, 182)
toolsInfo.Size = UDim2.fromOffset(W - SIDEBAR - 50, 80)
toolsInfo.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
toolsInfo.BorderSizePixel = 0
toolsInfo.Font = Enum.Font.Code
toolsInfo.TextSize = 11
toolsInfo.TextXAlignment = Enum.TextXAlignment.Left
toolsInfo.TextYAlignment = Enum.TextYAlignment.Top
toolsInfo.TextWrapped = true
toolsInfo.TextColor3 = C.muted
toolsInfo.Parent = toolTab
Instance.new("UICorner", toolsInfo).CornerRadius = UDim.new(0, 8)

local function refreshViews()
	if not dirty then return end

	for filter, view in pairs(views) do
		local out = {}
		for _, entry in ipairs(logs) do
			if filter == "ALL" or entry.cat == filter then
				out[#out + 1] = entry.text
			end
		end

		view.lines = out

		local text = #out > 0 and table.concat(out, "\n") or "(empty)"
		if view.last ~= text then
			view.last = text
			view.label.Text = text

			local h = math.max(#out * 16 + 20, 20)
			view.label.Size = UDim2.new(1, -16, 0, h)
			view.scroll.CanvasSize = UDim2.new(0, 0, 0, h + 20)
		end
	end

	dirty = false
end

-- ================= module wrapping =================

local MODULE_LOG_WORDS = {
	"buy", "order", "preview", "withdraw", "store", "pickup",
	"install", "detach", "repair", "complete", "accept",
	"travel", "dock", "undock", "getmissing", "getengineid",
	"categoryof", "getdirectoryentry", "findbyfactor", "dockpivot",
	"findpart", "findsku", "getsku", "resolve", "match",
}

local MODULE_RET_WORDS = {
	"buy", "order", "preview", "withdraw", "install", "detach",
	"repair", "complete", "accept", "travel", "dock", "getmissing",
	"getengineid", "findpart", "findsku", "resolve", "match",
}

local function hasWord(s, words)
	s = tostring(s):lower()
	for _, w in ipairs(words) do
		if s:find(w, 1, true) then return true end
	end
	return false
end

local function wrapModuleTable(t, label, depth, seen)
	if depth > 4 or type(t) ~= "table" then return end
	if seen[t] or S.moduleWrapped[t] then return end

	seen[t] = true
	S.moduleWrapped[t] = true

	local okCount = pcall(function()
		for _ in pairs(t) do end
	end)
	if not okCount then return end

	for k, v in pairs(t) do
		if type(k) == "string" and type(v) == "function" then
			local orig = v
			local key = label .. "." .. k
			local shouldLog = hasWord(key, MODULE_LOG_WORDS)
			local shouldRet = hasWord(key, MODULE_RET_WORDS)

			local replacement
			replacement = function(...)
				local a = pack(...)

				local res = pack(pcall(function()
					return orig(unpackPack(a))
				end))

				if not res[1] then
					logCat("MODULE", "ERR " .. key .. "(" .. fmtPack(a) .. ") -> "
						.. fmtVal(res[2], 0, nil, 2, 14))
					error(res[2], 0)
				end

				if shouldLog then
					local tail = shouldRet and (" -> " .. fmtPack(res, 2)) or ""
					logCat("MODULE", key .. "(" .. fmtPack(a) .. ")" .. tail)
				end

				return unpackPack(res, 2)
			end

			if pcall(function() t[k] = replacement end) then
				S.moduleRestore[#S.moduleRestore + 1] = function()
					t[k] = orig
				end
			end
		elseif type(k) == "string" and type(v) == "table" then
			wrapModuleTable(v, label .. "." .. k, depth + 1, seen)
		end
	end
end

local wrapTargets = {
	{ "CarPartCmds", function() return reqPath(Modules, "CarPartCmds") end },
	{ "PartStoreCatalog", function() return reqPath(Modules, "PartStoreCatalog") end },
	{ "CarAssembly", function() return reqPath(Shared, "CarAssembly") end },
	{ "PartCondition", function() return reqPath(Shared, "PartCondition") end },
	{ "ShopMachines", function() return reqPath(Shared, "ShopMachines") end },
	{ "Shared.Directory", function() return reqPath(Shared, "Directory") end },
	{ "Types.Directory", function() return reqPath(TypesRoot, "Directory") end },
}

safe("module wraps", function()
	for _, target in ipairs(wrapTargets) do
		local ok, m = pcall(target[2])
		if ok and type(m) == "table" then
			wrapModuleTable(m, target[1], 0, {})
		end
	end
end)

-- ================= remote hooks =================

local function installHooks()
	if S.hooksInstalled then return end
	S.hooksInstalled = true

	local function doHook(label, target, replacement)
		if type(hookfunction) ~= "function" then return nil end

		local ok, original = pcall(hookfunction, target, replacement)
		if ok and original then
			S.hooks[label] = { replacement = replacement, original = original }
			return original
		end

		logCat("DATA", "hook failed " .. label .. " " .. tostring(original))
		return nil
	end

	local okRE, reClass = pcall(function() return RemoteEvent end)
	if okRE and reClass then
		local okTarget, fireTarget = pcall(function() return reClass.FireServer end)
		if okTarget and fireTarget then
			local oldFire
			local replacement
			replacement = function(self, ...)
				local a = pack(...)
				local dd = remoteDedupe(self)

				local res = pack(pcall(function()
					return oldFire(self, unpackPack(a))
				end))

				if not res[1] then
					logCat("REMOTE", "ERR " .. pathOf(self) .. ":FireServer(" .. fmtPack(a) .. ") -> "
						.. fmtVal(res[2], 0, nil, 2, 14), 0)
					error(res[2], 0)
				end

				logCat("REMOTE", "C>S " .. pathOf(self) .. ":FireServer(" .. fmtPack(a) .. ") -> "
					.. fmtPack(res, 2), dd)
				return unpackPack(res, 2)
			end
			oldFire = doHook("RemoteEvent.FireServer", fireTarget, replacement)
		end

		local okTarget2, fireClientTarget = pcall(function() return reClass.FireClient end)
		if okTarget2 and fireClientTarget then
			local oldFireClient
			local replacement2
			replacement2 = function(self, ...)
				local a = pack(...)
				local dd = remoteDedupe(self)

				local res = pack(pcall(function()
					return oldFireClient(self, unpackPack(a))
				end))

				if not res[1] then
					logCat("REMOTE", "ERR " .. pathOf(self) .. ":FireClient(" .. fmtPack(a) .. ") -> "
						.. fmtVal(res[2], 0, nil, 2, 14), 0)
					error(res[2], 0)
				end

				logCat("REMOTE", "S>C " .. pathOf(self) .. ":FireClient(" .. fmtPack(a) .. ") -> "
					.. fmtPack(res, 2), dd)
				return unpackPack(res, 2)
			end
			oldFireClient = doHook("RemoteEvent.FireClient", fireClientTarget, replacement2)
		end
	end

	local okRF, rfClass = pcall(function() return RemoteFunction end)
	if okRF and rfClass then
		local okTarget, invokeTarget = pcall(function() return rfClass.InvokeServer end)
		if okTarget and invokeTarget then
			local oldInvoke
			local replacement
			replacement = function(self, ...)
				local a = pack(...)
				local dd = remoteDedupe(self)

				local res = pack(pcall(function()
					return oldInvoke(self, unpackPack(a))
				end))

				if not res[1] then
					logCat("REMOTE", "ERR " .. pathOf(self) .. ":InvokeServer(" .. fmtPack(a) .. ") -> "
						.. fmtVal(res[2], 0, nil, 2, 14), 0)
					error(res[2], 0)
				end

				logCat("REMOTE", "C>S " .. pathOf(self) .. ":InvokeServer(" .. fmtPack(a) .. ") -> "
					.. fmtPack(res, 2), dd)
				return unpackPack(res, 2)
			end
			oldInvoke = doHook("RemoteFunction.InvokeServer", invokeTarget, replacement)
		end
	end

	local okBE, be = pcall(function() return Instance.new("BindableEvent") end)
	if okBE and be then
		local oldFire
		local replacement
		replacement = function(self, ...)
			local a = pack(...)
			logCat("REMOTE", "BIND Fire(" .. fmtPack(a) .. ")", 0)
			return oldFire(self, unpackPack(a))
		end
		oldFire = doHook("BindableEvent.Fire", be.Fire, replacement)
		be:Destroy()
	end

	local okBF, bf = pcall(function() return Instance.new("BindableFunction") end)
	if okBF and bf then
		local oldInvoke
		local replacement
		replacement = function(self, ...)
			local a = pack(...)
			logCat("REMOTE", "BIND Invoke(" .. fmtPack(a) .. ")", 0)
			return oldInvoke(self, unpackPack(a))
		end
		oldInvoke = doHook("BindableFunction.Invoke", bf.Invoke, replacement)
		bf:Destroy()
	end
end

local function wrapGlobal(name)
	if S.globalWrapped[name] then return end

	local orig = rawget(G, name)
	if type(orig) ~= "function" then return end

	local replacement = function(...)
		local a = pack(...)
		logCat("REMOTE", name .. "(" .. fmtPack(a) .. ")", 0)
		return orig(unpackPack(a))
	end

	if pcall(function() G[name] = replacement end) then
		S.globalWrapped[name] = true
		S.globalRestore[#S.globalRestore + 1] = function()
			G[name] = orig
		end
	end
end

safe("hooks", function()
	wrapGlobal("firetouchinterest")
	wrapGlobal("fireproximityprompt")
	wrapGlobal("fireclickdetector")
	installHooks()
end)

-- ================= client event listeners + world watchers =================

local listenedEvents = setmetatable({}, { __mode = "k" })
local watchedObj = setmetatable({}, { __mode = "k" })
local propConn = setmetatable({}, { __mode = "k" })
local attrConn = setmetatable({}, { __mode = "k" })
local watchedList = {}
local watchCount = 0
local WATCH_LIMIT = 1200

local function isSelf(o)
	return isInst(o) and gui and o:IsDescendantOf(gui)
end

local function listenEvent(e)
	if not isInst(e) or listenedEvents[e] then return end
	if not e:IsA("RemoteEvent") then return end

	local ok, c = pcall(function()
		return e.OnClientEvent:Connect(function(...)
			local a = pack(...)
			logCat("REMOTE", "S>C " .. pathOf(e) .. ":OnClientEvent(" .. fmtPack(a) .. ")",
				remoteDedupe(e))
		end)
	end)

	if ok and c then
		listenedEvents[e] = true
		S.conns[#S.conns + 1] = c
	end
end

local function addWatchedConn(inst, key, c)
	if not c then return end
	if not propConn[inst] then propConn[inst] = {} end
	propConn[inst][key] = c
	S.conns[#S.conns + 1] = c
end

local function addWatchedAttrConn(inst, attr, c)
	if not c then return end
	if not attrConn[inst] then attrConn[inst] = {} end
	attrConn[inst][attr] = c
	S.conns[#S.conns + 1] = c
end

local function attachAttr(inst, attr)
	if not inst or not attr or isSelf(inst) then return end
	if attrConn[inst] and attrConn[inst][attr] then return end

	local c = inst:GetAttributeChangedSignal(attr):Connect(function()
		local ok, v = pcall(function() return inst:GetAttribute(attr) end)
		logCat("WORLD", "ATTR " .. pathOf(inst) .. "[" .. tostring(attr) .. "] = "
			.. fmtVal(ok and v or "<error>", 0, nil, 2, 14))
	end)

	addWatchedAttrConn(inst, attr, c)
end

local function addProp(list, p)
	for _, x in ipairs(list) do
		if x == p then return end
	end
	list[#list + 1] = p
end

local function watchObject(inst)
	if not cfg.WORLD then return end
	if not isInst(inst) or isSelf(inst) then return end
	if watchedObj[inst] or watchCount >= WATCH_LIMIT then return end

	watchedObj[inst] = true
	watchCount = watchCount + 1
	watchedList[#watchedList + 1] = inst

	if inst:IsA("RemoteEvent") then listenEvent(inst) end

	local props = { "Name", "Parent" }

	if inst:IsA("BasePart") then
		addProp(props, "CFrame")
		addProp(props, "Position")
		addProp(props, "Anchored")
		addProp(props, "CanCollide")
		addProp(props, "Transparency")
	end

	if inst:IsA("Model") then addProp(props, "PrimaryPart") end

	if inst:IsA("GuiObject") then
		addProp(props, "Visible")
		addProp(props, "Position")
		addProp(props, "Size")
	end

	if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		addProp(props, "Text")
	end

	if inst.ClassName:find("Value$") then addProp(props, "Value") end

	for _, p in ipairs(props) do
		local already = propConn[inst] and propConn[inst][p]
		if not already then
			local ok, c = pcall(function()
				return inst:GetPropertyChangedSignal(p):Connect(function()
					local okGet, v = pcall(function() return inst[p] end)
					logCat("WORLD", "PROP " .. pathOf(inst) .. "." .. p .. " = "
						.. fmtVal(okGet and v or "<error>", 0, nil, 2, 14))
				end)
			end)

			if ok then addWatchedConn(inst, p, c) end
		end
	end

	local okAttrs, attrs = pcall(function() return inst:GetAttributes() end)
	if okAttrs and type(attrs) == "table" then
		for attr in pairs(attrs) do attachAttr(inst, attr) end
	end
end

local KEY_WORDS = {
	"part", "engine", "car", "job", "machine", "loose", "debris", "delivery",
	"repair", "rust", "wear", "charge", "battery", "inventory", "customer",
	"store", "block", "wiring", "manifold", "cover", "radiator",
	"transmission", "ecu", "intercooler", "prompt",
}

local function isInteresting(inst)
	if not isInst(inst) or isSelf(inst) then return false end

	local okName, name = pcall(function() return inst.Name:lower() end)
	if okName then
		for _, k in ipairs(KEY_WORDS) do
			if name:find(k, 1, true) then return true end
		end
	end

	if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") then return true end

	local okAttrs, attrs = pcall(function() return inst:GetAttributes() end)
	if okAttrs and type(attrs) == "table" and next(attrs) then return true end

	local full = pathOf(inst)
	if full:find("__PLAYERCARS", 1, true) then return true end
	if full:find("__DEBRIS", 1, true) then return true end
	if full:find("Remotes", 1, true) then return true end

	return false
end

local roots = { WS, RS, player }

safe("watchers", function()
	for _, root in ipairs(roots) do
		if root then
			watchObject(root)

			local addedConn = root.DescendantAdded:Connect(function(inst)
				if isSelf(inst) then return end
				listenEvent(inst)

				if cfg.WORLD and (cfg.WORLD_ALL or isInteresting(inst)) then
					logCat("WORLD", "+ " .. pathOf(inst) .. " [" .. inst.ClassName .. "]")
				end

				if cfg.WORLD and (cfg.WORLD_ALL or isInteresting(inst)) then
					watchObject(inst)
				end
			end)

			local removingConn = root.DescendantRemoving:Connect(function(inst)
				if isSelf(inst) then return end
				if cfg.WORLD and (cfg.WORLD_ALL or isInteresting(inst)) then
					logCat("WORLD", "- " .. pathOf(inst) .. " [" .. inst.ClassName .. "]")
				end
			end)

			S.conns[#S.conns + 1] = addedConn
			S.conns[#S.conns + 1] = removingConn

			for _, d in ipairs(root:GetDescendants()) do
				listenEvent(d)
				if cfg.WORLD and isInteresting(d) then watchObject(d) end
			end
		end
	end
end)

-- ================= data diff =================

local function normCat(v)
	if type(v) == "string" then return v end
	if type(v) == "table" then
		return field(v, "Name", nil) or field(v, "Category", nil) or field(v, "Class", nil)
	end
	return nil
end

local function dataSnapshot()
	local d
	if ClientData and type(ClientData.Get) == "function" then
		pcall(function() d = ClientData.Get(true) end)
	end

	if type(d) ~= "table" then return { "no ClientData" } end

	local cj = field(d, "CustomerJobs", nil)
	local out = {}

	out[#out + 1] = "completed=" .. tostring(field(cj, "CompletedCount", "?"))

	local offers = arrItems(field(cj, "Offers", nil), 24)
	out[#out + 1] = "offers=" .. #offers

	for i, o in ipairs(offers) do
		if i <= 3 then
			out[#out + 1] = ("offer%d=%s/$%s"):format(
				i,
				tostring(field(o, "Id", "?")):sub(1, 8),
				tostring(field(o, "Payment", "?")))
		end
	end

	local active = arrItems(field(cj, "ActiveJobs", nil), 8)
	out[#out + 1] = "active=" .. #active

	for _, j in ipairs(active) do
		local v = field(j, "Vehicle", nil)
		out[#out + 1] = ("job=%s/%s/$%s"):format(
			tostring(field(j, "Id", "?")):sub(1, 8),
			tostring(type(v) == "table" and (field(v, "Id", nil) or field(v, "DisplayName", nil)) or "?"),
			tostring(field(j, "Payment", "?")))

		for _, t in ipairs(arrItems(field(j, "Tasks", nil), 32)) do
			out[#out + 1] = ("task=%s:%s:%s"):format(
				tostring(field(t, "Type", "?")),
				tostring(normCat(field(t, "Target", nil)) or "?"),
				tostring(field(t, "IsComplete", false)))
		end
	end

	local inv = arrItems(field(d, "Inventory", nil), 80)
	out[#out + 1] = "inventory=" .. #inv

	return out
end

local function dataDiff()
	local snap = dataSnapshot()
	local now = {}

	for _, line in ipairs(snap) do now[line] = true end

	local changes = {}

	for _, line in ipairs(snap) do
		if not lastDataSet[line] then
			changes[#changes + 1] = "+ " .. line
		end
	end

	for line in pairs(lastDataSet) do
		if not now[line] then
			changes[#changes + 1] = "- " .. line
		end
	end

	lastDataSet = now

	if #changes == 0 then return end
	if #changes > 12 then
		for i = 1, 12 do emit("DATA", changes[i]) end
		emit("DATA", "+ " .. (#changes - 12) .. " more data change(s)")
	else
		for _, line in ipairs(changes) do emit("DATA", line) end
	end
end

-- ================= loops =================

task.spawn(function()
	while not gui.Parent do task.wait() end

	emit("DATA", "safe trace ready")
	emit("DATA", "WORLD off · module calls filtered · data diff only")
	emit("DATA", "run the downloaded script now")

	while gui.Parent do
		if S.enabled and not S.paused then pcall(refreshViews) end

		local counts = { REMOTE = 0, WORLD = 0, MODULE = 0, DATA = 0 }
		for _, e in ipairs(logs) do
			if counts[e.cat] then counts[e.cat] = counts[e.cat] + 1 end
		end

		if S.paused then
			setStatus(("PAUSED · R%d M%d D%d"):format(counts.REMOTE, counts.MODULE, counts.DATA), C.warn)
		else
			setStatus(("REC · R%d M%d D%d W%d"):format(
				counts.REMOTE, counts.MODULE, counts.DATA, counts.WORLD), C.ok)
		end

		task.wait(0.2)
	end
end)

task.spawn(function()
	while not gui.Parent do task.wait() end

	while gui.Parent and S.enabled do
		if not S.paused then pcall(dataDiff) end
		task.wait(1)
	end
end)

task.spawn(function()
	while not gui.Parent do task.wait() end

	while gui.Parent and S.enabled do
		if cfg.WORLD and not S.paused then
			for _, inst in ipairs(watchedList) do
				if inst and inst.Parent then
					local ok, attrs = pcall(function() return inst:GetAttributes() end)
					if ok and type(attrs) == "table" then
						for attr in pairs(attrs) do attachAttr(inst, attr) end
					end
				end
			end
		end
		task.wait(1)
	end
end)

local dragging, dragStart, startPos, dragConn

head.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then return end

	dragging = true
	dragStart = input.Position
	startPos = win.Position

	if dragConn then dragConn:Disconnect() end

	dragConn = UIS.InputChanged:Connect(function(move)
		if not dragging then return end
		if move.UserInputType ~= Enum.UserInputType.MouseMovement
			and move.UserInputType ~= Enum.UserInputType.Touch then return end

		local d = move.Position - dragStart
		win.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + d.X,
			startPos.Y.Scale,
			startPos.Y.Offset + d.Y)
	end)
end)

UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

gui.Parent = playerGui