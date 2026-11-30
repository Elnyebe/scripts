-- Job Loop v9 · fast 3-by-3 docking lanes
print("[JobLoop] loading v9")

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
local DetachedPart  = req(Shared, "DetachedPart")

local Rem = RS:FindFirstChild("Remotes")
local RF = Rem and Rem:FindFirstChild("Functions")
local RE = Rem and Rem:FindFirstChild("Events")

local DIRECT_BUY = true
local LANES = { Rust = 3, Wear = 3, Charge = 2 }
local FIRE_EVERY = 0.8
local PART_TIMEOUT = 18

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
	local a = table.pack(...)
	local ok, r1, r2 = pcall(function() return f:InvokeServer(table.unpack(a, 1, a.n)) end)
	invalidateData()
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

-- ================= data =================
local function field(t, name, default)
	if type(t) ~= "table" then return default end
	local ok, v = pcall(function() return t[name] end)
	if ok and v ~= nil then return v end
	return default
end

local function safeGet(t, k)
	if type(t) ~= "table" then return nil, false end
	local ok, v = pcall(function() return t[k] end)
	if not ok then return nil, false end
	return v, true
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

local function untilOrTimeout(fn, secs)
	local t0 = os.clock()
	while os.clock() - t0 < secs do
		local ok, r = pcall(fn)
		if ok and r then return true end
		task.wait(0.1)
	end
	local ok, r = pcall(fn)
	return ok and r == true
end

local dataCache = { at = 0, data = nil }
invalidateData = function() dataCache.at = 0; dataCache.data = nil end

local function rawData()
	local now = os.clock()
	if dataCache.data and now - dataCache.at < 0.5 then return dataCache.data end
	local d = nil
	if ClientData and ClientData.Get then
		local ok, r = pcall(ClientData.Get, true)
		if ok and type(r) == "table" then d = r end
	end
	dataCache.data, dataCache.at = d, now
	return d
end

local function freshPlayerData()
	local ok, d = call("GetPlayerData")
	if ok and type(d) == "table" then return d end
	return nil
end

local invCache = { at = 0, items = nil }
local function invalidateInventory() invCache.at = 0; invCache.items = nil end

local function getInventory(force)
	local now = os.clock()
	if not force and invCache.items and now - invCache.at < 3 then return invCache.items end
	local d = force and freshPlayerData() or rawData()
	if force and not d then d = rawData() end
	local items = d and arrItems(field(d, "Inventory", nil), 200) or {}
	invCache.items, invCache.at = items, now
	return items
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

-- ================= item helpers =================
local CAT_ALIAS = {
	Engine = "Block", EngineBlock = "Block", Motor = "Block",
	Intake = "IntakeManifold", Exhaust = "ExhaustManifold",
	Valve = "ValveCover", Wire = "Wiring", Harness = "Wiring",
	Gearbox = "Transmission", Computer = "ECU",
}
local KNOWN_CATS = {
	Wiring = true, IntakeManifold = true, ExhaustManifold = true,
	ValveCover = true, Block = true, EngineBlock = true, Radiator = true,
	Transmission = true, Battery = true, ECU = true,
}

local function canonCat(c)
	if type(c) ~= "string" or c == "" then return nil end
	c = c:gsub("[%s_]+", "")
	c = (c:gsub("^%l", string.upper))
	return CAT_ALIAS[c] or c
end

