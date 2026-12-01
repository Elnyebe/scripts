-- Remote Job Bot r7 · JOB / CAR / GO / SERVER (normal mode)
print("[JobBot] r7 loading")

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
gui.DisplayOrder = 50

local boot = Instance.new("TextLabel")
boot.Position = UDim2.fromOffset(10, 10)
boot.Size = UDim2.fromOffset(520, 48)
boot.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
boot.Font = Enum.Font.Code
boot.TextSize = 11
boot.TextWrapped = true
boot.TextXAlignment = Enum.TextXAlignment.Left
boot.TextColor3 = Color3.fromRGB(255, 120, 120)
boot.Text = "BOOT..."
boot.ZIndex = 100
boot.Parent = gui

local bootOk, bootErr = pcall(function()

local old = playerGui:FindFirstChild("RemoteJobGui")
if old and old ~= gui then old:Destroy() end

local unpackFn = unpack or table.unpack

-- ================= remotes / modules =================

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
	OrderJobParts = findRemote("OrderJobParts"),
	PreviewJobParts = findRemote("PreviewJobParts"),
	Travel = findRemote("TravelToLocation"),
}

local PS = player:WaitForChild("PlayerScripts")
local Modules = PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")

local ClientData = safeRequire(Modules and Modules:FindFirstChild("ClientData"))
local CarAssembly = safeRequire(Shared and Shared:FindFirstChild("CarAssembly"))
local PartCondition = safeRequire(Shared and Shared:FindFirstChild("PartCondition"))

