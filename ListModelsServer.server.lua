-- Junkyard Recon · read-only data collector
print("[Recon] loading")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local old = playerGui:FindFirstChild("ReconGui")
if old then old:Destroy() end

local MAX_LINES = 1500
local UUID = "%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x"

-- ============ serializer ============
local function ser(value, depth, seen)
	depth = depth or 0
	seen = seen or {}
	local t = typeof(value)

	if t == "nil" then
		return "nil"
	elseif t == "boolean" or t == "number" then
		return tostring(value)
	elseif t == "string" then
		local s = value
		if #s > 220 then s = s:sub(1, 220) .. "…" end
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
		return ("CFrame(%.2f, %.2f, %.2f)"):format(p.X, p.Y, p.Z)
	elseif t == "Vector3" or t == "Vector2" then
		return tostring(value)
	elseif t == "Color3" then
		return ("Color3(%d,%d,%d)"):format(value.R * 255, value.G * 255, value.B * 255)
	elseif t == "EnumItem" then
		return tostring(value)
	elseif t == "function" then
		return "<function>"
	else
		return "<" .. t .. ">"
	end
end

local function findUuid(value, depth, seen)
	depth = depth or 0
	seen = seen or {}
	if type(value) == "string" then
		return value:match(UUID)
	end
	if type(value) ~= "table" or depth > 6 or seen[value] then
		return nil
	end
	seen[value] = true
	for k, v in pairs(value) do
		local found = findUuid(k, depth + 1, seen) or findUuid(v, depth + 1, seen)
		if found then
			seen[value] = nil
			return found
		end
	end
	seen[value] = nil
	return nil
end

-- ============ gui ============
local C = {
	bg = Color3.fromRGB(20, 20, 25),
	header = Color3.fromRGB(34, 34, 40),
	surface = Color3.fromRGB(46, 46, 55),
	hover = Color3.fromRGB(62, 62, 74),
	text = Color3.fromRGB(236, 236, 242),
	muted = Color3.fromRGB(150, 150, 162),
	accent = Color3.fromRGB(96, 126, 255),
	ok = Color3.fromRGB(90, 220, 130),
	bad = Color3.fromRGB(230, 80, 80),
	line = Color3.fromRGB(66, 66, 78),
}

local W, H = 540, 540

