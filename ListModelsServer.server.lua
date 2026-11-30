-- Module Dump GUI · Android-aware · PS Scripts aware
print("[Dump] loading")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local old = playerGui:FindFirstChild("ModuleDumpGui")
if old then old:Destroy() end

local CHUNK_CHARS = 1400
local MAX_PARTS = 6
local VIEW_LIMIT = 20000

local TARGETS = {
	{ label = "CustomerJobCmds",  base = "PS", path = { "Modules", "CustomerJobCmds" } },
	{ label = "CustomerJob",      base = "RS", path = { "Shared", "Types", "CustomerJob" } },
	{ label = "Customer",         base = "RS", path = { "Shared", "Types", "Customer" } },
	{ label = "Locations",        base = "RS", path = { "Shared", "Types", "Locations" } },
	{ label = "CustomerJobParts", base = "RS", path = { "Shared", "CustomerJobParts" } },
	{ label = "EnginePartCmds",   base = "RS", path = { "Shared", "EnginePartCmds" } },
	{ label = "ChassisPartCmds",  base = "RS", path = { "Shared", "ChassisPartCmds" } },
	{ label = "PartCondition",    base = "RS", path = { "Shared", "PartCondition" } },
	{ label = "CarAssembly",      base = "RS", path = { "Shared", "CarAssembly" } },
	{ label = "PartRules",        base = "RS", path = { "Shared", "PartRules" } },
	{ label = "PartDelivery",     base = "RS", path = { "Shared", "PartDelivery" } },
	{ label = "DetachedPart",     base = "RS", path = { "Shared", "DetachedPart" } },
	{ label = "Customers",        base = "RS", path = { "Shared", "Directory", "Customers" } },
	{ label = "WorldTeleport",    base = "PS", path = { "Modules", "WorldTeleport" } },
	{ label = "ClientData",       base = "PS", path = { "Modules", "ClientData" } },
	{ label = "PartInfo",         base = "PS", path = { "Modules", "PartInfo" } },
	{ label = "CarPartCmds",      base = "PS", path = { "Modules", "CarPartCmds" } },
	{ label = "PlayerItemCmds",   base = "PS", path = { "Modules", "PlayerItemCmds" } },
	{ label = "ShopMachines",     base = "RS", path = { "Shared", "ShopMachines" } },
	{ label = "PartRules2",       base = "RS", path = { "Shared", "PartFamilies" } },
	{ label = "ProximityPromptManager", base = "RS", path = { "Shared", "ProximityPromptManager" } },
}

-- auto-discover LocalScripts under PlayerScripts.Scripts
do
	local ps = player:FindFirstChild("PlayerScripts")
	local scriptsFolder = ps and ps:FindFirstChild("Scripts")
	if scriptsFolder then
		for _, child in ipairs(scriptsFolder:GetChildren()) do
			if child:IsA("LocalScript") then
				TARGETS[#TARGETS + 1] = {
					label = "S_" .. child.Name,
					base = "PS",
					path = { "Scripts", child.Name },
				}
			end
		end
	end
end

local function baseOf(name)
	if name == "PS" then
		return player:FindFirstChild("PlayerScripts")
	end
	return ReplicatedStorage
end

local function resolve(base, path)
	local node = baseOf(base)
	if not node then return nil end
	for _, segment in ipairs(path) do
		node = node:FindFirstChild(segment)
		if not node then return nil end
	end
	return node
end

local function readSource(module)
	if not module then
		return nil, "missing"
	end
	if not (module:IsA("ModuleScript") or module:IsA("LocalScript") or module:IsA("Script")) then
		return nil, "not a script (" .. module.ClassName .. ")"
	end

	if type(decompile) == "function" then
		local ok, src = pcall(decompile, module)
		if ok and type(src) == "string" and #src > 0 then
			return src
		end
		if type(getscriptbytecode) == "function" then
			local ok2, bytecode = pcall(getscriptbytecode, module)
			if ok2 and bytecode then
				local ok3, src2 = pcall(decompile, bytecode)
				if ok3 and type(src2) == "string" and #src2 > 0 then
					return src2
				end
			end
		end
	end

	if type(module.Source) == "string" and #module.Source > 0 then
		return module.Source
	end

	return nil, "no source"