local function catFromId(id)
	if type(id) ~= "string" then return nil end
	local segs = {}
	for seg in id:gmatch("[^%-]+") do segs[#segs + 1] = seg end
	for i = #segs, 1, -1 do
		local raw = segs[i]
		local c = canonCat(raw)
		if c and (KNOWN_CATS[raw] or KNOWN_CATS[c]) then return c end
	end
	return nil
end

local function itemCategory(item)
	local c = catFromId(safeGet(item, "ItemId"))
	if c then return c end
	local md = safeGet(item, "Metadata")
	for _, k in ipairs({ "Category", "EngineCategory", "Class", "Type" }) do
		c = canonCat(safeGet(md, k)) or canonCat(safeGet(item, k))
		if c and KNOWN_CATS[c] then return c end
	end
	return nil
end

local function itemDamage(item)
	local md = safeGet(item, "Metadata")
	local d = safeGet(md, "Damage") or safeGet(item, "Damage") or safeGet(md, "Condition")
	if type(d) == "number" then return d end
	local id = safeGet(item, "ItemId")
	if type(id) == "string" then
		local q = id:match("([^%-]+)$")
		if q then
			q = q:lower()
			if q:find("scrap") or q:find("broken") or q:find("damaged") then return 10 end
			if q:find("used") or q:find("worn") then return 55 end
		end
	end
	return 100
end

local function itemEngine(item)
	local md = safeGet(item, "Metadata")
	local e = safeGet(md, "EngineId") or safeGet(md, "Engine") or safeGet(item, "EngineId")
	if typeof(e) == "string" then return e end
	local lo = safeGet(md, "Loadout")
	if type(lo) == "table" then
		e = safeGet(lo, "EngineId")
		if typeof(e) == "string" then return e end
	end
	return nil
end

local function itemUUID(item)
	local md = safeGet(item, "Metadata")
	for _, k in ipairs({ "UUID", "Uuid", "uuid", "Guid", "GUID", "Id" }) do
		local v = safeGet(item, k) or safeGet(md, k)
		if typeof(v) == "string" and v ~= "" then return v end
	end
	return nil
end

local function engineScore(item, engineId)
	if not engineId then return 1 end
	local e = itemEngine(item)
	if e == engineId then return 2 end
	if e == nil then return 1 end
	return 0
end

local function isScrapped(cat, dmg)
	if cat == "Battery" then return false end
	if PartCondition and PartCondition.IsScrapped then
		local ok, r = pcall(PartCondition.IsScrapped, cat, dmg)
		if ok then return r end
	end
	return (dmg or 100) < 15
end

local function countCat(items, cat)
	local n = 0
	for _, it in ipairs(items) do if itemCategory(it) == cat then n = n + 1 end end
	return n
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

local function jobEngineId(job)
	local v = field(job, "Vehicle", nil)
	if type(v) ~= "table" then return nil end
	local md = field(v, "Metadata", nil)
	if type(md) ~= "table" then return nil end
	local lo = field(md, "Loadout", nil)
	if type(lo) ~= "table" then return nil end
	return field(lo, "EngineId", nil)
end

local missCache = { id = nil, at = 0, list = nil }
local function missingParts(job)
	if not (CarAssembly and CarAssembly.GetMissing) then return {} end
	local v = field(job, "Vehicle", nil)
	if type(v) ~= "table" then return {} end
	local id = field(v, "Id", nil)
	if missCache.id == id and os.clock() - missCache.at < 0.8 then return missCache.list end
	local ok, m = pcall(CarAssembly.GetMissing, id, field(v, "Metadata", nil))
	local list = (ok and type(m) == "table") and arrItems(m, 32) or {}
	missCache.id, missCache.at, missCache.list = id, os.clock(), list
	return list
end

local function normCat(v)
	if type(v) == "string" then return v end
	if type(v) == "table" then
		return field(v, "Name", nil) or field(v, "Category", nil) or field(v, "Class", nil)
	end
	return nil
end

-- ================= world =================
local carCache = { id = nil, car = nil, at = 0 }
local function findJobCar(jobId)
	if carCache.id == jobId and carCache.car and carCache.car.Parent
		and os.clock() - carCache.at < 2 then return carCache.car end
	local found = nil
	for _, m in ipairs(CS:GetTagged("CustomerJobCar")) do
		if m:IsA("Model") and m:GetAttribute("CustomerJobId") == jobId then found = m break end
	end
	carCache.id, carCache.car, carCache.at = jobId, found, os.clock()
	return found
end

local machineCache = { at = 0, list = nil }
local function machineModels()
	if machineCache.list and os.clock() - machineCache.at < 5 then return machineCache.list end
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
	machineCache.list, machineCache.at = out, os.clock()
	return out
end

local MACHINE_FOR = { Rust = "UltrasonicCleaner", Wear = "PartPolisher", Charge = "BatteryCharger" }
local MACHINE_KEYS = { Rust = { "clean" }, Wear = { "polish" }, Charge = { "charg" } }

local function machineForFactor(factor)
	local list = machineModels()
	if ShopMachines and type(ShopMachines.FindByFactor) == "function" then
		local ok, name = pcall(ShopMachines.FindByFactor, factor)
		if ok and type(name) == "string" then
			for _, m in ipairs(list) do if m.Name == name then return m end end
		end
	end
	local want = MACHINE_FOR[factor]
	if want then
		for _, m in ipairs(list) do if m.Name == want then return m end end
	end
	for _, m in ipairs(list) do
		local okd, def = pcall(function() return ShopMachines and ShopMachines.Get and ShopMachines.Get(m.Name) end)
		if okd and def and def.Factor == factor then return m end
	end
	for _, m in ipairs(list) do
		local ln = m.Name:lower()
		for _, k in ipairs(MACHINE_KEYS[factor] or {}) do
			if ln:find(k, 1, true) then return m end
		end
	end
	return nil
end

local function releaseMounts()
	if not DetachedPart or type(DetachedPart.Unpin) ~= "function" then return end
	local n = 0
	local function doOne(d)
		if not d:GetAttribute("EngineCategory") then return end
		local ok, pinned = pcall(function() return DetachedPart.IsPinned and DetachedPart.IsPinned(d) end)
		if ok and pinned then
			pcall(DetachedPart.Unpin, d)
			n = n + 1
		end
		pcall(function() d:SetAttribute("Repairing", false) end)
	end
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	if loose then
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do doOne(d) end
		end
	end
	for _, d in ipairs(CS:GetTagged("DetachedEnginePart")) do doOne(d) end
	if n > 0 then log("released " .. n .. " pinned part(s)") end
end

local REMOVE_ORDER = {
	"Wiring", "IntakeManifold", "ExhaustManifold", "ValveCover", "Block", "EngineBlock", "Radiator",
}
local FREE_ORDER = { "Transmission", "Battery", "ECU" }
local CHASSIS_CATS = { Battery = true }

local function removeRank(cat)
	local i = table.find(REMOVE_ORDER, cat)
	if i then return i end
	if table.find(FREE_ORDER, cat) then return 7 end
	return 50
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

local function anyLoose(cat)
	if findDetached(cat) then return true end
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	if loose then
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do
				if d:GetAttribute("EngineCategory") == cat then return true end
			end
		end
	end
	return false
end

local function waitForLoose(cat, secs)
	local t0 = os.clock()
	while os.clock() - t0 < secs do
		if anyLoose(cat) then return true end
		task.wait(0.12)
	end
	return false
end

local function collectLoose(car)
	local out, seen = {}, {}
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	local function consider(inst, cat)
		if seen[inst] then return end
		seen[inst] = true
		if car and inst:IsDescendantOf(car) then return end
		out[#out + 1] = {
			inst = inst, cat = cat,
			dmg = tonumber(inst:GetAttribute("Damage")) or 100,
			rust = tonumber(inst:GetAttribute("Rust")) or 0,
		}
	end
	if loose then
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do
				local cat = d:GetAttribute("EngineCategory")
				if cat and (d:IsA("Model") or d:IsA("BasePart")) then
					consider(topLoose(root, d, cat), cat)
				end
			end
		end
	end
	for _, d in ipairs(CS:GetTagged("DetachedEnginePart")) do
		local cat = d:GetAttribute("EngineCategory")
		if cat then consider(d, cat) end
	end
	return out
end

local epCache = { car = nil, at = 0, list = nil }
local function engineParts(car)
	if not car then return {} end
	if epCache.car == car and os.clock() - epCache.at < 0.6 then return epCache.list end
	local out, seen = {}, {}
	for _, d in ipairs(car:GetDescendants()) do
		local cat = d:GetAttribute("EngineCategory")
		if cat and (d:IsA("Model") or d:IsA("BasePart")) then
			local top = topWithCat(car, d, cat)
			if not seen[top] then
				seen[top] = true
				out[#out + 1] = {
					inst = top, cat = cat,
					dmg = tonumber(top:GetAttribute("Damage")) or 100,
					rust = tonumber(top:GetAttribute("Rust")) or 0,
				}
			end
		end
	end
	epCache.car, epCache.at, epCache.list = car, os.clock(), out
	return out
end

-- ================= repair: dock once, fire fast, refill slot =================
local PRIO_PRESETS = {
	{ "Rust", "Wear" },
	{ "Wear", "Rust" },
}
local prioIdx = 1
local FACTOR_PRIORITY = PRIO_PRESETS[1]

local function factorFor(e)
	local dmg = tonumber(e.dmg) or 100
	local rust = tonumber(e.rust) or 0
	if e.cat == "Battery" then return dmg < 100 and "Charge" or nil end
	local needRust = rust > 0
	local needWear = (100 - dmg - rust) > 0
	for _, f in ipairs(FACTOR_PRIORITY) do
		if f == "Rust" and needRust then return "Rust" end
		if f == "Wear" and needWear then return "Wear" end
	end
	return nil
end

local function conditionDone(inst, factor)
	local dmg = tonumber(inst:GetAttribute("Damage")) or 100
	local rust = tonumber(inst:GetAttribute("Rust")) or 0
	if factor == "Charge" then return dmg >= 100 end
	if factor == "Rust" then return rust <= 0 end
	if factor == "Wear" then return (100 - dmg - rust) <= 0 end
	return true
end

local dockSig = setmetatable({}, { __mode = "k" })
local function dockPart(inst, machine)
	if dockSig[inst] == machine then return true end
	local okp, pivot = pcall(ShopMachines.DockPivot, machine, inst)
	if not okp or not pivot then
		local ok2, p2 = pcall(function() return inst:GetPivot() end)
		pivot = ok2 and p2 or nil
	end
	if pivot then pcall(function() inst:PivotTo(pivot) end) end
	if pivot and DetachedPart and type(DetachedPart.Pin) == "function" then
		pcall(DetachedPart.Pin, inst, pivot)
	end
	pcall(function() inst:SetAttribute("Repairing", true) end)
	dockSig[inst] = machine
	return true
end

local function undockPart(inst)
	if not dockSig[inst] then return end
	pcall(function() inst:SetAttribute("Repairing", false) end)
	if DetachedPart and type(DetachedPart.Unpin) == "function" then
		pcall(DetachedPart.Unpin, inst)
	end
	dockSig[inst] = nil
end

local repairSig = setmetatable({}, { __mode = "k" })
local repairTries = setmetatable({}, { __mode = "k" })
local skipRepair = setmetatable({}, { __mode = "k" })
local function condSig(inst)
	return tostring(inst:GetAttribute("Damage")) .. ":" .. tostring(inst:GetAttribute("Rust"))
end

local function repairLanes(live)
	local queues = { Rust = {}, Wear = {}, Charge = {} }
	for _, e in ipairs(live) do
		if not isScrapped(e.cat, e.dmg) and not skipRepair[e.inst] then
			local f = factorFor(e)
			if f and not conditionDone(e.inst, f) then
				queues[f][#queues[f] + 1] = e
			end
		end
	end

	local summary = {}
	for _, f in ipairs({ "Rust", "Wear", "Charge" }) do
		summary[#summary + 1] = ("%s=%d"):format(f, #queues[f])
	end
	log("dock lanes " .. table.concat(summary, " "))

	local active, spawned, doneCount = 0, 0, 0
	for _, factor in ipairs({ "Rust", "Wear", "Charge" }) do
		local list = queues[factor]
		if #list > 0 then
			local machine = machineForFactor(factor)
			if not machine then
				log("no machine for " .. factor)
			else
				local cursor = 0
				local function take()
					cursor = cursor + 1
					return list[cursor]
				end
				local lanes = math.min(LANES[factor] or 1, #list)
				for w = 1, lanes do
					active = active + 1
					spawned = spawned + 1
					task.spawn(function()
						while gui.Parent do
							local e = take()
							if not e then break end
							if not conditionDone(e.inst, factor) then
								if dockPart(e.inst, machine) then
									local t0, last = os.clock(), 0
									while gui.Parent and not conditionDone(e.inst, factor)
										and os.clock() - t0 < PART_TIMEOUT do
										if os.clock() - last > FIRE_EVERY then
											fire("RepairPart", e.inst, factor, nil)
											last = os.clock()
										end
										task.wait(0.12)
									end
									undockPart(e.inst)
									doneCount = doneCount + 1
								end
							end
						end
						active = active - 1
					end)
				end
				log(("docked %d x %s on %s (lanes %d)"):format(#list, factor, machine.Name, lanes))
			end
		end
	end

	local t0 = os.clock()
	while active > 0 and os.clock() - t0 < (PART_TIMEOUT + 6) do task.wait(0.1) end
	return spawned, doneCount
end

-- ================= detach / install =================
local detachEngine = {
	function(car, p) return call("DetachEnginePart", car, p, nil) end,
	function(car, p) return call("DetachEnginePart", car, p) end,
	function(car, p) return call("DetachEnginePart", p) end,
}
local detachChassis = {
	function(car, p) return call("DetachChassisPart", car, p, nil) end,
	function(car, p) return call("DetachChassisPart", car, p) end,
	function(car, p) return call("DetachChassisPart", p) end,
}
local detachIdx = { engine = 3, chassis = nil }

local function detach(car, part, cat)
	local key = CHASSIS_CATS[cat] and "chassis" or "engine"
	local list = key == "chassis" and detachChassis or detachEngine
	local function tryAt(i)
		list[i](car, part)
		if untilOrTimeout(function() return not part.Parent or not part:IsDescendantOf(car) end, 0.6) then
			epCache.at = 0
			return true
		end
		return false
	end
	local idx = detachIdx[key]
	if idx and list[idx] then return tryAt(idx) end
	for i = 1, #list do
		if tryAt(i) then
			detachIdx[key] = i
			log(("detach %s shape %d"):format(key, i))
			return true
		end
	end
	return false
end

local installEngine = {
	{ name = "Engine(car,part,nil)", fn = function(car, p) return call("InstallEngineComponent", car, p, nil) end },
	{ name = "Engine(car,part)", fn = function(car, p) return call("InstallEngineComponent", car, p) end },
}
local installChassis = {
	{ name = "Chassis(car,part,nil)", fn = function(car, p) return call("InstallChassisPart", car, p, nil) end },
	{ name = "Chassis(car,part)", fn = function(car, p) return call("InstallChassisPart", car, p) end },
}
local installIdx = { engine = 1, chassis = nil }

local function install(car, part, cat)
	local key = CHASSIS_CATS[cat] and "chassis" or "engine"
	local list = key == "chassis" and installChassis or installEngine
	local had = findInstalled(car, cat)
	local function tryAt(i)
		list[i].fn(car, part)
		local changed = false
		untilOrTimeout(function()
			local now = findInstalled(car, cat)
			if now and now ~= had then changed = true; return true end
			return false
		end, 0.6)
		epCache.at = 0
		return changed
	end
	local idx = installIdx[key]
	if idx and list[idx] then return tryAt(idx) end
	for i = 1, #list do
		if tryAt(i) then
			installIdx[key] = i
			log(("install %s via %s"):format(key, list[i].name))
			return true
		end
	end
	return false
end

-- ================= supply =================
local triedWithdraw = {}
local function withdraw(cat, job)
	local candidates = {}
	for _, item in ipairs(getInventory(true)) do
		if itemCategory(item) == cat then
			local uuid = itemUUID(item)
			local score = engineScore(item, jobEngineId(job))
			local dmg = itemDamage(item)
			if uuid and score > 0 and not isScrapped(cat, dmg)
				and (not triedWithdraw[uuid] or os.clock() - triedWithdraw[uuid] > 90) then
				candidates[#candidates + 1] = { uuid = uuid, dmg = dmg, score = score }
			end
		end
	end
	table.sort(candidates, function(a, b)
		if a.score ~= b.score then return a.score > b.score end
		return a.dmg > b.dmg
	end)
	for i, c in ipairs(candidates) do
		if i > 2 then break end
		triedWithdraw[c.uuid] = os.clock()
		log(("withdraw %s %s dmg %d"):format(cat, c.uuid:sub(1, 8), c.dmg))
		local ok, res = call("WithdrawPart", c.uuid)
		if typeof(res) == "string" then
			local lo = res:lower()
			if lo:find("fail") or lo:find("error") or lo:find("no ") then ok = false end
		end
		local after = getInventory(true)
		local stillThere = false
		for _, it in ipairs(after) do if itemUUID(it) == c.uuid then stillThere = true end end
		if ok and not stillThere and waitForLoose(cat, 1.5) then
			invalidateInventory()
			log("  withdraw confirmed")
			return true
		end
		log(("  withdraw unconfirmed (%s)"):format(tostring(res)))
	end
	return false
end

local previewCache = {}
local function previewNeed(job)
	local id = field(job, "Id", nil)
	local pc = previewCache[id]
	if pc and os.clock() - pc.at < 30 then return pc.list end
	local ok, res = call("PreviewJobParts", id)
	local list = {}
	if ok and type(res) == "table" then
		local arr = res
		if type(safeGet(res, "Parts")) == "table" then arr = safeGet(res, "Parts")
		elseif type(safeGet(res, "Items")) == "table" then arr = safeGet(res, "Items")
		elseif type(safeGet(res, "RequiredParts")) == "table" then arr = safeGet(res, "RequiredParts") end
		for _, v in ipairs(arrItems(arr, 32)) do
			if type(v) == "table" then
				local iid = field(v, "ItemId", nil) or field(v, "PartId", nil)
					or field(v, "Sku", nil) or field(v, "SKU", nil) or field(v, "Id", nil)
				local cat = normCat(field(v, "Category", nil)) or normCat(field(v, "EngineCategory", nil))
					or catFromId(iid) or catFromId(field(v, "Name", nil))
				if cat then list[canonCat(cat) or cat] = tostring(iid or field(v, "Name", cat)) end
			end
		end
	end
	local sig = {}
	for c, i in pairs(list) do sig[#sig + 1] = c .. "=" .. tostring(i):sub(1, 18) end
	log("preview: " .. (#sig > 0 and table.concat(sig, ", ") or "none"))
	previewCache[id] = { at = os.clock(), list = list }
	return list
end

local buyCool = {}
local function buyDirect(cat, job)
	local key = tostring(field(job, "Id", "")) .. "|" .. cat
	if buyCool[key] and os.clock() < buyCool[key] then return false end
	local list = previewNeed(job)
	local eng = jobEngineId(job)
	local skus, seen = {}, {}
	local function add(s)
		if type(s) ~= "string" or s == "" or seen[s] then return end
		seen[s] = true
		skus[#skus + 1] = s
	end
	add(list[cat])
	if eng then add(tostring(eng) .. "-" .. cat:lower() .. "-stock") end
	add("stock-" .. cat:lower())
	add(cat:lower() .. "-stock")

	local before = countCat(getInventory(true), cat)
	local shapes = {
		function(s) return call("BuyStorePart", s) end,
		function(s) return call("BuyStorePart", s, 1) end,
		function(s) return call("OrderStorePart", s) end,
		function(s) return call("OrderStorePart", s, 1) end,
	}
	for _, sku in ipairs(skus) do
		for i, fn in ipairs(shapes) do
			local ok, res = fn(sku)
			task.wait(0.2)
			if countCat(getInventory(true), cat) > before then
				invalidateInventory()
				buyCool[key] = os.clock() + 10
				log(("buy %s %s → ok (shape %d)"):format(cat, sku:sub(1, 28), i))
				return true
			end
			if i == 1 then
				log(("buy attempt %s → %s %s"):format(sku:sub(1, 28), tostring(ok), tostring(res)))
			end
		end
	end
	buyCool[key] = os.clock() + 8
	return false
end

local cooldown = {}
local function ready(key, seconds)
	local now = os.clock()
	if cooldown[key] and now - cooldown[key] < seconds then return false end
	cooldown[key] = now
	return true
end

local function orderOnce(job)
	if not ready("order", 20) then return false end
	local ok, res = call("OrderJobParts", field(job, "Id", nil))
	log(("order parts → %s %s"):format(tostring(ok), tostring(res)))
	return true
end

local supplyCool = {}
local function ensurePart(cat, job)
	local key = tostring(field(job, "Id", "")) .. "|" .. cat
	local t = os.clock()
	if supplyCool[key] and t < supplyCool[key] then return false end
	if withdraw(cat, job) then supplyCool[key] = t + 8; return true end
	if DIRECT_BUY and buyDirect(cat, job) then supplyCool[key] = t + 8; return true end
	local ordered = orderOnce(job)
	supplyCool[key] = t + (ordered and 20 or 8)
	return false
end

local supplyRunning = false
local function supplyAsync(job, needs)
	if supplyRunning or #needs == 0 then return end
	supplyRunning = true
	log("supply needed: " .. table.concat(needs, ", "))
	task.spawn(function()
		for _, cat in ipairs(needs) do
			if not ensurePart(cat, job) then break end
		end
		supplyRunning = false
	end)
end

local function findDeliveryBox()
	local best
	for _, b in ipairs(CS:GetTagged("PartDeliveryBox")) do
		if b:GetAttribute("DeliveryId") ~= nil then
			if not best then best = b
			elseif (tonumber(b:GetAttribute("DespawnAt")) or 0) > (tonumber(best:GetAttribute("DespawnAt")) or 0) then
				best = b
			end
		end
	end
	return best
end

local function openIfBox()
	if not ready("box", 3) then return false end
	local box = findDeliveryBox()
	if not box then return false end
	local id = box:GetAttribute("DeliveryId")
	local ok = call("OpenPartDelivery", id)
	log(("open delivery %s → %s"):format(tostring(id), tostring(ok)))
	invalidateInventory()
	task.wait(0.5)
	return true
end

local function taskCats(job)
	local set = {}
	for _, t in ipairs(getTasks(job)) do
		local c = normCat(field(t, "Target", nil))
		if c then set[c] = true end
	end
	return set
end

-- ================= pipeline =================
local pipe = { id = nil, phase = "teardown", stuck = 0, retries = 0 }
local function resetPipe(id)
	pipe = { id = id, phase = "teardown", stuck = 0, retries = 0 }
end

local state = { auto = true, busy = false, action = "starting", job = nil }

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
	local miss = missingParts(job)
	if #miss > 0 then
		log("complete blocked, missing: " .. table.concat(miss, ", "))
		return false
	end
	log("complete " .. tostring(field(job, "Id", nil)))
	state.action = "completing"
	local ok, err = call("CompleteCustomerJob", field(job, "Id", nil))
	log(("  → %s %s"):format(tostring(ok), tostring(err)))
	task.wait(0.9)
	return ok == true
end

local function teardownPass(car)
	local parts = engineParts(car)
	if #parts == 0 then return true, 0 end
	table.sort(parts, function(a, b) return removeRank(a.cat) < removeRank(b.cat) end)
	local prog = 0
	for _, p in ipairs(parts) do
		if p.inst.Parent and p.inst:IsDescendantOf(car) and detach(car, p.inst, p.cat) then
			prog = prog + 1
		end
	end
	return false, prog
end

local function assemblePass(car)
	local loose = collectLoose(car)
	local byCat, order = {}, {}
	for _, e in ipairs(loose) do
		if not findInstalled(car, e.cat) then
			local good = not isScrapped(e.cat, e.dmg)
			local score = good and e.dmg or -1
			local cur = byCat[e.cat]
			if not cur then
				byCat[e.cat] = { e = e, score = score }
				order[#order + 1] = e.cat
			elseif score > cur.score then
				byCat[e.cat].e = e
				byCat[e.cat].score = score
			end
		end
	end
	if #order == 0 then return true, 0 end
	table.sort(order, function(a, b) return removeRank(a) > removeRank(b) end)
	local prog = 0
	for _, cat in ipairs(order) do
		local e = byCat[cat].e
		if install(car, e.inst, cat) then prog = prog + 1 end
	end
	return false, prog
end

local function repairRound(car, job)
	local live = {}
	for _, e in ipairs(collectLoose(car)) do
		if not findInstalled(car, e.cat) then
			e.dmg = tonumber(e.inst:GetAttribute("Damage")) or e.dmg
			e.rust = tonumber(e.inst:GetAttribute("Rust")) or e.rust
			live[#live + 1] = e
		end
	end

	local cats, needs = {}, {}
	for _, e in ipairs(live) do cats[e.cat] = true end
	for cat in pairs(cats) do
		local haveGood = false
		for _, e in ipairs(live) do
			if e.cat == cat and not isScrapped(e.cat, e.dmg) then haveGood = true end
		end
		if not haveGood then needs[#needs + 1] = cat end
	end
	for cat in pairs(taskCats(job)) do
		if not findInstalled(car, cat) and not findDetached(cat) and not table.find(needs, cat) then
			needs[#needs + 1] = cat
		end
	end
	supplyAsync(job, needs)

	local spawned, finished = repairLanes(live)
	local unchanged = 0
	for _, e in ipairs(live) do
		local sig = condSig(e.inst)
		if repairSig[e.inst] == sig and not conditionDone(e.inst, factorFor(e) or "") then
			unchanged = unchanged + 1
			repairTries[e.inst] = (repairTries[e.inst] or 0) + 1
			if repairTries[e.inst] >= 2 then
				skipRepair[e.inst] = true
				log("repair stalled " .. e.cat .. " → skip")
			end
		else
			repairSig[e.inst] = sig
			repairTries[e.inst] = 0
		end
	end
	if spawned > 0 then
		log(("repair round: %d docked, %d finished, %d unchanged"):format(spawned, finished, unchanged))
	end

	return #needs > 0 or spawned > 0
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
		if ready("accept", 6) then
			table.sort(offers, function(a, b)
				return (tonumber(field(a, "Payment", 0)) or 0) > (tonumber(field(b, "Payment", 0)) or 0)
			end)
			acceptOffer(offers[1])
		end
		return
	end

	local jobId = tostring(field(job, "Id", nil))
	if pipe.id ~= jobId then resetPipe(jobId) end

	local tasks = getTasks(job)
	local inc = 0
	for _, t in ipairs(tasks) do
		if field(t, "IsComplete", false) ~= true then inc = inc + 1 end
	end
	local miss = missingParts(job)

	if inc == 0 and #miss == 0 then
		if ready("complete", 4) then completeJob(job) end
		return
	end

	local car = findJobCar(field(job, "Id", nil))
	if not car then state.action = "waiting for car"; return end

	log(("phase %s · tasks %d · missing %d"):format(pipe.phase, inc, #miss))

	if pipe.phase == "teardown" then
		local empty, total, t0 = false, 0, os.clock()
		for _ = 1, 3 do
			if os.clock() - t0 > 2.5 then break end
			local e2, p2 = teardownPass(car)
			empty, total = e2, total + p2
			if e2 or p2 == 0 then break end
		end
		if empty then
			pipe.phase, pipe.stuck = "repair", 0
			log("bay empty → repair")
		elseif total > 0 then
			pipe.stuck = 0
		else
			pipe.stuck = pipe.stuck + 1
			if pipe.stuck >= 3 then pipe.phase = "repair"; log("teardown stalled → repair") end
		end
		return
	end

	if pipe.phase == "repair" then
		if openIfBox() then return end
		if repairRound(car, job) then return end
		if #collectLoose(car) == 0 then
			pipe.phase = "verify"
			log("nothing loose → verify")
		else
			pipe.phase = "assemble"
			log("repair done → assemble")
		end
		pipe.stuck = 0
		return
	end

	if pipe.phase == "assemble" then
		local none, total, t0 = false, 0, os.clock()
		for _ = 1, 2 do
			if os.clock() - t0 > 2.5 then break end
			local n2, p2 = assemblePass(car)
			none, total = n2, total + p2
			if n2 or p2 == 0 then break end
		end
		if none then
			pipe.phase = "verify"
			log("all installed → verify")
		elseif total > 0 then
			pipe.stuck = 0
		else
			pipe.stuck = pipe.stuck + 1
			if pipe.stuck >= 4 then pipe.phase = "verify"; log("assemble stalled → verify") end
		end
		return
	end

	if pipe.phase == "verify" then
		if #miss == 0 and inc == 0 then
			if ready("complete", 4) then completeJob(job); pipe.phase = "done" end
			return
		end
		if pipe.retries < 1 then
			pipe.retries = pipe.retries + 1
			pipe.phase, pipe.stuck = "teardown", 0
			log(("verify retry %d · inc %d miss %d"):format(pipe.retries, inc, #miss))
			return
		end
		state.action = ("stuck · tasks %d missing %d"):format(inc, #miss)
		if ready("verifywarn", 6) then
			log(("stuck · missing %s"):format(#miss > 0 and table.concat(miss, ",") or "none"))
		end
		return
	end

	if pipe.phase == "done" then state.action = "job done" end
end

-- ================= UI =================
local C = {
	bg = Color3.fromRGB(18, 18, 22), header = Color3.fromRGB(30, 30, 36),
	panel = Color3.fromRGB(26, 26, 32), surface = Color3.fromRGB(44, 44, 54),
	hover = Color3.fromRGB(60, 60, 72),
	text = Color3.fromRGB(238, 238, 244), muted = Color3.fromRGB(148, 148, 162),
	accent = Color3.fromRGB(96, 126, 255), ok = Color3.fromRGB(92, 214, 132),
	bad = Color3.fromRGB(226, 74, 74), line = Color3.fromRGB(64, 64, 78),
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
title.Text = "JOB LOOP v9"
title.Position = UDim2.fromOffset(14, 0)
title.Size = UDim2.fromOffset(110, 32)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local statusLabel = Instance.new("TextLabel")
statusLabel.Text = "starting"
statusLabel.Position = UDim2.fromOffset(126, 0)
statusLabel.Size = UDim2.new(1, -310, 1, 0)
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
local activeLabel = label(jobTab, "...", 12, 182, CW, 110, C.text)
label(jobTab, "TASKS", 12, 296, 60, 14, C.muted, 9)
local taskLabel = label(jobTab, "", 12, 312, CW, 120, C.muted)

local bayTab = tabs["BAY"]
label(bayTab, "ENGINE BAY", 12, 10, 120, 14, C.muted, 9)
local bayList = label(bayTab, "...", 12, 28, CW, 240, C.text)
local bayTools = label(bayTab, "", 12, 268, CW, 28, C.muted)

local prioBtn = button("PRIO R>W", bayTab, 12, 300, 150, 22, C.surface)
prioBtn.MouseButton1Click:Connect(function()
	prioIdx = prioIdx % #PRIO_PRESETS + 1
	FACTOR_PRIORITY = PRIO_PRESETS[prioIdx]
	prioBtn.Text = "PRIO " .. table.concat(FACTOR_PRIORITY, ">")
	log("repair priority: " .. table.concat(FACTOR_PRIORITY, " → "))
end)

button("Preview", bayTab, 170, 300, 90, 22, C.surface).MouseButton1Click:Connect(function()
	local job = getActiveJob(getCJ() or {})
	if job then previewNeed(job) else log("no active job") end
end)

local function manualTeardown(job)
	local car = findJobCar(field(job, "Id", nil))
	if not car then log("no car"); return end
	state.action = "manual teardown"
	for _ = 1, 12 do
		local empty, prog = teardownPass(car)
		if empty or prog == 0 then break end
	end
	log("manual teardown done")
end

local function manualAssemble(job)
	local car = findJobCar(field(job, "Id", nil))
	if not car then log("no car"); return end
	state.action = "manual assemble"
	for _ = 1, 12 do
		local none, prog = assemblePass(car)
		if none or prog == 0 then break end
	end
	log("manual assemble done")
end

local function manualRepair(job)
	local car = findJobCar(field(job, "Id", nil))
	if not car then log("no car"); return end
	state.action = "manual repair"
	for _ = 1, 8 do
		if not repairRound(car, job) then break end
	end
	log("manual repair done")
end

button("Scan", bayTab, 12, 330, 80, 26, C.accent).MouseButton1Click:Connect(function()
	state.action = "scan"
end)
button("Disassemble", bayTab, 98, 330, 110, 26, Color3.fromRGB(90, 80, 50)).MouseButton1Click:Connect(function()
	local job = getActiveJob(getCJ() or {})
	if job then task.spawn(manualTeardown, job) end
end)
button("Repair", bayTab, 214, 330, 90, 26, Color3.fromRGB(50, 90, 130)).MouseButton1Click:Connect(function()
	local job = getActiveJob(getCJ() or {})
	if job then task.spawn(manualRepair, job) end
end)
button("Assemble", bayTab, 310, 330, 100, 26, Color3.fromRGB(50, 110, 70)).MouseButton1Click:Connect(function()
	local job = getActiveJob(getCJ() or {})
	if job then task.spawn(manualAssemble, job) end
end)

local travelTab = tabs["TRAVEL"]
local travelLog = label(travelTab, "TravelToLocation(name)", 12, 186, CW, 40, C.muted)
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
	task.delay(1.4, function() if copyAll.Parent then copyAll.Text = "Copy log" end end)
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
		lines[#lines + 1] = ("phase    %s"):format(pipe.phase)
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

	local car = job and findJobCar(field(job, "Id", nil)) or nil
	local bl = {}
	if car then
		for _, p in ipairs(engineParts(car)) do
			local need = "ok"
			if isScrapped(p.cat, p.dmg) then need = "REPLACE"
			elseif p.cat == "Battery" then
				need = p.dmg < 100 and ("charge " .. tostring(100 - p.dmg) .. "%") or "ok"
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
	bayList.Text = #bl > 0 and table.concat(bl, "\n") or "bay empty"

	local mt = {}
	for _, f in ipairs({ "Rust", "Wear", "Charge" }) do
		local m = machineForFactor(f)
		mt[#mt + 1] = ("%s→%s"):format(f, m and m.Name or "missing")
	end
	bayTools.Text = table.concat(mt, "   ") .. "\nprio " .. table.concat(FACTOR_PRIORITY, " → ")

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
	releaseMounts()
	local cj = getCJ()
	if cj then
		log("data ok · completed " .. tostring(field(cj, "CompletedCount", "?")))
		local job = getActiveJob(cj)
		log(job and ("job " .. vehicleName(job) .. " · tasks " .. #getTasks(job)) or "no active job yet")
		if job then previewNeed(job) end
	else
		log("CustomerJobs not reachable")
	end
	log("dock lanes: rust " .. LANES.Rust .. " · wear " .. LANES.Wear .. " · charge " .. LANES.Charge)
	log("repair priority: " .. table.concat(FACTOR_PRIORITY, " → "))
	for _, f in ipairs({ "Rust", "Wear", "Charge" }) do
		local m = machineForFactor(f)
		log(f .. " machine: " .. (m and m.Name or "missing"))
	end
end

task.spawn(function()
	while not gui.Parent do task.wait(0.1) end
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

gui.Parent = playerGui