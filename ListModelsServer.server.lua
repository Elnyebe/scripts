-- Remote Spy / Replay v1 · no hookmetamethod
print("[RemoteSpy] loading v1")

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local oldGui = playerGui:FindFirstChild("RemoteSpyGui")
if oldGui then oldGui:Destroy() end

local gui
local watching = true
local replaying = false
local hookFire, hookInvoke = false, false
local originalFire, originalInvoke

local luaUnpack = unpack or (table and table.unpack)

local logLines, LOG_MAX = {}, 500
local records, REC_MAX = {}, 250

local function log(msg)
	logLines[#logLines + 1] = ("%s %s"):format(os.date("%H:%M:%S"), tostring(msg))
	if #logLines > LOG_MAX then table.remove(logLines, 1) end
end

local function pack(...)
	return { n = select("#", ...), ... }
end

local function unpackArgs(a, from)
	return luaUnpack(a, from or 1, a.n)
end

local function pathOf(o)
	local parts = {}
	local cur = o
	for _ = 1, 24 do
		if not cur or cur == game then break end
		local okName, n = pcall(function() return cur.Name end)
		table.insert(parts, 1, okName and tostring(n) or "?")
		local okParent, p = pcall(function() return cur.Parent end)
		if not okParent then break end
		cur = p
	end
	return table.concat(parts, "/")
end

local function vtext(v, depth)
	depth = depth or 0

	local okType, t = pcall(function()
		return typeof and typeof(v) or type(v)
	end)
	if not okType then t = type(v) end

	if t == "Instance" then
		local cls = "?"
		pcall(function() cls = v.ClassName end)
		return pathOf(v) .. " [" .. tostring(cls) .. "]"
	end

	if t == "string" then
		local s = v
		if #s > 180 then s = s:sub(1, 180) .. "..." end
		return string.format("%q", s)
	end

	if t == "number" or t == "boolean" or t == "nil" then
		return tostring(v)
	end

	if t == "table" then
		if depth >= 2 then return "{...}" end

		local body = {}
		local okIter, iter, state, init = pcall(pairs, v)

		if okIter and type(iter) == "function" then
			local n = 0
			for k, val in iter, state, init do
				if n >= 12 then
					body[#body + 1] = "..."
					break
				end
				body[#body + 1] = vtext(k, depth + 1) .. "=" .. vtext(val, depth + 1)
				n = n + 1
			end
		else
			body[#body + 1] = "pairs blocked"
		end

		return "{" .. table.concat(body, ", ") .. "}"
	end

	local ok, s = pcall(tostring, v)
	return ok and s or ("<" .. tostring(t) .. ">")
end

local function argsText(args)
	local out = {}
	for i = 1, args.n do
		out[#out + 1] = vtext(args[i], 0)
	end
	return table.concat(out, ", ")
end

local function recordCall(kind, remote, args, source)
	local okPath, p = pcall(pathOf, remote)
	local path = okPath and p or "?"
	local suffix = source and (" [" .. source .. "]") or ""

	local text = ("%s %s(%s)%s"):format(kind, path, argsText(args), suffix)
	log(text)

	records[#records + 1] = {
		kind = kind,
		remote = remote,
		args = args,
		path = path,
		text = text,
	}

	if #records > REC_MAX then table.remove(records, 1) end
end

local function sourceTag()
	local ok, r = pcall(function()
		return type(checkcaller) == "function" and checkcaller() == true
	end)
	return ok and r and "EXEC" or "GAME"
end

local function installHooks()
	if type(hookfunction) ~= "function" then
		log("hookfunction unavailable · C>S spy disabled")
		return
	end

	local dummyEvent = Instance.new("RemoteEvent")
	local dummyFunction = Instance.new("RemoteFunction")

	local baseFire = dummyEvent.FireServer
	local baseInvoke = dummyFunction.InvokeServer

	originalFire = hookfunction(baseFire, function(self, ...)
		local args = pack(...)

		if watching and not replaying then
			pcall(recordCall, "C>S", self, args, sourceTag())
		end

		return originalFire(self, unpackArgs(args))
	end)

	hookFire = originalFire ~= nil
	log("FireServer hook " .. (hookFire and "on" or "failed"))

	originalInvoke = hookfunction(baseInvoke, function(self, ...)
		local args = pack(...)

		if watching and not replaying then
			pcall(recordCall, "C>S!", self, args, sourceTag())
		end

		local results = pack(pcall(function()
			return originalInvoke(self, unpackArgs(args))
		end))

		if not results[1] then
			error(results[2], 0)
		end

		if watching and not replaying then
			local ret = { n = math.max(0, results.n - 1) }
			for i = 2, results.n do
				ret[i - 1] = results[i]
			end
			pcall(function() log("  <- " .. argsText(ret)) end)
		end

		return luaUnpack(results, 2, results.n)
	end)

	hookInvoke = originalInvoke ~= nil
	log("InvokeServer hook " .. (hookInvoke and "on" or "failed"))

	dummyEvent:Destroy()
	dummyFunction:Destroy()
end

local watchedEvents = setmetatable({}, { __mode = "k" })

local function connectRemoteEvent(remote)
	if watchedEvents[remote] then return end

	local ok, conn = pcall(function()
		return remote.OnClientEvent:Connect(function(...)
			if watching and not replaying then
				pcall(recordCall, "S>C", remote, pack(...), "SERVER")
			end
		end)
	end)

	if ok and conn then
		watchedEvents[remote] = conn
	end
end

local function scanEvents()
	local ok, err = pcall(function()
		for _, o in ipairs(game:GetDescendants()) do
			local okIs, isEvent = pcall(function() return o:IsA("RemoteEvent") end)
			if okIs and isEvent then connectRemoteEvent(o) end
		end
	end)

	if not ok then log("event scan error: " .. tostring(err)) end
end

scanEvents()

local descendantConn = game.DescendantAdded:Connect(function(o)
	local okIs, isEvent = pcall(function() return o:IsA("RemoteEvent") end)
	if okIs and isEvent then connectRemoteEvent(o) end
end)

local function replayIndex(idx)
	idx = tonumber(idx)

	if not idx or idx < 1 or idx > #records then
		log("bad replay index")
		return
	end

	local rec = records[idx]

	if rec.kind ~= "C>S" and rec.kind ~= "C>S!" then
		log("server event cannot replay from client")
		return
	end

	if not rec.remote or rec.remote.Parent == nil then
		log("remote no longer exists")
		return
	end

	replaying = true

	local ok, err = pcall(function()
		if rec.kind == "C>S!" then
			local ret = pack(rec.remote:InvokeServer(unpackArgs(rec.args)))
			log("  result " .. argsText(ret))
		else
			rec.remote:FireServer(unpackArgs(rec.args))
		end
	end)

	replaying = false

	log(("replay %03d %s → %s %s"):format(idx, rec.path, tostring(ok), tostring(err)))
end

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
	line = Color3.fromRGB(64, 64, 78),
}

local W, H, SIDEBAR = 760, 520, 104

gui = Instance.new("ScreenGui")
gui.Name = "RemoteSpyGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 30, 0, 50)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui
Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)

local grad = Instance.new("UIGradient", win)
grad.Color = ColorSequence.new(Color3.fromRGB(24, 24, 32), Color3.fromRGB(14, 14, 18))
grad.Rotation = 90

local stroke = Instance.new("UIStroke", win)
stroke.Color = C.line
stroke.Thickness = 1
stroke.Transparency = 0.3

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 32)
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
title.Text = "REMOTE SPY v1"
title.Position = UDim2.fromOffset(14, 0)
title.Size = UDim2.fromOffset(130, 32)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local statusLabel = Instance.new("TextLabel")
statusLabel.Text = "starting"
statusLabel.Position = UDim2.fromOffset(148, 0)
statusLabel.Size = UDim2.new(1, -330, 1, 0)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 10
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusLabel.TextColor3 = C.muted
statusLabel.Parent = head

local function setStatus(t, color)
	statusLabel.Text = tostring(t):sub(1, 160)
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
	b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
	b.MouseLeave:Connect(function() b.BackgroundColor3 = color or C.surface end)
	return b
end

local autoBtn = button("WATCH ON", head, W - 106, 5, 62, 22, Color3.fromRGB(50, 110, 70))
local stopBtn = button("X", head, W - 40, 5, 26, 22, Color3.fromRGB(120, 40, 40))

local sidebar = Instance.new("Frame")
sidebar.Position = UDim2.fromOffset(10, 40)
sidebar.Size = UDim2.fromOffset(SIDEBAR, H - 50)
sidebar.BackgroundColor3 = C.panel
sidebar.BorderSizePixel = 0
sidebar.Parent = win
Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 8)

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(10 + SIDEBAR + 8, 40)
content.Size = UDim2.fromOffset(W - SIDEBAR - 28, H - 50)
content.BackgroundColor3 = C.panel
content.BorderSizePixel = 0
content.Parent = win
Instance.new("UICorner", content).CornerRadius = UDim.new(0, 8)

local tabNames = { "LOG", "CALLS", "HELP" }
local tabs, tabButtons = {}, {}

for i, name in ipairs(tabNames) do
	local t = Instance.new("Frame")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Visible = (i == 1)
	t.Parent = content
	tabs[name] = t

	local b = button(name, sidebar, 8, 8 + (i - 1) * 32, SIDEBAR - 16, 26, i == 1 and C.accent or C.surface)
	tabButtons[name] = b

	b.MouseButton1Click:Connect(function()
		for k, tab in pairs(tabs) do
			tab.Visible = (k == name)
			tabButtons[k].BackgroundColor3 = (k == name) and C.accent or C.surface
		end
	end)
end

local function label(parent, text, x, y, w, h, color, size)
	local l = Instance.new("TextLabel")
	l.Text = text
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(w, h or 18)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.Code
	l.TextSize = size or 10
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.TextWrapped = true
	l.TextColor3 = color or C.text
	l.Parent = parent
	return l
end

local CW = W - SIDEBAR - 50

local logTab = tabs["LOG"]
local logFrame = Instance.new("ScrollingFrame")
logFrame.Position = UDim2.fromOffset(10, 10)
logFrame.Size = UDim2.new(1, -20, 1, -92)
logFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
logFrame.BorderSizePixel = 0
logFrame.ScrollBarThickness = 4
logFrame.CanvasSize = UDim2.new()
logFrame.Parent = logTab
Instance.new("UICorner", logFrame).CornerRadius = UDim.new(0, 8)

local logLabel = Instance.new("TextLabel")
logLabel.Position = UDim2.fromOffset(8, 6)
logLabel.Size = UDim2.new(1, -16, 0, 0)
logLabel.AutomaticSize = Enum.AutomaticSize.Y
logLabel.BackgroundTransparency = 1
logLabel.Font = Enum.Font.Code
logLabel.TextSize = 10
logLabel.TextXAlignment = Enum.TextXAlignment.Left
logLabel.TextYAlignment = Enum.TextYAlignment.Top
logLabel.TextWrapped = true
logLabel.TextColor3 = C.text
logLabel.Parent = logFrame

local callsTab = tabs["CALLS"]
local callFrame = Instance.new("ScrollingFrame")
callFrame.Position = UDim2.fromOffset(10, 10)
callFrame.Size = UDim2.new(1, -20, 1, -92)
callFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
callFrame.BorderSizePixel = 0
callFrame.ScrollBarThickness = 4
callFrame.CanvasSize = UDim2.new()
callFrame.Parent = callsTab
Instance.new("UICorner", callFrame).CornerRadius = UDim.new(0, 8)

local callLabel = Instance.new("TextLabel")
callLabel.Position = UDim2.fromOffset(8, 6)
callLabel.Size = UDim2.new(1, -16, 0, 0)
callLabel.AutomaticSize = Enum.AutomaticSize.Y
callLabel.BackgroundTransparency = 1
callLabel.Font = Enum.Font.Code
callLabel.TextSize = 10
callLabel.TextXAlignment = Enum.TextXAlignment.Left
callLabel.TextYAlignment = Enum.TextYAlignment.Top
callLabel.TextWrapped = true
callLabel.TextColor3 = C.text
callLabel.Parent = callFrame

local replayBox = Instance.new("TextBox")
replayBox.Position = UDim2.fromOffset(118, H - 74)
replayBox.Size = UDim2.fromOffset(150, 26)
replayBox.BackgroundColor3 = C.surface
replayBox.BorderSizePixel = 0
replayBox.Font = Enum.Font.Code
replayBox.TextSize = 11
replayBox.TextColor3 = C.text
replayBox.PlaceholderText = "call number"
replayBox.Text = ""
replayBox.Parent = callsTab
Instance.new("UICorner", replayBox).CornerRadius = UDim.new(0, 6)

local helpTab = tabs["HELP"]
label(helpTab,
	"HOW TO USE\n\n" ..
	"1. Run this spy first.\n" ..
	"2. Run the downloaded script.\n" ..
	"3. Its remote calls appear in LOG/CALLS.\n" ..
	"4. Press Replay last or type a call number.\n\n" ..
	"TAGS\n\n" ..
	"C>S   client → server event\n" ..
	"C>S!  client → server function\n" ..
	"S>C   server → client event\n\n" ..
	"NOTES\n\n" ..
	"- No hookmetamethod.\n" ..
	"- RemoteFunction OnClientInvoke is not hooked because one callback would break the game.\n" ..
	"- Replay uses stored live objects. Destroyed objects cannot be replayed.\n" ..
	"- This does not reveal server-only logic or hidden validation.\n",
	12, 10, CW, 360, C.text, 11)

local function clip(text)
	if type(setclipboard) == "function" and pcall(setclipboard, text) then return true end
	if type(toclipboard) == "function" and pcall(toclipboard, text) then return true end
	return false
end

local copyAll = button("Copy log", logTab, 10, H - 74, 100, 26, C.accent)
copyAll.MouseButton1Click:Connect(function()
	local done = clip(table.concat(logLines, "\n"))
	copyAll.Text = done and "Copied" or "Blocked"
	task.delay(1.4, function()
		if copyAll.Parent then copyAll.Text = "Copy log" end
	end)
end)

for i = 1, 4 do
	local b = button("P" .. i, logTab, 116 + (i - 1) * 60, H - 74, 54, 26, C.surface)
	b.MouseButton1Click:Connect(function()
		local text = table.concat(logLines, "\n")
		local n = math.clamp(math.ceil(#text / 3000), 1, 4)
		local per = math.ceil(#text / n)
		local chunk = text:sub((i - 1) * per + 1, i * per)

		if chunk ~= "" and clip(("===== PART %d/%d =====\n"):format(i, n) .. chunk) then
			b.Text = "P" .. i .. " ✓"
		else
			b.Text = "P" .. i .. " ✗"
		end

		task.delay(1.2, function()
			if b.Parent then b.Text = "P" .. i end
		end)
	end)
end

local copyCalls = button("Copy calls", callsTab, 10, H - 74, 100, 26, C.accent)
copyCalls.MouseButton1Click:Connect(function()
	local out = {}
	for i, r in ipairs(records) do
		out[#out + 1] = ("%03d %s"):format(i, r.text)
	end
	local done = clip(table.concat(out, "\n"))
	copyCalls.Text = done and "Copied" or "Blocked"
	task.delay(1.4, function()
		if copyCalls.Parent then copyCalls.Text = "Copy calls" end
	end)
end)

button("Replay #", callsTab, 276, H - 74, 80, 26, C.accent).MouseButton1Click:Connect(function()
	replayIndex(replayBox.Text)
end)

button("Replay last", callsTab, 364, H - 74, 110, 26, Color3.fromRGB(50, 110, 70)).MouseButton1Click:Connect(function()
	replayIndex(#records)
end)

autoBtn.MouseButton1Click:Connect(function()
	watching = not watching
	autoBtn.Text = watching and "WATCH ON" or "WATCH OFF"
	autoBtn.BackgroundColor3 = watching and Color3.fromRGB(50, 110, 70) or C.surface
	log(watching and "watching resumed" or "watching paused")
end)

stopBtn.MouseButton1Click:Connect(function()
	watching = false
	log("terminated")
	pcall(function() descendantConn:Disconnect() end)
	task.wait()
	pcall(function() gui:Destroy() end)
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
			startPos.Y.Offset + d.Y
		)
	end)
end)

UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

local lastLogText, lastCallsText = nil, nil

local function refreshLog()
	local text = #logLines == 0 and "(empty)" or table.concat(logLines, "\n")
	if text == lastLogText then return end
	lastLogText = text
	logLabel.Text = text
	logFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(logLabel.TextBounds.Y + 20, 20))
end

local function refreshCalls()
	local out = {}
	for i, r in ipairs(records) do
		out[#out + 1] = ("%03d %s"):format(i, r.text)
	end

	local text = #out > 0 and table.concat(out, "\n") or "(no calls yet)"
	if text == lastCallsText then return end
	lastCallsText = text
	callLabel.Text = text
	callFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(callLabel.TextBounds.Y + 20, 20))
end

local okHook, errHook = pcall(installHooks)
if not okHook then log("hook install error: " .. tostring(errHook)) end

log("server event listeners ready")
log("run this first, then run the script you want to observe")

task.spawn(function()
	while gui.Parent do
		refreshLog()
		refreshCalls()
		setStatus(
			(watching and "WATCH ON" or "WATCH OFF")
			.. " · fire=" .. (hookFire and "on" or "off")
			.. " invoke=" .. (hookInvoke and "on" or "off")
			.. " · calls " .. #records,
			watching and C.ok or C.bad
		)
		task.wait(0.15)
	end
end)

gui.Parent = playerGui