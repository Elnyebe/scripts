-- Job Loop GUI
print("[JobLoop] loading")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local old = playerGui:FindFirstChild("JobLoopGui")
if old then old:Destroy() end

local PS = player:WaitForChild("PlayerScripts")
local Modules = PS:WaitForChild("Modules")
local Shared = RS:FindFirstChild("Shared")
local Directory = Shared and Shared:FindFirstChild("Directory")

local function reqScript(parent, name)
	if not parent then return nil end
	local c = parent:FindFirstChild(name)
	if not c then return nil end
	local ok, m = pcall(require, c)
	if ok and typeof(m) == "table" then return m end
	return nil
end

local ClientData    = reqScript(Modules, "ClientData")
local PartInfo      = reqScript(Modules, "PartInfo") or reqScript(Modules, "CarPartCmds")
local EnginePartCmds= reqScript(Shared, "EnginePartCmds")
local PartCondition = reqScript(Shared, "PartCondition")
local CarAssembly   = reqScript(Shared, "CarAssembly")
local ShopMachines  = reqScript(Shared, "ShopMachines")
local DetachedPart  = reqScript(Shared, "DetachedPart")
local PartFamilies  = reqScript(Shared, "PartFamilies")
local Engines       = reqScript(Directory, "Engines")

local RemotesRoot = RS:FindFirstChild("Remotes")
local RFunctions = RemotesRoot and RemotesRoot:FindFirstChild("Functions")
local REvents = RemotesRoot and RemotesRoot:FindFirstChild("Events")

-- ============ logging ============
local LOG_MAX = 300
local logLines = {}