end

-- ============ storage ============
local saveDir = nil
local probeLog = {}

local function candidateDirs()
	local out = {}
	local seen = {}

	local function add(p)
		if type(p) == "string" and not seen[p] then
			seen[p] = true
			out[#out + 1] = p
		end
	end

	if type(getworkspace) == "function" then
		local ok, ws = pcall(getworkspace)
		if ok then add(ws) end
	end

	add("/sdcard/Download/JunkyardDump")
	add("/storage/emulated/0/Download/JunkyardDump")
	add("/sdcard/Documents/JunkyardDump")
	add("/storage/emulated/0/Documents/JunkyardDump")
	add("/sdcard/Download")
	add("/storage/emulated/0/Download")
	add("")

	return out
end

local function join(dir, name)
	if dir == "" then return name end
	return dir .. "/" .. name
end

local function ensureDir(dir)
	if dir == "" then return end
	if type(makefolder) == "function" then
		pcall(makefolder, dir)
	end
end

local function probeDir(dir)
	if type(writefile) ~= "function" then
		return false, "no writefile"
	end

	ensureDir(dir)

	local probe = join(dir, ".cj_probe")
	local ok = pcall(writefile, probe, "ok")
	if not ok then
		return false, "write denied"
	end

	if type(readfile) == "function" then
		local ok2, content = pcall(readfile, probe)
		if not ok2 or content ~= "ok" then
			return false, "read back failed"
		end
	end

	if type(isfile) == "function" then
		local ok3, exists = pcall(isfile, probe)
		if ok3 and exists == false then
			return false, "file not found after write"
		end
	end

	pcall(function()
		if type(delfile) == "function" then delfile(probe) end
	end)

	return true, "ok"
end

local function resolveDir(force)
	if saveDir ~= nil and not force then
		return saveDir
	end

	probeLog = {}
	for _, dir in ipairs(candidateDirs()) do
		local ok, why = probeDir(dir)
		probeLog[#probeLog + 1] = ("%s → %s"):format(dir == "" and "(workspace)" or dir, ok and "writable" or why)
		if ok then
			saveDir = dir
			return dir
		end
	end

	saveDir = false
	return false
end

local function saveText(name, text)
	local dir = resolveDir()
	if dir == false then
		return nil, "no writable directory"
	end
	if type(writefile) ~= "function" then
		return nil, "writefile unavailable"
	end
	local path = join(dir, name)
	local ok, err = pcall(writefile, path, text)
	if not ok then
		return nil, tostring(err)
	end
	return path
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
	warn = Color3.fromRGB(255, 200, 90),
	line = Color3.fromRGB(66, 66, 78),
}

local W, H = 700, 520

-- ============ shell ============
local gui = Instance.new("ScreenGui")
gui.Name = "ModuleDumpGui"
gui.ResetOnSpawn = false

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 40, 0, 60)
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
title.Text = "Module Dump"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.new(0, 120, 1, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "idle"
status.Position = UDim2.fromOffset(120, 0)
status.Size = UDim2.new(1, -240, 1, 0)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local function makeButton(text, x, y, w, color, parent)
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
	b.Parent = parent or win
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
	b.MouseLeave:Connect(function() b.BackgroundColor3 = color or C.surface end)
	return b
end

local dumpAllBtn = makeButton("Dump all", 10, 36, 90, C.accent)
local saveBtn = makeButton("Save file", 104, 36, 90)
local copyBtn = makeButton("Copy all", 198, 36, 90)
local whereBtn = makeButton("Where?", 292, 36, 80)
local oneBtn = makeButton("One file", 376, 36, 90)
local stopBtn = makeButton("TERMINATE", W - 110, 36, 100, Color3.fromRGB(120, 40, 40))

-- module list
local listFrame = Instance.new("ScrollingFrame")
listFrame.Position = UDim2.fromOffset(10, 68)
listFrame.Size = UDim2.fromOffset(190, 400)
listFrame.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
listFrame.BorderSizePixel = 0
listFrame.ScrollBarThickness = 4
listFrame.CanvasSize = UDim2.new()
listFrame.Parent = win

Instance.new("UICorner", listFrame).CornerRadius = UDim.new(0, 8)

local lpad = Instance.new("UIPadding", listFrame)
lpad.PaddingTop = UDim.new(0, 6)
lpad.PaddingBottom = UDim.new(0, 6)
lpad.PaddingLeft = UDim.new(0, 6)
lpad.PaddingRight = UDim.new(0, 6)

local llayout = Instance.new("UIListLayout", listFrame)
llayout.Padding = UDim.new(0, 3)
llayout.SortOrder = Enum.SortOrder.LayoutOrder

llayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	listFrame.CanvasSize = UDim2.new(0, 0, 0, llayout.AbsoluteContentSize.Y + 12)
end)

