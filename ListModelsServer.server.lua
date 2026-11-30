-- Remote Only Probe · v1
print("[RemoteProbe] loading")

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local oldGui = playerGui:FindFirstChild("RemoteProbeGui")
if oldGui then oldGui:Destroy() end

local luaUnpack = unpack
if not luaUnpack then luaUnpack = table.unpack end

local function pack(...)
	return { n = select("#", ...), ... }
end

local function unpackPack(a, from)
	return luaUnpack(a, from or 1, a.n)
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

	if S.hooks and type(hookfunction) == "function" then
		for _, h in pairs(S.hooks) do
			pcall(function()
				hookfunction(h.replacement, h.original)
			end)
		end
	end

	S.hooks = {}
	S.hooksInstalled = false
	S.logs = nil
end

shutdown()

S.enabled = true
S.paused = false
S.hooks = {}
S.hooksInstalled = false

local logs = {}
local LOG_MAX = 500
local dirty = true
local lastEmit = {}

local function remoteName(o)
	local ok, n = pcall(function() return o.Name end)
	return ok and tostring(n) or "?"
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

local function pathOf(o)
	local ok, p = pcall(function() return o:GetFullName() end)
	if ok and type(p) == "string" and p ~= "" then
		if #p > 90 then return "..." .. p:sub(#p - 86) end
		return p
	end

	local okN, n = pcall(function() return o.Name end)
	local okC, c = pcall(function() return o.ClassName end)
	return (okC and c or "Instance") .. ":" .. (okN and n or "?")
end

