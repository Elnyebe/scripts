-- Job Loop v3 · array reader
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
local Modules = PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")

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
local PartCondition = reqScript(Shared, "PartCondition")
local CarAssembly   = reqScript(Shared, "CarAssembly")
local ShopMachines  = reqScript(Shared, "ShopMachines")
local PartFamilies  = reqScript(Shared, "PartFamilies")
local Reflect       = reqScript(Shared, "Reflect")

local RemotesRoot = RS:FindFirstChild("Remotes")
local RFunctions = RemotesRoot and RemotesRoot:FindFirstChild("Functions")
local REvents = RemotesRoot and RemotesRoot:FindFirstChild("Events")

-- ============ array access (works when pairs is blocked) ============
local function at(t, i)
	if typeof(t) ~= "table" then return nil end
	local ok, v = pcall(function() return t[i] end)
	if ok then return v end
	return nil
end

local function arrItems(t, max)
	max = max or 64
	local out = {}
	if typeof(t) ~= "table" then return out end

	local okLen, n = pcall(function() return #t end)
	if not okLen or type(n) ~= "number" then n = 0 end

	local limit = math.max(n or 0, 0)
	for i = 1, max do
		local v = at(t, i)
		if v ~= nil then
			out[#out + 1] = v
			limit = math.max(limit, i)
		elseif i > limit and i > 3 then
			break
		end
	end
	return out
end

local function field(t, name, default)
	if typeof(t) ~= "table" then return default end
	local ok, v = pcall(function() return t[name] end)
	if ok and v ~= nil then return v end
	return default
end

-- ============ log ============
local logLines = {}
local LOG_MAX = 220
local function log(msg)
	logLines[#logLines + 1] = ("%s %s"):format(os.date("%H:%M:%S"), tostring(msg))
	if #logLines > LOG_MAX then table.remove(logLines, 1) end
end

-- ============ remotes ============
local function call(name, ...)
	if not RFunctions then return false, "no Functions" end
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
	if not REvents then return false end
	local e = REvents:FindFirstChild(name)
	if not e then return false end
	local args = table.pack(...)
	pcall(function() e:FireServer(table.unpack(args, 1, args.n)) end)
	return true
end

-- ============ data ============
local sourceUsed = "ClientData"

local function rawData()
	if ClientData and ClientData.Get then
		local ok, d = pcall(ClientData.Get, true)
		if ok and typeof(d) == "table" then return d end
	end
	return nil
end

local function reflectedData()
	if not Reflect or not Reflect.Pull then return nil end
	local pdata = player:FindFirstChild("PlayerData")
	if not pdata then return nil end
	local ok, plain = pcall(Reflect.Pull, pdata)
	if ok and typeof(plain) == "table" then return plain end
	return nil
end

local function findKey(t, name, depth)
	depth = depth or 0
	if typeof(t) ~= "table" or depth > 4 then return nil end
	local direct = field(t, name, nil)
	if direct ~= nil then return direct end
	local items = arrItems(t, 32)
	for _, v in ipairs(items) do
		local hit = findKey(v, name, depth + 1)
		if hit ~= nil then return hit end
	end
	local ok = pcall(function()
		for k, v in pairs(t) do
			if k ~= name and typeof(v) == "table" then
				-- limited: only walk shallow
			end
		end
	end)
	return nil
end

local function getCJ()
	local d = rawData()
	if d then
		local cj = field(d, "CustomerJobs", nil)
		if typeof(cj) == "table" then
			sourceUsed = "ClientData"
			return cj, d
		end
	end
	local plain = reflectedData()
	if plain then
		local cj = findKey(plain, "CustomerJobs", 0)
		if typeof(cj) == "table" then
			sourceUsed = "Reflect"
			return cj, plain
		end
	end
	return nil, d
end

local function getActiveJob(cj)
	local list = arrItems(field(cj, "ActiveJobs", nil), 16)
	for _, j in ipairs(list) do
		if typeof(j) == "table" and field(j, "Id", nil) ~= nil then return j end
	end
	return list[1]
end

local function getOffers(cj)
	local list = arrItems(field(cj, "Offers", nil), 32)
	local out = {}
	for _, off in ipairs(list) do
		if typeof(off) == "table" and field(off, "Id", nil) ~= nil then
			out[#out + 1] = off
		end
	end
	return out
end

local function getInventory()
	local d = rawData()
	if not d then return {} end
	return arrItems(field(d, "Inventory", nil), 200)
end

local function getTasks(job)
	return arrItems(field(job, "Tasks", nil), 64)
end

-- ============ helpers ============
local function vehicleName(j)
	local v = field(j, "Vehicle", nil)
	if typeof(v) ~= "table" then return "?" end
	return field(v, "DisplayName", nil) or field(v, "Id", nil) or "?"
end

local function shortest(n)
	n = tonumber(n) or 0
	if n >= 3600 then return ("%dh%02dm"):format(math.floor(n / 3600), math.floor((n % 3600) / 60)) end
	if n >= 60 then return ("%dm%02ds"):format(math.floor(n / 60), math.floor(n % 60)) end
	return ("%ds"):format(math.floor(n))
end

local function jobEngineId(job)
	local v = field(job, "Vehicle", nil)
	if typeof(v) ~= "table" then return nil end
	local md = field(v, "Metadata", nil)
	if typeof(md) ~= "table" then return nil end
	local lo = field(md, "Loadout", nil)
	if typeof(lo) ~= "table" then return nil end
	return field(lo, "EngineId", nil)
end

local function missingParts(job)
	if not (CarAssembly and CarAssembly.GetMissing) then return {} end
	local v = field(job, "Vehicle", nil)
	if typeof(v) ~= "table" then return {} end
	local id = field(v, "Id", nil)
	local md = field(v, "Metadata", nil)
	if id == nil then return {} end
	local ok, m = pcall(CarAssembly.GetMissing, id, md)
	if ok and typeof(m) == "table" then return arrItems(m, 32) end
	return {}
end

local function findJobCar(jobId)
	for _, m in ipairs(CollectionService:GetTagged("CustomerJobCar")) do
		if m:IsA("Model") and m:GetAttribute("CustomerJobId") == jobId then return m end
	end
	return nil
end

local function partTags()
	local tags = PartFamilies and field(PartFamilies, "RepairableTags", nil)
	if typeof(tags) == "table" then return arrItems(tags, 16) end
	return { "EnginePart", "WheelModel", "RemovableBodyPanel", "ChassisPart", "BodyKit" }
end

local function findLooseParts(jobId)
	local out, seen = {}, {}
	for _, tag in ipairs(partTags()) do
		for _, m in ipairs(CollectionService:GetTagged(tag)) do
			if not seen[m] and (jobId == nil or m:GetAttribute("CustomerJobId") == jobId) then
				seen[m] = true
				out[#out + 1] = m
			end
		end
	end
	return out
end

local function findDeliveryBox()
	local best = nil
	for _, b in ipairs(CollectionService:GetTagged("PartDeliveryBox")) do
		if b:GetAttribute("DeliveryId") ~= nil then
			if not best then best = b
			elseif (tonumber(b:GetAttribute("DespawnAt")) or 0) > (tonumber(best:GetAttribute("DespawnAt")) or 0) then
				best = b
			end
		end
	end
	return best
end

local function machineModels()
	local out = {}
	local debris = Workspace:FindFirstChild("__DEBRIS")
	local interiors = debris and debris:FindFirstChild("PlayerShopInteriors")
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
		if def and def.Factor == factor then return m, def end
	end
	return nil, nil
end

local function itemCategory(item)
	if PartInfo and PartInfo.CategoryOf then
		local ok, c = pcall(PartInfo.CategoryOf, item)
		if ok and typeof(c) == "string" then return c end
	end
	local id = tostring(field(item, "ItemId", "") or "")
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
	local md = field(item, "Metadata", nil)
	if typeof(md) == "table" then return field(md, "EngineId", nil) end
	return nil
end

local function itemDamage(item)
	local md = field(item, "Metadata", nil)
	if typeof(md) == "table" then
		local d = field(md, "Damage", nil)
		if typeof(d) == "number" then return d end
	end
	return 100
end

local function isScrapped(category, damage)
	if PartCondition and PartCondition.IsScrapped then
		local ok, r = pcall(PartCondition.IsScrapped, category, damage)
		if ok then return r end
	end
	return (damage or 100) < 15
end

-- ============ UI ============
local C = {
	bg = Color3.fromRGB(18, 18, 22),
	header = Color3.fromRGB(30, 30, 36),
	panel = Color3.fromRGB(26, 26, 32),
	surface = Color3.fromRGB(44, 44, 54),
	text = Color3.fromRGB(238, 238, 244),
	muted = Color3.fromRGB(148, 148, 162),
	accent = Color3.fromRGB(96, 126, 255),
	ok = Color3.fromRGB(92, 214, 132),
	bad = Color3.fromRGB(226, 74, 74),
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
title.Size = UDim2.fromOffset(110, 32)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "starting"
status.Position = UDim2.fromOffset(126, 0)
status.Size = UDim2.new(1, -310, 1, 0)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local function setStatus(t, color)
	status.Text = tostring(t):sub(1, 140)
	status.TextColor3 = color or C.muted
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
	return b
end

local autoBtn = button("AUTO ON", head, W - 106, 5, 62, 22, Color3.fromRGB(50, 110, 70))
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

local tabNames = { "JOB", "PARTS", "INSTALL", "REPAIR", "TRAVEL", "LOG" }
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

local jobTab = tabs["JOB"]
local offersFrame = Instance.new("ScrollingFrame")
offersFrame.Position = UDim2.fromOffset(10, 10)
offersFrame.Size = UDim2.new(1, -20, 0, 150)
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

label(jobTab, "ACTIVE", 12, 166, 60, 14, C.muted, 9)
local activeLabel = label(jobTab, "…", 12, 182, CW, 110, C.text)
label(jobTab, "TASKS", 12, 296, 60, 14, C.muted, 9)
local taskLabel = label(jobTab, "", 12, 312, CW, 120, C.muted)

local partsTab = tabs["PARTS"]
local partsInfo = label(partsTab, "…", 12, 12, CW, 250, C.text)
local partsLog = label(partsTab, "", 12, 268, CW, 170, C.muted)

local installTab = tabs["INSTALL"]
local installPlan = label(installTab, "…", 12, 12, CW, 320, C.text)
local installLog = label(installTab, "", 12, 340, CW, 120, C.muted)

local repairTab = tabs["REPAIR"]
local repairList = label(repairTab, "…", 12, 12, CW, 320, C.text)
local repairLog = label(repairTab, "", 12, 340, CW, 120, C.muted)

local travelTab = tabs["TRAVEL"]
local travelLog = label(travelTab, "TravelToLocation(name)", 12, 170, CW, 40, C.muted)

local logTab = tabs["LOG"]
local logFrame = Instance.new("ScrollingFrame")
logFrame.Position = UDim2.fromOffset(10, 10)
logFrame.Size = UDim2.new(1, -20, 1, -50)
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

local function refreshLog()
	logLabel.Text = #logLines == 0 and "(empty)" or table.concat(logLines, "\n")
	logFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(logLabel.TextBounds.Y + 20, 20))
end

local copyLogBtn = button("Copy log", logTab, 10, H - 84, 110, 26, C.accent)

-- ============ state ============
local state = {
	auto = true,
	busy = false,
	action = "starting",
	job = nil,
	preview = nil,
}
local cooldown = {}

local function ready(key, seconds)
	local now = os.clock()
	if cooldown[key] and now - cooldown[key] < seconds then return false end
	cooldown[key] = now
	return true
end

-- ============ actions ============
local function acceptOffer(off)
	local id = field(off, "Id", nil)
	if id == nil then return end
	log(("accept %s $%s"):format(vehicleName(off), tostring(field(off, "Payment", "?"))))
	state.action = "accepting"
	local ok, err = call("AcceptCustomerJob", id)
	log(("  → %s %s"):format(tostring(ok), tostring(err)))
	task.wait(0.8)
end

local function completeJob(job)
	local missing = missingParts(job)
	if #missing > 0 then
		log("blocked, missing " .. table.concat(missing, ", "))
		return false
	end
	local id = field(job, "Id", nil)
	log("complete " .. tostring(id))
	state.action = "completing"
	local ok, err = call("CompleteCustomerJob", id)
	log(("  → %s %s"):format(tostring(ok), tostring(err)))
	task.wait(0.9)
	return ok == true
end

local function openBox()
	local box = findDeliveryBox()
	if not box then return false end
	local id = box:GetAttribute("DeliveryId")
	state.action = "opening"
	log("open delivery " .. tostring(id))
	local ok, res = call("OpenPartDelivery", id)
	log(("  → %s"):format(tostring(ok)))
	if ok and typeof(res) == "table" then
		for _, item in ipairs(arrItems(field(res, "Items", nil), 32)) do
			log(("   · %s%s"):format(
				tostring(field(item, "Name", "?")),
				field(item, "OnFloor", false) and " (floor)" or ""))
		end
	end
	task.wait(0.9)
	return ok == true
end

local function pickupLoose(job)
	local loose = findLooseParts(field(job, "Id", nil))
	if #loose == 0 then return false end
	state.action = "pickup"
	for _, m in ipairs(loose) do
		local ok, res = call("PickupLoosePart", m)
		if not ok or res ~= true then
			local ok2, res2 = call("PickupLoosePart", m.Name)
			ok, res = ok2, res2
		end
		log(("pickup %s → %s"):format(tostring(m.Name), tostring(res)))
		task.wait(0.35)
	end
	return true
end

local function orderParts(job)
	local id = field(job, "Id", nil)
	state.action = "ordering"
	log("order " .. tostring(id))
	local ok, res = call("OrderJobParts", id)
	if ok and typeof(res) == "table" then
		log(("  → %s part(s) eta %s"):format(tostring(field(res, "Count", "?")), shortest(field(res, "Seconds", 0))))
	else
		log("  → " .. tostring(res))
	end
	task.wait(0.9)
	return ok == true
end

local function previewParts(job)
	local ok, res = call("PreviewJobParts", field(job, "Id", nil))
	if ok and typeof(res) == "table" then return res end
	return nil
end

local function buildPlan(job)
	local engineId = jobEngineId(job)
	local inv = getInventory()
	local plan = {}

	for _, task in ipairs(getTasks(job)) do
		local ttype = tostring(field(task, "Type", ""))
		if field(task, "IsComplete", false) ~= true
			and (ttype == "InstallEngineComponent" or ttype == "ReplaceBodyPanel"
				or ttype == "InstallChassisPart" or ttype == "InstallBodyPanel") then
			local cat = field(task, "Target", nil)
			local best = nil
			for _, item in ipairs(inv) do
				if itemCategory(item) == cat then
					local dmg = itemDamage(item)
					if not isScrapped(cat, dmg) then
						local eng = itemEngine(item)
						if engineId == nil or eng == nil or eng == engineId then
							if not best or dmg > best.dmg then best = { item = item, dmg = dmg } end
						end
					end
				end
			end
			if best then plan[#plan + 1] = { task = task, item = best.item, cat = cat } end
		end
	end

	for _, cat in ipairs(missingParts(job)) do
		local dup = false
		for _, e in ipairs(plan) do if e.cat == cat then dup = true end end
		if not dup then
			for _, item in ipairs(inv) do
				if itemCategory(item) == cat and not isScrapped(cat, itemDamage(item)) then
					plan[#plan + 1] = { task = { Type = "InstallEngineComponent", Target = cat }, item = item, cat = cat }
					break
				end
			end
		end
	end
	return plan
end

local INSTALL_REMOTES = { "InstallEngineComponent", "InstallChassisPart", "InstallBodyPanel" }

local function installEntry(car, entry)
	for _, remote in ipairs(INSTALL_REMOTES) do
		local ok, res = call(remote, car, entry.item, nil)
		if ok and res == true then
			log(("install %s ok (%s)"):format(tostring(entry.cat), remote))
			return true
		end
		local ok2, res2 = call(remote, car, field(entry.item, "UUID", nil), nil)
		if ok2 and res2 == true then
			log(("install %s ok (%s uuid)"):format(tostring(entry.cat), remote))
			return true
		end
	end
	log(("install %s failed"):format(tostring(entry.cat)))
	return false
end

local function runInstall(job, plan)
	local car = findJobCar(field(job, "Id", nil))
	if not car then
		log("no job car")
		return false
	end
	state.action = "installing"
	local any = false
	for _, entry in ipairs(plan) do
		if installEntry(car, entry) then any = true end
		task.wait(0.4)
	end
	return any
end

local function repairTargets(job)
	local car = findJobCar(field(job, "Id", nil))
	local out, seen = {}, {}
	local function add(inst)
		if seen[inst] then return end
		local cat = inst:GetAttribute("EngineCategory")
		if not cat then return end
		seen[inst] = true
		out[#out + 1] = {
			inst = inst, cat = cat,
			dmg = tonumber(inst:GetAttribute("Damage")) or 100,
			rust = tonumber(inst:GetAttribute("Rust")) or 0,
		}
	end
	if car then
		for _, d in ipairs(car:GetDescendants()) do
			if d:GetAttribute("EngineCategory") then add(d) end
		end
	end
	for _, m in ipairs(findLooseParts(field(job, "Id", nil))) do
		if m:GetAttribute("EngineCategory") then add(m) end
	end
	return out
end

local function needsWork(t)
	if isScrapped(t.cat, t.dmg) then return false end
	if t.cat == "Battery" then return t.dmg <= 0 end
	return t.rust > 0 or (100 - t.dmg - t.rust) > 0
end

local function runRepair(job)
	local targets = {}
	for _, t in ipairs(repairTargets(job)) do
		if needsWork(t) then targets[#targets + 1] = t end
	end
	if #targets == 0 then return false end

	state.action = "repairing"
	for _, t in ipairs(targets) do
		local factors = {}
		if t.cat == "Battery" then
			if t.dmg <= 0 then factors[#factors + 1] = "Charge" end
		else
			if t.rust > 0 then factors[#factors + 1] = "Rust" end
			if (100 - t.dmg - t.rust) > 0 then factors[#factors + 1] = "Wear" end
		end
		for _, factor in ipairs(factors) do
			local machine = machineForFactor(factor)
			local b = tonumber(t.inst:GetAttribute("Damage")) or 0
			local br = tonumber(t.inst:GetAttribute("Rust")) or 0
			fire("RepairPart", t.inst, factor, machine)
			task.wait(2)
			local a = tonumber(t.inst:GetAttribute("Damage")) or 0
			local ar = tonumber(t.inst:GetAttribute("Rust")) or 0
			if a == b and ar == br and machine and ShopMachines and ShopMachines.DockPivot then
				local ok, pivot = pcall(ShopMachines.DockPivot, machine, t.inst)
				if ok and pivot then
					pcall(function() t.inst:PivotTo(pivot) end)
					log(("%s %s docked"):format(t.cat, factor))
					task.wait(3)
				end
			else
				log(("%s %s %d/%d→%d/%d"):format(t.cat, factor, b, br, a, ar))
			end
		end
	end
	return true
end

-- ============ auto ============
local function autoStep()
	local cj = getCJ()
	if not cj then
		state.action = "no CustomerJobs"
		return
	end

	local job = getActiveJob(cj)
	state.job = job

	if not job then
		local offers = getOffers(cj)
		if #offers > 0 and ready("accept", 5) then
			table.sort(offers, function(a, b)
				return (tonumber(field(a, "Payment", 0)) or 0) > (tonumber(field(b, "Payment", 0)) or 0)
			end)
			acceptOffer(offers[1])
		else
			state.action = "waiting for offer"
		end
		return
	end

	local tasks = getTasks(job)
	local incomplete = 0
	for _, t in ipairs(tasks) do
		if field(t, "IsComplete", false) ~= true then incomplete += 1 end
	end
	local missing = missingParts(job)

	if incomplete == 0 and #missing == 0 then
		if ready("complete", 4) then completeJob(job) end
		return
	end

	if findDeliveryBox() then
		if ready("open", 3) then openBox() end
		return
	end

	if #findLooseParts(field(job, "Id", nil)) > 0 then
		if ready("pickup", 3) then pickupLoose(job) end
		return
	end

	local plan = buildPlan(job)
	if #plan > 0 then
		if ready("install", 2) then runInstall(job, plan) end
		return
	end

	local dirty = false
	for _, t in ipairs(repairTargets(job)) do
		if needsWork(t) then dirty = true break end
	end
	if dirty then
		if ready("repair", 10) then runRepair(job) end
		return
	end

	if ready("order", 15) then
		local pv = previewParts(job)
		if pv then
			state.preview = pv
			local items = arrItems(field(pv, "Items", nil), 32)
			local onWay = tonumber(field(pv, "OnTheWay", 0)) or 0
			if #items > 0 and onWay == 0 then
				orderParts(job)
			elseif onWay > 0 then
				state.action = ("%d on the way"):format(onWay)
			else
				state.action = "nothing to order"
			end
		end
	end
end

-- ============ render ============
local function render()
	local cj = getCJ()
	if not cj then
		setStatus("no CustomerJobs", C.bad)
		return
	end

	local job = getActiveJob(cj)
	local offers = getOffers(cj)

	for _, ch in ipairs(offersFrame:GetChildren()) do
		if ch:IsA("Frame") then ch:Destroy() end
	end
	table.sort(offers, function(a, b)
		return (tonumber(field(a, "Payment", 0)) or 0) > (tonumber(field(b, "Payment", 0)) or 0)
	end)
	for i, off in ipairs(offers) do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -8, 0, 26)
		row.BackgroundColor3 = C.surface
		row.BorderSizePixel = 0
		row.Parent = offersFrame
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
		label(row, ("%s   $%s"):format(vehicleName(off), tostring(field(off, "Payment", "?"))), 8, 4, 220, 18, C.text, 11)
		local b = button("Accept", row, 240, 2, 66, 22, C.accent)
		b.MouseButton1Click:Connect(function()
			if state.busy then return end
			state.busy = true
			task.spawn(function()
				acceptOffer(off)
				state.busy = false
			end)
		end)
	end

	local lines = {}
	if job then
		lines[#lines + 1] = ("%s  ·  %s"):format(vehicleName(job), tostring(field(job, "CustomerName", "")))
		lines[#lines + 1] = ("payment  $%s"):format(tostring(field(job, "Payment", "?")))
		lines[#lines + 1] = ("engine   %s"):format(tostring(jobEngineId(job) or "?"))
		local miss = missingParts(job)
		lines[#lines + 1] = ("missing  %s"):format(#miss > 0 and table.concat(miss, ", ") or "none")
	else
		lines[#lines + 1] = "no active job"
		lines[#lines + 1] = ("next offer  %s"):format(shortest((field(cj, "NextOfferAt", 0) or 0) - os.time()))
		lines[#lines + 1] = ("completed   %s"):format(tostring(field(cj, "CompletedCount", 0)))
		lines[#lines + 1] = ("offers      %d"):format(#offers)
	end
	lines[#lines + 1] = ("source      %s"):format(sourceUsed)
	activeLabel.Text = table.concat(lines, "\n")

	local tl = {}
	if job then
		for _, t in ipairs(getTasks(job)) do
			tl[#tl + 1] = ("%s %-24s %s"):format(
				field(t, "IsComplete", false) and "✓" or "·",
				tostring(field(t, "Type", "?")),
				tostring(field(t, "Target", "")))
		end
	end
	taskLabel.Text = #tl > 0 and table.concat(tl, "\n") or ""

	local pv = state.preview
	if pv then
		local pl = {}
		pl[#pl + 1] = ("%s eta %s total $%s"):format(
			tostring(field(pv, "JobLabel", "job")),
			shortest(field(pv, "Seconds", 0)),
			tostring(field(pv, "Total", 0)))
		pl[#pl + 1] = ("owned %s onway %s"):format(
			tostring(field(pv, "Owned", 0)), tostring(field(pv, "OnTheWay", 0)))
		pl[#pl + 1] = ""
		for _, item in ipairs(arrItems(field(pv, "Items", nil), 32)) do
			pl[#pl + 1] = ("· %-20s %-12s %s"):format(
				tostring(field(item, "Name", "?")),
				tostring(field(item, "Fits", "")),
				field(item, "Free", false) and "FREE" or ("$" .. tostring(field(item, "Price", 0))))
		end
		partsInfo.Text = table.concat(pl, "\n")
	else
		partsInfo.Text = ("inventory %d items\n\nwaiting…"):format(#getInventory())
	end
	partsLog.Text = "action: " .. state.action

	if job then
		local plan = buildPlan(job)
		local il = {}
		if #plan == 0 then
			il[#il + 1] = "nothing installable"
		else
			for _, e in ipairs(plan) do
				il[#il + 1] = ("· %-18s ← %s (dmg %d)"):format(
					tostring(e.cat), tostring(field(e.item, "ItemId", "?")), itemDamage(e.item))
			end
		end
		installPlan.Text = table.concat(il, "\n")

		local rl = {}
		for _, t in ipairs(repairTargets(job)) do
			local s = "ok"
			if isScrapped(t.cat, t.dmg) then s = "REPLACE"
			elseif needsWork(t) then s = "repair" end
			rl[#rl + 1] = ("%-14s dmg %3d rust %3d  %s"):format(t.cat, t.dmg, t.rust, s)
		end
		repairList.Text = #rl > 0 and table.concat(rl, "\n") or "no parts"
	else
		installPlan.Text = "no active job"
		repairList.Text = "no active job"
	end
	installLog.Text = "action: " .. state.action
	repairLog.Text = "action: " .. state.action

	setStatus((state.auto and "AUTO · " or "MANUAL · ") .. state.action, state.auto and C.ok or C.muted)
end

-- ============ wiring ============
autoBtn.MouseButton1Click:Connect(function()
	state.auto = not state.auto
	autoBtn.Text = state.auto and "AUTO ON" or "AUTO OFF"
	autoBtn.BackgroundColor3 = state.auto and Color3.fromRGB(50, 110, 70) or C.surface
end)

copyLogBtn.MouseButton1Click:Connect(function()
	local text = table.concat(logLines, "\n")
	local done = false
	if type(setclipboard) == "function" then done = pcall(setclipboard, text) end
	if not done and type(toclipboard) == "function" then done = pcall(toclipboard, text) end
	copyLogBtn.Text = done and ("Copied " .. #text) or "blocked"
	task.delay(1.5, function()
		if copyLogBtn.Parent then copyLogBtn.Text = "Copy log" end
	end)
end)

local placeList = { "YourGarage", "PartsStore", "PerformanceShop", "PaintShop",
	"WheelStore", "Auctions", "Dealership", "Junkyard", "DragStrip", "HighBuyer" }

for i, name in ipairs(placeList) do
	local col = (i - 1) % 3
	local row = math.floor((i - 1) / 3)
	local b = button(name, travelTab, 12 + col * 176, 12 + row * 34, 164, 28, C.surface)
	b.MouseButton1Click:Connect(function()
		local ok, res = call("TravelToLocation", name)
		travelLog.Text = ("%s → %s %s"):format(name, tostring(ok), tostring(res))
	end)
end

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
		local d = move.Position - dragStart
		win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
			startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end)
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

-- ============ boot ============
do
	local cj, d = getCJ()
	if cj then
		local aj = field(cj, "ActiveJobs", nil)
		local of = field(cj, "Offers", nil)
		log(("source %s"):format(sourceUsed))
		log(("ActiveJobs #=%s items=%d"):format(tostring(select(2, pcall(function() return #aj end))), #arrItems(aj, 8)))
		log(("Offers items=%d"):format(#arrItems(of, 32)))
		log(("CompletedCount %s"):format(tostring(field(cj, "CompletedCount", "?"))))
		local job = getActiveJob(cj)
		if job then
			log(("job %s · %s · tasks %d"):format(
				tostring(field(job, "Id", "?")), vehicleName(job), #getTasks(job)))
		else
			log("job: none")
		end
	else
		log("CustomerJobs not reachable")
	end
end

refreshLog()
render()
gui.Parent = playerGui
print("[JobLoop] ready")

task.spawn(function()
	while gui.Parent do
		if state.auto and not state.busy then
			state.busy = true
			local ok, err = pcall(autoStep)
			if not ok then log("auto error: " .. tostring(err)) end
			state.busy = false
		end
		pcall(refreshLog)
		pcall(render)
		task.wait(1.2)
	end
end)