-- Job Loop v20 · TURBO / observed protocol exact
print("[JobLoop] loading v20 turbo")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local UIS = game:GetService("UserInputService")
local WS = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local oldGui = playerGui:FindFirstChild("JobLoopGui")
if oldGui then oldGui:Destroy() end

local PS = player:WaitForChild("PlayerScripts")
local Shared = RS:FindFirstChild("Shared")

local luaUnpack = unpack or (table and table.unpack)

local function pack(...)
	return { n = select("#", ...), ... }
end

local function unpackArgs(a, from)
	return luaUnpack(a, from or 1, a.n)
end

local function req(p, n)
	if not p then return nil end
	local c = p:FindFirstChild(n)
	if not c then return nil end
	local ok, m = pcall(require, c)
	if ok and type(m) == "table" then return m end
	return nil
end

local ClientData  = req(PS:FindFirstChild("Modules"), "ClientData")
local ShopMachines = req(Shared, "ShopMachines")

local Rem = RS:FindFirstChild("Remotes")
local RF = Rem and Rem:FindFirstChild("Functions")
local RE = Rem and Rem:FindFirstChild("Events")

local REPAIR_STEP = 8.5

local gui = nil
local state = { auto = true, busy = false, action = "starting", job = nil }
local pipe = { id = nil, stage = "buy" }

local attemptedOffers = {}
local logLines, LOG_MAX = {}, 300

