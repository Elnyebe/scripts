print("[Probe] loading")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local UIS = game:GetService("UserInputService")
local WS = workspace

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("ProbeGui")
if old then old:Destroy() end

local CHUNK_CHARS = 3200
local MAX_PARTS = 8
local W, H = 760, 540

local C = {
	bg = Color3.fromRGB(20, 20, 25), header = Color3.fromRGB(34, 34, 40),
	surface = Color3.fromRGB(46, 46, 55), hover = Color3.fromRGB(62, 62, 74),
	text = Color3.fromRGB(236, 236, 242), muted = Color3.fromRGB(150, 150, 162),
	accent = Color3.fromRGB(96, 126, 255), ok = Color3.fromRGB(90, 220, 130),
	bad = Color3.fromRGB(225, 70, 70), line = Color3.fromRGB(66, 66, 78),
}

local gui = Instance.new("ScreenGui")
gui.Name = "ProbeGui"
gui.ResetOnSpawn = false

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 30, 0, 50)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui
Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)
local grad = Instance.new("UIGradient", win)
grad.Color = ColorSequence.new(Color3.fromRGB(24, 24, 30), Color3.fromRGB(14, 14, 18))
grad.Rotation = 90
local stroke = Instance.new("UIStroke", win)
stroke.Color = C.line
stroke.Thickness = 1
stroke.Transparency = 0.35

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 30)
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
title.Text = "Probe"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.fromOffset(100, 30)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "idle"
status.Position = UDim2.fromOffset(110, 0)
status.Size = UDim2.new(1, -230, 1, 0)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local function makeButton(text, x, y, w, color)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, 24)
	b.BackgroundColor3 = color or C.surface
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.TextSize = 10
	b.TextColor3 = C.text
	b.Parent = win
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
	b.MouseLeave:Connect(function() b.BackgroundColor3 = color or C.surface end)
	return b
end

local copyBtn = makeButton("Copy", 10, 36, 80, C.accent)
local reloadBtn = makeButton("Refresh", 94, 36, 80)
local stopBtn = makeButton("TERMINATE", W - 110, 36, 100, Color3.fromRGB(120, 40, 40))

local listFrame = Instance.new("ScrollingFrame")
listFrame.Position = UDim2.fromOffset(10, 68)
listFrame.Size = UDim2.fromOffset(160, H - 130)
listFrame.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
listFrame.BorderSizePixel = 0
listFrame.ScrollBarThickness = 4
listFrame.CanvasSize = UDim2.new()
listFrame.Parent = win
Instance.new("UICorner", listFrame).CornerRadius = UDim.new(0, 8)
local lpad = Instance.new("UIPadding", listFrame)
lpad.PaddingTop = UDim.new(0, 6)
lpad.PaddingLeft = UDim.new(0, 6)
local llayout = Instance.new("UIListLayout", listFrame)
llayout.Padding = UDim.new(0, 3)
llayout.SortOrder = Enum.SortOrder.LayoutOrder
llayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	listFrame.CanvasSize = UDim2.new(0, 0, 0, llayout.AbsoluteContentSize.Y + 12)
end)

local viewerFrame = Instance.new("ScrollingFrame")
viewerFrame.Position = UDim2.fromOffset(176, 68)
viewerFrame.Size = UDim2.fromOffset(W - 186, H - 130)
viewerFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
viewerFrame.BorderSizePixel = 0
viewerFrame.ScrollBarThickness = 4
viewerFrame.CanvasSize = UDim2.new()
viewerFrame.Parent = win
Instance.new("UICorner", viewerFrame).CornerRadius = UDim.new(0, 8)
local vpad = Instance.new("UIPadding", viewerFrame)
vpad.PaddingTop = UDim.new(0, 6)
vpad.PaddingLeft = UDim.new(0, 8)

local viewer = Instance.new("TextLabel")
viewer.Size = UDim2.new(1, 0, 0, 0)
viewer.AutomaticSize = Enum.AutomaticSize.Y
viewer.BackgroundTransparency = 1
viewer.Font = Enum.Font.Code
viewer.TextSize = 10
viewer.TextXAlignment = Enum.TextXAlignment.Left
viewer.TextYAlignment = Enum.TextYAlignment.Top
viewer.TextWrapped = true
viewer.TextColor3 = C.text
viewer.Text = "pick a target"
viewer.Parent = viewerFrame
viewer:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	viewerFrame.CanvasSize = UDim2.new(0, 0, 0, viewer.AbsoluteSize.Y + 14)
end)

