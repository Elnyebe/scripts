-- Remote Job Bot r2 · safe boot + captured remote flow
print("[JobBot] r2 loading")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local CS = game:GetService("CollectionService")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "RemoteJobGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local bootFrame = Instance.new("Frame")
bootFrame.Position = UDim2.fromOffset(20, 20)
bootFrame.Size = UDim2.fromOffset(460, 90)
bootFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
bootFrame.BorderSizePixel = 0
bootFrame.Parent = gui
Instance.new("UICorner", bootFrame).CornerRadius = UDim.new(0, 8)

local bootLabel = Instance.new("TextLabel")
bootLabel.Position = UDim2.fromOffset(10, 8)
bootLabel.Size = UDim2.new(1, -20, 1, -16)
bootLabel.BackgroundTransparency = 1
bootLabel.Font = Enum.Font.Code
bootLabel.TextSize = 12
bootLabel.TextWrapped = true
bootLabel.TextXAlignment = Enum.TextXAlignment.Left
bootLabel.TextYAlignment = Enum.TextYAlignment.Top
bootLabel.TextColor3 = Color3.fromRGB(255, 130, 130)
bootLabel.Text = "BOOT..."
bootLabel.Parent = bootFrame

local bootOk, bootErr = pcall(function()

local old = playerGui:FindFirstChild("RemoteJobGui")
if old and old ~= gui then old:Destroy() end

local function safeRequire(inst)
	if not inst then return nil end
	local ok, m = pcall(require, inst)
	if ok and type(m) == "table" then return m end
	return nil
end

local function findRemote(name)
	local rem = RS:FindFirstChild("Remotes")
	local f = rem and rem:FindFirstChild("Functions")
	local e = rem and rem:FindFirstChild("Events")
	return (f and f:FindFirstChild(name))
		or (e and e:FindFirstChild(name))
		or RS:FindFirstChild(name, true)
end

local R = {
	Accept = findRemote("AcceptCustomerJob"),
	Complete = findRemote("CompleteCustomerJob"),
	DetachEngine = findRemote("DetachEnginePart"),
	DetachChassis = findRemote("DetachChassisPart"),
	Repair = findRemote("RepairPart"),
	InstallEngine = findRemote("InstallEngineComponent"),
	InstallChassis = findRemote("InstallChassisPart"),
	Withdraw = findRemote("WithdrawPart"),
	Travel = findRemote("TravelToLocation"),
}

local PS = player:WaitForChild("PlayerScripts")
local Modules = PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")

local ClientData = safeRequire(Modules and Modules:FindFirstChild("ClientData"))
local CarPartCmds = safeRequire(Modules and Modules:FindFirstChild("CarPartCmds"))
local CarAssembly = safeRequire(Shared and Shared:FindFirstChild("CarAssembly"))
local PartCondition = safeRequire(Shared and Shared:FindFirstChild("PartCondition"))
local ShopMachines = safeRequire(Shared and Shared:FindFirstChild("ShopMachines"))

local S = { auto = true, busy = false, action = "start" }
local logs, taskLines = {}, {}
local LOG_MAX = 250
_G.__RemoteJobState = S

local function log(msg)
	logs[#logs + 1] = os.date("%H:%M:%S") .. " " .. tostring(msg)
	if #logs > LOG_MAX then table.remove(logs, 1) end
end

local function field(t, k, d)
	if type(t) ~= "table" then return d end
	local ok, v = pcall(function() return t[k] end)
	if ok and v ~= nil then return v end
	return d
end

local function catOf(v)
	if type(v) == "string" then return v end
	if type(v) == "table" then
		return field(v, "Name", nil) or field(v, "Id", nil) or field(v, "Category", nil)
	end
	if v then
		local ok, n = pcall(function() return v.Name end)
		if ok then return tostring(n) end
	end
	return nil
end

local function attr(inst, name)
	if not inst then return nil end
	local ok, v = pcall(function() return inst:GetAttribute(name) end)
	if ok then return v end
	return nil
end

local function isModel(inst)
	if not inst then return false end
	local ok, r = pcall(function() return inst:IsA("Model") end)
	return ok and r
end

local function isBase(inst)
	if not inst then return false end
	local ok, r = pcall(function() return inst:IsA("BasePart") end)
	return ok and r
end

local cache = { at = 0, d = nil }
local function data()
	local now = os.clock()
	if cache.d and now - cache.at < 0.4 then return cache.d end
	local d = nil
	if ClientData and type(ClientData.Get) == "function" then
		local ok, r = pcall(function() return ClientData.Get(true) end)
		if ok and type(r) == "table" then d = r end
	end
	cache.d, cache.at = d, now
	return d
end

local function array(t, max)
	max = max or 64
	local out = {}
	if type(t) ~= "table" then return out end
	local ok, n = pcall(function() return #t end)
	if not ok or type(n) ~= "number" then n = 0 end
	for i = 1, math.min(n, max) do
		local o, v = pcall(function() return t[i] end)
		if o and v then out[#out + 1] = v end
	end
	return out
end

local function activeJob()
	local d = data()
	if not d then return nil end
	local cj = field(d, "CustomerJobs", nil)
	for _, j in ipairs(array(field(cj, "ActiveJobs", nil), 8)) do
		if type(j) == "table" and field(j, "Id", nil) then return j end
	end
	return nil
end

local function firstOffer()
	local d = data()
	if not d then return nil end
	local cj = field(d, "CustomerJobs", nil)
	for _, o in ipairs(array(field(cj, "Offers", nil), 16)) do
		if type(o) == "table" and field(o, "Id", nil) then return o end
	end
	return nil
end

local function vehicleId(job)
	return catOf(field(job, "Vehicle", nil))
end

local function engineId(job)
	local v = field(job, "Vehicle", nil)
	local md = field(v, "Metadata", nil)
	local lo = field(md, "Loadout", nil)
	local e = field(lo, "EngineId", nil) or field(md, "EngineId", nil)
	if type(e) == "string" and e ~= "" then return e end

	if CarPartCmds and type(CarPartCmds.GetEngineId) == "function" then
		local probe = {}
		local ok, r = pcall(function() return CarPartCmds.GetEngineId(probe) end)
		if ok and type(r) == "string" and r ~= "" then return r end
		for _, k in ipairs({ "EngineId", "Engine", "EngineDirId", "Id", "Name" }) do
			local ok2, x = pcall(function() return probe[k] end)
			if ok2 and type(x) == "string" and x ~= "" then return x end
		end
	end
	return nil
end

local function findCar(job)
	local id = vehicleId(job)
	local root = WS:FindFirstChild("__PLAYERCARS")
	if root and id then
		local c = root:FindFirstChild(id)
		if c then return c end
	end
	local jid = field(job, "Id", nil)
	for _, m in ipairs(CS:GetTagged("CustomerJobCar")) do
		local ok, a = pcall(function() return m:GetAttribute("CustomerJobId") end)
		if ok and a == jid then return m end
	end
	return nil
end

local KNOWN = {
	Battery = true, Block = true, EngineBlock = true, Radiator = true,
	Transmission = true, ValveCover = true, IntakeManifold = true,
	ExhaustManifold = true, Intercooler = true, Wiring = true, ECU = true,
}

local function canon(c)
	if type(c) ~= "string" then return nil end
	local t = c:gsub("[%s_]+", "")
	t = t:gsub("^%l", string.upper)
	if t == "Engine" or t == "EngineBlock" or t == "Motor" then return "Block" end
	if t == "Intake" then return "IntakeManifold" end
	if t == "Exhaust" then return "ExhaustManifold" end
	if t == "Valve" then return "ValveCover" end
	if t == "Wire" or t == "Harness" then return "Wiring" end
	if t == "Gearbox" then return "Transmission" end
	return t
end

local function topPart(root, inst, cat)
	local top = inst
	local p = inst.Parent
	while p and p ~= root and p:IsDescendantOf(root) do
		local c = attr(p, "EngineCategory")
		if c and canon(c) == cat then top = p end
		p = p.Parent
	end
	return top
end

local function installedParts(car)
	local out, seen = {}, {}
	if not car then return out end
	for _, d in ipairs(car:GetDescendants()) do
		local cat = canon(attr(d, "EngineCategory"))
		if cat and KNOWN[cat] and (isModel(d) or isBase(d)) then
			local top = topPart(car, d, cat)
			if not seen[top] then
				seen[top] = true
				out[#out + 1] = { inst = top, cat = cat }
			end
		end
	end
	return out
end

local function looseParts()
	local out, seen = {}, {}
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	if loose then
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do
				local cat = canon(attr(d, "EngineCategory"))
				if cat and KNOWN[cat] and (isModel(d) or isBase(d)) then
					local top = topPart(root, d, cat)
					if not seen[top] then
						seen[top] = true
						out[#out + 1] = { inst = top, cat = cat }
					end
				end
			end
		end
	end
	for _, d in ipairs(CS:GetTagged("DetachedEnginePart")) do
		local cat = canon(attr(d, "EngineCategory"))
		if cat and KNOWN[cat] and not seen[d] then
			seen[d] = true
			out[#out + 1] = { inst = d, cat = cat }
		end
	end
	return out
end

local function damage(inst)
	return tonumber(attr(inst, "Damage")) or 100
end

local function rust(inst)
	return tonumber(attr(inst, "Rust")) or 0
end

local function scrapped(cat, dmg)
	if cat == "Battery" then return false end
	if PartCondition and type(PartCondition.IsScrapped) == "function" then
		local ok, r = pcall(function() return PartCondition.IsScrapped(cat, dmg) end)
		if ok then return r end
	end
	return dmg < 15
end

local function deficit(inst, cat, factor)
	local d, r = damage(inst), rust(inst)
	if factor == "Rust" then return r end
	if factor == "Wear" then return math.max(0, 100 - d - r) end
	if factor == "Charge" then
		if cat == "Battery" and d < 100 then return 100 - d end
		return 0
	end
	return 0
end

local DETACH_ORDER = {
	"Battery", "Wiring", "IntakeManifold", "ExhaustManifold",
	"ValveCover", "Intercooler", "Radiator", "Transmission", "Block",
}

local function detachOne(car, e)
	local part = e.inst
	local remote = e.cat == "Battery" and R.DetachChassis or R.DetachEngine
	if not remote then return false end

	for _ = 1, 12 do
		pcall(function() remote:InvokeServer(part) end)
		task.wait(0.12)
		local ok, inside = pcall(function() return part:IsDescendantOf(car) end)
		if ok and not inside then
			log("detach " .. e.cat)
			return true
		end
	end
	return false
end

local function teardown(car)
	for _ = 1, 6 do
		local parts = installedParts(car)
		if #parts == 0 then break end
		local did = false
		for _, cat in ipairs(DETACH_ORDER) do
			for _, e in ipairs(parts) do
				if e.cat == cat and detachOne(car, e) then did = true end
			end
		end
		if not did then break end
	end
	log("teardown done")
end

local function machine(factor)
	local name = nil
	if ShopMachines and type(ShopMachines.FindByFactor) == "function" then
		local ok, n = pcall(function() return ShopMachines.FindByFactor(factor) end)
		if ok and type(n) == "string" then name = n end
	end
	if not name then
		name = ({ Wear = "PartPolisher", Rust = "UltrasonicCleaner", Charge = "BatteryCharger" })[factor]
	end

	local debris = WS:FindFirstChild("__DEBRIS")
	local interiors = debris and debris:FindFirstChild("PlayerShopInteriors")
	if not interiors then return nil end

	for _, shop in ipairs(interiors:GetChildren()) do
		local mf = shop:FindFirstChild("_MACHINES")
		if mf then
			for _, m in ipairs(mf:GetChildren()) do
				local ok, n = pcall(function() return m.Name end)
				if ok and n == name then return m end
			end
		end
	end
	return nil
end

local function dock(inst, m)
	if not m then return nil end
	local piv = nil
	if ShopMachines and type(ShopMachines.DockPivot) == "function" then
		local ok, p = pcall(function() return ShopMachines.DockPivot(m, inst) end)
		if ok then piv = p end
	end
	if not piv and ShopMachines and type(ShopMachines.GetMount) == "function" then
		local ok, p = pcall(function() return ShopMachines.GetMount(m) end)
		if ok then piv = p end
	end
	if piv then
		pcall(function() inst:PivotTo(piv) end)
		pcall(function() inst:SetAttribute("Repairing", true) end)
	end
	return piv
end

local function undock(inst)
	pcall(function() inst:SetAttribute("Repairing", false) end)
end

local function repairBatch(factor, waitAfter)
	if not R.Repair then return end
	local m = machine(factor)
	local n = 0
	for _, e in ipairs(looseParts()) do
		if factor == "Charge" and e.cat ~= "Battery" then continue end
		if not scrapped(e.cat, damage(e.inst)) and deficit(e.inst, e.cat, factor) > 0 then
			dock(e.inst, m)
			pcall(function() R.Repair:FireServer(e.inst, factor, nil) end)
			undock(e.inst)
			log("repair " .. e.cat .. " " .. factor)
			n = n + 1
		end
	end
	log("repair pass " .. factor .. " " .. n)
	if waitAfter then task.wait(8) end
end

local INSTALL_ORDER = {
	"Block", "Transmission", "Radiator", "Battery", "ValveCover",
	"IntakeManifold", "ExhaustManifold", "Intercooler", "Wiring",
}

local function findLoose(cat)
	for _, e in ipairs(looseParts()) do
		if e.cat == cat and not scrapped(cat, damage(e.inst)) then return e.inst end
	end
	return nil
end

local function withdrawFor(cat)
	local d = data()
	local inv = field(d, "Inventory", nil)
	for _, item in ipairs(array(inv, 200)) do
		local md = field(item, "Metadata", nil)
		local raw = field(md, "EngineCategory", nil)
			or field(item, "EngineCategory", nil)
			or field(item, "Category", nil)
		if canon(raw) == cat then
			local uuid = field(item, "UUID", nil)
				or field(md, "UUID", nil)
				or field(md, "Id", nil)
			if uuid then
				pcall(function() if R.Withdraw then R.Withdraw:InvokeServer(uuid) end end)
				cache.at = 0
				task.wait(0.5)
				return true
			end
		end
	end
	return false
end

local function installInto(car, part, cat)
	local remote = cat == "Battery" and R.InstallChassis or R.InstallEngine
	if not remote or not part then return false end
	for _ = 1, 4 do
		pcall(function() remote:InvokeServer(car, part, nil) end)
		task.wait(0.15)
		for _, e in ipairs(installedParts(car)) do
			if e.cat == cat then
				log("install " .. cat)
				return true
			end
		end
	end
	return false
end

local function installAll(car)
	for _, cat in ipairs(INSTALL_ORDER) do
		local part = findLoose(cat)
		if not part then
			withdrawFor(cat)
			part = findLoose(cat)
		end
		if part then installInto(car, part, cat) end
	end
end

local function readyToComplete(job)
	if not CarAssembly or type(CarAssembly.GetMissing) ~= "function" then return true end
	local id = vehicleId(job)
	local ok, m = pcall(function() return CarAssembly.GetMissing(id, {}) end)
	if not ok then return true end
	if type(m) ~= "table" then return true end
	local n = 0
	for _ in pairs(m) do n = n + 1 end
	return n == 0
end

local function process(job)
	local id = tostring(field(job, "Id", "?"))
	taskLines = {}
	for _, t in ipairs(array(field(job, "Tasks", nil), 32)) do
		taskLines[#taskLines + 1] = tostring(field(t, "Type", "?"))
			.. ":" .. tostring(catOf(field(t, "Target", nil)))
			.. ":" .. tostring(field(t, "IsComplete", false))
	end

	log("job " .. id:sub(1, 8) .. " " .. tostring(vehicleId(job))
		.. " engine " .. tostring(engineId(job)))

	local car = findCar(job)
	if not car then
		log("car not found")
		return
	end

	teardown(car)
	repairBatch("Wear", true)
	repairBatch("Rust", false)
	repairBatch("Charge", false)
	installAll(car)
	task.wait(0.5)

	if readyToComplete(job) then
		local ok, a = pcall(function() return R.Complete:InvokeServer(id) end)
		log("complete " .. tostring(a))
	else
		log("complete held")
	end
end

local lastJob = nil
local function tick()
	local job = activeJob()
	if job then
		local id = tostring(field(job, "Id", "?"))
		if id ~= lastJob then
			lastJob = id
			S.busy = true
			S.action = "working"
			pcall(process, job)
			S.busy = false
			task.wait(1)
		end
		S.action = S.busy and "working" or "idle"
	else
		lastJob = nil
		local off = firstOffer()
		if off then
			local oid = field(off, "Id", nil)
			if oid then
				local ok, a = pcall(function() return R.Accept:InvokeServer(oid) end)
				log("accept " .. tostring(oid):sub(1, 8) .. " " .. tostring(a))
				task.wait(1)
			end
			S.action = "accepting"
		else
			S.action = "waiting"
		end
	end
end

-- ================= UI =================

local C = {
	bg = Color3.fromRGB(18, 18, 22),
	head = Color3.fromRGB(30, 30, 36),
	panel = Color3.fromRGB(26, 26, 32),
	surf = Color3.fromRGB(44, 44, 54),
	hover = Color3.fromRGB(60, 60, 72),
	text = Color3.fromRGB(238, 238, 244),
	muted = Color3.fromRGB(148, 148, 162),
	accent = Color3.fromRGB(96, 126, 255),
	ok = Color3.fromRGB(92, 214, 132),
	line = Color3.fromRGB(64, 64, 78),
}

local W, H = 700, 520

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
head.Size = UDim2.new(1, 0, 0, 32)
head.BackgroundColor3 = C.head
head.BorderSizePixel = 0
head.Active = true
head.Parent = win
Instance.new("UICorner", head).CornerRadius = UDim.new(0, 12)

local title = Instance.new("TextLabel")
title.Text = "REMOTE JOB BOT r2"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.fromOffset(150, 32)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 12
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "start"
status.Position = UDim2.fromOffset(164, 0)
status.Size = UDim2.fromOffset(300, 32)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local function btn(text, parent, x, y, w, h, color)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h or 24)
	b.BackgroundColor3 = color or C.surf
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.TextSize = 10
	b.TextColor3 = C.text
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
	b.MouseLeave:Connect(function() b.BackgroundColor3 = color or C.surf end)
	return b
end

local sidebar = Instance.new("Frame")
sidebar.Position = UDim2.fromOffset(10, 40)
sidebar.Size = UDim2.fromOffset(90, H - 50)
sidebar.BackgroundColor3 = C.panel
sidebar.BorderSizePixel = 0
sidebar.Parent = win
Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 8)

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(108, 40)
content.Size = UDim2.fromOffset(W - 118, H - 50)
content.BackgroundColor3 = C.panel
content.BorderSizePixel = 0
content.Parent = win
Instance.new("UICorner", content).CornerRadius = UDim.new(0, 8)

local tabNames = { "LOG", "BAY", "TRAVEL" }
local tabs, tabBtns = {}, {}
for i, n in ipairs(tabNames) do
	local t = Instance.new("Frame")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Visible = (i == 1)
	t.Parent = content
	tabs[n] = t
	local b = btn(n, sidebar, 8, 8 + (i - 1) * 32, 74, 26, i == 1 and C.accent or C.surf)
	tabBtns[n] = b
	b.MouseButton1Click:Connect(function()
		for k, tab in pairs(tabs) do
			tab.Visible = (k == n)
			tabBtns[k].BackgroundColor3 = (k == n) and C.accent or C.surf
		end
	end)
end

local autoBtn = btn("AUTO ON", sidebar, 8, H - 38, 74, 26, Color3.fromRGB(50, 110, 70))
autoBtn.MouseButton1Click:Connect(function()
	S.auto = not S.auto
	autoBtn.Text = S.auto and "AUTO ON" or "AUTO OFF"
	autoBtn.BackgroundColor3 = S.auto and Color3.fromRGB(50, 110, 70) or C.surf
end)

local logTab = tabs.LOG
local logBox = Instance.new("TextBox")
logBox.Position = UDim2.fromOffset(8, 8)
logBox.Size = UDim2.new(1, -16, 1, -16)
logBox.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
logBox.BorderSizePixel = 0
logBox.Font = Enum.Font.Code
logBox.TextSize = 10
logBox.TextXAlignment = Enum.TextXAlignment.Left
logBox.TextYAlignment = Enum.TextYAlignment.Top
logBox.TextWrapped = true
logBox.TextColor3 = C.text
logBox.Text = "(empty)"
logBox.ClearTextOnFocus = false
logBox.Parent = logTab
pcall(function() logBox.MultiLine = true end)
pcall(function() logBox.ReadOnly = true end)
Instance.new("UICorner", logBox).CornerRadius = UDim.new(0, 8)

local bayTab = tabs.BAY
local bayInfo = Instance.new("TextLabel")
bayInfo.Position = UDim2.fromOffset(10, 10)
bayInfo.Size = UDim2.new(1, -20, 1, -20)
bayInfo.BackgroundTransparency = 1
bayInfo.Font = Enum.Font.Code
bayInfo.TextSize = 10
bayInfo.TextXAlignment = Enum.TextXAlignment.Left
bayInfo.TextYAlignment = Enum.TextYAlignment.Top
bayInfo.TextWrapped = true
bayInfo.TextColor3 = C.text
bayInfo.Text = "..."
bayInfo.Parent = bayTab

local travelTab = tabs.TRAVEL
local travelInfo = Instance.new("TextLabel")
travelInfo.Text = "TravelToLocation"
travelInfo.Position = UDim2.fromOffset(10, 150)
travelInfo.Size = UDim2.new(1, -20, 0, 24)
travelInfo.BackgroundTransparency = 1
travelInfo.Font = Enum.Font.Code
travelInfo.TextSize = 10
travelInfo.TextXAlignment = Enum.TextXAlignment.Left
travelInfo.TextColor3 = C.muted
travelInfo.Parent = travelTab

local places = {
	"YourGarage", "PartsStore", "PerformanceShop", "PaintShop", "WheelStore",
	"Auctions", "Dealership", "Junkyard", "DragStrip", "HighBuyer",
}
for i, name in ipairs(places) do
	local col = (i - 1) % 3
	local row = math.floor((i - 1) / 3)
	local b = btn(name, travelTab, 10 + col * 170, 10 + row * 34, 158, 26, C.surf)
	b.MouseButton1Click:Connect(function()
		local ok, a = pcall(function()
			if R.Travel then return R.Travel:InvokeServer(name) end
			return "missing remote"
		end)
		travelInfo.Text = name .. " -> " .. tostring(a)
	end)
end

local travelBox = Instance.new("TextBox")
travelBox.Position = UDim2.fromOffset(10, 116)
travelBox.Size = UDim2.fromOffset(330, 26)
travelBox.BackgroundColor3 = C.surf
travelBox.BorderSizePixel = 0
travelBox.Font = Enum.Font.Code
travelBox.TextSize = 10
travelBox.TextColor3 = C.text
travelBox.PlaceholderText = "custom location"
travelBox.Text = ""
travelBox.Parent = travelTab
Instance.new("UICorner", travelBox).CornerRadius = UDim.new(0, 6)

btn("Go", travelTab, 348, 116, 50, 26, C.accent).MouseButton1Click:Connect(function()
	local name = travelBox.Text
	if name == "" then return end
	local ok, a = pcall(function()
		if R.Travel then return R.Travel:InvokeServer(name) end
		return "missing remote"
	end)
	travelInfo.Text = name .. " -> " .. tostring(a)
end)

local copyLogBtn = btn("Copy LOG", head, 470, 4, 78, 24, C.accent)
local copyTaskBtn = btn("Copy TASKS", head, 554, 4, 92, 24, Color3.fromRGB(70, 90, 150))
local killBtn = btn("X", head, 652, 4, 34, 24, Color3.fromRGB(130, 38, 38))

local function clip(text)
	if type(setclipboard) == "function" and pcall(setclipboard, text) then return true end
	if type(toclipboard) == "function" and pcall(toclipboard, text) then return true end
	return false
end

local function copy(text, b, label)
	local ok = clip(text)
	b.Text = ok and "Copied" or "Select"
	status.Text = ok and "copied" or "select text in box"
	pcall(function()
		if not ok then
			logBox.ReadOnly = false
			logBox:CaptureFocus()
			logBox.SelectionStart = 1
			logBox.SelectionEnd = #text + 1
		end
	end)
	task.delay(1.3, function() if b.Parent then b.Text = label end end)
end

copyLogBtn.MouseButton1Click:Connect(function()
	copy(table.concat(logs, "\n"), copyLogBtn, "Copy LOG")
end)
copyTaskBtn.MouseButton1Click:Connect(function()
	copy(table.concat(taskLines, "\n"), copyTaskBtn, "Copy TASKS")
end)
killBtn.MouseButton1Click:Connect(function()
	S.auto = false
	pcall(function() gui.Parent = nil end)
	gui:Destroy()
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
			startPos.X.Scale, startPos.X.Offset + d.X,
			startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end)
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

local function refreshLog()
	local text = #logs > 0 and table.concat(logs, "\n") or "(empty)"
	if logBox.Text ~= text then logBox.Text = text end
end

log("r2 ready · captured remote flow")
log("Wear -> wait 8s -> Rust -> Charge")

task.spawn(function()
	while gui.Parent and S.auto do
		pcall(refreshLog)

		local job = activeJob()
		if job then
			local car = findCar(job)
			local lines = {}
			if car then
				for _, e in ipairs(installedParts(car)) do
					lines[#lines + 1] = e.cat
						.. " dmg=" .. tostring(damage(e.inst))
						.. " rust=" .. tostring(rust(e.inst))
				end
			else
				lines[1] = "no car"
			end
			for _, e in ipairs(looseParts()) do
				lines[#lines + 1] = "loose " .. e.cat
			end
			bayInfo.Text = table.concat(lines, "\n")
		end

		local ok, err = pcall(tick)
		if not ok then log("tick error: " .. tostring(err)) end

		status.Text = (S.auto and "AUTO - " or "MANUAL - ") .. S.action
		status.TextColor3 = S.busy and C.accent or C.ok
		task.wait(0.4)
	end
end)

bootLabel.Text = "READY"
bootFrame.Visible = false

end)

if not bootOk then
	bootLabel.Text = "ERROR: " .. tostring(bootErr)
	bootFrame.Visible = true
end

gui.Parent = playerGui