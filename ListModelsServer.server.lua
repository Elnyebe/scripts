-- Job Loop GUI v2 · auto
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

local ClientData     = reqScript(Modules, "ClientData")
local PartInfo       = reqScript(Modules, "PartInfo") or reqScript(Modules, "CarPartCmds")
local PartCondition  = reqScript(Shared, "PartCondition")
local CarAssembly    = reqScript(Shared, "CarAssembly")
local ShopMachines   = reqScript(Shared, "ShopMachines")
local DetachedPart   = reqScript(Shared, "DetachedPart")
local PartFamilies   = reqScript(Shared, "PartFamilies")

local RemotesRoot = RS:FindFirstChild("Remotes")
local RFunctions = RemotesRoot and RemotesRoot:FindFirstChild("Functions")
local REvents = RemotesRoot and RemotesRoot:FindFirstChild("Events")

-- ============ log ============
local LOG_MAX = 260
local logLines = {}

local function log(msg)
	logLines[#logLines + 1] = ("%s %s"):format(os.date("%H:%M:%S"), tostring(msg))
	if #logLines > LOG_MAX then table.remove(logLines, 1) end
	-- console mirror is intentionally quiet to avoid spam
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
	if not REvents then return false end
	local e = REvents:FindFirstChild(name)
	if not e then return false end
	local args = table.pack(...)
	pcall(function() e:FireServer(table.unpack(args, 1, args.n)) end)
	return true
end

-- ============ data helpers ============
local function getData()
	if not ClientData or not ClientData.Get then return nil end
	local ok, d = pcall(ClientData.Get, true)
	if ok and typeof(d) == "table" then return d end
	return nil
end

local function getCJ()
	local d = getData()
	if not d then return nil, nil end
	local cj = d.CustomerJobs
	if typeof(cj) ~= "table" then return nil, d end
	return cj, d
end

local function each(t, fn)
	if typeof(t) ~= "table" then return end
	local ok = pcall(function()
		for k, v in pairs(t) do fn(k, v) end
	end)
	if not ok then
		pcall(function()
			for i, v in ipairs(t) do fn(i, v) end
		end)
	end
end

local function toList(t)
	local out = {}
	if typeof(t) ~= "table" then return out end
	pcall(function() for _, v in ipairs(t) do out[#out + 1] = v end end)
	if #out == 0 then
		each(t, function(_, v)
			if typeof(v) == "table" then out[#out + 1] = v end
		end)
	end
	return out
end

-- any table that has a Tasks array is a job
local function collectJobs(cj)
	local out, seen = {}, {}
	local function walk(node, path, depth)
		if depth > 5 or typeof(node) ~= "table" then return end
		each(node, function(k, v)
			if typeof(v) ~= "table" then return end
			if seen[v] then return end
			if typeof(v.Tasks) == "table" then
				seen[v] = true
				out[#out + 1] = { job = v, key = path .. "." .. tostring(k) }
			else
				walk(v, path .. "." .. tostring(k), depth + 1)
			end
		end)
	end
	walk(cj, "CJ", 1)
	return out
end

-- any table with Payment + Vehicle and no Tasks is an offer
local function collectOffers(cj)
	local out, seen = {}, {}
	local function walk(node, depth)
		if depth > 5 or typeof(node) ~= "table" then return end
		each(node, function(_, v)
			if typeof(v) ~= "table" or seen[v] then return end
			if v.Payment ~= nil and v.Vehicle ~= nil and typeof(v.Tasks) ~= "table" and v.Id ~= nil then
				seen[v] = true
				out[#out + 1] = v
			elseif typeof(v.Tasks) ~= "table" then
				walk(v, depth + 1)
			end
		end)
	end
	walk(cj, 1)
	return out
end

local function keyList(t)
	local out = {}
	each(t, function(k) out[#out + 1] = tostring(k) end)
	table.sort(out)
	return table.concat(out, ", ")
end

local function vehicleName(j)
	local v = j and j.Vehicle
	if typeof(v) ~= "table" then
		if typeof(j) == "table" then
			v = j.Vehicle
		end
	end
	if typeof(v) ~= "table" then return "?" end
	return v.DisplayName or v.Id or "?"
end

local function shortest(n)
	n = tonumber(n) or 0
	if n >= 3600 then return ("%dh%02dm"):format(math.floor(n / 3600), math.floor((n % 3600) / 60)) end
	if n >= 60 then return ("%dm%02ds"):format(math.floor(n / 60), math.floor(n % 60)) end
	return ("%ds"):format(math.floor(n))
end

-- ============ world helpers ============
local function findJobCar(jobId)
	for _, m in ipairs(CollectionService:GetTagged("CustomerJobCar")) do
		if m:IsA("Model") and m:GetAttribute("CustomerJobId") == jobId then
			return m
		end
	end
	return nil
end

local function partTags()
	if PartFamilies and typeof(PartFamilies.RepairableTags) == "table" then
		return PartFamilies.RepairableTags
	end
	return { "EnginePart", "WheelModel", "RemovableBodyPanel", "ChassisPart", "BodyKit" }
end

local function findLooseParts(jobId)
	local out, seen = {}, {}
	for _, tag in ipairs(partTags()) do
		for _, m in ipairs(CollectionService:GetTagged(tag)) do
			if not seen[m] then
				if jobId == nil or m:GetAttribute("CustomerJobId") == jobId then
					seen[m] = true
					out[#out + 1] = m
				end
			end
		end
	end
	return out
end

local function findDeliveryBox()
	local best = nil
	for _, b in ipairs(CollectionService:GetTagged("PartDeliveryBox")) do
		if b:GetAttribute("DeliveryId") ~= nil then
			if not best then
				best = b
			else
				local a = tonumber(b:GetAttribute("DespawnAt")) or 0
				local c = tonumber(best:GetAttribute("DespawnAt")) or 0
				if a > c then best = b end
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

-- ============ item helpers ============
local function inventory()
	local d = getData()
	if not d then return {} end
	return toList(d.Inventory)
end

local function itemCategory(item)
	if PartInfo and PartInfo.CategoryOf then
		local ok, c = pcall(PartInfo.CategoryOf, item)
		if ok and typeof(c) == "string" then return c end
	end
	local id = tostring(item.ItemId or "")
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
	local md = item.Metadata
	if typeof(md) == "table" then return md.EngineId end
	return nil
end

local function itemDamage(item)
	local md = item.Metadata
	if typeof(md) == "table" and typeof(md.Damage) == "number" then return md.Damage end
	return 100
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

local function missingParts(job)
	if not (CarAssembly and CarAssembly.GetMissing and job and job.Vehicle) then return {} end
	local ok, m = pcall(CarAssembly.GetMissing, job.Vehicle.Id, job.Vehicle.Metadata)
	if ok and typeof(m) == "table" then return m end
	return {}
end

-- ============ UI ============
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
status.Text = "idle"
status.Position = UDim2.fromOffset(126, 0)
status.Size = UDim2.new(1, -300, 1, 0)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local function setStatus(t, color)
	status.Text = tostring(t):sub(1, 130)
	status.TextColor3 = color or C.muted
end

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
	if cb then b.MouseButton1Click:Connect(cb) end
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

-- JOB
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
local activeLabel = label(jobTab, "no active job", 12, 182, CW, 110, C.text)
label(jobTab, "TASKS", 12, 296, 60, 14, C.muted, 9)
local taskLabel = label(jobTab, "", 12, 312, CW, 120, C.muted)

-- PARTS
local partsTab = tabs["PARTS"]
local partsInfo = label(partsTab, "waiting…", 12, 12, CW, 240, C.text)
local partsLog = label(partsTab, "", 12, 258, CW, 180, C.muted)

-- INSTALL
local installTab = tabs["INSTALL"]
local installPlan = label(installTab, "waiting…", 12, 12, CW, 320, C.text)
local installLog = label(installTab, "", 12, 340, CW, 120, C.muted)

-- REPAIR
local repairTab = tabs["REPAIR"]
local repairList = label(repairTab, "waiting…", 12, 12, CW, 320, C.text)
local repairLog = label(repairTab, "", 12, 340, CW, 120, C.muted)

-- TRAVEL
local travelTab = tabs["TRAVEL"]
local travelLog = label(travelTab, "TravelToLocation(name)", 12, 170, CW, 40, C.muted)

-- LOG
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

-- state
local state = {
	auto = true,
	busy = false,
	job = nil,
	jobKey = nil,
	preview = nil,
	action = "starting",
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
	log(("accept %s $%s"):format(vehicleName(off), tostring(off.Payment)))
	state.action = "accepting"
	local ok, err = call("AcceptCustomerJob", off.Id)
	log(("  accept → %s %s"):format(tostring(ok), tostring(err)))
	task.wait(0.7)
end

local function completeJob(job)
	local missing = missingParts(job)
	if #missing > 0 then
		log("complete blocked, missing: " .. table.concat(missing, ", "))
		return false
	end
	log("complete " .. tostring(job.Id))
	state.action = "completing"
	local ok, err = call("CompleteCustomerJob", job.Id)
	log(("  complete → %s %s"):format(tostring(ok), tostring(err)))
	task.wait(0.9)
	return ok == true
end

local function openBox()
	local box = findDeliveryBox()
	if not box then return false end
	local id = box:GetAttribute("DeliveryId")
	state.action = "opening delivery"
	log("open box " .. tostring(id))
	local ok, res = call("OpenPartDelivery", id)
	local items = ok and typeof(res) == "table" and toList(res.Items) or {}
	log(("  open → %s · %d item(s)"):format(tostring(ok), #items))
	for _, item in ipairs(items) do
		log(("   · %s%s%s"):format(
			tostring(item.Name or "?"),
			item.Free and " free" or "",
			item.OnFloor and " on floor" or ""))
	end
	task.wait(0.9)
	return ok == true
end

local function pickupLoose(job)
	local loose = findLooseParts(job and job.Id)
	if #loose == 0 then return false end
	state.action = "picking up parts"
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
	state.action = "ordering parts"
	log("order " .. tostring(job.Id))
	local ok, res = call("OrderJobParts", job.Id)
	if ok and typeof(res) == "table" then
		log(("  order → %s part(s), eta %s"):format(
			tostring(res.Count or "?"), shortest(res.Seconds)))
	else
		log("  order → " .. tostring(res))
	end
	task.wait(0.9)
	return ok == true
end

local function previewParts(job)
	local ok, res = call("PreviewJobParts", job.Id)
	if ok and typeof(res) == "table" then return res end
	return nil
end

-- plan = which inventory items satisfy which install tasks
local function buildPlan(job)
	local engineId = jobEngineId(job)
	local inv = inventory()
	local plan = {}

	local tasks = toList(job.Tasks)
	for _, task in ipairs(tasks) do
		local ttype = tostring(task.Type or "")
		if not task.IsComplete and (ttype == "InstallEngineComponent" or ttype == "ReplaceBodyPanel"
			or ttype == "InstallChassisPart" or ttype == "InstallBodyPanel") then
			local cat = task.Target
			local best = nil
			for _, item in ipairs(inv) do
				if itemCategory(item) == cat then
					local dmg = itemDamage(item)
					if not isScrapped(cat, dmg) then
						local eng = itemEngine(item)
						if engineId == nil or eng == nil or eng == engineId then
							if not best or dmg > best.dmg then
								best = { item = item, dmg = dmg }
							end
						end
					end
				end
			end
			if best then plan[#plan + 1] = { task = task, item = best.item } end
		end
	end

	-- also cover anything CarAssembly says is missing
	for _, cat in ipairs(missingParts(job)) do
		local already = false
		for _, entry in ipairs(plan) do
			if entry.task.Target == cat then already = true end
		end
		if not already then
			for _, item in ipairs(inv) do
				if itemCategory(item) == cat and not isScrapped(cat, itemDamage(item)) then
					plan[#plan + 1] = { task = { Type = "InstallEngineComponent", Target = cat }, item = item }
					break
				end
			end
		end
	end

	return plan
end

local INSTALL_REMOTES = { "InstallEngineComponent", "InstallChassisPart", "InstallBodyPanel" }

local function installItem(car, entry)
	local item, cat = entry.item, entry.task.Target
	for _, remote in ipairs(INSTALL_REMOTES) do
		local ok, res = call(remote, car, item, nil)
		if ok and res == true then
			log(("install %s via %s"):format(tostring(cat), remote))
			return true
		end
		local ok2, res2 = call(remote, car, item.UUID, nil)
		if ok2 and res2 == true then
			log(("install %s via %s(UUID)"):format(tostring(cat), remote))
			return true
		end
	end
	log(("install %s → failed"):format(tostring(cat)))
	return false
end

local function runInstall(job, plan)
	local car = findJobCar(job.Id)
	if not car then
		log("install: job car not found")
		return false
	end
	state.action = "installing"
	local any = false
	for _, entry in ipairs(plan) do
		if installItem(car, entry) then any = true end
		task.wait(0.4)
	end
	return any
end

-- repair targets
local function repairTargets(job)
	local car = findJobCar(job.Id)
	local out, seen = {}, {}

	local function add(inst)
		if seen[inst] then return end
		local cat = inst:GetAttribute("EngineCategory")
		if not cat then return end
		seen[inst] = true
		out[#out + 1] = {
			inst = inst,
			cat = cat,
			dmg = tonumber(inst:GetAttribute("Damage")) or 100,
			rust = tonumber(inst:GetAttribute("Rust")) or 0,
		}
	end

	if car then
		for _, d in ipairs(car:GetDescendants()) do
			if d:GetAttribute("EngineCategory") then add(d) end
		end
	end
	for _, m in ipairs(findLooseParts(job.Id)) do
		if m:GetAttribute("EngineCategory") then add(m) end
	end
	return out
end

local function needsWork(t)
	if isScrapped(t.cat, t.dmg) then return false end -- must be replaced, not repaired
	if t.cat == "Battery" then return t.dmg <= 0 end
	return t.rust > 0 or (100 - t.dmg - t.rust) > 0
end

local function runRepair(job)
	local list = repairTargets(job)
	local targets = {}
	for _, t in ipairs(list) do
		if needsWork(t) then targets[#targets + 1] = t end
	end
	if #targets == 0 then return false end

	state.action = "repairing"
	log(("repair: %d part(s)"):format(#targets))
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
			local before = tonumber(t.inst:GetAttribute("Damage")) or 0
			local beforeRust = tonumber(t.inst:GetAttribute("Rust")) or 0
			fire("RepairPart", t.inst, factor, machine)
			task.wait(2)
			local after = tonumber(t.inst:GetAttribute("Damage")) or 0
			local afterRust = tonumber(t.inst:GetAttribute("Rust")) or 0
			if after == before and afterRust == beforeRust and machine and ShopMachines and ShopMachines.DockPivot then
				local ok, pivot = pcall(ShopMachines.DockPivot, machine, t.inst)
				if ok and pivot then
					pcall(function() t.inst:PivotTo(pivot) end)
					log(("%s %s → docked into %s"):format(t.cat, factor, machine.Name))
					task.wait(3)
				end
			else
				log(("%s %s → %d/%d → %d/%d"):format(t.cat, factor, before, beforeRust, after, afterRust))
			end
		end
	end
	return true
end

-- ============ auto brain ============
local function autoStep()
	local cj = getCJ()
	if not cj then
		state.action = "no CustomerJobs"
		return
	end

	local jobs = collectJobs(cj)
	local job = jobs[1] and jobs[1].job or nil
	local jobKey = jobs[1] and jobs[1].key or nil

	state.job = job
	state.jobKey = jobKey

	if not job then
		local offers = collectOffers(cj)
		if #offers > 0 and ready("accept", 5) then
			table.sort(offers, function(a, b)
				return (tonumber(a.Payment) or 0) > (tonumber(b.Payment) or 0)
			end)
			acceptOffer(offers[1])
		else
			state.action = "waiting for offer"
		end
		return
	end

	local incomplete = 0
	for _, t in ipairs(toList(job.Tasks)) do
		if not t.IsComplete then incomplete += 1 end
	end
	local missing = missingParts(job)

	-- 1 · everything done
	if incomplete == 0 and #missing == 0 then
		if ready("complete", 4) then completeJob(job) end
		return
	end

	-- 2 · a delivery box is sitting there
	if findDeliveryBox() then
		if ready("open", 3) then openBox() end
		return
	end

	-- 3 · loose parts on the floor
	if #findLooseParts(job.Id) > 0 then
		if ready("pickup", 3) then pickupLoose(job) end
		return
	end

	-- 4 · install from inventory
	local plan = buildPlan(job)
	if #plan > 0 then
		if ready("install", 2) then runInstall(job, plan) end
		return
	end

	-- 5 · repair worn parts
	local dirty = false
	for _, t in ipairs(repairTargets(job)) do
		if needsWork(t) then dirty = true break end
	end
	if dirty then
		if ready("repair", 10) then runRepair(job) end
		return
	end

	-- 6 · order what's missing
	if ready("order", 15) then
		local preview = previewParts(job)
		if preview then
			state.preview = preview
			local items = toList(preview.Items)
			local onWay = tonumber(preview.OnTheWay) or 0
			if #items > 0 and onWay == 0 then
				orderParts(job)
			elseif onWay > 0 then
				state.action = ("%d part(s) on the way"):format(onWay)
			else
				state.action = "waiting on server"
			end
		end
	end
end

-- ============ render ============
local function render()
	local cj, d = getCJ()
	if not cj then
		setStatus("no CustomerJobs", C.bad)
		return
	end

	local jobs = collectJobs(cj)
	local job = jobs[1] and jobs[1].job or nil
	local offers = collectOffers(cj)

	-- offers list
	for _, ch in ipairs(offersFrame:GetChildren()) do
		if ch:IsA("Frame") then ch:Destroy() end
	end
	table.sort(offers, function(a, b)
		return (tonumber(a.Payment) or 0) > (tonumber(b.Payment) or 0)
	end)
	for i, off in ipairs(offers) do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -8, 0, 26)
		row.BackgroundColor3 = C.surface
		row.BorderSizePixel = 0
		row.Parent = offersFrame
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

		label(row, ("%s   $%s"):format(vehicleName(off), tostring(off.Payment or "?")),
			8, 4, 220, 18, C.text, 11)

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

	-- active job
	local lines = {}
	if job then
		lines[#lines + 1] = ("%s  ·  %s"):format(vehicleName(job), tostring(job.CustomerName or ""))
		lines[#lines + 1] = ("payment  $%s"):format(tostring(job.Payment or "?"))
		lines[#lines + 1] = ("engine   %s"):format(tostring(jobEngineId(job) or "?"))
		lines[#lines + 1] = ("found at %s"):format(tostring(state.jobKey or "?"))
		local missing = missingParts(job)
		lines[#lines + 1] = ("missing  %s"):format(#missing > 0 and table.concat(missing, ", ") or "none")
	else
		lines[#lines + 1] = "no active job"
		lines[#lines + 1] = ("next offer  %s"):format(shortest((cj.NextOfferAt or 0) - os.time()))
		lines[#lines + 1] = ("completed   %s"):format(tostring(cj.CompletedCount or 0))
		lines[#lines + 1] = ("offers      %d"):format(#offers)
	end

	jobTab.Parent = content
	activeLabel.Text = table.concat(lines, "\n")

	local tl = {}
	if job then
		for _, t in ipairs(toList(job.Tasks)) do
			tl[#tl + 1] = ("%s %-24s %s"):format(
				t.IsComplete and "✓" or "·",
				tostring(t.Type or "?"),
				tostring(t.Target or ""))
		end
	end
	taskLabel.Text = #tl > 0 and table.concat(tl, "\n") or ""

	-- parts tab
	local pv = state.preview
	if pv then
		local pl = {}
		pl[#pl + 1] = ("%s  ·  eta %s  ·  $%s"):format(
			tostring(pv.JobLabel or "job"), shortest(pv.Seconds), tostring(pv.Total or 0))
		pl[#pl + 1] = ("owned %s   on way %s   unavailable %s"):format(
			tostring(pv.Owned or 0), tostring(pv.OnTheWay or 0), tostring(pv.Unavailable or 0))
		pl[#pl + 1] = ""
		for _, item in ipairs(toList(pv.Items)) do
			pl[#pl + 1] = ("· %-22s %-14s %s"):format(
				tostring(item.Name or "?"), tostring(item.Fits or ""),
				item.Free and "FREE" or ("$" .. tostring(item.Price or 0)))
		end
		local inv = inventory()
		pl[#pl + 1] = ""
		pl[#pl + 1] = ("inventory items: %d"):format(#inv)
		partsInfo.Text = table.concat(pl, "\n")
	else
		partsInfo.Text = ("inventory items: %d\n\nwaiting for a job…"):format(#inventory())
	end
	partsLog.Text = "action: " .. state.action

	-- install tab
	if job then
		local plan = buildPlan(job)
		local il = {}
		if #plan == 0 then
			il[#il + 1] = "nothing installable from inventory"
		else
			for _, entry in ipairs(plan) do
				il[#il + 1] = ("· %-18s ← %s (dmg %d)"):format(
					tostring(entry.task.Target), tostring(entry.item.ItemId), itemDamage(entry.item))
			end
		end
		installPlan.Text = table.concat(il, "\n")
	else
		installPlan.Text = "no active job"
	end
	installLog.Text = "action: " .. state.action

	-- repair tab
	if job then
		local rl = {}
		for _, t in ipairs(repairTargets(job)) do
			local state_ = "ok"
			if isScrapped(t.cat, t.dmg) then
				state_ = "REPLACE"
			elseif needsWork(t) then
				state_ = "repair"
			end
			rl[#rl + 1] = ("%-16s dmg %3d rust %3d  %s"):format(t.cat, t.dmg, t.rust, state_)
		end
		repairList.Text = #rl > 0 and table.concat(rl, "\n") or "no parts found"
	else
		repairList.Text = "no active job"
	end
	repairLog.Text = "action: " .. state.action

	setStatus(
		(state.auto and "AUTO · " or "MANUAL · ") .. state.action,
		state.auto and C.ok or C.muted)
end

-- ============ wiring ============
autoBtn.MouseButton1Click:Connect(function()
	state.auto = not state.auto
	autoBtn.Text = state.auto and "AUTO ON" or "AUTO OFF"
	autoBtn.BackgroundColor3 = state.auto and Color3.fromRGB(50, 110, 70) or C.surface
	log("auto " .. (state.auto and "on" or "off"))
end)

copyLogBtn.MouseButton1Click:Connect(function()
	local text = table.concat(logLines, "\n")
	local done = false
	if type(setclipboard) == "function" then done = pcall(setclipboard, text) end
	if not done and type(toclipboard) == "function" then done = pcall(toclipboard, text) end
	copyLogBtn.Text = done and ("Copied " .. #text) or "clipboard blocked"
	task.delay(1.5, function()
		if copyLogBtn.Parent then copyLogBtn.Text = "Copy log" end
	end)
end)

for _, name in ipairs({ "YourGarage", "PartsStore", "PerformanceShop", "PaintShop",
	"WheelStore", "Auctions", "Dealership", "Junkyard", "DragStrip", "HighBuyer" }) do
	local i = table.find({ "YourGarage", "PartsStore", "PerformanceShop", "PaintShop",
		"WheelStore", "Auctions", "Dealership", "Junkyard", "DragStrip", "HighBuyer" }, name)
	local col = (i - 1) % 3
	local row = math.floor((i - 1) / 3)
	local b = button(name, travelTab, 12 + col * 176, 12 + row * 34, 164, 28, C.surface)
	b.MouseButton1Click:Connect(function()
		local ok, res = call("TravelToLocation", name)
		travelLog.Text = ("%s → %s %s"):format(name, tostring(ok), tostring(res))
		log("travel " .. name .. " → " .. tostring(res))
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
		local delta = move.Position - dragStart
		win.Position = UDim2.new(
			startPos.X.Scale, startPos.X.Offset + delta.X,
			startPos.Y.Scale, startPos.Y.Offset + delta.Y)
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
	local cj = getCJ()
	if cj then
		log("CJ keys: " .. keyList(cj))
		local jobs = collectJobs(cj)
		log(("jobs found: %d"):format(#jobs))
		for _, entry in ipairs(jobs) do
			log(("  job at %s · %s"):format(entry.key, vehicleName(entry.job)))
		end
		log(("offers found: %d"):format(#collectOffers(cj)))
	else
		log("CustomerJobs missing")
	end
end

refreshLog()
render()
gui.Parent = playerGui
print("[JobLoop] ready · auto " .. tostring(state.auto))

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