local partButtons = {}
for i = 1, MAX_PARTS do
	local b = makeButton("P" .. i, 10 + (i - 1) * 93, H - 54, 88)
	b.TextColor3 = Color3.fromRGB(80, 80, 90)
	b.BackgroundColor3 = Color3.fromRGB(34, 34, 40)
	partButtons[i] = b
end

local running = true
local results, chunks, rowButtons = {}, {}, {}
local selected = 1

local function setStatus(text, color)
	if not running then return end
	status.Text = tostring(text):sub(1, 110)
	status.TextColor3 = color or C.muted
	print("[Probe] " .. tostring(text))
end

local function isScript(i)
	return i:IsA("ModuleScript") or i:IsA("LocalScript") or i:IsA("Script")
end

local function readSource(inst)
	if not isScript(inst) then return nil end
	if type(decompile) == "function" then
		local ok, src = pcall(decompile, inst)
		if ok and type(src) == "string" and #src > 0 then return src end
		if type(getscriptbytecode) == "function" then
			local ok2, bc = pcall(getscriptbytecode, inst)
			if ok2 and bc then
				local ok3, s2 = pcall(decompile, bc)
				if ok3 and type(s2) == "string" and #s2 > 0 then return s2 end
			end
		end
	end
	return nil
end

local sources, scanned = {}, false
local function ensureSources()
	if scanned then return end
	scanned = true
	local count, okCount = 0, 0
	local function scan(root)
		if not root then return end
		for _, o in ipairs(root:GetDescendants()) do
			if isScript(o) and count < 90 then
				count = count + 1
				local src = readSource(o)
				if src then
					sources[o:GetFullName()] = src
					okCount = okCount + 1
				end
				if count % 8 == 0 then task.wait() end
			end
		end
	end
	setStatus("scanning scripts...", C.accent)
	scan(player:FindFirstChild("PlayerScripts"))
	scan(RS)
	setStatus(("scanned %d scripts (%d readable)"):format(count, okCount), okCount > 0 and C.ok or C.bad)
end