local function log(msg)
	local line = ("[%s] %s"):format(os.date("%H:%M:%S"), tostring(msg))
	logLines[#logLines + 1] = line
	if #logLines > LOG_MAX then
		table.remove(logLines, 1)
	end
	print("[JobLoop] " .. line)
end

-- ============ remotes ============
local function call(name, ...)
	if not RFunctions then return false, "no Remotes.Functions" end
	local f = RFunctions:FindFirstChild(name)
	if not f then return false, "no remote " .. name end
	local args = table.pack(...)
	local ok, a, b = pcall(function()
		return f:InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not ok then return false, tostring(a) end
	return a, b
end

local function fire(name, ...)
	if not REvents then return false, "no Remotes.Events" end
	local e = REvents:FindFirstChild(name)
	if not e then return false, "no event " .. name end
	local args = table.pack(...)
	pcall(function()
		e:FireServer(table.unpack(args, 1, args.n))
	end)
	return true
end

-- ============ data ============
local function getData()
	if not ClientData or not ClientData.Get then return nil end
	local ok, d = pcall(ClientData.Get, true)
	if ok and typeof(d) == "table" then return d end
	return nil
end

local function toList(t)
	local out = {}
	if typeof(t) ~= "table" then return out end
	for _, v in ipairs(t) do out[#out + 1] = v end
	if #out == 0 then
		for _, v in pairs(t) do
			if typeof(v) == "table" then out[#out + 1] = v end
		end
	end
	return out
end

local function vehicleName(j)
	local v = j and j.Vehicle
	if typeof(v) ~= "table" then return "?" end
	return v.DisplayName or v.Id or "?"
end

local function shortest(n)
	n = tonumber(n) or 0
	if n >= 3600 then return ("%dh %dm"):format(math.floor(n / 3600), math.floor((n % 3600) / 60)) end
	if n >= 60 then return ("%dm %ds"):format(math.floor(n / 60), math.floor(n % 60)) end
	return ("%ds"):format(math.floor(n))
end

-- ============ car / parts ============
local function findJobCar(jobId)
	for _, m in ipairs(CollectionService:GetTagged("CustomerJobCar")) do
		if m:IsA("Model") and m:GetAttribute("CustomerJobId") == jobId then
			return m
		end
	end
	return nil
end

local function findLooseParts(filterJobId)
	local out = {}
	local tags = { "EnginePart", "WheelModel", "RemovableBodyPanel", "ChassisPart", "BodyKit" }
	if PartFamilies and typeof(PartFamilies.RepairableTags) == "table" then
		tags = PartFamilies.RepairableTags
	end
	local seen = {}
	for _, tag in ipairs(tags) do
		for _, m in ipairs(CollectionService:GetTagged(tag)) do
			if not seen[m] and (filterJobId == nil or m:GetAttribute("CustomerJobId") == filterJobId) then
				seen[m] = true
				out[#out + 1] = m
			end
		end
	end
	return out
end

local function findDeliveryBox()
	local boxes = CollectionService:GetTagged("PartDeliveryBox")
	local best = nil
	for _, b in ipairs(boxes) do
		if b:GetAttribute("DeliveryId") ~= nil then
			if not best then
				best = b
			elseif (tonumber(b:GetAttribute("DespawnAt")) or 0) > (tonumber(best:GetAttribute("DespawnAt")) or 0) then
				best = b
			end
		end
	end
	return best
end

local function machineModels()
	local out = {}
	local missing = Workspace:FindFirstChild("__DEBRIS")
	local interiors = missing and missing:FindFirstChild("PlayerShopInteriors")
	if not interiors then return out end
	for _, shop in ipairs(interiors:GetChildren()) do
		local mf = shop:FindFirstChild("_MACHINES")
		if mf then
			for _, m in ipairs(mf:GetChildren()) do
				if m:IsA("Model") then out[#out + 1] = m end
			end
		end
	end
	return out
end

local function machineForFactor(factor)
	for _, m in ipairs(machineModels()) do
		local def = ShopMachines and ShopMachines.Get and ShopMachines.Get(m.Name)
		if def and def.Factor == factor then
			return m, def
		end
	end
	return nil, nil
end

local function inventory()
	local d = getData()
	if not d then return {} end
	return toList(d.Inventory)
end

local function itemCategory(item)
	if PartInfo and PartInfo.CategoryOf then
		local ok, c = pcall(PartInfo.CategoryOf, item)
		if ok and c then return c end
	end
	local id = item.ItemId or ""
	local base = id:match("^(.-)%-stock$")
	if base then
		local seg = base:match("([^%-]+)$")
		if seg then return seg:gsub("^%l", string.upper) end
	end
	return nil
end

local function itemEngine(item)
	if PartInfo and PartInfo.GetEngineId then
		local ok, e = pcall(PartInfo.GetEngineId, item)
		if ok then return e end
	end
	return item.Metadata and item.Metadata.EngineId
end

local function isScrapped(category, damage)
	if PartCondition and PartCondition.IsScrapped then
		local ok, r = pcall(PartCondition.IsScrapped, category, damage)
		if ok then return r end
	end
	return (damage or 100) < 15
end

local function jobEngineId(job)
	local md = job and job.Vehicle and job.Vehicle.Metadata
	if typeof(md) ~= "table" then return nil end
	local lo = md.Loadout
	if typeof(lo) ~= "table" then return nil end
	return lo.EngineId
end

-- ============ palette ============
local C = {
	bg = Color3.fromRGB(18, 18, 22),
	header = Color3.fromRGB(30, 30, 36),
	panel = Color3.fromRGB(26, 26, 32),
	surface = Color3.fromRGB(44, 44, 54),
	hover = Color3.fromRGB(62, 62, 76),
	text = Color3.fromRGB(238, 238, 244),
	muted = Color3.fromRGB(148, 148, 162),
	accent = Color3.fromRGB(96, 126, 255),
	ok = Color3.fromRGB(92, 214, 132),
	bad = Color3.fromRGB(226, 74, 74),
	warn = Color3.fromRGB(250, 200, 96),
	line = Color3.fromRGB(64, 64, 78),
}

local W, H = 720, 540
local SIDEBAR = 104

local gui = Instance.new("ScreenGui")
gui.Name = "JobLoopGui"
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
local stroke = Instance.new("UIStroke", win)
stroke.Color = C.line
stroke.Thickness = 1
stroke.Transparency = 0.3

-- header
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
title.Text = "JOB LOOP"
title.Position = UDim2.fromOffset(14, 0)
title.Size = UDim2.fromOffset(120, 32)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "idle"
status.Position = UDim2.fromOffset(130, 0)
status.Size = UDim2.new(1, -260, 1, 0)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local function setStatus(t, color)
	status.Text = tostring(t):sub(1, 120)
	status.TextColor3 = color or C.muted
end

-- button factory
local function button(text, parent, x, y, w, h, color, cb)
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
	b.MouseEnter:Connect(function() if b.BackgroundColor3 ~= (color or C.surface) then return end b.BackgroundColor3 = C.hover end)
	b.MouseLeave:Connect(function() b.BackgroundColor3 = color or C.surface end)
	if cb then b.MouseButton1Click:Connect(cb) end
	return b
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

local stopBtn = button("X", head, W - 40, 6, 26, 20, Color3.fromRGB(120, 40, 40))
stopBtn.TextSize = 12

-- sidebar
local sidebar = Instance.new("Frame")
sidebar.Position = UDim2.fromOffset(10, 40)
sidebar.Size = UDim2.fromOffset(SIDEBAR, H - 50)
sidebar.BackgroundColor3 = C.panel
sidebar.BorderSizePixel = 0
sidebar.Parent = win
Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 8)

local tabNames = { "JOB", "PARTS", "INSTALL", "REPAIR", "TRAVEL", "LOG" }
local tabs = {}
local tabButtons = {}

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(10 + SIDEBAR + 8, 40)
content.Size = UDim2.fromOffset(W - SIDEBAR - 28, H - 50)
content.BackgroundColor3 = C.panel
content.BorderSizePixel = 0
content.Parent = win
Instance.new("UICorner", content).CornerRadius = UDim.new(0, 8)

for i, name in ipairs(tabNames) do
	local t = Instance.new("Frame")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Visible = (i == 1)
	t.Parent = content
	tabs[name] = t

	local b = button(name, sidebar, 8, 8 + (i - 1) * 32, SIDEBAR - 16, 26, C.surface)
	tabButtons[name] = b
	b.MouseButton1Click:Connect(function()
		for k, tab in pairs(tabs) do
			tab.Visible = (k == name)
			tabButtons[k].BackgroundColor3 = (k == name) and C.accent or C.surface
		end
	end)
	if i == 1 then b.BackgroundColor3 = C.accent end
end

-- ============ JOB TAB ============
local jobTab = tabs["JOB"]
local offersFrame = Instance.new("ScrollingFrame")
offersFrame.Position = UDim2.fromOffset(10, 10)
offersFrame.Size = UDim2.new(1, -20, 0, 170)
offersFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
offersFrame.BorderSizePixel = 0
offersFrame.ScrollBarThickness = 4
offersFrame.CanvasSize = UDim2.new()
offersFrame.Parent = jobTab
Instance.new("UICorner", offersFrame).CornerRadius = UDim.new(0, 8)

local offersLayout = Instance.new("UIListLayout", offersFrame)
offersLayout.Padding = UDim.new(0, 3)
offersLayout.SortOrder = Enum.SortOrder.LayoutOrder
offersLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	offersFrame.CanvasSize = UDim2.new(0, 0, 0, offersLayout.AbsoluteContentSize.Y + 10)
end)

local activeLabel = label(jobTab, "no active job", 12, 190, W - SIDEBAR - 50, 120, C.text)
local taskLabel = label(jobTab, "", 12, 300, W - SIDEBAR - 50, 120, C.muted)

button("Refresh", jobTab, 12, 430, 90, 26, C.accent, function() end)
button("Accept best", jobTab, 108, 430, 110, 26, Color3.fromRGB(50, 110, 70))
button("Complete", jobTab, 224, 430, 90, 26, Color3.fromRGB(50, 90, 130))
button("Cancel", jobTab, 320, 430, 80, 26, Color3.fromRGB(110, 50, 50))

-- ============ PARTS TAB ============
local partsTab = tabs["PARTS"]
local partsInfo = label(partsTab, "Preview a job to see its parts.", 12, 12, W - SIDEBAR - 50, 200, C.text)
button("Preview", partsTab, 12, 220, 100, 28, C.accent)
button("Order", partsTab, 118, 220, 100, 28, Color3.fromRGB(50, 110, 70))
button("Open box", partsTab, 224, 220, 100, 28, Color3.fromRGB(50, 90, 130))
button("Pickup loose", partsTab, 330, 220, 110, 28, Color3.fromRGB(90, 80, 50))
local partsLog = label(partsTab, "", 12, 260, W - SIDEBAR - 50, 190, C.muted)

-- ============ INSTALL TAB ============
local installTab = tabs["INSTALL"]
local installPlan = label(installTab, "Plan an install.", 12, 12, W - SIDEBAR - 50, 300, C.text)
button("Plan", installTab, 12, 330, 100, 28, C.accent)
button("Install all", installTab, 118, 330, 120, 28, Color3.fromRGB(50, 110, 70))
local installLog = label(installTab, "", 12, 370, W - SIDEBAR - 50, 110, C.muted)

-- ============ REPAIR TAB ============
local repairTab = tabs["REPAIR"]
local repairList = label(repairTab, "Scan to see part condition.", 12, 12, W - SIDEBAR - 50, 300, C.text)
button("Scan", repairTab, 12, 330, 100, 28, C.accent)
button("Repair all", repairTab, 118, 330, 110, 28, Color3.fromRGB(50, 110, 70))
button("Dock parts", repairTab, 234, 330, 110, 28, Color3.fromRGB(90, 80, 50))
local repairLog = label(repairTab, "", 12, 370, W - SIDEBAR - 50, 110, C.muted)

-- ============ TRAVEL TAB ============
local travelTab = tabs["TRAVEL"]
local places = {
	"YourGarage", "PartsStore", "PerformanceShop", "PaintShop",
	"WheelStore", "Auctions", "Dealership", "Junkyard",
	"DragStrip", "HighEndBuyer",
}
for i, name in ipairs(places) do
	local col = (i - 1) % 3
	local row = math.floor((i - 1) / 3)
	button(name, travelTab, 12 + col * 180, 12 + row * 36, 168, 30, C.surface, function() end)
end
local travelLog = label(travelTab, "TravelToLocation(name) — name must match Types.Locations key.", 12, 170, W - SIDEBAR - 50, 40, C.muted)

-- ============ LOG TAB ============
local logTab = tabs["LOG"]
local logFrame = Instance.new("ScrollingFrame")
logFrame.Position = UDim2.fromOffset(10, 10)
logFrame.Size = UDim2.new(1, -20, 1, -60)
logFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
logFrame.BorderSizePixel = 0
logFrame.ScrollBarThickness = 4
logFrame.CanvasSize = UDim2.new()
logFrame.Parent = logTab
Instance.new("UICorner", logFrame).CornerRadius = UDim.new(0, 8)

local logLabel = label(logFrame, "", 8, 6, W - SIDEBAR - 46, 4000, C.text, 10)
logLabel.AutomaticSize = Enum.AutomaticSize.Y
logLabel.Size = UDim2.new(1, -16, 0, 0)
logFrame.CanvasSize = UDim2.new(0, 0, 0, 4000)

local logText = Instance.new("TextButton")
logText.Size = UDim2.new(1, -20, 0, 26)
logText.Position = UDim2.new(0, 10, 1, -36)
logText.BackgroundColor3 = C.accent
logText.BorderSizePixel = 0
logText.Font = Enum.Font.GothamBold
logText.TextSize = 10
logText.TextColor3 = C.text
logText.Text = "Copy log"
logText.Parent = logTab
Instance.new("UICorner", logText).CornerRadius = UDim.new(0, 6)

local function refreshLog()
	logLabel.Text = #logLines == 0 and "(empty)" or table.concat(logLines, "\n")
	local sz = logLabel.TextBounds.Y + 20
	logFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(sz, 10))
end

local function tryClipboard(text)
	if type(setclipboard) == "function" then
		local ok = pcall(setclipboard, text)
		if ok then return true end
	end
	if type(toclipboard) == "function" then
		local ok = pcall(toclipboard, text)
		if ok then return true end
	end
	return false
end

logText.MouseButton1Click:Connect(function()
	local text = table.concat(logLines, "\n")
	if tryClipboard(text) then
		logText.Text = "Copied " .. #text
	else
		logText.Text = "clipboard blocked"
	end
	task.delay(1.5, function()
		if logText.Parent then logText.Text = "Copy log" end
	end)
end)

-- ============ state ============
local state = {
	job = nil,
	preview = nil,
	orderAt = 0,
	orderSeconds = 0,
	plan = {},
	busy = false,
}

local function refreshAll()
	refreshLog()

	local d = getData()
	if not d then
		setStatus("no ClientData", C.bad)
		return
	end
	local cj = d.CustomerJobs
	if typeof(cj) ~= "table" then
		setStatus("no CustomerJobs", C.bad)
		return
	end

	-- offers
	for _, ch in ipairs(offersFrame:GetChildren()) do
		if ch:IsA("TextButton") or ch:IsA("Frame") then ch:Destroy() end
	end

	local offers = toList(cj.Offers)
	table.sort(offers, function(a, b)
		return (tonumber(a.Payment) or 0) > (tonumber(b.Payment) or 0)
	end)

	for i, off in ipairs(offers) do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -8, 0, 28)
		row.BackgroundColor3 = C.surface
		row.BorderSizePixel = 0
		row.Parent = offersFrame
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

		local t = label(row, ("%s  $%s"):format(vehicleName(off), tostring(off.Payment or "?")), 8, 5, 260, 18, C.text)
		t.TextSize = 11

		local b = button("Accept", row, 300, 3, 70, 22, C.accent)
		b.MouseButton1Click:Connect(function()
			if state.busy then return end
			state.busy = true
			log(("Accept %s (%s)"):format(vehicleName(off), tostring(off.Id)))
			local ok, err = call("AcceptCustomerJob", off.Id)
			log("  → " .. tostring(ok) .. " " .. tostring(err))
			task.wait(0.6)
			state.busy = false
			refreshAll()
		end)
	end

	-- active
	local active = toList(cj.ActiveJobs)
	state.job = active[1]

	local lines = {}
	if state.job then
		local j = state.job
		lines[#lines + 1] = ("Job: %s"):format(tostring(j.Id))
		lines[#lines + 1] = ("Customer: %s"):format(tostring(j.CustomerName or "?"))
		lines[#lines + 1] = ("Vehicle: %s  (%s)"):format(vehicleName(j), tostring(j.Vehicle and j.Vehicle.Id))
		lines[#lines + 1] = ("Payment: $%s"):format(tostring(j.Payment or "?"))
		lines[#lines + 1] = ("Engine: %s"):format(tostring(jobEngineId(j) or "?"))
		lines[#lines + 1] = ("Status: %s"):format(tostring(j.Status or "?"))
		if j.NextOfferAt then
			lines[#lines + 1] = ("Next offer in: %s"):format(shortest((j.NextOfferAt or 0) - os.time()))
		end
	else
		lines[#lines + 1] = "No active job."
		if cj.NextOfferAt then
			lines[#lines + 1] = ("Next offer in: %s"):format(shortest((cj.NextOfferAt or 0) - os.time()))
		end
		lines[#lines + 1] = ("Completed: %s"):format(tostring(cj.CompletedCount or "?"))
	end
	lines[#lines + 1] = ("Offers: %d"):format(#offers)
	activeLabel.Text = table.concat(lines, "\n")

	local tl = {}
	if state.job then
		for i, task in ipairs(toList(state.job.Tasks)) do
			local mark = task.IsComplete and "✓" or "·"
			tl[#tl + 1] = ("%s %-28s %s"):format(
				mark,
				tostring(task.Type or "?"),
				tostring(task.Target or task.Description or "")
			)
		end
	end
	taskLabel.Text = #tl > 0 and table.concat(tl, "\n") or ""

	-- parts tab inventory summary
	local inv = inventory()
	local counts = {}
	for _, item in ipairs(inv) do
		local c = item.Class or "?"
		counts[c] = (counts[c] or 0) + 1
	end
	local ps = {}
	for c, n in pairs(counts) do ps[#ps + 1] = ("%s ×%d"):format(c, n) end
	table.sort(ps)
	if not state.preview then
		partsInfo.Text = ("Inventory: %d\n%s"):format(#inv, table.concat(ps, "  "))
	end

	setStatus(state.job and ("active: " .. vehicleName(state.job)) or "waiting for offer", C.ok)
end

-- ============ actions ============
local acceptBestBtn = nil

local function doAcceptBest()
	local d = getData()
	if not d then return end
	local offers = toList(d.CustomerJobs and d.CustomerJobs.Offers)
	if #offers == 0 then
		log("no offers to accept")
		return
	end
	table.sort(offers, function(a, b)
		return (tonumber(a.Payment) or 0) > (tonumber(b.Payment) or 0)
	end)
	local off = offers[1]
	log(("accept best: %s $%s"):format(vehicleName(off), tostring(off.Payment)))
	local ok, err = call("AcceptCustomerJob", off.Id)
	log("  → " .. tostring(ok) .. " " .. tostring(err))
	task.wait(0.8)
	refreshAll()
end

local function doComplete()
	if not state.job then
		log("no active job")
		return
	end
	local j = state.job
	local missing = {}
	if CarAssembly and CarAssembly.GetMissing and j.Vehicle then
		local ok, m = pcall(CarAssembly.GetMissing, j.Vehicle.Id, j.Vehicle.Metadata)
		if ok and typeof(m) == "table" then missing = m end
	end
	if #missing > 0 then
		log("missing parts: " .. table.concat(missing, ", "))
		log("completion blocked — car incomplete")
		return
	end
	log("completing " .. tostring(j.Id))
	local ok, err = call("CompleteCustomerJob", j.Id)
	log("  → " .. tostring(ok) .. " " .. tostring(err))
	task.wait(0.8)
	refreshAll()
end

local function doCancel()
	if not state.job then return end
	log("cancelling " .. tostring(state.job.Id))
	local ok, err = call("CancelCustomerJob", state.job.Id)
	log("  → " .. tostring(ok) .. " " .. tostring(err))
	task.wait(0.8)
	refreshAll()
end

local function doPreview()
	if not state.job then
		partsLog.Text = "no active job"
		return
	end
	log("preview " .. tostring(state.job.Id))
	local ok, res = call("PreviewJobParts", state.job.Id)
	log("  → " .. tostring(ok) .. " " .. tostring(typeof(res) == "table" and "table" or res))
	if ok and typeof(res) == "table" then
		state.preview = res
		local lines = {}
		lines[#lines + 1] = ("Job: %s"):format(tostring(res.JobLabel or "?"))
		lines[#lines + 1] = ("Seconds: %s"):format(shortest(res.Seconds))
		lines[#lines + 1] = ("Total: $%s"):format(tostring(res.Total or 0))
		lines[#lines + 1] = ("Owned %s · OnTheWay %s · Unavailable %s"):format(
			tostring(res.Owned or 0), tostring(res.OnTheWay or 0), tostring(res.Unavailable or 0))
		lines[#lines + 1] = ""
		for _, item in ipairs(toList(res.Items)) do
			lines[#lines + 1] = ("· %-24s %-16s %s"):format(
				tostring(item.Name or "?"),
				tostring(item.Fits or ""),
				item.Free and "FREE" or ("$" .. tostring(item.Price or 0))
			)
		end
		partsInfo.Text = table.concat(lines, "\n")
	else
		partsLog.Text = "Preview: " .. tostring(res)
	end
end

local function doOrder()
	if not state.job then
		partsLog.Text = "no active job"
		return
	end
	log("order parts " .. tostring(state.job.Id))
	local ok, res = call("OrderJobParts", state.job.Id)
	log("  → " .. tostring(ok) .. " " .. tostring(typeof(res) == "table" and "table" or res))
	if ok and typeof(res) == "table" then
		state.orderAt = os.clock()
		state.orderSeconds = tonumber(res.Seconds) or 30
		partsLog.Text = ("Ordered %s part(s). ETA %s."):format(
			tostring(res.Count or "?"), shortest(state.orderSeconds))
	else
		partsLog.Text = "Order: " .. tostring(res)
	end
end

local function doOpenBox()
	local box = findDeliveryBox()
	if not box then
		partsLog.Text = "no delivery box found"
		log("open box: none tagged")
		return
	end
	local id = box:GetAttribute("DeliveryId")
	log("open box " .. tostring(id))
	local ok, res = call("OpenPartDelivery", id)
	log("  → " .. tostring(ok) .. " " .. tostring(typeof(res) == "table" and "table" or res))
	if ok and typeof(res) == "table" then
		local lines = {}
		for _, item in ipairs(toList(res.Items)) do
			lines[#lines + 1] = ("· %s%s%s"):format(
				tostring(item.Name or "?"),
				item.Free and "  FREE" or "",
				item.OnFloor and "  (on floor)" or "  (inventory)"
			)
		end
		partsLog.Text = table.concat(lines, "\n")
	else
		partsLog.Text = "Open: " .. tostring(res)
	end
end

local function doPickup()
	local loose = findLooseParts()
	if #loose == 0 then
		partsLog.Text = "no loose parts found"
		return
	end
	local lines = {}
	for _, m in ipairs(loose) do
		local ok, res = call("PickupLoosePart", m)
		if not ok or res ~= true then
			local ok2, res2 = call("PickupLoosePart", m.Name)
			ok, res = ok2, res2
		end
		lines[#lines + 1] = ("%s → %s"):format(m.Name, tostring(res))
		log(("pickup %s → %s"):format(m.Name, tostring(res)))
		task.wait(0.3)
	end
	partsLog.Text = table.concat(lines, "\n")
end

local function doPlan()
	if not state.job then
		installPlan.Text = "no active job"
		return
	end
	local j = state.job
	local engineId = jobEngineId(j)
	local inv = inventory()
	local tasks = toList(j.Tasks)
	local plan = {}
	local lines = {}

	lines[#lines + 1] = ("Engine: %s"):format(tostring(engineId or "?"))
	lines[#lines + 1] = ""

	for _, task in ipairs(tasks) do
		local ttype = tostring(task.Type or "")
		if task.IsComplete then
			lines[#lines + 1] = ("✓ %s %s"):format(ttype, tostring(task.Target or ""))
		elseif ttype == "InstallEngineComponent" or ttype == "ReplaceBodyPanel" then
			local cat = task.Target
			local pick = nil
			for _, item in ipairs(inv) do
				local ic = itemCategory(item)
				local dmg = item.Metadata and item.Metadata.Damage or 100
				local eng = itemEngine(item)
				local engOk = (engineId == nil or eng == nil or eng == engineId)
				if ic == cat and engOk and not isScrapped(cat, dmg) then
					if not pick or (item.Metadata and item.Metadata.Damage or 0) > (pick.Metadata and pick.Metadata.Damage or 0) then
						pick = item
					end
				end
			end
			if pick then
				plan[#plan + 1] = { task = task, item = pick }
				lines[#lines + 1] = ("· %-18s → %s (dmg %s)"):format(
					tostring(cat), tostring(pick.ItemId), tostring(pick.Metadata and pick.Metadata.Damage or "?"))
			else
				lines[#lines + 1] = ("· %-18s → MISSING"):format(tostring(cat))
			end
		else
			lines[#lines + 1] = ("· %s %s"):format(ttype, tostring(task.Target or ""))
		end
	end

	state.plan = plan
	installPlan.Text = table.concat(lines, "\n")
end

local function doInstallAll()
	if #state.plan == 0 then
		doPlan()
	end
	if #state.plan == 0 then
		installLog.Text = "nothing to install"
		return
	end
	local j = state.job
	local car = j and findJobCar(j.Id)
	if not car then
		installLog.Text = "job car not found (tag CustomerJobCar)"
		log("install: no car")
		return
	end

	local done, failed = 0, 0
	local lines = {}

	for _, entry in ipairs(state.plan) do
		local item = entry.item
		local category = entry.task.Target

		local ok, res = call("InstallEngineComponent", car, item, nil)
		if not ok or res ~= true then
			local ok2, res2 = call("InstallEngineComponent", car, item.UUID, nil)
			if ok2 and res2 == true then ok, res = ok2, res2 end
		end
		if ok and res == true then
			done += 1
			lines[#lines + 1] = ("✓ %s"):format(tostring(category))
			log(("install %s → ok"):format(tostring(category)))
		else
			failed += 1
			lines[#lines + 1] = ("✗ %s → %s"):format(tostring(category), tostring(res))
			log(("install %s → %s"):format(tostring(category), tostring(res)))
		end
		task.wait(0.45)
	end

	installLog.Text = ("installed %d · failed %d\n"):format(done, failed) .. table.concat(lines, "\n")
	refreshAll()
end

local function scanRepairs()
	if not state.job then
		repairList.Text = "no active job"
		return
	end
	local car = findJobCar(state.job.Id)
	local lines = {}
	local count = 0

	local seen = {}
	local function addEntry(inst)
		if seen[inst] then return end
		local cat = inst:GetAttribute("EngineCategory")
		if not cat then return end
		seen[inst] = true
		local dmg = tonumber(inst:GetAttribute("Damage")) or 100
		local rust = tonumber(inst:GetAttribute("Rust")) or 0
		local wear = math.max(0, 100 - dmg - rust)
		local scrap = isScrapped(cat, dmg)
		local needs = {}
		if scrap then needs[#needs + 1] = "REPLACE"
		else
			if rust > 0 then needs[#needs + 1] = "Rust" end
			if wear > 0 then needs[#needs + 1] = "Wear" end
			if cat == "Battery" and dmg <= 0 then needs[#needs + 1] = "Charge" end
		end
		lines[#lines + 1] = ("%-16s dmg %3d rust %3d  %s"):format(
			tostring(cat), dmg, rust, #needs > 0 and table.concat(needs, "+") or "ok")
		if #needs > 0 then count += 1 end
	end

	if car then
		for _, d in ipairs(car:GetDescendants()) do
			if d:GetAttribute("EngineCategory") then addEntry(d) end
		end
	end
	for _, m in ipairs(findLooseParts(state.job.Id)) do
		if m:GetAttribute("EngineCategory") then addEntry(m) end
	end

	repairList.Text = #lines > 0 and table.concat(lines, "\n") or "no parts with EngineCategory found"
	repairLog.Text = ("%d part(s) need work · car %s"):format(count, car and "found" or "missing")
end

local function doRepairAll()
	if not state.job then
		repairLog.Text = "no active job"
		return
	end
	local car = findJobCar(state.job.Id)
	local targets = {}

	local seen = {}
	local function add(inst)
		if seen[inst] then return end
		local cat = inst:GetAttribute("EngineCategory")
		if not cat then return end
		seen[inst] = true
		local dmg = tonumber(inst:GetAttribute("Damage")) or 100
		local rust = tonumber(inst:GetAttribute("Rust")) or 0
		targets[#targets + 1] = { inst = inst, cat = cat, dmg = dmg, rust = rust }
	end

	if car then
		for _, d in ipairs(car:GetDescendants()) do
			if d:GetAttribute("EngineCategory") then add(d) end
		end
	end
	for _, m in ipairs(findLooseParts(state.job.Id)) do
		if m:GetAttribute("EngineCategory") then add(m) end
	end

	local lines = {}
	for _, t in ipairs(targets) do
		if isScrapped(t.cat, t.dmg) then
			lines[#lines + 1] = ("%s: scrapped, needs replacement"):format(t.cat)
		else
			local factors = {}
			if t.rust > 0 and t.cat ~= "Battery" then factors[#factors + 1] = "Rust" end
			if t.cat == "Battery" then
				if t.dmg <= 0 then factors[#factors + 1] = "Charge" end
			elseif (100 - t.dmg - t.rust) > 0 then
				factors[#factors + 1] = "Wear"
			end

			for _, factor in ipairs(factors) do
				local machine, def = machineForFactor(factor)
				local machineArg = machine
				local before = tonumber(t.inst:GetAttribute("Damage")) or 0
				fire("RepairPart", t.inst, factor, machineArg)
				log(("repair %s %s → fired"):format(t.cat, factor))
				task.wait(2.2)
				local after = tonumber(t.inst:GetAttribute("Damage")) or 0
				lines[#lines + 1] = ("%s %s: %d → %d"):format(t.cat, factor, before, after)
				if after <= before and machine and ShopMachines and ShopMachines.DockPivot then
					local ok, pivot = pcall(ShopMachines.DockPivot, machine, t.inst)
					if ok and pivot then
						pcall(function() t.inst:PivotTo(pivot) end)
						lines[#lines + 1] = ("  docked into %s"):format(machine.Name)
						log(("docked %s into %s"):format(t.cat, machine.Name))
						task.wait(2.5)
					end
				end
			end
		end
	end

	repairLog.Text = table.concat(lines, "\n")
	scanRepairs()
end

local function doDock()
	if not state.job then
		repairLog.Text = "no active job"
		return
	end
	local car = findJobCar(state.job.Id)
	if not car then
		repairLog.Text = "car not found"
		return
	end
	local lines = {}
	for _, d in ipairs(car:GetDescendants()) do
		local cat = d:GetAttribute("EngineCategory")
		if cat then
			local dmg = tonumber(d:GetAttribute("Damage")) or 100
			local rust = tonumber(d:GetAttribute("Rust")) or 0
			local factor = nil
			if rust > 0 then factor = "Rust"
			elseif cat == "Battery" and dmg <= 0 then factor = "Charge"
			elseif (100 - dmg - rust) > 0 then factor = "Wear" end
			if factor then
				local machine = machineForFactor(factor)
				if machine and ShopMachines and ShopMachines.DockPivot then
					local ok, pivot = pcall(ShopMachines.DockPivot, machine, d)
					if ok and pivot then
						pcall(function() d:PivotTo(pivot) end)
						lines[#lines + 1] = ("%s → %s"):format(cat, machine.Name)
					end
				end
			end
		end
	end
	repairLog.Text = #lines > 0 and table.concat(lines, "\n") or "nothing to dock"
end

-- ============ wire buttons ============
local function bindByName(parent, text, cb)
	for _, b in ipairs(parent:GetDescendants()) do
		if b:IsA("TextButton") and b.Text == text then
			b.MouseButton1Click:Connect(cb)
			return b
		end
	end
	return nil
end

bindByName(jobTab, "Refresh", function() refreshAll() end)
bindByName(jobTab, "Accept best", function() doAcceptBest() end)
bindByName(jobTab, "Complete", function() doComplete() end)
bindByName(jobTab, "Cancel", function() doCancel() end)

bindByName(partsTab, "Preview", function() doPreview() end)
bindByName(partsTab, "Order", function() doOrder() end)
bindByName(partsTab, "Open box", function() doOpenBox() end)
bindByName(partsTab, "Pickup loose", function() doPickup() end)

bindByName(installTab, "Plan", function() doPlan() end)
bindByName(installTab, "Install all", function() doInstallAll() end)

bindByName(repairTab, "Scan", function() scanRepairs() end)
bindByName(repairTab, "Repair all", function() doRepairAll() end)
bindByName(repairTab, "Dock parts", function() doDock() end)

for _, name in ipairs(places) do
	bindByName(travelTab, name, function()
		log("travel " .. name)
		local ok, res = call("TravelToLocation", name)
		log(("  → %s %s"):format(tostring(ok), tostring(res)))
	end)
end

-- refresh loop
task.spawn(function()
	while gui.Parent do
		pcall(refreshAll)
		task.wait(2)
	end
end)

-- terminate
stopBtn.MouseButton1Click:Connect(function()
	print("[JobLoop] terminated")
	pcall(function() gui.Parent = nil end)
	gui:Destroy()
end)

-- drag
local dragging, dragStart, startPos, dragConn
head.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then return end
	dragging = true
	dragStart = input.Position
	startPos = win.Position
	if dragConn then dragConn:Disconnect() end
	dragConn = UserInputService.InputChanged:Connect(function(move)
		if not dragging then return end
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

-- boot
log("loaded · remotes " .. (RFunctions and "ok" or "MISSING"))
log("ClientData " .. (ClientData and "ok" or "MISSING"))
log("PartCondition " .. (PartCondition and "ok" or "MISSING"))
log("CarAssembly " .. (CarAssembly and "ok" or "MISSING"))
log("ShopMachines " .. (ShopMachines and "ok" or "MISSING"))
refreshAll()

gui.Parent = playerGui
print("[JobLoop] ready")