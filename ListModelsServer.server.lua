-- Module Dump GUI · Android-aware · remote finder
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

local REMOTE_NAMES = {
	"OrderJobParts", "OpenPartDelivery", "PickupLoosePart", "TouchLoosePart",
	"RepairPart", "InstallEngineComponent", "InstallChassisPart",
	"DetachEngineComponent", "DetachChassisPart", "PreviewJobParts",
	"AcceptCustomerJob", "CompleteCustomerJob", "CancelCustomerJob", "DeclineCustomerJob",
	"BuyStorePart", "WithdrawPart", "PickupPart", "StorePart",
}

local TARGETS = {
	{ label = "CustomerJobCmds",  base = "PS", path = { "Modules", "CustomerJobCmds" } },
	{ label = "CustomerJob",      base = "RS", path = { "Shared", "Types", "CustomerJob" } },
	{ label = "Locations",        base = "RS", path = { "Shared", "Types", "Locations" } },
	{ label = "CustomerJobParts", base = "RS", path = { "Shared", "CustomerJobParts" } },
	{ label = "EnginePartCmds",   base = "RS", path = { "Shared", "EnginePartCmds" } },
	{ label = "ChassisPartCmds",  base = "RS", path = { "Shared", "ChassisPartCmds" } },
	{ label = "PartCondition",    base = "RS", path = { "Shared", "PartCondition" } },
	{ label = "CarAssembly",      base = "RS", path = { "Shared", "CarAssembly" } },
	{ label = "PartDelivery",     base = "RS", path = { "Shared", "PartDelivery" } },
	{ label = "DetachedPart",     base = "RS", path = { "Shared", "DetachedPart" } },
	{ label = "WorldTeleport",    base = "PS", path = { "Modules", "WorldTeleport" } },
	{ label = "ClientData",       base = "PS", path = { "Modules", "ClientData" } },
	{ label = "PartInfo",         base = "PS", path = { "Modules", "PartInfo" } },
	{ label = "CarPartCmds",      base = "PS", path = { "Modules", "CarPartCmds" } },
	{ label = "PlayerItemCmds",   base = "PS", path = { "Modules", "PlayerItemCmds" } },
	{ label = "ShopMachines",     base = "RS", path = { "Shared", "ShopMachines" } },
	{ label = "PartFamilies",     base = "RS", path = { "Shared", "PartFamilies" } },
	{ label = "ProximityPromptManager", base = "RS", path = { "Shared", "ProximityPromptManager" } },
}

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

local function isScript(inst)
	return inst:IsA("ModuleScript")
		or inst:IsA("LocalScript")
		or inst:IsA("Script")
end

local function readSource(module)
	if not module then
		return nil, "missing"
	end
	if not isScript(module) then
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

local function lineAt(src, pos)
	local before = src:sub(1, pos):match("([^\n]*)$") or ""
	local after = src:sub(pos):match("^([^\n]*)") or ""
	local line = (before .. after):gsub("^%s+", ""):gsub("%s+$", "")
	return line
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