local function splitLines(src)
	local out = {}
	for line in (src .. "\n"):gmatch("([^\n]*)\n") do out[#out + 1] = line end
	return out
end

local function searchSource(words, ctx, maxBlocks, out)
	for name, src in pairs(sources) do
		local lines = splitLines(src)
		local hits = {}
		for i, line in ipairs(lines) do
			local low = line:lower()
			for _, w in ipairs(words) do
				if low:find(w:lower(), 1, true) then hits[i] = true break end
			end
		end
		local lastEnd = 0
		for i = 1, #lines do
			if hits[i] and #out < maxBlocks then
				local a = math.max(1, i - ctx)
				local b = math.min(#lines, i + ctx)
				if a > lastEnd then
					out[#out + 1] = "===== " .. name .. " :: " .. i .. " ====="
					for j = a, b do out[#out + 1] = ("%4d| %s"):format(j, lines[j]) end
					out[#out + 1] = ""
					lastEnd = b
				end
			end
		end
	end
end

local function searchText(words, ctx, maxBlocks)
	ensureSources()
	local out = {}
	searchSource(words, ctx, maxBlocks or 10, out)
	if #out == 0 then return "no matches" end
	return table.concat(out, "\n")
end

local function dumpAttrs(inst, tag, out)
	if not inst then return end
	out[#out + 1] = "===== " .. tag .. " ====="
	out[#out + 1] = inst:GetFullName()
	local ok, a = pcall(function() return inst:GetAttributes() end)
	if ok and type(a) == "table" then
		local keys = {}
		for k in pairs(a) do keys[#keys + 1] = k end
		table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)
		for _, k in ipairs(keys) do out[#out + 1] = "  " .. tostring(k) .. " = " .. tostring(a[k]) end
	end
	out[#out + 1] = ""
end

local function attrsText()
	local out = {}
	local debris = WS:FindFirstChild("__DEBRIS")
	local interiors = debris and debris:FindFirstChild("PlayerShopInteriors")
	if interiors then
		for _, shop in ipairs(interiors:GetChildren()) do
			local mf = shop:FindFirstChild("_MACHINES")
			if mf then
				for _, m in ipairs(mf:GetChildren()) do
					if m:IsA("Model") then dumpAttrs(m, "MACHINE " .. m.Name, out) end
				end
			end
		end
	end
	local loose = debris and debris:FindFirstChild("LooseParts")
	if loose then
		local n = 0
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do
				if d:GetAttribute("EngineCategory") and n < 8 then
					n = n + 1
					dumpAttrs(d, "LOOSE " .. tostring(d:GetAttribute("EngineCategory")), out)
				end
			end
		end
	end
	if #out == 0 then out[#out + 1] = "no machines/loose parts found" end
	return table.concat(out, "\n")
end

local function dumpValue(v, depth, indent, out, budget)
	if budget.n <= 0 then return end
	local t = typeof(v)
	if t == "table" then
		local keys = {}
		local ok = pcall(function() for k in pairs(v) do keys[#keys + 1] = k end end)
		if not ok then out[#out + 1] = indent .. "{unreadable}" return end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		if depth <= 0 then out[#out + 1] = indent .. ("{… %d keys}"):format(#keys) return end
		local shown = 0
		for _, k in ipairs(keys) do
			if budget.n <= 0 then return end
			if shown >= 12 then out[#out + 1] = indent .. ("… %d more"):format(#keys - shown) return end
			shown = shown + 1
			budget.n = budget.n - 1
			local vv = v[k]
			if typeof(vv) == "table" then
				out[#out + 1] = indent .. tostring(k) .. " ="
				dumpValue(vv, depth - 1, indent .. "    ", out, budget)
			else
				out[#out + 1] = indent .. tostring(k) .. " = " .. tostring(vv)
			end
		end
	else
		budget.n = budget.n - 1
		out[#out + 1] = indent .. tostring(v)
	end
end

local function dataText()
	local out = {}
	local modules = player:FindFirstChild("PlayerScripts")
		and player.PlayerScripts:FindFirstChild("Modules")
	local ClientData = modules and modules:FindFirstChild("ClientData")
	if not ClientData then return "ClientData not found" end
	local ok, mod = pcall(require, ClientData)
	if not ok then return "require failed: " .. tostring(mod) end
	local ok2, data = pcall(mod.Get, true)
	if not ok2 or typeof(data) ~= "table" then return "Get failed" end
	local budget = { n = 900 }
	out[#out + 1] = "===== Inventory ====="
	dumpValue(data.Inventory, 3, "  ", out, budget)
	out[#out + 1] = ""
	out[#out + 1] = "===== PendingDeliveries ====="
	dumpValue(data.PendingDeliveries, 5, "  ", out, budget)
	out[#out + 1] = ""
	out[#out + 1] = "===== CustomerJobs ====="
	dumpValue(data.CustomerJobs, 5, "  ", out, budget)
	return table.concat(out, "\n")
end

local function remotesText()
	local out = {}
	local root = RS:FindFirstChild("Remotes")
	if not root then return "no Remotes" end
	for _, o in ipairs(root:GetDescendants()) do
		if o:IsA("RemoteFunction") or o:IsA("RemoteEvent") then
			out[#out + 1] = o.ClassName .. " " .. o:GetFullName()
		end
	end
	return table.concat(out, "\n")
end

local TARGETS = {
	{ name = "1 RepairPart calls", fn = function()
		return searchText({ "RepairPart", "repairpart" }, 12, 10) end },
	{ name = "2 Machine mount logic", fn = function()
		return searchText({ "RepairMachineId", "DockPivot", "IsPartInside", "Mounting", "Repairing", "GetMount" }, 8, 12) end },
	{ name = "3 Buy/Withdraw/Delivery", fn = function()
		return searchText({ "BuyStorePart", "OrderStorePart", "OrderJobParts", "WithdrawPart", "OpenPartDelivery", "PreviewJobParts", "OnFloor" }, 8, 14) end },
	{ name = "4 Job accept/complete", fn = function()
		return searchText({ "AcceptCustomerJob", "CompleteCustomerJob", "CustomerJobs", "IsComplete", "Tasks" }, 8, 12) end },
	{ name = "5 Battery / Charge", fn = function()
		return searchText({ "Charge", "BatteryCharger", "battery" }, 6, 10) end },
	{ name = "6 Data snapshot", fn = dataText },
	{ name = "7 All remotes", fn = remotesText },
	{ name = "8 Machine + loose attrs", fn = attrsText },
}

local function tryClipboard(text)
	local setters = {}
	if type(setclipboard) == "function" then setters[#setters + 1] = setclipboard end
	if type(toclipboard) == "function" then setters[#setters + 1] = toclipboard end
	for _, setter in ipairs(setters) do
		local ok = pcall(setter, text)
		if ok then
			if type(getclipboard) == "function" then
				local ok2, got = pcall(getclipboard)
				if ok2 and type(got) == "string" and #got > 0
					and (got == text or got:sub(1, 100) == text:sub(1, 100)) then return true end
			else return true end
		end
	end
	return false
end

local function splitText(text)
	local count = math.clamp(math.ceil(#text / CHUNK_CHARS), 1, MAX_PARTS)
	local per = math.ceil(#text / count)
	local raw, start = {}, 1
	while start <= #text do
		local stop = math.min(start + per - 1, #text)
		if stop < #text then
			local nl = text:find("\n", stop, true)
			if nl and nl - start < per * 1.6 then stop = nl end
		end
		raw[#raw + 1] = text:sub(start, stop)
		start = stop + 1
	end
	chunks = {}
	for i, body in ipairs(raw) do
		chunks[i] = ("===== PART %d/%d =====\n"):format(i, #raw) .. body
	end
	for i, b in ipairs(partButtons) do
		if chunks[i] then
			b.Text, b.TextColor3, b.BackgroundColor3 = "P" .. i, C.text, C.surface
		else
			b.Text, b.TextColor3, b.BackgroundColor3 = "P" .. i, Color3.fromRGB(80, 80, 90), Color3.fromRGB(34, 34, 40)
		end
	end
	return #raw
end

local function selectTarget(index)
	if not running then return end
	selected = index
	for i, b in ipairs(rowButtons) do
		b.BackgroundColor3 = (i == index) and C.accent or C.surface
	end
	local r = results[index]
	if not r then return end
	local text = r.text or ("-- " .. r.name .. ": " .. tostring(r.err))
	viewer.Text = text
	splitText(text)
	setStatus(("%s · %d chars"):format(r.name, #text), r.text and C.ok or C.bad)
end

local function buildAll()
	results = {}
	for index, t in ipairs(TARGETS) do
		local ok, text = pcall(function() return t.fn() end)
		if ok then results[index] = { name = t.name, text = tostring(text) }
		else results[index] = { name = t.name, err = tostring(text) } end
	end
	for _, child in ipairs(listFrame:GetChildren()) do
		if child:IsA("TextButton") then child:Destroy() end
	end
	rowButtons = {}
	for index, t in ipairs(TARGETS) do
		local row = Instance.new("TextButton")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, 28)
		row.BackgroundColor3 = C.surface
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.Font = Enum.Font.Gotham
		row.TextSize = 10
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextTruncate = Enum.TextTruncate.AtEnd
		row.TextColor3 = results[index] and results[index].text and C.ok or C.bad
		row.Text = "  " .. t.name
		row.Parent = listFrame
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
		local p = Instance.new("UIPadding", row)
		p.PaddingLeft = UDim.new(0, 6)
		row.MouseButton1Click:Connect(function() selectTarget(index) end)
		rowButtons[index] = row
	end
	selectTarget(selected or 1)
end

copyBtn.MouseButton1Click:Connect(function()
	if not running then return end
	local r = results[selected]
	if not r or not r.text then setStatus("nothing to copy", C.bad) return end
	if tryClipboard(r.text) then
		copyBtn.Text = "Copied"
		setStatus("copied " .. #r.text .. " chars", C.ok)
	else
		local n = splitText(r.text)
		copyBtn.Text = "Too long"
		setStatus("use P1–P" .. n, C.accent)
	end
	task.delay(1.5, function() if copyBtn.Parent then copyBtn.Text = "Copy" end end)
end)

reloadBtn.MouseButton1Click:Connect(function()
	if not running then return end
	buildAll()
end)

for i, b in ipairs(partButtons) do
	b.MouseButton1Click:Connect(function()
		if not running then return end
		local r = results[selected]
		if not r or not r.text then return end
		if #chunks == 0 then splitText(r.text) end
		local text = chunks[i]
		if not text then return end
		if tryClipboard(text) then
			b.Text = "P" .. i .. " ✓"
			setStatus(("part %d/%d copied"):format(i, #chunks), C.ok)
		else
			setStatus("part " .. i .. " blocked", C.bad)
		end
		task.delay(1.4, function() if b.Parent then b.Text = "P" .. i end end)
	end)
end

stopBtn.MouseButton1Click:Connect(function()
	if not running then return end
	running = false
	print("[Probe] terminated")
	pcall(function() gui.Parent = nil end)
	gui:Destroy()
end)

local dragging, dragStart, startPos, dragConn
head.InputBegan:Connect(function(input)
	if not running then return end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then return end
	dragging = true
	dragStart = input.Position
	startPos = win.Position
	if dragConn then dragConn:Disconnect() end
	dragConn = UIS.InputChanged:Connect(function(move)
		if not running or not dragging then return end
		if move.UserInputType ~= Enum.UserInputType.MouseMovement
			and move.UserInputType ~= Enum.UserInputType.Touch then return end
		local delta = move.Position - dragStart
		win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X,
			startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end)
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
end)

setStatus("building...", C.accent)
task.spawn(buildAll)

gui.Parent = playerGui