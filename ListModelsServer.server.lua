-- Job Loop v5 · engine bay · polished
print("[JobLoop] loading")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local UIS = game:GetService("UserInputService")
local WS = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("JobLoopGui")
if old then old:Destroy() end

local PS = player:WaitForChild("PlayerScripts")
local Modules = PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")

local function req(p, n)
	if not p then return nil end
	local c = p:FindFirstChild(n)
	if not c then return nil end
	local ok, m = pcall(require, c)
	if ok and type(m) == "table" then return m end
	return nil
end

local ClientData    = req(Modules, "ClientData")
local PartCondition = req(Shared, "PartCondition")
local CarAssembly   = req(Shared, "CarAssembly")
local ShopMachines  = req(Shared, "ShopMachines")
local PartFamilies  = req(Shared, "PartFamilies")

local Rem = RS:FindFirstChild("Remotes")
local RF = Rem and Rem:FindFirstChild("Functions")
local RE = Rem and Rem:FindFirstChild("Events")

-- ================= log =================
local logLines, LOG_MAX = {}, 260
local function log(msg)
	logLines[#logLines + 1] = ("%s %s"):format(os.date("%H:%M:%S"), tostring(msg))
	if #logLines > LOG_MAX then table.remove(logLines, 1) end
end

-- ================= remotes =================
local function call(name, ...)
	if not RF then return false, "no Functions" end
	local f = RF:FindFirstChild(name)
	if not f then return false, "no remote " .. name end
	local a = table.pack(...)
	local ok, r1, r2 = pcall(function() return f:InvokeServer(table.unpack(a, 1, a.n)) end)
	if not ok then return false, tostring(r1) end
	return r1, r2
end

local function fire(name, ...)
	if not RE then return false end
	local e = RE:FindFirstChild(name)
	if not e then return false end
	local a = table.pack(...)
	pcall(function() e:FireServer(table.unpack(a, 1, a.n)) end)
	return true
end

-- ================= data (proxy-safe array reads) =================
local function field(t, name, default)
	if type(t) ~= "table" then return default end
	local ok, v = pcall(function() return t[name] end)
	if ok and v ~= nil then return v end
	return default
end

local function arrItems(t, max)
	max = max or 200
	local out = {}
	if type(t) ~= "table" then return out end
	local okLen, n = pcall(function() return #t end)
	if not okLen or type(n) ~= "number" then n = 0 end
	local limit = math.max(n or 0, 0)
	for i = 1, max do
		local ok, v = pcall(function() return t[i] end)
		if ok and v ~= nil then
			out[#out + 1] = v
			if i > limit then limit = i end
		elseif i > limit and i > 3 then
			break
		end
	end
	return out
end

local function rawData()
	if ClientData and ClientData.Get then
		local ok, d = pcall(ClientData.Get, true)
		if ok and type(d) == "table" then return d end
	end
	return nil
end

local function getCJ()
	local d = rawData()
	if not d then return nil end
	local cj = field(d, "CustomerJobs", nil)
	if type(cj) == "table" then return cj end
	return nil
end

local function getActiveJob(cj)
	for _, j in ipairs(arrItems(field(cj, "ActiveJobs", nil), 8)) do
		if type(j) == "table" and field(j, "Id", nil) ~= nil then return j end
	end
	return nil
end

local function getOffers(cj)
	local out = {}
	for _, o in ipairs(arrItems(field(cj, "Offers", nil), 32)) do
		if type(o) == "table" and field(o, "Id", nil) ~= nil then out[#out + 1] = o end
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

-- ================= item helpers =================
local function itemCategory(item)
	local id = tostring(field(item, "ItemId", "") or "")
	local base = id:match("^(.-)%-stock$")
	if base then
		local seg = base:match("([^%-]+)$")
		if seg then return (seg:gsub("^%l", string.upper)) end
	end
	local c = field(item, "Class", nil)
	if typeof(c) == "string" and c ~= "" then return c end
	return nil
end

local function itemDamage(item)
	local md = field(item, "Metadata", nil)
	if type(md) == "table" then
		local d = field(md, "Damage", nil)
		if type(d) == "number" then return d end
	end
	return 100
end

local function isScrapped(cat, dmg)
	if PartCondition and PartCondition.IsScrapped then
		local ok, r = pcall(PartCondition.IsScrapped, cat, dmg)
		if ok then return r end
	end
	return (dmg or 100) < 15
end

local function vehicleName(j)
	local v = field(j, "Vehicle", nil)
	if type(v) ~= "table" then return "?" end
	return field(v, "DisplayName", nil) or field(v, "Id", nil) or "?"
end

local function shortest(n)
	n = tonumber(n) or 0
	if n >= 3600 then return ("%dh%02dm"):format(math.floor(n / 3600), math.floor((n % 3600) / 60)) end
	if n >= 60 then return ("%dm%02ds"):format(math.floor(n / 60), math.floor(n % 60)) end
	return ("%ds"):format(math.floor(n))
end

local function missingParts(job)
	if not (CarAssembly and CarAssembly.GetMissing) then return {} end
	local v = field(job, "Vehicle", nil)
	if type(v) ~= "table" then return {} end
	local ok, m = pcall(CarAssembly.GetMissing, field(v, "Id", nil), field(v, "Metadata", nil))
	if ok and type(m) == "table" then return arrItems(m, 32) end
	return {}
end

-- ================= world helpers =================
local function findJobCar(jobId)
	for _, m in ipairs(CS:GetTagged("CustomerJobCar")) do
		if m:IsA("Model") and m:GetAttribute("CustomerJobId") == jobId then return m end
	end
	return nil
end

local function machineModels()
	local out = {}
	local debris = WS:FindFirstChild("__DEBRIS")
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

-- factor → machine (polish = wear, cleaner = rust)
local MACHINE_FOR = {
	Rust   = "UltrasonicCleaner",
	Wear   = "PartPolisher",
	Charge = "BatteryCharger",
}
local MACHINE_KEYS = {
	Rust   = { "clean" },
	Wear   = { "polish" },
	Charge = { "charg" },
}

local function machineForFactor(factor)
	local want = MACHINE_FOR[factor]
	local list = machineModels()
	if want then
		for _, m in ipairs(list) do
			if m.Name == want then return m end
		end
	end
	for _, m in ipairs(list) do
		local def = ShopMachines and ShopMachines.Get and ShopMachines.Get(m.Name)
		if def and def.Factor == factor then return m end
	end
	for _, m in ipairs(list) do
		local ln = m.Name:lower()
		for _, k in ipairs(MACHINE_KEYS[factor] or {}) do
			if ln:find(k, 1, true) then return m end
		end
	end
	return nil
end

local function topWithCat(car, d, cat)
	local top = d
	local p = d.Parent
	while p and p ~= car and p:IsDescendantOf(car) do
		if p:GetAttribute("EngineCategory") == cat then top = p end
		p = p.Parent
	end
	return top
end

local function findInstalled(car, cat)
	if not car then return nil end
	for _, d in ipairs(car:GetDescendants()) do
		if d:GetAttribute("EngineCategory") == cat and (d:IsA("Model") or d:IsA("BasePart")) then
			return topWithCat(car, d, cat)
		end
	end
	return nil
end

local function findByName(car, cat)
	if not car then return nil end
	for _, d in ipairs(car:GetDescendants()) do
		if (d:IsA("Model") or d:IsA("BasePart")) and d.Name == cat then return d end
	end
	return nil
end

local function topLoose(root, d, cat)
	local top = d
	local p = d.Parent
	while p and p ~= root and p:IsDescendantOf(root) do
		if p:GetAttribute("EngineCategory") == cat then top = p end
		p = p.Parent
	end
	return top
end

local function findDetached(cat)
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	if loose then
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do
				if d:GetAttribute("EngineCategory") == cat and (d:IsA("Model") or d:IsA("BasePart")) then
					return topLoose(root, d, cat)
				end
			end
		end
	end
	for _, d in ipairs(CS:GetTagged("DetachedEnginePart")) do
		if d:GetAttribute("EngineCategory") == cat then return d end
	end
	return nil
end

local function engineParts(car)
	local out, seen = {}, {}
	if not car then return out end
	for _, d in ipairs(car:GetDescendants()) do
		local cat = d:GetAttribute("EngineCategory")
		if cat and (d:IsA("Model") or d:IsA("BasePart")) then
			local top = topWithCat(car, d, cat)
			if not seen[top] then
				seen[top] = true
				out[#out + 1] = {
					inst = top,
					cat = cat,
					dmg = tonumber(top:GetAttribute("Damage")) or 100,
					rust = tonumber(top:GetAttribute("Rust")) or 0,
				}
			end
		end
	end
	return out
end

-- ================= detach / install (shape-probing, cached) =================
local sigCache = { detach = nil, install = nil }

local detachShapes = {
	function(car, p) return call("DetachEnginePart", car, p, nil) end,
	function(car, p) return call("DetachEnginePart", car, p) end,
	function(car, p) return call("DetachEnginePart", p) end,
	function(car, p) return call("DetachChassisPart", car, p, nil) end,
	function(car, p) return call("DetachChassisPart", car, p) end,
}

local function isOff(part, car)
	task.wait(0.25)
	return not part.Parent or not part:IsDescendantOf(car)
end

local function detach(car, part)
	local idx = sigCache.detach
	if idx then
		detachShapes[idx](car, part)
		if isOff(part, car) then return true end
	end
	for i, fn in ipairs(detachShapes) do
		if i ~= idx then
			fn(car, part)
			if isOff(part, car) then
				sigCache.detach = i
				log(("detach shape %d works"):format(i))
				return true
			end
		end
	end
	log("detach failed: " .. tostring(part:GetAttribute("EngineCategory")))
	return false
end

local installShapes = {
	{ name = "Engine(car,part,nil)",  fn = function(car, p) return call("InstallEngineComponent", car, p, nil) end },
	{ name = "Engine(car,part)",      fn = function(car, p) return call("InstallEngineComponent", car, p) end },
	{ name = "Chassis(car,part,nil)", fn = function(car, p) return call("InstallChassisPart", car, p, nil) end },
	{ name = "Chassis(car,part)",     fn = function(car, p) return call("InstallChassisPart", car, p) end },
}

local function install(car, part, cat)
	local had = findInstalled(car, cat) or findByName(car, cat)
	local function tryAt(i)
		installShapes[i].fn(car, part)
		task.wait(0.35)
		local now = findInstalled(car, cat) or findByName(car, cat)
		return now and now ~= had
	end
	local idx = sigCache.install
	if idx and tryAt(idx) then return true end
	for i = 1, #installShapes do
		if i ~= idx and tryAt(i) then
			sigCache.install = i
			log("install via " .. installShapes[i].name)
			return true
		end
	end
	log("install failed: " .. tostring(cat))
	return false
end

local function withdraw(cat)
	local best = nil
	for _, item in ipairs(getInventory()) do
		if itemCategory(item) == cat then
			local dmg = itemDamage(item)
			if not isScrapped(cat, dmg) then
				if not best or dmg > best.dmg then best = { item = item, dmg = dmg } end
			end
		end
	end
	if not best then return nil end
	local uuid = field(best.item, "UUID", nil)
	if not uuid then return nil end
	log(("withdraw %s %s"):format(cat, tostring(uuid):sub(1, 8)))
	call("WithdrawPart", uuid)
	task.wait(0.6)
	return findDetached(cat)
end

-- ================= repair =================
local function snap(inst)
	return ("%s/%s"):format(tostring(inst:GetAttribute("Damage")), tostring(inst:GetAttribute("Rust")))
end

local function factorsFor(cat, dmg, rust)
	local f = {}
	if cat == "Battery" then
		if dmg < 100 then f[#f + 1] = "Charge" end
	else
		if isScrapped(cat, dmg) then return f end
		if rust > 0 then f[#f + 1] = "Rust" end          -- ultrasonic cleaner
		if (100 - dmg - rust) > 0 then f[#f + 1] = "Wear" end -- polisher
	end
	return f
end

-- dock into machine, hold it there, and let the game's repair loop work.
-- only fire RepairPart(part, factor, nil) if nothing moves.
local function runMachine(inst, factor)
	local machine = machineForFactor(factor)
	if not machine then
		log("no machine for " .. factor)
		return false
	end
	local before = snap(inst)
	local t0 = os.clock()
	local lastFire = 0
	while os.clock() - t0 < 16 do
		if snap(inst) ~= before then return true end
		local okp, pivot = pcall(ShopMachines.DockPivot, machine, inst)
		if okp and pivot then pcall(function() inst:PivotTo(pivot) end) end
		if os.clock() - t0 > 1.4 and os.clock() - lastFire > 2 then
			fire("RepairPart", inst, factor, nil)
			lastFire = os.clock()
		end
		task.wait(0.7)
	end
	return snap(inst) ~= before
end

local function repairOne(inst, cat)
	local dmg = tonumber(inst:GetAttribute("Damage")) or 100
	local rust = tonumber(inst:GetAttribute("Rust")) or 0
	if cat ~= "Battery" and isScrapped(cat, dmg) then return "scrapped" end
	local touched = false
	for _, factor in ipairs(factorsFor(cat, dmg, rust)) do
		touched = true
		local ok = runMachine(inst, factor)
		log(("repair %s %s → %s"):format(cat, factor, ok and "ok" or "no change"))
	end
	return touched and "done" or "ok"
end

-- ================= actions =================
local state = { auto = true, busy = false, action = "starting", job = nil, preview = nil }
local cooldown = {}
local function ready(key, seconds)
	local now = os.clock()
	if cooldown[key] and now - cooldown[key] < seconds then return false end
	cooldown[key] = now
	return true
end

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
		log("complete blocked, missing: " .. table.concat(missing, ", "))
		return false
	end
	log("complete " .. tostring(field(job, "Id", nil)))
	state.action = "completing"
	local ok, err = call("CompleteCustomerJob", field(job, "Id", nil))
	log(("  → %s %s"):format(tostring(ok), tostring(err)))
	task.wait(0.9)
	return ok == true
end

local function normCat(v)
	if type(v) == "string" then return v end
	if type(v) == "table" then
		return field(v, "Name", nil) or field(v, "Category", nil) or field(v, "Class", nil)
	end
	return nil
end

local function stepTask(job, task)
	local car = findJobCar(field(job, "Id", nil))
	if not car then log("no job car"); return false end
	local ttype = tostring(field(task, "Type", ""))
	local cat = normCat(field(task, "Target", nil) or field(task, "Category", nil))
	if not cat then log("task no target: " .. ttype); return false end
	state.action = ttype .. " " .. cat

	if ttype:find("Repair") or ttype == "ChargeBattery" then
		local inst = findInstalled(car, cat) or findByName(car, cat)
		if inst then
			detach(car, inst)
			task.wait(0.25)
			inst = findDetached(cat) or inst
		else
			inst = findDetached(cat)
		end
		if not inst then log("repair " .. cat .. ": no part"); return false end
		local res = repairOne(inst, cat)
		if res == "scrapped" then
			local part = withdraw(cat)
			if part then return install(car, part, cat) end
			return false
		end
		return install(car, inst, cat)
	else
		local existing = findInstalled(car, cat) or findByName(car, cat)
		if existing then detach(car, existing); task.wait(0.3) end
		local part = findDetached(cat) or withdraw(cat)
		if not part then log("install " .. cat .. ": no part"); return false end
		return install(car, part, cat)
	end
end

-- BAY: detach every engine component
local function disassembleAll(job)
	local car = findJobCar(field(job, "Id", nil))
	if not car then log("no job car"); return end
	state.action = "disassembling"
	local n = 0
	for _, p in ipairs(engineParts(car)) do
		if detach(car, p.inst) then n = n + 1 end
	end
	log(("disassembled %d part(s)"):format(n))
end

-- BAY: reinstall every detached part by category
local function assembleAll(job)
	local car = findJobCar(field(job, "Id", nil))
	if not car then log("no job car"); return end
	state.action = "assembling"
	local n = 0
	local cats = {}
	for _, p in ipairs(engineParts(car)) do cats[p.cat] = true end
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	if loose then
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do
				local cat = d:GetAttribute("EngineCategory")
				if cat and (d:IsA("Model") or d:IsA("BasePart")) and not cats[cat] then
					local top = topLoose(root, d, cat)
					if top and install(car, top, cat) then
						n = n + 1
						cats[cat] = true
					end
				end
			end
		end
	end
	log(("assembled %d part(s)"):format(n))
end

-- ================= auto brain =================
local failCount = {}
local function autoStep()
	local cj = getCJ()
	if not cj then state.action = "no CustomerJobs"; return end

	local job = getActiveJob(cj)
	state.job = job

	if not job then
		local offers = getOffers(cj)
		if #offers == 0 then state.action = "waiting for offer"; return end
		if ready("accept", 6) then
			table.sort(offers, function(a, b)
				return (tonumber(field(a, "Payment", 0)) or 0) > (tonumber(field(b, "Payment", 0)) or 0)
			end)
			acceptOffer(offers[1])
		end
		return
	end

	local tasks = getTasks(job)
	local incomplete = {}
	for _, t in ipairs(tasks) do
		if field(t, "IsComplete", false) ~= true then incomplete[#incomplete + 1] = t end
	end
	local missing = missingParts(job)

	if #incomplete == 0 and #missing == 0 then
		if ready("complete", 5) then completeJob(job) end
		return
	end

	-- work the first task that hasn't failed too many times
	local budget = nil
	for _, t in ipairs(incomplete) do
		local key = tostring(field(t, "Type", "?")) .. "|" .. tostring(normCat(field(t, "Target", nil)))
		if (failCount[key] or 0) < 3 then
			budget = { task = t, key = key }
			break
		end
	end
	if not budget then
		state.action = "tasks stuck · check log"
		return
	end

	if ready("task", 1.5) then
		local ok, res = pcall(stepTask, job, budget.task)
		if ok and res then
			failCount[budget.key] = 0
		else
			failCount[budget.key] = (failCount[budget.key] or 0) + 1
			log(("task %s failed (%d/3)"):format(budget.key, failCount[budget.key]))
		end
	end
end

-- ================= UI =================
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

local W, H, SIDEBAR = 720, 540, 104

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

local tabNames = { "JOB", "BAY", "TRAVEL", "LOG" }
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
local activeLabel = label(jobTab, "…", 12, 182, CW, 110, C.text)
label(jobTab, "TASKS", 12, 296, 60, 14, C.muted, 9)
local taskLabel = label(jobTab, "", 12, 312, CW, 120, C.muted)

-- BAY
local bayTab = tabs["BAY"]
label(bayTab, "ENGINE BAY", 12, 10, 100, 14, C.muted, 9)
local bayList = label(bayTab, "…", 12, 28, CW, 250, C.text)
local bayTools = label(bayTab, "", 12, 286, CW, 40, C.muted)
button("Scan", bayTab, 12, 330, 90, 26, C.accent).MouseButton1Click:Connect(function()
	state.action = "scanning bay"
end)
button("Disassemble all", bayTab, 108, 330, 130, 26, Color3.fromRGB(90, 80, 50)).MouseButton1Click:Connect(function()
	local job = getActiveJob(getCJ() or {})
	if job then task.spawn(disassembleAll, job) end
end)
button("Assemble all", bayTab, 244, 330, 120, 26, Color3.fromRGB(50, 110, 70)).MouseButton1Click:Connect(function()
	local job = getActiveJob(getCJ() or {})
	if job then task.spawn(assembleAll, job) end
end)
button("Repair all", bayTab, 370, 330, 100, 26, Color3.fromRGB(50, 90, 130)).MouseButton1Click:Connect(function()
	local job = getActiveJob(getCJ() or {})
	if job then
		task.spawn(function()
			for _, t in ipairs(getTasks(job)) do
				if field(t, "IsComplete", false) ~= true then stepTask(job, t) end
			end
		end)
	end
end)

-- TRAVEL
local travelTab = tabs["TRAVEL"]
local travelLog = label(travelTab, "TravelToLocation(name)", 12, 170, CW, 40, C.muted)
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
local travelBox = Instance.new("TextBox")
travelBox.Position = UDim2.fromOffset(12, 150)
travelBox.Size = UDim2.fromOffset(300, 28)
travelBox.BackgroundColor3 = C.surface
travelBox.BorderSizePixel = 0
travelBox.Font = Enum.Font.Code
travelBox.TextSize = 11
travelBox.TextColor3 = C.text
travelBox.PlaceholderText = "custom location name"
travelBox.Text = ""
travelBox.Parent = travelTab
Instance.new("UICorner", travelBox).CornerRadius = UDim.new(0, 6)
button("Go", travelTab, 320, 150, 60, 28, C.accent).MouseButton1Click:Connect(function()
	local name = travelBox.Text
	if name == "" then return end
	local ok, res = call("TravelToLocation", name)
	travelLog.Text = ("%s → %s %s"):format(name, tostring(ok), tostring(res))
end)

-- LOG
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

local function refreshLog()
	logLabel.Text = #logLines == 0 and "(empty)" or table.concat(logLines, "\n")
	logFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(logLabel.TextBounds.Y + 20, 20))
end

local chunks = {}
local function buildChunks()
	local text = table.concat(logLines, "\n")
	local n = math.clamp(math.ceil(#text / 3000), 1, 4)
	local per = math.ceil(#text / n)
	chunks = {}
	for i = 1, n do
		chunks[i] = ("===== PART %d/%d =====\n"):format(i, n) .. text:sub((i - 1) * per + 1, i * per)
	end
end

local function clip(text)
	if type(setclipboard) == "function" and pcall(setclipboard, text) then return true end
	if type(toclipboard) == "function" and pcall(toclipboard, text) then return true end
	return false
end

local copyAll = button("Copy log", logTab, 10, H - 74, 100, 26, C.accent)
copyAll.MouseButton1Click:Connect(function()
	local done = clip(table.concat(logLines, "\n"))
	copyAll.Text = done and "Copied" or "Blocked"
	task.delay(1.4, function() if copyAll.Parent then copyAll.Text = "Copy log" end end)
end)
for i = 1, 4 do
	local b = button("P" .. i, logTab, 116 + (i - 1) * 60, H - 74, 54, 26, C.surface)
	b.MouseButton1Click:Connect(function()
		buildChunks()
		if chunks[i] and clip(chunks[i]) then
			b.Text = "P" .. i .. " ✓"
		else
			b.Text = "P" .. i .. " ✗"
		end
		task.delay(1.2, function() if b.Parent then b.Text = "P" .. i end end)
	end)
end

-- ================= render =================
local lastOffersSig = ""
local function offersSig(offers)
	local t = {}
	for _, o in ipairs(offers) do
		t[#t + 1] = tostring(field(o, "Id", "")) .. ":" .. tostring(field(o, "Payment", 0))
	end
	return table.concat(t, ",")
end

local function render()
	local cj = getCJ()
	if not cj then setStatus("no CustomerJobs", C.bad); return end

	local job = getActiveJob(cj)
	local offers = getOffers(cj)

	local sig = offersSig(offers)
	if sig ~= lastOffersSig then
		lastOffersSig = sig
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
				task.spawn(function() acceptOffer(off); state.busy = false end)
			end)
		end
	end

	local lines = {}
	if job then
		lines[#lines + 1] = ("%s  ·  %s"):format(vehicleName(job), tostring(field(job, "CustomerName", "")))
		lines[#lines + 1] = ("payment  $%s"):format(tostring(field(job, "Payment", "?")))
		local miss = missingParts(job)
		lines[#lines + 1] = ("missing  %s"):format(#miss > 0 and table.concat(miss, ", ") or "none")
	else
		lines[#lines + 1] = "no active job"
		lines[#lines + 1] = ("next offer  %s"):format(shortest((field(cj, "NextOfferAt", 0) or 0) - os.time()))
		lines[#lines + 1] = ("completed   %s"):format(tostring(field(cj, "CompletedCount", 0)))
		lines[#lines + 1] = ("offers      %d"):format(#offers)
	end
	activeLabel.Text = table.concat(lines, "\n")

	local tl = {}
	if job then
		for _, t in ipairs(getTasks(job)) do
			tl[#tl + 1] = ("%s %-24s %s"):format(
				field(t, "IsComplete", false) and "✓" or "·",
				tostring(field(t, "Type", "?")),
				tostring(normCat(field(t, "Target", nil)) or ""))
		end
	end
	taskLabel.Text = #tl > 0 and table.concat(tl, "\n") or ""

	-- BAY
	local car = job and findJobCar(field(job, "Id", nil)) or nil
	local bl = {}
	if car then
		for _, p in ipairs(engineParts(car)) do
			local need = "ok"
			if isScrapped(p.cat, p.dmg) then need = "REPLACE"
			elseif p.cat == "Battery" then need = p.dmg < 100 and "charge" or "ok"
			else
				local bits = {}
				if p.rust > 0 then bits[#bits + 1] = "clean" end
				if (100 - p.dmg - p.rust) > 0 then bits[#bits + 1] = "polish" end
				if #bits > 0 then need = table.concat(bits, "+") end
			end
			bl[#bl + 1] = ("%-16s dmg %3d rust %3d  %s"):format(p.cat, p.dmg, p.rust, need)
		end
	else
		bl[#bl + 1] = "no job car"
	end
	bayList.Text = #bl > 0 and table.concat(bl, "\n") or "(empty)"

	local mt = {}
	for _, f in ipairs({ "Rust", "Wear", "Charge" }) do
		local m = machineForFactor(f)
		mt[#mt + 1] = ("%s→%s"):format(f, m and m.Name or "missing")
	end
	bayTools.Text = table.concat(mt, "   ")

	refreshLog()
	setStatus((state.auto and "AUTO · " or "MANUAL · ") .. state.action, state.auto and C.ok or C.muted)
end

-- ================= wiring =================
autoBtn.MouseButton1Click:Connect(function()
	state.auto = not state.auto
	autoBtn.Text = state.auto and "AUTO ON" or "AUTO OFF"
	autoBtn.BackgroundColor3 = state.auto and Color3.fromRGB(50, 110, 70) or C.surface
end)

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
	dragConn = UIS.InputChanged:Connect(function(move)
		if not dragging then return end
		if move.UserInputType ~= Enum.UserInputType.MouseMovement
			and move.UserInputType ~= Enum.UserInputType.Touch then return end
		local d = move.Position - dragStart
		win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
			startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end)
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

-- ================= boot =================
do
	local cj = getCJ()
	if cj then
		log("data ok · completed " .. tostring(field(cj, "CompletedCount", "?")))
		local job = getActiveJob(cj)
		log(job and ("job " .. vehicleName(job) .. " · tasks " .. #getTasks(job)) or "no active job yet")
	else
		log("CustomerJobs not reachable")
	end
	local m = {}
	for _, f in ipairs({ "Rust", "Wear", "Charge" }) do
		local mm = machineForFactor(f)
		m[#m + 1] = ("%s=%s"):format(f, mm and mm.Name or "?")
	end
	log("machines: " .. table.concat(m, ", "))
end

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
		pcall(render)
		task.wait(1.0)
	end
end)