local dumpAllBtn = makeButton("Dump all", 10, 36, 82, C.accent)
local saveBtn = makeButton("Save", 96, 36, 58)
local copyBtn = makeButton("Copy", 158, 36, 58)
local whereBtn = makeButton("Where?", 220, 36, 62)
local oneBtn = makeButton("One", 286, 36, 52)
local findBtn = makeButton("FIND REMOTES", 342, 36, 108, Color3.fromRGB(60, 100, 60))
local treeBtn = makeButton("Tree", 454, 36, 52)
local stopBtn = makeButton("TERMINATE", 560, 36, 92, Color3.fromRGB(120, 40, 40))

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
viewer.Text = "press FIND REMOTES"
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
	if selected and TARGETS[selected] then
		return sources[TARGETS[selected].label] or ""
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
	local target = TARGETS[index]
	if not target then return end
	selected = index

	for i, b in ipairs(rowButtons) do
		if i == index then
			b.BackgroundColor3 = C.accent
		else
			b.BackgroundColor3 = C.surface
		end
	end

	local key = target.label

	if sources[key] then
		local src = sources[key]
		viewer.Text = #src > VIEW_LIMIT
			and (src:sub(1, VIEW_LIMIT) .. "\n\n… truncated for display (" .. #src .. " chars total)")
			or src
		setStatus(target.label .. " · " .. #src .. " chars", C.ok)
		splitText(src)
		return
	end

	local inst = target.inst
	if not inst and target.base then
		inst = resolve(target.base, target.path)
	end

	local src, err = readSource(inst)
	if not src then
		viewer.Text = "-- " .. target.label .. ": " .. tostring(err)
		paintRow(index, C.bad)
		setStatus(target.label .. " · " .. tostring(err), C.bad)
		return
	end

	sources[key] = src
	paintRow(index, C.ok)
	viewer.Text = #src > VIEW_LIMIT
		and (src:sub(1, VIEW_LIMIT) .. "\n\n… truncated for display (" .. #src .. " chars total)")
		or src
	splitText(src)
	setStatus(target.label .. " · " .. #src .. " chars", C.ok)
end

local function renderList()
	for _, child in ipairs(listFrame:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	rowButtons = {}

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
end

local function addTarget(target, prepend)
	for _, existing in ipairs(TARGETS) do
		if existing.label == target.label then
			return false
		end
	end
	if prepend then
		table.insert(TARGETS, 1, target)
	else
		TARGETS[#TARGETS + 1] = target
	end
	return true
end

local function showText(label, text)
	sources[label] = text
	addTarget({ label = label })
	renderList()
	for i, t in ipairs(TARGETS) do
		if t.label == label then
			selectTarget(i)
			return
		end
	end
end

-- ============ scanning ============
local function collectScripts(node, prefix, out)
	if #out > 900 then return end
	for _, child in ipairs(node:GetChildren()) do
		local path = prefix .. "." .. child.Name
		if isScript(child) then
			out[#out + 1] = { inst = child, path = path, cls = child.ClassName }
		end
		collectScripts(child, path, out)
	end
end

local function buildTreeText()
	local lines = {}
	local count = 0

	local function rec(node, depth)
		if depth > 7 or count > 500 then return end
		for _, child in ipairs(node:GetChildren()) do
			count += 1
			if count > 500 then return end
			local tag
			if isScript(child) then
				tag = "  <" .. child.ClassName .. ">"
			elseif child:IsA("Folder") or child:IsA("ScreenGui") then
				tag = "  (" .. child.ClassName .. ")"
			else
				tag = ""
			end
			lines[#lines + 1] = string.rep("  ", depth) .. child.Name .. tag
			rec(child, depth + 1)
		end
	end

	local ps = player:FindFirstChild("PlayerScripts")
	if ps then
		lines[#lines + 1] = "=== PlayerScripts ==="
		rec(ps, 1)
	end
	local pg = player:FindFirstChild("PlayerGui")
	if pg then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "=== PlayerGui ==="
		rec(pg, 1)
	end

	return table.concat(lines, "\n")
end

local function scanForRemotes()
	if not running then return end

	task.spawn(function()
		setStatus("collecting scripts…", C.accent)

		local scripts = {}
		local ps = player:FindFirstChild("PlayerScripts")
		if ps then collectScripts(ps, "PlayerScripts", scripts) end
		local pg = player:FindFirstChild("PlayerGui")
		if pg then collectScripts(pg, "PlayerGui", scripts) end

		local report = {}
		local hits = {}
		local okCount, failCount = 0, 0

		for i, entry in ipairs(scripts) do
			if not running then return end
			if i % 4 == 0 then
				setStatus(("scanning %d/%d"):format(i, #scripts), C.accent)
				task.wait()
			end

			local src = readSource(entry.inst)
			if src then
				okCount += 1
				local found = {}
				for _, name in ipairs(REMOTE_NAMES) do
					local pos, count = 1, 0
					local samples = {}
					while true do
						local s, e = src:find(name, pos, true)
						if not s then break end
						count += 1
						if #samples < 3 then
							samples[#samples + 1] = lineAt(src, s)
						end
						pos = e + 1
					end
					if count > 0 then
						found[#found + 1] = { name = name, count = count, samples = samples }
					end
				end
				if #found > 0 then
					hits[#hits + 1] = { entry = entry, src = src, found = found }
				end
			else
				failCount += 1
			end
		end

		if not running then return end

		report[#report + 1] = "===== REMOTE SCAN ====="
		report[#report + 1] = ("scripts found: %d"):format(#scripts)
		report[#report + 1] = ("decompiled: %d   failed: %d"):format(okCount, failCount)
		report[#report + 1] = ("scripts with hits: %d"):format(#hits)
		report[#report + 1] = ""

		if #hits == 0 then
			report[#report + 1] = "no remote calls found."
			report[#report + 1] = ""
			report[#report + 1] = "the UI code is probably not under PlayerScripts/PlayerGui,"
			report[#report + 1] = "or decompile is returning nothing for LocalScripts."
		end

		for _, hit in ipairs(hits) do
			report[#report + 1] = ("--- %s  [%s]"):format(hit.entry.path, hit.entry.cls)
			report[#report + 1] = ("    chars: %d"):format(#hit.src)
			for _, f in ipairs(hit.found) do
				report[#report + 1] = ("    %s  x%d"):format(f.name, f.count)
				for _, s in ipairs(f.samples) do
					report[#report + 1] = "      | " .. s:sub(1, 200)
				end
			end
			report[#report + 1] = ""
		end

		local text = table.concat(report, "\n")
		sources["SCAN"] = text

		-- add each hit script as a selectable target
		local firstHitLabel = nil
		for _, hit in ipairs(hits) do
			local label = "HIT_" .. hit.entry.path
				:gsub("^PlayerScripts%.", "PS_")
				:gsub("^PlayerGui%.", "PG_")
				:gsub("[^%w_]", "_")
			sources[label] = hit.src
			addTarget({ label = label, inst = hit.entry.inst }, true)
			firstHitLabel = firstHitLabel or label
		end

		addTarget({ label = "SCAN" }, true)
		renderList()

		viewer.Text = text
		splitText(text)
		setStatus(("scan done · %d hits"):format(#hits), #hits > 0 and C.ok or C.bad)

		for i, t in ipairs(TARGETS) do
			if t.label == "SCAN" then
				selected = i
				selectTarget(i)
				break
			end
		end
	end)
end

-- ============ build list ============
renderList()

-- ============ dump all ============
dumpAllBtn.MouseButton1Click:Connect(function()
	if not running then return end
	task.spawn(function()
		setStatus("dumping…", C.accent)

		local dir = resolveDir(true)
		if dir == false then
			setStatus("no writable folder — use Copy", C.bad)
		else
			setStatus("saving to " .. (dir == "" and "executor workspace" or dir), C.accent)
		end

		local okCount, failCount, savedCount = 0, 0, 0
		local combined = {}

		for index, target in ipairs(TARGETS) do
			if not running then return end
			if target.label == "SCAN" or target.label == "TREE" then
				continue
			end

			local inst = target.inst
			if not inst and target.base then
				inst = resolve(target.base, target.path)
			end

			local src, err = readSource(inst)

			if src then
				sources[target.label] = src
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
	local label = TARGETS[selected] and TARGETS[selected].label or "out"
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
	local combined = {}
	for _, target in ipairs(TARGETS) do
		local src = sources[target.label]
		if src then
			combined[#combined + 1] = ("===== %s ====="):format(target.label)
			combined[#combined + 1] = src
		end
	end
	if #combined == 0 then
		setStatus("nothing loaded", C.warn)
		return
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
		setStatus("no writable folder — copy instead", C.bad)
	elseif dir == "" then
		setStatus("saving to executor workspace", C.warn)
	else
		setStatus("saving to " .. dir, C.ok)
	end
end)

-- ============ find remotes ============
findBtn.MouseButton1Click:Connect(function()
	if not running then return end
	findBtn.Text = "scanning…"
	task.delay(0.1, function()
		if running and findBtn.Parent then findBtn.Text = "FIND REMOTES" end
	end)
	scanForRemotes()
end)

-- ============ tree ============
treeBtn.MouseButton1Click:Connect(function()
	if not running then return end
	local text = buildTreeText()
	print("")
	print(text)
	print("")
	showText("TREE", text)
	setStatus("tree built", C.ok)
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
		if copyBtn.Parent then copyBtn.Text = "Copy" end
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
			setStatus("part " .. i .. " blocked · use Save", C.bad)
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
setStatus("loaded")

local dir = resolveDir(true)
if dir == false then
	print("[Dump] WARNING: no writable storage — use Copy")
elseif dir == "" then
	print("[Dump] saving to executor workspace")
else
	print("[Dump] saving to " .. dir)
end

-- boot tree of PlayerScripts so the structure is visible immediately
do
	local lines = {}
	local ps = player:FindFirstChild("PlayerScripts")
	if ps then
		local function rec(node, depth)
			if depth > 5 then return end
			for _, child in ipairs(node:GetChildren()) do
				local mark = isScript(child) and " *" or ""
				print(string.rep("  ", depth) .. child.Name .. " (" .. child.ClassName .. ")" .. mark)
				rec(child, depth + 1)
			end
		end
		print("[Dump] ===== PlayerScripts tree =====")
		rec(ps, 1)
	end
end

print("[Dump] targets: " .. #TARGETS)

gui.Parent = playerGui
print("[Dump] ready")