-- viewer
local viewerFrame = Instance.new("ScrollingFrame")
viewerFrame.Position = UDim2.fromOffset(206, 68)
viewerFrame.Size = UDim2.fromOffset(W - 216, 400)
viewerFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
viewerFrame.BorderSizePixel = 0
viewerFrame.ScrollBarThickness = 4
viewerFrame.CanvasSize = UDim2.new()
viewerFrame.Parent = win

Instance.new("UICorner", viewerFrame).CornerRadius = UDim.new(0, 8)

local vpad = Instance.new("UIPadding", viewerFrame)
vpad.PaddingTop = UDim.new(0, 6)
vpad.PaddingBottom = UDim.new(0, 6)
vpad.PaddingLeft = UDim.new(0, 8)
vpad.PaddingRight = UDim.new(0, 8)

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
viewer.Text = "select a module on the left"
viewer.Parent = viewerFrame

viewer:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	viewerFrame.CanvasSize = UDim2.new(0, 0, 0, viewer.AbsoluteSize.Y + 14)
end)

-- parts row
local partsLabel = Instance.new("TextLabel")
partsLabel.Text = "split"
partsLabel.Position = UDim2.fromOffset(10, 476)
partsLabel.Size = UDim2.fromOffset(66, 24)
partsLabel.BackgroundTransparency = 1
partsLabel.Font = Enum.Font.GothamBold
partsLabel.TextSize = 10
partsLabel.TextXAlignment = Enum.TextXAlignment.Left
partsLabel.TextColor3 = C.muted
partsLabel.Parent = win

local partButtons = {}
for i = 1, MAX_PARTS do
	local b = makeButton("P" .. i, 76 + (i - 1) * 72, 476, 68)
	b.TextColor3 = Color3.fromRGB(80, 80, 90)
	b.BackgroundColor3 = Color3.fromRGB(34, 34, 40)
	partButtons[i] = b
end

-- ============ state ============
local running = true
local sources = {}
local rowButtons = {}
local selected = nil
local chunks = {}

local function setStatus(text, color)
	if not running then return end
	status.Text = tostring(text):sub(1, 100)
	status.TextColor3 = color or C.muted
	print("[Dump] " .. tostring(text))
end

local function paintRow(index, color)
	local b = rowButtons[index]
	if not b then return end
	b.TextColor3 = color
end