local function findModule(name)
	local list = {}
	if Shared then list[#list + 1] = Shared:FindFirstChild(name, true) end
	if Modules then list[#list + 1] = Modules:FindFirstChild(name, true) end
	list[#list + 1] = RS:FindFirstChild(name, true)

	for _, inst in ipairs(list) do
		if inst then
			local ok, m = pcall(require, inst)
			if ok and type(m) == "table" then return m end
		end
	end
	return nil
end

-- ================= state =================

local S = { auto = false, busy = false, action = "off" }
local logs, taskLines, srvLines = {}, {}, {}
local LOG_MAX = 300
local tracked = {}
_G.__RemoteJobState = S

local function log(msg)
	logs[#logs + 1] = os.date("%H:%M:%S") .. " " .. tostring(msg)
	if #logs > LOG_MAX then table.remove(logs, 1) end
end

local function srvLog(msg)
	srvLines[#srvLines + 1] = os.date("%H:%M:%S") .. " " .. tostring(msg)
	if #srvLines > 400 then table.remove(srvLines, 1) end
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

local function alive(inst)
	if not inst then return false end
	local ok, p = pcall(function() return inst.Parent end)
	return ok and p ~= nil
end

-- ================= data =================

local cache = { at = 0, d = nil }

local function data(force)
	local now = os.clock()
	if not force and cache.d and now - cache.at < 0.4 then return cache.d end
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

local function findActive(id)
	local d = data(true)
	if not d then return nil end
	local cj = field(d, "CustomerJobs", nil)
	for _, j in ipairs(array(field(cj, "ActiveJobs", nil), 8)) do
		if tostring(field(j, "Id", "")) == tostring(id) then return j end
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

-- ================= parts =================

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

local function collect(root, out, seen)
	if not root then return end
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

local function installedParts(car)
	local out, seen = {}, {}
	collect(car, out, seen)
	return out
end

local looseCache = { at = 0, list = {} }

local function looseList(force)
	local now = os.clock()
	if not force and now - looseCache.at < 0.5 then return looseCache.list end

	local out, seen = {}, {}
	local debris = WS:FindFirstChild("__DEBRIS")
	collect(debris, out, seen)

	for _, d in ipairs(CS:GetTagged("DetachedEnginePart")) do
		local cat = canon(attr(d, "EngineCategory"))
		if cat and KNOWN[cat] and not seen[d] then
			seen[d] = true
			out[#out + 1] = { inst = d, cat = cat }
		end
	end

	for cat, inst in pairs(tracked) do
		if alive(inst) then
			if not seen[inst] then
				seen[inst] = true
				out[#out + 1] = { inst = inst, cat = cat }
			end
		else
			tracked[cat] = nil
		end
	end

	looseCache.at, looseCache.list = now, out
	return out
end

local function inLoose(inst)
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	if not loose then return true end
	local ok, r = pcall(function() return inst:IsDescendantOf(loose) end)
	return ok and r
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
		if ok and type(r) == "boolean" then return r end
	end
	return dmg < 15
end

local function deficit(inst, sector)
	local d, r = damage(inst), rust(inst)
	if sector == "Rust" then return r end
	if sector == "Wear" then return math.max(0, 100 - d - r) end
	return math.max(0, 100 - d)
end

local function repairable(inst, cat)
	if PartCondition and type(PartCondition.RepairableDeficit) == "function" then
		local ok, a, b = pcall(function() return PartCondition.RepairableDeficit(cat, inst) end)
		if ok then
			if type(a) == "number" then return a end
			if type(b) == "number" then return b end
		end
		local ok2, c = pcall(function() return PartCondition.RepairableDeficit(inst) end)
		if ok2 and type(c) == "number" then return c end
	end
	return math.max(0, 100 - damage(inst)) + math.max(0, rust(inst))
end

local function cleanEnough(e)
	if e.cat == "Battery" then return damage(e.inst) >= 100 end
	if scrapped(e.cat, damage(e.inst)) then return true end
	return repairable(e.inst, e.cat) <= 0
end

-- ================= job logic =================

local DETACH_ORDER = {
	"Battery", "Wiring", "ECU", "IntakeManifold", "ExhaustManifold",
	"Intercooler", "ValveCover", "Radiator", "Transmission", "Block",
}

local function detachOne(car, e)
	local part = e.inst
	local remote = (e.cat == "Battery") and R.DetachChassis or R.DetachEngine
	if not remote then return false end

	for _ = 1, 8 do
		pcall(function() remote:InvokeServer(part) end)
		task.wait(0.08)
		local ok, inside = pcall(function() return part:IsDescendantOf(car) end)
		if ok and not inside then
			tracked[e.cat] = part
			log("detach " .. e.cat)
			return true
		end
	end
	return false
end

local function teardown(car)
	for _ = 1, 8 do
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
	log("teardown done · left " .. tostring(#installedParts(car)))
end

local function fireRepair(e, sector)
	if not R.Repair then return false end
	return pcall(function() R.Repair:FireServer(e.inst, sector, nil) end)
end

local function waitClean(timeout)
	local t0 = os.clock()
	repeat
		local pending = 0
		for _, e in ipairs(looseList(true)) do
			if not cleanEnough(e) then pending = pending + 1 end
		end
		if pending == 0 then return true end
		task.wait(0.5)
	until os.clock() - t0 > timeout
	return false
end

local function repairAll()
	local n = 0
	for _, e in ipairs(looseList(true)) do
		if e.cat ~= "Battery" and not scrapped(e.cat, damage(e.inst))
			and deficit(e.inst, "Wear") > 0 then
			if fireRepair(e, "Wear") then n = n + 1 end
		end
	end
	log("wear pass " .. n)
	if n > 0 then task.wait(8) end

	local m = 0
	for _, e in ipairs(looseList(true)) do
		if e.cat ~= "Battery" and not scrapped(e.cat, damage(e.inst))
			and deficit(e.inst, "Rust") > 0 then
			if fireRepair(e, "Rust") then m = m + 1 end
		end
	end
	log("rust pass " .. m)
	log("clean " .. tostring(waitClean(14)))

	local batteries, c = {}, 0
	for _, e in ipairs(looseList(true)) do
		if e.cat == "Battery" and damage(e.inst) < 100 then
			if fireRepair(e, "Charge") then
				c = c + 1
				batteries[#batteries + 1] = e.inst
			end
		end
	end
	log("charge pass " .. c)

	for _, inst in ipairs(batteries) do
		local t0 = os.clock()
		repeat
			task.wait(0.5)
		until damage(inst) >= 100 or os.clock() - t0 > 10
	end
end

local INSTALL_ORDER = {
	"Block", "Transmission", "Radiator", "Battery", "ValveCover",
	"IntakeManifold", "ExhaustManifold", "Intercooler", "ECU", "Wiring",
}

local function installedCats(car)
	local set = {}
	for _, e in ipairs(installedParts(car)) do set[e.cat] = true end
	return set
end

local function waitLoose(inst, timeout)
	local t0 = os.clock()
	repeat
		if inLoose(inst) then return true end
		task.wait(0.3)
	until os.clock() - t0 > timeout
	return inLoose(inst)
end

local function installOne(car, e)
	local remote = (e.cat == "Battery") and R.InstallChassis or R.InstallEngine
	if not remote then return false end
	local ok, res = pcall(function() return remote:InvokeServer(car, e.inst, nil) end)
	if not ok then return false end
	task.wait(0.12)
	local inside = false
	pcall(function() inside = e.inst:IsDescendantOf(car) end)
	if inside then return true end
	return res == true
end

local function withdrawFor(cat)
	local d = data(true)
	local inv = field(d, "Inventory", nil)
	for _, item in ipairs(array(inv, 250)) do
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
				task.wait(0.6)
				looseList(true)
				return true
			end
		end
	end
	return false
end

local function installAll(car)
	local order, seenOrder, extra = {}, {}, {}
	for _, c in ipairs(INSTALL_ORDER) do
		order[#order + 1] = c
		seenOrder[c] = true
	end
	for _, e in ipairs(looseList(true)) do
		if not seenOrder[e.cat] then
			seenOrder[e.cat] = true
			extra[#extra + 1] = e.cat
		end
	end
	for _, c in ipairs(extra) do
		table.insert(order, math.max(1, #order), c)
	end

	local triedWithdraw, failed = {}, {}

	for pass = 1, 10 do
		local set = installedCats(car)
		local progress = false

		for _, cat in ipairs(order) do
			if not set[cat] then
				local found, hadAny = nil, false
				for _, e in ipairs(looseList(true)) do
					if e.cat == cat then
						hadAny = true
						if not scrapped(cat, damage(e.inst)) and cleanEnough(e) then
							found = e
							break
						end
					end
				end

				if found then
					waitLoose(found.inst, 3)
					if installOne(car, found) then
						tracked[cat] = nil
						failed[cat] = nil
						progress = true
						log("install " .. cat)
					else
						failed[cat] = true
					end
				elseif not hadAny and not triedWithdraw[cat] then
					triedWithdraw[cat] = true
					withdrawFor(cat)
				end
			end
		end

		if not progress then break end
		task.wait(0.2)
	end

	local set = installedCats(car)
	for _, cat in ipairs(order) do
		if not set[cat] and failed[cat] then log("install blocked " .. cat) end
	end
end

local function tasksDone(job)
	local ts = array(field(job, "Tasks", nil), 64)
	if #ts == 0 then return nil end
	local any, all = false, true
	for _, t in ipairs(ts) do
		local f = field(t, "IsComplete", nil)
		if f == nil then f = field(t, "Complete", nil) end
		if f ~= nil then
			any = true
			if f ~= true then all = false end
		end
	end
	if not any then return nil end
	return all
end

local function missingEmpty(job)
	if not CarAssembly or type(CarAssembly.GetMissing) ~= "function" then return nil end
	local car = findCar(job)
	local ids = {}
	local a = vehicleId(job)
	if a then ids[#ids + 1] = a end
	local v = field(job, "Vehicle", nil)
	local b = field(v, "Id", nil)
	if type(b) == "string" and b ~= "" then ids[#ids + 1] = b end
	if car then ids[#ids + 1] = car.Name end

	for _, x in ipairs(ids) do
		local ok, m = pcall(function() return CarAssembly.GetMissing(x, {}) end)
		if ok and type(m) == "table" then
			local n = 0
			for _ in pairs(m) do n = n + 1 end
			return n == 0
		end
	end
	return nil
end

local function shouldComplete(job, id)
	local j = findActive(id)
	if j then
		local d = tasksDone(j)
		if d ~= nil then return d end
	end
	local m = missingEmpty(job)
	if m ~= nil then return m end
	return true
end

local function process(job)
	if not S.auto then return end
	local id = tostring(field(job, "Id", "?"))
	tracked = {}
	taskLines = {}

	for _, t in ipairs(array(field(job, "Tasks", nil), 32)) do
		taskLines[#taskLines + 1] = tostring(field(t, "Type", "?"))
			.. ":" .. tostring(catOf(field(t, "Target", nil)))
			.. ":" .. tostring(field(t, "IsComplete", false))
	end

	log("job " .. id:sub(1, 8) .. " " .. tostring(vehicleId(job)))

	local car = findCar(job)
	if not car then
		log("car not found")
		return
	end

	teardown(car)
	repairAll()
	installAll(car)

	local done = false
	local t0 = os.clock()
	while S.auto and os.clock() - t0 < 8 do
		local j = findActive(id)
		local d = j and tasksDone(j)
		if d == true then
			done = true
			break
		end
		task.wait(0.5)
	end

	if not done then done = shouldComplete(job, id) end

	if done then
		local ok, a = pcall(function() return R.Complete:InvokeServer(id) end)
		log("complete " .. tostring(a))
	else
		local j = findActive(id) or job
		local rem = {}
		for _, t in ipairs(array(field(j, "Tasks", nil), 64)) do
			local f = field(t, "IsComplete", field(t, "Complete", nil))
			if f ~= true then
				rem[#rem + 1] = tostring(field(t, "Type", "?"))
					.. ":" .. tostring(catOf(field(t, "Target", nil)))
			end
		end
		log("held · " .. (#rem > 0 and table.concat(rem, ", ") or "unknown"))
	end
end

local lastJob = nil
local working = false
local accepting = false
local lastOffer, lastOfferAt = nil, 0

local function tryAccept()
	if accepting or not S.auto then return end
	local off = firstOffer()
	if not off then
		S.action = "waiting"
		return
	end
	local oid = field(off, "Id", nil)
	if not oid then return end
	local key = tostring(oid)
	local now = os.clock()
	if key == lastOffer and now - lastOfferAt < 4 then return end
	lastOffer, lastOfferAt = key, now

	accepting = true
	S.action = "accepting"
	task.spawn(function()
		local ok, a = pcall(function() return R.Accept:InvokeServer(oid) end)
		log("accept " .. key:sub(1, 8) .. " " .. tostring(a))
		task.wait(1)
		accepting = false
	end)
end

local function tick()
	if not S.auto or working then return end

	local job = activeJob()
	if job then
		local id = tostring(field(job, "Id", "?"))
		if id ~= lastJob then
			lastJob = id
			working = true
			S.busy = true
			S.action = "working"
			task.spawn(function()
				local ok, err = pcall(process, job)
				if not ok then log("job error: " .. tostring(err)) end
				working = false
				S.busy = false
				S.action = S.auto and "idle" or "off"
				task.wait(1)
			end)
		end
	else
		lastJob = nil
		tryAccept()
	end
end

-- ================= UI base =================

local C = {
	bg = Color3.fromRGB(16, 16, 20), head = Color3.fromRGB(28, 28, 34),
	panel = Color3.fromRGB(24, 24, 30), surf = Color3.fromRGB(42, 42, 52),
	hover = Color3.fromRGB(58, 58, 70), text = Color3.fromRGB(236, 236, 242),
	muted = Color3.fromRGB(140, 140, 155), accent = Color3.fromRGB(90, 120, 255),
	ok = Color3.fromRGB(80, 200, 120), line = Color3.fromRGB(60, 60, 74),
}

local W, H = 760, 520

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 20, 0, 40)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui
Instance.new("UICorner", win).CornerRadius = UDim.new(0, 10)
local grad = Instance.new("UIGradient", win)
grad.Color = ColorSequence.new(Color3.fromRGB(22, 22, 30), Color3.fromRGB(12, 12, 16))
grad.Rotation = 90
local stroke = Instance.new("UIStroke", win)
stroke.Color = C.line
stroke.Thickness = 1
stroke.Transparency = 0.35

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 30)
head.BackgroundColor3 = C.head
head.BorderSizePixel = 0
head.Active = true
head.Parent = win
Instance.new("UICorner", head).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.Text = "JOB BOT / SNIPER / SERVER"
title.Position = UDim2.fromOffset(10, 0)
title.Size = UDim2.fromOffset(190, 30)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 11
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "MANUAL - off"
status.Position = UDim2.fromOffset(196, 0)
status.Size = UDim2.fromOffset(130, 30)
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
	b.TextSize = 9
	b.TextColor3 = C.text
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
	b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
	b.MouseLeave:Connect(function() b.BackgroundColor3 = color or C.surf end)
	return b
end

local function textBox(parent, x, y, w, h, ph)
	local b = Instance.new("TextBox")
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = Color3.fromRGB(13, 13, 17)
	b.BorderSizePixel = 0
	b.Font = Enum.Font.Code
	b.TextSize = 9
	b.TextXAlignment = Enum.TextXAlignment.Left
	b.TextYAlignment = Enum.TextYAlignment.Top
	b.TextWrapped = true
	b.TextColor3 = C.text
	b.Text = ""
	b.ClearTextOnFocus = false
	b.PlaceholderText = ph or ""
	b.Parent = parent
	pcall(function() b.MultiLine = true end)
	pcall(function() b.ReadOnly = true end)
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	return b
end

local function inputBox(parent, x, y, w, h, ph)
	local b = Instance.new("TextBox")
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = C.surf
	b.BorderSizePixel = 0
	b.Font = Enum.Font.Code
	b.TextSize = 10
	b.TextColor3 = C.text
	b.PlaceholderText = ph or ""
	b.ClearTextOnFocus = false
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
	return b
end

local sidebar = Instance.new("Frame")
sidebar.Position = UDim2.fromOffset(8, 38)
sidebar.Size = UDim2.fromOffset(86, H - 46)
sidebar.BackgroundColor3 = C.panel
sidebar.BorderSizePixel = 0
sidebar.Parent = win
Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 7)

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(100, 38)
content.Size = UDim2.fromOffset(W - 108, H - 46)
content.BackgroundColor3 = C.panel
content.BorderSizePixel = 0
content.Parent = win
Instance.new("UICorner", content).CornerRadius = UDim.new(0, 7)

local tabs, tabBtns = {}, {}
local tabNames = { "JOB", "CAR", "GO", "SERVER" }
for i, n in ipairs(tabNames) do
	local t = Instance.new("Frame")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Visible = (i == 1)
	t.Parent = content
	tabs[n] = t
	local b = btn(n, sidebar, 8, 8 + (i - 1) * 30, 70, 24, i == 1 and C.accent or C.surf)
	tabBtns[n] = b
	b.MouseButton1Click:Connect(function()
		for k, tab in pairs(tabs) do
			tab.Visible = (k == n)
			tabBtns[k].BackgroundColor3 = (k == n) and C.accent or C.surf
		end
	end)
end

local autoBtn = btn("AUTO OFF", sidebar, 8, H - 38, 70, 26, C.surf)
autoBtn.MouseButton1Click:Connect(function()
	S.auto = not S.auto
	autoBtn.Text = S.auto and "AUTO ON" or "AUTO OFF"
	autoBtn.BackgroundColor3 = S.auto and Color3.fromRGB(45, 105, 65) or C.surf
	S.action = S.auto and "armed" or "off"
	if S.auto then lastJob = nil end
	status.Text = S.auto and "AUTO - armed" or "MANUAL - off"
end)

-- JOB tab
local jobTab = tabs.JOB
local logBox = textBox(jobTab, 8, 8, 360, 292, "log")
local taskBox = textBox(jobTab, 8, 308, 360, 158, "tasks")
local bayBox = textBox(jobTab, 376, 8, 268, 458, "bay")

-- CAR tab
local carTab = tabs.CAR
local carOut = textBox(carTab, 8, 8, 636, 352, "scan results")
local carInput = inputBox(carTab, 8, 368, 636, 24, "remote name | arg1 | arg2")
local carStatus = Instance.new("TextLabel")
carStatus.Position = UDim2.fromOffset(442, 398)
carStatus.Size = UDim2.fromOffset(202, 24)
carStatus.BackgroundTransparency = 1
carStatus.Font = Enum.Font.Code
carStatus.TextSize = 9
carStatus.TextXAlignment = Enum.TextXAlignment.Left
carStatus.TextTruncate = Enum.TextTruncate.AtEnd
carStatus.TextColor3 = C.muted
carStatus.Text = "idle"
carStatus.Parent = carTab

-- GO tab
local goTab = tabs.GO
local goInfo = Instance.new("TextLabel")
goInfo.Text = "TravelToLocation"
goInfo.Position = UDim2.fromOffset(8, 144)
goInfo.Size = UDim2.fromOffset(636, 48)
goInfo.BackgroundTransparency = 1
goInfo.Font = Enum.Font.Code
goInfo.TextSize = 10
goInfo.TextXAlignment = Enum.TextXAlignment.Left
goInfo.TextWrapped = true
goInfo.TextColor3 = C.muted
goInfo.Parent = goTab

local places = {
	"YourGarage", "PartsStore", "PerformanceShop", "PaintShop",
	"WheelStore", "Auctions", "Dealership", "Junkyard",
	"DragStrip", "HighBuyer",
}
for i, name in ipairs(places) do
	local col = (i - 1) % 4
	local row = math.floor((i - 1) / 4)
	local b = btn(name, goTab, 8 + col * 160, 8 + row * 32, 152, 26, C.surf)
	b.MouseButton1Click:Connect(function()
		local ok, a = pcall(function()
			if R.Travel then return R.Travel:InvokeServer(name) end
			return "missing remote"
		end)
		goInfo.Text = name .. " -> " .. tostring(a)
	end)
end

local travelBox = inputBox(goTab, 8, 112, 560, 24, "custom location")
btn("Go", goTab, 574, 112, 64, 24, C.accent).MouseButton1Click:Connect(function()
	local name = travelBox.Text
	if name == "" then return end
	local ok, a = pcall(function()
		if R.Travel then return R.Travel:InvokeServer(name) end
		return "missing remote"
	end)
	goInfo.Text = name .. " -> " .. tostring(a)
end)

-- SERVER tab
local srvTab = tabs.SERVER
local srvOut = textBox(srvTab, 8, 8, 636, 326, "server answers")
local srvInput = inputBox(srvTab, 8, 342, 636, 24, "RemoteName | !job | @Part | #Car   OR   Module.Func | arg")
local srvStatus = Instance.new("TextLabel")
srvStatus.Position = UDim2.fromOffset(8, 408)
srvStatus.Size = UDim2.fromOffset(636, 24)
srvStatus.BackgroundTransparency = 1
srvStatus.Font = Enum.Font.Code
srvStatus.TextSize = 9
srvStatus.TextXAlignment = Enum.TextXAlignment.Left
srvStatus.TextTruncate = Enum.TextTruncate.AtEnd
srvStatus.TextColor3 = C.muted
srvStatus.Text = "idle"
srvStatus.Parent = srvTab

-- ================= normal-mode argument parsing =================

local function resolveToken(p)
	local c = p:sub(1, 1)

	if c == "@" then
		local name = p:sub(2)
		local debris = WS:FindFirstChild("__DEBRIS")
		local loose = debris and debris:FindFirstChild("LooseParts")
		if loose then
			local hit = loose:FindFirstChild(name, true)
			if hit then return hit end
		end
		if debris then
			local hit = debris:FindFirstChild(name, true)
			if hit then return hit end
		end
		return WS:FindFirstChild(name, true)

	elseif c == "#" then
		local name = p:sub(2)
		local cars = WS:FindFirstChild("__PLAYERCARS")
		if cars then return cars:FindFirstChild(name, true) end
		return nil

	elseif c == "!" then
		local key = p:sub(2)
		local d = data(true)
		local cj = type(d) == "table" and field(d, "CustomerJobs", nil) or nil
		local jobs = array(field(cj, "ActiveJobs", nil), 8)

		if key == "job" then
			for _, j in ipairs(jobs) do
				return tostring(field(j, "Id", ""))
			end
		elseif key == "offer" then
			for _, o in ipairs(array(field(cj, "Offers", nil), 16)) do
				return tostring(field(o, "Id", ""))
			end
		elseif key == "vehicle" then
			for _, j in ipairs(jobs) do
				return vehicleId(j)
			end
		elseif key == "car" then
			for _, j in ipairs(jobs) do
				local car = findCar(j)
				if car then return car end
			end
		elseif key == "inv" or key == "item" then
			for _, item in ipairs(array(field(d, "Inventory", nil), 250)) do
				local md = field(item, "Metadata", nil)
				return tostring(field(item, "UUID", field(md, "UUID", "")))
			end
		end
		return nil
	end

	return nil
end

local function parseArgs(raw)
	local parts = {}
	for p in raw:gmatch("[^|]+") do
		p = p:gsub("^%s+", ""):gsub("%s+$", "")
		if p ~= "" then parts[#parts + 1] = p end
	end
	local target = table.remove(parts, 1)
	local args = {}

	for _, p in ipairs(parts) do
		local c = p:sub(1, 1)
		if c == "@" or c == "#" or c == "!" then
			local v = resolveToken(p)
			if v == nil or v == "" then
				srvLog("[ARG] unresolved " .. p .. " - call cancelled")
				return nil, nil
			end
			srvLog("[ARG] " .. p .. " -> " .. tostring(v))
			args[#args + 1] = v
		elseif p == "true" then
			args[#args + 1] = true
		elseif p == "false" then
			args[#args + 1] = false
		elseif p == "nil" then
			args[#args + 1] = nil
		else
			local n = tonumber(p)
			args[#args + 1] = n or p
		end
	end

	return target, args
end

local function fmtReturns(ok, a, b, c, d)
	if not ok then return "ERR " .. tostring(a) end
	return "OK a=" .. tostring(a) .. " b=" .. tostring(b)
		.. " c=" .. tostring(c) .. " d=" .. tostring(d)
end

-- ================= CAR tab logic =================

local function carSet(s)
	carOut.Text = s
	carStatus.Text = #s .. " chars"
end

local function scanCars()
	local d = data(true)
	local lines, seen, count = {}, {}, 0

	local function walk(t, path, depth)
		if type(t) ~= "table" or depth > 4 or count > 400 then return end
		if seen[t] then return end
		seen[t] = true

		local id = field(t, "Id", nil) or field(t, "UUID", nil) or field(t, "uuid", nil)
		local price = field(t, "Price", nil) or field(t, "CurrentBid", nil)
			or field(t, "Cost", nil) or field(t, "Bid", nil)
		local veh = field(t, "Vehicle", nil) or field(t, "VehicleId", nil)
			or field(t, "Model", nil)
		local cond = field(t, "Condition", nil) or field(t, "Damage", nil)
			or field(t, "Health", nil)

		if id and (price ~= nil or veh ~= nil) then
			count = count + 1
			lines[#lines + 1] = path .. " | id=" .. tostring(id)
				.. " veh=" .. tostring(catOf(veh))
				.. " price=" .. tostring(price)
				.. " cond=" .. tostring(cond)
		end

		for k, v in pairs(t) do
			if type(v) == "table" then
				if type(k) == "string" then
					local low = k:lower()
					if low:find("auction") or low:find("car") or low:find("vehicle")
						or low:find("offer") or low:find("deal") or low:find("listing")
						or low:find("market") or low:find("garage") or low:find("job") then
						walk(v, path .. "." .. k, depth + 1)
					end
				elseif depth <= 2 then
					walk(v, path .. "[" .. tostring(k) .. "]", depth + 1)
				end
			end
		end
	end

	if type(d) == "table" then
		for k, v in pairs(d) do
			lines[#lines + 1] = "KEY " .. tostring(k) .. " [" .. type(v) .. "]"
		end
		walk(d, "ClientData", 0)
	end
	carSet(#lines > 0 and table.concat(lines, "\n") or "no listings found")
end

local function remoteDump()
	local lines, seen = {}, {}
	for _, c in ipairs(RS:GetDescendants()) do
		local ok, cls = pcall(function() return c.ClassName end)
		if ok and (cls == "RemoteEvent" or cls == "RemoteFunction"
			or cls == "BindableEvent" or cls == "BindableFunction") then
			local full = c:GetFullName()
			if not seen[full] then
				seen[full] = true
				lines[#lines + 1] = full .. " [" .. cls .. "]"
			end
		end
	end
	table.sort(lines)
	carSet(#lines > 0 and table.concat(lines, "\n") or "no remotes found")
end

local function carCall()
	local target, args = parseArgs(carInput.Text)
	if not target then return end
	local r = findRemote(target)
	if not r then
		carStatus.Text = "no remote: " .. tostring(target)
		return
	end

	local ok, a, b = pcall(function()
		local ok2, isFn = pcall(function() return r:IsA("RemoteFunction") end)
		if ok2 and isFn then return r:InvokeServer(unpackFn(args)) end
		r:FireServer(unpackFn(args))
	end)

	carStatus.Text = ok
		and ("OK " .. tostring(a) .. " " .. tostring(b))
		or ("ERR " .. tostring(a))
	srvLog("[CAR] " .. target .. " -> " .. fmtReturns(ok, a, b))
end

btn("SCAN", carTab, 8, 398, 84, 24, C.accent).MouseButton1Click:Connect(scanCars)
btn("REMOTES", carTab, 98, 398, 90, 24, Color3.fromRGB(70, 90, 150)).MouseButton1Click:Connect(remoteDump)
btn("CALL", carTab, 194, 398, 84, 24, Color3.fromRGB(70, 140, 90)).MouseButton1Click:Connect(carCall)
btn("CLEAR", carTab, 284, 398, 70, 24, C.surf).MouseButton1Click:Connect(function()
	carSet("")
	carInput.Text = ""
end)
btn("COPY", carTab, 360, 398, 70, 24, C.accent).MouseButton1Click:Connect(function()
	local ok = false
	if type(setclipboard) == "function" then ok = pcall(setclipboard, carOut.Text) end
	if not ok and type(toclipboard) == "function" then ok = pcall(toclipboard, carOut.Text) end
	carStatus.Text = ok and "copied" or "copy failed"
end)

-- ================= SERVER console (normal mode) =================

local function srvRefresh()
	local text = #srvLines > 0 and table.concat(srvLines, "\n") or "(empty)"
	if srvOut.Text ~= text then srvOut.Text = text end
end

local function srvInvoke()
	local target, args = parseArgs(srvInput.Text)
	if not target then return end
	local r = findRemote(target)
	if not r then
		srvStatus.Text = "no remote: " .. tostring(target)
		srvLog("[ASK] " .. target .. " -> REMOTE NOT FOUND")
		return
	end

	srvStatus.Text = "calling " .. target
	task.spawn(function()
		local ok, a, b, c, d = pcall(function()
			return r:InvokeServer(unpackFn(args))
		end)
		srvLog("[ASK] " .. target .. " (" .. #args .. " args) -> "
			.. fmtReturns(ok, a, b, c, d))
		srvStatus.Text = ok and "answer received" or "error received"
		srvRefresh()
	end)
end

local function srvFire()
	local target, args = parseArgs(srvInput.Text)
	if not target then return end
	local r = findRemote(target)
	if not r then
		srvStatus.Text = "no remote: " .. tostring(target)
		srvLog("[FIRE] " .. target .. " -> REMOTE NOT FOUND")
		return
	end

	local ok, err = pcall(function() r:FireServer(unpackFn(args)) end)
	srvLog("[FIRE] " .. target .. " (" .. #args .. " args) -> "
		.. (ok and "sent" or ("ERR " .. tostring(err))))
	srvStatus.Text = ok and "event fired" or "error received"
	srvRefresh()
end

local function srvModule()
	local target, args = parseArgs(srvInput.Text)
	if not target then return end
	local parts = {}
	for p in target:gmatch("[^%.]+") do parts[#parts + 1] = p end
	local modName = table.remove(parts, 1)
	local m = findModule(modName)

	if not m then
		srvStatus.Text = "no module: " .. tostring(modName)
		srvLog("[MOD] " .. target .. " -> MODULE NOT FOUND")
		return
	end

	local fn = m
	for _, k in ipairs(parts) do
		if type(fn) ~= "table" then
			srvStatus.Text = "bad path"
			srvLog("[MOD] " .. target .. " -> BAD PATH")
			return
		end
		fn = fn[k]
	end

	if type(fn) ~= "function" then
		srvStatus.Text = "not a function"
		srvLog("[MOD] " .. target .. " -> NOT A FUNCTION")
		return
	end

	task.spawn(function()
		local ok, a, b, c = pcall(function() return fn(unpackFn(args)) end)
		srvLog("[MOD] " .. target .. " (" .. #args .. " args) -> "
			.. fmtReturns(ok, a, b, c))
		srvStatus.Text = ok and "module answered" or "module error"
		srvRefresh()
	end)
end

local function srvDataDump()
	local d = data(true)
	local lines, seen = {}, {}

	local function walk(t, path, depth)
		if type(t) ~= "table" or depth > 3 or #lines > 350 then return end
		if seen[t] then return end
		seen[t] = true
		for k, v in pairs(t) do
			local val
			if type(v) == "table" then
				local n = 0
				for _ in pairs(v) do n = n + 1 end
				val = "table{" .. n .. "}"
			else
				val = tostring(v)
			end
			lines[#lines + 1] = path .. "." .. tostring(k) .. " = " .. val
			if type(v) == "table" and depth < 3 then
				walk(v, path .. "." .. tostring(k), depth + 1)
			end
		end
	end

	walk(d, "ClientData", 0)
	for _, line in ipairs(lines) do srvLog("[DATA] " .. line) end
	srvRefresh()
	srvStatus.Text = #lines .. " lines"
end

local function srvDump()
	local lines, seen = {}, {}
	for _, c in ipairs(RS:GetDescendants()) do
		local ok, cls = pcall(function() return c.ClassName end)
		if ok and (cls == "RemoteEvent" or cls == "RemoteFunction"
			or cls == "BindableEvent" or cls == "BindableFunction") then
			local full = c:GetFullName()
			if not seen[full] then
				seen[full] = true
				lines[#lines + 1] = full .. " [" .. cls .. "]"
			end
		end
	end
	table.sort(lines)
	for _, line in ipairs(lines) do srvLog("[DUMP] " .. line) end
	srvRefresh()
	srvStatus.Text = #lines .. " remotes"
end

btn("INVOKE", srvTab, 8, 374, 84, 24, C.accent).MouseButton1Click:Connect(srvInvoke)
btn("FIRE", srvTab, 98, 374, 78, 24, Color3.fromRGB(70, 90, 150)).MouseButton1Click:Connect(srvFire)
btn("MODULE", srvTab, 182, 374, 84, 24, Color3.fromRGB(120, 90, 170)).MouseButton1Click:Connect(srvModule)
btn("DATA", srvTab, 272, 374, 70, 24, Color3.fromRGB(90, 130, 90)).MouseButton1Click:Connect(srvDataDump)
btn("DUMP", srvTab, 348, 374, 70, 24, C.surf).MouseButton1Click:Connect(srvDump)
btn("CLEAR", srvTab, 424, 374, 70, 24, C.surf).MouseButton1Click:Connect(function()
	srvLines = {}
	srvOut.Text = "(empty)"
	srvInput.Text = ""
	srvStatus.Text = "idle"
end)
btn("COPY", srvTab, 500, 374, 70, 24, C.accent).MouseButton1Click:Connect(function()
	local ok = false
	if type(setclipboard) == "function" then ok = pcall(setclipboard, srvOut.Text) end
	if not ok and type(toclipboard) == "function" then ok = pcall(toclipboard, srvOut.Text) end
	srvStatus.Text = ok and "copied" or "copy failed"
end)

-- ================= header copy / drag =================

local function clip(text)
	if type(setclipboard) == "function" and pcall(setclipboard, text) then return true end
	if type(toclipboard) == "function" and pcall(toclipboard, text) then return true end
	return false
end

local function copy(text, b, label)
	local ok = clip(text)
	b.Text = ok and "Copied" or "Failed"
	task.delay(1.2, function() if b.Parent then b.Text = label end end)
end

local copyLogBtn = btn("Copy LOG", head, 336, 3, 70, 24, C.accent)
local copyTaskBtn = btn("Copy TASKS", head, 410, 3, 86, 24, Color3.fromRGB(65, 85, 145))
local copyBayBtn = btn("Copy BAY", head, 500, 3, 74, 24, Color3.fromRGB(65, 85, 145))

copyLogBtn.MouseButton1Click:Connect(function()
	copy(table.concat(logs, "\n"), copyLogBtn, "Copy LOG")
end)
copyTaskBtn.MouseButton1Click:Connect(function()
	copy(table.concat(taskLines, "\n"), copyTaskBtn, "Copy TASKS")
end)
copyBayBtn.MouseButton1Click:Connect(function()
	copy(bayBox.Text, copyBayBtn, "Copy BAY")
end)

btn("X", head, 720, 3, 30, 24, Color3.fromRGB(125, 38, 38)).MouseButton1Click:Connect(function()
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

local function refreshJobUI()
	local lt = #logs > 0 and table.concat(logs, "\n") or "(empty)"
	if logBox.Text ~= lt then logBox.Text = lt end
	local tt = #taskLines > 0 and table.concat(taskLines, "\n") or "(empty)"
	if taskBox.Text ~= tt then taskBox.Text = tt end
	srvRefresh()
end

log("r7 ready · normal server mode")
log("JOB / CAR / GO / SERVER tabs")
log("tokens: !job !offer !car !inv @Part #Car")

task.spawn(function()
	while not gui.Parent do task.wait() end

	while gui.Parent do
		pcall(refreshJobUI)

		if S.auto then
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
				for _, e in ipairs(looseList()) do
					lines[#lines + 1] = "loose " .. e.cat
						.. " dmg=" .. tostring(damage(e.inst))
						.. " rust=" .. tostring(rust(e.inst))
				end
				bayBox.Text = table.concat(lines, "\n")
			else
				bayBox.Text = "no active job"
			end

			local ok, err = pcall(tick)
			if not ok then log("tick error: " .. tostring(err)) end
			status.Text = "AUTO - " .. S.action
			status.TextColor3 = S.busy and C.accent or C.ok
		else
			status.Text = "MANUAL - off"
			status.TextColor3 = C.muted
		end

		task.wait(0.4)
	end
end)

boot.Visible = false

end)

if not bootOk then
	boot.Text = "ERROR: " .. tostring(bootErr)
	boot.Visible = true
end

gui.Parent = playerGui