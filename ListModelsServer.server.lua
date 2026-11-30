-- Customer Job Recon · split copy
print("[CJRecon] loading")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local old = playerGui:FindFirstChild("CJReconGui")
if old then old:Destroy() end

local MAX_LINES = 2000
local CHUNK_CHARS = 1400
local MAX_PARTS = 6

-- ============ serializer ============
local function ser(value, depth, seen)
	depth = depth or 0
	seen = seen or {}
	local t = typeof(value)
	if t == "nil" then return "nil"
	elseif t == "boolean" or t == "number" then return tostring(value)
	elseif t == "string" then
		local s = value
		if #s > 200 then s = s:sub(1, 200) .. "…" end
		return '"' .. s:gsub("\n", "\\n") .. '"'
	elseif t == "Instance" then
		local ok, full = pcall(function() return value:GetFullName() end)
		return value.ClassName .. "[" .. (ok and full or value.Name) .. "]"
	elseif t == "table" then
		if seen[value] then return "<cycle>" end
		if depth >= 5 then return "{…}" end
		seen[value] = true
		local keys = {}
		for k in pairs(value) do keys[#keys + 1] = k end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		local parts = {}
		for i, k in ipairs(keys) do
			if i > 60 then parts[#parts + 1] = "…" break end
			parts[#parts + 1] = tostring(k) .. "=" .. ser(value[k], depth + 1, seen)
		end
		seen[value] = nil
		return "{" .. table.concat(parts, ", ") .. "}"
	elseif t == "CFrame" then
		local p = value.Position
		return ("CFrame(%.1f,%.1f,%.1f)"):format(p.X, p.Y, p.Z)
	elseif t == "Vector3" or t == "Vector2" then
		return tostring(value)
	elseif t == "Color3" then
		return ("Color3(%d,%d,%d)"):format(value.R * 255, value.G * 255, value.B * 255)
	elseif t == "EnumItem" then return tostring(value)
	elseif t == "function" then return "<function>"
	else return "<" .. t .. ">"
	end
end

-- ============ palette ============
local C = {
	bg = Color3.fromRGB(20, 20, 25),
	header = Color3.fromRGB(34, 34, 40),
	surface = Color3.fromRGB(46, 46, 55),
	hover = Color3.fromRGB(62, 62, 74),
	text = Color3.fromRGB(236, 236, 242),
	muted = Color3.fromRGB(150, 150, 162),
	accent = Color3.fromRGB(96, 126, 255),
	ok = Color3.fromRGB(90, 220, 130),
	bad = Color3.fromRGB(225, 70, 70),
	line = Color3.fromRGB(66, 66, 78),
}

local W, H = 560, 600

-- ============ shell ============
local gui = Instance.new("ScreenGui")
gui.Name = "CJReconGui"
gui.ResetOnSpawn = false

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 40, 0, 50)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui

Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)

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
title.Text = "Customer Job Recon"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.new(0, 200, 1, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "read-only"
status.Position = UDim2.fromOffset(190, 0)
status.Size = UDim2.new(1, -330, 1, 0)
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

local uuidBox = Instance.new("TextBox")
uuidBox.Position = UDim2.fromOffset(10, 36)
uuidBox.Size = UDim2.new(1, -20, 0, 26)
uuidBox.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
uuidBox.BorderSizePixel = 0
uuidBox.ClearTextOnFocus = false
uuidBox.Font = Enum.Font.Code
uuidBox.TextSize = 11
uuidBox.TextXAlignment = Enum.TextXAlignment.Left
uuidBox.PlaceholderText = "job uuid (for PreviewJobParts)"
uuidBox.PlaceholderColor3 = C.muted
uuidBox.TextColor3 = C.text
uuidBox.Text = ""
uuidBox.Parent = win

Instance.new("UICorner", uuidBox).CornerRadius = UDim.new(0, 6)

local uPad = Instance.new("UIPadding", uuidBox)
uPad.PaddingLeft = UDim.new(0, 8)
uPad.PaddingRight = UDim.new(0, 8)

local y1, y2, y3 = 68, 96, 124

local runBtn = makeButton("Run all", 10, y1, 86, C.accent)
local eventsBtn = makeButton("Events", 100, y1, 86)
local sharedBtn = makeButton("Shared", 190, y1, 86)
local scriptsBtn = makeButton("Scripts", 280, y1, 86)
local dataBtn = makeButton("PlayerData", 370, y1, 86)
local copyBtn = makeButton("Copy all", 460, y1, 90, C.accent)

local previewBtn = makeButton("Preview", 10, y2, 86)
local destBtn = makeButton("Dest", 100, y2, 86)
local rawBtn = makeButton("Raw", 190, y2, 86)
local clearBtn = makeButton("Clear", 280, y2, 86)
local stopBtn = makeButton("TERMINATE", 370, y2, 180, Color3.fromRGB(120, 40, 40))

local splitLabel = Instance.new("TextLabel")
splitLabel.Text = "split"
splitLabel.Position = UDim2.fromOffset(10, y3)
splitLabel.Size = UDim2.fromOffset(66, 24)
splitLabel.BackgroundTransparency = 1
splitLabel.Font = Enum.Font.GothamBold
splitLabel.TextSize = 10
splitLabel.TextXAlignment = Enum.TextXAlignment.Left
splitLabel.TextColor3 = C.muted
splitLabel.Parent = win

local partButtons = {}
for i = 1, MAX_PARTS do
	local b = makeButton("P" .. i, 84 + (i - 1) * 78, y3, 74)
	b.TextColor3 = C.muted
	partButtons[i] = b
end

-- ============ output ============
local scroller = Instance.new("ScrollingFrame")
scroller.Position = UDim2.fromOffset(10, 156)
scroller.Size = UDim2.new(1, -20, 1, -166)
scroller.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
scroller.BorderSizePixel = 0
scroller.ScrollBarThickness = 4
scroller.CanvasSize = UDim2.new()
scroller.Parent = win

Instance.new("UICorner", scroller).CornerRadius = UDim.new(0, 8)

local sPad = Instance.new("UIPadding", scroller)
sPad.PaddingTop = UDim.new(0, 6)
sPad.PaddingBottom = UDim.new(0, 6)
sPad.PaddingLeft = UDim.new(0, 8)
sPad.PaddingRight = UDim.new(0, 8)

local out = Instance.new("TextLabel")
out.Size = UDim2.new(1, 0, 0, 0)
out.AutomaticSize = Enum.AutomaticSize.Y
out.BackgroundTransparency = 1
out.Font = Enum.Font.Code
out.TextSize = 11
out.TextXAlignment = Enum.TextXAlignment.Left
out.TextYAlignment = Enum.TextYAlignment.Top
out.TextWrapped = true
out.TextColor3 = C.text
out.Text = ""
out.Parent = scroller

out:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	scroller.CanvasSize = UDim2.new(0, 0, 0, out.AbsoluteSize.Y + 14)
	scroller.CanvasPosition = Vector2.new(0, math.max(0, out.AbsoluteSize.Y - scroller.AbsoluteWindowSize.Y + 14))
end)

-- ============ state ============
local lines = {}
local running = true

local function emit(text, color)
	if not running then return end
	lines[#lines + 1] = tostring(text)
	while #lines > MAX_LINES do table.remove(lines, 1) end
	out.Text = table.concat(lines, "\n")
	status.Text = tostring(text):sub(1, 80)
	status.TextColor3 = color or C.muted
	print("[CJRecon] " .. tostring(text))
end

local function section(name)
	if not running then return end
	emit("")
	emit("===== " .. name .. " =====")
end

-- ============ clipboard ============
local function tryClipboard(text)
	local setters = {}

	if type(setclipboard) == "function" then
		setters[#setters + 1] = setclipboard
	end
	if type(toclipboard) == "function" then
		setters[#setters + 1] = toclipboard
	end
	if Clipboard and type(Clipboard.setclipboard) == "function" then
		setters[#setters + 1] = function(t) Clipboard.setclipboard(t) end
	end

	for _, setter in ipairs(setters) do
		local ok = pcall(setter, text)
		if ok then
			if type(getclipboard) == "function" then
				local ok2, got = pcall(getclipboard)
				if ok2 and type(got) == "string" and #got > 0
					and (got == text or got:sub(1, 100) == text:sub(1, 100)) then
					return true
				end
			else
				return true
			end
		end
	end
	return false
end

local function saveFile(text, index)
	local name = index and ("customer_job_recon_part" .. index .. ".txt") or "customer_job_recon.txt"
	if type(writefile) == "function" then
		return pcall(writefile, name, text)
	end
	return false
end

-- ============ chunking ============
local chunks = {}

local function buildChunks(forceParts)
	local total = 0
	for _, l in ipairs(lines) do
		total = total + #l + 1
	end
	if total == 0 then
		chunks = {}
		return 0
	end

	local count = forceParts or math.clamp(math.ceil(total / CHUNK_CHARS), 1, MAX_PARTS)
	local per = math.ceil(total / count)

	local raw = {}
	local current, size = {}, 0

	for _, l in ipairs(lines) do
		if size + #l + 1 > per and #current > 0 then
			raw[#raw + 1] = table.concat(current, "\n")
			current = {}
			size = 0
		end
		current[#current + 1] = l
		size = size + #l + 1
	end
	if #current > 0 then
		raw[#raw + 1] = table.concat(current, "\n")
	end

	local n = #raw
	chunks = {}
	for i, body in ipairs(raw) do
		chunks[i] = ("===== PART %d/%d =====\n"):format(i, n) .. body
	end

	return n
end

local function refreshPartButtons()
	local n = #chunks
	for i, b in ipairs(partButtons) do
		if chunks[i] then
			b.Visible = true
			b.Text = "P" .. i .. "·" .. #chunks[i]
			b.TextColor3 = C.text
			b.BackgroundColor3 = C.surface
		else
			b.Visible = i <= math.max(n, 1) or false
			b.Text = "P" .. i
			b.TextColor3 = Color3.fromRGB(80, 80, 90)
			b.BackgroundColor3 = Color3.fromRGB(34, 34, 40)
		end
	end
end

-- ============ manual overlay ============
local function showRaw(text, label)
	local overlay = Instance.new("Frame")
	overlay.Name = "RawOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.15
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 40
	overlay.Parent = win

	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(10, 10)
	box.Size = UDim2.new(1, -20, 1, -80)
	box.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
	box.BorderSizePixel = 0
	box.TextColor3 = C.text
	box.Font = Enum.Font.Code
	box.TextSize = 10
	box.MultiLine = true
	box.ClearTextOnFocus = false
	box.TextWrapped = true
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextYAlignment = Enum.TextYAlignment.Top
	box.Text = text
	box.ZIndex = 41
	box.Parent = overlay

	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)

	local hint = Instance.new("TextLabel")
	hint.Position = UDim2.fromOffset(10, 1, -66)
	hint.Size = UDim2.new(1, -20, 0, 18)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.GothamBold
	hint.TextSize = 10
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextColor3 = C.text
	hint.Text = (label or "raw") .. " · click box, Ctrl+A, Ctrl+C"
	hint.ZIndex = 41
	hint.Parent = overlay

	local hint2 = Instance.new("TextLabel")
	hint2.Position = UDim2.fromOffset(10, 1, -48)
	hint2.Size = UDim2.new(1, -20, 0, 14)
	hint2.BackgroundTransparency = 1
	hint2.Font = Enum.Font.Gotham
	hint2.TextSize = 9
	hint2.TextXAlignment = Enum.TextXAlignment.Left
	hint2.TextColor3 = C.muted
	hint2.Text = #text .. " chars · also printed to console"
	hint2.ZIndex = 41
	hint2.Parent = overlay

	local close = Instance.new("TextButton")
	close.Position = UDim2.fromOffset(10, 1, -30)
	close.Size = UDim2.fromOffset(90, 24)
	close.BackgroundColor3 = C.surface
	close.BorderSizePixel = 0
	close.AutoButtonColor = false
	close.Font = Enum.Font.GothamBold
	close.TextSize = 10
	close.TextColor3 = C.text
	close.Text = "Close"
	close.ZIndex = 41
	close.Parent = overlay

	Instance.new("UICorner", close).CornerRadius = UDim.new(0, 6)

	local copy2 = Instance.new("TextButton")
	copy2.Position = UDim2.fromOffset(108, 1, -30)
	copy2.Size = UDim2.fromOffset(90, 24)
	copy2.BackgroundColor3 = C.accent
	copy2.BorderSizePixel = 0
	copy2.AutoButtonColor = false
	copy2.Font = Enum.Font.GothamBold
	copy2.TextSize = 10
	copy2.TextColor3 = Color3.fromRGB(255, 255, 255)
	copy2.Text = "Try copy"
	copy2.ZIndex = 41
	copy2.Parent = overlay

	Instance.new("UICorner", copy2).CornerRadius = UDim.new(0, 6)

	close.MouseButton1Click:Connect(function() overlay:Destroy() end)
	copy2.MouseButton1Click:Connect(function()
		copy2.Text = tryClipboard(text) and "Copied" or "Use Ctrl+A"
	end)

	box:CaptureFocus()
end

-- ============ probes ============
local function probeEvents()
	section("Remotes.Events")
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then emit("no Remotes", C.bad) return end

	for _, child in ipairs(remotes:GetChildren()) do
		emit("  [folder] " .. child.ClassName .. " · " .. child.Name)
	end

	local events = remotes:FindFirstChild("Events")
	if not events then emit("no Events folder", C.bad) return end

	local names = {}
	for _, e in ipairs(events:GetChildren()) do
		names[#names + 1] = e.ClassName .. " · " .. e.Name
	end
	table.sort(names)
	emit("Events: " .. #names)
	for _, n in ipairs(names) do
		if not running then return end
		emit("  " .. n)
	end
end

local function probeShared()
	section("ReplicatedStorage.Shared")
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	if not shared then
		emit("Shared MISSING", C.bad)
		return
	end

	local function walk(inst, depth)
		if not running or depth > 4 then return end
		local attrs = {}
		for _, a in ipairs(inst:GetAttributes()) do
			attrs[#attrs + 1] = a .. "=" .. tostring(inst:GetAttribute(a))
		end
		emit(string.rep("  ", depth) .. inst.ClassName .. " · " .. inst.Name
			.. (#attrs > 0 and ("  {" .. table.concat(attrs, ", ") .. "}") or ""))
		for _, c in ipairs(inst:GetChildren()) do
			walk(c, depth + 1)
		end
	end

	walk(shared, 1)
end

local function probeScripts()
	section("PlayerScripts")
	local ps = player:FindFirstChild("PlayerScripts")
	if not ps then emit("no PlayerScripts", C.bad) return end

	for _, c in ipairs(ps:GetChildren()) do
		if not running then return end
		emit("  " .. c.ClassName .. " · " .. c.Name)
	end

	local modules = ps:FindFirstChild("Modules")
	if modules then
		emit("  -- Modules --")
		for _, c in ipairs(modules:GetChildren()) do
			if not running then return end
			emit("     " .. c.ClassName .. " · " .. c.Name)
		end
	end

	section("Player attributes / leaderstats")
	for _, a in ipairs(player:GetAttributes()) do
		emit("  @" .. a .. " = " .. ser(player:GetAttribute(a)))
	end
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		for _, v in ipairs(ls:GetChildren()) do
			if not running then return end
			emit("  " .. v.ClassName .. " · " .. v.Name .. " = " .. ser(v.Value))
		end
	end
end

local function probeDest()
	section("workspace.__DESTINATIONS")
	local dest = workspace:FindFirstChild("__DESTINATIONS")
	if not dest then emit("MISSING", C.bad) return end
	for _, d in ipairs(dest:GetChildren()) do
		if not running then return end
		local p = d:GetPivot().Position
		emit(("  %s · %s  (%.1f, %.1f, %.1f)"):format(d.ClassName, d.Name, p.X, p.Y, p.Z))
	end
end

local function callRemote(name, ...)
	if not running then return false end
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local f = remotes and remotes:FindFirstChild("Functions")
	local remote = f and f:FindFirstChild(name)
	if not remote then
		emit(name .. " → MISSING", C.bad)
		return false
	end
	local args = table.pack(...)
	local ok, a, b, c = pcall(function()
		return remote:InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not ok then
		emit(name .. " → ERROR " .. tostring(a), C.bad)
		return false
	end
	emit(name .. " →")
	emit("  r1: " .. ser(a))
	if b ~= nil then emit("  r2: " .. ser(b)) end
	if c ~= nil then emit("  r3: " .. ser(c)) end
	return true, a
end

local function probePlayerData()
	section("GetPlayerData")
	callRemote("GetPlayerData")
end

local function probePreview()
	section("PreviewJobParts")
	local uuid = uuidBox.Text:gsub("%s", "")
	if #uuid < 30 then
		emit("no uuid in box", C.bad)
		return
	end
	emit("uuid: " .. uuid)
	callRemote("PreviewJobParts", uuid)
end

local function runAll()
	emit("=== CUSTOMER JOB RECON " .. os.date("%H:%M:%S") .. " ===")
	emit("place " .. game.PlaceId .. " · job " .. game.JobId)
	probeEvents()
	if not running then return end
	probeShared()
	if not running then return end
	probeScripts()
	if not running then return end
	probePlayerData()
	if not running then return end
	probeDest()
	if not running then return end
	emit("")
	emit("=== DONE ===")

	local n = buildChunks()
	refreshPartButtons()
	status.Text = "done · " .. #lines .. " lines · " .. n .. " parts"
	status.TextColor3 = C.ok
end

-- ============ buttons ============
local function guard(fn)
	return function()
		if not running then return end
		task.spawn(function()
			local ok, err = pcall(fn)
			if not ok and running then
				emit("ERROR: " .. tostring(err), C.bad)
			end
		end)
	end
end

runBtn.MouseButton1Click:Connect(guard(runAll))
eventsBtn.MouseButton1Click:Connect(guard(function()
	probeEvents()
	buildChunks()
	refreshPartButtons()
end))
sharedBtn.MouseButton1Click:Connect(guard(function()
	probeShared()
	buildChunks()
	refreshPartButtons()
end))
scriptsBtn.MouseButton1Click:Connect(guard(function()
	probeScripts()
	buildChunks()
	refreshPartButtons()
end))
dataBtn.MouseButton1Click:Connect(guard(function()
	probePlayerData()
	buildChunks()
	refreshPartButtons()
end))
previewBtn.MouseButton1Click:Connect(guard(function()
	probePreview()
	buildChunks()
	refreshPartButtons()
end))
destBtn.MouseButton1Click:Connect(guard(function()
	probeDest()
	buildChunks()
	refreshPartButtons()
end))

copyBtn.MouseButton1Click:Connect(function()
	if not running then return end
	local text = table.concat(lines, "\n")
	if #text == 0 then
		status.Text = "nothing to copy"
		return
	end

	buildChunks()
	refreshPartButtons()

	if tryClipboard(text) then
		copyBtn.Text = "Copied ✓"
		status.Text = "copied all · " .. #text .. " chars"
		status.TextColor3 = C.ok
	elseif saveFile(text) then
		copyBtn.Text = "Saved ✓"
		status.Text = "clipboard blocked · saved customer_job_recon.txt"
		status.TextColor3 = C.ok
	else
		copyBtn.Text = "Too long"
		status.Text = "too long · use P1–P" .. #chunks .. " below"
		status.TextColor3 = C.bad
	end

	task.delay(1.6, function()
		if copyBtn.Parent then copyBtn.Text = "Copy all" end
	end)
end)

for i, b in ipairs(partButtons) do
	b.MouseButton1Click:Connect(function()
		if not running then return end

		if #chunks == 0 then
			buildChunks()
			refreshPartButtons()
		end

		local text = chunks[i]
		if not text then
			status.Text = "part " .. i .. " empty"
			status.TextColor3 = C.muted
			return
		end

		if tryClipboard(text) then
			b.Text = "P" .. i .. " ✓"
			status.Text = ("part %d/%d copied · %d chars"):format(i, #chunks, #text)
			status.TextColor3 = C.ok
		elseif saveFile(text, i) then
			b.Text = "P" .. i .. " ✓"
			status.Text = ("part %d saved to customer_job_recon_part%d.txt"):format(i, i)
			status.TextColor3 = C.ok
		else
			showRaw(text, "part " .. i .. "/" .. #chunks)
			status.Text = "part " .. i .. " too big · manual overlay"
			status.TextColor3 = C.bad
		end

		task.delay(1.6, function()
			if b.Parent and chunks[i] then
				b.Text = "P" .. i .. "·" .. #chunks[i]
			end
		end)
	end)
end

rawBtn.MouseButton1Click:Connect(function()
	if not running then return end
	showRaw(table.concat(lines, "\n"), "full log")
end)

clearBtn.MouseButton1Click:Connect(function()
	if not running then return end
	lines = {}
	chunks = {}
	out.Text = ""
	refreshPartButtons()
	status.Text = "cleared"
	status.TextColor3 = C.muted
end)

-- ============ terminate ============
local function terminate()
	if not running then return end
	running = false
	lines = {}
	chunks = {}

	pcall(function()
		out.Text = ""
		scroller.CanvasSize = UDim2.new()
	end)

	pcall(function()
		gui.Parent = nil
	end)

	gui:Destroy()
	print("[CJRecon] terminated")
end

stopBtn.MouseButton1Click:Connect(terminate)

-- ============ drag ============
local dragging, dragStart, startPos, dragConn

head.InputBegan:Connect(function(input)
	if not running then return end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then return end

	dragging = true
	dragStart = input.Position
	startPos = win.Position

	if dragConn then dragConn:Disconnect() end
	dragConn = UserInputService.InputChanged:Connect(function(move)
		if not running or not dragging then return end
		if move.UserInputType ~= Enum.UserInputType.MouseMovement
			and move.UserInputType ~= Enum.UserInputType.Touch then return end
		local delta = move.Position - dragStart
		win.Position = UDim2.new(
			startPos.X.Scale, startPos.X.Offset + delta.X,
			startPos.Y.Scale, startPos.Y.Offset + delta.Y
		)
	end)
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

-- ============ boot ============
emit("Customer Job Recon ready")
emit("P1–P6 copy the log in chunks")
emit("read-only · nothing is bought or accepted")

buildChunks()
refreshPartButtons()

gui.Parent = playerGui
print("[CJRecon] ready")