local function tryClipboard(text)
	local setters = {}
	if type(setclipboard) == "function" then setters[#setters + 1] = setclipboard end
	if type(toclipboard) == "function" then setters[#setters + 1] = toclipboard end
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

local function currentText()
	if selected and sources[selected] then
		return sources[selected]
	end
	return ""
end

local function splitText(text)
	local count = math.clamp(math.ceil(#text / CHUNK_CHARS), 1, MAX_PARTS)
	local per = math.ceil(#text / count)
	local raw = {}
	local start = 1

	while start <= #text do
		local stop = math.min(start + per - 1, #text)
		if stop < #text then
			local nl = text:find("\n", stop, true)
			if nl and nl - start < per * 1.6 then
				stop = nl
			end
		end
		raw[#raw + 1] = text:sub(start, stop)
		start = stop + 1
	end

	local n = #raw
	chunks = {}
	for i, body in ipairs(raw) do
		chunks[i] = ("===== PART %d/%d =====\n"):format(i, n) .. body
	end

	for i, b in ipairs(partButtons) do
		if chunks[i] then
			b.Text = "P" .. i
			b.TextColor3 = C.text
			b.BackgroundColor3 = C.surface
		else
			b.Text = "P" .. i
			b.TextColor3 = Color3.fromRGB(80, 80, 90)
			b.BackgroundColor3 = Color3.fromRGB(34, 34, 40)
		end
	end

	return n
end

local function selectTarget(index)
	if not running then return end
	selected = index
	local target = TARGETS[index]

	for i, b in ipairs(rowButtons) do
		if i == index then
			b.BackgroundColor3 = C.accent
		else
			b.BackgroundColor3 = C.surface
		end
	end

	if sources[index] then
		local src = sources[index]
		viewer.Text = #src > VIEW_LIMIT
			and (src:sub(1, VIEW_LIMIT) .. "\n\n… truncated for display (" .. #src .. " chars total)")
			or src
		setStatus(target.label .. " · " .. #src .. " chars", C.ok)
		splitText(src)
		return
	end

	local module = resolve(target.base, target.path)
	local src, err = readSource(module)
	if not src then
		viewer.Text = "-- " .. target.label .. ": " .. tostring(err)
		paintRow(index, C.bad)
		setStatus(target.label .. " · " .. tostring(err), C.bad)
		return
	end

	sources[index] = src
	paintRow(index, C.ok)
	viewer.Text = #src > VIEW_LIMIT
		and (src:sub(1, VIEW_LIMIT) .. "\n\n… truncated for display (" .. #src .. " chars total)")
		or src
	splitText(src)
	setStatus(target.label .. " · " .. #src .. " chars", C.ok)
end

for index, target in ipairs(TARGETS) do
	local row = Instance.new("TextButton")
	row.LayoutOrder = index
	row.Size = UDim2.new(1, 0, 0, 24)
	row.BackgroundColor3 = C.surface
	row.BorderSizePixel = 0
	row.AutoButtonColor = false
	row.Font = Enum.Font.Gotham
	row.TextSize = 10
	row.TextXAlignment = Enum.TextXAlignment.Left
	row.TextTruncate = Enum.TextTruncate.AtEnd
	row.TextColor3 = C.muted
	row.Text = "  " .. target.label
	row.Parent = listFrame

	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

	local rowPad = Instance.new("UIPadding", row)
	rowPad.PaddingLeft = UDim.new(0, 6)

	row.MouseButton1Click:Connect(function()
		selectTarget(index)
	end)

	rowButtons[index] = row
end

-- ============ dump all ============
dumpAllBtn.MouseButton1Click:Connect(function()
	if not running then return end
	task.spawn(function()
		setStatus("dumping…", C.accent)

		local dir = resolveDir(true)
		if dir == false then
			setStatus("no writable folder — use Copy all", C.bad)
		else
			setStatus("saving to " .. (dir == "" and "executor workspace" or dir), C.accent)
		end

		local okCount, failCount, savedCount = 0, 0, 0
		local combined = {}

		for index, target in ipairs(TARGETS) do
			if not running then return end

			local module = resolve(target.base, target.path)
			local src, err = readSource(module)

			if src then
				sources[index] = src
				paintRow(index, C.ok)
				okCount += 1

				combined[#combined + 1] = ("===== %s ====="):format(target.label)
				combined[#combined + 1] = src

				local path = saveText("cj_" .. target.label .. ".lua", src)
				if path then savedCount += 1 end
			else
				paintRow(index, C.bad)
				failCount += 1
				print("[Dump] " .. target.label .. " · " .. tostring(err))
			end

			task.wait(0.05)
		end

		if #combined > 0 then
			local allPath = saveText("cj_ALL.lua", table.concat(combined, "\n\n"))
			if allPath then
				print("[Dump] combined → " .. allPath)
			end
		end

		setStatus(("ok %d · fail %d · saved %d"):format(okCount, failCount, savedCount), C.ok)

		if selected then
			selectTarget(selected)
		elseif okCount > 0 then
			selectTarget(1)
		end
	end)
end)

-- ============ save selected ============
saveBtn.MouseButton1Click:Connect(function()
	if not running then return end
	local text = currentText()
	if #text == 0 then
		setStatus("nothing selected", C.bad)
		return
	end
	local label = TARGETS[selected].label
	local path, err = saveText("cj_" .. label .. ".lua", text)
	if path then
		setStatus("saved → " .. path, C.ok)
		print("[Dump] saved " .. path)
	else
		setStatus("save failed · " .. tostring(err), C.bad)
	end
end)

-- ============ one file ============
oneBtn.MouseButton1Click:Connect(function()
	if not running then return end
	if #sources == 0 then
		setStatus("dump first", C.warn)
		return
	end

	local combined = {}
	for index, target in ipairs(TARGETS) do
		if sources[index] then
			combined[#combined + 1] = ("===== %s ====="):format(target.label)
			combined[#combined + 1] = sources[index]
		end
	end

	local text = table.concat(combined, "\n\n")
	local path, err = saveText("cj_ALL.lua", text)
	if path then
		setStatus("one file → " .. path, C.ok)
	else
		setStatus("failed · " .. tostring(err), C.bad)
	end
end)

-- ============ where ============
whereBtn.MouseButton1Click:Connect(function()
	if not running then return end

	local dir = resolveDir(true)

	print("")
	print("===== storage =====")
	print("executor:", tostring(getexecutorname and select(2, pcall(getexecutorname)) or "?"))
	for _, line in ipairs(probeLog) do
		print("  " .. line)
	end
	print("chosen:", dir == false and "NONE" or (dir == "" and "(workspace)" or dir))

	if dir and dir ~= "" then
		if type(listfiles) == "function" then
			local ok, files = pcall(listfiles, dir)
			if ok and type(files) == "table" then
				print("files in " .. dir .. ":")
				for _, f in ipairs(files) do
					print("  " .. tostring(f))
				end
			end
		end
		if type(setclipboard) == "function" then
			pcall(setclipboard, dir)
			print("path copied to clipboard")
		end
	end

	if dir == false then
		print("")
		print("no shared storage writable.")
		print("fall back to Copy all / P1-P6, or check the executor's")
		print("storage permission in Android settings.")
		setStatus("no writable folder — copy instead", C.bad)
	elseif dir == "" then
		setStatus("saving to executor workspace", C.warn)
	else
		setStatus("saving to " .. dir, C.ok)
	end
end)

-- ============ copy ============
copyBtn.MouseButton1Click:Connect(function()
	if not running then return end
	local text = currentText()
	if #text == 0 then
		setStatus("nothing selected", C.bad)
		return
	end

	if tryClipboard(text) then
		copyBtn.Text = "Copied"
		setStatus("copied " .. #text .. " chars", C.ok)
	else
		local n = splitText(text)
		copyBtn.Text = "Too long"
		setStatus("use P1–P" .. n, C.warn)
	end

	task.delay(1.5, function()
		if copyBtn.Parent then copyBtn.Text = "Copy all" end
	end)
end)

for i, b in ipairs(partButtons) do
	b.MouseButton1Click:Connect(function()
		if not running then return end
		if #chunks == 0 then
			splitText(currentText())
		end
		local text = chunks[i]
		if not text then
			setStatus("part " .. i .. " empty", C.muted)
			return
		end
		if tryClipboard(text) then
			b.Text = "P" .. i .. " ✓"
			setStatus(("part %d/%d copied · %d chars"):format(i, #chunks, #text), C.ok)
		else
			setStatus("part " .. i .. " blocked · use Save file", C.bad)
		end
		task.delay(1.4, function()
			if b.Parent then b.Text = "P" .. i end
		end)
	end)
end

-- ============ terminate ============
stopBtn.MouseButton1Click:Connect(function()
	if not running then return end
	running = false
	print("[Dump] terminated")
	pcall(function() gui.Parent = nil end)
	gui:Destroy()
end)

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
setStatus("loaded · press Dump all")

local dir = resolveDir(true)
if dir == false then
	print("[Dump] WARNING: no writable storage — use Copy all")
elseif dir == "" then
	print("[Dump] saving to executor workspace (not shared storage)")
else
	print("[Dump] saving to " .. dir)
end

print("[Dump] targets: " .. #TARGETS)
for _, t in ipairs(TARGETS) do
	if t.label:sub(1, 2) == "S_" then
		print("  script found: " .. t.label)
	end
end

selectTarget(1)

gui.Parent = playerGui
print("[Dump] ready")