local function fmtVal(v, depth, seen, maxDepth, maxKeys)
	depth = depth or 0
	seen = seen or {}
	maxDepth = maxDepth or 1
	maxKeys = maxKeys or 8

	if v == nil then return "nil" end

	local t = typeof and typeof(v) or type(v)

	if t == "Instance" then
		local okC, c = pcall(function() return v.ClassName end)
		local okP, p = pcall(function() return pathOf(v) end)
		local bits = { "Inst", okC and c or "?", okP and p or "?" }

		local okCat, cat = pcall(function() return v:GetAttribute("EngineCategory") end)
		if okCat and cat then bits[#bits + 1] = "@" .. tostring(cat) end

		return table.concat(bits, ":")
	end

	if t == "CFrame" or t == "Vector3" then
		local ok, p = pcall(function()
			return (t == "CFrame") and v.Position or v
		end)
		if not ok then return t .. "(?)" end
		return t .. "(" .. num(p.X) .. "," .. num(p.Y) .. "," .. num(p.Z) .. ")"
	end

	if type(v) == "number" then return num(v) end
	if type(v) == "boolean" then return v and "true" or "false" end
	if type(v) == "function" then return "function" end

	if type(v) == "string" then
		local s = v
		if #s > 110 then s = s:sub(1, 107) .. "..." end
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
		out[#out + 1] = fmtVal(a[i], 0, nil, maxDepth or 1, maxKeys or 8)
	end
	return table.concat(out, ", ")
end

local function safeFmtPack(a, from)
	local ok, s = pcall(fmtPack, a, from)
	if ok then return s end
	return "<fmt error>"
end

local function emit(msg)
	if S.paused then return end

	local sig = tostring(msg)
	local now = os.clock()
	if lastEmit[sig] and now - lastEmit[sig] < 0.05 then return end
	lastEmit[sig] = now

	logs[#logs + 1] = ("%s REMOTE %s"):format(os.date("%H:%M:%S"), tostring(msg))
	if #logs > LOG_MAX then table.remove(logs, 1) end
	dirty = true
end

S.log = function(msg) pcall(emit, msg) end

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

local W, H = 720, 470

local gui = Instance.new("ScreenGui")
gui.Name = "RemoteProbeGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 24, 0, 42)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui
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

local title = Instance.new("TextLabel")
title.Text = "REMOTE ONLY PROBE"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.fromOffset(180, 34)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local statusLabel = Instance.new("TextLabel")
statusLabel.Text = "start"
statusLabel.Position = UDim2.fromOffset(198, 0)
statusLabel.Size = UDim2.fromOffset(330, 34)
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

local copyBtn = button("COPY", head, 536, 6, 76, 22, C.accent)
local pauseBtn = button("PAUSE", head, 618, 6, 62, 22, Color3.fromRGB(80, 80, 96))
local clearBtn = button("CLEAR", head, 686, 6, 34, 22, C.surface)

local dragging, dragStart, startPos, dragConn

copyBtn.MouseButton1Click:Connect(function()
	local text = #logs > 0 and table.concat(logs, "\n") or "(empty)"
	copyText(text, function(msg, col)
		copyBtn.Text = msg
		setStatus(msg, col)
		task.delay(1.4, function()
			if copyBtn.Parent then copyBtn.Text = "COPY" end
		end)
	end)
end)

pauseBtn.MouseButton1Click:Connect(function()
	S.paused = not S.paused
	pauseBtn.Text = S.paused and "RESUME" or "PAUSE"
	setStatus(S.paused and "PAUSED" or "RECORDING", S.paused and C.warn or C.ok)
end)

clearBtn.MouseButton1Click:Connect(function()
	logs = {}
	lastEmit = {}
	dirty = true
	setStatus("logs cleared", C.muted)
end)

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(10, 42)
content.Size = UDim2.fromOffset(W - 20, H - 52)
content.BackgroundColor3 = C.panel
content.BorderSizePixel = 0
content.Parent = win
Instance.new("UICorner", content).CornerRadius = UDim.new(0, 8)

local scroll = Instance.new("ScrollingFrame")
scroll.Position = UDim2.fromOffset(10, 10)
scroll.Size = UDim2.new(1, -20, 1, -20)
scroll.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 4
scroll.CanvasSize = UDim2.new()
scroll.Parent = content
Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 8)

local logBox = Instance.new("TextBox")
logBox.Position = UDim2.fromOffset(8, 6)
logBox.Size = UDim2.new(1, -16, 0, 20)
logBox.BackgroundTransparency = 1
logBox.Font = Enum.Font.Code
logBox.TextSize = 10
logBox.TextXAlignment = Enum.TextXAlignment.Left
logBox.TextYAlignment = Enum.TextYAlignment.Top
logBox.TextWrapped = true
pcall(function() logBox.MultiLine = true end)
pcall(function() logBox.ReadOnly = true end)
pcall(function() logBox.ClearTextOnFocus = false end)
logBox.TextColor3 = C.text
logBox.Text = "(empty)"
logBox.Parent = scroll

local manualFrame = Instance.new("Frame")
manualFrame.Position = UDim2.fromOffset(10, 42)
manualFrame.Size = UDim2.fromOffset(W - 20, H - 52)
manualFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
manualFrame.BorderSizePixel = 0
manualFrame.Visible = false
manualFrame.ZIndex = 20
manualFrame.Parent = win
Instance.new("UICorner", manualFrame).CornerRadius = UDim.new(0, 8)

local manualInfo = Instance.new("TextLabel")
manualInfo.Text = "Clipboard blocked. Select all text below and copy manually."
manualInfo.Position = UDim2.fromOffset(8, 6)
manualInfo.Size = UDim2.new(1, -60, 0, 24)
manualInfo.BackgroundTransparency = 1
manualInfo.Font = Enum.Font.Gotham
manualInfo.TextSize = 10
manualInfo.TextXAlignment = Enum.TextXAlignment.Left
manualInfo.TextColor3 = C.warn
manualInfo.ZIndex = 21
manualInfo.Parent = manualFrame

local manualClose = button("X", manualFrame, W - 70, 6, 40, 22, Color3.fromRGB(120, 40, 40))
manualClose.ZIndex = 21
manualClose.MouseButton1Click:Connect(function()
	manualFrame.Visible = false
end)

local manualBox = Instance.new("TextBox")
manualBox.Position = UDim2.fromOffset(8, 34)
manualBox.Size = UDim2.new(1, -16, 1, -44)
manualBox.BackgroundTransparency = 1
manualBox.Font = Enum.Font.Code
manualBox.TextSize = 10
manualBox.TextXAlignment = Enum.TextXAlignment.Left
manualBox.TextYAlignment = Enum.TextYAlignment.Top
manualBox.TextWrapped = true
pcall(function() manualBox.MultiLine = true end)
pcall(function() manualBox.ClearTextOnFocus = false end)
manualBox.TextColor3 = C.text
manualBox.Text = ""
manualBox.ZIndex = 21
manualBox.Parent = manualFrame

local function setClipboard(text)
	local env = (type(getgenv) == "function" and getgenv()) or _G
	local setters = {}

	local function add(name, fn)
		if type(fn) == "function" then
			setters[#setters + 1] = { name = name, fn = fn }
		end
	end

	add("setclipboard", setclipboard)
	add("toclipboard", toclipboard)
	add("genv.setclipboard", env.setclipboard)
	add("genv.toclipboard", env.toclipboard)

	local syn = env.syn or _G.syn
	if type(syn) == "table" then
		add("syn.set_clipboard", syn.set_clipboard)
		add("syn.setclipboard", syn.setclipboard)
	end

	local fluxus = env.fluxus or _G.fluxus
	if type(fluxus) == "table" then
		add("fluxus.setclipboard", function(s) return fluxus:setclipboard(s) end)
		add("fluxus.set_clipboard", function(s) return fluxus:set_clipboard(s) end)
	end

	for _, s in ipairs(setters) do
		if pcall(s.fn, text) then return true, s.name end
	end

	return false, nil
end

local function saveText(text)
	local env = (type(getgenv) == "function" and getgenv()) or _G
	local name = "RemoteProbe_" .. os.date("%Y%m%d_%H%M%S") .. ".txt"

	if type(writefile) == "function" then
		if pcall(writefile, name, text) then return true, name end
	end

	local syn = env.syn or _G.syn
	if type(syn) == "table" and type(syn.write_file) == "function" then
		if pcall(syn.write_file, name, text) then return true, name end
	end

	return false, nil
end

copyText = function(text, done)
	if type(text) ~= "string" or text == "" then text = "(empty)" end

	local ok, method = setClipboard(text)
	if ok then
		if done then pcall(done, "Copied · " .. method, C.ok) end
		return true
	end

	local saved, fileName = saveText(text)
	manualBox.Text = text
	manualFrame.Visible = true
	pcall(function()
		manualBox:CaptureFocus()
		manualBox.CursorPosition = 1
		manualBox.SelectionStart = 1
		manualBox.SelectionEnd = #text + 1
	end)

	if done then
		if saved then
			pcall(done, "Saved " .. fileName, C.warn)
		else
			pcall(done, "Select text", C.bad)
		end
	end

	return false
end

local function refresh()
	if not dirty then return end

	local text = #logs > 0 and table.concat(logs, "\n") or "(empty)"
	logBox.Text = text

	local h = math.max(#logs * 16 + 20, 20)
	logBox.Size = UDim2.new(1, -16, 0, h)
	scroll.CanvasSize = UDim2.new(0, 0, 0, h + 20)

	dirty = false
end

-- ================= remote hooks =================

local fsStatus = "FS:NO"
local invStatus = "INV:NO"

local function doHook(label, target, replacement)
	if type(hookfunction) ~= "function" then return nil end

	local ok, original = pcall(hookfunction, target, replacement)
	if ok and original then
		S.hooks[label] = { replacement = replacement, original = original }
		return original
	end

	return nil
end

local function getFireServerTarget()
	local ok, f = pcall(function() return RemoteEvent.FireServer end)
	if ok and f then return f end

	local okI, inst = pcall(function() return Instance.new("RemoteEvent") end)
	if okI and inst then
		local okM, m = pcall(function() return inst.FireServer end)
		inst:Destroy()
		if okM and m then return m end
	end

	return nil
end

local function getInvokeServerTarget()
	local ok, f = pcall(function() return RemoteFunction.InvokeServer end)
	if ok and f then return f end

	local okI, inst = pcall(function() return Instance.new("RemoteFunction") end)
	if okI and inst then
		local okM, m = pcall(function() return inst.InvokeServer end)
		inst:Destroy()
		if okM and m then return m end
	end

	return nil
end

local function installHooks()
	if S.hooksInstalled then return end
	S.hooksInstalled = true

	local fireTarget = getFireServerTarget()
	if fireTarget then
		local oldFire
		local replacement
		replacement = function(self, ...)
			local a = pack(...)
			local res = pack(pcall(function()
				return oldFire(self, unpackPack(a))
			end))

			if not res[1] then
				pcall(S.log, "ERR " .. remoteName(self) .. ":FireServer("
					.. safeFmtPack(a) .. ") -> " .. tostring(res[2]))
				error(res[2], 0)
			end

			pcall(S.log, "C>S " .. remoteName(self) .. ":FireServer("
				.. safeFmtPack(a) .. ")")
			return unpackPack(res, 2)
		end

		local original = doHook("RemoteEvent.FireServer", fireTarget, replacement)
		if original then
			oldFire = original
			fsStatus = "FS:OK"
		else
			fsStatus = "FS:FAIL"
		end
	else
		fsStatus = "FS:NO TARGET"
	end

	local invokeTarget = getInvokeServerTarget()
	if invokeTarget then
		local oldInvoke
		local replacement
		replacement = function(self, ...)
			local a = pack(...)
			local res = pack(pcall(function()
				return oldInvoke(self, unpackPack(a))
			end))

			if not res[1] then
				pcall(S.log, "ERR " .. remoteName(self) .. ":InvokeServer("
					.. safeFmtPack(a) .. ") -> " .. tostring(res[2]))
				error(res[2], 0)
			end

			pcall(S.log, "C>S " .. remoteName(self) .. ":InvokeServer("
				.. safeFmtPack(a) .. ") -> " .. safeFmtPack(res, 2))
			return unpackPack(res, 2)
		end

		local original = doHook("RemoteFunction.InvokeServer", invokeTarget, replacement)
		if original then
			oldInvoke = original
			invStatus = "INV:OK"
		else
			invStatus = "INV:FAIL"
		end
	else
		invStatus = "INV:NO TARGET"
	end

	local color = (fsStatus == "FS:OK" and invStatus == "INV:OK") and C.ok or C.bad
	setStatus(fsStatus .. " · " .. invStatus .. " · run job now", color)
end

installHooks()

task.spawn(function()
	while not gui.Parent do task.wait() end

	while gui.Parent do
		if S.enabled and not S.paused then pcall(refresh) end
		setStatus(fsStatus .. " · " .. invStatus .. " · R" .. #logs,
			(fsStatus == "FS:OK" and invStatus == "INV:OK") and C.ok or C.bad)
		task.wait(0.25)
	end
end)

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