local gui = Instance.new("ScreenGui")
gui.Name = "ReconGui"
gui.ResetOnSpawn = false

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 40, 0, 80)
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
title.Text = "Junkyard Recon"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.new(0, 180, 1, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "read-only"
status.Position = UDim2.fromOffset(170, 0)
status.Size = UDim2.new(1, -240, 1, 0)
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
uuidBox.PlaceholderText = "job uuid (auto-filled from GetJunkyard, or paste)"
uuidBox.PlaceholderColor3 = C.muted
uuidBox.TextColor3 = C.text
uuidBox.Text = ""
uuidBox.Parent = win

Instance.new("UICorner", uuidBox).CornerRadius = UDim.new(0, 6)

local uPad = Instance.new("UIPadding", uuidBox)
uPad.PaddingLeft = UDim.new(0, 8)
uPad.PaddingRight = UDim.new(0, 8)

local btnY1, btnY2 = 68, 96
local runBtn = makeButton("Run all", 10, btnY1, 100, C.accent)
local eventsBtn = makeButton("Events", 114, btnY1, 100)
local junkyardBtn = makeButton("Junkyard", 218, btnY1, 100)
local playerBtn = makeButton("PlayerData", 322, btnY1, 100)
local copyBtn = makeButton("Copy", 426, btnY1, 104)

local previewBtn = makeButton("Preview parts", 10, btnY2, 100)
local modulesBtn = makeButton("Modules", 114, btnY2, 100)
local carsBtn = makeButton("Cars", 218, btnY2, 100)
local guiBtn = makeButton("GUI dump", 322, btnY2, 100)
local clearBtn = makeButton("Clear", 426, btnY2, 104)

local scroller = Instance.new("ScrollingFrame")
scroller.Position = UDim2.fromOffset(10, 126)
scroller.Size = UDim2.new(1, -20, 1, -136)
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

local lines = {}
local running = true

local function emit(text, color)
	if not running then
		return
	end
	lines[#lines + 1] = tostring(text)
	while #lines > MAX_LINES do
		table.remove(lines, 1)
	end
	out.Text = table.concat(lines, "\n")
	status.Text = tostring(text):sub(1, 90)
	status.TextColor3 = color or C.muted
	print("[Recon] " .. tostring(text))
end

local function section(name)
	if not running then return end
	emit("")
	emit("──────── " .. name .. " ────────")
end

-- ============ probes ============
local function call(remoteName, ...)
	if not running then
		return false
	end
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local folder = remotes and remotes:FindFirstChild("Functions")
	local remote = folder and folder:FindFirstChild(remoteName)
	if not remote then
		emit(remoteName .. " → MISSING", C.bad)
		return false
	end
	local args = table.pack(...)
	local ok, a, b, c = pcall(function()
		return remote:InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not ok then
		emit(remoteName .. " → ERROR " .. tostring(a), C.bad)
		return false
	end
	emit(remoteName .. " →")
	emit("  r1: " .. ser(a))
	if b ~= nil then emit("  r2: " .. ser(b)) end
	if c ~= nil then emit("  r3: " .. ser(c)) end
	return true, a, b, c
end

local function doEvents()
	section("Remotes.Events")
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then emit("no Remotes folder", C.bad) return end
	local events = remotes:FindFirstChild("Events")
	if not events then emit("no Events folder", C.bad) return end
	local names = {}
	for _, child in ipairs(events:GetChildren()) do
		names[#names + 1] = child.ClassName .. " · " .. child.Name
	end
	table.sort(names)
	emit("count: " .. #names)
	for _, n in ipairs(names) do
		if not running then return end
		emit("  " .. n)
	end
end

local function doJunkyard()
	section("GetJunkyard")
	local ok, result = call("GetJunkyard")
	if ok and running then
		local uuid = findUuid(result)
		if uuid then
			uuidBox.Text = uuid
			emit("  detected uuid → " .. uuid, C.ok)
		else
			emit("  no uuid in payload", C.muted)
		end
	end
end

local function doPlayer()
	section("GetPlayerData")
	call("GetPlayerData")
end

local function doPreview()
	section("PreviewJobParts")
	local uuid = uuidBox.Text:gsub("%s", "")
	if #uuid < 30 then
		emit("no uuid — run Junkyard first", C.bad)
		return
	end
	emit("uuid: " .. uuid)
	call("PreviewJobParts", uuid)
end

local function doModules()
	section("ModuleScripts in ReplicatedStorage")
	local seen = 0
	for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
		if not running then return end
		if d:IsA("ModuleScript") then
			seen += 1
			if seen > 120 then
				emit("  … more than 120 modules, truncated")
				break
			end
			local noload = d:GetAttribute("NOLOAD") and " [NOLOAD]" or ""
			local attrs = {}
			for _, a in ipairs(d:GetAttributes()) do
				attrs[#attrs + 1] = a .. "=" .. tostring(d:GetAttribute(a))
			end
			emit("  " .. d:GetFullName() .. noload
				.. (#attrs > 0 and ("  {" .. table.concat(attrs, ", ") .. "}") or ""))
		end
	end
	emit("total modules: " .. seen)
end

local KNOWN_PARTS = {
	wiring = true, intakemanifold = true, exhaustmanifold = true, valvecover = true,
	block = true, engineblock = true, transmission = true, radiator = true, battery = true,
}

local function norm(s)
	return (tostring(s):lower():gsub("[^%a%d]", ""))
end

local function doCars()
	section("Workspace cars / parts")

	local dest = workspace:FindFirstChild("__DESTINATIONS")
	if dest then
		emit("__DESTINATIONS:")
		for _, d in ipairs(dest:GetChildren()) do
			if not running then return end
			local p = d:GetPivot().Position
			emit(("  %s · %s  (%.1f, %.1f, %.1f)"):format(d.ClassName, d.Name, p.X, p.Y, p.Z))
		end
	else
		emit("no __DESTINATIONS", C.muted)
	end

	emit("")
	emit("candidate cars:")

	local found = 0
	for _, d in ipairs(workspace:GetDescendants()) do
		if not running then return end
		if d:IsA("Model") then
			local hits = {}
			for _, sub in ipairs(d:GetDescendants()) do
				if sub:IsA("BasePart") or sub:IsA("Model") or sub:IsA("Tool") then
					if KNOWN_PARTS[norm(sub.Name)] then
						hits[#hits + 1] = sub
					end
				end
			end
			if #hits >= 2 then
				found += 1
				emit("  " .. d:GetFullName() .. "  (" .. #hits .. " parts)")
				for i = 1, math.min(#hits, 20) do
					local p = hits[i]
					local attrs, tags = {}, {}
					for _, a in ipairs(p:GetAttributes()) do
						attrs[#attrs + 1] = a .. "=" .. tostring(p:GetAttribute(a))
					end
					if CollectionService.GetTags then
						local ok, t = pcall(CollectionService.GetTags, CollectionService, p)
						if ok then tags = t end
					end
					local kids = {}
					for _, k in ipairs(p:GetChildren()) do
						kids[#kids + 1] = k.ClassName .. ":" .. k.Name
					end
					emit("     " .. p.ClassName .. " [" .. p.Name .. "]"
						.. (#attrs > 0 and ("  @" .. table.concat(attrs, ",")) or "")
						.. (#tags > 0 and ("  #" .. table.concat(tags, ",")) or "")
						.. (#kids > 0 and ("  > " .. table.concat(kids, ",")) or ""))
				end
				if found >= 4 then
					emit("  … more candidates truncated")
					break
				end
			end
		end
	end

	if found == 0 then
		emit("  none (accept a job first)", C.muted)
	end
end

local function doGui()
	section("PlayerGui contents")
	for _, sg in ipairs(playerGui:GetChildren()) do
		if not running then return end
		if sg:IsA("ScreenGui") then
			local texts, values = {}, {}
			for _, d in ipairs(sg:GetDescendants()) do
				if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
					if d.Text and #d.Text > 0 then
						texts[#texts + 1] = d.Name .. " = " .. d.Text:gsub("\n", " ")
					end
				elseif d:IsA("ValueBase") then
					values[#values + 1] = d.Name .. " = " .. tostring(d.Value)
				end
			end
			emit(sg.Name .. "  (" .. #texts .. " text, " .. #values .. " values)")
			for i = 1, math.min(#texts, 18) do
				emit("   " .. texts[i]:sub(1, 160))
			end
			for i = 1, math.min(#values, 10) do
				emit("   " .. values[i])
			end
		end
	end
end

local function runAll()
	emit("=== RECON " .. os.date("%H:%M:%S") .. " ===")
	emit("place: " .. game.PlaceId .. "  job: " .. game.JobId)
	doEvents()
	if not running then return end
	doJunkyard()
	if not running then return end
	doPlayer()
	if not running then return end
	doPreview()
	if not running then return end
	doModules()
	if not running then return end
	doCars()
	if not running then return end
	doGui()
	if not running then return end
	emit("")
	emit("=== DONE — press Copy ===")
	status.Text = "done"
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
eventsBtn.MouseButton1Click:Connect(guard(doEvents))
junkyardBtn.MouseButton1Click:Connect(guard(doJunkyard))
playerBtn.MouseButton1Click:Connect(guard(doPlayer))
previewBtn.MouseButton1Click:Connect(guard(doPreview))
modulesBtn.MouseButton1Click:Connect(guard(doModules))
carsBtn.MouseButton1Click:Connect(guard(doCars))
guiBtn.MouseButton1Click:Connect(guard(doGui))

local function showFallback(text)
	local overlay = Instance.new("Frame")
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.25
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 30
	overlay.Parent = win

	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(10, 10)
	box.Size = UDim2.new(1, -20, 1, -70)
	box.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
	box.BorderSizePixel = 0
	box.TextColor3 = C.text
	box.Font = Enum.Font.Code
	box.TextSize = 10
	box.MultiLine = true
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextYAlignment = Enum.TextYAlignment.Top
	box.Text = text
	box.ZIndex = 31
	box.Parent = overlay

	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)

	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(0.5, 0, 1, -26)
	close.Size = UDim2.fromOffset(120, 26)
	close.BackgroundColor3 = C.accent
	close.BorderSizePixel = 0
	close.AutoButtonColor = false
	close.Font = Enum.Font.GothamBold
	close.TextSize = 11
	close.TextColor3 = Color3.fromRGB(255, 255, 255)
	close.Text = "Close"
	close.ZIndex = 31
	close.Parent = overlay

	Instance.new("UICorner", close).CornerRadius = UDim.new(0, 7)

	close.MouseButton1Click:Connect(function() overlay:Destroy() end)
end

copyBtn.MouseButton1Click:Connect(function()
	if not running then return end
	local text = table.concat(lines, "\n")
	local ok = pcall(function() setclipboard(text) end)
	if ok then
		copyBtn.Text = "Copied"
		task.delay(1.2, function()
			if copyBtn.Parent then copyBtn.Text = "Copy" end
		end)
		status.Text = "copied " .. #text .. " chars"
		status.TextColor3 = C.ok
	else
		showFallback(text)
	end
end)

clearBtn.MouseButton1Click:Connect(function()
	if not running then return end
	lines = {}
	out.Text = ""
	status.Text = "cleared"
	status.TextColor3 = C.muted
end)

-- ============ close / terminate ============
local closeButton = Instance.new("TextButton")
closeButton.Text = "✕"
closeButton.AnchorPoint = Vector2.new(1, 0.5)
closeButton.Position = UDim2.new(1, -8, 0.5, 0)
closeButton.Size = UDim2.fromOffset(22, 22)
closeButton.BackgroundColor3 = C.surface
closeButton.BorderSizePixel = 0
closeButton.AutoButtonColor = false
closeButton.Font = Enum.Font.GothamBold
closeButton.TextSize = 11
closeButton.TextColor3 = C.muted
closeButton.Parent = head

Instance.new("UICorner", closeButton).CornerRadius = UDim.new(0, 6)

closeButton.MouseEnter:Connect(function()
	closeButton.BackgroundColor3 = C.bad
	closeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
end)

closeButton.MouseLeave:Connect(function()
	closeButton.BackgroundColor3 = C.surface
	closeButton.TextColor3 = C.muted
end)

closeButton.MouseButton1Click:Connect(function()
	running = false
	lines = {}
	print("[Recon] terminated")

	for _, conn in ipairs({
		UserInputService.InputChanged,
	}) do
		-- placeholder, nothing to disconnect explicitly
	end

	pcall(function()
		out.Text = ""
		scroller.CanvasSize = UDim2.new()
	end)

	pcall(function()
		gui.Parent = nil
	end)

	gui:Destroy()
end)

-- ============ dragging ============
local dragging, dragStart, startPos
local dragConnection = nil

local function endDrag()
	dragging = nil
	if dragConnection then
		dragConnection:Disconnect()
		dragConnection = nil
	end
end

head.InputBegan:Connect(function(input)
	if not running then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = win.Position
		endDrag()
		dragging = true
		dragStart = input.Position
		startPos = win.Position

		if dragConnection then
			dragConnection:Disconnect()
		end
		dragConnection = UserInputService.InputChanged:Connect(function(move)
			if not dragging or not running then return end
			if move.UserInputType ~= Enum.UserInputType.MouseMovement
				and move.UserInputType ~= Enum.UserInputType.Touch then return end
			local delta = move.Position - dragStart
			win.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end)

		UserInputService.InputEnded:Connect(function(endInput)
			if endInput.UserInputType == Enum.UserInputType.MouseButton1
				or endInput.UserInputType == Enum.UserInputType.Touch then
				endDrag()
			end
		end)
	end
end)

-- ============ boot ============
emit("Recon ready — press Run all")
emit("every probe is read-only; nothing is bought or accepted")

gui.Parent = playerGui
print("[Recon] ready")