local function log(msg)
	logLines[#logLines + 1] = ("%s %s"):format(os.date("%H:%M:%S"), tostring(msg))
	if #logLines > LOG_MAX then table.remove(logLines, 1) end
end

local invalidateData = function() end

local function call(name, ...)
	if not RF then return false, "no Functions" end

	local f = RF:FindFirstChild(name)
	if not f then return false, "no remote " .. name end

	local a = pack(...)
	local results = pack(pcall(function()
		return f:InvokeServer(unpackArgs(a))
	end))

	invalidateData()

	if not results[1] then return false, tostring(results[2]) end
	return luaUnpack(results, 2, results.n)
end

local function fire(name, ...)
	if not RE then return false end
	local e = RE:FindFirstChild(name)
	if not e then return false end

	local a = pack(...)
	pcall(function() e:FireServer(unpackArgs(a)) end)
	return true
end

-- ================= data =================
local function field(t, name, default)
	if type(t) ~= "table" then return default end
	local ok, v = pcall(function() return t[name] end)
	if ok and v ~= nil then return v end
	return default
end

local function safeGet(t, k)
	if type(t) ~= "table" then return nil end
	local ok, v = pcall(function() return t[k] end)
	if ok then return v end
	return nil
end

local function arrItems(t, max)
	max = max or 200
	local out = {}
	if type(t) ~= "table" then return out end

	local okLen, n = pcall(function() return #t end)
	if not okLen or type(n) ~= "number" then n = 0 end

	local limit = math.min(math.max(n, 0), max)
	for i = 1, limit do
		local ok, v = pcall(function() return t[i] end)
		if ok and v ~= nil then out[#out + 1] = v end
	end

	for i = limit + 1, math.min(limit + 8, max) do
		local ok, v = pcall(function() return t[i] end)
		if ok and v ~= nil then out[#out + 1] = v else break end
	end

	return out
end

local dataCache = { at = 0, data = nil }

invalidateData = function()
	dataCache.at = 0
	dataCache.data = nil
end

local function rawData()
	local now = os.clock()
	if dataCache.data and now - dataCache.at < 0.4 then return dataCache.data end

	local d = nil
	if ClientData and ClientData.Get then
		local ok, r = pcall(ClientData.Get, true)
		if ok and type(r) == "table" then d = r end
	end

	dataCache.data, dataCache.at = d, now
	return d
end

local function getCJ()
	local d = rawData()
	if not d then return nil end
	local cj = field(d, "CustomerJobs", nil)
	return type(cj) == "table" and cj or nil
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

local function getTasks(job)
	return arrItems(field(job, "Tasks", nil), 64)
end

-- ================= categories =================
local CAT_ALIAS = {
	Engine = "Block", EngineBlock = "Block", Motor = "Block",
	Intake = "IntakeManifold", Exhaust = "ExhaustManifold",
	Valve = "ValveCover", Wire = "Wiring", Harness = "Wiring",
	Gearbox = "Transmission", Computer = "ECU",
}

local KNOWN_CATS = {
	Wiring = true, IntakeManifold = true, ExhaustManifold = true,
	ValveCover = true, Block = true, Radiator = true, Transmission = true,
	Battery = true, ECU = true, Intercooler = true,
}

local CAT_SLUG = {
	Wiring = "wiring",
	IntakeManifold = "intake-manifold",
	ExhaustManifold = "exhaust-manifold",
	ValveCover = "valve-cover",
	Block = "block",
	Radiator = "radiator",
	Transmission = "transmission",
	Battery = "battery",
	ECU = "ecu",
	Intercooler = "intercooler",
}

local function canonCat(c)
	if type(c) ~= "string" or c == "" then return nil end
	c = c:gsub("[%s_]+", "")
	c = c:gsub("^%l", string.upper)
	return CAT_ALIAS[c] or c
end

local function catKey(c)
	return canonCat(c) or c
end

local function catFromId(id)
	if type(id) ~= "string" then return nil end

	if id:find("intake%-manifold") then return "IntakeManifold" end
	if id:find("exhaust%-manifold") then return "ExhaustManifold" end
	if id:find("valve%-cover") then return "ValveCover" end

	local segs = {}
	for seg in id:gmatch("[^%-_]+") do segs[#segs + 1] = seg end

	for i = #segs, 1, -1 do
		local raw = segs[i]
		local c = canonCat(raw)
		if c and (KNOWN_CATS[raw] or KNOWN_CATS[c]) then return c end
	end

	return nil
end

local function normCat(v)
	if type(v) == "string" then return v end
	if type(v) == "table" then
		return field(v, "Name", nil) or field(v, "Category", nil) or field(v, "Class", nil)
	end
	return nil
end

local function vehicleName(j)
	local v = field(j, "Vehicle", nil)
	if type(v) ~= "table" then return "?" end
	return field(v, "DisplayName", nil) or field(v, "Id", nil) or "?"
end

local function jobEngineId(job)
	local v = field(job, "Vehicle", nil)
	if type(v) ~= "table" then return nil end

	local md = field(v, "Metadata", nil)
	if type(md) ~= "table" then return nil end

	local lo = field(md, "Loadout", nil)
	if type(lo) == "table" then
		local e = field(lo, "EngineId", nil)
		if typeof(e) == "string" and e ~= "" then return e end
	end

	local e = field(md, "EngineId", nil) or field(md, "Engine", nil)
	if typeof(e) == "string" and e ~= "" then return e end

	return nil
end

local function jobCats(job)
	local set = {}
	for _, t in ipairs(getTasks(job)) do
		local c = catKey(normCat(field(t, "Target", nil)))
		if c then set[c] = true end
	end
	return set
end

local function engineSlugs(job)
	local e = (jobEngineId(job) or ""):lower()
	local out, seen = {}, {}

	local function add(s)
		if type(s) ~= "string" then return end
		s = s:gsub("^%s+", ""):gsub("%s+$", "")
		if s ~= "" and not seen[s] then
			seen[s] = true
			out[#out + 1] = s
		end
	end

	for token in e:gmatch("inline%-?%d+") do add(token) end
	for token in e:gmatch("v%d+") do
		add(token)
		add(token:gsub("^v", "inline-"))
	end
	for token in e:gmatch("i%d+") do
		add(token:gsub("^i", "inline-"))
	end

	add(e)
	add("inline-6")
	add("inline-4")
	add("v6")
	add("v8")

	return out
end

local REMOVE_ORDER = {
	"Wiring", "IntakeManifold", "ExhaustManifold", "ValveCover",
	"Block", "Radiator", "Intercooler",
}
local FREE_ORDER = { "Transmission", "Battery", "ECU" }
local CHASSIS_CATS = { Battery = true }

local function removeRank(cat)
	local i = table.find(REMOVE_ORDER, cat)
	if i then return i end
	if table.find(FREE_ORDER, cat) then return 7 end
	return 50
end

-- ================= world =================
local carCache = { id = nil, car = nil, at = 0 }

local function findJobCar(job)
	local jobId = field(job, "Id", nil)

	if carCache.id == jobId and carCache.car and carCache.car.Parent
		and os.clock() - carCache.at < 2 then
		return carCache.car
	end

	local found = nil

	for _, m in ipairs(CS:GetTagged("CustomerJobCar")) do
		if m:IsA("Model") and m:GetAttribute("CustomerJobId") == jobId then
			found = m
			break
		end
	end

	if not found then
		local v = field(job, "Vehicle", nil)
		local name = type(v) == "table" and (field(v, "Id", nil) or field(v, "Name", nil)) or nil
		local cars = WS:FindFirstChild("__PLAYERCARS")

		if cars and name then
			local byName = cars:FindFirstChild(tostring(name))
			if byName and byName:IsA("Model") then found = byName end
		end
	end

	carCache.id, carCache.car, carCache.at = jobId, found, os.clock()
	return found
end

local looseCache = { at = 0, list = nil }
local epCache = { car = nil, at = 0, list = nil }

local function topLoose(root, d, cat)
	local top = d
	local p = d.Parent
	while p and p ~= root and p:IsDescendantOf(root) do
		if p:GetAttribute("EngineCategory") == cat then top = p end
		p = p.Parent
	end
	return top
end

local function collectLoose()
	if looseCache.list and os.clock() - looseCache.at < 0.25 then return looseCache.list end

	local out, seen = {}, {}
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")

	local function consider(inst, rawCat, root)
		local top = root and topLoose(root, inst, rawCat) or inst
		if seen[top] then return end
		seen[top] = true

		out[#out + 1] = {
			inst = top,
			cat = catKey(rawCat),
			dmg = tonumber(top:GetAttribute("Damage")) or 100,
			rust = tonumber(top:GetAttribute("Rust")) or 0,
		}
	end

	if loose then
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do
				local cat = d:GetAttribute("EngineCategory")
				if cat and (d:IsA("Model") or d:IsA("BasePart")) then consider(d, cat, root) end
			end
		end
	end

	for _, d in ipairs(CS:GetTagged("DetachedEnginePart")) do
		local cat = d:GetAttribute("EngineCategory")
		if cat then consider(d, cat, nil) end
	end

	looseCache.list, looseCache.at = out, os.clock()
	return out
end

local function invalidateLoose()
	looseCache.at = 0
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

local function engineParts(car)
	if not car then return {} end
	if epCache.car == car and os.clock() - epCache.at < 0.25 then return epCache.list end

	local out, seen = {}, {}
	for _, d in ipairs(car:GetDescendants()) do
		local raw = d:GetAttribute("EngineCategory")
		if raw and (d:IsA("Model") or d:IsA("BasePart")) then
			local top = topWithCat(car, d, raw)
			if not seen[top] then
				seen[top] = true
				out[#out + 1] = {
					inst = top,
					cat = catKey(raw),
					dmg = tonumber(top:GetAttribute("Damage")) or 100,
					rust = tonumber(top:GetAttribute("Rust")) or 0,
				}
			end
		end
	end

	epCache.car, epCache.at, epCache.list = car, os.clock(), out
	return out
end

-- ================= machines =================
local FACTORS = { "Rust", "Wear", "Charge" }
local MACHINE_FOR = {
	Rust = "UltrasonicCleaner",
	Wear = "PartPolisher",
	Charge = "BatteryCharger",
}

local MACHINE_KEYS = {
	Rust = { "clean" },
	Wear = { "polish" },
	Charge = { "charg" },
}

local machineCache = { at = 0, by = {} }

local function machineModels()
	local out = {}
	local debris = WS:FindFirstChild("__DEBRIS")
	local interiors = debris and debris:FindFirstChild("PlayerShopInteriors")

	if interiors then
		for _, shop in ipairs(interiors:GetChildren()) do
			local mf = shop:FindFirstChild("_MACHINES")
			if mf then
				for _, m in ipairs(mf:GetChildren()) do
					if m:IsA("Model") then out[#out + 1] = m end
				end
			end
		end
	end

	return out
end

local function machinesByFactor()
	if machineCache.by.Rust and os.clock() - machineCache.at < 10 then return machineCache.by end

	local list = machineModels()
	local by = {}

	for _, factor in ipairs(FACTORS) do
		local got = nil

		if ShopMachines and type(ShopMachines.FindByFactor) == "function" then
			local ok, name = pcall(ShopMachines.FindByFactor, factor)
			if ok and type(name) == "string" then
				for _, m in ipairs(list) do
					if m.Name == name then got = m break end
				end
			end
		end

		if not got then
			for _, m in ipairs(list) do
				if m.Name == MACHINE_FOR[factor] then got = m break end
			end
		end

		if not got then
			for _, m in ipairs(list) do
				local ln = m.Name:lower()
				for _, k in ipairs(MACHINE_KEYS[factor] or {}) do
					if ln:find(k, 1, true) then got = m break end
				end
				if got then break end
			end
		end

		by[factor] = got
	end

	machineCache.by, machineCache.at = by, os.clock()
	return by
end

local dockSig = setmetatable({}, { __mode = "k" })
local dockAnchor = setmetatable({}, { __mode = "k" })

local function dockPart(inst, machine)
	if not inst or not machine then return false end
	if dockSig[inst] == machine then return true end

	local root = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	if not root then return false end

	local piv = nil
	if ShopMachines and type(ShopMachines.DockPivot) == "function" then
		local ok, p = pcall(ShopMachines.DockPivot, machine, inst)
		if ok and p then piv = p end
	end

	if not piv and ShopMachines and type(ShopMachines.GetMount) == "function" then
		local ok, p = pcall(function() return ShopMachines.GetMount(machine) end)
		if ok and typeof(p) == "CFrame" then piv = p end
	end

	if not piv then return false end

	local wasAnchored = root.Anchored
	root.Anchored = true
	pcall(function() inst:PivotTo(piv) end)

	dockAnchor[inst] = { root = root, was = wasAnchored }
	pcall(function() inst:SetAttribute("Repairing", true) end)
	dockSig[inst] = machine
	return true
end

local function undockPart(inst)
	if not inst or not dockSig[inst] then return end

	pcall(function() inst:SetAttribute("Repairing", false) end)

	local a = dockAnchor[inst]
	if a and a.root and a.root.Parent then
		a.root.Anchored = a.was
		pcall(function()
			a.root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
			a.root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
		end)
	end

	dockAnchor[inst] = nil
	dockSig[inst] = nil
end

-- ================= instant buy =================
local function buyMissing(cat, job)
	local slug = CAT_SLUG[cat] or tostring(cat):lower():gsub("%s+", "-")
	local skus, seen = {}, {}

	local function add(s)
		if type(s) ~= "string" or s == "" or seen[s] then return end
		seen[s] = true
		skus[#skus + 1] = s
	end

	for _, eng in ipairs(engineSlugs(job)) do
		add(eng .. "-" .. slug .. "-stock")
		add(eng .. "-" .. slug)
	end

	add(slug .. "-stock")
	add(slug)

	for _, sku in ipairs(skus) do
		local ok, status, uuid = call("BuyStorePart", "PartVariants", sku, nil)
		log(("buy %s %s → %s %s %s"):format(
			cat, sku:sub(1, 42), tostring(ok), tostring(status), tostring(uuid)))

		if ok == true then
			invalidateLoose()
			return true
		end
	end

	return false
end

local function buyAll(job)
	local need = jobCats(job)
	local have = {}

	for _, e in ipairs(collectLoose()) do have[e.cat] = true end

	local car = findJobCar(job)
	if car then
		for _, p in ipairs(engineParts(car)) do have[p.cat] = true end
	end

	for cat in pairs(need) do
		if not have[cat] then buyMissing(cat, job) end
	end
end

-- ================= fast detach =================
local function detachAll(car)
	for pass = 1, 12 do
		local parts = engineParts(car)
		table.sort(parts, function(a, b) return removeRank(a.cat) < removeRank(b.cat) end)

		local any = false
		for _, p in ipairs(parts) do
			if p.inst.Parent and p.inst:IsDescendantOf(car) then
				if CHASSIS_CATS[p.cat] then
					call("DetachChassisPart", p.inst)
				else
					call("DetachEnginePart", p.inst)
				end
				any = true
			end
		end

		if not any then break end

		epCache.at, looseCache.at = 0, 0
		task.wait()
	end

	epCache.at, looseCache.at = 0, 0
end

-- ================= fast repair =================
local function repairAll()
	local live = collectLoose()
	if #live == 0 then return end

	local machines = machinesByFactor()
	local jobs = {}

	for i, e in ipairs(live) do
		if e.cat == "Battery" then
			jobs[#jobs + 1] = { e = e, f1 = "Charge", f2 = nil }
		else
			local f1 = ((i % 2 == 1) and "Wear" or "Rust")
			local f2 = (f1 == "Rust") and "Wear" or "Rust"
			jobs[#jobs + 1] = { e = e, f1 = f1, f2 = f2 }
		end
	end

	local docked = {}

	for _, j in ipairs(jobs) do
		local m = machines[j.f1]
		if m and dockPart(j.e.inst, m) then docked[#docked + 1] = j.e.inst end
		fire("RepairPart", j.e.inst, j.f1, nil)
	end

	log(("repair round 1 · %d part(s)"):format(#jobs))
	task.wait(REPAIR_STEP)

	for _, inst in ipairs(docked) do undockPart(inst) end
	table.clear(docked)

	for _, j in ipairs(jobs) do
		if j.f2 then
			local m = machines[j.f2]
			if m and dockPart(j.e.inst, m) then docked[#docked + 1] = j.e.inst end
			fire("RepairPart", j.e.inst, j.f2, nil)
		end
	end

	log("repair round 2")
	task.wait(REPAIR_STEP)

	for _, inst in ipairs(docked) do undockPart(inst) end

	invalidateLoose()
end

-- ================= fast install =================
local function installAll(car)
	local list = collectLoose()
	table.sort(list, function(a, b) return removeRank(a.cat) > removeRank(b.cat) end)

	for _, e in ipairs(list) do
		if e.inst.Parent then
			if CHASSIS_CATS[e.cat] then
				call("InstallChassisPart", car, e.inst, nil)
			else
				call("InstallEngineComponent", car, e.inst, nil)
			end
		end
	end

	log(("installed %d part(s)"):format(#list))
	epCache.at, looseCache.at = 0, 0
end

-- ================= pipeline =================
local function resetPipe(id)
	pipe = { id = id, stage = "buy" }
end

local function acceptOffer(off)
	local id = field(off, "Id", nil)
	if id == nil or attemptedOffers[id] then return end
	attemptedOffers[id] = true

	log(("accept %s $%s"):format(vehicleName(off), tostring(field(off, "Payment", "?"))))
	state.action = "accepting"

	local ok, err = call("AcceptCustomerJob", id)
	log(("  → %s %s"):format(tostring(ok), tostring(err)))
end

local function autoStep()
	local cj = getCJ()
	if not cj then state.action = "no CustomerJobs"; return end

	local job = getActiveJob(cj)
	state.job = job

	if not job then
		resetPipe(nil)

		local offers = getOffers(cj)
		if #offers == 0 then state.action = "waiting for offer"; return end

		table.sort(offers, function(a, b)
			return (tonumber(field(a, "Payment", 0)) or 0) > (tonumber(field(b, "Payment", 0)) or 0)
		end)

		acceptOffer(offers[1])
		return
	end

	local jobId = tostring(field(job, "Id", nil))

	if pipe.id ~= jobId then
		resetPipe(jobId)
		log("job " .. vehicleName(job) .. " · engine " .. tostring(jobEngineId(job) or "?"))
		buyAll(job)
		pipe.stage = "detach"
	end

	local car = findJobCar(job)
	if not car then state.action = "waiting for car"; return end

	if pipe.stage == "detach" then
		state.action = "detach"
		detachAll(car)
		pipe.stage = "repair"
		return
	end

	if pipe.stage == "repair" then
		state.action = "repair"
		repairAll()
		pipe.stage = "install"
		return
	end

	if pipe.stage == "install" then
		state.action = "install"
		installAll(car)
		pipe.stage = "complete"
		return
	end

	if pipe.stage == "complete" then
		state.action = "complete"
		local ok, err = call("CompleteCustomerJob", field(job, "Id", nil))
		log(("complete → %s %s"):format(tostring(ok), tostring(err)))
		pipe.stage = "done"
		return
	end

	state.action = "job done"
end

-- ================= UI =================
local C = {
	bg = Color3.fromRGB(18, 18, 22),
	header = Color3.fromRGB(30, 30, 36),
	panel = Color3.fromRGB(26, 26, 32),
	surface = Color3.fromRGB(44, 44, 54),
	hover = Color3.fromRGB(60, 60, 72),
	text = Color3.fromRGB(238, 238, 244),
	muted = Color3.fromRGB(148, 148, 162),
	accent = Color3.fromRGB(96, 126, 255),
	ok = Color3.fromRGB(92, 214, 132),
	bad = Color3.fromRGB(226, 74, 74),
	line = Color3.fromRGB(64, 64, 78),
}

local W, H, SIDEBAR = 720, 540, 104

gui = Instance.new("ScreenGui")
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
title.Text = "JOB LOOP TURBO"
title.Position = UDim2.fromOffset(14, 0)
title.Size = UDim2.fromOffset(130, 32)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local statusLabel = Instance.new("TextLabel")
statusLabel.Text = "starting"
statusLabel.Position = UDim2.fromOffset(150, 0)
statusLabel.Size = UDim2.new(1, -330, 1, 0)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 10
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusLabel.TextColor3 = C.muted
statusLabel.Parent = head

local function setStatus(t, color)
	statusLabel.Text = tostring(t):sub(1, 140)
	statusLabel.TextColor3 = color or C.muted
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
	b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
	b.MouseLeave:Connect(function() b.BackgroundColor3 = color or C.surface end)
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

local jobTab = tabs["JOB"]
label(jobTab, "ACTIVE", 12, 10, 60, 14, C.muted, 9)
local activeLabel = label(jobTab, "...", 12, 28, CW, 140, C.text)
label(jobTab, "TASKS", 12, 180, 60, 14, C.muted, 9)
local taskLabel = label(jobTab, "", 12, 198, CW, 180, C.muted)
label(jobTab, "No preview/order/delivery waits. Instant buy + direct remote sequence.",
	12, 390, CW, 40, C.muted, 9)

local bayTab = tabs["BAY"]
label(bayTab, "ENGINE BAY", 12, 10, 120, 14, C.muted, 9)
local bayList = label(bayTab, "...", 12, 28, CW, 260, C.text)
local bayTools = label(bayTab, "", 12, 294, CW, 40, C.muted)

local travelTab = tabs["TRAVEL"]
local travelLog = label(travelTab, "TravelToLocation(name)", 12, 186, CW, 40, C.muted)

local placeList = {
	"YourGarage", "PartsStore", "PerformanceShop", "PaintShop",
	"WheelStore", "Auctions", "Dealership", "Junkyard", "DragStrip", "HighBuyer"
}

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

local lastLogText = nil

local function refreshLog()
	local text = #logLines == 0 and "(empty)" or table.concat(logLines, "\n")
	if text == lastLogText then return end
	lastLogText = text
	logLabel.Text = text
	logFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(logLabel.TextBounds.Y + 20, 20))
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
	task.delay(1.4, function()
		if copyAll.Parent then copyAll.Text = "Copy log" end
	end)
end)

for i = 1, 4 do
	local b = button("P" .. i, logTab, 116 + (i - 1) * 60, H - 74, 54, 26, C.surface)
	b.MouseButton1Click:Connect(function()
		local text = table.concat(logLines, "\n")
		local n = math.clamp(math.ceil(#text / 3000), 1, 4)
		local per = math.ceil(#text / n)
		local chunk = text:sub((i - 1) * per + 1, i * per)

		if chunk ~= "" and clip(("===== PART %d/%d =====\n"):format(i, n) .. chunk) then
			b.Text = "P" .. i .. " ✓"
		else
			b.Text = "P" .. i .. " ✗"
		end

		task.delay(1.2, function()
			if b.Parent then b.Text = "P" .. i end
		end)
	end)
end

local lastOffersSig = ""

local function render()
	local cj = getCJ()
	if not cj then setStatus("no CustomerJobs", C.bad); return end

	local job = getActiveJob(cj)
	local offers = getOffers(cj)

	local sigs = {}
	for _, o in ipairs(offers) do
		sigs[#sigs + 1] = tostring(field(o, "Id", "")) .. ":" .. tostring(field(o, "Payment", 0))
	end
	local sig = table.concat(sigs, ",")

	if sig ~= lastOffersSig then
		lastOffersSig = sig
		activeLabel.Text = (#offers > 0 and table.concat((function()
			local out = {}
			for i, o in ipairs(offers) do
				out[#out + 1] = ("%d. %s  $%s"):format(
					i, vehicleName(o), tostring(field(o, "Payment", "?")))
			end
			return out
		end)(), "\n") or "no offers")
	end

	if job then
		local lines = {
			("%s  ·  %s"):format(vehicleName(job), tostring(field(job, "CustomerName", ""))),
			("payment  $%s"):format(tostring(field(job, "Payment", "?"))),
			("engine   %s"):format(tostring(jobEngineId(job) or "?")),
			("stage    %s"):format(pipe.stage),
		}
		activeLabel.Text = table.concat(lines, "\n")

		local tl = {}
		for _, t in ipairs(getTasks(job)) do
			tl[#tl + 1] = ("%s %-24s %s"):format(
				field(t, "IsComplete", false) and "✓" or "·",
				tostring(field(t, "Type", "?")),
				tostring(normCat(field(t, "Target", nil)) or ""))
		end
		taskLabel.Text = table.concat(tl, "\n")
	end

	local car = job and findJobCar(job) or nil
	local bl = {}
	if car then
		for _, p in ipairs(engineParts(car)) do
			bl[#bl + 1] = ("%-16s dmg %3d rust %3d"):format(p.cat, p.dmg, p.rust)
		end
	else
		bl[#bl + 1] = "no job car"
	end
	bayList.Text = table.concat(bl, "\n")

	local machines = machinesByFactor()
	local mt = {}
	for _, f in ipairs(FACTORS) do
		local m = machines[f]
		mt[#mt + 1] = ("%s→%s"):format(f, m and m.Name or "missing")
	end
	bayTools.Text = table.concat(mt, "   ") .. ("\nrepair step %ss · no waits except repair"):format(REPAIR_STEP)

	refreshLog()
	setStatus((state.auto and "AUTO · " or "MANUAL · ") .. state.action,
		state.auto and C.ok or C.muted)
end

autoBtn.MouseButton1Click:Connect(function()
	state.auto = not state.auto
	autoBtn.Text = state.auto and "AUTO ON" or "AUTO OFF"
	autoBtn.BackgroundColor3 = state.auto and Color3.fromRGB(50, 110, 70) or C.surface
end)

stopBtn.MouseButton1Click:Connect(function()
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
			startPos.X.Scale,
			startPos.X.Offset + d.X,
			startPos.Y.Scale,
			startPos.Y.Offset + d.Y)
	end)
end)

UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

do
	log("turbo protocol loaded")
	log("no preview · no order · no delivery · no withdraw · no polling")
	log("buy: BuyStorePart('PartVariants', sku, nil)")
	log("repair: RepairPart(part, factor, nil) · 2 rounds · " .. REPAIR_STEP .. "s")
end

task.spawn(function()
	while not gui.Parent do task.wait() end

	while gui.Parent do
		if state.auto and not state.busy then
			state.busy = true
			local ok, err = pcall(autoStep)
			if not ok then log("auto error: " .. tostring(err)) end
			state.busy = false
		end

		pcall(render)
		task.wait(0.2)
	end
end)

gui.Parent = playerGui